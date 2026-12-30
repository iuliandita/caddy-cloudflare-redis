# syntax=docker/dockerfile:1

# renovate: datasource=docker depName=caddy
ARG CADDY_VERSION=2.11.9
# renovate: datasource=github-tags depName=caddy-dns/cloudflare
ARG CLOUDFLARE_DNS_VERSION=v0.2.4
# renovate: datasource=github-releases depName=pberkel/caddy-storage-redis
ARG REDIS_STORAGE_VERSION=v1.9.0
# renovate: datasource=go depName=go.opentelemetry.io/otel
ARG OTEL_VERSION=v1.48.0
# renovate: datasource=go depName=github.com/go-jose/go-jose/v4
ARG GO_JOSE_VERSION=v4.1.9
# renovate: datasource=go depName=golang.org/x/net
ARG X_NET_VERSION=v0.65.0

# renovate: datasource=go depName=github.com/klauspost/compress
ARG COMPRESS_VERSION=v1.21.0

FROM caddy:${CADDY_VERSION}-builder-alpine AS builder

ARG CLOUDFLARE_DNS_VERSION
ARG REDIS_STORAGE_VERSION
ARG OTEL_VERSION
ARG GO_JOSE_VERSION
ARG X_NET_VERSION
ARG COMPRESS_VERSION

RUN xcaddy build \
    --with github.com/caddy-dns/cloudflare@${CLOUDFLARE_DNS_VERSION} \
    --with github.com/pberkel/caddy-storage-redis@${REDIS_STORAGE_VERSION} \
    --with go.opentelemetry.io/otel@${OTEL_VERSION} \
    --with github.com/go-jose/go-jose/v4@${GO_JOSE_VERSION} \
    --with golang.org/x/net/http2@${X_NET_VERSION} \
    --with github.com/klauspost/compress@${COMPRESS_VERSION}

FROM caddy:${CADDY_VERSION}-alpine

ARG CADDY_VERSION
ARG CLOUDFLARE_DNS_VERSION
ARG REDIS_STORAGE_VERSION
ARG OTEL_VERSION
ARG GO_JOSE_VERSION
ARG X_NET_VERSION

LABEL org.opencontainers.image.title="caddy-cloudflare-redis" \
      org.opencontainers.image.description="Caddy with Cloudflare DNS and Redis storage modules" \
      org.opencontainers.image.source="https://github.com/iuliandita/caddy-cloudflare-redis" \
      org.opencontainers.image.documentation="https://github.com/iuliandita/caddy-cloudflare-redis#readme" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.version="${CADDY_VERSION}" \
      org.opencontainers.image.base.name="docker.io/library/caddy:${CADDY_VERSION}-alpine"

COPY --from=builder /usr/bin/caddy /usr/bin/caddy

# Health check via the Caddy admin API. Use 127.0.0.1, not localhost: localhost
# can resolve to ::1 first, and the admin API only listens on IPv4 by default.
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD wget --no-verbose --tries=1 --spider http://127.0.0.1:2019/config/ || exit 1

RUN set -eux; \
    apk upgrade --no-cache; \
    if ! id caddy >/dev/null 2>&1; then \
      addgroup -S caddy; \
      adduser -S -G caddy caddy; \
    fi; \
    apk add --no-cache su-exec

COPY entrypoint.sh /entrypoint.sh

ENTRYPOINT ["/entrypoint.sh"]
CMD ["caddy", "run", "--config", "/etc/caddy/Caddyfile", "--adapter", "caddyfile"]
