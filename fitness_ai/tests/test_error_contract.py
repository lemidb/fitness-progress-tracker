"""Every error response is structured and never carries internal text."""
from __future__ import annotations

import logging
import re

import pytest
from fastapi import APIRouter, HTTPException
from fastapi.testclient import TestClient
from sqlalchemy.exc import OperationalError

from src.api.middleware.auth import get_current_user
from src.core.errors import ERROR_CATALOG, ApiError, ErrorCode
from src.data.database import get_db
from src.main import app

USER = "11111111-1111-4111-8111-111111111111"
SECRET = "SELECT * FROM users WHERE email='sam@example.com' password=hunter2"
INTERNAL_WORDS = re.compile(
    r"supabase|gemini|postgres|sqlalchemy|asyncpg|sql\b|exception|traceback|_MODE|null|[{}<>]", re.IGNORECASE
)


@pytest.fixture
def client():
    """The real app plus routes that fail in each way."""
    routes = list(app.router.routes)
    router = APIRouter()

    @router.get("/_fail/{kind}")
    async def fail(kind: str):
        if kind == "crash":
            raise RuntimeError(SECRET)
        if kind == "database":
            raise OperationalError(SECRET, {}, Exception(SECRET))
        if kind == "plain503":
            raise HTTPException(status_code=503, detail=SECRET)
        if kind == "plain418":
            raise HTTPException(status_code=418, detail=SECRET)
        raise ApiError(ErrorCode.ANALYSIS_BUSY, headers={"Retry-After": "30"})

    app.include_router(router)
    app.dependency_overrides[get_current_user] = lambda: USER
    app.dependency_overrides[get_db] = lambda: None
    yield TestClient(app, raise_server_exceptions=False)
    app.dependency_overrides.clear()
    app.router.routes[:] = routes


@pytest.mark.parametrize(
    ("path", "status", "code"),
    [
        ("/_fail/crash", 500, "internal_error"),
        ("/_fail/database", 503, "database_unavailable"),
        ("/_fail/plain503", 503, "service_unavailable"),
        ("/_fail/plain418", 418, "bad_request"),
        ("/_fail/busy", 503, "analysis_busy"),
        ("/no-such-route", 404, "not_found"),
    ],
)
def test_failures_are_structured_and_safe(client, caplog, path, status, code):
    with caplog.at_level(logging.DEBUG):
        response = client.get(path)
    body = response.json()
    assert response.status_code == status
    assert set(body) == {"detail", "code", "request_id"}
    assert body["code"] == code
    assert body["detail"] == ERROR_CATALOG[ErrorCode(code)][1]
    assert body["request_id"] == response.headers["X-Request-ID"]
    assert "hunter2" not in response.text + caplog.text
    if status >= 500:
        # The ID the client reports finds the matching server log line.
        assert any(getattr(r, "request_id", None) == body["request_id"] and r.levelno >= logging.ERROR for r in caplog.records)


def test_retry_after_header_is_kept(client):
    assert client.get("/_fail/busy").headers["Retry-After"] == "30"


def test_each_request_gets_its_own_id(client):
    ids = {client.get("/health", headers={"X-Request-ID": "forged"}).headers["X-Request-ID"] for _ in range(3)}
    assert len(ids) == 3 and "forged" not in ids


def test_validation_errors_name_fields_without_echoing_values(client):
    response = client.post("/api/v1/workout/log", json={"started_at": "hunter2", "entries": "hunter2"})
    body = response.json()
    assert response.status_code == 422
    assert body["code"] == "validation_error"
    assert {issue["loc"][-1] for issue in body["detail"]} == {"started_at", "entries"}
    assert all(set(issue) == {"type", "loc", "msg"} for issue in body["detail"])
    assert "hunter2" not in response.text


def test_catalog_covers_every_code_with_plain_text():
    assert set(ERROR_CATALOG) == set(ErrorCode)
    for status, detail in ERROR_CATALOG.values():
        assert 400 <= status < 600
        assert not INTERNAL_WORDS.search(detail), detail
