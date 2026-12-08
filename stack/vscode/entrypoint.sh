#!/bin/sh
# Configure Continue + Claude Code for the local Ollama models, Dynatrace skills and dtctl, then start code-server on /workspace/mcp.
set -e
OLLAMA_HOST="${OLLAMA_HOST:-http://ollama:11434}"
LLM_MODEL="${LLM_MODEL:-gpt-oss:20b}"
EMBED_MODEL="${EMBED_MODEL:-nomic-embed-text}"

mkdir -p /root/.continue /root/.local/share/code-server/User /workspace/mcp

cat > /root/.continue/config.yaml <<YAML
name: Local Ollama
version: 1.0.0
schema: v1
models:
  - name: ${LLM_MODEL} (local)
    provider: ollama
    model: ${LLM_MODEL}
    apiBase: ${OLLAMA_HOST}
    roles:
      - chat
      - edit
      - apply
  - name: ${EMBED_MODEL} (local)
    provider: ollama
    model: ${EMBED_MODEL}
    apiBase: ${OLLAMA_HOST}
    roles:
      - embed
YAML

# Claude Code: skip the Anthropic login/onboarding (the `claude` wrapper points it at Ollama, see claude-wrapper.sh)
mkdir -p /root/.claude/skills
[ -f /root/.claude.json ] || echo '{"hasCompletedOnboarding": true, "theme": "dark"}' > /root/.claude.json
[ -f /root/.claude/settings.json ] || cat > /root/.claude/settings.json <<'JSON'
{
  "env": { "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1", "DISABLE_TELEMETRY": "1" },
  "includeCoAuthoredBy": false
}
JSON

# Dynatrace for AI skills -> Claude Code user skills (existing ones are kept)
if [ -d /opt/dynatrace-for-ai/skills ]; then cp -rn /opt/dynatrace-for-ai/skills/. /root/.claude/skills/ 2>/dev/null || true; fi

# dtctl: with a Dynatrace SaaS tenant + platform token in the environment, create the context (else: `dtctl auth login` / see README)
export DTCTL_TOKEN_STORAGE=file
if [ -n "${DT_ENVIRONMENT:-}" ] && [ -n "${DT_PLATFORM_TOKEN:-}" ] && command -v dtctl >/dev/null 2>&1; then
  dtctl config set-credentials lab-token --token "$DT_PLATFORM_TOKEN" >/dev/null 2>&1 \
    && dtctl config set-context lab --environment "$DT_ENVIRONMENT" --token-ref lab-token >/dev/null 2>&1 \
    && dtctl config use-context lab >/dev/null 2>&1 \
    && echo "dtctl: context 'lab' -> $DT_ENVIRONMENT" || echo "WARNING: dtctl context creation failed"
fi
# dtctl's own agent skill for Claude Code
if command -v dtctl >/dev/null 2>&1 && [ ! -d /root/.claude/skills/dtctl ]; then dtctl skills install --for claude --global >/dev/null 2>&1 || true; fi
unset DT_PLATFORM_TOKEN

# dt-evals (terminal): platform URL derived from the OTLP tenant (<id>.live.dynatrace.com -> https://<id>.apps.dynatrace.com),
# and the shared judge key exposed under the variable name of the chosen provider.
case "${DT_TENANT:-}" in
  *.live.dynatrace.com) if [ -z "${DT_ENV_URL:-}" ]; then export DT_ENV_URL="https://${DT_TENANT%%.*}.apps.dynatrace.com"; fi ;;
esac
if [ -z "${JUDGE_MODEL:-}" ]; then unset JUDGE_MODEL; fi
if [ -n "${JUDGE_API_KEY:-}" ]; then
  case "${JUDGE_PROVIDER:-openai}" in
    anthropic) export ANTHROPIC_API_KEY="$JUDGE_API_KEY" ;;
    gemini) export GOOGLE_API_KEY="$JUDGE_API_KEY" ;;
    *) export OPENAI_API_KEY="$JUDGE_API_KEY" ;;
  esac
fi
unset JUDGE_API_KEY

SETTINGS=/root/.local/share/code-server/User/settings.json
[ -f "$SETTINGS" ] || cat > "$SETTINGS" <<JSON
{
  "continue.telemetryEnabled": false,
  "workbench.startupEditor": "none",
  "security.workspace.trust.enabled": false
}
JSON

exec /usr/bin/entrypoint.sh --bind-addr 0.0.0.0:8080 --auth password /workspace/mcp
