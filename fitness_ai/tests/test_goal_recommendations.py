from __future__ import annotations

from datetime import datetime, timedelta, timezone
from uuid import UUID

import pytest
from fastapi.testclient import TestClient

from src.api.middleware.auth import get_current_user, get_supabase_user
from src.core.services.goal_recommendations import build_goal_recommendations
from src.data.database import get_db
from src.data.models.fitness import WorkoutLog, WorkoutSession, WorkoutSet
from src.data.models.training_profile import UserTrainingProfile
from src.main import app


class ProfileResult:
    def __init__(self, value):
        self.value = value

    def scalar_one_or_none(self):
        return self.value


class ProfileDatabase:
    def __init__(self):
        self.profile = None
        self.last_query = None

    async def execute(self, query):
        self.last_query = query
        return ProfileResult(self.profile)

    def add(self, profile):
        self.profile = profile

    async def commit(self):
        return None

    async def rollback(self):
        return None


def call_with_test_profile(user_id: str, database: ProfileDatabase, method: str, path: str, **kwargs):
    app.dependency_overrides[get_supabase_user] = lambda: {
        "id": user_id,
        "email": "athlete@example.com",
        "user_metadata": {"name": "Athlete"},
    }
    app.dependency_overrides[get_db] = lambda: database
    try:
        return getattr(TestClient(app), method)(path, **kwargs)
    finally:
        app.dependency_overrides.pop(get_supabase_user, None)
        app.dependency_overrides.pop(get_db, None)


def test_profile_get_returns_safe_defaults_and_scopes_query_to_user():
    user_id = "c3a2f12d-448f-4a37-9e56-93a34852f2e1"
    database = ProfileDatabase()

    response = call_with_test_profile(user_id, database, "get", "/api/v1/auth/profile")

    assert response.status_code == 200
    assert response.json()["goal"] is None
    assert response.json()["age"] is None
    assert response.json()["biological_sex"] is None
    assert response.json()["height_cm"] is None
    assert response.json()["weekly_training_days"] is None
    assert response.json()["training_style"] is None
    assert response.json()["session_duration_min"] is None
    assert response.json()["injury_notes"] is None
    assert response.json()["available_equipment"] == []
    assert response.json()["unit_system"] == "metric"
    assert UUID(user_id) in database.last_query.compile().params.values()


def test_profile_patch_persists_partial_preferences():
    user_id = "c3a2f12d-448f-4a37-9e56-93a34852f2e1"
    database = ProfileDatabase()

    response = call_with_test_profile(
        user_id,
        database,
        "patch",
        "/api/v1/auth/profile",
        json={
            "goal": "hypertrophy",
            "age": 34,
            "biological_sex": "female",
            "height_cm": 170,
            "weekly_training_days": 4,
            "experience_level": "intermediate",
            "training_style": "upper_lower",
            "session_duration_min": 60,
            "available_equipment": [" Barbell ", "dumbbells", "barbell"],
            "preferred_muscle_groups": ["chest", "back"],
            "bodyweight_kg": 75.5,
            "unit_system": "imperial",
            "injury_notes": "Avoid painful overhead positions",
        },
    )

    assert response.status_code == 200
    assert response.json()["goal"] == "hypertrophy"
    assert response.json()["age"] == 34
    assert response.json()["biological_sex"] == "female"
    assert response.json()["height_cm"] == 170
    assert response.json()["weekly_training_days"] == 4
    assert response.json()["experience_level"] == "intermediate"
    assert response.json()["training_style"] == "upper_lower"
    assert response.json()["session_duration_min"] == 60
    assert response.json()["available_equipment"] == ["barbell", "dumbbells"]
    assert response.json()["preferred_muscle_groups"] == ["chest", "back"]
    assert response.json()["bodyweight_kg"] == 75.5
    assert response.json()["unit_system"] == "imperial"
    assert response.json()["injury_notes"] == "Avoid painful overhead positions"
    assert database.profile.user_id == UUID(user_id)
    read_response = call_with_test_profile(user_id, database, "get", "/api/v1/auth/profile")
    assert read_response.status_code == 200
    assert read_response.json()["goal"] == "hypertrophy"
    assert read_response.json()["age"] == 34
    assert read_response.json()["biological_sex"] == "female"
    assert read_response.json()["height_cm"] == 170
    assert read_response.json()["training_style"] == "upper_lower"
    assert read_response.json()["session_duration_min"] == 60
    assert read_response.json()["bodyweight_kg"] == 75.5
    assert read_response.json()["unit_system"] == "imperial"
    assert read_response.json()["injury_notes"] == "Avoid painful overhead positions"
    reset_response = call_with_test_profile(
        user_id,
        database,
        "patch",
        "/api/v1/auth/profile",
        json={"unit_system": None},
    )
    assert reset_response.status_code == 200
    assert reset_response.json()["unit_system"] == "metric"
    assert reset_response.json()["goal"] == "hypertrophy"


@pytest.mark.parametrize(
    "payload",
    [
        {"goal": "bulk"},
        {"age": 12},
        {"age": 121},
        {"biological_sex": "unknown"},
        {"height_cm": 49},
        {"height_cm": 301},
        {"weekly_training_days": 8},
        {"experience_level": "expert"},
        {"training_style": "bro_split"},
        {"session_duration_min": 14},
        {"session_duration_min": 301},
        {"bodyweight_kg": 500},
        {"username": " "},
        {"username": "A"},
        {"username": "x" * 51},
        {"unexpected": True},
    ],
)
def test_profile_patch_rejects_invalid_values(payload):
    response = call_with_test_profile(
        "c3a2f12d-448f-4a37-9e56-93a34852f2e1",
        ProfileDatabase(),
        "patch",
        "/api/v1/auth/profile",
        json=payload,
    )

    assert response.status_code == 422


def test_profile_patch_accepts_profile_field_aliases():
    response = call_with_test_profile(
        "c3a2f12d-448f-4a37-9e56-93a34852f2e1",
        ProfileDatabase(),
        "patch",
        "/api/v1/auth/profile",
        json={
            "sex": "prefer_not_to_say",
            "preferred_split": "push_pull_legs",
            "limitations": "Avoid painful knee flexion",
        },
    )

    assert response.status_code == 200
    assert response.json()["biological_sex"] == "prefer_not_to_say"
    assert response.json()["training_style"] == "push_pull_legs"
    assert response.json()["injury_notes"] == "Avoid painful knee flexion"


def make_history(days=(4, 10, 18, 27, 38, 49), *, load_increment=1, sets_per_entry=2):
    user_id = UUID("c3a2f12d-448f-4a37-9e56-93a34852f2e1")
    sessions = []
    for index, day in enumerate(days):
        workout = WorkoutSession(
            id=UUID(int=index + 1),
            user_id=user_id,
            started_at=datetime(2026, 11, 1, tzinfo=timezone.utc) - timedelta(days=day),
            mood=7,
            energy=7,
            sleep_quality=7,
            notes="",
            entries=[],
        )
        entry = WorkoutLog(
            id=index + 1,
            session_id=workout.id,
            user_id=user_id,
            exercise_id="ex-bench-press",
            exercise="Bench Press",
            exercise_type="strength",
            muscle_group="chest",
            sets_count=sets_per_entry,
            total_reps=sets_per_entry * 5,
            rpe=7.5,
            notes="",
            form_score=None,
            range_of_motion=None,
            device_data={},
            sets=[
                WorkoutSet(
                    id=UUID(int=(index + 1) * 10 + set_number),
                    log_id=index + 1,
                    user_id=user_id,
                    set_number=set_number,
                    reps=5,
                    weight_kg=70 + index * load_increment,
                    rpe=7.5,
                )
                for set_number in range(1, sets_per_entry + 1)
            ],
        )
        workout.entries.append(entry)
        sessions.append(workout)
    return sessions


@pytest.mark.parametrize(
    ("goal", "expected_rule"),
    [
        ("hypertrophy", "hypertrophy_progression"),
        ("fat_loss", "fat_loss_strength_retention"),
        ("recomp", "recomp_frequency"),
        ("strength", "strength_progression"),
    ],
)
def test_each_goal_returns_explainable_do_and_dont(goal, expected_rule):
    profile = {
        "goal": goal,
        "weekly_training_days": 3,
        "available_equipment": ["barbell"],
        "preferred_muscle_groups": ["chest"],
        "avoid_muscle_groups": [],
        "avoid_exercises": [],
    }

    result = build_goal_recommendations(profile, make_history(), days=56)

    assert result.goal == goal
    assert result.overall_status == "actionable"
    assert result.do and result.dont
    assert expected_rule in {item.rule_id for item in result.do}
    assert all(item.reason and item.status in {"actionable", "clear", "insufficient_data"} for item in result.do + result.dont)
    assert all(item.exercise is None or item.exercise == "Bench Press" for item in result.do + result.dont)


def test_recommendations_include_profile_context_and_derived_bmi():
    result = build_goal_recommendations(
        {
            "goal": "hypertrophy",
            "age": 34,
            "biological_sex": "female",
            "height_cm": 170,
            "bodyweight_kg": 68,
            "session_duration_min": 45,
            "available_equipment": ["barbell"],
            "avoid_exercises": [],
        },
        make_history(),
        days=56,
    )

    assert result.profile_context.bmi_kg_m2 == 23.5
    assert "not a diagnosis" in result.profile_context.bmi_note
    assert result.profile_context.biological_sex == "female"
    assert result.profile_context.session_duration_min == 45
    assert all(
        "45-minute limit" in item.action
        for item in result.do
        if item.status == "actionable"
    )


def test_age_under_18_gets_general_supervision_guidance_only():
    result = build_goal_recommendations(
        {
            "goal": "fat_loss",
            "age": 16,
            "height_cm": 165,
            "bodyweight_kg": 60,
            "available_equipment": ["barbell"],
            "avoid_exercises": [],
        },
        make_history(),
        days=56,
    )

    assert "under 18" in result.profile_context.bmi_note
    assert "age_appropriate_training" in {item.rule_id for item in result.do}
    assert "age_max_effort_guard" in {item.rule_id for item in result.dont}


def test_injury_notes_add_cautions_without_blanking_recommendations():
    profile = {
        "goal": "strength",
        "available_equipment": ["barbell"],
    }
    baseline = build_goal_recommendations(profile, make_history(), days=56)
    result = build_goal_recommendations(
        {**profile, "injury_notes": "Avoid overhead positions"},
        make_history(),
        days=56,
    )

    # Data-driven recommendations are preserved and come first.
    baseline_do = [item.rule_id for item in baseline.do]
    baseline_dont = [item.rule_id for item in baseline.dont]
    assert [item.rule_id for item in result.do][: len(baseline_do)] == baseline_do
    assert [item.rule_id for item in result.dont][: len(baseline_dont)] == baseline_dont
    # Cautions are appended, marked as cautions, and do not change the overall status.
    assert result.do[-1].rule_id == "injury_limitations"
    assert result.dont[-1].rule_id == "injury_exercise_safety"
    assert result.do[-1].status == result.dont[-1].status == "caution"
    assert result.overall_status == baseline.overall_status


def test_injury_cautions_do_not_mark_insufficient_history_actionable():
    result = build_goal_recommendations(
        {"goal": "strength", "injury_notes": "knee pain", "available_equipment": ["barbell"]},
        make_history(days=(5,)),
        days=56,
    )

    assert result.overall_status == "insufficient_data"
    assert result.do[0].status == "insufficient_data"
    assert result.do[-1].status == "caution"


def test_insufficient_history_returns_rule_status_without_fake_trends():
    result = build_goal_recommendations(
        {"goal": "strength", "available_equipment": [], "avoid_exercises": []},
        make_history(days=(5, 12)),
        days=56,
    )

    assert result.overall_status == "insufficient_data"
    assert result.sessions_analyzed == 2
    assert result.do[0].status == "insufficient_data"
    assert result.dont[0].status == "insufficient_data"
    assert "estimated_1rm_change_percent" not in result.do[0].evidence


def test_insufficient_history_still_includes_age_guidance():
    result = build_goal_recommendations(
        {"goal": "strength", "age": 16, "available_equipment": []},
        make_history(days=(5, 12)),
        days=56,
    )

    assert result.overall_status == "insufficient_data"
    assert "age_appropriate_training" in {item.rule_id for item in result.do}
    assert "age_max_effort_guard" in {item.rule_id for item in result.dont}


def test_equipment_and_exercise_exclusions_prevent_named_recommendations():
    result = build_goal_recommendations(
        {
            "goal": "strength",
            "available_equipment": ["machines"],
            "avoid_exercises": ["bench press"],
            "avoid_muscle_groups": [],
        },
        make_history(),
        days=56,
    )

    assert all(item.exercise is None for item in result.do + result.dont)


@pytest.mark.parametrize("goal", ["hypertrophy", "fat_loss", "recomp", "strength"])
def test_every_goal_generates_a_complete_structured_plan(goal):
    profile = {
        "goal": goal,
        "age": 32,
        "biological_sex": "male",
        "height_cm": 178,
        "bodyweight_kg": 82,
        "weekly_training_days": 4,
        "experience_level": "intermediate",
        "session_duration_min": 60,
        "training_style": "upper_lower",
        "available_equipment": ["barbell", "dumbbells", "cables", "machines"],
        "preferred_muscle_groups": ["chest", "back", "legs"],
        "avoid_muscle_groups": [],
        "avoid_exercises": [],
    }

    result = build_goal_recommendations(profile, make_history(), days=56)

    assert result.plan is not None
    assert result.plan.duration_weeks in {3, 12}
    assert result.plan.title
    assert len(result.plan.schedule) == 4
    assert all(day.exercises for day in result.plan.schedule)
    assert all(day.duration_minutes == 60 for day in result.plan.schedule)
    assert result.plan.progression_rule


def test_plan_respects_equipment_muscle_and_exercise_constraints():
    result = build_goal_recommendations(
        {
            "goal": "strength",
            "weekly_training_days": 3,
            "experience_level": "beginner",
            "session_duration_min": 45,
            "training_style": "push_pull_legs",
            "available_equipment": ["dumbbells", "bodyweight"],
            "avoid_muscle_groups": ["shoulders"],
            "avoid_exercises": ["push-up", "pull-up"],
        },
        [],
        days=56,
    )

    assert result.plan is not None
    assert len(result.plan.schedule) == 3
    names = {exercise.name.casefold() for day in result.plan.schedule for exercise in day.exercises}
    assert "barbell back squat" not in names
    assert "push-up" not in names
    assert "pull-up" not in names


def test_plan_excludes_injury_matching_movements():
    result = build_goal_recommendations(
        {
            "goal": "hypertrophy",
            "weekly_training_days": 3,
            "experience_level": "beginner",
            "session_duration_min": 60,
            "available_equipment": ["barbell", "dumbbells", "machines"],
            "injury_notes": "Left shoulder pain during overhead press",
        },
        [],
        days=56,
    )

    assert result.plan is not None
    names = {exercise.name.casefold() for day in result.plan.schedule for exercise in day.exercises}
    assert not any("overhead" in name or "shoulder press" in name for name in names)


def test_missing_goal_returns_profile_incomplete_with_no_plan():
    result = build_goal_recommendations(
        {"weekly_training_days": 3, "available_equipment": ["dumbbells"]},
        [],
        days=56,
    )

    assert result.overall_status == "profile_incomplete"
    assert result.plan is None


def test_empty_equipment_list_fails_closed_for_exercise_names():
    result = build_goal_recommendations(
        {"goal": "strength", "available_equipment": []},
        make_history(),
        days=56,
    )

    assert all(item.exercise is None for item in result.do + result.dont)
    assert all(item.status == "insufficient_data" for item in result.do if item.rule_id == "strength_progression")


def test_avoid_exercise_identifier_filters_matching_history():
    result = build_goal_recommendations(
        {
            "goal": "strength",
            "available_equipment": ["barbell"],
            "avoid_exercises": ["ex-bench-press"],
        },
        make_history(),
        days=56,
    )

    assert all(item.exercise is None for item in result.do + result.dont)


def test_hypertrophy_flags_a_flat_repeated_lift_trend():
    result = build_goal_recommendations(
        {"goal": "hypertrophy", "available_equipment": ["barbell"]},
        make_history(load_increment=0),
        days=56,
    )

    plateau = next(item for item in result.dont if item.rule_id == "hypertrophy_stagnation")
    assert plateau.status == "actionable"
    assert plateau.evidence["estimated_1rm_change_percent"] == 0


def test_recomp_flags_clustered_sessions_across_the_lookback():
    result = build_goal_recommendations(
        {"goal": "recomp", "weekly_training_days": 3},
        make_history(days=(2, 3, 4, 5, 45, 46)),
        days=56,
    )

    consistency = next(
        item for item in result.dont if item.rule_id == "recomp_frequency_variability"
    )
    assert consistency.status == "actionable"
    assert consistency.evidence["active_weeks"] < 3


def test_fat_loss_flags_clustered_sessions_without_steady_frequency():
    result = build_goal_recommendations(
        {"goal": "fat_loss"},
        make_history(days=(2, 3, 4, 5, 45, 46)),
        days=56,
    )

    consistency = next(
        item for item in result.dont if item.rule_id == "fat_loss_frequency_variability"
    )
    assert consistency.status == "actionable"


def test_strength_flags_high_rpe_compound_volume_bloat():
    result = build_goal_recommendations(
        {"goal": "strength", "available_equipment": ["barbell"]},
        make_history(sets_per_entry=24),
        days=56,
    )

    volume_rule = next(item for item in result.dont if item.rule_id == "strength_compound_volume")
    assert volume_rule.status == "actionable"
    assert volume_rule.evidence["hard_sets_per_week"] > volume_rule.evidence["threshold"]


class RecommendationScalars:
    def __init__(self, value):
        self.value = value

    def unique(self):
        return self

    def all(self):
        return self.value


class RecommendationResult:
    def __init__(self, value):
        self.value = value

    def scalar_one_or_none(self):
        return self.value

    def scalars(self):
        return RecommendationScalars(self.value)


class RecommendationDatabase:
    def __init__(self, profile, sessions):
        self.responses = [profile, sessions]
        self.queries = []

    async def execute(self, query):
        self.queries.append(query)
        return RecommendationResult(self.responses.pop(0))


def test_recommendation_endpoint_scopes_profile_and_history_to_caller():
    user_id = "c3a2f12d-448f-4a37-9e56-93a34852f2e1"
    profile = UserTrainingProfile(
        user_id=UUID(user_id), goal="strength", available_equipment=[],
        preferred_muscle_groups=[], avoid_muscle_groups=[], avoid_exercises=[],
        unit_system="metric",
    )
    database = RecommendationDatabase(profile, [])
    app.dependency_overrides[get_current_user] = lambda: user_id
    app.dependency_overrides[get_db] = lambda: database
    try:
        response = TestClient(app).get("/api/v1/ai/goal-recommendations")
    finally:
        app.dependency_overrides.pop(get_current_user, None)
        app.dependency_overrides.pop(get_db, None)

    assert response.status_code == 200
    assert response.json()["overall_status"] == "insufficient_data"
    assert response.json()["sessions_analyzed"] == 0
    for query in database.queries:
        assert UUID(user_id) in query.compile().params.values()