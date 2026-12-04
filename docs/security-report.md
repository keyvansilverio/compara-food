# Relatório Executivo de Segurança — Compara Food

> **Escopo:** Auditoria AppSec, Mobile Security (OWASP MASVS), IaC/Cloud Security (OCI Always Free) e Segurança Contínua sobre o monorepo `compara-food` (`services/api`, `apps/mobile`, `infra`, `.github/workflows`).  
> **Metodologia:** Análise estática (SAST), análise de composição de software (SCA), revisão de infraestrutura como código (IaC), verificação estática OWASP MASVS e bateria dinâmica autorizada via `FastAPI TestClient` e testes de unidade/widget Flutter.

---

## 1. Resumo Executivo

A auditoria inicial identificou vulnerabilidades críticas e altas em três camadas — destaque para **account takeover via `device_fingerprint` em `POST /v1/auth/guest`**, ausência de allowlist de URLs no fluxo de **clickout** (backend e mobile), persistência de token JWT em `SharedPreferences` sem criptografia no app Flutter, CORS permissivo (`*` com `allow_credentials=True`), imagens Docker sem usuário não-root no PostGIS e regras permissivas de rede/armazenamento no Terraform OCI.

Todas as vulnerabilidades acionáveis foram remediadas e cobertas por testes automatizados regressivos e gates contínuos em CI e no script local [`scripts/security-audit.sh`](../scripts/security-audit.sh).

### Nota sobre ARTEX vs. Suíte Defensiva Equivalente Aplicada

Durante o planejamento da auditoria foi solicitado avaliar ferramentas como **ARTEX** em conjunto com **Checkov**. O **ARTEX** é um framework ofensivo de pentest autônomo orientado por LLM cujo repositório original foi retirado do ar — além disso, não se trata de um scanner SAST ou de conformidade OWASP MASVS para aplicativos Flutter/Dart.

Para atender integralmente ao objetivo de verificação de segurança de forma **transparente, determinística, reproduzível e defensiva**, adotamos uma suíte equivalente e auditável cobrindo todo o ciclo de vida:

| Domínio | Ferramenta / Controle Aplicado | Cobertura |
| :--- | :--- | :--- |
| **API Security (OWASP API Top 10)** | `pytest` + `TestClient` ([`test_security.py`](../services/api/tests/test_security.py)) | 12 testes dedicados de Auth/JWT, IDOR, LGPD, clickout SSRF/open redirect, rate limit, body limit, SQLi/NaN, CORS/headers |
| **Backend SAST & Lint** | `bandit -r app -ll` + `ruff check app tests alembic` | 3.640 linhas Python analisadas (0 achados Medium/High) |
| **Backend & Mobile SCA** | `pip-audit` + `trivy fs --scanners vuln,misconfig,secret` | Dependências Python e Dart (`pubspec.lock`) sem CVEs conhecidos |
| **Mobile Security (OWASP MASVS)** | `flutter analyze`, `flutter test` ([`security_test.dart`](../apps/mobile/test/security_test.dart)) + checks estáticos em `scripts/security-audit.sh` | Keychain/Keystore (`FlutterSecureStorage`), `allowBackup=false`, cleartext restrito a debug, allowlist de deep-link/HTTPS, `PrivacyInfo.xcprivacy` |
| **IaC & Containers** | `checkov` + `trivy config infra` + `terraform validate` | Terraform OCI, Dockerfiles, Docker Compose e GitHub Actions |

---

## 2. Modelo de Ameaças (STRIDE & Fronteiras de Confiança)

```mermaid
flowchart LR
    User["Usuário Mobile (iOS / Android)"] -->|"TLS 1.2+ / JSON"| Edge["Caddy Reverse Proxy (OCI)"]
    Edge -->|"HTTP interno + X-Real-IP"| API["FastAPI API (Uvicorn)"]
    API -->|"SQL parametrizado (SQLAlchemy)"| PG["PostgreSQL 16 + PostGIS"]
    API -->|"Cache / Heartbeat"| Redis["Redis 7 Alpine"]
    Worker["Alerts Worker"] -->|"FCM HTTP v1 (OAuth2 RS256)"| FCM["Firebase Cloud Messaging"]
    API -->|"Deep Link / Web Fallback (Allowlist)"| Apps["iFood / 99 Food / Keeta"]
```

| Ameaça (STRIDE) | Ativo / Fronteira | Vetor Identificado Antes | Mitigação Implementada |
| :--- | :--- | :--- | :--- |
| **Spoofing** | `POST /v1/auth/guest`, `/login`, `/push-token` | Emissão de JWT `user` apenas com `device_fingerprint`; reatribuição de `GuestDevice` alheio. | `/auth/guest` bloqueia com `409` se `device.user_id` existir; `/login` e `/push-token` retornam `403` se `device_fingerprint` pertencer a outro usuário; JWT valida `iss`, `aud`, `jti`, `nbf`, `iat`, `exp` e existência do sujeito no DB. |
| **Tampering** | Payloads HTTP e clickout URLs | Ausência de limite de body, allowlist de URLs de clickout ausente no backend e no Flutter. | `BodySizeLimitMiddleware` (`413 > 1 MiB`); `url_validation.py` e `DeepLinkValidator` com allowlist estrita de esquemas (`ifood`, `ninety9food`, `keeta`) e hosts HTTPS oficiais. |
| **Information Disclosure** | Armazenamento local Flutter, logs e erros | JWT/e-mail em `SharedPreferences` texto puro; `android:allowBackup` habilitado; erro bruto `DioException` na UI; headers e docs expostos em prod. | `FlutterSessionStorage` com `FlutterSecureStorage` (Keychain/Keystore); `allowBackup="false"`; `formatApiError` e handlers sanitizados; `docs_url=None` em prod; `SecurityHeadersMiddleware` + `Cache-Control: no-store` em `/v1/auth/*`. |
| **Denial of Service** | Endpoints de auth/busca e conectores | Sem rate limit em `/v1/auth/*`; sem circuit breaker nos conectores; Compose sem `limits`/`read_only`. | `RateLimitMiddleware` (janela deslizante: 20 req/min em auth, 120 req/min na API); `ConnectorRegistry` com timeout `2.5s` e circuit breaker (3 falhas → 30s aberto); Caddy `max_size 1MB`; Compose com limites de CPU/RAM. |
| **Elevation of Privilege** | Containers Docker & SSH OCI | `postgis.Dockerfile` rodava como `root`; `ssh_allowed_cidr` default `0.0.0.0/0`; containers com todas capabilities Linux. | `USER postgres` no PostGIS e `appuser` (`UID 10001`) na API; `cap_drop: [ALL]`, `no-new-privileges:true`, `read_only: true`; `PermitRootLogin no` / `PasswordAuthentication no` no cloud-init e `ssh_allowed_cidr` restrito no código versionado. |

---

## 3. Principais Achados e Correções Realizadas

### 3.1 Backend (`services/api/`)
1. **[CRÍTICO — Corrigido] Auth Bypass / Account Takeover por `device_fingerprint` (`app/api/v1/auth.py`, `app/api/deps.py`):**
   - `/v1/auth/guest` não emite mais tokens de usuário (`409 Conflict` se o dispositivo já estiver vinculado a uma conta); `/v1/auth/login` e `/v1/auth/push-token` bloqueiam (`403 Forbidden`) apropriação de `GuestDevice` pertencente a outro usuário.
   - `get_optional_actor` valida no banco se o `GuestDevice` ou `User` ainda existe e não foi migrado/excluído.
2. **[ALTO — Corrigido] Hardening de JWT, Senha e Config de Produção (`app/core/security.py`, `app/core/config.py`, `app/schemas/auth.py`):**
   - Claims completos (`iss`, `aud`, `jti`, `nbf`, `iat`, `exp`) validados na decodificação.
   - Senha mínima elevada para 8 caracteres, validação de e-mail via regex/normalização e `DUMMY_PASSWORD_HASH` contra enumeração por timing no login.
   - `Settings` bloqueia inicialização fora de `development`/`test` se `JWT_SECRET_KEY` for padrão ou `< 32` caracteres, ou se `CORS_ALLOWED_ORIGINS` contiver `*`.
3. **[ALTO — Corrigido] CORS, Security Headers, Body Limit e Rate Limiting (`app/main.py`, `app/core/middleware.py`, `app/core/rate_limit.py`):**
   - `allow_credentials=False`, origens explícitas e `TrustedHostMiddleware`.
   - `SecurityHeadersMiddleware` (`nosniff`, `DENY`, `Referrer-Policy`, `Permissions-Policy`, `CSP`, `COOP`, `CORP`, `HSTS` e `no-store` em `/v1/auth/*`).
   - `BodySizeLimitMiddleware` (`1 MiB`) e `RateLimitMiddleware` (`20/min` em auth, `120/min` na API).
4. **[MÉDIO — Corrigido] Allowlist de Clickout, IDOR e LGPD Completo (`app/core/url_validation.py`, `app/api/v1/engagement.py`, `app/api/v1/auth.py`):**
   - Validação de esquemas nativos e domínios HTTPS oficiais antes de gravar/retornar URLs de clickout.
   - Inclusão de `Favorite.owner_type == actor.owner_type` em `add_favorite`; validação de pertencimento de `canonical_menu_item_id` ao restaurante em `/v1/alerts`.
   - Migração de `ClickoutEvent` no `/v1/auth/upgrade` e limpeza integral em `DELETE /v1/auth/me`.

### 3.2 Mobile Flutter (`apps/mobile/`)
1. **[ALTO — Corrigido] Open Redirect / URI Injection em Deep Links (`lib/core/deep_link_helper.dart`):**
   - `DeepLinkValidator` aplica allowlist estrita para esquemas nativos (`ifood`, `ninety9food`, `keeta`) e fallback HTTPS restrito a `ifood.com.br`, `99app.com`, `99food.com.br`, `mykeeta.com`, `keeta.com`, rejeitando `javascript:`, `file:`, `data:`, `intent:`, `http:`, `userInfo`, portas != 443, IP literal e `..`.
2. **[ALTO — Corrigido] Armazenamento Seguro de Token/PII e TLS em Release (`lib/core/session_storage.dart`, `lib/core/api_client.dart`):**
   - `guest_access_token`, `device_fingerprint` e `user_email` migrados para `FlutterSecureStorage` (iOS Keychain / Android Keystore) com remoção de chaves legadas do `SharedPreferences`.
   - `validateApiBaseUrl` bloqueia URLs `http://` não-localhost quando `kReleaseMode == true`.
   - `formatApiError` (`lib/core/formatters.dart`) sanitiza exceções `DioException` na UI (ex.: `account_sheet.dart`).
3. **[ALTO — Corrigido] Hardening Nativo Android & iOS (`AndroidManifest.xml`, `Info.plist`, `PrivacyInfo.xcprivacy`):**
   - Android: `android:allowBackup="false"` e `android:fullBackupContent="false"`; `usesCleartextTraffic="true"` mantido estritamente em `src/debug/AndroidManifest.xml`.
   - iOS: criado `ios/Runner/PrivacyInfo.xcprivacy` (`NSPrivacyAccessedAPICategoryUserDefaults` com motivo `CA92.1`), removido `NSAllowsArbitraryLoads` amplo e restringido a `NSExceptionDomains` apenas para o IP de homologação `129.80.133.67`.

### 3.3 Infraestrutura OCI & CI/CD (`infra/`, `.github/workflows/ci.yml`)
1. **[ALTO — Corrigido] Containers Non-Root, Imagens Pinadas e Hardening Compose:**
   - `postgis.Dockerfile` (`postgres:16.16-bookworm`, `USER postgres`, `HEALTHCHECK`) e `api.Dockerfile` (`python:3.12-slim-bookworm`, `appuser` UID `10001`).
   - Todos os arquivos `docker-compose*.yml` com `no-new-privileges:true`, `cap_drop: [ALL]`, `read_only: true` + `tmpfs` (`noexec,nosuid`), limites de CPU/RAM, `healthcheck` em `caddy` e `worker`, e bind em `127.0.0.1` no ambiente local.
2. **[ALTO — Corrigido] Caddyfile & Terraform OCI Always Free:**
   - `Caddyfile`: `HSTS`, `CSP`, `Permissions-Policy`, `X-Content-Type-Options`, `X-Frame-Options`, `-Server`, `-X-Powered-By` e `request_body { max_size 1MB }`.
   - `main.tf` & `variables.tf`: `ssh_allowed_cidr` default restrito (`203.0.113.0/32`), regras VCN stateless/egress restrito, criptografia em trânsito nos boot volumes (`is_pv_encryption_in_transit_enabled = true`), IMDSv1 desabilitado (`are_legacy_imds_endpoints_disabled = true`), versionamento + lifecycle + eventos no bucket Object Storage (`NoPublicAccess`) e hardening SSHD/unattended-upgrades no `cloud-init*.yaml`.
   - Exceções documentadas com `#checkov:skip`: `CKV_OCI_3` (criptografia KMS CMK no boot volume) e `CKV_OCI_9` (KMS CMK no Object Storage), pois OCI Vault/CMK gera cobrança fora da cota Always Free (mantida criptografia gerenciada pela Oracle + criptografia AES-256-CBC no cliente via `backup-postgres.sh`).

---

## 4. Matriz de Conformidade OWASP

### 4.1 OWASP API Security Top 10 (2023)

| Categoria | Risco Aplicável ao Compara Food | Controles Implementados | Evidência / Teste |
| :--- | :--- | :--- | :--- |
| **API1: Broken Object Level Authorization (BOLA/IDOR)** | Acesso/alteração/remoção de endereços, favoritos ou alertas de outro usuário/guest. | Escopo estrito por `(owner_type, owner_id)` derivado exclusivamente do JWT validado em `get_required_actor`; validação de `canonical_menu_item_id` pertencente ao restaurante. | `test_idor_isolation_between_users` |
| **API2: Broken Authentication** | Takeover por `device_fingerprint`, JWT `alg=none`/expirado, força bruta, enumeração de e-mail. | `/auth/guest` não emite token `user` (`409`); `/login` e `/push-token` validam dono (`403`); JWT com `iss`/`aud`/`jti`/`nbf`/`exp` + checagem no DB; `scrypt` + `DUMMY_PASSWORD_HASH`; rate limit `20/min`. | `test_jwt_hardening_*`, `test_guest_endpoint_*`, `test_device_fingerprint_hijack_*` |
| **API3: Broken Object Property Level Authorization** | Injeção de campos extras ou alteração de `owner_id`/`is_sponsored`. | Schemas Pydantic v2 tipados (`extra="ignore"`/`forbid` e DTOs dedicados de saída sem expor `password_hash` ou `device_fingerprint`). | `schemas/*.py`, `test_password_validation_*` |
| **API4: Unrestricted Resource Consumption** | Payloads JSON gigantes, rajadas de login/busca, queries sem limite. | `BodySizeLimitMiddleware` (`1 MiB`), Caddy `max_size 1MB`, `RateLimitMiddleware`, `limit <= 50` na busca, `items <= 40` no carrinho. | `test_rate_limit_*`, `test_password_validation_*` (HTTP `413`) |
| **API5: Broken Function Level Authorization** | Acesso a rotas autenticadas sem sessão ou reuso de token após `DELETE /v1/auth/me`. | `get_required_actor` obrigatório nas rotas privadas + verificação ativa no DB após upgrade ou exclusão LGPD. | `test_complete_lgpd_deletion_*` |
| **API6: Unrestricted Access to Sensitive Business Flows** | Abuso de `/v1/auth/*` e geração massiva de clickouts. | Rate limiting por rota/IP (`20/min` auth, `120/min` API) + validação de listing existente no `/v1/clickout`. | `test_rate_limit_blocks_auth_brute_force_while_health_stays_up` |
| **API7: Server Side Request Forgery (SSRF)** | URLs manipuladas em `clickout` ou `fcm_token_uri`. | `validate_deep_link_url` / `validate_web_fallback_url` com allowlist de esquemas/domínios; `fcm_token_uri` validado para HTTPS. | `test_clickout_url_allowlist_blocks_open_redirect_and_uri_injection` |
| **API8: Security Misconfiguration** | `JWT_SECRET_KEY` padrão, `CORS *`, docs Swagger abertos em prod, headers ausentes. | Validador Pydantic bloqueia startup em prod com secret fraco ou CORS `*`; `docs_enabled=False` em prod; headers HTTP no FastAPI e Caddy. | `test_production_settings_*`, `test_security_headers_*`, `test_cors_*` |
| **API9: Improper Inventory Management** | Endpoints sem versionamento ou exposição acidental de schema OpenAPI. | Prefixo explícito `/v1/*`, `/health/live`, `/health/ready`; desativação de `/docs`, `/redoc`, `/openapi.json` fora de dev/test. | `app/main.py`, `app/core/config.py` |
| **API10: Unsafe Consumption of APIs** | Falha/lentidão ou URL maliciosa retornada por conectores externos de delivery. | `ConnectorRegistry` com `asyncio.wait_for(2.5s)` + circuit breaker (`3` falhas -> `30s`) + validação allowlist no retorno de `build_deep_link`. | `test_connector_registry_circuit_breaker_degrades_gracefully` |

### 4.2 OWASP MASVS (Mobile Application Security Verification Standard)

| Categoria MASVS | Requisito Aplicado | Implementação em `apps/mobile/` | Verificação |
| :--- | :--- | :--- | :--- |
| **MASVS-STORAGE-1** | Armazenamento seguro de tokens e PII | `FlutterSessionStorage` usando `FlutterSecureStorage` (Keychain/Keystore) para `guest_access_token`, `device_fingerprint` e `user_email`, limpando legado em `SharedPreferences`. | `security_test.dart` + `security-audit.sh` |
| **MASVS-STORAGE-2** | Prevenção de backup não autorizado e vazamento em UI/logs | `android:allowBackup="false"`, `android:fullBackupContent="false"`, `formatApiError` ocultando detalhes de `DioException`, zero `print`/`debugPrint` de segredos. | `AndroidManifest.xml` + `security_test.dart` |
| **MASVS-NETWORK-1** | Transporte seguro (TLS) | `validateApiBaseUrl` exige `https://` em `kReleaseMode` (exceto localhost); Android `usesCleartextTraffic="true"` isolado em `src/debug/`; iOS sem `NSAllowsArbitraryLoads`. | `api_client.dart` + `security_test.dart` |
| **MASVS-PLATFORM-1** | Validação estrita de IPC / Deep Links | `DeepLinkValidator` com allowlist de esquemas (`ifood`, `ninety9food`, `keeta`) e hosts HTTPS oficiais, bloqueando `javascript:`, `file:`, `intent:`, `userInfo` e `..`. | `deep_link_helper.dart` + `security_test.dart` |
| **MASVS-AUTH-1 / CODE-2** | Sessão guest-first resiliente e privacidade iOS | Interceptor HTTP `401` renova sessão guest automaticamente; senha `>= 8` chars; `PrivacyInfo.xcprivacy` declarando `UserDefaults` (`CA92.1`). | `account_sheet.dart`, `PrivacyInfo.xcprivacy`, `security-audit.sh` |

---

## 5. Resultados Consolidados Pós-Correção

Resultados observados na execução local após todas as correções de backend, mobile e infraestrutura:

| Ferramenta / Suíte | Comando | Resultado Pós-Correção |
| :--- | :--- | :--- |
| **Ruff (Backend Lint)** | `.venv/bin/ruff check app tests alembic` | `All checks passed!` |
| **Bandit (Backend SAST)** | `.venv/bin/bandit -r app -ll` | `No issues identified.` (0 Medium/High em 3.640 LOC) |
| **pip-audit (Backend SCA)** | `.venv/bin/pip-audit` | `No known vulnerabilities found` |
| **Pytest (Segurança + Negócio)** | `.venv/bin/pytest -v` | `22 passed` (`10` funcionais + `12` de `tests/test_security.py`) |
| **Flutter Analyze** | `flutter analyze` | `No issues found!` |
| **Flutter Test** | `flutter test` | `18` testes passando (`widget_test.dart`, `security_test.dart`, `ux_flows_test.dart`) |
| **Checkov (Infra)** | `checkov -d infra --skip-path terraform.tfvars --compact` | Terraform: `14 passed, 0 failed, 2 skipped` (`CKV_OCI_3`, `CKV_OCI_9`); Dockerfile: `16 passed, 0 failed` |
| **Checkov (CI/CD)** | `checkov -d .github/workflows --compact` | `135 passed, 0 failed, 0 skipped` |
| **Trivy Config & FS** | `trivy config infra` + `trivy fs --scanners vuln,misconfig,secret .` | `0` vulnerabilidades (`pubspec.lock`), `0` misconfigs (`api.Dockerfile`, `postgis.Dockerfile`, `oci/terraform`), `0` segredos |
| **Rotina Consolidada** | `./scripts/security-audit.sh` | **`PASS: 18 | FAIL: 0 | SKIP: 0`** |

> **Observação operacional sobre `terraform.tfvars` local:** o arquivo gitignored `infra/oci/terraform/terraform.tfvars` local contém `ssh_allowed_cidr = "0.0.0.0/0"` para testes manuais; antes de executar `terraform apply` em produção, restrinja para o CIDR `/32` da estação administrativa (o código versionado em `variables.tf` e `terraform.tfvars.example` já usa `203.0.113.0/32` como padrão seguro).

---

## 6. Checklist Pré-Produção (OCI, App Store e Google Play)

- [ ] **Domínio HTTPS & Caddy:** Apontar DNS (`DOMAIN_NAME`) para a VM OCI, validar emissão de certificado Let's Encrypt e remover o IP HTTP `129.80.133.67` de `NSExceptionDomains` em `apps/mobile/ios/Runner/Info.plist`.
- [ ] **Build Mobile de Release:** Compilar com `--dart-define=API_BASE_URL=https://api.comparafood.com.br` (validado automaticamente por `validateApiBaseUrl` em `kReleaseMode`).
- [ ] **Segredos de Produção (`.env`):** Definir `APP_ENV=production`, `JWT_SECRET_KEY` aleatória (>= 48 bytes), `POSTGRES_PASSWORD` forte, `CORS_ALLOWED_ORIGINS` explícito, `TRUSTED_HOSTS` explícito e `BACKUP_ENCRYPTION_KEY`.
- [ ] **Acesso Administrativo OCI:** Alterar `ssh_allowed_cidr` em `infra/oci/terraform/terraform.tfvars` para `<seu-ip-fixo>/32` e confirmar `backup-postgres.sh` agendado no `cron`.
- [ ] **Publicação nas Lojas (LGPD & Privacidade):**
  - Validar fluxo **Excluir meus dados / conta (LGPD)** (`DELETE /v1/auth/me`) exigido pela Apple App Review (Guideline 5.1.1(v)) e Google Play Data Safety.
  - Declarar coleta mínima (localização aproximada/precisa para cálculo de frete em SP, e-mail opcional) e incluir `PrivacyInfo.xcprivacy` no bundle iOS.
  - Configurar keystore de assinatura Android (Play App Signing) e certificado de distribuição Apple fora do repositório.
