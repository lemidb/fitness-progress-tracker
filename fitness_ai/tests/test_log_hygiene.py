"""Regression guards: no secrets in the repository, none in log calls, none in log output."""
from __future__ import annotations

import ast
import logging
import re
import subprocess
from pathlib import Path

import pytest
from uvicorn.logging import AccessFormatter

import src.main  # noqa: F401  (installs the redacting log records)

BACKEND = Path(__file__).resolve().parents[1]
REPO = BACKEND.parent

# ── Log calls in the source ──────────────────────────────────────────────────

_LOGGERS = {"logger", "log", "logging"}
_LOG_METHODS = {"debug", "info", "warning", "error", "critical", "exception", "log"}
_SENSITIVE = re.compile(
    r"token|secret|password|authorization|credential|api_key|anon_key|role_key|email|headers|payload|body|database_url", re.I
)
_RAW_REPLY = {"text", "json", "content", "headers"}  # response.text, response.json(), …
_EXCEPTIONS = {"exc", "e", "err", "error"}
_SAFE_CALLS = {"type", "describe_db_error", "_error_location"}  # reveal no values


def _name(node: ast.AST) -> str:
    return node.id if isinstance(node, ast.Name) else node.attr if isinstance(node, ast.Attribute) else ""


def _unsafe_values(node: ast.AST):
    if isinstance(node, ast.Call) and _name(node.func) in _SAFE_CALLS:
        return
    if isinstance(node, ast.Attribute) and node.attr in {"status", "status_code"}:
        return
    if isinstance(node, ast.IfExp):  # The condition itself isn't logged.
        yield from _unsafe_values(node.body)
        yield from _unsafe_values(node.orelse)
        return
    if isinstance(node, ast.Name) and (node.id in _EXCEPTIONS or _SENSITIVE.search(node.id)):
        yield node.id
    if isinstance(node, ast.Attribute) and (node.attr in _RAW_REPLY or _SENSITIVE.search(node.attr)):
        yield node.attr
    for child in ast.iter_child_nodes(node):
        yield from _unsafe_values(child)


def find_unsafe_logging(source: str) -> list[str]:
    found = []
    for node in ast.walk(ast.parse(source)):
        if not isinstance(node, ast.Call):
            continue
        name = _name(node.func)
        owner = _name(node.func.value) if isinstance(node.func, ast.Attribute) else ""
        if (not owner and name in {"print", "pprint"}) or (owner == "traceback" and name.startswith("print")):
            found.append(f"{node.lineno}: {name}()")
        elif owner in _LOGGERS and name in _LOG_METHODS:
            values = [value for arg in node.args for value in _unsafe_values(arg)]
            for keyword in node.keywords:
                values += ["exc_info"] if keyword.arg == "exc_info" else _unsafe_values(keyword.value)
            if name == "exception":
                values.append("traceback")
            found += [f"{node.lineno}: logs {value}" for value in values]
    return found


def test_source_never_logs_secrets_bodies_or_exception_text():
    offenders = [
        f"{path.relative_to(BACKEND)}:{issue}"
        for path in sorted((BACKEND / "src").rglob("*.py"))
        for issue in find_unsafe_logging(path.read_text(encoding="utf-8"))
    ]
    assert offenders == []


@pytest.mark.parametrize(
    "line",
    [
        "print(user)",
        "logger.info('auth %s', authorization)",
        "logger.info(f'signed in {user.email}')",
        "logger.error('failed: %s', exc)",
        "logger.error('failed: %s', str(exc))",
        "logger.error('failed', exc_info=True)",
        "logger.exception('failed')",
        "log.warning('reply', reply=response.text)",
        "logger.debug('sent %s', settings.supabase_service_role_key)",
    ],
)
def test_the_log_scan_catches_leaks(line):
    assert find_unsafe_logging(line)


# ── Log output ───────────────────────────────────────────────────────────────

# Built from parts so that the repository scan below doesn't match this file.
_JWT = "eyJ" + "hbGciOiJIUzI1NiJ9" + ".eyJzdWIiOiIxMjMifQ" + ".c2lnbmF0dXJl"
_GOOGLE_KEY = "AIza" + "S" * 35


@pytest.mark.parametrize(
    "text,secret",
    [
        ("Authorization: Bearer abcdef123456789", "abcdef123456789"),
        (f"rejected {_JWT}", "c2lnbmF0dXJl"),
        (f"key {_GOOGLE_KEY} refused", _GOOGLE_KEY),
        ("could not parse postgresql+asyncpg://admin:" + "hunter2@db.test/app", "hunter2"),
        ('{"refresh_token": "abc123", "ok": true}', "abc123"),
        ("GET /callback?access_token=abc123&x=1", "abc123"),
        ("no such user jo.doe+gym@example.co.uk", "jo.doe"),
    ],
)
def test_secrets_are_masked_in_messages_and_tracebacks(caplog, text, secret):
    logger = logging.getLogger("some.library")
    with caplog.at_level(logging.DEBUG):
        logger.warning("direct: %s", text)
        logger.warning(text)
        try:
            raise ValueError(text)
        except ValueError:
            logger.error("crashed", exc_info=True)

    assert len(caplog.records) == 3
    assert "ValueError" in caplog.text
    assert secret not in caplog.text


def test_ordinary_messages_are_left_alone(caplog):
    with caplog.at_level(logging.INFO):
        logging.getLogger("x").info("Form analysis is not configured: %s is missing (100%%)", "GEMINI_API_KEY")
    assert caplog.messages == ["Form analysis is not configured: GEMINI_API_KEY is missing (100%)"]


def test_access_log_keeps_the_path_but_not_the_query():
    record = logging.getLogRecordFactory()(
        "uvicorn.access", logging.INFO, "f", 1, '%s - "%s %s HTTP/%s" %d',
        ("10.0.0.1:1", "GET", "/api/v1/workout/history?exercise=private", "1.1", 200), None,
    )
    line = AccessFormatter("%(request_line)s %(status_code)s", use_colors=False).format(record)
    assert line == "GET /api/v1/workout/history HTTP/1.1 200 OK"


# ── Committed files ──────────────────────────────────────────────────────────

_SECRET_SHAPES = re.compile(
    r"eyJ[A-Za-z0-9_-]{15,}\.eyJ[A-Za-z0-9_-]{10,}"  # JWT, including legacy Supabase keys
    r"|AIza[0-9A-Za-z_-]{35}|GOCSPX-[A-Za-z0-9_-]{10,}|ya29\.[A-Za-z0-9_-]{20,}"  # Google
    r"|sb_secret_[A-Za-z0-9_-]{10,}"  # Supabase
    r"|\bsk-[A-Za-z0-9_-]{20,}|\bgh[pousr]_[A-Za-z0-9]{30,}|\bgithub_pat_[A-Za-z0-9_]{30,}"
    r"|-----BEGIN [A-Z ]*PRIVATE KEY-----"
    r"|postgres(?:ql)?(?:\+\w+)?://[^\s:/@]+:(?!password@|\$\{)[^\s@]+@"
)
_SECRET_FILES = re.compile(
    r"(^|/)(\.env(?!\.example$)[^/]*|key\.properties|credentials/.*|.*\.(jks|keystore|p12|pfx|pem|p8|mobileprovision))$"
)
_SERVER_ONLY = re.compile(r"SERVICE_ROLE_KEY|GEMINI_API_KEY|DATABASE_URL|CLIENT_SECRET")


@pytest.fixture(scope="module")
def repository_files() -> list[str]:
    # New files count too: they are about to be committed.
    result = subprocess.run(
        ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
        cwd=REPO, capture_output=True, text=True, encoding="utf-8", check=True,
    )
    return [name for name in result.stdout.split("\0") if name and (REPO / name).is_file()]


def test_no_secret_is_committed(repository_files):
    assert len(repository_files) > 100
    assert [name for name in repository_files if _SECRET_FILES.search(name)] == []
    # Names and positions only: a failure must not print the secret.
    offenders = []
    for name in repository_files:
        text = (REPO / name).read_bytes().decode("utf-8", errors="ignore")
        offenders += [f"{name}:{text.count(chr(10), 0, m.start()) + 1}" for m in _SECRET_SHAPES.finditer(text)]
    assert offenders == []


def test_the_app_never_mentions_server_only_settings(repository_files):
    offenders = [
        name for name in repository_files
        if name.startswith("fitness_ai_ui/") and not name.endswith(".md")
        and _SERVER_ONLY.search((REPO / name).read_bytes().decode("utf-8", errors="ignore"))
    ]
    assert offenders == []
