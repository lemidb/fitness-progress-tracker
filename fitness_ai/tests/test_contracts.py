"""API contract lock shared with the Flutter app.

- contracts/openapi.json: snapshot of the full OpenAPI schema.
- contracts/fixtures/*.json: real responses produced by the API code from
  deterministic samples. fitness_ai_ui/test/contracts parses these same files,
  so renaming or removing a field breaks the Flutter tests too.

After an intentional API change, regenerate and commit both:
    UPDATE_CONTRACTS=1 python -m pytest tests/test_contracts.py
then run `flutter test` in fitness_ai_ui.
"""
from __future__ import annotations

import asyncio
import json
import os
from pathlib import Path

import pytest

from src.api.v1.routes.ai import _build_training_analysis, get_exercise_insights
from src.api.v1.routes.workout import get_history, get_progress, log_workout
from src.core.errors import ERROR_CATALOG
from src.core.models.phase2_schemas import (
    ExerciseInsightsResponse,
    GoalRecommendationsResponse,
    TrainingAnalysisResponse,
)
from src.core.models.workout_schemas import (
    ExerciseProgressResponse,
    WorkoutHistoryResponse,
    WorkoutLogRequest,
    WorkoutLogResponse,
)
from src.core.services.goal_recommendations import build_goal_recommendations
from src.main import app
from tests.contract_samples import (
    FIXED_NOW,
    USER_ID,
    FakeDatabase,
    FakeResult,
    make_exercise,
    sample_sessions,
)

CONTRACTS_DIR = Path(__file__).resolve().parents[2] / "contracts"
FIXTURES_DIR = CONTRACTS_DIR / "fixtures"
UPDATE = os.environ.get("UPDATE_CONTRACTS") == "1"
USER = str(USER_ID)
REGEN_HINT = "Run `UPDATE_CONTRACTS=1 python -m pytest tests/test_contracts.py`, commit contracts/, then run flutter test."


def _training_analysis() -> dict:
    result = _build_training_analysis(sample_sessions(), 365, False)
    return TrainingAnalysisResponse.model_validate(result.model_copy(update={"generated_at": FIXED_NOW})).model_dump(mode="json")


def _workout_history() -> dict:
    db = FakeDatabase(FakeResult(sample_sessions()))
    raw = asyncio.run(get_history(USER, db, exercise=None, muscle_group=None, days=90, limit=50, offset=0))
    return WorkoutHistoryResponse.model_validate(raw).model_dump(mode="json")


def _workout_log() -> dict:
    previous = sample_sessions()[-1].entries[0]
    request = WorkoutLogRequest.model_validate(
        {
            "started_at": "2026-11-27T09:00:00Z",
            "entries": [
                {"exercise": "Bench Press", "exercise_type": "strength", "muscle_group": "chest",
                 "sets": [{"reps": 5, "weight_kg": 87.5, "rpe": 8}]},
                {"exercise": "Cable Row", "exercise_type": "strength", "muscle_group": "back",
                 "sets": [{"reps": 10, "weight_kg": 50}]},
            ],
        }
    )
    response = asyncio.run(log_workout(request, USER, FakeDatabase(FakeResult([previous]))))
    return WorkoutLogResponse.model_validate(response).model_dump(mode="json")


def _exercise_progress() -> dict:
    entries = [session.entries[0] for session in reversed(sample_sessions())]
    raw = asyncio.run(get_progress("Bench Press", USER, FakeDatabase(FakeResult(entries)), days=365))
    return ExerciseProgressResponse.model_validate(raw).model_dump(mode="json")


def _goal_recommendations() -> dict:
    profile = {
        "goal": "strength",
        "experience_level": "intermediate",
        "weekly_training_days": 3,
        "session_duration_min": 60,
        "available_equipment": ["barbell", "dumbbells"],
        "injury_notes": "Mild left knee discomfort",
    }
    result = build_goal_recommendations(profile, list(reversed(sample_sessions())), days=56)
    return GoalRecommendationsResponse.model_validate(result.model_copy(update={"generated_at": FIXED_NOW})).model_dump(mode="json")


def _exercise_insights() -> dict:
    rows = [(session.entries[0], 3) for session in sample_sessions()]
    db = FakeDatabase(FakeResult([make_exercise()]), FakeResult(rows=rows))
    result = asyncio.run(get_exercise_insights("barbell-bench-press", USER, db))
    return ExerciseInsightsResponse.model_validate(result.model_copy(update={"generated_at": FIXED_NOW})).model_dump(mode="json")


def _api_errors() -> dict:
    """Every error code a client can receive; the app must have copy for each."""
    return {code.value: {"status": status, "detail": detail} for code, (status, detail) in ERROR_CATALOG.items()}


FIXTURES = {
    "api_errors": _api_errors,
    "training_analysis": _training_analysis,
    "workout_history": _workout_history,
    "workout_log": _workout_log,
    "exercise_progress": _exercise_progress,
    "goal_recommendations": _goal_recommendations,
    "exercise_insights": _exercise_insights,
}


def _check(path: Path, generated) -> None:
    text = json.dumps(generated, indent=2, sort_keys=True) + "\n"
    if UPDATE:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return
    assert path.exists(), f"Missing contract file {path}. {REGEN_HINT}"
    committed = json.loads(path.read_text(encoding="utf-8"))
    assert committed == generated, f"{path.name} no longer matches the API. {REGEN_HINT}"


@pytest.mark.parametrize("name", sorted(FIXTURES))
def test_response_fixture_matches_api_output(name):
    _check(FIXTURES_DIR / f"{name}.json", FIXTURES[name]())


def test_openapi_schema_matches_snapshot():
    _check(CONTRACTS_DIR / "openapi.json", app.openapi())


def _response_schema(path: str, method: str, code: str) -> dict:
    responses = app.openapi()["paths"][path][method]["responses"]
    assert code in responses, f"{method.upper()} {path} does not declare {code}"
    return responses[code].get("content", {}).get("application/json", {}).get("schema", {})


@pytest.mark.parametrize(
    ("path", "model"),
    [
        ("/api/v1/workout/history", "WorkoutHistoryResponse"),
        ("/api/v1/workout/export", "WorkoutExportResponse"),
        ("/api/v1/workout/progress/{exercise}", "ExerciseProgressResponse"),
        ("/api/v1/ai/insights", "ExerciseInsightsResponse"),
    ],
)
def test_read_routes_declare_typed_responses(path, model):
    assert _response_schema(path, "get", "200") == {"$ref": f"#/components/schemas/{model}"}


@pytest.mark.parametrize(
    "path",
    [
        "/api/v1/workout/sessions/{session_id}",
        "/api/v1/workout/entries/{entry_id}",
        "/api/v1/exercises/{exercise_id}",
    ],
)
def test_delete_routes_return_204(path):
    responses = app.openapi()["paths"][path]["delete"]["responses"]
    assert "204" in responses and "200" not in responses
