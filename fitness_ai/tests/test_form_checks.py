"""Form checks: retries, and every outcome reaching an app that polls."""
from __future__ import annotations

import asyncio
import json
from types import SimpleNamespace

import httpx
import pytest

from src.api.middleware.auth import get_current_user
from src.api.v1.routes import ai as ai_module
from src.core.errors import ApiError, ErrorCode
from src.core.services import form_checks
from src.main import app

YOUTUBE = "https://www.youtube.com/watch?v=abc"
GOOD = {"output_text": '{"movement_visible":true,"form_score":8,"range_of_motion":90,"feedback":["Steady."]}'}
RETIRED = {"error": {"message": "This model models/primary is no longer available to new users."}}
RealAsyncClient = httpx.AsyncClient


def _reply(status=200, payload=None, headers=None):
    return httpx.Response(status, json=payload or {}, headers=headers)


@pytest.fixture(autouse=True)
def _setup(monkeypatch):
    form_checks._checks.clear()
    monkeypatch.setattr(ai_module, "GEMINI_RETRY_DELAYS", (0, 0, 0))
    monkeypatch.setattr(ai_module, "GEMINI_PROCESSING_POLL_SECONDS", 0)
    monkeypatch.setattr(
        ai_module,
        "get_settings",
        lambda: SimpleNamespace(gemini_api_key="k", gemini_model="primary", gemini_fallback_model="fallback"),
    )


@pytest.fixture
def gemini(monkeypatch):
    """Queue replies (or exceptions); returns the models asked."""
    queue, models = [], []

    async def handle(request: httpx.Request):
        if request.method == "DELETE":
            return _reply()
        if request.url.path.endswith("/interactions"):
            models.append(json.loads(request.content)["model"])
        reply = queue.pop(0)
        if reply == "silence":
            await asyncio.sleep(30)
        if isinstance(reply, Exception):
            raise reply
        return reply

    monkeypatch.setattr(
        ai_module.httpx,
        "AsyncClient",
        lambda **kwargs: RealAsyncClient(transport=httpx.MockTransport(handle), **kwargs),
    )
    return SimpleNamespace(queue=queue, models=models)


def _analyze(video=None, on_retry=None):
    return asyncio.run(
        ai_module._analyze_with_gemini(
            "Squat", video, "video/mp4" if video else None, None if video else YOUTUBE, on_retry=on_retry
        )
    )


def test_busy_models_take_turns_for_three_retries_then_report_busy(gemini):
    gemini.queue += [_reply(503) for _ in range(3)] + [_reply(429)]
    retries = []
    with pytest.raises(ApiError) as error:
        _analyze(on_retry=lambda: retries.append(1))
    assert error.value.code is ErrorCode.ANALYSIS_BUSY
    assert gemini.models == ["primary", "fallback", "primary", "fallback"]
    assert len(retries) == 3 and not gemini.queue


def test_dropped_connection_is_retried(gemini):
    gemini.queue += [httpx.RemoteProtocolError("gone"), _reply(payload=GOOD)]
    assert _analyze()[0] == 8


def test_dropped_connection_after_a_busy_reply_is_busy(gemini):
    gemini.queue += [_reply(503)] + [httpx.ConnectError("gone") for _ in range(3)]
    with pytest.raises(ApiError) as error:
        _analyze()
    assert error.value.code is ErrorCode.ANALYSIS_BUSY


def test_retired_model_uses_the_fallback(gemini):
    gemini.queue += [_reply(404, RETIRED), _reply(503), _reply(payload=GOOD)]
    assert _analyze()[3] == "fallback"
    assert gemini.models == ["primary", "fallback", "fallback"]


def test_no_available_model_is_not_blamed_on_the_video(gemini):
    gemini.queue += [_reply(404, RETIRED), _reply(404, RETIRED)]
    with pytest.raises(ApiError) as error:
        _analyze()
    assert error.value.code is ErrorCode.FEATURE_UNAVAILABLE


def test_model_that_never_answers_is_reported_without_starting_over(gemini):
    gemini.queue += [httpx.ReadTimeout("slow")]
    with pytest.raises(ApiError) as error:
        _analyze()
    assert error.value.code is ErrorCode.ANALYSIS_TIMEOUT
    assert ai_module.GEMINI_MODEL_TIMEOUT.read >= 600  # slow is fine


def test_silent_model_does_not_hold_up_the_answer(gemini, monkeypatch):
    monkeypatch.setattr(ai_module, "GEMINI_SLOW_SECONDS", 0.05)
    gemini.queue += ["silence", _reply(503), _reply(payload=GOOD)]
    assert _analyze()[3] == "fallback"
    assert gemini.models == ["primary", "fallback", "fallback"]


def test_slow_model_still_answers_when_the_fallback_fails(gemini, monkeypatch):
    monkeypatch.setattr(ai_module, "GEMINI_SLOW_SECONDS", 0.05)
    original = ai_module._ask_gemini

    async def ask(items, models, *args):
        if models == ["fallback"]:
            raise ApiError(ErrorCode.ANALYSIS_BUSY)
        await asyncio.sleep(0.2)
        return await original(items, models, *args)

    monkeypatch.setattr(ai_module, "_ask_gemini", ask)
    gemini.queue += [_reply(payload=GOOD)]
    assert _analyze()[3] == "primary"


def test_busy_upload_is_retried_and_slow_processing_is_waited_for(gemini):
    file = {"name": "files/abc", "uri": "u"}
    gemini.queue += [
        _reply(503),
        _reply(headers={"x-goog-upload-url": "https://upload.test/x"}),
        _reply(payload={"file": {**file, "state": "PROCESSING"}}),
        *[_reply(payload={**file, "state": "PROCESSING"}) for _ in range(40)],
        _reply(503),
        _reply(payload={**file, "state": "ACTIVE"}),
        _reply(payload=GOOD),
    ]
    assert _analyze(video=b"x")[0] == 8


# ── Over HTTP ────────────────────────────────────────────────────────────────


def _http(scenario, user="user-1"):
    """Run `scenario(client)` on one event loop, so background work carries on between requests."""

    async def run():
        transport = httpx.ASGITransport(app=app)
        async with RealAsyncClient(transport=transport, base_url="http://test/api/v1/ai") as client:
            return await scenario(client)

    app.dependency_overrides[get_current_user] = lambda: user
    try:
        return asyncio.run(run())
    finally:
        app.dependency_overrides.pop(get_current_user, None)


async def _start(client):
    response = await client.post("/form-checks", data={"exercise": "Squat", "video_url": YOUTUBE})
    assert response.status_code == 202
    return response.json()


async def _finish(client, check_id):
    for _ in range(100):
        body = (await client.get(f"/form-checks/{check_id}")).json()
        if body["status"] in {"done", "failed"}:
            return body
        await asyncio.sleep(0.01)
    raise AssertionError("never finished")


def _analysis(monkeypatch, function):
    monkeypatch.setattr(ai_module, "_analyze_with_gemini", function)


def test_slow_check_reports_progress_then_the_result(monkeypatch):
    async def scenario(client):
        gate = asyncio.Event()

        async def analyze(*args, on_retry):
            on_retry()
            await gate.wait()
            return 8.0, 90.0, ["Steady."], "m"

        _analysis(monkeypatch, analyze)
        started = await _start(client)
        assert started["status"] == "processing"
        await asyncio.sleep(0)
        waiting = (await client.get(f"/form-checks/{started['id']}")).json()
        gate.set()
        return waiting, await _finish(client, started["id"])

    waiting, done = _http(scenario)
    assert waiting["status"] == "retrying" and waiting["result"] is None
    assert done["status"] == "done" and done["result"]["form_score"] == 8.0


@pytest.mark.parametrize(
    ("failure", "code"),
    [(ApiError(ErrorCode.ANALYSIS_BUSY), "analysis_busy"), (RuntimeError("secret"), "analysis_failed")],
)
def test_every_failure_is_reported(monkeypatch, caplog, failure, code):
    async def analyze(*args, on_retry):
        raise failure

    _analysis(monkeypatch, analyze)

    async def scenario(client):
        return await _finish(client, (await _start(client))["id"])

    body = _http(scenario)
    assert body["status"] == "failed" and body["error_code"] == code
    assert "secret" not in str(body) + caplog.text


def test_check_that_never_ends_is_stopped(monkeypatch):
    async def analyze(*args, on_retry):
        await asyncio.Event().wait()

    _analysis(monkeypatch, analyze)
    monkeypatch.setattr(form_checks, "MAX_SECONDS", 0.05)

    async def scenario(client):
        return await _finish(client, (await _start(client))["id"])

    assert _http(scenario)["error_code"] == "analysis_timeout"


def test_unknown_replaced_and_other_users_checks_are_interrupted(monkeypatch):
    async def analyze(*args, on_retry):
        await asyncio.Event().wait()

    _analysis(monkeypatch, analyze)

    async def scenario(client):
        first, second = await _start(client), await _start(client)
        replies = [await client.get("/form-checks/unknown"), await client.get(f"/form-checks/{first['id']}")]
        app.dependency_overrides[get_current_user] = lambda: "user-2"
        replies.append(await client.get(f"/form-checks/{second['id']}"))
        return [(reply.status_code, reply.json()["code"]) for reply in replies]

    assert _http(scenario) == [(404, "analysis_interrupted")] * 3


def test_bad_input_is_rejected_before_starting():
    async def scenario(client):
        return await client.post("/form-checks", data={"exercise": "Squat"})

    assert _http(scenario).json()["code"] == "video_required"
    assert not form_checks._checks
