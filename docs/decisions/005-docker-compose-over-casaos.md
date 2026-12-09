# 005: Docker Compose files in git instead of CasaOS-managed apps

**Status:** accepted

## Context

PhotoPrism was installed from the CasaOS app store. CasaOS kept its definition in `/var/lib/casaos/apps/`, outside version control, mixed with store metadata, and with a data path chosen for me (`/DATA/AppData/<app id>/...`). Rebuilding the server would have meant clicking through the CasaOS UI again and hoping the settings matched. I want every service to be reproducible from this repo, which is also the base for later work (backups, a reverse proxy, an Ansible rebuild).

## Decision

Run every app with **plain Docker Compose files** in `compose/<app>/`, started from a clone of this repo on the server. Secrets live in a git-ignored `.env` per app, with a committed `.env.example`. Image tags are pinned. CasaOS stays installed only as a dashboard for now.

## Alternatives considered

- **Keep using CasaOS:** easiest, but the config isn't in git and the app store chooses image versions and paths. It also hides what's actually running, which defeats the learning goal.
- **Portainer stacks:** a nice UI, but the source of truth would live in Portainer's database unless wired to git, and it costs RAM on a 4 GB host.
- **Kubernetes (k3s):** far more than one laptop with a couple of containers needs; a later learning project at most.
- **Ansible right away:** planned, but it should deploy these compose files, so they come first.

## Consequences

- **Reproducible:** repo + `.env` + data folders = the whole service. Changes are reviewed commits.
- **Pinned versions:** no surprise upgrades; upgrades are explicit and done after a backup.
- **Docker bypasses ufw** for published ports, so exposure is controlled by port bindings and the router, not ufw. Documented in [docker-compose.md](../docker-compose.md).
- **Manual deploy step:** after a commit, I `git pull` and `docker compose up -d` on the server. Fine for now; Ansible or a CI job could automate it later.
- CasaOS no longer knows about the app. Its app entry was moved to `/DATA/Backups/` so its Uninstall button can't remove the compose-managed container.
