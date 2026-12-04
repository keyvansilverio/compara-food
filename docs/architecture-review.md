# Revisão de Arquitetura e Design — Compara Food

> **Objetivo:** Documentar as decisões arquiteturais, padrões de engenharia, invariantes de negócio e referências de design aplicadas nas camadas **Backend (FastAPI)**, **Mobile (Flutter)** e **Infraestrutura (OCI Always Free)** do Compara Food.

---

## 1. Visão Sistêmica e Princípios Fundamentais

O **Compara Food** é um comparador de preços e prazos de entrega em São Paulo integrando **iFood**, **99 Food** e **Keeta**. Toda a arquitetura é guiada por quatro invariantes estruturais:

1. **Precisão monetária absoluta em centavos (`int`):** nenhum valor financeiro (preço, promoção, frete, taxa de serviço, pedido mínimo ou economia) utiliza ponto flutuante (`float`/`double`), eliminando erros de arredondamento tanto no backend Python/SQL quanto no client Dart.
2. **Experiência *Guest-First* com upgrade sem perda de estado:** o usuário compara ofertas, salva endereços, favoritos, histórico e alertas imediatamente com uma sessão anônima vinculada ao dispositivo (`POST /v1/auth/guest`), podendo migrar esses registros atomicamente para uma conta (`POST /v1/auth/upgrade`) ou excluí-los integralmente (`DELETE /v1/auth/me`).
3. **Desacoplamento por conectores:** o núcleo de comparação desconhece detalhes de APIs externas e consome exclusivamente o contrato abstrato `DeliveryPlatformConnector`.
4. **Custo zero previsível em OCI Always Free:** imagens multi-arch (`linux/arm64` e `linux/amd64`), baixo footprint de RAM/storage e duas topologias suportadas (`micro_dual` e `ampere_single`).

---

## 2. Arquitetura do Backend (`services/api/`)

### 2.1 Organização em Camadas

| Camada | Módulos Principais | Responsabilidade |
| :--- | :--- | :--- |
| **HTTP & Middlewares** | `app/main.py`, `app/core/middleware.py`, `app/core/rate_limit.py`, `app/core/errors.py` | Roteamento `/v1`, correlação (`X-Correlation-ID`), headers de segurança, CORS explícito, `TrustedHostMiddleware`, rate limiting (`RateLimitMiddleware`), proteção contra payloads grandes (`BodySizeLimitMiddleware`) e handlers de erro estruturados. |
| **APIs & Dependências** | `app/api/v1/*.py`, `app/api/deps.py`, `app/schemas/*.py` | Validação rigorosa de entrada/saída com Pydantic v2 e extração/verificação ativa de sessão (`ActorContext`: `guest` ou `user`) no banco. |
| **Serviços de Domínio** | `app/services/{comparison,cart,clickout,geo,push}.py` | Agregação comparativa por restaurante, simulação de carrinho multi-itens com regra de frete grátis e pedido mínimo, registro de clickouts com validação allowlist, geocodificação em SP e cliente FCM HTTP v1. |
| **Hub de Conectores** | `app/connectors/{base,simulated,registry}.py` | Interface `DeliveryPlatformConnector`, implementação `SimulatedSPConnector` e orquestração concorrente via `ConnectorRegistry`. |
| **Persistência & Worker** | `app/models/entities.py`, `app/core/database.py`, `app/worker/alerts_worker.py` | Modelos SQLAlchemy 2.0, migrações Alembic e worker periódico de alertas de queda de preço/frete grátis com cooldown e heartbeat Redis. |

### 2.2 Pipeline de Middlewares e Resiliência

Em `app/main.py`, a ordem de execução na entrada da requisição segue o padrão de defesa em profundidade:

1. `CorrelationIdMiddleware` — valida ou gera `X-Correlation-ID` (`^[A-Za-z0-9._-]{1,64}$`) propagando via `ContextVar` para logs JSON estruturados.
2. `SecurityHeadersMiddleware` — aplica `nosniff`, `DENY`, `Referrer-Policy`, `Permissions-Policy`, `CSP`, `COOP`, `CORP`, `HSTS` e `Cache-Control: no-store` em rotas `/v1/auth/*`.
3. `TrustedHostMiddleware` (quando `TRUSTED_HOSTS` configurado) e `CORSMiddleware` (origens explícitas, `allow_credentials=False`).
4. `RateLimitMiddleware` — janela deslizante em memória por IP/rota (`20 req/min` em login/upgrade/guest, `120 req/min` nos demais endpoints, `/health/*` isento).
5. `BodySizeLimitMiddleware` — rejeita requisições acima de `1 MiB` (`413 Payload Too Large`) antes do parsing JSON.

Nos conectores externos, `ConnectorRegistry` (`app/connectors/registry.py`) consulta as plataformas em paralelo via `asyncio.gather(..., return_exceptions=True)` com timeout de `2.5s` por chamada (`asyncio.wait_for`) e **circuit breaker** por plataforma (`failure_threshold=3`, `recovery_seconds=30.0`), garantindo degradação graciosa: caso uma plataforma falhe ou entre em circuito aberto, `SearchResponse.degraded_platforms` informa o app sem derrubar a comparação das demais.

### 2.3 Identidade Guest-First, Integridade Referencial e LGPD

- **Isolamento de sessão:** `get_optional_actor` valida o token JWT (`HS256`, claims `sub`, `owner_type`, `iss`, `aud`, `jti`, `nbf`, `iat`, `exp`) e confirma no banco que o `GuestDevice` (ainda não migrado) ou `User` existe, invalidando imediatamente tokens antigos após upgrade ou exclusão.
- **Anti-takeover por dispositivo:** `POST /v1/auth/guest` bloqueia (`409`) solicitações para `device_fingerprint` já vinculado a uma conta; `/login` e `/push-token` retornam `403` se o `device_fingerprint` pertencer a outro usuário.
- **Exclusão LGPD completa (`DELETE /v1/auth/me`):** remove `UserAddress`, `Favorite`, `SearchHistory`, `PriceAlert`, `ClickoutEvent` (inclusive migrados durante o `/upgrade`), `GuestDevice` e `User` em uma transação atômica.

---

## 3. Arquitetura do App Mobile Flutter (`apps/mobile/`)

### 3.1 Estrutura *Feature-First* e Desacoplamento

```text
apps/mobile/lib/
├── app.dart                                  # GoRouter (/ , /restaurant/:id , /cart , /engagement)
├── main.dart                                 # ProviderScope + inicialização do tema
├── core/
│   ├── api_client.dart                       # Dio + validação HTTPS em release + single-flight guest auth + retry 401
│   ├── session_storage.dart                  # Abstração SessionStorage (FlutterSecureStorage vs InMemorySessionStorage)
│   ├── deep_link_helper.dart                 # DeepLinkValidator (allowlist) + launchValidatedPlatformUrls
│   ├── repositories/compara_repository.dart  # Camada de acesso REST desacoplada da UI
│   ├── cart_estimator.dart                   # Cálculo local de menor total e economia em centavos (int)
│   ├── formatters.dart                       # formatBrlFromCents, formatDistanceKm, formatEtaRange, formatApiError
│   ├── models.dart, theme.dart, food_visuals.dart
│   └── widgets/{floating_cart_bar,skeleton_loader,state_views}.dart
└── features/
    ├── location/                             # Estado e modal de endereço/CEP em SP
    ├── search/                               # Busca unificada com debounce (350ms), filtros e cards comparativos
    ├── restaurant/                           # Cardápio comparativo por item + filtros de categoria + barra flutuante
    ├── cart_simulator/                       # Simulador multi-itens com breakdown, pedido mínimo e economia
    ├── engagement/                           # Favoritos, histórico de buscas e alertas de preço/frete
    └── auth/                                 # Bottom sheet guest-first, upgrade/login opcional e exclusão LGPD
```

### 3.2 Padrões de Estado, Segurança e UX

- **Gerenciamento de estado (`flutter_riverpod`):** filtros de busca (`searchFilterProvider`), localização (`locationProvider`) e carrinho (`cartProvider`) são imutáveis via `StateNotifier`; o carrinho reinicia automaticamente ao trocar de restaurante para manter a comparação justa.
- **Resiliência de rede e sessão:** `ComparaApiClient` serializa chamadas simultâneas de `ensureGuestSession()` com um lock `_pendingGuestAuth` (evitando rajadas duplicadas de `/v1/auth/guest` na abertura do app) e possui interceptor de retry único em HTTP `401` para renovar sessão expirada/revogada.
- **Armazenamento seguro:** tokens JWT, `device_fingerprint` e `user_email` residem em `FlutterSecureStorage` (iOS Keychain / Android Keystore) via `SessionStorage`, facilitando testes unitários determinísticos com `InMemorySessionStorage`.
- **Design System & Acessibilidade:** paleta inspirada no Toastr combinada com Material 3 e Apple HIG; cores distintas por plataforma (`iFood`, `99 Food`, `Keeta`); esqueletos animados no carregamento; empty/error states com ação de retry; busca com debounce de `350ms`; barra inferior flutuante na tela do restaurante exibindo itens e economia estimada; layouts responsivos testados em `320px` sem overflow e `Semantics` para leitores de tela.

---

## 4. Arquitetura de Infraestrutura OCI Always Free (`infra/`)

### 4.1 Topologias Suportadas

| Modo (`deployment_mode`) | Compute | Volumes & Storage | Uso de Memória / Serviços |
| :--- | :--- | :--- | :--- |
| **`micro_dual`** *(padrão)* | 2x `VM.Standard.E2.1.Micro` (AMD64, 1 GB RAM cada + swap 2 GB) | `data-vm` Boot 100 GB (`/data/postgres`) + `app-vm` Boot 50 GB = **150 GB** (`<= 200 GB` Always Free) | `data-vm`: PostGIS (`600M`) + Redis (`160M`); `app-vm`: Caddy (`128M`) + API (`450M`) + Worker (`256M`), comunicando via IP privado na VCN (`10.0.1.0/24`). |
| **`ampere_single`** | 1x `VM.Standard.A1.Flex` (ARM64, 2–4 OCPUs, 12–24 GB RAM) | Boot 50 GB + Block Volume `/data/postgres` 100 GB = **150 GB** (`<= 200 GB`) | Stack unificada em `docker-compose.oci.yml` (Caddy, API, Worker, PostGIS, Redis). |

### 4.2 Hardening de Containers, Rede e Backup

- **Edge & Transporte:** `Caddyfile` termina TLS automático (ACME), comprime respostas (`zstd`, `gzip`), limita corpos a `1MB`, remove cabeçalhos `Server`/`X-Powered-By`, aplica headers de segurança HTTP e repassa `X-Real-IP` com health check ativo (`/health/ready`).
- **Isolamento de Containers:** todos os containers rodam como usuários não-root (`appuser` UID `10001` e `postgres`), `no-new-privileges:true`, `cap_drop: [ALL]`, `read_only: true` com `tmpfs` (`noexec,nosuid`), limites explícitos de CPU/memória e versões de imagem fixadas (`postgres:16.16-bookworm`, `python:3.12-slim-bookworm`, `caddy:2.11.9-alpine`, `redis:7.4.12-alpine`).
- **Rede & Persistência OCI:** VCN com regras stateless para portas públicas `80`/`443` e SSH restrito por `ssh_allowed_cidr`, tráfego interno `5432`/`6379` limitado a `10.0.1.0/24`, boot volumes com criptografia em trânsito e IMDSv1 desabilitado, e bucket Object Storage privado (`NoPublicAccess`) com versionamento e ciclo de vida de 30 dias recebendo backups compactados e criptografados (`AES-256-CBC` via `infra/oci/backup-postgres.sh`).
- **Automação Contínua (`.github/workflows/ci.yml` & `scripts/security-audit.sh`):** pipeline com `permissions: contents: read`, actions pinadas por commit SHA e jobs paralelos de testes/lint (`api-tests`, `mobile-tests`), segurança de aplicação/SCA (`api-security`: `bandit`, `pip-audit`), segurança IaC (`iac-security`: `checkov`, `trivy`, `terraform validate`, `docker compose config`) e validação de build multi-arch (`linux/arm64,linux/amd64`).

---

## 5. Evoluções Arquiteturais Recomendadas (Pós-v1)

1. **Rate Limiter Distribuído em Redis:** o `InMemorySlidingWindowLimiter` atende perfeitamente instâncias com 1 processo; ao escalar para múltiplos workers Uvicorn (`--workers 2..4`), migrar o backend do rate limiter para Redis (`INCR` + `EXPIRE` / Lua script) garante cota global consistente entre workers.
2. **Consultas Geoespaciais Nativas em PostGIS (`ST_DWithin` + `pg_trgm`):** com o crescimento do catálogo além do seed inicial de São Paulo, substituir a filtragem Haversine em memória em `app/services/comparison.py` por consultas PostGIS indexadas (`GIST`) e busca textual `pg_trgm` em SQL.
3. **Conectores Reais & Cache de Cotações:** implementar adaptadores específicos sobre `DeliveryPlatformConnector` com cache curto em Redis por geohash (`3–10 min`) e renovação incremental de cardápio.
4. **Verificação de E-mail / OAuth Social:** adicionar confirmação de e-mail ou Sign in with Apple/Google no fluxo `/v1/auth/upgrade` para recuperação de senha e maior confiança em contas sincronizadas.
