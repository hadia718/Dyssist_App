"""Dyssist Recommendation Engine — deep learner-state implementation.

The engine chooses WHAT to practise. Adaptive Difficulty remains the authority
for HOW HARD the chosen activity should be. Recommendations are computed only
from saved child evidence and cached in child_recommendations.
"""
from __future__ import annotations

import json
import os
import re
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
_activity_map_cache: dict[str, list[dict[str, Any]]] | None = None


def skill_registry(sb: Supabase) -> dict[str, dict[str, Any]]:
    global _registry_cache
    if _registry_cache is None:
        rows = sb.select("skill_tags", {"select": "tag,display_name,domain", "is_active": "eq.true"})
        _registry_cache = {r["tag"]: r for r in rows}
    return _registry_cache


def activity_map(sb: Supabase) -> dict[str, list[dict[str, Any]]]:
    global _activity_map_cache
    if _activity_map_cache is None:
        rows = sb.select("skill_activity_map", {
            "select": "tag,activity_code,min_level,priority",
            "order": "priority.asc,min_level.asc,activity_code.asc",
        })
        out: dict[str, list[dict[str, Any]]] = {}
        for r in rows:
            out.setdefault(r["tag"], []).append(r)
        _activity_map_cache = out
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


def learner_state(sb: Supabase, child_id: str, skill_tag: str) -> dict[str, Any]:
    """Build a multi-signal state for one skill from the child's own evidence.

    Signals: raw correctness, independent correctness, hint use, response time,
    recent trend, confidence, and a compact error fingerprint. Correct-with-hint
    receives half credit in mastery_score, keeping support use visible without
    treating it the same as an independent success.
    """
    rows = sb.select("activity_attempts", {
        "select": (
            "was_correct,used_hint,response_time_ms,attempted_at,target_text,"
            "selected_answer,content_key,word_id,"
            "activity_sessions!inner(child_id,completed_at)"
        ),
        "skill_tag": f"eq.{skill_tag}",
        "activity_sessions.child_id": f"eq.{child_id}",
        "activity_sessions.completed_at": "not.is.null",
        "order": "attempted_at.desc",
        "limit": str(SKILL_WINDOW),
    })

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

    wrong = [r for r in rows if not r.get("was_correct")]
    signatures = []
    for r in wrong:
        key = (r.get("content_key") or r.get("target_text") or "").strip()
        if key:
            signatures.append(key)
    error_profile = [
        {"key": key, "count": count}
        for key, count in Counter(signatures).most_common(5)
    ]

    state = {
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

    # Persist the learner model so supervisor/debug screens can inspect exactly
    # what the recommender believed at the time it made its decision.
    try:
        sb.upsert("child_skill_state", {
            "child_id": child_id,
            "skill_tag": skill_tag,
            "attempts_counted": n,
            "raw_accuracy": raw_accuracy,
            "mastery_score": mastery,
            "independent_accuracy": independent_accuracy,
            "hint_rate": hint_rate,
            "median_response_time_ms": median_ms,
            "recent_accuracy": recent_accuracy,
            "previous_accuracy": previous_accuracy,
            "trend_delta": trend_delta,
            "confidence": confidence,
            "band": state["band"],
            "priority_score": priority_score,
            "last_attempt_at": state["last_attempt_at"],
            "error_profile": error_profile,
            "updated_at": datetime.now(timezone.utc).isoformat(),
        }, on_conflict="child_id,skill_tag")
    except Exception:
        # Recommendation must still work if a migration is temporarily behind.
        pass
    return state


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
    scored = [learner_state(sb, child_id, tag) for tag in practised_skills(sb, child_id)]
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
    rows = sb.select("activity_sessions", {
        "select": "accuracy_percent,completed_at,activities!inner(code)",
        "child_id": f"eq.{child_id}",
        "activities.code": f"eq.{code}",
        "completed_at": "not.is.null",
        "order": "completed_at.desc",
        "limit": "5",
    })
    vals = [int(round(float(r["accuracy_percent"]))) for r in rows if r.get("accuracy_percent") is not None]
    if not vals:
        return {"sessions": 0, "average_accuracy": None, "trend": None}
    avg = round(sum(vals) / len(vals))
    trend = vals[0] - vals[-1] if len(vals) >= 2 else None
    return {"sessions": len(vals), "average_accuracy": avg, "trend": trend}


def pick_activity(sb: Supabase, child_id: str, skill_tag: str, progress: dict[str, dict[str, int]]) -> tuple[str, int, dict[str, Any]] | None:
    """Choose an eligible mapped activity, while Adaptive Difficulty supplies level.

    Mapping priority remains authoritative. When several activities teach the
    same skill, recent repetition is penalised and positive child-specific
    activity trend is preferred. The returned visible level follows current_rung,
    not the mapping's min_level, while never going below min_level or above an
    unlocked visible level.
    """
    recent_counts = _recent_activity_counts(sb, child_id)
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
        eff = _activity_effectiveness(sb, child_id, code)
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


def build_learning_path(sb: Supabase, child_id: str, ranked: list[dict[str, Any]], progress: dict[str, dict[str, int]]) -> list[dict[str, Any]]:
    path: list[dict[str, Any]] = []
    seen_codes: set[str] = set()

    def add(tag: str, kind: str, metrics: dict[str, Any] | None) -> None:
        if len(path) >= PATH_LENGTH:
            return
        target = pick_activity(sb, child_id, tag, progress)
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
    return path


def recompute(child_id: str) -> dict[str, Any]:
    sb = get_supabase()
    ranked = rank_skills(sb, child_id)
    progress = progress_state(sb, child_id)
    now = datetime.now(timezone.utc).isoformat()

    measured = [m for m in ranked if m["band"] != BAND_NO_DATA]
    struggling = [m for m in ranked if m["band"] == BAND_STRUGGLING]
    developing = [m for m in ranked if m["band"] == BAND_DEVELOPING]

    # First priority: struggling. If none, keep developing skills moving.
    pool = struggling if struggling else developing
    chosen = None
    target = None
    for m in pool:
        t = pick_activity(sb, child_id, m["skill_tag"], progress)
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
    } for m in ranked[:12]]

    learning_path = build_learning_path(sb, child_id, ranked, progress)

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
                        "learning_path": learning_path, "engine_version": "deep_v1"},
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
                "learning_path": learning_path, "engine_version": "deep_v1",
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



# ─── The "Why?" explanation ──────────────────────────────────────────────────

_EXPLAIN_SYSTEM = """You are explaining to a parent why their child's learning \
app suggested a particular practice activity.

You will be given a set of FIGURES that were computed from the child's saved \
practice history, and a short reason. Your job is only to phrase them warmly \
and clearly.

Rules you must follow exactly:
- Use ONLY the figures you are given. Never calculate, estimate, round \
differently, or introduce any number, percentage, count or date that is not \
in the figures.
- Always say what the percentage is out of, in plain words (for example \
"out of her last 20 tries at this sound"). An unqualified percentage invites \
"out of what?".
- Never mention dyslexia, never diagnose, and never suggest the child is \
behind or failing. This is about what to practise next, nothing more.
- Refer to the child as "your child" unless you are given a name.
- Write 2-4 short sentences of plain English. No bullet points, no headings, \
no markdown.
- If the figures say there is not enough data, say that honestly and warmly \
instead of implying anything about the child's ability.
- Never compare the child with other children, age norms or grade levels. \
You have no such data. If asked, say plainly that the app only looks at \
this child's own practice, then describe that.
- Use each skill's "band" exactly as given: "struggling" is below the \
practice mark, "developing" is above it but NOT yet mastered, "mastered" is \
at or above the mastered mark. Never call a score mastered unless its band \
says so.
- If the parent's message is only a greeting or small talk (e.g. "hi", \
"thanks"), reply in one or two friendly sentences and invite them to ask \
about their child's practice. Do not repeat the figures.
- If the parent asked a question, answer THAT question directly in your \
first sentence, then tie it back to the figures. Simple, practical ideas for \
home (reading together, playing the suggested game) are fine; new numbers \
are not.

Reply with the plain explanation text only."""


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

    user_parts = [
        "FIGURES (the only numbers you may use):",
        json.dumps(figures, indent=2, default=str),
        "",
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
            max_tokens=2000,
        )
        explanation = _plain_text(response.choices[0].message.content or "")
    except Exception:
        traceback.print_exc()
        explanation = ""

    # The stored reason is already a complete, accurate sentence built from
    # the same figures, so a model failure degrades to plainer wording rather
    # than to an error.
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
