# Compara Food — Especificação Técnica e de Produto (v1.0)

> **Resumo Executivo:** Aplicativo mobile cross-platform (**Android e iOS em Flutter**) apoiado por um backend modular (**Python / FastAPI + PostgreSQL/PostGIS + Redis**) em containers **Docker** multi-arch (`linux/arm64` / `linux/amd64`), otimizado para rodar com custo zero no plano **Always Free da Oracle Cloud Infrastructure (OCI)**, focado na comparação de preços totais, taxas, prazos e carrinhos entre **iFood**, **99 Food** e **Keeta** na cidade de São Paulo.

---

## 1. Visão do Produto e Princípios

### 1.1 Proposta de Valor
O usuário em São Paulo informa seu endereço (ou usa GPS) e encontra, em um único lugar, quanto custa pedir um prato ou carrinho completo no **iFood**, na **99 Food** e na **Keeta** — considerando **preço do item + taxa de entrega + taxas de serviço + pedido mínimo + tempo estimado** — e segue com um toque (via *deep link*) para concluir o pedido no app escolhido.

### 1.2 Princípios de Design e Negócio
1. **Guest-first (sem fricção):** O usuário abre o app, informa CEP/endereço em SP e já compara imediatamente. Login é **opcional** (ativado apenas se quiser sincronizar favoritos, histórico e alertas entre dispositivos).
2. **Transparência de preço:** Sempre exibir a composição do valor (*subtotal + frete + taxa de serviço*) e o horário da última atualização da cotação (`updated_at`), deixando claro que o checkout ocorre na plataforma de destino.
3. **Arquitetura desacoplada por conectores:** O core nunca depende diretamente do formato interno do iFood, 99 Food ou Keeta. Toda origem entra via interface padronizada (`DeliveryPlatformConnector`). Na v1, operamos com um provedor simulado realista de São Paulo (`SimulatedSPConnector`), pronto para plugar APIs oficiais, parcerias ou feeds autorizados no futuro.
4. **Monetização nativa e ética:** Suporte desde a base para links de afiliado (`clickout_events`) e posicionamento patrocinado claramente identificado com selo **"Patrocinado"**.

---

## 2. Arquitetura do Sistema

```mermaid
flowchart TB
    subgraph Mobile["App Mobile (Flutter - Android & iOS)"]
        UI["Telas: Busca, Comparação, Carrinho, Alertas"]
        Local["Cache Local + Sessão Guest/JWT"]
    end

    subgraph Edge["Infraestrutura Docker Agnóstica"]
        API["Backend API (FastAPI + Uvicorn)"]
        Worker["Worker Assíncrono (ARQ / Celery)"]
        Connectors["Hub de Conectores (iFood | 99 Food | Keeta)"]
    end

    subgraph Data["Persistência e Mensageria"]
        PG["PostgreSQL + PostGIS + pg_trgm"]
        Redis["Redis (Cache de Cotações, Rate Limit, Fila)"]
    end

    subgraph External["Serviços Externos e Lojas"]
        Push["FCM / APNs (Push Alerts)"]
        Telemetry["OpenTelemetry / Sentry"]
        Apps["Apps Destino: iFood, 99 Food, Keeta (Deep Links)"]
    end

    UI --> API
    Local --> UI
    API --> Redis
    API --> PG
    API --> Connectors
    Worker --> Connectors
    Worker --> PG
    Worker --> Redis
    Worker --> Push
    API --> Telemetry
    UI -. "Deep Link / Fallback Web" .-> Apps
```

### Decisões Arquiteturais
- **Backend FastAPI (Python 3.12+):** Tipagem estrita com Pydantic v2, alta performance async para consultar conectores em paralelo (`asyncio.gather`) e gerar documentação OpenAPI automática.
- **PostgreSQL + PostGIS + `pg_trgm`:** Consultas geoespaciais por raio/polígono em São Paulo e busca textual tolerante a erros de digitação em português (ex.: *"açai"*, *"hamburguer"*, *"temaki"*).
- **Redis:** Cache de curto TTL (ex.: 3 a 10 min) para cotações de frete/ETA por região (geohash), rate limiting de endpoints públicos e broker de tarefas do Worker.
- **Containers Agnósticos:** `Dockerfile` multi-stage enxuto + `docker-compose.yml` para desenvolvimento e deploy direto em Cloud Run, AWS ECS, Railway ou Fly.io.

---

## 3. Estratégia de Conectores e Matching entre Plataformas

### 3.1 Contrato dos Conectores (`DeliveryPlatformConnector`)
Cada plataforma implementa uma interface Python única:

| Método | Responsabilidade |
| :--- | :--- |
| `search_stores(lat, lng, query, filters)` | Retorna lojas disponíveis para aquela coordenada em SP com ETA, taxa base e pedido mínimo. |
| `get_store_menu(external_store_id)` | Retorna categorias, itens, preços, promoções e modificadores obrigatórios/opcionais. |
| `quote_cart(external_store_id, items, lat, lng)` | Simula ou consulta subtotal, frete dinâmico, taxa de serviço e validade do pedido mínimo. |
| `build_deep_link(external_store_id, external_item_id, affiliate_ctx)` | Monta URI de app nativo (`scheme` / Universal Link) + URL web fallback com parâmetros de afiliado. |
| `health_check()` | Verifica disponibilidade e latência do conector para circuit breaker. |

### 3.2 Estratégia de Dados (Fase Inicial vs. Produção Real)
- **Fase Inicial (v1):** `SimulatedSPConnector` populado com um dataset realista de São Paulo (bairros como Pinheiros, Jardins, Vila Mariana, Moema, Bela Vista, Itaim Bibi, Tatuapé e Santana), simulando variações reais entre as três plataformas: diferença de preço no mesmo prato, frete grátis condicional, taxa de serviço e tempos distintos de entrega.
- **Evolução para Dados Reais:** A arquitetura permite ativar conectores reais via *feature flag* por plataforma ou bairro, além de suportar **circuit breaker** (se uma plataforma falhar ou exceder o timeout de 2,5s, o comparador exibe as demais com aviso de indisponibilidade temporária daquela fonte).

### 3.3 Entity Resolution (Matching de Restaurantes e Pratos)
Um dos maiores desafios técnicos de um comparador é garantir que o restaurante e o item exibidos sejam equivalentes nas 3 plataformas:
1. **Matching de Restaurante (`canonical_restaurants`):**
   - Proximidade geográfica (PostGIS `ST_DWithin` <= 120m) + normalização de nome (`unidecode`, remoção de sufixos de bairro) + similaridade `pg_trgm` (>= 0.75) + telefone/CNPJ quando disponível.
   - Armazenamento do `match_confidence` (0.0 a 1.0) em `platform_listings`.
2. **Matching de Cardápio (`canonical_menu_items`):**
   - Normalização de título e descrição + peso/tamanho (ex.: *"350ml"*, *"500g"*, *"Combo"*) + categoria.
   - Quando um item existe em 2 plataformas e não na 3ª, o simulador de carrinho deixa explícito **"Item indisponível nesta plataforma"** em vez de distorcer o total.

---

## 4. Modelo de Dados (PostgreSQL + PostGIS)

```mermaid
erDiagram
    GUEST_DEVICES ||--o| USERS : "opcionalmente vincula"
    USERS ||--o{ USER_ADDRESSES : possui
    GUEST_DEVICES ||--o{ USER_ADDRESSES : possui
    CANONICAL_RESTAURANTS ||--|{ PLATFORM_LISTINGS : mapeia
    CANONICAL_RESTAURANTS ||--|{ CANONICAL_MENU_ITEMS : oferece
    PLATFORM_LISTINGS ||--|{ PLATFORM_MENU_ITEMS : lista
    CANONICAL_MENU_ITEMS ||--o{ PLATFORM_MENU_ITEMS : corresponde
    GUEST_DEVICES ||--o{ FAVORITES : salva
    GUEST_DEVICES ||--o{ PRICE_ALERTS : configura
    PLATFORM_LISTINGS ||--o{ CLICKOUT_EVENTS : recebe
```

### Principais Tabelas
1. **`guest_devices` & `users`:**
   - `guest_devices`: `id (UUID)`, `device_fingerprint_hash`, `push_token`, `platform (android|ios)`, `created_at`.
   - `users`: `id (UUID)`, `email`, `auth_provider`, `created_at` (opcional; vinculada a um ou mais `guest_devices`).
2. **`user_addresses`:**
   - `id`, `owner_type (guest|user)`, `owner_id`, `label` (*Casa, Trabalho*), `cep`, `street`, `number`, `neighborhood`, `city`, `state`, `location GEOGRAPHY(Point, 4326)`, `is_default`.
3. **`canonical_restaurants`:**
   - `id (UUID)`, `name`, `slug`, `cuisine_tags (TEXT[])`, `location GEOGRAPHY(Point, 4326)`, `neighborhood`, `avg_rating`, `is_sponsored`, `sponsor_priority`, `is_active`.
4. **`platform_listings`:**
   - `id (UUID)`, `canonical_restaurant_id`, `platform (ifood|99food|keeta)`, `external_store_id`, `display_name`, `match_confidence`, `base_delivery_fee_cents`, `service_fee_cents`, `min_order_cents`, `eta_min_minutes`, `eta_max_minutes`, `free_delivery_over_cents`, `deep_link_template`, `last_synced_at`.
   - Índice único: `(platform, external_store_id)`.
5. **`canonical_menu_items` & `platform_menu_items`:**
   - `canonical_menu_items`: `id`, `canonical_restaurant_id`, `name`, `description`, `category`, `image_url`.
   - `platform_menu_items`: `id`, `platform_listing_id`, `canonical_menu_item_id`, `external_item_id`, `price_cents`, `promo_price_cents`, `is_available`, `match_confidence`, `last_synced_at`.
6. **`favorites`, `search_history`, `price_alerts`:**
   - `price_alerts`: `id`, `owner_id`, `canonical_restaurant_id`, `canonical_item_id (nullable)`, `alert_type (price_drop|free_delivery|eta_under)`, `target_value_cents`, `is_active`, `last_triggered_at`.
7. **`clickout_events`:**
   - `id`, `owner_id`, `platform`, `canonical_restaurant_id`, `estimated_total_cents`, `created_at`, `session_id` (base para métricas de conversão e afiliação).

> **Padrão Monetário:** Todos os valores financeiros são armazenados em **centavos (`INTEGER`)** para evitar erros de ponto flutuante.

---

## 5. Contratos Principais da API (`/v1`)

| Domínio | Método & Rota | Descrição |
| :--- | :--- | :--- |
| **Sessão** | `POST /v1/auth/guest` | Emite token JWT de sessão anônima vinculado ao `device_id`. |
| **Sessão** | `POST /v1/auth/upgrade` | Converte/vincula sessão guest a uma conta (email/OAuth), migrando endereços, favoritos e alertas. |
| **Endereços** | `POST /v1/addresses/resolve` | Recebe CEP ou lat/lng, valida área de cobertura em São Paulo e retorna endereço normalizado. |
| **Busca** | `GET /v1/search` | Query params: `lat`, `lng`, `q`, `cuisine`, `sort (best_price\|fastest\|free_delivery\|rating)`, `platforms`, `limit`, `cursor`. Retorna restaurantes canônicos com resumo comparativo nas 3 plataformas. |
| **Restaurante** | `GET /v1/restaurants/{id}` | Retorna dados da loja + cardápio unificado com preços lado a lado (iFood, 99 Food, Keeta) para a localização informada. |
| **Carrinho** | `POST /v1/cart/compare` | Recebe `restaurant_id`, `lat`, `lng` e lista de `{canonical_item_id, quantity}`. Retorna breakdown completo por plataforma (subtotal, frete, taxa serviço, desconto, total, ETA, pedido mínimo atingido e itens faltantes) + selo `cheapest` e `fastest`. |
| **Clickout** | `POST /v1/clickout` | Registra intenção de pedido, gera URL final (deep link + tracking de afiliado + fallback web) e retorna ao app. |
| **Favoritos** | `GET / POST / DELETE /v1/favorites` | Lista e gerencia restaurantes/pratos favoritos. |
| **Histórico** | `GET / DELETE /v1/history` | Lista buscas recentes do dispositivo/usuário. |
| **Alertas** | `GET / POST / PATCH / DELETE /v1/alerts` | Cria e gerencia alertas de queda de preço ou frete grátis. |
| **Sistema** | `GET /health/live` e `GET /health/ready` | Probes de saúde para orquestradores de container (verifica DB e Redis). |

---

## 6. Arquitetura Mobile (Flutter) e Fluxos de UX

### 6.1 Stack e Padrões Flutter
- **Gerenciamento de Estado:** `flutter_riverpod` (com `riverpod_annotation` para código limpo e testável).
- **Navegação:** `go_router` com suporte a *deep links* internos (ex.: abrir alerta direto no restaurante).
- **Rede & Modelos:** `dio` (interceptors de auth guest, retry exponencial e timeout) + `freezed` / `json_serializable`.
- **Persistência Local:** `shared_preferences` / `flutter_secure_storage` (token JWT guest) + cache leve offline para endereços e histórico.
- **Estrutura de Pastas (*Feature-first*):**
  - `lib/core/` (tema, design system, tokens de cores, cliente HTTP, formatador `R$`, analytics)
  - `lib/features/location/` (GPS, busca por CEP/endereço em SP)
  - `lib/features/search/` (busca unificada, filtros, cards comparativos)
  - `lib/features/restaurant/` (cardápio comparativo por item)
  - `lib/features/cart_simulator/` (carrinho multi-itens e comparativo final)
  - `lib/features/alerts_favorites/` (favoritos, histórico e regras de alerta)
  - `lib/features/auth/` (login opcional / upgrade de conta)

### 6.2 Jornada Principal do Usuário
1. **Entrada Rápida:** Tela inicial detecta GPS ou pede CEP/endereço em São Paulo (com atalhos para endereços salvos).
2. **Busca & Descoberta:** Barra de busca para prato ou restaurante (*"Temaki Salmão"*, *"Pizza Margherita"*, *"Marmita"*), chips de ordenação (**Menor Preço Total**, **Mais Rápido**, **Frete Grátis**) e lista de resultados mostrando já no card as 3 pílulas comparativas (`iFood`, `99 Food`, `Keeta`) com destaque visual na opção mais econômica.
3. **Detalhe do Restaurante:** Cabeçalho com resumo comparativo de frete/tempo/pedido mínimo e lista de pratos exibindo o menor preço + variação entre plataformas ao expandir ou tocar.
4. **Simulador de Carrinho:** Usuário adiciona 2 ou 3 itens e abre o simulador. O app mostra 3 colunas/cartões ordenados pelo **Total Final Estimado** (ex.: economize `R$ 8,50` pedindo pela plataforma X), indicando claramente se o pedido mínimo foi atingido e se há item indisponível.
5. **Handoff via Deep Link:** Ao clicar em **"Pedir no iFood / 99 Food / Keeta"**, o app registra `/v1/clickout`, tenta abrir o app instalado no aparelho (`url_launcher` / Android App Links / iOS Universal Links) e, caso não esteja instalado, abre a versão web ou página da loja correspondente.
6. **Alertas & Retenção:** Usuário ativa *"Avise-me quando o frete ficar grátis ou baixar de R$ 5,00"*; caso ainda não tenha conta, um modal leve oferece conectar email/Google/Apple para receber alertas em outros dispositivos (ou usar apenas push local/dispositivo).

---

## 7. Infraestrutura (Oracle Cloud Always Free), Observabilidade e Publicação nas Lojas

### 7.1 Topologia Otimizada para OCI Always Free
A arquitetura foi desenhada para operar integralmente dentro dos limites **Always Free** da Oracle Cloud na região home (ex.: São Paulo / Vinhedo):

| Recurso OCI Always Free | Limite Oficial Always Free | Uso no Compara Food |
| :--- | :--- | :--- |
| **Ampere A1 (`VM.Standard.A1.Flex`)** | Até **4 OCPUs e 24 GB RAM** totais (3.000 OCPU-h e 18.000 GB-h/mês) | 1 VM ARM64 de **4 OCPUs / 24 GB RAM** (ou 2 VMs de 2 OCPUs / 12 GB para Prod + Staging) rodando Docker (`api`, `worker`, `postgis`, `redis`, `caddy`) |
| **AMD Micro (`VM.Standard.E2.1.Micro`)** | Até **2 VMs** (1/8 OCPU, 1 GB RAM cada) | Opcional: Bastion / monitor de uptime externo leve |
| **Block Volume** | **200 GB** combinados (boot + dados) e até **5 backups** | Boot volume (50 GB) + Volume de dados `/data/postgres` (100 GB) com snapshots periódicos |
| **Load Balancer** | 1 **Flexible Load Balancer (10 Mbps)** ou Network Load Balancer | Terminação HTTPS na VCN (suficiente para tráfego JSON leve) ou Caddy TLS direto na VM |
| **Object Storage** | **20 GB** combinados (Always Free-only) / 10 GB por tier + 50k req/mês | Dumps diários criptografados do PostgreSQL + assets estáticos leves |
| **Outbound Data Transfer** | **10 TB/mês** gratuitos (inbound ilimitado) | Respostas JSON da API e webhooks com folga |
| **OCI Monitoring** | Coleta e alarmes dentro da cota gratuita | Alertas de CPU, disco e `BytesOut` |

> **Notas importantes da OCI Always Free:**
> 1. **Imagens ARM64 nativas:** Como as VMs Ampere A1 são ARM64 (assim como Apple Silicon M-series para desenvolvimento local), todos os `Dockerfile`s e a imagem de PostgreSQL + PostGIS (`postgres:16-bookworm` com `postgresql-16-postgis-3`) são construídos com suporte nativo `linux/arm64`.
> 2. **Regra de ociosidade (7 dias):** Instâncias A1/Micro completamente ociosas por 7 dias podem ser reclamadas pela Oracle; o worker periódico de alertas/healthchecks e o tráfego da API mantêm a utilização ativa.
> 3. **Por que PostgreSQL em container ao invés de Autonomous Database (20 GB)?** O Autonomous Database Always Free é Oracle Database; manter PostgreSQL + PostGIS + `pg_trgm` em Docker com Block Volume dedicado garante consultas geoespaciais nativas (`ST_DWithin`), zero vendor lock-in e backups automáticos no Object Storage.

### 7.2 Estrutura de Monorepo
```text
compara-food/
├── apps/
│   └── mobile/                 # App Flutter (Android & iOS)
├── services/
│   └── api/                    # FastAPI + Worker + Alembic migrations + Conectores
├── infra/
│   ├── docker/                 # Dockerfiles multi-arch (ARM64/AMD64) + PostGIS + Caddy
│   └── compose/                # docker-compose.yml (local) e docker-compose.oci.yml (prod)
├── .github/workflows/          # CI: testes Flutter, pytest, ruff, build multi-arch
└── docs/                       # Especificação arquitetural e guia de deploy OCI Always Free
```

### 7.3 Observabilidade e Qualidade em Produção
- **Logs Estruturados (JSON):** `correlation_id` por requisição, latência por conector e plataforma.
- **Monitoramento de Erros e Performance:** Sentry (Backend + Flutter), OCI Monitoring e Firebase Crashlytics/Analytics no mobile.
- **Testes Automatizados:**
  - Backend: `pytest` + `httpx` (unitários de cálculo de carrinho/matching + integração API).
  - Mobile: testes unitários de estado (Riverpod) e widget tests dos cards comparativos.

### 7.4 Checklist para Publicação (Google Play & Apple App Store)
- **Apple App Store (Guideline 5.1.1):** Login não obrigatório para navegar e comparar — totalmente alinhado com o nosso modo *guest-first*.
- **Uso de Marcas Terceiras:** Deixar claro na UI e na descrição das lojas que o **Compara Food** é um comparador independente sem vínculo oficial de endosso com iFood, 99 Food ou Keeta.
- **LGPD & Permissões:** Justificativa clara antes de pedir permissão de GPS e Push Notifications, além de endpoint de exclusão de conta/dados (`DELETE /v1/auth/me`) exigido por ambas as lojas.
- **Configuração Android & iOS:** `LSApplicationQueriesSchemes` no `Info.plist` (iOS) e `<queries>` no `AndroidManifest.xml` (Android 11+) para detectar e abrir os apps de destino sem bloqueio do sistema.

---

## 8. Roadmap de Implementação

- **Fase 1 — Fundação & Ambiente Local:** Setup do monorepo, `docker-compose.yml` (FastAPI, Postgres/PostGIS, Redis), migrations Alembic e seed realista de São Paulo (restaurantes, bairros e cardápios nas 3 plataformas).
- **Fase 2 — Core Backend:** Sessão guest, geocodificação/endereços, motor de busca comparativa, matching canônico, simulador de carrinho e clickout.
- **Fase 3 — App Flutter (MVP Completo):** Design system, localização SP, busca unificada, tela do restaurante, simulador de carrinho e deep links Android/iOS.
- **Fase 4 — Retenção & Conta Opcional:** Favoritos, histórico, worker de alertas de preço/frete com push (FCM/APNs) e upgrade de conta guest -> usuário.
- **Fase 5 — Hardening de Produção:** Observabilidade (Sentry/OpenTelemetry), suíte de testes CI/CD, Dockerfiles otimizados e preparação de assets/metadados para publicação nas lojas.
