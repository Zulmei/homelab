# Monitoring: Uptime Kuma

[Uptime Kuma](https://github.com/louislam/uptime-kuma) checks every service on the server once a minute, keeps a history of response times and uptime, and pushes an alert to my phone when something goes down and again when it recovers.

Compose file: [`compose/uptime-kuma/`](../compose/uptime-kuma/). Why this tool and this setup: [decision 006](decisions/006-uptime-kuma-monitoring.md).

![Uptime Kuma dashboard: six monitors up, with the outage drill's Down and Up events in the log](images/uptime-kuma-dashboard.png)

## What is monitored

| Monitor | Type | Target | What a failure means |
|---|---|---|---|
| PhotoPrism | HTTP | `http://127.0.0.1:2342/api/v1/status` | Photo library container stopped or unhealthy |
| CasaOS | HTTP | `http://127.0.0.1` | Dashboard down |
| SSH | TCP port | `127.0.0.1:22` | sshd stopped: no remote administration |
| Samba | TCP port | `127.0.0.1:445` | File shares unavailable |
| Deco router (Wi-Fi link) | Ping | LAN gateway | Server lost its Wi-Fi connection |
| Internet | Ping | `1.1.1.1` | Home internet is down (separates "my server" from "my ISP") |
| PhotoPrism (HTTPS) | HTTP, cert expiry alert | `https://photos.zulmei.com` | DNS, Caddy, the certificate or the app is broken ([https.md](https.md)) |
| CasaOS (HTTPS) | HTTP, cert expiry alert | `https://home.zulmei.com` | Same, through a second route |
| Nightly backup | Push, 25 h heartbeat | checked in by [the backup script](backups.md#alerting) | Last night's backup failed, or never ran |

All monitors run every 60 seconds with **2 retries**, so a service must fail three checks in a row (about 3 minutes) before it is marked down. A single Wi-Fi hiccup does not page me. The service checks use `127.0.0.1` because Kuma runs on the host network (see below), so they test the service itself, not the network path to it.

## Alerts

Alerts go to my phone through [ntfy](https://ntfy.sh), a free push notification service. Kuma publishes to a topic and the ntfy app on my phone subscribes to it. ntfy.sh topics have no password, so the topic name is random and treated like a secret: it lives only in Kuma's settings and on my phone, never in this repo. The notification is enabled by default, so every new monitor gets it.

## Outage drill

The "Test" button only proves that Kuma can reach ntfy. To prove the whole chain works, I caused a real outage:

```bash
cd ~/homelab/compose/photoprism
sudo docker compose stop     # PhotoPrism goes away
# ~1 min: monitor turns yellow (pending, retrying)
# ~3 min: red, phone alert "[PhotoPrism] [DOWN] connect ECONNREFUSED 127.0.0.1:2342"
sudo docker compose start
# next check: green, phone alert "[PhotoPrism] [Up] 200 - OK"
```

Result: both alerts reached my phone, the retries suppressed alerting until the outage was real, and the history kept the outage as a red band.

![During the drill: PhotoPrism marked down after the retries](images/uptime-kuma-outage-drill-down.png)

## How it is deployed

```bash
cd ~/homelab/compose/uptime-kuma
cp .env.example .env && chmod 600 .env   # set TZ
sudo mkdir -p /DATA/AppData/uptime-kuma
sudo ufw allow from 192.168.68.0/22 to any port 3001 proto tcp comment 'Uptime Kuma'
sudo docker compose up -d
```

Then open `http://<server>:3001`, choose SQLite, and create the admin account. The `.env` holds no secrets: the admin password is set in the web UI and stored (hashed) in Kuma's database under `/DATA/AppData/uptime-kuma`.

- **Image:** `louislam/uptime-kuma:2.5.13-slim`, pinned. "Slim" leaves out the bundled MariaDB and Chromium, which a handful of monitors doesn't need.
- **Memory:** capped at 384 MB. Measured usage after start: about 104 MB.
- **Networking:** `network_mode: host`, not a published port.

### Why host networking

Every other app publishes its port with Docker, and [Docker-published ports bypass ufw](docker-compose.md#ports-and-the-firewall). With host networking, Kuma's port 3001 is an ordinary listening socket on the host, so **ufw decides who can reach it**: the LAN rule above, plus the existing `tailscale0` rule for remote access. Nothing else can. A side benefit is that monitors can reach the host's own services on `127.0.0.1`.

To check it on the server:

```bash
sudo ss -ltnp | grep 3001     # node listening on 3001 directly, no docker-proxy
sudo ufw status | grep 3001   # 3001/tcp ALLOW 192.168.68.0/22
```

## Known limitation: who watches the watcher?

Kuma runs **on** the server, so if the whole server dies (power loss, kernel panic, Wi-Fi gone for good), Kuma dies with it and no alert is sent. Kuma covers service failures, not host failures. The fix is an **off-box check**: for example, a Kuma "push" monitor or a free dead man's switch service (such as healthchecks.io) that expects a heartbeat from the server every few minutes and alerts when the heartbeat stops. It's on the roadmap.

## Next

- Off-box heartbeat for whole-server failures (above).
- Prometheus + node_exporter + Grafana for metrics (CPU, RAM, disk, temperature), after the RAM upgrade.
- A status page in Kuma, now that it has an HTTPS address (`status.zulmei.com`, tailnet only).
