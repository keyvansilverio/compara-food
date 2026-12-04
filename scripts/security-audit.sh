#!/usr/bin/env bash
# Rotina consolidada de segurança contínua (AppSec, OWASP API/MASVS, SAST, SCA e IaC)
# Uso: ./scripts/security-audit.sh [--strict]
set -uo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STRICT_MODE="${1:-}"

PASS_COUNT=0
FAIL_COUNT=0
SKIP_COUNT=0
SUMMARY_LINES=()

record_pass() {
  local name="$1"
  local detail="${2:-}"
  PASS_COUNT=$((PASS_COUNT + 1))
  SUMMARY_LINES+=("$(printf '[PASS] %-44s %s' "$name" "$detail")")
}

record_fail() {
  local name="$1"
  local detail="${2:-}"
  FAIL_COUNT=$((FAIL_COUNT + 1))
  SUMMARY_LINES+=("$(printf '[FAIL] %-44s %s' "$name" "$detail")")
}

record_skip() {
  local name="$1"
  local reason="${2:-ferramenta não instalada}"
  if [[ "$STRICT_MODE" == "--strict" ]]; then
    FAIL_COUNT=$((FAIL_COUNT + 1))
    SUMMARY_LINES+=("$(printf '[FAIL] %-44s (strict: %s)' "$name" "$reason")")
  else
    SKIP_COUNT=$((SKIP_COUNT + 1))
    SUMMARY_LINES+=("$(printf '[SKIP] %-44s (%s)' "$name" "$reason")")
  fi
}

run_step() {
  local name="$1"
  local workdir="$2"
  shift 2
  echo ""
  echo "========================================================================"
  echo "==> ${name}"
  echo "========================================================================"
  if (cd "$workdir" && "$@"); then
    record_pass "$name"
  else
    record_fail "$name"
  fi
}

resolve_api_bin() {
  local tool="$1"
  if [[ -x "${ROOT_DIR}/services/api/.venv/bin/${tool}" ]]; then
    echo "${ROOT_DIR}/services/api/.venv/bin/${tool}"
    return 0
  elif command -v "$tool" >/dev/null 2>&1; then
    command -v "$tool"
    return 0
  fi
  return 1
}

echo "Compara Food — Security Audit & Continuous Verification"
echo "Workspace: ${ROOT_DIR}"

# 1. Backend Lint (ruff)
if RUFF_BIN="$(resolve_api_bin ruff)"; then
  run_step "Backend Lint (ruff)" "${ROOT_DIR}/services/api" \
    "$RUFF_BIN" check app tests alembic
else
  record_skip "Backend Lint (ruff)" "ruff não encontrado"
fi

# 2. Backend SAST (bandit)
if BANDIT_BIN="$(resolve_api_bin bandit)"; then
  run_step "Backend SAST (bandit -ll)" "${ROOT_DIR}/services/api" \
    "$BANDIT_BIN" -r app -ll
else
  record_skip "Backend SAST (bandit -ll)" "instale com .venv/bin/pip install bandit"
fi

# 3. Backend SCA (pip-audit)
if PIP_AUDIT_BIN="$(resolve_api_bin pip-audit)"; then
  run_step "Backend SCA (pip-audit)" "${ROOT_DIR}/services/api" \
    "$PIP_AUDIT_BIN"
else
  record_skip "Backend SCA (pip-audit)" "instale com .venv/bin/pip install pip-audit"
fi

# 4. Backend Tests & Security Suite (pytest)
if PYTEST_BIN="$(resolve_api_bin pytest)"; then
  if [[ -f "${ROOT_DIR}/services/api/tests/test_security.py" ]]; then
    run_step "Backend Security Tests (pytest)" "${ROOT_DIR}/services/api" \
      "$PYTEST_BIN" -v tests/test_security.py
  fi
  run_step "Backend Full Test Suite (pytest)" "${ROOT_DIR}/services/api" \
    "$PYTEST_BIN" -v
else
  record_skip "Backend Tests (pytest)" "pytest não encontrado"
fi

# 5. Mobile Static Analysis & Tests (Flutter)
if command -v flutter >/dev/null 2>&1; then
  run_step "Mobile Static Analysis (flutter analyze)" "${ROOT_DIR}/apps/mobile" \
    flutter analyze
  run_step "Mobile Unit & Widget Tests (flutter test)" "${ROOT_DIR}/apps/mobile" \
    flutter test
else
  record_skip "Mobile Analysis & Tests (flutter)" "flutter não encontrado"
fi

# 6. Checks Estáticos OWASP MASVS (Android / iOS / Dart)
echo ""
echo "========================================================================"
echo "==> OWASP MASVS Static Mobile Checks"
echo "========================================================================"
MANIFEST_MAIN="${ROOT_DIR}/apps/mobile/android/app/src/main/AndroidManifest.xml"
DEEP_LINK_FILE="${ROOT_DIR}/apps/mobile/lib/core/deep_link_helper.dart"
SESSION_STORAGE_FILE="${ROOT_DIR}/apps/mobile/lib/core/session_storage.dart"
API_CLIENT_FILE="${ROOT_DIR}/apps/mobile/lib/core/api_client.dart"
PRIVACY_MANIFEST="${ROOT_DIR}/apps/mobile/ios/Runner/PrivacyInfo.xcprivacy"

if [[ -f "$SESSION_STORAGE_FILE" ]] && grep -q 'FlutterSecureStorage' "$SESSION_STORAGE_FILE" && grep -q 'writeSecure' "$API_CLIENT_FILE"; then
  echo "[OK] MASVS-STORAGE-1: tokens/PII armazenados via FlutterSecureStorage (Keychain/Keystore)"
  record_pass "MASVS-STORAGE-1 (Secure token storage)"
else
  echo "[ERRO] MASVS-STORAGE-1: tokens não migrados para FlutterSecureStorage"
  record_fail "MASVS-STORAGE-1 (Secure token storage)"
fi

if grep -q 'android:allowBackup="false"' "$MANIFEST_MAIN"; then
  echo "[OK] MASVS-STORAGE-2: android:allowBackup=\"false\" configurado"
  record_pass "MASVS-STORAGE-2 (Android allowBackup=false)"
else
  echo "[ERRO] MASVS-STORAGE-2: android:allowBackup=\"false\" ausente em AndroidManifest.xml"
  record_fail "MASVS-STORAGE-2 (Android allowBackup=false)"
fi

if grep -q 'usesCleartextTraffic="true"' "$MANIFEST_MAIN"; then
  echo "[ERRO] MASVS-NETWORK-1: usesCleartextTraffic=\"true\" encontrado no AndroidManifest.xml principal"
  record_fail "MASVS-NETWORK-1 (Android cleartext release)"
else
  echo "[OK] MASVS-NETWORK-1: cleartext ausente do AndroidManifest.xml principal (restrito ao debug)"
  record_pass "MASVS-NETWORK-1 (Android cleartext release)"
fi

if grep -q 'ifood' "$DEEP_LINK_FILE" && grep -q 'ninety9food' "$DEEP_LINK_FILE" && grep -q 'keeta' "$DEEP_LINK_FILE" && grep -qE '(allowlist|allowed|ifood\.com\.br|99app\.com|mykeeta\.com|scheme)' "$DEEP_LINK_FILE"; then
  if grep -qE '(ifood\.com\.br|99app\.com|mykeeta\.com)' "$DEEP_LINK_FILE"; then
    echo "[OK] MASVS-PLATFORM-1: deep_link_helper.dart valida esquemas e domínios permitidos"
    record_pass "MASVS-PLATFORM-1 (Deep-link allowlist)"
  else
    echo "[ERRO] MASVS-PLATFORM-1: deep_link_helper.dart sem allowlist de domínios HTTPS confiáveis"
    record_fail "MASVS-PLATFORM-1 (Deep-link allowlist)"
  fi
else
  echo "[ERRO] MASVS-PLATFORM-1: deep_link_helper.dart sem validação completa de esquemas/domínios"
  record_fail "MASVS-PLATFORM-1 (Deep-link allowlist)"
fi

if [[ -f "$PRIVACY_MANIFEST" ]] && grep -q 'NSPrivacyAccessedAPICategoryUserDefaults' "$PRIVACY_MANIFEST"; then
  echo "[OK] MASVS-PRIVACY: PrivacyInfo.xcprivacy presente com NSPrivacyAccessedAPICategoryUserDefaults"
  record_pass "MASVS-PRIVACY (iOS PrivacyInfo.xcprivacy)"
else
  echo "[ERRO] MASVS-PRIVACY: ios/Runner/PrivacyInfo.xcprivacy ausente ou incompleto"
  record_fail "MASVS-PRIVACY (iOS PrivacyInfo.xcprivacy)"
fi

if grep -rnE '(print|debugPrint)\([^)]*(access_token|jwt|password|secret|authorization)' "${ROOT_DIR}/apps/mobile/lib" >/dev/null 2>&1; then
  echo "[ERRO] MASVS-CODE-2: possível log de token/credencial em apps/mobile/lib"
  record_fail "MASVS-CODE-2 (No token/PII logs in Dart)"
else
  echo "[OK] MASVS-CODE-2: nenhum log de token/senha detectado em apps/mobile/lib"
  record_pass "MASVS-CODE-2 (No token/PII logs in Dart)"
fi

# 7. Hygiene Check (Arquivos sensíveis não rastreados no Git)
echo ""
echo "========================================================================"
echo "==> Git Secrets & Sensitive Files Hygiene"
echo "========================================================================"
TRACKED_SENSITIVE="$(git -C "${ROOT_DIR}" ls-files | grep -E '(^|/)\.env$|\.(pem|key|jks|keystore|tfstate|tfstate\.backup)$|terraform\.tfvars$|fcm-service-account\.json$' || true)"
if [[ -z "$TRACKED_SENSITIVE" ]]; then
  echo "[OK] Nenhum arquivo de segredo/estado rastreado pelo Git"
  record_pass "Git Hygiene (No tracked secrets/tfstate)"
else
  echo "[ERRO] Arquivos sensíveis rastreados no Git:"
  echo "$TRACKED_SENSITIVE"
  record_fail "Git Hygiene (No tracked secrets/tfstate)"
fi

# 8. IaC SAST (Checkov) - quando instalado
if command -v checkov >/dev/null 2>&1; then
  if [[ -f "${ROOT_DIR}/infra/oci/terraform/terraform.tfvars" ]] && grep -q '0\.0\.0\.0/0' "${ROOT_DIR}/infra/oci/terraform/terraform.tfvars"; then
    echo "[WARN] infra/oci/terraform/terraform.tfvars local contém 0.0.0.0/0 (SSH); restrinja ao seu IP /32 antes do apply."
  fi
  run_step "IaC SAST (checkov infra)" "${ROOT_DIR}" \
    checkov -d infra --skip-path terraform.tfvars --compact --quiet
  run_step "CI/CD SAST (checkov .github/workflows)" "${ROOT_DIR}" \
    checkov -d .github/workflows --compact --quiet
else
  record_skip "IaC SAST (checkov)" "checkov não instalado"
fi

# 9. IaC & Misconfig Scan (Trivy) - quando instalado
if command -v trivy >/dev/null 2>&1; then
  run_step "IaC Scan (trivy config infra)" "${ROOT_DIR}" \
    trivy config infra --exit-code 1 --severity HIGH,CRITICAL
  run_step "FS Vuln/Misconfig/Secret Scan (trivy fs)" "${ROOT_DIR}" \
    trivy fs --scanners vuln,misconfig,secret --skip-dirs services/api/.venv --skip-dirs apps/mobile/.dart_tool --skip-dirs apps/mobile/build --exit-code 1 --severity HIGH,CRITICAL .
else
  record_skip "IaC & FS Scan (trivy)" "trivy não instalado"
fi

echo ""
echo "========================================================================"
echo "RESUMO DA AUDITORIA DE SEGURANÇA"
echo "========================================================================"
for line in "${SUMMARY_LINES[@]}"; do
  echo "$line"
done
echo "------------------------------------------------------------------------"
echo "PASS: ${PASS_COUNT} | FAIL: ${FAIL_COUNT} | SKIP: ${SKIP_COUNT}"
echo "========================================================================"

if [[ "$FAIL_COUNT" -gt 0 ]]; then
  exit 1
fi
exit 0
