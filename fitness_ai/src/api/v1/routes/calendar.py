from __future__ import annotations

import uuid
from datetime import datetime, timedelta, timezone
from typing import Annotated, Any
import logging

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.api.middleware.auth import get_current_user
from src.core.models.phase2_schemas import (
    CalendarEventCreate,
    CalendarEventResponse,
)
from src.data.database import describe_db_error, get_db
from src.data.models.fitness import CalendarEvent

router = APIRouter(prefix="/calendar", tags=["calendar"])
logger = logging.getLogger(__name__)


def _user_uuid(user_id: str) -> uuid.UUID:
    try:
        return uuid.UUID(user_id)
    except ValueError as exc:
        raise HTTPException(status_code=401, detail="Invalid Supabase user ID") from exc


def _response(event: CalendarEvent) -> CalendarEventResponse:
    return CalendarEventResponse(
        id=str(event.id),
        title=event.title,
        start=event.start_time,
        end=event.end_time,
        description=event.description,
        location=event.location,
        type=event.exercise_type,
        estimated_duration_min=event.estimated_duration_min,
        estimated_volume=event.estimated_volume,
        ai_insights=event.ai_insights,
        source=event.source,
    )


@router.get("/events", response_model=list[CalendarEventResponse])
async def get_events(
    current_user: Annotated[str, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    days_ahead: Annotated[int, Query()] = 7,
    start_at: datetime | None = None,
    end_at: datetime | None = None,
) -> list[CalendarEventResponse]:
    """List only the current user's scheduled events in a bounded time range."""
    if days_ahead not in {7, 14, 30}:
        raise HTTPException(status_code=422, detail="days_ahead must be 7, 14, or 30")
    start = start_at or datetime.now(timezone.utc)
    end = end_at or start + timedelta(days=days_ahead)
    if start.tzinfo is None:
        start = start.replace(tzinfo=timezone.utc)
    if end.tzinfo is None:
        end = end.replace(tzinfo=timezone.utc)
    if end <= start:
        raise HTTPException(status_code=422, detail="end_at must be later than start_at")

    result = await db.execute(
        select(CalendarEvent)
        .where(
            CalendarEvent.user_id == _user_uuid(current_user),
            CalendarEvent.start_time < end,
            CalendarEvent.end_time >= start,
        )
        .order_by(CalendarEvent.start_time.asc())
    )
    return [_response(event) for event in result.scalars().all()]


@router.post("/events", response_model=CalendarEventResponse, status_code=status.HTTP_201_CREATED)
async def create_event(
    payload: CalendarEventCreate,
    current_user: Annotated[str, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> CalendarEventResponse:
    """Create a manually scheduled event owned by the authenticated user."""
    event = CalendarEvent(
        user_id=_user_uuid(current_user),
        title=payload.title,
        start_time=payload.start,
        end_time=payload.end,
        description=payload.description,
        location=payload.location,
        exercise_type=payload.type,
        estimated_duration_min=payload.estimated_duration_min,
        estimated_volume=payload.estimated_volume,
        ai_insights={},
        source="manual",
    )
    db.add(event)
    try:
        await db.commit()
        await db.refresh(event)
    except Exception as exc:
        await db.rollback()
        logger.error("Calendar event insert failed for user=%s: %s", current_user, describe_db_error(exc))
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Calendar event could not be saved",
        ) from exc
    return _response(event)


# Google Calendar synchronization is intentionally deferred for the MVP.