# Compara Food

Comparador mobile (**Android e iOS em Flutter**) para pesquisar preços totais, taxas de entrega, pedido mínimo, prazos e simular carrinhos entre **iFood**, **99 Food** e **Keeta** na cidade de São Paulo.

Projetado para operar com **custo zero** no plano **Always Free da Oracle Cloud Infrastructure (OCI)**, com infraestrutura declarativa via Terraform, containers multi-arch (`linux/arm64` e `linux/amd64`), backend FastAPI + PostgreSQL/PostGIS + Redis e notificações push via Firebase Cloud Messaging (HTTP v1).

---

## Principais Funcionalidades

- **Guest-first sem fricção:** busca por CEP/endereço em São Paulo, comparação de restaurantes/pratos e simulação de carrinhos sem exigir cadastro prévio; upgrade de conta (`POST /v1/auth/upgrade`), login multi-dispositivo e exclusão LGPD (`DELETE /v1/auth/me`) opcionais.
- **UI Mobile inspirada no Toastr (`apps/mobile`):**
  - Tela inicial com seletor de bairro em SP, carrossel de ofertas e grade visual **"O que você quer hoje?"** por culinária.
  - Cardápio comparado com busca local de pratos, ofertas unificadas das 3 plataformas, preços promocionais e stepper inline (`ADICIONAR` / `− N +`).
  - Simulador de carrinho mostrando economia potencial, breakdown expansível (`Subtotal`, `Entrega`, `Taxa de serviço`, `Pedido mínimo`), itens indisponíveis e handoff direto via deep link (`/v1/clickout`).
- **Conectores desacoplados (`DeliveryPlatformConnector`):** consultas paralelas com timeout/circuit breaker exibindo aviso de instabilidade quando uma plataforma degrada (`degraded_platforms`).
- **Worker de Alertas + Push FCM HTTP v1:** monitoramento periódico de queda de preço e frete baixo/grátis com envio de push OAuth2 RS256, cooldown configurável, limpeza de tokens inválidos e modo simulado em desenvolvimento (`FCM_ENABLED=false`).

---

## Arquitetura do Sistema

![Arquitetura do Compara Food](docs/architecture.svg)

### Fluxo Lógico (Mermaid)

```mermaid
flowchart TB
    Mobile["App Flutter (Android & iOS)\nRiverpod · GoRouter · Dio"]
    Caddy["Caddy 2\nReverse Proxy / TLS"]
    API["FastAPI API\nBusca · Carrinho · Auth · Clickout"]
    Worker["Alerts Worker\nPreços & Frete Grátis"]
    PG[("PostgreSQL 16 + PostGIS\n+ pg_trgm")]
    Redis[("Redis 7\nCache & Heartbeat")]
    Obj[("OCI Object Storage\nBackups Criptografados")]
    FCM["FCM HTTP v1\nPush Notifications"]
    Apps["Apps Destino\niFood · 99 Food · Keeta"]

    Mobile -->|HTTPS / REST| Caddy --> API
    API --> PG
    API --> Redis
    Worker --> PG
    Worker --> Redis
    Worker -->|OAuth2 RS256| FCM -.->|Deep Link /restaurant/:id| Mobile
    PG -.->|pg_dump diário| Obj
    Mobile -.->|POST /v1/clickout| Apps
```

### Topologia e Arquitetura de Infraestrutura (OCI Always Free)

![Arquitetura de Infraestrutura OCI Always Free](docs/infra-architecture.svg)

| Modo Terraform (`deployment_mode`) | Recursos Provisionados | Uso Always Free |
| :--- | :--- | :--- |
| **`micro_dual`** *(padrão)* | 2x `VM.Standard.E2.1.Micro` (`app-vm` 50 GB com Caddy + API + Worker; `data-vm` 100 GB com PostGIS + Redis isolados na VCN `10.0.1.0/24`) + Bucket Object Storage | **2/2 Micro VMs**, **150/200 GB** storage |
| **`ampere_single`** *(opcional)* | 1x `VM.Standard.A1.Flex` ARM64 (2–4 OCPUs, 12–24 GB RAM) rodando toda a stack + Block Volume 100 GB + Bucket Object Storage | **2–4 OCPUs / 12–24 GB**, **150/200 GB** storage |

---

## Estrutura do Projeto

- [`apps/mobile`](apps/mobile): App Flutter (*feature-first*, Riverpod, GoRouter, Dio, `FlutterSecureStorage`, UI inspirada no Toastr, deep links com allowlist e `18` testes automatizados).
- [`services/api`](services/api): Backend FastAPI (Python 3.12), SQLAlchemy 2.0 + Alembic, conectores modulares (`SimulatedSPConnector` com seed realista de SP), cliente FCM HTTP v1, worker de alertas, hardening OWASP API Top 10 e `22` testes pytest.
- [`infra/docker`](infra/docker) e [`infra/compose`](infra/compose): Dockerfiles multi-arch (`linux/arm64` / `linux/amd64`), PostGIS nativo, Caddy HTTPS e composes para dev (`docker-compose.yml`), VM única OCI (`docker-compose.oci.yml`) e topologia Dual Micro (`docker-compose.oci-data.yml` + `docker-compose.oci-app.yml`).
- [`infra/oci`](infra/oci): Scripts operacionais (`bootstrap-vm.sh`, `backup-postgres.sh`, `smoke-test.sh`) e stack Terraform em [`infra/oci/terraform`](infra/oci/terraform).
- [`scripts/security-audit.sh`](scripts/security-audit.sh): Rotina consolidada de segurança contínua (`ruff`, `bandit`, `pip-audit`, `pytest`, `flutter analyze`, `flutter test`, checks OWASP MASVS, higiene Git, `checkov` e `trivy`).
- [`docs/compara-food-spec.md`](docs/compara-food-spec.md): Especificação técnica e de produto completa.
- [`docs/oci-always-free-deploy.md`](docs/oci-always-free-deploy.md): Guia passo a passo de provisionamento e deploy na OCI Always Free.
- [`docs/security-report.md`](docs/security-report.md): Relatório executivo de segurança (modelo STRIDE, OWASP API Top 10, OWASP MASVS, Checkov, Trivy, Bandit e checklist pré-produção).
- [`docs/architecture-review.md`](docs/architecture-review.md): Revisão de arquitetura e design aplicada ao backend, mobile e OCI.

---

## Início Rápido (Local)

### 1. Subir Backend + PostGIS + Redis + Worker via Docker
```bash
cp .env.example .env
docker compose -f infra/compose/docker-compose.yml up --build
```
A API estará disponível em `http://localhost:8000` (Swagger em `http://localhost:8000/docs`).

### 2. Rodar Backend, Lint, Segurança e Testes sem Docker (Python 3.12+)
```bash
cd services/api
python3.12 -m venv .venv
source .venv/bin/activate
pip install -e ".[dev]"
ruff check app tests alembic
bandit -r app -ll
pip-audit
pytest -v
uvicorn app.main:app --reload
```

### 3. Rodar Auditoria de Segurança Consolidada
```bash
./scripts/security-audit.sh
```

### 3. Rodar App Flutter, Análise e Testes
```bash
cd apps/mobile
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=API_BASE_URL=http://localhost:8000

# iOS Simulator conectado à API OCI (macOS / Apple Silicon)
flutter run -d "iPhone 18 Pro" --dart-define=API_BASE_URL=http://129.80.133.67

# Android Emulator ARM64 conectado à API OCI (macOS / Apple Silicon)
flutter emulators --launch ComparaFood_Pixel_8
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://129.80.133.67
```

---

## Deploy na Oracle Cloud Always Free

Consulte o guia completo em [`docs/oci-always-free-deploy.md`](docs/oci-always-free-deploy.md):

```bash
oci session authenticate --region us-ashburn-1 --profile-name compara-food
cd infra/oci/terraform
cp terraform.tfvars.example terraform.tfvars
# Informe seu compartment_ocid em terraform.tfvars
terraform init
terraform apply
```

Após subir a stack na OCI, valide os endpoints públicos com:
```bash
./infra/oci/smoke-test.sh "http://<IP_OU_DOMINIO>"
```
