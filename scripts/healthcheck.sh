#!/usr/bin/env bash
# Quick health summary for the server. Run over SSH: ./healthcheck.sh
set -uo pipefail

echo "== $(hostname) at $(date '+%F %T') =="
echo "Uptime: $(uptime -p)"
echo
echo "== Memory =="
free -h
echo
echo "== Disk =="
df -h -x tmpfs -x devtmpfs -x overlay
echo
echo "== Services =="
for svc in ssh smbd docker; do
  printf '%-8s %s\n' "$svc" "$(systemctl is-active "$svc")"
done
echo
echo "== Containers =="
docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}' 2>/dev/null || echo "docker not reachable (try sudo)"
echo
echo "== Battery (acts as UPS) =="
cat /sys/class/power_supply/BAT*/capacity 2>/dev/null | sed 's/$/%/' || echo "no battery info"
