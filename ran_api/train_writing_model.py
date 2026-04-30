"""
train_writing_model.py
======================
Run this script to train the SVM-RBF model from your dataset
and save it as writing_model.pkl in the same directory.

Usage:
    python train_writing_model.py --dataset /path/to/images --output ./writing_model.pkl

Dataset structure expected:
    /path/to/images/
        dyslexic/
            img1.jpg
            img2.jpg
            ...
        normal/
            img1.jpg
            img2.jpg
            ...
"""

import argparse
import os
import sys
from pathlib import Path

import cv2
import joblib
import numpy as np
from scipy.ndimage import gaussian_filter1d
from scipy.signal import find_peaks
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler
from sklearn.svm import SVC
from sklearn.model_selection import cross_val_score, StratifiedKFold
from sklearn.metrics import classification_report, roc_auc_score


# ─── Feature extraction (mirrors main.py exactly) ─────────────────────────────

def preprocess_writing_image(image_path: str):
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
    proj = np.sum(binary_image, axis=1)
    smoothed = gaussian_filter1d(proj.astype(float), sigma=2)
    peaks, _ = find_peaks(smoothed, height=np.max(smoothed) * 0.1, distance=20)
    return peaks


def extract_height_cv(binary):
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
    total = binary.shape[0] * binary.shape[1]
    return float(np.sum(binary > 0) / total) if total > 0 else 0.0


def extract_fragment_ratio(binary):
    contours, _ = cv2.findContours(binary, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    all_areas = [cv2.contourArea(c) for c in contours if cv2.contourArea(c) > 5]
    if not all_areas:
        return 0.0
    median_area = np.median(all_areas)
    fragments = sum(1 for a in all_areas if a < median_area * 0.2)
    return float(fragments / len(all_areas))


def extract_word_gap_std(binary):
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


def extract_line_spacing_std(binary):
    baselines = detect_text_lines(binary)
    if len(baselines) < 3:
        return 0.0
    return float(np.std(np.diff(baselines)))


def extract_features(image_path: str):
    gray, binary = preprocess_writing_image(image_path)
    if gray is None or binary is None:
        return None
    return [
        extract_height_cv(binary),
        extract_margin_cv(binary),
        extract_line_straightness(binary),
        extract_text_density(binary),
        extract_fragment_ratio(binary),
        extract_word_gap_std(binary),
        extract_line_spacing_std(binary),
    ]


# ─── Dataset loading ───────────────────────────────────────────────────────────

def load_dataset(dataset_dir: str):
    EXTENSIONS = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}
    X, y = [], []
    skipped = 0

    for label, class_name in [(1, "dyslexic"), (0, "normal")]:
        class_dir = Path(dataset_dir) / class_name
        if not class_dir.exists():
            print(f"  [WARN] Folder not found: {class_dir} — skipping")
            continue
        files = [f for f in class_dir.iterdir() if f.suffix.lower() in EXTENSIONS]
        print(f"  Found {len(files)} images in '{class_name}/'")
        for f in files:
            feats = extract_features(str(f))
            if feats is None:
                skipped += 1
                continue
            X.append(feats)
            y.append(label)

    print(f"  Total samples: {len(X)} ({skipped} skipped)")
    return np.array(X), np.array(y)


# ─── Main ──────────────────────────────────────────────────────────────────────

def main():
    parser = argparse.ArgumentParser(description="Train writing dyslexia SVM model")
    parser.add_argument("--dataset", required=True,
                        help="Root directory with dyslexic/ and normal/ sub-folders")
    parser.add_argument("--output", default="writing_model.pkl",
                        help="Output path for the .pkl model file")
    parser.add_argument("--cv", type=int, default=5,
                        help="Number of cross-validation folds")
    args = parser.parse_args()

    print("\n=== Dyssist Writing Model Trainer ===")
    print(f"Dataset : {args.dataset}")
    print(f"Output  : {args.output}")
    print(f"CV folds: {args.cv}\n")

    print("[1/4] Loading dataset and extracting features...")
    X, y = load_dataset(args.dataset)

    if len(X) == 0:
        print("[ERROR] No samples could be loaded. Check dataset path and structure.")
        sys.exit(1)

    n_dyslexic = int(y.sum())
    n_normal   = len(y) - n_dyslexic
    print(f"       Dyslexic: {n_dyslexic} | Normal: {n_normal}")

    print("\n[2/4] Training SVM-RBF pipeline...")
    pipeline = Pipeline([
        ("scaler", StandardScaler()),
        ("svm", SVC(
            kernel="rbf",
            C=1.0,
            gamma="scale",
            probability=True,
            random_state=42,
            class_weight="balanced",
        )),
    ])

    print("\n[3/4] Cross-validation...")
    cv = StratifiedKFold(n_splits=args.cv, shuffle=True, random_state=42)
    auc_scores = cross_val_score(pipeline, X, y, cv=cv, scoring="roc_auc")
    acc_scores = cross_val_score(pipeline, X, y, cv=cv, scoring="accuracy")
    print(f"       AUC   : {auc_scores.mean():.4f} ± {auc_scores.std():.4f}")
    print(f"       Acc   : {acc_scores.mean():.4f} ± {acc_scores.std():.4f}")

    print("\n[4/4] Fitting on full dataset and saving...")
    pipeline.fit(X, y)

    out_path = Path(args.output)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    joblib.dump(pipeline, str(out_path))
    print(f"       Saved model → {out_path.resolve()}")

    # Quick sanity check
    probs = pipeline.predict_proba(X)[:, 1]
    full_auc = roc_auc_score(y, probs)
    print(f"\n  Full-data AUC: {full_auc:.4f}")
    print(classification_report(y, pipeline.predict(X),
                                 target_names=["normal", "dyslexic"]))

    print("\n✅ Done! Copy writing_model.pkl to your ran_api/ directory.")


if __name__ == "__main__":
    main()
