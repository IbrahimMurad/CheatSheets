# @@NAME@@

@@DESCRIPTION@@

## Requirements

git, Docker (with Compose), [uv](https://docs.astral.sh/uv/), [just](https://just.systems/).

## Local development

```bash
uv sync                 # host venv: editor, pre-commit, mypy
uv run pre-commit install
just build              # build the local images
just up                 # http://localhost:8000 · emails: http://localhost:8025
just manage createsuperuser
just test               # pytest against Postgres
just                    # list every recipe
```

## Layout

| Path | What |
|------|------|
| `config/` | settings (`base / local / test / production`), urls, wsgi |
| `@@SLUG@@/` | the Django apps (`users` = custom user) |
| `compose/` | Dockerfiles + start scripts, server scripts (`make-envs`, `deploy`) |
| `.envs/` | env files: `.local/` (committed, dev only), `.production.example/` (templates) |
| `.github/` | CI, image builds to GHCR, Dependabot |

## Deploy

Pushing to `main` builds the images and publishes them to `ghcr.io/@@OWNER@@/@@SLUG@@-*`.
On the server (once): clone, `compose/production/make-envs <domain> <email>`, `docker login ghcr.io`.
Each release: `compose/production/deploy` (or `compose/production/deploy <sha>` to roll back).
