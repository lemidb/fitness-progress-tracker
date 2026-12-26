"""Form checks that run in the background while the app asks how they are going.

A check can take minutes, too long for one silent request: phones and proxies drop
idle connections, and the app then never hears the outcome.

Checks live in this process only (the API runs as one worker). After a restart a
check is unknown, which the app reports as interrupted.
"""
from __future__ import annotations

import asyncio
import logging
import time
import uuid
from collections.abc import Awaitable, Callable
from dataclasses import dataclass, field
from typing import Generic, Literal, TypeVar

from src.core.errors import ApiError, ErrorCode

logger = logging.getLogger(__name__)

T = TypeVar("T")

# Well past any normal analysis; only stops a check that would never end.
MAX_SECONDS = 20 * 60
# How long an outcome stays available, e.g. for a phone that was locked meanwhile.
KEEP_SECONDS = 30 * 60


@dataclass
class FormCheck(Generic[T]):
    user_id: str
    id: str = field(default_factory=lambda: uuid.uuid4().hex)
    status: Literal["processing", "retrying", "done", "failed"] = "processing"
    result: T | None = None
    error: ErrorCode | None = None
    finished_at: float | None = None
    task: asyncio.Task[None] | None = None

    def mark_retrying(self) -> None:
        self.status = "retrying"


_checks: dict[str, FormCheck] = {}


def start(user_id: str, analyze: Callable[[FormCheck[T]], Awaitable[T]]) -> FormCheck[T]:
    """Run `analyze` in the background. A user's earlier check is dropped."""
    now = time.monotonic()
    for old in list(_checks.values()):
        expired = old.finished_at is not None and now - old.finished_at > KEEP_SECONDS
        if expired or old.user_id == user_id:
            del _checks[old.id]
            if old.task is not None:
                old.task.cancel()
    check: FormCheck[T] = FormCheck(user_id=user_id)
    _checks[check.id] = check
    check.task = asyncio.create_task(_run(check, analyze))
    return check


def get(user_id: str, check_id: str) -> FormCheck:
    check = _checks.get(check_id)
    if check is None or check.user_id != user_id:
        raise ApiError(ErrorCode.ANALYSIS_INTERRUPTED)
    return check


async def _run(check: FormCheck[T], analyze: Callable[[FormCheck[T]], Awaitable[T]]) -> None:
    started = time.monotonic()
    try:
        async with asyncio.timeout(MAX_SECONDS):
            check.result = await analyze(check)
        check.status = "done"
    except ApiError as exc:
        check.error = exc.code
    except TimeoutError:
        check.error = ErrorCode.ANALYSIS_TIMEOUT
    except Exception as exc:  # Nothing may leave the app waiting.
        logger.error("Form check crashed: %s", type(exc).__name__)
        check.error = ErrorCode.ANALYSIS_FAILED
    if check.error is not None:
        check.status = "failed"
    check.finished_at = time.monotonic()
    logger.info(
        "Form check finished: status=%s code=%s seconds=%.0f",
        check.status,
        check.error.value if check.error else None,
        check.finished_at - started,
    )
