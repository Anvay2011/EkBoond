#!/usr/bin/env python3
"""
================================================================================
 Ek Boond - train the weed detector on this Mac
================================================================================

 Takes a dataset exported from Roboflow (YOLOv11 / YOLOv8 format) and trains
 a detector, then copies the best weights to  product_v2/weed_model.pt  ready
 for the detector script.

 USE
   1. In Roboflow: Versions > Create, then Export as "YOLOv11", download the
      zip and unzip it somewhere inside product_v2.
   2. python3 train_model.py --data path/to/data.yaml

 THEN
   python3 ekboond_detect.py --model weed_model.pt --classes weed

 OPTIONS
   --model yolo11n.pt   starting weights (n is fastest; s/m are more accurate
                        and your laptop has the headroom for either)
   --epochs 100         more epochs on a small dataset mostly overfits
   --imgsz 640          training image size
   --device mps         mps = Apple GPU, cpu = fallback if mps misbehaves

 A NOTE ON SIZE
   Your stream runs about 27 fps and YOLOv8n inferred at 122 fps, so you have
   roughly 4x headroom. Spend it on accuracy: yolo11s or yolo11m will still
   outrun the camera comfortably. There is no reason to use the smallest model.
================================================================================
"""

import argparse
import os
import shutil
import sys


def parse_args():
    p = argparse.ArgumentParser(
        description="Train the Ek Boond weed detector",
        formatter_class=argparse.ArgumentDefaultsHelpFormatter,
    )
    p.add_argument("--data", required=True,
                   help="path to data.yaml from the Roboflow export")
    p.add_argument("--model", default="yolo11s.pt",
                   help="starting weights")
    p.add_argument("--epochs", type=int, default=100)
    p.add_argument("--imgsz", type=int, default=640)
    p.add_argument("--batch", type=int, default=16)
    p.add_argument("--device", default="mps", choices=["mps", "cpu", "cuda"])
    p.add_argument("--name", default="ekboond",
                   help="run name; results land in runs/detect/<name>")
    p.add_argument("--out", default="weed_model.pt",
                   help="where to copy the best weights when done")
    return p.parse_args()


def main():
    args = parse_args()

    if not os.path.exists(args.data):
        sys.exit(f"No data.yaml at {args.data}\n"
                 f"Export your dataset from Roboflow as YOLOv11, unzip it, "
                 f"and point --data at the data.yaml inside.")

    try:
        from ultralytics import YOLO
    except ImportError:
        sys.exit("ultralytics is not installed. Run:\n"
                 "  python3 -m pip install ultralytics")

    # Report what we are about to train on, so a mislabelled or tiny dataset
    # is obvious BEFORE twenty minutes of training rather than after.
    try:
        import yaml
        with open(args.data) as f:
            cfg = yaml.safe_load(f)
        names = cfg.get("names", [])
        root = cfg.get("path") or os.path.dirname(os.path.abspath(args.data))
        print(f"[data] classes: {names}")
        for split in ("train", "val", "test"):
            rel = cfg.get(split)
            if not rel:
                continue
            d = rel if os.path.isabs(rel) else os.path.join(root, rel)
            if os.path.isdir(d):
                n = len([x for x in os.listdir(d)
                         if x.lower().endswith((".jpg", ".jpeg", ".png"))])
                print(f"[data] {split:5s}: {n} images  ({d})")
        if len(names) == 1:
            print("[data] one class - images with no box act as background "
                  "examples, which is what teaches it to ignore the other "
                  "plants. Make sure some are included.")
    except Exception as exc:                                  # noqa: BLE001
        print(f"[data] could not summarise the dataset ({exc}), continuing")

    print(f"\n[train] {args.model} for {args.epochs} epochs "
          f"at {args.imgsz}px on '{args.device}'\n")

    model = YOLO(args.model)
    try:
        model.train(data=args.data, epochs=args.epochs, imgsz=args.imgsz,
                    batch=args.batch, device=args.device, name=args.name,
                    patience=25, plots=True)
    except Exception as exc:                                  # noqa: BLE001
        if args.device == "mps":
            print(f"\n[train] mps failed ({exc})\n[train] retrying on cpu - "
                  f"slower but reliable\n")
            model = YOLO(args.model)
            model.train(data=args.data, epochs=args.epochs, imgsz=args.imgsz,
                        batch=args.batch, device="cpu", name=args.name + "_cpu",
                        patience=25, plots=True)
        else:
            raise

    # Find the newest best.pt rather than assuming the run directory name,
    # since ultralytics appends a suffix when a name is already taken.
    best = None
    runs = "runs/detect"
    if os.path.isdir(runs):
        cands = [os.path.join(runs, d, "weights", "best.pt")
                 for d in os.listdir(runs)]
        cands = [c for c in cands if os.path.exists(c)]
        if cands:
            best = max(cands, key=os.path.getmtime)

    if not best:
        print("\n[done] training finished but no best.pt was found; look in "
              "runs/detect/")
        return

    shutil.copy(best, args.out)
    print(f"\n[done] best weights: {best}")
    print(f"[done] copied to     {os.path.abspath(args.out)}")
    print(f"\nTry it:\n  python3 ekboond_detect.py --model {args.out} "
          f"--classes {'weed'}\n")
    print("Check runs/detect/<run>/results.png before trusting it. If the "
          "validation loss turns upward while training loss keeps falling, "
          "it is memorising your images rather than learning the plant.")


if __name__ == "__main__":
    main()
