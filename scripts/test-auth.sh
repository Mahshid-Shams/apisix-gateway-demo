#!/usr/bin/env bash
# End-to-end check: each request should return the expected HTTP status.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
source "$(dirname "$SCRIPT_DIR")/.env"

GW="${GATEWAY_URL:-http://127.0.0.1:9080}"
FAILED=0

check() {
  local expected="$1" label="$2"
  shift 2
  local code
  code="$(curl -s -o /dev/null -w '%{http_code}' "$@")"
  if [[ "$code" == "$expected" ]]; then
    printf '  PASS  %-38s %s\n' "$label" "$code"
  else
    printf '  FAIL  %-38s got %s, expected %s\n' "$label" "$code" "$expected"
    FAILED=1
  fi
}

echo "Testing gateway at $GW"
check 200 "Health check (public)"            "$GW/health"
check 401 "API without key"                  "$GW/api/v1/parts?q=filter"
check 401 "API with wrong key"               -H "apikey: wrong-key" "$GW/api/v1/parts?q=filter"
check 200 "API with valid key"               -H "apikey: $API_KEY" "$GW/api/v1/parts?q=filter"
check 401 "Docs without login"               "$GW/docs"
check 401 "Docs with wrong password"         -u "$DOCS_USER:wrong" "$GW/docs"
check 200 "Docs with valid login"            -u "$DOCS_USER:$DOCS_PASSWORD" "$GW/docs"
check 404 "Unknown path"                     "$GW/does-not-exist"

exit "$FAILED"
