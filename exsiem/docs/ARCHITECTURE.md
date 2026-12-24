# What runs where

One Ubuntu Server 24.04 LTS host, installed by ExSIEM's own `install.sh` in standalone mode with HTTPS.

| Port | Service | Who can reach it (after 30-lockdown-firewall.sh) |
|---|---|---|
| 22/tcp | SSH | `ADMIN_CIDRS` |
| 80/tcp | nginx, redirects to HTTPS | `ADMIN_CIDRS` |
| 443/tcp | nginx, the web console | `ADMIN_CIDRS` |
| 5000/tcp | ExSIEM app | 127.0.0.1 only (behind nginx) |
| 5514/udp+tcp | syslog intake | `SYSLOG_CIDRS` |
| 5044/tcp | Beats intake | closed unless `ENABLE_BEATS=yes`, then `SYSLOG_CIDRS` |
| 5432/tcp | PostgreSQL | local only |

| Path | What it is |
|---|---|
| `/opt/src/ExSIEM` | the pinned, root-owned clone the installer ran from |
| `/opt/exsiem` | the installed app; `.env` holds its secrets (mode 600) |
| `/etc/exsiem/tls` | the HTTPS certificate and key |
| `/etc/exsiem/installer-ufw-rules` | the firewall rules ExSIEM's installer opened |
| `/etc/cron.d/exsiem-backup` | ExSIEM's nightly data backup |
| `/var/backups/exsiem` | state for ExSIEM's `exsiem-update` and `exsiem-rollback` helpers |
| `/var/log/exsiem-installer/install.log` | the install log (mode 600: it contains the database URL) |

Syslog senders with no Log Source in the console are accepted only from private and reserved address ranges by default. `STRICT_SYSLOG=yes` sets `SYSLOG_REQUIRE_SOURCE_MATCH=1`, so only registered Log Sources are accepted.
