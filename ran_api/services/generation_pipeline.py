import os
import re
import json
from datetime import datetime, timezone

import edge_tts
from groq import Groq
from supabase import create_client
from dotenv import load_dotenv


# Load local environment variables and override any stale Windows/system values.
load_dotenv("assets/.env", override=True)

EDGE_TTS_VOICE = "en-GB-LibbyNeural"
SUPABASE_STORAGE_BUCKET = "words"

supabase = create_client(
    os.environ["SUPABASE_URL"],
    os.environ["SUPABASE_SERVICE_KEY"],
)

llm_client = Groq(api_key=os.environ["GROQ_API_KEY"])

LLM_MODEL = "openai/gpt-oss-120b"


RUNG_SPECS = {
    0: {
        "name": "Rung 0",
        "spec": (
            "2-phoneme blends only (VC or CV syllables), no full CVC yet. "
            "Simple real words like 'at', 'in', 'up', 'on', 'am'. "
            "Exactly 2 phonemes each."
        ),
        "base_difficulty": 800,
        "expected_phoneme_count": 2,
    },
    1: {
        "name": "Level 1 (top-up)",
        "spec": (
            "Pure CVC, 1:1 letter-sound, single syllable, "
            "no blends or digraphs."
        ),
        "base_difficulty": 1000,
        "expected_phoneme_count": 3,
    },
    2: {
        "name": "Level 2 (top-up)",
        "spec": (
            "Blends + digraphs, mostly single syllable. "
            "Digraph = 2 letters/1 sound. "
            "Blend = 2 letters/2 sounds, kept as separate phonemes."
        ),
        "base_difficulty": 1200,
        "expected_phoneme_count": None,
    },
    3: {
        "name": "Level 3 (top-up)",
        "spec": (
            "3-consonant onset clusters OR 2-3 syllable words "
            "with real morphological complexity."
        ),
        "base_difficulty": 1400,
        "expected_phoneme_count": None,
    },
    4: {
        "name": "Rung 4",
        "spec": (
            "Heavier morphological complexity than L3: compounds, "
            "stacked prefix+suffix, or 4+ syllable words."
        ),
        "base_difficulty": 1600,
        "expected_phoneme_count": None,
    },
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
    rows = (
        supabase
        .table("phonemes")
        .select("ipa_symbol")
        .execute()
        .data
    )

    return {
        row["ipa_symbol"].strip("/")
        for row in rows
        if row.get("ipa_symbol")
    }


def fetch_existing_word_texts():
    rows = (
        supabase
        .table("words")
        .select("word_text")
        .execute()
        .data
    )

    return {
        row["word_text"].strip().lower()
        for row in rows
        if row.get("word_text")
    }


PROMPT_TEMPLATE = """
You are generating vocabulary for a British-English phonics app
for dyslexic children.

Category: {name}

Specification:
{spec}

You may use ONLY these IPA symbols:
{valid_symbols}

Generate {n} candidate words.

Return ONLY valid JSON.

The response MUST have exactly this top-level structure:

{{
  "words": [
    {{
      "word_text": "cat",
      "ipa_transcription": "/kæt/",
      "syllable_count": 1,
      "is_real_word": true,
      "skill_tag": "short_a_cvc",
      "phonemes": [
        {{
          "position": 1,
          "grapheme_text": "c",
          "ipa_symbol": "k"
        }},
        {{
          "position": 2,
          "grapheme_text": "a",
          "ipa_symbol": "æ"
        }},
        {{
          "position": 3,
          "grapheme_text": "t",
          "ipa_symbol": "t"
        }}
      ]
    }}
  ]
}}

Rules:

1. Return JSON only.
2. Do not use Markdown.
3. Do not use ```json code fences.
4. Do not include explanations before or after the JSON.
5. Every phoneme's ipa_symbol must come from the supplied valid IPA list.
6. Do not repeat any existing words.
7. Follow the rung specification exactly.
8. word_text must be lowercase.
9. phoneme positions must begin at 1 and increase sequentially.
10. grapheme_text must represent the letters corresponding to that phoneme.

Existing words that must NOT be generated:
{existing}
"""


def _call_llm(
    rung_key,
    n,
    existing_words,
    valid_ipa,
    retry_note="",
):
    if rung_key not in RUNG_SPECS:
        raise ValueError(f"Invalid rung key: {rung_key}")

    spec = RUNG_SPECS[rung_key]

    prompt = PROMPT_TEMPLATE.format(
        name=spec["name"],
        spec=spec["spec"],
        n=n,
        valid_symbols=", ".join(sorted(valid_ipa)),
        existing=", ".join(sorted(existing_words)[:100]),
    )

    if retry_note:
        prompt += f"\n\nAdditional correction instruction:\n{retry_note}"

    resp = llm_client.chat.completions.create(
        model=LLM_MODEL,
        max_tokens=2000,
        response_format={"type": "json_object"},
        messages=[
            {
                "role": "system",
                "content": (
                    "You generate structured phonics vocabulary. "
                    "Return valid JSON only. "
                    "Do not use Markdown or explanations."
                ),
            },
            {
                "role": "user",
                "content": prompt,
            },
        ],
    )

    raw_text = resp.choices[0].message.content or ""
    text = raw_text.strip()

    print(
        f"[generation] LLM response received "
        f"for rung={rung_key}, chars={len(text)}"
    )

    if not text:
        raise ValueError("LLM returned an empty response")

    # Defensive cleanup in case the model still returns a code block.
    if text.startswith("```json"):
        text = text[len("```json"):].strip()
    elif text.startswith("```"):
        text = text[len("```"):].strip()

    if text.endswith("```"):
        text = text[:-3].strip()

    try:
        parsed = json.loads(text)
    except json.JSONDecodeError as exc:
        print("[generation] Invalid JSON returned by LLM:")
        print(text[:1000])

        raise ValueError(
            f"LLM returned invalid JSON: {exc}"
        ) from exc

    if not isinstance(parsed, dict):
        raise ValueError(
            "LLM JSON response must be an object containing a 'words' array"
        )

    words = parsed.get("words")

    if not isinstance(words, list):
        raise ValueError(
            "LLM JSON response does not contain a valid 'words' array"
        )

    return words


def _validate_candidate(
    candidate,
    rung_key,
    existing_words,
    valid_ipa,
):
    errors = []

    if not isinstance(candidate, dict):
        return ["candidate is not a JSON object"]

    word = candidate.get("word_text", "").strip().lower()

    if not word:
        errors.append("empty word_text")
    elif word in existing_words:
        errors.append("duplicate word_text")

    if rung_key != 4 and not candidate.get("is_real_word", False):
        errors.append("not flagged as a real word")

    phonemes = candidate.get("phonemes", [])

    if not isinstance(phonemes, list) or not phonemes:
        errors.append("no phoneme breakdown")
        phonemes = []

    bad_symbols = []

    for phoneme in phonemes:
        if not isinstance(phoneme, dict):
            errors.append("invalid phoneme object")
            continue

        ipa_symbol = phoneme.get("ipa_symbol")

        if ipa_symbol not in valid_ipa:
            bad_symbols.append(ipa_symbol)

    if bad_symbols:
        errors.append(
            f"unknown IPA symbols: {bad_symbols}"
        )

    expected = RUNG_SPECS[rung_key]["expected_phoneme_count"]

    if expected is not None and len(phonemes) != expected:
        errors.append(
            f"expected {expected} phonemes, got {len(phonemes)}"
        )

    if phonemes:
        positions = [
            phoneme.get("position")
            for phoneme in phonemes
            if isinstance(phoneme, dict)
        ]

        expected_positions = list(
            range(1, len(phonemes) + 1)
        )

        if positions != expected_positions:
            errors.append(
                "phoneme positions are not sequential starting from 1"
            )

    return errors


def generate_rung_batch(
    rung_key: int,
    n: int = 10,
    max_retries: int = 2,
):
    if rung_key not in RUNG_SPECS:
        raise ValueError(
            f"Invalid rung key {rung_key}. Expected 0-4."
        )

    print(
        f"[generation] Starting batch: "
        f"rung={rung_key}, requested={n}"
    )

    valid_ipa = fetch_valid_ipa_symbols()
    existing = fetch_existing_word_texts()

    print(
        f"[generation] Loaded {len(valid_ipa)} IPA symbols "
        f"and {len(existing)} existing words"
    )

    approved = []
    rejected = []

    candidates = _call_llm(
        rung_key,
        n,
        existing,
        valid_ipa,
    )

    print(
        f"[generation] LLM returned "
        f"{len(candidates)} candidate(s)"
    )

    for candidate in candidates:
        errors = _validate_candidate(
            candidate,
            rung_key,
            existing,
            valid_ipa,
        )

        retries = 0

        while errors and retries < max_retries:
            failed_word = candidate.get(
                "word_text",
                "(unknown)",
            )

            print(
                f"[generation] Candidate '{failed_word}' "
                f"failed validation: {errors}"
            )

            retry_note = (
                f"The previous word '{failed_word}' failed validation "
                f"for these reasons: {errors}. "
                "Generate exactly ONE corrected replacement. "
                "Return it inside the same top-level JSON object "
                "with a 'words' array containing exactly one item."
            )

            fixed = _call_llm(
                rung_key,
                1,
                existing,
                valid_ipa,
                retry_note,
            )

            if fixed:
                candidate = fixed[0]

            errors = _validate_candidate(
                candidate,
                rung_key,
                existing,
                valid_ipa,
            )

            retries += 1

        if errors:
            rejected.append(
                {
                    "candidate": candidate,
                    "errors": errors,
                }
            )

            print(
                "[generation] Rejected candidate after retries: "
                f"{candidate.get('word_text', '(unknown)')}"
            )

        else:
            approved.append(candidate)

            existing.add(
                candidate["word_text"].strip().lower()
            )

            print(
                "[generation] Candidate validated: "
                f"{candidate['word_text']}"
            )

    print(
        f"[generation] Validation finished: "
        f"approved={len(approved)}, "
        f"rejected={len(rejected)}"
    )

    return approved, rejected


async def stage_candidates(
    approved,
    rejected,
    rung_key: int,
):
    phoneme_rows = (
        supabase
        .table("phonemes")
        .select("id, ipa_symbol")
        .execute()
        .data
    )

    phoneme_id_by_symbol = {
        row["ipa_symbol"].strip("/"): row["id"]
        for row in phoneme_rows
        if row.get("ipa_symbol")
    }

    base_difficulty = RUNG_SPECS[rung_key][
        "base_difficulty"
    ]

    staged_word_ids = []

    print(
        f"[generation] Staging "
        f"{len(approved)} approved candidate(s)"
    )

    for candidate in approved:
        word_text = candidate["word_text"].strip()

        try:
            print(
                f"[generation] Generating audio for "
                f"'{word_text}'"
            )

            audio_bytes = await generate_audio_bytes(
                word_text
            )

            if not audio_bytes:
                raise ValueError(
                    "edge-tts returned empty audio"
                )

            storage_path = (
                f"words/{safe_filename(word_text)}.mp3"
            )

            supabase.storage.from_(
                SUPABASE_STORAGE_BUCKET
            ).upload(
                storage_path,
                audio_bytes,
                {
                    "content-type": "audio/mpeg",
                    "upsert": "true",
                },
            )

            audio_url = (
                supabase.storage
                .from_(SUPABASE_STORAGE_BUCKET)
                .get_public_url(storage_path)
            )

            word_rows = (
                supabase
                .table("words")
                .insert(
                    {
                        "word_text": word_text,
                        "ipa_transcription": (
                            candidate.get(
                                "ipa_transcription"
                            )
                        ),
                        "syllable_count": (
                            candidate.get(
                                "syllable_count"
                            )
                        ),
                        "is_real_word": (
                            candidate.get(
                                "is_real_word",
                                True,
                            )
                        ),
                        "audio_normal_url": audio_url,
                        "elo_difficulty": (
                            base_difficulty
                        ),
                        "status": "draft",
                    }
                )
                .execute()
                .data
            )

            if not word_rows:
                raise ValueError(
                    "Supabase did not return inserted word"
                )

            word_row = word_rows[0]
            word_id = word_row["id"]

            staged_word_ids.append(word_id)

            for phoneme in candidate["phonemes"]:
                ipa_symbol = phoneme[
                    "ipa_symbol"
                ]

                phoneme_id = (
                    phoneme_id_by_symbol.get(
                        ipa_symbol
                    )
                )

                if phoneme_id is None:
                    print(
                        "[generation] Missing phoneme ID "
                        f"for symbol '{ipa_symbol}'"
                    )
                    continue

                (
                    supabase
                    .table("word_phonemes")
                    .insert(
                        {
                            "word_id": word_id,
                            "phoneme_id": phoneme_id,
                            "grapheme_text": (
                                phoneme[
                                    "grapheme_text"
                                ]
                                .lower()
                            ),
                            "position": (
                                phoneme["position"]
                            ),
                        }
                    )
                    .execute()
                )

            (
                supabase
                .table("word_generation_log")
                .insert(
                    {
                        "word_id": word_id,
                        "source": "llm",
                        "target_level_number": (
                            rung_key
                        ),
                        "generation_spec": (
                            RUNG_SPECS[
                                rung_key
                            ]["spec"]
                        ),
                        "status": "draft",
                    }
                )
                .execute()
            )

            print(
                f"[generation] Successfully staged "
                f"'{word_text}' as draft"
            )

        except Exception as exc:
            print(
                f"[generation] FAILED to stage "
                f"'{word_text}': {exc}"
            )

    for rejected_item in rejected:
        try:
            (
                supabase
                .table("word_generation_log")
                .insert(
                    {
                        "word_id": None,
                        "source": "llm",
                        "target_level_number": (
                            rung_key
                        ),
                        "generation_spec": (
                            RUNG_SPECS[
                                rung_key
                            ]["spec"]
                        ),
                        "status": "rejected",
                        "reviewer_notes": str(
                            rejected_item["errors"]
                        ),
                    }
                )
                .execute()
            )

        except Exception as exc:
            print(
                "[generation] Failed to log "
                f"rejected candidate: {exc}"
            )

    print(
        f"[generation] Staging complete: "
        f"{len(staged_word_ids)} draft word(s)"
    )

    return staged_word_ids


def approve_word(
    word_id: str,
    activity_id: str,
    level_number: int,
    skill_tag: str = "",
    position: int | None = None,
):
    (
        supabase
        .table("words")
        .update(
            {
                "status": "approved",
            }
        )
        .eq("id", word_id)
        .execute()
    )

    (
        supabase
        .table("activity_words")
        .insert(
            {
                "activity_id": activity_id,
                "level_number": level_number,
                "word_id": word_id,
                "skill_tag": skill_tag,
                "position": position,
            }
        )
        .execute()
    )

    (
        supabase
        .table("word_generation_log")
        .update(
            {
                "status": "approved",
                "reviewed_at": (
                    datetime.now(
                        timezone.utc
                    ).isoformat()
                ),
            }
        )
        .eq("word_id", word_id)
        .execute()
    )


def reject_word(
    word_id: str,
    reason: str = "",
):
    (
        supabase
        .table("words")
        .update(
            {
                "status": "rejected",
            }
        )
        .eq("id", word_id)
        .execute()
    )

    (
        supabase
        .table("word_generation_log")
        .update(
            {
                "status": "rejected",
                "reviewer_notes": reason,
                "reviewed_at": (
                    datetime.now(
                        timezone.utc
                    ).isoformat()
                ),
            }
        )
        .eq("word_id", word_id)
        .execute()
    )