#!/usr/bin/env bash
# 50: send 30 fake failed SSH logins and one success from a reserved documentation address (RFC 5737),
# so you can watch ExSIEM raise a brute-force detection (MITRE ATT&CK T1110). Fake data only.
source "$(dirname "$0")/common.sh"
target="${1:-127.0.0.1}"; attacker="203.0.113.44"
command -v nc >/dev/null || die "netcat missing: sudo apt-get install -y netcat-openbsd"
say "Sending 31 fake sshd lines to $target:5514/udp"
for i in $(seq 1 30); do
    printf '<134>%s web-lab sshd[4122]: Failed password for invalid user admin from %s port %d ssh2\n' "$(date '+%b %d %H:%M:%S')" "$attacker" $((52100 + i)) | nc -u -w1 "$target" 5514
done
printf '<86>%s web-lab sshd[4122]: Accepted password for admin from %s port 52199 ssh2\n' "$(date '+%b %d %H:%M:%S')" "$attacker" | nc -u -w1 "$target" 5514
ok "Sent. In the console: Log Search for '$attacker last 1h', then Alerts and Offenses."
