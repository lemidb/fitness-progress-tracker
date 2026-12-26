"""
Fitness AI — FastAPI application entry point.

Run with:
    uvicorn src.main:app --reload --host 0.0.0.0 --port 8000

Docs:
    http://localhost:8000/docs   (Swagger UI)
    http://localhost:8000/redoc  (ReDoc)
"""
from __future__ import annotations

import logging
import time
import traceback
from contextlib import asynccontextmanager
from datetime import datetime, timezone

import structlog
from fastapi import FastAPI, Request, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from src.api.v1.routes.auth import router as auth_router
from src.api.v1.routes.ai import router as ai_router
from src.api.v1.routes.calendar import router as calendar_router
from src.api.v1.routes.exercises import router as exercises_router
from src.api.v1.routes.workout import router as workout_router
from src.core.config import get_settings
from src.data.database import DATABASE_ERRORS, close_db, describe_db_error, init_db

settings = get_settings()

# ── Structured logging ────────────────────────────────────────────────────────

structlog.configure(
    processors=[
        structlog.stdlib.add_log_level,
        structlog.stdlib.PositionalArgumentsFormatter(),
        structlog.processors.TimeStamper(fmt="iso"),
        structlog.processors.StackInfoRenderer(),
        structlog.dev.ConsoleRenderer() if settings.debug_enabled else structlog.processors.JSONRenderer(),
    ],
    wrapper_class=structlog.stdlib.BoundLogger,
    context_class=dict,
    logger_factory=structlog.stdlib.LoggerFactory(),
)
logging.basicConfig(level=logging.DEBUG if settings.debug_enabled else logging.INFO)
logging.getLogger("sqlalchemy.engine").setLevel(logging.WARNING)
logging.getLogger("httpx").setLevel(logging.WARNING)
logging.getLogger("httpcore").setLevel(logging.WARNING)
log = structlog.get_logger()


# ── Lifespan ──────────────────────────────────────────────────────────────────

@asynccontextmanager
async def lifespan(app: FastAPI):
    log.info("Starting Fitness AI API", env=settings.app_env, version=settings.app_version)
    await init_db()
    # Phase 2+: initialise ML models here
    # Phase 2+: warm up LSTM inference engine
    # Phase 3+: load MediaPipe pose detector
    yield
    await close_db()
    log.info("Shutting down Fitness AI API")


# ── App ───────────────────────────────────────────────────────────────────────

app = FastAPI(
    title=settings.app_title,
    version=settings.app_version,
    description=(
        "Fitness tracking API using Supabase Auth for identity and PostgreSQL "
        "for exercise catalogs, workouts, history, and progress."
    ),
    docs_url="/docs",
    redoc_url="/redoc" if settings.debug_enabled else None,
    lifespan=lifespan,
)

# ── Request timing and last-resort errors ─────────────────────────────────────


def _error_location(exc: BaseException) -> list[str]:
    """Where an exception was raised, without its message or any variable values."""
    return [f"{frame.filename}:{frame.lineno} {frame.name}" for frame in traceback.extract_tb(exc.__traceback__)[-8:]]


@app.middleware("http")
async def add_process_time(request: Request, call_next):
    start = time.perf_counter()
    try:
        response = await call_next(request)
    except Exception as exc:
        # Handled here rather than in an exception handler: Starlette re-raises after
        # those, and the server would then log the message, which can hold user data.
        log.error(
            "Unhandled exception",
            method=request.method,
            path=request.url.path,
            error_type=type(exc).__name__,
            location=_error_location(exc),
        )
        response = JSONResponse(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            content={"detail": "Internal server error."},
        )
    duration_ms = (time.perf_counter() - start) * 1000
    response.headers["X-Process-Time-Ms"] = f"{duration_ms:.1f}"
    log.debug("request", method=request.method, path=request.url.path, ms=round(duration_ms, 1))
    return response


# ── CORS ──────────────────────────────────────────────────────────────────────
# Added last so it wraps everything, including error responses. Auth uses bearer
# tokens, not cookies, so credentialed CORS stays off.

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.allowed_cors_origins,
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


# ── Database errors ───────────────────────────────────────────────────────────

async def database_error_handler(request: Request, exc: Exception) -> JSONResponse:
    log.error(
        "Database request failed",
        method=request.method,
        path=request.url.path,
        error=describe_db_error(exc),
        location=_error_location(exc),
    )
    return JSONResponse(
        status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
        content={"detail": "The database is temporarily unavailable. Try again shortly."},
    )


for _error_type in DATABASE_ERRORS:
    app.add_exception_handler(_error_type, database_error_handler)


# ── Routers ───────────────────────────────────────────────────────────────────

app.include_router(auth_router, prefix="/api/v1")
app.include_router(calendar_router, prefix="/api/v1")
app.include_router(ai_router, prefix="/api/v1")
app.include_router(exercises_router, prefix="/api/v1")
app.include_router(workout_router, prefix="/api/v1")


# ── Health & root ─────────────────────────────────────────────────────────────

@app.get("/", tags=["meta"])
async def root():
    return {
        "name": settings.app_title,
        "version": settings.app_version,
        "docs": "/docs",
        "health": "/health",
    }


@app.get("/health", tags=["meta"])
async def health():
    return {
        "status": "healthy",
        "version": settings.app_version,
        "environment": settings.app_env,
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }
