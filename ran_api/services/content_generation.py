"""Content generation for every activity except Sound Smash's own pipeline.

Sound Smash keeps its phonics pipeline in generation_pipeline.py. This module
adds the other word-based games, driven by one PROFILES table:

  phonics reuse   sound_to_spell, monster_names
                  Same shape as Sound Smash (word + audio + phoneme tiles),
                  so they reuse that pipeline with level -> rung mapping.
  plain words     sight_word_flash
  keyed words     rhyme_match (content_key = rhyme family 'rhyme_at'),
                  pattern_detective (content_key = 'chunk_th' on levels 2-3),
                  word_vines (content_key = category, image_url = emoji)
  cloze           fill_the_blank (sentence + blank word + wrong options)

Everything is staged as DRAFT and needs admin approval, exactly like Sound
Smash. Not automated (needs human content or paid image APIs): reading_time,
beat_your_score, letter_trace, word_machine, odd_one_out, sound_detective.
"""
from __future__ import annotations

import hashlib
import json
import re
from typing import Any

from services.generation_pipeline import (
    SUPABASE_STORAGE_BUCKET,
    LLM_MODEL,
    BLOCKED_CHILD_VOCAB,
    fetch_existing_word_texts,
    generate_audio_bytes,
    llm_client,
    safe_filename,
    supabase,
    _authoritative_skill_for_activity,
)

POOL_SIZE_DEFAULT = 30

# Activities that are "a phonics word with sounds" like Sound Smash: they reuse
# its generator, with the game's visible level mapped to a Sound Smash rung.
# Edit these maps if a game's levels mean something different.
PHONICS_REUSE: dict[str, dict[int, int]] = {
    "sound_to_spell": {1: 1, 2: 2, 3: 3},
    "monster_names": {1: 1, 2: 2, 3: 3},
}

PATTERN_CHUNKS = ("th", "ing", "ch", "sh", "oo", "ay")  # must match the game
EMOJI_RE = re.compile(r"^[^\x00-\x7f]{1,8}$")
WORD_RE = re.compile(r"^[a-z]{2,12}$")

PROFILES: dict[str, dict[str, Any]] = {
    "sight_word_flash": {
        "kind": "plain",
        "pool": 30,
        "specs": {
            1: "First sight words (Dolch pre-primer/primer): the, and, you, said, was, come, look. 2-5 letters.",
            2: "High-frequency words from Dolch primer to grade 1: because, there, would, where, said. 3-6 letters.",
            3: "Common words beyond grade 1, often irregular: through, thought, enough, answer, people. 5-9 letters.",
        },
    },
    "rhyme_match": {
        "kind": "rhyme",
        "pool": 40,
        "specs": {
            1: "Simple CVC words in short rhyme families (-at, -an, -ip, -og, -en, -ug, -ot).",
            2: "Words with blends/digraphs in common rhyme families (-ock, -ing, -ill, -ake, -ice).",
            3: "Longer or less regular rhyme families (-ight, -ound, -eat, -ain, -ow).",
        },
    },
    "pattern_detective": {
        "kind": "chunk",
        "pool": 30,
        "specs": {
            1: "Short, common words a child can match by sight (3-5 letters).",
            2: "Common words that contain one letter chunk (th, ing, ch, sh, oo, ay).",
            3: "Common words that contain one letter chunk (th, ing, ch, sh, oo, ay); may be longer.",
        },
    },
    "word_vines": {
        "kind": "category",
        "pool": 30,
        "specs": {
            1: "Very concrete, easy nouns a 5-6 year old knows, in clear categories (animals, food, clothes, vehicles).",
            2: "Concrete nouns in more categories (body, nature, school, home, sports).",
            3: "Slightly harder nouns/verbs in clear categories; still everyday words.",
        },
    },
    "fill_the_blank": {
        "kind": "cloze",
        "pool": 20,
        "specs": {
            1: "Short simple sentences (4-7 words), one clearly missing everyday word, concrete meaning.",
            2: "Sentences of 6-10 words where the missing word depends on context or tense.",
            3: "Sentences of 8-12 words needing meaning and grammar to choose the right word.",
        },
    },
}

SUPPORTED_CODES = set(PROFILES) | set(PHONICS_REUSE) | {"sound_smash"}


# ---------------------------------------------------------------- helpers

def level_for(code: str, rung_key: int | None, visible_level: int | None) -> int:
    """Generic activities are driven by visible level 1-3."""
    lvl = visible_level if visible_level and visible_level > 0 else (rung_key or 1)
    return max(1, min(int(lvl), 3))


def _syllables(word: str) -> int:
    return max(1, len(re.findall(r"[aeiouy]+", word.lower())))


def _count_level_pool(activity_id: str, level: int) -> int:
    resp = (
        supabase.table("activity_words")
        .select("id", count="exact")
        .eq("activity_id", activity_id)
        .eq("level_number", level)
        .execute()
    )
    return int(getattr(resp, "count", None) or len(getattr(resp, "data", None) or []))


def _pending_drafts(activity_id: str, level: int) -> int:
    try:
        resp = (
            supabase.table("word_generation_log")
            .select("id", count="exact")
            .eq("status", "draft")
            .eq("activity_id", activity_id)
            .eq("target_rung", level)
            .execute()
        )
        return int(getattr(resp, "count", None) or len(getattr(resp, "data", None) or []))
    except Exception as exc:
        print(f"[content-gen] could not count drafts: {exc}")
        return 0


def _level_examples(activity_id: str, level: int, limit: int = 15) -> list[dict]:
    rows = (
        supabase.table("activity_words")
        .select("content_key,words(word_text)")
        .eq("activity_id", activity_id)
        .eq("level_number", level)
        .limit(200)
        .execute()
        .data
    ) or []
    out = []
    for r in rows:
        w = (r.get("words") or {}).get("word_text")
        if w:
            out.append({"text": w, "key": r.get("content_key")})
    step = max(1, len(out) // limit)
    return out[::step][:limit]


def _key_counts(activity_id: str, level: int) -> dict[str, int]:
    rows = (
        supabase.table("activity_words")
        .select("content_key")
        .eq("activity_id", activity_id)
        .eq("level_number", level)
        .execute()
        .data
    ) or []
    counts: dict[str, int] = {}
    for r in rows:
        k = (r.get("content_key") or "").strip()
        if k:
            counts[k] = counts.get(k, 0) + 1
    return counts


def _linked_texts(activity_id: str) -> set[str]:
    out: set[str] = set()
    start = 0
    while True:
        rows = (
            supabase.table("activity_words")
            .select("words(word_text)")
            .eq("activity_id", activity_id)
            .range(start, start + 999)
            .execute()
            .data
        ) or []
        for r in rows:
            t = (r.get("words") or {}).get("word_text")
            if t:
                out.add(t.strip().lower())
        if len(rows) < 1000:
            break
        start += 1000
    return out


def _parse_json_object(text: str) -> dict:
    text = (text or "").strip()
    text = re.sub(r"^```(?:json)?", "", text).strip()
    text = re.sub(r"```$", "", text).strip()
    a, b = text.find("{"), text.rfind("}")
    if a >= 0 and b > a:
        text = text[a:b + 1]
    obj = json.loads(text)
    if not isinstance(obj, dict) or not isinstance(obj.get("items"), list):
        raise ValueError("LLM response has no 'items' array")
    return obj


def _call_llm(prompt: str, retries: int = 2) -> list[dict]:
    """JSON-mode first, then plain; never raises (returns [] on failure)."""
    system = (
        "You create vocabulary and sentences for a children's reading app for "
        "dyslexic readers. Return exactly one JSON object with a top-level "
        "'items' array. No Markdown, no explanations."
    )
    for attempt in range(retries + 1):
        try:
            kwargs = dict(
                model=LLM_MODEL,
                max_completion_tokens=5000,
                reasoning_effort="low",
                include_reasoning=False,
                messages=[{"role": "system", "content": system},
                          {"role": "user", "content": prompt}],
            )
            if attempt == 0:
                kwargs["response_format"] = {"type": "json_object"}
            resp = llm_client.chat.completions.create(**kwargs)
            return _parse_json_object(resp.choices[0].message.content or "")["items"]
        except Exception as exc:
            print(f"[content-gen] LLM attempt {attempt + 1} failed: {exc}")
    return []


def _word_ok(w: str) -> bool:
    return bool(WORD_RE.match(w)) and w not in BLOCKED_CHILD_VOCAB


# ---------------------------------------------------------------- prompts + validators

def _header(code: str, level: int, n: int, examples: list[dict], avoid: set[str]) -> str:
    spec = PROFILES[code]["specs"][level]
    ex = ", ".join(e["text"] for e in examples) or "(none yet)"
    av = ", ".join(sorted(avoid, key=lambda w: (len(w), w))[:250])
    return (
        f"Activity: {code}, Level {level}.\nSpecification: {spec}\n"
        f"Existing approved items at this level (match their difficulty and style): {ex}\n"
        f"Generate {n} NEW items. British English. Common, modern, child-appropriate only: "
        "no abbreviations, fillers, slang, archaic words, names, or anything frightening.\n"
        f"Do NOT use any of these existing words: {av}\n"
    )


def _prompt_for(code: str, level: int, n: int, ctx: dict) -> str:
    kind = PROFILES[code]["kind"]
    head = _header(code, level, n, ctx["examples"], ctx["avoid"])
    if kind == "plain":
        return head + 'Each item: {"word": "said"}. word is lowercase letters only.'
    if kind == "rhyme":
        fams = ctx["targets"]
        return head + (
            f"Spread the items across these rhyme families (fewest words first): {', '.join(fams)}. "
            "You may add a new family only if it is a real common rime. "
            'Each item: {"word": "cat", "family": "rhyme_at"}. '
            "family is 'rhyme_' + the word's ending (rime) in lowercase; the word MUST end with that rime."
        )
    if kind == "chunk":
        if level == 1:
            return head + 'Each item: {"word": "cat", "chunk": null}.'
        return head + (
            f"Spread items across these chunks (fewest first): {', '.join(ctx['targets'])}. "
            'Each item: {"word": "ship", "chunk": "sh"}. The word MUST contain the chunk.'
        )
    if kind == "category":
        cats = ", ".join(ctx["targets"]) or "animals, food, clothes, vehicles"
        return head + (
            f"Use these categories (fewest words first), or a similar simple one: {cats}. "
            'Each item: {"word": "dog", "category": "animals", "emoji": "🐶"}. '
            "category is one lowercase word. emoji is ONE emoji that clearly shows the word."
        )
    if kind == "cloze":
        return head + (
            'Each item: {"sentence": "The cat sat on the mat.", "blank_word": "mat", '
            '"options": ["mat", "hat", "sun"], "skill": "cloze_context"}. '
            "blank_word appears exactly once in the sentence as a whole word. options has the "
            "correct word plus 2 wrong words that clearly do NOT fit the meaning or grammar. "
            "skill is cloze_context, cloze_semantic, or cloze_tense. Sentence ends with . ! or ?."
        )
    raise ValueError(code)


def _validate(code: str, level: int, it: dict, ctx: dict, seen: set[str]) -> tuple[dict | None, str | None]:
    """Returns (normalised_candidate, None) or (None, reason)."""
    kind = PROFILES[code]["kind"]
    if kind == "cloze":
        sent = re.sub(r"\s+", " ", str(it.get("sentence") or "")).strip()
        blank = str(it.get("blank_word") or "").strip().lower()
        opts = [str(o).strip().lower() for o in (it.get("options") or [])]
        words = sent.split()
        if not (4 <= len(words) <= 14) or sent[-1:] not in ".!?":
            return None, "sentence length/punctuation"
        if sent.lower() in seen:
            return None, "duplicate sentence"
        toks = [re.sub(r"[^a-z]", "", w.lower()) for w in words]
        if not _word_ok(blank) or toks.count(blank) != 1:
            return None, "blank word must appear exactly once"
        wrong = [o for o in dict.fromkeys(opts) if o != blank]
        if len(wrong) < 2 or not all(_word_ok(o) for o in wrong[:2]):
            return None, "need 2 valid wrong options"
        skill = str(it.get("skill") or "").strip().lower()
        if ctx["skills"] and skill not in ctx["skills"]:
            skill = ctx["skills"][0] if len(ctx["skills"]) == 1 else None
        return {"text": sent, "blank": blank, "wrong": wrong[:2], "skill": skill,
                "content_type": "sentence"}, None

    word = str(it.get("word") or "").strip().lower()
    if not _word_ok(word):
        return None, "bad word shape"
    if word in seen:
        return None, "duplicate"
    cand: dict[str, Any] = {"text": word, "content_type": "word"}

    if kind == "rhyme":
        fam = str(it.get("family") or "").strip().lower()
        m = re.fullmatch(r"rhyme_([a-z]{1,4})", fam)
        if not m or not word.endswith(m.group(1)) or word == m.group(1):
            return None, "word does not end with its rhyme family"
        cand["content_key"] = fam
    elif kind == "chunk":
        if level == 1:
            cand["content_key"] = None
        else:
            chunk = str(it.get("chunk") or "").strip().lower()
            if chunk not in PATTERN_CHUNKS or chunk not in word:
                return None, "word does not contain its chunk"
            cand["content_key"] = f"chunk_{chunk}"
    elif kind == "category":
        cat = re.sub(r"[^a-z]", "", str(it.get("category") or "").lower())
        emoji = str(it.get("emoji") or "").strip()
        if not cat or not EMOJI_RE.match(emoji):
            return None, "missing category or single emoji"
        cand["content_key"] = cat
        cand["image_url"] = emoji      # Word Vines stores its picture as an emoji
    return cand, None


# ---------------------------------------------------------------- staging

async def _audio_url(text: str) -> str:
    audio = await generate_audio_bytes(text)
    if not audio:
        raise ValueError("edge-tts returned empty audio")
    stem = safe_filename(text)[:60]
    if len(text) > 60:
        stem += "-" + hashlib.md5(text.encode()).hexdigest()[:8]
    path = f"words/{stem}.mp3"
    supabase.storage.from_(SUPABASE_STORAGE_BUCKET).upload(
        path, audio, {"content-type": "audio/mpeg", "upsert": "true"})
    return supabase.storage.from_(SUPABASE_STORAGE_BUCKET).get_public_url(path)


def _insert_word(text: str, content_type: str, audio_url: str | None, level: int,
                 image_url: str | None = None, blank_word_id: str | None = None,
                 status: str = "draft") -> str:
    row = {
        "word_text": text, "ipa_transcription": None,
        "syllable_count": sum(_syllables(w) for w in text.split()),
        "is_real_word": True, "audio_normal_url": audio_url,
        "elo_difficulty": 800 + 200 * level, "status": status,
        "content_type": content_type,
    }
    if image_url:
        row["image_url"] = image_url
    if blank_word_id:
        row["blank_word_id"] = blank_word_id
    return supabase.table("words").insert(row).execute().data[0]["id"]


async def _stage_one(code: str, level: int, activity_id: str, cand: dict, skill_default: str | None) -> str:
    """Creates the draft word(s) + log row. Returns the log's word_id."""
    created: list[str] = []
    try:
        payload: dict[str, Any] = {"kind": PROFILES[code]["kind"]}
        blank_id = None
        if cand["content_type"] == "sentence":
            # The blank word is its own words row (the game reads it by id).
            existing = (
                supabase.table("words").select("id").eq("word_text", cand["blank"])
                .eq("content_type", "word").limit(1).execute().data
            )
            if existing:
                blank_id = existing[0]["id"]
            else:
                blank_id = _insert_word(cand["blank"], "word", await _audio_url(cand["blank"]), level)
                created.append(blank_id)
                payload["activate_word_ids"] = [blank_id]
            payload.update({"options": [cand["blank"], *cand["wrong"]], "correct": cand["blank"],
                            "blank_word_id": blank_id})
            if cand.get("skill"):
                payload["skill_tag"] = cand["skill"]
        if cand.get("content_key"):
            payload["content_key"] = cand["content_key"]
        if cand.get("image_url"):
            payload["emoji"] = cand["image_url"]

        word_id = _insert_word(
            cand["text"], cand["content_type"], await _audio_url(cand["text"]), level,
            image_url=cand.get("image_url"), blank_word_id=blank_id)
        created.append(word_id)

        supabase.table("word_generation_log").insert({
            "word_id": word_id, "source": "llm", "target_level_number": level,
            "target_rung": level, "target_visible_level": level,
            "activity_id": activity_id,
            "generation_spec": PROFILES[code]["specs"][level], "status": "draft",
            "payload": payload,
        }).execute()
        return word_id
    except Exception:
        for wid in created:           # no orphan drafts without a log row
            try:
                supabase.table("words").delete().eq("id", wid).execute()
            except Exception as exc:
                print(f"[content-gen] cleanup failed for {wid}: {exc}")
        raise


def _reuse_existing(code: str, level: int, activity_id: str, cands: list[dict], skill: str | None) -> tuple[list[dict], list[str]]:
    """Rhyme/chunk words are validated deterministically, so an already
    approved global word can be linked directly instead of regenerated."""
    if PROFILES[code]["kind"] not in ("rhyme", "chunk") or not cands:
        return cands, []
    texts = [c["text"] for c in cands]
    rows = (
        supabase.table("words").select("id,word_text").in_("word_text", texts)
        .eq("status", "approved").eq("content_type", "word").execute().data
    ) or []
    by_text = {r["word_text"].lower(): r["id"] for r in rows}
    left, linked = [], []
    for c in cands:
        wid = by_text.get(c["text"])
        if not wid:
            left.append(c)
            continue
        try:
            supabase.table("activity_words").insert({
                "activity_id": activity_id, "level_number": level, "word_id": wid,
                "skill_tag": skill, "position": None, "content_key": c.get("content_key"),
            }).execute()
            linked.append(c["text"])
        except Exception as exc:
            print(f"[content-gen] could not link '{c['text']}': {exc}")
    return left, linked


# ---------------------------------------------------------------- public entry

async def run_generic_pipeline(*, activity_id: str, code: str, level: int, batch_size: int) -> dict:
    prof = PROFILES[code]
    pool = prof.get("pool", POOL_SIZE_DEFAULT)
    have = _count_level_pool(activity_id, level)
    pending = _pending_drafts(activity_id, level)
    missing = pool - have - pending
    print(f"[content-gen] {code} L{level}: linked={have}, drafts={pending}, target={pool}")
    if missing <= 0:
        return {"staged": 0, "reused": 0, "missing": 0}

    want = min(missing, max(1, batch_size))
    skill_default = _authoritative_skill_for_activity(activity_id)
    linked = _linked_texts(activity_id)
    # Rhyme/chunk words that already exist globally can be LINKED instead of
    # regenerated, so for them only this activity's own words count as taken.
    reuse_ok = prof["kind"] in ("rhyme", "chunk")
    taken = linked if reuse_ok else (linked | fetch_existing_word_texts())
    examples = _level_examples(activity_id, level)
    counts = _key_counts(activity_id, level)

    ctx: dict[str, Any] = {"examples": examples, "avoid": set(), "skills": [], "targets": []}
    if prof["kind"] == "rhyme":
        ctx["targets"] = sorted(counts, key=counts.get)[:4] or ["rhyme_at", "rhyme_an", "rhyme_ip"]
    elif prof["kind"] == "chunk":
        ctx["targets"] = sorted(PATTERN_CHUNKS, key=lambda c: counts.get(f"chunk_{c}", 0))[:3]
    elif prof["kind"] == "category":
        ctx["targets"] = sorted(counts, key=counts.get)[:4]
    elif prof["kind"] == "cloze":
        rows = (
            supabase.table("activity_words").select("skill_tag").eq("activity_id", activity_id)
            .eq("level_number", level).execute().data
        ) or []
        ctx["skills"] = sorted({r["skill_tag"] for r in rows if r.get("skill_tag")})

    ctx["avoid"] = set(taken)
    staged = reused = 0

    for attempt in range(3):
        if staged + reused >= want:
            break
        items = _call_llm(_prompt_for(code, level, (want - staged - reused) + 4, ctx))
        good: list[dict] = []
        batch_seen = set(ctx["avoid"])
        for it in items:
            cand, why = _validate(code, level, it, ctx, batch_seen)
            if cand is None:
                print(f"[content-gen] rejected {it!r}: {why}")
                continue
            batch_seen.add(cand["text"].lower())
            good.append(cand)
        good, linked_now = _reuse_existing(code, level, activity_id, good, skill_default)
        reused += len(linked_now)
        ctx["avoid"].update(t.lower() for t in linked_now)   # never link twice
        for cand in good:
            if staged + reused >= want:
                break
            try:
                await _stage_one(code, level, activity_id, cand, skill_default)
                staged += 1
                ctx["avoid"].add(cand["text"].lower())
            except Exception as exc:
                print(f"[content-gen] staging '{cand['text']}' failed: {exc}")
    print(f"[content-gen] {code} L{level}: staged={staged}, reused={reused}")
    return {"staged": staged, "reused": reused, "missing": missing}


# ---------------------------------------------------------------- approval hooks

def link_fields(payload: dict | None) -> dict:
    """Extra activity_words columns for an approved generic item."""
    p = payload or {}
    out = {}
    if p.get("content_key"):
        out["content_key"] = p["content_key"]
    return out


def skill_override(payload: dict | None) -> str | None:
    return (payload or {}).get("skill_tag") or None


def after_link(payload: dict | None, activity_word_id: str | None) -> None:
    """Cloze options + the blank word's own row become live with the sentence."""
    p = payload or {}
    for wid in p.get("activate_word_ids") or []:
        supabase.table("words").update({"status": "approved"}).eq("id", wid).execute()
    opts = p.get("options")
    if opts and activity_word_id:
        correct = p.get("correct")
        supabase.table("activity_word_options").delete().eq("activity_word_id", activity_word_id).execute()
        supabase.table("activity_word_options").insert([
            {"activity_word_id": activity_word_id, "option_text": o,
             "is_correct": o == correct, "position": i}
            for i, o in enumerate(opts)
        ]).execute()


def on_reject(payload: dict | None) -> None:
    for wid in (payload or {}).get("activate_word_ids") or []:
        supabase.table("words").update({"status": "rejected"}).eq("id", wid).execute()
