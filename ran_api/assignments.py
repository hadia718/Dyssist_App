"""
Teacher assignments — the first source for a child's "Today's Challenge".

Stored in the existing `notifications` table (no new table, no SQL to run):
one row per child, type 'assignment', addressed to the child's parent so it
also appears in the parent's notifications. Everything the app needs lives
in `metadata`:

    {child_id, child_name, activity_code, level_number, note, due_date,
     teacher_id, teacher_name, title, link, points, file_url, file_name}

This process reads and writes with the service role key, so no RLS change is
needed. Teacher endpoints verify the caller's Supabase access token and that
their profile role is 'teacher'; the teacher id is never taken from the body.

A game assignment is done once the child has a completed activity_session
for that game after it was assigned. An assignment with only a file or link
(no game) is done once the child taps "Mark as completed", which stores
`completed_at` in its metadata. An assignment with `requires_submission` is
done only once the child uploads their work (`submission_url`,
`submission_name`, `submitted_at`), which the teacher can then open.
"""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Any

import httpx

from recommendation import activity_name, get_supabase

TYPE = "assignment"


class AuthError(Exception):
    pass


class ForbiddenError(AuthError):
    """Signed in, but not allowed (e.g. teacher not linked to the child)."""


def _user_id_from_token(access_token: str | None) -> str:
    """The Supabase user id behind an access token, or AuthError."""
    if not access_token:
        raise AuthError("Sign in again to view assignments.")
    sb = get_supabase()
    base = sb.rest.rsplit("/rest/v1", 1)[0]
    r = httpx.get(
        f"{base}/auth/v1/user",
        headers={"apikey": sb.headers["apikey"], "Authorization": f"Bearer {access_token}"},
        timeout=sb.timeout,
    )
    if r.status_code != 200:
        raise AuthError("Your session has expired. Sign in again.")
    return r.json().get("id")


def teacher_from_token(access_token: str | None) -> dict[str, Any]:
    """The signed-in teacher's profile, or AuthError."""
    if not access_token:
        raise AuthError("Sign in again to manage assignments.")
    sb = get_supabase()
    user_id = _user_id_from_token(access_token)
    rows = sb.select("profiles", {"select": "id,role,full_name", "id": f"eq.{user_id}"})
    if not rows or rows[0].get("role") != "teacher":
        raise AuthError("Only teachers can manage assignments.")
    return rows[0]

def _is_teacher(user_id: str) -> bool:
    rows = get_supabase().select("profiles", {"select": "id,role", "id": f"eq.{user_id}"})
    return bool(rows) and rows[0].get("role") == "teacher"


def linked_child_ids(teacher_id: str) -> list[str]:
    """Children this teacher may see: accepted links only. Pending,
    declined and removed links give no access."""
    rows = get_supabase().select(
        "teacher_links",
        {"select": "child_id", "teacher_id": f"eq.{teacher_id}", "status": "eq.accepted"},
    )
    return [r["child_id"] for r in rows]


def scope_child_ids(teacher: dict[str, Any], requested: list[str] | None) -> list[str]:
    """The teacher's linked children, narrowed to `requested` when given.
    Ids the teacher is not linked to are silently dropped, never trusted."""
    linked = linked_child_ids(teacher["id"])
    if requested is None:
        return linked
    wanted = set(requested)
    return [c for c in linked if c in wanted]


def assert_teacher_linked(teacher_id: str, child_id: str) -> None:
    if child_id not in linked_child_ids(teacher_id):
        raise ForbiddenError("This student is not linked to you.")

def assert_child_access(access_token: str | None, child_id: str) -> None:
    """Only the child's own parent (or a teacher) may read their assignments."""
    user_id = _user_id_from_token(access_token)
    rows = get_supabase().select(
        "children", {"select": "id,parent_id", "id": f"eq.{child_id}"})
    if rows and rows[0].get("parent_id") == user_id:
        return
    if _is_teacher(user_id) and child_id in linked_child_ids(user_id):
        return
    raise AuthError("You can only view your own child's assignments.")
def all_children(teacher: dict[str, Any]) -> list[dict[str, Any]]:
    """The teacher's linked students, for the picker."""
    ids = linked_child_ids(teacher["id"])
    if not ids:
        return []
    return get_supabase().select(
        "children",
        {"select": "id,name,grade", "id": f"in.({','.join(ids)})", "order": "name.asc"},
    )


def create(
    teacher: dict[str, Any],
    child_ids: list[str],
    activity_code: str | None,
    level_number: int,
    note: str | None,
    due_date: str | None,
    title: str | None = None,
    link: str | None = None,
    points: int | None = None,
    file_url: str | None = None,
    file_name: str | None = None,
    requires_submission: bool = False,
) -> int:
    sb = get_supabase()
    if not child_ids:
        return 0
    allowed = set(linked_child_ids(teacher["id"]))
    if any(cid not in allowed for cid in child_ids):
        raise ForbiddenError("You can only assign to students linked to you.")
    children = sb.select(
        "children",
        {"select": "id,name,parent_id", "id": f"in.({','.join(child_ids)})"},
    )
    activity_code = (activity_code or "").strip() or None
    game = activity_name(activity_code) if activity_code else None
    level = max(1, min(3, int(level_number or 1)))
    note = (note or "").strip() or None
    title = (title or "").strip() or None
    link = (link or "").strip() or None
    teacher_name = teacher.get("full_name") or "Your teacher"

    rows = []
    for c in children:
        if not c.get("parent_id"):
            continue
        if requires_submission and not game:
            task = title or file_name or "some work"
            body = f"{teacher_name} set {c['name']} a task to hand in: {task}."
        elif game:
            body = f"{teacher_name} set {c['name']} a challenge: {game}, Level {level}."
        else:
            task = title or file_name or "some reading"
            body = f"{teacher_name} set {c['name']} a task: {task}."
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
                "title": title,
                "link": link,
                "points": points,
                "file_url": file_url,
                "file_name": file_name,
                "requires_submission": bool(requires_submission),
            },
        })
    for row in rows:
        sb.upsert("notifications", row, on_conflict="id")
    return len(rows)


FILES_BUCKET = "assignment-files"
MAX_FILE_BYTES = 10 * 1024 * 1024


def upload_file(teacher: dict[str, Any], filename: str, data: bytes, content_type: str | None) -> dict[str, str]:
    """Stores a teacher's attachment in a public Storage bucket (created on
    first use) and returns its public URL."""
    return _store_file(teacher["id"], filename, data, content_type)


def _store_file(folder: str, filename: str, data: bytes, content_type: str | None) -> dict[str, str]:
    import re
    import uuid

    if not data:
        raise ValueError("The file is empty.")
    if len(data) > MAX_FILE_BYTES:
        raise ValueError("Files can be at most 10 MB.")
    sb = get_supabase()
    base = sb.rest.rsplit("/rest/v1", 1)[0] + "/storage/v1"
    auth = {"apikey": sb.headers["apikey"], "Authorization": sb.headers["Authorization"]}

    # Already exists -> 400/409, which is fine.
    httpx.post(f"{base}/bucket", headers=auth, timeout=sb.timeout,
               json={"id": FILES_BUCKET, "name": FILES_BUCKET, "public": True})

    safe = re.sub(r"[^A-Za-z0-9._-]+", "_", filename or "file").strip("_") or "file"
    path = f"{folder}/{uuid.uuid4().hex[:12]}_{safe}"
    r = httpx.post(
        f"{base}/object/{FILES_BUCKET}/{path}",
        headers={**auth, "Content-Type": content_type or "application/octet-stream", "x-upsert": "true"},
        content=data,
        timeout=60,
    )
    if r.status_code >= 400:
        raise RuntimeError(f"upload failed ({r.status_code}): {r.text}")
    return {"url": f"{base}/object/public/{FILES_BUCKET}/{path}", "name": filename or safe}


def _completed_since(child_id: str, since: str) -> list[tuple[str, str, int | None]]:
    rows = get_supabase().select(
        "activity_sessions",
        {
            "select": "completed_at,level_number,activities!inner(code)",
            "child_id": f"eq.{child_id}",
            "completed_at": f"gte.{since}",
        },
    )
    return [
            ((r.get("activities") or {}).get("code"), r["completed_at"], r.get("level_number"))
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
        "teacher_name": m.get("teacher_name"),
        "activity_code": m.get("activity_code"),
        "level_number": m.get("level_number") or 1,
        "note": m.get("note"),
        "due_date": m.get("due_date"),
        "created_at": row.get("created_at"),
        "is_done": done,
        "title": m.get("title"),
        "link": m.get("link"),
        "points": m.get("points"),
        "file_url": m.get("file_url"),
        "file_name": m.get("file_name"),
        "completed_at": m.get("completed_at"),
        "requires_submission": bool(m.get("requires_submission")),
        "submission_url": m.get("submission_url"),
        "submission_name": m.get("submission_name"),
        "submitted_at": m.get("submitted_at"),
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
            m = r.get("metadata") or {}
            if m.get("requires_submission"):
                done = bool(m.get("submitted_at"))
            else:
                want = int(m.get("level_number") or 1)
                                done = bool(m.get("completed_at")) or (
                                    bool(code) and any(
                                        c == code and (lv is None or lv == want) and _parse(t) > created
                                        for c, t, lv in played))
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


def all_for_child(child_id: str) -> list[dict[str, Any]]:
    """Every assignment for a child (pending AND done), newest first.

    This is what the parent's assignment tracker shows; for_child() above
    only returns what is still to do, for the child's Today's Challenge.
    """
    rows = get_supabase().select(
        "notifications",
        {
            "select": "id,created_at,metadata",
            "type": f"eq.{TYPE}",
            "metadata->>child_id": f"eq.{child_id}",
            "order": "created_at.desc",
        },
    )
    items = _with_done(rows)
    items.sort(key=lambda a: a["created_at"], reverse=True)
    return items


def get_one(access_token: str | None, assignment_id: str) -> dict[str, Any]:
    """One assignment, for a notification deep link. Parent of the child
    (the notification recipient) or a teacher only."""
    user_id = _user_id_from_token(access_token)
    rows = get_supabase().select(
        "notifications",
        {
            "select": "id,created_at,recipient_id,metadata",
            "id": f"eq.{assignment_id}",
            "type": f"eq.{TYPE}",
        },
    )
    if not rows:
        raise LookupError("Assignment not found.")
    if rows[0].get("recipient_id") != user_id:
        child_id = (rows[0].get("metadata") or {}).get("child_id")
        if not (_is_teacher(user_id) and child_id in linked_child_ids(user_id)):
            raise AuthError("You can only view your own child's assignments.")
    return _with_done(rows)[0]

def mark_done(assignment_id: str, child_id: str) -> None:
    """The child's "Mark as completed" for a file/link assignment."""
    _update_metadata(assignment_id, child_id,
                     {"completed_at": datetime.now(timezone.utc).isoformat()})


def submit(assignment_id: str, child_id: str, filename: str, data: bytes,
           content_type: str | None) -> dict[str, str]:
    """The child's uploaded work for an assignment; marks it done."""
    _assignment_for(assignment_id, child_id)  # 404 before storing anything
    stored = _store_file(f"submissions/{child_id}", filename, data, content_type)
    now = datetime.now(timezone.utc).isoformat()
    _update_metadata(assignment_id, child_id, {
        "submission_url": stored["url"],
        "submission_name": stored["name"],
        "submitted_at": now,
        "completed_at": now,
    })
    return stored


def _assignment_for(assignment_id: str, child_id: str) -> dict[str, Any]:
    sb = get_supabase()
    rows = sb.select(
        "notifications",
        {
            "select": "id,metadata",
            "id": f"eq.{assignment_id}",
            "type": f"eq.{TYPE}",
            "metadata->>child_id": f"eq.{child_id}",
        },
    )
    if not rows:
        raise LookupError("Assignment not found.")
    return rows[0]


def _update_metadata(assignment_id: str, child_id: str, changes: dict[str, Any]) -> None:
    sb = get_supabase()
    row = _assignment_for(assignment_id, child_id)
    metadata = {**(row.get("metadata") or {}), **changes}
    r = httpx.patch(
        f"{sb.rest}/notifications",
        params={"id": f"eq.{assignment_id}"},
        headers=sb.headers,
        json={"metadata": metadata},
        timeout=sb.timeout,
    )
    if r.status_code >= 400:
        raise RuntimeError(f"update failed ({r.status_code}): {r.text}")


def for_teacher(teacher: dict[str, Any]) -> list[dict[str, Any]]:
    """The teacher's own assignments, newest first, with done/not done.
    Only for children still linked to this teacher."""
    linked = linked_child_ids(teacher["id"])
    if not linked:
        return []
    rows = get_supabase().select(
        "notifications",
        {
            "select": "id,created_at,metadata",
            "type": f"eq.{TYPE}",
            "metadata->>teacher_id": f"eq.{teacher['id']}",
            "metadata->>child_id": f"in.({','.join(linked)})",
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


def class_skills(teacher: dict[str, Any]) -> list[dict[str, Any]]:
    sb = get_supabase()
    ids = linked_child_ids(teacher["id"])
    if not ids:
        return []
    in_ids = f"in.({','.join(ids)})"
    children = sb.select(
        "children",
        {"select": "id,name,age,grade", "id": in_ids, "order": "name.asc"},
    )
    sessions = sb.select(
        "activity_sessions",
        {
            "select": "child_id,accuracy_percent,completed_at,activities!inner(code)",
            "child_id": in_ids,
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

def recent_activity(teacher: dict[str, Any], child_id: str, limit: int = 5) -> list[dict[str, Any]]:
    """A child's latest finished games, newest first, for Student Details."""
    assert_teacher_linked(teacher["id"], child_id)
    return _recent_activity_rows(child_id, limit)


def child_recent_activity(access_token: str | None, child_id: str, limit: int = 5) -> list[dict[str, Any]]:
    """recent_activity for the child's own parent (or a linked teacher), so
    the parent's Recent Activity is the very same list the teacher sees."""
    assert_child_access(access_token, child_id)
    return _recent_activity_rows(child_id, limit)


def _recent_activity_rows(child_id: str, limit: int) -> list[dict[str, Any]]:
    rows = get_supabase().select(
        "activity_sessions",
        {
            "select": "id,accuracy_percent,completed_at,activities!inner(code)",
            "child_id": f"eq.{child_id}",
            "completed_at": "not.is.null",
            "order": "completed_at.desc",
            "limit": str(limit),
        },
    )
    out = []
    for r in rows:
        code = (r.get("activities") or {}).get("code")
        out.append({
            "session_id": r.get("id"),
            "activity_code": code,
            "activity_name": activity_name(code) if code else "Game",
            "accuracy": r.get("accuracy_percent"),
            "completed_at": r["completed_at"],
        })
    return out


def session_report(teacher: dict[str, Any], session_id: str) -> dict[str, Any]:
    """One finished game session with every answer, for the teacher's
    "Download report" — the app builds the PDF from this."""
    sb = get_supabase()
    sessions = sb.select(
        "activity_sessions",
        {
            "select": "id,child_id,level_number,started_at,completed_at,"
                      "accuracy_percent,correct_count,total_rounds,activities(code,name)",
            "id": f"eq.{session_id}",
            "limit": "1",
        },
    )
    if not sessions:
        raise LookupError("Session not found.")
    session = sessions[0]
    assert_teacher_linked(teacher["id"], session["child_id"])
    attempts = sb.select(
        "activity_attempts",
        {
            "select": "skill_tag,target_text,selected_answer,was_correct,"
                      "response_time_ms,used_hint,attempted_at",
            "session_id": f"eq.{session_id}",
            "order": "attempted_at.asc",
        },
    )
    children = sb.select("children", {"select": "name", "id": f"eq.{session['child_id']}", "limit": "1"})
    return {
        "session": session,
        "attempts": attempts,
        "child_name": (children[0].get("name") if children else None),
    }


def child_assessments(access_token: str | None, child_id: str, limit: int = 1000) -> list[dict[str, Any]]:
    """Every finished assessment of a child, newest first, for the child's
    own parent or a linked teacher. Read here because the tables' own access
    rules only let the parent read them. Same row shape as the app's
    DashboardDataService.getChildActivityHistory assessment rows."""
    assert_child_access(access_token, child_id)
    sb = get_supabase()
    out: list[dict[str, Any]] = []

    def safe(table: str, params: dict[str, str]) -> list[dict[str, Any]]:
        try:
            return sb.select(table, params)
        except Exception as e:  # a missing table must not hide the others
            print(f"[child_assessments] {table}: {e}")
            return []

    # Sound Games, with every answer so the report can list them.
    sessions = safe("assessment_sessions", {
        "select": "*", "child_id": f"eq.{child_id}", "completed_at": "not.is.null"})
    answers: dict[str, list[dict[str, Any]]] = {}
    if sessions:
        ids = ",".join(str(x["id"]) for x in sessions)
        results = safe("assessment_results", {
            "select": "session_id,question_id,task_category,is_correct,response_time_ms,child_answer",
            "session_id": f"in.({ids})"})
        qids = sorted({str(r["question_id"]) for r in results if r.get("question_id") is not None})
        questions = {}
        if qids:
            for q in safe("assessment_questions", {
                    "select": "id,instruction_text,correct_answer", "id": f"in.({','.join(qids)})"}):
                questions[str(q["id"])] = q
        for r in results:
            q = questions.get(str(r.get("question_id")))
            answers.setdefault(str(r["session_id"]), []).append({
                **r,
                "instruction_text": q.get("instruction_text") if q else None,
                "correct_answer": q.get("correct_answer") if q else None,
            })
    for x in sessions:
        out.append({
            "kind": "assessment", "id": x["id"], "source": "assessment_sessions",
            "task_category": "Sound Games Assessment", "total_score": x.get("total_score"),
            "session_duration_ms": x.get("session_duration_ms"), "created_at": x.get("created_at"),
            "completed_at": x.get("completed_at"), "risk_level": x.get("risk_level"),
            "status": "complete", "answers": answers.get(str(x["id"]), []),
            "sound": x,
        })

    for w in safe("writing_assessments", {"select": "*", "child_id": f"eq.{child_id}"}):
        out.append({
            "kind": "assessment", "id": w["id"], "source": "writing_assessments",
            "task_category": "Writing Quest", "total_score": None,
            "risk_level": w.get("risk_level"), "dyslexia_probability": w.get("dyslexia_probability"),
            "summary": w.get("summary"), "feature_flags": w.get("feature_flags"),
            "session_duration_ms": float(w.get("time_spent_seconds") or 0) * 1000,
            "created_at": w.get("created_at"), "completed_at": w.get("created_at"), "status": "complete",
            "writing": w,
        })

    for ph in safe("phonics_assessment_results", {"select": "*", "child_id": f"eq.{child_id}"}):
        out.append({
            "kind": "assessment", "id": ph["id"], "source": "phonics_assessment_results",
            "task_category": "Reading Fun", "total_score": ph.get("accuracy_percent"),
            "session_duration_ms": ph.get("session_duration_ms"), "created_at": ph.get("created_at"),
            "completed_at": ph.get("completed_at") or ph.get("created_at"), "status": "complete",
            "phonics": ph,
        })

    for table in ("ran_results", "ran_assessment_results"):
        rows = safe(table, {"select": "*", "child_id": f"eq.{child_id}"})
        for r in rows:
            out.append({
                "kind": "assessment", "id": r["id"], "source": table,
                "task_category": "Quick Naming", "total_score": r.get("ran_score"),
                "session_duration_ms": float(r.get("naming_time_s") or 0) * 1000,
                "created_at": r.get("created_at"), "completed_at": r.get("created_at"),
                "risk_level": r.get("risk_level"), "raw_result": r.get("raw_result"),
                "ran": r,
                "status": "complete",
            })
        if rows:
            break

    out.sort(key=lambda r: str(r.get("completed_at") or r.get("created_at") or ""), reverse=True)
    return out[:limit]


def child_session_report(access_token: str | None, session_id: str) -> dict[str, Any]:
    """session_report for the child's own parent (or a linked teacher), so
    the parent's report shows every answer just like the teacher's."""
    sb = get_supabase()
    sessions = sb.select(
        "activity_sessions",
        {
            "select": "id,child_id,level_number,started_at,completed_at,"
                      "accuracy_percent,correct_count,total_rounds,activities(code,name)",
            "id": f"eq.{session_id}",
            "limit": "1",
        },
    )
    if not sessions:
        raise LookupError("Session not found.")
    session = sessions[0]
    assert_child_access(access_token, session["child_id"])
    attempts = sb.select(
        "activity_attempts",
        {
            "select": "skill_tag,target_text,selected_answer,was_correct,"
                      "response_time_ms,used_hint,attempted_at",
            "session_id": f"eq.{session_id}",
            "order": "attempted_at.asc",
        },
    )
    children = sb.select("children", {"select": "name", "id": f"eq.{session['child_id']}", "limit": "1"})
    return {
        "session": session,
        "attempts": attempts,
        "child_name": (children[0].get("name") if children else None),
    }

# ─── Class analytics (teacher Analytics tab) ─────────────────────────────────

def class_analytics(teacher: dict[str, Any], child_ids: list[str] | None = None) -> dict[str, Any]:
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
    students = class_skills(teacher)
    if child_ids is not None:
        # A group: keep only those students (class_skills already limits to linked).
        wanted = set(child_ids)
        students = [s for s in students if s["id"] in wanted]
    ids = [s["id"] for s in students]
    sessions = sb.select(
        "activity_sessions",
        {
            "select": "child_id,accuracy_percent,completed_at,duration_ms,activities!inner(code)",
            "child_id": f"in.({','.join(ids)})",
        },
    ) if ids else []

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
        age_weeks = max(0, (now - done_at).days // 7)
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
