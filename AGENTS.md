# Compara Food — Contexto e Regras do Projeto

## Visão Geral
Aplicativo mobile (**Android e iOS em Flutter**) para comparação de delivery em **São Paulo** entre **iFood**, **99 Food** e **Keeta**, com backend modular em **Python (FastAPI) + PostgreSQL/PostGIS + Redis**, estruturado em containers Docker multi-arch (`linux/arm64` / `linux/amd64`) para rodar no plano **Always Free da Oracle Cloud Infrastructure (OCI)**.

## Documentação Principal
- Especificação completa: `docs/compara-food-spec.md`
- Guia de deploy OCI Always Free: `docs/oci-always-free-deploy.md`
- Relatório executivo de segurança (OWASP API/MASVS, SAST, SCA, IaC): `docs/security-report.md`
- Revisão de arquitetura e design (Backend, Mobile e OCI): `docs/architecture-review.md`

## Convenções e Arquitetura
- **Valores monetários:** sempre armazenados e trafegados em **centavos (`int`)**.
- **Conectores desacoplados:** toda integração com plataformas deve implementar `DeliveryPlatformConnector` em `services/api/app/connectors/base.py`. Atualmente opera via `SimulatedSPConnector` com seed realista de SP (`services/api/app/seed/sp_catalog.py`).
- **Acesso *guest-first*:** não exigir login para buscar ou simular carrinhos (`POST /v1/auth/guest`, upgrade opcional em `POST /v1/auth/upgrade`, exclusão LGPD em `DELETE /v1/auth/me`).
- **Push Notifications (FCM HTTP v1):** cliente em `services/api/app/services/push.py` consumido por `services/api/app/worker/alerts_worker.py` (modo simulado por padrão quando `FCM_ENABLED=false`).
- **Compatibilidade OCI Always Free:** manter Dockerfiles compatíveis com `linux/arm64` (`VM.Standard.A1.Flex`), respeitando limites de memória e storage.
- **Git e Commits:** após qualquer nova alteração validada no repositório, criar commit claro na branch atual (e executar `git push` quando o remote `origin` estiver conectado ao GitHub `https://github.com/keyvansilverio/compara-food`).
- **Integrações Externas (One CLI):** o One CLI (`one`, instalado em `/opt/homebrew/bin/one`) está disponível nesta máquina para interagir com 1000+ plataformas de terceiros (Gmail, Slack, Shopify, HubSpot, Stripe, GitHub, etc.) via API. Sempre que for necessário interagir com serviços ou plataformas externas, utilizar a skill `one` e o workflow do CLI (`one list` → `one actions find` → `one actions execute`).

## Estado Atual e Comandos de Verificação
- **Auditoria Consolidada de Segurança:**
  - `./scripts/security-audit.sh` (`PASS: 18 | FAIL: 0 | SKIP: 0` — executa `ruff`, `bandit`, `pip-audit`, `pytest`, `flutter analyze`, `flutter test`, checks estáticos OWASP MASVS, higiene Git, `checkov` e `trivy`).
- **Backend (`services/api`):**
  - Lint: `.venv/bin/ruff check app tests alembic`
  - SAST & SCA: `.venv/bin/bandit -r app -ll` e `.venv/bin/pip-audit`
  - Testes (`22` casos cobrindo auth/LGPD, endereços SP, busca, simulador de carrinho, clickout, favoritos, histórico, alertas, worker/push FCM e suíte OWASP API Top 10 em `tests/test_security.py`): `.venv/bin/pytest -v`
  - Migração e seed: `alembic upgrade head && python -m app.seed.run_seed`
- **Mobile (`apps/mobile`):**
  - Validado com `flutter pub get`, `flutter analyze` (`No issues found!`) e `flutter test` (`18` testes passando, incluindo `test/security_test.dart` e `test/ux_flows_test.dart`).
  - iOS (Mac mini M4 / Apple Silicon): Xcode `27.2` + CocoaPods `1.17.0`; build validado com `flutter build ios --simulator --debug --dart-define=API_BASE_URL=http://129.80.133.67` e execução ao vivo no simulador `iPhone 18 Pro` (`flutter run -d "iPhone 18 Pro" --dart-define=API_BASE_URL=http://129.80.133.67`).
  - Android (Mac mini M4 / Apple Silicon): OpenJDK `21.0.13.1` + Android SDK API `36` (`~/Library/Android/sdk`, `build-tools;36.0.0`, `emulator` `37.3.10.0`, AVD ARM64 `ComparaFood_Pixel_8`); build validado com `flutter build apk --debug --dart-define=API_BASE_URL=http://129.80.133.67` e execução ao vivo em `emulator-5554` (`flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://129.80.133.67`).
- **Infra (`infra/`):**
  - Compose local (`infra/compose/docker-compose.yml`), produção OCI (`infra/compose/docker-compose.oci.yml`) e scripts em `infra/oci/` (`bootstrap-vm.sh`, `backup-postgres.sh`, `smoke-test.sh`).
  - Validação IaC: `checkov -d infra --skip-path terraform.tfvars --compact`, `checkov -d .github/workflows --compact`, `trivy config infra` e `terraform -chdir=infra/oci/terraform validate`.
