"""Guards against fabricated or contradictory outputs (PRs, check-ins, insights)."""
from __future__ import annotations

import asyncio
from uuid import UUID

import pytest
from fastapi import HTTPException

from src.api.v1.routes.ai import _recovery_insight, get_exercise_insights
from src.api.v1.routes.workout import delete_session, log_workout
from src.core.models.workout_schemas import SessionMetadataInput, WorkoutLogRequest
from src.core.services.goal_recommendations import build_goal_recommendations
from tests.contract_samples import (
    USER_ID,
    FakeDatabase,
    FakeResult,
    make_exercise,
    make_session,
    sample_sessions,
)

USER = str(USER_ID)


def _request(**overrides) -> WorkoutLogRequest:
    body = {
        "entries": [{"exercise": "Bench Press", "sets": [{"reps": 5, "weight_kg": 60}]}],
        "started_at": "2026-11-01T09:00:00Z",
    }
    body.update(overrides)
    return WorkoutLogRequest.model_validate(body)


def test_first_ever_log_is_not_a_personal_record():
    db = FakeDatabase(FakeResult([]))  # no previous entries for this exercise

    response = asyncio.run(log_workout(_request(), USER, db))

    insight = response.insights[0]
    assert insight.is_pr is False
    assert insight.prev_max_kg is None
    assert "baseline" in insight.suggestion


def test_heavier_than_previous_max_is_a_personal_record():
    previous = make_session(1, 6, weight="55.0").entries[0]
    db = FakeDatabase(FakeResult([previous]))

    response = asyncio.run(log_workout(_request(), USER, db))

    assert response.insights[0].is_pr is True
    assert response.insights[0].prev_max_kg == 55.0


def test_omitted_checkin_is_stored_as_null_not_default_scores():
    metadata = SessionMetadataInput()
    assert (metadata.mood, metadata.energy, metadata.sleep_quality) == (None, None, None)

    db = FakeDatabase(FakeResult([]))
    asyncio.run(log_workout(_request(), USER, db))

    saved = db.added[0]
    assert (saved.mood, saved.energy, saved.sleep_quality) == (None, None, None)


def test_appending_to_open_session_reuses_it_and_keeps_existing_checkin():
    open_session = make_session(5, 20)
    db = FakeDatabase(FakeResult([]), FakeResult([open_session]))

    response = asyncio.run(
        log_workout(_request(session_id=str(open_session.id)), USER, db)
    )

    assert response.session_id == str(open_session.id)
    assert response.logged_entries == 1
    assert len(open_session.entries) == 2
    assert db.added == []  # no new session row
    assert open_session.energy == 8  # metadata not sent, so not overwritten


def test_appending_to_unknown_session_is_404():
    db = FakeDatabase(FakeResult([]), FakeResult([]))

    with pytest.raises(HTTPException) as error:
        asyncio.run(log_workout(_request(session_id=str(UUID(int=7))), USER, db))

    assert error.value.status_code == 404


def test_future_started_at_is_rejected():
    db = FakeDatabase(FakeResult([]))

    with pytest.raises(HTTPException) as error:
        asyncio.run(log_workout(_request(started_at="2999-01-01T00:00:00Z"), USER, db))

    assert error.value.status_code == 422


def test_recovery_is_unknown_without_a_real_checkin():
    no_checkin = make_session(1, 6, checkin=False)

    insight = _recovery_insight(no_checkin)

    assert insight.readiness == "unknown"
    assert insight.energy is None


def test_goal_recommendations_tolerate_sessions_without_checkins():
    sessions = [make_session(i, day, checkin=False) for i, day in ((1, 6), (2, 13), (3, 20))]

    result = build_goal_recommendations({"goal": "strength", "available_equipment": ["barbell"]}, sessions)

    assert result.sessions_analyzed == 3


def _insights(db) -> object:
    return asyncio.run(get_exercise_insights("barbell-bench-press", USER, db))


def test_insights_with_no_history_return_no_targets():
    db = FakeDatabase(FakeResult([make_exercise()]), FakeResult(rows=[]))

    result = _insights(db)

    assert result.history_status == "no_history"
    assert result.historical_workouts == 0
    assert result.next_session is None
    assert result.estimated_1rm_kg is None
    assert result.recovery.readiness == "unknown"
    assert "No logged history" in result.rationale


def test_insights_with_only_unloaded_sets_return_no_load_target():
    entry = make_session(1, 6, weight="0").entries[0]
    db = FakeDatabase(FakeResult([make_exercise()]), FakeResult(rows=[(entry, 1)]))

    result = _insights(db)

    assert result.history_status == "no_load_history"
    assert result.next_session is None


def test_insights_with_limited_history_do_not_project():
    entry = make_session(1, 6, weight="80.0").entries[0]
    db = FakeDatabase(FakeResult([make_exercise()]), FakeResult(rows=[(entry, 1)]))

    result = _insights(db)

    assert result.history_status == "limited_history"
    assert result.next_session is not None
    assert result.next_session.projected_1rm_kg is None


def test_insights_with_three_loaded_entries_project():
    rows = [(session.entries[0], 3) for session in sample_sessions()]
    db = FakeDatabase(FakeResult([make_exercise()]), FakeResult(rows=rows))

    result = _insights(db)

    assert result.history_status == "ok"
    assert result.next_session.projected_1rm_kg is not None
    # Newest session has a real check-in (energy 8, sleep 6), so readiness is computed from it.
    assert result.recovery.readiness == "moderate"
    assert result.recovery.energy == 8


def test_delete_session_returns_204_without_body():
    db = FakeDatabase(FakeResult([make_session(1, 6)]))

    response = asyncio.run(delete_session(UUID("00000000-0000-4000-8000-000000000001"), USER, db))

    assert response.status_code == 204
    assert response.body == b""
