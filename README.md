# Homelab

A self-hosted home server built from a repurposed 2012 laptop. I use it to run my own photo library, network file sharing, and other services in place of paid cloud storage, and as a place to practice Linux administration, networking, and containers.

This repo is the documentation and configuration for that server: what it runs, how it is wired together, the decisions behind it, and the problems I solved along the way.

## At a glance

| | |
|---|---|
| **Host** | HP Pavilion g7 laptop (AMD A8-4500M, 4 cores, 8 GB DDR3L dual channel, 640 GB HDD) |
| **OS** | Ubuntu Server 24.04 LTS (headless, managed over SSH) |
| **Platform** | Docker, every app defined in Docker Compose files in this repo |
| **Automation** | Ansible playbook rebuilds the whole server from this repo, secrets in Ansible Vault |
| **Network** | TP-Link Deco mesh, LAN `192.168.68.0/22`, server on a DHCP reservation |
| **Remote access** | Tailscale (WireGuard mesh VPN), no ports open on the router |
| **HTTPS** | Caddy reverse proxy, Let's Encrypt wildcard cert for `*.zulmei.com` via DNS-01, reachable only over Tailscale |
| **Services** | PhotoPrism (photo library), Samba (SMB file share), Uptime Kuma (monitoring), CasaOS (dashboard), Caddy (reverse proxy) |
| **Clients** | macOS laptop, Windows 10 desktop |

## Architecture

```mermaid
flowchart TB
    ISP[ISP gateway<br/>bridge mode] --> DECO[TP-Link Deco mesh<br/>router, DHCP, Wi-Fi<br/>192.168.68.0/22]
    DECO -- Wi-Fi --> SRV
    DECO -- Wi-Fi --> MAC[MacBook Air<br/>admin workstation]
    DECO --> PC[Windows desktop]

    subgraph SRV[homeserver: Ubuntu Server 24.04]
        direction TB
        TS[Tailscale<br/>tailscale0]
        SSH[OpenSSH :22]
        SMB[Samba :445<br/>Gallery + files shares]
        subgraph DOCKER[Docker]
            CADDY[Caddy :443<br/>HTTPS, host network]
            CASA[CasaOS :80]
            PP[PhotoPrism :2342]
            KUMA[Uptime Kuma :3001<br/>host network]
        end
        CADDY --> PP
        CADDY --> KUMA
        CADDY --> CASA
        KUMA -. checks .-> SSH
        KUMA -. checks .-> SMB
        KUMA -. checks .-> PP
        KUMA -. checks .-> CASA
        DISK[(640 GB HDD<br/>/DATA)]
        SMB --> DISK
        PP --> DISK
    end

    REMOTE[MacBook Air<br/>away from home] == WireGuard tunnel ==> TS
    TS --> SSH
    TS -- "https://*.zulmei.com" --> CADDY
    CADDY -. DNS-01 cert renewal .-> CF[Cloudflare DNS<br/>Let's Encrypt]

    MAC -. SSH + Ansible .-> SSH
    MAC -. SMB .-> SMB
    MAC -. HTTP .-> PP
    KUMA -- alerts --> PHONE[Phone<br/>ntfy push]
    DISK -. nightly restic .-> USB[(USB stick<br/>local backup)]
    USB -. restic copy .-> B2[(Backblaze B2<br/>offsite backup)]
```

## Services

| Service | Purpose | How it runs | Port |
|---|---|---|---|
| [PhotoPrism](compose/photoprism/) | Self-hosted photo library (Google Photos alternative) | Docker Compose, pinned image | 2342 |
| Samba | Password-protected file share for photos and files, visible in Finder and Windows Explorer | systemd service | 445 |
| [Uptime Kuma](compose/uptime-kuma/) | Monitors every service, phone alerts when one goes down | Docker Compose, host network, pinned image | 3001 |
| [restic](docs/backups.md) | Nightly encrypted backups to a USB stick and Backblaze B2 | systemd timer | none |
| CasaOS | Web dashboard (no longer manages apps) | Docker | 80 |
| [Caddy](compose/caddy/) | Reverse proxy: `photos.`, `status.`, `home.zulmei.com` over HTTPS with auto-renewing certificates | Docker Compose, custom build with Cloudflare DNS plugin, host network | 443 (tailnet only) |
| OpenSSH | Remote administration (key-only) | systemd service | 22 |
| Tailscale | Private remote access to all of the above from anywhere | systemd service | none opened |

## What this project demonstrates

- **Linux administration:** installing and running a headless Ubuntu Server, systemd services, users and permissions, power management (keeping a laptop running with the lid closed).
- **Security:** key-only SSH, a default-deny `ufw` firewall scoped to the LAN, and `fail2ban`, rolled out step by step without locking myself out.
- **Remote access:** a WireGuard-based Tailscale tailnet with zero open router ports, identity-based (zero trust) access, and a firewall rule scoped to the VPN interface.
- **HTTPS and DNS:** a Caddy reverse proxy with a Let's Encrypt wildcard certificate obtained through the DNS-01 challenge, so the server gets trusted HTTPS while staying unreachable from the internet; a least-privilege Cloudflare API token; wildcard DNS pointing at the tailnet so app names stay out of public DNS and Certificate Transparency logs ([details](docs/https.md)).
- **Networking:** IP addressing and DHCP reservations, netplan, scanning the network with `nmap`, diagnosing routing conflicts, moving the server to a new mesh network.
- **File services:** Samba shares for macOS and Windows clients, including Samba's separate password database.
- **Containers:** migrating an app from CasaOS to Docker Compose files in git with no data loss (inventory, backup, pinned versions, verified cutover), and knowing that Docker-published ports bypass ufw.
- **Backups and recovery:** nightly encrypted restic backups following 3-2-1 (USB stick + Backblaze B2 offsite), consistent database snapshots with 11 seconds of app downtime, a dead man's switch alert, and a tested, byte-for-byte restore ([details](docs/backups.md)).
- **Monitoring and alerting:** Uptime Kuma checks every service each minute and pushes phone alerts, proven with a deliberate outage drill rather than only a test button.
- **Capacity planning:** choosing software to fit 4 GB of RAM, then doubling it to 8 GB once RAM was the measured bottleneck ([details](docs/hardware.md)).
- **Infrastructure as code:** an Ansible playbook with nine roles that rebuilds the server from a fresh Ubuntu install, brought in on the live server with a dry-run diff first, then proven idempotent (a second run changes nothing). The dry run caught real drift: Samba shares that CasaOS had left open to guests ([details](docs/ansible.md)).
- **Documentation:** decision records and a troubleshooting log, written the way I would for a team.

## Documentation

- [Hardware and upgrade plan](docs/hardware.md)
- [Network](docs/network.md)
- [Security baseline](docs/security.md): key-only SSH, ufw firewall, fail2ban
- [Remote access](docs/remote-access.md): Tailscale, no port forwarding
- [Docker Compose](docs/docker-compose.md): how apps run from this repo, the CasaOS migration, ports vs. ufw
- [Monitoring](docs/monitoring.md): Uptime Kuma, phone alerts, outage drill
- [Backups](docs/backups.md): restic to USB + Backblaze B2, tested restores
- [HTTPS with Caddy](docs/https.md): reverse proxy, DNS-01 wildcard certificate, private-only names
- [Ansible](docs/ansible.md): rebuild the server from this repo, Vault secrets, rebuild runbook
- [Troubleshooting log](docs/troubleshooting.md): real problems I hit and how I fixed them
- Decision records
  - [001: PhotoPrism over Immich](docs/decisions/001-photoprism-over-immich.md)
  - [002: DHCP reservation instead of a static IP](docs/decisions/002-dhcp-reservation.md)
  - [003: Key-only SSH and a LAN-only firewall](docs/decisions/003-ssh-keys-and-lan-firewall.md)
  - [004: Tailscale for remote access, no port forwarding](docs/decisions/004-tailscale-remote-access.md)
  - [005: Docker Compose files in git instead of CasaOS-managed apps](docs/decisions/005-docker-compose-over-casaos.md)
  - [006: Uptime Kuma first, on host networking](docs/decisions/006-uptime-kuma-monitoring.md)
  - [007: restic to a USB stick and Backblaze B2](docs/decisions/007-restic-backups.md)
  - [008: Caddy with a DNS-01 wildcard certificate, for private-only HTTPS](docs/decisions/008-caddy-dns01-private-https.md)
  - [009: Ansible as the source of truth, secrets kept off GitHub](docs/decisions/009-ansible-rebuild.md)

## Repository layout

```
ansible/      Playbook that rebuilds the server (roles, vars; vault is git-ignored)
compose/      Docker Compose files, one folder per service
config/       System configs the playbook deploys (SSH, Samba, fail2ban, systemd), sanitized netplan
docs/         Hardware, network, troubleshooting, decision records
scripts/      Helper scripts (health check, exporting CasaOS app configs)
```

Secrets are never committed. They live in an Ansible Vault file that stays on my Mac (git-ignored), and the playbook writes them into each service's git-ignored `.env` file; `.env.example` and `ansible/vault.example.yml` show the variables needed.

## Roadmap

- [x] Install Ubuntu Server 24.04 on repurposed laptop
- [x] SSH administration from a separate workstation
- [x] Samba file share for macOS and Windows
- [x] Docker and CasaOS
- [x] Fixed server address with a DHCP reservation on the mesh network
- [x] PhotoPrism photo library
- [x] RAM upgrade to 8 GB, dual channel ([details](docs/hardware.md))
- [x] Manage every service with Docker Compose files from this repo ([details](docs/docker-compose.md))
- [x] Harden SSH (key-only login), firewall with `ufw`, `fail2ban` ([details](docs/security.md))
- [x] Secure remote access with Tailscale, no open ports ([details](docs/remote-access.md))
- [x] Uptime monitoring and phone alerts with Uptime Kuma ([details](docs/monitoring.md))
- [ ] Metrics with Prometheus and Grafana; an off-box check that alerts if the whole server goes down
- [x] Automated, tested backups with restic to USB + Backblaze B2 ([details](docs/backups.md))
- [x] Reverse proxy with HTTPS (Caddy) on a custom domain ([details](docs/https.md))
- [x] Ansible playbook that rebuilds the server from scratch ([details](docs/ansible.md))
- [ ] SSD upgrade (clone HDD to 1 TB SATA SSD)
