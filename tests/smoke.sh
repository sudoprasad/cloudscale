#!/usr/bin/env bash
set -eu
base=${1:-http://127.0.0.1:18080}
for i in $(seq 1 90); do
  if curl -fs --max-time 3 "$base/actuator/health/readiness" | grep -q '"UP"'; then break; fi
  sleep 2
done
curl -fsS "$base/api/check" | grep -q '"ok":true'
if [ -f .env ]; then . ./.env; fi
: "${DEMO_PASSWORD:?generate .env first}"
for attempt in 1 2; do
  body=$(printf '{"student":42,"password":"%s"}' "$DEMO_PASSWORD" | curl -fsS -H 'Content-Type: application/json' -d @- "$base/api/result")
  echo "$body"
  echo "$body" | grep -q '"score":82'
done
code=$(curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d '{"student":42,"password":"wrong"}' "$base/api/result")
test "$code" = 401
echo 'PASS — readiness, release, score and bad password'
