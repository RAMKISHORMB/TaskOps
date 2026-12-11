# TaskOps — Full-Stack Docker Deployment Platform

A containerized full-stack task management application built with **FastAPI**, **React**, **TypeScript**, **PostgreSQL**, **Docker Compose**, and **Nginx**.

## Features
- JWT-based user authentication (`HS256` signed tokens with expiration checks)
- User registration and login (`120,000`-round salted PBKDF2-HMAC-SHA256 password hashing)
- Task creation, editing (title, priority, completion state), listing, and deletion
- Typed REST API architecture with FastAPI and Pydantic v2 validation
- PostgreSQL persistence with named Docker volume (`pgdata`)
- SQLAlchemy 2.0 ORM and Alembic database migrations (`0001_initial`)
- Strict user ownership and authorization isolation per task
- Docker Compose multi-service orchestration (`db`, `backend`, `web`)
- Nginx reverse proxy uniting static Vite assets and `/api/*` routing
- Backend liveness (`/api/health`) and database readiness (`/api/ready`) checks
- Container security hardening (non-root backend `appuser`, `no-new-privileges:true`, dropped Linux capabilities)
- Automated backend API tests (`pytest`) and live Compose integration smoke suite
- Frontend ESLint, TypeScript (`tsc -b`), and Vite production bundle build

## Architecture

```mermaid
flowchart LR
  Browser["Browser (http://localhost:8088)"] --> Nginx["Nginx 1.27 (web container)"]
  Nginx -->|"/ -> Vite React + TS static files"| Nginx
  Nginx -->|"/api/* -> reverse proxy"| FastAPI["FastAPI + Uvicorn (backend, non-root appuser)"]
  FastAPI -->|"SQLAlchemy 2.0 + Alembic"| Postgres["PostgreSQL 16 (db container)"]
  Postgres --> Volume[("Named Volume: pgdata")]
```

1. **React + TypeScript Frontend:** Compiled into a static bundle via Vite (`npm run build`) inside the multi-stage `frontend/Dockerfile` and served at `/` by Nginx.
2. **Nginx Reverse Proxy:** Terminates incoming HTTP on container port `80` (mapped to `127.0.0.1:${WEB_PORT:-8088}`), applies response compression and security headers, falls back client routes to `index.html`, and forwards `/api/*` upstream to `backend:8000`.
3. **FastAPI Backend:** Runs as non-root `appuser`, executes `python -m alembic upgrade head` on startup, handles JWT auth and Pydantic-validated CRUD operations, and reports DB readiness via `/api/ready`.
4. **PostgreSQL + SQLAlchemy/Alembic:** `alembic` manages schema migrations (`users` and `tasks` with composite index `ix_tasks_owner_done`) backed by the persistent `pgdata` Docker volume.

## Technology Stack
- **Backend:** Python 3.12, FastAPI, Pydantic v2, Uvicorn, SQLAlchemy 2.0, Alembic
- **Frontend:** React 19, TypeScript 5.7, Vite 6, ESLint 9
- **Database:** PostgreSQL 16 Alpine (SQLite supported for isolated unit tests)
- **Infrastructure:** Docker Engine, Docker Compose v5+, Nginx 1.27 Alpine, GitHub Actions
- **Testing:** Pytest, FastAPI `TestClient` (`httpx`), Ruff, ESLint, Bash HTTP & Restart Smoke Suite

## Installation and Execution

### Prerequisites
- Ubuntu / Linux or Windows 11 with **WSL2 Ubuntu**
- Docker Engine with **Docker Compose** plugin (`docker compose version`)

### Setup & Launch
```bash
git clone https://github.com/RAMKISHORMB/TaskOps.git
cd TaskOps
cp .env.example .env
chmod 600 .env
```

Edit `.env` to replace the placeholder values (`POSTGRES_PASSWORD`, the matching password inside `DATABASE_URL`, `JWT_SECRET`, and `WEB_PORT` if `8088` is in use). Never commit `.env` to version control.

Start the stack:
```bash
docker compose up -d --build --wait
docker compose ps
```

### Application URLs & Endpoints
- **Web Application:** `http://localhost:8088` *(or `${WEB_PORT}` from `.env`)*
- **Health Check:** `GET http://localhost:8088/api/health`
- **Database Readiness:** `GET http://localhost:8088/api/ready`

## Testing

```bash
# Backend lint & API tests (SQLite test isolation)
cd backend
ruff check .
pytest -v

# Frontend lint, type check & Vite build
cd ../frontend
npm ci
npm run lint
npx tsc -b
npm run build

# Live Docker Compose end-to-end smoke + PostgreSQL persistence test (stack must be running)
cd ..
bash ./tests/test_compose_smoke.sh
```

Locally verified checks before publishing:
- Backend: `ruff check .` (0 errors) and `pytest -v` (`3 passed`)
- Frontend: `npm run lint`, `npx tsc -b`, and `npm run build`
- Compose & Live Persistence: `docker compose config`, `docker compose up -d --build --wait` (all 3 services `healthy`), UI/API auth & CRUD, and `tests/test_compose_smoke.sh` (including `docker compose restart db backend`)

## Security
- **Non-root backend execution:** `backend/Dockerfile` creates and switches to system user `appuser` (`uid=100`).
- **Restricted container capabilities:** All services enforce `no-new-privileges:true` and `cap_drop: [ALL]` (retaining only minimal required capabilities on `db` and `web`), and host traffic binds strictly to `127.0.0.1:${WEB_PORT}`.
- **Environment-based secrets:** `compose.yaml` requires `POSTGRES_PASSWORD`, `DATABASE_URL`, and `JWT_SECRET` via `.env`; `.gitignore` and `.dockerignore` block `.env*` from commits and image layers.
- **JWT & Password Hashing:** Passwords use salted 120,000-iteration PBKDF2-HMAC-SHA256; JWTs are HMAC-SHA256 signed with expiration checks and constant-time comparison.
- **Nginx Security Headers:** Sets `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, and `Referrer-Policy: strict-origin-when-cross-origin`.
- **Ownership Isolation:** Every `/api/tasks` route filters strictly by `Task.owner_id == user.id`.

## Project Structure

```text
TaskOps/
├── .dockerignore
├── .env.example
├── .gitignore
├── .github/
│   ├── ISSUE_TEMPLATE/
│   │   ├── bug_report.md
│   │   └── feature_request.md
│   └── workflows/
│       └── ci.yml
├── CONTRIBUTING.md
├── LICENSE
├── Makefile
├── README.md
├── SECURITY.md
├── compose.yaml
├── backend/
│   ├── .dockerignore
│   ├── Dockerfile
│   ├── alembic.ini
│   ├── pyproject.toml
│   ├── requirements.txt
│   ├── alembic/
│   │   ├── env.py
│   │   └── versions/
│   │       └── 0001_initial_schema.py
│   ├── app/
│   │   ├── __init__.py
│   │   ├── auth.py
│   │   ├── config.py
│   │   ├── db.py
│   │   ├── main.py
│   │   ├── models.py
│   │   └── schemas.py
│   └── tests/
│       └── test_api.py
├── frontend/
│   ├── Dockerfile
│   ├── eslint.config.js
│   ├── index.html
│   ├── package-lock.json
│   ├── package.json
│   ├── tsconfig.json
│   ├── vite.config.ts
│   └── src/
│       ├── App.tsx
│       ├── api.ts
│       ├── index.css
│       └── main.tsx
├── nginx/
│   └── nginx.conf
└── tests/
    └── test_compose_smoke.sh
```

## Limitations
- Local Docker deployment exposes HTTP (`127.0.0.1:8088`) without built-in TLS termination (HTTPS requires a reverse proxy/load balancer with valid certificates in production).
- Single-node Docker Compose topology (verified locally on Docker Desktop/WSL2; no multi-node orchestrator or managed cloud database provisioned).
- Browser authentication tokens are stored in `localStorage` for simplicity rather than `HttpOnly` cookies.
