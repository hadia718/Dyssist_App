"""
Dyssist Assessment API
  - /analyze-ran   : RAN assessment (Groq Whisper large-v3) supporting colors, animals, shapes.
  - /analyze-writing: Handwriting dyslexia detection (SVM-RBF, 7 visual features)
  - /transcribe    : Simple speech-to-text for Phonics modules
Deploy to Render.com (free tier) — set GROQ_API_KEY as environment variable.
"""

import os
import json
import statistics
import subprocess
import tempfile
from pathlib import Path

import cv2
import numpy as np
import joblib
from scipy.ndimage import gaussian_filter1d
from scipy.signal import find_peaks
from skimage.metrics import structural_similarity as ssim

from fastapi import FastAPI, File, Form, UploadFile, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from groq import Groq
from dotenv import load_dotenv
import shutil

# Load environment variables from .env
load_dotenv()

# ─── App ──────────────────────────────────────────────────────────────────────

app = FastAPI(
    title="Dyssist Assessment API",
    description="RAN assessment using Groq Whisper large-v3 + Handwriting analysis backend",
    version="2.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

# ─── Writing model (loaded once at startup) ────────────────────────────────────

_writing_model = None
WRITING_MODEL_PATH = Path(__file__).parent / "writing_model.pkl"

# CRITICAL: These must exactly match the model's training features
WRITING_FEATURES = [
    "height_cv",
    "margin_cv",
    "line_straightness",
    "text_density",
    "reversal_mean_symmetry",
    "erasure_blob_count",
    "word_gap_std",
]

# Feature metadata for explainability (sent to Flutter)
FEATURE_META = {
    "height_cv": {
        "label": "Letter Size Consistency",
        "icon": "height",
        "description": "Measures how uniform the heights of letters are across the writing sample. Higher variation is a known dyslexia indicator.",
        "high_means": "Inconsistent letter sizes",
        "low_means": "Consistent letter sizing",
        "threshold": 0.55,
    },
    "margin_cv": {
        "label": "Margin Alignment",
        "icon": "format_indent_increase",
        "description": "Measures how consistently writing starts at the left edge. Dyslexic writers often show irregular left margins.",
        "high_means": "Irregular left margins",
        "low_means": "Consistent margins",
        "threshold": 0.72,
    },
    "line_straightness": {
        "label": "Line Straightness",
        "icon": "linear_scale",
        "description": "Measures how straight the lines of writing are. Wavy or drifting lines are common in dyslexic handwriting.",
        "high_means": "Wavy or drifting lines",
        "low_means": "Straight lines",
        "threshold": 12.0,
    },
    "text_density": {
        "label": "Writing Density",
        "icon": "density_medium",
        "description": "Measures the fraction of page covered with ink. Dyslexic writers sometimes press harder or write more densely.",
        "high_means": "Dense, crowded writing",
        "low_means": "Normal ink coverage",
        "threshold": 0.20,
    },
    "reversal_mean_symmetry": {
        "label": "Letter Reversals (Symmetry)",
        "icon": "compare_arrows",
        "description": "Measures internal symmetry of letters using structural similarity. High symmetry suggests b/d or p/q reversals.",
        "high_means": "High symmetry (potential letter reversals)",
        "low_means": "Normal asymmetrical letters",
        "threshold": 0.60,
    },
    "erasure_blob_count": {
        "label": "Erasures & Smudges",
        "icon": "cleaning_services",
        "description": "Detects smudged graphite or erasures. Frequent corrections are a common indicator of hesitation in dyslexic writers.",
        "high_means": "Multiple erasures or heavy smudging",
        "low_means": "Clean writing with few corrections",
        "threshold": 3.0,
    },
    "word_gap_std": {
        "label": "Word Spacing Regularity",
        "icon": "space_bar",
        "description": "Measures how evenly spaces are placed between words. Irregular spacing is a hallmark of dyslexic writing.",
        "high_means": "Irregular word spacing",
        "low_means": "Even word spacing",
        "threshold": 1.5,
    },
}


def get_writing_model():
    global _writing_model
    if _writing_model is None:
        if not WRITING_MODEL_PATH.exists():
            raise RuntimeError(
                f"Writing model not found at {WRITING_MODEL_PATH}. "
                "Please upload writing_model.pkl to the ran_api/ directory."
            )
        _writing_model = joblib.load(str(WRITING_MODEL_PATH))
    return _writing_model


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


# ─── Writing feature extraction ───────────────────────────────────────────────

def _remove_shadows(img_bgr):
    """
    Normalize uneven illumination / shadows by subtracting a blurred
    background estimate from each colour channel.
    This mimics what CamScanner does — makes paper uniformly white.
    """
    rgb_planes = cv2.split(img_bgr)
    result_planes = []
    for plane in rgb_planes:
        dilated = cv2.dilate(plane, np.ones((7, 7), np.uint8))
        bg = cv2.medianBlur(dilated, 21)
        diff = 255 - cv2.absdiff(plane, bg)
        norm = cv2.normalize(diff, None, 0, 255, cv2.NORM_MINMAX)
        result_planes.append(norm)
    return cv2.merge(result_planes)


def _deskew(binary):
    """
    Rotate the binary image to straighten slightly tilted pages.
    Uses the minimum-area bounding rect of all ink pixels to find the angle.
    Skips correction if the tilt is negligible (< 0.5 deg) or extreme (> 15 deg).
    """
    coords = np.column_stack(np.where(binary > 0))
    if len(coords) < 100:
        return binary
    angle = cv2.minAreaRect(coords)[-1]
    if angle < -45:
        angle = 90 + angle
    if abs(angle) < 0.5 or abs(angle) > 15:
        return binary
    h, w = binary.shape
    M = cv2.getRotationMatrix2D((w // 2, h // 2), angle, 1.0)
    return cv2.warpAffine(
        binary, M, (w, h),
        flags=cv2.INTER_CUBIC,
        borderMode=cv2.BORDER_REPLICATE,
    )


def preprocess_writing_image(image_path: str):
    """
    Load and preprocess handwriting image for feature extraction.

    Pipeline (in order):
      1. Resize to fixed width  — makes feature values resolution-independent
      2. Shadow / lighting normalisation — removes uneven illumination
      3. Grayscale conversion
      4. CLAHE contrast enhancement
      5. Gaussian blur (noise removal)
      6. Adaptive binarisation (ink vs paper)
      7. Dilation (connect broken strokes)
      8. Deskew (straighten tilted pages)
    """
    img = cv2.imread(image_path)
    if img is None:
        return None, None

    # ── 1. Resize to fixed width (1 200 px) ──────────────────────────────────
    TARGET_WIDTH = 1200
    h, w = img.shape[:2]
    if w != TARGET_WIDTH:
        scale = TARGET_WIDTH / w
        img = cv2.resize(img, (TARGET_WIDTH, int(h * scale)), interpolation=cv2.INTER_AREA)

    # ── 2. Shadow removal ────────────────────────────────────────────────────
    img = _remove_shadows(img)

    # ── 3-4. Grayscale + CLAHE ───────────────────────────────────────────────
    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
    enhanced = clahe.apply(gray)

    # ── 5. Gaussian blur ─────────────────────────────────────────────────────
    blurred = cv2.GaussianBlur(enhanced, (5, 5), 0)

    # ── 6. Adaptive binarisation ─────────────────────────────────────────────
    binary = cv2.adaptiveThreshold(
        blurred, 255,
        cv2.ADAPTIVE_THRESH_GAUSSIAN_C,
        cv2.THRESH_BINARY_INV, 21, 10,
    )

    # ── 7. Dilation ──────────────────────────────────────────────────────────
    kernel = np.ones((2, 2), np.uint8)
    binary = cv2.dilate(binary, kernel, iterations=1)

    # ── 8. Deskew ────────────────────────────────────────────────────────────
    binary = _deskew(binary)

    return enhanced, binary


def detect_text_lines(binary_image):
    """Detect horizontal text line positions via horizontal projection."""
    proj = np.sum(binary_image, axis=1)
    smoothed = gaussian_filter1d(proj.astype(float), sigma=2)
    peaks, _ = find_peaks(
        smoothed,
        height=np.max(smoothed) * 0.1,
        distance=20,
    )
    return peaks


def extract_height_cv(binary):
    """Coefficient of variation of letter/component heights."""
    contours, _ = cv2.findContours(binary, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    heights = []
    for c in contours:
        x, y, w, h = cv2.boundingRect(c)
        area = cv2.contourArea(c)
        if 20 < area < 5000 and 5 < h < 200 and 3 < w < 150:
            heights.append(h)
    if not heights:
        return 0.0
    mean_h = np.mean(heights)
    return float(np.std(heights) / mean_h) if mean_h > 0 else 0.0


def extract_margin_cv(binary):
    """Coefficient of variation of left margin positions."""
    baselines = detect_text_lines(binary)
    margins = []
    for bl in baselines:
        top = max(0, bl - 30)
        bottom = min(binary.shape[0], bl + 30)
        region = binary[top:bottom, :]
        hproj = np.sum(region, axis=0)
        txt = np.where(hproj > 0)[0]
        if len(txt) > 0:
            margins.append(int(txt[0]))
    if len(margins) < 2:
        return 0.0
    mean_m = np.mean(margins)
    return float(np.std(margins) / mean_m) if mean_m > 0 else 0.0


def extract_line_straightness(binary):
    """Mean standard deviation of y-positions along each text line."""
    baselines = detect_text_lines(binary)
    if len(baselines) < 2:
        return 0.0
    line_devs = []
    for bl in baselines:
        top = max(0, bl - 30)
        bottom = min(binary.shape[0], bl + 30)
        region = binary[top:bottom, :]
        hproj = np.sum(region, axis=0)
        txt = np.where(hproj > 0)[0]
        if len(txt) > 10:
            ycoords = []
            for x in txt[::5]:
                col = region[:, x]
                ys = np.where(col > 0)[0]
                if len(ys) > 0:
                    ycoords.append(float(np.mean(ys)))
            if len(ycoords) > 5:
                line_devs.append(float(np.std(ycoords)))
    return float(np.mean(line_devs)) if line_devs else 0.0


def extract_text_density(binary):
    """Fraction of pixels that contain ink."""
    total = binary.shape[0] * binary.shape[1]
    return float(np.sum(binary > 0) / total) if total > 0 else 0.0


def extract_reversal_mean_symmetry(binary):
    """Structural similarity index of letters flipped horizontally (proxy for b/d, p/q reversals)."""
    contours, _ = cv2.findContours(binary, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    letter_contours = [c for c in contours if 50 < cv2.contourArea(c) < 8000]
    mirror_scores = []
    for c in letter_contours:
        x, y, cw, ch = cv2.boundingRect(c)
        if cw < 8 or ch < 8:
            continue
        roi = binary[y:y+ch, x:x+cw]
        roi_flip = cv2.flip(roi, 1)
        if roi.shape == roi_flip.shape and roi.size > 0:
            score = ssim(roi, roi_flip, data_range=255)
            mirror_scores.append(score)
    return float(np.mean(mirror_scores)) if mirror_scores else 0.0


def extract_erasure_blob_count(gray, binary):
    """Counts smudged/erased regions using mid-tone gray values outside the binary ink mask."""
    gray_zone = ((gray > 50) & (gray < 200)).astype(np.uint8) * 255
    gray_zone = cv2.subtract(gray_zone, binary)
    n_smudge, _, smudge_stats, _ = cv2.connectedComponentsWithStats(gray_zone, connectivity=8)
    # smudge_stats[1:] skips the background component
    return float(sum(1 for s in smudge_stats[1:] if s[cv2.CC_STAT_AREA] > 30))


def extract_word_gap_std(binary):
    """Standard deviation of horizontal gaps between words."""
    horiz = np.sum(binary, axis=0)
    smoothed = gaussian_filter1d(horiz.astype(float), sigma=3)
    threshold = smoothed.max() * 0.05 if smoothed.max() > 0 else 1
    in_gap = smoothed < threshold
    gap_lengths = []
    count = 0
    for val in in_gap:
        if val:
            count += 1
        elif count > 5:
            gap_lengths.append(count)
            count = 0
    return float(np.std(gap_lengths)) if len(gap_lengths) > 1 else 0.0


def extract_all_writing_features(image_path: str) -> dict:
    """Extract all 7 writing features required by the SVM model."""
    gray, binary = preprocess_writing_image(image_path)
    if gray is None or binary is None:
        return {f: 0.0 for f in WRITING_FEATURES}
    return {
        "height_cv":              extract_height_cv(binary),
        "margin_cv":              extract_margin_cv(binary),
        "line_straightness":      extract_line_straightness(binary),
        "text_density":           extract_text_density(binary),
        "reversal_mean_symmetry": extract_reversal_mean_symmetry(binary),
        "erasure_blob_count":     extract_erasure_blob_count(gray, binary),
        "word_gap_std":           extract_word_gap_std(binary),
    }


def check_image_quality(gray) -> str:
    """Basic image quality check."""
    if gray is None:
        return "unreadable"
    mean_brightness = float(np.mean(gray))
    blur_score = float(cv2.Laplacian(gray, cv2.CV_64F).var())
    if mean_brightness < 40:
        return "too_dark"
    if mean_brightness > 220:
        return "too_light"
    if blur_score < 50:
        return "blurry"
    return "good"


# ─── Writing analysis core ────────────────────────────────────────────────────

def analyse_writing(image_path: str) -> dict:
    """Full writing analysis pipeline."""
    gray, binary = preprocess_writing_image(image_path)
    image_quality = check_image_quality(gray)

    features = extract_all_writing_features(image_path)
    feature_vector = np.array([[features[f] for f in WRITING_FEATURES]])

    model_bundle = get_writing_model()
    # Support both raw pipeline and {'model': ..., 'features': ...} bundle
    if isinstance(model_bundle, dict):
        pipeline = model_bundle["model"]
    else:
        pipeline = model_bundle

    dyslexia_prob = float(pipeline.predict_proba(feature_vector)[0][1])
    prediction = "dyslexic" if dyslexia_prob >= 0.5 else "normal"

    # Risk level
    if dyslexia_prob >= 0.70:
        risk_level = "High Risk"
        risk_color = "#E74C3C"
    elif dyslexia_prob >= 0.50:
        risk_level = "Moderate Risk"
        risk_color = "#E67E22"
    else:
        risk_level = "Low Risk"
        risk_color = "#27AE60"

    # Per-feature flags: True if value exceeds dyslexia threshold
    feature_flags = {}
    for feat, val in features.items():
        threshold = FEATURE_META[feat]["threshold"]
        feature_flags[feat] = bool(val >= threshold)

    # Count flagged features
    flagged_count = sum(feature_flags.values())

    # Summary sentence
    flagged_names = [
        FEATURE_META[f]["label"] for f, v in feature_flags.items() if v
    ]
    if flagged_names:
        summary = (
            f"The writing shows patterns in {', '.join(flagged_names[:3])}"
            + (" and more" if len(flagged_names) > 3 else "")
            + " — features associated with dyslexia in handwriting analysis."
        )
    else:
        summary = (
            "The writing shows consistent letter sizing, even spacing, "
            "and straight lines — typical of non-dyslexic handwriting."
        )

    return {
        "prediction":           prediction,
        "dyslexia_probability": round(dyslexia_prob, 4),
        "risk_level":           risk_level,
        "risk_color":           risk_color,
        "features":             {k: round(v, 4) for k, v in features.items()},
        "feature_flags":        feature_flags,
        "feature_meta":         FEATURE_META,
        "flagged_count":        flagged_count,
        "summary":              summary,
        "image_quality":        image_quality,
    }


# ─── RAN Configuration ────────────────────────────────────────────────────────

CATEGORY_POOLS: dict[str, list[str]] = {
    "colors":  ["red", "blue", "green", "yellow", "orange", "purple", "pink", "black", "white", "brown"],
    "animals": ["cat", "dog", "bird", "fish", "horse", "cow", "pig", "lion", "tiger", "bear"],
    "shapes":  ["circle", "square", "triangle", "star", "diamond", "rectangle", "oval", "heart"],
}

# Whisper prompt hints per category
CATEGORY_PROMPTS: dict[str, str] = {
    "colors":  "The speaker says color names one by one: red, blue, green, yellow, orange, purple, pink, black, white, brown.",
    "animals": "The speaker says animal names one by one: cat, dog, bird, fish, horse, cow, pig, lion, tiger, bear.",
    "shapes":  "The speaker says shape names one by one: circle, square, triangle, star, diamond, rectangle, oval, heart.",
}

# Sentinel returned by map_item when a word is not a filler but also not recognized.
# Using a sentinel (instead of None) keeps position alignment intact.
_UNKNOWN = "__unknown__"

# Phonetic aliases per category → canonical item
# None = pure filler/disfluency (skip entirely — does NOT consume a position)
# Absent key → treated as _UNKNOWN (word is "heard" but unrecognized; DOES consume a position)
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
        # ORANGE
        "orange":"orange","ornge":"orange","orenge":"orange",
        "orang":"orange","oranje":"orange","arange":"orange",
        # PURPLE
        "purple":"purple","purpl":"purple","perpul":"purple","purpel":"purple",
        "perple":"purple","purp":"purple","puple":"purple","purpule":"purple",
        # PINK
        "pink":"pink","pnk":"pink","piink":"pink","pinkk":"pink",
        # BLACK
        "black":"black","blak":"black","blaack":"black","blac":"black",
        # WHITE
        "white":"white","wite":"white","whit":"white","wight":"white",
        "withe":"white",
        # BROWN
        "brown":"brown","brwn":"brown","braun":"brown","bron":"brown",
        "broun":"brown",
        # FILLERS — skip entirely (None)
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
        # COW
        "cow":"cow","kow":"cow","couw":"cow","caw":"cow",
        # PIG
        "pig":"pig","pigg":"pig","piig":"pig",
        # LION
        "lion":"lion","loin":"lion","liyon":"lion","lyun":"lion","lian":"lion",
        # TIGER
        "tiger":"tiger","tigger":"tiger","tiegr":"tiger","tigr":"tiger",
        "tyger":"tiger",
        # BEAR
        "bear":"bear","bare":"bear","baer":"bear","beare":"bear",
        # FILLERS
        "uh":None,"um":None,"ah":None,"er":None,"hmm":None,
    },
    "shapes": {
        # CIRCLE
        "circle":"circle","circl":"circle","sircle":"circle","cercle":"circle",
        "circul":"circle","cirkle":"circle",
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
        # RECTANGLE
        "rectangle":"rectangle","rectangl":"rectangle","recangle":"rectangle",
        "rectange":"rectangle","rectanguler":"rectangle","rektangle":"rectangle",
        # OVAL
        "oval":"oval","ovul":"oval","ovall":"oval","ovle":"oval",
        # HEART
        "heart":"heart","hert":"heart","haert":"heart","heartt":"heart",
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
    Map a spoken word to its canonical item name for the given category.

    Returns:
        - The canonical item string (e.g. "red", "purple") if recognized.
        - None  if the word is a pure filler ("uh", "um" …) — these are
          skipped entirely and do NOT consume a position slot.
        - _UNKNOWN sentinel string if the word is audible but unrecognized.
          This DOES consume a position slot so subsequent alignments stay
          correct (fixes the "purple skips and shifts every other item" bug).
    """
    aliases = ITEM_ALIASES.get(category, {})
    valid   = set(CATEGORY_POOLS.get(category, []))

    w = word.lower().strip().strip(".,!?-'\"")

    # 1. Exact alias or filler lookup
    if w in aliases:
        return aliases[w]  # None for fillers, canonical string otherwise

    # 2. Substring / partial match against known valid items
    for item in valid:
        if item in w or w in item:
            return item

    # 3. Word is audible but not in our vocabulary → occupy the slot as unknown
    #    (returning None here was the original bug — it dropped the word and
    #    shifted all subsequent comparisons by one position)
    return _UNKNOWN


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
    # IMPORTANT: map_item now returns _UNKNOWN (not None) for audible-but-unrecognized
    # words, so we only skip pure fillers (None).  This preserves position alignment.
    spoken_items: list[dict] = []
    for w in all_words:
        c = map_item(w["word"], category)
        if c is None:
            continue                              # pure filler — skip, no slot
        spoken_items.append({
            "item":     c,                       # may be _UNKNOWN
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
            if c is None:
                continue                          # filler — skip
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
        expected    = target_items[i]
        canonical   = spoken_colors[i] if i < len(spoken_colors) else "nothing"
        timing      = spoken_items[i]  if i < len(spoken_items)  else {}
        raw_word_i  = timing.get("raw_word", "")

        # For display: if we couldn't map the word, show WHAT was actually said
        # (e.g. "magenta") instead of the internal sentinel.
        spoken_display_i = (
            raw_word_i if canonical == _UNKNOWN and raw_word_i
            else canonical
        )

        # _UNKNOWN means something was said but we couldn't map it
        correct = canonical not in ("nothing", _UNKNOWN) and canonical == expected
        if correct:
            accuracy_count += 1

        if correct:
            error_type = "correct"
        elif canonical == "nothing":
            error_type = "omission"
        elif canonical == _UNKNOWN:
            error_type = "intrusion"   # audible but completely unrecognized
        elif canonical in valid_items:
            prev = spoken_colors[i - 1] if i > 0 else None
            error_type = "perseveration" if canonical == prev else "substitution"
        else:
            error_type = "intrusion"

        item_results.append({
            "position":        i + 1,
            "expected":        expected,
            "spoken":          spoken_display_i,   # actual word said, never _UNKNOWN
            "raw_word":        raw_word_i,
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

    # Build the display list: for unrecognized words, use the actual raw_word
    # (e.g. "magenta") so the UI shows exactly what the child said.
    spoken_display = [
        (si["raw_word"] if si["raw_word"] else "(unrecognized)")
        if spoken_colors[idx] == _UNKNOWN
        else spoken_colors[idx]
        for idx, si in enumerate(spoken_items)
    ]
    # Pad to 5 with "nothing" if fewer than 5 items were spoken
    while len(spoken_display) < 5:
        spoken_display.append("nothing")

    return {
        # Raw transcript
        "raw_transcription": raw_text,
        # Category
        "category":          category,
        # Spoken sequence — new keys + legacy keys for old clients
        "spoken_items":      spoken_display,
        "spoken_colors":     spoken_display,   # legacy fallback
        "target_items":      target_items,
        "target_colors":     target_items,     # legacy fallback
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
    """Keep-alive ping endpoint (used by cron-job.org to prevent Render sleep)."""
    return {"status": "ok", "service": "dyssist-assessment-api", "version": "2.0.0"}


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
        if len(items) < 1 or len(items) > 5:
            raise ValueError("wrong length")
        invalid = [it for it in items if it not in valid_pool]
        if invalid:
            raise ValueError(f"invalid items: {invalid}")
    except (json.JSONDecodeError, TypeError):
        raise HTTPException(
            status_code=422,
            detail="target_items must be a JSON array of item strings.",
        )
    except ValueError as ve:
        raise HTTPException(
            status_code=422,
            detail=f"target_items validation failed ({ve}). "
                   f"Valid items for '{category}': {sorted(valid_pool)}.",
        )

    # Pad to exactly 5 if fewer items were sent (shouldn't happen normally)
    while len(items) < 5:
        import random
        items.append(random.choice(list(valid_pool)))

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


@app.post("/analyze-writing")
async def analyze_writing_endpoint(
    image: UploadFile = File(...),
):
    """
    Analyze a handwriting image for dyslexia indicators.

    - **image**: JPEG or PNG photo of handwritten text on paper
    Returns structured prediction with 7 feature values and plain-English explanations.
    """
    suffix = Path(image.filename or "writing.jpg").suffix or ".jpg"
    if suffix.lower() not in {".jpg", ".jpeg", ".png", ".webp", ".bmp"}:
        raise HTTPException(status_code=422, detail="Image must be jpg, jpeg, png, webp, or bmp")

    with tempfile.NamedTemporaryFile(suffix=suffix, delete=False) as tmp:
        tmp.write(await image.read())
        tmp_path = tmp.name

    try:
        result = analyse_writing(tmp_path)
        return result
    except RuntimeError as e:
        raise HTTPException(status_code=500, detail=str(e))
    finally:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass