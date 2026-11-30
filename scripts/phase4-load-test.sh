#!/usr/bin/env bash
# Phase 4: performance checks through the BFF. Needs hey, curl, jq and docker, with the stack running.
BASE="${BASE:-http://localhost:4000}"
export PATH="$PATH:$(go env GOPATH 2>/dev/null)/bin"
summary() { grep -E "Requests/sec|Average|% in|responses|Error distribution" | sed "s/%% in/% in/"; }

echo "== 1. Course catalog: 1000 requests, 50 concurrent =="
hey -n 1000 -c 50 "$BASE/api/courses" | summary

echo "== 2. Redis cache: featured courses, first vs second request =="
docker exec skillfyme-redis redis-cli --scan --pattern 'courses:*' | xargs -r -I{} docker exec skillfyme-redis redis-cli DEL {} > /dev/null
for i in 1 2; do curl -s -o /dev/null -w "request $i: %{time_total}s\n" "$BASE/api/courses/featured"; done
echo "redis keys:"
docker exec skillfyme-redis redis-cli KEYS 'courses:*'

echo "== 3. Enrollment: 100 concurrent requests =="
EMAIL="load-$(date +%s)@skillfyme.com"
TOKEN=$(curl -s -X POST "$BASE/api/auth/register" -H "Content-Type: application/json" \
  -d "{\"name\":\"Load Test\",\"email\":\"$EMAIL\",\"password\":\"password123\"}" | jq -r '.token')
COURSE_ID=$(curl -s "$BASE/api/courses" | jq -r '.courses[0]._id')
hey -n 100 -c 100 -m POST -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d "{\"courseId\":\"$COURSE_ID\"}" "$BASE/api/enrollments" | summary
