#!/usr/bin/env bash
# ==============================================================================
# install-exsiem.sh — Install Hardened Soda-ExSIEM on this Ubuntu Server
# Source: https://github.com/sodaro-holdings/Soda-ExSIEM (bundled in ./exsiem)
#
# Handles coexistence with Home-Automation-Mini-Server:
#   - Frees ports 80/443 by stopping the Caddy container (Homepage stays on :3001)
#   - Auto-populates exsiem/config/soda-exsiem.conf with your LAN + Tailscale CIDRs
#   - Runs Soda-ExSIEM preflight, pinned install, firewall lockdown, verify & backup
#
# Usage:
#   sudo bash scripts/install-exsiem.sh [--reviewed]
#   sudo ADMIN_CIDRS="192.168.1.0/24 100.64.0.0/10" bash scripts/install-exsiem.sh
# ==============================================================================
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Please run as root: sudo bash $0 [--reviewed]"
  exit 1
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EXSIEM_DIR="${ROOT_DIR}/exsiem"
CONF_FILE="${EXSIEM_DIR}/config/soda-exsiem.conf"
REVIEW_FLAG=""
[[ "${1:-}" == "--reviewed" ]] && REVIEW_FLAG="--reviewed"

log() { printf '\n\033[1;36m[Soda-ExSIEM]\033[0m %s\n' "$*"; }

[[ -d "${EXSIEM_DIR}/scripts" ]] || { echo "ERROR: ${EXSIEM_DIR} not found."; exit 1; }

# 1. Detect local LAN CIDR + Tailscale CGNAT so SSH/HTTPS never lock you out
DETECTED_LAN="$(ip -4 -o route show default 2>/dev/null | awk '{print $5}' | head -n1 | xargs -r ip -4 -o addr show dev 2>/dev/null | awk '{print $4}' | head -n1 || true)"
if [[ -n "${DETECTED_LAN}" ]]; then
  # Convert host CIDR (e.g. 192.168.1.50/24) to network CIDR via python3 if available
  LAN_NET="$(python3 -c "import ipaddress; print(ipaddress.ip_interface('${DETECTED_LAN}').network)" 2>/dev/null || echo "192.168.0.0/16")"
else
  LAN_NET="192.168.0.0/16"
fi

DEFAULT_CIDRS="${LAN_NET} 100.64.0.0/10"
ADMIN_CIDRS_VAL="${ADMIN_CIDRS:-${DEFAULT_CIDRS}}"
SYSLOG_CIDRS_VAL="${SYSLOG_CIDRS:-${DEFAULT_CIDRS}}"

if [[ ! -f "${CONF_FILE}" ]]; then
  log "Generating ${CONF_FILE} (ADMIN_CIDRS='${ADMIN_CIDRS_VAL}', SYSLOG_CIDRS='${SYSLOG_CIDRS_VAL}')..."
  cp "${EXSIEM_DIR}/config/soda-exsiem.conf.example" "${CONF_FILE}"
  sed -i "s|^ADMIN_CIDRS=.*|ADMIN_CIDRS=\"${ADMIN_CIDRS_VAL}\"|" "${CONF_FILE}"
  sed -i "s|^SYSLOG_CIDRS=.*|SYSLOG_CIDRS=\"${SYSLOG_CIDRS_VAL}\"|" "${CONF_FILE}"
else
  log "Using existing ${CONF_FILE}"
fi

# 2. Free ports 80/443 if Caddy is running (ExSIEM uses Nginx on 80/443)
if command -v docker &>/dev/null && docker ps --format '{{.Names}}' | grep -qx 'caddy'; then
  log "Stopping Caddy container so ExSIEM Nginx can bind ports 80/443 (Homepage remains on :3001)..."
  docker stop caddy || true
  docker update --restart=no caddy || true
fi

# Ensure Homepage :3001 is allowed on private LANs + Tailscale
if command -v ufw &>/dev/null && ufw status | grep -q "Status: active"; then
  for c in ${ADMIN_CIDRS_VAL}; do
    ufw allow from "${c}" to any port 3001 proto tcp comment 'Homepage Dashboard' >/dev/null || true
  done
fi

# 3. Run Soda-ExSIEM pipeline
cd "${EXSIEM_DIR}"
log "Step 1/5: Running 00-preflight.sh..."
bash scripts/00-preflight.sh

if ! ufw status | grep -q "Status: active"; then
  log "Step 1b: UFW not active yet — running 10-harden-host.sh..."
  bash scripts/10-harden-host.sh
fi

log "Step 2/5: Running 20-install-exsiem.sh ${REVIEW_FLAG}..."
bash scripts/20-install-exsiem.sh ${REVIEW_FLAG}

log "Step 3/5: Running 30-lockdown-firewall.sh..."
bash scripts/30-lockdown-firewall.sh

log "Step 4/5: Running 40-verify.sh..."
bash scripts/40-verify.sh

log "Step 5/5: Running 60-backup-secrets.sh..."
bash scripts/60-backup-secrets.sh

HOST_IP="$(hostname -I | awk '{print $1}')"
cat <<EOF

================================================================================
  Soda-ExSIEM Installed on Ubuntu Server!
================================================================================
  ExSIEM Console (HTTPS) : https://${HOST_IP}/register  (or https://$(hostname).local/)
  Homepage Dashboard     : http://${HOST_IP}:3001/
  Bootstrap Token        : sudo journalctl -u exsiem | grep -i token
  Test Log Detection     : sudo bash ${EXSIEM_DIR}/scripts/50-send-test-logs.sh
  Secrets Archive        : /root/exsiem-secrets/ (copy off-box!)
================================================================================
EOF
