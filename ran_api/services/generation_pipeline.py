import os
import re
import json
from datetime import datetime, timezone

import edge_tts
from groq import Groq
from supabase import create_client

EDGE_TTS_VOICE = "en-GB-LibbyNeural"
SUPABASE_STORAGE_BUCKET = "words"

supabase = create_client(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_KEY"])
llm_client = Groq(api_key=os.environ["GROQ_API_KEY"])
LLM_MODEL = "llama-3.3-70b-versatile"

RUNG_SPECS = {
    0: {"name": "Rung 0", "spec": "2-phoneme blends only (VC or CV syllables), no full CVC yet. Simple real words like 'at', 'in', 'up', 'on', 'am'. Exactly 2 phonemes each.", "base_difficulty": 800, "expected_phoneme_count": 2},
    1: {"name": "Level 1 (top-up)", "spec": "Pure CVC, 1:1 letter-sound, single syllable, no blends or digraphs.", "base_difficulty": 1000, "expected_phoneme_count": 3},
    2: {"name": "Level 2 (top-up)", "spec": "Blends + digraphs, mostly single syllable. Digraph = 2 letters/1 sound. Blend = 2 letters/2 sounds, kept as separate phonemes.", "base_difficulty": 1200, "expected_phoneme_count": None},
    3: {"name": "Level 3 (top-up)", "spec": "3-consonant onset clusters OR 2-3 syllable words with real morphological complexity.", "base_difficulty": 1400, "expected_phoneme_count": None},
    4: {"name": "Rung 4", "spec": "Heavier morphological complexity than L3: compounds, stacked prefix+suffix, or 4+ syllable words.", "base_difficulty": 1600, "expected_phoneme_count": None},
}


def safe_filename(word_text: str) -> str:
    normalized = word_text.strip().lower()
    normalized = re.sub(r"[^a-z0-9\s-]", "", normalized)
    normalized = re.sub(r"\s+", "-", normalized).strip("-")
    return normalized or "word"


async def generate_audio_bytes(text: str) -> bytes:
    communicate = edge_tts.Communicate(text, EDGE_TTS_VOICE)
    chunks = []
    async for chunk in communicate.stream():
        if chunk["type"] == "audio":
            chunks.append(chunk["data"])
    return b"".join(chunks)


def fetch_valid_ipa_symbols():
    rows = supabase.table("phonemes").select("ipa_symbol").execute().data
    return {r["ipa_symbol"].strip("/") for r in rows}


def fetch_existing_word_texts():
    rows = supabase.table("words").select("word_text").execute().data
    return {r["word_text"].strip().lower() for r in rows}


PROMPT_TEMPLATE = """You are generating vocabulary for a British-English
phonics app for dyslexic children. Category: {name}
Spec: {spec}

Valid IPA symbols you may use, nothing else: {valid_symbols}

Propose {n} candidate words. Return ONLY a JSON array, no other text, each
item shaped exactly like:
{{
  "word_text": "cat",
  "ipa_transcription": "/kaet/",
  "syllable_count": 1,
  "is_real_word": true,
  "skill_tag": "short_a_cvc",
  "phonemes": [
    {{"position": 1, "grapheme_text": "c", "ipa_symbol": "k"}},
    {{"position": 2, "grapheme_text": "a", "ipa_symbol": "ae"}},
    {{"position": 3, "grapheme_text": "t", "ipa_symbol": "t"}}
  ]
}}
Do not repeat any of these existing words: {existing}
"""


def _call_llm(rung_key, n, existing_words, valid_ipa, retry_note=""):
    spec = RUNG_SPECS[rung_key]
    prompt = PROMPT_TEMPLATE.format(
        name=spec["name"], spec=spec["spec"], n=n,
        valid_symbols=", ".join(sorted(valid_ipa)),
        existing=", ".join(list(existing_words)[:100]),
    ) + retry_note
    resp = llm_client.chat.completions.create(
        model=LLM_MODEL,
        max_tokens=2000,
        messages=[{"role": "user", "content": prompt}],
    )
    text = resp.choices[0].message.content.strip()
    text = text.removeprefix("```json").removeprefix("```").removesuffix("```").strip()
    return json.loads(text)


def _validate_candidate(c, rung_key, existing_words, valid_ipa):
    errors = []
    word = c.get("word_text", "").strip().lower()
    if not word or word in existing_words:
        errors.append("empty or duplicate word_text")
    if rung_key != 4 and not c.get("is_real_word", False):
        errors.append("not flagged as a real word")
    phonemes = c.get("phonemes", [])
    if not phonemes:
        errors.append("no phoneme breakdown")
    bad = [p["ipa_symbol"] for p in phonemes if p.get("ipa_symbol") not in valid_ipa]
    if bad:
        errors.append(f"unknown IPA symbols: {bad}")
    expected = RUNG_SPECS[rung_key]["expected_phoneme_count"]
    if expected is not None and len(phonemes) != expected:
        errors.append(f"expected {expected} phonemes, got {len(phonemes)}")
    return errors


def generate_rung_batch(rung_key: int, n: int = 10, max_retries: int = 2):
    valid_ipa = fetch_valid_ipa_symbols()
    existing = fetch_existing_word_texts()
    approved, rejected = [], []
    candidates = _call_llm(rung_key, n, existing, valid_ipa)

    for c in candidates:
        errors = _validate_candidate(c, rung_key, existing, valid_ipa)
        retries = 0
        while errors and retries < max_retries:
            note = (f"\nThe word '{c.get('word_text')}' failed: {errors}. "
                     "Propose ONE corrected replacement in the same JSON "
                     "shape, as a JSON array with one item.")
            fixed = _call_llm(rung_key, 1, existing, valid_ipa, note)
            c = fixed[0] if fixed else c
            errors = _validate_candidate(c, rung_key, existing, valid_ipa)
            retries += 1
        (rejected.append({"candidate": c, "errors": errors}) if errors
         else (approved.append(c), existing.add(c["word_text"].strip().lower())))

    return approved, rejected


async def stage_candidates(approved, rejected, rung_key: int):
    phoneme_id_by_symbol = {
        r["ipa_symbol"].strip("/"): r["id"]
        for r in supabase.table("phonemes").select("id, ipa_symbol").execute().data
    }
    base_difficulty = RUNG_SPECS[rung_key]["base_difficulty"]
    staged_word_ids = []

    for c in approved:
        word_text = c["word_text"].strip()
        try:
            audio_bytes = await generate_audio_bytes(word_text)
            storage_path = f"words/{safe_filename(word_text)}.mp3"
            supabase.storage.from_(SUPABASE_STORAGE_BUCKET).upload(
                storage_path, audio_bytes, {"content-type": "audio/mpeg", "upsert": "true"},
            )
            audio_url = supabase.storage.from_(SUPABASE_STORAGE_BUCKET).get_public_url(storage_path)

            word_row = supabase.table("words").insert({
                "word_text": word_text,
                "ipa_transcription": c.get("ipa_transcription"),
                "syllable_count": c.get("syllable_count"),
                "is_real_word": c.get("is_real_word", True),
                "audio_normal_url": audio_url,
                "elo_difficulty": base_difficulty,
                "status": "draft",
            }).execute().data[0]
            word_id = word_row["id"]
            staged_word_ids.append(word_id)

            for p in c["phonemes"]:
                phoneme_id = phoneme_id_by_symbol.get(p["ipa_symbol"])
                if phoneme_id is None:
                    continue
                supabase.table("word_phonemes").insert({
                    "word_id": word_id, "phoneme_id": phoneme_id,
                    "grapheme_text": p["grapheme_text"].lower(), "position": p["position"],
                }).execute()

            supabase.table("word_generation_log").insert({
                "word_id": word_id, "source": "llm", "target_level_number": rung_key,
                "generation_spec": RUNG_SPECS[rung_key]["spec"], "status": "draft",
            }).execute()
        except Exception as e:
            print(f"FAILED to stage {word_text}: {e}")

    for r in rejected:
        supabase.table("word_generation_log").insert({
            "word_id": None, "source": "llm", "target_level_number": rung_key,
            "generation_spec": RUNG_SPECS[rung_key]["spec"], "status": "rejected",
            "reviewer_notes": str(r["errors"]),
        }).execute()

    return staged_word_ids


def approve_word(word_id: str, activity_id: str, level_number: int, skill_tag: str = "", position: int | None = None):
    supabase.table("words").update({"status": "approved"}).eq("id", word_id).execute()
    supabase.table("activity_words").insert({
        "activity_id": activity_id, "level_number": level_number,
        "word_id": word_id, "skill_tag": skill_tag, "position": position,
    }).execute()
    supabase.table("word_generation_log").update({
        "status": "approved", "reviewed_at": datetime.now(timezone.utc).isoformat(),
    }).eq("word_id", word_id).execute()


def reject_word(word_id: str, reason: str = ""):
    supabase.table("words").update({"status": "rejected"}).eq("id", word_id).execute()
    supabase.table("word_generation_log").update({
        "status": "rejected", "reviewer_notes": reason,
        "reviewed_at": datetime.now(timezone.utc).isoformat(),
    }).eq("word_id", word_id).execute()