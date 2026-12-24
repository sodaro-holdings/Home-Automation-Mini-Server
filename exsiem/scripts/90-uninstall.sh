#!/usr/bin/env bash
# 90: remove ExSIEM with its own uninstaller, then the firewall rules this project added. Data loss is permanent.
source "$(dirname "$0")/common.sh"
need_root; load_conf
[[ -f "$EXSIEM_SRC/uninstall.sh" ]] || die "No uninstall.sh in $EXSIEM_SRC"
warn "This removes ExSIEM from this server. Run 60-backup-secrets.sh first if you may want the data back."
read -rp "Type 'uninstall' to continue: " a; [[ "$a" == uninstall ]] || die "Stopped."
bash "$EXSIEM_SRC/uninstall.sh" "$@"
for c in $ADMIN_CIDRS; do
    ufw delete allow from "$c" to any port 443 proto tcp >/dev/null 2>&1 || true
    ufw delete allow from "$c" to any port 80 proto tcp >/dev/null 2>&1 || true
done
for c in $SYSLOG_CIDRS; do
    for pr in udp tcp; do ufw delete allow from "$c" to any port 5514 proto "$pr" >/dev/null 2>&1 || true; done
    ufw delete allow from "$c" to any port 5044 proto tcp >/dev/null 2>&1 || true
done
ok "Removed. SSH rules and the host hardening from 10-harden-host.sh are left in place."
