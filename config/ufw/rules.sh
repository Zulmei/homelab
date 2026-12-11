#!/usr/bin/env bash
# Superseded by ansible/roles/firewall, which applies the same rules. Kept as the original manual rollout.
# ufw rules for homeserver: deny all inbound, allow each service from the LAN only.
# Run once as root. ALLOW SSH BEFORE ENABLING, or you lock yourself out.
set -euo pipefail

LAN="192.168.68.0/22"

ufw default deny incoming
ufw default allow outgoing

ufw allow from "$LAN" to any port 22   proto tcp comment 'SSH'
ufw allow from "$LAN" to any app Samba               # 137,138/udp 139,445/tcp
ufw allow from "$LAN" to any port 80   proto tcp comment 'CasaOS'
ufw allow from "$LAN" to any port 2342 proto tcp comment 'PhotoPrism'
ufw allow from "$LAN" to any port 3001 proto tcp comment 'Uptime Kuma'   # host network, so ufw does filter it

# Remote access: trust the Tailscale interface (only my authenticated devices). See docs/remote-access.md
ufw allow in on tailscale0 comment 'Tailscale tailnet'

ufw enable
ufw status verbose
