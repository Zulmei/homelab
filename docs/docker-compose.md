# Docker Compose: running apps from this repo

Every container on the server is defined by a `docker-compose.yml` in [`compose/`](../compose/) and started from a clone of this repo at `~/homelab` on the server. CasaOS no longer manages any app; it is only a dashboard.

| App | Compose file | Data on the server |
|---|---|---|
| PhotoPrism | [`compose/photoprism/`](../compose/photoprism/) | `/DATA/Gallery` (photos, also the Samba share), `/DATA/AppData/photoprism/photoprism/storage` (SQLite DB, thumbnails) |

Why: [decision 005](decisions/005-docker-compose-over-casaos.md).

## Day-to-day

```bash
cd ~/homelab && git pull                 # get the latest committed config
cd compose/photoprism
sudo docker compose up -d                # apply changes (recreates only what changed)
sudo docker compose ps                   # status
sudo docker compose logs -f              # follow logs
```

Real settings (admin password, paths) live in `compose/<app>/.env` on the server, created from `.env.example` with `chmod 600`. `.env` is git-ignored.

Image versions are pinned (`PHOTOPRISM_TAG` in `.env`). Upgrading is a deliberate change: back up, bump the tag, `up -d`, check the UI.

## How PhotoPrism was migrated from CasaOS (2026-12)

Goal: same app, same data, now defined in git. Nothing in the photo library was re-indexed or lost.

1. **Inventory.** `docker ps -a` showed PhotoPrism was the only CasaOS app.
2. **Read the real settings, not the guessed ones.** Printed CasaOS's compose file (`/var/lib/casaos/apps/photoprism/`) with passwords redacted by `sed`, then `docker inspect` for the actual mounts and environment. This caught that CasaOS stores data at `AppData/<app id>/photoprism/storage`, one level deeper than my draft assumed. Pointing at the wrong folder would have started an empty library.
3. **Mirror it in the compose file:** same image tag (`250228`), same two bind mounts, SQLite, same timezone and upload setting. Added a memory limit and fewer workers so indexing can't starve a 4 GB host.
4. **Back up first.** Stopped the container (so the SQLite file is consistent) and archived the storage folder, the photos and CasaOS's app definitions to `/DATA/Backups/photoprism-pre-compose-<date>.tar.gz`.
5. **Switch.** Cloned this repo on the server, created `.env`, `sudo docker compose up -d`.
6. **Verify.** `docker inspect` showed the same mounts; logged in on `:2342` and every photo and album was there.
7. **Retire the CasaOS entry.** Moved `/var/lib/casaos/apps/photoprism` into `/DATA/Backups/` and restarted `casaos-app-management`, so the CasaOS dashboard can't uninstall the container it no longer owns.

**Rollback:** stop the compose app, restore the archive, move the CasaOS app folder back, restart `casaos-app-management`.

## Ports and the firewall

Docker publishes ports with its own iptables rules, ahead of ufw, so **ufw does not filter Docker-published ports**. A `ufw deny 2342` would have no effect.

What actually limits exposure today:

- The router (Deco) has no port forwards, so nothing is reachable from the internet.
- The LAN and the tailnet can reach `:2342`, which is the intent (and matches the existing ufw allow rule, which documents it).

If a container should ever be LAN-only or local-only, bind the port to an address (`"127.0.0.1:8080:80"`) or add rules to the `DOCKER-USER` iptables chain, instead of relying on ufw. A reverse proxy (roadmap) will let app ports be bound to localhost entirely.
