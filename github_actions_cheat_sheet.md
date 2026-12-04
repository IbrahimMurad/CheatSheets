# GitHub Actions (+ Dependabot, GHCR) Cheat Sheet

CI/CD that runs on GitHub's machines when something happens in the repo ([docs](https://docs.github.com/en/actions)).
My workflows: [Phase 6 CI](./project-setup/07_ci_github_actions.md) · [Phase 8 image publishing](./project-setup/09_ghcr_registry.md).

---

## Vocabulary

```
workflow (.github/workflows/ci.yml)        ← triggered by an event (push, pull_request, schedule…)
└── job (lint, test)                       ← each on a fresh VM (runs-on), in PARALLEL unless `needs:`
    └── step                               ← sequential; `run:` a shell command or `uses:` an action
```

- **Action** = reusable step from a repo: `uses: owner/repo@version`.
- **Runner** = the VM (`ubuntu-latest`, Docker preinstalled; public repos get bigger machines and unlimited minutes, private repos a monthly free quota).
- Jobs share **nothing** (files, env) unless passed via artifacts, cache or `outputs`.

---

## Triggers (`on:`)

```yaml
on:
  pull_request:                      # any PR (to any branch)
  push:
    branches: [main]
    tags: ["v*"]
    paths-ignore: ["docs/**", "**.md"]
  workflow_dispatch:                 # "Run workflow" button + `gh workflow run`
  schedule:
    - cron: "17 3 * * 1"             # Mondays 03:17 UTC (avoid :00, it's busy)
  workflow_run:                      # after another workflow finishes
    workflows: [CI]
    types: [completed]
```

## Job anatomy

```yaml
jobs:
  test:
    runs-on: ubuntu-latest
    needs: [lint]                    # wait for lint (default: parallel)
    if: github.event_name == 'push'  # condition
    timeout-minutes: 15              # default is 360!
    permissions:
      contents: read
      packages: write                # e.g. push to GHCR
    env:
      POSTGRES_HOST: localhost
    services:                        # sidecar containers (DBs)
      postgres:
        image: postgres:18
        env: { POSTGRES_PASSWORD: x }
        ports: ["5432:5432"]
        options: --health-cmd pg_isready --health-interval 5s --health-retries 10
    strategy:
      fail-fast: false
      matrix:
        python: ["3.13", "3.14"]     # job runs once per value: ${{ matrix.python }}
    steps:
      - uses: actions/checkout@v7
      - name: A shell step
        working-directory: backend
        run: |
          echo "multi-line"
          echo "IMAGE=ghcr.io/x/y" >> "$GITHUB_ENV"   # env var for LATER steps
      - name: Only when something failed
        if: failure()
        run: echo "debug info"
```

## Expressions & contexts

| Expression | Value |
|------------|-------|
| `${{ github.sha }}` | commit SHA |
| `${{ github.ref_name }}` | branch or tag name |
| `${{ github.head_ref }}` | PR source branch (empty on push) |
| `${{ github.repository }}` / `github.repository_owner` | `owner/repo` / `owner` |
| `${{ github.event_name }}` | `push`, `pull_request`… |
| `${{ secrets.NAME }}` | repo/env secret (masked in logs) |
| `${{ vars.NAME }}` | non-secret repo variable |
| `${{ hashFiles('uv.lock') }}` | cache keys |
| `success()` `failure()` `always()` `cancelled()` | step conditions |

Shell-side: `$GITHUB_ENV` (set env for later steps), `$GITHUB_OUTPUT` (step outputs), `$GITHUB_STEP_SUMMARY` (markdown on the run page).

---

## Actions I use

| Action | Pin | Purpose |
|--------|-----|---------|
| `actions/checkout` | `@v7` | clone the repo |
| `astral-sh/setup-uv` | `@v10.4.2` (no major tag after v7) | uv + cache (`enable-cache: true`) |
| `actions/cache` | `@v6` | cache any folder by key (pre-commit envs) |
| `actions/upload-artifact` | `@v7` | keep files from a run (test reports) |
| `docker/setup-buildx-action` | `@v4` | BuildKit builder (needed for gha cache) |
| `docker/login-action` | `@v4` | log in to GHCR |
| `docker/metadata-action` | `@v6` | compute image tags/labels |
| `docker/build-push-action` | `@v7` | build (+push) an image |

Find a version: `git ls-remote --tags --refs https://github.com/<owner>/<repo> | tail`.
Safest pin: full commit SHA (`@<sha> # v7.0.1`): tags can be moved, SHAs can't. Dependabot updates both.

---

## Docker builds with cache (pattern)

```yaml
- uses: docker/setup-buildx-action@v4
- uses: docker/build-push-action@v7
  with:
    context: .
    file: ./compose/production/django/Dockerfile
    push: false                      # PR: just prove it builds
    cache-from: type=gha,scope=django
    cache-to: type=gha,scope=django,mode=max
```

## GHCR (GitHub Container Registry)

```yaml
permissions:
  contents: read
  packages: write
steps:
  - uses: docker/login-action@v4
    with:
      registry: ghcr.io
      username: ${{ github.actor }}
      password: ${{ secrets.GITHUB_TOKEN }}     # automatic, no setup
```
- Image names must be **lowercase**: `ghcr.io/ibrahimmurad/…` (bash: `${GITHUB_REPOSITORY_OWNER,,}`).
- Packages of a private repo are private. The server logs in with a PAT (`read:packages`): `docker login ghcr.io -u <user>`.
- Link package ↔ repo: label `org.opencontainers.image.source=https://github.com/<owner>/<repo>`.

---

## Secrets

| Where | How |
|-------|-----|
| Repo secret | `gh secret set NAME` (prompts for the value) |
| List | `gh secret list` |
| Environment secret (e.g. `production`, with required reviewers) | `gh secret set NAME --env production` |
| Non-secret variable | `gh variable set NAME --body value` → `${{ vars.NAME }}` |

Secrets are **not** passed to workflows triggered by PRs from forks. Never `echo` a secret; never put one in a cache key.

---

## Dependabot (`.github/dependabot.yml`)

```yaml
version: 2
updates:
  - package-ecosystem: uv              # also: github-actions, docker, docker-compose, npm, pip
    directory: /
    schedule: { interval: weekly, day: monday }
    groups:
      python: { update-types: [minor, patch] }   # one PR for all small bumps
    ignore:
      - dependency-name: django
        update-types: [version-update:semver-minor, version-update:semver-major]
    open-pull-requests-limit: 5
```
PR comments it understands: `@dependabot rebase`, `recreate`, `merge`, `close`, `ignore this major version`, `ignore this dependency`.

---

## gh CLI for Actions

| Command | What |
|---------|------|
| `gh run list` | recent runs |
| `gh run watch` | follow the current run live |
| `gh run view <id> --log-failed` | only the failing steps' logs |
| `gh run rerun <id> --failed` | re-run failed jobs |
| `gh workflow run build-images.yml` | trigger a `workflow_dispatch` workflow |
| `gh pr checks --watch` | checks of the current PR |
| `gh cache list` / `gh cache delete <key>` | manage the Actions cache |

## Validate before pushing

```bash
uvx --from actionlint-py actionlint            # lints every workflow (expressions, shell, action inputs)
uvx check-jsonschema --builtin-schema vendor.dependabot .github/dependabot.yml
```
(Or add the `rhysd/actionlint` pre-commit hook.)

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| Workflow doesn't start | YAML error (check the Actions tab), wrong branch filter, or file not on the default branch (`workflow_dispatch`, `schedule`) |
| `Resource not accessible by integration` | add the needed `permissions:` (e.g. `packages: write`) |
| `denied: installation not allowed to Write organization package` | GHCR package exists without repo access: package settings → "Manage Actions access" |
| `lockfile needs to be updated` | `uv lock` locally, commit `uv.lock` |
| Can't reach Postgres service | job runs on the VM → host is `localhost` (`postgres` only when the job itself runs in a `container:`) |
| Cache never hits | key changes every run (e.g. includes `github.sha`) |
| Works locally, fails in CI | CI runs `--all-files` and a clean checkout: untracked file you forgot to commit? |
