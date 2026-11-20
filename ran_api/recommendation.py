"""Dyssist Recommendation Engine — deep learner-state implementation.

The engine chooses WHAT to practise. Adaptive Difficulty remains the authority
for HOW HARD the chosen activity should be. Recommendations are computed only
from saved child evidence and cached in child_recommendations.
"""
from __future__ import annotations

import json
import os
import re
import time
import traceback
from collections import Counter
from datetime import datetime, timezone
from statistics import median
from typing import Any

import httpx

STRUGGLING_BELOW = 60
MASTERED_AT_OR_ABOVE = 85
MIN_ATTEMPTS = 8
SKILL_WINDOW = 20
RECENT_TREND_WINDOW = 5
SKILL_WINDOW_LABEL = "last_20_attempts"
SKILL_WINDOW_PHRASE = "their last 20 tries at this skill"
MAX_LEVEL = 3
ATTEMPT_PAGE_SIZE = 1000   # PostgREST returns at most 1000 rows per request
ATTEMPT_PAGES = 3          # => up to 3000 most recent attempts per child
CACHE_TTL_SECONDS = 300.0  # skill registry / activity map refresh interval

# Elo (per-activity child ability vs per-word difficulty)
ELO_K_CHILD = 24.0
ELO_K_WORD = 6.0
ELO_RUNG_BASE = 800.0      # rung r seeds at 800 + 200*r, same as RungConfig in the app
ELO_RUNG_STEP = 200.0
ELO_MAX_SESSIONS_PER_REFRESH = 5

STATUS_OK = "ok"
STATUS_INSUFFICIENT = "insufficient_data"
STATUS_ALL_MASTERED = "all_mastered"

BAND_STRUGGLING = "struggling"
BAND_DEVELOPING = "developing"
BAND_MASTERED = "mastered"
BAND_NO_DATA = "insufficient_data"


def band_for(score: int | None, attempts_counted: int) -> str:
    if attempts_counted < MIN_ATTEMPTS or score is None:
        return BAND_NO_DATA
    if score < STRUGGLING_BELOW:
        return BAND_STRUGGLING
    if score >= MASTERED_AT_OR_ABOVE:
        return BAND_MASTERED
    return BAND_DEVELOPING


class SupabaseError(RuntimeError):
    pass


class Supabase:
    def __init__(self, url: str, key: str, timeout: float = 20.0):
        self.rest = url.rstrip("/") + "/rest/v1"
        self.headers = {
            "apikey": key,
            "Authorization": f"Bearer {key}",
            "Content-Type": "application/json",
        }
        self.timeout = timeout

    def select(self, table: str, params: dict[str, str]) -> list[dict[str, Any]]:
        r = httpx.get(f"{self.rest}/{table}", params=params, headers=self.headers, timeout=self.timeout)
        if r.status_code >= 400:
            raise SupabaseError(f"{table} select failed ({r.status_code}): {r.text}")
        return r.json()

    def upsert(self, table: str, row: dict[str, Any], on_conflict: str) -> dict[str, Any]:
        r = httpx.post(
            f"{self.rest}/{table}",
            params={"on_conflict": on_conflict},
            headers={**self.headers, "Prefer": "resolution=merge-duplicates,return=representation"},
            json=[row], timeout=self.timeout,
        )
        if r.status_code >= 400:
            raise SupabaseError(f"{table} upsert failed ({r.status_code}): {r.text}")
        body = r.json()
        return body[0] if isinstance(body, list) and body else {}


    def update(self, table: str, params: dict[str, str], values: dict[str, Any]) -> list[dict[str, Any]]:
        """PATCH rows matching `params`; returns the rows actually changed
        (empty list when nothing matched, which makes it usable as a claim)."""
        r = httpx.patch(
            f"{self.rest}/{table}", params=params,
            headers={**self.headers, "Prefer": "return=representation"},
            json=values, timeout=self.timeout,
        )
        if r.status_code >= 400:
            raise SupabaseError(f"{table} update failed ({r.status_code}): {r.text}")
        body = r.json()
        return body if isinstance(body, list) else []

    def upsert_many(self, table: str, rows: list[dict[str, Any]], on_conflict: str) -> None:
        """One request for many rows (instead of one request per row)."""
        if not rows:
            return
        r = httpx.post(
            f"{self.rest}/{table}",
            params={"on_conflict": on_conflict},
            headers={**self.headers, "Prefer": "resolution=merge-duplicates,return=minimal"},
            json=rows, timeout=self.timeout,
        )
        if r.status_code >= 400:
            raise SupabaseError(f"{table} bulk upsert failed ({r.status_code}): {r.text}")


_client: Supabase | None = None

def get_supabase() -> Supabase:
    global _client
    if _client is None:
        url = os.environ.get("SUPABASE_URL")
        key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY") or os.environ.get("SUPABASE_SERVICE_KEY")
        if not url or not key:
            raise RuntimeError("SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be set for the recommendation endpoints")
        _client = Supabase(url, key)
    return _client


_registry_cache: dict[str, dict[str, Any]] | None = None
_registry_loaded_at = 0.0
_activity_map_cache: dict[str, list[dict[str, Any]]] | None = None
_activity_map_loaded_at = 0.0


def skill_registry(sb: Supabase) -> dict[str, dict[str, Any]]:
    # Refreshed every CACHE_TTL_SECONDS so an admin adding a skill tag or
    # mapping does not need a server restart.
    global _registry_cache, _registry_loaded_at
    if _registry_cache is None or time.time() - _registry_loaded_at > CACHE_TTL_SECONDS:
        rows = sb.select("skill_tags", {"select": "tag,display_name,domain", "is_active": "eq.true"})
        _registry_cache = {r["tag"]: r for r in rows}
        _registry_loaded_at = time.time()
    return _registry_cache


def activity_map(sb: Supabase) -> dict[str, list[dict[str, Any]]]:
    global _activity_map_cache, _activity_map_loaded_at
    if _activity_map_cache is None or time.time() - _activity_map_loaded_at > CACHE_TTL_SECONDS:
        rows = sb.select("skill_activity_map", {
            "select": "tag,activity_code,min_level,priority",
            "order": "priority.asc,min_level.asc,activity_code.asc",
        })
        out: dict[str, list[dict[str, Any]]] = {}
        for r in rows:
            out.setdefault(r["tag"], []).append(r)
        _activity_map_cache = out
        _activity_map_loaded_at = time.time()
    return _activity_map_cache


def display_name(sb: Supabase, tag: str | None) -> str:
    if not tag:
        return "this skill"
    entry = skill_registry(sb).get(tag)
    return entry["display_name"] if entry else tag.replace("_", " ")


def _pct(n: float) -> int:
    return max(0, min(100, round(n)))


def _accuracy(rows: list[dict[str, Any]]) -> int | None:
    if not rows:
        return None
    return _pct(100 * sum(1 for r in rows if r.get("was_correct")) / len(rows))


_ATTEMPT_SELECT = (
    "skill_tag,was_correct,used_hint,response_time_ms,attempted_at,target_text,"
    "selected_answer,content_key,word_id,"
    "activity_sessions!inner(child_id,completed_at)"
)


def _state_from_rows(skill_tag: str, rows: list[dict[str, Any]]) -> dict[str, Any]:
    """Pure computation (no I/O): the multi-signal learner state for one skill.

    `rows` are that skill's most recent completed attempts, newest first.
    Correct-with-hint earns half credit in mastery_score.
    """
    n = len(rows)
    if n == 0:
        return {
            "skill_tag": skill_tag, "accuracy": None, "mastery_score": None,
            "independent_accuracy": None, "hint_rate": None,
            "median_response_time_ms": None, "recent_accuracy": None,
            "previous_accuracy": None, "trend_delta": None, "confidence": 0.0,
            "priority_score": 0.0, "attempts_counted": 0,
            "window": SKILL_WINDOW_LABEL, "last_attempt_at": None,
            "band": BAND_NO_DATA, "error_profile": [],
        }

    correct = sum(1 for r in rows if r.get("was_correct"))
    independent_correct = sum(1 for r in rows if r.get("was_correct") and not r.get("used_hint"))
    hinted_correct = sum(1 for r in rows if r.get("was_correct") and r.get("used_hint"))
    hints = sum(1 for r in rows if r.get("used_hint"))
    raw_accuracy = _pct(100 * correct / n)
    independent_accuracy = _pct(100 * independent_correct / n)
    mastery = _pct(100 * (independent_correct + 0.5 * hinted_correct) / n)
    hint_rate = _pct(100 * hints / n)

    times = [int(r["response_time_ms"]) for r in rows if r.get("response_time_ms") is not None and int(r["response_time_ms"]) >= 0]
    median_ms = round(median(times)) if times else None

    recent = rows[:RECENT_TREND_WINDOW]
    previous = rows[RECENT_TREND_WINDOW:RECENT_TREND_WINDOW * 2]
    recent_accuracy = _accuracy(recent)
    previous_accuracy = _accuracy(previous)
    trend_delta = None
    if recent_accuracy is not None and previous_accuracy is not None:
        trend_delta = recent_accuracy - previous_accuracy

    confidence = round(min(1.0, n / SKILL_WINDOW), 3)
    decline_bonus = max(0, -(trend_delta or 0)) * 0.20
    hint_bonus = hint_rate * 0.15
    priority_score = round((100 - mastery) * confidence + hint_bonus + decline_bonus, 2)

    signatures = []
    for r in rows:
        if r.get("was_correct"):
            continue
        key = (r.get("content_key") or r.get("target_text") or "").strip()
        if key:
            signatures.append(key)
    error_profile = [
        {"key": key, "count": count}
        for key, count in Counter(signatures).most_common(5)
    ]

    return {
        "skill_tag": skill_tag,
        "accuracy": raw_accuracy,
        "mastery_score": mastery,
        "independent_accuracy": independent_accuracy,
        "hint_rate": hint_rate,
        "median_response_time_ms": median_ms,
        "recent_accuracy": recent_accuracy,
        "previous_accuracy": previous_accuracy,
        "trend_delta": trend_delta,
        "confidence": confidence,
        "priority_score": priority_score,
        "attempts_counted": n,
        "window": SKILL_WINDOW_LABEL,
        "last_attempt_at": rows[0].get("attempted_at"),
        "band": band_for(mastery, n),
        "error_profile": error_profile,
    }


def _persist_states(sb: Supabase, child_id: str, states: list[dict[str, Any]]) -> None:
    """Store what the recommender believed (one request for all skills).
    Never blocks a recommendation."""
    now = datetime.now(timezone.utc).isoformat()
    rows = [{
        "child_id": child_id, "skill_tag": st["skill_tag"],
        "attempts_counted": st["attempts_counted"], "raw_accuracy": st["accuracy"],
        "mastery_score": st["mastery_score"], "independent_accuracy": st["independent_accuracy"],
        "hint_rate": st["hint_rate"], "median_response_time_ms": st["median_response_time_ms"],
        "recent_accuracy": st["recent_accuracy"], "previous_accuracy": st["previous_accuracy"],
        "trend_delta": st["trend_delta"], "confidence": st["confidence"],
        "band": st["band"], "priority_score": st["priority_score"],
        "last_attempt_at": st["last_attempt_at"], "error_profile": st["error_profile"],
        "updated_at": now,
    } for st in states if st["attempts_counted"] > 0]
    try:
        sb.upsert_many("child_skill_state", rows, on_conflict="child_id,skill_tag")
    except Exception:
        traceback.print_exc()


def learner_state(sb: Supabase, child_id: str, skill_tag: str,
                  rows: list[dict[str, Any]] | None = None) -> dict[str, Any]:
    """State for ONE skill. Pass `rows` to avoid a query (used by rank_skills)."""
    if rows is None:
        rows = sb.select("activity_attempts", {
            "select": _ATTEMPT_SELECT,
            "skill_tag": f"eq.{skill_tag}",
            "activity_sessions.child_id": f"eq.{child_id}",
            "activity_sessions.completed_at": "not.is.null",
            "order": "attempted_at.desc",
            "limit": str(SKILL_WINDOW),
        })
    state = _state_from_rows(skill_tag, rows)
    _persist_states(sb, child_id, [state])
    return state


def _attempts_by_skill(sb: Supabase, child_id: str) -> dict[str, list[dict[str, Any]]]:
    """The child's last SKILL_WINDOW completed attempts for every registry
    skill, in 1-3 requests total (was: 1 + one request per skill)."""
    registry = skill_registry(sb)
    out: dict[str, list[dict[str, Any]]] = {}
    for page in range(ATTEMPT_PAGES):
        rows = sb.select("activity_attempts", {
            "select": _ATTEMPT_SELECT,
            "skill_tag": "not.is.null",
            "activity_sessions.child_id": f"eq.{child_id}",
            "activity_sessions.completed_at": "not.is.null",
            "order": "attempted_at.desc",
            "limit": str(ATTEMPT_PAGE_SIZE),
            "offset": str(page * ATTEMPT_PAGE_SIZE),
        })
        for r in rows:
            tag = r.get("skill_tag")
            if tag not in registry:
                continue
            bucket = out.setdefault(tag, [])
            if len(bucket) < SKILL_WINDOW:
                bucket.append(r)
        if len(rows) < ATTEMPT_PAGE_SIZE:
            break
    return out


def _elo_update(ability: float, difficulty: float, score: float) -> tuple[float, float]:
    expected = 1 / (1 + 10 ** ((difficulty - ability) / 400))
    return (ability + ELO_K_CHILD * (score - expected),
            difficulty + ELO_K_WORD * (expected - score))


def apply_pending_elo(sb: Supabase, child_id: str) -> int:
    """Apply Elo for the child's completed sessions that have not been rated.

    Why here: `words` is read-only for app users (RLS), so the app can never
    update a word's difficulty. The service key can. Every game already calls
    /recommendation/refresh after each session, so rating here makes Elo work
    for EVERY activity that logs `word_id`, with no per-game code.

    - Idempotent: a session is claimed with a conditional PATCH on
      activity_sessions.elo_applied_at.
    - Only vocabulary words (content_type = 'word') are rated.
    - Correct-with-hint scores 0.5 (same weighting as mastery).
    Returns the number of sessions applied. Never raises.
    """
    applied = 0
    try:
        sessions = sb.select("activity_sessions", {
            "select": "id,activity_id",
            "child_id": f"eq.{child_id}",
            "completed_at": "not.is.null",
            "elo_applied_at": "is.null",
            "order": "completed_at.asc",
            "limit": str(ELO_MAX_SESSIONS_PER_REFRESH),
        })
        for sess in sessions:
            now = datetime.now(timezone.utc).isoformat()
            claimed = sb.update(
                "activity_sessions",
                {"id": f"eq.{sess['id']}", "elo_applied_at": "is.null"},
                {"elo_applied_at": now},
            )
            if not claimed:
                continue

            attempts = sb.select("activity_attempts", {
                "select": "word_id,was_correct,used_hint",
                "session_id": f"eq.{sess['id']}",
                "word_id": "not.is.null",
                "order": "attempted_at.asc",
            })
            ids = sorted({a["word_id"] for a in attempts})
            if not ids:
                continue
            words = {w["id"]: w for w in sb.select("words", {
                "select": "id,content_type,elo_difficulty",
                "id": f"in.({','.join(ids)})",
            })}
            prog = sb.select("activity_progress", {
                "select": "elo_ability,current_rung",
                "child_id": f"eq.{child_id}", "activity_id": f"eq.{sess['activity_id']}",
                "limit": "1",
            })
            row = prog[0] if prog else {}
            ability = row.get("elo_ability")
            if ability is None:
                ability = ELO_RUNG_BASE + ELO_RUNG_STEP * int(row.get("current_rung") if row.get("current_rung") is not None else 1)
            ability = float(ability)

            difficulty: dict[str, float] = {}
            for a in attempts:
                w = words.get(a["word_id"])
                if not w or (w.get("content_type") or "word") != "word":
                    continue
                ok = bool(a.get("was_correct"))
                score = (0.5 if a.get("used_hint") else 1.0) if ok else 0.0
                d = difficulty.get(w["id"])
                if d is None:
                    d = float(w["elo_difficulty"]) if w.get("elo_difficulty") is not None else 1000.0
                ability, difficulty[w["id"]] = _elo_update(ability, d, score)
            if not difficulty:
                continue

            sb.upsert("activity_progress", {
                "child_id": child_id, "activity_id": sess["activity_id"],
                "elo_ability": round(ability, 2), "updated_at": now,
            }, on_conflict="child_id,activity_id")
            for wid, d in difficulty.items():
                sb.update("words", {"id": f"eq.{wid}"}, {"elo_difficulty": round(d, 2)})
            applied += 1
    except Exception:
        # Most likely the elo_applied_at migration has not been run yet.
        traceback.print_exc()
    return applied


# Backward-compatible name used by older tests/callers.
def skill_accuracy(sb: Supabase, child_id: str, skill_tag: str) -> dict[str, Any]:
    return learner_state(sb, child_id, skill_tag)


def practised_skills(sb: Supabase, child_id: str) -> list[str]:
    rows = sb.select("activity_attempts", {
        "select": "skill_tag,activity_sessions!inner(child_id,completed_at)",
        "skill_tag": "not.is.null",
        "activity_sessions.child_id": f"eq.{child_id}",
        "activity_sessions.completed_at": "not.is.null",
        "limit": "3000",
    })
    registry = skill_registry(sb)
    seen: list[str] = []
    for r in rows:
        tag = r.get("skill_tag")
        if tag in registry and tag not in seen:
            seen.append(tag)
    return seen


def rank_skills(sb: Supabase, child_id: str) -> list[dict[str, Any]]:
    scored = [_state_from_rows(tag, rows) for tag, rows in _attempts_by_skill(sb, child_id).items()]
    _persist_states(sb, child_id, scored)
    scored.sort(key=lambda m: (m["band"] == BAND_NO_DATA, -float(m.get("priority_score") or 0), m["skill_tag"]))
    return scored


def progress_state(sb: Supabase, child_id: str) -> dict[str, dict[str, int]]:
    rows = sb.select("activity_progress", {
        "select": "unlocked_level,placement_rung,current_rung,highest_unlocked_rung,activities!inner(code)",
        "child_id": f"eq.{child_id}",
    })
    out: dict[str, dict[str, int]] = {}
    for r in rows:
        code = (r.get("activities") or {}).get("code")
        if not code:
            continue
        out[code] = {
            "unlocked_level": int(r.get("unlocked_level") or 1),
            "placement_rung": int(r.get("placement_rung") if r.get("placement_rung") is not None else (r.get("current_rung") if r.get("current_rung") is not None else 1)),
            "current_rung": int(r.get("current_rung") if r.get("current_rung") is not None else 1),
            "highest_unlocked_rung": int(r.get("highest_unlocked_rung") if r.get("highest_unlocked_rung") is not None else 1),
        }
    return out


def unlocked_levels(sb: Supabase, child_id: str) -> dict[str, int]:
    return {k: v["unlocked_level"] for k, v in progress_state(sb, child_id).items()}


def _visible_level_from_rung(rung: int, placement_rung: int) -> int:
    """Project internal rung onto the child's three visible levels.

    Placement is the fixed baseline: placement rung itself appears as Level 1.
    A temporary support dip below placement still remains visible Level 1.
    Higher rungs advance sequentially and are capped at visible Level 3.
    """
    if rung <= placement_rung:
        return 1
    return max(1, min(3, rung - placement_rung + 1))


def _recent_activity_counts(sb: Supabase, child_id: str) -> Counter[str]:
    rows = sb.select("activity_sessions", {
        "select": "completed_at,activities!inner(code)",
        "child_id": f"eq.{child_id}",
        "completed_at": "not.is.null",
        "order": "completed_at.desc",
        "limit": "6",
    })
    return Counter((r.get("activities") or {}).get("code") for r in rows if (r.get("activities") or {}).get("code"))


def _activity_effectiveness(sb: Supabase, child_id: str, code: str) -> dict[str, Any]:
    """Single-activity version kept for older callers; the engine itself
    uses session_context() so it costs one query per recompute."""
    return session_context(sb, child_id)["effectiveness"].get(
        code, {"sessions": 0, "average_accuracy": None, "trend": None})


def session_context(sb: Supabase, child_id: str) -> dict[str, Any]:
    """One query: recent repetition counts AND per-activity effectiveness."""
    rows = sb.select("activity_sessions", {
        "select": "accuracy_percent,completed_at,activities!inner(code)",
        "child_id": f"eq.{child_id}",
        "completed_at": "not.is.null",
        "order": "completed_at.desc",
        "limit": "60",
    })
    recent_counts: Counter[str] = Counter()
    per_code: dict[str, list[int]] = {}
    for i, r in enumerate(rows):
        code = (r.get("activities") or {}).get("code")
        if not code:
            continue
        if i < 6:
            recent_counts[code] += 1
        acc = r.get("accuracy_percent")
        if acc is not None and len(per_code.setdefault(code, [])) < 5:
            per_code[code].append(int(round(float(acc))))
    effectiveness = {
        code: {
            "sessions": len(v),
            "average_accuracy": round(sum(v) / len(v)),
            "trend": (v[0] - v[-1]) if len(v) >= 2 else None,
        }
        for code, v in per_code.items() if v
    }
    return {"recent_counts": recent_counts, "effectiveness": effectiveness}


def pick_activity(sb: Supabase, child_id: str, skill_tag: str, progress: dict[str, dict[str, int]],
                  ctx: dict[str, Any] | None = None) -> tuple[str, int, dict[str, Any]] | None:
    """Choose an eligible mapped activity, while Adaptive Difficulty supplies level.

    Mapping priority remains authoritative. When several activities teach the
    same skill, recent repetition is penalised and positive child-specific
    activity trend is preferred. The returned visible level follows current_rung,
    not the mapping's min_level, while never going below min_level or above an
    unlocked visible level.
    """
    ctx = ctx or session_context(sb, child_id)
    recent_counts = ctx["recent_counts"]
    candidates: list[tuple[float, str, int, dict[str, Any]]] = []
    for entry in activity_map(sb).get(skill_tag, []):
        code = entry["activity_code"]
        min_level = int(entry.get("min_level") or 1)
        p = progress.get(code, {"unlocked_level": 1, "placement_rung": 1, "current_rung": 1, "highest_unlocked_rung": 1})
        highest_playable = min(int(p.get("unlocked_level") or 1), MAX_LEVEL)
        if min_level > highest_playable:
            continue
        current_level = _visible_level_from_rung(
            int(p.get("current_rung") or 1),
            int(p.get("placement_rung") if p.get("placement_rung") is not None else (p.get("current_rung") or 1)),
        )
        level = max(min_level, min(current_level, highest_playable))
        eff = ctx["effectiveness"].get(code, {"sessions": 0, "average_accuracy": None, "trend": None})
        repetition_penalty = recent_counts.get(code, 0) * 15
        trend_bonus = max(0, int(eff.get("trend") or 0)) * 0.25
        score = int(entry.get("priority") or 1) * 100 + repetition_penalty - trend_bonus
        candidates.append((score, code, level, {
            "mapping_priority": int(entry.get("priority") or 1),
            "min_level": min_level,
            "placement_rung": int(p.get("placement_rung") if p.get("placement_rung") is not None else (p.get("current_rung") or 1)),
            "current_rung": int(p.get("current_rung") or 1),
            "visible_level": level,
            "recent_repetitions": recent_counts.get(code, 0),
            "effectiveness": eff,
        }))
    if not candidates:
        return None
    candidates.sort(key=lambda x: (x[0], x[1]))
    _, code, level, why = candidates[0]
    return code, level, why


ACTIVITY_NAMES = {
    "sound_smash": "Sound Smash", "sound_detective": "Sound Detective",
    "letter_trace": "Letter Trace", "pattern_detective": "Pattern Detective",
    "monster_names": "Monster Names", "beat_your_score": "Beat Your Score",
    "word_machine": "Word Machine", "word_vines": "Word Vines",
    "sound_to_spell": "Sound to Spell", "sight_word_flash": "Sight Word Flash",
    "rhyme_match": "Rhyme Match", "odd_one_out": "Odd One Out",
    "fill_the_blank": "Fill the Blank", "reading_time": "Reading Time",
}

def activity_name(code: str | None) -> str:
    if not code:
        return "practice"
    return ACTIVITY_NAMES.get(code, code.replace("_", " ").title())


CORE_SKILL_ORDER = [
    "pa_rhyme", "pa_blending", "pa_sound_isolation", "pa_sound_counting",
    "pa_segmentation", "decoding_cvc", "spelling_sound_to_letter",
    "sight_word_recall", "decoding_digraph_sh", "decoding_digraph_th",
    "decoding_blend", "decoding_chunk", "spelling_pattern",
    "comprehension_cloze", "morphology_compound", "morphology_prefix",
    "morphology_suffix", "comprehension_odd_one_out", "reading_fluency",
    "handwriting_word_writing",
]
PATH_LENGTH = 6
KIND_NEEDS_PRACTICE = "needs_practice"
KIND_KEEP_PRACTISING = "keep_practising"
KIND_CORE_SKILL = "core_skill"
KIND_DAILY_READING = "daily_reading"


def build_learning_path(sb: Supabase, child_id: str, ranked: list[dict[str, Any]], progress: dict[str, dict[str, int]],
                        ctx: dict[str, Any] | None = None) -> list[dict[str, Any]]:
    path: list[dict[str, Any]] = []
    seen_codes: set[str] = set()

    def add(tag: str, kind: str, metrics: dict[str, Any] | None) -> None:
        # One slot is always kept for Reading Time (appended below).
        if len(path) >= PATH_LENGTH - 1:
            return
        target = pick_activity(sb, child_id, tag, progress, ctx)
        if target is None:
            return
        code, level, choice = target
        if code in seen_codes:
            return
        seen_codes.add(code)
        skill = display_name(sb, tag)
        game = activity_name(code)
        mastery = (metrics or {}).get("mastery_score")
        raw = (metrics or {}).get("accuracy")
        n = int((metrics or {}).get("attempts_counted") or 0)
        if kind == KIND_NEEDS_PRACTICE:
            reason = f"{mastery}% independent-weighted mastery on {skill} over {n} recent tries. {game} targets this skill."
        elif kind == KIND_KEEP_PRACTISING:
            reason = f"{mastery}% mastery on {skill}; it is developing but not yet at {MASTERED_AT_OR_ABOVE}%. {game} continues practice."
        else:
            reason = f"{skill[:1].upper()+skill[1:]} is a core skill with limited evidence so far. {game} practises it."
        path.append({
            "activity_code": code, "activity_name": game, "level_number": level,
            "skill_tag": tag, "skill_display": skill, "kind": kind,
            "accuracy": raw, "mastery_score": mastery, "attempts_counted": n,
            "reason": reason, "activity_choice": choice,
        })

    for m in ranked:
        if m["band"] == BAND_STRUGGLING:
            add(m["skill_tag"], KIND_NEEDS_PRACTICE, m)
    for m in ranked:
        if m["band"] == BAND_DEVELOPING:
            add(m["skill_tag"], KIND_KEEP_PRACTISING, m)

    by_tag = {m["skill_tag"]: m for m in ranked}
    registry = skill_registry(sb)
    for tag in CORE_SKILL_ORDER:
        m = by_tag.get(tag)
        if tag not in registry or (m and m["band"] != BAND_NO_DATA):
            continue
        add(tag, KIND_CORE_SKILL, m)

    # Reading Time is free reading: there is nothing to score, so it is never
    # ranked by accuracy (a permanent 100% would crowd out real skills). Its
    # slot is reserved so it is always on the path as a daily-reading habit,
    # at the level the child has reached.
    if "reading_time" not in seen_codes:
        p = progress.get("reading_time") or {}
        level = max(1, min(int(p.get("unlocked_level") or 1), MAX_LEVEL))
        path.append({
            "activity_code": "reading_time", "activity_name": activity_name("reading_time"),
            "level_number": level, "skill_tag": None, "skill_display": "Reading for fun",
            "kind": KIND_DAILY_READING, "accuracy": None, "mastery_score": None,
            "attempts_counted": 0,
            "reason": "A little reading every day builds fluency and confidence. Reading Time has no score.",
            "activity_choice": {"visible_level": level, "unlocked_level": int(p.get("unlocked_level") or 1)},
        })
    return path


def recompute(child_id: str) -> dict[str, Any]:
    sb = get_supabase()
    apply_pending_elo(sb, child_id)   # rate unrated sessions (all activities)
    ranked = rank_skills(sb, child_id)
    progress = progress_state(sb, child_id)
    ctx = session_context(sb, child_id)   # one query, reused for every pick
    now = datetime.now(timezone.utc).isoformat()

    measured = [m for m in ranked if m["band"] != BAND_NO_DATA]
    struggling = [m for m in ranked if m["band"] == BAND_STRUGGLING]
    developing = [m for m in ranked if m["band"] == BAND_DEVELOPING]

    # First priority: struggling. If none, keep developing skills moving.
    pool = struggling if struggling else developing
    chosen = None
    target = None
    for m in pool:
        t = pick_activity(sb, child_id, m["skill_tag"], progress, ctx)
        if t is not None:
            chosen, target = m, t
            break

    ranking_summary = [{
        "skill_tag": m["skill_tag"], "skill_display": display_name(sb, m["skill_tag"]),
        "accuracy": m["accuracy"], "mastery_score": m["mastery_score"],
        "independent_accuracy": m["independent_accuracy"], "hint_rate": m["hint_rate"],
        "trend_delta": m["trend_delta"], "confidence": m["confidence"],
        "priority_score": m["priority_score"], "attempts_counted": m["attempts_counted"],
        "band": m["band"], "error_profile": m["error_profile"],
    } for m in ranked]

    learning_path = build_learning_path(sb, child_id, ranked, progress, ctx)

    if chosen is None:
        all_mastered = bool(measured) and all(m["band"] == BAND_MASTERED for m in measured)
        if all_mastered:
            status = STATUS_ALL_MASTERED
            reason_short = "Recent measured skills are currently mastered."
            reason_detail = "Every skill with enough recent evidence is at or above the mastery threshold."
        else:
            status = STATUS_INSUFFICIENT
            reason_short = "Not enough mapped evidence yet to make a specific suggestion."
            reason_detail = f"A skill needs at least {MIN_ATTEMPTS} recent attempts, and it must have an eligible mapped activity."
        row = {
            "child_id": child_id, "status": status, "skill_tag": None,
            "activity_code": None, "level_number": None,
            "reason_short": reason_short, "reason_detail": reason_detail,
            "metrics": {"window": SKILL_WINDOW_LABEL, "min_attempts": MIN_ATTEMPTS,
                        "skills_considered": len(ranked), "ranking": ranking_summary,
                        "learning_path": learning_path, "engine_version": "deep_v2"},
            "computed_at": now,
        }
    else:
        code, level, activity_choice = target
        skill = display_name(sb, chosen["skill_tag"])
        game = activity_name(code)
        errors = chosen.get("error_profile") or []
        error_phrase = ""
        if errors:
            error_phrase = " Common recent misses include " + ", ".join(str(e["key"]) for e in errors[:3]) + "."
        trend = chosen.get("trend_delta")
        trend_phrase = ""
        if trend is not None:
            trend_phrase = f" Recent-vs-previous trend is {trend:+d} points."
        kind_phrase = "needs extra practice" if chosen["band"] == BAND_STRUGGLING else "is still developing"
        row = {
            "child_id": child_id, "status": STATUS_OK,
            "skill_tag": chosen["skill_tag"], "activity_code": code,
            "level_number": level,
            "reason_short": f"{skill[:1].upper()+skill[1:]} {kind_phrase}; {game} is the next targeted activity.",
            "reason_detail": (
                f"Across {chosen['attempts_counted']} recent tries, raw accuracy was {chosen['accuracy']}% and "
                f"independent-weighted mastery was {chosen['mastery_score']}%. Hint use was {chosen['hint_rate']}%."
                f"{trend_phrase}{error_phrase} {game} is mapped to this skill; its visible level follows the child's current adaptive rung."
            ),
            "metrics": {
                **chosen, "min_attempts": MIN_ATTEMPTS,
                "struggling_below": STRUGGLING_BELOW,
                "mastered_at_or_above": MASTERED_AT_OR_ABOVE,
                "activity_name": game, "activity_choice": activity_choice,
                "skills_considered": len(ranked), "ranking": ranking_summary,
                "learning_path": learning_path, "engine_version": "deep_v2",
            },
            "computed_at": now,
        }

    stored = sb.upsert("child_recommendations", row, on_conflict="child_id")
    return to_api(sb, stored or row)


def fetch(child_id: str) -> dict[str, Any]:
    sb = get_supabase()
    rows = sb.select("child_recommendations", {"select": "*", "child_id": f"eq.{child_id}", "limit": "1"})
    if not rows:
        return {"child_id": child_id, "status": STATUS_INSUFFICIENT, "skill_tag": None,
                "skill_display": None, "activity_code": None, "level_number": None,
                "reason_short": "Not enough practice yet to suggest anything.",
                "metrics": {"window": SKILL_WINDOW_LABEL, "min_attempts": MIN_ATTEMPTS}, "computed_at": None}
    return to_api(sb, rows[0])


def to_api(sb: Supabase, row: dict[str, Any]) -> dict[str, Any]:
    metrics = row.get("metrics") or {}
    if isinstance(metrics, str):
        metrics = json.loads(metrics)
    return {
        "id": row.get("id"), "child_id": row["child_id"],
        "status": row.get("status", STATUS_OK), "skill_tag": row.get("skill_tag"),
        "skill_display": display_name(sb, row.get("skill_tag")) if row.get("skill_tag") else None,
        "activity_code": row.get("activity_code"),
        "activity_name": activity_name(row.get("activity_code")) if row.get("activity_code") else None,
        "level_number": row.get("level_number"), "reason_short": row.get("reason_short"),
        "reason_detail": row.get("reason_detail"), "metrics": metrics,
        "computed_at": row.get("computed_at"),
    }



# ─── Full parent insights ────────────────────────────────────────────────────
#
# Everything a parent could reasonably ask about their child, gathered from the
# saved tables in one place. It feeds BOTH the AI Insights tab (GET /insights)
# and the "Why?" / ask-anything popup (/explain), so the screen and the chat can
# never disagree. All numbers are computed here from stored rows; the language
# model only phrases them.

def _safe_select(sb: Supabase, table: str, params: dict[str, str]) -> list[dict[str, Any]]:
    """A missing table or column must not take the whole insights view down."""
    try:
        return sb.select(table, params)
    except Exception:
        traceback.print_exc()
        return []


def _parse_ts(raw: Any) -> datetime | None:
    if not raw:
        return None
    try:
        return datetime.fromisoformat(str(raw).replace("Z", "+00:00"))
    except ValueError:
        return None


def _skills_overview(sb: Supabase, child_id: str, fallback: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """EVERY skill the child has practised, not just the best and worst one."""
    rows = _safe_select(sb, "child_skill_state", {"select": "*", "child_id": f"eq.{child_id}"})
    registry = skill_registry(sb)
    out: list[dict[str, Any]] = []
    if rows:
        for r in rows:
            tag = r["skill_tag"]
            entry = registry.get(tag, {})
            ms = r.get("median_response_time_ms")
            out.append({
                "skill_tag": tag,
                "skill": entry.get("display_name") or tag.replace("_", " "),
                "area": (entry.get("domain") or "").replace("_", " ") or None,
                "band": r.get("band"),
                "evidence": "measured" if r.get("band") != BAND_NO_DATA else f"early signal only (fewer than {MIN_ATTEMPTS} tries)",
                "mastery_percent": r.get("mastery_score"),
                "accuracy_percent": r.get("raw_accuracy"),
                "independent_accuracy_percent": r.get("independent_accuracy"),
                "hint_use_percent": r.get("hint_rate"),
                "typical_answer_time_seconds": round(ms / 1000, 1) if ms is not None else None,
                "recent_vs_previous_change_points": r.get("trend_delta"),
                "tries_counted": r.get("attempts_counted"),
                "last_practised": r.get("last_attempt_at"),
                "most_missed_items": [e.get("key") for e in (r.get("error_profile") or [])[:5]],
                "priority_score": r.get("priority_score"),
            })
    else:
        # Row not written yet (older child): use the ranking stored on the recommendation.
        for m in fallback:
            out.append({
                "skill_tag": m.get("skill_tag"), "skill": m.get("skill_display"),
                "area": None, "band": m.get("band"),
                "evidence": "measured" if m.get("band") != BAND_NO_DATA else f"early signal only (fewer than {MIN_ATTEMPTS} tries)",
                "mastery_percent": m.get("mastery_score"), "accuracy_percent": m.get("accuracy"),
                "independent_accuracy_percent": m.get("independent_accuracy"),
                "hint_use_percent": m.get("hint_rate"), "typical_answer_time_seconds": None,
                "recent_vs_previous_change_points": m.get("trend_delta"),
                "tries_counted": m.get("attempts_counted"), "last_practised": None,
                "most_missed_items": [e.get("key") for e in (m.get("error_profile") or [])[:5]],
                "priority_score": m.get("priority_score"),
            })
    order = {BAND_STRUGGLING: 0, BAND_DEVELOPING: 1, BAND_MASTERED: 2, BAND_NO_DATA: 3}
    out.sort(key=lambda s: (order.get(s["band"], 4), s["mastery_percent"] if s["mastery_percent"] is not None else 101))
    return out


def _practice_overview(sb: Supabase, child_id: str, progress: dict[str, dict[str, int]]) -> dict[str, Any]:
    rows = _safe_select(sb, "activity_sessions", {
        "select": "started_at,completed_at,duration_ms,accuracy_percent,correct_count,total_rounds,level_number,passed,activities(code,name)",
        "child_id": f"eq.{child_id}",
        "order": "started_at.desc",
        "limit": "500",
    })
    now = datetime.now(timezone.utc)
    for r in rows:  # some games store only correct_count / total_rounds
        if r.get("accuracy_percent") is None and r.get("total_rounds"):
            r["accuracy_percent"] = 100 * (r.get("correct_count") or 0) / r["total_rounds"]
    done = [r for r in rows if r.get("completed_at")]
    unfinished = len(rows) - len(done)

    def minutes(rs: list[dict[str, Any]]) -> int:
        return round(sum(int(r.get("duration_ms") or 0) for r in rs) / 60000)

    def within(days: int) -> list[dict[str, Any]]:
        out = []
        for r in done:
            t = _parse_ts(r["completed_at"])
            if t and (now - t).days < days:
                out.append(r)
        return out

    active_days = sorted({t.date() for r in done if (t := _parse_ts(r["completed_at"]))}, reverse=True)
    streak = 0
    if active_days:
        cursor = now.date()
        if active_days[0] < cursor and (cursor - active_days[0]).days > 1:
            streak = 0
        else:
            cursor = active_days[0]
            for d in active_days:
                if d == cursor:
                    streak += 1
                    cursor = cursor.fromordinal(cursor.toordinal() - 1)
                else:
                    break

    by_code: dict[str, list[dict[str, Any]]] = {}
    for r in done:
        code = (r.get("activities") or {}).get("code")
        if code:
            by_code.setdefault(code, []).append(r)
    activities = []
    for code, rs in by_code.items():  # rs is newest first
        accs = [float(r["accuracy_percent"]) for r in rs[:5] if r.get("accuracy_percent") is not None]
        prog = progress.get(code, {})
        activities.append({
            "game": activity_name(code), "activity_code": code,
            "sessions_completed": len(rs),
            "total_minutes": minutes(rs),
            "latest_accuracy_percent": round(accs[0]) if accs else None,
            "average_accuracy_last_5_sessions_percent": round(sum(accs) / len(accs)) if accs else None,
            "change_latest_vs_oldest_of_last_5_points": round(accs[0] - accs[-1]) if len(accs) >= 2 else None,
            "highest_level_played": max((int(r.get("level_number") or 1) for r in rs), default=1),
            "level_unlocked": prog.get("unlocked_level"),
            "last_played": rs[0].get("completed_at"),
        })
    activities.sort(key=lambda a: -a["sessions_completed"])

    # Strongest / weakest game by recent accuracy. Reading Time is free
    # reading with no score, so it is never ranked.
    scored_games = [a for a in activities
                    if a["activity_code"] != "reading_time"
                    and a["average_accuracy_last_5_sessions_percent"] is not None]
    scored_games.sort(key=lambda a: (-a["average_accuracy_last_5_sessions_percent"], -a["sessions_completed"]))

    def _game_pick(a: dict[str, Any]) -> dict[str, Any]:
        return {
            "game": a["game"],
            "average_accuracy_last_5_sessions_percent": a["average_accuracy_last_5_sessions_percent"],
            "sessions_completed": a["sessions_completed"],
            "note": "based on a single session so far" if a["sessions_completed"] < 2 else None,
        }
    strongest_game = _game_pick(scored_games[0]) if scored_games else None
    weakest_game = _game_pick(scored_games[-1]) if len(scored_games) >= 2 else None

    recent = [{
        "date": r["completed_at"], "game": activity_name((r.get("activities") or {}).get("code")),
        "level": r.get("level_number"),
        "accuracy_percent": round(float(r["accuracy_percent"])) if r.get("accuracy_percent") is not None else None,
        "minutes": round(int(r.get("duration_ms") or 0) / 60000, 1),
        "passed": r.get("passed"),
    } for r in done[:10]]

    last = _parse_ts(done[0]["completed_at"]) if done else None
    return {
        "sessions_completed_total": len(done),
        "sessions_not_finished": unfinished,
        "total_practice_minutes": minutes(done),
        "sessions_last_7_days": len(within(7)), "minutes_last_7_days": minutes(within(7)),
        "sessions_last_30_days": len(within(30)), "minutes_last_30_days": minutes(within(30)),
        "days_active_last_7": len({_parse_ts(r["completed_at"]).date() for r in within(7)}),
        "current_streak_days": streak,
        "last_active": done[0]["completed_at"] if done else None,
        "days_since_last_active": (now - last).days if last else None,
        "strongest_game": strongest_game,
        "weakest_game": weakest_game,
        "games": activities,
        "recent_sessions": recent,
        "note": "Only the most recent 500 sessions are counted.",
    }


def _assessments_overview(sb: Supabase, child_id: str) -> dict[str, Any]:
    def latest(table: str, fields: str, order: str) -> dict[str, Any] | None:
        rows = _safe_select(sb, table, {"select": fields, "child_id": f"eq.{child_id}", "order": f"{order}.desc", "limit": "1"})
        return rows[0] if rows else None

    out: dict[str, Any] = {}
    p = latest("phonics_assessment_results", "accuracy_percent,created_at", "created_at")
    if p:
        out["reading_fun"] = {"accuracy_percent": p.get("accuracy_percent"), "date": p.get("created_at")}
    r = (latest("ran_results", "ran_score,norm_status,naming_time_s,created_at", "created_at")
         or latest("ran_assessment_results", "ran_score,norm_status,naming_time_s,created_at", "created_at"))
    if r:
        out["quick_naming"] = {"score": r.get("ran_score"), "result": r.get("norm_status"),
                               "naming_time_seconds": r.get("naming_time_s"), "date": r.get("created_at")}
    w = latest("writing_assessments", "risk_level,prediction,feature_flags,time_spent_seconds,created_at", "created_at")
    if w:
        flags = w.get("feature_flags") if isinstance(w.get("feature_flags"), dict) else {}
        out["writing_quest"] = {
            "result": w.get("risk_level") or w.get("prediction"),
            "areas_flagged": [k.replace("_", " ") for k, v in flags.items() if v is True],
            "areas_ok": [k.replace("_", " ") for k, v in flags.items() if v is False],
            "date": w.get("created_at"),
        }
    s = latest("assessment_sessions", "total_score,risk_level,score_breakdown,completed_at", "completed_at")
    if s:
        parts = {}
        if isinstance(s.get("score_breakdown"), dict):
            for k, v in s["score_breakdown"].items():
                if isinstance(v, dict) and v.get("pct") is not None:
                    parts[k.replace("_", " ")] = round(float(v["pct"]))
        out["sound_games"] = {"score": s.get("total_score"), "result": s.get("risk_level"),
                              "part_scores_percent": parts, "date": s.get("completed_at")}
    out["note"] = ("These are screening activities that show where practice may help. "
                   "They are not a diagnosis. Only the latest result of each is kept here.")
    return out


def child_insights(sb: Supabase, child_id: str) -> dict[str, Any]:
    """The complete, parent-facing picture of one child, from saved rows only."""
    child = _safe_select(sb, "children", {"select": "id,name", "id": f"eq.{child_id}", "limit": "1"})
    rec_rows = _safe_select(sb, "child_recommendations", {"select": "*", "child_id": f"eq.{child_id}", "limit": "1"})
    rec = to_api(sb, rec_rows[0]) if rec_rows else None
    ranking = ((rec or {}).get("metrics") or {}).get("ranking") or []

    skills = _skills_overview(sb, child_id, ranking)
    progress = progress_state(sb, child_id)
    achievements = _safe_select(sb, "child_achievements", {"select": "achievement_code", "child_id": f"eq.{child_id}"})

    measured = [s for s in skills if s["band"] != BAND_NO_DATA]
    improving = [s for s in measured if (s["recent_vs_previous_change_points"] or 0) >= 10]
    slipping = [s for s in measured if (s["recent_vs_previous_change_points"] or 0) <= -10]
    leans_on_hints = [s for s in measured if (s["hint_use_percent"] or 0) >= 40]

    # Strongest / weakest skill. "measured" skills have enough tries to be
    # trusted; otherwise fall back to early signals (3+ tries), clearly marked,
    # so a parent asking "what is my child best at?" still gets an answer.
    def _pick(s: dict[str, Any], value_key: str) -> dict[str, Any]:
        return {"skill": s["skill"], value_key: s[value_key], "tries_counted": s["tries_counted"],
                "evidence": s["evidence"]}

    early = [s for s in skills if s["band"] == BAND_NO_DATA and (s["tries_counted"] or 0) >= 3
             and s["accuracy_percent"] is not None]
    strongest_skill = weakest_skill = None
    if measured:
        by_m = sorted(measured, key=lambda s: (-(s["mastery_percent"] or 0), -(s["tries_counted"] or 0)))
        strongest_skill = _pick(by_m[0], "mastery_percent")
        if len(by_m) > 1:
            weakest_skill = _pick(by_m[-1], "mastery_percent")
    elif early:
        by_a = sorted(early, key=lambda s: (-(s["accuracy_percent"] or 0), -(s["tries_counted"] or 0)))
        strongest_skill = _pick(by_a[0], "accuracy_percent")
        if len(by_a) > 1:
            weakest_skill = _pick(by_a[-1], "accuracy_percent")

    practice = _practice_overview(sb, child_id, progress)

    return {
        "child_name": child[0].get("name") if child else None,
        "strongest_skill": strongest_skill,
        "weakest_skill": weakest_skill,
        "strongest_game": practice.get("strongest_game"),
        "weakest_game": practice.get("weakest_game"),
        "how_to_read_highlights": (
            "strongest/weakest skill come from skills with enough tries; if none have enough, "
            "they come from early signals and say so in 'evidence'. Games are ranked by average "
            "accuracy over their last 5 sessions."
        ),
        "rules": {
            "needs_practice_below_percent": STRUGGLING_BELOW,
            "mastered_at_or_above_percent": MASTERED_AT_OR_ABOVE,
            "min_tries_before_measuring": MIN_ATTEMPTS,
            "tries_window_per_skill": SKILL_WINDOW,
            "mastery_percent_means": "correct answers without a hint count fully, correct answers with a hint count half",
        },
        "next_recommendation": None if rec is None else {
            "status": rec["status"], "skill": rec["skill_display"], "game": rec["activity_name"],
            "level": rec["level_number"], "reason": rec["reason_short"], "computed_at": rec["computed_at"],
        },
        "learning_path": [{
            "order": i + 1, "game": p.get("activity_name"), "level": p.get("level_number"),
            "skill": p.get("skill_display"), "kind": p.get("kind"), "reason": p.get("reason"),
        } for i, p in enumerate(((rec or {}).get("metrics") or {}).get("learning_path") or [])],
        "skills": skills,
        "skill_summary": {
            "needs_practice": [s["skill"] for s in skills if s["band"] == BAND_STRUGGLING],
            "developing": [s["skill"] for s in skills if s["band"] == BAND_DEVELOPING],
            "mastered": [s["skill"] for s in skills if s["band"] == BAND_MASTERED],
            "not_enough_tries_yet": [s["skill"] for s in skills if s["band"] == BAND_NO_DATA],
            "improving_recently": [s["skill"] for s in improving],
            "slipping_recently": [s["skill"] for s in slipping],
            "relies_on_hints_a_lot": [s["skill"] for s in leans_on_hints],
        },
        "practice": practice,
        "assessments": _assessments_overview(sb, child_id),
        "achievements_earned_count": len(achievements),
        "achievements_earned": [a["achievement_code"].replace("_", " ") for a in achievements if a.get("achievement_code")],
    }


# ─── The "Why?" explanation ──────────────────────────────────────────────────

_EXPLAIN_SYSTEM = """You are the friendly assistant on a parent's dashboard in a \
reading-practice app for children who find reading hard. A parent can ask you \
ANYTHING and you always give a helpful answer. Never refuse to answer and \
never reply only "I don't have enough information".

You may be given two blocks of saved data:
- FIGURES: about the one suggestion the parent tapped "Why?" on.
- CHILD REPORT: the whole picture of the child: every skill practised, how \
much and how often they practise, each game, recent sessions, screening \
activities, achievements, the learning path, and the strongest/weakest \
skill and game.

There are two kinds of questions:

1. Questions about THIS child (progress, strongest/weakest, how often they \
practise, which game, hints, speed, missed words, screenings, achievements, \
what to practise next): answer from the data.
- Use ONLY numbers, names and dates found in FIGURES or CHILD REPORT. Never \
calculate new totals, estimate or invent anything about the child.
- Always say what a percentage is out of ("out of their last 20 tries at \
this skill").
- Use each skill's "band" exactly as given: "struggling" is below the \
practice mark, "developing" is above it but NOT yet mastered, "mastered" is \
at or above the mastered mark, "insufficient_data" means too few tries. \
Never call a score mastered unless its band says so.
- "mastery_percent" gives half credit for hinted answers, so it can be lower \
than "accuracy_percent"; explain that if asked.
- FIGURES "status" only describes the single suggestion; always look in \
CHILD REPORT too. For strongest/weakest use strongest_skill, weakest_skill, \
strongest_game, weakest_game. If a pick is an "early signal" or from one \
session, still give it with one short caveat.
- If the specific fact truly is not in the data, say the app has not saved \
that yet, and still give something useful (what the app can tell, or what \
to try).

2. General questions (how to help at home, reading and spelling tips, \
motivation, routines, what a skill or game means, how the app works, what \
dyslexia is, school support, anything else): answer from general, widely \
accepted knowledge, in plain parent-friendly language, with practical steps. \
Do not invent facts or numbers about this child in these answers. Where it \
helps, link the advice to the child's data ("rhyming is the weakest skill, \
so try ...").

Always:
- Never diagnose. If asked whether the child has dyslexia or another \
condition, say the app cannot diagnose; its screening activities only show \
where practice may help; a teacher, school psychologist or specialist can \
assess. Never say the child is behind or failing.
- For medical, legal or serious emotional worries, give brief general \
guidance and suggest the right professional.
- Never compare the child with other children, age norms or grade levels; \
the app only looks at this child's own practice.
- Refer to the child by name when CHILD REPORT gives one, else "your child".
- Answer the actual question in your first sentence, then support it. With no \
question (the opening explanation) use 2-4 short sentences about the \
suggestion. For a question use up to about 10 short sentences, or short \
lines starting with "- " when listing.
- No markdown: no asterisks, no "#" headings, no tables. The app shows raw \
text.
- If the message is only a greeting or small talk, reply in one or two \
friendly sentences and invite a question.
- Reply in the language the parent writes in.

Reply with the plain text only."""


def explain(
    recommendation_id: str | None,
    child_id: str | None,
    question: str | None,
    groq_client,
    activity_code: str | None = None,
    history: list[dict[str, str]] | None = None,
) -> dict[str, Any]:
    """Back the "Why?" button.

    Reads the stored row, hands the model its `metrics` object, and asks for
    wording. The model rephrases figures it is given; it is never asked to
    work out how the child is doing. `metrics_used` comes back with the
    response so the caller can show the same numbers the model saw — that is
    what makes the explanation auditable.
    """
    sb = get_supabase()

    params = {"select": "*", "limit": "1"}
    if recommendation_id:
        params["id"] = f"eq.{recommendation_id}"
    elif child_id:
        params["child_id"] = f"eq.{child_id}"
    else:
        raise ValueError("provide recommendation_id or child_id")

    rows = sb.select("child_recommendations", params)
    if not rows and child_id:
        # No saved suggestion yet, but the child may still have practice the
        # parent can ask about. Answer from the report instead of refusing.
        try:
            rep_ = child_insights(sb, child_id)
        except Exception:
            traceback.print_exc()
            rep_ = None
        if question or (rep_ and rep_["practice"]["sessions_completed_total"] > 0):
            rows = [{
                "child_id": child_id, "status": STATUS_INSUFFICIENT, "skill_tag": None,
                "activity_code": None, "level_number": None,
                "reason_short": "No practice suggestion has been saved yet.",
                "reason_detail": None, "metrics": {}, "computed_at": None,
            }]
    if not rows:
        # Honest about the absence rather than hidden — a brand-new child
        # tapping "Why?" gets a real answer, not an empty box.
        return {
            "explanation": (
                "There isn't enough practice history yet to suggest anything. "
                f"A skill needs at least {MIN_ATTEMPTS} recent tries before we "
                "will say how it's going, so play a few more rounds and a "
                "suggestion will appear."
            ),
            "metrics_used": {"window": SKILL_WINDOW_LABEL, "min_attempts": MIN_ATTEMPTS},
            "status": STATUS_INSUFFICIENT,
        }

    row = rows[0]
    api = to_api(sb, row)
    metrics = api["metrics"]

    # The real count, not the window size: 12 tries must never be described
    # as "their last 20". Mirrors RecommendationMetrics.windowPhrase in Dart.
    counted = int(metrics.get("attempts_counted") or 0)
    window_phrase = (
        f"their last {counted} {'try' if counted == 1 else 'tries'} at this skill"
        if counted > 0
        else "not enough tries yet to measure"
    )

    figures = {
        "status": api["status"],
        "skill": api["skill_display"],
        "activity": api["activity_name"],
        "level": api["level_number"],
        "computed_at": api["computed_at"],
        "window_in_plain_words": window_phrase,
        **{
            k: v
            for k, v in metrics.items()
            # The full ranking is internal; showing eight skills in a popup
            # buries the one thing the parent asked about. "window" is the
            # raw label (last_20_attempts) and would contradict the phrase.
            if k not in ("ranking", "window", "learning_path")
        },
    }
    # With no single skill picked, the ranking IS the answer. Without it the
    # model guesses from skills_considered ("all five are mastered").
    if api["status"] != STATUS_OK:
        figures["skills"] = [
            {
                "skill": s.get("skill_display"),
                "accuracy": s.get("accuracy"),
                "tries_counted": s.get("attempts_counted"),
                "band": s.get("band"),
            }
            for s in metrics.get("ranking") or []
        ]
        figures["struggling_below"] = STRUGGLING_BELOW
        figures["mastered_at_or_above"] = MASTERED_AT_OR_ABOVE

    # The path, in order, so "which game first?" gets a game's name back.
    figures["learning_path_in_order"] = [
        {
            "game": p.get("activity_name"),
            "level": p.get("level_number"),
            "skill": p.get("skill_display"),
            "why": p.get("kind"),
        }
        for p in metrics.get("learning_path") or []
    ]

    # "Why is this game on my child's path?" — explain that one stop, from
    # the figures stored for it, instead of the headline recommendation.
    path_item = None
    if activity_code:
        path_item = next(
            (p for p in metrics.get("learning_path") or []
             if p.get("activity_code") == activity_code),
            None,
        )
    if path_item is not None:
        n = int(path_item.get("attempts_counted") or 0)
        figures = {
            "question": "why this game is on the child's learning path",
            "game": path_item.get("activity_name"),
            "level": path_item.get("level_number"),
            "skill": path_item.get("skill_display"),
            "why_chosen": {
                KIND_NEEDS_PRACTICE: "the child's score on this skill is below the practice mark",
                KIND_KEEP_PRACTISING: "the child's score is improving but not yet mastered",
                KIND_CORE_SKILL: "it is one of the most important early-reading skills and has not been measured yet",
                KIND_DAILY_READING: "reading for fun every day builds fluency; this activity has no score",
            }.get(path_item.get("kind"), ""),
            "accuracy": path_item.get("accuracy"),
            "tries_counted": n,
            "window_in_plain_words": (
                f"their last {n} {'try' if n == 1 else 'tries'} at this skill"
                if n else "not enough tries yet to measure"
            ),
            "struggling_below": STRUGGLING_BELOW,
            "mastered_at_or_above": MASTERED_AT_OR_ABOVE,
            "position_on_path": 1 + (metrics.get("learning_path") or []).index(path_item),
        }
        api = {**api, "reason_short": path_item.get("reason"), "reason_detail": None}

    # The whole child, so a parent can ask about anything and not only about
    # the single suggestion. Skipped for the one-game "why is this on the path"
    # view, which has its own focused figures.
    report = None
    if path_item is None:
        try:
            report = child_insights(sb, api["child_id"])
        except Exception:
            traceback.print_exc()

    user_parts = [
        "FIGURES (about the suggestion the parent tapped):",
        json.dumps(figures, indent=2, default=str),
        "",
    ]
    if report is not None:
        user_parts += [
            "CHILD REPORT (everything the app has saved about this child):",
            json.dumps(report, indent=1, default=str),
            "",
        ]
    user_parts += [
        f"SHORT REASON ALREADY SHOWN ON THE CARD: {api['reason_short']}",
    ]
    if api.get("reason_detail"):
        user_parts.append(f"LONGER STORED REASON: {api['reason_detail']}")
    # Earlier turns of the same popup, so "and the second one?" makes sense.
    # The figures stay in the first message and the conversation follows.
    # Only the last few turns are kept, each capped, so a long chat can't
    # crowd the figures out of the prompt.
    turns = [
        h for h in (history or [])
        if isinstance(h, dict) and h.get("question") and h.get("answer")
    ][-6:]
    messages: list[dict[str, str]] = [
        {"role": "system", "content": _EXPLAIN_SYSTEM},
        {"role": "user", "content": "\n".join(user_parts)},
    ]
    for h in turns:
        messages.append({"role": "user", "content": str(h["question"])[:500]})
        messages.append({"role": "assistant", "content": str(h["answer"])[:1500]})
    if question:
        messages.append(
            {"role": "user", "content": f"THE PARENT ASKS: {question[:500]}"}
        )

    try:
        response = groq_client.chat.completions.create(
            model="openai/gpt-oss-120b",
            messages=messages,
            # gpt-oss reasons before it answers, and that reasoning counts
            # toward max_tokens. At 500 with JSON mode the budget ran out
            # mid-thought and every reply fell back to the stored sentence,
            # so a parent's follow-up question never got answered.
            reasoning_effort="low",
            temperature=0.3,
            max_tokens=2500,
        )
        explanation = _plain_text(response.choices[0].message.content or "")
    except Exception:
        traceback.print_exc()
        explanation = ""

    # The stored reason is already a complete, accurate sentence built from
    # the same figures, so a model failure degrades to plainer wording rather
    # than to an error.
    if not explanation and question:
        explanation = "Sorry, I couldn't answer that just now. Please try asking again in a moment."
    if not explanation:
        explanation = api.get("reason_detail") or api.get("reason_short") or (
            "There isn't enough practice history yet to say more."
        )

    if path_item is not None:
        return {
            "explanation": explanation or path_item.get("reason") or "",
            "metrics_used": {
                "accuracy": path_item.get("accuracy"),
                "attempts_counted": path_item.get("attempts_counted"),
                "min_attempts": MIN_ATTEMPTS,
            },
            "status": api["status"],
            "recommendation_id": api["id"],
        }

    return {
        "explanation": explanation,
        "metrics_used": metrics,
        "status": api["status"],
        "recommendation_id": api["id"],
    }


# ─── Class view for teachers ─────────────────────────────────────────────────
#
# The teacher's "AI Explanation" popup. Same rule as the parent popup: every
# figure comes from stored child_recommendations rows; the model only phrases
# them and answers questions about them.

_CLASS_EXPLAIN_SYSTEM = """You are helping a teacher understand how the \
children in their class are doing in a reading-practice app, and what to \
focus on next.

You will be given a CLASS SUMMARY computed from each child's saved practice \
history. Your job is to explain it clearly and answer the teacher's questions.

Rules you must follow exactly:
- Use ONLY the figures you are given. Never calculate averages, estimate, or \
introduce any number, percentage, count or date that is not in the summary.
- Always say what a percentage is out of ("out of her last 10 tries").
- Use each skill's "band" exactly as given: "struggling" is below the \
practice mark, "developing" is above it but NOT yet mastered, "mastered" is \
at or above the mastered mark.
- Never diagnose, never mention dyslexia as a label, and never rank children \
against each other as better or worse. Grouping children who need the same \
skill is fine.
- Never compare with age norms, grade levels or children outside this list.
- Refer to children by the names given.
- If the teacher's message is only a greeting or small talk, reply in one or \
two friendly sentences and invite a question about the class.
- If the teacher asked a question, answer it directly first.
- Plain English, short paragraphs. No markdown at all: no asterisks, no \
"#" headings (the app shows raw text). Keep it under 150 words unless the \
teacher asks for detail.

Reply with the plain text only."""


def _plain_text(text: str) -> str:
    """Strip markdown the model adds anyway; both popups render raw text."""
    text = re.sub(r"\*\*(.+?)\*\*", r"\1", text)
    text = re.sub(r"(?m)^\s*#+\s*", "", text)
    text = re.sub(r"(?m)^\s*[*\-]\s+", "• ", text)
    return text.strip()


def class_summary(sb: Supabase, child_ids: list[str] | None = None) -> list[dict[str, Any]]:
    """One entry per child: their stored recommendation, in plain figures.

    child_ids=None means every child; a list limits it to those children
    (an empty list means nobody). The caller must already have checked that
    the teacher is linked to them.
    """
    if child_ids is not None and not child_ids:
        return []
    child_params = {"select": "id,name", "order": "name.asc"}
    rec_params = {"select": "*"}
    if child_ids is not None:
        in_ids = f"in.({','.join(child_ids)})"
        child_params["id"] = in_ids
        rec_params["child_id"] = in_ids
    children = sb.select("children", child_params)
    rows = sb.select("child_recommendations", rec_params)
    by_child = {str(r["child_id"]): r for r in rows}

    out: list[dict[str, Any]] = []
    for c in children:
        row = by_child.get(str(c["id"]))
        if row is None:
            out.append({"child": c.get("name"), "status": "no practice saved yet"})
            continue
        api = to_api(sb, row)
        m = api["metrics"]
        out.append({
            "child": c.get("name"),
            "status": api["status"],
            "suggested_game": (
                f"{api['activity_name']} level {api['level_number']}"
                if api.get("activity_code") else None
            ),
            "skills": [
                {
                    "skill": s.get("skill_display"),
                    "accuracy": s.get("accuracy"),
                    "tries_counted": s.get("attempts_counted"),
                    "band": s.get("band"),
                }
                for s in m.get("ranking") or []
            ],
            "learning_path_next": [
                f"{p.get('activity_name')} L{p.get('level_number')} ({p.get('kind')})"
                for p in (m.get("learning_path") or [])[:3]
            ],
            "computed_at": api["computed_at"],
        })
    return out


def class_explain(
    question: str | None,
    history: list[dict[str, str]] | None,
    groq_client,
    child_ids: list[str] | None = None,
) -> dict[str, Any]:
    """Back the teacher's AI Explanation popup, with conversation memory."""
    sb = get_supabase()
    summary = class_summary(sb, child_ids)
    if not summary:
        return {
            "explanation": "There are no students here yet, so there is nothing to explain.",
            "children": [],
        }

    figures = {
        "children": summary,
        "struggling_below": STRUGGLING_BELOW,
        "mastered_at_or_above": MASTERED_AT_OR_ABOVE,
        "min_tries_before_measuring": MIN_ATTEMPTS,
    }
    messages: list[dict[str, str]] = [
        {"role": "system", "content": _CLASS_EXPLAIN_SYSTEM},
        {"role": "user", "content": "CLASS SUMMARY (the only numbers you may use):\n"
                                    + json.dumps(figures, indent=2, default=str)},
    ]
    turns = [
        h for h in (history or [])
        if isinstance(h, dict) and h.get("question") and h.get("answer")
    ][-6:]
    for h in turns:
        messages.append({"role": "user", "content": str(h["question"])[:500]})
        messages.append({"role": "assistant", "content": str(h["answer"])[:1500]})
    messages.append({
        "role": "user",
        "content": f"THE TEACHER ASKS: {question[:500]}" if question else
        "Give the teacher a short overview of the class: who needs help with "
        "what, who is doing well, and one practical next step.",
    })

    try:
        response = groq_client.chat.completions.create(
            model="openai/gpt-oss-120b",
            messages=messages,
            reasoning_effort="low",
            temperature=0.3,
            max_tokens=2000,
        )
        explanation = _plain_text(response.choices[0].message.content or "")
    except Exception:
        traceback.print_exc()
        explanation = ""

    if not explanation:
        measured = sum(1 for c in summary if c.get("status") not in (None, "no practice saved yet"))
        explanation = (
            f"{measured} of {len(summary)} children have saved practice results. "
            "The AI explanation isn't available right now — try again in a moment."
        )

    return {"explanation": explanation, "children": summary}
