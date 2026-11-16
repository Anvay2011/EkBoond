#!/bin/bash
# Find the Ek Boond board, whatever state it came up in.
#
#   ./find_board.sh
#
# Tries, in order:
#   1. ekboond.local          (mDNS name the board registers)
#   2. 10.242.221.182         (last known address)
#   3. 192.168.4.1            (its own hotspot, if you joined EkBoond-Node)
#   4. every address on your current subnet
#
# Prints what it found and the exact command to run next.

PORT="${PORT:-80}"
CANDIDATES=("ekboond.local" "10.242.221.182" "192.168.4.1" ${EXTRA_HOSTS:-})

probe() {   # probe <host> -> prints the status JSON on success
  curl -s -m 2 "http://$1:$PORT/status" 2>/dev/null | grep -q '"valve"' \
    && curl -s -m 2 "http://$1:$PORT/status"
}

report() {
  local host="$1" json="$2"
  echo
  echo "FOUND the board at: $host"
  echo "$json" | python3 -c '
import json, sys
d = json.load(sys.stdin)
fw = "product_v2 (current)" if "stream_clients" in d else "OLDER - re-flash before trusting --sweep"
print("  firmware     : " + fw)
print("  resolution   : {}".format(d.get("framesize")))
print("  temperature  : {} C".format(d.get("temp_c")))
print("  signal       : {} dBm".format(d.get("rssi")))
print("  uptime       : {} s".format(d.get("uptime_s")))
print("  valve        : " + ("OPEN" if d.get("valve") else "closed"))
cf, sd = d.get("cam_fail"), d.get("stream_drops")
if cf or sd:
    print("  since boot   : {} camera failures, {} stream drops".format(cf, sd))
' 2>/dev/null || echo "  (raw) $json"
  echo
  echo "Next:"
  echo "  python3 ekboond_detect.py --host $host"
  echo "  open http://$host/            # live view + manual valve buttons"
  exit 0
}

SSID=$(networksetup -getairportnetwork en0 2>/dev/null | sed 's/.*: //')
echo "Your Mac is on WiFi: ${SSID:-unknown}"
echo "Looking for the board..."

for h in "${CANDIDATES[@]}"; do
  [ -z "$h" ] && continue
  printf "  trying %-22s " "$h"
  J=$(probe "$h")
  if [ -n "$J" ]; then echo "OK"; report "$h" "$J"; fi
  echo "no"
done

MYIP="${MYIP_OVERRIDE:-$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null)}"
if [ -z "$MYIP" ]; then
  echo
  echo "Not found, and I cannot read your WiFi address to scan the subnet."
  exit 1
fi

SUBNET="${MYIP%.*}"
echo
echo "Scanning $SUBNET.1-254 (a few seconds)..."
TMP=$(mktemp -d)
for i in $(seq 1 254); do
  ( curl -s -m 1 "http://$SUBNET.$i:$PORT/status" 2>/dev/null \
      | grep -q '"valve"' && echo "$SUBNET.$i" > "$TMP/hit" ) &
done
wait
HIT=$(cat "$TMP/hit" 2>/dev/null)
rm -rf "$TMP"

if [ -n "$HIT" ]; then
  report "$HIT" "$(probe "$HIT")"
fi

cat <<'MSG'

NOT FOUND. In order of likelihood:

1. The board is in hotspot mode. Open your Mac's WiFi menu and look for
   "EkBoond-Node" (password CHANGE_ME_PASSWORD). Join it, then run this again.

2. It is not powered. Plug in USB, or reconnect the LiPo.

3. It is on a different network. Plug in USB, open Arduino IDE's Serial
   Monitor at 115200, press the R button, and read the IP it prints.

Note: if hotspot mode was switched on and nothing joined within 3 minutes,
the board puts itself back on the "Testing" network by itself.
MSG
exit 1
