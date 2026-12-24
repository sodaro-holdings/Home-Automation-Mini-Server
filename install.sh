#!/usr/bin/env bash
# ==============================================================================
# Home-Automation-Mini-Server — Turnkey Headless Installer
# Target: Datto SIRIS 4 X1 (DATTO-S4X / S4X1) or any x86_64 Ubuntu 24.04 LTS host
# Installs:
#   - Ubuntu HWE kernel + USB Wi-Fi firmware + NetworkManager (web-manageable)
#   - Bluetooth (BlueZ + D-Bus) passthrough for Home Assistant
#   - Z-Wave / Zigbee udev rules (and disables ModemManager interference)
#   - Docker Engine + Docker Compose v2
#   - Cockpit Web Admin (:9090), Dockge (:5001), Homepage (:80/:3001), Caddy
#   - Home Assistant (:8123), Z-Wave JS UI (:8091), Mosquitto MQTT (:1883)
#   - Optional profiles: Zigbee2MQTT (:8080), Matter Server, ESPHome (:6052)
#   - Security hardening: UFW (LAN-only), Fail2Ban, SSH hardening, Unattended Upgrades
# ==============================================================================
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Please run as root: sudo bash $0"
  exit 1
fi

INSTALL_DIR="/opt/home-automation"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_USER="${SUDO_USER:-$(logname 2>/dev/null || echo root)}"
SERVER_HOSTNAME="${SERVER_HOSTNAME:-ha-mini}"
TZ_VALUE="${TZ:-America/Chicago}"

log() { printf '\n\033[1;36m[HA-MINI]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[WARN]\033[0m %s\n' "$*"; }

log "Starting Home-Automation-Mini-Server installation..."
log "Target user: ${TARGET_USER} | Hostname: ${SERVER_HOSTNAME} | Install dir: ${INSTALL_DIR}"

# ── 1. System Update, HWE Kernel & Core Packages ──────────────────────────────
log "Updating apt & installing HWE kernel, Wi-Fi, Bluetooth, Cockpit, and security packages..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get upgrade -y

apt-get install -y \
  linux-generic-hwe-24.04 \
  linux-firmware \
  ca-certificates curl gnupg lsb-release git jq openssl \
  network-manager wpasupplicant wireless-regdb iw rfkill \
  bluez bluez-tools dbus-broker \
  usbutils pciutils udev \
  avahi-daemon libnss-mdns \
  cockpit cockpit-networkmanager cockpit-storaged cockpit-pcp \
  ufw fail2ban unattended-upgrades apt-listchanges apparmor-utils

# ── 2. Hostname & mDNS (ha-mini.local) ───────────────────────────────────────
log "Configuring hostname (${SERVER_HOSTNAME}) and Avahi mDNS..."
hostnamectl set-hostname "${SERVER_HOSTNAME}" || true
if ! grep -q "${SERVER_HOSTNAME}" /etc/hosts; then
  echo "127.0.1.1 ${SERVER_HOSTNAME}" >> /etc/hosts
fi
systemctl enable --now avahi-daemon

# ── 3. NetworkManager for Web-Manageable USB Wi-Fi & Ethernet ────────────────
log "Enabling NetworkManager so Ethernet & USB Wi-Fi are manageable from Cockpit (:9090)..."
mkdir -p /etc/netplan
cat > /etc/netplan/99-networkmanager.yaml <<'EOF'
network:
  version: 2
  renderer: NetworkManager
EOF
chmod 600 /etc/netplan/99-networkmanager.yaml
systemctl enable --now NetworkManager
netplan apply || warn "netplan apply returned non-zero; active SSH session preserved."

# ── 4. Bluetooth (BlueZ) for Home Assistant ──────────────────────────────────
log "Configuring BlueZ Bluetooth stack for Home Assistant..."
mkdir -p /etc/bluetooth
if [[ -f /etc/bluetooth/main.conf ]]; then
  sed -i 's/^#\?AutoEnable=.*/AutoEnable=true/' /etc/bluetooth/main.conf
  sed -i 's/^#\?Experimental =.*/Experimental = true/' /etc/bluetooth/main.conf
  grep -q '^AutoEnable=' /etc/bluetooth/main.conf || printf '\n[Policy]\nAutoEnable=true\n' >> /etc/bluetooth/main.conf
fi
rfkill unblock bluetooth || true
rfkill unblock wifi || true
systemctl enable --now bluetooth

# ── 5. USB Z-Wave / Zigbee Stability (Disable ModemManager + udev Rules) ─────
log "Disabling ModemManager (prevents Z-Wave/Zigbee USB hijacking) and installing udev rules..."
systemctl disable --now ModemManager 2>/dev/null || true
systemctl mask ModemManager 2>/dev/null || true

cp "${REPO_DIR}/config/udev/99-home-automation-usb.rules" /etc/udev/rules.d/99-home-automation-usb.rules
udevadm control --reload-rules
udevadm trigger

if [[ "${TARGET_USER}" != "root" ]] && id "${TARGET_USER}" &>/dev/null; then
  usermod -aG dialout,bluetooth,netdev "${TARGET_USER}" || true
fi

# ── 6. Docker Engine + Compose v2 ────────────────────────────────────────────
if ! command -v docker &>/dev/null; then
  log "Installing official Docker Engine & Docker Compose plugin..."
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  # shellcheck disable=SC1091
  . /etc/os-release
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${VERSION_CODENAME} stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update -y
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi

# Configure Docker log rotation so the 1 TB SSD never fills up
mkdir -p /etc/docker
cat > /etc/docker/daemon.json <<'EOF'
{
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  }
}
EOF
systemctl enable --now docker
if [[ "${TARGET_USER}" != "root" ]] && id "${TARGET_USER}" &>/dev/null; then
  usermod -aG docker "${TARGET_USER}" || true
fi

# ── 7. Deploy Stack to /opt/home-automation ──────────────────────────────────
log "Deploying Home Automation stack to ${INSTALL_DIR}..."
mkdir -p "${INSTALL_DIR}"/{data/homeassistant,data/zwave-js-ui,data/mosquitto/data,data/mosquitto/log,data/zigbee2mqtt,data/matter-server,data/esphome,data/dockge,data/caddy/data,data/caddy/config}

if [[ "${REPO_DIR}" != "${INSTALL_DIR}" ]]; then
  cp -a "${REPO_DIR}/docker-compose.yml" "${INSTALL_DIR}/"
  cp -a "${REPO_DIR}/.env.example" "${INSTALL_DIR}/"
  cp -a "${REPO_DIR}/config" "${INSTALL_DIR}/"
  cp -a "${REPO_DIR}/scripts" "${INSTALL_DIR}/"
  [[ -d "${REPO_DIR}/exsiem" ]] && cp -a "${REPO_DIR}/exsiem" "${INSTALL_DIR}/"
fi
chmod +x "${INSTALL_DIR}/scripts/"*.sh
[[ -d "${INSTALL_DIR}/exsiem/scripts" ]] && chmod +x "${INSTALL_DIR}/exsiem/scripts/"*.sh

# Generate .env with secure random secrets if not already present
ENV_FILE="${INSTALL_DIR}/.env"
if [[ ! -f "${ENV_FILE}" ]]; then
  log "Generating ${ENV_FILE} with cryptographically random secrets..."
  ZWAVE_SECRET="$(openssl rand -hex 32)"
  MQTT_PASS="$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | head -c 24)"
  cat > "${ENV_FILE}" <<EOF
TZ=${TZ_VALUE}
SERVER_HOSTNAME=${SERVER_HOSTNAME}
DATA_DIR=${INSTALL_DIR}/data
ZWAVE_DEVICE=/dev/zwave
ZIGBEE_DEVICE=/dev/zigbee
ZWAVE_SESSION_SECRET=${ZWAVE_SECRET}
MQTT_USER=ha_mqtt
MQTT_PASSWORD=${MQTT_PASS}
COMPOSE_PROFILES=
EOF
  chmod 600 "${ENV_FILE}"
fi

# Source .env safely
set -a
# shellcheck disable=SC1090
. "${ENV_FILE}"
set +a

# Generate Mosquitto password file using the Mosquitto container image
MOSQ_PASSWD="${INSTALL_DIR}/config/mosquitto/passwd"
if [[ ! -f "${MOSQ_PASSWD}" ]]; then
  log "Creating authenticated Mosquitto MQTT user (${MQTT_USER})..."
  touch "${MOSQ_PASSWD}"
  docker run --rm -v "${INSTALL_DIR}/config/mosquitto:/mosquitto/config" \
    eclipse-mosquitto:2 mosquitto_passwd -b /mosquitto/config/passwd "${MQTT_USER}" "${MQTT_PASSWORD}"
  chmod 600 "${MOSQ_PASSWD}"
fi

# Update Homepage services.yaml with the actual hostname if customized
if [[ "${SERVER_HOSTNAME}" != "ha-mini" ]]; then
  sed -i "s/ha-mini\.local/${SERVER_HOSTNAME}.local/g" "${INSTALL_DIR}/config/homepage/services.yaml"
  sed -i "s/ha-mini\.local/${SERVER_HOSTNAME}.local/g" "${INSTALL_DIR}/config/caddy/Caddyfile"
fi

# Auto-detect attached USB radios (Z-Wave / Zigbee / Bluetooth / Wi-Fi)
log "Scanning attached USB radios..."
bash "${INSTALL_DIR}/scripts/detect-usb-radios.sh" --update-env "${ENV_FILE}" || true

# Reload .env in case detect-usb-radios.sh updated ZWAVE_DEVICE / ZIGBEE_DEVICE
set -a
# shellcheck disable=SC1090
. "${ENV_FILE}"
set +a

# If no Z-Wave stick is physically plugged in yet, create a placeholder device warning
# and start all non-Z-Wave services cleanly so boot-time web management works immediately.
COMPOSE_ARGS=()
if [[ ! -e "${ZWAVE_DEVICE}" ]]; then
  warn "No Z-Wave USB stick detected at ${ZWAVE_DEVICE} right now."
  warn "Starting all other services now. Plug in your Z-Wave stick later and run:"
  warn "  sudo ${INSTALL_DIR}/scripts/detect-usb-radios.sh --update-env ${ENV_FILE} && cd ${INSTALL_DIR} && docker compose up -d"
  COMPOSE_ARGS+=(homeassistant mosquitto dockge homepage caddy)
fi

# ── 8. Cockpit Web Admin on Boot (:9090) ─────────────────────────────────────
log "Enabling Cockpit Web Admin on boot (https://${SERVER_HOSTNAME}.local:9090)..."
systemctl enable --now cockpit.socket

# ── 9. Security Hardening (UFW, Fail2Ban, SSH, Unattended Upgrades) ──────────
log "Applying security hardening..."
bash "${INSTALL_DIR}/scripts/harden-security.sh"

# ── 10. Pull & Launch Docker Compose Stack ───────────────────────────────────
log "Pulling and starting Home Automation containers (auto-start on boot)..."
cd "${INSTALL_DIR}"
docker compose pull "${COMPOSE_ARGS[@]}" || true
docker compose up -d "${COMPOSE_ARGS[@]}"

# ── 11. Summary ──────────────────────────────────────────────────────────────
PRIMARY_IP="$(hostname -I | awk '{print $1}')"
cat <<EOF

================================================================================
  Home-Automation-Mini-Server — Installation Complete!
================================================================================
  Server IP / mDNS : ${PRIMARY_IP}  |  ${SERVER_HOSTNAME}.local

  Web Management Tools (auto-start on boot):
    • Unified Dashboard : http://${PRIMARY_IP}/  (or http://${SERVER_HOSTNAME}.local/)
    • Home Assistant    : http://${PRIMARY_IP}:8123
    • Z-Wave JS UI      : http://${PRIMARY_IP}:8091  (WS: ws://${PRIMARY_IP}:3000)
    • Cockpit OS Admin  : https://${PRIMARY_IP}:9090 (Wi-Fi, Storage, Updates, Terminal)
    • Dockge Containers : http://${PRIMARY_IP}:5001  (Docker Compose Web UI)

  Optional Profiles (enable in ${ENV_FILE} via COMPOSE_PROFILES=zigbee,matter,esphome):
    • Zigbee2MQTT       : http://${PRIMARY_IP}:8080
    • ESPHome           : http://${PRIMARY_IP}:6052

  Credentials stored in : ${ENV_FILE} (mode 600, root-only)
  Health check          : sudo ${INSTALL_DIR}/scripts/healthcheck.sh
  USB Radio Scan        : sudo ${INSTALL_DIR}/scripts/detect-usb-radios.sh --update-env ${ENV_FILE}
  Realtek Wi-Fi Drivers : sudo ${INSTALL_DIR}/scripts/install-usb-wifi-drivers.sh
  Remote VPN (optional) : sudo ${INSTALL_DIR}/scripts/setup-tailscale.sh
================================================================================
EOF
