"""
Teacher assignments — the first source for a child's "Today's Challenge".

Stored in the existing `notifications` table (no new table, no SQL to run):
one row per child, type 'assignment', addressed to the child's parent so it
also appears in the parent's notifications. Everything the app needs lives
in `metadata`:

    {child_id, child_name, activity_code, level_number, note, due_date,
     teacher_id, teacher_name}

This process reads and writes with the service role key, so no RLS change is
needed. Teacher endpoints verify the caller's Supabase access token and that
their profile role is 'teacher'; the teacher id is never taken from the body.

"Done" is not stored: an assignment is done once the child has a completed
activity_session for that game after it was assigned.
"""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Any

import httpx

from .recommendation import activity_name, get_supabase

TYPE = "assignment"


class AuthError(Exception):
    pass


def teacher_from_token(access_token: str | None) -> dict[str, Any]:
    """The signed-in teacher's profile, or AuthError."""
    if not access_token:
        raise AuthError("Sign in again to manage assignments.")
    sb = get_supabase()
    base = sb.rest.rsplit("/rest/v1", 1)[0]
    r = httpx.get(
        f"{base}/auth/v1/user",
        headers={"apikey": sb.headers["apikey"], "Authorization": f"Bearer {access_token}"},
        timeout=sb.timeout,
    )
    if r.status_code != 200:
        raise AuthError("Your session has expired. Sign in again.")
    user_id = r.json().get("id")
    rows = sb.select("profiles", {"select": "id,role,full_name", "id": f"eq.{user_id}"})
    if not rows or rows[0].get("role") != "teacher":
        raise AuthError("Only teachers can manage assignments.")
    return rows[0]


def all_children() -> list[dict[str, Any]]:
    """Every child, for the teacher's picker (agreed: all children)."""
    return get_supabase().select(
        "children", {"select": "id,name,grade", "order": "name.asc"}
    )


def create(
    teacher: dict[str, Any],
    child_ids: list[str],
    activity_code: str,
    level_number: int,
    note: str | None,
    due_date: str | None,
) -> int:
    sb = get_supabase()
    if not child_ids:
        return 0
    children = sb.select(
        "children",
        {"select": "id,name,parent_id", "id": f"in.({','.join(child_ids)})"},
    )
    game = activity_name(activity_code)
    level = max(1, min(3, int(level_number or 1)))
    note = (note or "").strip() or None
    teacher_name = teacher.get("full_name") or "Your teacher"

    rows = []
    for c in children:
        if not c.get("parent_id"):
            continue
        body = f"{teacher_name} set {c['name']} a challenge: {game}, Level {level}."
        if note:
            body += f' "{note}"'
        rows.append({
            "recipient_id": c["parent_id"],
            "type": TYPE,
            "title": "New challenge from the teacher",
            "body": body,
            "is_read": False,
            "metadata": {
                "child_id": c["id"],
                "child_name": c["name"],
                "activity_code": activity_code,
                "level_number": level,
                "note": note,
                "due_date": due_date,
                "teacher_id": teacher["id"],
                "teacher_name": teacher_name,
            },
        })
    for row in rows:
        sb.upsert("notifications", row, on_conflict="id")
    return len(rows)


def _completed_since(child_id: str, since: str) -> list[tuple[str, str]]:
    rows = get_supabase().select(
        "activity_sessions",
        {
            "select": "completed_at,activities!inner(code)",
            "child_id": f"eq.{child_id}",
            "completed_at": f"gte.{since}",
        },
    )
    return [
        ((r.get("activities") or {}).get("code"), r["completed_at"])
        for r in rows
        if r.get("completed_at")
    ]


def _parse(ts: str) -> datetime:
    return datetime.fromisoformat(ts.replace("Z", "+00:00"))


def _to_api(row: dict[str, Any], done: bool) -> dict[str, Any]:
    m = row.get("metadata") or {}
    return {
        "id": row["id"],
        "child_id": m.get("child_id"),
        "child_name": m.get("child_name"),
        "activity_code": m.get("activity_code"),
        "level_number": m.get("level_number") or 1,
        "note": m.get("note"),
        "due_date": m.get("due_date"),
        "created_at": row.get("created_at"),
        "is_done": done,
    }


def _with_done(rows: list[dict[str, Any]]) -> list[dict[str, Any]]:
    by_child: dict[str, list[dict[str, Any]]] = {}
    for r in rows:
        by_child.setdefault((r.get("metadata") or {}).get("child_id"), []).append(r)
    out = []
    for child_id, items in by_child.items():
        earliest = min(r["created_at"] for r in items)
        played = _completed_since(child_id, earliest) if child_id else []
        for r in items:
            code = (r.get("metadata") or {}).get("activity_code")
            created = _parse(r["created_at"])
            done = any(c == code and _parse(t) > created for c, t in played)
            out.append(_to_api(r, done))
    return out


def for_child(child_id: str) -> list[dict[str, Any]]:
    """Not-yet-played assignments for a child, oldest first."""
    rows = get_supabase().select(
        "notifications",
        {
            "select": "id,created_at,metadata",
            "type": f"eq.{TYPE}",
            "metadata->>child_id": f"eq.{child_id}",
            "order": "created_at.asc",
        },
    )
    return [a for a in _with_done(rows) if not a["is_done"]]


def for_teacher(teacher: dict[str, Any]) -> list[dict[str, Any]]:
    """The teacher's own assignments, newest first, with done/not done."""
    rows = get_supabase().select(
        "notifications",
        {
            "select": "id,created_at,metadata",
            "type": f"eq.{TYPE}",
            "metadata->>teacher_id": f"eq.{teacher['id']}",
            "order": "created_at.desc",
            "limit": "50",
        },
    )
    items = _with_done(rows)
    items.sort(key=lambda a: a["created_at"], reverse=True)
    return items


def delete(teacher: dict[str, Any], assignment_id: str) -> None:
    sb = get_supabase()
    r = httpx.delete(
        f"{sb.rest}/notifications",
        params={
            "id": f"eq.{assignment_id}",
            "type": f"eq.{TYPE}",
            "metadata->>teacher_id": f"eq.{teacher['id']}",
        },
        headers=sb.headers,
        timeout=sb.timeout,
    )
    if r.status_code >= 400:
        raise RuntimeError(f"delete failed ({r.status_code}): {r.text}")


# ─── Class skill spread (teacher Overview + Student Details) ─────────────────
#
# Each child's average accuracy per subject, from completed activity_sessions.
# A game's subject comes from its code; games not listed (e.g. Pattern
# Detective, Word Vines) don't feed a subject. A subject the child hasn't
# played is None, not 0, so the chart leaves the dot out.

SUBJECTS: dict[str, list[str]] = {
    "Phonics": ["sound_smash", "sound_detective", "rhyme_match", "odd_one_out"],
    "Reading": ["monster_names", "word_machine", "beat_your_score",
                "fill_the_blank", "sight_word_flash", "reading_time"],
    "Spelling": ["sound_to_spell"],
    "Writing": ["letter_trace"],
}
_SUBJECT_OF = {code: s for s, codes in SUBJECTS.items() for code in codes}


def class_skills() -> list[dict[str, Any]]:
    sb = get_supabase()
    children = sb.select("children", {"select": "id,name,age,grade", "order": "name.asc"})
    sessions = sb.select(
        "activity_sessions",
        {
            "select": "child_id,accuracy_percent,completed_at,activities!inner(code)",
            "completed_at": "not.is.null",
            "accuracy_percent": "not.is.null",
        },
    )

    acc: dict[str, dict[str, list[float]]] = {}
    games: dict[str, int] = {}
    last: dict[str, str] = {}
    for s in sessions:
        cid = s["child_id"]
        games[cid] = games.get(cid, 0) + 1
        if s["completed_at"] > last.get(cid, ""):
            last[cid] = s["completed_at"]
        subject = _SUBJECT_OF.get((s.get("activities") or {}).get("code"))
        if subject:
            acc.setdefault(cid, {}).setdefault(subject, []).append(
                float(s["accuracy_percent"]))

    out = []
    for c in children:
        per = acc.get(c["id"], {})
        skills = {
            name: round(sum(v) / len(v)) if (v := per.get(name)) else None
            for name in SUBJECTS
        }
        scored = [v for v in skills.values() if v is not None]
        out.append({
            "id": c["id"],
            "name": c.get("name") or "Student",
            "age": c.get("age"),
            "grade": c.get("grade"),
            "skills": skills,
            "overall": round(sum(scored) / len(scored)) if scored else None,
            "games_played": games.get(c["id"], 0),
            "last_active": last.get(c["id"]),
        })
    return out


# ─── Class analytics (teacher Analytics tab) ─────────────────────────────────

def class_analytics() -> dict[str, Any]:
    """Headline numbers and a 4-week trend for the whole class.

    - class_average: mean of each child's overall score (as in class_skills)
    - completion_rate: finished games / started games, all time
    - active_this_week: children who finished a game in the last 7 days
    - minutes_this_week: time spent in games finished in the last 7 days
    - weekly: average accuracy per subject for each of the last 4 weeks,
      oldest first; None where nothing was played
    """
    from datetime import timedelta

    sb = get_supabase()
    students = class_skills()
    sessions = sb.select(
        "activity_sessions",
        {"select": "child_id,accuracy_percent,completed_at,duration_ms,activities!inner(code)"},
    )

    now = datetime.now(timezone.utc)
    week_ago = now - timedelta(days=7)
    started = len(sessions)
    finished = [s for s in sessions if s.get("completed_at")]

    active: set[str] = set()
    ms_this_week = 0
    weeks: list[dict[str, list[float]]] = [{} for _ in range(4)]
    for s in finished:
        done_at = _parse(s["completed_at"])
        if done_at >= week_ago:
            active.add(s["child_id"])
            ms_this_week += int(s.get("duration_ms") or 0)
        age_weeks = (now - done_at).days // 7
        subject = _SUBJECT_OF.get((s.get("activities") or {}).get("code"))
        if subject and age_weeks < 4 and s.get("accuracy_percent") is not None:
            weeks[3 - age_weeks].setdefault(subject, []).append(float(s["accuracy_percent"]))

    overall = [c["overall"] for c in students if c["overall"] is not None]
    return {
        "total_students": len(students),
        "class_average": round(sum(overall) / len(overall)) if overall else None,
        "scored_students": len(overall),
        "games_started": started,
        "games_finished": len(finished),
        "completion_rate": round(len(finished) * 100 / started) if started else None,
        "active_this_week": len(active),
        "minutes_this_week": round(ms_this_week / 60000),
        "weekly": [
            {name: round(sum(v) / len(v)) if v else None
             for name in SUBJECTS for v in [w.get(name)]}
            for w in weeks
        ],
    }
