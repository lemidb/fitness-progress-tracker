"""Error contract shared with the mobile app.

Every error response is `{"detail": ..., "code": ..., "request_id": ...}`:
- `detail`: fixed, safe text from this file (a list of issues for `validation_error`).
- `code`: stable; clients choose their own copy from it.
- `request_id`: matches the `X-Request-ID` header and the server log lines.

Causes (exception text, SQL, provider replies) belong in logs, never in a response.
"""
from __future__ import annotations

import logging
from contextvars import ContextVar
from enum import Enum

from fastapi import HTTPException
from pydantic import BaseModel

from src.core.log_safety import redact_record


class ErrorCode(str, Enum):
    # Generic, also used as the default for a bare HTTP status.
    BAD_REQUEST = "bad_request"
    AUTH_REQUIRED = "auth_required"
    FORBIDDEN = "forbidden"
    NOT_FOUND = "not_found"
    METHOD_NOT_ALLOWED = "method_not_allowed"
    CONFLICT = "conflict"
    VALIDATION_ERROR = "validation_error"
    RATE_LIMITED = "rate_limited"
    INTERNAL_ERROR = "internal_error"
    SERVICE_UNAVAILABLE = "service_unavailable"
    # Infrastructure
    SESSION_EXPIRED = "session_expired"
    AUTH_UNAVAILABLE = "auth_unavailable"
    DATABASE_UNAVAILABLE = "database_unavailable"
    FEATURE_UNAVAILABLE = "feature_unavailable"
    # Profile and account
    PROFILE_SAVE_FAILED = "profile_save_failed"
    USERNAME_SAVE_FAILED = "username_save_failed"
    USERNAME_REJECTED = "username_rejected"
    ACCOUNT_DELETION_FAILED = "account_deletion_failed"
    ACCOUNT_DELETION_INCOMPLETE = "account_deletion_incomplete"
    # Workouts, exercises, calendar
    WORKOUT_SAVE_FAILED = "workout_save_failed"
    WORKOUT_NOT_FOUND = "workout_not_found"
    WORKOUT_IN_FUTURE = "workout_in_future"
    EXERCISE_NOT_FOUND = "exercise_not_found"
    EXERCISE_EXISTS = "exercise_exists"
    NO_EXERCISE_HISTORY = "no_exercise_history"
    INVALID_DATE_RANGE = "invalid_date_range"
    EVENT_SAVE_FAILED = "event_save_failed"
    # Form analysis
    VIDEO_REQUIRED = "video_required"
    VIDEO_TOO_LARGE = "video_too_large"
    VIDEO_UNSUPPORTED = "video_unsupported"
    VIDEO_URL_INVALID = "video_url_invalid"
    VIDEO_NOT_ACCESSIBLE = "video_not_accessible"
    MOVEMENT_NOT_VISIBLE = "movement_not_visible"
    ANALYSIS_BUSY = "analysis_busy"
    ANALYSIS_FAILED = "analysis_failed"
    ANALYSIS_TIMEOUT = "analysis_timeout"
    ANALYSIS_INTERRUPTED = "analysis_interrupted"


ERROR_CATALOG: dict[ErrorCode, tuple[int, str]] = {
    ErrorCode.BAD_REQUEST: (400, "The request could not be processed."),
    ErrorCode.AUTH_REQUIRED: (401, "Authentication required."),
    ErrorCode.SESSION_EXPIRED: (401, "The session is invalid or has expired."),
    ErrorCode.FORBIDDEN: (403, "You do not have access to this."),
    ErrorCode.NOT_FOUND: (404, "Not found."),
    ErrorCode.WORKOUT_NOT_FOUND: (404, "Workout not found."),
    ErrorCode.EXERCISE_NOT_FOUND: (404, "Exercise not found."),
    ErrorCode.NO_EXERCISE_HISTORY: (404, "No workout history found for this exercise."),
    ErrorCode.ANALYSIS_INTERRUPTED: (404, "The analysis stopped before it finished."),
    ErrorCode.METHOD_NOT_ALLOWED: (405, "Method not allowed."),
    ErrorCode.CONFLICT: (409, "This conflicts with existing data."),
    ErrorCode.EXERCISE_EXISTS: (409, "You already have an exercise with this name."),
    ErrorCode.VIDEO_TOO_LARGE: (413, "The video exceeds the 100 MB limit."),
    ErrorCode.VIDEO_UNSUPPORTED: (415, "Unsupported video format. Use MP4, MOV or WebM."),
    ErrorCode.VALIDATION_ERROR: (422, "Some values are invalid."),
    ErrorCode.USERNAME_REJECTED: (422, "This username could not be used."),
    ErrorCode.WORKOUT_IN_FUTURE: (422, "The workout start time cannot be in the future."),
    ErrorCode.INVALID_DATE_RANGE: (422, "The end must be after the start."),
    ErrorCode.VIDEO_REQUIRED: (422, "Provide either a video or a video link."),
    ErrorCode.VIDEO_URL_INVALID: (422, "The link must be a public YouTube video."),
    ErrorCode.VIDEO_NOT_ACCESSIBLE: (422, "The video could not be opened. It must be public."),
    ErrorCode.MOVEMENT_NOT_VISIBLE: (422, "The movement was not clearly visible, so no score was given."),
    ErrorCode.RATE_LIMITED: (429, "Too many requests. Try again shortly."),
    ErrorCode.INTERNAL_ERROR: (500, "Internal server error."),
    ErrorCode.ACCOUNT_DELETION_FAILED: (502, "The account could not be deleted."),
    ErrorCode.ANALYSIS_FAILED: (502, "The video could not be analyzed."),
    ErrorCode.SERVICE_UNAVAILABLE: (503, "The service is temporarily unavailable. Try again shortly."),
    ErrorCode.AUTH_UNAVAILABLE: (503, "Sign-in could not be checked. Try again shortly."),
    ErrorCode.DATABASE_UNAVAILABLE: (503, "Data is temporarily unavailable. Try again shortly."),
    ErrorCode.FEATURE_UNAVAILABLE: (503, "This feature is not available right now."),
    ErrorCode.PROFILE_SAVE_FAILED: (503, "The profile could not be saved."),
    ErrorCode.USERNAME_SAVE_FAILED: (503, "The profile was saved, but the username was not."),
    ErrorCode.ACCOUNT_DELETION_INCOMPLETE: (503, "The account was deleted, but some data still has to be removed."),
    ErrorCode.WORKOUT_SAVE_FAILED: (503, "The workout could not be saved."),
    ErrorCode.EVENT_SAVE_FAILED: (503, "The calendar event could not be saved."),
    ErrorCode.ANALYSIS_BUSY: (503, "Form analysis is busy. Try again shortly."),
    ErrorCode.ANALYSIS_TIMEOUT: (504, "The video took too long to process. Try a shorter clip."),
}

_DEFAULT_CODES = {
    400: ErrorCode.BAD_REQUEST,
    401: ErrorCode.AUTH_REQUIRED,
    403: ErrorCode.FORBIDDEN,
    404: ErrorCode.NOT_FOUND,
    405: ErrorCode.METHOD_NOT_ALLOWED,
    409: ErrorCode.CONFLICT,
    422: ErrorCode.VALIDATION_ERROR,
    429: ErrorCode.RATE_LIMITED,
    503: ErrorCode.SERVICE_UNAVAILABLE,
}


def default_code(status_code: int) -> ErrorCode:
    """Code for an error raised without one, e.g. by the framework."""
    if status_code >= 500:
        return _DEFAULT_CODES.get(status_code, ErrorCode.INTERNAL_ERROR)
    return _DEFAULT_CODES.get(status_code, ErrorCode.BAD_REQUEST)


class ApiError(HTTPException):
    """An error from the catalog. Status and text come only from there."""

    def __init__(self, code: ErrorCode, headers: dict[str, str] | None = None) -> None:
        status_code, message = ERROR_CATALOG[code]
        super().__init__(status_code=status_code, detail=message, headers=headers)
        self.code = code


class ErrorResponse(BaseModel):
    detail: str
    code: ErrorCode
    request_id: str


# ── Correlation ID ────────────────────────────────────────────────────────────

request_id_var: ContextVar[str] = ContextVar("request_id", default="-")


def install_request_id_logging() -> None:
    """Make `%(request_id)s` available on every log record, and mask secrets in it."""
    previous = logging.getLogRecordFactory()
    if getattr(previous, "adds_request_id", False):
        return

    def factory(*args, **kwargs):
        record = previous(*args, **kwargs)
        record.request_id = request_id_var.get()
        redact_record(record)
        return record

    factory.adds_request_id = True
    logging.setLogRecordFactory(factory)
