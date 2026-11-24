# syntax=docker/dockerfile:1.7
FROM cgr.dev/chainguard/wolfi-base:latest

ARG TARGETARCH=arm64

RUN apk add --no-cache \
        bash \
        ca-certificates \
        coreutils \
        curl \
        git \
        jq \
        nodejs \
        npm \
        ripgrep \
        shadow \
    && mkdir -p /opt/uv \
    && ARCH=$(case "${TARGETARCH}" in arm64|aarch64) echo "aarch64" ;; amd64|x86_64) echo "x86_64" ;; *) echo "aarch64" ;; esac) \
    && curl -fsSL "https://github.com/astral-sh/uv/releases/latest/download/uv-${ARCH}-unknown-linux-gnu.tar.gz" \
        | tar -xz --strip-components=1 -C /opt/uv \
    && chmod 0755 /opt/uv/uv /opt/uv/uvx \
    && groupadd --gid 10001 agent \
    && useradd --uid 10001 --gid 10001 --create-home --home-dir /home/agent --shell /bin/bash agent \
    && mkdir -p /workspace /home/agent/.cache/uv \
    && chown -R agent:agent /workspace /home/agent

ENV PATH="/opt/uv:/usr/local/bin:/usr/bin:/bin" \
    HOME="/home/agent" \
    UV_CACHE_DIR="/home/agent/.cache/uv"

WORKDIR /workspace
USER agent:agent

CMD ["/bin/bash"]
