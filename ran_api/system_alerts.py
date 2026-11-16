"""
Tells the admins when this API fails, as "system alerts" in the admin
dashboard.

Every request passes through the middleware in main.py; any response of 500
or more, or an exception that escapes a route, is written to the existing
`notifications` table as type 'system_alert' — one row per admin, so no new
table is needed. The app reports failures it sees the same way
(lib/services/api_monitor.dart), including this API being unreachable.

The same failure (method + path + status) is reported at most once every
ten minutes per server process, so an outage can't flood the dashboard.
Writing the alert happens on a background thread and never raises, so a
problem here can't make a request slower or turn into a second failure.
"""

from __future__ import annotations

import re
import threading
import time
from datetime import datetime, timezone

import httpx

from recommendation import get_supabase

TYPE = "system_alert"
_REPEAT_AFTER_S = 10 * 60
_last_sent: dict[str, float] = {}
# Routes that failed in this process and haven't worked since.
_failing: set[str] = set()
_lock = threading.Lock()

_UUID = re.compile(r"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}")
_NUMBER = re.compile(r"/\d+(?=/|$)")


def endpoint_for(path: str) -> str:
    """The path with ids blanked, so one broken route is one alert."""
    return _NUMBER.sub("/:id", _UUID.sub(":id", path))


def report(method: str, path: str, status: int | None, error: str | None) -> None:
    """Queue an alert for this failure. Never raises."""
    endpoint = endpoint_for(path)
    key = f"{method} Dyssist API {endpoint} {status or 'error'}"
    with _lock:
        _failing.add(f"{method} Dyssist API {endpoint}")
    now = time.monotonic()
    with _lock:
        last = _last_sent.get(key)
        if last is not None and now - last < _REPEAT_AFTER_S:
            return
        _last_sent[key] = now
    threading.Thread(
        target=_send, args=(key, method, endpoint, status, error), daemon=True
    ).start()


def report_success(method: str, path: str, status: int) -> None:
    """The first success of a route that had failed resolves its alert.
    Never raises."""
    if status >= 400 or not _failing:
        return
    endpoint = endpoint_for(path)
    target = f"{method} Dyssist API {endpoint}"
    with _lock:
        if target not in _failing:
            return
        _failing.discard(target)
    threading.Thread(target=_send_recovered, args=(target, method, endpoint), daemon=True).start()


def _send_recovered(target: str, method: str, endpoint: str) -> None:
    try:
        sb = get_supabase()
        admins = sb.select("profiles", {"select": "id", "role": "eq.admin"})
        if not admins:
            return
        rows = [
            {
                "recipient_id": a["id"],
                "type": TYPE,
                "title": "Dyssist API working again",
                "body": f"{method} {endpoint} is answering normally again.",
                "is_read": False,
                "metadata": {
                    "kind": "recovered",
                    "target": target,
                    "source": "server",
                    "service": "Dyssist API",
                    "method": method,
                    "endpoint": endpoint,
                    "platform": "server",
                    "occurred_at": datetime.now(timezone.utc).isoformat(),
                },
            }
            for a in admins
        ]
        httpx.post(
            f"{sb.rest}/notifications",
            json=rows,
            headers={**sb.headers, "Prefer": "return=minimal"},
            timeout=sb.timeout,
        )
    except Exception as e:  # never let alerting break anything
        print(f"[system_alerts] could not save recovery: {e}")


def _send(key: str, method: str, endpoint: str, status: int | None, error: str | None) -> None:
    try:
        sb = get_supabase()
        admins = sb.select("profiles", {"select": "id", "role": "eq.admin"})
        if not admins:
            return
        detail = (error or "").strip()
        if len(detail) > 300:
            detail = detail[:300] + "…"
        what = f"HTTP {status}" if status else "crashed"
        rows = [
            {
                "recipient_id": a["id"],
                "type": TYPE,
                "title": "Dyssist API failed",
                "body": f"{method} {endpoint} — {what}" + (f": {detail}" if detail else ""),
                "is_read": False,
                "metadata": {
                    "key": key,
                    "source": "server",
                    "service": "Dyssist API",
                    "method": method,
                    "endpoint": endpoint,
                    "target": f"{method} Dyssist API {endpoint}",
                    **({"status": status} if status else {}),
                    **({"error": detail} if detail else {}),
                    "platform": "server",
                    "occurred_at": datetime.now(timezone.utc).isoformat(),
                },
            }
            for a in admins
        ]
        httpx.post(
            f"{sb.rest}/notifications",
            json=rows,
            headers={**sb.headers, "Prefer": "return=minimal"},
            timeout=sb.timeout,
        )
    except Exception as e:  # never let alerting break anything
        print(f"[system_alerts] could not save alert: {e}")
