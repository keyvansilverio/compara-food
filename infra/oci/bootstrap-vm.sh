#!/usr/bin/env bash
# Bootstrap idempotente para VM Ubuntu 24.04 LTS ARM64 (OCI VM.Standard.A1.Flex Always Free)
set -euo pipefail

echo "==> Verificando arquitetura e recursos..."
ARCH="$(uname -m)"
if [[ "$ARCH" != "aarch64" && "$ARCH" != "x86_64" ]]; then
  echo "Arquitetura não suportada: $ARCH" >&2
  exit 1
fi
echo "Arquitetura detectada: $ARCH"
free -h || true
df -h / || true

echo "==> Instalando Docker Engine e Docker Compose plugin..."
if ! command -v docker >/dev/null 2>&1; then
  sudo apt-get update
  sudo apt-get install -y ca-certificates curl gnupg lsb-release
  sudo install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
  sudo chmod a+r /etc/apt/keyrings/docker.gpg
  echo \
    "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
    $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
    sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
  sudo apt-get update
  sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  sudo usermod -aG docker "${USER}" || true
else
  echo "Docker já instalado: $(docker --version)"
fi

echo "==> Preparando diretórios de dados e backups (/data/postgres, /data/backups)..."
sudo mkdir -p /data/postgres /data/backups
sudo chmod 700 /data/postgres /data/backups

echo "==> Liberando portas HTTP/HTTPS (80/443) no firewall da VM..."
if command -v ufw >/dev/null 2>&1 && sudo ufw status | grep -q "Status: active"; then
  sudo ufw allow 80/tcp
  sudo ufw allow 443/tcp
fi

if command -v iptables >/dev/null 2>&1; then
  for port in 80 443; do
    if ! sudo iptables -C INPUT -p tcp --dport "$port" -j ACCEPT 2>/dev/null; then
      sudo iptables -I INPUT 6 -m state --state NEW -p tcp --dport "$port" -j ACCEPT || true
    fi
  done
  if command -v netfilter-persistent >/dev/null 2>&1; then
    sudo netfilter-persistent save || true
  fi
fi

echo "==> Bootstrap OCI concluído. Se acabou de adicionar o usuário ao grupo docker, faça logout/login."
