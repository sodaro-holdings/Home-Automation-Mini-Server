#!/usr/bin/env bash
# 30: replace the installer's open-to-everyone rules with rules for your networks only.
# ExSIEM's installer opens 'Nginx Full' (80, 443) and 5514/udp + 5514/tcp to any address when ufw is active.
# Run this again after every ExSIEM re-install or upgrade: the installer opens them again.
source "$(dirname "$0")/common.sh"
need_root; load_conf
ufw status | grep -q "Status: active" || die "ufw is not active"
say "Removing the broad rules the installer added"
for rule in "Nginx Full" "Nginx HTTP" 5514/udp 5514/tcp 5044/tcp; do
    if ufw delete allow "$rule" >/dev/null 2>&1; then ok "removed: allow $rule (from anywhere)"; fi
done
say "Web console (80 redirect, 443) from ADMIN_CIDRS"
for c in $ADMIN_CIDRS; do
    ufw allow from "$c" to any port 443 proto tcp comment 'soda-exsiem https' >/dev/null
    ufw allow from "$c" to any port 80 proto tcp comment 'soda-exsiem http->https' >/dev/null
done
say "Syslog 5514 from SYSLOG_CIDRS"
for c in $SYSLOG_CIDRS; do
    ufw allow from "$c" to any port 5514 proto udp comment 'soda-exsiem syslog' >/dev/null
    ufw allow from "$c" to any port 5514 proto tcp comment 'soda-exsiem syslog' >/dev/null
done
if [[ "${ENABLE_BEATS:-no}" == "yes" ]]; then
    for c in $SYSLOG_CIDRS; do ufw allow from "$c" to any port 5044 proto tcp comment 'soda-exsiem beats' >/dev/null; done
    warn "Beats 5044 is open to SYSLOG_CIDRS. Set BEATS_SHARED_TOKEN or BEATS_TLS_CLIENT_CA in $EXSIEM_ENV."
fi
if [[ "${STRICT_SYSLOG:-no}" == "yes" ]]; then
    set_env_kv SYSLOG_REQUIRE_SOURCE_MATCH 1
    systemctl restart exsiem
    ok "Syslog now accepts only senders that have a Log Source (SYSLOG_REQUIRE_SOURCE_MATCH=1)"
fi
ufw status numbered
ok "Firewall scoped. Next: sudo bash scripts/40-verify.sh"
