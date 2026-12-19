# Lightweight Alpine-based diagnostic toolbox

FROM alpine:3.22

# Image metadata
LABEL maintainer="Cloud Infrastructure Engineering"
LABEL description="Lightweight network and OS diagnostic toolbox"
LABEL version="1.0"

# Install diagnostic utilities
RUN apk add --no-cache \
    curl \
    bind-tools \
    tcpdump \
    iproute2 \
    jq \
    tini \
    ca-certificates

# Set working directory
WORKDIR /workspace

# tini acts as PID 1
ENTRYPOINT ["/sbin/tini", "--"]

# Default interactive shell
CMD ["/bin/sh"]
