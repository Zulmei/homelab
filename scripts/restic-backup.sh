#!/usr/bin/env bash
# Nightly backup for homeserver, run by restic-backup.timer.
#
#   1. Stop the apps that keep SQLite databases open (PhotoPrism, Uptime Kuma),
#      so the databases are copied in a consistent state.
#   2. Back up to the USB stick (fast, so the apps are down for under a minute).
#   3. Start the apps again (also on any error, via the EXIT trap).
#   4. Copy the new snapshot from the USB repo to Backblaze B2 (offsite). The
#      home upload is slow (~1 Mbit/s), so this runs while the apps are back up,
#      and the B2 copy is still the same consistent snapshot.
#      The B2 repo was created with --copy-chunker-params so copied data dedups.
#      If the USB stick is missing, fall back to backing up straight to B2
#      with the apps still stopped.
#   5. Apply the retention policy and prune old data.
#   6. Sundays: verify each repository's integrity with `restic check`.
#   7. Report up or down to an Uptime Kuma push monitor, which alerts the phone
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
# The server's Wi-Fi uploads at ~1 Mbit/s. With restic's default 5 parallel
# uploads, each 16 MB pack crawled for ~10 minutes and B2 eventually failed a
# PUT ("incident id"). Two connections keep each upload short.
B2_OPTS=(-o s3.connections=2)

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

# 2. Back up to the USB stick (or straight to B2 if the stick is missing)
ok_repos=()
usb_ok=false
if mountpoint -q "$LOCAL_MOUNT"; then
  log "backup -> $LOCAL_REPO"
  if restic -r "$LOCAL_REPO" backup --tag nightly "${EXCLUDES[@]}" "${BACKUP_PATHS[@]}"; then
    ok_repos+=("$LOCAL_REPO"); usb_ok=true
  else
    failures+=("backup usb")
  fi
else
  log "ERROR: $LOCAL_MOUNT is not mounted, skipping the USB backup"
  failures+=("usb not mounted")
fi

if ! $usb_ok; then
  log "fallback: backup -> $B2_REPO"
  if restic -r "$B2_REPO" "${B2_OPTS[@]}" backup --tag nightly "${EXCLUDES[@]}" "${BACKUP_PATHS[@]}"; then
    ok_repos+=("$B2_REPO")
  else
    failures+=("backup b2")
  fi
fi

# 3. Apps back up as soon as the snapshot is taken
start_containers

# 4. Offsite copy: send any snapshots B2 does not have yet
if $usb_ok; then
  log "copy $LOCAL_REPO -> $B2_REPO"
  if restic -r "$B2_REPO" "${B2_OPTS[@]}" copy --from-repo "$LOCAL_REPO" --from-password-file "$PASSWORD_FILE"; then
    ok_repos+=("$B2_REPO")
  else
    failures+=("copy b2")
  fi
fi

# 5. Retention, 6. weekly integrity check
for repo in "${ok_repos[@]}"; do
  opts=(); [ "$repo" = "$B2_REPO" ] && opts=("${B2_OPTS[@]}")
  log "forget/prune -> $repo"
  restic -r "$repo" "${opts[@]}" forget --prune "${RETENTION[@]}" || failures+=("prune $repo")
  if [ "$(date +%u)" = 7 ]; then
    log "check -> $repo"
    restic -r "$repo" "${opts[@]}" check || failures+=("check $repo")
  fi
done

# 7. Report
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
