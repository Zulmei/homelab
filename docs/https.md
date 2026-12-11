# HTTPS and a reverse proxy with Caddy

Every web app on the server now has a real address with a valid certificate, instead of an IP and a port over plain HTTP:

| Address | App | Behind it |
|---|---|---|
| `https://photos.zulmei.com` | PhotoPrism | `127.0.0.1:2342` |
| `https://status.zulmei.com` | Uptime Kuma | `127.0.0.1:3001` |
| `https://home.zulmei.com` | CasaOS dashboard | `127.0.0.1:80` |

The names only work on my own devices (over Tailscale), and **no port is open to the internet**. Compose files: [`compose/caddy/`](../compose/caddy/). Why this design: [decision 008](decisions/008-caddy-dns01-private-https.md).

## How it works

```mermaid
flowchart LR
    DEV[My laptop / phone<br/>Tailscale on] -- "1. photos.zulmei.com?" --> CF[Cloudflare DNS<br/>*.zulmei.com → server's 100.x address]
    DEV == "2. HTTPS over the tailnet" ==> CADDY[Caddy :443<br/>wildcard cert]
    CADDY -- "Host: photos" --> PP[PhotoPrism :2342]
    CADDY -- "Host: status" --> KUMA[Uptime Kuma :3001]
    CADDY -- "Host: home" --> CASA[CasaOS :80]
    CADDY -. "DNS-01: writes a TXT record<br/>via scoped API token" .-> CF
    LE[Let's Encrypt] -. checks TXT record .-> CF
    STRANGER((Anyone else)) -- "resolves to a 100.x address<br/>they can't route to" --x CADDY
```

1. **DNS.** One wildcard `A` record, `*.zulmei.com`, points at the server's Tailscale address. It is "DNS only" (Cloudflare's proxy is off; it can't reach a private address anyway). A stranger can look the name up, but a `100.64.0.0/10` address leads nowhere for them.
2. **Certificate.** Caddy proves it controls the domain with the ACME **DNS-01** challenge: it uses a Cloudflare API token to create a temporary `_acme-challenge` TXT record, Let's Encrypt checks it over public DNS, and issues the certificate. No inbound connection is needed, which is the only way to get a public certificate for a server the internet can't reach. The first certificate took about 15 seconds. Caddy renews it automatically about 30 days before it expires.
3. **Routing.** Caddy terminates TLS and forwards each request to the right app by its `Host` name. Unknown names get the connection dropped (`abort`).

### One wildcard certificate, not one per app

Every certificate Let's Encrypt issues is published in public [Certificate Transparency](https://certificate.transparency.dev/) logs. Per-app certificates would publish `photos.`, `status.` and every future app name. A single `*.zulmei.com` certificate reveals only the domain. The wildcard DNS record does the same for DNS: the record list doesn't show which apps exist.

## Setup

### 1. Domain and DNS (Cloudflare)

- Registered `zulmei.com` with Cloudflare Registrar (at-cost pricing, WHOIS privacy included, DNS hosted on Cloudflare automatically). 2FA on the account.
- DNS record: `A  *  <server's Tailscale IP>`, proxy off, TTL auto.

### 2. A least-privilege API token

Created under **Profile → API Tokens** with only:

- **Zone · DNS · Edit** and **Zone · Zone · Read**
- **Zone resources:** `zulmei.com` only
- No expiry (an expired token would silently stop renewals; the scope keeps the blast radius small, and it can be revoked at any time)

If it leaked, the worst case is someone editing DNS for this one domain. It can't touch the account, billing, or anything else.

The token lives on the server only, readable by root, outside the git repo, the same pattern as the restic secrets:

```bash
sudo mkdir -p /etc/caddy
sudo nano /etc/caddy/cloudflare.env        # CF_API_TOKEN=...
sudo chmod 600 /etc/caddy/cloudflare.env
# verify without printing the token or leaving it in shell history:
sudo bash -c 'source /etc/caddy/cloudflare.env && curl -s -H "Authorization: Bearer $CF_API_TOKEN" https://api.cloudflare.com/client/v4/user/tokens/verify'
```

### 3. Caddy with the Cloudflare DNS plugin

The official Caddy image doesn't include DNS provider plugins, so [`Dockerfile`](../compose/caddy/Dockerfile) builds one with `xcaddy` in a multi-stage build (the Go toolchain stays in the builder stage; the final image is the normal small Caddy image plus the new binary). The first build took about 5 minutes on the A8 CPU.

```bash
cd ~/homelab/compose/caddy
cp .env.example .env
sudo docker compose build
sudo docker compose run --rm caddy caddy validate --config /etc/caddy/Caddyfile
sudo docker compose up -d
sudo docker compose logs -f          # look for "certificate obtained successfully"
```

Config changes reload with no downtime:

```bash
sudo docker exec caddy caddy reload --config /etc/caddy/Caddyfile
```

Notes on the [`Caddyfile`](../compose/caddy/Caddyfile):

- **Port 80 stays with CasaOS.** DNS-01 doesn't need port 80, so Caddy serves HTTPS only (`auto_https disable_redirects`) and parks its HTTP listener on an unused port.
- **`resolvers 1.1.1.1`** makes Caddy check the challenge TXT record on public DNS, not through the LAN or tailnet resolver.
- **Host networking**, like Uptime Kuma: Caddy reaches the apps on `127.0.0.1`, and ufw filters port 443 (Docker-published ports would bypass it). The existing `allow in on tailscale0` rule already admits it, so **no new firewall rule was needed**, and 443 stays closed to the LAN and the internet.
- Certificates and the ACME account are stored in `/DATA/AppData/caddy/data`. They aren't in the backups on purpose: Caddy reissues them on its own if they're lost.

### 4. App changes

- PhotoPrism: `PHOTOPRISM_SITE_URL=https://photos.zulmei.com/` in its `.env`, so generated links use the new address.
- Uptime Kuma: **Settings → Reverse Proxy → Trusted Proxies: Yes**, so it logs the real client address instead of Caddy's.

## Monitoring

Two HTTPS monitors in Uptime Kuma (`https://photos.zulmei.com`, `https://home.zulmei.com`) test the full path: DNS, Caddy, the certificate and the app. Both have **Certificate Expiry Notification** on, so if renewal ever breaks, my phone gets an alert weeks before the certificate runs out. The original `127.0.0.1` monitors stay, which makes it easy to tell "the app is down" apart from "the proxy is down."

## Limits

- The names only resolve to something useful with Tailscale on, even at home. A LAN-only device without Tailscale (a smart TV, a guest) can't use them; the old `http://192.168.68.50:<port>` addresses still work on the LAN as a fallback.
- Caddy, Cloudflare DNS and the token are new dependencies. If Cloudflare's API is down at renewal time, Caddy retries for weeks before the certificate actually expires.
