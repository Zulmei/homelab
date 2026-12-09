# 003: Key-only SSH and a LAN-only firewall

**Status:** accepted

## Context

The server is only reachable on the home LAN today, but it holds personal photos and files, and remote access (Tailscale or WireGuard) is next on the roadmap. SSH was accepting passwords, and every port the server listened on was open to any device on the network.

## Decision

- SSH accepts **public keys only**, for one named user, with root login disabled.
- **ufw** denies all inbound traffic by default and allows SSH, Samba, CasaOS and PhotoPrism **from `192.168.68.0/22` only**.
- **fail2ban** watches SSH and bans repeat offenders for an hour.

## Alternatives considered

- **Moving SSH to a non-standard port:** cuts log noise from internet scanners, but the server isn't exposed to the internet, and it adds friction for no real security gain over key-only login.
- **nftables directly:** more powerful, but ufw is Ubuntu's default, readable at a glance, and enough for a single host.
- **Skipping fail2ban since passwords are off:** it costs almost nothing, and becomes useful once the server is reachable remotely.

## Consequences

- Losing the Mac's private key means logging in at the server's own keyboard to add a new key. Keep a backup of the private key somewhere safe and encrypted.
- Any new service needs a matching `ufw allow` rule, except Docker-published ports, which bypass ufw (see [security.md](../security.md#known-limitation-docker-skips-ufw)).
