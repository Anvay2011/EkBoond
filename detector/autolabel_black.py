#!/usr/bin/env python3
"""
Ek Boond - automatic labelling for the BLACK-pot dataset.

The orange pipeline keyed on hue. That cannot work here: measured across the
126 frames, the "black" pot sits at V about 80-105 while the deck sits at
about 160, so the pot is only ~35% darker than its background and a fixed
dark threshold finds nothing at all.

So this anchors on the PLANT instead, which is unmistakable:

  1. Excess-green index  ExG = 2G - R - B  separates foliage from grey decking.
  2. The biggest foliage blob that is not glued to the frame border is the
     target plant. Background foliage along the wall is rejected by border
     contact and by an area cap.
  3. The pot is the darkest compact blob sitting BELOW that plant and
     overlapping it horizontally. Anchoring on the plant is what stops the
     deck-edge shadows and the gravel strip from winning.
  4. The label is the union of pot and plant, i.e. the pot grown upward over
     the foliage - the same box shape the orange model was trained on.

Usage:
    python3 autolabel_black.py --review    # draw boxes into images_review_black/
    python3 autolabel_black.py --build     # write dataset_black/ + data.yaml
"""

import argparse
import os
import random
import shutil

import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
IMAGES = os.path.join(HERE, "images")

# Frames from the black-pot session. Filenames carry the capture date.
NEW_TAG = "20261117"
OLD_TAG = "20261116"

# Hand-checked rejects (see the review sheets).
#   67  motion smear, pot not identifiable
#   44  pot clipped at the frame edge, plant mostly out of frame
# Plus frames where --review showed the box land somewhere wrong. Checked by
# eye on the contact sheet; an auto-labeller that is 82% right needs this
# list, it does not replace it.
REJECT_IDX = {67, 44, 5, 24, 28, 45, 46, 52, 58}
# Frames that contain no plant at all -> negatives, not rejects.
# Only #76 (empty deck). Verified by eye: nothing else in the batch is empty.
FORCE_NEGATIVE_IDX = {76}

# --- tuning ---------------------------------------------------------------
# Otsu on ExG is unstable here: measured, it passes 8-11% of pixels on frames
# that segment correctly but 17-44% on the ones that fail, spilling into the
# decking. Raw ExG is stable across the set (p50 ~ 7-11, p99 ~ 52-97), so a
# percentile with an absolute floor is used instead.
EXG_PCT        = 95.0    # keep the greenest few percent
EXG_FLOOR      = 30.0    # ...but never below this, so an empty deck yields
                         # nothing instead of the greenest patch of wood
EXG_MIN_AREA   = 200     # px, smaller green specks are leaf litter
EXG_MAX_FRAC   = 0.45    # a blob bigger than this fraction of the frame is
                         # background foliage, not the potted plant

# The final label is the pot grown UPWARD over the foliage, as in the orange
# pipeline. The plant blob only picks which dark blob is the pot: the
# brightest leaves are near-white, where ExG is ~0 by construction, so
# foliage segmentation alone cannot be trusted to bound the plant.
GROW           = 2.2     # box height = pot height * GROW, extended upward
WIDEN          = 0.35    # box width  = pot width * (1 + WIDEN)

# How many orange-era frames to carry over as negatives. Ultralytics
# recommends 0-10% background images; all 199 would make the dataset 66%
# background and the model would learn to stay quiet. 30 lands near 23%:
# deliberately above the guidance, because an orange pot being mistaken for
# the target is the single most likely false spray on stage.
N_NEGATIVES    = 30
DARK_PCT       = 6.0     # per-image percentile for "dark"
DARK_SAT_MAX   = 90
POT_MIN_AREA   = 80
POT_MAX_AREA   = 4000
BORDER_PAD     = 2       # a blob touching this close to the edge is rejected
PAD            = 2       # final box padding, px


def green_mask(bgr):
    """Excess-green index, percentile-thresholded with an absolute floor."""
    b, g, r = (c.astype(np.float32) for c in cv2.split(bgr))
    exg = 2.0 * g - r - b
    thr = max(EXG_FLOOR, float(np.percentile(exg, EXG_PCT)))
    m = (exg >= thr).astype(np.uint8) * 255
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, k)
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE,
                         cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))
    return m


def dark_mask(bgr):
    hsv = cv2.cvtColor(bgr, cv2.COLOR_BGR2HSV)
    _, s, v = cv2.split(hsv)
    thr = np.percentile(v, DARK_PCT)
    m = ((v <= thr) & (s < DARK_SAT_MAX)).astype(np.uint8) * 255
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, k)
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE,
                         cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)))
    return m


def _touches_border(x, y, w, h, W, H):
    return (x <= BORDER_PAD or y <= BORDER_PAD
            or x + w >= W - BORDER_PAD or y + h >= H - BORDER_PAD)


def find_target(bgr):
    """Return (box, why) where box is (x1, y1, x2, y2) or None."""
    H, W = bgr.shape[:2]
    frame_area = float(W * H)

    cnts, _ = cv2.findContours(green_mask(bgr), cv2.RETR_EXTERNAL,
                               cv2.CHAIN_APPROX_SIMPLE)
    plants = []
    for c in cnts:
        a = cv2.contourArea(c)
        if a < EXG_MIN_AREA or a / frame_area > EXG_MAX_FRAC:
            continue
        x, y, w, h = cv2.boundingRect(c)
        if _touches_border(x, y, w, h, W, H):
            continue
        plants.append((a, (x, y, w, h)))
    if not plants:
        return None, "no plant blob"
    plants.sort(key=lambda p: -p[0])
    px, py, pw, ph = plants[0][1]

    # The pot: darkest compact blob below the plant's midline, overlapping it.
    cnts, _ = cv2.findContours(dark_mask(bgr), cv2.RETR_EXTERNAL,
                               cv2.CHAIN_APPROX_SIMPLE)
    plant_mid_y = py + ph * 0.45
    best, best_score = None, -1.0
    for c in cnts:
        a = cv2.contourArea(c)
        if not (POT_MIN_AREA <= a <= POT_MAX_AREA):
            continue
        x, y, w, h = cv2.boundingRect(c)
        if _touches_border(x, y, w, h, W, H):
            continue
        if (y + h) < plant_mid_y:                 # entirely above the plant
            continue
        overlap = min(x + w, px + pw) - max(x, px)
        if overlap <= 0:                          # not under the plant
            continue
        score = a * (overlap / float(w))          # big, and well centred under
        if score > best_score:
            best, best_score = (x, y, w, h), score

    if best is None:
        return (px, py, px + pw, py + ph), "plant only (no pot found)"

    bx, by, bw, bh = best

    # Grow the pot upward over the foliage, and widen it a little.
    gw = bw * (1.0 + WIDEN)
    gx = bx + bw / 2.0 - gw / 2.0
    gy = (by + bh) - bh * GROW          # keep the pot BASE, extend upward
    gbox = (gx, gy, gx + gw, by + bh)

    # Union with the plant blob where it genuinely sits above this pot.
    if min(px + pw, bx + bw) - max(px, bx) > 0:
        x1, y1 = min(gbox[0], px), min(gbox[1], py)
        x2, y2 = max(gbox[2], px + pw), max(gbox[3], py + ph)
    else:
        x1, y1, x2, y2 = gbox

    x1 = int(max(0, x1 - PAD)); y1 = int(max(0, y1 - PAD))
    x2 = int(min(W, x2 + PAD)); y2 = int(min(H, y2 + PAD))
    if x2 - x1 < 8 or y2 - y1 < 8:
        return None, "box too small"
    return (x1, y1, x2, y2), "pot+plant"


def frame_index(name):
    """frame_20261117_152206_0126.jpg -> 126"""
    try:
        return int(os.path.splitext(name)[0].split("_")[-1])
    except ValueError:
        return -1


def new_frames():
    return sorted(f for f in os.listdir(IMAGES) if NEW_TAG in f)


def old_frames():
    return sorted(f for f in os.listdir(IMAGES) if OLD_TAG in f)


def do_review(args):
    out = os.path.join(HERE, "images_review_black")
    os.makedirs(out, exist_ok=True)
    stats = {"pot+plant": 0, "plant only (no pot found)": 0,
             "no plant blob": 0, "box too small": 0,
             "rejected": 0, "forced negative": 0}
    tiles = []
    for n in new_frames():
        i = frame_index(n)
        img = cv2.imread(os.path.join(IMAGES, n))
        vis = img.copy()
        if i in REJECT_IDX:
            why = "rejected"
        elif i in FORCE_NEGATIVE_IDX:
            why = "forced negative"
        else:
            box, why = find_target(img)
            if box:
                col = (0, 220, 0) if why == "pot+plant" else (0, 170, 255)
                cv2.rectangle(vis, box[:2], box[2:], col, 2)
        stats[why] += 1
        cv2.rectangle(vis, (0, 0), (vis.shape[1], 14), (0, 0, 0), -1)
        cv2.putText(vis, f"#{i} {why}", (3, 11),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.35, (0, 255, 255), 1)
        cv2.imwrite(os.path.join(out, n), vis)
        tiles.append(cv2.resize(vis, (240, 180)))

    for k, v in stats.items():
        print(f"  {k:28s} {v}")
    per = 6
    rows = [np.hstack(tiles[i:i + per])
            for i in range(0, len(tiles) - len(tiles) % per, per)]
    sheet = os.path.join(HERE, "_claude_review", "review_boxes.jpg")
    cv2.imwrite(sheet, np.vstack(rows))
    print(f"\nper-frame images: {out}")
    print(f"contact sheet:    {sheet}")


def do_build(args):
    root = os.path.join(HERE, "dataset_black")
    if os.path.exists(root):
        print(f"{root} already exists - remove it first")
        return
    for split in ("train", "valid"):
        for sub in ("images", "labels"):
            os.makedirs(os.path.join(root, split, sub))

    items = []            # (filename, box or None)
    dropped = []          # frames the labeller could not handle
    for n in new_frames():
        i = frame_index(n)
        if i in REJECT_IDX:
            continue
        if i in FORCE_NEGATIVE_IDX:
            items.append((n, None))
            continue
        box, why = find_target(cv2.imread(os.path.join(IMAGES, n)))
        if why != "pot+plant":
            # The labeller failed on this frame. The target IS in it, so it
            # must NOT become a negative -- an empty label here would teach
            # the model that a black-potted plant is background. Drop it.
            dropped.append((n, why))
            continue
        items.append((n, box))
    # Orange-era frames are negatives: an orange pot is NOT the target.
    # Sampled evenly across the old session so both of its batches and both
    # lighting conditions are represented, not just the first N on disk.
    olds = old_frames()
    if N_NEGATIVES and len(olds) > N_NEGATIVES:
        step = len(olds) / float(N_NEGATIVES)
        olds = [olds[int(i * step)] for i in range(N_NEGATIVES)]
    for n in olds:
        items.append((n, None))

    random.seed(0)
    random.shuffle(items)
    cut = int(len(items) * 0.8)
    pos = neg = 0
    for split, chunk in (("train", items[:cut]), ("valid", items[cut:])):
        for n, box in chunk:
            img = cv2.imread(os.path.join(IMAGES, n))
            H, W = img.shape[:2]
            shutil.copy(os.path.join(IMAGES, n),
                        os.path.join(root, split, "images", n))
            lab = os.path.join(root, split, "labels",
                               os.path.splitext(n)[0] + ".txt")
            if box is None:
                open(lab, "w").close()            # negative
                neg += 1
            else:
                x1, y1, x2, y2 = box
                cx, cy = (x1 + x2) / 2.0 / W, (y1 + y2) / 2.0 / H
                bw, bh = (x2 - x1) / float(W), (y2 - y1) / float(H)
                with open(lab, "w") as f:
                    f.write(f"0 {cx:.6f} {cy:.6f} {bw:.6f} {bh:.6f}\n")
                pos += 1
    # No absolute path, so the dataset stays portable.
    with open(os.path.join(root, "data.yaml"), "w") as f:
        f.write("train: train/images\nval: valid/images\n\nnc: 1\n"
                "names: ['weed']\n")
    print(f"dataset_black/  {pos} positives, {neg} negatives, "
          f"{cut} train / {len(items) - cut} valid")
    if dropped:
        print(f"dropped {len(dropped)} frames the labeller could not place "
              f"(NOT written as negatives):")
        for n, why in dropped:
            print(f"    #{frame_index(n):<4d} {why}")
    print("train with:  python3 train_model.py "
          "--data dataset_black/data.yaml --imgsz 320")


def main():
    p = argparse.ArgumentParser(description=__doc__,
                                formatter_class=argparse.RawDescriptionHelpFormatter)
    g = p.add_mutually_exclusive_group(required=True)
    g.add_argument("--review", action="store_true",
                   help="draw boxes for eyeballing, write nothing else")
    g.add_argument("--build", action="store_true",
                   help="write dataset_black/ + data.yaml")
    args = p.parse_args()
    (do_review if args.review else do_build)(args)


if __name__ == "__main__":
    main()
