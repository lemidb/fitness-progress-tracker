"""Deterministic sample data and a minimal fake async DB for route-level tests.

Used by test_data_hygiene.py and test_contracts.py. The contract fixtures in
<repo>/contracts/fixtures are generated from these samples by the real API code.
"""
from __future__ import annotations

from datetime import datetime, timezone
from decimal import Decimal
from uuid import UUID

from src.data.models.fitness import Exercise, WorkoutLog, WorkoutSession, WorkoutSet

USER_ID = UUID("11111111-1111-4111-8111-111111111111")
FIXED_NOW = datetime(2026, 12, 1, 12, 0, tzinfo=timezone.utc)


class FakeScalars:
    def __init__(self, values):
        self.values = list(values)

    def unique(self):
        return self

    def all(self):
        return self.values

    def __iter__(self):
        return iter(self.values)


class FakeResult:
    def __init__(self, values=None, rows=None):
        self.values = list(values or [])
        self.rows = rows

    def scalars(self):
        return FakeScalars(self.values)

    def scalar_one_or_none(self):
        return self.values[0] if self.values else None

    def all(self):
        return self.rows if self.rows is not None else self.values


class FakeDatabase:
    """Returns queued results in order; records added objects and commits."""

    def __init__(self, *results: FakeResult):
        self.results = list(results)
        self.added = []
        self.deleted = []
        self.commits = 0

    async def execute(self, query):
        return self.results.pop(0) if self.results else FakeResult()

    def add(self, obj):
        if getattr(obj, "id", None) is None:
            obj.id = UUID("22222222-2222-4222-8222-222222222222")
        self.added.append(obj)

    async def delete(self, obj):
        self.deleted.append(obj)

    async def commit(self):
        self.commits += 1

    async def rollback(self):
        pass


def make_session(
    index: int,
    day: int,
    exercise: str = "Bench Press",
    weight: str = "80.0",
    reps: int = 8,
    *,
    checkin: bool = True,
) -> WorkoutSession:
    session_id = UUID(f"00000000-0000-4000-8000-{index:012d}")
    started = datetime(2026, 11, day, 9, 0, tzinfo=timezone.utc)
    entry = WorkoutLog(
        id=index,
        session_id=session_id,
        user_id=USER_ID,
        exercise_id="barbell-bench-press" if exercise == "Bench Press" else None,
        exercise=exercise,
        exercise_type="strength",
        muscle_group="chest",
        sets_count=2,
        total_reps=reps * 2,
        rpe=Decimal("8.0"),
        notes="",
        form_score=None,
        range_of_motion=None,
        device_data={},
        sets=[
            WorkoutSet(
                id=UUID(f"00000000-0000-4000-9000-{index * 10 + set_number:012d}"),
                log_id=index,
                user_id=USER_ID,
                set_number=set_number,
                reps=reps,
                weight_kg=Decimal(weight),
                rpe=Decimal("8.0"),
            )
            for set_number in (1, 2)
        ],
    )
    return WorkoutSession(
        id=session_id,
        user_id=USER_ID,
        started_at=started,
        completed_at=started.replace(hour=10),
        mood=7 if checkin else None,
        energy=8 if checkin else None,
        sleep_quality=6 if checkin else None,
        bodyweight_kg=Decimal("80.5") if checkin else None,
        notes="",
        entries=[entry],
    )


def sample_sessions() -> list[WorkoutSession]:
    """Three Bench Press sessions, newest first; the oldest has no check-in."""
    return [
        make_session(3, 20, weight="85.0"),
        make_session(2, 13, weight="82.5"),
        make_session(1, 6, weight="80.0", checkin=False),
    ]


def make_exercise(exercise_id: str = "barbell-bench-press", name: str = "Bench Press", weight: str = "50") -> Exercise:
    return Exercise(
        id=exercise_id,
        name=name,
        muscle_group="chest",
        exercise_type="strength",
        default_weight_kg=Decimal(weight),
        default_sets=3,
        default_reps=10,
        user_id=None,
    )
