#!/usr/bin/env bash
# Nightly backup for homeserver, run by restic-backup.timer.
#
#   1. Stop the apps that keep SQLite databases open (PhotoPrism, Uptime Kuma),
#      so the databases are copied in a consistent state.
#   2. Back up to two restic repositories: a USB stick (fast restores) and
#      Backblaze B2 (offsite copy). One failing does not stop the other.
#   3. Start the apps again (also on any error, via the EXIT trap).
#   4. Apply the retention policy and prune old data.
#   5. Sundays: verify each repository's integrity with `restic check`.
#   6. Report up or down to an Uptime Kuma push monitor, which alerts the phone
#      if a night's report is missing or says down.
#
# Installed to /usr/local/sbin/restic-backup (root-owned copy, so the job never
# runs a file a normal user can edit). Secrets live only on the server:
#   /etc/restic/password        restic repository password (chmod 600)
#   /etc/restic/b2.env          AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY for the B2 key (chmod 600)
#   /etc/restic/kuma-push-url   optional, Uptime Kuma push URL (chmod 600)
set -uo pipefail

PASSWORD_FILE=/etc/restic/password
B2_ENV=/etc/restic/b2.env
KUMA_PUSH_FILE=/etc/restic/kuma-push-url

LOCAL_MOUNT=/mnt/backup
LOCAL_REPO=$LOCAL_MOUNT/restic
B2_REPO=s3:https://s3.us-east-005.backblazeb2.com/zulmei-homelab-backup/restic

BACKUP_PATHS=(
  /DATA/Gallery                 # photo originals (also the Samba Gallery share)
  /DATA/AppData/photoprism      # PhotoPrism SQLite database, sidecars, settings
  /DATA/AppData/uptime-kuma     # Uptime Kuma database and settings
  /home/zulmei/homelab          # this repo, including the untracked .env files
  /etc                          # system config: fstab, ssh, samba, ufw, netplan, restic
)
EXCLUDES=(
  --exclude /DATA/AppData/photoprism/photoprism/storage/cache   # thumbnails, rebuilt automatically
  --exclude-caches
)
RETENTION=(--keep-daily 7 --keep-weekly 4 --keep-monthly 6)
CONTAINERS=(photoprism uptime-kuma)

export RESTIC_PASSWORD_FILE=$PASSWORD_FILE
export RESTIC_CACHE_DIR=${RESTIC_CACHE_DIR:-/var/cache/restic}
set -a; . "$B2_ENV"; set +a

log() { echo "[$(date '+%F %T')] $*"; }
failures=()
stopped=()

start_containers() {
  for c in "${stopped[@]}"; do
    log "starting $c"
    docker start "$c" >/dev/null || failures+=("start $c")
  done
  stopped=()
}
trap start_containers EXIT

# 1. Stop apps (only the ones that are running, so we restart exactly those)
for c in "${CONTAINERS[@]}"; do
  if [ "$(docker inspect -f '{{.State.Running}}' "$c" 2>/dev/null)" = "true" ]; then
    log "stopping $c"
    docker stop "$c" >/dev/null && stopped+=("$c")
  fi
done

# 2. Back up to each repository
repos=()
if mountpoint -q "$LOCAL_MOUNT"; then
  repos+=("$LOCAL_REPO")
else
  log "ERROR: $LOCAL_MOUNT is not mounted, skipping the USB backup"
  failures+=("usb not mounted")
fi
repos+=("$B2_REPO")

ok_repos=()
for repo in "${repos[@]}"; do
  log "backup -> $repo"
  if restic -r "$repo" backup --tag nightly "${EXCLUDES[@]}" "${BACKUP_PATHS[@]}"; then
    ok_repos+=("$repo")
  else
    failures+=("backup $repo")
  fi
done

# 3. Apps back up as soon as the snapshots are taken
start_containers

# 4. Retention, 5. weekly integrity check
for repo in "${ok_repos[@]}"; do
  log "forget/prune -> $repo"
  restic -r "$repo" forget --tag nightly --prune "${RETENTION[@]}" || failures+=("prune $repo")
  if [ "$(date +%u)" = 7 ]; then
    log "check -> $repo"
    restic -r "$repo" check || failures+=("check $repo")
  fi
done

# 6. Report
if [ ${#failures[@]} -eq 0 ]; then
  status=up; msg="OK"
else
  status=down; msg="FAILED: ${failures[*]}"
fi
log "result: $status $msg"
if [ -s "$KUMA_PUSH_FILE" ]; then
  url=$(head -n1 "$KUMA_PUSH_FILE")
  url=${url%%\?*}   # keep only the base push URL, we add our own status/msg
  # Uptime Kuma was just restarted, so retry for up to ~2 minutes while it boots.
  curl -fsS -o /dev/null --retry 12 --retry-delay 10 --retry-all-errors \
    -G "$url" --data-urlencode "status=$status" --data-urlencode "msg=$msg" \
    || log "WARNING: could not reach Uptime Kuma push URL"
fi

[ "$status" = up ]
