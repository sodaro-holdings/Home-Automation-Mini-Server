#!/usr/bin/env bash
# 40: check the install is up, private and matches this project's settings. Changes nothing.
source "$(dirname "$0")/common.sh"
need_root; load_conf
fails=0
check() { if eval "$2" >/dev/null 2>&1; then ok "$1"; else bad "$1"; fails=$((fails+1)); fi; }
for s in exsiem nginx postgresql; do check "service $s is running" "systemctl is-active --quiet $s"; done
check "app answers on loopback (127.0.0.1:5000/api/health)" "curl -fsS --max-time 10 http://127.0.0.1:5000/api/health"
check "nginx serves HTTPS (https://127.0.0.1/api/health)" "curl -kfsS --max-time 10 https://127.0.0.1/api/health"
if ss -Htln 'sport = :5000' | awk '{print $4}' | grep -qv '^127\.0\.0\.1:'; then bad "port 5000 listens beyond 127.0.0.1"; fails=$((fails+1)); else ok "port 5000 is loopback only"; fi
check "$EXSIEM_ENV is mode 600" "[[ \$(stat -c %a $EXSIEM_ENV) == 600 ]]"
check "nightly ExSIEM backup is scheduled (/etc/cron.d/exsiem-backup)" "test -f /etc/cron.d/exsiem-backup"
check "pinned commit is checked out in $EXSIEM_SRC" "[[ \$(git -C $EXSIEM_SRC rev-parse HEAD) == $EXSIEM_REF ]]"
open=$(ufw status | awk '/ALLOW/ && /Anywhere/ && ($1 ~ /^(80|443|5000|5044|5514)/ || /Nginx/)')
if [[ -n "$open" ]]; then bad "firewall rules still open to Anywhere (run 30-lockdown-firewall.sh):"; echo "$open"; fails=$((fails+1)); else ok "no SIEM port is open to Anywhere"; fi
for crt in /etc/exsiem/tls/selfsigned.crt /etc/exsiem/tls/server.crt; do
    [[ -f "$crt" ]] || continue
    echo "  certificate $crt: $(openssl x509 -in "$crt" -noout -enddate) | $(openssl x509 -in "$crt" -noout -fingerprint -sha256)"
done
if [[ -x "$EXSIEM_DIR/tools/validate-install.sh" || -f "$EXSIEM_DIR/tools/validate-install.sh" ]]; then
    say "ExSIEM's own check (read-only):"; bash "$EXSIEM_DIR/tools/validate-install.sh" || { warn "validate-install.sh reported problems"; fails=$((fails+1)); }
fi
echo; [[ $fails -eq 0 ]] && ok "All checks passed. Optional: sudo bash scripts/50-send-test-logs.sh" || die "$fails check(s) failed"
