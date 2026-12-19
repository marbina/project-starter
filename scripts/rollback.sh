#!/usr/bin/env bash
# Put the most recent previous container back as the live one.
#   scripts/rollback.sh          roll back to the newest backup
#   scripts/rollback.sh --list   show the backups and what is live
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
# shellcheck disable=SC1091
source deploy.conf

if [ "${1:-}" = "--list" ]; then
  ssh -o BatchMode=yes "$SSH_HOST" "docker ps -a --filter 'name=^$APP_NAME' --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}'; echo; echo live-release: \$(cat '$REMOTE_DIR/live-release' 2>/dev/null)"
  exit 0
fi

read -r -p "Roll $APP_NAME back to its previous container? Type yes: " ok
[ "$ok" = "yes" ] || { echo "Cancelled."; exit 1; }

ssh -o BatchMode=yes "$SSH_HOST" bash -s -- "$APP_NAME" "$REMOTE_DIR" "$LIVE_PORT" "$HEALTH_PATH" <<'REMOTE'
set -euo pipefail
APP=$1 DIR=$2 LPORT=$3 HPATH=$4
BACKUP=$(docker ps -a --filter "name=^$APP-previous-" --format '{{.Names}}' | sort -r | head -1)
[ -n "$BACKUP" ] || { echo "No backup container found."; exit 1; }
docker stop "$APP" >/dev/null 2>&1 || true
docker rename "$APP" "$APP-rolled-back-$(date +%s)" 2>/dev/null || true
docker rename "$BACKUP" "$APP"
docker start "$APP" >/dev/null
for _ in $(seq 1 60); do curl -fs -o /dev/null "http://127.0.0.1:$LPORT$HPATH" && break; sleep 1; done
curl -fs -o /dev/null "http://127.0.0.1:$LPORT$HPATH" && echo "Rolled back. Live container: $(docker inspect -f '{{.Config.Image}}' "$APP")" || { echo "Rolled back, but the health check is failing. Check: docker logs $APP"; exit 1; }
IMG=$(docker inspect -f '{{.Config.Image}}' "$APP"); echo "${IMG#*:}" > "$DIR/live-release"
REMOTE
