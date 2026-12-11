#!/usr/bin/env bash
# End-to-End Integration Smoke Test for live TaskOps Docker Compose stack
# Tests HTTP health, Nginx headers, auth, validation, isolation, CRUD,
# container restart, PostgreSQL persistence, and cleans up temporary test rows.
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR"

WEB_PORT="${WEB_PORT:-}"
if [[ -z "$WEB_PORT" && -r .env ]]; then
  WEB_PORT="$(awk -F= '/^WEB_PORT=/{print $2}' .env | tr -d '[:space:]')"
fi
WEB_PORT="${WEB_PORT:-8088}"
BASE_URL="http://127.0.0.1:${WEB_PORT}"

RUN_ID="$(date +%s)_$$"
USER_A="smoke_a_${RUN_ID}@example.com"
USER_B="smoke_b_${RUN_ID}@example.com"
PASS_A="SmokePassA123!"
PASS_B="SmokePassB123!"

assert_eq() {
  local expected="$1" actual="$2" msg="$3"
  if [[ "$expected" != "$actual" ]]; then
    echo "FAIL [$msg]: expected=$expected actual=$actual" >&2
    exit 1
  fi
  echo "PASS [$msg]: $actual"
}

cleanup() {
  # Remove only ephemeral users created by this test run (cascades to their tasks)
  docker compose exec -T db sh -c \
    "psql -U \"\$POSTGRES_USER\" -d \"\$POSTGRES_DB\" -c \"DELETE FROM users WHERE email IN ('${USER_A}', '${USER_B}');\"" >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "=== TASKOPS COMPOSE INTEGRATION SMOKE ($BASE_URL) ==="

# 1. Frontend, Vite JS asset & Nginx security headers
code=$(curl -sS -o /tmp/taskops_idx.html -w "%{http_code}" "$BASE_URL/")
assert_eq "200" "$code" "GET / returns 200"
grep -q "<title>TaskOps" /tmp/taskops_idx.html || { echo "Missing TaskOps HTML title" >&2; exit 1; }
asset_path="$(grep -oE '/assets/index-[^"]+\.js' /tmp/taskops_idx.html | head -n 1 || true)"
rm -f /tmp/taskops_idx.html
[[ -n "$asset_path" ]] || { echo "Missing compiled Vite asset script tag" >&2; exit 1; }
assert_eq "200" "$(curl -s -o /dev/null -w '%{http_code}' "${BASE_URL}${asset_path}")" "GET ${asset_path}"
headers="$(curl -sSI "$BASE_URL/")"
echo "$headers" | grep -qi "X-Content-Type-Options: nosniff" || { echo "Missing X-Content-Type-Options header" >&2; exit 1; }
echo "$headers" | grep -qi "X-Frame-Options: DENY" || { echo "Missing X-Frame-Options header" >&2; exit 1; }
echo "PASS [Nginx security headers verified]"

# 2. Health & Readiness through Nginx proxy
assert_eq "200" "$(curl -s -o /dev/null -w '%{http_code}' "$BASE_URL/api/health")" "GET /api/health"
ready_body="$(curl -sS -w '\n%{http_code}' "$BASE_URL/api/ready")"
assert_eq "200" "$(echo "$ready_body" | tail -n1)" "GET /api/ready"
echo "$ready_body" | grep -q '"connected"' || { echo "Unexpected /api/ready payload: $ready_body" >&2; exit 1; }

# 3. Unauthorized & malformed JWT rejection
assert_eq "401" "$(curl -s -o /dev/null -w '%{http_code}' "$BASE_URL/api/tasks")" "Reject unauthenticated GET /api/tasks"
assert_eq "401" "$(curl -s -o /dev/null -w '%{http_code}' -H 'Authorization: Bearer bad.jwt.token' "$BASE_URL/api/tasks")" "Reject malformed JWT"

# 4. Validation errors (422 short password) & CORS preflight
assert_eq "422" "$(curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "{\"email\":\"bad_${RUN_ID}@example.com\",\"password\":\"123\"}" "$BASE_URL/api/auth/register")" "Reject short password (422)"
cors_hdrs="$(curl -sSi -X OPTIONS -H "Origin: http://localhost:${WEB_PORT}" -H "Access-Control-Request-Method: GET" "$BASE_URL/api/health")"
echo "$cors_hdrs" | grep -qi "access-control-allow-origin: http://localhost:${WEB_PORT}" || { echo "Missing CORS origin header" >&2; exit 1; }
echo "PASS [CORS preflight verified]"

# 5. Register & Login User A, Duplicate 409, Wrong Password 401
reg_resp="$(curl -sS -w '\n%{http_code}' -H 'Content-Type: application/json' -d "{\"email\":\"${USER_A}\",\"password\":\"${PASS_A}\"}" "$BASE_URL/api/auth/register")"
assert_eq "201" "$(echo "$reg_resp" | tail -n1)" "Register User A (201)"
assert_eq "409" "$(curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "{\"email\":\"${USER_A}\",\"password\":\"${PASS_A}\"}" "$BASE_URL/api/auth/register")" "Reject duplicate registration (409)"
assert_eq "401" "$(curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "{\"email\":\"${USER_A}\",\"password\":\"wrongpass\"}" "$BASE_URL/api/auth/login")" "Reject wrong password (401)"

login_json="$(curl -sS -H 'Content-Type: application/json' -d "{\"email\":\"${USER_A}\",\"password\":\"${PASS_A}\"}" "$BASE_URL/api/auth/login")"
TOKEN_A="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["access_token"])' "$login_json")"

# 6. Create 2 tasks, update task 1, delete task 2, verify invalid priority 422, verify User B ownership isolation (404)
assert_eq "422" "$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $TOKEN_A" -H 'Content-Type: application/json' -d '{"title":"Invalid pri","priority":"urgent"}' "$BASE_URL/api/tasks")" "Reject invalid priority (422)"

t1_json="$(curl -sS -H "Authorization: Bearer $TOKEN_A" -H 'Content-Type: application/json' -d "{\"title\":\"Persist Task ${RUN_ID}\",\"priority\":\"high\"}" "$BASE_URL/api/tasks")"
T1_ID="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["id"])' "$t1_json")"
t2_json="$(curl -sS -H "Authorization: Bearer $TOKEN_A" -H 'Content-Type: application/json' -d "{\"title\":\"Delete Task ${RUN_ID}\",\"priority\":\"low\"}" "$BASE_URL/api/tasks")"
T2_ID="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["id"])' "$t2_json")"

patch_code="$(curl -s -o /dev/null -w '%{http_code}' -X PATCH -H "Authorization: Bearer $TOKEN_A" -H 'Content-Type: application/json' -d '{"done":true}' "$BASE_URL/api/tasks/${T1_ID}")"
assert_eq "200" "$patch_code" "PATCH task 1 done=true"
assert_eq "204" "$(curl -s -o /dev/null -w '%{http_code}' -X DELETE -H "Authorization: Bearer $TOKEN_A" "$BASE_URL/api/tasks/${T2_ID}")" "DELETE task 2 (204)"

reg_b_json="$(curl -sS -H 'Content-Type: application/json' -d "{\"email\":\"${USER_B}\",\"password\":\"${PASS_B}\"}" "$BASE_URL/api/auth/register")"
TOKEN_B="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["access_token"])' "$reg_b_json")"
assert_eq "404" "$(curl -s -o /dev/null -w '%{http_code}' -X PATCH -H "Authorization: Bearer $TOKEN_B" -H 'Content-Type: application/json' -d '{"done":false}' "$BASE_URL/api/tasks/${T1_ID}")" "Cross-user ownership isolation (404)"

# 7. Restart db & backend containers (NEVER down -v) and verify persistence
echo "Restarting db and backend containers to verify volume persistence..."
docker compose restart db backend >/dev/null
for _ in $(seq 1 20); do
  if [[ "$(curl -s -o /dev/null -w '%{http_code}' "$BASE_URL/api/ready")" == "200" ]]; then
    break
  fi
  sleep 1
done
assert_eq "200" "$(curl -s -o /dev/null -w '%{http_code}' "$BASE_URL/api/ready")" "Readiness after db+backend restart"

tasks_after="$(curl -sS -H "Authorization: Bearer $TOKEN_A" "$BASE_URL/api/tasks")"
python3 - "$tasks_after" "$T1_ID" "$RUN_ID" <<'PY'
import json, sys
tasks = json.loads(sys.argv[1])
tid = int(sys.argv[2])
run_id = sys.argv[3]
assert len(tasks) == 1 and tasks[0]["id"] == tid, f"Expected persisted task {tid}, got {tasks}"
assert tasks[0]["done"] is True and run_id in tasks[0]["title"], f"Unexpected task state: {tasks[0]}"
print("PASS [PostgreSQL persistence verified after container restart]")
PY

# Delete remaining smoke task via API too
assert_eq "204" "$(curl -s -o /dev/null -w '%{http_code}' -X DELETE -H "Authorization: Bearer $TOKEN_A" "$BASE_URL/api/tasks/${T1_ID}")" "Cleanup remaining test task via API (204)"
echo "=== ALL COMPOSE INTEGRATION SMOKE CHECKS PASSED ==="
