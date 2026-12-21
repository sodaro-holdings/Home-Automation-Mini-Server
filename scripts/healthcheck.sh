#!/usr/bin/env bash
# ==============================================================================
# healthcheck.sh — Verify Boot Services, USB Radios, Security & Web Endpoints
# ==============================================================================
set -euo pipefail

HOST_IP="$(hostname -I | awk '{print $1}')"
echo "=== Home-Automation-Mini-Server Healthcheck ($(hostname) / ${HOST_IP}) ==="

echo ""
echo "--- 1. Core Systemd Services ---"
for svc in docker cockpit.socket bluetooth NetworkManager avahi-daemon fail2ban ufw; do
  state="$(systemctl is-active "${svc}" 2>/dev/null || echo inactive)"
  printf "  %-18s : %s\n" "${svc}" "${state}"
done

echo ""
echo "--- 2. Docker Containers ---"
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

echo ""
echo "--- 3. Web Management Endpoints ---"
check_http() {
  local label="$1"
  local url="$2"
  local code
  code="$(curl -sk -o /dev/null -w '%{http_code}' --max-time 3 "${url}" || echo 000)"
  printf "  %-22s %-32s -> HTTP %s\n" "${label}" "${url}" "${code}"
}
check_http "Dashboard (Caddy)" "http://127.0.0.1:80/"
check_http "Home Assistant"    "http://127.0.0.1:8123/"
check_http "Cockpit Admin"     "https://127.0.0.1:9090/"
check_http "Dockge UI"         "http://127.0.0.1:5001/"
check_http "Z-Wave JS UI"      "http://127.0.0.1:8091/"

echo ""
echo "--- 4. USB Radios ---"
bash "$(dirname "$0")/detect-usb-radios.sh" || true

echo ""
echo "--- 5. Firewall Status ---"
ufw status | head -n 15
