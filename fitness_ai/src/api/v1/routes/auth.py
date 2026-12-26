"""Profile endpoint backed by the verified Supabase Auth identity."""
from __future__ import annotations

import logging
from typing import Annotated, Any
from uuid import UUID

import httpx
from fastapi import APIRouter, Depends, HTTPException, Request, status
from pydantic import BaseModel
from sqlalchemy import select, text
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.ext.asyncio import AsyncSession

from src.api.middleware.auth import get_supabase_user
from src.core.config import get_settings
from src.data.database import describe_db_error, get_db
from src.data.models.training_profile import UserTrainingProfile as UserTrainingProfileRow
from src.core.models.phase2_schemas import UserTrainingProfileResponse, UserTrainingProfileUpdate

router = APIRouter(prefix="/auth", tags=["auth"])
logger = logging.getLogger(__name__)

_UNLINKED_USER_DATA_TABLES = (
    "legacy_workout_sets",
    "legacy_history_records",
    "user_profiles",
    "google_tokens",
)


class UserProfile(BaseModel):
    user_id: str
    username: str | None = None
    email: str | None = None


def _display_username(user: dict) -> str | None:
    """Return the chosen username, else the name supplied by an OAuth provider.

    Google users have no ``username`` until they set one. Provider names are fitted
    to the username limits so clients can offer them back as an editable default.
    """
    metadata = user.get("user_metadata") or {}
    for key in ("username", "name", "full_name"):
        value = metadata.get(key)
        if isinstance(value, str):
            cleaned = " ".join(value.split())[:50].rstrip()
            if len(cleaned) >= 2:
                return cleaned
    return None


class AccountDeletionResponse(BaseModel):
    deleted: bool
    message: str


@router.get("/me", response_model=UserProfile)
async def me(user: Annotated[dict, Depends(get_supabase_user)]) -> UserProfile:
    """Return the currently authenticated Supabase user profile."""
    return UserProfile(
        user_id=str(user["id"]),
        username=_display_username(user),
        email=user.get("email"),
    )


@router.delete("/account", response_model=AccountDeletionResponse)
async def delete_account(
    user: Annotated[dict, Depends(get_supabase_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> AccountDeletionResponse:
    """Permanently delete the authenticated user's Supabase and application data."""
    settings = get_settings()
    if not settings.supabase_url or not settings.supabase_service_role_key:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Supabase account deletion is not configured",
        )

    user_id = str(UUID(user["id"]))
    try:
        orphan_tables = await db.execute(
            text(
                """
                SELECT DISTINCT table_column.table_name
                FROM information_schema.columns AS table_column
                WHERE table_column.table_schema = 'public'
                  AND table_column.column_name = 'user_id'
                  AND table_column.table_name IN (
                      'legacy_workout_sets',
                      'legacy_history_records',
                      'user_profiles',
                      'google_tokens'
                  )
                  AND NOT EXISTS (
                      SELECT 1
                      FROM pg_constraint AS constraint_row
                      WHERE constraint_row.contype = 'f'
                        AND constraint_row.conrelid =
                            to_regclass(format('%I.%I', table_column.table_schema, table_column.table_name))
                        AND constraint_row.confrelid = 'auth.users'::regclass
                  )
                """
            )
        )
        for table_name in orphan_tables.scalars().all():
            if table_name not in _UNLINKED_USER_DATA_TABLES:
                raise RuntimeError("Unexpected table returned during account cleanup")
            await db.execute(
                text(
                    f'DELETE FROM public."{table_name}" '
                    "WHERE user_id::text = :user_id"
                ),
                {"user_id": user_id},
            )
    except (SQLAlchemyError, RuntimeError) as exc:
        await db.rollback()
        logger.error("Could not prepare account data deletion for user=%s: %s", user_id, describe_db_error(exc))
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Account data could not be prepared for deletion",
        ) from exc

    try:
        async with httpx.AsyncClient(timeout=30.0) as client:
            response = await client.delete(
                f"{settings.supabase_url.rstrip('/')}/auth/v1/admin/users/{user_id}",
                headers={
                    "apikey": settings.supabase_service_role_key,
                    "Authorization": f"Bearer {settings.supabase_service_role_key}",
                },
            )
    except httpx.HTTPError as exc:
        await db.rollback()
        logger.warning("Supabase account deletion request failed for user=%s", user_id)
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Supabase account deletion is temporarily unavailable",
        ) from exc

    if response.status_code not in {200, 204}:
        await db.rollback()
        logger.warning(
            "Supabase Admin API rejected account deletion for user=%s with status=%s",
            user_id,
            response.status_code,
        )
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Supabase could not delete the account",
        )

    try:
        await db.commit()
    except SQLAlchemyError as exc:
        await db.rollback()
        logger.error(
            "Supabase account was deleted but legacy data cleanup failed for user=%s: %s",
            user_id,
            describe_db_error(exc),
        )
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=(
                "The Supabase account was deleted, but remaining data cleanup failed; "
                "contact support"
            ),
        ) from exc

    return AccountDeletionResponse(
        deleted=True,
        message="Your account and associated data have been permanently deleted.",
    )


def _profile_response(user: dict, profile: UserTrainingProfileRow | None) -> UserTrainingProfileResponse:
    return UserTrainingProfileResponse(
        user_id=str(user["id"]),
        username=_display_username(user),
        email=user.get("email"),
        goal=profile.goal if profile else None,
        age=profile.age if profile else None,
        biological_sex=profile.biological_sex if profile else None,
        height_cm=float(profile.height_cm) if profile and profile.height_cm is not None else None,
        weekly_training_days=profile.weekly_training_days if profile else None,
        experience_level=profile.experience_level if profile else None,
        training_style=profile.training_style if profile else None,
        session_duration_min=profile.session_duration_min if profile else None,
        available_equipment=(profile.available_equipment or []) if profile else [],
        preferred_muscle_groups=(profile.preferred_muscle_groups or []) if profile else [],
        avoid_muscle_groups=(profile.avoid_muscle_groups or []) if profile else [],
        avoid_exercises=(profile.avoid_exercises or []) if profile else [],
        bodyweight_kg=float(profile.bodyweight_kg) if profile and profile.bodyweight_kg is not None else None,
        unit_system=(profile.unit_system or "metric") if profile else "metric",
        injury_notes=profile.injury_notes if profile else None,
    )


@router.get("/profile", response_model=UserTrainingProfileResponse)
async def get_profile(
    user: Annotated[dict, Depends(get_supabase_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> UserTrainingProfileResponse:
    """Return the authenticated user's training profile and safe defaults."""
    result = await db.execute(
        select(UserTrainingProfileRow).where(UserTrainingProfileRow.user_id == UUID(user["id"]))
    )
    return _profile_response(user, result.scalar_one_or_none())


@router.patch("/profile", response_model=UserTrainingProfileResponse)
async def update_profile(
    payload: UserTrainingProfileUpdate,
    request: Request,
    user: Annotated[dict, Depends(get_supabase_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> UserTrainingProfileResponse:
    """Create or partially update the authenticated user's training preferences."""
    user_id = UUID(user["id"])
    result = await db.execute(
        select(UserTrainingProfileRow).where(UserTrainingProfileRow.user_id == user_id)
    )
    profile = result.scalar_one_or_none()
    if profile is None:
        profile = UserTrainingProfileRow(
            user_id=user_id,
            available_equipment=[],
            preferred_muscle_groups=[],
            avoid_muscle_groups=[],
            avoid_exercises=[],
            unit_system="metric",
        )
        db.add(profile)

    profile_values = payload.model_dump(exclude_unset=True)
    username = profile_values.pop("username", None)

    for field, value in profile_values.items():
        if field in {"available_equipment", "preferred_muscle_groups", "avoid_muscle_groups", "avoid_exercises"}:
            value = value or []
        elif field == "unit_system" and value is None:
            value = "metric"
        setattr(profile, field, value)

    try:
        await db.commit()
    except Exception as exc:
        await db.rollback()
        logger.error("Training profile save failed for user=%s: %s", user_id, describe_db_error(exc))
        raise HTTPException(status_code=503, detail="Training profile could not be saved") from exc

    if "username" in payload.model_fields_set:
        authorization = request.headers.get("authorization")
        settings = get_settings()
        if not authorization or not settings.supabase_url or not settings.supabase_anon_key:
            raise HTTPException(status_code=503, detail="Username could not be updated")

        metadata = dict(user.get("user_metadata") or {})
        # Supabase merges this into the stored metadata; an explicit null removes the key.
        metadata["username"] = username

        try:
            async with httpx.AsyncClient(timeout=5.0) as client:
                response = await client.put(
                    f"{settings.supabase_url.rstrip('/')}/auth/v1/user",
                    headers={
                        "apikey": settings.supabase_anon_key,
                        "Authorization": authorization,
                    },
                    json={"data": metadata},
                )
        except httpx.HTTPError as exc:
            raise HTTPException(status_code=503, detail="Username could not be updated") from exc

        if response.status_code == 429 or response.status_code >= 500:
            logger.warning("Supabase username update failed for user=%s with status=%s", user_id, response.status_code)
            raise HTTPException(status_code=503, detail="Username could not be updated")
        if response.status_code not in {200, 201}:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Supabase rejected the username update",
            )

        try:
            updated_user = response.json()
            updated_metadata = updated_user.get("user_metadata")
            if isinstance(updated_metadata, dict):
                metadata = updated_metadata
        except ValueError:
            pass

        user = dict(user)
        user["user_metadata"] = metadata

    return _profile_response(user, profile)

