#!/usr/bin/env python3
"""
Ek Boond - manual box labeller.

Written because the patio-row frames cannot be auto-labelled: several frames
hold two or more dark pots, and the foliage merges into one mass, so there is
no unambiguous green blob with a single pot under it.

TARGETS in this dataset (two per frame, when both are visible):
    - the black pot immediately RIGHT of the WHITE pot
    - the black pot immediately RIGHT of the ORANGE pot

Draw a box round the pot AND the plant above it, the same shape the model was
trained on before.

    python3 label_tool.py                  # label the 16:00 row batch
    python3 label_tool.py --pattern frame_20261117_16   # same, explicit
    python3 label_tool.py --redo           # relabel frames already done

CONTROLS
    drag left mouse   draw a box
    u                 undo the last box in this frame
    c                 clear every box in this frame
    s / SPACE / ENTER save and go to the next frame
    n                 save as a NEGATIVE (no targets in this frame)
    b                 back to the previous frame
    k                 skip without saving anything
    q / ESC           quit (everything saved so far is kept)

Labels are written to labels_row/<frame>.txt in YOLO format, one line per box.
An empty file means a deliberate negative. A frame you skip gets no file, so
you can come back to it later.
"""

import argparse
import os
import sys

import cv2

HERE = os.path.dirname(os.path.abspath(__file__))
IMAGES = os.path.join(HERE, "images")
LABELS = os.path.join(HERE, "labels_row")

SCALE = 3                      # QVGA is 320x240; 3x makes it clickable
MIN_BOX = 6                    # px in ORIGINAL coords, smaller is a stray click

WIN = "Ek Boond labeller"

# mouse state
_drag = {"on": False, "x0": 0, "y0": 0, "x1": 0, "y1": 0}
_boxes = []                    # in ORIGINAL image coords: [x1, y1, x2, y2]


def _on_mouse(event, x, y, flags, param):
    if event == cv2.EVENT_LBUTTONDOWN:
        _drag.update(on=True, x0=x, y0=y, x1=x, y1=y)
    elif event == cv2.EVENT_MOUSEMOVE and _drag["on"]:
        _drag.update(x1=x, y1=y)
    elif event == cv2.EVENT_LBUTTONUP and _drag["on"]:
        _drag.update(on=False, x1=x, y1=y)
        x1, x2 = sorted((_drag["x0"] // SCALE, _drag["x1"] // SCALE))
        y1, y2 = sorted((_drag["y0"] // SCALE, _drag["y1"] // SCALE))
        if (x2 - x1) >= MIN_BOX and (y2 - y1) >= MIN_BOX:
            _boxes.append([int(x1), int(y1), int(x2), int(y2)])


def draw(img, idx, total, name, saved):
    vis = cv2.resize(img, None, fx=SCALE, fy=SCALE,
                     interpolation=cv2.INTER_NEAREST)
    for i, (x1, y1, x2, y2) in enumerate(_boxes, 1):
        cv2.rectangle(vis, (x1 * SCALE, y1 * SCALE), (x2 * SCALE, y2 * SCALE),
                      (0, 230, 0), 2)
        cv2.putText(vis, str(i), (x1 * SCALE + 3, y1 * SCALE + 16),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.5, (0, 230, 0), 2)
    if _drag["on"]:
        cv2.rectangle(vis, (_drag["x0"], _drag["y0"]),
                      (_drag["x1"], _drag["y1"]), (0, 200, 255), 1)

    h = 44
    cv2.rectangle(vis, (0, 0), (vis.shape[1], h), (0, 0, 0), -1)
    cv2.putText(vis, f"{idx + 1}/{total}  {name}   boxes: {len(_boxes)}"
                     f"   [{saved} saved]", (8, 17),
                cv2.FONT_HERSHEY_SIMPLEX, 0.5, (255, 255, 255), 1)
    cv2.putText(vis, "drag=box  u=undo  c=clear  s=save+next  n=negative  "
                     "b=back  k=skip  q=quit", (8, 36),
                cv2.FONT_HERSHEY_SIMPLEX, 0.42, (160, 220, 160), 1)
    return vis


def label_path(name):
    return os.path.join(LABELS, os.path.splitext(name)[0] + ".txt")


def load_existing(name):
    """Read a label file back into pixel boxes, so a redo starts from it."""
    p = label_path(name)
    out = []
    if not os.path.exists(p):
        return out
    img = cv2.imread(os.path.join(IMAGES, name))
    H, W = img.shape[:2]
    for line in open(p):
        parts = line.split()
        if len(parts) != 5:
            continue
        _, cx, cy, bw, bh = parts
        cx, cy, bw, bh = float(cx), float(cy), float(bw), float(bh)
        # round(), not int(): truncation turns a corner that lands on
        # 149.9998 back into 149, so a redo would creep the box a pixel
        # left/up every time it was reloaded.
        out.append([round((cx - bw / 2) * W), round((cy - bh / 2) * H),
                    round((cx + bw / 2) * W), round((cy + bh / 2) * H)])
    return out


def save(name, boxes):
    img = cv2.imread(os.path.join(IMAGES, name))
    H, W = img.shape[:2]
    with open(label_path(name), "w") as f:
        for x1, y1, x2, y2 in boxes:
            cx, cy = (x1 + x2) / 2.0 / W, (y1 + y2) / 2.0 / H
            bw, bh = (x2 - x1) / float(W), (y2 - y1) / float(H)
            f.write(f"0 {cx:.6f} {cy:.6f} {bw:.6f} {bh:.6f}\n")


def main():
    p = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--pattern", default="frame_20261117_16",
                   help="only frames whose name contains this")
    p.add_argument("--redo", action="store_true",
                   help="include frames that already have a label file")
    args = p.parse_args()

    os.makedirs(LABELS, exist_ok=True)
    names = sorted(f for f in os.listdir(IMAGES) if args.pattern in f)
    if not args.redo:
        todo = [n for n in names if not os.path.exists(label_path(n))]
    else:
        todo = names
    if not todo:
        print(f"Nothing to do: all {len(names)} frames matching "
              f"'{args.pattern}' already have labels. Use --redo to revisit.")
        return
    print(f"{len(todo)} frame(s) to label out of {len(names)} matching "
          f"'{args.pattern}'")
    print("TARGETS: the black pot right of the WHITE pot, and the black pot "
          "right of the ORANGE pot.\n")

    cv2.namedWindow(WIN)
    cv2.setMouseCallback(WIN, _on_mouse)

    i, saved = 0, 0
    loaded_for = None
    while 0 <= i < len(todo):
        name = todo[i]
        img = cv2.imread(os.path.join(IMAGES, name))
        if img is None:
            print(f"  cannot read {name}, skipping")
            i += 1
            continue
        if loaded_for != name:
            _boxes.clear()
            _boxes.extend(load_existing(name))
            loaded_for = name

        while True:
            cv2.imshow(WIN, draw(img, i, len(todo), name, saved))
            key = cv2.waitKey(20) & 0xFF
            if key == 255:
                continue
            if key in (ord("q"), 27):
                print(f"\nstopped. {saved} frame(s) saved this run.")
                cv2.destroyAllWindows()
                return
            if key == ord("u"):
                if _boxes:
                    _boxes.pop()
            elif key == ord("c"):
                _boxes.clear()
            elif key in (ord("s"), ord(" "), 13, 10):
                save(name, _boxes)
                saved += 1
                print(f"  {name}: {len(_boxes)} box(es)")
                i += 1
                loaded_for = None
                break
            elif key == ord("n"):
                save(name, [])
                saved += 1
                print(f"  {name}: NEGATIVE")
                i += 1
                loaded_for = None
                break
            elif key == ord("k"):
                i += 1
                loaded_for = None
                break
            elif key == ord("b"):
                i = max(0, i - 1)
                loaded_for = None
                break

    print(f"\ndone. {saved} frame(s) saved this run. Labels in {LABELS}")
    cv2.destroyAllWindows()


if __name__ == "__main__":
    main()
