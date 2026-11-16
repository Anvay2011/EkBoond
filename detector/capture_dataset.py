#!/usr/bin/env python3
"""
================================================================================
 Ek Boond - training image capture
================================================================================

 Shows a live view from the board's camera. Nothing is saved until you press
 S, so you can get the plant positioned first.

 BASIC USE
   python3 capture_dataset.py --label target_weed

   Live view opens. Position the plant. Press S to start capturing, S again
   to stop. Images go to  product_v2/images/target_weed/

 KEYS
   S   start / stop capturing
   C   capture one single shot right now
   Q   quit

 CAPTURE ONE PLANT PER RUN
   python3 capture_dataset.py --label target_weed
   python3 capture_dataset.py --label basil
   python3 capture_dataset.py --label mint

   Each gets its own subfolder, so you cannot mix up which pot was which and
   labelling later is much faster.

 OPTIONS
   --every 0.5        seconds between shots while capturing (default 1.0)
   --count 100        stop automatically after this many
   --res VGA          capture resolution (see the warning below)
   --start-now        begin capturing immediately, no S needed
   --no-display       no window; implies --start-now, since there are no keys

 A WARNING ABOUT RESOLUTION
   By default this does NOT change the board's resolution, so you capture at
   whatever the demo will actually run at. A model trained only on sharp VGA
   images can do noticeably worse on the blurrier QVGA frames it sees on the
   day. Train on what you will deploy on.
================================================================================
"""

import argparse
import os
import sys
import time

import cv2
import numpy as np
import requests

DEFAULT_HOST = "192.168.4.1"
PREVIEW_INTERVAL = 0.2          # live view refresh while idle, seconds


# ==============================================================================
#  KEY HANDLING  (separated out so it can be tested without a window)
# ==============================================================================

def handle_key(key, capturing):
    """Map a pressed key to (action, new_capturing_state).

    action is one of: None, "quit", "single", "start", "stop".
    Upper and lower case both work; -1 means no key was pressed.
    """
    if key in (-1, 255):
        return None, capturing
    ch = chr(key).lower() if 0 <= key < 256 else ""
    if ch == "q":
        return "quit", capturing
    if ch == "s":
        return ("stop", False) if capturing else ("start", True)
    if ch == "c":
        return "single", capturing
    return None, capturing


def valid_jpeg(data):
    """A complete JPEG starts FFD8 and ends FFD9.

    A truncated image in a training set is nearly impossible to spot later
    and quietly degrades the model, so they are rejected here.
    """
    return (len(data) >= 1000
            and data[:2] == b"\xff\xd8"
            and data[-2:] == b"\xff\xd9")


def parse_args():
    p = argparse.ArgumentParser(
        description="Capture training images from the Ek Boond board",
        formatter_class=argparse.ArgumentDefaultsHelpFormatter,
    )
    p.add_argument("--host", default=DEFAULT_HOST, help="board IP address")
    p.add_argument("--label", default="",
                   help="subfolder name, e.g. the plant you are photographing")
    p.add_argument("--out", default="images", help="folder to save into")
    p.add_argument("--every", type=float, default=1.0,
                   help="seconds between photos while capturing")
    p.add_argument("--count", type=int, default=0,
                   help="stop after this many photos (0 = unlimited)")
    p.add_argument("--res", default="keep",
                   choices=["keep", "QQVGA", "QVGA", "CIF", "HVGA", "VGA", "SVGA"],
                   help="capture resolution; 'keep' leaves the board alone")
    p.add_argument("--flip", default="v", choices=["none", "v", "h", "both"],
                   help="flip the saved image, same as the detector does")
    p.add_argument("--start-now", action="store_true",
                   help="start capturing immediately instead of waiting for S")
    p.add_argument("--allow-duplicates", action="store_true",
                   help="save frames even when byte-identical to the previous "
                        "one (normally a sign the camera is frozen)")
    p.add_argument("--no-display", action="store_true",
                   help="no window; implies --start-now")
    return p.parse_args()


def main():
    args = parse_args()
    base = f"http://{args.host}"

    try:
        st = requests.get(f"{base}/status", timeout=4).json()
    except (requests.RequestException, ValueError) as exc:
        sys.exit(f"Cannot reach the board at {base} - {exc}\n"
                 f"Run ./find_board.sh to locate it.")

    if args.res != "keep":
        try:
            r = requests.get(f"{base}/config", params={"framesize": args.res},
                             timeout=5)
            print(f"[board] resolution -> {r.json().get('framesize')}")
        except (requests.RequestException, ValueError) as exc:
            print(f"[board] could not set resolution ({exc}), using current")
    else:
        print(f"[board] capturing at its current resolution: {st.get('framesize')}")

    folder = os.path.join(args.out, args.label) if args.label else args.out
    os.makedirs(folder, exist_ok=True)
    existing = len([f for f in os.listdir(folder) if f.endswith(".jpg")])
    if existing:
        print(f"[files] {folder} already holds {existing} images; adding to them")
    print(f"[files] saving to {os.path.abspath(folder)}")

    flip_code = {"v": 0, "h": 1, "both": -1}.get(args.flip)

    # Without a window there is nothing to press, so waiting for S would hang.
    capturing = args.start_now or args.no_display
    if capturing:
        print(f"[run] capturing immediately, one photo every {args.every}s")
    else:
        print(f"[run] live view only - press S to start capturing\n"
              f"      S = start/stop   C = single shot   Q = quit")

    saved = skipped = duplicates = run_of_duplicates = 0
    last_bytes = None
    next_save = time.time()
    next_preview = 0.0

    def fetch():
        try:
            r = requests.get(f"{base}/capture", timeout=6)
            r.raise_for_status()
            return r.content
        except requests.RequestException as exc:
            print(f"\n[capture] failed: {exc}")
            return None

    try:
        while True:
            if args.count and saved >= args.count:
                print(f"\n[run] reached {args.count} photos")
                break

            now = time.time()
            single = False

            if not args.no_display:
                action, capturing = handle_key(cv2.waitKey(30) & 0xFF, capturing)
                if action == "quit":
                    break
                if action == "start":
                    next_save = time.time()
                    print(f"\n[run] CAPTURING - one photo every {args.every}s")
                elif action == "stop":
                    print(f"\n[run] stopped at {saved} images - S to resume")
                elif action == "single":
                    single = True
            else:
                time.sleep(0.03)

            due = single or (capturing and now >= next_save)
            want_preview = not args.no_display and now >= next_preview
            if not due and not want_preview:
                continue

            data = fetch()
            if data is None:
                continue
            next_preview = now + PREVIEW_INTERVAL

            if not valid_jpeg(data):
                if due:
                    skipped += 1
                    print(f"\n[capture] incomplete frame discarded "
                          f"({len(data)} bytes)")
                continue

            img = cv2.imdecode(np.frombuffer(data, np.uint8), cv2.IMREAD_COLOR)
            if img is None:
                if due:
                    skipped += 1
                    print("\n[capture] frame would not decode, discarded")
                continue
            if flip_code is not None:
                img = cv2.flip(img, flip_code)

            if due:
                # A real sensor never returns two byte-identical frames; noise
                # alone differs. Identical frames mean a stale buffer, and
                # saving hundreds of copies of one image wrecks the dataset.
                if data == last_bytes and not args.allow_duplicates:
                    duplicates += 1
                    run_of_duplicates += 1
                    if run_of_duplicates in (5, 20):
                        print(f"\n[capture] {run_of_duplicates} identical frames "
                              f"in a row - the camera looks frozen, not the "
                              f"scene. Check the live view at {base}/")
                    if run_of_duplicates >= 40:
                        print(f"\n[capture] giving up: 40 identical frames. "
                              f"Power-cycle the board, or use "
                              f"--allow-duplicates if the scene is truly still.")
                        break
                else:
                    run_of_duplicates = 0
                    last_bytes = data
                    saved += 1
                    next_save = time.time() + args.every
                    stamp = time.strftime("%Y%m%d_%H%M%S")
                    name = f"{args.label or 'frame'}_{stamp}_{saved:04d}.jpg"
                    cv2.imwrite(os.path.join(folder, name), img,
                                [cv2.IMWRITE_JPEG_QUALITY, 95])
                    h, w = img.shape[:2]
                    print(f"\r[saved] {saved:4d}  {name}  {w}x{h}   ",
                          end="", flush=True)

            if not args.no_display:
                view = img.copy()
                cv2.rectangle(view, (0, 0), (view.shape[1], 28), (0, 0, 0), -1)
                if capturing:
                    text, colour = f"RECORDING  {saved} saved", (0, 0, 255)
                else:
                    text, colour = f"press S to start  ({saved} saved)", (0, 210, 0)
                cv2.putText(view, text, (8, 20), cv2.FONT_HERSHEY_SIMPLEX,
                            0.55, colour, 2)
                cv2.imshow("Ek Boond - capture", view)

    except KeyboardInterrupt:
        print("\n[run] stopped")
    finally:
        if not args.no_display:
            cv2.destroyAllWindows()
        total_mb = sum(os.path.getsize(os.path.join(folder, f))
                       for f in os.listdir(folder)
                       if f.endswith(".jpg")) / 1e6
        print(f"\n\n{saved} new images saved to {os.path.abspath(folder)}")
        if skipped:
            print(f"{skipped} frames discarded as incomplete or undecodable")
        if duplicates:
            print(f"{duplicates} frames skipped as identical to the one before")
        print(f"folder now holds {existing + saved} images, {total_mb:.1f} MB")
        if saved and saved < 40:
            print("\nThat is a thin dataset. Aim for 50-100 per plant, from "
                  "several angles and distances.")


if __name__ == "__main__":
    main()
