# project-starter

Template for every new project: Python/FastAPI, Postgres (Supabase), Docker, Caddy,
DigitalOcean droplet (tier 1) or AWS (tier 2), with security and testing built in.
Shared AI rules live in `AGENTS.md` (Claude, ChatGPT/Codex and Gemini all read it).

## Start a new project (Mac)
```bash
gh repo create my-app --template marbina/project-starter --private --clone
cd my-app
cp .env.example .env              # fill in real values
uv sync                           # install
uv run pre-commit install         # secret + lint checks on every commit
code .                            # open in VS Code, then open the Claude Code tab
```
Then:
1. Fill in the **Project** section of `AGENTS.md` (name, tier, personal data).
2. Ask Claude: *"Read AGENTS.md and docs/STATUS.md, then plan the first feature."* (use Plan mode)
3. Delete or rename the example migration in `supabase/migrations/`.

## What's included
| Area | Files |
|---|---|
| AI rules + handoff | `AGENTS.md`, `CLAUDE.md`, `.claude/settings.json`, `docs/STATUS.md`, `docs/DECISIONS.md` |
| App | `app/main.py`, `app/config.py` (env vars), `app/auth.py` (swappable auth), `app/storage.py` (S3 API) |
| Database | `supabase/migrations/` (plain SQL, RLS pattern) |
| Deploy | `Dockerfile` (non-root, x86), `docker-compose.yml` (localhost-bound), `Caddyfile` (HTTPS + headers) |
| Checks on commit | `.pre-commit-config.yaml`: gitleaks, ruff, bandit |
| Checks on PR | `.github/workflows/ci.yml`: tests, bandit, pip-audit, gitleaks, Trivy, image → GHCR |
| AI review | `.github/workflows/claude-review.yml` (needs a key, see file) |
| After deploy | `.github/workflows/zap-scan.yml` (set `SCAN_TARGET_URL` repo variable) |

## One-time repo setup on GitHub
- Settings → General → tick **Template repository** (on `project-starter` itself).
- For Claude PR reviews: in Claude Code run `/install-github-app`.
- For ZAP: add repo variable `SCAN_TARGET_URL`.

## Deploy to the droplet (tier 1)
```bash
# on the droplet, in the project folder with .env, docker-compose.yml and Caddyfile:
echo $GHCR_TOKEN | docker login ghcr.io -u marbina --password-stdin
IMAGE=ghcr.io/marbina/my-app:main docker compose pull && docker compose up -d
```
