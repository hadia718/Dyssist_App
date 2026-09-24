"""
Recommendation Engine — the authoritative implementation.

Open decision #5 of the shared contract ("where the maths lives") is settled
here: Python is authoritative. The app reads the result; it does not
recompute it. ActivityService.skillAccuracy() in Dart mirrors this file
exactly and exists so the Adaptive Difficulty side can reason about a skill
client-side, but what gets stored and shown comes from here.

What this module owns
  * skill_accuracy()   — the one formula, mirroring lib/services/skill_tags.dart
                         and ActivityService.skillAccuracy()
  * rank_skills()      — which skill is weakest, among those eligible
  * recompute()        — picks the activity + level and upserts the cache
  * explain()          — the "Why?" text, generated ONLY from stored metrics

What this module must never do (Rule 3 of the contract)
  * write to activity_progress, or unlock/re-lock a level. Only Adaptive
    Difficulty owns unlocked_level. If a recommendation implies a child
    should drop back, it says so in its reason text and stops there.

Rule 5, the one that protects you: every percentage, count and date in a
parent-facing explanation is read out of child_recommendations.metrics. The
language model is handed those figures and asked to phrase them. It is never
asked to work out how the child is doing, and no statistic in the popup is
ever produced by the model itself.
"""

from __future__ import annotations

import json
import re
import os
import traceback
from datetime import datetime, timezone
from typing import Any

import httpx

# ─── Bands and windows — mirrors lib/services/skill_tags.dart ────────────────
#
# One set of constants, imported by both features and the backend. If these
# change they change in three places at once: here, skill_tags.dart, and the
# SQL registry. Otherwise the same 78% reads as a fail on the child's map and
# as "doing fine" on the parent's dashboard.

STRUGGLING_BELOW = 60      # < 60%  → eligible to be recommended
MASTERED_AT_OR_ABOVE = 85  # ≥ 85%  → drops out of the pool entirely
MIN_ATTEMPTS = 8           # below this we say nothing at all
SKILL_WINDOW = 20          # last 20 attempts
SKILL_WINDOW_LABEL = "last_20_attempts"
SKILL_WINDOW_PHRASE = "their last 20 tries at this skill"

MAX_LEVEL = 3              # mirrors ActivityService.maxLevel

STATUS_OK = "ok"
STATUS_INSUFFICIENT = "insufficient_data"
STATUS_ALL_MASTERED = "all_mastered"

BAND_STRUGGLING = "struggling"
BAND_DEVELOPING = "developing"
BAND_MASTERED = "mastered"
BAND_NO_DATA = "insufficient_data"


def band_for(accuracy: int | None, attempts_counted: int) -> str:
    """Which band an accuracy falls in. Too little evidence is its own
    answer, not a low score."""
    if attempts_counted < MIN_ATTEMPTS or accuracy is None:
        return BAND_NO_DATA
    if accuracy < STRUGGLING_BELOW:
        return BAND_STRUGGLING
    if accuracy >= MASTERED_AT_OR_ABOVE:
        return BAND_MASTERED
    return BAND_DEVELOPING


# ─── Supabase access ─────────────────────────────────────────────────────────
#
# PostgREST over httpx rather than the supabase-py client: httpx is already a
# dependency, the queries here are a handful of selects and one upsert, and it
# keeps the Render image small.
#
# The service role key is used because this process is the sole writer of
# child_recommendations, which RLS makes read-only to everyone else.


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
        r = httpx.get(
            f"{self.rest}/{table}",
            params=params,
            headers=self.headers,
            timeout=self.timeout,
        )
        if r.status_code >= 400:
            raise SupabaseError(f"{table} select failed ({r.status_code}): {r.text}")
        return r.json()

    def upsert(self, table: str, row: dict[str, Any], on_conflict: str) -> dict[str, Any]:
        r = httpx.post(
            f"{self.rest}/{table}",
            params={"on_conflict": on_conflict},
            headers={
                **self.headers,
                "Prefer": "resolution=merge-duplicates,return=representation",
            },
            json=[row],
            timeout=self.timeout,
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
        key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY")
        if not url or not key:
            raise RuntimeError(
                "SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be set for the "
                "recommendation endpoints"
            )
        _client = Supabase(url, key)
    return _client


# ─── Registry lookups (cached — reference data, changes with a migration) ────

_registry_cache: dict[str, dict[str, Any]] | None = None
_activity_map_cache: dict[str, list[dict[str, Any]]] | None = None


def skill_registry(sb: Supabase) -> dict[str, dict[str, Any]]:
    """tag -> {display_name, domain}. Only active skills."""
    global _registry_cache
    if _registry_cache is None:
        rows = sb.select(
            "skill_tags",
            {"select": "tag,display_name,domain", "is_active": "eq.true"},
        )
        _registry_cache = {r["tag"]: r for r in rows}
    return _registry_cache


def activity_map(sb: Supabase) -> dict[str, list[dict[str, Any]]]:
    """tag -> [{activity_code, min_level, priority}, …], best first."""
    global _activity_map_cache
    if _activity_map_cache is None:
        rows = sb.select(
            "skill_activity_map_canonical",
            {"select": "tag,activity_code,min_level,priority", "order": "priority.asc"},
        )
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


# ─── The one formula ─────────────────────────────────────────────────────────


def skill_accuracy(sb: Supabase, child_id: str, skill_tag: str) -> dict[str, Any]:
    """
    skillAccuracy(child_id, skill_tag):
        attempts = activity_attempts
                     JOIN activity_sessions ON session_id
                    WHERE child_id = :child_id
                      AND skill_tag = :skill_tag
                      AND completed_at IS NOT NULL   -- finished sessions only
                    ORDER BY attempted_at DESC
                    LIMIT 20

        IF count(attempts) < 8: RETURN insufficient_data
        RETURN round(100 * count(was_correct) / count(attempts))

    Returns the metrics shape that gets stored verbatim, because the card and
    its own "Why?" popup must be fed by the same row or they can disagree.
    """
    rows = sb.select(
        "activity_attempts",
        {
            "select": "was_correct,attempted_at,activity_sessions!inner(child_id,completed_at)",
            "skill_tag": f"eq.{skill_tag}",
            "activity_sessions.child_id": f"eq.{child_id}",
            "activity_sessions.completed_at": "not.is.null",
            "order": "attempted_at.desc",
            "limit": str(SKILL_WINDOW),
        },
    )

    counted = len(rows)
    if counted < MIN_ATTEMPTS:
        return {
            "skill_tag": skill_tag,
            "accuracy": None,
            "attempts_counted": counted,
            "window": SKILL_WINDOW_LABEL,
            "last_attempt_at": None,
            "band": BAND_NO_DATA,
        }

    correct = sum(1 for r in rows if r.get("was_correct"))
    accuracy = round(100 * correct / counted)

    return {
        "skill_tag": skill_tag,
        "accuracy": accuracy,
        "attempts_counted": counted,
        "window": SKILL_WINDOW_LABEL,
        "last_attempt_at": rows[0].get("attempted_at"),
        "band": band_for(accuracy, counted),
    }


def practised_skills(sb: Supabase, child_id: str) -> list[str]:
    """Registry tags this child has actually met, in a completed session.

    Only tags present in the registry come back — an unrecognised value in
    the column is invisible here by construction, which is what stops a
    parent ever being told their child is weak at a passage id.
    """
    rows = sb.select(
        "activity_attempts",
        {
            "select": "skill_tag,activity_sessions!inner(child_id,completed_at)",
            "skill_tag": "not.is.null",
            "activity_sessions.child_id": f"eq.{child_id}",
            "activity_sessions.completed_at": "not.is.null",
            "limit": "2000",
        },
    )
    registry = skill_registry(sb)
    seen: list[str] = []
    for r in rows:
        tag = r.get("skill_tag")
        if tag in registry and tag not in seen:
            seen.append(tag)
    return seen


def rank_skills(sb: Supabase, child_id: str) -> list[dict[str, Any]]:
    """Every skill this child has met, with its metrics, weakest first.

    Skills below MIN_ATTEMPTS are kept in the list (the dashboard is allowed
    to say "not enough practice yet") but sort last and are never picked.
    """
    scored = [skill_accuracy(sb, child_id, tag) for tag in practised_skills(sb, child_id)]
    scored.sort(
        key=lambda m: (m["accuracy"] is None, m["accuracy"] if m["accuracy"] is not None else 0)
    )
    return scored


# ─── Picking the thing to actually do ────────────────────────────────────────


def unlocked_levels(sb: Supabase, child_id: str) -> dict[str, int]:
    """activity_code -> unlocked_level, read-only.

    Adaptive Difficulty is the sole writer of this column; the engine only
    reads it, so it never recommends content the child hasn't reached.
    Missing row means level 1, which is always available.
    """
    rows = sb.select(
        "activity_progress",
        {
            "select": "unlocked_level,activities!inner(code)",
            "child_id": f"eq.{child_id}",
        },
    )
    out: dict[str, int] = {}
    for r in rows:
        code = (r.get("activities") or {}).get("code")
        if code:
            out[code] = int(r.get("unlocked_level") or 1)
    return out


def pick_activity(
    sb: Supabase, skill_tag: str, unlocked: dict[str, int]
) -> tuple[str, int] | None:
    """The concrete thing to do next for [skill_tag], or None if the skill is
    only taught at a level this child hasn't unlocked.

    Open decision #2 of the contract, settled as the contract recommends:
    stay within unlocked content. A child is never pointed at a locked level,
    and a skill that only lives behind one is skipped in favour of the next
    weakest.
    """
    for entry in activity_map(sb).get(skill_tag, []):
        code = entry["activity_code"]
        min_level = int(entry.get("min_level") or 1)

        # unlocked_level is the highest *playable* level, except that
        # clearing the last level stores MAX_LEVEL + 1 as an "all cleared"
        # signal — there is no level 4 to send anyone to.
        highest_playable = min(int(unlocked.get(code, 1)), MAX_LEVEL)
        if min_level <= highest_playable:
            return code, min_level
    return None


# ─── Recompute + cache ───────────────────────────────────────────────────────

ACTIVITY_NAMES = {
    "sound_smash": "Sound Smash",
    "sound_detective": "Sound Detective",
    "letter_trace": "Letter Trace",
    "pattern_detective": "Pattern Detective",
    "monster_names": "Monster Names",
    "beat_your_score": "Beat Your Score",
    "word_machine": "Word Machine",
    "word_vines": "Word Vines",
    "sound_to_spell": "Sound to Spell",
    "sight_word_flash": "Sight Word Flash",
    "rhyme_match": "Rhyme Match",
    "odd_one_out": "Odd One Out",
    "fill_the_blank": "Fill the Blank",
    "reading_time": "Reading Time",
}


def activity_name(code: str | None) -> str:
    if not code:
        return "practice"
    return ACTIVITY_NAMES.get(code, code.replace("_", " ").title())


# ─── The child's learning path ───────────────────────────────────────────────
#
# Foundational early-reading skills, most important first: sound awareness,
# then decoding and spelling simple words, then sight words, then the skills
# built on top. Used to fill the path when nothing is weak, so a child who is
# doing well is still pointed at what matters most rather than at a random game.

CORE_SKILL_ORDER = [
    "pa_rhyme",
    "pa_blending",
    "pa_sound_isolation",
    "pa_sound_counting",
    "decoding_cvc",
    "spelling_sound_to_letter",
    "sight_word_recall",
    "decoding_digraph_sh",
    "decoding_chunk",
    "comprehension_cloze",
    "morphology_compound",
    "morphology_prefix",
    "comprehension_odd_one_out",
    "decoding_passage_fluency",
    "handwriting_word_writing",
]

PATH_LENGTH = 6

KIND_NEEDS_PRACTICE = "needs_practice"
KIND_KEEP_PRACTISING = "keep_practising"
KIND_CORE_SKILL = "core_skill"


def build_learning_path(
    sb: Supabase, ranked: list[dict[str, Any]], unlocked: dict[str, int]
) -> list[dict[str, Any]]:
    """The ordered list of games for the child's learning path.

      1. Weak skills (< 60%), weakest first — the reason is the child's score.
      2. Skills still developing (60-84%) — close, not there yet.
      3. The most important core skills not yet measured, in CORE_SKILL_ORDER.

    Mastered skills (>= 85%) are left out. Each game appears once, under the
    first reason that put it there, and only at a level already unlocked.
    Every reason is built from stored figures so a parent can be shown it
    verbatim, and the "Why?" popup can explain it without inventing numbers.
    """
    path: list[dict[str, Any]] = []
    seen_codes: set[str] = set()

    def add(tag: str, kind: str, metrics: dict[str, Any] | None) -> None:
        if len(path) >= PATH_LENGTH:
            return
        target = pick_activity(sb, tag, unlocked)
        if target is None:
            return
        code, level = target
        if code in seen_codes:
            return
        seen_codes.add(code)
        skill = display_name(sb, tag)
        game = activity_name(code)
        acc = (metrics or {}).get("accuracy")
        n = int((metrics or {}).get("attempts_counted") or 0)
        if kind == KIND_NEEDS_PRACTICE:
            reason = (
                f"{acc}% right on {skill} over the last {n} tries, below the "
                f"{STRUGGLING_BELOW}% mark where we suggest extra practice. "
                f"{game} works on this skill."
            )
        elif kind == KIND_KEEP_PRACTISING:
            reason = (
                f"{acc}% right on {skill} over the last {n} tries: getting "
                f"there, but not yet at {MASTERED_AT_OR_ABOVE}%. {game} keeps "
                f"it moving."
            )
        else:
            so_far = (
                f"only {n} {'try' if n == 1 else 'tries'} so far"
                if n
                else "not practised yet"
            )
            reason = (
                f"{skill[:1].upper() + skill[1:]} is a core early-reading skill "
                f"({so_far}). {game} practises it."
            )
        path.append(
            {
                "activity_code": code,
                "activity_name": game,
                "level_number": level,
                "skill_tag": tag,
                "skill_display": skill,
                "kind": kind,
                "accuracy": acc,
                "attempts_counted": n,
                "reason": reason,
            }
        )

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
            continue  # measured skills were placed above, or are mastered
        add(tag, KIND_CORE_SKILL, m)

    return path


def recompute(child_id: str) -> dict[str, Any]:
    """Recompute this child's recommendation and upsert the cache row.

    Called on session completion and nowhere else — never when a dashboard
    opens. The three statuses are all normal outcomes with their own card:

      ok                 a skill is below 60% with enough evidence behind it
      all_mastered       nothing is below 85%; there is genuinely nothing to fix
      insufficient_data  a new child, or not enough attempts on any one skill
    """
    sb = get_supabase()
    ranked = rank_skills(sb, child_id)
    unlocked = unlocked_levels(sb, child_id)
    now = datetime.now(timezone.utc).isoformat()

    eligible = [m for m in ranked if m["band"] == BAND_STRUGGLING]
    have_any_evidence = any(m["accuracy"] is not None for m in ranked)

    chosen: dict[str, Any] | None = None
    target: tuple[str, int] | None = None
    for metrics in eligible:
        target = pick_activity(sb, metrics["skill_tag"], unlocked)
        if target is not None:
            chosen = metrics
            break

    # The full ranking travels with the row so the "Why?" popup can say what
    # else was considered without a second query — and so any figure it shows
    # is traceable to a stored number.
    ranking_summary = [
        {
            "skill_tag": m["skill_tag"],
            "skill_display": display_name(sb, m["skill_tag"]),
            "accuracy": m["accuracy"],
            "attempts_counted": m["attempts_counted"],
            "band": m["band"],
        }
        for m in ranked[:8]
    ]

    # Stored with the row so the child's path and the parent's reasons are
    # read from the same place, and never recomputed when a screen opens.
    learning_path = build_learning_path(sb, ranked, unlocked)

    if chosen is None:
        if have_any_evidence:
            status = STATUS_ALL_MASTERED
            reason_short = "Nothing needs extra practice right now — keep going."
            reason_detail = (
                "No skill is below the practice threshold at the moment. Every "
                "skill with enough recent attempts behind it is at or above "
                f"{STRUGGLING_BELOW}%, so there is nothing specific to work on."
            )
        else:
            status = STATUS_INSUFFICIENT
            reason_short = "Not enough practice yet to suggest anything."
            reason_detail = (
                f"A skill needs at least {MIN_ATTEMPTS} recent attempts before "
                "we will say anything about it. Play a few more rounds and a "
                "suggestion will appear here."
            )
        row = {
            "child_id": child_id,
            "status": status,
            "skill_tag": None,
            "activity_code": None,
            "level_number": None,
            "reason_short": reason_short,
            "reason_detail": reason_detail,
            "metrics": {
                "window": SKILL_WINDOW_LABEL,
                "min_attempts": MIN_ATTEMPTS,
                "skills_considered": len(ranked),
                "ranking": ranking_summary,
                "learning_path": learning_path,
            },
            "computed_at": now,
        }
    else:
        code, level = target  # type: ignore[misc]
        skill = display_name(sb, chosen["skill_tag"])
        game = activity_name(code)
        row = {
            "child_id": child_id,
            "status": STATUS_OK,
            "skill_tag": chosen["skill_tag"],
            "activity_code": code,
            "level_number": level,
            "reason_short": (
                f"Recent {game} rounds show trouble with {skill}."
            ),
            "reason_detail": (
                f"Out of {chosen['attempts_counted']} recent tries at {skill}, "
                f"{chosen['accuracy']}% were right — below the "
                f"{STRUGGLING_BELOW}% mark where we suggest extra practice. "
                f"{game} level {level} is the activity that works on it, and "
                f"it is already unlocked."
            ),
            "metrics": {
                "accuracy": chosen["accuracy"],
                "attempts_counted": chosen["attempts_counted"],
                "window": SKILL_WINDOW_LABEL,
                "last_attempt_at": chosen["last_attempt_at"],
                "min_attempts": MIN_ATTEMPTS,
                "struggling_below": STRUGGLING_BELOW,
                "mastered_at_or_above": MASTERED_AT_OR_ABOVE,
                "activity_name": game,
                "skills_considered": len(ranked),
                "ranking": ranking_summary,
                "learning_path": learning_path,
            },
            "computed_at": now,
        }

    # Return what the table actually holds, not the local dict — the row id
    # only exists after the upsert, and the "Why?" button needs it to pin an
    # explanation to the exact row the card was drawn from.
    stored = sb.upsert("child_recommendations", row, on_conflict="child_id")
    return to_api(sb, stored or row)


def fetch(child_id: str) -> dict[str, Any]:
    """The cached row for a child, as the API returns it.

    Never recomputes — a dashboard opening is not a trigger. With no row at
    all the child gets the insufficient_data card, which is a real, friendly
    state rather than a spinner or an error.
    """
    sb = get_supabase()
    rows = sb.select(
        "child_recommendations",
        {"select": "*", "child_id": f"eq.{child_id}", "limit": "1"},
    )
    if not rows:
        return {
            "child_id": child_id,
            "status": STATUS_INSUFFICIENT,
            "skill_tag": None,
            "skill_display": None,
            "activity_code": None,
            "level_number": None,
            "reason_short": "Not enough practice yet to suggest anything.",
            "metrics": {"window": SKILL_WINDOW_LABEL, "min_attempts": MIN_ATTEMPTS},
            "computed_at": None,
        }
    return to_api(sb, rows[0])


def to_api(sb: Supabase, row: dict[str, Any]) -> dict[str, Any]:
    """The wire shape. `skill_display` is resolved here so no client ever has
    to render a raw tag."""
    metrics = row.get("metrics") or {}
    if isinstance(metrics, str):
        metrics = json.loads(metrics)
    return {
        "id": row.get("id"),
        "child_id": row["child_id"],
        "status": row.get("status", STATUS_OK),
        "skill_tag": row.get("skill_tag"),
        "skill_display": display_name(sb, row.get("skill_tag"))
        if row.get("skill_tag")
        else None,
        "activity_code": row.get("activity_code"),
        "activity_name": activity_name(row.get("activity_code"))
        if row.get("activity_code")
        else None,
        "level_number": row.get("level_number"),
        "reason_short": row.get("reason_short"),
        "reason_detail": row.get("reason_detail"),
        "metrics": metrics,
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


def class_summary(sb: Supabase) -> list[dict[str, Any]]:
    """One entry per child: their stored recommendation, in plain figures."""
    children = sb.select("children", {"select": "id,name", "order": "name.asc"})
    rows = sb.select("child_recommendations", {"select": "*"})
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
) -> dict[str, Any]:
    """Back the teacher's AI Explanation popup, with conversation memory."""
    sb = get_supabase()
    summary = class_summary(sb)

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
