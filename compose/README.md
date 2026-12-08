# Compose files

One folder per service. Each folder has a `docker-compose.yml` and a `.env.example`. Copy `.env.example` to `.env` on the server and fill in real values; `.env` is ignored by git.

```bash
cd compose/photoprism
cp .env.example .env && nano .env
docker compose up -d
docker compose logs -f
```

Apps installed through CasaOS already run from compose files under `/var/lib/casaos/apps/`. [`scripts/export-casaos-apps.sh`](../scripts/export-casaos-apps.sh) copies them here so they can be reviewed, stripped of secrets, and committed.
