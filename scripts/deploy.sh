#!/usr/bin/env bash
# Generic deploy: run on your Mac from the project folder.
#   scripts/deploy.sh                       deploy origin/main
#   scripts/deploy.sh --migrations-applied  confirm you already ran new migrations in Supabase
#   scripts/deploy.sh --yes                 skip the confirmation prompt
#
# Steps: checks → git archive of origin/main → upload → build image on the server →
# trial copy on CANDIDATE_PORT → health check → swap to LIVE_PORT → health check
# (automatic rollback if it fails) → smoke test → print rollback commands.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
[ -f deploy.conf ] || { echo "deploy.conf not found. Copy deploy.conf.example and fill it in."; exit 1; }
# shellcheck disable=SC1091
source deploy.conf

MIGRATIONS_APPLIED=0; ASSUME_YES=0
for arg in "$@"; do
  case "$arg" in
    --migrations-applied) MIGRATIONS_APPLIED=1 ;;
    --yes) ASSUME_YES=1 ;;
    *) echo "Unknown option: $arg"; exit 1 ;;
  esac
done

say() { printf '\n== %s\n' "$*"; }

# 1. What are we deploying? Always origin/main, never local uncommitted work.
say "Checking git"
git fetch -q origin main
SHA=$(git rev-parse origin/main)
SHORT=${SHA:0:7}
echo "Deploying origin/main at $SHORT: $(git log -1 --format=%s "$SHA")"

# 2. CI must be green for that commit (skipped if gh is not installed).
if command -v gh >/dev/null 2>&1; then
  CI=$(gh run list --commit "$SHA" --json status,conclusion -q '[.[]|select(.status=="completed")|.conclusion]|unique|join(",")' 2>/dev/null || true)
  PENDING=$(gh run list --commit "$SHA" --json status -q '[.[]|select(.status!="completed")]|length' 2>/dev/null || echo 0)
  if [ "$PENDING" != "0" ]; then echo "CI is still running for $SHORT. Wait for it to finish."; exit 1; fi
  if [ -n "$CI" ] && [ "$CI" != "success" ]; then echo "CI for $SHORT is not green ($CI). Not deploying."; exit 1; fi
  echo "CI: ${CI:-no runs found}"
fi

# 3. Migrations: refuse if migration files changed since the live release, unless confirmed.
LIVE_SHA=$(ssh -o BatchMode=yes "$SSH_HOST" "cat '$REMOTE_DIR/live-release' 2>/dev/null || true")
if [ -n "${MIGRATIONS_DIR:-}" ] && [ -d "$MIGRATIONS_DIR" ]; then
  if [ -n "$LIVE_SHA" ] && git cat-file -e "$LIVE_SHA" 2>/dev/null; then
    CHANGED=$(git diff --name-only "$LIVE_SHA" "$SHA" -- "$MIGRATIONS_DIR" || true)
  else
    CHANGED=$(git ls-tree -r --name-only "$SHA" -- "$MIGRATIONS_DIR" || true)
  fi
  if [ -n "$CHANGED" ] && [ "$MIGRATIONS_APPLIED" != 1 ]; then
    echo "Migration files changed since the live release:"; echo "$CHANGED" | sed 's/^/  /'
    echo "Run them in the Supabase SQL Editor first, then rerun with --migrations-applied."
    exit 1
  fi
fi

echo "Live now: ${LIVE_SHA:0:7}  →  new: $SHORT"
if [ "$ASSUME_YES" != 1 ]; then
  read -r -p "Deploy $SHORT to $SSH_HOST ($APP_NAME)? Type yes: " ok
  [ "$ok" = "yes" ] || { echo "Cancelled."; exit 1; }
fi

# 4. Package exactly what is in git (no stray local files, no .env).
say "Packaging and uploading"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
git archive --format=tar.gz -o "$TMP/release.tar.gz" "$SHA"
ssh -o BatchMode=yes "$SSH_HOST" "mkdir -p '$REMOTE_DIR/releases'"
scp -q "$TMP/release.tar.gz" "$SSH_HOST:$REMOTE_DIR/releases/$SHA.tar.gz"

# 5. Build, trial, swap, verify: all on the server.
say "Building and swapping on the server"
ssh -o BatchMode=yes "$SSH_HOST" bash -s -- \
  "$APP_NAME" "$REMOTE_DIR" "$ENV_FILE" "$SHA" "$CONTAINER_PORT" "$LIVE_PORT" "$CANDIDATE_PORT" \
  "$HEALTH_PATH" "$HEALTH_TIMEOUT" "$KEEP_BACKUPS" "${DATA_DIR:-}" "${DATA_MOUNT:-/data}" "${DATA_UID:-1000}" <<'REMOTE'
set -euo pipefail
APP=$1 DIR=$2 ENVF=$3 SHA=$4 CPORT=$5 LPORT=$6 TPORT=$7 HPATH=$8 HTIME=$9 KEEP=${10}
DATA=${11} DMOUNT=${12} DUID=${13}
REL="$DIR/releases/$SHA"; IMG="$APP:$SHA"
[ -f "$ENVF" ] || { echo "Env file $ENVF is missing on the server."; exit 1; }
VOL=()
if [ -n "$DATA" ]; then
  mkdir -p "$DATA"; chown "$DUID:$DUID" "$DATA" 2>/dev/null || true
  VOL=(-v "$DATA:$DMOUNT")
fi

rm -rf "$REL"; mkdir -p "$REL"; tar -xzf "$REL.tar.gz" -C "$REL"
docker build -q -t "$IMG" "$REL" >/dev/null && echo "Built $IMG"

wait_healthy() { # port seconds
  for _ in $(seq 1 "$2"); do
    curl -fs -o /dev/null "http://127.0.0.1:$1$HPATH" && return 0; sleep 1
  done; return 1
}
run_app() { # name port
  docker run -d --name "$1" --restart unless-stopped --env-file "$ENVF" \
    -p "127.0.0.1:$2:$CPORT" --read-only --tmpfs /tmp --security-opt no-new-privileges:true \
    ${VOL[@]+"${VOL[@]}"} "$IMG" >/dev/null
}

# Trial copy beside the live one.
docker rm -f "$APP-candidate" >/dev/null 2>&1 || true
run_app "$APP-candidate" "$TPORT"
if ! wait_healthy "$TPORT" "$HTIME"; then
  echo "Trial copy failed its health check. Live site untouched. Last log lines:"
  docker logs --tail 30 "$APP-candidate" 2>&1 || true
  docker rm -f "$APP-candidate" >/dev/null; exit 1
fi
echo "Trial copy healthy."
docker rm -f "$APP-candidate" >/dev/null

# Swap: keep the old live container as a backup.
BACKUP=""
if docker inspect "$APP" >/dev/null 2>&1; then
  BACKUP="$APP-previous-$(date +%s)"
  docker stop "$APP" >/dev/null; docker rename "$APP" "$BACKUP"
fi
run_app "$APP" "$LPORT"
if ! wait_healthy "$LPORT" "$HTIME"; then
  echo "New live container failed. Restoring the previous one."
  docker logs --tail 30 "$APP" 2>&1 || true
  docker rm -f "$APP" >/dev/null
  if [ -n "$BACKUP" ]; then docker rename "$BACKUP" "$APP"; docker start "$APP" >/dev/null; fi
  exit 1
fi
PREV=$(cat "$DIR/live-release" 2>/dev/null || true)
echo "$SHA" > "$DIR/live-release"
echo "Live: $SHA"

# Keep only the newest backups; remove old release folders and unused images.
docker ps -a --filter "name=^$APP-previous-" --format '{{.Names}}' | sort -r | tail -n +"$((KEEP+1))" | xargs -r docker rm >/dev/null
ls -1dt "$DIR"/releases/*/ 2>/dev/null | tail -n +"$((KEEP+2))" | xargs -r rm -rf
rm -f "$REL.tar.gz"
docker image prune -f >/dev/null

echo "BACKUP=$BACKUP"
echo "PREV=$PREV"
REMOTE

# 6. Smoke test from the outside.
say "Smoke test"
if [ -n "${PUBLIC_URL:-}" ]; then
  code=$(curl -s -o /dev/null -w '%{http_code}' "$PUBLIC_URL$HEALTH_PATH" || true)
  home=$(curl -s -o /dev/null -w '%{http_code}' "$PUBLIC_URL/" || true)
  echo "$PUBLIC_URL$HEALTH_PATH → $code   $PUBLIC_URL/ → $home"
  [ "$code" = "200" ] || echo "WARNING: health check through the public address did not return 200."
fi

say "Done: $APP_NAME is live at $SHORT"
cat <<EOF
Rollback (puts the previous container back):
  scripts/rollback.sh
Record in docs/STATUS.md: version, commit $SHORT, $(date -u '+%Y-%m-%d %H:%M UTC'), checks, rollback.
EOF
