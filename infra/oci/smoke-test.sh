#!/usr/bin/env bash
# Smoke test pós-deploy do Compara Food (API local ou OCI HTTPS)
set -euo pipefail

BASE_URL="${1:-http://localhost:8000}"
echo "==> Executando smoke test em ${BASE_URL}..."

curl -fsS "${BASE_URL}/health/live" | grep -q '"ok"'
echo "OK /health/live"

curl -fsS "${BASE_URL}/health/ready" | grep -q '"ready"'
echo "OK /health/ready"

TOKEN="$(curl -fsS -X POST "${BASE_URL}/v1/auth/guest" \
  -H 'Content-Type: application/json' \
  -d '{"device_fingerprint":"smoke-test-sp-001","platform":"android"}' \
  | python3 -c 'import sys,json; print(json.load(sys.stdin)["access_token"])')"
echo "OK /v1/auth/guest"

REST_ID="$(curl -fsS "${BASE_URL}/v1/search?lat=-23.5632&lng=-46.6542&q=Pizza" \
  -H "Authorization: Bearer ${TOKEN}" \
  | python3 -c 'import sys,json; d=json.load(sys.stdin); assert d["total"]>=1; print(d["restaurants"][0]["canonical_id"])')"
echo "OK /v1/search (restaurante=${REST_ID})"

ITEM_ID="$(curl -fsS "${BASE_URL}/v1/restaurants/${REST_ID}?lat=-23.5632&lng=-46.6542" \
  -H "Authorization: Bearer ${TOKEN}" \
  | python3 -c 'import sys,json; print(json.load(sys.stdin)["menu_items"][0]["canonical_item_id"])')"
echo "OK /v1/restaurants/${REST_ID} (item=${ITEM_ID})"

curl -fsS -X POST "${BASE_URL}/v1/cart/compare" \
  -H "Authorization: Bearer ${TOKEN}" \
  -H 'Content-Type: application/json' \
  -d "{\"canonical_restaurant_id\":\"${REST_ID}\",\"latitude\":-23.5632,\"longitude\":-46.6542,\"items\":[{\"canonical_item_id\":\"${ITEM_ID}\",\"quantity\":1}]}" \
  | grep -q '"platforms"'
echo "OK /v1/cart/compare"

echo "==> Smoke test finalizado com sucesso!"
