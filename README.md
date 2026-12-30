# caddy-cloudflare-redis

Public Caddy image with two extra modules:

- [`github.com/caddy-dns/cloudflare`](https://github.com/caddy-dns/cloudflare) for Cloudflare DNS-01 ACME challenges
- [`github.com/pberkel/caddy-storage-redis`](https://github.com/pberkel/caddy-storage-redis) for Redis-backed Caddy storage

The image tracks the official `caddy:<version>-alpine` image and rebuilds daily from GitHub Actions.

## Images

```text
ghcr.io/iuliandita/caddy-cloudflare-redis
docker.io/iuliandita/caddy-cloudflare-redis
```

Tags follow the official Caddy image. For a Caddy release `X.Y.Z`:

| Tag | Tracks |
| --- | --- |
| `latest`, `alpine` | current Caddy release |
| `X`, `X-alpine` | current release of that major version |
| `X.Y`, `X.Y-alpine` | current release of that minor version |
| `X.Y.Z`, `X.Y.Z-alpine` | that Caddy version |

Tags of the current release are rebuilt daily with current Alpine packages; older versions are not updated. Pin a digest if you need an exact image.

Published platforms:

```text
linux/amd64
linux/arm64
```

The `arm64` image is built on GitHub's native `ubuntu-26.04-arm` runner instead of QEMU.

## Included versions

The pinned Caddy, module, and dependency versions are at the top of the [`Dockerfile`](Dockerfile), kept current by Renovate. To see what an image contains:

```bash
docker run --rm ghcr.io/iuliandita/caddy-cloudflare-redis:latest caddy build-info
```

## Quick use

```bash
docker run --rm \
  -p 80:80 \
  -p 443:443 \
  -p 443:443/udp \
  -e CLOUDFLARE_API_TOKEN \
  -v "$PWD/Caddyfile:/etc/caddy/Caddyfile:ro" \
  -v caddy_data:/data \
  -v caddy_config:/config \
  ghcr.io/iuliandita/caddy-cloudflare-redis:alpine
```

`-e CLOUDFLARE_API_TOKEN` passes the exported variable from your shell, so the token stays out of the command line. UDP 443 is for HTTP/3.

## Cloudflare DNS example

```caddyfile
{
    email admin@example.com
}

example.com {
    tls {
        dns cloudflare {env.CLOUDFLARE_API_TOKEN}
    }

    reverse_proxy 127.0.0.1:8080
}
```

Use a scoped Cloudflare API token with `Zone / Zone / Read` and `Zone / DNS / Edit` on the relevant zones.
Do not bake the token into the image or commit it into your Caddyfile.

## Redis storage example

```caddyfile
{
    storage redis {
        host redis
        port 6379
        db 0
        key_prefix caddy
    }
}
```

Redis then holds your certificates and their private keys, so keep it on a private network and require a password. See the [module docs](https://github.com/pberkel/caddy-storage-redis) for authentication, TLS, and encryption options.

## Entrypoint behavior

The image starts as root only long enough to repair ownership on common Caddy writable paths:

```text
/var/log/caddy
/data
/config
```

It then drops privileges with `su-exec` and runs Caddy as the `caddy` user.

On every start, each of these paths that exists and whose top-level owner is not `caddy` is re-owned
recursively. A path whose top-level directory is already owned by `caddy` is left alone, even if files inside
it are not. The Caddy process itself never runs as root.

The entrypoint therefore has to start as root:

- `--user` and Kubernetes `runAsNonRoot` do not work with it
- with `--cap-drop ALL`, add back `CHOWN`, `SETUID`, `SETGID`, and `NET_BIND_SERVICE`

## Healthcheck

The Docker healthcheck probes Caddy's admin API:

```text
http://127.0.0.1:2019/config/
```

This works with Caddy's default admin endpoint. If you disable the admin API in global Caddy config, the container healthcheck will fail unless you override it.

## Build locally

```bash
docker build -t caddy-cloudflare-redis:local .
docker run --rm caddy-cloudflare-redis:local caddy list-modules | grep -E 'dns.providers.cloudflare|storage.redis'
```

## Publishing

GitHub Actions publishes to GHCR and Docker Hub on image changes to `main`, on the daily schedule, and on manual dispatch.

Each platform is built once, without a layer cache. The build is tested and scanned with Trivy, and that same archive is then pushed to both registries, so they serve identical digests. A fixable HIGH or CRITICAL finding on either platform stops the publish. A failed nightly opens an issue.

Docker Hub needs the repository secrets `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN`.

## Verify an image

Images carry SBOM and provenance attestations, and are signed with [cosign](https://github.com/sigstore/cosign) by the build workflow:

```bash
cosign verify ghcr.io/iuliandita/caddy-cloudflare-redis:latest \
  --certificate-identity https://github.com/iuliandita/caddy-cloudflare-redis/.github/workflows/build.yml@refs/heads/main \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

## License

MIT.
