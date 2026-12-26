from __future__ import annotations

import asyncio
import json
import logging
import mimetypes
import time
import uuid
from collections.abc import Callable
from datetime import datetime, timedelta, timezone
from typing import Annotated, Any
from urllib.parse import urlsplit

import httpx
from fastapi import APIRouter, Depends, File, Form, Query, UploadFile
from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.api.middleware.auth import get_current_user
from src.core.config import get_settings
from src.core.errors import ApiError, ErrorCode
from src.core.models.phase2_schemas import (
    AnalyzedExercise,
    AnalyzedSet,
    AnalyzedWorkoutSession,
    ExerciseRecoveryInsight,
    GoalRecommendationsResponse,
    NextSessionTarget,
    WarmupPlan,
    WarmupRecommendation,
    ExerciseInsightsResponse,
    ExerciseProgressSummary,
    FormAnalysisResponse,
    FormCheckStatusResponse,
    FormAnalysisModelOutput,
    TrainingAnalysisResponse,
)
from src.data.database import get_db
from src.data.models.fitness import Exercise, WorkoutLog, WorkoutSession
from src.data.models.training_profile import UserTrainingProfile
from src.core.services import form_checks
from src.core.services.goal_recommendations import build_goal_recommendations
from src.core.services.strength import estimate_one_rm

router = APIRouter(prefix="/ai", tags=["ai"])
logger = logging.getLogger(__name__)
GEMINI_VIDEO_LIMIT = 100 * 1024 * 1024
GEMINI_API_ROOT = "https://generativelanguage.googleapis.com/v1beta"
GEMINI_BUSY_STATUSES = {429, 500, 502, 503, 504}
# Seconds before each retry; its length is the number of retries.
GEMINI_RETRY_DELAYS = (1, 5, 15)
# A slow model is fine, so reading may take long. Connecting may not.
GEMINI_MODEL_TIMEOUT = httpx.Timeout(30.0, read=600.0)
# An overloaded model can accept a video and then say nothing for minutes. After
# this long the fallback model is asked as well, and the first answer is used.
GEMINI_SLOW_SECONDS = 45
GEMINI_PROCESSING_POLL_SECONDS = 2
GEMINI_PROCESSING_POLLS = 300
SUPPORTED_VIDEO_TYPES = {
    "video/mp4", "video/mpeg", "video/mov", "video/avi", "video/x-flv",
    "video/mpg", "video/webm", "video/wmv", "video/3gpp",
}

WARMUPS = {
    "chest": ["Band pull-aparts", "Shoulder circles", "Incline push-ups"],
    "back": ["Cat-cow", "Scapular pull-ups", "Light rows"],
    "legs": ["Bodyweight squats", "Hip hinges", "Leg swings"],
    "shoulders": ["Arm circles", "Band external rotations", "Light lateral raises"],
    "arms": ["Wrist circles", "Band curls", "Light triceps extensions"],
    "core": ["Dead bugs", "Bird dogs", "Front plank"],
    "full_body": ["Easy cardio", "Dynamic lunges", "Inchworms"],
}


def _user_uuid(user_id: str) -> uuid.UUID:
    try:
        return uuid.UUID(user_id)
    except ValueError as exc:
        raise ApiError(ErrorCode.SESSION_EXPIRED) from exc


def _percent_change(first: float, last: float) -> float | None:
    if first <= 0:
        return None
    return round((last - first) / first * 100, 1)


def _training_recommendation(
    count: int,
    one_rm_change: float | None,
    latest_average_rpe: float | None,
) -> tuple[str, str]:
    if count < 2 or one_rm_change is None:
        return "insufficient_data", "Log this exercise in at least two sessions to establish a useful trend."
    if latest_average_rpe is not None and latest_average_rpe >= 9:
        return "maintaining", "Recent effort is very high; prioritize recovery and repeat quality reps before adding load."
    if one_rm_change > 2:
        return "improving", "Estimated strength is trending upward. If target reps and technique remain consistent, consider a small load increase next time."
    if one_rm_change < -2:
        return "declining", "Recent estimated strength is lower. Review recovery, sleep, and technique, and avoid forcing a load increase."
    return "maintaining", "Performance is broadly steady. Keep training consistently and change only one progression variable at a time."


def _recovery_insight(session: WorkoutSession | None) -> ExerciseRecoveryInsight:
    # Readiness needs a real energy and sleep check-in; never infer it from defaults.
    if session is None or session.energy is None or session.sleep_quality is None:
        return ExerciseRecoveryInsight(
            readiness="unknown",
            energy=session.energy if session is not None else None,
            sleep_quality=session.sleep_quality if session is not None else None,
            mood=session.mood if session is not None else None,
            recommendation="Log session energy and sleep quality to personalize recovery guidance.",
        )

    if session.energy <= 4 or session.sleep_quality <= 4:
        readiness = "recovery"
        recommendation = "Energy or sleep was low in your latest check-in. Consider an easier session and prioritize recovery."
    elif session.energy >= 7 and session.sleep_quality >= 7:
        readiness = "ready"
        recommendation = "Your latest energy and sleep check-in looks positive; follow your normal progression if you feel well."
    else:
        readiness = "moderate"
        recommendation = "Use your warm-up to gauge how you feel, and adjust the session if effort feels unusually high."

    return ExerciseRecoveryInsight(
        readiness=readiness,
        energy=session.energy,
        sleep_quality=session.sleep_quality,
        mood=session.mood,
        recommendation=recommendation,
    )


def _build_training_analysis(
    workouts: list[WorkoutSession],
    period_days: int,
    truncated: bool,
) -> TrainingAnalysisResponse:
    session_rows: list[AnalyzedWorkoutSession] = []
    progress: dict[tuple[str, str], list[dict[str, Any]]] = {}
    total_volume = 0.0
    total_reps = 0

    for workout in workouts:
        exercise_rows: list[AnalyzedExercise] = []
        session_volume = 0.0
        session_reps = 0
        for entry in workout.entries:
            sets = [
                AnalyzedSet(
                    set_number=item.set_number,
                    reps=item.reps,
                    weight_kg=float(item.weight_kg),
                    rpe=float(item.rpe) if item.rpe is not None else None,
                    volume_kg_reps=float(item.weight_kg) * item.reps,
                    estimated_1rm_kg=round(estimate_one_rm(float(item.weight_kg), item.reps), 2),
                )
                for item in sorted(entry.sets, key=lambda item: item.set_number)
            ]
            entry_volume = sum(item.volume_kg_reps for item in sets)
            entry_reps = sum(item.reps for item in sets)
            valid_rpes = [item.rpe for item in sets if item.rpe is not None]
            best_1rm = max((item.estimated_1rm_kg for item in sets), default=0.0)
            exercise_rows.append(
                AnalyzedExercise(
                    exercise_id=entry.exercise_id,
                    exercise=entry.exercise,
                    exercise_type=entry.exercise_type,
                    muscle_group=entry.muscle_group,
                    total_reps=entry_reps,
                    volume_kg_reps=round(entry_volume, 2),
                    best_set_1rm_kg=round(best_1rm, 2),
                    average_rpe=round(sum(valid_rpes) / len(valid_rpes), 1) if valid_rpes else None,
                    sets=sets,
                )
            )
            session_volume += entry_volume
            session_reps += entry_reps
            key = (entry.exercise_id or "", entry.exercise.casefold())
            progress.setdefault(key, []).append(
                {
                    "date": workout.started_at,
                    "one_rm": best_1rm,
                    "volume": entry_volume,
                    "average_rpe": sum(valid_rpes) / len(valid_rpes) if valid_rpes else None,
                    "exercise_id": entry.exercise_id,
                    "exercise": entry.exercise,
                }
            )
        total_volume += session_volume
        total_reps += session_reps
        session_rows.append(
            AnalyzedWorkoutSession(
                session_id=str(workout.id),
                started_at=workout.started_at,
                mood=workout.mood,
                energy=workout.energy,
                sleep_quality=workout.sleep_quality,
                session_volume_kg_reps=round(session_volume, 2),
                total_reps=session_reps,
                exercises=exercise_rows,
            )
        )

    progress_rows: list[ExerciseProgressSummary] = []
    for samples in progress.values():
        samples.sort(key=lambda item: item["date"])
        first = samples[0]
        latest = samples[-1]
        one_rm_change = _percent_change(first["one_rm"], latest["one_rm"])
        volume_change = _percent_change(first["volume"], latest["volume"])
        trend, recommendation = _training_recommendation(
            len(samples), one_rm_change, latest["average_rpe"]
        )
        progress_rows.append(
            ExerciseProgressSummary(
                exercise_id=latest["exercise_id"],
                exercise=latest["exercise"],
                workout_count=len(samples),
                latest_date=latest["date"],
                latest_estimated_1rm_kg=round(latest["one_rm"], 2),
                best_estimated_1rm_kg=round(max(item["one_rm"] for item in samples), 2),
                estimated_1rm_change_percent=one_rm_change,
                volume_change_percent=volume_change,
                trend=trend,
                recommendation=recommendation,
            )
        )
    progress_rows.sort(key=lambda item: item.exercise.casefold())

    general_recommendations = [
        "Use the same exercise variation and comparable range of motion when comparing strength estimates.",
        "Progress gradually: change load, reps, or sets one at a time, and keep technique consistent.",
    ]
    if truncated:
        general_recommendations.insert(0, "Analysis reached the session limit; narrow the date range for complete detail.")
    if len(workouts) < 3:
        general_recommendations.append("Log more sessions to make trend estimates more reliable.")

    return TrainingAnalysisResponse(
        period_days=period_days,
        generated_at=datetime.now(timezone.utc),
        sessions_analyzed=len(workouts),
        truncated=truncated,
        total_volume_kg_reps=round(total_volume, 2),
        total_reps=total_reps,
        sessions=session_rows,
        exercise_progress=progress_rows,
        general_recommendations=general_recommendations,
    )


@router.get("/training-analysis", response_model=TrainingAnalysisResponse)
async def get_training_analysis(
    current_user: Annotated[str, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    days: Annotated[int, Query(ge=7, le=3650)] = 365,
    limit: Annotated[int, Query(ge=1, le=500)] = 200,
) -> TrainingAnalysisResponse:
    """Analyze workout progression from owned sessions down to each logged set."""
    cutoff = datetime.now(timezone.utc) - timedelta(days=days)
    result = await db.execute(
        select(WorkoutSession)
        .options(selectinload(WorkoutSession.entries).selectinload(WorkoutLog.sets))
        .where(
            WorkoutSession.user_id == _user_uuid(current_user),
            WorkoutSession.started_at >= cutoff,
        )
        .order_by(WorkoutSession.started_at.desc())
        .limit(limit + 1)
    )
    workouts = list(result.scalars().unique().all())
    truncated = len(workouts) > limit
    return _build_training_analysis(workouts[:limit], days, truncated)


@router.get("/goal-recommendations", response_model=GoalRecommendationsResponse)
async def get_goal_recommendations(
    current_user: Annotated[str, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    days: Annotated[int, Query(ge=7, le=3650)] = 56,
) -> GoalRecommendationsResponse:
    """Return transparent, goal-aligned actions from this user's stored profile and logs."""
    user_id = _user_uuid(current_user)
    profile_result = await db.execute(
        select(UserTrainingProfile).where(UserTrainingProfile.user_id == user_id)
    )
    profile = profile_result.scalar_one_or_none()
    cutoff = datetime.now(timezone.utc) - timedelta(days=days)
    workouts_result = await db.execute(
        select(WorkoutSession)
        .options(selectinload(WorkoutSession.entries).selectinload(WorkoutLog.sets))
        .where(
            WorkoutSession.user_id == user_id,
            WorkoutSession.started_at >= cutoff,
        )
        .order_by(WorkoutSession.started_at.asc())
    )
    workouts = workouts_result.scalars().unique().all()
    return build_goal_recommendations(profile, workouts, days)


@router.get("/insights", response_model=ExerciseInsightsResponse)
async def get_exercise_insights(
    exercise: str,
    current_user: Annotated[str, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> ExerciseInsightsResponse:
    """Return warm-up guidance and a transparent estimate based on owned history."""
    user_id = _user_uuid(current_user)
    exercise_result = await db.execute(
        select(Exercise).where(
            Exercise.id == exercise,
            or_(Exercise.user_id.is_(None), Exercise.user_id == user_id),
        )
    )
    exercise_record = exercise_result.scalar_one_or_none()
    if exercise_record is None:
        raise ApiError(ErrorCode.EXERCISE_NOT_FOUND)

    history_result = await db.execute(
        select(WorkoutLog, func.count().over().label("history_count"))
        .options(selectinload(WorkoutLog.sets), selectinload(WorkoutLog.session))
        .where(
            WorkoutLog.user_id == user_id,
            or_(
                WorkoutLog.exercise_id == exercise_record.id,
                func.lower(WorkoutLog.exercise) == exercise_record.name.casefold(),
            ),
        )
        .order_by(WorkoutLog.created_at.desc())
        .limit(6)
    )
    history_rows = history_result.all()
    entries = [row[0] for row in history_rows]
    historical_workouts = int(history_rows[0][1]) if history_rows else 0
    estimates = [
        max((estimate_one_rm(float(item.weight_kg), item.reps) for item in entry.sets), default=0.0)
        for entry in entries
    ]
    estimates = [value for value in estimates if value > 0]
    current_estimate = estimates[0] if estimates else None
    muscle_group = exercise_record.muscle_group.casefold()
    drills = WARMUPS.get(muscle_group, WARMUPS["full_body"])
    warm_up = WarmupPlan(
        duration_min=10,
        focus_muscles=[muscle_group],
        exercises=[WarmupRecommendation(name=name, sets=2, reps=10) for name in drills],
    )
    warm_up_note = f"Warm-up drills are general guidance for the {muscle_group} group, not derived from your history."

    if historical_workouts == 0:
        history_status = "no_history"
        next_session = None
        rationale = (
            f"No logged history for {exercise_record.name} yet, so no load estimate or next-session target "
            f"is given. Log a session to establish a baseline. {warm_up_note}"
        )
    elif current_estimate is None:
        history_status = "no_load_history"
        next_session = None
        rationale = (
            f"{historical_workouts} logged entries have no external load, so no strength estimate or "
            f"load target is given. {warm_up_note}"
        )
    else:
        history_status = "ok" if len(estimates) >= 3 else "limited_history"
        projected_estimate = current_estimate
        if history_status == "ok":
            chronological = list(reversed(estimates[:6]))
            slope = (chronological[-1] - chronological[0]) / max(len(chronological) - 1, 1)
            projected_estimate = max(0.0, current_estimate + max(-2.5, min(2.5, slope)))
        target_weight = round((projected_estimate * 0.8) / 2.5) * 2.5
        target_volume = sum(
            sum(float(item.weight_kg) * item.reps for item in entry.sets)
            for entry in entries[:3]
        )
        next_session = NextSessionTarget(
            target_weight_kg=round(target_weight, 1),
            target_reps=5,
            target_sets=3,
            projected_1rm_kg=round(projected_estimate, 1) if history_status == "ok" else None,
        )
        rationale = (
            f"Based on {historical_workouts} logged entries and the last {min(len(entries), 3)} entries' "
            f"combined volume of {round(target_volume, 1)} kg-reps. Strength estimates use the Epley formula; "
            "the next-session target is a conservative rule-based estimate, not a trained model prediction."
        )
        if history_status == "limited_history":
            rationale += " Fewer than three loaded entries exist, so no trend projection is made."
        rationale += f" {warm_up_note}"

    return ExerciseInsightsResponse(
        exercise_id=exercise_record.id,
        exercise_name=exercise_record.name,
        generated_at=datetime.now(timezone.utc),
        history_status=history_status,
        historical_workouts=historical_workouts,
        estimated_1rm_kg=round(current_estimate, 1) if current_estimate is not None else None,
        next_session=next_session,
        warm_up=warm_up,
        recovery=_recovery_insight(entries[0].session if entries else None),
        rationale=rationale,
    )


def _youtube_video_uri(value: str) -> str:
    parsed = urlsplit(value)
    host = (parsed.hostname or "").lower()
    if parsed.scheme != "https" or not (host == "youtu.be" or host == "youtube.com" or host.endswith(".youtube.com")):
        raise ApiError(ErrorCode.VIDEO_URL_INVALID)
    return value


def _video_mime_type(upload: UploadFile) -> str:
    mime_type = (upload.content_type or "").lower()
    if mime_type in {"application/octet-stream", "binary/octet-stream", ""}:
        mime_type = mimetypes.guess_type(upload.filename or "")[0] or mime_type
    if mime_type == "video/quicktime":
        mime_type = "video/mov"
    if mime_type not in SUPPORTED_VIDEO_TYPES:
        raise ApiError(ErrorCode.VIDEO_UNSUPPORTED)
    return mime_type


async def _analyze_with_gemini(
    exercise: str,
    video_bytes: bytes | None,
    mime_type: str | None,
    video_url: str | None,
    on_retry: Callable[[], None] | None = None,
) -> tuple[float, float, list[str], str]:
    settings = get_settings()
    if getattr(settings, "gemini_mock_mode", False):
        if getattr(settings, "is_production", False):
            logger.error("GEMINI_MOCK_MODE must be off in production")
            raise ApiError(ErrorCode.FEATURE_UNAVAILABLE)
        return (
            7.5,
            80.0,
            [f"Development mock for {exercise}: the request was accepted without calling Gemini."],
            "mock",
        )
    if not settings.gemini_api_key:
        logger.error("Form analysis is not configured: GEMINI_API_KEY is missing")
        raise ApiError(ErrorCode.FEATURE_UNAVAILABLE)

    prompt = (
        "Analyze the uploaded exercise video for movement quality. Return only JSON with keys "
        '"movement_visible" (boolean), "form_score" (number 0-10), "range_of_motion" (number 0-100), and "feedback" '
        "(array of concise observations). Start an observation about a specific moment with its time in the "
        "video as [m:ss], for example \"[0:04] Knees move inward\"; leave the time out of general observations "
        "and never guess it. Do not infer injury or diagnose. Set "
        "movement_visible to false if the clip does not clearly show a person performing this exercise; "
        "never guess scores for a movement you cannot see, use 0 for both instead. Exercise: " + exercise
    )
    input_items: list[dict[str, Any]]
    uploaded_file_name: str | None = None
    if video_bytes is not None:
        video_uri, uploaded_file_name = await _upload_gemini_video(
            video_bytes, mime_type or "video/mp4", on_retry
        )
        input_items = [{"type": "video", "uri": video_uri, "mime_type": mime_type or "video/mp4"}]
    else:
        input_items = [{"type": "video", "uri": _youtube_video_uri(video_url or "")}]
    input_items.append({"type": "text", "text": prompt})
    primary_model = settings.gemini_model
    fallback_model = getattr(settings, "gemini_fallback_model", "")
    models = [primary_model]
    if fallback_model and fallback_model != primary_model:
        models.append(fallback_model)

    try:
        return await _first_answer(input_items, models, video_url, on_retry)
    finally:
        if uploaded_file_name:
            await _delete_gemini_file(uploaded_file_name)


async def _first_answer(
    input_items: list[dict[str, Any]],
    models: list[str],
    video_url: str | None,
    on_retry: Callable[[], None] | None,
) -> tuple[float, float, list[str], str]:
    """Ask the models in turn; if that is slow, ask the fallback alongside and use whichever answers first."""
    tasks = [asyncio.create_task(_ask_gemini(input_items, models, video_url, on_retry))]
    try:
        _, pending = await asyncio.wait(tasks, timeout=GEMINI_SLOW_SECONDS)
        if pending and len(models) > 1:
            logger.warning("Gemini model %s is slow; also asking %s", models[0], models[-1])
            if on_retry is not None:
                on_retry()
            tasks.append(asyncio.create_task(_ask_gemini(input_items, models[-1:], video_url, on_retry)))
        pending = set(tasks)
        while True:
            done, pending = await asyncio.wait(pending, return_when=asyncio.FIRST_COMPLETED)
            answered = [task for task in done if task.exception() is None]
            if answered:
                return answered[0].result()
            for task in done:
                error = task.exception()
                # A verdict on the video is final; for other failures the other request may still work.
                verdict = isinstance(error, ApiError) and error.code in {
                    ErrorCode.MOVEMENT_NOT_VISIBLE, ErrorCode.VIDEO_NOT_ACCESSIBLE,
                }
                if verdict or not pending:
                    raise error
    finally:
        for task in tasks:
            task.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)


async def _ask_gemini(
    input_items: list[dict[str, Any]],
    models: list[str],
    video_url: str | None,
    on_retry: Callable[[], None] | None,
) -> tuple[float, float, list[str], str]:
    """One question with up to three retries, the models taking turns."""
    settings = get_settings()
    response = None
    provider_detail = ""
    selected_model = models[0]
    async with httpx.AsyncClient(timeout=GEMINI_MODEL_TIMEOUT) as client:
        for attempt in range(1 + len(GEMINI_RETRY_DELAYS)):
            if attempt:
                if on_retry is not None:
                    on_retry()
                await asyncio.sleep(GEMINI_RETRY_DELAYS[attempt - 1])
            # Models take turns: when one is overloaded the other often is not.
            selected_model = models[attempt % len(models)]
            payload = {
                "model": selected_model,
                "input": input_items,
                "store": False,
                "generation_config": {"thinking_level": "low"},
                "response_format": {
                    "type": "text",
                    "mime_type": "application/json",
                    "schema": FormAnalysisModelOutput.model_json_schema(),
                },
            }
            started = time.monotonic()
            try:
                response = await client.post(
                    f"{GEMINI_API_ROOT}/interactions",
                    headers={"x-goog-api-key": settings.gemini_api_key},
                    json=payload,
                )
            except httpx.ReadTimeout as exc:
                logger.warning("Gemini form analysis timed out: model=%s", selected_model)
                raise ApiError(ErrorCode.ANALYSIS_TIMEOUT) from exc
            except httpx.HTTPError as exc:
                response = None
                logger.warning(
                    "Gemini form analysis attempt %d failed: model=%s error=%s",
                    attempt + 1, selected_model, type(exc).__name__,
                )
                continue
            if response.status_code < 400:
                break
            provider_detail = _provider_message(response)
            logger.warning(
                "Gemini form analysis attempt %d failed: model=%s status=%s seconds=%.0f",
                attempt + 1, selected_model, response.status_code, time.monotonic() - started,
            )
            if _model_unavailable(response.status_code, provider_detail):
                logger.error("Gemini model %s is not available; change GEMINI_MODEL", selected_model)
                models = [model for model in models if model != selected_model]
                if not models:
                    raise ApiError(ErrorCode.FEATURE_UNAVAILABLE)
            elif response.status_code not in GEMINI_BUSY_STATUSES:
                break

    if response is None:
        raise ApiError(ErrorCode.ANALYSIS_BUSY)
    if response.status_code >= 400:
        lower_detail = provider_detail.casefold()
        if video_url and response.status_code in {400, 403, 404} and any(
            phrase in lower_detail
            for phrase in ("youtube", "private video", "not public", "not publicly accessible", "video url")
        ):
            raise ApiError(ErrorCode.VIDEO_NOT_ACCESSIBLE)
        if response.status_code in GEMINI_BUSY_STATUSES:
            raise ApiError(ErrorCode.ANALYSIS_BUSY, headers=_retry_after(response))
        raise ApiError(ErrorCode.ANALYSIS_FAILED)
    try:
        response_data = response.json()
        text = response_data.get("output_text")
        if not text:
            response_steps = response_data.get("steps", response_data.get("output", []))
            text = next(
                (
                    part["text"]
                    for step in response_steps
                    if step.get("type") == "model_output"
                    for part in step.get("content", [])
                    if part.get("type") == "text" and isinstance(part.get("text"), str)
                ),
                None,
            )
        if not isinstance(text, str):
            raise ValueError("Gemini response did not contain text output")
        parsed_output = FormAnalysisModelOutput.model_validate_json(text)
        score = parsed_output.form_score
        range_of_motion = parsed_output.range_of_motion
        feedback = [item[:500] for item in parsed_output.feedback]
    except (KeyError, IndexError, TypeError, ValueError, json.JSONDecodeError) as exc:
        logger.warning("Gemini form analysis reply was unusable: model=%s error=%s", selected_model, type(exc).__name__)
        raise ApiError(ErrorCode.ANALYSIS_FAILED) from exc
    if not parsed_output.movement_visible:
        raise ApiError(ErrorCode.MOVEMENT_NOT_VISIBLE)
    return score, range_of_motion, feedback, selected_model


def _provider_message(response: httpx.Response) -> str:
    """Only for choosing an error code: it can name internal models, projects and quotas."""
    try:
        return str(response.json().get("error", {}).get("message", ""))
    except (ValueError, AttributeError):
        return ""


def _model_unavailable(status_code: int, provider_detail: str) -> bool:
    """Google retires models; the API then answers 404 naming the model."""
    return status_code == 404 and "model" in provider_detail.casefold()


async def _upload_gemini_video(
    video_bytes: bytes, mime_type: str, on_retry: Callable[[], None] | None = None
) -> tuple[str, str]:
    """Upload the video, retrying while Google is busy, and wait until it is ready."""
    async with httpx.AsyncClient(timeout=90.0) as client:
        for attempt in range(1 + len(GEMINI_RETRY_DELAYS)):
            if attempt:
                if on_retry is not None:
                    on_retry()
                await asyncio.sleep(GEMINI_RETRY_DELAYS[attempt - 1])
            try:
                file_data = await _send_gemini_video(client, video_bytes, mime_type)
                break
            except ApiError as exc:
                if exc.code is not ErrorCode.ANALYSIS_BUSY or attempt == len(GEMINI_RETRY_DELAYS):
                    raise
        file_name, file_uri = file_data["name"], file_data["uri"]
        ready = False
        try:
            await _wait_for_gemini_video(client, file_data)
            ready = True
        finally:
            # The user's video must not outlive a failed analysis.
            if not ready:
                await _delete_gemini_file(file_name, client)
        return file_uri, file_name


async def _send_gemini_video(client: httpx.AsyncClient, video_bytes: bytes, mime_type: str) -> dict[str, Any]:
    try:
        started = await client.post(
            "https://generativelanguage.googleapis.com/upload/v1beta/files",
            headers={
                "x-goog-api-key": get_settings().gemini_api_key,
                "X-Goog-Upload-Protocol": "resumable",
                "X-Goog-Upload-Command": "start",
                "X-Goog-Upload-Header-Content-Length": str(len(video_bytes)),
                "X-Goog-Upload-Header-Content-Type": mime_type,
                "Content-Type": "application/json",
            },
            json={"file": {"display_name": "fitness-form-analysis"}},
        )
        if started.status_code >= 400:
            raise _gemini_upload_error(started)
        upload_url = started.headers.get("x-goog-upload-url")
        if not upload_url:
            raise ApiError(ErrorCode.ANALYSIS_FAILED)
        uploaded = await client.post(
            upload_url,
            headers={
                "Content-Length": str(len(video_bytes)),
                "X-Goog-Upload-Offset": "0",
                "X-Goog-Upload-Command": "upload, finalize",
            },
            content=video_bytes,
        )
        if uploaded.status_code >= 400:
            raise _gemini_upload_error(uploaded)
        file_data = uploaded.json().get("file", uploaded.json())
    except httpx.HTTPError as exc:
        logger.warning("Gemini video upload failed: %s", type(exc).__name__)
        raise ApiError(ErrorCode.ANALYSIS_BUSY) from exc
    except ValueError as exc:
        raise ApiError(ErrorCode.ANALYSIS_FAILED) from exc
    if not file_data.get("name") or not file_data.get("uri"):
        raise ApiError(ErrorCode.ANALYSIS_FAILED)
    return file_data


async def _wait_for_gemini_video(client: httpx.AsyncClient, file_data: dict[str, Any]) -> None:
    """Returns once Google has processed the video; a few failed checks in a row are tolerated."""
    url = f"{GEMINI_API_ROOT}/{file_data['name']}"
    state = file_data.get("state")
    failed_checks = 0
    for _ in range(GEMINI_PROCESSING_POLLS):
        if state == "ACTIVE":
            return
        if state == "FAILED":
            logger.warning("Gemini could not process the uploaded video")
            raise ApiError(ErrorCode.ANALYSIS_FAILED)
        await asyncio.sleep(GEMINI_PROCESSING_POLL_SECONDS)
        try:
            response = await client.get(url, headers={"x-goog-api-key": get_settings().gemini_api_key})
            if response.status_code >= 400:
                error = _gemini_upload_error(response)
            else:
                state = response.json().get("state")
                failed_checks = 0
                continue
        except httpx.HTTPError as exc:
            logger.warning("Gemini video status check failed: %s", type(exc).__name__)
            error = ApiError(ErrorCode.ANALYSIS_BUSY)
        except ValueError:
            error = ApiError(ErrorCode.ANALYSIS_FAILED)
        failed_checks += 1
        if error.code is not ErrorCode.ANALYSIS_BUSY or failed_checks > 3:
            raise error
    raise ApiError(ErrorCode.ANALYSIS_TIMEOUT)


def _retry_after(response: httpx.Response) -> dict[str, str] | None:
    value = response.headers.get("Retry-After")
    return {"Retry-After": value} if value and value.isdigit() else None


def _gemini_upload_error(response: httpx.Response) -> ApiError:
    logger.warning("Gemini video upload failed with status=%s", response.status_code)
    if response.status_code in GEMINI_BUSY_STATUSES:
        return ApiError(ErrorCode.ANALYSIS_BUSY, headers=_retry_after(response))
    return ApiError(ErrorCode.ANALYSIS_FAILED)


async def _delete_gemini_file(file_name: str, client: httpx.AsyncClient | None = None) -> None:
    settings = get_settings()
    try:
        if client is not None:
            await client.delete(
                f"{GEMINI_API_ROOT}/{file_name}",
                headers={"x-goog-api-key": settings.gemini_api_key},
            )
        else:
            async with httpx.AsyncClient(timeout=10.0) as cleanup_client:
                await cleanup_client.delete(
                    f"{GEMINI_API_ROOT}/{file_name}",
                    headers={"x-goog-api-key": settings.gemini_api_key},
                )
    except httpx.HTTPError:
        return


async def _form_check_input(
    exercise: str, video: UploadFile | None, video_url: str | None
) -> tuple[str, bytes | None, str | None]:
    """The exercise, and for an upload its bytes and type; rejects bad input before any work."""
    exercise = exercise.strip()
    if not exercise:
        raise ApiError(ErrorCode.VALIDATION_ERROR)
    if bool(video) == bool(video_url):
        raise ApiError(ErrorCode.VIDEO_REQUIRED)
    if video is None:
        _youtube_video_uri(video_url or "")
        return exercise, None, None
    mime_type = _video_mime_type(video)
    video_bytes = await video.read(GEMINI_VIDEO_LIMIT + 1)
    if len(video_bytes) > GEMINI_VIDEO_LIMIT:
        raise ApiError(ErrorCode.VIDEO_TOO_LARGE)
    return exercise, video_bytes, mime_type


def _form_analysis_response(
    exercise: str, analysis: tuple[float, float, list[str], str]
) -> FormAnalysisResponse:
    score, range_of_motion, feedback, model = analysis
    return FormAnalysisResponse(
        exercise=exercise,
        form_score=round(score, 2),
        range_of_motion=round(range_of_motion, 2),
        feedback=feedback,
        model=model,
    )


def _form_check_status(check: form_checks.FormCheck[FormAnalysisResponse]) -> FormCheckStatusResponse:
    return FormCheckStatusResponse(
        id=check.id, status=check.status, result=check.result, error_code=check.error
    )


@router.post("/form-checks", response_model=FormCheckStatusResponse, status_code=202)
async def start_form_check(
    current_user: Annotated[str, Depends(get_current_user)],
    exercise: Annotated[str, Form(min_length=1, max_length=100)],
    video: Annotated[UploadFile | None, File()] = None,
    video_url: Annotated[str | None, Form()] = None,
) -> FormCheckStatusResponse:
    """Start analyzing a clip or public YouTube video; poll `GET /ai/form-checks/{id}` for the outcome.

    Starting another check drops the user's previous one.
    """
    exercise, video_bytes, mime_type = await _form_check_input(exercise, video, video_url)

    async def analyze(check: form_checks.FormCheck[FormAnalysisResponse]) -> FormAnalysisResponse:
        return _form_analysis_response(
            exercise,
            await _analyze_with_gemini(
                exercise, video_bytes, mime_type, video_url, on_retry=check.mark_retrying
            ),
        )

    return _form_check_status(form_checks.start(current_user, analyze))


@router.get("/form-checks/{check_id}", response_model=FormCheckStatusResponse)
async def get_form_check(
    check_id: str,
    current_user: Annotated[str, Depends(get_current_user)],
) -> FormCheckStatusResponse:
    """How a form check is going. A failed analysis is a 200 with `status: failed` and `error_code`."""
    return _form_check_status(form_checks.get(current_user, check_id))


@router.post("/analyze-form", response_model=FormAnalysisResponse, deprecated=True)
async def analyze_form(
    current_user: Annotated[str, Depends(get_current_user)],
    exercise: Annotated[str, Form(min_length=1, max_length=100)],
    video: Annotated[UploadFile | None, File()] = None,
    video_url: Annotated[str | None, Form()] = None,
) -> FormAnalysisResponse:
    """Analyze a clip in one long request. For app versions from before `/ai/form-checks`."""
    del current_user  # Authentication is required even though the model call is stateless.
    exercise, video_bytes, mime_type = await _form_check_input(exercise, video, video_url)
    return _form_analysis_response(
        exercise, await _analyze_with_gemini(exercise, video_bytes, mime_type, video_url)
    )
