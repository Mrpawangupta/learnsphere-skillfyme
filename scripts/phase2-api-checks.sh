#!/usr/bin/env bash
# Phase 2: API verification through the BFF (port 4000). Needs the stack running, plus curl and jq.
BASE="${BASE:-http://localhost:4000}"
SESSION_SVC="${SESSION_SVC:-http://localhost:9104}"
PASS=0; FAIL=0
BODY=/tmp/api-check-body.json
redact() { sed -E 's/"token":"[^"]*"/"token":"<redacted>"/'; }

# check <name> <expected status> <method> <path> [token] [json body]
check() {
  local name="$1" expect="$2" method="$3" path="$4" token="$5" data="$6"
  local args=(-s -o "$BODY" -w "%{http_code}" -X "$method" "$BASE$path" -H "Content-Type: application/json")
  [ -n "$token" ] && args+=(-H "Authorization: Bearer $token")
  [ -n "$data" ] && args+=(-d "$data")
  local code r; code=$(curl "${args[@]}")
  if [ "$code" = "$expect" ]; then PASS=$((PASS+1)); r=PASS; else FAIL=$((FAIL+1)); r=FAIL; fi
  echo "[$r] $name (expected $expect, got $code)"
  redact < "$BODY" | head -c 300; echo
}

echo "== Phase 2: API verification =="
for port in 4000 9101 9102 9103 9104 9105 9106 9107 9108; do
  code=$(curl -sL -o /dev/null -w "%{http_code}" "http://localhost:$port/health")
  if [ "$code" = "200" ]; then PASS=$((PASS+1)); r=PASS; else FAIL=$((FAIL+1)); r=FAIL; fi
  echo "[$r] GET :$port/health (expected 200, got $code)"
done

check "GET /api/courses" 200 GET /api/courses
check "GET /api/courses/featured" 200 GET /api/courses/featured
COURSE_ID=$(curl -s "$BASE/api/courses" | jq -r '(.courses // .data // .)[0] | (._id // .id)')

EMAIL1="api1-$(date +%s)@skillfyme.com"
EMAIL2="api2-$(date +%s)@skillfyme.com"
U1=$(jq -nc --arg e "$EMAIL1" '{name:"Api One",email:$e,password:"password123"}')
U2=$(jq -nc --arg e "$EMAIL2" '{name:"Api Two",email:$e,password:"password123"}')
check "POST /api/auth/register" 201 POST /api/auth/register "" "$U1"
check "POST /api/auth/login" 200 POST /api/auth/login "" "$(jq -nc --arg e "$EMAIL1" '{email:$e,password:"password123"}')"
TOKEN=$(jq -r '.token' "$BODY")
check "protected route without token" 401 GET /api/enrollments/me
check "protected route with Bearer token" 200 GET /api/enrollments/me "$TOKEN"

check "POST /api/enrollments" 201 POST /api/enrollments "$TOKEN" "$(jq -nc --arg c "$COURSE_ID" '{courseId:$c}')"
check "GET /api/enrollments/me" 200 GET /api/enrollments/me "$TOKEN"
check "GET /api/learning-paths" 200 GET /api/learning-paths
check "GET /api/live-sessions" 200 GET /api/live-sessions

SESSION=$(jq -nc --arg d "$(date -u -d '+7 days' +%Y-%m-%dT%H:%M:%SZ)" '{title:"API check session",format:"workshop",instructor:{name:"Check"},scheduledAt:$d,durationMinutes:60,capacity:1}')
SID=$(curl -s -X POST "$SESSION_SVC/api/v1/sessions" -H "Content-Type: application/json" -d "$SESSION" | jq -r '(._id // .id)')
check "book a seat (capacity 1)" 201 POST "/api/live-sessions/$SID/book" "$TOKEN" '{}'
check "POST /api/auth/register (second user)" 201 POST /api/auth/register "" "$U2"
TOKEN2=$(jq -r '.token' "$BODY")
check "booking refused when session is full" 409 POST "/api/live-sessions/$SID/book" "$TOKEN2" '{}'

check "GET /api/credits/balance" 200 GET /api/credits/balance "$TOKEN"
check "POST /api/payments/intent" 200 POST /api/payments/intent "$TOKEN" "$(jq -nc --arg c "$COURSE_ID" '{amount:49.99,items:[{courseId:$c}]}')"
PAY_ID=$(jq -r '.paymentId' "$BODY")
check "POST /api/payments/:id/confirm" 200 POST "/api/payments/$PAY_ID/confirm" "$TOKEN" '{}'

echo "== $PASS passed, $FAIL failed =="
[ "$FAIL" -eq 0 ]
