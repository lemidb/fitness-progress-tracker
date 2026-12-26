from __future__ import annotations

import uuid
from datetime import datetime
from typing import Annotated, Any, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, field_validator

from src.core.models.domain import ExerciseType, MuscleGroup


# Trimmed before the length check, so blank names are rejected.
ExerciseName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=2, max_length=100)]


class WorkoutSetInput(BaseModel):
    reps: int = Field(ge=0, le=1000)
    weight_kg: float = Field(ge=0, le=1000)
    rpe: float | None = Field(None, ge=1, le=10)

    @field_validator("weight_kg")
    @classmethod
    def match_stored_precision(cls, value: float) -> float:
        """Match NUMERIC(8, 2), so repeating a converted lb weight is not a false record."""
        return round(value, 2)


class WorkoutEntryInput(BaseModel):
    model_config = ConfigDict(extra="forbid")

    exercise: ExerciseName
    exercise_id: str | None = Field(None, max_length=100)
    sets: list[WorkoutSetInput] = Field(min_length=1, max_length=100)
    rpe: float | None = Field(None, ge=1, le=10)
    exercise_type: ExerciseType = ExerciseType.STRENGTH
    muscle_group: MuscleGroup = MuscleGroup.FULL_BODY
    notes: str = Field(default="", max_length=2000)
    form_score: float | None = Field(None, ge=0, le=10)
    range_of_motion: float | None = Field(None, ge=0, le=100)
    device_data: dict[str, Any] = Field(default_factory=dict)


class SessionMetadataInput(BaseModel):
    # Check-in values are optional: omitted means "not recorded", never a default score.
    mood: int | None = Field(default=None, ge=1, le=10)
    energy: int | None = Field(default=None, ge=1, le=10)
    sleep_quality: int | None = Field(default=None, ge=1, le=10)
    bodyweight_kg: float | None = Field(None, ge=20, le=300)
    notes: str = Field(default="", max_length=2000)


class WorkoutLogRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    entries: list[WorkoutEntryInput] = Field(min_length=1, max_length=100)
    session_metadata: SessionMetadataInput = Field(default_factory=SessionMetadataInput)
    started_at: datetime | None = None
    # When set, entries are appended to this caller-owned session instead of creating a new one.
    session_id: uuid.UUID | None = None


class EntryInsight(BaseModel):
    exercise: str
    is_pr: bool
    # None when this is the first logged entry for the exercise (no baseline to beat).
    prev_max_kg: float | None
    form_quality: str
    suggestion: str


class WorkoutLogResponse(BaseModel):
    status: str = "success"
    session_id: str
    logged_entries: int
    total_volume: float
    insights: list[EntryInsight]
    timestamp: str


class ExerciseResponse(BaseModel):
    id: str
    name: str
    muscle_group: str
    exercise_type: str
    default_weight_kg: float
    default_sets: int
    default_reps: int


class ExerciseCreateRequest(BaseModel):
    name: ExerciseName
    muscle_group: MuscleGroup
    exercise_type: ExerciseType = ExerciseType.STRENGTH
    default_weight_kg: float = Field(default=50, ge=0, le=1000)
    default_sets: int = Field(default=3, ge=1, le=100)
    default_reps: int = Field(default=10, ge=1, le=1000)


# ── Read models (history / export / progress) ────────────────────────────────


class WorkoutSetOut(BaseModel):
    id: str
    set_number: int
    reps: int
    weight_kg: float
    rpe: float | None


class WorkoutEntryOut(BaseModel):
    id: int
    exercise_id: str | None
    exercise: str
    exercise_type: str
    muscle_group: str
    sets_count: int
    total_reps: int
    rpe: float | None
    notes: str
    form_score: float | None
    range_of_motion: float | None
    volume: float
    estimated_1rm: float
    sets: list[WorkoutSetOut]


class WorkoutSessionBase(BaseModel):
    id: str
    started_at: datetime
    completed_at: datetime | None
    mood: int | None
    energy: int | None
    sleep_quality: int | None
    bodyweight_kg: float | None
    notes: str
    exercise_count: int
    total_volume: float


class WorkoutSessionOut(WorkoutSessionBase):
    entries: list[WorkoutEntryOut]


class WorkoutHistoryResponse(BaseModel):
    records: list[WorkoutSessionOut]
    count: int
    limit: int
    offset: int


class ExportedWorkoutSession(WorkoutSessionBase):
    exercises: list[WorkoutEntryOut]


class WorkoutExportResponse(BaseModel):
    exported_at: datetime
    start_at: datetime | None
    end_at: datetime | None
    session_count: int
    entry_count: int
    set_count: int
    sessions: list[ExportedWorkoutSession]


class ProgressPointOut(BaseModel):
    date: datetime
    max_weight: float
    volume: float
    one_rm: float


class ProgressTrendOut(BaseModel):
    direction: Literal["improving", "maintaining", "declining", "insufficient_data"]
    slope: float
    projected_weight: float | None


class PersonalRecordOut(BaseModel):
    type: Literal["weight_pr", "volume_pr", "1rm_pr"]
    value: float
    date: datetime


class DateRangeOut(BaseModel):
    start: datetime
    end: datetime


class ExerciseProgressResponse(BaseModel):
    exercise: str
    date_range: DateRangeOut
    total_workouts: int
    max_weight: float
    avg_weight: float
    max_volume: float
    avg_volume: float
    trend: ProgressTrendOut
    prs: list[PersonalRecordOut]
    points: list[ProgressPointOut]
