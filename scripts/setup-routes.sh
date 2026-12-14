#!/usr/bin/env bash
# Create upstream, consumers and routes through the APISIX Admin API.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
source "$(dirname "$SCRIPT_DIR")/.env"

ADMIN="http://127.0.0.1:9180/apisix/admin"

admin_put() {
  local path="$1" body="$2"
  curl -fsS -o /dev/null -X PUT "$ADMIN/$path" \
    -H "X-API-KEY: $ADMIN_KEY" -H "Content-Type: application/json" -d "$body"
  echo "  ok  $path"
}

echo "Waiting for the APISIX Admin API..."
for _ in $(seq 1 30); do
  if curl -fsS -o /dev/null "$ADMIN/routes" -H "X-API-KEY: $ADMIN_KEY"; then
    break
  fi
  sleep 2
done

echo "Configuring APISIX:"

# Backend
admin_put upstreams/parts-backend '{
  "type": "roundrobin",
  "nodes": { "127.0.0.1:8006": 1 }
}'

# Application client: API key
admin_put consumers/demo_client "{
  \"username\": \"demo_client\",
  \"plugins\": { \"key-auth\": { \"key\": \"$API_KEY\" } }
}"

# People reading the docs: username + password
admin_put consumers/docs_viewer "{
  \"username\": \"docs_viewer\",
  \"plugins\": { \"basic-auth\": { \"username\": \"$DOCS_USER\", \"password\": \"$DOCS_PASSWORD\" } }
}"

# Public health check
admin_put routes/health '{
  "uri": "/health",
  "methods": ["GET"],
  "upstream_id": "parts-backend"
}'

# API: requires the API key (header "apikey")
admin_put routes/api '{
  "uri": "/api/*",
  "plugins": { "key-auth": { "hide_credentials": true } },
  "upstream_id": "parts-backend"
}'

# Swagger docs: requires username + password
admin_put routes/docs '{
  "uris": ["/docs", "/docs/*", "/openapi.json"],
  "plugins": { "basic-auth": { "hide_credentials": true } },
  "upstream_id": "parts-backend"
}'

echo "Done."
