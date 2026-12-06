# Phase 8 — Publish images to GHCR

Goal: GitHub Actions builds the four production images and pushes them to **GitHub Container Registry**. The server only *pulls*: it never builds.

Files produced: `.github/workflows/build-images.yml`, `docker-compose.ghcr.yml`.

> Validated: actionlint, plus `docker compose config` with both files merged (`build:` removed, the GHCR names pinned to `IMAGE_TAG`).
> Reference: [github_actions_cheat_sheet.md](../github_actions_cheat_sheet.md) · [docker_cheat_sheet.md § My Django stack](../docker_cheat_sheet.md#my-django-stack)

---

## 0. Why build in CI, not on the server

| Build on the server | Build in CI → pull ← my choice |
|---------------------|--------------------------------|
| A 1 GB server can run out of memory mid-build | GitHub's runner does the heavy lifting |
| The site is slow while it builds | A pull takes seconds |
| What runs = whatever built that day | What runs = an image tagged with the **exact commit** |
| Rollback = rebuild old code | Rollback = pull an older tag |

```
push to main ─▶ build-images.yml ─▶ ghcr.io/<owner>/django_starter-{django,postgres,traefik,nginx}:<sha> + :latest
pull request ─▶ build-images.yml ─▶ build only (proves the Dockerfiles still work), push nothing
```

---

## 1. `.github/workflows/build-images.yml`

```yaml
name: Build images

on:
  pull_request:
  push:
    branches: [main]
  workflow_dispatch:            # a "Run workflow" button in the Actions tab

concurrency:
  group: build-images-${{ github.head_ref || github.ref }}
  cancel-in-progress: true

jobs:
  build:
    runs-on: ubuntu-latest
    permissions:
      contents: read
      packages: write          # push to ghcr.io with the automatic GITHUB_TOKEN
    strategy:
      fail-fast: false         # one broken image doesn't cancel the other three
      matrix:
        image: [django, postgres, traefik, nginx]
    steps:
      - name: Checkout
        uses: actions/checkout@v7

      - name: Set up Docker Buildx
        uses: docker/setup-buildx-action@v4

      - name: Log in to GHCR
        if: github.event_name != 'pull_request'
        uses: docker/login-action@v4
        with:
          registry: ghcr.io
          username: ${{ github.actor }}
          password: ${{ secrets.GITHUB_TOKEN }}

      # GHCR wants lowercase; the owner login may have capitals.
      - name: Image name
        run: echo "IMAGE=ghcr.io/${GITHUB_REPOSITORY_OWNER,,}/django_starter-${{ matrix.image }}" >> "$GITHUB_ENV"

      - name: Build (and push on main)
        uses: docker/build-push-action@v7
        with:
          context: .
          file: ./compose/production/${{ matrix.image }}/Dockerfile
          push: ${{ github.event_name != 'pull_request' }}
          platforms: linux/amd64          # the server's architecture
          tags: |
            ${{ env.IMAGE }}:${{ github.sha }}
            ${{ env.IMAGE }}:latest
          labels: |
            org.opencontainers.image.source=${{ github.server_url }}/${{ github.repository }}
            org.opencontainers.image.revision=${{ github.sha }}
          cache-from: type=gha,scope=${{ matrix.image }}
          cache-to: type=gha,scope=${{ matrix.image }},mode=max
```

| Piece | Lesson |
|-------|--------|
| `permissions: packages: write` | `GITHUB_TOKEN` can push to *this repo's* packages. No personal token needed in CI |
| `matrix.image` | One job definition, four parallel jobs. The folder name = the image suffix |
| `${VAR,,}` | Bash: lowercase. `IbrahimMurad` → `ibrahimmurad` |
| `>> "$GITHUB_ENV"` | Makes `IMAGE` available as `env.IMAGE` in **later** steps |
| `push: ${{ … != 'pull_request' }}` | PRs build only. PRs from forks have no write token anyway |
| `:<sha>` and `:latest` | Deploy uses the SHA (exact). `latest` is a convenience |
| `org.opencontainers.image.source` label | Links the package to the repo: it shows on the repo page and inherits its access |
| `cache-from/to: type=gha` | Layers are cached in GitHub Actions' cache. `scope` keeps the four images apart. `mode=max` also caches the build stage |
| `platforms: linux/amd64` | Building on a Mac M-series for an Intel server is where this bites. Here the runner is amd64 anyway |

> Docker's actions are pinned to a **major** (`@v4`, `@v7`), which is safe: they publish moving major tags. `astral-sh/setup-uv` doesn't (see Phase 6). Dependabot bumps them all.

---

## 2. `docker-compose.ghcr.yml` — the server overlay

```yaml
# Overlay for the SERVER: use the images CI pushed, and never build here.
# The server's .env:  COMPOSE_FILE=docker-compose.production.yml:docker-compose.ghcr.yml
#                     IMAGE_TAG=<commit SHA>   (the deploy script sets it)

x-ghcr: &ghcr
  build: !reset null

services:
  django:
    <<: *ghcr
    image: ghcr.io/ibrahimmurad/django_starter-django:${IMAGE_TAG:-latest}
  postgres:
    <<: *ghcr
    image: ghcr.io/ibrahimmurad/django_starter-postgres:${IMAGE_TAG:-latest}
  traefik:
    <<: *ghcr
    image: ghcr.io/ibrahimmurad/django_starter-traefik:${IMAGE_TAG:-latest}
  nginx:
    <<: *ghcr
    image: ghcr.io/ibrahimmurad/django_starter-nginx:${IMAGE_TAG:-latest}
```

| Concept | Meaning |
|---------|---------|
| **Overlay** (`-f a.yml -f b.yml`) | Later files are *merged* over earlier ones: maps merge key by key, `image:` is replaced |
| `!reset null` | Removes `build:` from the merged result, so `up` can't fall back to building |
| ⚠️ pre-commit's `check-yaml` | Rejects `!reset` ("could not determine a constructor") → `args: [--unsafe]` on that hook (Phase 3 config already has it) |
| `x-ghcr:` + `&ghcr` / `<<: *ghcr` | `x-` keys are ignored by compose. The YAML anchor reuses the block 4 times |
| `COMPOSE_FILE` in `.env` | Every `docker compose …` on the server uses both files, without typing `-f` |
| Why an overlay, not editing production.yml | The server never edits a tracked file, so `git pull` never conflicts |

Check what compose will really run:

```bash
IMAGE_TAG=abc123 docker compose -f docker-compose.production.yml -f docker-compose.ghcr.yml config | grep -E 'image:|build:'
# only image: lines, all :abc123
docker compose config --images     # just the image names
```

---

## 3. One-time GitHub settings

1. Push to `main` once. The packages appear under **your profile → Packages** (private if the repo is private).
2. If a package isn't linked to the repo, open it: **Package settings → Manage Actions access → Add repository** (Role: Write). The `source` label usually does this for you.
3. The **server** needs a token to pull private images (Phase 9): a *classic* PAT with only `read:packages`.

## 4. Try it

```bash
git push                                   # on a PR: "Build images" runs, 4 green jobs, nothing pushed
# after merging to main:
docker pull ghcr.io/<owner>/django_starter-django:latest   # needs `docker login ghcr.io` if private
docker image inspect ghcr.io/<owner>/django_starter-django:latest \
  --format '{{ index .Config.Labels "org.opencontainers.image.revision" }}'   # = the commit SHA
```

| Error | Fix |
|-------|-----|
| `denied: installation not allowed to Write organization package` / `permission_denied: write_package` | Missing `packages: write`, or the package belongs to another repo → step 2 above |
| `repository name must be lowercase` | Use `${GITHUB_REPOSITORY_OWNER,,}` |
| On the server: `manifest unknown` | That tag wasn't pushed (yet). Wait for the workflow |
| On the server: `unauthorized` / `denied` | `docker login ghcr.io` with the `read:packages` PAT |

Next: [Phase 9 — the server and deploys](./10_deploy_server.md).
