from fastapi import FastAPI

from app.config import get_settings

settings = get_settings()

app = FastAPI(
    title="app",
    # Hide interactive API docs in production
    docs_url=None if settings.is_production else "/docs",
    redoc_url=None,
    openapi_url=None if settings.is_production else "/openapi.json",
)


@app.get("/health")
def health() -> dict[str, str]:
    """Used by Docker HEALTHCHECK and load balancers. Never return secrets or internals here."""
    return {"status": "ok"}
