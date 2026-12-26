"""Domain enums and models shared by the API schemas and services."""
from __future__ import annotations

from dataclasses import dataclass, field
from enum import Enum
from typing import Any


class ExerciseType(str, Enum):
    STRENGTH = "strength"
    CARDIO = "cardio"
    FLEXIBILITY = "flexibility"
    MIXED = "mixed"


class MuscleGroup(str, Enum):
    CHEST = "chest"
    BACK = "back"
    LEGS = "legs"
    SHOULDERS = "shoulders"
    ARMS = "arms"
    CORE = "core"
    FULL_BODY = "full_body"


@dataclass
class CalendarWorkout:
    """Google Calendar event, used only by the deferred (unmounted) sync service."""

    id: str
    title: str
    start: str
    end: str
    exercise_type: ExerciseType
    description: str = ""
    location: str = ""
    estimated_volume: int = 0
    ai_insights: dict[str, Any] = field(default_factory=dict)
