# Security policy

## Reporting a vulnerability

Open a [private vulnerability report](https://github.com/iuliandita/caddy-cloudflare-redis/security/advisories/new) on GitHub.

Do not open a public issue for exploitable vulnerabilities until there is a fix or mitigation.

## Supported image

Only the current Caddy release tracked by this repository is supported.

## Scope

This repository packages Caddy with selected third-party modules. Vulnerabilities may come from:

- the official Caddy base image
- Caddy itself
- bundled Go dependencies
- `github.com/caddy-dns/cloudflare`
- `github.com/pberkel/caddy-storage-redis`
- Alpine packages in the final image

CI rebuilds the image daily to pick up base image and Alpine package fixes, and does not publish while a fixable HIGH or CRITICAL finding is open.
