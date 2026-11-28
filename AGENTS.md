# AGENTS.md: rules for every AI working in this repo

Claude, ChatGPT/Codex, Gemini and any other agent: read this file and `docs/STATUS.md`
before you start. Update `docs/STATUS.md` before you finish.

## Project
<!-- EDIT PER PROJECT -->
- Name:
- What it does (1–2 sentences):
- Users:
- **Tier:** 1 (droplet, non-critical) / 2 (AWS, critical). See "Deployment tiers".
- Personal data stored: yes / no. What:

## How to work
- Big change: write a short plan first and wait for approval. Small fix: just do it.
- Ask before: deleting data, running migrations on production, touching the droplet/AWS,
  pushing to `main`, adding a dependency (say why it's needed).
- When done: say what changed and how to test it, then update `docs/STATUS.md`.
- Record any architecture choice in `docs/DECISIONS.md` (what, why, alternatives).

## Commands
- Install:        `uv sync`
- Run locally:    `uv run uvicorn app.main:app --reload`
- Unit tests:     `uv run pytest`
- Lint + format:  `uv run ruff check . && uv run ruff format .`
- Security scans: `uv run bandit -r app -q && uv run pip-audit`
- Pre-commit:     `uv run pre-commit run --all-files`
- Containers:     `docker compose up --build`
- New migration:  `supabase migration new <name>`

## Stack and language choice
| Job | Use |
|---|---|
| APIs, data, AI, scripts, background jobs | Python 3.13 + FastAPI |
| Web UI people use | TypeScript + React (Next.js) |
| Mobile | React Native (Expo) |
| Real-time / many connections / high-volume workers | Go |
| Internal tool for a few people | Python alone is fine (e.g. Streamlit) |
Do not switch languages without explaining why with specifics (load, latency, memory).

## Security (non-negotiable)
- No secrets in code, logs, commits, images or error messages. Use `.env` locally, env vars in prod.
- `.env` is never committed. Keep `.env.example` current with fake values.
- Validate all input on the server. Parameterized SQL only.
- Least privilege for every key, user and service.
- Pin dependencies and commit `uv.lock`. Pin GitHub Actions by commit SHA.
- Never log personal data (names, emails, locations/routes) in plain text.

## Database: always PostgreSQL
- Postgres everywhere (Supabase on tier 1, RDS on tier 2) so we can move with `pg_dump`.
- Schema changes only through plain-SQL migrations in `supabase/migrations/`.
- Supabase: Row Level Security ON for every table, with explicit policies.
  `anon` key in client code only; `service_role` key on the server only, never shipped to a client.
- Avoid lock-in: Supabase Auth, Storage, Realtime and Edge Functions don't move to AWS.
  Keep auth behind `app/auth.py`, and keep file storage behind `app/storage.py` (S3 API).

## Docker
- Multi-stage, slim, pinned base images. Run as non-root. HEALTHCHECK included.
- No secrets in images. `.dockerignore` excludes `.env`, `.git`, tests, caches.
- Publish ports to `127.0.0.1` only. Docker bypasses UFW, so `8000:8000` is open to the internet.
- **Mac (Apple Silicon) note:** servers are x86. Build with `--platform linux/amd64`,
  or let CI build the image (preferred).

## Deployment tiers
- **Tier 1 (non-critical):** DigitalOcean droplet + Docker Compose + Caddy + Supabase.
- **Tier 2 (critical):** AWS ECS Fargate + RDS Postgres + Secrets Manager + Terraform.
- Tier 2 if any of these apply: payments, health or sensitive personal data, paying customers,
  uptime promises, downtime costs real money.
- Same Docker image runs in both, configured by env vars only. CI builds it once and pushes to GHCR.

## Droplet baseline
SSH keys only; root and password login disabled; non-root deploy user; UFW allows 22/80/443 only;
fail2ban; unattended-upgrades; HTTPS via Caddy; droplet backups + Supabase backups on.

## Testing
- Unit: pytest (Python) / Vitest (TS) / `go test`. Required for anything touching auth, money or user data.
- Integration: pytest + Testcontainers (throwaway Postgres).
- End-to-end: Playwright.
- Every PR (CI): ruff, pytest, bandit, pip-audit, gitleaks, Trivy image scan, Claude review.
- After deploy and weekly: ZAP baseline scan (`.github/workflows/zap-scan.yml`), point it at staging when possible.
  Also check: `nmap` shows only 22/80/443; Supabase Security Advisor is clean.
- Tier 2 before launch: manual pen test, including "can user A see user B's data by changing an ID?"
- Only scan servers we own.
