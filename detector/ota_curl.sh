#!/bin/bash
# Wireless firmware upload by plain HTTP POST.
#
# This is the fallback that needs nothing but curl - no mDNS discovery, no
# Arduino IDE network port, no espota.py. Two independent routes into the
# board means a failure of either one still does not cost you the cable.
#
#   1. Arduino IDE:  Sketch > Export Compiled Binary
#   2. ./ota_curl.sh                 upload to the board (192.168.4.1)
#      ./ota_curl.sh 192.168.4.1     or another one
#
# A failed upload is safe: the board aborts, reboots, and comes back on the
# old firmware, which is still sitting untouched in the other flash bank.

set -euo pipefail

IP="${1:-192.168.4.1}"
TOKEN="CHANGE_ME_PASSWORD"
SKETCH_DIR="$(cd "$(dirname "$0")/../firmware/ekboond_node" && pwd)"

BIN=$(find "$SKETCH_DIR" -name "*.ino.bin" ! -name "*bootloader*" \
      ! -name "*partitions*" 2>/dev/null | sort | tail -1)

if [ -z "$BIN" ]; then
  echo "No compiled .bin found under $SKETCH_DIR"
  echo "In Arduino IDE:  Sketch > Export Compiled Binary"
  exit 1
fi

echo "binary : $BIN  ($(wc -c < "$BIN") bytes)"
echo "target : http://$IP/update"
echo

curl -X POST --data-binary "@$BIN" \
     --max-time 180 \
     "http://$IP/update?token=$TOKEN"
echo
echo "Watch the Serial Monitor for progress if you have USB connected for power."
