# Deploying

Same routine for every project. Settings live in `deploy.conf` (no secrets).

## Every deploy
1. Merge the pull request; wait for CI to be green on `main`.
2. If the release has new migrations: run them in the Supabase SQL Editor (check a backup exists first) and confirm the checks say `true`.
3. From the project folder on your Mac:
   ```bash
   scripts/deploy.sh                       # or: scripts/deploy.sh --migrations-applied
   ```
   It deploys `origin/main` (never local changes) and refuses if CI isn't green or migrations changed without `--migrations-applied`.
4. Check the site yourself on desktop and phone.
5. Record the deploy in `docs/STATUS.md` (the script prints what to write).

If anything looks wrong: `scripts/rollback.sh` (or `scripts/rollback.sh --list` to see backups).

## What the script does
git archive of `origin/main` → upload → build the image on the server → start a trial copy on `CANDIDATE_PORT` → health check → swap to `LIVE_PORT`, keeping the old container as a backup → health check (automatic rollback if it fails) → smoke test → keeps the newest `KEEP_BACKUPS` backups and cleans up the rest.

## First-time setup (once per project)
1. Pick unused ports for `LIVE_PORT` and `CANDIDATE_PORT` (check with `ssh <host> 'ss -ltn'`), fill in `deploy.conf`.
2. On the server, create the folder and env file (copy values from `.env.example`, real secrets only here):
   ```bash
   ssh <host> 'mkdir -p /opt/<app>/releases && touch /opt/<app>/<app>.env && chmod 600 /opt/<app>/<app>.env'
   ```
   Fill in the env file on the server (e.g. with `nano`); never paste secrets into a chat.
3. Add the DNS A record for the app's domain pointing to the server.
4. Nginx: copy `deploy/nginx-site.conf.template`, fill in domain and `LIVE_PORT`, enable it, `nginx -t`, reload, then `certbot --nginx -d <domain>` for HTTPS.
5. First deploy: `scripts/deploy.sh`.

## Uploaded files (DATA_DIR)
Containers are replaced on every deploy and run read-only, so files the app saves must live in a folder on the server:
set `DATA_DIR` (e.g. `/opt/<app>/data`) and `DATA_MOUNT` (e.g. `/data`) in deploy.conf, and have the app save files under `DATA_MOUNT`.
The folder survives deploys and rollbacks. It is NOT a backup: turn on DigitalOcean droplet backups, and keep the storage
code in one module so it can move to S3-style storage later without touching the rest of the app.

## Requirements
- The project has a `Dockerfile` whose app listens on `CONTAINER_PORT` and answers `HEALTH_PATH` with 200.
- The app works with a read-only file system (writes only to `/tmp`).
- Mac: `git`, `ssh`, `curl`, and optionally `gh` (for the CI check). Server: Docker, curl, Nginx.
