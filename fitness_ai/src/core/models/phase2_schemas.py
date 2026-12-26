from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Annotated, Any, Literal

from pydantic import (
    AliasChoices,
    BaseModel,
    ConfigDict,
    Field,
    StringConstraints,
    field_validator,
    model_validator,
)

from src.core.errors import ErrorCode


class CalendarEventCreate(BaseModel):
    model_config = ConfigDict(extra="ignore", populate_by_name=True)

    title: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)]
    start: datetime
    end: datetime
    description: str = Field(default="", max_length=5000)
    location: str = Field(default="", max_length=500)
    type: Literal["strength", "cardio", "flexibility", "mixed"] = "strength"
    estimated_duration_min: int = Field(default=60, ge=1, le=600)
    estimated_volume: int = Field(default=0, ge=0, le=10_000_000)

    @model_validator(mode="before")
    @classmethod
    def accept_schedule_sheet_payload(cls, data: Any) -> Any:
        if not isinstance(data, dict):
            return data

        normalized = dict(data)

        def first_value(names: tuple[str, ...]) -> Any:
            for name in names:
                if name in normalized:
                    return normalized.pop(name)
            return None

        title = first_value((
            "title", "workout_title", "workoutTitle", "workout_name",
            "workoutName", "name", "workout",
        ))
        if title is not None:
            normalized["title"] = title

        start = first_value((
            "start", "start_time", "startTime", "scheduled_start",
            "scheduledStart", "datetime",
        ))
        end = first_value((
            "end", "end_time", "endTime", "scheduled_end", "scheduledEnd",
        ))

        scheduled_date = first_value((
            "date", "scheduled_date", "scheduledDate", "selected_date", "selectedDate",
        ))
        scheduled_time = first_value((
            "time", "scheduled_time", "scheduledTime", "selected_time", "selectedTime",
        ))

        if start is None and scheduled_date is not None:
            date_text = str(scheduled_date).strip()
            time_text = str(scheduled_time).strip() if scheduled_time is not None else "09:00"

            date_value = None
            for date_format in (
                "%Y-%m-%d", "%m/%d/%Y", "%b %d, %Y", "%B %d, %Y",
                "%d/%m/%Y", "%Y/%m/%d",
            ):
                try:
                    date_value = datetime.strptime(date_text, date_format).date()
                    break
                except ValueError:
                    continue
            if date_value is None:
                raise ValueError("date must be a valid date")

            time_value = None
            for time_format in (
                "%H:%M", "%H:%M:%S", "%I:%M %p", "%I:%M:%S %p",
            ):
                try:
                    time_value = datetime.strptime(time_text, time_format).time()
                    break
                except ValueError:
                    continue
            if time_value is None:
                raise ValueError("time must be a valid time")

            start = datetime.combine(date_value, time_value)

        if start is not None:
            normalized["start"] = start

        duration = first_value((
            "estimated_duration_min", "estimatedDurationMin", "duration_minutes",
            "durationMinutes", "duration", "mins",
        ))
        if duration is not None:
            normalized["estimated_duration_min"] = duration

        if end is not None:
            normalized["end"] = end

        location = first_value(("location", "location_name", "locationName"))
        if location is not None:
            normalized["location"] = location

        description = first_value(("description", "notes"))
        if description is not None:
            normalized["description"] = description

        workout_type = first_value(("type", "exercise_type", "exerciseType", "workout_type", "workoutType"))
        if workout_type is not None:
            normalized["type"] = workout_type

        estimated_volume = first_value(("estimated_volume", "estimatedVolume", "volume"))
        if estimated_volume is not None:
            normalized["estimated_volume"] = estimated_volume

        if "start" in normalized and "end" not in normalized:
            normalized_duration = normalized.get("estimated_duration_min", 60)
            try:
                duration_min = int(normalized_duration)
            except (TypeError, ValueError):
                raise ValueError("duration must be a whole number of minutes")
            if not 1 <= duration_min <= 600:
                raise ValueError("duration must be between 1 and 600 minutes")

            start_value = normalized["start"]
            if isinstance(start_value, str):
                parsed_start = datetime.fromisoformat(start_value.replace("Z", "+00:00"))
            elif isinstance(start_value, datetime):
                parsed_start = start_value
            else:
                raise ValueError("start must be an ISO datetime")

            normalized["end"] = parsed_start + timedelta(minutes=duration_min)

        return normalized

    @field_validator("start", "end")
    @classmethod
    def normalize_timezone(cls, value: datetime) -> datetime:
        return value.replace(tzinfo=value.tzinfo or timezone.utc)

    @model_validator(mode="after")
    def validate_time_order(self) -> CalendarEventCreate:
        if self.end <= self.start:
            raise ValueError("end must be later than start")
        return self


class CalendarEventResponse(BaseModel):
    id: str
    title: str
    start: datetime
    end: datetime
    description: str
    location: str
    type: str
    estimated_duration_min: int
    estimated_volume: int
    ai_insights: dict[str, Any]
    source: str


class CalendarSyncRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    access_token: str = Field(min_length=1, repr=False)
    refresh_token: str | None = Field(default=None, repr=False)
    days_ahead: Literal[7, 14, 30] = 7


class CalendarSyncResponse(BaseModel):
    synced_events: list[CalendarEventResponse]
    total_found: int
    workout_events: int
    sync_timestamp: datetime


class WarmupRecommendation(BaseModel):
    name: str
    sets: int | None = None
    reps: int | None = None
    duration_seconds: int | None = None


class ExerciseRecoveryInsight(BaseModel):
    readiness: Literal["ready", "moderate", "recovery", "unknown"]
    energy: int | None
    sleep_quality: int | None
    mood: int | None
    recommendation: str


class NextSessionTarget(BaseModel):
    target_weight_kg: float
    target_reps: int
    target_sets: int
    projected_1rm_kg: float | None


class WarmupPlan(BaseModel):
    duration_min: int
    focus_muscles: list[str]
    exercises: list[WarmupRecommendation]


InsightHistoryStatus = Literal["no_history", "no_load_history", "limited_history", "ok"]


class ExerciseInsightsResponse(BaseModel):
    exercise_id: str
    exercise_name: str
    generated_at: datetime
    # no_history: nothing logged; no_load_history: only unloaded sets (no 1RM possible);
    # limited_history: fewer than 3 loaded entries (no projection); ok: projection available.
    history_status: InsightHistoryStatus
    historical_workouts: int
    estimated_1rm_kg: float | None
    # None whenever there is no loaded history to base a target on.
    next_session: NextSessionTarget | None
    # General muscle-group warm-up guidance; not derived from the user's history.
    warm_up: WarmupPlan
    recovery: ExerciseRecoveryInsight
    rationale: str


class FormAnalysisResponse(BaseModel):
    exercise: str
    form_score: float
    range_of_motion: float
    feedback: list[str]
    model: str


class FormCheckStatusResponse(BaseModel):
    id: str
    # `retrying` means the AI provider was busy and is being asked again.
    status: Literal["processing", "retrying", "done", "failed"]
    result: FormAnalysisResponse | None = None
    error_code: ErrorCode | None = None


class FormAnalysisModelOutput(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)

    # False when the clip does not show the exercise; the scores are then discarded.
    movement_visible: bool
    form_score: float = Field(ge=0, le=10)
    range_of_motion: float = Field(ge=0, le=100)
    feedback: list[str] = Field(max_length=10)


Goal = Literal["hypertrophy", "fat_loss", "recomp", "strength"]
ExperienceLevel = Literal["beginner", "intermediate", "advanced"]
UnitSystem = Literal["metric", "imperial"]
BiologicalSex = Literal["male", "female", "other", "prefer_not_to_say"]
TrainingStyle = Literal["full_body", "upper_lower", "push_pull_legs", "circuit", "other"]
MuscleGroupPreference = Literal[
    "chest", "back", "legs", "shoulders", "arms", "core", "full_body"
]


class UserTrainingProfileUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid", populate_by_name=True)

    username: str | None = Field(default=None, min_length=2, max_length=50)
    goal: Goal | None = None
    age: int | None = Field(default=None, ge=13, le=120)
    biological_sex: BiologicalSex | None = Field(
        default=None, validation_alias=AliasChoices("biological_sex", "sex")
    )
    height_cm: float | None = Field(default=None, ge=50, le=300)
    weekly_training_days: int | None = Field(default=None, ge=1, le=7)
    experience_level: ExperienceLevel | None = None
    training_style: TrainingStyle | None = Field(
        default=None, validation_alias=AliasChoices("training_style", "preferred_split")
    )
    session_duration_min: int | None = Field(default=None, ge=15, le=300)
    available_equipment: list[str] | None = Field(default=None, max_length=20)
    preferred_muscle_groups: list[MuscleGroupPreference] | None = Field(default=None, max_length=7)
    avoid_muscle_groups: list[MuscleGroupPreference] | None = Field(default=None, max_length=7)
    avoid_exercises: list[str] | None = Field(default=None, max_length=100)
    bodyweight_kg: float | None = Field(default=None, ge=20, le=300)
    unit_system: UnitSystem | None = None
    injury_notes: str | None = Field(
        default=None,
        max_length=2000,
        validation_alias=AliasChoices("injury_notes", "limitations"),
    )

    @field_validator("username")
    @classmethod
    def normalize_username(cls, value: str | None) -> str | None:
        if value is None:
            return None
        cleaned = " ".join(value.strip().split())
        if len(cleaned) < 2:
            raise ValueError("username must contain at least 2 characters")
        if len(cleaned) > 50:
            raise ValueError("username must contain at most 50 characters")
        return cleaned

    @field_validator("available_equipment", "avoid_exercises")
    @classmethod
    def normalize_string_lists(cls, values: list[str] | None) -> list[str] | None:
        if values is None:
            return None
        cleaned = [value.strip().casefold() for value in values]
        if any(not value or len(value) > 100 for value in cleaned):
            raise ValueError("list values must contain 1 to 100 non-whitespace characters")
        return list(dict.fromkeys(cleaned))


class UserTrainingProfileResponse(BaseModel):
    user_id: str
    username: str | None = None
    email: str | None = None
    goal: Goal | None = None
    age: int | None = None
    biological_sex: BiologicalSex | None = None
    height_cm: float | None = None
    weekly_training_days: int | None = None
    experience_level: ExperienceLevel | None = None
    training_style: TrainingStyle | None = None
    session_duration_min: int | None = None
    available_equipment: list[str] = Field(default_factory=list)
    preferred_muscle_groups: list[MuscleGroupPreference] = Field(default_factory=list)
    avoid_muscle_groups: list[MuscleGroupPreference] = Field(default_factory=list)
    avoid_exercises: list[str] = Field(default_factory=list)
    bodyweight_kg: float | None = None
    unit_system: UnitSystem = "metric"
    injury_notes: str | None = None


# "caution" marks safety notes (e.g. injury limitations); it never drives overall_status.
RecommendationStatus = Literal[
    "actionable", "clear", "insufficient_data", "profile_incomplete", "caution"
]


class TrainingRecommendation(BaseModel):
    rule_id: str
    title: str
    action: str
    reason: str
    status: RecommendationStatus
    exercise: str | None = None
    muscle_group: str | None = None
    evidence: dict[str, Any] = Field(default_factory=dict)


class WorkoutPlanExercise(BaseModel):
    name: str
    muscle_group: MuscleGroupPreference
    sets: int = Field(ge=1, le=10)
    rep_range: str = Field(min_length=1, max_length=20)
    rest_seconds: int = Field(ge=15, le=600)
    rpe: str = Field(min_length=1, max_length=40)
    progression: str = Field(min_length=1, max_length=300)


class WorkoutPlanDay(BaseModel):
    day: int = Field(ge=1, le=7)
    label: str = Field(min_length=1, max_length=100)
    focus: str = Field(min_length=1, max_length=200)
    duration_minutes: int = Field(ge=15, le=300)
    exercises: list[WorkoutPlanExercise] = Field(default_factory=list)


class WorkoutPlan(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    duration_weeks: Literal[3, 12]
    overall_status: Literal["actionable", "profile_incomplete"] = "actionable"
    schedule: list[WorkoutPlanDay] = Field(default_factory=list)
    coaching_notes: list[str] = Field(default_factory=list)
    progression_rule: str = Field(min_length=1, max_length=500)


class GoalRecommendationsResponse(BaseModel):
    goal: Goal | None
    lookback_days: int
    generated_at: datetime
    sessions_analyzed: int
    sets_analyzed: int
    profile_context: "RecommendationProfileContext | None" = None
    overall_status: Literal["actionable", "clear", "insufficient_data", "profile_incomplete"]
    do: list[TrainingRecommendation]
    dont: list[TrainingRecommendation]
    plan: WorkoutPlan | None = None


class RecommendationProfileContext(BaseModel):
    goal: Goal | None = None
    age: int | None = None
    biological_sex: BiologicalSex | None = None
    height_cm: float | None = None
    bodyweight_kg: float | None = None
    bmi_kg_m2: float | None = None
    bmi_note: str | None = None
    weekly_training_days: int | None = None
    experience_level: ExperienceLevel | None = None
    training_style: TrainingStyle | None = None
    session_duration_min: int | None = None
    available_equipment: list[str] = Field(default_factory=list)
    preferred_muscle_groups: list[MuscleGroupPreference] = Field(default_factory=list)
    avoid_muscle_groups: list[MuscleGroupPreference] = Field(default_factory=list)
    avoid_exercises: list[str] = Field(default_factory=list)
    injury_notes: str | None = None
    unit_system: UnitSystem = "metric"


class AnalyzedSet(BaseModel):
    set_number: int
    reps: int
    weight_kg: float
    rpe: float | None
    volume_kg_reps: float
    estimated_1rm_kg: float


class AnalyzedExercise(BaseModel):
    exercise_id: str | None
    exercise: str
    exercise_type: str
    muscle_group: str
    total_reps: int
    volume_kg_reps: float
    best_set_1rm_kg: float
    average_rpe: float | None
    sets: list[AnalyzedSet]


class AnalyzedWorkoutSession(BaseModel):
    session_id: str
    started_at: datetime
    mood: int | None
    energy: int | None
    sleep_quality: int | None
    session_volume_kg_reps: float
    total_reps: int
    exercises: list[AnalyzedExercise]


class ExerciseProgressSummary(BaseModel):
    exercise_id: str | None
    exercise: str
    workout_count: int
    latest_date: datetime
    latest_estimated_1rm_kg: float
    best_estimated_1rm_kg: float
    estimated_1rm_change_percent: float | None
    volume_change_percent: float | None
    trend: Literal["improving", "maintaining", "declining", "insufficient_data"]
    recommendation: str


class TrainingAnalysisResponse(BaseModel):
    period_days: int
    generated_at: datetime
    sessions_analyzed: int
    truncated: bool
    total_volume_kg_reps: float
    total_reps: int
    sessions: list[AnalyzedWorkoutSession]
    exercise_progress: list[ExerciseProgressSummary]
    general_recommendations: list[str]