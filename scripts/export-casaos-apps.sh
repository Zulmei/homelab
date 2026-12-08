#!/usr/bin/env bash
# Copy the compose files CasaOS generated for each installed app into ./casaos-export/
# so they can be reviewed and moved into compose/<app>/.
# Lines that look like secrets are replaced with placeholders, but ALWAYS review before committing.
set -euo pipefail

SRC=/var/lib/casaos/apps
OUT=${1:-./casaos-export}
mkdir -p "$OUT"

for dir in "$SRC"/*/; do
  app=$(basename "$dir")
  file="$dir/docker-compose.yml"
  [[ -f "$file" ]] || continue
  mkdir -p "$OUT/$app"
  sudo cat "$file" \
    | sed -E 's/((PASSWORD|PASS|SECRET|TOKEN|KEY)[A-Z_]*[:=][[:space:]]*).*/\1<REDACTED>/I' \
    > "$OUT/$app/docker-compose.yml"
  echo "exported $app"
done

echo "Review $OUT for anything personal before committing."
