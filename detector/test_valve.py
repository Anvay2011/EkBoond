#!/usr/bin/env python3
"""
Ek Boond - valve-only test.  No YOLO, no camera, nothing to install.

Run this FIRST to prove the laptop can switch the solenoid through the board.
If this clacks, the wiring and firmware are both fine and any later problem
is in the detection code.

    python3 test_valve.py                        # default board IP
    python3 test_valve.py --host 192.168.4.1     # if the IP moved

It opens the valve for 2 s, closes it for 3 s, and repeats until Ctrl-C.
"""

import argparse
import sys
import time

import requests


def spray(base, on):
    r = requests.get(f"{base}/spray", params={"on": 1 if on else 0}, timeout=2)
    r.raise_for_status()
    return r.json()


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--host", default="10.242.221.182",
                   help="board IP; override if DHCP moves the board")
    p.add_argument("--on", type=float, default=2.0, help="seconds open")
    p.add_argument("--off", type=float, default=3.0, help="seconds closed")
    args = p.parse_args()

    base = f"http://{args.host}"

    try:
        print("status:", requests.get(f"{base}/status", timeout=2).json())
    except requests.RequestException as exc:
        sys.exit(f"Cannot reach the board at {base} - {exc}")

    print("Ctrl-C to stop\n")
    try:
        while True:
            print("OPEN  ", end="", flush=True)
            # The board's watchdog shuts the valve after 1.5 s of silence,
            # so repeat the command while we want it held open.
            t_end = time.time() + args.on
            while time.time() < t_end:
                spray(base, True)
                time.sleep(0.4)
            print("-> closed")
            spray(base, False)
            time.sleep(args.off)
    except KeyboardInterrupt:
        print("\nstopping")
    finally:
        try:
            spray(base, False)
            print("valve closed")
        except requests.RequestException:
            print("WARNING: could not confirm the valve closed - check it")


if __name__ == "__main__":
    main()
