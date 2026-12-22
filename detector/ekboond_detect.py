#!/usr/bin/env python3
"""
================================================================================
 Ek Boond - product_v2 LAPTOP DETECTOR
================================================================================

 The board streams video and switches the valve. Everything else is here.
 THIS IS THE ONLY FILE YOU EDIT FROM NOW ON.

 SETUP (once)
   python3 -m pip install ultralytics opencv-python requests numpy

 RUN
   python3 ekboond_detect.py                     # uses the default board IP
   python3 ekboond_detect.py --host 192.168.4.1  # if the IP moved

 THE TWO FPS NUMBERS IN THE WINDOW TELL YOU WHAT IS SLOW
   stream NN   frames per second arriving from the board  -> WiFi / camera
   detect NN   frames per second YOLO is finishing        -> your laptop
   Whichever is lower is the bottleneck. Fix that one, ignore the other.

 MAKING THE STREAM FASTER (no re-flashing - the board obeys at runtime)
   --res QQVGA        160x120, fastest
   --res QVGA         320x240, the default, plenty for YOLO
   --res VGA          640x480, nicer video, roughly 4x the data of QVGA
   --quality 20       bigger number = more compression = smaller frames

 ORIENTATION
   --flip v      up/down
   --flip h      left/right
   --flip both   180 degrees: up/down AND left/right (the default)
   --flip none   exactly as the board sends it

 MAKING DETECTION FASTER
   --imgsz 320        smaller inference size
   --device cpu       if MPS misbehaves on the Mac

 KEYS
   q quit (valve always closes on exit)   space pause   o force open
   [ narrow the centre ROI   ] widen it   g ROI on/off
================================================================================
"""

import argparse
import os
import random
import re
import statistics
import sys
import threading
import time

# Every weights file this script uses is already on disk. Without this,
# ultralytics tries to reach github.com when a filename does not match a
# local file -- and on the board's AP, which has no internet, DNS retries
# block for MINUTES before failing. Set before ultralytics is imported.
os.environ.setdefault("YOLO_OFFLINE", "True")

import cv2
import numpy as np
import requests

# ==============================================================================
#  TUNING
# ==============================================================================

DEFAULT_HOST    = "192.168.4.1"      # the board in hotspot mode; --host to override
DEFAULT_CLASSES = "weed"
DEFAULT_CONF    = 0.6
DEFAULT_MODEL   = "weed_model.pt"

# --- centre ROI ----------------------------------------------------------
# The valve only fires while the CENTRE of a detected box sits between two
# vertical lines in the middle of the frame. A plant seen at the edge is not
# under the nozzle yet, so it must not be sprayed.
#
# CENTER_ROI_WIDTH is in PIXELS and the band is always centred automatically:
# change this one number and both lines move, half the change each side.
# Frames are QVGA 320 wide, so 30 px puts the lines at x=145 and x=175.
# 0 disables the ROI entirely (any detection anywhere fires).
CENTER_ROI_WIDTH  = 40      # pixels

# Only change this to shift the band off-centre, e.g. if the nozzle does not
# line up with the middle of the camera. 0.0 = far left, 0.5 = centred.
CENTER_ROI_OFFSET = 0.50

ON_STREAK      = 2      # consecutive hit frames before the valve opens
OFF_STREAK     = 5      # consecutive miss frames before the valve closes

HEARTBEAT_S    = 0.40   # must stay well under the board's 1500 ms watchdog
HTTP_TIMEOUT_S = 1.5

# The valve may only stay open while fresh frames are being checked. If the
# video freezes, or the detector hangs, the heartbeat stops after this long
# and the valve is told to close.
FRAME_TIMEOUT_S = 1.0


# ==============================================================================
#  MJPEG READER - a thread that holds only the newest frame
# ==============================================================================

_CONTENT_LENGTH = re.compile(rb"Content-Length:\s*(\d+)", re.I)


class StreamReader(threading.Thread):
    """Keeps the latest frame only, so detection never runs on stale video.

    `seq` increments on every new frame. The main loop uses it to skip
    re-running YOLO on a frame it has already seen, which matters when the
    stream is slower than the laptop.
    """

    def __init__(self, url, flip="v"):
        super().__init__(daemon=True)
        self.url = url
        # Applied in here, so detection and display always agree. Flipping only
        # at draw time would leave the boxes upside down relative to the image.
        #   "v" = up/down, "h" = left/right, "both" = 180 deg, "none" = as sent
        self._flip_code = {"v": 0, "h": 1, "both": -1}.get(flip)
        self._frame = None
        self._seq = 0
        self._lock = threading.Lock()
        self._stop = threading.Event()
        self.last_error = None
        self.error_repeats = 0
        self.bad_frames = 0
        self.resyncs = 0
        self.truncated = 0

    def run(self):
        while not self._stop.is_set():
            try:
                with requests.get(self.url, stream=True, timeout=10) as r:
                    r.raise_for_status()
                    self.last_error = None
                    buf = b""
                    for chunk in r.iter_content(chunk_size=8192):
                        if self._stop.is_set():
                            return
                        if not chunk:
                            continue
                        buf += chunk
                        # Frames are delimited by the part's Content-Length,
                        # NOT by scanning for the JPEG end marker. 0xFFD9 can
                        # legally occur inside a marker segment's payload, and
                        # a false match truncates that frame AND desynchronises
                        # every frame after it - which looks like the stream
                        # randomly collapsing.
                        while True:
                            h = buf.find(b"\r\n\r\n")
                            if h == -1:
                                break
                            m = _CONTENT_LENGTH.search(buf[:h])
                            if not m:
                                # Not a part header we understand. Drop up to
                                # the next boundary and resynchronise.
                                nxt = buf.find(b"--", h + 4)
                                buf = buf[nxt:] if nxt != -1 else b""
                                self.resyncs += 1
                                break
                            n = int(m.group(1))
                            start = h + 4
                            if len(buf) < start + n:
                                break                 # frame not fully here yet
                            jpg = buf[start:start + n]
                            buf = buf[start + n:]

                            # A valid JPEG starts FFD8 and ends FFD9. If the
                            # sensor was overclocked past what the capture path
                            # can sustain, frames arrive truncated - they still
                            # half-decode, so counting them as "frames" makes a
                            # broken setting look fast. Reject them here.
                            if (len(jpg) < 4 or jpg[:2] != b"\xff\xd8"
                                    or jpg[-2:] != b"\xff\xd9"):
                                self.truncated += 1
                                continue

                            img = cv2.imdecode(
                                np.frombuffer(jpg, dtype=np.uint8),
                                cv2.IMREAD_COLOR,
                            )
                            if img is None:
                                self.bad_frames += 1
                                continue
                            if self._flip_code is not None:
                                img = cv2.flip(img, self._flip_code)
                            with self._lock:
                                self._frame = img
                                self._seq += 1
                        if len(buf) > 2_000_000:    # lost sync, start over
                            buf = b""
            except Exception as exc:                        # noqa: BLE001
                msg = str(exc)
                # Repeating an identical failure once a second buries whatever
                # else is on screen, so say it once and then count it.
                if msg != self.last_error:
                    print(f"[stream] {msg} - reconnecting")
                    self.error_repeats = 0
                else:
                    self.error_repeats += 1
                    if self.error_repeats in (10, 100, 1000):
                        print(f"[stream] same error x{self.error_repeats}")
                self.last_error = msg
                time.sleep(0.5)

    def read(self):
        """Returns (frame_copy_or_None, seq)."""
        with self._lock:
            if self._frame is None:
                return None, self._seq
            return self._frame.copy(), self._seq

    def stop(self):
        self._stop.set()


# ==============================================================================
#  VALVE CONTROLLER - holds the board's watchdog fed
# ==============================================================================

class ValveController(threading.Thread):
    """Owns the desired valve state and repeats it to the board.

    The board shuts the valve by itself after 1.5 s of silence, so this
    heartbeat is what keeps it open. If this script dies, the valve shuts.
    That is the safety design, not a bug.

    The heartbeat is not unconditional: the main loop must call feed() for
    every frame it checks. A frozen picture must not hold the valve open just
    because the last frame happened to contain a weed.
    """

    def __init__(self, host, dry_run=False):
        super().__init__(daemon=True)
        self.base = f"http://{host}"
        self.dry_run = dry_run
        self._want_open = False
        self._dirty = True
        self._fed_at = time.monotonic()
        self.timeouts = 0               # times a freeze closed the valve
        self._stop = threading.Event()
        self.online = False
        self.locked = False
        self._tick = 0
        # Board health, refreshed about every 2 s.
        self.temp_c = None
        self.heap = None
        self.uptime = None
        self.rssi = None
        self.cam_fail = None
        self.reboots = 0
        self.max_grab = None
        self.max_send = None
        self.slow_frames = None

    def set(self, open_valve: bool):
        if open_valve != self._want_open:
            self._want_open = open_valve
            self._dirty = True          # send at once, do not wait for the tick

    def feed(self):
        """Call for every frame checked: proof that detection is live."""
        self._fed_at = time.monotonic()

    @property
    def is_open(self):
        return self._want_open

    def _send(self, open_valve):
        if self.dry_run:
            self.online = True
            return
        try:
            r = requests.get(
                f"{self.base}/spray",
                params={"on": 1 if open_valve else 0},
                timeout=HTTP_TIMEOUT_S,
            )
            self.online = r.ok
            if r.ok:
                try:
                    self.locked = bool(r.json().get("locked", False))
                except ValueError:
                    pass
        except requests.RequestException as exc:
            if self.online:
                print(f"[valve] board unreachable: {exc}")
            self.online = False

    def poll_status(self):
        try:
            r = requests.get(f"{self.base}/status", timeout=1.5)
            if not r.ok:
                return
            j = r.json()
            up = j.get("uptime_s")
            # Uptime going backwards is the board having restarted under us.
            if up is not None and self.uptime is not None and up < self.uptime:
                self.reboots += 1
                print(f"\n[board] *** REBOOTED *** (uptime {self.uptime}s -> "
                      f"{up}s). That is a crash or a brownout, not overheating.")
            self.uptime = up
            self.temp_c = j.get("temp_c")
            self.heap = j.get("heap")
            self.rssi = j.get("rssi")
            self.cam_fail = j.get("cam_fail")
            self.max_grab = j.get("max_grab_ms")
            self.max_send = j.get("max_send_ms")
            self.slow_frames = j.get("slow_frames")
        except (requests.RequestException, ValueError):
            pass

    def run(self):
        while not self._stop.is_set():
            if (self._want_open
                    and time.monotonic() - self._fed_at > FRAME_TIMEOUT_S):
                self.timeouts += 1
                print(f"\n[valve] no new frame for {FRAME_TIMEOUT_S:.1f}s - "
                      f"closing")
                self.set(False)
            if self._dirty:
                self._dirty = False
                self._send(self._want_open)
            elif self._want_open:
                self._send(True)        # heartbeat, only needed while open
            self._tick += 1
            if self._tick % 5 == 0:     # roughly every 2 s
                self.poll_status()
            self._stop.wait(HEARTBEAT_S)

    def shutdown(self):
        """Always close the valve on the way out, even after a crash."""
        self._stop.set()
        self._want_open = False
        for _ in range(3):
            self._send(False)
            time.sleep(0.1)


# ==============================================================================
#  HELPERS
# ==============================================================================

def configure_board(host, res, quality, xclk=None):
    """Set resolution / quality / clock on the board at runtime. No re-flash."""
    params = {}
    if res:
        params["framesize"] = res
    if quality:
        params["quality"] = quality
    if xclk:
        params["xclk"] = xclk
    if not params:
        return
    try:
        r = requests.get(f"http://{host}/config", params=params, timeout=3)
        print(f"[board] config -> {r.text}")
    except requests.RequestException as exc:
        print(f"[board] could not set config ({exc}) - "
              f"is the firmware older than product_v2?")


def pick_device(requested):
    if requested != "auto":
        return requested
    try:
        import torch
        if torch.backends.mps.is_available():
            return "mps"
        if torch.cuda.is_available():
            return "cuda"
    except Exception:                                   # noqa: BLE001
        pass
    return "cpu"


def wait_idle(host, timeout=12):
    """Block until the board reports no live stream connections.

    A connection the board has not reaped yet still eats a socket and sensor
    time. Measuring without this gives results that depend on test ORDER
    rather than on the setting being tested.
    """
    t0 = time.time()
    while time.time() - t0 < timeout:
        try:
            j = requests.get(f"http://{host}/status", timeout=2).json()
            n = j.get("stream_clients")
            if n is None:
                return None          # older firmware, cannot tell
            if n <= 0:
                return True
        except (requests.RequestException, ValueError):
            pass
        time.sleep(0.5)
    return False


def stream_url(args):
    host = args.host.split(":")[0]      # tolerate "1.2.3.4:80" being passed
    return f"http://{host}:{args.stream_port}/stream"


def measure(url, seconds, flip="none"):
    """One clean measurement. Returns (good_fps, percent_corrupt).

    good_fps counts only frames that decoded intact. A setting that delivers
    lots of broken frames must not be allowed to win on throughput.
    """
    r = StreamReader(url, flip=flip)
    r.start()
    t0 = time.time()
    while r.read()[0] is None and time.time() - t0 < 10:
        time.sleep(0.05)
    if r.read()[0] is None:
        # Nothing decoded at all. If frames WERE arriving but every one was
        # broken, that is 100% corruption, not "no stream" - the difference
        # decides whether you debug the network or the camera clock.
        seen_bad = r.truncated + r.bad_frames
        r.stop()
        return 0.0, (100.0 if seen_bad else 0.0)
    start = r.read()[1]
    bad0 = r.truncated + r.bad_frames
    time.sleep(seconds)
    good = r.read()[1] - start
    bad = (r.truncated + r.bad_frames) - bad0
    r.stop()
    total = good + bad
    return good / seconds, (100.0 * bad / total if total else 0.0)


def benchmark(args, model, device, target_ids, seconds=8):
    """Time the two halves separately, so the bottleneck is a fact not a guess."""
    # Phase 0 MUST run with no stream open. Measuring the camera while the
    # board is also streaming measures the two fighting each other, which is
    # what made an earlier version of this report 13.8 fps for a sensor that
    # actually does 29.
    print("\n[bench] phase 0: camera alone, nothing streaming ...")
    idle = wait_idle(args.host)
    if idle is False:
        print("[bench] WARNING: board still reports live stream clients - "
              "close any browser tab on it; this reading will be low")
    cam_fps = None
    try:
        j = requests.get(f"http://{args.host}/selftest", timeout=15).json()
        cam_fps = float(j.get("camera_fps", 0))
        print(f"[bench] camera alone      : {cam_fps:5.1f} fps  "
              f"({j.get('framesize')}, {j.get('avg_bytes')} bytes/frame, "
              f"needs {j.get('est_kbps_needed')} kbps, RSSI {j.get('rssi')} dBm)")
    except Exception as exc:                                   # noqa: BLE001
        print(f"[bench] /selftest unavailable ({exc})")
        print("[bench] -> your board is running OLDER firmware. Re-flash "
              "ekboond_node.ino, or --res and --quality are being ignored too.")

    print(f"\n[bench] phase 1: stream only, no YOLO, {seconds}s ...")
    reader = StreamReader(stream_url(args), flip=args.flip)
    reader.start()
    t0 = time.time()
    while reader.read()[0] is None and time.time() - t0 < 15:
        time.sleep(0.05)
    start_seq = reader.read()[1]
    time.sleep(seconds)
    stream_fps = (reader.read()[1] - start_seq) / seconds
    print(f"[bench] stream alone      : {stream_fps:5.1f} fps")

    frame, _ = reader.read()
    reader.stop()
    if frame is None:
        print("[bench] no frame to test inference on")
        return

    print(f"[bench] phase 2: YOLO on one frame, repeatedly, ~{seconds}s ...")
    model.predict(frame, conf=args.conf, imgsz=args.imgsz,
                  classes=target_ids, device=device, verbose=False)  # warm up
    n, t0 = 0, time.time()
    while time.time() - t0 < seconds:
        model.predict(frame, conf=args.conf, imgsz=args.imgsz,
                      classes=target_ids, device=device, verbose=False)
        n += 1
    infer_fps = n / (time.time() - t0)
    print(f"[bench] YOLO alone        : {infer_fps:5.1f} fps  "
          f"({1000.0 / infer_fps:.0f} ms per frame, {device})")

    print("\n[bench] ---------- verdict ----------")
    if cam_fps:
        if stream_fps >= cam_fps * 0.85:
            print(f"[bench] The stream is keeping up with the camera "
                  f"({stream_fps:.1f} of {cam_fps:.1f} fps).")
            print(f"[bench] The CAMERA is now your ceiling. Only a smaller "
                  f"frame size raises it: --res QQVGA")
        else:
            lost = 100 * (1 - stream_fps / cam_fps)
            print(f"[bench] Losing {lost:.0f}% in transit: camera makes "
                  f"{cam_fps:.1f} fps, only {stream_fps:.1f} arrive.")
            print(f"[bench] At {args.imgsz}px that is roughly "
                  f"{stream_fps * 8.7:.0f} kB/s, nowhere near a WiFi limit, "
                  f"so run --sweep to find which transport setting fixes it.")
    if infer_fps > stream_fps * 2:
        print(f"[bench] The laptop is not involved: YOLO runs "
              f"{infer_fps / max(stream_fps, 0.1):.0f}x faster than frames "
              f"arrive. Changing model or imgsz will do nothing.")
    print("[bench] --------------------------------\n")


def _combo_for(combos, label):
    for l, fs, q, xclk, nd, ow in combos:
        if l == label:
            return (fs, q, xclk, nd, ow)
    return None


def sweep(args, seconds=6, reps=2):
    """Measure settings properly: randomised order, repeated, drift-checked.

    The first version of this ran the settings in a fixed order and produced
    a table whose numbers rose steadily from the first row to the last. That
    is the signature of an ORDER effect, not of the settings - most likely
    stream connections from the previous test still being held open. So now:
      - the board is waited on until it reports zero live stream clients,
      - the order is shuffled on every pass,
      - each setting is measured twice,
      - and a disagreement between passes is REPORTED, not averaged away,
        because an unstable measurement is not a result.
    """
    combos = [
        # label              framesize quality xclk      nodelay onewrite
        ("baseline",         "QVGA",   12,     20000000, 1, 0),
        ("no TCP_NODELAY",   "QVGA",   12,     20000000, 0, 0),
        ("one write/frame",  "QVGA",   12,     20000000, 1, 1),
        ("xclk 24MHz",       "QVGA",   12,     24000000, 1, 0),
        ("quality 25",       "QVGA",   25,     20000000, 1, 0),
        ("QQVGA",            "QQVGA",  12,     20000000, 1, 0),
    ]

    if wait_idle(args.host, timeout=3) is None:
        print("\nThis firmware does not report stream_clients, so the sweep "
              "cannot tell when the board is idle.\nRe-flash before trusting "
              "anything it prints.\n")

    results = {label: [] for label, *_ in combos}
    cams = {label: [] for label, *_ in combos}
    corrupt = {label: [] for label, *_ in combos}
    total, done = len(combos) * reps, 0

    print(f"\n{len(combos)} settings x {reps} passes, "
          f"roughly {total * (seconds + 6) // 60 + 1} minutes.\n")

    for rep in range(reps):
        order = combos[:]
        random.shuffle(order)
        print(f"--- pass {rep + 1}: " + ", ".join(c[0] for c in order))

        for label, fs, q, xclk, nodelay, onewrite in order:
            done += 1
            if wait_idle(args.host) is False:
                print(f"  [{done}/{total}] {label:20s} SKIPPED - board never "
                      f"reported idle")
                continue
            try:
                requests.get(f"http://{args.host}/config", timeout=10, params={
                    "framesize": fs, "quality": q, "xclk": xclk,
                    "nodelay": nodelay, "onewrite": onewrite,
                })
            except requests.RequestException as exc:
                print(f"  [{done}/{total}] {label:20s} config failed: {exc}")
                continue

            time.sleep(1.5)                 # let the sensor settle

            cam = 0.0
            try:
                cam = float(requests.get(f"http://{args.host}/selftest",
                                         timeout=20).json().get("camera_fps", 0))
            except (requests.RequestException, ValueError):
                pass

            fps, bad = measure(stream_url(args), seconds)
            results[label].append(fps)
            cams[label].append(cam)
            corrupt[label].append(bad)
            flag = f"   {bad:.0f}% CORRUPT" if bad >= 1 else ""
            print(f"  [{done}/{total}] {label:20s} camera {cam:5.1f}   "
                  f"stream {fps:5.1f}{flag}")

    print(f"\n{'setting':20s} {'camera':>8s} {'good fps':>9s} {'spread':>7s} "
          f"{'corrupt':>8s}  note")
    print("-" * 82)

    ranked = []
    for label, *_ in combos:
        vals = results[label]
        if not vals:
            print(f"{label:20s} {'-':>8s} {'-':>8s} {'-':>8s}  no data")
            continue
        mean = statistics.mean(vals)
        spread = max(vals) - min(vals)
        good_cams = [c for c in cams[label] if c]
        cam = statistics.mean(good_cams) if good_cams else 0.0
        bad = statistics.mean(corrupt[label]) if corrupt[label] else 0.0

        if bad >= 1.0:
            note = f"BROKEN FRAMES - do not use"
        elif len(vals) > 1 and mean and spread > mean * 0.25:
            note = "UNSTABLE: " + ", ".join(f"{v:.1f}" for v in vals)
        elif cam and mean >= cam * 0.85:
            note = "stream keeping up with camera"
        elif cam:
            note = f"losing {100 * (1 - mean / cam):.0f}% in transit"
        else:
            note = ""

        print(f"{label:20s} {cam:8.1f} {mean:9.1f} {spread:7.1f} "
              f"{bad:7.0f}%  {note}")
        # A setting that corrupts frames is disqualified, however fast it looks.
        if bad < 1.0:
            ranked.append((mean, spread, label, _combo_for(combos, label)))

    print("-" * 74)
    if not ranked:
        print("No usable results: every setting either failed to stream or "
              "produced broken frames.\n")
        return

    ranked.sort(key=lambda r: r[0], reverse=True)
    mean, spread, label, cfg = ranked[0]
    fs, q, xclk, nodelay, onewrite = cfg

    if mean < 0.5:
        print("NO RESULT: not a single setting produced a usable stream.")
        print("That is not a tuning problem - the video path is broken.")
        print(f"  - open {stream_url(args)} in a browser and see what happens")
        print(f"  - check --host {args.host} and --stream-port "
              f"{args.stream_port} are right")
        print("  - check the board is still up:  curl http://"
              f"{args.host}/status\n")
        return

    print(f"BEST: {label} at {mean:.1f} fps")
    if len(ranked) > 1:
        gap = mean - ranked[1][0]
        if gap < max(spread, ranked[1][1]):
            print(f"      Only {gap:.1f} fps ahead of {ranked[1][2]}, which is "
                  f"inside this test's own noise. Treat them as equal.")
    print("\nApply it:")
    print(f'  curl "http://{args.host}/config?framesize={fs}&quality={q}'
          f'&xclk={xclk}&nodelay={nodelay}&onewrite={onewrite}"')
    print(f"  python3 ekboond_detect.py --res {fs} --quality {q}\n")


def parse_args():
    p = argparse.ArgumentParser(
        description="Ek Boond laptop-side detector",
        formatter_class=argparse.ArgumentDefaultsHelpFormatter,
    )
    p.add_argument("--host", default=DEFAULT_HOST,
                   help="board IP address; override if DHCP moves the board")
    p.add_argument("--stream-port", type=int, default=81,
                   help="port the board serves MJPEG on")
    p.add_argument("--classes", default=DEFAULT_CLASSES,
                   help="comma-separated class names, from the model, that open the "
                        "valve")
    p.add_argument("--conf", type=float, default=DEFAULT_CONF,
                   help="minimum detection confidence")
    p.add_argument("--model", default=DEFAULT_MODEL,
                   help="YOLO weights file")
    p.add_argument("--imgsz", type=int, default=320,
                   help="inference size; lower is faster")
    p.add_argument("--device", default="auto",
                   choices=["auto", "mps", "cpu", "cuda"],
                   help="where YOLO runs")
    p.add_argument("--res", default="QVGA",
                   choices=["QQVGA", "QVGA", "CIF", "HVGA", "VGA", "SVGA", "keep"],
                   help="camera resolution to request from the board")
    p.add_argument("--detect-every", type=int, default=1, metavar="N",
                   help="run YOLO on every Nth frame only. The video stays at "
                        "full rate; 2 or 3 makes it much smoother when the "
                        "laptop is the bottleneck")
    p.add_argument("--log", metavar="FILE",
                   help="append a CSV of time, fps, board temperature, heap "
                        "and stalls - use this to catch a freeze that only "
                        "happens after a while")
    p.add_argument("--sweep", action="store_true",
                   help="try several camera and transport settings, measure "
                        "each, and print the fastest. Use this instead of "
                        "guessing which setting matters.")
    p.add_argument("--benchmark", action="store_true",
                   help="measure stream speed and inference speed separately, "
                        "then exit. Run this first when it feels slow.")
    p.add_argument("--flip", default="both", choices=["none", "v", "h", "both"],
                   help="flip the incoming video: v = up/down, h = left/right, "
                        "both = 180 degrees")
    p.add_argument("--xclk", type=int, default=0,
                   help="camera clock in Hz, e.g. 24000000 (0 = leave as is)")
    p.add_argument("--quality", type=int, default=0,
                   help="JPEG quality 10-63, bigger = smaller frames (0 = leave)")
    p.add_argument("--dry-run", action="store_true",
                   help="detect only, never command the valve")
    p.add_argument("--roi-width", type=int, default=CENTER_ROI_WIDTH,
                   metavar="PX",
                   help="width of the centre ROI in PIXELS, always centred "
                        "(0 = no ROI, fire anywhere)")
    p.add_argument("--roi-offset", type=float, default=CENTER_ROI_OFFSET,
                   metavar="F",
                   help="where the ROI sits across the frame, 0.0 left to "
                        "1.0 right (default 0.5, centred)")
    p.add_argument("--no-display", action="store_true",
                   help="do not open a preview window")
    return p.parse_args()


# ==============================================================================
#  MAIN
# ==============================================================================

def main():
    args = parse_args()

    if args.sweep:
        sweep(args)
        return

    try:
        from ultralytics import YOLO
    except ImportError:
        sys.exit("ultralytics is not installed.  Run:\n"
                 "  python3 -m pip install ultralytics opencv-python requests numpy")

    import platform
    arch = platform.machine()
    device = pick_device(args.device)
    print(f"[python] {platform.python_version()} on {arch}")
    if arch == "x86_64":
        print("[python] WARNING: this is an Intel build. On an Apple Silicon "
              "Mac that means Rosetta, which is far slower and has no GPU "
              "support. Use an arm64 python3 instead.")
    # Fail in one second with a useful message instead of hanging on a
    # download that cannot work while joined to the board's AP.
    if not os.path.exists(args.model):
        here = os.path.dirname(os.path.abspath(__file__))
        local = sorted(f for f in os.listdir(here) if f.endswith(".pt"))
        sys.exit(f"Model file '{args.model}' is not here.\n"
                 f"  cwd: {os.getcwd()}\n"
                 f"  .pt files in {here}: {', '.join(local) or 'none'}\n"
                 f"Pass one with --model, e.g. --model weed_model.pt")

    print(f"[model] loading {args.model} on '{device}' ...")
    model = YOLO(args.model)

    names = model.names
    wanted = [c.strip().lower() for c in args.classes.split(",") if c.strip()]
    target_ids = [i for i, n in names.items() if n.lower() in wanted]
    if not target_ids:
        sys.exit(f"None of {wanted} exist in this model.\n"
                 f"Available: {sorted(names.values())}")
    print(f"[model] triggering on {[names[i] for i in target_ids]}")

    # Resolution is a Python decision now, so set it before streaming.
    configure_board(args.host,
                    None if args.res == "keep" else args.res,
                    args.quality or None,
                    args.xclk or None)

    if args.benchmark:
        benchmark(args, model, device, target_ids)
        return

    url = stream_url(args)
    print(f"[stream] {url}")
    reader = StreamReader(url, flip=args.flip)
    if args.flip != "none":
        print(f"[stream] flipping video: {args.flip}")
    reader.start()

    valve = ValveController(args.host, dry_run=args.dry_run)
    valve.start()
    if args.dry_run:
        print("[valve] DRY RUN - the valve will not be touched")

    print("[stream] waiting for the first frame ...")
    t0 = time.time()
    while reader.read()[0] is None:
        if time.time() - t0 > 20:
            reader.stop()
            valve.shutdown()
            sys.exit(f"No frames after 20 s.  Open {url} in a browser "
                     f"to check, and make sure nothing ELSE is already "
                     f"watching the stream.")
        time.sleep(0.1)
    print("[stream] receiving frames\n")

    print("q = quit   space = pause   o = force open   "
          "[ ] = ROI width   g = ROI on/off")
    if args.roi_width > 0:
        print(f"[roi] valve fires only when a box centre is inside the "
              f"middle {args.roi_width} px of the frame "
              f"(offset {args.roi_offset:.2f})\n")
    else:
        print("[roi] DISABLED - any detection anywhere opens the valve\n")

    hit_streak = miss_streak = 0
    seen_timeouts = 0
    paused = False
    force_open = False
    roi_px = max(0, args.roi_width)
    roi_c  = max(0.0, min(1.0, args.roi_offset))
    last_seq = -1
    frame_no = 0
    boxes = []

    # Separate counters, so the display says which half is the bottleneck.
    t_window = time.time()
    n_stream = n_detect = 0
    fps_stream = fps_detect = 0.0
    infer_ms = 0.0

    # Freeze watch. A stall is logged with the board temperature AT THAT
    # MOMENT, so "it overheats" becomes something you can check rather than
    # a theory you wait half an hour to test.
    STALL_S = 1.5
    last_frame_t = time.time()
    stall_open = False
    stall_count = 0

    logf = None
    if args.log:
        logf = open(args.log, "a", buffering=1)
        if logf.tell() == 0:
            logf.write("wall_clock,stream_fps,detect_fps,temp_c,heap,"
                       "rssi,uptime_s,cam_fail,stalls,"
                       "max_grab_ms,max_send_ms,event\n")
        print(f"[log] appending to {args.log}")

    try:
        while True:
            frame, seq = reader.read()
            if frame is None:
                time.sleep(0.02)
                continue

            new_frame = seq != last_seq
            if new_frame:
                n_stream += 1
                last_seq = seq
                frame_no += 1

            # Never re-run YOLO on a frame already seen, and optionally skip
            # frames entirely so the video keeps its full rate.
            if (new_frame and not paused
                    and frame_no % args.detect_every == 0):
                t_inf = time.time()
                r = model.predict(frame, conf=args.conf, imgsz=args.imgsz,
                                  classes=target_ids, device=device,
                                  verbose=False)[0]
                infer_ms = (time.time() - t_inf) * 1000.0
                n_detect += 1
                valve.feed()
                if valve.timeouts != seen_timeouts:
                    # Coming back from a freeze: earn the open again.
                    seen_timeouts = valve.timeouts
                    hit_streak = 0

                fw = frame.shape[1]
                if roi_px > 0:
                    mid  = roi_c * fw
                    g_lo = mid - roi_px / 2.0
                    g_hi = mid + roi_px / 2.0
                else:
                    g_lo, g_hi = None, None

                boxes = []
                for b in (r.boxes if r.boxes is not None else []):
                    x1, y1, x2, y2 = (int(v) for v in b.xyxy[0].tolist())
                    cx = (x1 + x2) / 2.0
                    in_gate = True if g_lo is None else (g_lo <= cx <= g_hi)
                    boxes.append((x1, y1, x2, y2,
                                  names[int(b.cls[0])], float(b.conf[0]),
                                  in_gate))

                # Only a box whose centre is between the two lines counts.
                found = any(bx[6] for bx in boxes)
                if found:
                    hit_streak += 1
                    miss_streak = 0
                else:
                    miss_streak += 1
                    hit_streak = 0

                if hit_streak >= ON_STREAK:
                    valve.set(True)
                elif miss_streak >= OFF_STREAK:
                    valve.set(False)

            if force_open:              # a person is holding the key
                valve.feed()
                valve.set(True)

            now = time.time()

            # --- freeze watch -------------------------------------------
            if new_frame:
                if stall_open:
                    print(f"[stream] recovered after {now - last_frame_t:.1f}s")
                    if logf:
                        logf.write(f"{time.strftime('%H:%M:%S')},,,"
                                   f"{valve.temp_c},{valve.heap},{valve.rssi},"
                                   f"{valve.uptime},{valve.cam_fail},"
                                   f"{stall_count},{valve.max_grab},"
                                   f"{valve.max_send},recovered\n")
                    stall_open = False
                last_frame_t = now
            elif not stall_open and now - last_frame_t > STALL_S:
                stall_open = True
                stall_count += 1
                # The two timings below are what attribute the stall:
                #   grab high  -> the sensor was slow
                #   send high  -> the WiFi link was blocked
                #   both low   -> the board was fine and the LAPTOP stopped
                #                 reading, which on macOS usually means the
                #                 Wi-Fi radio went off-channel to scan
                grab, send = valve.max_grab, valve.max_send
                if grab is not None and send is not None:
                    if send >= 400:
                        blame = "WiFi link blocked on send"
                    elif grab >= 400:
                        blame = "camera was slow"
                    else:
                        blame = "board was FINE - the stall is on this laptop"
                    detail = (f"worst frame: grab {grab}ms, send {send}ms "
                              f"-> {blame}")
                else:
                    detail = "board does not report frame timings - re-flash"

                print(f"\n[stream] STALL #{stall_count} at "
                      f"{time.strftime('%H:%M:%S')} - no frame for "
                      f"{STALL_S}s\n         board {valve.temp_c}C, "
                      f"heap {valve.heap}, up {valve.uptime}s, "
                      f"camfail {valve.cam_fail}\n         {detail}")
                if logf:
                    logf.write(f"{time.strftime('%H:%M:%S')},,,"
                               f"{valve.temp_c},{valve.heap},{valve.rssi},"
                               f"{valve.uptime},{valve.cam_fail},"
                               f"{stall_count},{valve.max_grab},"
                               f"{valve.max_send},STALL\n")

            if now - t_window >= 1.0:
                fps_stream = n_stream / (now - t_window)
                fps_detect = n_detect / (now - t_window)
                n_stream = n_detect = 0
                t_window = now
                if logf:
                    logf.write(f"{time.strftime('%H:%M:%S')},{fps_stream:.1f},"
                               f"{fps_detect:.1f},{valve.temp_c},{valve.heap},"
                               f"{valve.rssi},{valve.uptime},{valve.cam_fail},"
                               f"{stall_count},{valve.max_grab},"
                               f"{valve.max_send},\n")

            if args.no_display:
                if new_frame:
                    print(f"\r{'OPEN  ' if valve.is_open else 'closed'}  "
                          f"stream {fps_stream:4.1f}  detect {fps_detect:4.1f}  "
                          f"dets={len(boxes)} "
                          f"in-gate={sum(1 for bx in boxes if bx[6])}   ",
                          end="", flush=True)
                time.sleep(0.01)
                continue

            view = frame.copy()
            h, w = view.shape[:2]

            armed = any(bx[6] for bx in boxes)

            # The two ROI lines. Green once something is between them.
            if roi_px > 0:
                mid = roi_c * w
                gx1 = int(round(mid - roi_px / 2.0))
                gx2 = int(round(mid + roi_px / 2.0))
                g_col = (0, 220, 0) if armed else (0, 0, 255)
                cv2.line(view, (gx1, 46), (gx1, h), g_col, 2)
                cv2.line(view, (gx2, 46), (gx2, h), g_col, 2)

            for x1, y1, x2, y2, cls, conf, in_gate in boxes:
                col = (0, 220, 0) if in_gate else (0, 170, 255)
                cv2.rectangle(view, (x1, y1), (x2, y2), col, 2)
                cx, cy = (x1 + x2) // 2, (y1 + y2) // 2
                cv2.circle(view, (cx, cy), 4, col, -1)
                cv2.putText(view, f"{cls} {conf:.2f}", (x1, max(y1 - 6, 12)),
                            cv2.FONT_HERSHEY_SIMPLEX, 0.5, col, 2)

            cv2.rectangle(view, (0, 0), (w, 46), (0, 0, 0), -1)
            cv2.putText(view, "VALVE OPEN" if valve.is_open else "valve closed",
                        (8, 20), cv2.FONT_HERSHEY_SIMPLEX, 0.6,
                        (0, 0, 255) if valve.is_open else (130, 130, 130), 2)

            every = "" if args.detect_every == 1 else f" 1/{args.detect_every}"
            temp = f"{valve.temp_c:.0f}C" if valve.temp_c is not None else "--"
            line2 = (f"stream {fps_stream:4.1f} fps | detect{every} "
                     f"{fps_detect:4.1f} fps ({infer_ms:3.0f} ms, {device}) | "
                     f"{w}x{h} | {temp} | "
                     f"board {'ok' if valve.online else 'OFFLINE'}")
            if roi_px > 0:
                line2 += f" | roi {roi_px}px"
            else:
                line2 += " | roi OFF"
            if stall_count:
                line2 += f" | stalls {stall_count}"
            if valve.locked:
                line2 += " | LATCHED"
            if paused:
                line2 += " | PAUSED"
            cv2.putText(view, line2, (8, 39),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.42, (190, 190, 190), 1)

            cv2.imshow("Ek Boond", view)
            key = cv2.waitKey(1) & 0xFF
            if key == ord("q"):
                break
            if key == ord(" "):
                paused = not paused
                if paused:
                    valve.set(False)
            if key == ord("["):
                roi_px = max(4, roi_px - 2)
                print(f"\n[roi] width {roi_px} px")
            if key == ord("]"):
                roi_px = roi_px + 2
                print(f"\n[roi] width {roi_px} px")
            if key == ord("g"):
                roi_px = 0 if roi_px > 0 else (args.roi_width
                                               or CENTER_ROI_WIDTH)
                print(f"\n[roi] {'OFF' if roi_px == 0 else 'ON'}")
            force_open = (key == ord("o"))

    except KeyboardInterrupt:
        print("\n[exit] interrupted")
    finally:
        print("\n[exit] closing valve and shutting down ...")
        valve.shutdown()
        reader.stop()
        if logf:
            logf.close()
        if not args.no_display:
            cv2.destroyAllWindows()
        if stall_count:
            print(f"[exit] {stall_count} stall(s) this run")
        print("[exit] done")


if __name__ == "__main__":
    main()
