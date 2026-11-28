"""The ONLY place the app knows how users are authenticated.

Tier 1 uses Supabase Auth. If the project moves to AWS (tier 2) and auth changes,
only this file should need rewriting. Routes depend on `current_user`, never on Supabase directly.
"""

from dataclasses import dataclass

from fastapi import Header, HTTPException, status


@dataclass(frozen=True)
class User:
    id: str
    email: str | None = None


def current_user(authorization: str | None = Header(default=None)) -> User:
    """FastAPI dependency: verify the bearer token and return the user.

    TODO per project: verify the Supabase JWT (signature, expiry, audience)
    with the project's JWKS before trusting any claim. Until then, reject everything.
    """
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Missing bearer token")
    raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Token verification not configured yet")
