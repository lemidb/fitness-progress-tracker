import asyncio
import csv
import io
from datetime import datetime, timezone
from decimal import Decimal
from uuid import uuid4

import pytest
from fastapi import HTTPException
from pydantic import ValidationError

from src.api.v1.routes.workout import _serialize_session, export_workouts
from src.core.models.workout_schemas import WorkoutLogRequest
from src.data.models.fitness import WorkoutLog, WorkoutSession, WorkoutSet


class FakeScalars:
    def __init__(self, values):
        self.values = values

    def unique(self):
        return self

    def all(self):
        return self.values


class FakeResult:
    def __init__(self, values):
        self.values = values

    def scalars(self):
        return FakeScalars(self.values)


class FakeDatabase:
    def __init__(self, sessions):
        self.sessions = sessions
        self.query = None

    async def execute(self, query):
        self.query = query
        return FakeResult(self.sessions)


def make_export_session(user_id, started_at, *, entries=None):
    workout = WorkoutSession(
        id=uuid4(),
        user_id=user_id,
        started_at=started_at,
        completed_at=started_at,
        mood=7,
        energy=8,
        sleep_quality=6,
        bodyweight_kg=Decimal("75.5"),
        notes="Ready to train",
        entries=[],
    )
    for entry_id, name, set_data in entries or []:
        workout.entries.append(
            WorkoutLog(
                id=entry_id,
                session_id=workout.id,
                user_id=user_id,
                exercise_id=None,
                exercise=name,
                exercise_type="strength",
                muscle_group="chest",
                sets_count=len(set_data),
                total_reps=sum(item[0] for item in set_data),
                rpe=Decimal("7.0"),
                notes="Controlled reps",
                form_score=None,
                range_of_motion=None,
                device_data={},
                sets=[
                    WorkoutSet(
                        id=uuid4(),
                        log_id=entry_id,
                        user_id=user_id,
                        set_number=set_number,
                        reps=reps,
                        weight_kg=Decimal(str(weight)),
                        rpe=Decimal(str(rpe)) if rpe is not None else None,
                    )
                    for set_number, (reps, weight, rpe) in enumerate(set_data, start=1)
                ],
            )
        )
    return workout


def query_values(query):
    return list(query.compile().params.values())


def test_workout_request_tracks_weight_per_set():
    payload = WorkoutLogRequest.model_validate(
        {
            "entries": [
                {
                    "exercise": "Bench Press",
                    "sets": [
                        {"reps": 8, "weight_kg": 60.0},
                        {"reps": 6, "weight_kg": 65.5},
                    ],
                }
            ]
        }
    )

    entry = payload.entries[0]
    assert len(entry.sets) == 2
    assert sum(item.reps for item in entry.sets) == 14
    assert entry.sets[1].weight_kg == 65.5


def test_workout_request_rejects_client_supplied_user_id():
    with pytest.raises(ValidationError):
        WorkoutLogRequest.model_validate(
            {
                "user_id": str(uuid4()),
                "entries": [
                    {
                        "exercise": "Bench Press",
                        "sets": [{"reps": 8, "weight_kg": 60.0}],
                    }
                ],
            }
        )


def test_workout_entry_rejects_parent_level_weight():
    with pytest.raises(ValidationError):
        WorkoutLogRequest.model_validate(
            {
                "entries": [
                    {
                        "exercise": "Bench Press",
                        "weight_kg": 60.0,
                        "sets": [{"reps": 8, "weight_kg": 60.0}],
                    }
                ]
            }
        )


def test_history_serializes_sets_under_weightless_entry_parent():
    entry = WorkoutLog(
        id=1,
        session_id=uuid4(),
        user_id=uuid4(),
        exercise="Bench Press",
        exercise_type="strength",
        muscle_group="chest",
        sets_count=2,
        total_reps=14,
        rpe=Decimal("7.0"),
        notes="",
        form_score=None,
        range_of_motion=None,
        device_data={},
        sets=[
            WorkoutSet(
                id=uuid4(), log_id=1, user_id=uuid4(), set_number=1,
                reps=8, weight_kg=Decimal("60.0"), rpe=None,
            ),
            WorkoutSet(
                id=uuid4(), log_id=1, user_id=uuid4(), set_number=2,
                reps=6, weight_kg=Decimal("65.5"), rpe=None,
            ),
        ],
    )
    workout = WorkoutSession(
        id=uuid4(),
        user_id=uuid4(),
        started_at=datetime(2026, 10, 9, tzinfo=timezone.utc),
        mood=8,
        energy=7,
        sleep_quality=9,
        notes="",
        entries=[entry],
    )

    record = _serialize_session(workout)
    serialized_entry = record["entries"][0]
    assert serialized_entry["sets_count"] == 2
    assert serialized_entry["total_reps"] == 14
    assert "weight_kg" not in serialized_entry
    assert [item["weight_kg"] for item in serialized_entry["sets"]] == [60.0, 65.5]


def test_export_returns_all_sessions_entries_sets_and_calculated_stats():
    user_id = uuid4()
    workout = make_export_session(
        user_id,
        datetime(2026, 10, 9, tzinfo=timezone.utc),
        entries=[(1, "Bench Press", [(8, 60, 7), (6, 65.5, None)])],
    )
    database = FakeDatabase([workout])

    result = asyncio.run(
        export_workouts(
            str(user_id), database, start_at=None, end_at=None, export_format="json"
        )
    )

    assert result["session_count"] == 1
    assert result["entry_count"] == 1
    assert result["set_count"] == 2
    exported_session = result["sessions"][0]
    exported_exercise = exported_session["exercises"][0]
    assert exported_session["mood"] == 7
    assert exported_session["energy"] == 8
    assert exported_session["sleep_quality"] == 6
    assert exported_session["notes"] == "Ready to train"
    assert exported_exercise["notes"] == "Controlled reps"
    assert exported_exercise["volume"] == 873.0
    assert exported_exercise["estimated_1rm"] == pytest.approx(78.6)
    assert [item["reps"] for item in exported_exercise["sets"]] == [8, 6]


def test_export_applies_optional_date_bounds():
    user_id = uuid4()
    start_at = datetime(2026, 10, 1, tzinfo=timezone.utc)
    end_at = datetime(2026, 10, 31, tzinfo=timezone.utc)
    database = FakeDatabase([])

    result = asyncio.run(
        export_workouts(
            str(user_id), database, start_at=start_at, end_at=end_at, export_format="json"
        )
    )

    assert result["start_at"] == start_at.isoformat()
    assert result["end_at"] == end_at.isoformat()
    params = query_values(database.query)
    assert user_id in params
    assert start_at in params
    assert end_at in params
    assert ">=" in str(database.query) and "<=" in str(database.query)


def test_export_returns_empty_history_with_zero_counts():
    result = asyncio.run(
        export_workouts(
            str(uuid4()), FakeDatabase([]), start_at=None, end_at=None, export_format="json"
        )
    )

    assert result["session_count"] == result["entry_count"] == result["set_count"] == 0
    assert result["sessions"] == []


def test_export_rejects_end_before_start():
    with pytest.raises(HTTPException) as error:
        asyncio.run(
            export_workouts(
                str(uuid4()),
                FakeDatabase([]),
                start_at=datetime(2026, 10, 2, tzinfo=timezone.utc),
                end_at=datetime(2026, 10, 1, tzinfo=timezone.utc),
                export_format="json",
            )
        )

    assert error.value.status_code == 422


def test_export_query_is_scoped_to_authenticated_user():
    user_id = uuid4()
    database = FakeDatabase([])

    asyncio.run(
        export_workouts(
            str(user_id), database, start_at=None, end_at=None, export_format="json"
        )
    )

    assert user_id in query_values(database.query)
    assert "workout_sessions.user_id" in str(database.query)


def test_csv_export_emits_one_contextual_row_per_set():
    user_id = uuid4()
    workout = make_export_session(
        user_id,
        datetime(2026, 10, 9, tzinfo=timezone.utc),
        entries=[(1, "Bench Press", [(8, 60, 7), (6, 65.5, None)])],
    )

    response = asyncio.run(
        export_workouts(
            str(user_id), FakeDatabase([workout]), start_at=None, end_at=None, export_format="csv"
        )
    )
    rows = list(csv.DictReader(io.StringIO(response.body.decode())))

    assert response.media_type == "text/csv"
    assert 'filename="fitness-ai-workouts.csv"' in response.headers["content-disposition"]
    assert len(rows) == 2
    assert {row["exercise"] for row in rows} == {"Bench Press"}
    assert {row["session_notes"] for row in rows} == {"Ready to train"}
