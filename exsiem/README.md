# Soda-ExSIEM

A repeatable, hardened build of [ExSIEM](https://github.com/ExSIEM/ExSIEM), the free open-source (AGPLv3) SIEM, on **Ubuntu Server 24.04 LTS**. Maintained by Sodaro Holdings.

ExSIEM's own installer does the heavy lifting. Soda-ExSIEM wraps it with the steps a careful admin does by hand: check the host, harden it, install one pinned commit after reading it, close the ports the installer leaves open to everyone, verify, and back up the keys.

> ExSIEM is in public beta with no production deployments yet. Run it beside your current SIEM, not instead of it. Soda-ExSIEM is a community configuration, not an official ExSIEM project.

## What you get
- ExSIEM standalone: PostgreSQL, nginx with HTTPS from the first boot, the app bound to 127.0.0.1.
- A default-deny firewall: SSH and the console only from your admin networks, syslog only from your log networks.
- Automatic security updates, phone-home off, Beats off.
- One pinned ExSIEM commit (`0a9542a`, Dec 23 2026), checked before it runs.

## Before you start
- Ubuntu Server 24.04 LTS (22.04 and 26.04 also work), 2+ vCPUs, 4 GB RAM (2 GB minimum), 40 GB disk recommended (12 GB minimum).
- A VM or test server you can snapshot. Not a host that serves anything else.
- Your admin network and log-sender network as CIDRs.

## Install
```bash
git clone https://github.com/sodaro-holdings/Soda-ExSIEM.git
cd Soda-ExSIEM
cp config/soda-exsiem.conf.example config/soda-exsiem.conf
nano config/soda-exsiem.conf          # set ADMIN_CIDRS and SYSLOG_CIDRS

bash scripts/00-preflight.sh           # checks only, changes nothing
sudo bash scripts/10-harden-host.sh    # updates, auto security updates, firewall on
sudo bash scripts/20-install-exsiem.sh # clone, pin, show, confirm, run ExSIEM's install.sh
sudo bash scripts/30-lockdown-firewall.sh
sudo bash scripts/40-verify.sh
sudo bash scripts/60-backup-secrets.sh # copy the archive off the server
```
Then follow [docs/RUNBOOK.md](docs/RUNBOOK.md) for the first login. Optional: `sudo bash scripts/50-send-test-logs.sh` sends a fake SSH brute force from 203.0.113.44 so you can watch a detection fire.

## Scripts
| Script | Changes the server? | What it does |
|---|---|---|
| `00-preflight.sh` | No | OS, CPU, RAM, disk, free ports, clock, and that your SSH address is in `ADMIN_CIDRS` |
| `10-harden-host.sh` | Yes | patches, unattended-upgrades, ufw default deny with SSH from `ADMIN_CIDRS` |
| `20-install-exsiem.sh` | Yes | clones ExSIEM, checks out `EXSIEM_REF`, refuses a dirty or wrong checkout, prints the install.sh hash and the exact command, asks you to confirm, then runs `install.sh --mode standalone --tls-self-signed --no-phone-home` |
| `30-lockdown-firewall.sh` | Yes | removes the installer's open-to-everyone rules (`Nginx Full`, 5514) and adds rules for your networks |
| `40-verify.sh` | No | services, health on loopback and HTTPS, no SIEM port open to Anywhere, `.env` mode, backup job, pinned commit, certificate fingerprint, ExSIEM's own validate-install |
| `50-send-test-logs.sh` | No | 31 fake syslog lines (RFC 5737 address) |
| `60-backup-secrets.sh` | No | archives `/opt/exsiem/.env` and `/etc/exsiem`, encrypted with gpg when available |
| `90-uninstall.sh` | Yes | ExSIEM's uninstaller, then this project's firewall rules |

## Why the extra steps
- **No pipe-to-root-shell installs.** The one-line installer runs whatever the network returns as root. Here you clone, pin a full commit SHA and read `install.sh` first.
- **The installer opens 80/443 and syslog 5514 to every network the host can reach** when ufw is on. Step 30 narrows them to your networks. Re-run it after every ExSIEM upgrade.
- **The field encryption key cannot be regenerated.** Lose `/opt/exsiem/.env` and the encrypted fields are gone, so step 60 backs it up.

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for ports and file paths.

## Learn it first
The free [ExSIEM walkthrough lab](https://awsoda.info/sandbox/exsiem-siem-setup-lab/) runs the Docker trial in a throwaway VM before you build a server.

## Credits and licenses
- ExSIEM is by Stump Industries, LLC and contributors, licensed AGPLv3. This repository does not include or modify ExSIEM's code; it downloads it from the official repository.
- Soda-ExSIEM's own scripts and docs are MIT licensed (see LICENSE). Every push runs the [Repo Intake Gate](https://github.com/sodaro-holdings/cyber-training).
- Questions or security reports: see [SECURITY.md](SECURITY.md).
