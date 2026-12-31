# caddy-cloudflare-redis

The official [Caddy](https://caddyserver.com) Alpine image, rebuilt with two extra modules:

- [caddy-dns/cloudflare](https://github.com/caddy-dns/cloudflare): get certificates through Cloudflare DNS-01 challenges, including wildcards, without exposing port 80
- [pberkel/caddy-storage-redis](https://github.com/pberkel/caddy-storage-redis): keep certificates and other Caddy state in Redis, so several Caddy instances can share them

Source and issues: [github.com/iuliandita/caddy-cloudflare-redis](https://github.com/iuliandita/caddy-cloudflare-redis)

## Images

Both registries serve the same images with the same digests, for `linux/amd64` and `linux/arm64`:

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

Tags of the current release are rebuilt daily with current Alpine packages. Older versions are not updated. Pin a digest if you need an exact image.

The pinned Caddy, module, and dependency versions are at the top of the [Dockerfile](https://github.com/iuliandita/caddy-cloudflare-redis/blob/main/Dockerfile). To see what an image contains:

```bash
docker run --rm iuliandita/caddy-cloudflare-redis:latest caddy build-info
```

## Quick start

```bash
docker run -d --name caddy \
  -p 80:80 \
  -p 443:443 \
  -p 443:443/udp \
  -e CLOUDFLARE_API_TOKEN \
  -v "$PWD/Caddyfile:/etc/caddy/Caddyfile:ro" \
  -v caddy_data:/data \
  -v caddy_config:/config \
  iuliandita/caddy-cloudflare-redis:2
```

`-e CLOUDFLARE_API_TOKEN` passes the exported variable from your shell, so the token stays out of the command line. UDP 443 is for HTTP/3.

## Docker Compose

```yaml
services:
  caddy:
    image: iuliandita/caddy-cloudflare-redis:2
    restart: unless-stopped
    ports:
      - "80:80"
      - "443:443"
      - "443:443/udp"
    environment:
      CLOUDFLARE_API_TOKEN: ${CLOUDFLARE_API_TOKEN}
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - caddy_data:/data
      - caddy_config:/config

volumes:
  caddy_data:
  caddy_config:
```

## Cloudflare DNS

```caddyfile
*.example.com {
	tls {
		dns cloudflare {env.CLOUDFLARE_API_TOKEN}
	}
	reverse_proxy app:8080
}
```

`app` is the name of another container on the same Docker network.

Use a scoped API token (not the global API key) with `Zone / Zone / Read` and `Zone / DNS / Edit` on the zones you need. Do not bake the token into an image or commit it in your Caddyfile.

## Redis storage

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

Redis then holds your certificates and their private keys. Keep it on a private network, require a password, and see the [module docs](https://github.com/pberkel/caddy-storage-redis) for authentication, TLS, encryption, Sentinel, and cluster options.

## Permissions

By default, the entrypoint starts as root, fixes ownership of the paths below, and then runs Caddy as the `caddy` user. Caddy itself does not run as root.

```text
/var/log/caddy
/data
/config
```

On every start, each of these paths that exists and is not owned by `caddy` is re-owned recursively. Only the top-level directory is checked: if `caddy` owns it, files inside it are left alone, whoever owns them.

The `caddy` user is always uid `101` and gid `102`. The entrypoint does not touch other mounted files, such as your Caddyfile or TLS keys, so make sure that user can read them. Images from before 2027 may use `100:101`. If Caddy cannot read a mounted file after an upgrade, run `chown 101:102` on it.

With `--cap-drop ALL`, add back `CHOWN`, `SETUID`, `SETGID`, and `NET_BIND_SERVICE`.

### Without root

The container can also run without root from the start, with a read-only root filesystem:

```bash
docker run -d --name caddy \
  --user 101:102 \
  --read-only \
  --cap-drop ALL \
  --cap-add NET_BIND_SERVICE \
  --security-opt no-new-privileges \
  -p 80:80 \
  -p 443:443 \
  -p 443:443/udp \
  -v "$PWD/Caddyfile:/etc/caddy/Caddyfile:ro" \
  -v caddy_data:/data \
  -v caddy_config:/config \
  iuliandita/caddy-cloudflare-redis:2
```

In Kubernetes, use `runAsNonRoot: true`, `runAsUser: 101`, `runAsGroup: 102`, and `fsGroup: 102`.

The entrypoint cannot fix ownership in this mode. New named volumes get the right owner from the image. Existing volumes and bind mounts must already be writable by the user you choose.

## Healthcheck

The healthcheck probes Caddy's admin API at `http://127.0.0.1:2019/config/`. If you turn the admin API off or move it, override or disable the healthcheck.

## Verify an image

Images carry SBOM and provenance attestations and are signed with [cosign](https://github.com/sigstore/cosign) by the build workflow:

```bash
cosign verify iuliandita/caddy-cloudflare-redis:latest \
  --certificate-identity https://github.com/iuliandita/caddy-cloudflare-redis/.github/workflows/build.yml@refs/heads/main \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

## Build locally

```bash
docker build -t caddy-cloudflare-redis:local .
docker run --rm caddy-cloudflare-redis:local caddy list-modules | grep -E 'dns.providers.cloudflare|storage.redis'
```

## Publishing

GitHub Actions publishes on image changes to `main`, every day, and on manual dispatch. Each platform is built once, on a native runner. The compiled Caddy binary is reused until a pinned version or the Go toolchain changes; the Alpine packages are always updated from scratch. The archive that passes the tests and the Trivy scan is the one pushed to both registries.

A fixable HIGH or CRITICAL finding on either platform stops the publish. A failed nightly opens an issue.

Publishing needs the repository secrets `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN`.

## Security

Report vulnerabilities [privately on GitHub](https://github.com/iuliandita/caddy-cloudflare-redis/security/advisories/new). Only the current Caddy release is supported.

## License

The build files are MIT licensed. Caddy and the bundled modules keep their own licenses.
