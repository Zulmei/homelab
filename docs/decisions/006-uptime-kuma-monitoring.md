# 006: Uptime Kuma first, on host networking, with phone push alerts

**Status:** accepted

## Context

Until now I found out a service was down when I tried to use it. I want to know first, from my phone, without paying for anything, on a 4 GB laptop that already runs PhotoPrism, Samba and CasaOS. The monitor also has to respect the firewall: Docker-published ports bypass ufw ([005](005-docker-compose-over-casaos.md)).

## Decision

- Run **Uptime Kuma** (pinned `2.5.13-slim`, SQLite, 384 MB memory cap) from `compose/uptime-kuma/`.
- Use **`network_mode: host`** instead of publishing a port, so ufw filters the dashboard (LAN + Tailscale only) and monitors can check services on `127.0.0.1`.
- Monitor each service (HTTP or TCP), plus the Wi-Fi gateway and the internet, every 60 s with 2 retries.
- Alert through **ntfy** push notifications to my phone, with a random topic name kept out of git.
- Prove it with a **real outage drill**, not just the test button.

## Alternatives considered

- **Prometheus + Grafana:** the industry standard for metrics, and on the roadmap, but it's three or more containers and several hundred MB of RAM. It answers "how busy is it?" better than "is it up?" and needs Alertmanager for alerts. Better after the RAM upgrade.
- **Netdata:** great host metrics with no setup, but heavier, and more than I need for up/down checks.
- **Published port bound to the LAN IP:** would also keep it off other interfaces, but the address comes from DHCP over Wi-Fi and may not exist yet when Docker starts at boot, and Tailscale would need a second binding. Host networking plus ufw is simpler and uses the firewall I already manage.
- **Discord or email alerts:** both work in Kuma. Email needs an SMTP app password (another secret to manage), and Discord needs a server. ntfy needed only a phone app.

## Consequences

- Service outages reach my phone in about 3 minutes; brief blips don't.
- Kuma shares the host's network namespace. It's a trusted, pinned image with a memory cap, and that's an acceptable trade-off for one admin's home server.
- **Kuma can't report its own host dying.** An off-box heartbeat is a follow-up item.
- Monitors and alert settings live in Kuma's database, not in git. Backing up `/DATA/AppData/uptime-kuma` (restic, on the roadmap) covers them.
