"""
RAN (Rapid Automatized Naming) Assessment API
Wraps OpenAI Whisper (via Groq) + full analysis logic from whisper_ran_dyslexia.ipynb
Deploy to Render.com (free tier) — set GROQ_API_KEY as environment variable.
"""

import os
import json
import statistics
import subprocess
import tempfile
from pathlib import Path

from fastapi import FastAPI, File, Form, UploadFile, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from groq import Groq
from dotenv import load_dotenv
import shutil

# Load environment variables from .env
load_dotenv()

# ─── App ──────────────────────────────────────────────────────────────────────

app = FastAPI(
    title="Dyssist RAN API",
    description="RAN assessment backend using Groq Whisper large-v3",
    version="2.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

# ─── Groq client ──────────────────────────────────────────────────────────────

_groq_client: Groq | None = None

def get_groq() -> Groq:
    global _groq_client
    if _groq_client is None:
        api_key = os.environ.get("GROQ_API_KEY")
        if not api_key:
            raise RuntimeError("GROQ_API_KEY environment variable is not set")
        _groq_client = Groq(api_key=api_key)
    return _groq_client


# ─── RAN Configuration ────────────────────────────────────────────────────────

CATEGORY_POOLS: dict[str, list[str]] = {
    "colors":  ["red", "blue", "green", "yellow"],
    "animals": ["cat", "dog", "bird", "fish", "horse"],
    "shapes":  ["circle", "square", "triangle", "star", "diamond"],
}

# Whisper prompt hints per category
CATEGORY_PROMPTS: dict[str, str] = {
    "colors":  "The speaker says color names one by one: red, blue, green, yellow.",
    "animals": "The speaker says animal names one by one: cat, dog, bird, fish, horse.",
    "shapes":  "The speaker says shape names one by one: circle, square, triangle, star, diamond.",
}

# Phonetic aliases per category → canonical item (None = filler/disfluency)
ITEM_ALIASES: dict[str, dict[str, str | None]] = {
    "colors": {
        # BLUE
        "blue":"blue","blew":"blue","bloo":"blue","bluu":"blue","blu":"blue",
        "blou":"blue","blo":"blue","lu":"blue","loo":"blue","lue":"blue",
        "blooey":"blue","blye":"blue",
        # RED
        "red":"red","reed":"red","read":"red","rad":"red","rid":"red",
        "redd":"red","ret":"red","rred":"red",
        # GREEN
        "green":"green","gren":"green","gween":"green","grean":"green",
        "greeen":"green","grene":"green","grin":"green","geen":"green",
        "reen":"green","greet":"green","grain":"green","grn":"green",
        "greene":"green","gree":"green","leen":"green",
        # YELLOW
        "yellow":"yellow","yelo":"yellow","yedow":"yellow","yello":"yellow",
        "yelow":"yellow","yelloo":"yellow","yeloo":"yellow","yeloe":"yellow",
        "yell":"yellow","yallow":"yellow","jello":"yellow","yew":"yellow",
        # FILLERS
        "uh":None,"um":None,"ah":None,"er":None,"hmm":None,
    },
    "animals": {
        # CAT
        "cat":"cat","kat":"cat","catt":"cat","katt":"cat","caat":"cat",
        # DOG
        "dog":"dog","dawg":"dog","dogg":"dog","ddog":"dog","dag":"dog",
        # BIRD
        "bird":"bird","burd":"bird","byrd":"bird","birdd":"bird","berd":"bird",
        "brid":"bird",
        # FISH
        "fish":"fish","fisch":"fish","fiss":"fish","fishy":"fish","phish":"fish",
        # HORSE
        "horse":"horse","hourse":"horse","horss":"horse","hors":"horse",
        "hoarse":"horse","hose":"horse",
        # FILLERS
        "uh":None,"um":None,"ah":None,"er":None,"hmm":None,
    },
    "shapes": {
        # CIRCLE
        "circle":"circle","circl":"circle","sircle":"circle","cercle":"circle",
        "sircle":"circle","circul":"circle","cirkle":"circle",
        # SQUARE
        "square":"square","sqare":"square","squere":"square","squair":"square",
        "squar":"square","squaer":"square",
        # TRIANGLE
        "triangle":"triangle","triangl":"triangle","trangle":"triangle",
        "triange":"triangle","triangel":"triangle","triangule":"triangle",
        "trinagle":"triangle",
        # STAR
        "star":"star","starr":"star","ster":"star","staar":"star",
        # DIAMOND
        "diamond":"diamond","dimond":"diamond","diamend":"diamond",
        "dymond":"diamond","diamand":"diamond","dimand":"diamond",
        # FILLERS
        "uh":None,"um":None,"ah":None,"er":None,"hmm":None,
    },
}

# Age norms: age → (mean_seconds, std_dev) for 5-item sequence
# Derived from Denckla & Rudel (1976) + Wolf (1986)
AGE_NORMS: dict[int, tuple[float, float]] = {
    6:  (12.0, 2.5),
    7:  (10.5, 2.2),
    8:  ( 9.0, 2.0),
    9:  ( 8.0, 1.8),
    10: ( 7.5, 1.6),
    11: ( 7.0, 1.5),
    12: ( 6.5, 1.4),
    13: ( 6.0, 1.3),
    14: ( 5.8, 1.2),
}

HESITATION_MULTIPLIER  = 2.0   # pause > 2× student's own mean → hesitation
ABSOLUTE_HESITATION_S  = 1.5   # also flag if pause > 1.5 s regardless


# ─── Helper functions ─────────────────────────────────────────────────────────

def map_item(word: str, category: str) -> str | None:
    """
    Return canonical item string for the given category, or None for fillers.
    Falls back to substring matching when the word isn't in the alias table.
    """
    aliases = ITEM_ALIASES.get(category, {})
    valid   = set(CATEGORY_POOLS.get(category, []))

    w = word.lower().strip().strip(".,!?-'\"")

    if w in aliases:
        return aliases[w]

    # Substring / partial match fallback
    for item in valid:
        if item in w or w in item:
            return item

    return None


def get_age_norm(age: int) -> tuple[float, float]:
    keys    = sorted(AGE_NORMS.keys())
    closest = min(keys, key=lambda k: abs(k - age))
    return AGE_NORMS[closest]


def convert_to_wav(input_path: str, output_path: str) -> str:
    if not shutil.which("ffmpeg"):
        print("WARNING: ffmpeg not found. Using original file.")
        return input_path
    try:
        subprocess.run(
            ["ffmpeg", "-y", "-i", input_path,
             "-ar", "16000", "-ac", "1", output_path],
            capture_output=True,
            check=True,
        )
        return output_path
    except (subprocess.CalledProcessError, FileNotFoundError) as e:
        print(f"WARNING: ffmpeg conversion failed ({e}). Using original file.")
        return input_path


# ─── Core analysis logic ──────────────────────────────────────────────────────

def analyse_ran(
    audio_path:   str,
    category:     str,
    target_items: list[str],
    student_age:  int,
) -> dict:
    """
    Full RAN pipeline for any supported category (colors / animals / shapes).
    """

    valid_items = set(CATEGORY_POOLS.get(category, []))
    groq        = get_groq()

    # ── 1. Transcribe ──────────────────────────────────────────────────────────
    prompt = CATEGORY_PROMPTS.get(category, "The speaker names items one by one.")
    with open(audio_path, "rb") as f:
        transcription = groq.audio.transcriptions.create(
            model="whisper-large-v3",
            file=f,
            response_format="verbose_json",
            timestamp_granularities=["word"],
            language="en",
            prompt=prompt,
        )

    raw_text  = transcription.text.strip().lower()
    all_words = [
        {
            "word":  w["word"].strip(),
            "start": float(w["start"]),
            "end":   float(w["end"]),
        }
        for w in transcription.words
    ]

    # ── 2. Extract item sequence with timing ───────────────────────────────────
    spoken_items: list[dict] = []
    for w in all_words:
        c = map_item(w["word"], category)
        if c is not None:                        # None = filler, skip
            spoken_items.append({
                "item":     c,
                "start":    w["start"],
                "end":      w["end"],
                "raw_word": w["word"],
            })
        if len(spoken_items) == 5:
            break

    # Fallback — no word timestamps
    if not spoken_items:
        for word in raw_text.split():
            c = map_item(word, category)
            if c is not None:
                spoken_items.append({
                    "item":     c,
                    "start":    None,
                    "end":      None,
                    "raw_word": word,
                })
            if len(spoken_items) == 5:
                break

    spoken_colors = [it["item"] for it in spoken_items]   # kept for compat

    # ── 3. Per-item timing ────────────────────────────────────────────────────
    audio_start = (
        spoken_items[0]["start"]
        if spoken_items and spoken_items[0]["start"] is not None
        else 0.0
    )

    for i, item in enumerate(spoken_items):
        if item["start"] is not None:
            item["articulation_time"] = round(item["end"] - item["start"], 3)
            item["pause_before"] = round(
                item["start"] - audio_start if i == 0
                else item["start"] - (spoken_items[i - 1]["end"] or 0.0),
                3,
            )
        else:
            item["articulation_time"] = None
            item["pause_before"]      = None

    naming_time = (
        round(spoken_items[-1]["end"] - spoken_items[0]["start"], 2)
        if spoken_items
           and spoken_items[0]["start"] is not None
           and spoken_items[-1]["end"]  is not None
        else None
    )

    # ── 4. Accuracy + error classification ────────────────────────────────────
    item_results: list[dict] = []
    accuracy_count = 0

    for i in range(5):
        expected = target_items[i]
        spoken   = spoken_colors[i] if i < len(spoken_colors) else "nothing"
        timing   = spoken_items[i]  if i < len(spoken_items)  else {}
        correct  = expected == spoken
        if correct:
            accuracy_count += 1

        if correct:
            error_type = "correct"
        elif spoken == "nothing":
            error_type = "omission"
        elif spoken in valid_items:
            prev = spoken_colors[i - 1] if i > 0 else None
            error_type = "perseveration" if spoken == prev else "substitution"
        else:
            error_type = "intrusion"

        item_results.append({
            "position":        i + 1,
            "expected":        expected,
            "spoken":          spoken,
            "raw_word":        timing.get("raw_word", ""),
            "correct":         correct,
            "error_type":      error_type,
            "articulation_ms": (
                round(timing["articulation_time"] * 1000)
                if timing.get("articulation_time") else None
            ),
            "pause_before_ms": (
                round(timing["pause_before"] * 1000)
                if timing.get("pause_before") is not None else None
            ),
        })

    # ── 5. Hesitation detection ───────────────────────────────────────────────
    pauses = [r["pause_before_ms"] for r in item_results
              if r["pause_before_ms"] is not None]

    if len(pauses) >= 2:
        mean_pause_ms        = statistics.mean(pauses)
        hesitation_threshold = max(
            mean_pause_ms * HESITATION_MULTIPLIER,
            ABSOLUTE_HESITATION_S * 1000,
        )
    else:
        mean_pause_ms        = None
        hesitation_threshold = ABSOLUTE_HESITATION_S * 1000

    hesitation_count = 0
    for r in item_results:
        flagged = (
            r["pause_before_ms"] is not None
            and r["pause_before_ms"] > hesitation_threshold
        )
        r["hesitation"] = flagged
        if flagged:
            hesitation_count += 1

    # ── 6. Error type summary ─────────────────────────────────────────────────
    error_types = {"substitution": 0, "omission": 0,
                   "intrusion": 0, "perseveration": 0}
    for r in item_results:
        if r["error_type"] in error_types:
            error_types[r["error_type"]] += 1

    # ── 7. Age-norm comparison ────────────────────────────────────────────────
    norm_mean, norm_sd = get_age_norm(student_age)
    if naming_time is not None:
        z_score    = round((naming_time - norm_mean) / norm_sd, 2)
        norm_lower = round(norm_mean - norm_sd, 1)
        norm_upper = round(norm_mean + norm_sd, 1)
        if z_score <= 1.0:
            norm_status = "Within normal range"
            norm_color  = "#27ae60"
        elif z_score <= 1.5:
            norm_status = "Borderline — slightly slow"
            norm_color  = "#e67e22"
        else:
            norm_status = "Below norm — flag for review"
            norm_color  = "#e74c3c"
    else:
        z_score    = None
        norm_lower = None
        norm_upper = None
        norm_status = "Timing unavailable"
        norm_color  = "#888888"

    # ── 8. Composite RAN Risk Score (0–100) ───────────────────────────────────
    accuracy_pts = accuracy_count * 8
    speed_pts = (
        30 if z_score is not None and z_score <= 1.0
        else 15 if z_score is not None and z_score <= 1.5
        else 0
    )
    hesit_pts  = max(0, 15 - hesitation_count * 5)
    severe_err = error_types["perseveration"] + error_types["omission"]
    error_pts  = max(0, 15 - severe_err * 5)
    ran_score  = accuracy_pts + speed_pts + hesit_pts + error_pts

    if ran_score >= 75:
        risk_level = "Low Risk"
        risk_color = "#27ae60"
    elif ran_score >= 50:
        risk_level = "Moderate Risk"
        risk_color = "#e67e22"
    else:
        risk_level = "High Risk"
        risk_color = "#e74c3c"

    # ── 9. Timing summary ─────────────────────────────────────────────────────
    artic_times   = [r["articulation_ms"] for r in item_results
                     if r["articulation_ms"] is not None]
    mean_artic_ms = round(statistics.mean(artic_times)) if artic_times else None

    return {
        # Raw transcript
        "raw_transcription": raw_text,
        # Category (new)
        "category":          category,
        # Spoken sequence — new keys + legacy keys for old clients
        "spoken_items":      spoken_colors,   # new
        "spoken_colors":     spoken_colors,   # legacy fallback
        "target_items":      target_items,    # new
        "target_colors":     target_items,    # legacy fallback
        # Timing
        "naming_time_s":     naming_time,
        "mean_pause_ms":     round(mean_pause_ms) if mean_pause_ms else None,
        "mean_artic_ms":     mean_artic_ms,
        "hesitation_threshold_ms": round(hesitation_threshold),
        # Per-item
        "item_results":      item_results,
        # Summary
        "accuracy_count":    accuracy_count,
        "hesitation_count":  hesitation_count,
        "error_types":       error_types,
        # Age norms
        "student_age":       student_age,
        "norm_mean_s":       norm_mean,
        "norm_lower_s":      norm_lower,
        "norm_upper_s":      norm_upper,
        "z_score":           z_score,
        "norm_status":       norm_status,
        "norm_color":        norm_color,
        # Score
        "accuracy_pts":      accuracy_pts,
        "speed_pts":         speed_pts,
        "hesit_pts":         hesit_pts,
        "error_pts":         error_pts,
        "ran_score":         ran_score,
        "risk_level":        risk_level,
        "risk_color":        risk_color,
    }


# ─── Routes ───────────────────────────────────────────────────────────────────

@app.get("/health")
def health():
    return {"status": "ok", "service": "dyssist-ran-api"}


@app.post("/analyze-ran")
async def analyze_ran_endpoint(
    audio:        UploadFile = File(...),
    category:     str        = Form("colors"),   # ← NEW (default keeps old clients working)
    target_items: str        = Form(None),        # ← NEW key
    target_colors: str       = Form(None),        # ← legacy key still accepted
    student_age:  int        = Form(9),
):
    """
    Analyze a RAN audio recording.

    - **audio**: audio file (wav, m4a, mp3, ogg, webm)
    - **category**: 'colors' | 'animals' | 'shapes'
    - **target_items**: JSON array of 5 item strings shown to the student
    - **target_colors**: legacy alias for target_items (still accepted)
    - **student_age**: student's age in years
    """

    # Accept either target_items (new) or target_colors (legacy)
    raw_items = target_items or target_colors
    if not raw_items:
        raise HTTPException(
            status_code=422,
            detail="Provide target_items (or legacy target_colors) as a JSON array of 5 strings.",
        )

    # Validate category
    if category not in CATEGORY_POOLS:
        raise HTTPException(
            status_code=422,
            detail=f"category must be one of: {list(CATEGORY_POOLS.keys())}",
        )

    valid_pool = set(CATEGORY_POOLS[category])

    # Parse and validate items
    try:
        items: list[str] = json.loads(raw_items)
        if len(items) != 5 or not all(it in valid_pool for it in items):
            raise ValueError()
    except Exception:
        raise HTTPException(
            status_code=422,
            detail=f"target_items must be a JSON array of exactly 5 items "
                   f"from {sorted(valid_pool)} for category '{category}'.",
        )

    if student_age < 5 or student_age > 18:
        raise HTTPException(status_code=422,
                            detail="student_age must be between 5 and 18")

    # Save uploaded audio
    suffix = Path(audio.filename or "audio.wav").suffix or ".wav"
    with tempfile.NamedTemporaryFile(suffix=suffix, delete=False) as tmp_in:
        tmp_in.write(await audio.read())
        tmp_in_path = tmp_in.name

    print(f"--> Received audio ({category}): {os.path.getsize(tmp_in_path)} bytes")
    wav_path = tmp_in_path.replace(suffix, ".wav")

    try:
        final_audio_path = convert_to_wav(tmp_in_path, wav_path)
        result = analyse_ran(final_audio_path, category, items, student_age)
        return result
    except RuntimeError as e:
        raise HTTPException(status_code=500, detail=str(e))
    finally:
        for p in [tmp_in_path, wav_path]:
            try:
                os.unlink(p)
            except OSError:
                pass


@app.post("/transcribe")
async def transcribe_endpoint(
    audio: UploadFile = File(...),
):
    """
    Simple transcription endpoint for Phonics / Letter Word Fun modules.
    Returns: {"text": "transcription"}
    """
    suffix = Path(audio.filename or "audio.wav").suffix or ".wav"
    with tempfile.NamedTemporaryFile(suffix=suffix, delete=False) as tmp_in:
        tmp_in.write(await audio.read())
        tmp_in_path = tmp_in.name

    wav_path = tmp_in_path.replace(suffix, ".wav")

    try:
        final_audio_path = convert_to_wav(tmp_in_path, wav_path)
        groq = get_groq()
        with open(final_audio_path, "rb") as f:
            transcription = groq.audio.transcriptions.create(
                model="whisper-large-v3",
                file=f,
                response_format="json",
                language="en",
            )
        return {"text": transcription.text.strip()}
    except RuntimeError as e:
        raise HTTPException(status_code=500, detail=str(e))
    finally:
        for p in [tmp_in_path, wav_path]:
            try:
                os.unlink(p)
            except OSError:
                pass