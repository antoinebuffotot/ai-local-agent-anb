#!/bin/sh
# `claude` = Claude Code wired to the LOCAL Ollama model (no Anthropic account or API key needed).
# Ollama exposes an Anthropic-compatible API (/v1/messages). The model is the one selected in the web UI
# (Settings > Model, saved in /state/active-model); without a selection it is LLM_MODEL.
f="${ACTIVE_MODEL_FILE:-/state/active-model}"
m="$(tr -d '[:space:]' < "$f" 2>/dev/null)"
m="${CLAUDE_LOCAL_MODEL:-${m:-${LLM_MODEL:-gpt-oss:20b}}}"

export ANTHROPIC_BASE_URL="${OLLAMA_HOST:-http://ollama:11434}"
export ANTHROPIC_AUTH_TOKEN="ollama"
export ANTHROPIC_API_KEY=""
export ANTHROPIC_MODEL="$m"
export ANTHROPIC_DEFAULT_OPUS_MODEL="$m"
export ANTHROPIC_DEFAULT_SONNET_MODEL="$m"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="$m"
export ANTHROPIC_SMALL_FAST_MODEL="$m"
export CLAUDE_CODE_SUBAGENT_MODEL="$m"
export CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
export DISABLE_AUTOUPDATER=1
export DISABLE_TELEMETRY=1
export DTCTL_TOKEN_STORAGE="${DTCTL_TOKEN_STORAGE:-file}"

echo "Claude Code -> local Ollama model: $m  (change it in the web UI: Settings > Model)" >&2
exec /usr/local/bin/claude-real "$@"
