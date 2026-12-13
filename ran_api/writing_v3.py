"""
writing_v3.py - handwriting dyslexia-risk model v3 (from combined2-64-39-11nov2026.ipynb)

Everything between the "NOTEBOOK CODE" markers is copied unchanged from the notebook (only the status
print() lines and the notebook-only imports were dropped) so that inference computes EXACTLY the same
features the model was trained on:
  * cells 1-3 -> preprocess_image(), extract_*()  , extract_all_visual_features()   (11 visual features)
  * cell 5    -> extract_linguistic_proxy_features()                                (11 proxy features)
  * cell 11   -> predict_proba on model_bundle_final.pkl  ({'model': Pipeline(RobustScaler, SVC), 'features': [...]})

Everything outside those markers is the API glue (model loading, explanations, JSON-safe output).
The response has the same shape as writing_v2.analyse(), so the Flutter app needs no changes.

NOT A DIAGNOSIS. The score is a screening signal only.
"""

import math
import os
import tempfile
from pathlib import Path

import joblib

# =====================================================================================
# NOTEBOOK CODE (cells 1-3): visual feature extractor
# =====================================================================================
import cv2
import numpy as np
from scipy.ndimage import gaussian_filter1d
from scipy.signal import find_peaks

def preprocess_image(image_path):
    original = cv2.imread(image_path)
    if original is None:
        return None, None, None
    gray     = cv2.cvtColor(original, cv2.COLOR_BGR2GRAY)
    clahe    = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
    enhanced = clahe.apply(gray)
    blurred  = cv2.GaussianBlur(enhanced, (5, 5), 0)
    binary   = cv2.adaptiveThreshold(
        blurred, 255,
        cv2.ADAPTIVE_THRESH_GAUSSIAN_C,
        cv2.THRESH_BINARY_INV, 21, 10)
    kernel   = np.ones((2, 2), np.uint8)
    binary   = cv2.dilate(binary, kernel, iterations=1)
    return enhanced, binary, original


def detect_text_lines(binary_image):
    proj     = np.sum(binary_image, axis=1)
    smoothed = gaussian_filter1d(proj.astype(float), sigma=2)
    peaks, _ = find_peaks(smoothed,
                          height=np.max(smoothed) * 0.1,
                          distance=20)
    return peaks

def extract_baseline_features(binary_image):
    baselines = detect_text_lines(binary_image)
    if len(baselines) < 2:
        return {'baseline_mean_deviation': 0,
                'baseline_std_deviation': 0,
                'baseline_max_deviation': 0,
                'num_lines_detected': len(baselines)}
    contours, _ = cv2.findContours(binary_image, cv2.RETR_EXTERNAL,
                                    cv2.CHAIN_APPROX_SIMPLE)
    contours  = [c for c in contours if cv2.contourArea(c) > 20]
    deviations = []
    for c in contours:
        x, y, w, h  = cv2.boundingRect(c)
        bottom      = y + h
        nearest     = min(baselines, key=lambda bl: abs(bl - bottom))
        deviations.append(abs(bottom - nearest))
    if deviations:
        return {'baseline_mean_deviation': np.mean(deviations),
                'baseline_std_deviation':  np.std(deviations),
                'baseline_max_deviation':  np.max(deviations),
                'num_lines_detected':      len(baselines)}
    return {'baseline_mean_deviation': 0, 'baseline_std_deviation': 0,
            'baseline_max_deviation': 0,  'num_lines_detected': len(baselines)}

def extract_spacing_features(binary_image):
    baselines = detect_text_lines(binary_image)
    if len(baselines) == 0:
        return {'spacing_mean': 0, 'spacing_std': 0,
                'spacing_variance': 0, 'spacing_min': 0, 'spacing_max': 0}
    all_spacings = []
    for baseline in baselines:
        top    = max(0, baseline - 25)
        bottom = min(binary_image.shape[0], baseline + 25)
        region = binary_image[top:bottom, :]
        n, _, stats, _ = cv2.connectedComponentsWithStats(region, connectivity=8)
        comps  = sorted([stats[i] for i in range(1, n)
                         if stats[i, cv2.CC_STAT_AREA] > 20],
                        key=lambda x: x[cv2.CC_STAT_LEFT])
        for i in range(len(comps) - 1):
            gap = comps[i+1][cv2.CC_STAT_LEFT] - \
                  (comps[i][cv2.CC_STAT_LEFT] + comps[i][cv2.CC_STAT_WIDTH])
            if 0 < gap < 200:
                all_spacings.append(gap)
    if all_spacings:
        return {'spacing_mean': np.mean(all_spacings),
                'spacing_std':  np.std(all_spacings),
                'spacing_variance': np.var(all_spacings),
                'spacing_min':  np.min(all_spacings),
                'spacing_max':  np.max(all_spacings)}
    return {'spacing_mean': 0, 'spacing_std': 0,
            'spacing_variance': 0, 'spacing_min': 0, 'spacing_max': 0}

def extract_size_features(binary_image):
    contours, _ = cv2.findContours(binary_image, cv2.RETR_EXTERNAL,
                                    cv2.CHAIN_APPROX_SIMPLE)
    heights, widths, aspects = [], [], []
    for c in contours:
        x, y, w, h = cv2.boundingRect(c)
        area = cv2.contourArea(c)
        if 20 < area < 5000 and 5 < h < 200 and 3 < w < 150:
            heights.append(h); widths.append(w)
            if h > 0: aspects.append(w / h)
    def stats(arr):
        if arr:
            return np.mean(arr), np.std(arr), np.var(arr), np.min(arr), np.max(arr)
        return 0, 0, 0, 0, 0
    hm, hs, hv, hmi, hma = stats(heights)
    wm, ws, wv, wmi, wma = stats(widths)
    am, as_, *_           = stats(aspects)
    return {
        'height_mean': hm, 'height_std': hs, 'height_variance': hv,
        'height_min':  hmi,'height_max': hma,
        'width_mean':  wm, 'width_std':  ws, 'width_variance':  wv,
        'width_min':   wmi,'width_max':  wma,
        'aspect_ratio_mean': am, 'aspect_ratio_std': as_,
        'num_letters_detected': len(heights)
    }

def extract_slant_features(binary_image):
    contours, _ = cv2.findContours(binary_image, cv2.RETR_EXTERNAL,
                                    cv2.CHAIN_APPROX_SIMPLE)
    angles = []
    for c in contours:
        if 50 < cv2.contourArea(c) < 3000 and len(c) >= 5:
            try:
                angle = cv2.fitEllipse(c)[2]
                if angle > 90: angle -= 180
                angles.append(angle)
            except: continue
    if len(angles) > 5:
        return {'slant_mean': np.mean(angles), 'slant_std': np.std(angles),
                'slant_variance': np.var(angles),
                'slant_range': np.max(angles) - np.min(angles),
                'num_slants_measured': len(angles)}, angles
    return {'slant_mean': 0, 'slant_std': 0, 'slant_variance': 0,
            'slant_range': 0, 'num_slants_measured': len(angles)}, angles

def extract_stroke_features(binary_image):
    if len(binary_image.shape) > 2:
        binary_image = cv2.cvtColor(binary_image, cv2.COLOR_BGR2GRAY)
    _, safe = cv2.threshold(binary_image, 127, 255, cv2.THRESH_BINARY)
    safe    = safe.astype(np.uint8)
    dist    = cv2.distanceTransform(safe, cv2.DIST_L2, 5)
    dist    = cv2.GaussianBlur(dist, (3, 3), 0)
    widths  = dist[safe > 0]
    if len(widths) > 0:
        return {'stroke_mean': float(np.mean(widths)),
                'stroke_std':  float(np.std(widths)),
                'stroke_variance': float(np.var(widths)),
                'stroke_min':  float(np.min(widths)),
                'stroke_max':  float(np.max(widths))}, dist
    return {'stroke_mean': 0, 'stroke_std': 0, 'stroke_variance': 0,
            'stroke_min': 0, 'stroke_max': 0}, dist

def extract_line_and_margin_features(binary_image):
    baselines = detect_text_lines(binary_image)
    if len(baselines) < 2:
        return {'line_straightness_score': 0,
                'margin_mean': 0, 'margin_std': 0, 'margin_variance': 0}
    line_devs, margins = [], []
    for bl in baselines:
        top    = max(0, bl - 30)
        bottom = min(binary_image.shape[0], bl + 30)
        region = binary_image[top:bottom, :]
        hproj  = np.sum(region, axis=0)
        txt    = np.where(hproj > 0)[0]
        if len(txt) > 10:
            ycoords = []
            for x in txt[::5]:
                col = region[:, x]
                ys  = np.where(col > 0)[0]
                if len(ys) > 0: ycoords.append(np.mean(ys))
            if len(ycoords) > 5: line_devs.append(np.std(ycoords))
        if len(txt) > 0: margins.append(txt[0])
    return {
        'line_straightness_score': np.mean(line_devs) if line_devs else 0,
        'margin_mean':     np.mean(margins) if len(margins) > 1 else 0,
        'margin_std':      np.std(margins)  if len(margins) > 1 else 0,
        'margin_variance': np.var(margins)  if len(margins) > 1 else 0,
    }

def extract_additional_features(binary_image, gray_image):
    edges = cv2.Canny(gray_image, 50, 150, apertureSize=3)
    lines = cv2.HoughLinesP(edges, 1, np.pi/180,
                             threshold=50, minLineLength=30, maxLineGap=10)
    h_lines = 0
    if lines is not None:
        for l in lines:
            x1,y1,x2,y2 = l[0]
            if abs(y2-y1) < 5 and abs(x2-x1) > 20: h_lines += 1
    baselines = detect_text_lines(binary_image)
    wpl = []
    for bl in baselines:
        top    = max(0, bl - 30)
        bottom = min(binary_image.shape[0], bl + 30)
        region = binary_image[top:bottom, :]
        n, _, stats, _ = cv2.connectedComponentsWithStats(region, connectivity=8)
        wc = sum(1 for i in range(1, n)
                 if stats[i, cv2.CC_STAT_AREA] > 100
                 and stats[i, cv2.CC_STAT_WIDTH] > 15)
        if wc > 0: wpl.append(wc)
    total   = binary_image.shape[0] * binary_image.shape[1]
    density = np.sum(binary_image > 0) / total
    return {
        'crossout_count':      h_lines,
        'words_per_line_mean': np.mean(wpl) if len(wpl) > 1 else 0,
        'words_per_line_std':  np.std(wpl)  if len(wpl) > 1 else 0,
        'text_density':        density
    }


def extract_all_visual_features(image_path):
    gray, binary, original = preprocess_image(image_path)
    if gray is None:
        return {f: 0 for f in [
            'baseline_cv', 'spacing_cv', 'height_cv', 'width_cv',
            'aspect_ratio_std', 'slant_std', 'stroke_cv', 'margin_cv',
            'line_straightness', 'words_per_line_std', 'text_density'
        ]}

    feats = {}

    # Baseline CV
    bf     = extract_baseline_features(binary)
    b_mean = bf['baseline_mean_deviation']
    feats['baseline_cv'] = (bf['baseline_std_deviation'] / b_mean) if b_mean > 0 else 0

    # Spacing CV
    sf     = extract_spacing_features(binary)
    s_mean = sf['spacing_mean']
    feats['spacing_cv'] = (sf['spacing_std'] / s_mean) if s_mean > 0 else 0

    # Size CV
    szf    = extract_size_features(binary)
    h_mean = szf['height_mean']
    w_mean = szf['width_mean']
    feats['height_cv']       = (szf['height_std'] / h_mean) if h_mean > 0 else 0
    feats['width_cv']        = (szf['width_std']  / w_mean) if w_mean > 0 else 0
    feats['aspect_ratio_std'] = szf['aspect_ratio_std']

    # Slant (already degrees — scale invariant, keep raw std)
    slf, _ = extract_slant_features(binary)
    feats['slant_std'] = slf['slant_std']

    # Stroke CV
    stf, _ = extract_stroke_features(binary)
    st_mean = stf['stroke_mean']
    feats['stroke_cv'] = (stf['stroke_std'] / st_mean) if st_mean > 0 else 0

    # Line & margin — FIXED: called once, both features extracted from same call
    lf = extract_line_and_margin_features(binary)
    m_mean = lf['margin_mean']
    feats['margin_cv']       = (lf['margin_std'] / m_mean) if m_mean > 0 else 0
    feats['line_straightness'] = lf['line_straightness_score']   # no duplicate call

    # Additional
    af = extract_additional_features(binary, gray)
    feats['words_per_line_std'] = af['words_per_line_std']
    feats['text_density']       = af['text_density']

    return feats


# =====================================================================================
# NOTEBOOK CODE (cell 5): linguistic proxy features (measured from the image only)
# =====================================================================================
from skimage.metrics import structural_similarity as ssim

def extract_linguistic_proxy_features(image_path):
    img = cv2.imread(image_path)
    if img is None:
        return None
    gray  = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8,8))
    gray  = clahe.apply(gray)
    _, binary = cv2.threshold(gray, 0, 255,
                              cv2.THRESH_BINARY_INV + cv2.THRESH_OTSU)
    h, w  = binary.shape
    feats = {}

    # 1. Reversal proxy
    contours, _ = cv2.findContours(binary, cv2.RETR_EXTERNAL,
                                   cv2.CHAIN_APPROX_SIMPLE)
    letter_contours = [c for c in contours
                       if 50 < cv2.contourArea(c) < 8000]
    mirror_scores = []
    for c in letter_contours:
        x, y, cw, ch = cv2.boundingRect(c)
        if cw < 8 or ch < 8: continue
        roi      = binary[y:y+ch, x:x+cw]
        roi_flip = cv2.flip(roi, 1)
        if roi.shape == roi_flip.shape and roi.size > 0:
            score = ssim(roi, roi_flip, data_range=255)
            mirror_scores.append(score)
    feats['reversal_mean_symmetry']  = np.mean(mirror_scores) if mirror_scores else 0
    feats['reversal_high_sym_ratio'] = (np.array(mirror_scores) > 0.75).mean() \
                                        if mirror_scores else 0

    # 2. Erasure / smudge detection
    gray_zone = ((gray > 50) & (gray < 200)).astype(np.uint8) * 255
    gray_zone = cv2.subtract(gray_zone, binary)
    feats['erasure_smudge_ratio'] = gray_zone.sum() / (255 * h * w)
    n_smudge, _, smudge_stats, _ = cv2.connectedComponentsWithStats(
        gray_zone, connectivity=8)
    feats['erasure_blob_count'] = sum(1 for s in smudge_stats[1:]
                                      if s[cv2.CC_STAT_AREA] > 30)

    # 3. Letter overlap / cramping
    if len(letter_contours) >= 2:
        boxes = sorted([cv2.boundingRect(c) for c in letter_contours],
                       key=lambda b: b[0])
        overlap_ratios = []
        for i in range(len(boxes) - 1):
            x1,y1,w1,h1 = boxes[i]
            x2,y2,w2,h2 = boxes[i+1]
            overlap_x = max(0, (x1+w1) - x2)
            if w1 > 0: overlap_ratios.append(overlap_x / w1)
        feats['letter_overlap_mean'] = np.mean(overlap_ratios) if overlap_ratios else 0
        feats['letter_overlap_max']  = np.max(overlap_ratios)  if overlap_ratios else 0
    else:
        feats['letter_overlap_mean'] = 0
        feats['letter_overlap_max']  = 0

    # 4. Fragment ratio
    all_areas = [cv2.contourArea(c) for c in contours if cv2.contourArea(c) > 5]
    if all_areas:
        median_area = np.median(all_areas)
        feats['fragment_ratio'] = sum(1 for a in all_areas
                                      if a < median_area * 0.2) / len(all_areas)
    else:
        feats['fragment_ratio'] = 0

    # 5. Word spacing irregularity
    horiz     = np.sum(binary, axis=0)
    smoothed  = gaussian_filter1d(horiz.astype(float), sigma=3)
    threshold = smoothed.max() * 0.05
    in_gap    = smoothed < threshold
    gap_lengths, count = [], 0
    for val in in_gap:
        if val: count += 1
        elif count > 5: gap_lengths.append(count); count = 0
    feats['word_gap_std']  = np.std(gap_lengths)  if len(gap_lengths) > 1 else 0
    feats['word_gap_mean'] = np.mean(gap_lengths) if gap_lengths else 0

    # 6. Line count & irregularity
    vert       = np.sum(binary, axis=1)
    smoothed_v = gaussian_filter1d(vert.astype(float), sigma=4)
    peaks, _   = find_peaks(smoothed_v,
                             height=smoothed_v.max()*0.1, distance=20)
    feats['line_count']       = len(peaks)
    feats['line_spacing_std'] = np.std(np.diff(peaks)) if len(peaks) > 2 else 0

    return feats



# =====================================================================================
# END OF NOTEBOOK CODE - API glue below
# =====================================================================================

MODEL_PATH = Path(__file__).parent / "model_bundle_final.pkl"
MODEL_VERSION = "v3"

VISUAL_FEATURES = [
    "baseline_cv", "spacing_cv", "height_cv", "width_cv", "aspect_ratio_std", "slant_std",
    "stroke_cv", "margin_cv", "line_straightness", "words_per_line_std", "text_density",
]
LINGUISTIC_FEATURES = [
    "reversal_mean_symmetry", "reversal_high_sym_ratio", "erasure_smudge_ratio", "erasure_blob_count",
    "letter_overlap_mean", "letter_overlap_max", "fragment_ratio", "word_gap_std", "word_gap_mean",
    "line_count", "line_spacing_std",
]
KNOWN_FEATURES = VISUAL_FEATURES + LINGUISTIC_FEATURES

MAX_LONG_SIDE = 4096      # memory guard only: photos up to this size (all 12 MP phone photos) are used exactly as they are;
                          # bigger ones (e.g. 50 MP) are shrunk to this size first so a free 512 MB server does not run out of memory
MAX_SHOWN_FEATURES = 8    # how many factors are returned for the results screen / PDF
FLAG_CONTRIB = 0.10       # a factor is "flagged" if it pushed the score toward risk by >= this (log-odds)

_bundle = None


def get_bundle() -> dict:
    """Load model_bundle_final.pkl once. Bundle = {'model', 'features'}."""
    global _bundle
    if _bundle is None:
        if not MODEL_PATH.exists():
            raise RuntimeError(
                f"Writing model not found at {MODEL_PATH}. Download model_bundle_final.pkl "
                "from the notebook output (Feature_Extraction/) into ran_api/ and redeploy."
            )
        try:
            b = joblib.load(str(MODEL_PATH))
        except Exception as e:
            raise RuntimeError(
                f"model_bundle_final.pkl could not be loaded ({type(e).__name__}: {str(e)[:150]}). "
                "It must be saved with the same scikit-learn version as requirements.txt (1.6.1)."
            ) from e
        if not isinstance(b, dict) or "model" not in b or "features" not in b:
            raise RuntimeError("model_bundle_final.pkl has an unexpected format "
                               "(expected {'model', 'features'}).")
        names = list(b["features"])
        unknown = [n for n in names if n not in KNOWN_FEATURES]
        if unknown:
            raise RuntimeError(f"model_bundle_final.pkl uses features this API cannot compute: {unknown}")
        n_in = getattr(b["model"], "n_features_in_", None)
        if n_in is not None and n_in != len(names):
            raise RuntimeError(f"model_bundle_final.pkl is inconsistent: model expects {n_in} features, "
                               f"bundle lists {len(names)}.")
        _bundle = b
    return _bundle


# ------------------------------------------------------------------------ explanations
# Each factor's push on the result is measured with a "what if" test: how much does the score move
# if this ONE factor is replaced by the typical value (the median of the training data, stored in the
# model's RobustScaler)? "flagged" therefore means "this factor pushed the score toward risk in THIS
# sample" - no hand-picked thresholds. The push can come from a high or a low raw value, so the wording
# is deliberately neutral about direction.
def _m(label, icon, desc, flag, ok):
    return {"label": label, "icon": icon, "description": desc, "high_means": flag, "low_means": ok, "threshold": 0.0}


# NOTE: the labels here must match _writingLabels in lib/services/session_report_loader.dart
# (the icons are names from _iconByName in writing_results_screen.dart).
FEATURE_META = {
    # ---- visual
    "baseline_cv": _m("Line Steadiness", "linear_scale", "How much the letters wobble up and down along a line.", "Writing sits less steadily on the line", "Writing sits steadily on the line"),
    "spacing_cv": _m("Letter Spacing", "space_bar", "How evenly letters and words are spaced.", "Spacing between letters stood out as uneven", "Spacing between letters looks even"),
    "height_cv": _m("Letter Size Consistency", "height", "How evenly sized the letters are.", "Letter sizes stood out as unusual", "Letter sizes look typical"),
    "width_cv": _m("Letter Width Consistency", "straighten", "How evenly wide the letters are.", "Letter widths stood out as unusual", "Letter widths look typical"),
    "aspect_ratio_std": _m("Letter Shape Consistency", "straighten", "How consistent the width-to-height shape of letters is.", "Letter shapes stood out as unusual", "Letter shapes look typical"),
    "slant_std": _m("Slant Consistency", "text_rotation_none", "How consistent the slant of letters is.", "Slant consistency stood out", "Slant consistency looks typical"),
    "stroke_cv": _m("Pen Control", "edit", "How even the thickness of the pen strokes is.", "Stroke evenness stood out", "Stroke evenness looks typical"),
    "margin_cv": _m("Margin Alignment", "format_indent_increase", "How consistently each line starts at the left.", "Left margin stood out as uneven", "Left margin looks even"),
    "line_straightness": _m("Line Straightness", "linear_scale", "How straight each line of writing runs.", "Line straightness stood out as unusual", "Line straightness looks typical"),
    "words_per_line_std": _m("Words per Line", "format_line_spacing", "How similar the number of words is from line to line.", "Words per line stood out as uneven", "Words per line looks typical"),
    "text_density": _m("Amount of Ink", "density_medium", "How much of the page is covered by writing.", "Amount of ink stood out", "Amount of ink looks typical"),
    # ---- linguistic proxies (measured from the picture, not by reading the words)
    "reversal_mean_symmetry": _m("Letter Symmetry", "compare_arrows", "How mirror-like the letter shapes are (a rough clue for reversed letters).", "Letter symmetry stood out", "Letter symmetry looks typical"),
    "reversal_high_sym_ratio": _m("Mirror-Like Letters", "compare_arrows", "Share of letters that look very mirror-like.", "Mirror-like letters stood out", "Mirror-like letters look typical"),
    "erasure_smudge_ratio": _m("Smudges", "cleaning_services", "How much of the page is covered by smudges or faint marks.", "Smudges stood out", "Few smudges"),
    "erasure_blob_count": _m("Erasure Marks", "cleaning_services", "How many rubbed-out or smudged spots there are.", "Erasure marks stood out", "Few erasure marks"),
    "letter_overlap_mean": _m("Touching Letters", "layers", "How much neighbouring letters overlap on average.", "Overlap between letters stood out", "Overlap between letters looks typical"),
    "letter_overlap_max": _m("Most Crowded Letters", "layers", "The most overlap found between two neighbouring letters.", "Crowded letters stood out", "Crowded letters look typical"),
    "fragment_ratio": _m("Broken / Tiny Marks", "broken_image", "Share of tiny separate marks (broken strokes or specks).", "Broken or tiny marks stood out", "Few broken or tiny marks"),
    "word_gap_std": _m("Word Spacing Regularity", "space_bar", "How evenly spaces are placed between words.", "Spacing between words stood out as uneven", "Spacing between words looks even"),
    "word_gap_mean": _m("Word Gap Size", "space_bar", "How wide the gaps between words are.", "Word gaps stood out", "Word gaps look typical"),
    "line_count": _m("Number of Lines", "format_line_spacing", "How many lines of writing were found.", "Number of lines stood out", "Number of lines looks typical"),
    "line_spacing_std": _m("Line Spacing", "format_line_spacing", "How evenly the lines are spaced from each other.", "Spacing between lines stood out as uneven", "Spacing between lines looks even"),
}


def _finite(v) -> bool:
    try:
        return math.isfinite(float(v))
    except (TypeError, ValueError):
        return False


def _logit(p):
    p = np.clip(np.asarray(p, float), 1e-6, 1 - 1e-6)
    return np.log(p / (1 - p))


def _contributions(model, x, names) -> dict:
    """Per-feature push on the log-odds via a what-if test (see note above). {} if not available."""
    try:
        center = np.asarray(model[0].center_, float)          # RobustScaler: training median per feature
        if len(center) != len(names):
            return {}
        rows = [x[0]]
        for k in range(len(names)):
            r = x[0].copy()
            r[k] = center[k]
            rows.append(r)
        p = model.predict_proba(np.vstack(rows))[:, 1]
        z = _logit(p)
        return {n: float(z[0] - z[k + 1]) for k, n in enumerate(names)}
    except Exception:
        return {}


def _risk(p: float):
    if p >= 0.70:
        return "High Risk", "#E74C3C"
    if p >= 0.50:
        return "Moderate Risk", "#E67E22"
    return "Low Risk", "#27AE60"


def _extract(image_path: str, names) -> dict:
    """Run the notebook extractors that the model's features need."""
    img = cv2.imread(image_path)
    if img is None:
        raise ValueError("That image could not be opened. Try taking the photo again.")
    tmp = None
    if max(img.shape[:2]) > MAX_LONG_SIDE:
        s = MAX_LONG_SIDE / max(img.shape[:2])
        img = cv2.resize(img, None, fx=s, fy=s, interpolation=cv2.INTER_AREA)
        fd, tmp = tempfile.mkstemp(suffix=".png")
        os.close(fd)
        cv2.imwrite(tmp, img, [cv2.IMWRITE_PNG_COMPRESSION, 1])
        image_path = tmp
    del img
    try:
        feats = {}
        if any(n in VISUAL_FEATURES for n in names):
            feats.update(extract_all_visual_features(image_path))
        if any(n in LINGUISTIC_FEATURES for n in names):
            ling = extract_linguistic_proxy_features(image_path)
            if ling is None:
                raise ValueError("That image could not be opened. Try taking the photo again.")
            feats.update(ling)
        return feats
    finally:
        if tmp:
            try:
                os.unlink(tmp)
            except OSError:
                pass


def analyse(image_path: str) -> dict:
    """Full v3 pipeline for one image. Raises ValueError (bad image -> HTTP 422) or
    RuntimeError (model missing / unusable -> HTTP 500)."""
    bundle = get_bundle()
    model, names = bundle["model"], list(bundle["features"])

    feats = _extract(image_path, names)
    values = [feats.get(k) for k in names]
    if not all(_finite(v) for v in values):
        raise ValueError("Not enough handwriting could be found in that photo. "
                         "Try a clearer, well-lit picture of the written page.")
    x = np.array([[float(v) for v in values]], float)

    p = float(model.predict_proba(x)[0, 1])
    risk_level, risk_color = _risk(p)

    contrib = _contributions(model, x, names)
    cands = [n for n in names if n in FEATURE_META]
    if contrib:
        cands.sort(key=lambda n: abs(contrib.get(n, 0.0)), reverse=True)
    shown = cands[:MAX_SHOWN_FEATURES]

    features = {n: round(float(feats[n]), 4) for n in shown}
    flags = {n: bool(contrib.get(n, 0.0) >= FLAG_CONTRIB) for n in shown}
    flagged_names = [FEATURE_META[n]["label"] for n in shown if flags[n]]

    if flagged_names:
        summary = (f"Compared with the samples this tool learned from, this writing stood out in "
                   f"{', '.join(flagged_names[:3])}" + (" and more" if len(flagged_names) > 3 else "")
                   + ". This is a screening signal, not a diagnosis.")
    else:
        summary = ("Nothing in this writing stood out strongly compared with the samples this tool "
                   "learned from. This is a screening signal, not a diagnosis.")

    return {
        "prediction": "dyslexic" if p >= 0.5 else "normal",
        "dyslexia_probability": round(p, 4),
        "risk_level": risk_level,
        "risk_color": risk_color,
        "features": features,
        "feature_flags": flags,
        "feature_meta": {n: FEATURE_META[n] for n in shown},
        "feature_contributions": {n: round(contrib[n], 4) for n in shown if n in contrib},
        "flagged_count": sum(flags.values()),
        "summary": summary,
        "transcript": None,          # this model does not read the words, so there is no transcript
        "model_version": MODEL_VERSION,
        "all_features": {n: round(float(feats[n]), 4) for n in names},
    }
