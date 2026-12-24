#!/usr/bin/env bash
# ==============================================================================
# harden-security.sh — Host Security Hardening for Home-Automation-Mini-Server
# Configures:
#   - UFW firewall (default deny incoming; LAN-only RFC1918 access to admin UIs)
#   - SSH hardening (disables root login, limits auth tries; disables password
#     login automatically ONLY if an authorized_keys file already exists)
#   - Fail2Ban (protects SSH)
#   - Unattended security upgrades
#   - Kernel sysctl hardening (SYN cookies, disable ICMP redirects, rp_filter)
# ==============================================================================
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Please run as root: sudo bash $0"
  exit 1
fi

echo "[SEC] Configuring UFW firewall (LAN-only management ports)..."
ufw --force reset >/dev/null
ufw default deny incoming
ufw default allow outgoing

# Rate-limited SSH
ufw limit 22/tcp comment 'SSH rate-limited'

# Restrict Web Admin & Home Automation ports to private LANs (RFC1918) + Tailscale CGNAT
LAN_SUBNETS=("192.168.0.0/16" "10.0.0.0/8" "172.16.0.0/12" "100.64.0.0/10")
for net in "${LAN_SUBNETS[@]}"; do
  ufw allow from "${net}" to any port 80 proto tcp comment 'Caddy HTTP Dashboard'
  ufw allow from "${net}" to any port 443 proto tcp comment 'Caddy HTTPS Dashboard'
  ufw allow from "${net}" to any port 3001 proto tcp comment 'Homepage Direct UI'
  ufw allow from "${net}" to any port 8123 proto tcp comment 'Home Assistant'
  ufw allow from "${net}" to any port 9090 proto tcp comment 'Cockpit Web Admin'
  ufw allow from "${net}" to any port 5001 proto tcp comment 'Dockge Container UI'
  ufw allow from "${net}" to any port 8091 proto tcp comment 'Z-Wave JS UI'
  ufw allow from "${net}" to any port 8080 proto tcp comment 'Zigbee2MQTT UI'
  ufw allow from "${net}" to any port 6052 proto tcp comment 'ESPHome UI'
  ufw allow from "${net}" to any port 1883 proto tcp comment 'Mosquitto MQTT'
  ufw allow from "${net}" to any port 5353 proto udp comment 'Avahi mDNS'
done

ufw --force enable

echo "[SEC] Hardening SSH daemon..."
mkdir -p /etc/ssh/sshd_config.d
HAS_KEYS=0
for kf in /root/.ssh/authorized_keys /home/*/.ssh/authorized_keys; do
  if [[ -s "${kf}" ]]; then
    HAS_KEYS=1
    break
  fi
done

PASS_AUTH="yes"
if [[ "${HAS_KEYS}" -eq 1 ]]; then
  PASS_AUTH="no"
  echo "[SEC] SSH authorized_keys detected -> disabling SSH password authentication."
else
  echo "[SEC] No SSH authorized_keys found yet -> keeping password auth enabled to avoid lockout."
  echo "      Add your SSH key with 'ssh-copy-id user@ha-mini.local' and re-run this script to lock down passwords."
fi

cat > /etc/ssh/sshd_config.d/99-ha-mini-hardening.conf <<EOF
PermitRootLogin no
PasswordAuthentication ${PASS_AUTH}
KbdInteractiveAuthentication no
PermitEmptyPasswords no
MaxAuthTries 4
LoginGraceTime 30
X11Forwarding no
AllowAgentForwarding no
ClientAliveInterval 300
ClientAliveCountMax 2
EOF

sshd -t && systemctl reload ssh || systemctl reload sshd || true

echo "[SEC] Configuring Fail2Ban..."
cat > /etc/fail2ban/jail.local <<'EOF'
[DEFAULT]
bantime = 1h
findtime = 10m
maxretry = 5
backend = systemd

[sshd]
enabled = true
port = ssh
EOF
systemctl enable --now fail2ban

echo "[SEC] Enabling unattended security upgrades..."
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF
systemctl enable --now unattended-upgrades

echo "[SEC] Applying kernel network sysctl hardening..."
cat > /etc/sysctl.d/99-ha-mini-security.conf <<'EOF'
net.ipv4.tcp_syncookies = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.all.rp_filter = 1
net.ipv6.conf.all.accept_redirects = 0
EOF
sysctl --system >/dev/null

echo "[SEC] Security hardening complete."
ufw status numbered
