.PHONY: test-backend build-frontend compose-up compose-down
test-backend:
	cd backend && pytest -v

build-frontend:
	cd frontend && npm ci && npx tsc --noEmit && npm run build

compose-up:
	docker compose --env-file .env.example up -d --build

compose-down:
	docker compose down
