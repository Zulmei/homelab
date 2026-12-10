# Backups: restic to a USB stick and Backblaze B2

Every night the server backs up my photos, app data and system config to two places with [restic](https://restic.net): a USB stick plugged into the server, for fast restores, and a Backblaze B2 bucket, as the offsite copy. Restores are tested, not assumed.

Script: [`scripts/restic-backup.sh`](../scripts/restic-backup.sh). Schedule: [`config/systemd/`](../config/systemd/). Why this design: [decision 007](decisions/007-restic-backups.md).

## What gets backed up

| Path | What it is |
|---|---|
| `/DATA/Gallery` | Photo originals (also the Samba Gallery share) |
| `/DATA/AppData/photoprism` | PhotoPrism's SQLite database, sidecars and settings (thumbnail cache excluded, it rebuilds) |
| `/DATA/AppData/uptime-kuma` | Uptime Kuma's database: monitors, alert settings, history |
| `/home/zulmei/homelab` | This repo's working copy on the server, including the untracked `.env` files |
| `/etc` | System config: fstab, SSH, Samba, ufw, netplan, restic itself |

About 700 MB today. Everything outside this list (the OS, Docker images) can be reinstalled.

## 3-2-1

| Copy | Where | Purpose |
|---|---|---|
| 1 | The server's HDD | The live data |
| 2 | 64 GB USB stick at `/mnt/backup` | Fast local restore if the HDD dies or I delete something |
| 3 | Backblaze B2 bucket (private) | Offsite: survives fire, theft, or the stick and server failing together |

Both repositories are encrypted by restic with the same password, so neither the stick nor the bucket is readable without it. The password and the B2 keys live only in `/etc/restic/` (root-only, `chmod 600`) and in my password manager.

## How a night runs

```mermaid
flowchart LR
    T[systemd timer<br/>3 AM Eastern] --> S[stop PhotoPrism<br/>+ Uptime Kuma]
    S --> U[restic backup<br/>to USB stick]
    U --> R[start apps<br/>~11 s downtime]
    R --> C[restic copy<br/>USB -> B2]
    C --> P[forget + prune<br/>both repos]
    P --> K[push up/down<br/>to Uptime Kuma]
    K -. no push in 25 h,<br/>or down .-> PHONE[phone alert]
```

1. **Stop the two apps that hold SQLite databases open**, so their databases are copied in a consistent state, not mid-write.
2. **Back up to the USB stick.** Incremental: only changed data is stored, so this takes about a second.
3. **Start the apps again.** An `EXIT` trap guarantees this even if a step fails. Measured downtime: 11 seconds.
4. **Copy the new snapshot to B2** with `restic copy`, while the apps are running. The B2 copy is the exact same consistent snapshot, it just uploads slowly in the background. If the USB stick is missing, the script falls back to backing up straight to B2 instead.
5. **Retention:** keep 7 daily, 4 weekly and 6 monthly snapshots, then prune.
6. **Sundays:** `restic check` on both repositories.
7. **Report** `up` or `down` (with the reason) to an Uptime Kuma push monitor.

### Alerting

The "Nightly backup" monitor in Uptime Kuma is a **push** monitor with a 25-hour heartbeat interval. The script checks in at the end of every run. Kuma alerts my phone (ntfy) if the script reports `down`, or if it hears nothing for 25 hours, which covers the cases where the script never ran at all: timer disabled, server off, script crashed before reporting.

This was proven on the first real run: a B2 upload failed, and my phone got `FAILED: copy b2` within seconds.

## Restore tests

A backup is only proven once something has been restored from it.

### From the USB stick (2026-12-10)

Restored the entire photo library into a scratch folder and compared it with the live copy, file by file:

```bash
sudo restic -r /mnt/backup/restic --password-file /etc/restic/password \
  restore latest --target /tmp/restore-test --include /DATA/Gallery
# Summary: Restored 44 / 43 files/dirs (674.447 MiB / 674.447 MiB) in 0:12

sudo diff -r /DATA/Gallery /tmp/restore-test/DATA/Gallery && echo IDENTICAL
# IDENTICAL
```

### From Backblaze B2

After the first offsite upload finished, I restored the app data (PhotoPrism and Uptime Kuma databases) from B2 and from the stick, and compared the two. The server's slow Wi-Fi makes a full 700 MB download impractical for a routine test, and this proves the cloud copy decrypts and matches the local one.

```bash
restic -r $B2 snapshots
# 2 snapshots, including a331e280 (nightly, 2026-12-10 20:40)

restic -r $B2  restore latest --target /tmp/b2-test  --include /DATA/AppData
# Summary: Restored 79 / 78 files/dirs (3.921 MiB / 3.921 MiB) in 0:01
restic -r $USB restore latest --target /tmp/usb-test --include /DATA/AppData

diff -r /tmp/usb-test /tmp/b2-test && echo IDENTICAL
# IDENTICAL
```

Copied snapshots get new IDs in the destination repo (`a331e280` in B2 is `adbccc68` on the stick), but same timestamp and same content.

## Restore cheat sheet

```bash
# Shell with B2 credentials loaded (for the B2 repo)
sudo -i
set -a; . /etc/restic/b2.env; set +a
export RESTIC_PASSWORD_FILE=/etc/restic/password
USB=/mnt/backup/restic
B2=s3:https://s3.us-east-005.backblazeb2.com/zulmei-homelab-backup/restic

restic -r $USB snapshots                         # list snapshots
restic -r $USB ls latest /DATA/Gallery           # browse a snapshot
restic -r $USB restore latest --target /tmp/r --include '/DATA/Gallery/some-photo.jpg'
restic -r $USB mount /mnt/restic                 # browse every snapshot as folders (needs fuse)
```

**Disaster recovery (server lost):** install Ubuntu and restic on any machine, put the restic password and B2 keys from the password manager into files, and restore from B2 (or plug in the USB stick and restore from it). Then restore `/etc` files selectively, clone this repo, and start the Compose stacks.

## Setup, from scratch

1. **USB stick:** wipe it (`wipefs -a`), one GPT partition, `mkfs.ext4 -L backup`, and mount it by UUID in `/etc/fstab` at `/mnt/backup` with `nofail` so a missing stick never blocks boot:
   ```
   UUID=<uuid> /mnt/backup ext4 defaults,nofail,x-systemd.device-timeout=10s 0 2
   ```
2. **restic:** `apt install restic`; random password in `/etc/restic/password` (`umask 077; openssl rand -base64 32`); `restic init` on the stick.
3. **Backblaze B2:** private bucket, lifecycle "keep only the last version" (restic deletes old data itself; this stops paying for hidden versions), and an application key scoped to that bucket only with read and write. Keys go in `/etc/restic/b2.env` as `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`, because restic talks to B2 through its S3-compatible API (restic's recommended way).
4. **B2 repository as a twin of the USB one**, so copied data deduplicates:
   ```bash
   restic -r $B2 init --from-repo $USB --from-password-file /etc/restic/password --copy-chunker-params
   ```
5. **Install the job:**
   ```bash
   sudo install -m 755 scripts/restic-backup.sh /usr/local/sbin/restic-backup
   sudo cp config/systemd/restic-backup.{service,timer} /etc/systemd/system/
   sudo systemctl daemon-reload
   sudo systemctl enable --now restic-backup.timer
   ```
   The script is installed as a root-owned copy rather than run from the repo, so the root job never executes a file my normal user can edit.
6. **Uptime Kuma push monitor** (heartbeat 90000 s, retries 0), its push URL saved in `/etc/restic/kuma-push-url` (`chmod 600`).

## Useful commands

```bash
systemctl list-timers restic-backup.timer          # next run (server clock is UTC)
sudo systemctl start --no-block restic-backup      # run now
sudo journalctl -u restic-backup -f                # watch it
```
