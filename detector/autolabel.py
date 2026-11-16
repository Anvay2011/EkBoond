#!/usr/bin/env python3
"""
autolabel.py - auto-generate YOLO labels for the Ek Boond weed demo.

Finds the orange terracotta pot by colour, then grows the box UPWARD (and a
little sideways) so it covers the whole plant above the pot.

Usage (run inside product_v2):
  python3 autolabel.py --review     # draw boxes into images_review/, check by eye
  python3 autolabel.py --build      # write dataset/ (train/valid + data.yaml)

Tune if the red box is wrong:
  --grow 3.0     taller box          --widen 0.5   wider box
  --sat-min 50   stricter orange     --hue-hi 20   less yellow/pink
"""
import argparse
import random
import shutil
import sys
from pathlib import Path

import cv2
import numpy as np

EXTS = {".jpg", ".jpeg", ".png"}


def find_box(img, lo, hi, min_area, grow, widen):
    """Return (x1, y1, x2, y2) covering pot + plant above it, or None."""
    h, w = img.shape[:2]
    hsv = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)
    mask = cv2.inRange(hsv, np.array(lo), np.array(hi))
    mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8))
    cnts, _ = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    cnts = [c for c in cnts if cv2.contourArea(c) >= min_area]
    if not cnts:
        return None
    x, y, bw, bh = cv2.boundingRect(max(cnts, key=cv2.contourArea))
    x1 = max(0, int(x - bw * widen))
    y1 = max(0, int(y - bh * grow))
    x2 = min(w, int(x + bw + bw * widen))
    y2 = min(h, y + bh)
    if x2 - x1 < 4 or y2 - y1 < 4:
        return None
    return (x1, y1, x2, y2)


def list_images(folder):
    return sorted(p for p in Path(folder).rglob("*") if p.suffix.lower() in EXTS)


def analyse(args):
    """Yield (path, img, box_or_None) for every readable image."""
    lo = (args.hue_lo, args.sat_min, args.val_min)
    hi = (args.hue_hi, 255, 255)
    for p in list_images(args.images):
        img = cv2.imread(str(p))
        if img is None:
            print(f"  skipped unreadable: {p}")
            continue
        yield p, img, find_box(img, lo, hi, args.min_area, args.grow, args.widen)


def summary(pos, neg):
    total = pos + neg
    print(f"\nImages: {total}  |  with target: {pos}  |  no target (negatives): {neg}")
    if total == 0:
        print("WARNING: no images found. Check --images.")
    elif neg == 0:
        print("WARNING: every image has a target. Capture ~30 frames WITHOUT the orange "
              "pot so the model learns when NOT to spray.")
    if 0 < pos < 30:
        print(f"WARNING: only {pos} positives - capture more with the target in frame.")


def do_review(args):
    out = Path(args.review_dir)
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    pos = neg = 0
    for p, img, box in analyse(args):
        vis = cv2.resize(img, None, fx=2, fy=2, interpolation=cv2.INTER_LINEAR)
        if box:
            pos += 1
            x1, y1, x2, y2 = [v * 2 for v in box]
            cv2.rectangle(vis, (x1, y1), (x2, y2), (0, 0, 255), 3)
            cv2.putText(vis, "weed", (x1, max(20, y1 - 8)),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.8, (0, 0, 255), 2)
        else:
            neg += 1
            cv2.putText(vis, "NO TARGET", (10, 30),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.9, (255, 0, 0), 2)
        name = "_".join(p.relative_to(args.images).parts)
        cv2.imwrite(str(out / name), vis)
    summary(pos, neg)
    print(f"\nOpen '{out}' and look at the red boxes.")
    print("Box too short -> raise --grow.  Too narrow -> raise --widen.  Then re-run --review.")
    print("A frame marked NO TARGET that really has the pot -> lower --sat-min.")


def do_build(args):
    out = Path(args.out).resolve()
    for sub in ("train", "valid"):
        if (out / sub).exists():
            shutil.rmtree(out / sub)
        (out / sub / "images").mkdir(parents=True)
        (out / sub / "labels").mkdir(parents=True)

    items = list(analyse(args))
    if not items:
        sys.exit("No images found.")
    random.Random(args.seed).shuffle(items)
    n_val = max(1, int(len(items) * args.split))
    pos = neg = 0
    for i, (p, img, box) in enumerate(items):
        sub = "valid" if i < n_val else "train"
        stem = "_".join(p.relative_to(args.images).with_suffix("").parts)
        cv2.imwrite(str(out / sub / "images" / f"{stem}.jpg"), img,
                    [cv2.IMWRITE_JPEG_QUALITY, 95])
        label = out / sub / "labels" / f"{stem}.txt"
        if box:
            pos += 1
            h, w = img.shape[:2]
            x1, y1, x2, y2 = box
            cx, cy = (x1 + x2) / 2 / w, (y1 + y2) / 2 / h
            bw, bh = (x2 - x1) / w, (y2 - y1) / h
            label.write_text(f"0 {cx:.6f} {cy:.6f} {bw:.6f} {bh:.6f}\n")
        else:
            neg += 1
            label.write_text("")  # empty file = negative image
    # No absolute 'path:' - ultralytics then resolves train/val relative to this
    # file, so the dataset stays portable between machines.
    (out / "data.yaml").write_text(
        "train: train/images\nval: valid/images\nnc: 1\nnames: ['weed']\n")
    summary(pos, neg)
    print(f"\nTrain: {len(items) - n_val}  Valid: {n_val}")
    print(f"Wrote {out}/data.yaml")
    print(f"Next: python3 train_model.py --data {Path(args.out) / 'data.yaml'}")


def main():
    ap = argparse.ArgumentParser(description="Auto-label the orange-pot target as 'weed'.")
    ap.add_argument("--images", default="images")
    ap.add_argument("--out", default="dataset")
    ap.add_argument("--review-dir", default="images_review")
    ap.add_argument("--review", action="store_true", help="draw boxes for checking")
    ap.add_argument("--build", action="store_true", help="write the YOLO dataset")
    ap.add_argument("--hue-lo", type=int, default=8)
    ap.add_argument("--hue-hi", type=int, default=24)
    ap.add_argument("--sat-min", type=int, default=35)
    ap.add_argument("--val-min", type=int, default=60)
    ap.add_argument("--min-area", type=int, default=400)
    ap.add_argument("--grow", type=float, default=2.2,
                    help="extra height above the pot, as a multiple of pot height")
    ap.add_argument("--widen", type=float, default=0.35,
                    help="extra width each side, as a fraction of pot width")
    ap.add_argument("--split", type=float, default=0.2, help="validation fraction")
    ap.add_argument("--seed", type=int, default=0)
    args = ap.parse_args()

    if not Path(args.images).is_dir():
        sys.exit(f"Folder '{args.images}' not found. Run this from inside product_v2.")
    if not (args.review or args.build):
        sys.exit("Choose --review or --build.")
    if args.review:
        do_review(args)
    if args.build:
        do_build(args)


if __name__ == "__main__":
    main()
