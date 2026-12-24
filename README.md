# Home-Automation-Mini-Server

Turnkey, security-hardened, headless **Home Assistant** mini-server stack engineered for the **Datto SIRIS 4 X1 (`DATTO-S4X` / `S4X1`)** and compatible `x86_64` mini PCs running **Ubuntu Server 24.04 LTS (HWE Kernel)**.

Boot straight into a **100% web-managed** smart home server with native **USB Wi-Fi**, **Bluetooth**, **Z-Wave**, **Zigbee**, **Matter**, and **ESPHome** support — all powered by maintained open-source GitHub projects.

---

## Target Hardware: Datto SIRIS 4 X1 (`DATTO-S4X` / `S4X1`)

| Component | Spec | Notes |
| :--- | :--- | :--- |
| **CPU** | Intel Core i3-7100U (2C / 4T, 2.40 GHz, 15W TDP) | Low-power, quiet 24/7 operation |
| **RAM** | 16 GB DDR4 | Plenty of headroom for HA + Z-Wave + Zigbee + Matter + ESPHome |
| **Storage** | 1 TB Flash SSD | Full OS + container data + local backups |
| **Network** | 1x 1GbE Ethernet + USB Wi-Fi support | Managed via NetworkManager + Cockpit Web UI |
| **Power** | 19V 3.42A (65W) | Ultra-compact ~4" x 4" x 1" mini PC |

---

## Recommended OS Distro

**Ubuntu Server 24.04.4 LTS (Noble Numbat, `amd64`) + HWE Kernel (`linux-generic-hwe-24.04`)**

- **Headless & lightweight**: ~350 MB RAM idle (no desktop GUI overhead), leaving >15 GB RAM for containers.
- **Modern USB radio support**: The HWE kernel (6.11+/6.14+) includes in-kernel drivers for Intel/Mediatek/Atheros USB Wi-Fi dongles, Bluetooth 5.x adapters, and Silicon Labs 700/800-series Z-Wave & Zigbee sticks.
- **5-year LTS security support** with `unattended-upgrades` enabled automatically.
- **Zero-touch option**: See [`config/autoinstall/user-data.example`](config/autoinstall/user-data.example) for automated headless Ubuntu Server installation.

---

## Datto S4X1 BIOS Prep (Before Installing Ubuntu)

1. Connect an HDMI monitor, USB keyboard, and your Ubuntu Server 24.04 LTS USB installer.
2. Power on and tap **`F2`** or **`Del`** to enter BIOS.
3. *(If a Datto BIOS password prompt appears)*: Unplug power, open the chassis, and clear CMOS (remove coin-cell battery or toggle the CMOS jumper for 2 minutes).
4. Set **Boot Mode: UEFI**, disable **Secure Boot** (recommended if using out-of-tree Realtek DKMS Wi-Fi drivers), and set **USB** as Boot Option #1.
5. During the Ubuntu Server installer, wipe the existing Datto partition table, enable **OpenSSH Server**, and complete the minimal install.

---

## One-Command Installation

SSH into your freshly installed Ubuntu Server 24.04 LTS box and run:

```bash
git clone https://github.com/sodaro-holdings/Home-Automation-Mini-Server.git
cd Home-Automation-Mini-Server
sudo bash install.sh
```

The installer is **idempotent** and automatically configures:
1. **Ubuntu HWE kernel** + `linux-firmware` + `NetworkManager` (so USB Wi-Fi and Ethernet are configurable in the browser via Cockpit).
2. **BlueZ Bluetooth** (`AutoEnable=true`, `Experimental=true`) + host `/run/dbus` passthrough into Home Assistant.
3. **Persistent USB Z-Wave / Zigbee udev rules** (`/dev/zwave`, `/dev/zigbee`) and masks `ModemManager` so it never hijacks serial radio sticks.
4. **Docker Engine + Compose v2** with JSON log rotation (`10m x 3`).
5. **Web Management on Boot**: Cockpit (`:9090`), Dockge (`:5001`), Homepage unified dashboard (`:80`), and Caddy local HTTPS reverse proxy.
6. **Security Hardening**: UFW LAN-only firewall, Fail2Ban, SSH hardening, kernel sysctl tuning, unattended security upgrades, and `openssl`-generated random secrets in `/opt/home-automation/.env` (`chmod 600`).

---

## Web Management Tools Available on Boot

Every service auto-starts on boot via `systemd` and Docker `restart: unless-stopped`, and is reachable by IP or mDNS (`ha-mini.local`):

| Service | URL | Purpose | GitHub Project |
| :--- | :--- | :--- | :--- |
| **Unified Dashboard** | `http://ha-mini.local/` | One-click landing page & live container status | [gethomepage/homepage](https://github.com/gethomepage/homepage) |
| **Home Assistant** | `http://ha-mini.local:8123` | Smart home core, automations, native Bluetooth | [home-assistant/core](https://github.com/home-assistant/core) |
| **Z-Wave JS UI** | `http://ha-mini.local:8091` | Z-Wave 500/700/800LR USB controller (WS `:3000`) | [zwave-js/zwave-js-ui](https://github.com/zwave-js/zwave-js-ui) |
| **Cockpit OS Admin** | `https://ha-mini.local:9090` | OS updates, Wi-Fi/Networking, Storage, Logs, Terminal | [cockpit-project/cockpit](https://github.com/cockpit-project/cockpit) |
| **Dockge** | `http://ha-mini.local:5001` | Web UI for Docker Compose editing, updates & logs | [louislam/dockge](https://github.com/louislam/dockge) |
| **Zigbee2MQTT** *(opt)* | `http://ha-mini.local:8080` | Zigbee USB coordinator & pairing (`zigbee` profile) | [Koenkk/zigbee2mqtt](https://github.com/Koenkk/zigbee2mqtt) |
| **ESPHome** *(opt)* | `http://ha-mini.local:6052` | ESP32 Wi-Fi & Bluetooth Proxy manager (`esphome` profile) | [esphome/esphome](https://github.com/esphome/esphome) |

---

## USB Wireless, Bluetooth & Z-Wave Setup

### USB Z-Wave & Zigbee Sticks
Plug in your USB stick (e.g., Zooz ZST39 800LR, Aeotec Z-Stick Gen5+/7/10, Sonoff ZBDongle-P/E, SkyConnect) and run:
```bash
sudo /opt/home-automation/scripts/detect-usb-radios.sh --update-env /opt/home-automation/.env
cd /opt/home-automation && sudo docker compose up -d
```
In **Home Assistant → Settings → Devices & Services → Add Integration → Z-Wave**, connect to `ws://localhost:3000`.

### USB Wireless (Wi-Fi)
- Intel, Mediatek (`MT7612U`/`MT7921AU`), and Atheros USB Wi-Fi dongles work out of the box.
- For **Realtek** USB Wi-Fi dongles (`88x2bu`, `8821au`, `8812au`), run:
  ```bash
  sudo /opt/home-automation/scripts/install-usb-wifi-drivers.sh
  ```
- Manage Wi-Fi SSIDs directly in **Cockpit** (`https://ha-mini.local:9090` → **Networking**) or via `sudo nmtui`.

### USB Bluetooth
Any Linux-compatible USB Bluetooth dongle (TP-Link UB500, Sena UD100, Intel/CSR) is automatically passed to Home Assistant via `/run/dbus`. Enable the **Bluetooth** integration in Home Assistant after first login.

### Enabling Optional Profiles (Zigbee / Matter / ESPHome)
Edit `/opt/home-automation/.env` and set:
```ini
COMPOSE_PROFILES=zigbee,matter,esphome
```
Then apply from **Dockge** (`:5001`) or `cd /opt/home-automation && sudo docker compose up -d`.

---

## Optional: Hardened ExSIEM SIEM (`Soda-ExSIEM`)

This repository bundles [`sodaro-holdings/Soda-ExSIEM`](https://github.com/sodaro-holdings/Soda-ExSIEM) in [`exsiem/`](exsiem/) for adding a hardened, pinned-commit **ExSIEM** open-source SIEM directly onto your Ubuntu Server 24.04 LTS host (PostgreSQL + Nginx HTTPS + scoped UFW firewall + secret backup):

```bash
cd /opt/home-automation
sudo bash scripts/install-exsiem.sh
```

- Automatically detects your LAN + Tailscale (`100.64.0.0/10`) CIDRs for `ADMIN_CIDRS` / `SYSLOG_CIDRS`.
- Stops Caddy so ExSIEM's Nginx HTTPS console binds `:80`/`:443` cleanly (Homepage stays available at `http://ha-mini.local:3001`).
- Runs the full Soda-ExSIEM pipeline (`00-preflight.sh` → `20-install-exsiem.sh` → `30-lockdown-firewall.sh` → `40-verify.sh` → `60-backup-secrets.sh`).

---

## Security Architecture

- **Zero exposed public ports**: UFW denies all inbound traffic by default and restricts all web UIs (`80`, `443`, `8123`, `9090`, `5001`, `8091`, `8080`, `6052`, `1883`) to private RFC1918 LAN subnets + Tailscale (`100.64.0.0/10`).
- **SSH Hardening**: Root login disabled, rate-limited via UFW + protected by **Fail2Ban**; password login automatically disabled once an SSH public key is present.
- **Authenticated MQTT**: Mosquitto disables anonymous connections and uses a random 24-character password generated at install time.
- **Encrypted Remote Access (Recommended)**: Run `sudo /opt/home-automation/scripts/setup-tailscale.sh` to access your server securely from anywhere without router port forwarding.
- **Healthcheck**: Run `sudo /opt/home-automation/scripts/healthcheck.sh` anytime to verify all services, web endpoints, USB radios, and firewall rules.
