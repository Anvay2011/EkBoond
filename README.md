# Ek Boond: target the weed, not the field

[![Tests](https://github.com/Anvay2011/EkBoond/actions/workflows/tests.yml/badge.svg)](https://github.com/Anvay2011/EkBoond/actions/workflows/tests.yml)

![Ek Boond prototype clamped on a sprayer lance](docs/images/prototype.jpg)

**Ek Boond** ("one drop") clips onto the knapsack sprayer a farmer already owns. A camera at the nozzle spots each weed, and a fast solenoid valve opens only over it. The farmer uses less herbicide and breathes in less of it.

| | |
|---|---|
| **Hardware** | Seeed XIAO ESP32-S3 Sense (OV2640 camera), L298N driver, 12 V solenoid valve |
| **Detection** | YOLOv11s weed model, about 28 ms a frame (about 25 fps), mAP50 0.974 on its [validation images](docs/TESTING.md#weed-model) |
| **Herbicide saved** | 33–67% in our grid model, depending on weed cover (not yet measured in a field) |
| **Parts cost** | ₹2,930 a kit at quantity 1 |
| **Result** | National finalist, top 26 of 157 teams, Imperial Schools STEMathon India 2026 |

> Built September–November 2026. Published to GitHub in December 2026.

## Videos

- ▶️ [Weed spraying demo](https://youtu.be/qZnM4_3llvc)
- ▶️ [STEMathon video submission (STEM140)](https://youtu.be/fNFg_gU2NCA)
- ▶️ [STEMathon AI video](https://youtu.be/1ElUXGMhY0Y)
- ▶️ [STEMathon farmer video](https://youtube.com/shorts/OiLBMhYLMMM)
- ▶️ [App demo](https://youtube.com/shorts/vZPN4WvCh8k)

## How it works

```
OV2640 camera ─► XIAO ESP32-S3 ─► YOLOv11s weed detection ─► solenoid valve ─► nozzle
```

1. **See:** the XIAO streams camera frames over Wi-Fi.
2. **Detect:** a YOLOv11s model on a laptop finds weeds in each frame (about 28 ms).
3. **Spray:** if a weed is in the spray zone, the laptop tells the XIAO to open the valve (about 20 ms to open, from the datasheet). Camera to nozzle is about 48 ms (estimated).
4. **Stay safe:** the laptop closes the valve if the video freezes for 1 s. If the link itself drops, the board closes it (1.5 s watchdog), and it never stays open longer than 8 s.

<p align="center"><img src="docs/images/detection.jpg" width="45%" alt="A weed detected in the camera view"> <img src="docs/images/mount_cad.jpg" width="45%" alt="CAD model of the clip-on mount"></p>
<p align="center"><sub>Left: what the camera sees, with a weed detected. Right: CAD model of the clip-on mount.</sub></p>

Architecture and design history: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Farmer app

An Android app (Flutter) that works offline, in English, हिन्दी, मराठी, తెలుగు and ಕನ್ನಡ, with read-aloud:
- scan a weed to identify it. For one weed so far, *Chenopodium album* (bathua), the app also lists label-rate herbicides for 12 crops. **An agronomist has not reviewed that table, so it is not for field use yet**
- how-to videos: attach the unit, clean the nozzle, change the valve, battery care, safety (written steps; videos to come)
- the "Call us" button is a demo screen in this build and places no call

## What's in this repo

| Folder | Contents |
|---|---|
| `firmware/ekboond_node/` | Current firmware: camera stream + valve switch (flash once) |
| `firmware/weed_sprayer_v3…v5`, `_roi`, `_ap`, `_stream` | Earlier on-device detector versions (Edge Impulse FOMO) |
| `firmware/ekboond_sprayer_node/`, `_node_2` | Earlier camera and valve firmware. The first makes its own hotspot, the second joins your Wi-Fi. `ekboond_node` replaced both |
| `firmware/ekboond_valve_test/`, `ekboond_wifi_capture/` | Valve test and dataset capture tools |
| `detector/` | Laptop detection, dataset capture, labelling and training scripts, trained models |
| `app/` | Flutter farmer app |
| `cad/sprayer_mount/` | Clip-on clamp and camera box (STL + build scripts) |
| `cad/electronics_box/` | Battery and driver enclosure (OpenSCAD + STL) |
| `docs/` | Architecture, parts list, testing and timeline |

## Quick start

1. Flash `firmware/ekboond_node/ekboond_node.ino` (board `XIAO_ESP32S3`, PSRAM `OPI PSRAM`, USB CDC On Boot `Enabled`).
2. Read the IP address in the Serial Monitor at 115200 baud and open `http://<ip>/` to check the stream.
3. `cd detector && pip3 install -r requirements.txt && python3 ekboond_detect.py`

Before flashing, replace the placeholders `YOUR_WIFI_NAME`, `YOUR_WIFI_PASSWORD` and `CHANGE_ME_PASSWORD` (hotspot and update password, at least 8 characters) in the firmware and the `detector/` scripts.

Wiring and full steps: [detector/README.md](detector/README.md). Parts: [docs/BOM.md](docs/BOM.md).

## Result

**National finalist**, one of the top 26 teams out of 157, Imperial Schools STEMathon India 2026, Mumbai, 21–22 November 2026, organised by Imperial College London.

<img src="docs/images/stemathon_certificate.jpg" width="320" alt="STEMathon certificate">

## Team

Team Ek Boond: Abhishek, Rishima and **Anvay Varshney** ([@Anvay2011](https://github.com/Anvay2011)). Anvay built the full prototype: hardware, firmware, detection and app.

## Licence

[MIT](LICENSE) © 2026 Anvay Varshney
