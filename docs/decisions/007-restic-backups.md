# 007: restic to a USB stick and Backblaze B2, apps stopped only for the local snapshot

**Status:** accepted

## Context

My photos existed on one 2012 laptop hard drive. A dead drive, an accidental delete, or ransomware would have lost them. I wanted automated, encrypted, versioned backups following 3-2-1, with restores actually tested, for little or no money. Constraints: about 700 MB of data today and growing, PhotoPrism and Uptime Kuma keep SQLite databases open, and (discovered during setup) the server's Wi-Fi uploads at only ~1 Mbit/s.

## Decision

- **restic** for both repositories: incremental, deduplicated, encrypted, with snapshots and a retention policy built in.
- **Local copy on a USB stick** (fast restores) and **offsite copy on Backblaze B2** (first 10 GB free).
- **Stop PhotoPrism and Uptime Kuma during the local backup only**, then `restic copy` the same snapshot to B2 with the apps running. The B2 repo shares the USB repo's chunker parameters so copies deduplicate.
- **systemd timer**, not cron: `Persistent=true` catches up after the server was off, and output lands in the journal.
- **Uptime Kuma push monitor** as a dead man's switch for the job.
- **Retention:** 7 daily, 4 weekly, 6 monthly; weekly `restic check`.

## Alternatives considered

- **Backing up straight to both repos with the apps stopped (my first version).** Simple, but the first B2 upload took over an hour on the slow Wi-Fi, and PhotoPrism was down the whole time. Measured downtime with the copy approach: 11 seconds.
- **Backing up to B2 with the apps running.** No downtime, but SQLite files copied mid-write may not open after a restore.
- **Borg:** similar features, but it needs a Borg server or a third-party service on the far end. restic writes straight to S3-compatible storage.
- **rsync / rclone sync:** a mirror, not a backup. A deleted or corrupted file is faithfully deleted or corrupted on the copy too, and there is no encryption or history.
- **The Windows PC over the network:** free, but it must be on at 3 AM, and it's in the same house.
- **USB stick only:** free and fast, but a fire or theft takes the stick with the server.

## Consequences

- Photos now exist in three places, two of them encrypted, one of them offsite.
- PhotoPrism and Uptime Kuma are offline for about 10 seconds a night at 3 AM.
- A failed or missed backup reaches my phone.
- Restores are tested: the full photo library was restored from the stick and matched byte for byte.
- **Losing the restic password means losing the backups.** It is stored in my password manager, separately from the server.
- The USB stick sits next to the server, so it is not protection against theft or fire on its own; that is B2's job.
- The slow Wi-Fi (weak 2.4 GHz signal on the laptop's Atheros card) makes B2 uploads slow. An Ethernet cable to the mesh would fix it.
