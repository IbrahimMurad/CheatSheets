# Reverse Proxy Cheat Sheet — Traefik & nginx

A **reverse proxy** sits in front of the app: it receives every request, terminates TLS (HTTPS), and forwards to the right container.
My stack: **Traefik** at the edge (certificates, routing) → **gunicorn** (Django) and **nginx** (`/media/`). Setup: [Phase 7](./project-setup/08_production_images.md).

```
client ──HTTPS──▶ traefik ──HTTP──▶ django:5000
                           └─HTTP──▶ nginx:80 (/media/)
```

Django must know the original request was HTTPS: `SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")`. Otherwise you get a redirect loop or broken CSRF.

---

## Traefik (v3)

### Vocabulary

| Term | Is | Mine |
|------|----|------|
| **Entry point** | A port Traefik listens on | `web` :80, `web-secure` :443 |
| **Router** | Rule (host/path) → service | `django`, `media` |
| **Middleware** | Changes the request/response on the way | `security-headers` |
| **Service** | Where to send it (load balancer over servers) | `http://django:5000` |
| **Certificate resolver** | How certificates are obtained | `letsencrypt` (HTTP challenge) |
| **Provider** | Where the dynamic config comes from | `file` (mine), `docker` (labels) |

**Static config** (start-up only: entry points, resolvers, providers) → command flags or `traefik.yml`.
**Dynamic config** (routers, middlewares, services; hot-reloaded) → the provider (`dynamic.yml` or container labels).

### Static config as flags (in compose)

```yaml
command:
  - --providers.file.filename=/etc/traefik/dynamic.yml
  - --entrypoints.web.address=:80
  - --entrypoints.web.http.redirections.entrypoint.to=web-secure     # all HTTP → HTTPS
  - --entrypoints.web.http.redirections.entrypoint.scheme=https
  - --entrypoints.web-secure.address=:443
  - --certificatesresolvers.letsencrypt.acme.email=${ACME_EMAIL}
  - --certificatesresolvers.letsencrypt.acme.storage=/etc/traefik/acme/acme.json   # chmod 600, on a volume!
  - --certificatesresolvers.letsencrypt.acme.httpchallenge.entrypoint=web
  # - --certificatesresolvers.letsencrypt.acme.caserver=https://acme-staging-v02.api.letsencrypt.org/directory  # while testing
  # - --log.level=DEBUG
  # - --accesslog=true
```

### Dynamic config (`dynamic.yml`)

```yaml
http:
  routers:
    django:
      rule: 'Host(`{{ env "DOMAIN" }}`)'              # Go template: read env var
      entryPoints: [web-secure]
      middlewares: [security-headers]
      service: django
      tls: { certResolver: letsencrypt }
  middlewares:
    security-headers:
      headers: { contentTypeNosniff: true, referrerPolicy: same-origin }
  services:
    django:
      loadBalancer:
        servers: [{ url: "http://django:5000" }]
```

### Rules

```
Host(`example.com`)                         Host(`a.com`) || Host(`www.a.com`)
PathPrefix(`/media/`)                       Path(`/exact`)
Host(`a.com`) && PathPrefix(`/api/`)        HostRegexp(`^.+\.a\.com$`)
Header(`X-Thing`, `value`)                  Method(`POST`)
```

**Priority** = rule length by default: the longer (more specific) rule wins. Override with `priority: 100`.

### Handy middlewares

```yaml
middlewares:
  www-to-apex:                       # www.a.com → a.com
    redirectRegex:
      regex: "^https://www\\.(.+)"
      replacement: "https://${1}"
      permanent: true
  limit-body:
    buffering: { maxRequestBodyBytes: 10485760 }     # 10 MB uploads
  admin-ip:
    ipAllowList: { sourceRange: ["203.0.113.7/32"] }
  rate-limit:
    rateLimit: { average: 50, burst: 100 }
  basic-auth:                        # htpasswd -nbB user pass  ($ → $$ inside compose)
    basicAuth: { users: ["user:$2y$05$..."] }
  strip-api:
    stripPrefix: { prefixes: ["/api"] }
```

### Labels instead of a file (docker provider)

```yaml
traefik:
  command: [--providers.docker=true, --providers.docker.exposedbydefault=false, ...]
  volumes: ["/var/run/docker.sock:/var/run/docker.sock:ro"]   # ⚠️ socket = root on the host
django:
  labels:
    - traefik.enable=true
    - traefik.http.routers.django.rule=Host(`example.com`)
    - traefik.http.routers.django.tls.certresolver=letsencrypt
    - traefik.http.services.django.loadbalancer.server.port=5000
```

I use the **file** provider: no Docker socket in a public-facing container, and routing lives in one readable file.

### Troubleshooting

| Symptom | Check |
|---------|-------|
| Self-signed "TRAEFIK DEFAULT CERT" | ACME failed: `docker compose logs traefik \| grep -i acme` → DNS, port 80, rate limit |
| `too many certificates already issued` / `too many failed authorizations` | Let's Encrypt rate limit: use the **staging** `caserver` while testing; keep `acme.json` on a volume |
| `permissions 644 for acme.json are too open` | `chmod 600` (done in my Dockerfile) |
| 404 page not found (plain text) | No router matched: Host rule ≠ the domain you typed, or `{{ env "DOMAIN" }}` empty |
| 502 Bad Gateway | Router matched, backend down/wrong port: `docker compose ps`, `logs django` |
| 504 Gateway Timeout | Backend too slow: gunicorn `--timeout`, slow query |

---

## nginx

### Anatomy

```nginx
server {
    listen 80;
    server_name example.com;              # _ = catch-all
    client_max_body_size 10M;             # upload limit (default 1M!)

    location /media/ {                    # prefix match
        alias /usr/share/nginx/media/;    # /media/a.jpg → /usr/share/nginx/media/a.jpg
        expires 7d;                       # Cache-Control: max-age
        add_header X-Content-Type-Options "nosniff" always;
    }

    location / {
        proxy_pass http://django:5000;    # nginx as the proxy (if no Traefik)
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

| Gotcha | Remember |
|--------|----------|
| `alias` vs `root` | `root /srv;` + `/media/a.jpg` → `/srv/media/a.jpg` (appends the full path). `alias /srv/m/;` replaces the location prefix. With `alias`, both should end in `/` |
| `location` matching | `= /x` exact > `^~ /x` prefix (stop) > `~ regex` (first in file order) > longest plain prefix |
| `add_header` inheritance | Headers in a `location` **replace** all from the `server` block, not add to them |
| `proxy_pass http://b;` vs `http://b/;` | With a trailing `/`, the matched location prefix is cut off |
| Upload 413 | `client_max_body_size` |

### Private media (permission-checked downloads)

```nginx
location /protected-media/ {
    internal;                              # only reachable via X-Accel-Redirect
    alias /usr/share/nginx/media/;
}
```

```python
def download(request, pk):
    doc = get_object_or_404(Document, pk=pk, owner=request.user)   # Django checks permission
    response = HttpResponse()
    response["X-Accel-Redirect"] = f"/protected-media/{doc.file.name}"   # nginx sends the bytes
    return response
```

### Commands

```bash
docker compose exec nginx nginx -t           # test config syntax
docker compose exec nginx nginx -s reload    # reload without downtime
docker compose exec nginx nginx -T           # print the full effective config
```

---

## Testing with curl

```bash
curl -I https://example.com                                    # headers only
curl -sI http://example.com | grep -i location                 # where does it redirect?
curl -skI --resolve example.com:443:127.0.0.1 https://example.com/   # pretend DNS → local stack
curl -sI https://example.com/static/css/app.css | grep -i -E 'cache-control|content-encoding'
curl -sI -H 'Accept-Encoding: br, gzip' https://example.com/static/css/app.css
openssl s_client -connect example.com:443 -servername example.com </dev/null 2>/dev/null \
  | openssl x509 -noout -issuer -dates                         # who issued the cert, until when
```
