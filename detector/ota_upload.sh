#!/bin/bash
# Wireless upload by IP, for when the Arduino IDE's network port does not
# appear (mDNS discovery on macOS is unreliable).
#
#   1. In Arduino IDE: Sketch > Export Compiled Binary   (makes the .bin)
#   2. ./ota_upload.sh                    uses the default IP below
#      ./ota_upload.sh 192.168.4.1        or pass another one
#
# A failed upload is safe: the old firmware stays in the other flash bank
# and the board reboots back into it.

set -euo pipefail

IP="${1:-192.168.4.1}"
PASS="CHANGE_ME_PASSWORD"
SKETCH_DIR="$(cd "$(dirname "$0")/../firmware/ekboond_node" && pwd)"

ESPOTA=$(find "$HOME/Library/Arduino15/packages/esp32/hardware/esp32" \
         -name espota.py -maxdepth 3 2>/dev/null | sort | tail -1)

if [ -z "$ESPOTA" ]; then
  echo "Could not find espota.py."
  echo "It ships with the ESP32 board package, usually at:"
  echo "  ~/Library/Arduino15/packages/esp32/hardware/esp32/<version>/tools/espota.py"
  exit 1
fi

BIN=$(find "$SKETCH_DIR" -name "*.ino.bin" 2>/dev/null | sort | tail -1)

if [ -z "$BIN" ]; then
  echo "No compiled .bin found in $SKETCH_DIR"
  echo "In Arduino IDE use:  Sketch > Export Compiled Binary"
  exit 1
fi

echo "espota : $ESPOTA"
echo "binary : $BIN"
echo "target : $IP"
echo

python3 "$ESPOTA" -i "$IP" -p 3232 --auth="$PASS" -f "$BIN" -d -r
