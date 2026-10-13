"""
Dyssist Assessment API
  - /analyze-ran   : RAN assessment (Groq Whisper large-v3) supporting colors, animals, shapes.
  - /analyze-writing: Handwriting dyslexia detection (SVM-RBF, 7 visual features)
  - /transcribe    : Simple speech-to-text for Phonics modules
  - /writing-helper: Spelling/grammar corrections with kid-friendly explanations
  - /recommendation: What a child should practise next, + the "Why?" explanation
Deploy to Render.com (free tier) — set GROQ_API_KEY as environment variable.
"""

import os
import json
import base64
import difflib
import traceback
import statistics
import subprocess
import tempfile
from pathlib import Path

import httpx

import cv2
import numpy as np
import joblib
from scipy.ndimage import gaussian_filter1d
from scipy.signal import find_peaks
from skimage.metrics import structural_similarity as ssim

from fastapi import FastAPI, File, Form, Header, UploadFile, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from groq import Groq
from dotenv import load_dotenv

# Load .env BEFORE importing modules that read environment variables.
load_dotenv("assets/.env")
load_dotenv()

import shutil

import recommendation
from routers.generation import router as generation_router

# ─── App ──────────────────────────────────────────────────────────────────────

app = FastAPI(
    title="Dyssist Assessment API",
    description="RAN assessment using Groq Whisper large-v3 + Handwriting analysis backend",
    version="2.0.0",
)

app.include_router(generation_router)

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

def preprocess_writing_image(image_path: str):
    """Load and preprocess handwriting image for feature extraction."""
    img = cv2.imread(image_path)
    if img is None:
        return None, None
    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
    enhanced = clahe.apply(gray)
    blurred = cv2.GaussianBlur(enhanced, (5, 5), 0)
    binary = cv2.adaptiveThreshold(
        blurred, 255,
        cv2.ADAPTIVE_THRESH_GAUSSIAN_C,
        cv2.THRESH_BINARY_INV, 21, 10,
    )
    kernel = np.ones((2, 2), np.uint8)
    binary = cv2.dilate(binary, kernel, iterations=1)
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
        "word_gap_std":            extract_word_gap_std(binary),
    }


def is_likely_handwriting(binary) -> bool:
    """
    Lightweight input gate for the handwriting assessment.

    The dyslexia model was trained on handwriting samples, not arbitrary
    photographs. Reject images that do not contain enough text-like ink
    components distributed across multiple horizontal writing bands.
    """
    if binary is None or binary.size == 0:
        return False

    height, width = binary.shape
    if height < 150 or width < 150:
        return False

    contours, _ = cv2.findContours(
        binary, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE
    )

    text_components = []
    for c in contours:
        area = cv2.contourArea(c)
        x, y, w, h = cv2.boundingRect(c)
        if (
            12 <= area <= 2500
            and 4 <= h <= max(80, int(height * 0.25))
            and 2 <= w <= max(100, int(width * 0.20))
        ):
            text_components.append((x, y, w, h, area))

    if len(text_components) < 12:
        return False

    row_ink = np.sum(binary > 0, axis=1).astype(np.float32)
    row_threshold = max(width * 0.01, float(np.max(row_ink)) * 0.08)
    active_rows = row_ink > row_threshold

    kernel_h = max(3, min(15, height // 100))
    row_mask = active_rows.astype(np.uint8).reshape(-1, 1)
    row_mask = cv2.morphologyEx(
        row_mask,
        cv2.MORPH_CLOSE,
        np.ones((kernel_h, 1), np.uint8),
    ).ravel()

    bands = 0
    in_band = False
    for active in row_mask:
        if active and not in_band:
            bands += 1
            in_band = True
        elif not active:
            in_band = False

    if bands < 2:
        return False

    centers_x = np.array([x + w / 2 for x, y, w, h, a in text_components])
    centers_y = np.array([y + h / 2 for x, y, w, h, a in text_components])

    x_span = float(np.ptp(centers_x)) if len(centers_x) else 0.0
    y_span = float(np.ptp(centers_y)) if len(centers_y) else 0.0

    if x_span < width * 0.15 or y_span < height * 0.08:
        return False

    areas = np.array(
        [a for x, y, w, h, a in text_components],
        dtype=np.float32,
    )
    small_ratio = float(np.mean(areas < 900))
    if small_ratio < 0.45:
        return False

    return True


def is_handwriting_with_vision(image_path: str) -> bool:
    """
    Fallback handwriting check for images that do not pass the lightweight
    OpenCV gate.

    This is intentionally used only when the OpenCV check fails, allowing
    natural/cursive handwriting that is difficult for contour heuristics
    to pass while still rejecting unrelated photographs.
    """
    api_key = os.environ.get("OPENROUTER_API_KEY")
    if not api_key:
        return False

    try:
        with open(image_path, "rb") as f:
            image_b64 = base64.b64encode(f.read()).decode("utf-8")

        ext = Path(image_path).suffix.lower().lstrip(".") or "jpeg"
        if ext == "jpg":
            ext = "jpeg"

        payload = {
            "model": "openrouter/free",
            "messages": [
                {
                    "role": "user",
                    "content": [
                        {
                            "type": "text",
                            "text": (
                                "Look only at the uploaded image. "
                                "Does it contain actual handwritten text written "
                                "by a person on paper? "
                                "Ignore app UI, printed text, typed text, "
                                "notebook lines, borders, and decorative marks. "
                                "Return exactly YES if clearly handwritten text "
                                "is visible, otherwise return exactly NO. "
                                "Do not guess."
                            ),
                        },
                        {
                            "type": "image_url",
                            "image_url": {
                                "url": f"data:image/{ext};base64,{image_b64}"
                            },
                        },
                    ],
                }
            ],
            "temperature": 0,
        }

        resp = httpx.post(
            "https://openrouter.ai/api/v1/chat/completions",
            headers={
                "Authorization": f"Bearer {api_key}",
                "Content-Type": "application/json",
            },
            json=payload,
            timeout=45,
        )

        if resp.status_code != 200:
            return False

        data = resp.json()
        text = data["choices"][0]["message"]["content"].strip().upper()

        return text == "YES"

    except Exception:
        return False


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

    if image_quality == "unreadable":
        raise ValueError("Please attach a handwriting image.")

    if not is_likely_handwriting(binary) and not is_handwriting_with_vision(image_path):
        raise ValueError("Please attach a handwriting image.")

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
        # ORANGE
        "orange":"orange","ornge":"orange","orang":"orange","orenge":"orange",
        "orangee":"orange","arange":"orange","ornage":"orange",
        # PURPLE
        "purple":"purple","purpl":"purple","perple":"purple","perpel":"purple",
        "purpel":"purple","prple":"purple","purpul":"purple",
        # PINK
        "pink":"pink","pnk":"pink","pinkk":"pink","piink":"pink","pinck":"pink",
        # BLACK
        "black":"black","blak":"black","blac":"black","blackk":"black","blaak":"black",
        # WHITE
        "white":"white","wite":"white","whit":"white","wight":"white","whyte":"white",
        "white":"white",
        # BROWN
        "brown":"brown","bron":"brown","brwn":"brown","brownn":"brown","broun":"brown",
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
        # COW
        "cow":"cow","kow":"cow","coww":"cow","caw":"cow","cowe":"cow",
        # PIG
        "pig":"pig","pigg":"pig","pigt":"pig","piig":"pig","peeg":"pig",
        # LION
        "lion":"lion","loin":"lion","lyun":"lion","lien":"lion","lyion":"lion",
        "lyan":"lion",
        # TIGER
        "tiger":"tiger","tigger":"tiger","tger":"tiger","tyger":"tiger",
        "tigr":"tiger","tigar":"tiger",
        # BEAR
        "bear":"bear","bare":"bear","beer":"bear","bearr":"bear","bere":"bear",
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
        "rectangle":"rectangle","rectange":"rectangle","recangle":"rectangle",
        "rectangl":"rectangle","rectanle":"rectangle","retangle":"rectangle",
        "rectangel":"rectangle",
        # OVAL
        "oval":"oval","ovul":"oval","ovall":"oval","ovale":"oval","ovel":"oval",
        "ovol":"oval",
        # HEART
        "heart":"heart","hert":"heart","haert":"heart","heartt":"heart",
        "hert":"heart","hart":"heart",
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

HESITATION_MULTIPLIER  = 2.0
ABSOLUTE_HESITATION_S  = 1.5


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

    # ── 2. Extract item sequence with timing (including deduplication) ─────────
    spoken_items: list[dict] = []
    last_item = None
    for w in all_words:
        c = map_item(w["word"], category)
        if c is not None and c != last_item:
            spoken_items.append({
                "item":     c,
                "start":    w["start"],
                "end":      w["end"],
                "raw_word": w["word"],
            })
            last_item = c
        if len(spoken_items) == 5:
            break

    # Fallback — no word timestamps
    if not spoken_items:
        for word in raw_text.split():
            c = map_item(word, category)
            if c is not None and (not spoken_items or spoken_items[-1]["item"] != c):
                spoken_items.append({
                    "item":     c,
                    "start":    None,
                    "end":      None,
                    "raw_word": word,
                })
            if len(spoken_items) == 5:
                break

    spoken_colors = [it["item"] for it in spoken_items]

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
        "raw_transcription": raw_text,
        "category":          category,
        "spoken_items":      spoken_colors,
        "spoken_colors":     spoken_colors,
        "target_items":      target_items,
        "target_colors":     target_items,
        "naming_time_s":     naming_time,
        "mean_pause_ms":     round(mean_pause_ms) if mean_pause_ms else None,
        "mean_artic_ms":     mean_artic_ms,
        "hesitation_threshold_ms": round(hesitation_threshold),
        "item_results":      item_results,
        "accuracy_count":    accuracy_count,
        "hesitation_count":  hesitation_count,
        "error_types":       error_types,
        "student_age":       student_age,
        "norm_mean_s":       norm_mean,
        "norm_lower_s":      norm_lower,
        "norm_upper_s":      norm_upper,
        "z_score":           z_score,
        "norm_status":       norm_status,
        "norm_color":        norm_color,
        "accuracy_pts":      accuracy_pts,
        "speed_pts":         speed_pts,
        "hesit_pts":         hesit_pts,
        "error_pts":         error_pts,
        "ran_score":         ran_score,
        "risk_level":        risk_level,
        "risk_color":        risk_color,
    }


# ─── Writing Helper (stateless — nothing persisted server-side) ──────────────

def transcribe_handwriting_image(image_path: str) -> str:
    """
    Use a free vision-capable model via OpenRouter to literally transcribe a
    photo of a child's handwriting — including spelling errors — so the
    correction step below has the child's actual writing to work with, not
    an already-cleaned-up version.
    """
    api_key = os.environ.get("OPENROUTER_API_KEY")
    if not api_key:
        raise RuntimeError("OPENROUTER_API_KEY environment variable is not set")

    with open(image_path, "rb") as f:
        image_b64 = base64.b64encode(f.read()).decode("utf-8")

    ext = Path(image_path).suffix.lower().lstrip(".") or "jpeg"
    if ext == "jpg":
        ext = "jpeg"

    payload = {
        "model": "openrouter/free",
        "messages": [
            {
                "role": "user",
                "content": [
                    {
                        "type": "text",
                        "text": (
                            "Transcribe exactly what is handwritten in this image. "
                            "Include every spelling mistake, letter reversal, and "
                            "error exactly as written -- do NOT correct or improve "
                            "anything. Return ONLY the transcribed text, nothing "
                            "else, no commentary. If nothing is legible, return an "
                            "empty string."
                        ),
                    },
                    {
                        "type": "image_url",
                        "image_url": {"url": f"data:image/{ext};base64,{image_b64}"},
                    },
                ],
            }
        ],
        "temperature": 0,
    }

    resp = httpx.post(
        "https://openrouter.ai/api/v1/chat/completions",
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
        },
        json=payload,
        timeout=60,
    )

    if resp.status_code != 200:
        raise RuntimeError(
            f"OpenRouter transcription failed ({resp.status_code}): {resp.text}"
        )

    data = resp.json()
    try:
        text = data["choices"][0]["message"]["content"].strip()
    except (KeyError, IndexError) as e:
        raise RuntimeError(f"Unexpected OpenRouter response shape: {e}")

    if not text:
        raise RuntimeError(
            "Could not read any text in that photo. Try a clearer, well-lit picture."
        )

    lowered = text.lower()
    non_transcription_markers = (
        "user safety", "i cannot", "i can't", "i'm sorry", "as an ai",
        "content policy", "unable to assist",
    )
    if any(marker in lowered for marker in non_transcription_markers):
        raise RuntimeError(
            "Couldn't read that photo properly. Try again, or use a clearer picture."
        )

    return text


def correct_writing(raw_text: str, mode: str) -> dict:
    """
    Use Groq to correct spelling/grammar in a dyslexic child's writing
    (ages 5-10) and explain each change in simple, encouraging language.

    mode:
      - "strict": fix spelling/grammar only, preserve the child's sentences as-is
      - "flow"  : also allowed to lightly improve sentence flow/clarity

    Returns: {"corrected_text": str, "changes": [ {original, corrected, type, explanation} ]}
    """
    if mode not in {"strict", "flow"}:
        mode = "strict"

    scope_instruction = (
        "Fix ONLY spelling and grammar mistakes. Do not rephrase, reorder, "
        "or improve sentences beyond correcting the actual errors. Preserve "
        "the child's own words and sentence structure exactly wherever they "
        "are already correct."
        if mode == "strict"
        else
        "Fix spelling and grammar mistakes, and you may also lightly improve "
        "sentence flow and clarity. Keep the child's own ideas, vocabulary "
        "level, and voice intact -- do not add new ideas or make the writing "
        "sound like an adult wrote it."
    )

    system_prompt = f"""You are a writing helper for a dyslexic child aged 5-10 years old.

{scope_instruction}

Dyslexic children often misspell words phonetically (how the word sounds, not
how it's spelled) -- for example "fisiks" for "physics", "wuz" for "was",
"beuty" for "beauty". They also commonly reverse similar-looking letters
(b/d, p/q) and mix up homophones (there/their/they're, witch/which). Correct
these the same way you'd correct any other spelling mistake.

Never criticize the writing, never mention dyslexia, and never make the
child feel bad about a mistake.

Return ONLY a JSON object in this exact shape, with no other text before or after:
{{
  "corrected_text": "the full corrected text",
  "changes": [
    {{
      "original": "the original word or phrase",
      "corrected": "the corrected word or phrase",
      "type": "spelling" | "grammar" | "flow",
      "explanation": "one short, simple, encouraging sentence a 5-10 year old can understand"
    }}
  ]
}}

If there are no errors, return the text unchanged with an empty "changes" array."""

    groq = get_groq()
    response = groq.chat.completions.create(
        model="openai/gpt-oss-120b",
        messages=[
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": raw_text},
        ],
        response_format={"type": "json_object"},
        temperature=0.2,
        max_tokens=2000,
    )

    try:
        result = json.loads(response.choices[0].message.content)
    except (json.JSONDecodeError, IndexError, AttributeError, TypeError) as e:
        raise RuntimeError(f"Writing helper model returned invalid JSON: {e}")

    corrected_text = result.get("corrected_text", raw_text)
    changes = result.get("changes", [])

    similarity = difflib.SequenceMatcher(None, raw_text, corrected_text).ratio()
    if raw_text.strip() and similarity < 0.5:
        corrected_text = raw_text
        changes = []

    return {"corrected_text": corrected_text, "changes": changes}


# ─── Routes ───────────────────────────────────────────────────────────────────

@app.get("/health")
def health():
    """Keep-alive ping endpoint (used by cron-job.org to prevent Render sleep)."""
    return {"status": "ok", "service": "dyssist-assessment-api", "version": "2.0.0"}


@app.post("/analyze-ran")
async def analyze_ran_endpoint(
    audio:        UploadFile = File(...),
    category:     str        = Form("colors"),
    target_items: str        = Form(None),
    target_colors: str       = Form(None),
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

    raw_items = target_items or target_colors
    if not raw_items:
        raise HTTPException(
            status_code=422,
            detail="Provide target_items (or legacy target_colors) as a JSON array of 5 strings.",
        )

    if category not in CATEGORY_POOLS:
        raise HTTPException(
            status_code=422,
            detail=f"category must be one of: {list(CATEGORY_POOLS.keys())}",
        )

    valid_pool = set(CATEGORY_POOLS[category])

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
        raise HTTPException(
            status_code=422,
            detail="student_age must be between 5 and 18"
        )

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
        raise HTTPException(
            status_code=422,
            detail="Image must be jpg, jpeg, png, webp, or bmp"
        )

    with tempfile.NamedTemporaryFile(suffix=suffix, delete=False) as tmp:
        tmp.write(await image.read())
        tmp_path = tmp.name

    try:
        result = analyse_writing(tmp_path)
        return result
    except ValueError as e:
        raise HTTPException(status_code=422, detail=str(e))
    except RuntimeError as e:
        raise HTTPException(status_code=500, detail=str(e))
    finally:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass


@app.post("/writing-helper")
async def writing_helper_endpoint(
    text: str = Form(None),
    image: UploadFile = File(None),
    mode: str = Form("strict"),
):
    """
    Check a child's writing for spelling/grammar and return corrections with
    kid-friendly explanations. Stateless -- nothing is stored server-side;
    each request is processed and discarded.

    Provide exactly one of:
    - **text**: typed writing
    - **image**: photo of handwritten writing (jpg, jpeg, png, webp, bmp)

    - **mode**: "strict" (spelling/grammar only) | "flow" (also improves sentence flow)
    """
    if mode not in {"strict", "flow"}:
        raise HTTPException(
            status_code=422,
            detail="mode must be 'strict' or 'flow'"
        )

    if not text and not image:
        raise HTTPException(
            status_code=422,
            detail="Provide either 'text' or 'image'"
        )

    if text and image:
        raise HTTPException(
            status_code=422,
            detail="Provide only one of 'text' or 'image', not both"
        )

    tmp_path = None
    try:
        if image:
            suffix = Path(image.filename or "writing.jpg").suffix or ".jpg"
            if suffix.lower() not in {".jpg", ".jpeg", ".png", ".webp", ".bmp"}:
                raise HTTPException(
                    status_code=422,
                    detail="Image must be jpg, jpeg, png, webp, or bmp",
                )

            with tempfile.NamedTemporaryFile(suffix=suffix, delete=False) as tmp:
                tmp.write(await image.read())
                tmp_path = tmp.name

            raw_text = transcribe_handwriting_image(tmp_path)

        else:
            raw_text = text.strip()
            if not raw_text:
                raise HTTPException(
                    status_code=422,
                    detail="text cannot be empty"
                )

        result = correct_writing(raw_text, mode)

        return {
            "raw_text": raw_text,
            "corrected_text": result["corrected_text"],
            "changes": result["changes"],
            "mode": mode,
        }

    except HTTPException:
        raise

    except Exception as e:
        traceback.print_exc()
        raise HTTPException(
            status_code=500,
            detail=f"Writing helper failed: {e}"
        )

    finally:
        if tmp_path:
            try:
                os.unlink(tmp_path)
            except OSError:
                pass


# ─── Recommendation Engine ────────────────────────────────────────────────────

class RefreshRequest(BaseModel):
    child_id: str


class ExplainRequest(BaseModel):
    recommendation_id: str | None = None
    child_id: str | None = None
    question: str | None = None
    activity_code: str | None = None
    history: list[dict[str, str]] | None = None


@app.get("/recommendation/{child_id}")
def get_recommendation(child_id: str):
    """Read the cached recommendation for a child."""
    try:
        return recommendation.fetch(child_id)
    except Exception as e:
        traceback.print_exc()
        raise HTTPException(
            status_code=500,
            detail=f"Recommendation lookup failed: {e}"
        )


@app.post("/recommendation/refresh")
def refresh_recommendation(req: RefreshRequest):
    """Recompute after a session completes."""
    try:
        return recommendation.recompute(req.child_id)
    except Exception as e:
        traceback.print_exc()
        raise HTTPException(
            status_code=500,
            detail=f"Recompute failed: {e}"
        )


@app.post("/explain")
def explain_recommendation(req: ExplainRequest):
    """Back the "Why?" button."""
    if not req.recommendation_id and not req.child_id:
        raise HTTPException(
            status_code=422,
            detail="Provide recommendation_id or child_id"
        )

    try:
        return recommendation.explain(
            recommendation_id=req.recommendation_id,
            child_id=req.child_id,
            question=req.question,
            groq_client=get_groq(),
            activity_code=req.activity_code,
            history=req.history,
        )
    except Exception as e:
        traceback.print_exc()
        raise HTTPException(
            status_code=500,
            detail=f"Explain failed: {e}"
        )


class ClassExplainRequest(BaseModel):
    question: str | None = None
    history: list[dict[str, str]] | None = None


@app.post("/class-explain")
def class_explain(req: ClassExplainRequest):
    """Back the teacher's AI Explanation popup."""
    try:
        return recommendation.class_explain(
            question=req.question,
            history=req.history,
            groq_client=get_groq(),
        )
    except Exception as e:
        traceback.print_exc()
        raise HTTPException(
            status_code=500,
            detail=f"Class explain failed: {e}"
        )


# ─── Teacher assignments (Today's Challenge) ─────────────────────────────────

import assignments


def _bearer(authorization: str | None) -> str | None:
    if authorization and authorization.lower().startswith("bearer "):
        return authorization[7:].strip()
    return None


class CreateAssignmentRequest(BaseModel):
    child_ids: list[str]
    activity_code: str | None = None
    level_number: int = 1
    note: str | None = None
    due_date: str | None = None
    title: str | None = None
    link: str | None = None
    points: int | None = None
    file_url: str | None = None
    file_name: str | None = None
    requires_submission: bool = False


@app.post("/assignments/upload")
async def upload_assignment_file(
    file: UploadFile = File(...),
    authorization: str | None = Header(default=None),
):
    """A teacher's attachment for an assignment; returns its public URL."""
    try:
        teacher = assignments.teacher_from_token(_bearer(authorization))
        data = await file.read()
        return assignments.upload_file(teacher, file.filename or "file", data, file.content_type)
    except assignments.AuthError as e:
        raise HTTPException(status_code=401, detail=str(e))
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))
    except Exception as e:
        traceback.print_exc()
        raise HTTPException(status_code=500, detail=f"Upload failed: {e}")


@app.get("/assignments/children")
def assignment_children(authorization: str | None = Header(default=None)):
    try:
        assignments.teacher_from_token(_bearer(authorization))
        return assignments.all_children()
    except assignments.AuthError as e:
        raise HTTPException(status_code=401, detail=str(e))


@app.get("/assignments/mine")
def my_assignments(authorization: str | None = Header(default=None)):
    try:
        teacher = assignments.teacher_from_token(_bearer(authorization))
        return assignments.for_teacher(teacher)
    except assignments.AuthError as e:
        raise HTTPException(status_code=401, detail=str(e))


@app.post("/assignments")
def create_assignment(
    req: CreateAssignmentRequest,
    authorization: str | None = Header(default=None),
):
    try:
        teacher = assignments.teacher_from_token(_bearer(authorization))
        if not (req.activity_code or req.link or req.file_url or req.requires_submission):
            raise HTTPException(status_code=400, detail="Add a game, a file, a link or ask for a submission.")
        n = assignments.create(
            teacher,
            req.child_ids,
            req.activity_code,
            req.level_number,
            req.note,
            req.due_date,
            req.title,
            req.link,
            req.points,
            req.file_url,
            req.file_name,
            req.requires_submission,
        )
        return {"created": n}
    except assignments.AuthError as e:
        raise HTTPException(status_code=401, detail=str(e))
    except HTTPException:
        raise
    except Exception as e:
        traceback.print_exc()
        raise HTTPException(
            status_code=500,
            detail=f"Could not save: {e}"
        )


@app.delete("/assignments/{assignment_id}")
def delete_assignment(
    assignment_id: str,
    authorization: str | None = Header(default=None),
):
    try:
        teacher = assignments.teacher_from_token(_bearer(authorization))
        assignments.delete(teacher, assignment_id)
        return {"deleted": True}
    except assignments.AuthError as e:
        raise HTTPException(status_code=401, detail=str(e))


@app.get("/teacher/class-skills")
def teacher_class_skills(authorization: str | None = Header(default=None)):
    """Every child's average accuracy per subject, for the Class Skill
    Spread chart and Student Details."""
    try:
        assignments.teacher_from_token(_bearer(authorization))
        return assignments.class_skills()
    except assignments.AuthError as e:
        raise HTTPException(status_code=401, detail=str(e))
    except Exception as e:
        traceback.print_exc()
        raise HTTPException(status_code=500, detail=f"Lookup failed: {e}")


@app.get("/teacher/student/{child_id}/recent")
def teacher_student_recent(child_id: str, authorization: str | None = Header(default=None)):
    """A child's latest finished games, for the Student Details page."""
    try:
        assignments.teacher_from_token(_bearer(authorization))
        return assignments.recent_activity(child_id)
    except assignments.AuthError as e:
        raise HTTPException(status_code=401, detail=str(e))
    except Exception as e:
        traceback.print_exc()
        raise HTTPException(status_code=500, detail=f"Lookup failed: {e}")


@app.get("/teacher/class-analytics")
def teacher_class_analytics(authorization: str | None = Header(default=None)):
    """Headline numbers and 4-week subject trend for the Analytics tab."""
    try:
        assignments.teacher_from_token(_bearer(authorization))
        return assignments.class_analytics()
    except assignments.AuthError as e:
        raise HTTPException(status_code=401, detail=str(e))
    except Exception as e:
        traceback.print_exc()
        raise HTTPException(status_code=500, detail=f"Lookup failed: {e}")


class CompleteAssignmentRequest(BaseModel):
    child_id: str


@app.post("/assignments/{assignment_id}/complete")
def complete_assignment(assignment_id: str, req: CompleteAssignmentRequest):
    """A child marks a file/link assignment as completed."""
    try:
        assignments.mark_done(assignment_id, req.child_id)
        return {"completed": True}
    except LookupError as e:
        raise HTTPException(status_code=404, detail=str(e))
    except Exception as e:
        traceback.print_exc()
        raise HTTPException(status_code=500, detail=f"Could not update: {e}")


@app.post("/assignments/{assignment_id}/submit")
async def submit_assignment(
    assignment_id: str,
    child_id: str = Form(...),
    file: UploadFile = File(...),
):
    """A child hands in a file for an assignment; the teacher can open it."""
    try:
        data = await file.read()
        return assignments.submit(assignment_id, child_id, file.filename or "file",
                                  data, file.content_type)
    except LookupError as e:
        raise HTTPException(status_code=404, detail=str(e))
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))
    except Exception as e:
        traceback.print_exc()
        raise HTTPException(status_code=500, detail=f"Upload failed: {e}")


@app.get("/assignments/child/{child_id}")
def child_assignments(child_id: str):
    """Not-yet-played assignments for Today's Challenge, oldest first."""
    try:
        return assignments.for_child(child_id)
    except Exception as e:
        traceback.print_exc()
        raise HTTPException(
            status_code=500,
            detail=f"Lookup failed: {e}"
        )
