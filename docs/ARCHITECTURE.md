# Architecture

## Current design: "the XIAO is simple, the laptop is smart"

| Where | File | Job |
|---|---|---|
| XIAO ESP32-S3 Sense | `firmware/ekboond_node/ekboond_node.ino` | MJPEG camera stream over Wi-Fi + valve on/off |
| Laptop | `detector/ekboond_detect.py` | YOLOv11s detection, decides when to spray |

The board is flashed once. All tuning happens in Python, which made it fast to iterate before the finals.

### Wiring (prototype)

```
XIAO D0  ── L298N IN1        L298N IN2 ── GND
XIAO GND ── L298N GND        (common ground)
LiPo +/- ── L298N 12V / GND
Solenoid ── L298N OUT1 / OUT2
```

A logic-level MOSFET with a flyback diode replaces the L298N in the next build; the firmware doesn't change.

### Safety timers

- **1 s frame check (laptop):** if no new frame has been checked for 1 s, the laptop tells the board to close the valve.
- **1.5 s watchdog:** if no command arrives from the laptop, the valve closes.
- **8 s maximum:** the valve is never held open longer than this.

## Earlier design: detection on the ESP32-S3 (September 2026)

The first versions ran an Edge Impulse FOMO model on the XIAO itself (`firmware/weed_sprayer_v3`–`v5`, `_roi`, `_stream`, `_ap`).

| Version | Change |
|---|---|
| v3 | Overlay drawn in the browser instead of burned into the JPEG |
| v4 | Zero-allocation detection to stop memory crashes |
| v5 | Found and fixed the real cause of the crashes seen in v2–v4 |
| roi | Spray only when the weed is inside a region of interest ahead of the nozzle |
| stream / ap | Live video, and a standalone hotspot mode |

For the finals, V1 moved detection to a laptop so a larger YOLOv11s model could run.

## Next version

Detection back on the ESP32-S3: an int8 model of about 200 KB, with Wi-Fi off to save power. LiFePO₄ battery for field heat.

## Detector pipeline

`capture_dataset.py` (collect frames from the camera) → `label_tool.py` / `autolabel.py` (label) → `build_row_dataset.py` → `train_model.py` (YOLOv11s) → `weed_model.pt`, which the laptop runs.

The farmer app uses a separate model: a YOLO11n with 16 weed classes, trained on the public MH-Weed16 dataset (`app/notebooks/train_mhweed16.ipynb`).
