# code-server (VS Code in the browser) + Continue + Claude Code, both wired to the local Ollama model
FROM codercom/code-server:latest
USER root
RUN code-server --install-extension Continue.continue
# git (to fetch the Dynatrace skills) and dtctl (Dynatrace CLI).
# A pinned dtctl release is downloaded and verified; if that fails the image still builds (see the build output).
ARG DTCTL_VERSION=0.49.0
COPY install-dtctl.sh /tmp/install-dtctl.sh
RUN apt-get update && apt-get install -y --no-install-recommends git curl ca-certificates jq     && rm -rf /var/lib/apt/lists/*     && sh /tmp/install-dtctl.sh "$DTCTL_VERSION"     && rm -f /tmp/install-dtctl.sh
# Node.js 20, dt-evals and Claude Code (the `claude` command is a wrapper pointing at Ollama, see claude-wrapper.sh).
# If the download fails the image still builds.
RUN (curl -fsSL https://deb.nodesource.com/setup_20.x | bash -       && apt-get install -y --no-install-recommends nodejs)     || echo "WARNING: Node.js installation failed";     rm -rf /var/lib/apt/lists/*
RUN npm install -g @anthropic-ai/claude-code || echo "WARNING: Claude Code installation failed"
RUN npm install -g @dynatrace-oss/dt-evals || echo "WARNING: dt-evals installation failed"
COPY claude-wrapper.sh /tmp/claude-wrapper.sh
RUN real="$(command -v claude || true)";     if [ -n "$real" ]; then       ln -sf "$(readlink -f "$real")" /usr/local/bin/claude-real       && install -m 0755 /tmp/claude-wrapper.sh /usr/local/bin/claude       && echo "Claude Code installed: $(/usr/local/bin/claude-real --version 2>&1 | head -1)";     else echo "WARNING: claude command not found - Claude Code is unavailable"; fi;     rm -f /tmp/claude-wrapper.sh
# Dynatrace for AI skills (https://github.com/Dynatrace/dynatrace-for-ai), copied to ~/.claude/skills at start
RUN git clone --depth 1 https://github.com/Dynatrace/dynatrace-for-ai /opt/dynatrace-for-ai \
    && rm -rf /opt/dynatrace-for-ai/.git \
    && echo "dynatrace-for-ai skills: $(ls /opt/dynatrace-for-ai/skills | wc -l)" \
    || echo "WARNING: dynatrace-for-ai clone failed - no Dynatrace skills"
COPY entrypoint.sh /usr/local/bin/vscode-entrypoint.sh
RUN chmod +x /usr/local/bin/vscode-entrypoint.sh
ENTRYPOINT ["/usr/local/bin/vscode-entrypoint.sh"]
