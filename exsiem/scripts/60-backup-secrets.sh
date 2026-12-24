#!/usr/bin/env bash
# 60: back up the files ExSIEM cannot rebuild: /opt/exsiem/.env (FIELD_ENCRYPTION_KEY, database and session secrets)
# and /etc/exsiem (TLS key and certificate, installer records). Lose FIELD_ENCRYPTION_KEY and every encrypted field is gone.
# ExSIEM's own nightly job backs up the data; this covers the keys that unlock it.
source "$(dirname "$0")/common.sh"
need_root; load_conf
umask 077
install -d -m 0700 "$SECRETS_BACKUP_DIR"
out="$SECRETS_BACKUP_DIR/exsiem-secrets-$(hostname -s)-$(date +%Y%m%d-%H%M%S).tar.gz"
tar -czf "$out" "$EXSIEM_ENV" /etc/exsiem
if command -v gpg >/dev/null; then
    say "Encrypting with a passphrase you choose (store it in your password manager)"
    gpg --symmetric --cipher-algo AES256 --output "$out.gpg" "$out" && shred -u "$out" && out="$out.gpg"
else
    warn "gpg not installed: the archive is NOT encrypted. Install gnupg and re-run, or encrypt it before it leaves the server."
fi
ok "Saved $out ($(du -h "$out" | cut -f1)). Copy it off this server, then delete the copy here."
