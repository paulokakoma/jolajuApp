#!/usr/bin/env bash
# Verificação rápida da API depois de `docker compose up -d`.
# Uso: BASE_URL=http://localhost:8080 JOLAJU_ADMIN_PASSWORD=... ./scripts/smoke.sh
set -euo pipefail

BASE_URL="${BASE_URL:-http://localhost:8080}"
ADMIN_USERNAME="${JOLAJU_ADMIN_USERNAME:-admin}"
ADMIN_PASSWORD="${JOLAJU_ADMIN_PASSWORD:-admin123}"

json() {
	python3 -c 'import json,sys; print(json.load(sys.stdin).get(sys.argv[1], ""))' "$1"
}

echo "A aguardar a API em ${BASE_URL}..."
for _ in $(seq 1 60); do
	if curl -fsS "${BASE_URL}/actuator/health" >/dev/null 2>&1; then
		break
	fi
	sleep 2
done

HEALTH="$(curl -fsS "${BASE_URL}/actuator/health")"
echo "Health: ${HEALTH}"
[[ "${HEALTH}" == *'"status":"UP"'* ]] || { echo "API não está UP." >&2; exit 1; }

LOGIN_BODY="$(printf '{"username":"%s","password":"%s"}' "${ADMIN_USERNAME}" "${ADMIN_PASSWORD}")"
TOKENS="$(curl -fsS -X POST "${BASE_URL}/api/v1/auth/login" \
	-H 'Content-Type: application/json' -d "${LOGIN_BODY}")"
ACCESS_TOKEN="$(printf '%s' "${TOKENS}" | json accessToken)"
[[ -n "${ACCESS_TOKEN}" ]] || { echo "Login falhou: ${TOKENS}" >&2; exit 1; }
echo "Login: OK"

ME="$(curl -fsS "${BASE_URL}/api/v1/me" -H "Authorization: Bearer ${ACCESS_TOKEN}")"
echo "Sessão: ${ME}"

PHONE="+2449$(python3 -c 'import random; print("".join(str(random.randint(0,9)) for _ in range(8)))')"
CREATE_BODY="$(printf '{"name":"Cliente Smoke Test","phone":"%s","block":"Bloco A","residenceType":"CASA","locationReference":"Rua de teste, casa 1","consentOperational":true}' "${PHONE}")"

CREATED="$(curl -fsS -X POST "${BASE_URL}/api/v1/clients" \
	-H "Authorization: Bearer ${ACCESS_TOKEN}" \
	-H 'Content-Type: application/json' \
	-H 'X-Device-Id: smoke-script' \
	-d "${CREATE_BODY}")"
CLIENT_ID="$(printf '%s' "${CREATED}" | json id)"
CLIENT_CODE="$(printf '%s' "${CREATED}" | json code)"
echo "Cliente criado: ${CLIENT_CODE} (${CLIENT_ID})"

CHECK="$(curl -fsS "${BASE_URL}/api/v1/clients/check-phone?phone=${PHONE}" \
	-H "Authorization: Bearer ${ACCESS_TOKEN}")"
echo "Verificação de telefone: ${CHECK}"

STATUS_CODE="$(curl -s -o /dev/null -w '%{http_code}' -X POST "${BASE_URL}/api/v1/clients" \
	-H "Authorization: Bearer ${ACCESS_TOKEN}" \
	-H 'Content-Type: application/json' \
	-d "${CREATE_BODY}")"
[[ "${STATUS_CODE}" == "409" ]] || { echo "Duplicado devolveu ${STATUS_CODE}, esperado 409." >&2; exit 1; }
echo "Duplicado: 409 OK"

UPDATED="$(curl -fsS -X PATCH "${BASE_URL}/api/v1/clients/${CLIENT_ID}/status" \
	-H "Authorization: Bearer ${ACCESS_TOKEN}" \
	-H 'Content-Type: application/json' \
	-d '{"status":"INTERESSADO"}')"
echo "Estado atualizado: $(printf '%s' "${UPDATED}" | json status)"

echo "Smoke test concluído com sucesso."
