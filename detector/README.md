# Ek Boond: detector and valve

Split design: the XIAO is dumb, the laptop is smart.

| Where | File | Job |
|---|---|---|
| XIAO ESP32-S3 | [`../firmware/ekboond_node/ekboond_node.ino`](../firmware/ekboond_node/ekboond_node.ino) | camera stream + valve switch. **Flash once.** |
| Laptop | `ekboond_detect.py` | YOLO detection, decides when to spray |
| Laptop | `test_valve.py` | wiring test, no YOLO needed |

From now on, only `ekboond_detect.py` changes.

## Wiring

```
XIAO 5V (VBUS) ---- L298N 5V        (skip this wire while on USB)
XIAO GND       ---- L298N GND       <-- common ground, mandatory
XIAO D0        ---- L298N IN1
                    L298N IN2 ---- GND
                    ENA jumper ON, 5V-EN jumper ON
LiPo + / -     ---- L298N +12V / GND
Solenoid       ---- OUT1 / OUT2
```

When the MOSFET arrives: move only the D0 wire to the gate, add a flyback
diode across the solenoid. The firmware does not change.

## Order of operations

1. **Flash** `firmware/ekboond_node/ekboond_node.ino`
   Board: `XIAO_ESP32S3`, PSRAM: `OPI PSRAM`, USB CDC On Boot: `Enabled`.
   Unplug the LiPo while flashing, so USB and the L298N are not both
   feeding the 5V pin.

2. **Read the IP** from Serial Monitor at 115200 baud.
   If the WiFi fails it starts its own hotspot `EkBoond-Node` / `CHANGE_ME_PASSWORD`
   and lives at `192.168.4.1`.

3. **Check the stream** - open `http://<ip>/` in a browser. You get the
   video plus manual OPEN / CLOSE buttons.
   The raw stream is at `http://<ip>:81/stream`, not at `/`.

4. **Test the valve** (no installs needed):
   ```
   python3 test_valve.py
   ```

5. **Install YOLO** (once):
   ```
   pip3 install -r requirements.txt
   ```

6. **Run detection:**
   ```
   python3 ekboond_detect.py
   ```
   It loads `weed_model.pt` from this folder. Hold a weed, or a photo of
   one, in the middle of the picture. The valve opens. Take it away, and
   the valve closes.

## Changing what triggers it

```
python3 ekboond_detect.py --conf 0.7        # be stricter
python3 ekboond_detect.py --roi-width 60    # wider spray band, in pixels
python3 ekboond_detect.py --dry-run         # detect, never spray
```

The bundled model knows one class, `weed`. To use another model, point
`--model` at its `.pt` file and set `--classes` to one of its class names.
No re-flashing needed.

`weed_model.tflite` is the small Edge Impulse model from the September 2026
versions that ran on the board itself (`../firmware/weed_sprayer_*`). Nothing
in this folder loads it.

## Keys while running

| Key | Does |
|---|---|
| `q` | quit (valve always closes on exit) |
| `space` | pause / resume detection |
| `o` | force the valve open while held |
| `[` `]` | narrow or widen the spray band |
| `g` | spray band on / off |

## The three safety timers, and why they exist

- **Frame check, 1 s (laptop).** If no new frame has been checked for a
  second, the laptop closes the valve. A frozen picture of a weed must not
  keep spraying.
- **Watchdog, 1.5 s.** The board closes the valve if it hears nothing.
  Kill the Python script, pull the WiFi, close the laptop - the valve
  shuts instead of emptying the tank. The script sends a heartbeat every
  0.4 s to hold it open.
- **Max open, 8 s.** One continuous open longer than this force-closes and
  *latches shut* until an explicit close arrives. Cheap solenoid coils
  overheat when held open.

The last two live in the firmware, so neither can be lost by editing the
Python.

## Endpoints

| URL | Does |
|---|---|
| `http://<ip>/` | status page, live view, manual buttons |
| `http://<ip>:81/stream` | MJPEG stream (what Python reads) |
| `http://<ip>/capture` | one JPEG frame |
| `http://<ip>/spray?on=1` | open valve |
| `http://<ip>/spray?on=0` | close valve |
| `http://<ip>/status` | JSON state |

## If the video feed is slow

**Run this first. It answers the question instead of guessing:**

```
python3 ekboond_detect.py --benchmark
```

It times the stream with no YOLO, then times YOLO with no stream, and names
the bottleneck. Everything below is only worth doing to the half it names.


The window shows two separate numbers. **Whichever is lower is the bottleneck.**

```
stream 6.2 fps | detect 24.0 fps      -> the board/WiFi is the problem
stream 22.0 fps | detect 4.1 fps      -> the laptop is the problem
```

### Board side (`stream` is low)

1. **Clip the antenna on.** The XIAO ships with a U.FL antenna in the box that
   has to be attached. Seeed's own docs say to fit it for usable WiFi range.
   This is the single biggest cause.
2. **Only one viewer at a time.** Every open browser tab on `http://<ip>/` is
   a second client pulling full frames. Close the browser while Python runs.
3. **Drop the resolution** - no re-flash needed:
   ```
   python3 ekboond_detect.py --res QQVGA --quality 20
   ```
4. Get the board closer to the router, or use a 2.4 GHz network that is not
   congested. The ESP32-S3 cannot use 5 GHz at all.

### Laptop side (`detect` is low)

1. Check the device shown in the window. If it says `cpu` on your Mac, the
   Apple GPU is not being used. Try `--device mps`.
2. `--imgsz 256` is faster than the default 320.
3. The bundled model is a YOLOv11s. A YOLOv11n trained with
   `train_model.py` would be smaller and faster.

## Wireless upload (after the first USB flash)

The board offers two independent routes, so a failure of either does not
cost you the cable.

**1. Arduino IDE.** Tools > Port shows `ekboond at <ip>`. Select it and
press Upload. Password `CHANGE_ME_PASSWORD`.

**2. curl**, if the network port does not appear (mDNS on macOS is flaky):

```
# Arduino IDE: Sketch > Export Compiled Binary, then
./ota_curl.sh
```

Or by hand:

```
curl -X POST --data-binary @firmware.bin \
     "http://<ip>/update?token=CHANGE_ME_PASSWORD"
```

### Why you cannot get locked out

- WiFi and OTA start **before** the camera in `setup()`. A future firmware
  that crashes or hangs in camera init is still reachable wirelessly.
- A failed or interrupted upload keeps the old firmware in the other flash
  bank and reboots into it. There is no brick state.
- Both routes close the valve and release the camera before writing flash.

The one thing that *does* cost you the cable: flashing a build with a
`No OTA` partition scheme, or one where WiFi credentials are wrong.
