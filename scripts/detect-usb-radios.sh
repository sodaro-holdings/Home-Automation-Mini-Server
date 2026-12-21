#!/usr/bin/env bash
# ==============================================================================
# detect-usb-radios.sh — Auto-detect USB Wi-Fi, Bluetooth, Z-Wave & Zigbee sticks
# Usage: sudo ./scripts/detect-usb-radios.sh [--update-env /opt/home-automation/.env]
# ==============================================================================
set -euo pipefail

UPDATE_ENV=""
if [[ "${1:-}" == "--update-env" && -n "${2:-}" ]]; then
  UPDATE_ENV="$2"
fi

echo "=== 1. USB Wireless (Wi-Fi) Interfaces ==="
if command -v iw &>/dev/null; then
  iw dev | awk '/Interface|type|addr/ {print "  " $0}' || true
fi
nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device status 2>/dev/null | grep -E 'wifi|ethernet' || true

echo ""
echo "=== 2. USB Bluetooth Adapters ==="
if command -v bluetoothctl &>/dev/null; then
  bluetoothctl list || echo "  No Bluetooth controller detected."
else
  echo "  bluez not installed yet."
fi

echo ""
echo "=== 3. USB Serial Coordinators (/dev/serial/by-id) ==="
ZWAVE_FOUND=""
ZIGBEE_FOUND=""

if [[ -d /dev/serial/by-id ]]; then
  for dev in /dev/serial/by-id/*; do
    [[ -e "$dev" ]] || continue
    target="$(readlink -f "$dev")"
    echo "  $dev -> $target"
    lower="$(echo "$dev" | tr '[:upper:]' '[:lower:]')"
    if [[ -z "$ZWAVE_FOUND" && "$lower" =~ (zwave|z-wave|zooz|aeotec|0658_0200|zst) ]]; then
      ZWAVE_FOUND="$dev"
    elif [[ -z "$ZIGBEE_FOUND" && "$lower" =~ (zigbee|sonoff|conbee|skyconnect|slzb|itead|cc2652) ]]; then
      ZIGBEE_FOUND="$dev"
    fi
  done
else
  echo "  No /dev/serial/by-id devices found."
fi

[[ -e /dev/zwave && -z "$ZWAVE_FOUND" ]] && ZWAVE_FOUND="/dev/zwave"
[[ -e /dev/zigbee && -z "$ZIGBEE_FOUND" ]] && ZIGBEE_FOUND="/dev/zigbee"

echo ""
echo "Detected Z-Wave : ${ZWAVE_FOUND:-none}"
echo "Detected Zigbee : ${ZIGBEE_FOUND:-none}"

if [[ -n "$UPDATE_ENV" && -f "$UPDATE_ENV" ]]; then
  if [[ -n "$ZWAVE_FOUND" ]]; then
    sed -i "s|^ZWAVE_DEVICE=.*|ZWAVE_DEVICE=${ZWAVE_FOUND}|" "$UPDATE_ENV"
    echo "Updated ZWAVE_DEVICE=${ZWAVE_FOUND} in ${UPDATE_ENV}"
  fi
  if [[ -n "$ZIGBEE_FOUND" ]]; then
    sed -i "s|^ZIGBEE_DEVICE=.*|ZIGBEE_DEVICE=${ZIGBEE_FOUND}|" "$UPDATE_ENV"
    echo "Updated ZIGBEE_DEVICE=${ZIGBEE_FOUND} in ${UPDATE_ENV}"
  fi
fi
