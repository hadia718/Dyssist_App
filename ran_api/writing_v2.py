"""
writing_v2.py - handwriting dyslexia-risk model v2 (from after-data-collection.ipynb)

Everything between the "NOTEBOOK CODE" markers is copied unchanged from the notebook so
that inference computes EXACTLY the same features the model was trained on:
  * section 4  -> extract_v2()            24 scale-free visual features
  * section 6  -> text_error_features()   13 written-vs-intended text features
  * section 7  -> Groq vision transcription (same prompt / size / temperature)
  * section 11 -> predict_proba on dyslexia_model_v2.pkl

Everything outside those markers is the API glue (model loading, explanations, JSON-safe output).

NOT A DIAGNOSIS. The score is a screening signal only.
"""

import os
import io
import re
import json
import time
import base64
import math
from pathlib import Path

import joblib

# =====================================================================================
# NOTEBOOK CODE (section 4): visual feature extractor v2
# =====================================================================================
import cv2, numpy as np
from PIL import Image
from scipy.signal import find_peaks
from skimage.morphology import skeletonize

Image.MAX_IMAGE_PIXELS = None
H_TARGET = 24.0           # typical letter height after normalisation (px)
LONG_SIDE_STAGE1 = 1400   # first working size

FEATURES_V2 = [
    # --- letter size consistency
    'h_cv', 'h_p90_p10', 'w_cv', 'aspect_cv',
    # --- baseline / line behaviour
    'baseline_wobble', 'line_slope_abs', 'line_slope_std', 'line_pitch_cv',
    # --- spacing
    'gap_cv_small', 'gap_cv_big', 'gap_big_frac', 'overlap_frac',
    # --- slant
    'slant_std', 'slant_mean',
    # --- stroke / pen control
    'stroke_w_mean', 'stroke_w_cv', 'endpoints_per_len', 'junctions_per_len',
    # --- fragmentation, corrections
    'speck_frac', 'heavy_ink_frac', 'strike_per_line',
    # --- layout regularity
    'left_margin_cv', 'right_edge_cv', 'line_len_cv',
]
CONTEXT = ['n_lines', 'n_main_comps', 'Hm_orig_px', 'ruled_frac', 'skew_deg', 'ink_dark_mean', 'img_w', 'img_h']


# ------------------------------------------------------------------ loading / preprocessing
def read_gray(path):
    im = Image.open(path)
    if im.mode in ('RGBA', 'LA', 'P'):              # transparent PNGs saved as .jpg exist in the data
        im = im.convert('RGBA')
        bg = Image.new('RGBA', im.size, (255, 255, 255, 255))
        bg.alpha_composite(im)
        im = bg
    return np.array(im.convert('L'))


def _resize_long_side(g, target):
    s = target / max(g.shape)
    interp = cv2.INTER_AREA if s < 1 else cv2.INTER_CUBIC
    return cv2.resize(g, None, fx=s, fy=s, interpolation=interp)


def flatten_background(g):
    k = max(15, int(min(g.shape) * 0.03)) | 1
    bg = cv2.morphologyEx(g, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k)))
    bg = cv2.GaussianBlur(bg, (0, 0), k / 3)
    flat = np.clip(g.astype(np.float32) / np.maximum(bg, 1) * 255, 0, 255).astype(np.uint8)
    return flat


def binarise(flat):
    t, _ = cv2.threshold(flat, 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU)
    t = float(np.clip(t, 110, 225))
    return (flat < t).astype(np.uint8)


def estimate_skew(binary, max_deg=8.0):
    """projection-profile skew search on a small copy"""
    s = 600 / max(binary.shape)
    small = cv2.resize(binary * 255, None, fx=s, fy=s, interpolation=cv2.INTER_AREA)
    h, w = small.shape
    best, best_a = -1, 0.0
    for a in np.arange(-max_deg, max_deg + 0.01, 0.5):
        M = cv2.getRotationMatrix2D((w / 2, h / 2), a, 1.0)
        r = cv2.warpAffine(small, M, (w, h), flags=cv2.INTER_LINEAR)
        prof = r.sum(1).astype(np.float64)
        score = np.var(np.diff(prof))
        if score > best:
            best, best_a = score, a
    return best_a


def rotate(img, a, fill):
    h, w = img.shape
    M = cv2.getRotationMatrix2D((w / 2, h / 2), a, 1.0)
    return cv2.warpAffine(img, M, (w, h), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=fill)


def remove_rules(b):
    """delete long horizontal / vertical straight ink (printed ruled lines, margins). returns cleaned, ruled_frac"""
    h, w = b.shape
    kx = max(31, int(0.10 * w))
    ky = max(31, int(0.25 * h))
    hor = cv2.morphologyEx(b, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_RECT, (kx, 1)))
    ver = cv2.morphologyEx(b, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_RECT, (1, ky)))
    rules = cv2.dilate(hor, np.ones((5, 1), np.uint8)) | cv2.dilate(ver, np.ones((1, 5), np.uint8))
    out = b & (1 - rules)
    # restore pen strokes that CROSS a rule: ink exists above and below the removed band -> vertical closing
    closed = cv2.morphologyEx(out, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_RECT, (1, 13)))
    out = out | (closed & rules & b)
    out = cv2.morphologyEx(out, cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8))
    return out, float(rules.sum()) / max(1, b.sum())


def letter_height(b):
    n, lab, st, cen = cv2.connectedComponentsWithStats(b, connectivity=8)
    hs = st[1:, cv2.CC_STAT_HEIGHT]
    ar = st[1:, cv2.CC_STAT_AREA]
    ok = (hs >= 6) & (ar >= 15)
    if ok.sum() < 5:
        return None
    return float(np.percentile(hs[ok], 60))


def preprocess(path):
    g = read_gray(path)
    h0, w0 = g.shape
    g1 = _resize_long_side(g, LONG_SIDE_STAGE1)
    flat = flatten_background(g1)
    b = binarise(flat)
    skew = estimate_skew(b)
    flat = rotate(flat, skew, 255)
    b = binarise(flat)
    b, _ = remove_rules(b)
    Hm = letter_height(b)
    if Hm is None:
        return None
    scale = float(np.clip(H_TARGET / Hm, 0.25, 4.0))
    if max(flat.shape) * scale > 2600:
        scale = 2600 / max(flat.shape)
    interp = cv2.INTER_AREA if scale < 1 else cv2.INTER_CUBIC
    flat2 = cv2.resize(flat, None, fx=scale, fy=scale, interpolation=interp)
    b2 = binarise(flat2)
    b2, ruled_frac = remove_rules(b2)
    n, lab, st, _ = cv2.connectedComponentsWithStats(b2, connectivity=8)          # drop specks
    keep = np.zeros(n, bool)
    keep[1:] = st[1:, cv2.CC_STAT_AREA] >= 10
    b2 = keep[lab].astype(np.uint8)
    Hm2 = letter_height(b2) or H_TARGET
    # original-pixel letter height (context only): Hm measured at stage-1 scale, mapped back to original px
    Hm_orig = Hm / (LONG_SIDE_STAGE1 / max(h0, w0))
    return dict(flat=flat2, bin=b2, Hm=Hm2, skew=skew, ruled_frac=ruled_frac, Hm_orig=Hm_orig, w=w0, h=h0)


# ------------------------------------------------------------------ helpers
def _cv(x):
    x = np.asarray(x, float)
    return float(np.std(x) / np.mean(x)) if len(x) >= 3 and np.mean(x) > 1e-9 else np.nan


def _theil_sen(x, y):
    n = len(x)
    if n < 4:
        return np.nan, np.nan
    i, j = np.triu_indices(n, 1)
    dx = x[j] - x[i]
    ok = np.abs(dx) > 1e-6
    if ok.sum() == 0:
        return 0.0, float(np.median(y))
    slope = float(np.median((y[j] - y[i])[ok] / dx[ok]))
    icpt = float(np.median(y - slope * x))
    return slope, icpt


def segment_lines(b, Hm, comps):
    """assign components to text lines via smoothed row profile. returns list of index arrays"""
    prof = b.sum(1).astype(np.float64)
    k = int(max(3, 0.5 * Hm)) | 1
    sm = np.convolve(prof, np.hanning(4 * k + 1) / np.hanning(4 * k + 1).sum(), mode='same')
    if sm.max() <= 0:
        return []
    peaks, _ = find_peaks(sm, distance=max(3, int(1.1 * Hm)), prominence=0.15 * sm.max())
    if len(peaks) == 0:
        return []
    cy = comps[:, 1] + comps[:, 3] / 2.0
    lab = np.argmin(np.abs(cy[:, None] - peaks[None, :]), axis=1)
    lines = [np.where(lab == i)[0] for i in range(len(peaks))]
    return [l for l in lines if len(l) >= 4]


# ------------------------------------------------------------------ main extractor
def extract_v2(path, return_debug=False):
    out = {k: np.nan for k in FEATURES_V2 + CONTEXT}
    P = preprocess(path)
    if P is None:
        return (out, None) if return_debug else out
    flat, b, Hm = P['flat'], P['bin'], P['Hm']
    out.update(Hm_orig_px=P['Hm_orig'], ruled_frac=P['ruled_frac'], skew_deg=P['skew'], img_w=P['w'], img_h=P['h'])

    n, lab, st, cen = cv2.connectedComponentsWithStats(b, connectivity=8)
    x, y, w, h, a = [st[1:, i] for i in range(5)]
    comps = np.stack([x, y, w, h, a], 1).astype(float)
    main = (h >= 0.4 * Hm) & (a >= 0.05 * Hm * Hm) & (h <= 4 * Hm) & (w <= 12 * Hm)   # letter/word-like
    out['n_main_comps'] = int(main.sum())
    out['speck_frac'] = float((h < 0.4 * Hm).sum() / max(1, len(h)))
    if main.sum() < 8:
        return (out, None) if return_debug else out
    M = comps[main]
    out['ink_dark_mean'] = float(1 - flat[b > 0].mean() / 255.0)

    # ---- size consistency
    hn, wn = M[:, 3] / Hm, M[:, 2] / Hm
    out['h_cv'] = _cv(hn)
    out['h_p90_p10'] = float(np.percentile(hn, 90) / max(np.percentile(hn, 10), 1e-3))
    out['w_cv'] = _cv(wn)
    out['aspect_cv'] = _cv(M[:, 2] / M[:, 3])

    # ---- lines / baseline
    lines = segment_lines(b, Hm, M)
    out['n_lines'] = len(lines)
    wob, slopes, icp_mid, xl, xr = [], [], [], [], []
    midx = b.shape[1] / 2.0
    gaps_small, gaps_big, n_gap, n_overlap = [], [], 0, 0
    for li in lines:
        L = M[li]
        order = np.argsort(L[:, 0]); L = L[order]
        cx = L[:, 0] + L[:, 2] / 2
        bottom = L[:, 1] + L[:, 3]
        s, ic = _theil_sen(cx, bottom)
        if not np.isnan(s):
            res = bottom - (s * cx + ic)
            wob.append(1.4826 * np.median(np.abs(res - np.median(res))) / Hm)
            slopes.append(np.degrees(np.arctan(s)))
            icp_mid.append(s * midx + ic)
        xl.append(L[0, 0]); xr.append((L[:, 0] + L[:, 2]).max())
        g = (L[1:, 0] - (L[:-1, 0] + L[:-1, 2])) / Hm
        g = g[np.isfinite(g)]
        n_gap += len(g); n_overlap += int((g <= 0).sum())
        gaps_small += list(g[(g > 0) & (g <= 0.6)])
        gaps_big += list(g[(g > 0.6) & (g <= 6)])
    if wob:
        out['baseline_wobble'] = float(np.mean(wob))
        out['line_slope_abs'] = float(np.mean(np.abs(slopes)))
        out['line_slope_std'] = float(np.std(slopes)) if len(slopes) >= 2 else np.nan
    if len(icp_mid) >= 3:
        out['line_pitch_cv'] = _cv(np.diff(np.sort(icp_mid)))
    if n_gap:
        out['gap_big_frac'] = float(len(gaps_big) / n_gap)
        out['overlap_frac'] = float(n_overlap / n_gap)
    out['gap_cv_small'] = _cv(gaps_small)
    out['gap_cv_big'] = _cv(gaps_big)
    if len(xl) >= 3:
        Wt = max(np.median(xr) - np.median(xl), 5 * Hm)
        out['left_margin_cv'] = float(np.std(xl) / Wt)
        out['right_edge_cv'] = float(np.std(xr) / Wt)
        out['line_len_cv'] = _cv(np.array(xr) - np.array(xl))

    # ---- slant (stroke orientation from image gradients, ink region only)
    f = cv2.GaussianBlur(flat.astype(np.float32), (0, 0), 1.0)
    gx = cv2.Sobel(f, cv2.CV_32F, 1, 0, ksize=3); gy = cv2.Sobel(f, cv2.CV_32F, 0, 1, ksize=3)
    mag = np.hypot(gx, gy)
    mask = cv2.dilate(b, np.ones((3, 3), np.uint8)) > 0
    if mask.sum() > 200:
        thr = np.percentile(mag[mask], 60)
        sel = mask & (mag >= thr)
        dev = ((np.degrees(np.arctan2(gy[sel], gx[sel])) + 90) % 180) - 90       # 0 = vertical stroke
        wgt = mag[sel]
        keep = np.abs(dev) <= 40
        if keep.sum() > 100:
            d, ww = dev[keep], wgt[keep]
            mu = np.average(d, weights=ww)
            out['slant_mean'] = float(mu)
            out['slant_std'] = float(np.sqrt(np.average((d - mu) ** 2, weights=ww)))

    # ---- stroke width & skeleton topology
    bs = (b > 0)
    skel = skeletonize(bs)
    sk_len = int(skel.sum())
    if sk_len > 30:
        dist = cv2.distanceTransform(b.astype(np.uint8), cv2.DIST_L2, 3)
        sw = 2 * dist[skel] / Hm
        out['stroke_w_mean'] = float(np.mean(sw))
        out['stroke_w_cv'] = _cv(sw)
        nb = cv2.filter2D(skel.astype(np.uint8), -1, np.ones((3, 3), np.float32), borderType=cv2.BORDER_CONSTANT) - 1
        unit = sk_len / Hm
        out['endpoints_per_len'] = float(((nb == 1) & skel).sum() / unit)
        out['junctions_per_len'] = float(((nb >= 3) & skel).sum() / unit)

    # ---- corrections: dense ink patches + long strokes inside text
    win = max(5, int(Hm))
    dens = cv2.blur(b.astype(np.float32), (win, win))
    out['heavy_ink_frac'] = float(((dens > 0.55) & bs).sum() / max(1, bs.sum()))
    strike = cv2.morphologyEx(b, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_RECT, (int(1.5 * Hm), 1)))
    ns = cv2.connectedComponentsWithStats(strike, connectivity=8)[0] - 1
    out['strike_per_line'] = float(ns / max(1, len(lines)))

    if return_debug:
        return out, dict(P=P, lines=lines, M=M)
    return out


# =====================================================================================
# NOTEBOOK CODE (section 6): linguistic features from written-vs-intended text
# =====================================================================================
from collections import Counter  # noqa: F401

REVERSAL_PAIRS = {frozenset(p) for p in [('b', 'd'), ('p', 'q'), ('b', 'p'), ('d', 'q'), ('m', 'w'), ('n', 'u'), ('6', '9')]}
WORD_RE = re.compile(r"[A-Za-z0-9']+")


def words(s, lower=True):
    w = WORD_RE.findall(s)
    return [x.lower() for x in w] if lower else w


def _dp_align(a, b):
    """Levenshtein alignment of two sequences -> list of (op, a_item, b_item); op in {'=','S','D','I'}"""
    n, m = len(a), len(b)
    D = [[0] * (m + 1) for _ in range(n + 1)]
    for i in range(n + 1): D[i][0] = i
    for j in range(m + 1): D[0][j] = j
    for i in range(1, n + 1):
        for j in range(1, m + 1):
            D[i][j] = min(D[i - 1][j] + 1, D[i][j - 1] + 1, D[i - 1][j - 1] + (a[i - 1] != b[j - 1]))
    ops, i, j = [], n, m
    while i > 0 or j > 0:
        if i > 0 and j > 0 and D[i][j] == D[i - 1][j - 1] + (a[i - 1] != b[j - 1]):
            ops.append(('=' if a[i - 1] == b[j - 1] else 'S', a[i - 1], b[j - 1])); i -= 1; j -= 1
        elif i > 0 and D[i][j] == D[i - 1][j] + 1:
            ops.append(('D', a[i - 1], None)); i -= 1      # in reference, missing in writing
        else:
            ops.append(('I', None, b[j - 1])); j -= 1      # extra in writing
    return ops[::-1]


def text_error_features(written, reference):
    """written, reference: strings. Returns dict of rates (all >= 0). Keep original case in `written`."""
    ref_w, wr_w = words(reference), words(written)
    wr_raw = words(written, lower=False)
    n_ref = max(1, len(ref_w))
    ops = _dp_align(ref_w, wr_w)
    S = sum(o[0] == 'S' for o in ops); Dl = sum(o[0] == 'D' for o in ops); I = sum(o[0] == 'I' for o in ops)
    f = {
        'wer': (S + Dl + I) / n_ref,
        'word_acc': sum(o[0] == '=' for o in ops) / n_ref,
        'omit_rate': Dl / n_ref,
        'insert_rate': I / n_ref,
    }
    # merged words ('bluepen' for 'blue pen')  /  split words ('to day' for 'today')
    ref_pairs = {a + b for a, b in zip(ref_w, ref_w[1:])}
    f['merged_word_rate'] = sum(w in ref_pairs for w in wr_w) / n_ref
    wr_pairs = {a + b for a, b in zip(wr_w, wr_w[1:])}
    f['split_word_rate'] = sum(w in wr_pairs for w in ref_w) / n_ref
    # character-level analysis on substituted word pairs
    ch_sub = ch_rev = ch_ins = ch_del = ch_trans = 0
    n_chars = max(1, sum(len(w) for w in ref_w))
    for op, r, w in ops:
        if op != 'S':
            continue
        if len(r) == len(w) and sum(x != y for x, y in zip(r, w)) == 2:
            idx = [k for k, (x, y) in enumerate(zip(r, w)) if x != y]
            if idx[1] == idx[0] + 1 and r[idx[0]] == w[idx[1]] and r[idx[1]] == w[idx[0]]:
                ch_trans += 1
                continue
        for c_op, rc, wc in _dp_align(list(r), list(w)):
            if c_op == 'S':
                ch_sub += 1
                if frozenset((rc, wc)) in REVERSAL_PAIRS: ch_rev += 1
            elif c_op == 'D': ch_del += 1
            elif c_op == 'I': ch_ins += 1
    f.update(char_sub_rate=ch_sub / n_chars, char_del_rate=ch_del / n_chars, char_ins_rate=ch_ins / n_chars,
             reversal_conf_rate=ch_rev / n_chars, transposition_rate=ch_trans / n_ref)
    # capitalisation irregularity: upper-case INSIDE a word, or capitalised word mid-sentence when reference is lower-case
    inside = sum(any(c.isupper() for c in w[1:]) for w in wr_raw)
    sent_start = True; mid_caps = 0
    for tok in re.findall(r"[A-Za-z0-9']+|[.!?]", written):
        if tok in '.!?':
            sent_start = True; continue
        if not sent_start and tok[0].isupper() and tok != 'I':
            mid_caps += 1
        sent_start = False
    f['case_inside_word_rate'] = inside / max(1, len(wr_raw))
    f['case_mid_sentence_rate'] = mid_caps / max(1, len(wr_raw))
    return f


# =====================================================================================
# END OF NOTEBOOK CODE (sections 4 and 6) - API glue below
# =====================================================================================

# The notebook disables PIL's size guard; on a public API keep a (generous) cap against decompression bombs.
Image.MAX_IMAGE_PIXELS = 200_000_000

MODEL_PATH = Path(__file__).parent / "dyslexia_model_v2.pkl"
MODEL_VERSION = "v2"

TEXT_FEATURES = [
    "wer", "word_acc", "omit_rate", "insert_rate", "merged_word_rate", "split_word_rate",
    "char_sub_rate", "char_del_rate", "char_ins_rate", "reversal_conf_rate",
    "transposition_rate", "case_inside_word_rate", "case_mid_sentence_rate",
]

MIN_MAIN_COMPONENTS = 8      # extract_v2 returns all-NaN below this; we refuse such images
MAX_SHOWN_FEATURES = 8       # how many factors are returned for the results screen / PDF
FLAG_CONTRIB = 0.10          # a factor is "flagged" if it pushed the score toward risk by >= this
                             # (log-odds units, = coefficient x standardised value)

_bundle = None


class TranscriptionError(RuntimeError):
    """The vision LLM could not read the image (rate limit, outage, bad JSON)."""


def get_bundle() -> dict:
    """Load dyslexia_model_v2.pkl once. Bundle = {'model', 'features', 'text_source'}."""
    global _bundle
    if _bundle is None:
        if not MODEL_PATH.exists():
            raise RuntimeError(
                f"Writing model not found at {MODEL_PATH}. Download dyslexia_model_v2.pkl "
                "from the notebook output (Feature_Extraction_v2/) into ran_api/ and redeploy."
            )
        b = joblib.load(str(MODEL_PATH))
        if not isinstance(b, dict) or "model" not in b or "features" not in b:
            raise RuntimeError("dyslexia_model_v2.pkl has an unexpected format "
                               "(expected {'model', 'features', 'text_source'}).")
        _bundle = b
    return _bundle


# ------------------------------------------------------------------------ explanations
# The final model is a logistic regression, so each factor's push on the result is exactly
# coefficient x standardised value. "flagged" therefore means "this factor pushed the score
# toward risk in THIS sample" - no hand-picked thresholds. Because the push can come from a
# high or a low raw value, the wording is deliberately neutral about direction.
def _m(label, icon, desc, flag, ok):
    return {"label": label, "icon": icon, "description": desc, "high_means": flag, "low_means": ok, "threshold": 0.0}

FEATURE_META = {
    # ---- visual
    "h_cv": _m("Letter Size Consistency", "height", "How evenly sized the letters are, relative to the writer's own letter height.", "Letter sizes stood out as unusual", "Letter sizes look typical"),
    "h_p90_p10": _m("Letter Size Range", "height", "Spread between the tallest and shortest letters.", "Range of letter sizes stood out", "Range of letter sizes looks typical"),
    "w_cv": _m("Letter Width Consistency", "straighten", "How evenly wide the letters are.", "Letter widths stood out as unusual", "Letter widths look typical"),
    "aspect_cv": _m("Letter Shape Consistency", "straighten", "How consistent the width-to-height shape of letters is.", "Letter shapes stood out as unusual", "Letter shapes look typical"),
    "baseline_wobble": _m("Line Steadiness", "linear_scale", "How much letters wobble up and down along a line.", "Writing sits less steadily on the line", "Writing sits steadily on the line"),
    "line_slope_abs": _m("Line Slope", "linear_scale", "How much lines of writing slope up or down.", "Line slope stood out as unusual", "Line slope looks typical"),
    "line_slope_std": _m("Line Slope Variation", "linear_scale", "How much the slope changes from line to line.", "Slope varies between lines more than typical", "Slope is consistent between lines"),
    "line_pitch_cv": _m("Line Spacing", "format_line_spacing", "How evenly lines are spaced from each other.", "Spacing between lines stood out as uneven", "Spacing between lines looks even"),
    "gap_cv_small": _m("Letter Spacing", "space_bar", "How evenly letters are spaced inside words.", "Spacing inside words stood out", "Spacing inside words looks typical"),
    "gap_cv_big": _m("Word Spacing Regularity", "space_bar", "How evenly spaces are placed between words.", "Spacing between words stood out as uneven", "Spacing between words looks even"),
    "gap_big_frac": _m("Word Gaps", "space_bar", "How often a clear word gap appears.", "Word-gap pattern stood out", "Word-gap pattern looks typical"),
    "overlap_frac": _m("Touching Letters", "layers", "How often neighbouring letters or words overlap.", "Overlap between letters stood out", "Overlap between letters looks typical"),
    "slant_std": _m("Slant Consistency", "text_rotation_none", "How consistent the slant of strokes is.", "Slant consistency stood out", "Slant consistency looks typical"),
    "slant_mean": _m("Writing Slant", "text_rotation_none", "Average lean of the writing.", "Writing slant differs from typical samples", "Writing slant looks typical"),
    "stroke_w_mean": _m("Pen Pressure (Stroke Width)", "edit", "Average thickness of pen strokes.", "Stroke thickness stood out", "Stroke thickness looks typical"),
    "stroke_w_cv": _m("Pen Control", "edit", "How even the stroke thickness is.", "Stroke evenness stood out", "Stroke evenness looks typical"),
    "endpoints_per_len": _m("Stroke Endings", "adjust", "How many stroke ends there are per unit of writing.", "Stroke-ending pattern stood out", "Stroke-ending pattern looks typical"),
    "junctions_per_len": _m("Stroke Crossings", "adjust", "How many stroke crossings there are per unit of writing.", "Stroke-crossing pattern stood out", "Stroke-crossing pattern looks typical"),
    "speck_frac": _m("Broken / Tiny Marks", "broken_image", "Share of tiny separate marks (broken strokes or specks).", "Broken or tiny marks stood out", "Few broken or tiny marks"),
    "heavy_ink_frac": _m("Heavy Ink Patches", "density_medium", "Share of ink in very dense patches (overwriting or smudges).", "Dense ink patches stood out", "Few dense ink patches"),
    "strike_per_line": _m("Crossed-Out Words", "cleaning_services", "Long strokes through text, such as crossing out.", "Crossing-out stood out", "Little crossing-out"),
    "left_margin_cv": _m("Margin Alignment", "format_indent_increase", "How consistently each line starts at the left.", "Left margin stood out as uneven", "Left margin looks even"),
    "right_edge_cv": _m("Right Edge Alignment", "format_indent_increase", "How consistently lines end on the right.", "Line endings stood out as uneven", "Line endings look even"),
    "line_len_cv": _m("Line Length", "format_line_spacing", "How similar the lengths of lines are.", "Line lengths stood out as uneven", "Line lengths look typical"),
    # ---- text (written vs intended, read by the vision model)
    "wer": _m("Word Errors", "spellcheck", "Share of words that differ from the intended sentence.", "Word errors stood out", "Word errors look typical"),
    "word_acc": _m("Words Correct", "spellcheck", "Share of intended words written correctly.", "Share of correct words stood out", "Share of correct words looks typical"),
    "omit_rate": _m("Missing Words", "remove_circle_outline", "Words from the intended text that were left out.", "Missing words stood out", "Few missing words"),
    "insert_rate": _m("Extra Words", "add_circle_outline", "Words written that were not in the intended text.", "Extra words stood out", "Few extra words"),
    "merged_word_rate": _m("Run-Together Words", "compare_arrows", "Two words written as one.", "Run-together words stood out", "Few run-together words"),
    "split_word_rate": _m("Split Words", "compare_arrows", "One word written as two.", "Split words stood out", "Few split words"),
    "char_sub_rate": _m("Letter Swaps", "swap_horiz", "Letters replaced by other letters.", "Letter swaps stood out", "Few letter swaps"),
    "char_del_rate": _m("Missing Letters", "remove_circle_outline", "Letters left out of words.", "Missing letters stood out", "Few missing letters"),
    "char_ins_rate": _m("Extra Letters", "add_circle_outline", "Extra letters added to words.", "Extra letters stood out", "Few extra letters"),
    "reversal_conf_rate": _m("Letter Reversals (b/d, p/q ...)", "compare_arrows", "Look-alike letters mixed up, such as b/d, p/q, m/w, n/u.", "Look-alike letter mix-ups stood out", "Few look-alike letter mix-ups"),
    "transposition_rate": _m("Swapped Letter Order", "swap_horiz", "Neighbouring letters in the wrong order, like 'form' for 'from'.", "Swapped letter order stood out", "Few swapped-order letters"),
    "case_inside_word_rate": _m("Capitals Inside Words", "text_fields", "Capital letters in the middle of words.", "Capitals inside words stood out", "Few capitals inside words"),
    "case_mid_sentence_rate": _m("Capitals Mid-Sentence", "text_fields", "Capital letters where a lower-case letter is expected.", "Mid-sentence capitals stood out", "Few mid-sentence capitals"),
}


def _finite(v) -> bool:
    return v is not None and isinstance(v, (int, float)) and math.isfinite(float(v))


# ------------------------------------------------------------------ Groq transcription
# Same prompt, image size, JPEG quality, temperature and token cap as notebook section 7, so the
# text features at inference are produced the same way as the ones the model was trained on.
GROQ_VISION_MODEL = os.environ.get("GROQ_VISION_MODEL", "qwen/qwen3.8-27b")   # notebook value; keep the SAME model as training
MAX_OUT = 800

PROMPT = """You are helping with a handwriting research study on children's spelling.
Look at the handwritten text in the image and return ONLY a JSON object with these keys:
  "verbatim"  : the text EXACTLY as written, letter by letter. Keep every misspelling, missing word, wrong capital letter,
                run-together or split word. Do NOT correct anything. If a letter looks like a mirrored/reversed letter, write the letter it
                most looks like (e.g. a backwards b that looks like d -> "d").
  "intended"  : the sentence(s) the writer most likely meant, with correct spelling and capitalisation.
  "legibility": integer 1 (unreadable) to 5 (perfectly clear).
  "struck_out_words": integer count of words that are crossed out.
Ignore printed text such as worksheet titles or instructions."""


def _jpeg_b64(path, max_side=1600):
    im = Image.open(path)
    if im.mode in ('RGBA', 'LA', 'P'):
        im = im.convert('RGBA'); bg = Image.new('RGBA', im.size, (255, 255, 255, 255)); bg.alpha_composite(im); im = bg
    im = im.convert('RGB'); s = max_side / max(im.size)
    if s < 1: im = im.resize((int(im.width * s), int(im.height * s)))
    buf = io.BytesIO(); im.save(buf, format='JPEG', quality=90)
    return base64.b64encode(buf.getvalue()).decode()


def _parse_llm_json(txt):
    m = re.search(r'\{.*\}', txt, re.S)
    d = json.loads(m.group(0))
    return dict(verbatim=str(d.get('verbatim', '')), intended=str(d.get('intended', '')),
                legibility=d.get('legibility'), struck_out_words=d.get('struck_out_words'))


def _wait_from_msg(msg, default):
    m = re.search(r'try again in\s+(?:(\d+)m)?\s*([\d.]+)(ms|s)', msg)
    if not m:
        return default
    sec = (int(m.group(1) or 0) * 60) + float(m.group(2)) / (1000 if m.group(3) == 'ms' else 1)
    return sec + 1


def transcribe_one(client, path, model=None, retries=3, max_wait=20):
    """Return {'verbatim','intended','legibility','struck_out_words'} or raise TranscriptionError."""
    model = model or GROQ_VISION_MODEL
    b64 = _jpeg_b64(path)
    last = ""
    for a in range(retries):
        try:
            r = client.chat.completions.create(
                model=model, temperature=0, max_tokens=MAX_OUT, response_format={'type': 'json_object'},
                messages=[{'role': 'user', 'content': [
                    {'type': 'text', 'text': PROMPT},
                    {'type': 'image_url', 'image_url': {'url': f'data:image/jpeg;base64,{b64}'}}]}])
            return _parse_llm_json(r.choices[0].message.content)
        except Exception as e:                       # rate limit, bad JSON, network ...
            last = str(e)
            if 'per day' in last.lower() or 'TPD' in last:
                break                                # daily quota: retrying will not help
            if a < retries - 1:
                time.sleep(min(max_wait, _wait_from_msg(last, 3 * (a + 1))))
    raise TranscriptionError(f"Could not read the handwriting text: {last[:200]}")


# ------------------------------------------------------------------------ scoring
def _contributions(model, x, names) -> dict:
    """Per-feature push on the log-odds (logistic regression only). {} if not available."""
    try:
        z = model[:-1].transform(x)[0]
        coef = model[-1].coef_[0]
        if len(z) != len(coef) or len(z) != len(names):
            return {}
        return {n: float(c * v) for n, c, v in zip(names, coef, z)}
    except Exception:
        return {}


def _risk(p: float):
    if p >= 0.70:
        return "High Risk", "#E74C3C"
    if p >= 0.50:
        return "Moderate Risk", "#E67E22"
    return "Low Risk", "#27AE60"


def analyse(image_path: str, groq_client) -> dict:
    """Full v2 pipeline for one image. Raises ValueError (bad image -> HTTP 422),
    TranscriptionError (-> 503) or RuntimeError (model missing -> 500)."""
    bundle = get_bundle()
    model, names = bundle["model"], list(bundle["features"])

    feats = extract_v2(image_path)
    n_main = feats.get("n_main_comps")
    if not _finite(n_main) or n_main < MIN_MAIN_COMPONENTS:
        raise ValueError("Not enough handwriting could be found in that photo. "
                         "Try a clearer, well-lit picture of the written page.")

    transcript = None
    if any(n in TEXT_FEATURES for n in names):
        t = transcribe_one(groq_client, image_path)
        if len(re.findall(r"[A-Za-z0-9]", t["verbatim"])) < 2:
            raise ValueError("Couldn't read any handwriting in that photo. "
                             "Try a clearer, well-lit picture of the written page.")
        feats.update(text_error_features(t["verbatim"], t["intended"]))
        transcript = {"written": t["verbatim"], "intended": t["intended"]}

    x = np.array([[feats.get(k, np.nan) for k in names]], float)
    p = float(model.predict_proba(x)[0, 1])
    risk_level, risk_color = _risk(p)

    contrib = _contributions(model, x, names)
    cands = [n for n in names if n in FEATURE_META and _finite(feats.get(n))]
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
        "transcript": transcript,
        "model_version": MODEL_VERSION,
        "all_features": {k: round(float(v), 4) for k, v in feats.items()
                         if k in names and _finite(v)},
    }
