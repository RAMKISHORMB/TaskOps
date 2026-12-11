import os
import tempfile
from pathlib import Path

with tempfile.NamedTemporaryFile(suffix=".db", delete=False) as _tmp:
    _DB_PATH = _tmp.name
os.environ["DATABASE_URL"] = f"sqlite:///{_DB_PATH}"
os.environ["JWT_SECRET"] = "pytest-ephemeral-secret-at-least-32-chars"

from fastapi.testclient import TestClient

from app.db import Base, engine
from app.main import app


def setup_module() -> None:
    Base.metadata.create_all(bind=engine)


def teardown_module() -> None:
    engine.dispose()
    Path(_DB_PATH).unlink(missing_ok=True)


def test_health_and_readiness() -> None:
    with TestClient(app) as client:
        r1 = client.get("/api/health")
        assert r1.status_code == 200
        assert r1.json()["status"] == "ok"

        r2 = client.get("/api/ready")
        assert r2.status_code == 200
        assert r2.json()["database"] == "connected"


def test_auth_and_task_crud_lifecycle() -> None:
    with TestClient(app) as client:
        assert client.get("/api/tasks").status_code == 401
        assert client.get("/api/tasks", headers={"Authorization": "Bearer invalid.jwt.token"}).status_code == 401

        reg = client.post("/api/auth/register", json={"email": "alice@example.com", "password": "strongpassword123"})
        assert reg.status_code == 201
        token_a = reg.json()["access_token"]
        headers_a = {"Authorization": f"Bearer {token_a}"}

        login = client.post("/api/auth/login", json={"email": "alice@example.com", "password": "strongpassword123"})
        assert login.status_code == 200
        assert "access_token" in login.json()

        assert client.post(
            "/api/auth/register",
            json={"email": "alice@example.com", "password": "strongpassword123"},
        ).status_code == 409
        assert client.post(
            "/api/auth/login",
            json={"email": "alice@example.com", "password": "wrongpassword"},
        ).status_code == 401

        created = client.post(
            "/api/tasks",
            json={"title": "Configure Nginx proxy", "priority": "high"},
            headers=headers_a,
        )
        assert created.status_code == 201
        tid = created.json()["id"]

        patched = client.patch(f"/api/tasks/{tid}", json={"done": True}, headers=headers_a)
        assert patched.status_code == 200
        assert patched.json()["done"] is True

        listed = client.get("/api/tasks", headers=headers_a)
        assert len(listed.json()) == 1

        reg_b = client.post("/api/auth/register", json={"email": "bob@example.com", "password": "strongpassword123"})
        headers_b = {"Authorization": f"Bearer {reg_b.json()['access_token']}"}
        assert client.patch(f"/api/tasks/{tid}", json={"done": False}, headers=headers_b).status_code == 404

        assert client.delete(f"/api/tasks/{tid}", headers=headers_a).status_code == 204
        assert client.delete(f"/api/tasks/{tid}", headers=headers_a).status_code == 404


def test_validation_and_cors() -> None:
    with TestClient(app) as client:
        short_pw = client.post("/api/auth/register", json={"email": "bad@example.com", "password": "123"})
        assert short_pw.status_code == 422

        reg = client.post("/api/auth/register", json={"email": "val@example.com", "password": "strongpassword123"})
        headers = {"Authorization": f"Bearer {reg.json()['access_token']}"}

        bad_pri = client.post("/api/tasks", json={"title": "Check enums", "priority": "urgent"}, headers=headers)
        assert bad_pri.status_code == 422

        preflight = client.options(
            "/api/health",
            headers={"Origin": "http://localhost:8080", "Access-Control-Request-Method": "GET"},
        )
        assert preflight.status_code == 200
        assert preflight.headers.get("access-control-allow-origin") == "http://localhost:8080"
