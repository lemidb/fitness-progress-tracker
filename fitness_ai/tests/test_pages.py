"""The public pages Google Play links to."""
from __future__ import annotations

import pytest
from fastapi.testclient import TestClient

from src.core.config import get_settings
from src.main import app


@pytest.mark.parametrize("path", ["/privacy", "/delete-account"])
@pytest.mark.parametrize("email", ["", "help@example.com"])
def test_public_pages_open_without_a_login(monkeypatch, path, email):
    monkeypatch.setattr(get_settings(), "support_email", email)

    response = TestClient(app).get(path)

    assert response.status_code == 200
    assert response.headers["content-type"].startswith("text/html")
    assert "JemawLift" in response.text
    assert "{" not in response.text.split("</style>")[1]  # nothing left unfilled
    assert ("mailto:help@example.com" in response.text) == bool(email)
    assert ("developer contact" in response.text) != bool(email)


def test_privacy_policy_covers_what_google_play_asks_for():
    page = TestClient(app).get("/privacy").text

    for topic in ("Gemini", "Supabase", "Render", "/delete-account", "not a medical device", "18 and over"):
        assert topic in page


def test_a_contact_address_cannot_inject_markup(monkeypatch):
    monkeypatch.setattr(get_settings(), "support_email", '"><script>x</script>')

    assert "<script>" not in TestClient(app).get("/privacy").text
