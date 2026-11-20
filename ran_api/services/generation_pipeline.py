import os
import re
import json
from datetime import datetime, timezone

import edge_tts
from groq import Groq, BadRequestError, RateLimitError, APIConnectionError, APITimeoutError
from supabase import create_client
from dotenv import load_dotenv

load_dotenv("assets/.env", override=True)
load_dotenv(override=True)


EDGE_TTS_VOICE = "en-GB-LibbyNeural"
SUPABASE_STORAGE_BUCKET = "words"

supabase = create_client(
    os.environ["SUPABASE_URL"],
    os.environ.get("SUPABASE_SERVICE_ROLE_KEY") or os.environ["SUPABASE_SERVICE_KEY"],
)

llm_client = Groq(api_key=os.environ["GROQ_API_KEY"])

LLM_MODEL = "openai/gpt-oss-120b"


RUNG_SPECS = {
    0: {
        "name": "Rung 0",
        "spec": (
            "Common modern child-appropriate English words. "
            "Exactly 2 phonemes, exactly 1 syllable, 2-4 letters, "
            "no consonant cluster. Vowel digraph spellings are allowed "
            "when they still represent a simple 2-phoneme word. "
            "Do not use abbreviations, fillers, archaic forms, names, slang, "
            "or marginal dictionary forms."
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


# Lexical-quality guardrail for child-facing phonics vocabulary.
# These are valid English forms in some contexts, but poor targets for a
# beginner children's blending activity (abbreviations, fillers, archaic forms,
# discourse particles, etc.).
BLOCKED_CHILD_VOCAB = {
    "ad", "ads", "um", "uh", "erm", "hmm",
    "ye", "aye", "nay",
    "etc", "vs", "ok", "okay",
}

# General lexical guardrails for child-facing phonics vocabulary.
# These are exclusions only; R0 is NOT a fixed word list.
BLOCKED_CHILD_VOCAB.update({
    "pa", "ma", "ha", "ho", "yo", "ba", "da",
    "ax", "ex", "id", "op", "od", "ed",
})


def _is_basic_child_vocabulary_shape(word: str) -> bool:
    """
    General lexical-shape checks. This is not a whitelist.
    It rejects obvious non-target forms while allowing any word that
    satisfies the linguistic rung criteria.
    """
    if not re.fullmatch(r"[a-z]+", word):
        return False
    if len(word) < 2 or len(word) > 12:
        return False
    if not any(ch in "aeiouy" for ch in word):
        return False
    return True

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
    # Fetch every existing word in 1000-row pages so duplicate checking
    # is complete even when the table contains more than 1000 rows.
    all_rows = []
    page_size = 1000
    start = 0

    while True:
        response = (
            supabase
            .table("words")
            .select("word_text")
            .range(start, start + page_size - 1)
            .execute()
        )

        rows = getattr(response, "data", None) or []
        all_rows.extend(rows)

        if len(rows) < page_size:
            break

        start += page_size

    return {
        row["word_text"].strip().lower()
        for row in all_rows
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
11. Use only common, modern, child-appropriate English vocabulary.
12. Do NOT generate abbreviations, acronyms, fillers/interjections, archaic words,
    dialect spellings, proper nouns, internet slang, or marginal dictionary forms.
13. Prefer everyday words a child is likely to hear, read, or use.
14. For Rung 0, generate ANY word that satisfies the Rung 0 linguistic
    criteria. Do not use a fixed vocabulary list. The word must be a common,
    modern, standalone English word suitable for a child learning to blend
    sounds. Reject abbreviations, fillers/interjections, archaic forms,
    proper names, slang, and marginal dictionary forms.

Existing words that must NOT be generated:
{existing}
"""


def _build_llm_prompt(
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
        existing=", ".join(
            sorted(existing_words, key=lambda w: (len(w), w))[:300]
        ),
    )

    if retry_note:
        prompt += (
            "\n\nAdditional correction instruction:\n"
            f"{retry_note}"
        )

    return prompt


def _parse_llm_words_response(raw_text: str):
    text = (raw_text or "").strip()

    print(
        f"[generation] LLM response received, chars={len(text)}"
    )

    if not text:
        raise ValueError("LLM returned an empty response")

    # Defensive cleanup if the model wraps JSON in Markdown.
    if text.startswith("```json"):
        text = text[len("```json"):].strip()
    elif text.startswith("```"):
        text = text[len("```"):].strip()

    if text.endswith("```"):
        text = text[:-3].strip()

    # If the model adds prose around JSON, extract the outermost JSON object.
    first = text.find("{")
    last = text.rfind("}")

    if first >= 0 and last > first:
        text = text[first:last + 1]

    try:
        parsed = json.loads(text)
    except json.JSONDecodeError as exc:
        print("[generation] Invalid JSON returned by LLM:")
        print(text[:1200])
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


def _call_llm_structured(
    rung_key,
    n,
    existing_words,
    valid_ipa,
    retry_note="",
):
    """
    Preferred path: Groq JSON mode.
    """
    prompt = _build_llm_prompt(
        rung_key,
        n,
        existing_words,
        valid_ipa,
        retry_note,
    )

    resp = llm_client.chat.completions.create(
        model=LLM_MODEL,
        max_completion_tokens=6000,
        reasoning_effort="low",
        include_reasoning=False,
        response_format={"type": "json_object"},
        messages=[
            {
                "role": "system",
                "content": (
                    "You generate structured phonics vocabulary. "
                    "Return exactly one valid JSON object with a top-level "
                    "'words' array. Do not use Markdown or explanations."
                ),
            },
            {
                "role": "user",
                "content": prompt,
            },
        ],
    )

    message = resp.choices[0].message
    content = message.content or ""

    if not content:
        finish_reason = getattr(resp.choices[0], "finish_reason", None)
        print(
            "[generation] Structured response had empty content; "
            f"finish_reason={finish_reason}"
        )

    return _parse_llm_words_response(content)


def _call_llm_plain_json(
    rung_key,
    n,
    existing_words,
    valid_ipa,
    retry_note="",
):
    """
    Fallback path: no provider-enforced response_format.
    The model is asked for JSON-only text and we parse it locally.
    This avoids Groq json_validate_failed errors from strict JSON mode.
    """
    prompt = _build_llm_prompt(
        rung_key,
        n,
        existing_words,
        valid_ipa,
        retry_note,
    )

    prompt += (
        "\n\nIMPORTANT OUTPUT FORMAT:\n"
        "Return ONLY raw JSON text. No Markdown, no code fences, no prose.\n"
        'The root object must be exactly: {"words": [...]}.\n'
        "Every requested word must be inside the words array."
    )

    resp = llm_client.chat.completions.create(
        model=LLM_MODEL,
        max_completion_tokens=6000,
        reasoning_effort="low",
        include_reasoning=False,
        messages=[
            {
                "role": "system",
                "content": (
                    "Return raw JSON only. "
                    "Do not use Markdown, code fences, commentary, "
                    "or any text before or after the JSON object."
                ),
            },
            {
                "role": "user",
                "content": prompt,
            },
        ],
    )

    message = resp.choices[0].message
    content = message.content or ""

    if not content:
        finish_reason = getattr(resp.choices[0], "finish_reason", None)
        print(
            "[generation] Plain JSON response had empty content; "
            f"finish_reason={finish_reason}"
        )

    return _parse_llm_words_response(content)


def _call_llm_safe(
    rung_key,
    n,
    existing_words,
    valid_ipa,
    retry_note="",
    max_fallback_retries: int = 2,
):
    """
    Robust generation strategy:
      1. Try Groq structured JSON once.
      2. If provider JSON validation or local parsing fails, switch to
         plain JSON-only generation and parse locally.
      3. Retry the fallback a small number of times.
      4. Rate limits stop cleanly instead of crashing the background task.
    """

    # First try provider-enforced JSON once.
    try:
        print("[generation] Trying structured JSON generation...")
        return _call_llm_structured(
            rung_key,
            n,
            existing_words,
            valid_ipa,
            retry_note,
        )

    except RateLimitError as exc:
        print(f"[generation] Groq rate limit reached: {exc}")
        print(
            "[generation] Generation paused safely. "
            "Retry after the Groq quota resets."
        )
        return []

    except (APIConnectionError, APITimeoutError) as exc:
        print(f"[generation] Groq connection error: {exc}")
        print(
            "[generation] Could not reach Groq. "
            "Generation stopped safely; check internet/DNS and retry."
        )
        return []

    except (BadRequestError, ValueError, json.JSONDecodeError) as exc:
        print(
            "[generation] Structured JSON generation failed: "
            f"{exc}"
        )
        print(
            "[generation] Switching to plain JSON fallback..."
        )

    # Fallback: no response_format, parse locally.
    for attempt in range(1, max_fallback_retries + 1):
        try:
            correction = retry_note

            if correction:
                correction += "\n"

            correction += (
                "Previous structured-output generation failed. "
                "Return one complete valid JSON object only."
            )

            print(
                f"[generation] Plain JSON fallback "
                f"{attempt}/{max_fallback_retries}..."
            )

            return _call_llm_plain_json(
                rung_key,
                n,
                existing_words,
                valid_ipa,
                correction,
            )

        except RateLimitError as exc:
            print(f"[generation] Groq rate limit reached: {exc}")
            print(
                "[generation] Generation paused safely. "
                "Retry after the Groq quota resets."
            )
            return []

        except (APIConnectionError, APITimeoutError) as exc:
            print(f"[generation] Groq connection error: {exc}")
            print(
                "[generation] Could not reach Groq. "
                "Generation stopped safely; check internet/DNS and retry."
            )
            return []

        except (BadRequestError, ValueError, json.JSONDecodeError) as exc:
            print(
                f"[generation] Plain JSON fallback failed "
                f"({attempt}/{max_fallback_retries}): {exc}"
            )

    print(
        "[generation] All LLM output strategies failed; "
        "returning no candidates so the top-up loop can end safely."
    )
    return []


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

    # Lexical quality: a technically valid dictionary form is not necessarily
    # appropriate child-facing phonics content.
    if word:
        if not re.fullmatch(r"[a-z]+", word):
            errors.append("word_text must contain lowercase letters only")

        if word in BLOCKED_CHILD_VOCAB:
            errors.append("not suitable as child-facing vocabulary")

        if not _is_basic_child_vocabulary_shape(word):
            errors.append("word does not satisfy basic child-vocabulary shape")

        # Reject extremely short non-words/marginal forms.
        if len(word) == 1:
            errors.append("single-letter item is not valid vocabulary")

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

        # Normalize the IPA script-g glyph when the phoneme table stores plain g.
        if ipa_symbol == "ɡ" and "g" in valid_ipa:
            ipa_symbol = "g"
            phoneme["ipa_symbol"] = "g"

        if ipa_symbol == "ɹ" and "r" in valid_ipa:
            ipa_symbol = "r"
            phoneme["ipa_symbol"] = "r"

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

    # Deterministic linguistic rung validation.
    syllables = int(candidate.get("syllable_count") or 1)
    digraph = _has_common_digraph(word) if word else False
    cluster = _max_consonant_cluster(word) if word else 0
    phoneme_count = len(phonemes)

    if rung_key == 0:
        if syllables != 1:
            errors.append("R0 requires exactly 1 syllable")
        if phoneme_count != 2:
            errors.append("R0 requires exactly 2 phonemes")
        if not (2 <= len(word) <= 4):
            errors.append("R0 requires a 2-4 letter word")
        if cluster > 1:
            errors.append("R0 does not allow consonant clusters")

    elif rung_key == 1:
        if syllables != 1:
            errors.append("R1 requires exactly 1 syllable")
        if phoneme_count != 3:
            errors.append("R1 requires exactly 3 phonemes")
        if digraph:
            errors.append("R1 does not allow digraph spellings")
        if cluster > 1:
            errors.append("R1 does not allow consonant clusters")

    elif rung_key == 2:
        if syllables != 1:
            errors.append("R2 should be single-syllable")
        if phoneme_count < 3 or phoneme_count > 5:
            errors.append("R2 requires roughly 3-5 phonemes")
        if not (digraph or cluster >= 2 or phoneme_count >= 4):
            errors.append("R2 requires a blend, digraph, or added phoneme complexity")

    elif rung_key == 3:
        if not (syllables >= 2 or phoneme_count >= 5 or cluster >= 3):
            errors.append("R3 requires multi-syllable or higher cluster/phoneme complexity")

    elif rung_key == 4:
        if not (syllables >= 3 or phoneme_count >= 7):
            errors.append("R4 requires the highest phonological complexity")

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

    # Sound Smash builds tiles from grapheme_text, so on the regular
    # (decodable) rungs the pieces must join to exactly the word. R3/R4 may
    # legitimately contain silent or merged letters, so they are exempt.
    if rung_key <= 2 and word and phonemes:
        joined = "".join(
            str(p.get("grapheme_text") or "").strip().lower()
            for p in phonemes
            if isinstance(p, dict)
        )
        if joined != word:
            errors.append(f"graphemes '{joined}' do not spell '{word}'")

    return errors


def generate_rung_batch(
    rung_key: int,
    n: int = 10,
    max_retries: int = 2,
    max_rounds: int = 5,
):
    if rung_key not in RUNG_SPECS:
        raise ValueError(
            f"Invalid rung key {rung_key}. Expected 0-4."
        )

    print(
        f"[generation] Starting batch: "
        f"rung={rung_key}, target_valid={n}"
    )

    valid_ipa = fetch_valid_ipa_symbols()
    existing = fetch_existing_word_texts()

    print(
        f"[generation] Loaded {len(valid_ipa)} IPA symbols "
        f"and {len(existing)} existing words"
    )

    approved = []
    rejected = []
    round_no = 0

    while len(approved) < n and round_no < max_rounds:
        round_no += 1
        missing = n - len(approved)

        print(
            f"[generation] Top-up round {round_no}/{max_rounds}: "
            f"need {missing} more valid word(s)"
        )

        # Generate in small chunks. All rungs use linguistic criteria;
        # R0 is not restricted to a hard-coded vocabulary list.
        request_size = min(missing, 5)

        print(
            f"[generation] Requesting {request_size} candidate(s) "
            f"from LLM this round"
        )

        candidates = _call_llm_safe(
            rung_key,
            request_size,
            existing,
            valid_ipa,
        )

        print(
            f"[generation] LLM returned "
            f"{len(candidates)} candidate(s) in round {round_no}"
        )

        if not candidates:
            print(
                "[generation] No candidates returned in this round; "
                "ending this batch safely instead of repeating a failing call."
            )
            break

        for candidate in candidates:
            if len(approved) >= n:
                break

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
                    "Generate exactly ONE NEW corrected replacement that is "
                    "not in the existing-word list and follows the rung "
                    "specification exactly. "
                )

                retry_note += (
                    "Return a DIFFERENT common, modern, child-appropriate word "
                    "that satisfies the same linguistic rung criteria. "
                    "Return it inside the same top-level JSON object with a "
                    "'words' array containing exactly one item."
                )

                fixed = _call_llm_safe(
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
                continue

            approved.append(candidate)
            existing.add(
                candidate["word_text"].strip().lower()
            )

            print(
                "[generation] Candidate validated: "
                f"{candidate['word_text']} "
                f"({len(approved)}/{n} valid)"
            )

        if len(approved) < n:
            print(
                f"[generation] Round {round_no} complete: "
                f"{len(approved)}/{n} valid; "
                f"{n - len(approved)} still missing"
            )

    missing_final = n - len(approved)

    if missing_final == 0:
        print(
            f"[generation] Validation complete: "
            f"target filled with {len(approved)}/{n} valid word(s)"
        )
    else:
        print(
            f"[generation] Validation exhausted after {max_rounds} round(s): "
            f"approved={len(approved)}, requested={n}, "
            f"still_missing={missing_final}, rejected={len(rejected)}"
        )

    return approved, rejected


def _clean_word_text(value: str | None) -> str:
    return re.sub(r"[^a-z]", "", (value or "").strip().lower())


def _normalize_ipa_text(value: str | None) -> str:
    text = (value or "").strip().strip("/")
    text = text.replace("ɡ", "g")
    # Ignore stress, syllable separators, spaces and length marks for tokenisation.
    for marker in ("ˈ", "ˌ", ".", " ", ":", "ː"):
        text = text.replace(marker, "")
    return text


def _tokenize_ipa(ipa_text: str | None, valid_ipa: set[str]) -> list[str] | None:
    """
    Tokenise an existing word's IPA transcription using the app's own phoneme
    inventory. Longest-match-first lets multi-character symbols such as tʃ
    and dʒ remain single phonemes.
    """
    text = _normalize_ipa_text(ipa_text)
    if not text:
        return None

    symbols = {
        (s or "").strip("/")
        for s in valid_ipa
        if s
    }
    if "g" in symbols:
        text = text.replace("ɡ", "g")

    ordered = sorted(symbols, key=len, reverse=True)
    result = []
    i = 0

    while i < len(text):
        match = None
        for symbol in ordered:
            if symbol and text.startswith(symbol, i):
                match = symbol
                break

        if match is None:
            # Unknown symbol means we cannot safely classify this existing word.
            return None

        result.append(match)
        i += len(match)

    return result


_COMMON_DIGRAPHS = (
    "ch", "sh", "th", "wh", "ph", "ng", "ck", "qu",
    "ee", "ea", "ai", "ay", "oa", "oo", "ou", "ow",
    "oi", "oy", "ar", "er", "ir", "or", "ur",
)

_VOWELS = set("aeiouy")


def _has_common_digraph(word: str) -> bool:
    return any(pair in word for pair in _COMMON_DIGRAPHS)


def _max_consonant_cluster(word: str) -> int:
    best = current = 0
    for ch in word:
        if ch.isalpha() and ch not in _VOWELS:
            current += 1
            best = max(best, current)
        else:
            current = 0
    return best


def classify_sound_smash_rung(
    *,
    word_text: str,
    ipa_transcription: str | None,
    syllable_count: int | None,
    valid_ipa: set[str],
) -> int | None:
    """
    Classify existing approved vocabulary by linguistic complexity rather
    than Elo. The rules are intentionally deterministic so the pool checker,
    generator specification and supervisor demo all describe the same system.

    R0: very simple 2-phoneme, 1-syllable words.
    R1: simple regular 3-phoneme CVC words.
    R2: single-syllable words with a blend/digraph or 4 phonemes.
    R3: more complex clusters / 5-6 phonemes / 2-syllable words.
    R4: longest/heaviest items: 7+ phonemes or 3+ syllables.
    """
    word = _clean_word_text(word_text)
    if not word or not word.isalpha():
        return None

    tokens = _tokenize_ipa(ipa_transcription, valid_ipa)
    if not tokens:
        return None

    phoneme_count = len(tokens)
    syllables = int(syllable_count or 1)
    digraph = _has_common_digraph(word)
    cluster = _max_consonant_cluster(word)

    # Hardest categories first, so each word belongs to only one rung.
    if syllables >= 3 or phoneme_count >= 7:
        return 4

    if (
        syllables >= 2
        or phoneme_count >= 5
        or cluster >= 3
    ):
        return 3

    if syllables == 1 and (
        phoneme_count == 4
        or digraph
        or cluster >= 2
    ):
        return 2

    # Restrict R1 to simple 3-letter / 3-phoneme regular CVC-like forms.
    if (
        syllables == 1
        and phoneme_count == 3
        and len(word) == 3
        and not digraph
        and cluster < 2
    ):
        return 1

    if (
        syllables == 1
        and phoneme_count == 2
        and 2 <= len(word) <= 4
        and cluster <= 1
        and _is_basic_child_vocabulary_shape(word)
        and word not in BLOCKED_CHILD_VOCAB
    ):
        return 0

    return None


def _fetch_all_activity_word_ids(activity_id: str) -> set[str]:
    result = set()
    page_size = 1000
    start = 0

    while True:
        response = (
            supabase.table("activity_words")
            .select("word_id")
            .eq("activity_id", activity_id)
            .range(start, start + page_size - 1)
            .execute()
        )
        rows = getattr(response, "data", None) or []

        for row in rows:
            if row.get("word_id"):
                result.add(row["word_id"])

        if len(rows) < page_size:
            break

        start += page_size

    return result


def _fetch_approved_words_for_rung(rung_key: int) -> list[dict]:
    """
    Find globally approved real-word vocabulary suitable for this Sound Smash
    rung using phonological/orthographic complexity instead of elo_difficulty.
    """
    valid_ipa = fetch_valid_ipa_symbols()
    rows_out = []
    page_size = 1000
    start = 0

    scanned = 0
    unclassifiable = 0

    while True:
        response = (
            supabase.table("words")
            .select(
                "id,word_text,ipa_transcription,syllable_count,"
                "is_real_word,content_type,status"
            )
            .eq("status", "approved")
            .eq("is_real_word", True)
            .range(start, start + page_size - 1)
            .execute()
        )

        rows = getattr(response, "data", None) or []

        for row in rows:
            scanned += 1

            # Sound Smash consumes individual vocabulary words, not sentences.
            content_type = (row.get("content_type") or "word").lower()
            if content_type != "word":
                continue

            classified = classify_sound_smash_rung(
                word_text=row.get("word_text") or "",
                ipa_transcription=row.get("ipa_transcription"),
                syllable_count=row.get("syllable_count"),
                valid_ipa=valid_ipa,
            )

            if classified is None:
                unclassifiable += 1
                continue

            if classified == rung_key:
                rows_out.append(row)

        if len(rows) < page_size:
            break

        start += page_size

    print(
        f"[generation] Linguistic scan for R{rung_key}: "
        f"scanned={scanned}, suitable={len(rows_out)}, "
        f"unclassifiable={unclassifiable}"
    )

    return rows_out


def _count_pending_drafts(activity_id: str, rung_key: int) -> int:
    """Draft words for this pool already waiting for admin review."""
    try:
        resp = (
            supabase.table("word_generation_log")
            .select("id", count="exact")
            .eq("status", "draft")
            .eq("activity_id", activity_id)
            .eq("target_rung", rung_key)
            .execute()
        )
        return int(getattr(resp, "count", None) or len(getattr(resp, "data", None) or []))
    except Exception as exc:
        print(f"[generation] Could not count pending drafts: {exc}")
        return 0


def ensure_activity_rung_pool(
    *,
    activity_id: str,
    rung_key: int,
    visible_level_number: int,
    target_pool_size: int = 30,
):
    """
    Reuse suitable APPROVED words already present in the global words table
    before asking the LLM to generate anything.

    IMPORTANT: suitability is determined by Sound Smash linguistic complexity
    (phoneme count, syllables, digraphs and consonant clusters), not Elo.
    """
    if rung_key not in RUNG_SPECS:
        raise ValueError(f"Invalid rung key: {rung_key}")

    linked_ids = _fetch_all_activity_word_ids(activity_id)
    suitable_global = _fetch_approved_words_for_rung(rung_key)

    suitable_linked = [
        row for row in suitable_global
        if row.get("id") in linked_ids
    ]
    linked_before = len(suitable_linked)

    print(
        f"[generation] R{rung_key} linguistic pool check: "
        f"{linked_before}/{target_pool_size} suitable approved word(s) "
        f"already linked to Sound Smash."
    )

    if linked_before >= target_pool_size:
        return {
            "linked_before": linked_before,
            "reused": 0,
            "linked_after": linked_before,
            "missing": 0,
            "suitable_global": len(suitable_global),
        }

    skill_tag = _authoritative_skill_for_activity(activity_id)
    reusable = [
        row for row in suitable_global
        if row.get("id") not in linked_ids
    ]

    print(
        f"[generation] R{rung_key}: "
        f"{len(reusable)} suitable approved global word(s) available for reuse."
    )

    need_to_link = target_pool_size - linked_before
    reused = 0

    for row in reusable[:need_to_link]:
        try:
            supabase.table("activity_words").insert({
                "activity_id": activity_id,
                "level_number": int(visible_level_number),
                "word_id": row["id"],
                "skill_tag": skill_tag,
                "position": None,
            }).execute()

            linked_ids.add(row["id"])
            reused += 1

            print(
                f"[generation] Reused existing approved word "
                f"'{row.get('word_text')}' for R{rung_key} "
                f"({linked_before + reused}/{target_pool_size})."
            )
        except Exception as exc:
            print(
                f"[generation] Could not link existing word "
                f"'{row.get('word_text')}': {exc}"
            )

    linked_after = linked_before + reused
    # Drafts already queued for review will fill part of the gap once
    # approved, so do not generate them a second time.
    pending_drafts = _count_pending_drafts(activity_id, rung_key)
    missing = max(0, target_pool_size - linked_after - pending_drafts)

    print(
        f"[generation] R{rung_key} pool after reuse: "
        f"{linked_after}/{target_pool_size}; still missing={missing}."
    )

    return {
        "linked_before": linked_before,
        "reused": reused,
        "linked_after": linked_after,
        "missing": missing,
        "pending_drafts": pending_drafts,
        "suitable_global": len(suitable_global),
    }

async def stage_candidates(
    approved,
    rejected,
    rung_key: int,
    activity_id: str,
    visible_level_number: int,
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
        word_id = None

        unknown = [
            p.get("ipa_symbol")
            for p in candidate.get("phonemes", [])
            if p.get("ipa_symbol") not in phoneme_id_by_symbol
        ]
        if unknown:
            print(
                f"[generation] Skipping '{word_text}': phoneme(s) {unknown} "
                "are not in the phonemes table."
            )
            continue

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
                        "target_rung": rung_key,
                        "target_visible_level": visible_level_number,
                        "activity_id": activity_id,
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
            # Do not leave an orphan draft (no log row => it could never be
            # approved or rejected from the admin tab).
            if word_id:
                try:
                    supabase.table("word_phonemes").delete().eq("word_id", word_id).execute()
                    supabase.table("words").delete().eq("id", word_id).execute()
                    if word_id in staged_word_ids:
                        staged_word_ids.remove(word_id)
                except Exception as cleanup_exc:
                    print(f"[generation] Cleanup of '{word_text}' failed: {cleanup_exc}")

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
                        "target_rung": rung_key,
                        "target_visible_level": visible_level_number,
                        "activity_id": activity_id,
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


def _authoritative_skill_for_activity(activity_id: str) -> str | None:
    activity_response = (
        supabase.table("activities")
        .select("code")
        .eq("id", activity_id)
        .limit(1)
        .execute()
    )
    activity_rows = getattr(activity_response, "data", None) or []
    activity = activity_rows[0] if activity_rows else None
    if not activity:
        return None

    code = activity.get("code")
    mapping = (
        supabase.table("skill_activity_map")
        .select("tag,priority,min_level")
        .eq("activity_code", code)
        .order("priority")
        .order("min_level")
        .limit(1)
        .execute()
        .data
    )
    return mapping[0]["tag"] if mapping else None


def approve_word(
    word_id: str,
    fallback_activity_id: str | None = None,
    fallback_level_number: int | None = None,
):
    """
    Approve a generated draft robustly.

    New drafts obtain activity/rung context from word_generation_log.
    Older/legacy drafts may not have those fields, so optional request
    context is accepted and Sound Smash is used as the final activity
    fallback because this generator currently supports Sound Smash only.
    """
    log_response = (
        supabase.table("word_generation_log")
        .select(
            "activity_id,target_rung,target_visible_level,"
            "target_level_number,status,payload"
        )
        .eq("word_id", word_id)
        .limit(1)
        .execute()
    )
    log_rows = getattr(log_response, "data", None) or []
    log = log_rows[0] if log_rows else None

    if not log:
        raise ValueError("Generation log not found for word")

    if log.get("status") != "draft":
        raise ValueError("Only draft generated words can be approved")

    activity_id = log.get("activity_id") or fallback_activity_id

    # Legacy rows created before activity context was stored.
    if not activity_id:
        activity_response = (
            supabase.table("activities")
            .select("id")
            .eq("code", "sound_smash")
            .limit(1)
            .execute()
        )
        activity_rows = getattr(activity_response, "data", None) or []
        if activity_rows:
            activity_id = activity_rows[0]["id"]

    if not activity_id:
        raise ValueError(
            "Generated word is missing activity context and "
            "Sound Smash activity could not be resolved"
        )

    rung_value = log.get("target_rung")
    if rung_value is None:
        rung_value = log.get("target_level_number")

    try:
        rung = int(rung_value if rung_value is not None else 0)
    except (TypeError, ValueError):
        rung = 0

    visible_level = log.get("target_visible_level")

    try:
        visible_level = (
            int(visible_level)
            if visible_level is not None
            else None
        )
    except (TypeError, ValueError):
        visible_level = None

    if visible_level is None or visible_level <= 0:
        if fallback_level_number is not None:
            try:
                visible_level = int(fallback_level_number)
            except (TypeError, ValueError):
                visible_level = None

    if visible_level is None or visible_level <= 0:
        visible_level = (
            1 if rung <= 1
            else (2 if rung == 2 else 3)
        )

    from services import content_generation as cg  # lazy: avoids a cycle

    payload = log.get("payload") or {}
    skill_tag = cg.skill_override(payload) or _authoritative_skill_for_activity(activity_id)

    # Link first, but only if this activity-word relationship is not
    # already present. This makes approval safe to retry.
    existing_link_response = (
        supabase.table("activity_words")
        .select("id,word_id")
        .eq("activity_id", activity_id)
        .eq("word_id", word_id)
        .limit(1)
        .execute()
    )
    existing_links = (
        getattr(existing_link_response, "data", None) or []
    )

    if not existing_links:
        inserted = (
            supabase.table("activity_words")
            .insert({
                "activity_id": activity_id,
                "level_number": int(visible_level),
                "word_id": word_id,
                "skill_tag": skill_tag,
                "position": None,
                **cg.link_fields(payload),
            })
            .execute()
        )
        activity_word_id = (inserted.data or [{}])[0].get("id")
    else:
        activity_word_id = existing_links[0].get("id")

    # Cloze options / the blank word's own row go live with the sentence.
    cg.after_link(payload, activity_word_id)

    (
        supabase.table("words")
        .update({"status": "approved"})
        .eq("id", word_id)
        .execute()
    )

    # Backfill missing legacy context while marking the log approved.
    (
        supabase.table("word_generation_log")
        .update({
            "status": "approved",
            "activity_id": activity_id,
            "target_rung": rung,
            "target_visible_level": int(visible_level),
            "reviewed_at": datetime.now(timezone.utc).isoformat(),
        })
        .eq("word_id", word_id)
        .execute()
    )

    print(
        f"[generation] Approved '{word_id}' "
        f"for activity={activity_id}, R{rung}, "
        f"visible_level={visible_level}"
    )


def reject_word(
    word_id: str,
    reason: str = "",
):
    try:
        from services import content_generation as cg
        log_rows = (
            supabase.table("word_generation_log").select("payload")
            .eq("word_id", word_id).limit(1).execute().data
        ) or []
        cg.on_reject((log_rows[0] if log_rows else {}).get("payload"))
    except Exception as exc:
        print(f"[generation] reject cleanup skipped: {exc}")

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