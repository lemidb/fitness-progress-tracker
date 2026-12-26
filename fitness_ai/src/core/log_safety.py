"""Last line of defence for logs: masks secrets and emails in every log record.

Code must not log them in the first place (tests/test_log_hygiene.py checks that).
This also covers text we don't write ourselves, such as a library's traceback or the
server's access log.
"""
from __future__ import annotations

import logging
import re

_MASK = "[redacted]"
_RULES: tuple[tuple[re.Pattern[str], str], ...] = (
    (re.compile(r"(?i)\b(bearer)\s+[A-Za-z0-9._~+/=-]{8,}"), rf"\1 {_MASK}"),
    (re.compile(r"\beyJ[A-Za-z0-9_-]{8,}(?:\.[A-Za-z0-9_-]*)*"), _MASK),  # JWT
    (re.compile(r"\b(?:AIza|sb_secret_|GOCSPX-|ya29\.)[A-Za-z0-9._-]{8,}"), _MASK),
    (re.compile(r"(://[^\s:/@]+:)[^\s@]+@"), rf"\1{_MASK}@"),  # password in a URL
    (
        re.compile(
            r"(?i)((?:access_token|refresh_token|id_token|provider_token|api_?key|password|client_secret|"
            r"service_role_key)['\"]?\s*[=:]\s*['\"]?)[^\s'\"&,}]+"
        ),
        rf"\1{_MASK}",
    ),
    (re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}"), "[email]"),
)
_formatter = logging.Formatter()


def redact(text: str) -> str:
    for pattern, replacement in _RULES:
        text = pattern.sub(replacement, text)
    return text


def redact_record(record: logging.LogRecord) -> None:
    """Mask a record's message and traceback in place."""
    if record.name == "uvicorn.access" and isinstance(record.args, tuple):
        # Its formatter needs the separate arguments. Queries hold what the user typed.
        record.args = tuple(redact(arg.split("?", 1)[0]) if isinstance(arg, str) else arg for arg in record.args)
        return
    try:
        message = record.getMessage()
    except (TypeError, ValueError):
        return  # A malformed log call; logging reports it itself.
    clean = redact(message)
    if clean != message:
        record.msg, record.args = clean, None
    if record.exc_info and record.exc_info[0] is not None:
        # Formatters reuse this text instead of formatting the exception again.
        record.exc_text = redact(_formatter.formatException(record.exc_info))
