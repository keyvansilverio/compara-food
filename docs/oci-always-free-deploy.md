# Guia de Deploy na Oracle Cloud Infrastructure (OCI) — Plano Always Free

Este guia descreve como provisionar e publicar o backend do **Compara Food** com custo zero dentro das cotas **Always Free** da OCI.

![Arquitetura de Infraestrutura OCI Always Free](infra-architecture.svg)

## 1. Pré-requisitos na Conta OCI
- Crie a conta selecionando como **Home Region** a região mais próxima do público de São Paulo (ex.: `sa-saopaulo-1` ou `sa-vinhedo-1`). *Recursos Always Free só existem na Home Region.*
- **Recursos que serão utilizados (todos Always Free):**
  - `VM.Standard.A1.Flex` (Ampere ARM64): **4 OCPUs e 24 GB de RAM** (ou 2 OCPUs / 12 GB se quiser manter uma 2ª VM para staging).
  - **Block Volume:** Boot volume (50 GB) + Volume de dados (100 GB) = **150 GB** (dentro do limite de 200 GB combinados).
  - **VCN + Security List:** Libere apenas portas `22` (restrita ao seu IP), `80` e `443` (públicas).
  - **Object Storage:** 1 bucket privado para backups criptografados do PostgreSQL (dentro dos 20 GB Always Free).

## 2. Provisionamento Automatizado (OCI CLI + Terraform em `us-ashburn-1`)
O repositório inclui a stack Terraform Always Free em [`infra/oci/terraform`](../infra/oci/terraform/main.tf) com suporte a dois modos:
- `micro_dual` (padrão, recomendado quando `VM.Standard.A1.Flex` estiver sem capacidade na região): **2x `VM.Standard.E2.1.Micro`** no `AD-2` (`data-vm` com PostGIS + Redis e Boot Volume 100 GB armazenando `/data/postgres`; `app-vm` com Caddy + API + Worker e Boot Volume 50 GB; total = 2 volumes / 150 GB <= 200 GB Always Free).
- `ampere_single`: **1x `VM.Standard.A1.Flex`** (2 a 4 OCPUs / 12 a 24 GB RAM ARM64) rodando `docker-compose.oci.yml`.

1. Autentique no navegador na sua Home Region (ex.: `us-ashburn-1`):
   ```bash
   oci session authenticate --region us-ashburn-1 --profile-name compara-food
   ```
2. Copie e preencha `terraform.tfvars` com o `compartment_ocid` (ou `tenancy` OCID exibido em `~/.oci/config`):
   ```bash
   cd infra/oci/terraform
   cp terraform.tfvars.example terraform.tfvars
   terraform init
   terraform apply
   ```
3. No modo `micro_dual`, suba [`docker-compose.oci-data.yml`](../infra/compose/docker-compose.oci-data.yml) na `data-vm` e [`docker-compose.oci-app.yml`](../infra/compose/docker-compose.oci-app.yml) na `app-vm` (informando `DATA_VM_PRIVATE_IP` no `.env`). No modo `ampere_single`, conecte via SSH e siga para a etapa 3 abaixo.

## 3. Provisionamento Manual Alternativo da VM ARM64
1. Crie uma VM Ubuntu 24.04 LTS (ARM64 / `aarch64`) com shape `VM.Standard.A1.Flex` (4 OCPUs, 24 GB RAM).
2. Anexe um Block Volume de 100 GB e monte em `/data/postgres`:
   ```bash
   sudo mkdir -p /data/postgres
   # Após formatar o dispositivo iSCSI anexo (ex.: /dev/sdb):
   sudo mkfs.ext4 /dev/sdb
   sudo mount /dev/sdb /data/postgres
   ```
3. Clone o repositório e execute o script de bootstrap (instala Docker + Compose plugin e libera portas `80/443`):
   ```bash
   git clone <seu-repo> compara-food
   cd compara-food
   ./infra/oci/bootstrap-vm.sh
   ```

## 3. Configuração do `.env` e Push FCM (HTTP v1)
```bash
cp .env.example .env
# Edite .env com JWT_SECRET_KEY forte, POSTGRES_PASSWORD forte e DOMAIN_NAME apontando para o seu domínio/IP
```
Para habilitar notificações push reais via **Firebase Cloud Messaging (HTTP v1)**:
1. Salve o JSON da Service Account do Firebase em `infra/docker/secrets/fcm-service-account.json` (arquivo ignorado pelo Git).
2. No `.env`, defina:
   ```env
   FCM_ENABLED=true
   FCM_PROJECT_ID=seu-projeto-firebase
   FCM_SERVICE_ACCOUNT_PATH=/run/secrets/fcm-service-account.json
   ```
Se `FCM_ENABLED=false`, o worker continua rodando normalmente e registra os disparos em log simulado.

## 4. Subindo e Validando a Stack de Produção
```bash
docker compose --env-file .env -f infra/compose/docker-compose.oci.yml up -d --build
docker compose --env-file .env -f infra/compose/docker-compose.oci.yml exec api python -m app.seed.run_seed
./infra/oci/smoke-test.sh "https://${DOMAIN_NAME}"
```

## 5. Cuidados Operacionais Always Free e Backup
- **Regra de ociosidade (7 dias):** A OCI pode reclamar instâncias A1/Micro totalmente ociosas por 7 dias consecutivos. O `worker` de verificação de alertas + heartbeat Redis + healthchecks mantêm atividade periódica legítima.
- **Backups no Object Storage:** Agende `infra/oci/backup-postgres.sh` via `cron` (ex.: `0 3 * * * /home/ubuntu/compara-food/infra/oci/backup-postgres.sh >> /var/log/comparafood-backup.log 2>&1`). Defina `BACKUP_ENCRYPTION_KEY`, `OCI_BACKUP_BUCKET` e `BACKUP_RETENTION_DAYS=14` no `.env` para respeitar a cota de 20 GB / 50.000 requisições mensais.
- **Tráfego de saída:** A cota gratuita é de **10 TB/mês**; monitore `BytesOut` no OCI Monitoring.
