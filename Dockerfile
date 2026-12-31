# syntax=docker/dockerfile:1

# renovate: datasource=docker depName=caddy
ARG CADDY_VERSION=2.11.9
# renovate: datasource=github-tags depName=caddy-dns/cloudflare
ARG CLOUDFLARE_DNS_VERSION=v0.2.4
# renovate: datasource=github-releases depName=pberkel/caddy-storage-redis
ARG REDIS_STORAGE_VERSION=v1.9.0
# No releases and no commits since 2023, so this pins a commit and Renovate has
# nothing to track.
ARG CLOUDFLARE_IP_VERSION=f53b62aa13cb7ad79c8b47aacc3f2f03989b67e5

# Newer than what Caddy ships, to clear HIGH CVEs. Drop a pin once the stock
# Caddy release scans clean without it.
# renovate: datasource=go depName=golang.org/x/net
ARG X_NET_VERSION=v0.65.0
# renovate: datasource=go depName=github.com/klauspost/compress
ARG COMPRESS_VERSION=v1.21.0

FROM caddy:${CADDY_VERSION}-builder-alpine AS builder

ARG CLOUDFLARE_DNS_VERSION
ARG REDIS_STORAGE_VERSION
ARG CLOUDFLARE_IP_VERSION
ARG X_NET_VERSION
ARG COMPRESS_VERSION

# The Go caches are only useful to later builds on the same machine. As cache
# mounts they stay out of the layer, so CI can cache the finished binary cheaply.
RUN --mount=type=cache,target=/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    xcaddy build \
    --with github.com/caddy-dns/cloudflare@${CLOUDFLARE_DNS_VERSION} \
    --with github.com/pberkel/caddy-storage-redis@${REDIS_STORAGE_VERSION} \
    --with github.com/WeidiDeng/caddy-cloudflare-ip@${CLOUDFLARE_IP_VERSION} \
    --with golang.org/x/net/http2@${X_NET_VERSION} \
    --with github.com/klauspost/compress@${COMPRESS_VERSION}

# The official image without its Caddy binary. Replacing the binary in a layer on
# top would make every pull download both.
FROM caddy:${CADDY_VERSION}-alpine AS rootfs

COPY entrypoint.sh /entrypoint.sh
# Outside /etc/caddy, so mounting a directory there does not hide them.
COPY snippets /etc/caddy-snippets

# Fixed ids, created before any package can claim them: mounted files depend on
# them. If a base image ever takes one, the build fails instead of moving caddy.
RUN set -eux; \
    addgroup -S -g 102 caddy; \
    adduser -S -u 101 -G caddy caddy; \
    apk upgrade --no-cache; \
    apk add --no-cache su-exec; \
    chown -R caddy:caddy /data /config; \
    rm /usr/bin/caddy

FROM scratch

ARG CADDY_VERSION

LABEL org.opencontainers.image.title="caddy-cloudflare-redis" \
      org.opencontainers.image.description="Caddy with Cloudflare DNS and Redis storage modules" \
      org.opencontainers.image.source="https://github.com/iuliandita/caddy-cloudflare-redis" \
      org.opencontainers.image.documentation="https://github.com/iuliandita/caddy-cloudflare-redis#readme" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.version="${CADDY_VERSION}" \
      org.opencontainers.image.base.name="docker.io/library/caddy:${CADDY_VERSION}-alpine"

# Same settings as the official image: "FROM scratch" does not inherit them. CI
# compares the two.
ENV PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    CADDY_VERSION=v${CADDY_VERSION} \
    XDG_CONFIG_HOME=/config \
    XDG_DATA_HOME=/data
EXPOSE 80 443 443/udp 2019

COPY --from=rootfs / /
# --link keeps this layer independent of the packages above, so a rebuild with
# new packages does not make users download the same binary again.
COPY --link --from=builder /usr/bin/caddy /usr/bin/caddy

WORKDIR /srv

# Health check via the Caddy admin API. Use 127.0.0.1, not localhost: localhost
# can resolve to ::1 first, and the admin API only listens on IPv4 by default.
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --start-interval=1s --retries=3 \
    CMD wget --no-verbose --tries=1 --spider http://127.0.0.1:2019/config/ || exit 1

ENTRYPOINT ["/entrypoint.sh"]
CMD ["caddy", "run", "--config", "/etc/caddy/Caddyfile", "--adapter", "caddyfile"]
