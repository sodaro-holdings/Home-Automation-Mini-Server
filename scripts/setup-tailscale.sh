#!/usr/bin/env bash
# ==============================================================================
# setup-tailscale.sh — Zero-Port-Forwarding Secure Remote Access via Tailscale
# Lets you reach Home Assistant, Cockpit, and Dockge from anywhere without
# opening a single router port to the public internet.
# ==============================================================================
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Please run as root: sudo bash $0"
  exit 1
fi

if ! command -v tailscale &>/dev/null; then
  echo "[VPN] Installing Tailscale..."
  curl -fsSL https://tailscale.com/install.sh | sh
fi

systemctl enable --now tailscaled
echo "[VPN] Bringing up Tailscale (follow the login URL below)..."
tailscale up --ssh
echo "[VPN] Connected! Your private Tailscale IP is: $(tailscale ip -4)"
