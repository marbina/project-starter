from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_health_ok():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_auth_rejects_missing_token():
    from fastapi import Depends

    from app.auth import User, current_user

    @app.get("/_test_protected")
    def protected(user: User = Depends(current_user)):  # noqa: B008
        return {"id": user.id}

    assert client.get("/_test_protected").status_code == 401
