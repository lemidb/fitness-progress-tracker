from __future__ import annotations

import uuid
from datetime import datetime
from decimal import Decimal

from sqlalchemy import DateTime, Integer, Numeric, String, Text, func, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from src.data.database import Base


class UserTrainingProfile(Base):
    __tablename__ = "user_training_profiles"

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True
    )
    goal: Mapped[str | None] = mapped_column(String(24))
    age: Mapped[int | None] = mapped_column(Integer)
    biological_sex: Mapped[str | None] = mapped_column(String(24))
    height_cm: Mapped[Decimal | None] = mapped_column(Numeric(6, 2))
    weekly_training_days: Mapped[int | None] = mapped_column(Integer)
    experience_level: Mapped[str | None] = mapped_column(String(24))
    training_style: Mapped[str | None] = mapped_column(String(32))
    session_duration_min: Mapped[int | None] = mapped_column(Integer)
    available_equipment: Mapped[list[str]] = mapped_column(
        JSONB, nullable=False, default=list, server_default=text("'[]'::jsonb")
    )
    preferred_muscle_groups: Mapped[list[str]] = mapped_column(
        JSONB, nullable=False, default=list, server_default=text("'[]'::jsonb")
    )
    avoid_muscle_groups: Mapped[list[str]] = mapped_column(
        JSONB, nullable=False, default=list, server_default=text("'[]'::jsonb")
    )
    avoid_exercises: Mapped[list[str]] = mapped_column(
        JSONB, nullable=False, default=list, server_default=text("'[]'::jsonb")
    )
    bodyweight_kg: Mapped[Decimal | None] = mapped_column(Numeric(7, 2))
    injury_notes: Mapped[str | None] = mapped_column(Text)
    unit_system: Mapped[str] = mapped_column(
        String(16), nullable=False, default="metric", server_default="metric"
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now()
    )