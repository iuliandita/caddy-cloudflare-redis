# caddy-cloudflare-redis

The official [Caddy](https://caddyserver.com) Alpine image, rebuilt with three extra modules and ready-made config for them:

- [caddy-dns/cloudflare](https://github.com/caddy-dns/cloudflare): get certificates through Cloudflare DNS-01 challenges, including wildcards, without exposing port 80
- [pberkel/caddy-storage-redis](https://github.com/pberkel/caddy-storage-redis): keep certificates and other Caddy state in Redis, so several Caddy instances can share them
- [WeidiDeng/caddy-cloudflare-ip](https://github.com/WeidiDeng/caddy-cloudflare-ip): see the real visitor address behind the Cloudflare proxy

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

This serves every subdomain of your domain over HTTPS, with one wildcard certificate. You need Docker Compose, a domain on Cloudflare whose DNS records point to your server, and an API token (see [Cloudflare token](#cloudflare-token)).

`.env`:

```shell
DOMAIN=example.com
CLOUDFLARE_API_TOKEN=your-token
```

`Caddyfile`:

```caddyfile
{
	import /etc/caddy-snippets/cloudflare-dns

	# Remove this line if your DNS records are not proxied by Cloudflare.
	import /etc/caddy-snippets/cloudflare-proxy
}

*.{$DOMAIN} {
	encode

	@whoami host whoami.{$DOMAIN}
	handle @whoami {
		reverse_proxy whoami:80
	}

	# Add more services here, each with its own matcher and handle block.

	handle {
		respond "Not found" 404
	}
}
```

`compose.yaml`:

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
      DOMAIN: ${DOMAIN:?set DOMAIN in .env}
      CLOUDFLARE_API_TOKEN: ${CLOUDFLARE_API_TOKEN:?set CLOUDFLARE_API_TOKEN in .env}
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - caddy_data:/data
      - caddy_config:/config

  # A small test page that shows the request it received.
  whoami:
    image: traefik/whoami
    restart: unless-stopped

volumes:
  caddy_data:
  caddy_config:
```

Run `docker compose up -d` and open `https://whoami.example.com`. UDP 443 is for HTTP/3.

If the records are proxied by Cloudflare, set the zone's SSL/TLS mode to "Full (strict)". The "Flexible" mode causes a redirect loop.

## Examples

Complete files to copy:

| Example | What it sets up |
| --- | --- |
| [reverse-proxy](https://github.com/iuliandita/caddy-cloudflare-redis/tree/main/examples/reverse-proxy) | the quick start above |
| [redis](https://github.com/iuliandita/caddy-cloudflare-redis/tree/main/examples/redis) | certificates in a password-protected Redis |
| [kubernetes](https://github.com/iuliandita/caddy-cloudflare-redis/tree/main/examples/kubernetes) | two replicas without root that share certificates through Redis |

## Ready-made config

The image has a snippet for each module. Nothing is active until you import it inside the global options block, the `{ }` at the top of your Caddyfile:

```caddyfile
{
	import /etc/caddy-snippets/cloudflare-dns
	import /etc/caddy-snippets/cloudflare-proxy
	import /etc/caddy-snippets/redis
}
```

| Snippet | What it does | Settings |
| --- | --- | --- |
| [`cloudflare-dns`](https://github.com/iuliandita/caddy-cloudflare-redis/blob/main/snippets/cloudflare-dns) | gets every certificate through Cloudflare DNS | `CLOUDFLARE_API_TOKEN` (required) |
| [`cloudflare-proxy`](https://github.com/iuliandita/caddy-cloudflare-redis/blob/main/snippets/cloudflare-proxy) | uses the visitor's address instead of Cloudflare's | none |
| [`redis`](https://github.com/iuliandita/caddy-cloudflare-redis/blob/main/snippets/redis) | keeps certificates in Redis | `REDIS_ADDRESS` (`redis:6379`), `REDIS_USERNAME`, `REDIS_PASSWORD`, `REDIS_DB` (`0`), `REDIS_KEY_PREFIX` (`caddy`), `REDIS_TLS` (`false`) |

The settings are environment variables; defaults are in parentheses. If you need other options, copy the snippet into your Caddyfile and change it there.

### Cloudflare token

Create a scoped API token, not the global API key, with `Zone / Zone / Read` and `Zone / DNS / Edit` on the zones you need. Do not bake it into an image or commit it.

To use Cloudflare DNS for one site only, skip the snippet and add this to that site:

```caddyfile
tls {
	dns cloudflare {env.CLOUDFLARE_API_TOKEN}
}
```

### Redis

Redis holds your certificates and their private keys. Keep it on a private network and require a password. Caddy does not start if it cannot reach Redis. See the [module docs](https://github.com/pberkel/caddy-storage-redis) for encryption, Sentinel, and cluster options.

### Reload

Apply a changed Caddyfile without downtime:

```bash
docker compose exec -w /etc/caddy caddy caddy reload
```

Some editors replace a file when they save it. A Caddyfile that is mounted as a single file then still shows the old content in the container. Restart the container, or mount the directory that holds it.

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
docker run --rm caddy-cloudflare-redis:local caddy list-modules | grep -E 'cloudflare|storage.redis'
```

## Publishing

GitHub Actions publishes on image changes to `main`, every day, and on manual dispatch. Each platform is built once, on a native runner. The compiled Caddy binary is reused until a pinned version or the Go toolchain changes; the Alpine packages are always updated from scratch. The archive that passes the tests and the Trivy scan is the one pushed to both registries.

A fixable HIGH or CRITICAL finding on either platform stops the publish. A failed nightly opens an issue.

Publishing needs the repository secrets `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN`.

## Security

Report vulnerabilities [privately on GitHub](https://github.com/iuliandita/caddy-cloudflare-redis/security/advisories/new). Only the current Caddy release is supported.

## License

The build files are MIT licensed. Caddy and the bundled modules keep their own licenses.
