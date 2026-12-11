# 008: Caddy with a DNS-01 wildcard certificate, for private-only HTTPS

**Status:** accepted

## Context

Every app was reached by IP and port over plain HTTP (`http://100.x.x.x:2342`). Logins, including PhotoPrism's, crossed the network unencrypted (only the tailnet hop was encrypted, by WireGuard), browsers marked every page "Not secure," and the addresses were hard to remember. I wanted HTTPS with certificates browsers trust, without opening anything to the internet, since remote access already works through Tailscale with zero open ports ([004](004-tailscale-remote-access.md)).

## Decision

- **Own domain (`zulmei.com`) on Cloudflare**, registrar and DNS in one place. The bare domain is reserved for a future public portfolio page; the homelab uses subdomains.
- **Caddy** as the reverse proxy, built with the `caddy-dns/cloudflare` plugin.
- **Let's Encrypt via the DNS-01 challenge**, so the server never needs an inbound connection.
- **One wildcard certificate and one wildcard DNS record**, pointing at the server's **Tailscale address**: the names only work for my own devices, and app names never appear in Certificate Transparency logs or the DNS zone.
- **A Cloudflare API token scoped to DNS edit on this one zone**, stored root-only outside the repo.
- **Host networking**, so ufw (not Docker) decides who can reach port 443.

## Alternatives considered

- **Tailscale's built-in HTTPS (`tailscale serve` / `tailscale cert`):** free and no domain needed, but the names look like `homeserver.tailXXXX.ts.net`, it teaches less about DNS, TLS and reverse proxies, and it ties every address to Tailscale.
- **Nginx Proxy Manager:** a friendly web UI, but its configuration lives in a database instead of a text file in git, and it uses more memory than Caddy.
- **Traefik:** powerful auto-discovery via Docker labels, but more moving parts than three static routes need.
- **HTTP-01 challenge:** needs port 80 open to the internet. That would undo the zero-open-ports design.
- **Self-signed certificates or a private CA:** no domain cost, but every device has to be told to trust the CA, phones included, and apps often still complain.
- **Pointing DNS at the LAN address (192.168.68.50):** works at home without Tailscale, but breaks away from home, and publishes my LAN layout in public DNS.

## Consequences

- All web apps have memorable `https://` addresses with trusted certificates that renew themselves.
- Still zero ports open to the internet; port 443 is only reachable over the tailnet.
- New cost: about $10.50 a year for the domain.
- New dependencies: Cloudflare (DNS and API) and a custom-built Caddy image that must be rebuilt to update Caddy (bump `CADDY_VERSION`, `sudo docker compose build`).
- The new addresses need Tailscale on, even at home; the old IP-and-port addresses remain as a LAN fallback.
- Caddy is a single front door: if it stops, the HTTPS addresses go down together. Uptime Kuma's HTTPS monitors, next to the direct `127.0.0.1` checks, show which layer failed.
