"""Supabase Auth token verification dependencies."""
from __future__ import annotations

import logging
from typing import Annotated, Any

import httpx
from fastapi import Depends, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from src.core.config import get_settings
from src.core.errors import ApiError, ErrorCode

logger = logging.getLogger(__name__)
bearer_scheme = HTTPBearer(auto_error=False)


async def get_supabase_user(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(bearer_scheme)],
) -> dict[str, Any]:
    """Validate the bearer token with Supabase Auth and return its user record."""
    settings = get_settings()
    if credentials is None:
        raise ApiError(ErrorCode.AUTH_REQUIRED, headers={"WWW-Authenticate": "Bearer"})
    if not settings.supabase_url or not settings.supabase_anon_key:
        raise ApiError(ErrorCode.AUTH_UNAVAILABLE)

    try:
        async with httpx.AsyncClient(timeout=5.0) as client:
            response = await client.get(
                f"{settings.supabase_url.rstrip('/')}/auth/v1/user",
                headers={
                    "apikey": settings.supabase_anon_key,
                    "Authorization": f"Bearer {credentials.credentials}",
                },
            )
    except httpx.HTTPError as exc:
        raise ApiError(ErrorCode.AUTH_UNAVAILABLE) from exc

    # Only a definite rejection means the token is bad. Rate limits and outages must not
    # look like a 401, or clients would sign the user out.
    if response.status_code not in {200, 400, 401, 403, 404}:
        logger.warning("Supabase Auth token check failed with status=%s", response.status_code)
        raise ApiError(ErrorCode.AUTH_UNAVAILABLE)
    if response.status_code != status.HTTP_200_OK:
        raise ApiError(ErrorCode.SESSION_EXPIRED, headers={"WWW-Authenticate": "Bearer"})

    user = response.json()
    if not user.get("id"):
        raise ApiError(ErrorCode.SESSION_EXPIRED, headers={"WWW-Authenticate": "Bearer"})
    return user


async def get_current_user(user: Annotated[dict[str, Any], Depends(get_supabase_user)]) -> str:
    """Return the authenticated Supabase user ID for ownership scoping."""
    return str(user["id"])
