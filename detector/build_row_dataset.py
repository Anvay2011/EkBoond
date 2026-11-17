#!/usr/bin/env python3
"""
Ek Boond - build dataset_row/ from the hand-drawn row labels plus the
auto-labelled single-plant frames.

Two sources, deliberately mixed:

  1. labels_row/*.txt   - the 16:00 patio-row batch, drawn by hand in
                          label_tool.py. This IS the demo scene. An empty
                          .txt here is a real negative: the frame was looked
                          at and found to hold no target.
  2. the 15:00 batch    - one black-potted plant alone on the decking,
                          auto-labelled by autolabel_black.py. Same target,
                          different scene, so it adds variety the row batch
                          cannot: close-ups, motion blur, the pot unoccluded.

Frames the auto-labeller could not place are DROPPED, never written as
negatives -- the target is in them, and an empty label would teach the model
to ignore it.

    python3 build_row_dataset.py
    python3 build_row_dataset.py --no-single    # row frames only
"""

import argparse
import os
import random
import shutil
import sys

import cv2

HERE = os.path.dirname(os.path.abspath(__file__))
# So `import autolabel_black` works no matter where this is run from.
if HERE not in sys.path:
    sys.path.insert(0, HERE)
IMAGES = os.path.join(HERE, "images")
LABELS_ROW = os.path.join(HERE, "labels_row")
OUT = os.path.join(HERE, "dataset_row")

VAL_FRACTION = 0.2
SEED = 0


def row_items():
    """(image name, [lines]) from the hand-drawn labels."""
    out = []
    if not os.path.isdir(LABELS_ROW):
        return out
    for lab in sorted(os.listdir(LABELS_ROW)):
        if not lab.endswith(".txt"):
            continue
        img = lab[:-4] + ".jpg"
        if not os.path.exists(os.path.join(IMAGES, img)):
            print(f"  warning: {lab} has no matching image, skipped")
            continue
        lines = [l.strip() for l in open(os.path.join(LABELS_ROW, lab))
                 if l.strip()]
        out.append((img, lines))
    return out


def single_items():
    """(image name, [lines]) from the auto-labelled 15:00 batch."""
    import autolabel_black as ab
    out = []
    for n in sorted(f for f in os.listdir(IMAGES)
                    if "frame_20261117_15" in f):
        i = ab.frame_index(n)
        if i in ab.REJECT_IDX:
            continue
        if i in ab.FORCE_NEGATIVE_IDX:
            out.append((n, []))
            continue
        img = cv2.imread(os.path.join(IMAGES, n))
        box, why = ab.find_target(img)
        if why != "pot+plant":
            continue                      # dropped, NOT a negative
        H, W = img.shape[:2]
        x1, y1, x2, y2 = box
        cx, cy = (x1 + x2) / 2.0 / W, (y1 + y2) / 2.0 / H
        bw, bh = (x2 - x1) / float(W), (y2 - y1) / float(H)
        out.append((n, [f"0 {cx:.6f} {cy:.6f} {bw:.6f} {bh:.6f}"]))
    return out


def main():
    p = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--no-single", action="store_true",
                   help="use only the hand-labelled row frames")
    p.add_argument("--out", default=OUT, help="output directory")
    args = p.parse_args()

    rows = row_items()
    print(f"row batch      : {len(rows)} frames "
          f"({sum(1 for _, l in rows if l)} with boxes, "
          f"{sum(1 for _, l in rows if not l)} negatives)")
    items = list(rows)
    if not args.no_single:
        sing = single_items()
        print(f"single-plant   : {len(sing)} frames "
              f"({sum(1 for _, l in sing if l)} with boxes, "
              f"{sum(1 for _, l in sing if not l)} negatives)")
        items += sing

    if os.path.exists(args.out):
        print(f"\n{args.out} exists -- remove it first:  rm -rf {args.out}")
        return
    for split in ("train", "valid"):
        for sub in ("images", "labels"):
            os.makedirs(os.path.join(args.out, split, sub))

    # Split POSITIVES and NEGATIVES separately, so a small valid set cannot
    # end up with all of one kind by luck of the shuffle.
    pos = [it for it in items if it[1]]
    neg = [it for it in items if not it[1]]
    rnd = random.Random(SEED)
    rnd.shuffle(pos)
    rnd.shuffle(neg)
    cut_p = int(len(pos) * (1 - VAL_FRACTION))
    cut_n = int(len(neg) * (1 - VAL_FRACTION))
    splits = {"train": pos[:cut_p] + neg[:cut_n],
              "valid": pos[cut_p:] + neg[cut_n:]}

    inst = 0
    for split, chunk in splits.items():
        rnd.shuffle(chunk)
        for name, lines in chunk:
            shutil.copy(os.path.join(IMAGES, name),
                        os.path.join(args.out, split, "images", name))
            with open(os.path.join(args.out, split, "labels",
                                   name[:-4] + ".txt"), "w") as f:
                for l in lines:
                    f.write(l + "\n")
                    inst += 1

    with open(os.path.join(args.out, "data.yaml"), "w") as f:
        f.write("train: train/images\nval: valid/images\n\nnc: 1\n"
                "names: ['weed']\n")

    for split in ("train", "valid"):
        d = os.path.join(args.out, split, "labels")
        n_pos = sum(1 for f in os.listdir(d)
                    if os.path.getsize(os.path.join(d, f)) > 0)
        n_all = len(os.listdir(d))
        print(f"{split:6s}: {n_all:4d} images  {n_pos:4d} positive  "
              f"{n_all - n_pos:4d} negative")
    print(f"\n{inst} labelled instances total")
    print(f"train with:  python3 train_model.py "
          f"--data {os.path.basename(args.out)}/data.yaml --imgsz 320")


if __name__ == "__main__":
    main()
