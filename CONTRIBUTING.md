# Contributing to TaskOps

Thank you for your interest in contributing!

## Development Workflow
1. Fork the repository and create a focused branch (`git switch -c feat/short-description` or `fix/short-description`).
2. Keep changes scoped and avoid mixing formatting rewrites with functional diffs.
3. Never commit `.env` files, credentials, tokens, or local database dumps.

## Pre-PR Verification Checks
Before opening a pull request, verify:

```bash
# Backend lint & tests
cd backend
ruff check .
pytest -v

# Frontend lint, typecheck & production build
cd ../frontend
npm ci
npm run lint
npx tsc -b
npm run build

# Docker Compose validation
cd ..
docker compose --env-file .env.example config > /dev/null
```
