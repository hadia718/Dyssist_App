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
    version="1.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],   # tighten in production if needed
    allow_methods=["*"],
    allow_headers=["*"],
)

# ─── Groq client (loaded once at startup) ─────────────────────────────────────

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

COLOR_POOL = ["red", "blue", "green", "yellow"]

COLOR_HEX = {
    "red":    "#e74c3c",
    "blue":   "#2980b9",
    "green":  "#27ae60",
    "yellow": "#f1c40f",
    "nothing":"#555555",
}

# Phonetic aliases — maps mishearing / mispronunciation → canonical color
COLOR_ALIASES: dict[str, str | None] = {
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
    "greene":"green","gree":"green",
    # YELLOW
    "yellow":"yellow","yelo":"yellow","yedow":"yellow","yello":"yellow",
    "yelow":"yellow","yelloo":"yellow","yeloo":"yellow","yeloe":"yellow",
    "yell":"yellow","yallow":"yellow","jello":"yellow","yew":"yellow",
    # FILLER / DISFLUENCY — flag as intrusion
    "uh":None,"um":None,"ah":None,"er":None,"hmm":None,
}

VALID_COLORS = set(COLOR_POOL)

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

HESITATION_MULTIPLIER = 2.0   # pause > 2× student's own mean → hesitation
ABSOLUTE_HESITATION_S = 1.5   # also flag if pause > 1.5 s regardless


# ─── Helper functions ─────────────────────────────────────────────────────────

def map_color(word: str) -> str | None:
    """Return canonical color string or None. None = filler/disfluency."""
    w = word.lower().strip().strip(".,!?-'\"")
    if w in COLOR_ALIASES:
        return COLOR_ALIASES[w]
    for color in VALID_COLORS:
        if color in w or w in color:
            return color
    return None


def get_age_norm(age: int) -> tuple[float, float]:
    keys = sorted(AGE_NORMS.keys())
    closest = min(keys, key=lambda k: abs(k - age))
    return AGE_NORMS[closest]


def convert_to_wav(input_path: str, output_path: str) -> str:
    """
    Try to convert audio to 16 kHz mono WAV using ffmpeg.
    If ffmpeg is missing or conversion fails, returns the original input_path.
    """
    if not shutil.which("ffmpeg"):
        print("WARNING: ffmpeg not found. Skipping conversion and using original file.")
        return input_path

    try:
        result = subprocess.run(
            ["ffmpeg", "-y", "-i", input_path,
             "-ar", "16000", "-ac", "1", output_path],
            capture_output=True,
            check=True
        )
        return output_path
    except (subprocess.CalledProcessError, FileNotFoundError) as e:
        print(f"WARNING: ffmpeg conversion failed ({e}). Using original file.")
        return input_path


# ─── Core analysis logic ──────────────────────────────────────────────────────

def analyse_ran(
    audio_path: str,
    target_colors: list[str],
    student_age: int,
) -> dict:
    """
    Full RAN pipeline:
      1. Transcribe with Groq Whisper large-v3 (word timestamps)
      2. Extract spoken color sequence
      3. Per-item accuracy + timing
      4. Hesitation detection
      5. Age-norm comparison
      6. Composite RAN Risk Score (0–100)
    Returns a structured dict ready to JSON-serialize back to Flutter.
    """

    groq = get_groq()

    # ── 1. Transcribe ──────────────────────────────────────────────────────────
    with open(audio_path, "rb") as f:
        transcription = groq.audio.transcriptions.create(
            model="whisper-large-v3",
            file=f,
            response_format="verbose_json",
            timestamp_granularities=["word"],
            language="en",
            prompt="The speaker says color names one by one: red, blue, green, yellow.",
        )

    raw_text = transcription.text.strip().lower()
    all_words: list[dict] = []
    for w in transcription.words:
                all_words.append({
                    'word':  w['word'].strip(),
                    'start': float(w['start']),
                    'end':   float(w['end']),
                })

    # ── 2. Extract color sequence with timing ──────────────────────────────────
    spoken_items: list[dict] = []
    last_color = None
    for w in all_words:
        c = map_color(w["word"])
        if c:
            spoken_items.append({
                "color":    c,
                "start":    w["start"],
                "end":      w["end"],
                "raw_word": w["word"],
            })
        if len(spoken_items) == 5:
            break

    # Fallback — if no word timestamps came back, parse raw text
    if not spoken_items:
        for word in raw_text.split():
            c = map_color(word)
            if c:
                spoken_items.append({
                    "color":    c,
                    "start":    None,
                    "end":      None,
                    "raw_word": word,
                })
            if len(spoken_items) == 5:
                break

    spoken_colors = [item["color"] for item in spoken_items]

    # ── 3. Per-item timing ────────────────────────────────────────────────────
    audio_start = (
        spoken_items[0]["start"]
        if spoken_items and spoken_items[0]["start"] is not None
        else 0.0
    )

    for i, item in enumerate(spoken_items):
        if item["start"] is not None:
            item["articulation_time"] = round(item["end"] - item["start"], 3)
            if i == 0:
                item["pause_before"] = round(item["start"] - audio_start, 3)
            else:
                prev_end = spoken_items[i - 1]["end"] or 0.0
                item["pause_before"] = round(item["start"] - prev_end, 3)
        else:
            item["articulation_time"] = None
            item["pause_before"]      = None

    naming_time = (
        round(spoken_items[-1]["end"] - spoken_items[0]["start"], 2)
        if spoken_items and spoken_items[0]["start"] is not None
           and spoken_items[-1]["end"] is not None
        else None
    )

    # ── 4. Accuracy + error classification ────────────────────────────────────
    item_results: list[dict] = []
    accuracy_count = 0

    for i in range(5):
        expected = target_colors[i]
        spoken   = spoken_colors[i] if i < len(spoken_colors) else "nothing"
        timing   = spoken_items[i]  if i < len(spoken_items)  else {}
        correct  = expected == spoken
        if correct:
            accuracy_count += 1

        if correct:
            error_type = "correct"
        elif spoken == "nothing":
            error_type = "omission"
        elif spoken in VALID_COLORS:
            prev_spoken = spoken_colors[i - 1] if i > 0 else None
            error_type  = "perseveration" if spoken == prev_spoken else "substitution"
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
    # Accuracy   0–40 pts  (8 per correct item)
    # Speed      0–30 pts  (30 within norm / 15 borderline / 0 below)
    # Hesitations 0–15 pts (15 - 5 × hesitations, min 0)
    # Error pattern 0–15 pts (perseveration + omission weighted highest)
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
    artic_times = [r["articulation_ms"] for r in item_results
                   if r["articulation_ms"] is not None]
    mean_artic_ms = round(statistics.mean(artic_times)) if artic_times else None

    return {
        # Raw transcript
        "raw_transcription": raw_text,
        # Spoken sequence
        "spoken_colors":    spoken_colors,
        "target_colors":    target_colors,
        # Timing
        "naming_time_s":    naming_time,
        "mean_pause_ms":    round(mean_pause_ms) if mean_pause_ms else None,
        "mean_artic_ms":    mean_artic_ms,
        "hesitation_threshold_ms": round(hesitation_threshold),
        # Per-item
        "item_results":     item_results,
        # Summary
        "accuracy_count":   accuracy_count,
        "hesitation_count": hesitation_count,
        "error_types":      error_types,
        # Age norms
        "student_age":      student_age,
        "norm_mean_s":      norm_mean,
        "norm_lower_s":     norm_lower,
        "norm_upper_s":     norm_upper,
        "z_score":          z_score,
        "norm_status":      norm_status,
        "norm_color":       norm_color,
        # Score
        "accuracy_pts":     accuracy_pts,
        "speed_pts":        speed_pts,
        "hesit_pts":        hesit_pts,
        "error_pts":        error_pts,
        "ran_score":        ran_score,
        "risk_level":       risk_level,
        "risk_color":       risk_color,
    }


# ─── Routes ───────────────────────────────────────────────────────────────────

@app.get("/health")
def health():
    """Keep-alive ping endpoint (used by cron-job.org to prevent Render sleep)."""
    return {"status": "ok", "service": "dyssist-ran-api"}


@app.post("/analyze-ran")
async def analyze_ran_endpoint(
    audio:         UploadFile = File(...),
    target_colors: str        = Form(...),   # JSON array e.g. '["blue","red","green","yellow","red"]'
    student_age:   int        = Form(9),
):
    """
    Analyze a RAN audio recording.

    - **audio**: audio file (wav, m4a, mp3, ogg, webm — any format ffmpeg understands)
    - **target_colors**: JSON array of 5 color strings shown to the student
    - **student_age**: student's age in years (for age-norm comparison)
    """
    # Parse target_colors
    try:
        colors: list[str] = json.loads(target_colors)
        if len(colors) != 5 or not all(c in VALID_COLORS for c in colors):
            raise ValueError()
    except Exception:
        raise HTTPException(
            status_code=422,
            detail="target_colors must be a JSON array of 5 valid colors "
                   "(red, blue, green, yellow)",
        )

    if student_age < 5 or student_age > 18:
        raise HTTPException(status_code=422,
                            detail="student_age must be between 5 and 18")

    # Save uploaded audio to a temp file
    suffix = Path(audio.filename or "audio.wav").suffix or ".wav"
    with tempfile.NamedTemporaryFile(suffix=suffix, delete=False) as tmp_in:
        tmp_in.write(await audio.read())
        tmp_in_path = tmp_in.name
    print(f"--> Received audio file size: {os.path.getsize(tmp_in_path)} bytes")
    wav_path = tmp_in_path.replace(suffix, ".wav")

    try:
        # Try to convert to WAV (Whisper works best with it, but can handle others)
        final_audio_path = convert_to_wav(tmp_in_path, wav_path)

        # Run analysis
        result = analyse_ran(final_audio_path, colors, student_age)
        return result

    except RuntimeError as e:
        raise HTTPException(status_code=500, detail=str(e))
    finally:
        # Clean up temp files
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
    - **audio**: audio file
    Returns: {"text": "transcription"}
    """
    suffix = Path(audio.filename or "audio.wav").suffix or ".wav"
    with tempfile.NamedTemporaryFile(suffix=suffix, delete=False) as tmp_in:
        tmp_in.write(await audio.read())
        tmp_in_path = tmp_in.name

    wav_path = tmp_in_path.replace(suffix, ".wav")

    try:
        # Try to convert to WAV
        final_audio_path = convert_to_wav(tmp_in_path, wav_path)

        # Using the provided key specifically for Letter Word Fun modules
        groq = Groq(api_key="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")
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
        # Clean up temp files
        for p in [tmp_in_path, wav_path]:
            try:
                os.unlink(p)
            except OSError:
                pass
