from types import SimpleNamespace

import pytest

from src.data import database
from src.data.database import normalize_async_database_url


def test_normalize_supabase_pooler_url_for_asyncpg():
    url = normalize_async_database_url(
        "postgresql://user:password@aws-1.pooler.supabase.com:6543/postgres"
    )

    assert url.drivername == "postgresql+asyncpg"
    assert url.query["ssl"] == "require"
    assert "statement_cache_size" not in url.query
    assert url.password == "password"


def test_normalize_local_postgres_url_without_supabase_options():
    url = normalize_async_database_url(
        "postgresql://user:password@localhost:5432/fitness_ai"
    )

    assert url.drivername == "postgresql+asyncpg"
    assert "ssl" not in url.query
    assert "statement_cache_size" not in url.query


@pytest.mark.parametrize(
    ("url", "caches_off"),
    [
        ("postgresql://user:password@aws-1.pooler.supabase.com:6543/postgres", True),
        ("postgresql://user:password@localhost:5432/fitness_ai", False),
    ],
)
def test_statement_caches_are_off_only_behind_the_pooler(monkeypatch, url, caches_off):
    options = {}
    monkeypatch.setattr(database, "engine", None)
    monkeypatch.setattr(database, "session_factory", None)
    monkeypatch.setattr(database, "get_settings", lambda: SimpleNamespace(database_url=url))
    monkeypatch.setattr(database, "create_async_engine", lambda _url, **kwargs: options.update(kwargs))

    database.get_engine()

    caches = {"statement_cache_size", "prepared_statement_cache_size"}
    assert {key: value for key, value in options["connect_args"].items() if key in caches} == (
        dict.fromkeys(caches, 0) if caches_off else {}
    )
