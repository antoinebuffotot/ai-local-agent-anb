#!/bin/bash
# Executed as root on each VM (through "az vm run-command").
# Installs Docker + NVIDIA container toolkit, deploys the AI stack (Ollama on GPU + ChromaDB + RAG API + Web chat
# + VS Code with Claude Code, dtctl and the Dynatrace skills) and waits until the models are pulled.

set -u
export DEBIAN_FRONTEND=noninteractive
export HOME="${HOME:-/root}"
LAB_DIR=/opt/ai-lab
LOG=/var/log/ai-lab-setup.log
exec > >(tee -a "$LOG") 2>&1

. "$LAB_DIR/lab.env"
echo "== AI lab setup start $(date -u +%FT%TZ) on $VM_FQDN"

# wait for the first-boot apt activity
cloud-init status --wait >/dev/null 2>&1 || true

# Docker engine + compose plugin
if ! command -v docker >/dev/null 2>&1; then
  for attempt in 1 2 3; do
    curl -fsSL https://get.docker.com | sh && break
    echo "docker install failed (attempt $attempt), retrying..."; sleep 15
  done
fi
systemctl enable --now docker
if ! docker compose version >/dev/null 2>&1; then
  apt-get update -y && apt-get install -y docker-compose-plugin
fi
usermod -aG docker "$LAB_USER" 2>/dev/null || true

# NVIDIA T4: the driver comes from the Azure extension (NvidiaGpuDriverLinux, may reboot the VM) - wait for it
echo "waiting for the NVIDIA driver..."
gpu=0
for i in $(seq 1 90); do
  if nvidia-smi >/dev/null 2>&1; then gpu=1; break; fi
  sleep 10
done
if [ "$gpu" = 1 ]; then
  nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader
else
  echo "WARNING: no NVIDIA driver after 15 min - trying a distribution driver"
  apt-get update -y && apt-get install -y ubuntu-drivers-common && ubuntu-drivers install --gpgpu || true
  modprobe nvidia 2>/dev/null || true
  nvidia-smi >/dev/null 2>&1 && gpu=1
fi

# nvidia-container-toolkit: GPU access for the Ollama container
if ! command -v nvidia-ctk >/dev/null 2>&1; then
  curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey | gpg --dearmor --yes -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
  curl -fsSL https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list     | sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g'     > /etc/apt/sources.list.d/nvidia-container-toolkit.list
  apt-get update -y && apt-get install -y nvidia-container-toolkit
fi
nvidia-ctk runtime configure --runtime=docker && systemctl restart docker
[ "$gpu" = 1 ] && docker run --rm --gpus all ubuntu:22.04 nvidia-smi -L || echo "WARNING: GPU not usable from Docker - Ollama will fall back to CPU (very slow with gpt-oss:20b)"

# Application files (shipped in the run-command script)
base64 -d "$LAB_DIR/app.tar.gz.b64" | tar xz -C "$LAB_DIR"
cd "$LAB_DIR/stack" || exit 1

cat > .env <<EOF
LLM_MODEL=$LLM_MODEL
EMBED_MODEL=$EMBED_MODEL
VM_FQDN=$VM_FQDN
OLLAMA_CONTEXT_LENGTH=${OLLAMA_CONTEXT_LENGTH:-32768}
DT_ENVIRONMENT=$([ -n "$DT_TENANT" ] && echo "https://${DT_TENANT%%.*}.apps.dynatrace.com")
DT_PLATFORM_TOKEN=
OPENLLMETRY_ENABLED=$OPENLLMETRY_ENABLED
TELEMETRY_TYPE=${TELEMETRY_TYPE:-openllmetry}
COMPOSE_PROFILES=$([ "${TELEMETRY_TYPE:-openllmetry}" = openinference ] && echo openinference)
DT_TENANT=$DT_TENANT
DT_API_TOKEN=$DT_API_TOKEN
OTEL_SERVICE_NAME=ai-lab-rag-api
VSCODE_PASSWORD=$VSCODE_PASSWORD
JUDGE_PROVIDER=${JUDGE_PROVIDER:-openai}
JUDGE_MODEL=${JUDGE_MODEL:-}
JUDGE_API_KEY=${JUDGE_API_KEY:-}
EOF
chmod 600 .env
chmod +x scripts/*.sh
mkdir -p state docs mcp skills

# Outbound connectivity to Dynatrace SaaS (HTTPS 443): checked before the heavy part
if [ -n "${DT_TENANT:-}" ]; then scripts/check-dynatrace.sh "$DT_TENANT" || echo "WARNING: Dynatrace tenant not reachable from the VM"; else scripts/check-dynatrace.sh sso.dynatrace.com || true; fi

docker compose up -d --build

# Wait until models are pulled and documents indexed (max 40 minutes)
ready=0
for i in $(seq 1 480); do
  if curl -fs http://localhost/api/health 2>/dev/null | grep -q '"ready":true'; then ready=1; break; fi
  sleep 5
done

docker compose ps
echo "== Dynatrace SaaS connectivity (VM + vscode container)"
if [ -n "${DT_TENANT:-}" ]; then scripts/check-dynatrace.sh "$DT_TENANT" || true; fi
docker exec vscode sh -c 'claude-real --version; dtctl version 2>&1 | head -1; ls /root/.claude/skills | wc -l' 2>&1 | sed 's/^/vscode: /' || true
if [ "$ready" = "1" ]; then
  echo "AI_LAB_SETUP_OK"
  echo "Chat : http://$VM_FQDN/"
  echo "VS Code + Claude Code : http://$VM_FQDN:8080/ (terminal: claude)"
else
  echo "AI_LAB_SETUP_TIMEOUT - check: docker compose -f $LAB_DIR/stack/docker-compose.yml logs"
fi
