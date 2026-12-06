# Phase 9 — The server & deploys

Goal: a fresh Ubuntu server → live HTTPS site in one sitting. After that, every deploy is **one command**.

Files produced:
- `.envs/.production.example/server.env`
- `compose/production/make-envs`
- `compose/production/deploy`

> Verified on a simulated server (clone → make-envs → deploy, with the GHCR pull stubbed by locally tagged images):
> - make-envs writes 600 files and refuses to overwrite them.
> - Deploying an unpublished commit fails and changes nothing.
> - A deploy migrates, then swaps the containers; a rollback goes back to the old SHA.
> - Routes: `/admin/` 404, the secret admin path 302 → login, static 200.
>
> Reference: [deploy routine in git_my_workflow.md](../git_my_workflow.md) · [postgresql_cheat_sheet.md § Backups in Docker](../postgresql_cheat_sheet.md#backups-in-docker)

---

## 0. The deploy flow

```
laptop: git push ─▶ PR ─▶ CI ✅ + Build images ✅ ─▶ merge
                                                   │
                         GHCR: django_starter-*:<sha> pushed
                                                   │
server: compose/production/deploy ─────────────────┘
        git pull → pull images :<sha> → migrate → up -d → prune old images
```

---

## 1. One-time server setup (Ubuntu, as root)

```bash
# 1. A user that runs everything (no root, no sudo for docker)
adduser deploy
usermod -aG sudo deploy
rsync --archive --chown=deploy:deploy ~/.ssh /home/deploy    # same SSH key works

# 2. Docker (skip if the provider image has it)
curl -fsSL https://get.docker.com | sh
usermod -aG docker deploy
systemctl enable docker

# 3. Swap on a 1 GB server: absorbs short peaks (migrate while the app runs)
fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
echo '/swapfile none swap sw 0 0' >> /etc/fstab

# 4. Firewall: SSH, HTTP (Let's Encrypt needs :80), HTTPS
ufw allow 22,80,443/tcp && ufw enable
```

5. **DNS:** an `A` record from the domain to the server's IP. Check with `dig +short example.com` before step 9: Let's Encrypt fails until it resolves (and too many failures = rate limited for an hour).

Log out, then `ssh deploy@<ip>`. `docker ps` must work **without sudo**.

## 2. One-time project setup (as `deploy`)

```bash
# 6. The code. Private repo → a read-only deploy key:
ssh-keygen -t ed25519 -N "" -f ~/.ssh/id_ed25519
cat ~/.ssh/id_ed25519.pub            # → repo Settings → Deploy keys → Add (no write access)
git clone git@github.com:<owner>/<project>.git ~/<project>
cd ~/<project>

# 7. Settings files, fresh secrets (§3)
compose/production/make-envs example.com you@example.com
nano .envs/.production/.django       # fill the SMTP settings

# 8. Pull access to private images: classic PAT with ONLY read:packages
echo '<token>' | docker login ghcr.io -u <github-user> --password-stdin

# 9. First deploy + an admin
compose/production/deploy
docker compose run --rm django python manage.py createsuperuser
```

Save the 3 generated files in a password manager: **they exist nowhere else**.

---

## 3. `compose/production/make-envs`

Template for `.env`, `.envs/.production.example/server.env`:

```bash
# compose/production/make-envs writes this to ./.env on the server (gitignored).
# Docker Compose reads ./.env by itself, for ${VARIABLES} inside the compose files.
COMPOSE_FILE=docker-compose.production.yml:docker-compose.ghcr.yml
IMAGE_TAG=latest
DOMAIN=example.com
ACME_EMAIL=
```

The script:

```bash
#!/bin/bash
# Run ONCE on the server: writes the three gitignored settings files from the
# templates in .envs/.production.example/, with fresh secrets.
#   compose/production/make-envs example.com you@example.com
set -o errexit
set -o pipefail
set -o nounset

if [ "$#" -ne 2 ]; then
  echo "Usage: compose/production/make-envs <domain> <e-mail for Let's Encrypt>" >&2
  exit 1
fi
domain="$1"
email="$2"

cd "$(dirname "$0")/../.."
templates=.envs/.production.example

for file in .envs/.production/.django .envs/.production/.postgres .env; do
  if [ -e "$file" ]; then
    echo "$file already exists; delete it first to make it again." >&2
    exit 1
  fi
done

# Letters and digits only: safe in any file format or URL.
random() {
  tr -dc 'A-Za-z0-9' </dev/urandom | head -c "$1" || true
}

# One gunicorn worker ≈ 75 MB: 2 on a 1 GB server, 3 above.
memory_kb="$(awk '/^MemTotal:/ { print $2 }' /proc/meminfo)"
if [ "$memory_kb" -lt 1600000 ]; then workers=2; else workers=3; fi

mkdir -p .envs/.production
umask 077   # the new files: readable by this user only

sed \
  -e "s|^DJANGO_SECRET_KEY=.*|DJANGO_SECRET_KEY=$(random 64)|" \
  -e "s|^DJANGO_ALLOWED_HOSTS=.*|DJANGO_ALLOWED_HOSTS=${domain}|" \
  -e "s|^DJANGO_CSRF_TRUSTED_ORIGINS=.*|DJANGO_CSRF_TRUSTED_ORIGINS=https://${domain}|" \
  -e "s|^DJANGO_ADMIN_URL=.*|DJANGO_ADMIN_URL=admin-$(random 20)/|" \
  -e "s|^DJANGO_DEFAULT_FROM_EMAIL=.*|DJANGO_DEFAULT_FROM_EMAIL=noreply@${domain}|" \
  -e "s|^GUNICORN_WORKERS=.*|GUNICORN_WORKERS=${workers}|" \
  "$templates/.django" >.envs/.production/.django

sed \
  -e "s|^POSTGRES_PASSWORD=.*|POSTGRES_PASSWORD=$(random 40)|" \
  "$templates/.postgres" >.envs/.production/.postgres

sed \
  -e "s|^IMAGE_TAG=.*|IMAGE_TAG=$(git rev-parse HEAD)|" \
  -e "s|^DOMAIN=.*|DOMAIN=${domain}|" \
  -e "s|^ACME_EMAIL=.*|ACME_EMAIL=${email}|" \
  "$templates/server.env" >.env

echo "Wrote .envs/.production/.django, .envs/.production/.postgres and .env."
echo "Still to fill in by hand: the SMTP settings in .envs/.production/.django."
echo "Admin: https://${domain}/$(sed -n 's/^DJANGO_ADMIN_URL=//p' .envs/.production/.django)"
echo "Keep a copy of the three files in a password manager: they are not in git."
```

| Bash idea | Meaning |
|-----------|---------|
| `cd "$(dirname "$0")/../.."` | Works from any directory: go to the repo root relative to the script |
| `tr -dc 'A-Za-z0-9' </dev/urandom \| head -c N` | N random safe characters. `\|\| true`: `tr` gets SIGPIPE when `head` stops, which `pipefail` would treat as failure |
| `umask 077` | Files created after this are `rw-------` |
| `sed -e 's\|^KEY=.*\|KEY=value\|' template > file` | Fill a template. `\|` as the delimiter because values contain `/` |
| `>&2` | Errors to stderr |

---

## 4. `compose/production/deploy`

```bash
#!/bin/bash
#   compose/production/deploy             # the newest commit on main
#   compose/production/deploy <full sha>  # a given commit, e.g. to roll back
set -o errexit
set -o pipefail
set -o nounset

# The body is a function called on the last line: `git pull` may rewrite this
# very file, and bash reads a script while running it. Wrapped, it's all read first.
main() {
  cd "$(dirname "$0")/../.."

  git pull --ff-only
  local tag="${1:-$(git rev-parse HEAD)}"
  echo "Deploying ${tag}"

  # A variable from the shell beats the one in .env. Pull first: if the images
  # aren't there, stop with .env (and every running container) untouched.
  IMAGE_TAG="${tag}" docker compose pull
  sed -i "s|^IMAGE_TAG=.*|IMAGE_TAG=${tag}|" .env

  docker compose run --rm django python manage.py migrate   # schema first, then the new code
  docker compose up -d --no-build --remove-orphans
  docker image prune -af --filter "until=720h"              # keep a month for rollbacks

  docker compose ps
}

main "$@"
exit
```

| Line | Why |
|------|-----|
| `--ff-only` | The server never makes its own commits. If history diverged, stop instead of merging |
| Pinned SHA, not `latest` | If CI is still building, `latest` silently gives the *previous* images. A SHA fails loudly with `manifest unknown` |
| Pull **before** writing `.env` | A failed pull leaves `.env` pointing at images that exist. (I found this bug while testing: quiz_craft and yawmia both write first.) |
| `migrate` in a one-off container before `up` | The old app keeps serving during migrate. The new code never starts against an old schema |
| `--no-build` | Belt and braces with `!reset null`: never build on the server |
| `--remove-orphans` | Removes containers of services you deleted from compose |

> **Migrations must be backward compatible** for this to be safe: for one deploy, the *old* code runs on the *new* schema. Rename/remove a column in two deploys: first stop using it, then drop it.

## 5. Day-to-day

| Changed | Do |
|---------|-----|
| Code, migrations, deps, static, translations | `compose/production/deploy` (it's all in the image) |
| A compose file | `compose/production/deploy` (`up -d` applies it) |
| `.envs/.production/.django` | `docker compose up -d --force-recreate django` |
| `.env` (DOMAIN…) | `docker compose up -d` |
| Roll back | `compose/production/deploy <old full sha>`. Migrations are **not** undone: `migrate <app> <number>` first if needed |

```bash
docker compose ps                                  # all Up, postgres (healthy)
docker compose logs -f --tail=100 django           # gunicorn access log + errors
docker compose logs traefik | grep -i acme         # certificate problems
docker compose exec django python manage.py shell  # careful: production data
docker compose exec postgres psql -U <user> <db>
df -h && docker system df                          # disk: images pile up
```

## 6. Backups (the maintenance scripts in the postgres image)

```bash
docker compose exec postgres backup                       # → /backups/backup_2026_12_04T10_00_00.sql.gz
docker compose exec postgres backups                      # list
docker compose cp postgres:/backups/<file> ~/             # copy OFF the volume…
scp deploy@<ip>:~/<file> .                                # …and off the server (from the laptop)

docker compose stop django                                # restore: nobody writes meanwhile
docker compose exec postgres restore <file>
docker compose start django
```

Daily, from `crontab -e` (as `deploy`):

```
15 3 * * * cd ~/<project> && docker compose exec -T postgres backup >> ~/backup.log 2>&1
```

`-T`: cron has no terminal. A backup on the same disk as the database is **not** a backup: copy it elsewhere (another server, S3-compatible storage, your laptop).

## 7. Troubleshooting

| Symptom | Cause → fix |
|---------|-------------|
| Browser: certificate warning, Traefik log `acme: error … 400/403` | DNS not pointing here yet, or port 80 blocked. Fix it, then `docker compose restart traefik` |
| `required variable DOMAIN is missing a value` | No `.env` in the repo root, or running compose from another folder |
| `manifest unknown` | That SHA wasn't built: check the Actions tab (failed? still running?) |
| `unauthorized` on pull | `docker login ghcr.io` again (PAT expired?) |
| 400 Bad Request | Domain not in `DJANGO_ALLOWED_HOSTS` |
| 403 CSRF on login | `DJANGO_CSRF_TRUSTED_ORIGINS` missing `https://<domain>` |
| Redirect loop | `SECURE_PROXY_SSL_HEADER` missing (Django doesn't know it's behind HTTPS) |
| `git pull` refuses: local changes | Someone edited a tracked file on the server: `git diff`, move the change into git, `git checkout -- <file>` |
| Container keeps restarting | `docker compose logs django`: usually a missing env var (`ImproperlyConfigured`) |

Next: the code itself. Optional services (Redis, Celery…): [11_addons.md](./11_addons.md).
