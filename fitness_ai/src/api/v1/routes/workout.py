from __future__ import annotations

import logging
import csv
import io
import uuid
from datetime import datetime, timedelta, timezone
from typing import Annotated, Any, Literal

import numpy as np
from fastapi import APIRouter, Depends, HTTPException, Query, status
from fastapi.responses import Response
from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.api.middleware.auth import get_current_user
from src.core.models.workout_schemas import (
    ExerciseProgressResponse,
    WorkoutExportResponse,
    WorkoutHistoryResponse,
    WorkoutLogRequest,
    WorkoutLogResponse,
)
from src.core.services.strength import estimate_one_rm
from src.data.database import describe_db_error, get_db
from src.data.models.fitness import Exercise, WorkoutLog, WorkoutSession, WorkoutSet

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/workout", tags=["workout"])


def _user_uuid(user_id: str) -> uuid.UUID:
    try:
        return uuid.UUID(user_id)
    except ValueError as exc:
        raise HTTPException(status_code=401, detail="Invalid Supabase user ID") from exc


def _session_query():
    return selectinload(WorkoutSession.entries).selectinload(WorkoutLog.sets)


def _entry_stats(entry: WorkoutLog) -> dict[str, float]:
    volume = sum(float(item.weight_kg) * item.reps for item in entry.sets)
    max_weight = max((float(item.weight_kg) for item in entry.sets), default=0.0)
    max_one_rm = max(
        (estimate_one_rm(float(item.weight_kg), item.reps) for item in entry.sets),
        default=0.0,
    )
    return {"volume": volume, "max_weight": max_weight, "one_rm": max_one_rm}


def _serialize_session(workout: WorkoutSession) -> dict[str, Any]:
    serialized_entries = []
    session_volume = 0.0
    for entry in workout.entries:
        stats = _entry_stats(entry)
        session_volume += stats["volume"]
        serialized_entries.append(
            {
                "id": entry.id,
                "exercise_id": entry.exercise_id,
                "exercise": entry.exercise,
                "exercise_type": entry.exercise_type,
                "muscle_group": entry.muscle_group,
                "sets_count": entry.sets_count,
                "total_reps": entry.total_reps,
                "rpe": float(entry.rpe) if entry.rpe is not None else None,
                "notes": entry.notes,
                "form_score": float(entry.form_score) if entry.form_score is not None else None,
                "range_of_motion": float(entry.range_of_motion) if entry.range_of_motion is not None else None,
                "volume": stats["volume"],
                "estimated_1rm": stats["one_rm"],
                "sets": [
                    {
                        "id": str(workout_set.id),
                        "set_number": workout_set.set_number,
                        "reps": workout_set.reps,
                        "weight_kg": float(workout_set.weight_kg),
                        "rpe": float(workout_set.rpe) if workout_set.rpe is not None else None,
                    }
                    for workout_set in entry.sets
                ],
            }
        )
    return {
        "id": str(workout.id),
        "started_at": workout.started_at.isoformat(),
        "completed_at": workout.completed_at.isoformat() if workout.completed_at else None,
        "mood": workout.mood,
        "energy": workout.energy,
        "sleep_quality": workout.sleep_quality,
        "bodyweight_kg": float(workout.bodyweight_kg) if workout.bodyweight_kg is not None else None,
        "notes": workout.notes,
        "exercise_count": len(serialized_entries),
        "total_volume": session_volume,
        "entries": serialized_entries,
    }


@router.post("/log", response_model=WorkoutLogResponse, status_code=status.HTTP_201_CREATED)
async def log_workout(
    payload: WorkoutLogRequest,
    current_user: Annotated[str, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> WorkoutLogResponse:
    """Save a single exercise or a multi-exercise session atomically."""
    user_id = _user_uuid(current_user)
    exercise_ids = {entry.exercise_id for entry in payload.entries if entry.exercise_id}
    if exercise_ids:
        result = await db.execute(
            select(Exercise.id).where(
                Exercise.id.in_(exercise_ids),
                or_(Exercise.user_id.is_(None), Exercise.user_id == user_id),
            )
        )
        found_ids = set(result.scalars().all())
        if found_ids != exercise_ids:
            raise HTTPException(status_code=404, detail="One or more exercises were not found")

    exercise_names = {entry.exercise.lower() for entry in payload.entries}
    previous_result = await db.execute(
        select(WorkoutLog)
        .join(WorkoutSession, WorkoutSession.id == WorkoutLog.session_id)
        .options(selectinload(WorkoutLog.sets))
        .where(
            WorkoutSession.user_id == user_id,
            func.lower(WorkoutLog.exercise).in_(exercise_names),
        )
    )
    previous_max: dict[str, float] = {}
    for previous_entry in previous_result.scalars().unique():
        key = previous_entry.exercise.lower()
        previous_max[key] = max(
            previous_max.get(key, 0.0),
            max((float(item.weight_kg) for item in previous_entry.sets), default=0.0),
        )

    metadata = payload.session_metadata
    now = datetime.now(timezone.utc)
    if payload.session_id is not None:
        existing = await db.execute(
            select(WorkoutSession)
            .options(_session_query())
            .where(WorkoutSession.id == payload.session_id, WorkoutSession.user_id == user_id)
        )
        workout = existing.scalar_one_or_none()
        if workout is None:
            raise HTTPException(status_code=404, detail="Workout session not found")
        workout.completed_at = now
        # Only overwrite check-in fields the client explicitly sent for this save.
        if "session_metadata" in payload.model_fields_set:
            for field in metadata.model_fields_set:
                setattr(workout, field, getattr(metadata, field))
    else:
        started_at = payload.started_at or now
        if started_at.tzinfo is None:
            started_at = started_at.replace(tzinfo=timezone.utc)
        if started_at > now + timedelta(minutes=5):
            raise HTTPException(status_code=422, detail="started_at cannot be in the future")
        workout = WorkoutSession(
            user_id=user_id,
            started_at=started_at,
            completed_at=now,
            mood=metadata.mood,
            energy=metadata.energy,
            sleep_quality=metadata.sleep_quality,
            bodyweight_kg=metadata.bodyweight_kg,
            notes=metadata.notes,
            entries=[],
        )

    insights = []
    total_volume = 0.0
    new_entries: list[WorkoutLog] = []
    for entry_input in payload.entries:
        reps_total = sum(item.reps for item in entry_input.sets)
        entry = WorkoutLog(
            user_id=user_id,
            exercise_id=entry_input.exercise_id,
            exercise=entry_input.exercise,
            exercise_type=entry_input.exercise_type.value,
            muscle_group=entry_input.muscle_group.value,
            sets_count=len(entry_input.sets),
            total_reps=reps_total,
            rpe=entry_input.rpe,
            notes=entry_input.notes,
            form_score=entry_input.form_score,
            range_of_motion=entry_input.range_of_motion,
            device_data=entry_input.device_data,
            sets=[
                WorkoutSet(
                    user_id=user_id,
                    set_number=set_number,
                    reps=workout_set.reps,
                    weight_kg=workout_set.weight_kg,
                    rpe=workout_set.rpe,
                )
                for set_number, workout_set in enumerate(entry_input.sets, start=1)
            ],
        )
        workout.entries.append(entry)
        new_entries.append(entry)
        key = entry_input.exercise.lower()
        current_max = max((item.weight_kg for item in entry_input.sets), default=0.0)
        # A first-ever entry has no baseline, so it is never reported as a personal record.
        has_history = key in previous_max
        old_max = previous_max.get(key) if has_history else None
        is_pr = has_history and current_max > (old_max or 0.0)
        previous_max[key] = max(previous_max.get(key, 0.0), current_max)
        total_volume += sum(item.reps * item.weight_kg for item in entry_input.sets)
        form_quality = (
            "not_recorded"
            if entry_input.form_score is None
            else "good"
            if entry_input.form_score >= 7
            else "needs_improvement"
        )
        insights.append(
            {
                "exercise": entry_input.exercise,
                "is_pr": is_pr,
                "prev_max_kg": old_max,
                "form_quality": form_quality,
                "suggestion": (
                    "New weight personal record."
                    if is_pr
                    else "First logged entry for this exercise; this sets your baseline."
                    if not has_history
                    else "Keep building consistent quality sets."
                ),
            }
        )

    if payload.session_id is None:
        db.add(workout)
    try:
        await db.commit()
    except Exception as exc:
        await db.rollback()
        logger.error("Workout save failed for user=%s: %s", current_user, describe_db_error(exc))
        raise HTTPException(status_code=503, detail="Workout could not be saved") from exc

    return WorkoutLogResponse(
        session_id=str(workout.id),
        logged_entries=len(new_entries),
        total_volume=total_volume,
        insights=insights,
        timestamp=workout.started_at.isoformat(),
    )


@router.get("/history", response_model=WorkoutHistoryResponse)
async def get_history(
    current_user: Annotated[str, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    exercise: str | None = Query(None, min_length=1, max_length=100),
    muscle_group: str | None = Query(None, max_length=32),
    days: Annotated[int, Query(ge=1, le=3650)] = 90,
    limit: Annotated[int, Query(ge=1, le=100)] = 50,
    offset: Annotated[int, Query(ge=0)] = 0,
):
    """Return this user's workout sessions with individually tracked sets."""
    user_id = _user_uuid(current_user)
    cutoff = datetime.now(timezone.utc) - timedelta(days=days)
    query = select(WorkoutSession).options(_session_query()).where(
        WorkoutSession.user_id == user_id,
        WorkoutSession.started_at >= cutoff,
    )
    if exercise:
        query = query.where(
            WorkoutSession.entries.any(WorkoutLog.exercise.icontains(exercise.strip(), autoescape=True))
        )
    if muscle_group:
        query = query.where(
            WorkoutSession.entries.any(func.lower(WorkoutLog.muscle_group) == muscle_group.lower())
        )
    query = query.order_by(WorkoutSession.started_at.desc()).offset(offset).limit(limit)
    result = await db.execute(query)
    workouts = result.scalars().unique().all()
    records = [_serialize_session(workout) for workout in workouts]
    return {"records": records, "count": len(records), "limit": limit, "offset": offset}


@router.get(
    "/export",
    response_model=WorkoutExportResponse,
    responses={200: {"content": {"text/csv": {"schema": {"type": "string"}}}}},
)
async def export_workouts(
    current_user: Annotated[str, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    start_at: datetime | None = None,
    end_at: datetime | None = None,
    export_format: Annotated[Literal["json", "csv"], Query(alias="format")] = "json",
) -> Any:
    """Export all of the authenticated user's workout sessions and set data."""
    user_id = _user_uuid(current_user)
    if start_at is not None and start_at.tzinfo is None:
        start_at = start_at.replace(tzinfo=timezone.utc)
    if end_at is not None and end_at.tzinfo is None:
        end_at = end_at.replace(tzinfo=timezone.utc)
    if start_at is not None and end_at is not None and end_at < start_at:
        raise HTTPException(status_code=422, detail="end_at must be greater than or equal to start_at")

    query = (
        select(WorkoutSession)
        .options(_session_query())
        .where(WorkoutSession.user_id == user_id)
    )
    if start_at is not None:
        query = query.where(WorkoutSession.started_at >= start_at)
    if end_at is not None:
        query = query.where(WorkoutSession.started_at <= end_at)
    query = query.order_by(WorkoutSession.started_at.asc())

    result = await db.execute(query)
    workouts = result.scalars().unique().all()
    sessions = []
    entry_count = 0
    set_count = 0
    for workout in workouts:
        serialized = _serialize_session(workout)
        serialized["exercises"] = serialized.pop("entries")
        sessions.append(serialized)
        entry_count += len(workout.entries)
        set_count += sum(len(entry.sets) for entry in workout.entries)

    if export_format == "csv":
        output = io.StringIO(newline="")
        fieldnames = [
            "session_id", "started_at", "completed_at", "mood", "energy",
            "sleep_quality", "bodyweight_kg", "session_notes", "exercise_entry_id",
            "exercise_id", "exercise", "exercise_type", "muscle_group", "sets_count",
            "total_reps", "entry_rpe", "entry_notes", "form_score", "range_of_motion",
            "volume", "estimated_1rm", "set_id", "set_number", "reps", "weight_kg", "set_rpe",
        ]
        writer = csv.DictWriter(output, fieldnames=fieldnames)
        writer.writeheader()
        for session in sessions:
            for exercise in session["exercises"]:
                for workout_set in exercise["sets"]:
                    writer.writerow(
                        {
                            "session_id": session["id"],
                            "started_at": session["started_at"],
                            "completed_at": session["completed_at"],
                            "mood": session["mood"],
                            "energy": session["energy"],
                            "sleep_quality": session["sleep_quality"],
                            "bodyweight_kg": session["bodyweight_kg"],
                            "session_notes": session["notes"],
                            "exercise_entry_id": exercise["id"],
                            "exercise_id": exercise["exercise_id"],
                            "exercise": exercise["exercise"],
                            "exercise_type": exercise["exercise_type"],
                            "muscle_group": exercise["muscle_group"],
                            "sets_count": exercise["sets_count"],
                            "total_reps": exercise["total_reps"],
                            "entry_rpe": exercise["rpe"],
                            "entry_notes": exercise["notes"],
                            "form_score": exercise["form_score"],
                            "range_of_motion": exercise["range_of_motion"],
                            "volume": exercise["volume"],
                            "estimated_1rm": exercise["estimated_1rm"],
                            "set_id": workout_set["id"],
                            "set_number": workout_set["set_number"],
                            "reps": workout_set["reps"],
                            "weight_kg": workout_set["weight_kg"],
                            "set_rpe": workout_set["rpe"],
                        }
                    )
        return Response(
            content=output.getvalue(),
            media_type="text/csv",
            headers={"Content-Disposition": 'attachment; filename="fitness-ai-workouts.csv"'},
        )

    return {
        "exported_at": datetime.now(timezone.utc).isoformat(),
        "start_at": start_at.isoformat() if start_at is not None else None,
        "end_at": end_at.isoformat() if end_at is not None else None,
        "session_count": len(sessions),
        "entry_count": entry_count,
        "set_count": set_count,
        "sessions": sessions,
    }


@router.delete("/sessions/{session_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_session(
    session_id: uuid.UUID,
    current_user: Annotated[str, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    result = await db.execute(
        select(WorkoutSession).where(
            WorkoutSession.id == session_id,
            WorkoutSession.user_id == _user_uuid(current_user),
        )
    )
    workout = result.scalar_one_or_none()
    if workout is None:
        raise HTTPException(status_code=404, detail="Workout session not found")
    await db.delete(workout)
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.delete("/entries/{entry_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_workout_entry(
    entry_id: int,
    current_user: Annotated[str, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete one owned exercise entry and its sets, preserving the rest of the session."""
    user_id = _user_uuid(current_user)
    result = await db.execute(
        select(WorkoutLog)
        .options(selectinload(WorkoutLog.session).selectinload(WorkoutSession.entries))
        .where(WorkoutLog.id == entry_id, WorkoutLog.user_id == user_id)
    )
    entry = result.scalar_one_or_none()
    if entry is None:
        raise HTTPException(status_code=404, detail="Workout entry not found")

    session = entry.session
    if len(session.entries) == 1:
        await db.delete(session)
    else:
        await db.delete(entry)
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/progress/{exercise}", response_model=ExerciseProgressResponse)
async def get_progress(
    exercise: str,
    current_user: Annotated[str, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    days: Annotated[int, Query(ge=7, le=3650)] = 365,
):
    """Calculate progress and personal records from the user's per-set data."""
    user_id = _user_uuid(current_user)
    cutoff = datetime.now(timezone.utc) - timedelta(days=days)
    result = await db.execute(
        select(WorkoutLog)
        .join(WorkoutSession, WorkoutSession.id == WorkoutLog.session_id)
        .options(selectinload(WorkoutLog.sets), selectinload(WorkoutLog.session))
        .where(
            WorkoutSession.user_id == user_id,
            WorkoutSession.started_at >= cutoff,
            func.lower(WorkoutLog.exercise) == exercise.strip().lower(),
        )
        .order_by(WorkoutSession.started_at.asc())
    )
    entries = result.scalars().unique().all()
    if not entries:
        raise HTTPException(status_code=404, detail="No workout history found for this exercise")

    # One point per session: an exercise can appear in several entries of the same session.
    by_session: dict[uuid.UUID, dict[str, Any]] = {}
    for entry in entries:
        stats = _entry_stats(entry)
        point = by_session.setdefault(
            entry.session_id,
            {
                "date": entry.session.started_at.isoformat(),
                "max_weight": 0.0,
                "volume": 0.0,
                "one_rm": 0.0,
            },
        )
        point["max_weight"] = max(point["max_weight"], stats["max_weight"])
        point["volume"] += stats["volume"]
        point["one_rm"] = max(point["one_rm"], stats["one_rm"])
    points = list(by_session.values())
    weights = [point["max_weight"] for point in points]
    volumes = [point["volume"] for point in points]
    one_rms = [point["one_rm"] for point in points]
    if len(points) < 3:
        trend = {"direction": "insufficient_data", "slope": 0.0, "projected_weight": None}
    else:
        slope, intercept = np.polyfit(np.arange(len(weights)), np.asarray(weights), 1)
        direction = "improving" if slope > 0.05 else "declining" if slope < -0.05 else "maintaining"
        # Six sessions after the latest one, whose index is len(weights) - 1.
        projected = float(intercept + slope * (len(weights) + 5))
        trend = {
            "direction": direction,
            "slope": round(float(slope), 3),
            # A falling or unloaded trend can reach zero, which is not a usable projection.
            "projected_weight": round(projected, 2) if projected > 0 else None,
        }

    # Unloaded exercises have no weight-based records.
    prs = [
        {"type": record_type, "value": max(values), "date": points[values.index(max(values))]["date"]}
        for record_type, values in (("weight_pr", weights), ("volume_pr", volumes), ("1rm_pr", one_rms))
        if max(values) > 0
    ]
    return {
        "exercise": entries[0].exercise,
        "date_range": {"start": points[0]["date"], "end": points[-1]["date"]},
        "total_workouts": len(points),
        "max_weight": max(weights),
        "avg_weight": sum(weights) / len(weights),
        "max_volume": max(volumes),
        "avg_volume": sum(volumes) / len(volumes),
        "trend": trend,
        "prs": prs,
        "points": points,
    }
