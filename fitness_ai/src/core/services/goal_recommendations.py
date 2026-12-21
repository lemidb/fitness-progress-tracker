from __future__ import annotations

from datetime import datetime, timezone
from typing import Any

from src.core.models.phase2_schemas import (
    GoalRecommendationsResponse,
    RecommendationProfileContext,
    TrainingRecommendation,
    WorkoutPlan,
    WorkoutPlanDay,
    WorkoutPlanExercise,
)
from src.data.models.fitness import WorkoutSession


COMPOUND_TERMS = (
    "squat", "deadlift", "bench press", "overhead press", "shoulder press",
    "row", "pull-up", "pull up", "chin-up", "chin up", "dip",
)
EQUIPMENT_TERMS = {
    "barbell": ("barbell", "squat", "deadlift", "bench press", "overhead press", "barbell row"),
    "dumbbells": ("dumbbell", "dumbbells", "db "),
    "cables": ("cable",),
    "machines": ("machine", "leg press", "lat pulldown", "leg curl", "leg extension"),
    "bodyweight": ("push-up", "push up", "pull-up", "pull up", "chin-up", "chin up", "plank", "dip", "crunch"),
    "kettlebells": ("kettlebell",),
    "bands": ("band",),
}
MUSCLE_GROUPS = {"chest", "back", "legs", "shoulders", "arms", "core", "full_body"}


def _read(profile: Any, field: str, default: Any = None) -> Any:
    if profile is None:
        return default
    if isinstance(profile, dict):
        return profile.get(field, default)
    return getattr(profile, field, default)


def _compound(exercise: str) -> bool:
    name = exercise.casefold()
    return any(term in name for term in COMPOUND_TERMS)


def _required_equipment(exercise: str) -> str | None:
    name = exercise.casefold()
    if "machine" in name or any(term in name for term in EQUIPMENT_TERMS["machines"]):
        return "machines"
    explicit_terms = ("dumbbells", "cables", "kettlebells", "bands", "barbell")
    for equipment in explicit_terms:
        if any(term in name for term in EQUIPMENT_TERMS[equipment]):
            return equipment
    if any(term in name for term in EQUIPMENT_TERMS["bodyweight"]):
        return "bodyweight"
    if any(term in name for term in EQUIPMENT_TERMS["barbell"]):
        return "barbell"
    return None


def _exercise_allowed(entry: Any, profile: Any) -> bool:
    name = str(entry.exercise).strip().casefold()
    muscle_group = str(entry.muscle_group).strip().casefold()
    excluded_exercises = {
        str(value).strip().casefold()
        for value in (_read(profile, "avoid_exercises", []) or [])
    }
    exercise_id = str(entry.exercise_id).strip().casefold() if entry.exercise_id else ""
    if name in excluded_exercises or exercise_id in excluded_exercises:
        return False
    if muscle_group in {str(value).strip().casefold() for value in (_read(profile, "avoid_muscle_groups", []) or [])}:
        return False
    equipment = {str(value).strip().casefold() for value in (_read(profile, "available_equipment", []) or [])}
    if not equipment:
        return False
    required = _required_equipment(name)
    return required is not None and required in equipment


def _profile_context(profile: Any) -> RecommendationProfileContext:
    height_cm = _read(profile, "height_cm")
    bodyweight_kg = _read(profile, "bodyweight_kg")
    age = _read(profile, "age")
    height = float(height_cm) if height_cm is not None else None
    bodyweight = float(bodyweight_kg) if bodyweight_kg is not None else None
    bmi = (
        round(bodyweight / ((height / 100) ** 2), 1)
        if bodyweight is not None and height is not None and height > 0
        else None
    )
    bmi_note = None
    if bmi is not None:
        bmi_note = "BMI is a calculation from self-reported height and weight, not a diagnosis; no category is inferred."
        if age is not None and age < 18:
            bmi_note += " Adult BMI categories are not applied to users under 18."

    return RecommendationProfileContext(
        goal=_read(profile, "goal"),
        age=age,
        biological_sex=_read(profile, "biological_sex"),
        height_cm=height,
        bodyweight_kg=bodyweight,
        bmi_kg_m2=bmi,
        bmi_note=bmi_note,
        weekly_training_days=_read(profile, "weekly_training_days"),
        experience_level=_read(profile, "experience_level"),
        training_style=_read(profile, "training_style"),
        session_duration_min=_read(profile, "session_duration_min"),
        available_equipment=_read(profile, "available_equipment", []) or [],
        preferred_muscle_groups=_read(profile, "preferred_muscle_groups", []) or [],
        avoid_muscle_groups=_read(profile, "avoid_muscle_groups", []) or [],
        avoid_exercises=_read(profile, "avoid_exercises", []) or [],
        injury_notes=_read(profile, "injury_notes"),
        unit_system=_read(profile, "unit_system", "metric") or "metric",
    )


def _item(
    rule_id: str,
    title: str,
    action: str,
    reason: str,
    status: str,
    *,
    exercise: str | None = None,
    muscle_group: str | None = None,
    evidence: dict[str, Any] | None = None,
) -> TrainingRecommendation:
    return TrainingRecommendation(
        rule_id=rule_id,
        title=title,
        action=action,
        reason=reason,
        status=status,
        exercise=exercise,
        muscle_group=muscle_group,
        evidence=evidence or {},
    )


def _age_guidance(age: int | None) -> tuple[list[TrainingRecommendation], list[TrainingRecommendation]]:
    if age is not None and age < 18:
        return (
            [_item(
                "age_appropriate_training",
                "Keep training supervised and technique-led",
                "Use age-appropriate progression with qualified adult supervision; this endpoint does not provide weight-loss diet targets.",
                "The profile age is under 18; recommendations remain general and do not infer body-composition targets.",
                "actionable",
                evidence={"age": age},
            )],
            [_item(
                "age_max_effort_guard",
                "Avoid unsupervised maximal-effort testing",
                "Do not use this recommendation output to plan maximal lifts or aggressive weight-loss approaches.",
                "Age-aware guidance prioritizes technique and supervision for users under 18.",
                "actionable",
                evidence={"age": age},
            )],
        )
    if age is not None and age >= 65:
        return (
            [_item(
                "age_recovery_progression",
                "Progress gradually and protect recovery",
                "Use gradual load or volume changes and preserve recovery time between demanding sessions.",
                "Age is used only as a general recovery consideration, not a diagnosis or capacity estimate.",
                "actionable",
                evidence={"age": age},
            )],
            [_item(
                "age_intensity_guard",
                "Avoid abrupt intensity increases",
                "Do not sharply increase load or weekly volume based only on these historical signals.",
                "The profile age supports a conservative progression cue; individual capacity still varies.",
                "actionable",
                evidence={"age": age},
            )],
        )
    return [], []


def _collect_history(workouts: list[WorkoutSession], profile: Any):
    entries = []
    set_rows = []
    exercise_sessions: dict[str, dict[str, Any]] = {}
    rpe_known = 0
    low_recovery_sessions = 0
    fatigue_signals = 0

    for session in workouts:
        session_rpes = []
        for entry in session.entries:
            effective_sets = []
            for workout_set in entry.sets:
                raw_rpe = workout_set.rpe if workout_set.rpe is not None else entry.rpe
                rpe = float(raw_rpe) if raw_rpe is not None else None
                if rpe is not None:
                    rpe_known += 1
                    session_rpes.append(rpe)
                row = (session, entry, workout_set, rpe)
                set_rows.append(row)
                effective_sets.append(row)
            if not _exercise_allowed(entry, profile):
                continue
            entries.append((session, entry, effective_sets))
            name_key = entry.exercise.casefold().strip()
            item = exercise_sessions.setdefault(
                name_key,
                {"name": entry.exercise, "compound": _compound(entry.exercise), "points": {}},
            )
            best_1rm = max(
                (
                    float(workout_set.weight_kg) * (1 + workout_set.reps / 30)
                    if workout_set.reps > 0
                    else float(workout_set.weight_kg)
                    for _, _, workout_set, _ in effective_sets
                ),
                default=0.0,
            )
            item["points"][str(session.id)] = max(
                item["points"].get(str(session.id), 0.0), best_1rm
            )

        # Unrecorded check-ins (NULL) are not evidence of poor recovery.
        poor_recovery = (session.energy is not None and session.energy <= 4) or (
            session.sleep_quality is not None and session.sleep_quality <= 4
        )
        if poor_recovery:
            low_recovery_sessions += 1
        average_rpe = sum(session_rpes) / len(session_rpes) if session_rpes else None
        if average_rpe is not None and (average_rpe >= 9 or (poor_recovery and average_rpe >= 8)):
            fatigue_signals += 1

    return entries, set_rows, exercise_sessions, rpe_known, low_recovery_sessions, fatigue_signals


def _trend(points: dict[str, float], workouts: list[WorkoutSession]) -> tuple[float, int] | None:
    dates = {str(session.id): session.started_at for session in workouts}
    ordered = sorted(
        ((dates[key], value) for key, value in points.items() if key in dates),
        key=lambda point: point[0],
    )
    if len(ordered) < 4:
        return None
    middle = len(ordered) // 2
    earlier = [value for _, value in ordered[:middle]]
    recent = [value for _, value in ordered[middle:]]
    baseline = sum(earlier) / len(earlier)
    latest = sum(recent) / len(recent)
    change = ((latest - baseline) / baseline * 100) if baseline > 0 else 0.0
    return round(change, 1), len(ordered)


def _progression_recommendations(
    goal: str,
    workouts: list[WorkoutSession],
    exercise_sessions: dict[str, dict[str, Any]],
    *,
    compounds_only: bool,
) -> tuple[TrainingRecommendation, TrainingRecommendation]:
    eligible = [
        item for item in exercise_sessions.values()
        if (item["compound"] or not compounds_only)
    ]
    observed = [
        (item, _trend(item["points"], workouts))
        for item in eligible
    ]
    observed = [(item, trend) for item, trend in observed if trend is not None]
    rule_id = f"{goal}_progression"
    title = "Progress observed lifts"
    if not observed:
        insuff = _item(
            rule_id,
            title,
            "Repeat the same allowed lift in comparable sessions before changing its load or volume.",
            "A trend requires at least four distinct logged sessions for an allowed exercise; no exercise met that threshold.",
            "insufficient_data",
            evidence={"minimum_sessions_per_exercise": 4, "qualifying_exercises": 0},
        )
        dont = _item(
            f"{goal}_load_change",
            "Avoid trend-based load changes",
            "Do not make a large load increase or decrease based on this history yet.",
            "There are not enough repeated, allowed exercise observations to distinguish progression from normal variation.",
            "insufficient_data",
            evidence={"minimum_sessions_per_exercise": 4},
        )
        return insuff, dont

    top, top_trend = max(observed, key=lambda pair: pair[1][0])
    exercise = top["name"]
    percent_change, sample_count = top_trend
    do = _item(
        rule_id,
        title,
        f"Keep {exercise} in the program and progress one variable gradually while technique stays consistent.",
        f"Its estimated 1RM trend across the lookback is {percent_change:+.1f}% using separate earlier and recent session averages.",
        "actionable",
        exercise=exercise,
        evidence={"estimated_1rm_change_percent": percent_change, "sessions": sample_count},
    )
    if percent_change < -5:
        dont = _item(
            f"{goal}_load_change",
            "Avoid forcing load increases",
            f"Do not increase {exercise} load until recent performance or recovery stabilizes.",
            f"The comparable-session estimated 1RM trend is down {abs(percent_change):.1f}%.",
            "actionable",
            exercise=exercise,
            evidence={"estimated_1rm_change_percent": percent_change, "sessions": sample_count},
        )
    else:
        dont = _item(
            f"{goal}_load_change",
            "No load cap indicated by trend",
            "Avoid abrupt jumps; the available trend does not indicate a sustained decline.",
            f"The comparable-session estimated 1RM trend is {percent_change:+.1f}%.",
            "clear",
            exercise=exercise,
            evidence={"estimated_1rm_change_percent": percent_change, "sessions": sample_count},
        )
    return do, dont


def _fatigue_recommendation(
    goal: str,
    workouts: list[WorkoutSession],
    set_count: int,
    rpe_known: int,
    low_recovery_sessions: int,
    fatigue_signals: int,
) -> TrainingRecommendation:
    rule_id = f"{goal}_fatigue"
    if len(workouts) < 3 or rpe_known < 3:
        return _item(
            rule_id,
            "Monitor fatigue and recovery",
            "Log set RPE and session energy/sleep consistently before making a volume cap recommendation.",
            "Fatigue assessment requires at least three sessions and three RPE-observed sets.",
            "insufficient_data",
            evidence={
                "sessions": len(workouts), "sets": set_count, "rpe_observed_sets": rpe_known,
                "minimum_sessions": 3, "minimum_rpe_sets": 3,
            },
        )
    if fatigue_signals >= 2:
        return _item(
            rule_id,
            "Reduce repeated high-fatigue sessions",
            "Cap accessory volume or reduce effort on the next session; keep quality work and reassess recovery.",
            f"{fatigue_signals} sessions combined very high set RPE with logged low energy/sleep or had average set RPE of at least 9.",
            "actionable",
            evidence={
                "fatigue_signals": fatigue_signals,
                "low_recovery_sessions": low_recovery_sessions,
                "rpe_observed_sets": rpe_known,
            },
        )
    return _item(
        rule_id,
        "No repeated fatigue spike detected",
        "Keep monitoring effort and recovery; current logged signals do not support reducing volume solely for fatigue.",
        f"Only {fatigue_signals} sessions met the high-fatigue rule; two are required to flag a repeated pattern.",
        "clear",
        evidence={"fatigue_signals": fatigue_signals, "low_recovery_sessions": low_recovery_sessions},
    )


def _hypertrophy_volume_items(
    goal: str,
    workouts: list[WorkoutSession],
    entries: list,
    days: int,
    profile: Any,
) -> tuple[list[TrainingRecommendation], list[TrainingRecommendation]]:
    eligible_sets = [row for _, _, sets in entries for row in sets]
    eligible_rpe_count = sum(rpe is not None for _, _, _, rpe in eligible_sets)
    known_ratio = eligible_rpe_count / len(eligible_sets) if eligible_sets else 0.0
    targets = [str(value).casefold() for value in (_read(profile, "preferred_muscle_groups", []) or [])]
    if not targets:
        targets = sorted({entry.muscle_group.casefold() for _, entry, _ in entries})
    avoid_groups = {str(value).casefold() for value in (_read(profile, "avoid_muscle_groups", []) or [])}
    targets = [group for group in targets if group in MUSCLE_GROUPS and group not in avoid_groups]
    if len(workouts) < 3 or not targets or known_ratio < 0.5:
        reason = (
            "Hard-set estimates require at least three sessions, a target muscle group, and RPE on at least half of logged sets."
        )
        return (
            [_item(
                f"{goal}_weekly_hard_sets", "Assess target-muscle hard sets",
                "Record RPE on working sets and continue logging target-muscle sessions before setting volume targets.",
                reason, "insufficient_data",
                evidence={"sessions": len(workouts), "rpe_coverage": round(known_ratio, 2), "target_groups": targets},
            )],
            [],
        )

    weeks = max(days / 7, 1)
    experience = _read(profile, "experience_level")
    min_hard_sets = {"beginner": 6, "intermediate": 8, "advanced": 10}.get(experience, 8)
    max_hard_sets = {"beginner": 16, "intermediate": 20, "advanced": 24}.get(experience, 20)
    do_items = []
    dont_items = []
    for group in targets:
        hard_sets = sum(
            1
            for _, entry, sets in entries
            if entry.muscle_group.casefold() == group
            for _, _, workout_set, rpe in sets
            if rpe is not None and rpe >= 7 and workout_set.reps > 0
        )
        weekly_hard_sets = hard_sets / weeks
        group_entries = [entry for _, entry, _ in entries if entry.muscle_group.casefold() == group]
        has_compound = any(_compound(entry.exercise) for entry in group_entries)
        has_accessory = any(not _compound(entry.exercise) for entry in group_entries)
        if weekly_hard_sets < min_hard_sets:
            do_items.append(_item(
                f"{goal}_weekly_hard_sets", f"Build {group} stimulus",
                f"Add a small amount of quality working-set volume for {group}, using available equipment and recovery as constraints.",
                f"Only {weekly_hard_sets:.1f} RPE-confirmed hard sets per week were logged for this target group; the review band starts at {min_hard_sets} for {experience or 'unspecified'} experience.",
                "actionable", muscle_group=group,
                evidence={"hard_sets": hard_sets, "weeks": round(weeks, 1), "hard_sets_per_week": round(weekly_hard_sets, 1), "rpe_coverage": round(known_ratio, 2)},
            ))
        else:
            do_items.append(_item(
                f"{goal}_weekly_hard_sets", f"Progress {group} with quality sets",
                f"Maintain the logged {group} stimulus and progress reps or load gradually when recovery allows.",
                f"The log contains {weekly_hard_sets:.1f} RPE-confirmed hard sets per week for {group}.",
                "actionable", muscle_group=group,
                evidence={"hard_sets": hard_sets, "weeks": round(weeks, 1), "hard_sets_per_week": round(weekly_hard_sets, 1), "rpe_coverage": round(known_ratio, 2)},
            ))
        if weekly_hard_sets > max_hard_sets:
            dont_items.append(_item(
                f"{goal}_volume_cap", f"Cap {group} volume",
                f"Do not add more {group} sets until the current workload is producing quality reps and recovery is stable.",
                f"The log contains {weekly_hard_sets:.1f} hard sets per week, above the {max_hard_sets}-set review threshold for {experience or 'unspecified'} experience.",
                "actionable", muscle_group=group,
                evidence={"hard_sets_per_week": round(weekly_hard_sets, 1), "threshold": max_hard_sets, "experience_level": experience},
            ))
        if group_entries and has_compound != has_accessory:
            missing = "accessory" if has_compound else "compound"
            do_items.append(_item(
                f"{goal}_exercise_coverage", f"Balance {group} exercise coverage",
                f"Consider adding an allowed {missing} movement for {group} if it fits your equipment and preferences.",
                f"Logged {group} entries include {'compound' if has_compound else 'accessory'} work but not both categories.",
                "actionable", muscle_group=group,
                evidence={"compound_entries": sum(_compound(entry.exercise) for entry in group_entries), "accessory_entries": sum(not _compound(entry.exercise) for entry in group_entries)},
            ))
    return do_items, dont_items


def _frequency_items(goal: str, workouts: list[WorkoutSession], days: int, profile: Any):
    target_days = _read(profile, "weekly_training_days")
    if days < 28 or len(workouts) < 4:
        item = _item(
            f"{goal}_frequency", "Assess training consistency",
            "Continue logging sessions over at least four weeks before classifying weekly frequency.",
            "Frequency consistency requires a 28-day window and at least four logged sessions.",
            "insufficient_data",
            evidence={"days": days, "sessions": len(workouts), "minimum_days": 28, "minimum_sessions": 4},
        )
        return item, None
    observed_per_week = len(workouts) / (days / 7)
    if target_days:
        ratio = observed_per_week / target_days
        if ratio < 0.6:
            do = _item(
                f"{goal}_frequency", "Stabilize weekly frequency",
                f"Aim for a sustainable schedule closer to your stated {target_days} days per week.",
                f"Observed frequency was {observed_per_week:.1f} sessions per week ({ratio:.0%} of your stated target).",
                "actionable", evidence={"sessions_per_week": round(observed_per_week, 1), "target_days": target_days},
            )
            dont = _item(
                f"{goal}_frequency_drop", "Avoid compensating with one oversized session",
                "Do not pack missed sessions into a single high-fatigue workout.",
                "Logged frequency is substantially below the profile target.",
                "actionable", evidence={"sessions_per_week": round(observed_per_week, 1), "target_days": target_days},
            )
            return do, dont
    do = _item(
        f"{goal}_frequency", "Keep frequency consistent",
        "Maintain the observed sustainable weekly training rhythm.",
        f"Observed frequency is {observed_per_week:.1f} sessions per week across {days} days.",
        "actionable", evidence={"sessions_per_week": round(observed_per_week, 1), "target_days": target_days},
    )
    return do, None


def _frequency_variability_item(
    goal: str, workouts: list[WorkoutSession], days: int
) -> TrainingRecommendation | None:
    if days < 28 or len(workouts) < 4:
        return None
    week_count = max(4, (days + 6) // 7)
    now = datetime.now(timezone.utc)
    weekly_counts = [0] * week_count
    for workout in workouts:
        started_at = workout.started_at
        if started_at.tzinfo is None:
            started_at = started_at.replace(tzinfo=timezone.utc)
        age_days = max(0, (now - started_at).days)
        bucket = min(age_days // 7, week_count - 1)
        weekly_counts[bucket] += 1
    mean = sum(weekly_counts) / week_count
    if mean == 0:
        return None
    variance = sum((count - mean) ** 2 for count in weekly_counts) / week_count
    coefficient = (variance ** 0.5) / mean
    active_weeks = sum(count > 0 for count in weekly_counts)
    status = "actionable" if coefficient >= 0.75 or active_weeks < 3 else "clear"
    if status == "actionable":
        action = "Distribute sessions more evenly across the week; avoid clustering missed sessions into high-fatigue bursts."
        reason = f"Sessions appeared in {active_weeks} of {week_count} weeks, with a weekly-frequency coefficient of variation of {coefficient:.2f}."
    else:
        action = "Keep the current reasonably even weekly rhythm."
        reason = f"Sessions appeared in {active_weeks} of {week_count} weeks, with a weekly-frequency coefficient of variation of {coefficient:.2f}."
    return _item(
        f"{goal}_frequency_variability",
        "Review week-to-week consistency",
        action,
        reason,
        status,
        evidence={"active_weeks": active_weeks, "weeks_in_window": week_count, "frequency_cv": round(coefficient, 2)},
    )


def _strength_volume_item(
    workouts: list[WorkoutSession],
    entries: list,
    days: int,
) -> TrainingRecommendation:
    rule_id = "strength_compound_volume"
    eligible_sets = [row for _, _, sets in entries for row in sets]
    eligible_rpe_count = sum(rpe is not None for _, _, _, rpe in eligible_sets)
    rpe_coverage = eligible_rpe_count / len(eligible_sets) if eligible_sets else 0.0
    if len(workouts) < 3 or rpe_coverage < 0.5:
        return _item(
            rule_id,
            "Review compound volume",
            "Log RPE consistently across compound sets before setting a fatigue-volume cap.",
            "This rule requires at least three sessions and RPE on half of logged sets.",
            "insufficient_data",
            evidence={"sessions": len(workouts), "rpe_coverage": round(rpe_coverage, 2)},
        )
    weeks = max(days / 7, 1)
    compound_hard_sets = sum(
        1
        for _, entry, sets in entries
        if _compound(entry.exercise)
        for _, _, workout_set, rpe in sets
        if rpe is not None and rpe >= 7 and workout_set.reps > 0
    )
    sets_per_week = compound_hard_sets / weeks
    if sets_per_week > 15:
        status = "actionable"
        title = "Cap high compound volume"
        action = "Do not add more compound sets until quality, performance, and recovery remain stable."
        reason = f"The log contains {sets_per_week:.1f} RPE-confirmed compound hard sets per week, above the 15-set review threshold."
    else:
        status = "clear"
        title = "No compound-volume cap indicated"
        action = "Keep compound volume stable and add sets only when performance and recovery support it."
        reason = f"The log contains {sets_per_week:.1f} RPE-confirmed compound hard sets per week, not above the 15-set review threshold."
    return _item(
        rule_id,
        title,
        action,
        reason,
        status,
        evidence={
            "compound_hard_sets": compound_hard_sets,
            "hard_sets_per_week": round(sets_per_week, 1),
            "threshold": 15,
        },
    )



PLAN_EXERCISES = (
    {"name": "Barbell Back Squat", "muscle": "legs", "equipment": "barbell", "terms": ("squat", "knee")},
    {"name": "Goblet Squat", "muscle": "legs", "equipment": "dumbbells", "terms": ("squat", "knee")},
    {"name": "Leg Press", "muscle": "legs", "equipment": "machines", "terms": ("squat", "knee")},
    {"name": "Romanian Deadlift", "muscle": "legs", "equipment": "barbell", "terms": ("deadlift", "back", "lower back")},
    {"name": "Dumbbell Romanian Deadlift", "muscle": "legs", "equipment": "dumbbells", "terms": ("deadlift", "back", "lower back")},
    {"name": "Barbell Bench Press", "muscle": "chest", "equipment": "barbell", "terms": ("bench", "press", "chest", "shoulder")},
    {"name": "Dumbbell Bench Press", "muscle": "chest", "equipment": "dumbbells", "terms": ("bench", "press", "chest", "shoulder")},
    {"name": "Push-Up", "muscle": "chest", "equipment": "bodyweight", "terms": ("push", "chest", "shoulder", "wrist")},
    {"name": "Barbell Row", "muscle": "back", "equipment": "barbell", "terms": ("row", "back", "lower back")},
    {"name": "One-Arm Dumbbell Row", "muscle": "back", "equipment": "dumbbells", "terms": ("row", "back", "shoulder")},
    {"name": "Lat Pulldown", "muscle": "back", "equipment": "machines", "terms": ("pulldown", "shoulder", "back")},
    {"name": "Cable Row", "muscle": "back", "equipment": "cables", "terms": ("row", "back", "shoulder")},
    {"name": "Overhead Press", "muscle": "shoulders", "equipment": "barbell", "terms": ("press", "overhead", "shoulder")},
    {"name": "Dumbbell Shoulder Press", "muscle": "shoulders", "equipment": "dumbbells", "terms": ("press", "overhead", "shoulder")},
    {"name": "Lateral Raise", "muscle": "shoulders", "equipment": "dumbbells", "terms": ("shoulder", "raise")},
    {"name": "Cable Biceps Curl", "muscle": "arms", "equipment": "cables", "terms": ("elbow", "curl")},
    {"name": "Dumbbell Curl", "muscle": "arms", "equipment": "dumbbells", "terms": ("elbow", "curl")},
    {"name": "Plank", "muscle": "core", "equipment": "bodyweight", "terms": ("core", "back", "lower back")},
    {"name": "Cable Crunch", "muscle": "core", "equipment": "cables", "terms": ("core", "crunch")},
    {"name": "Pull-Up", "muscle": "back", "equipment": "bodyweight", "terms": ("pull", "shoulder", "elbow")},
)


def _equipment_aliases(profile: Any) -> set[str]:
    raw = {_normalize(str(value)) for value in (_read(profile, "available_equipment", []) or [])}
    aliases: set[str] = set()
    for value in raw:
        if value in {"barbell", "barbells", "full gym", "home gym"}:
            aliases.update({"barbell", "bodyweight"})
        if value in {"dumbbell", "dumbbells", "full gym", "home gym"}:
            aliases.update({"dumbbells", "bodyweight"})
        if value in {"cable", "cables", "cable machine", "full gym", "machines", "machine"}:
            aliases.update({"cables", "machines", "bodyweight"})
        if value in {"machine", "machines", "full gym", "home gym", "smith machine", "leg press"}:
            aliases.update({"machines", "bodyweight"})
        if value in {"bodyweight", "bodyweight only", "pull-up bar", "home gym", "bands", "kettlebells", "kettlebell"}:
            aliases.add("bodyweight")
        if value in {"bands", "resistance bands"}:
            aliases.add("bodyweight")
        if value in {"kettlebells", "kettlebell"}:
            aliases.add("dumbbells")
    if not aliases:
        aliases.add("bodyweight")
    return aliases


def _normalize(value: str) -> str:
    return " ".join(value.strip().casefold().replace("-", " ").replace("_", " ").split())


def _injury_blocks(profile: Any) -> set[str]:
    notes = _normalize(str(_read(profile, "injury_notes", "") or ""))
    blocks: set[str] = set()
    for keyword, blocked in (
        ("knee", ("squat", "knee")), ("lower back", ("back", "deadlift", "row")),
        ("back", ("back", "deadlift", "row")), ("shoulder", ("press", "shoulder", "pull")),
        ("wrist", ("bench", "press", "wrist")), ("elbow", ("elbow", "curl", "pull")),
        ("neck", ("overhead", "neck")),
    ):
        if keyword in notes:
            blocks.update(blocked)
    return blocks


def _plan_exercises(profile: Any, muscle: str) -> list[WorkoutPlanExercise]:
    equipment = _equipment_aliases(profile)
    avoided_groups = {_normalize(str(value)) for value in (_read(profile, "avoid_muscle_groups", []) or [])}
    avoided_exercises = {_normalize(str(value)) for value in (_read(profile, "avoid_exercises", []) or [])}
    injury_blocks = _injury_blocks(profile)
    goal = _read(profile, "goal")
    experience = _read(profile, "experience_level")

    if muscle in avoided_groups:
        return []

    matches = []
    for item in PLAN_EXERCISES:
        name = _normalize(item["name"])
        if item["muscle"] != muscle or item["equipment"] not in equipment:
            continue
        if name in avoided_exercises or any(value in avoided_exercises for value in (name,)):
            continue
        if any(term in injury_blocks for term in item["terms"]):
            continue
        if goal == "fat_loss" and item["equipment"] == "bodyweight" and muscle in {"legs", "back"}:
            continue
        matches.append(item)

    if not matches:
        fallback = next((item for item in PLAN_EXERCISES if item["muscle"] == muscle and item["equipment"] == "bodyweight" and not any(term in injury_blocks for term in item["terms"])), None)
        if fallback:
            matches = [fallback]

    rep_range, sets, rest, rpe = {
        "hypertrophy": ("8-12", 3, 75, "RPE 7-8"),
        "fat_loss": ("10-15", 3, 60, "RPE 7"),
        "recomp": ("8-12", 3, 75, "RPE 7-8"),
        "strength": ("3-5", 4 if experience == "advanced" else 3, 150, "RPE 7-8"),
    }.get(goal, ("8-12", 3, 75, "RPE 7"))

    return [WorkoutPlanExercise(
        name=item["name"], muscle_group=item["muscle"], sets=sets,
        rep_range=rep_range, rest_seconds=rest, rpe=rpe,
        progression="When every set reaches the top of the rep range with consistent form, add the smallest available load next time.",
    ) for item in matches[:2]]


def _build_workout_plan(profile: Any, workouts: list[WorkoutSession]) -> WorkoutPlan | None:
    goal = _read(profile, "goal")
    if not goal:
        return None

    days = int(_read(profile, "weekly_training_days") or (3 if _read(profile, "experience_level") == "beginner" else 4))
    days = min(7, max(1, days))
    experience = _read(profile, "experience_level")
    session_duration = int(_read(profile, "session_duration_min") or 60)
    session_duration = min(300, max(15, session_duration))

    duration_weeks = 12 if experience in {"intermediate", "advanced"} or len(workouts) >= 3 else 3
    if goal == "strength" and experience == "beginner":
        duration_weeks = 12

    training_style = _normalize(str(_read(profile, "training_style") or ""))

    if training_style == "push_pull_legs" and days >= 3:
        template = [("Push", ["chest", "shoulders", "arms"]), ("Pull", ["back", "shoulders", "arms"]), ("Legs", ["legs", "core"])]
        weekly_focus = [template[index % len(template)] for index in range(days)]
    elif training_style == "upper_lower" and days >= 2:
        template = [("Upper", ["chest", "back", "shoulders", "arms"]), ("Lower", ["legs", "core"])]
        weekly_focus = [template[index % len(template)] for index in range(days)]
    elif training_style == "circuit":
        weekly_focus = [("Full body circuit", ["full_body", "legs", "chest", "back", "core"])] * days
    elif days <= 2:
        weekly_focus = [("Full body", ["chest", "back", "legs", "core"])] * days
    elif days == 3:
        weekly_focus = [("Full body A", ["chest", "back", "legs", "core"]), ("Full body B", ["legs", "shoulders", "arms", "core"]), ("Full body C", ["back", "chest", "legs", "arms"])]
    elif days == 4:
        weekly_focus = [("Upper", ["chest", "back", "shoulders", "arms"]), ("Lower", ["legs", "core"]), ("Upper", ["back", "chest", "shoulders", "arms"]), ("Lower", ["legs", "core"])]
    elif days == 5:
        weekly_focus = [("Push", ["chest", "shoulders", "arms"]), ("Pull", ["back", "shoulders", "arms"]), ("Legs", ["legs", "core"]), ("Upper", ["chest", "back", "shoulders"]), ("Full body", ["legs", "chest", "back", "core"])]
    elif days == 6:
        weekly_focus = [("Push", ["chest", "shoulders", "arms"]), ("Pull", ["back", "shoulders", "arms"]), ("Legs", ["legs", "core"]), ("Push", ["chest", "shoulders", "arms"]), ("Pull", ["back", "shoulders", "arms"]), ("Legs", ["legs", "core"])]
    else:
        weekly_focus = [("Full body", ["chest", "back", "legs", "core"])] * 7

    preferred = {_normalize(str(value)) for value in (_read(profile, "preferred_muscle_groups", []) or [])}
    schedule: list[WorkoutPlanDay] = []
    for day_number, (label, groups) in enumerate(weekly_focus[:days], start=1):
        if preferred:
            groups = list(dict.fromkeys([*groups, *[value for value in preferred if value not in groups]]))
        exercises: list[WorkoutPlanExercise] = []
        for muscle in groups:
            if len(exercises) >= (4 if session_duration >= 45 else 3):
                break
            exercises.extend(_plan_exercises(profile, muscle))
        schedule.append(WorkoutPlanDay(
            day=day_number,
            label=f"Day {day_number}: {label}",
            focus=label,
            duration_minutes=session_duration,
            exercises=exercises[: (5 if session_duration >= 60 else 4)],
        ))

    titles = {
        "hypertrophy": "Hypertrophy Progression Block",
        "fat_loss": "Fat Loss Strength and Conditioning Block",
        "recomp": "Body Recomposition Training Block",
        "strength": "Strength Progression Block",
    }
    progression = (
        "Increase load or completed reps only after all working sets meet the listed rep range and RPE with stable technique."
        if goal != "fat_loss"
        else "Preserve compound strength, add steps or low-impact conditioning as separate work, and avoid aggressive volume jumps."
    )
    notes = [
        f"This is a {duration_weeks}-week base block based on {days} training days and {session_duration}-minute sessions.",
        "Rest 1-2 minutes for accessory work and 2-3 minutes for compound lifts unless the listed exercise guidance specifies otherwise.",
        "Record sets, reps, load, RPE, and recovery after every session; do not progress through pain.",
    ]
    if workouts:
        names = {str(entry.exercise).casefold() for session in workouts for entry in session.entries}
        preserved = [exercise.name for day in schedule for exercise in day.exercises if exercise.name.casefold() in names]
        if preserved:
            notes.append("Preserved recent exercises: " + ", ".join(dict.fromkeys(preserved)) + ".")

    injury_notes = str(_read(profile, "injury_notes", "") or "").strip()
    if injury_notes:
        notes.insert(0, "Movements matching the free-text injury limitation were excluded; obtain clinical clearance for injury-specific choices.")

    return WorkoutPlan(
        title=titles[goal], duration_weeks=duration_weeks,
        overall_status="actionable", schedule=schedule,
        coaching_notes=notes, progression_rule=progression,
    )


def _injury_cautions(profile: Any) -> tuple[list[TrainingRecommendation], list[TrainingRecommendation]]:
    """Safety notes added alongside (not instead of) data-driven recommendations."""
    injury_notes = str(_read(profile, "injury_notes", "") or "").strip()
    if not injury_notes:
        return [], []
    return (
        [_item(
            "injury_limitations",
            "Respect your movement limitations",
            "Train only movements and ranges of motion you have been cleared to perform; skip or swap any recommended exercise that aggravates your noted limitation.",
            "Your profile includes injury or movement-limitation notes, which the evaluator cannot map to medical exercise clearance.",
            "caution",
        )],
        [_item(
            "injury_exercise_safety",
            "Don't let automated advice override clinical guidance",
            "Do not use these recommendations to override a clinician's restrictions or to continue movements that worsen symptoms.",
            "Free-text limitations are not interpreted as a diagnosis; the plan only excludes movements matching common keywords.",
            "caution",
        )],
    )


def build_goal_recommendations(
    profile: Any,
    workouts: list[WorkoutSession],
    days: int = 56,
) -> GoalRecommendationsResponse:
    goal = _read(profile, "goal")
    entries, set_rows, exercise_sessions, rpe_known, low_recovery, fatigue_signals = _collect_history(workouts, profile)
    base = {
        "goal": goal,
        "lookback_days": days,
        "generated_at": datetime.now(timezone.utc),
        "sessions_analyzed": len(workouts),
        "sets_analyzed": len(set_rows),
        "profile_context": _profile_context(profile),
    }
    if not goal:
        return GoalRecommendationsResponse(
            **base,
            overall_status="profile_incomplete",
            do=[_item("profile_goal", "Choose a primary goal", "Set hypertrophy, fat loss, recomp, or strength on your profile to receive goal-aligned actions.", "No active goal is stored for this user.", "profile_incomplete")],
            dont=[_item("profile_goal", "Avoid goal-specific changes for now", "Do not infer a goal or prescribe goal-specific volume from history alone.", "The user has not selected an active goal.", "profile_incomplete")],
            plan=None,
        )

    caution_do, caution_dont = _injury_cautions(profile)

    if len(workouts) < 3:
        age_do, age_dont = _age_guidance(_read(profile, "age"))
        return GoalRecommendationsResponse(
            **base,
            overall_status="insufficient_data",
            do=[_item(f"{goal}_history", "Build a usable training baseline", "Log at least three sessions, including exercises, sets, reps, loads, and RPE where possible.", "Fewer than three sessions are available in the requested lookback; no trend or volume target is inferred.", "insufficient_data", evidence={"sessions": len(workouts), "minimum_sessions": 3}), *age_do, *caution_do],
            dont=[_item(f"{goal}_history_guard", "Avoid history-based progression claims", "Do not make goal-specific load or volume changes from this small sample.", "The minimum three-session baseline has not been met.", "insufficient_data", evidence={"sessions": len(workouts), "minimum_sessions": 3}), *age_dont, *caution_dont],
            plan=_build_workout_plan(profile, workouts),
        )

    do_items: list[TrainingRecommendation] = []
    dont_items: list[TrainingRecommendation] = []
    fatigue = _fatigue_recommendation(goal, workouts, len(set_rows), rpe_known, low_recovery, fatigue_signals)

    if goal == "hypertrophy":
        progression, progression_dont = _progression_recommendations(
            goal, workouts, exercise_sessions, compounds_only=False
        )
        do_items.append(progression)
        dont_items.append(progression_dont)
        plateau_percent = progression.evidence.get("estimated_1rm_change_percent")
        if progression.status == "actionable" and plateau_percent is not None and abs(plateau_percent) <= 2:
            dont_items.append(_item(
                "hypertrophy_stagnation",
                "Review a flat repeated-lift trend",
                "Do not repeat the same stimulus indefinitely; consider a small, measurable change to reps, load, or set volume after checking technique and recovery.",
                f"The repeated-session estimated 1RM trend changed by only {plateau_percent:+.1f}%.",
                "actionable",
                exercise=progression.exercise,
                evidence={"estimated_1rm_change_percent": plateau_percent, "sessions": progression.evidence.get("sessions")},
            ))
        volume_do, volume_dont = _hypertrophy_volume_items(
            goal, workouts, entries, days, profile
        )
        do_items.extend(volume_do)
        dont_items.extend(volume_dont)
        frequency, frequency_dont = _frequency_items(goal, workouts, days, profile)
        do_items.append(frequency)
        if frequency_dont:
            dont_items.append(frequency_dont)
    elif goal == "fat_loss":
        progression, progression_dont = _progression_recommendations(
            goal, workouts, exercise_sessions, compounds_only=True
        )
        progression.rule_id = "fat_loss_strength_retention"
        progression.title = "Retain strength on logged compound lifts"
        progression.action = progression.action.replace("Keep ", "Keep strength on ") if progression.status == "actionable" else progression.action
        progression_dont.rule_id = "fat_loss_strength_retention"
        do_items.append(progression)
        dont_items.append(progression_dont)
        frequency, frequency_dont = _frequency_items(goal, workouts, days, profile)
        do_items.append(frequency)
        if frequency_dont:
            dont_items.append(frequency_dont)
        variability = _frequency_variability_item(goal, workouts, days)
        if variability:
            dont_items.append(variability)
    elif goal == "recomp":
        frequency, frequency_dont = _frequency_items(goal, workouts, days, profile)
        do_items.append(frequency)
        if frequency_dont:
            dont_items.append(frequency_dont)
        variability = _frequency_variability_item(goal, workouts, days)
        if variability:
            dont_items.append(variability)
        volume_do, volume_dont = _hypertrophy_volume_items(
            goal, workouts, entries, days, profile
        )
        do_items.extend(volume_do)
        dont_items.extend(volume_dont)
    else:
        progression, progression_dont = _progression_recommendations(
            goal, workouts, exercise_sessions, compounds_only=True
        )
        progression.title = "Progress primary compound lifts"
        do_items.append(progression)
        dont_items.append(progression_dont)
        dont_items.append(_strength_volume_item(workouts, entries, days))
        frequency, frequency_dont = _frequency_items(goal, workouts, days, profile)
        do_items.append(frequency)
        if frequency_dont:
            dont_items.append(frequency_dont)

    dont_items.append(fatigue)
    age = _read(profile, "age")
    age_do, age_dont = _age_guidance(age)
    do_items.extend(age_do)
    dont_items.extend(age_dont)

    session_duration = _read(profile, "session_duration_min")
    if session_duration is not None:
        for item in do_items:
            if item.status == "actionable":
                item.action = (
                    f"{item.action} Keep the session within your {session_duration}-minute limit; "
                    "reduce lower-priority work rather than extending it."
                )
    # Safety cautions go after the data-driven items and never drive overall_status.
    do_items.extend(caution_do)
    dont_items.extend(caution_dont)
    statuses = [item.status for item in do_items + dont_items]
    overall_status = (
        "actionable"
        if "actionable" in statuses
        else "insufficient_data"
        if "insufficient_data" in statuses
        else "clear"
    )
    return GoalRecommendationsResponse(
        **base,
        overall_status=overall_status,
        do=do_items,
        dont=dont_items,
        plan=_build_workout_plan(profile, workouts),
    )