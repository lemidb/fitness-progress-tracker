from __future__ import annotations

import logging
import socket
from collections.abc import AsyncGenerator
from uuid import uuid4

import asyncpg
from sqlalchemy import text
from sqlalchemy.engine import URL, make_url
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.ext.asyncio import (
    AsyncEngine,
    AsyncSession,
    async_sessionmaker,
    create_async_engine,
)
from sqlalchemy.orm import DeclarativeBase

from src.core.config import get_settings
from src.core.errors import ApiError, ErrorCode

logger = logging.getLogger(__name__)

# Everything a request can raise when the database is down or rejects a statement.
# Failures while connecting are not wrapped by SQLAlchemy.
DATABASE_ERRORS: tuple[type[Exception], ...] = (
    SQLAlchemyError,
    asyncpg.PostgresError,
    ConnectionError,
    TimeoutError,
    socket.gaierror,
)


def describe_db_error(exc: BaseException) -> str:
    """Error type and SQLSTATE only: PostgreSQL messages can quote the user's row values."""
    original = getattr(exc, "orig", None) or exc
    sqlstate = getattr(original, "sqlstate", None)
    return f"{type(exc).__name__} (sqlstate={sqlstate or 'unknown'})"


class Base(DeclarativeBase):
    pass


engine: AsyncEngine | None = None
session_factory: async_sessionmaker[AsyncSession] | None = None


def normalize_async_database_url(database_url: str) -> URL:
    """Normalize Supabase's generic PostgreSQL URI for SQLAlchemy asyncpg."""
    url = make_url(database_url)
    if url.drivername in {"postgres", "postgresql"}:
        url = url.set(drivername="postgresql+asyncpg")
    elif url.drivername != "postgresql+asyncpg":
        raise ValueError("DATABASE_URL must use PostgreSQL with the asyncpg driver")

    if url.host and ("supabase" in url.host or "pooler" in url.host):
        query = dict(url.query)
        sslmode = query.pop("sslmode", None)
        query.setdefault("ssl", sslmode or "require")
        url = url.set(query=query)
    return url


def get_engine() -> AsyncEngine:
    global engine, session_factory
    if engine is None:
        database_url = get_settings().database_url
        if not database_url:
            raise RuntimeError("DATABASE_URL must point to the Supabase PostgreSQL database")
        try:
            async_url = normalize_async_database_url(database_url)
        except ValueError as exc:
            raise RuntimeError(str(exc)) from exc
        connect_args = (
            {
                # The pooler can run each transaction on a different server connection,
                # where a cached statement doesn't exist. asyncpg and SQLAlchemy each
                # keep their own cache, and both must be off.
                "statement_cache_size": 0,
                "prepared_statement_cache_size": 0,
                "prepared_statement_name_func": lambda: f"__asyncpg_{uuid4()}__",
            }
            if async_url.host and ("supabase" in async_url.host or "pooler" in async_url.host)
            else {}
        )
        engine = create_async_engine(
            async_url,
            echo=False,
            pool_pre_ping=True,
            hide_parameters=True,
            connect_args=connect_args,
        )
        session_factory = async_sessionmaker(engine, class_=AsyncSession, expire_on_commit=False)
    return engine


async def get_db() -> AsyncGenerator[AsyncSession, None]:
    try:
        get_engine()
    except RuntimeError as exc:
        logger.error("Database configuration is missing or invalid")
        raise ApiError(ErrorCode.DATABASE_UNAVAILABLE) from exc
    assert session_factory is not None
    async with session_factory() as session:
        yield session


async def init_db() -> None:
    from src.data import models  # noqa: F401

    async with get_engine().connect() as conn:
        await conn.execute(text("SELECT 1"))


async def close_db() -> None:
    global engine, session_factory
    if engine is not None:
        await engine.dispose()
        engine = None
        session_factory = None
