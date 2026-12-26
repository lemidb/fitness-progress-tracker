"""Auth, ownership, error handling, log hygiene and data-integrity guards."""
from __future__ import annotations

import asyncio
import logging
from types import SimpleNamespace
from uuid import UUID

import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient
from pydantic import ValidationError
from sqlalchemy.dialects import postgresql
from sqlalchemy.exc import IntegrityError

from src.api.middleware import auth as auth_module
from src.api.middleware.auth import get_current_user, get_supabase_user
from src.api.v1.routes import ai as ai_module
from src.api.v1.routes.workout import get_history, get_progress, log_workout
from src.core.config import Settings
from src.core.models.phase2_schemas import CalendarEventCreate
from src.core.models.workout_schemas import (
    ExerciseCreateRequest,
    WorkoutEntryInput,
    WorkoutLogRequest,
    WorkoutSetInput,
)
from src.core.services.strength import estimate_one_rm
from src.data.database import describe_db_error, get_db
from src.main import app
from tests.contract_samples import USER_ID, FakeDatabase, FakeResult, make_session, sample_sessions

USER = str(USER_ID)
SECRET = "private-note-about-my-knee"


class RecordingDatabase(FakeDatabase):
    def __init__(self, *results):
        super().__init__(*results)
        self.queries = []

    async def execute(self, query, params=None):
        self.queries.append(query)
        return await super().execute(query)


@pytest.fixture
def override():
    before = dict(app.dependency_overrides)
    yield app.dependency_overrides
    app.dependency_overrides.clear()
    app.dependency_overrides.update(before)


# ── Every route requires a verified user ─────────────────────────────────────


def _api_routes():
    return sorted(
        (method, path) for path, item in app.openapi()["paths"].items()
        if path.startswith("/api/v1") for method in item
    )


@pytest.mark.parametrize("method,path", _api_routes())
def test_every_api_route_rejects_anonymous_requests(method, path):
    url = path.replace("{session_id}", str(UUID(int=1))).replace("{entry_id}", "1")
    url = url.replace("{exercise_id}", "x").replace("{exercise}", "x")

    response = TestClient(app).request(method, url)

    assert response.status_code == 401


def test_no_route_accepts_a_client_supplied_user_id_or_mounts_google_calendar():
    spec = app.openapi()
    names = {p["name"] for item in spec["paths"].values() for op in item.values() for p in op.get("parameters", [])}
    assert "user_id" not in names
    for name in ("WorkoutLogRequest", "UserTrainingProfileUpdate", "CalendarEventCreate", "ExerciseCreateRequest"):
        assert "user_id" not in spec["components"]["schemas"][name]["properties"]
    assert not any("google" in path for path in spec["paths"])


@pytest.mark.parametrize(
    "method,url",
    [
        ("delete", f"/api/v1/workout/sessions/{UUID(int=9)}"),
        ("delete", "/api/v1/workout/entries/9"),
        ("get", "/api/v1/exercises/custom-other"),
        ("delete", "/api/v1/exercises/custom-other"),
        ("get", "/api/v1/ai/insights?exercise=custom-other"),
        ("get", "/api/v1/workout/history"),
        ("get", "/api/v1/workout/export?format=json"),
        ("get", "/api/v1/workout/progress/Squat"),
        ("get", "/api/v1/ai/training-analysis"),
        ("get", "/api/v1/calendar/events"),
    ],
)
def test_lookups_are_scoped_to_the_authenticated_user(override, method, url):
    db = RecordingDatabase()
    override[get_current_user] = lambda: USER
    override[get_db] = lambda: db

    response = TestClient(app).request(method, url)

    compiled = db.queries[0].compile(dialect=postgresql.dialect())
    assert "user_id" in str(compiled.statement.whereclause)
    assert USER_ID in compiled.params.values()
    # Another user's row looks exactly like a missing one.
    assert response.status_code in ({200} if url.endswith(("history", "events", "json", "training-analysis")) else {404})


# ── Auth provider failures ───────────────────────────────────────────────────


@pytest.mark.parametrize(
    "upstream,expected", [(401, 401), (403, 401), (404, 401), (429, 503), (500, 503), (503, 503)]
)
def test_auth_outages_are_not_reported_as_bad_tokens(monkeypatch, upstream, expected):
    class Client:
        def __init__(self, *args, **kwargs):
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *args):
            return None

        async def get(self, *args, **kwargs):
            return SimpleNamespace(status_code=upstream, json=lambda: {})

    monkeypatch.setattr(auth_module.httpx, "AsyncClient", Client)
    monkeypatch.setattr(
        auth_module, "get_settings", lambda: SimpleNamespace(supabase_url="https://x.test", supabase_anon_key="k")
    )

    with pytest.raises(HTTPException) as error:
        asyncio.run(get_supabase_user(SimpleNamespace(credentials="token")))

    assert error.value.status_code == expected


# ── Errors never leak data to clients or logs ────────────────────────────────


def _integrity_error() -> IntegrityError:
    original = Exception(f"DETAIL: Failing row contains ({SECRET})")
    original.sqlstate = "23514"
    return IntegrityError("INSERT", {"notes": SECRET}, original)


@pytest.mark.parametrize("error,status", [(_integrity_error(), 503), (ConnectionRefusedError(SECRET), 503), (KeyError(SECRET), 500)])
def test_failures_do_not_leak_user_data(override, caplog, capfd, error, status):
    class BrokenDatabase:
        async def execute(self, query):
            raise error

    override[get_current_user] = lambda: USER
    override[get_db] = lambda: BrokenDatabase()

    with caplog.at_level(logging.DEBUG):
        response = TestClient(app).get("/api/v1/workout/history")

    assert response.status_code == status
    captured = capfd.readouterr()
    assert caplog.records
    for output in (response.text, caplog.text, captured.out, captured.err):
        assert SECRET not in output


def test_failed_save_logs_only_the_error_code(caplog):
    class BrokenCommit(FakeDatabase):
        async def commit(self):
            raise _integrity_error()

    request = WorkoutLogRequest.model_validate({"entries": [{"exercise": "Squat", "sets": [{"reps": 5, "weight_kg": 60}]}]})
    with pytest.raises(HTTPException) as error:
        asyncio.run(log_workout(request, USER, BrokenCommit(FakeResult([]))))

    assert error.value.status_code == 503
    assert "23514" in caplog.text
    assert SECRET not in caplog.text
    assert SECRET not in describe_db_error(_integrity_error())


# ── Production configuration ─────────────────────────────────────────────────


def test_production_never_uses_wildcard_cors_or_debug():
    unset = Settings(_env_file=None, app_env="production", app_debug=True, cors_origins="")
    wildcard = Settings(_env_file=None, app_env="Production", cors_origins="*, https://app.example.com/")

    assert unset.allowed_cors_origins == []
    assert unset.debug_enabled is False
    assert wildcard.allowed_cors_origins == ["https://app.example.com"]


def test_production_cors_ignores_local_and_plain_http_origins():
    local = "http://localhost:3000,https://localhost,https://127.0.0.1:8443,https://[::1],http://app.example.com,https://*.example.com"
    production = Settings(_env_file=None, app_env="production", cors_origins=f"{local},https://app.example.com")
    development = Settings(_env_file=None, app_env="development", cors_origins="http://localhost:3000")

    assert production.allowed_cors_origins == ["https://app.example.com"]
    assert development.allowed_cors_origins == ["http://localhost:3000"]


def test_debug_is_off_unless_requested(monkeypatch):
    monkeypatch.delenv("APP_DEBUG", raising=False)
    assert Settings(_env_file=None).debug_enabled is False


# ── Data integrity ───────────────────────────────────────────────────────────


def test_repeating_a_weight_entered_in_pounds_is_not_a_record():
    previous = make_session(1, 6, weight="61.23").entries[0]  # 135 lb as stored
    request = WorkoutLogRequest.model_validate(
        {"entries": [{"exercise": "Bench Press", "sets": [{"reps": 5, "weight_kg": 135 * 0.45359237}]}]}
    )

    response = asyncio.run(log_workout(request, USER, FakeDatabase(FakeResult([previous]))))

    assert response.insights[0].is_pr is False


@pytest.mark.parametrize(
    "build",
    [
        lambda: WorkoutEntryInput(exercise="   ", sets=[WorkoutSetInput(reps=1, weight_kg=1)]),
        lambda: ExerciseCreateRequest(name="   ", muscle_group="chest"),
        lambda: CalendarEventCreate(title="  ", start="2026-01-01T10:00:00Z", end="2026-01-01T11:00:00Z"),
    ],
)
def test_blank_names_are_rejected(build):
    with pytest.raises(ValidationError):
        build()


def _progress(sessions):
    entries = []
    for session in sessions:
        for entry in session.entries:
            entry.session = session
            entries.append(entry)
    return asyncio.run(get_progress("Bench Press", USER, FakeDatabase(FakeResult(entries)), days=365))


def test_progress_counts_sessions_not_entries():
    session = make_session(1, 6, weight="80")
    session.entries.append(make_session(1, 6, weight="90").entries[0])

    result = _progress([session])

    assert result["total_workouts"] == len(result["points"]) == 1
    assert result["max_weight"] == 90
    assert result["max_volume"] == 2 * (80 * 8 + 90 * 8)  # two sets per entry


def test_progress_never_projects_a_zero_or_negative_weight():
    falling = _progress([make_session(i, i + 5, weight=w) for i, w in ((1, "100"), (2, "60"), (3, "20"))])
    unloaded = _progress([make_session(i, i + 5, weight="0") for i in (1, 2, 3)])

    assert falling["trend"]["projected_weight"] is None
    assert unloaded["trend"]["projected_weight"] is None
    assert unloaded["prs"] == []


def test_projection_is_six_sessions_after_the_latest():
    result = _progress([make_session(i, i + 5, weight=str(80 + i)) for i in (1, 2, 3)])

    assert result["trend"]["projected_weight"] == pytest.approx(89)


def test_one_rm_ignores_epley_for_very_high_reps():
    assert estimate_one_rm(60, 30) == pytest.approx(120)
    assert estimate_one_rm(60, 50) == 60
    assert estimate_one_rm(0, 10) == 0


def test_history_filter_treats_wildcards_literally():
    db = RecordingDatabase(FakeResult(sample_sessions()))
    asyncio.run(get_history(USER, db, exercise="100%_", muscle_group=None, days=90, limit=50, offset=0))
    assert "100/%/_" in db.queries[0].compile(dialect=postgresql.dialect()).params.values()


# ── Form analysis honesty and cleanup ────────────────────────────────────────


def _gemini_settings(monkeypatch):
    monkeypatch.setattr(
        ai_module, "get_settings", lambda: SimpleNamespace(gemini_api_key="k", gemini_model="m", gemini_fallback_model="")
    )


class _Response:
    def __init__(self, status_code=200, payload=None, headers=None):
        self.status_code, self._payload, self.headers = status_code, payload or {}, headers or {}

    def json(self):
        return self._payload


def _client(monkeypatch, *, posts, get=None):
    deleted, queue = [], list(posts)

    class Client:
        def __init__(self, *args, **kwargs):
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *args):
            return None

        async def post(self, *args, **kwargs):
            return queue.pop(0)

        async def get(self, *args, **kwargs):
            return get

        async def delete(self, url, **kwargs):
            deleted.append(url)

    monkeypatch.setattr(ai_module.httpx, "AsyncClient", Client)
    return deleted


def test_unseen_movement_returns_422_instead_of_a_score(monkeypatch):
    _gemini_settings(monkeypatch)
    text = '{"movement_visible":false,"form_score":0,"range_of_motion":0,"feedback":[]}'
    _client(monkeypatch, posts=[_Response(payload={"output_text": text})])

    with pytest.raises(HTTPException) as error:
        asyncio.run(ai_module._analyze_with_gemini("Squat", None, None, "https://www.youtube.com/watch?v=abc"))

    assert error.value.status_code == 422
    assert "no score was given" in error.value.detail


def test_provider_messages_are_not_returned_to_clients(monkeypatch):
    _gemini_settings(monkeypatch)
    _client(monkeypatch, posts=[_Response(400, {"error": {"message": "project 12345 internal"}})])

    with pytest.raises(HTTPException) as error:
        asyncio.run(ai_module._analyze_with_gemini("Squat", None, None, "https://www.youtube.com/watch?v=abc"))

    assert error.value.status_code == 502
    assert "12345" not in error.value.detail


def test_uploaded_video_is_deleted_when_processing_check_fails(monkeypatch):
    _gemini_settings(monkeypatch)

    async def no_sleep(_):
        return None

    monkeypatch.setattr(ai_module.asyncio, "sleep", no_sleep)
    deleted = _client(
        monkeypatch,
        posts=[
            _Response(headers={"x-goog-upload-url": "https://upload.test"}),
            _Response(payload={"file": {"name": "files/abc", "uri": "u", "state": "PROCESSING"}}),
        ],
        get=_Response(500),
    )

    with pytest.raises(HTTPException):
        asyncio.run(ai_module._upload_gemini_video(b"x", "video/mp4"))

    assert deleted and deleted[0].endswith("files/abc")
