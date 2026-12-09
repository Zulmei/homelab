# Compose files

One folder per service. Each folder has a `docker-compose.yml` and a `.env.example`. On the server, the repo is cloned to `~/homelab`; copy `.env.example` to `.env` and fill in real values. `.env` is ignored by git.

```bash
cd ~/homelab/compose/photoprism
cp .env.example .env && chmod 600 .env && nano .env
sudo docker compose up -d
sudo docker compose logs -f
```

Uptime Kuma is the exception to the published-ports pattern: it uses host networking so ufw filters it. See [docs/monitoring.md](../docs/monitoring.md).

How the apps were moved off CasaOS, and how ports interact with the firewall: [docs/docker-compose.md](../docs/docker-compose.md).

[`scripts/export-casaos-apps.sh`](../scripts/export-casaos-apps.sh) copies any app still installed through CasaOS (from `/var/lib/casaos/apps/`) into `./casaos-export/` with secrets redacted, as a starting point for a new folder here.
