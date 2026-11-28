# Decisions

One entry per architecture choice. Newest on top.

## Template
### YYYY-MM-DD: <decision>
- **Decision:**
- **Why:**
- **Alternatives considered:**

## 2026-11-28: Base stack from project-starter
- **Decision:** Python/FastAPI, Postgres (Supabase), Docker, Caddy, droplet for tier 1, AWS for tier 2.
- **Why:** One portable Docker image + plain Postgres lets non-critical apps start cheap and move to AWS without rewrites.
- **Alternatives considered:** Serverless (more lock-in), Supabase-only backend (harder to move).
