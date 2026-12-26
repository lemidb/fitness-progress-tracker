from types import SimpleNamespace

from fastapi.testclient import TestClient

from src.api.middleware import auth as auth_module
from src.api.middleware.auth import get_supabase_user
from src.api.v1.routes import auth as auth_route_module
from src.data.database import get_db
from src.main import app


class FakeResponse:
    def __init__(self, status_code: int, payload: dict):
        self.status_code = status_code
        self._payload = payload

    def json(self) -> dict:
        return self._payload


class FakeAsyncClient:
    response = FakeResponse(200, {})

    def __init__(self, *args, **kwargs):
        pass

    async def __aenter__(self):
        return self

    async def __aexit__(self, *args):
        return None

    async def get(self, url: str, headers: dict):
        assert url == "https://example.supabase.co/auth/v1/user"
        assert headers["apikey"] == "test-anon-key"
        assert headers["Authorization"] == "Bearer supabase-access-token"
        return self.response

    async def put(self, url: str, headers: dict, json: dict):
        assert url == "https://example.supabase.co/auth/v1/user"
        assert headers["apikey"] == "test-anon-key"
        assert headers["Authorization"] == "Bearer supabase-access-token"
        assert json == {"data": {"name": "Athlete", "username": "Lemi Athlete"}}
        return FakeResponse(200, {"id": "c3a2f12d-448f-4a37-9e56-93a34852f2e1", "user_metadata": {"username": "Lemi Athlete"}})


class FakeDeletionResult:
    def __init__(self, values=()):
        self.values = values

    def scalars(self):
        return self

    def all(self):
        return list(self.values)


class FakeDeletionDatabase:
    def __init__(self, orphan_tables=()):
        self.orphan_tables = list(orphan_tables)
        self.statements = []
        self.committed = False
        self.rolled_back = False

    async def execute(self, query, params=None):
        statement = str(query)
        self.statements.append((statement, params))
        if "information_schema.columns" in statement:
            return FakeDeletionResult(self.orphan_tables)
        return FakeDeletionResult()

    async def commit(self):
        self.committed = True

    async def rollback(self):
        self.rolled_back = True


class FakeAdminClient:
    response = FakeResponse(200, {})
    requests = []

    def __init__(self, *args, **kwargs):
        pass

    async def __aenter__(self):
        return self

    async def __aexit__(self, *args):
        return None

    async def delete(self, url: str, headers: dict):
        self.requests.append((url, headers))
        return self.response


def test_auth_me_uses_supabase_verified_identity(monkeypatch):
    monkeypatch.setattr(
        auth_module,
        "get_settings",
        lambda: SimpleNamespace(
            supabase_url="https://example.supabase.co",
            supabase_anon_key="test-anon-key",
        ),
    )
    FakeAsyncClient.response = FakeResponse(
        200,
        {
            "id": "c3a2f12d-448f-4a37-9e56-93a34852f2e1",
            "email": "athlete@example.com",
            "user_metadata": {"username": "GymAthlete"},
        },
    )
    monkeypatch.setattr(auth_module.httpx, "AsyncClient", FakeAsyncClient)

    response = TestClient(app).get(
        "/api/v1/auth/me",
        headers={"Authorization": "Bearer supabase-access-token"},
    )

    assert response.status_code == 200
    assert response.json() == {
        "user_id": "c3a2f12d-448f-4a37-9e56-93a34852f2e1",
        "username": "GymAthlete",
        "email": "athlete@example.com",
    }


def test_auth_me_rejects_invalid_supabase_token(monkeypatch):
    monkeypatch.setattr(
        auth_module,
        "get_settings",
        lambda: SimpleNamespace(
            supabase_url="https://example.supabase.co",
            supabase_anon_key="test-anon-key",
        ),
    )
    FakeAsyncClient.response = FakeResponse(401, {"message": "invalid token"})
    monkeypatch.setattr(auth_module.httpx, "AsyncClient", FakeAsyncClient)

    response = TestClient(app).get(
        "/api/v1/auth/me",
        headers={"Authorization": "Bearer supabase-access-token"},
    )

    assert response.status_code == 401


def test_profile_patch_updates_supabase_username_metadata(monkeypatch):
    class ScalarResult:
        def scalar_one_or_none(self):
            return None

    class Database:
        async def execute(self, query):
            return ScalarResult()

        def add(self, value):
            return None

        async def commit(self):
            return None

        async def rollback(self):
            return None

    monkeypatch.setattr(
        auth_route_module,
        "get_settings",
        lambda: SimpleNamespace(
            supabase_url="https://example.supabase.co",
            supabase_anon_key="test-anon-key",
        ),
    )
    monkeypatch.setattr(auth_route_module.httpx, "AsyncClient", FakeAsyncClient)
    app.dependency_overrides[get_supabase_user] = lambda: {
        "id": "c3a2f12d-448f-4a37-9e56-93a34852f2e1",
        "email": "athlete@example.com",
        "user_metadata": {"name": "Athlete"},
    }
    app.dependency_overrides[get_db] = Database

    try:
        response = TestClient(app).patch(
            "/api/v1/auth/profile",
            headers={"Authorization": "Bearer supabase-access-token"},
            json={"username": "  Lemi  Athlete  "},
        )
    finally:
        app.dependency_overrides.pop(get_supabase_user, None)
        app.dependency_overrides.pop(get_db, None)

    assert response.status_code == 200
    assert response.json()["username"] == "Lemi Athlete"


def test_auth_me_requires_bearer_token():
    response = TestClient(app).get("/api/v1/auth/me")
    assert response.status_code == 401


def test_delete_account_removes_identity_and_unlinked_user_data(monkeypatch):
    user_id = "c3a2f12d-448f-4a37-9e56-93a34852f2e1"
    database = FakeDeletionDatabase(
        ["legacy_workout_sets", "legacy_history_records", "user_profiles"]
    )
    FakeAdminClient.response = FakeResponse(200, {})
    FakeAdminClient.requests = []
    monkeypatch.setattr(
        auth_route_module,
        "get_settings",
        lambda: SimpleNamespace(
            supabase_url="https://example.supabase.co",
            supabase_service_role_key="test-service-role-key",
        ),
    )
    monkeypatch.setattr(auth_route_module.httpx, "AsyncClient", FakeAdminClient)
    app.dependency_overrides[get_supabase_user] = lambda: {"id": user_id}
    app.dependency_overrides[get_db] = lambda: database

    try:
        response = TestClient(app).delete(
            "/api/v1/auth/account",
            headers={"Authorization": "Bearer supabase-access-token"},
        )
    finally:
        app.dependency_overrides.pop(get_supabase_user, None)
        app.dependency_overrides.pop(get_db, None)

    assert response.status_code == 200
    assert response.json() == {
        "deleted": True,
        "message": "Your account and associated data have been permanently deleted.",
    }
    assert FakeAdminClient.requests == [
        (
            f"https://example.supabase.co/auth/v1/admin/users/{user_id}",
            {
                "apikey": "test-service-role-key",
                "Authorization": "Bearer test-service-role-key",
            },
        )
    ]
    cleanup_statements = [
        (statement, params)
        for statement, params in database.statements
        if statement.startswith("DELETE FROM")
    ]
    assert {statement.split('"')[1] for statement, _ in cleanup_statements} == {
        "legacy_workout_sets",
        "legacy_history_records",
        "user_profiles",
    }
    assert all(params == {"user_id": user_id} for _, params in cleanup_statements)
    assert all("exercises" not in statement for statement, _ in cleanup_statements)
    assert database.committed
    assert not database.rolled_back


def test_delete_account_requires_service_role_configuration(monkeypatch):
    database = FakeDeletionDatabase()
    FakeAdminClient.requests = []
    monkeypatch.setattr(
        auth_route_module,
        "get_settings",
        lambda: SimpleNamespace(
            supabase_url="https://example.supabase.co",
            supabase_service_role_key="",
        ),
    )
    monkeypatch.setattr(
        auth_route_module.httpx,
        "AsyncClient",
        lambda *args, **kwargs: (_ for _ in ()).throw(AssertionError("Admin API must not be called")),
    )
    app.dependency_overrides[get_supabase_user] = lambda: {
        "id": "c3a2f12d-448f-4a37-9e56-93a34852f2e1"
    }
    app.dependency_overrides[get_db] = lambda: database

    try:
        response = TestClient(app).delete("/api/v1/auth/account")
    finally:
        app.dependency_overrides.pop(get_supabase_user, None)
        app.dependency_overrides.pop(get_db, None)

    assert response.status_code == 503
    assert not database.statements
    assert not database.committed


def test_delete_account_rolls_back_when_supabase_admin_rejects_request(monkeypatch):
    database = FakeDeletionDatabase(["legacy_history_records"])
    FakeAdminClient.requests = []
    FakeAdminClient.response = FakeResponse(500, {"message": "internal details"})
    monkeypatch.setattr(
        auth_route_module,
        "get_settings",
        lambda: SimpleNamespace(
            supabase_url="https://example.supabase.co",
            supabase_service_role_key="test-service-role-key",
        ),
    )
    monkeypatch.setattr(auth_route_module.httpx, "AsyncClient", FakeAdminClient)
    app.dependency_overrides[get_supabase_user] = lambda: {
        "id": "c3a2f12d-448f-4a37-9e56-93a34852f2e1"
    }
    app.dependency_overrides[get_db] = lambda: database

    try:
        response = TestClient(app).delete("/api/v1/auth/account")
    finally:
        app.dependency_overrides.pop(get_supabase_user, None)
        app.dependency_overrides.pop(get_db, None)

    assert response.status_code == 502
    assert response.json()["detail"] == "Supabase could not delete the account"
    assert database.rolled_back
    assert not database.committed


def test_delete_account_rejects_missing_or_invalid_bearer_token(monkeypatch):
    class InvalidTokenClient:
        def __init__(self, *args, **kwargs):
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *args):
            return None

        async def get(self, url: str, headers: dict):
            return FakeResponse(401, {"message": "invalid token"})

    monkeypatch.setattr(
        auth_module,
        "get_settings",
        lambda: SimpleNamespace(
            supabase_url="https://example.supabase.co",
            supabase_anon_key="test-anon-key",
        ),
    )
    monkeypatch.setattr(auth_module.httpx, "AsyncClient", InvalidTokenClient)
    FakeAdminClient.requests = []
    database = FakeDeletionDatabase()
    app.dependency_overrides[get_db] = lambda: database

    try:
        client = TestClient(app)
        missing_token = client.delete("/api/v1/auth/account")
        invalid_token = client.delete(
            "/api/v1/auth/account",
            headers={"Authorization": "Bearer invalid-access-token"},
        )
    finally:
        app.dependency_overrides.pop(get_db, None)

    assert missing_token.status_code == 401
    assert invalid_token.status_code == 401
    assert not database.statements
    assert not FakeAdminClient.requests


def test_account_deletion_openapi_has_confirmation_response_and_no_user_id_input():
    operation = app.openapi()["paths"]["/api/v1/auth/account"]["delete"]

    assert operation.get("parameters", []) == []
    assert "AccountDeletionResponse" in operation["responses"]["200"]["content"]["application/json"]["schema"]["$ref"]


GOOGLE_USER = {
    "id": "c3a2f12d-448f-4a37-9e56-93a34852f2e1",
    "email": "athlete@example.com",
    "app_metadata": {"provider": "google", "providers": ["google"]},
    "user_metadata": {
        "iss": "https://accounts.google.com",
        "sub": "1234567890",
        "full_name": "Google Athlete",
        "email_verified": True,
    },
}


class EmptyProfileDatabase:
    async def execute(self, query):
        return SimpleNamespace(scalar_one_or_none=lambda: None)

    def add(self, value):
        return None

    async def commit(self):
        return None

    async def rollback(self):
        return None


def google_client(monkeypatch, metadata: dict | None = None):
    """Run requests as a Google user, through the real bearer-token check."""
    settings = SimpleNamespace(
        supabase_url="https://example.supabase.co", supabase_anon_key="test-anon-key"
    )
    user = {**GOOGLE_USER, "user_metadata": metadata or GOOGLE_USER["user_metadata"]}
    sent = []

    class Client(FakeAsyncClient):
        response = FakeResponse(200, user)

        async def put(self, url: str, headers: dict, json: dict):
            sent.append(json["data"])
            merged = {**user["user_metadata"], **json["data"]}
            merged = {key: value for key, value in merged.items() if value is not None}
            return FakeResponse(200, {**user, "user_metadata": merged})

    monkeypatch.setattr(auth_module, "get_settings", lambda: settings)
    monkeypatch.setattr(auth_route_module, "get_settings", lambda: settings)
    monkeypatch.setattr(auth_module.httpx, "AsyncClient", Client)
    monkeypatch.setitem(app.dependency_overrides, get_db, EmptyProfileDatabase)
    client = TestClient(app, headers={"Authorization": "Bearer supabase-access-token"})
    return client, sent


def test_google_user_without_username_gets_provider_name(monkeypatch):
    client, _ = google_client(monkeypatch)

    me = client.get("/api/v1/auth/me")
    profile = client.get("/api/v1/auth/profile")

    assert me.status_code == profile.status_code == 200
    assert me.json()["username"] == profile.json()["username"] == "Google Athlete"
    assert profile.json()["unit_system"] == "metric"


def test_google_user_can_set_then_clear_username(monkeypatch):
    client, sent = google_client(monkeypatch)
    response = client.patch("/api/v1/auth/profile", json={"username": "Lifter", "age": 30})
    assert response.status_code == 200
    assert response.json()["username"] == "Lifter"
    assert response.json()["age"] == 30

    client, sent = google_client(
        monkeypatch, {**GOOGLE_USER["user_metadata"], "username": "Lifter"}
    )
    response = client.patch("/api/v1/auth/profile", json={"username": None})
    assert response.status_code == 200
    assert sent[0]["username"] is None
    assert response.json()["username"] == "Google Athlete"


def test_provider_names_are_fitted_to_username_limits(monkeypatch):
    client, _ = google_client(monkeypatch, {"name": "x" * 80})
    assert client.get("/api/v1/auth/me").json()["username"] == "x" * 50

    client, _ = google_client(monkeypatch, {"name": "J", "full_name": 7})
    assert client.get("/api/v1/auth/me").json()["username"] is None
