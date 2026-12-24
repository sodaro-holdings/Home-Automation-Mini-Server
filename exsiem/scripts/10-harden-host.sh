#!/usr/bin/env bash
# 10: patch the host, turn on automatic security updates and a default-deny firewall.
# ufw must be active BEFORE ExSIEM's installer runs: the installer only manages firewall rules when it is.
source "$(dirname "$0")/common.sh"
need_root; load_conf
if [[ -n "${SSH_CLIENT:-}" ]]; then
    me=${SSH_CLIENT%% *}
    ip_in_cidrs "$me" $ADMIN_CIDRS || die "Your SSH address $me is not in ADMIN_CIDRS. Fix $CONF before turning the firewall on."
fi
say "Updating packages"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get -y -q -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold upgrade
apt-get -y -q install ufw unattended-upgrades git curl openssl ca-certificates python3 netcat-openbsd
say "Automatic security updates"
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF
systemctl enable --now unattended-upgrades >/dev/null
ok "unattended-upgrades on (security updates daily)"
say "Firewall: deny incoming, allow SSH from ADMIN_CIDRS only"
ufw default deny incoming >/dev/null
ufw default allow outgoing >/dev/null
for c in $ADMIN_CIDRS; do ufw allow from "$c" to any port 22 proto tcp comment 'soda-exsiem ssh' >/dev/null; done
ufw --force enable >/dev/null
ufw status verbose
if [[ -f /var/run/reboot-required ]]; then warn "A reboot is required for kernel updates: sudo reboot, then continue"; fi
ok "Host hardened. Next: sudo bash scripts/20-install-exsiem.sh"
echo "Recommended by hand: SSH keys only (PasswordAuthentication no in /etc/ssh/sshd_config.d/), and a VM snapshot now."
