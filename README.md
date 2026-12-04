# Compara Food

Comparador mobile (**Android e iOS em Flutter**) para pesquisar preços totais, taxas de entrega, pedido mínimo, prazos e simular carrinhos entre **iFood**, **99 Food** e **Keeta** em São Paulo.

Arquitetura preparada para rodar com custo zero no plano **Always Free da Oracle Cloud Infrastructure (OCI)** (`VM.Standard.A1.Flex` ARM64).

## Estrutura do Projeto

- [`apps/mobile`](apps/mobile): App Flutter (Android & iOS) com arquitetura *feature-first*, Riverpod, GoRouter, simulador de carrinho e deep links.
- [`services/api`](services/api): Backend FastAPI (Python 3.12), modelos SQLAlchemy 2.0 + Alembic, conectores modulares (`iFood`, `99 Food`, `Keeta`) com seed realista de São Paulo e worker assíncrono de alertas.
- [`infra/docker`](infra/docker) e [`infra/compose`](infra/compose): Containers multi-arch (`linux/arm64` / `linux/amd64`), PostGIS nativo e Caddy HTTPS.
- [`docs/compara-food-spec.md`](docs/compara-food-spec.md): Especificação técnica e de produto completa.
- [`docs/oci-always-free-deploy.md`](docs/oci-always-free-deploy.md): Guia de provisionamento e deploy na OCI Always Free.

## Início Rápido (Local)

### 1. Subir Backend + PostGIS + Redis via Docker
```bash
cp .env.example .env
docker compose -f infra/compose/docker-compose.yml up --build
```
A API estará disponível em `http://localhost:8000` (Swagger em `http://localhost:8000/docs`).

### 2. Rodar Backend e Testes sem Docker (Python 3.12+)
```bash
cd services/api
python3.12 -m venv .venv
source .venv/bin/activate
pip install -e ".[dev]"
pytest
uvicorn app.main:app --reload
```

### 3. Rodar App Flutter
```bash
cd apps/mobile
flutter pub get
flutter test
flutter run --dart-define=API_BASE_URL=http://localhost:8000
```
