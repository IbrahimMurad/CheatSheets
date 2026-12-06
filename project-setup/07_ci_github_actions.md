# Phase 6 — CI on GitHub Actions (+ Dependabot)

Goal: every push to a PR and to `main` runs the **same checks** as my laptop (pre-commit, migrations check, tests on Postgres).
A red ❌ on the PR = don't merge. Dependabot opens weekly update PRs that go through the same checks.

Files produced: `.github/workflows/ci.yml`, `.github/dependabot.yml`.

> Validated with actionlint and the official schemas; test job reproduced locally against Postgres 18.
> Reference: [github_actions_cheat_sheet.md](../github_actions_cheat_sheet.md) · Dependabot routine: [git_my_workflow.md §5](../git_my_workflow.md#5-dependabot--weekly-monday)

---

## 0. Two ways to run tests in CI

| | quiz_craft: tests **in Docker** | yawmia: tests **on the runner** + Postgres service ← my choice |
|-|-------------------------------|---------------------------------------------------------------|
| How | build local image (bake + cache) → `docker compose run django pytest` | `uv sync` → `uv run pytest`, Postgres as a `services:` container |
| Speed | slower (image build) | fast (uv cache) |
| Matches local Docker | exactly | same Python/Postgres versions, different OS packages |
| Pitfalls | container user's UID ≠ runner's UID (1001) → can't write `.coverage` into the bind mount | needs system packages (e.g. `gettext`) installed with apt |

The production **image** still gets built on every PR, by [Phase 8's build-images workflow](./09_ghcr_registry.md), so Docker breakage is caught anyway.

---

## 1. `.github/workflows/ci.yml`

```yaml
name: CI

on:
  pull_request:
  push:
    branches: [main]          # PR branches are covered by pull_request; no double runs

# A newer push to the same branch/PR cancels the run still in progress.
concurrency:
  group: ci-${{ github.head_ref || github.ref }}
  cancel-in-progress: true

permissions:
  contents: read              # least privilege: this workflow only reads the code

jobs:
  lint:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout
        uses: actions/checkout@v7

      - name: Set up uv
        uses: astral-sh/setup-uv@v10.4.2   # no major-version tag after v7: pin the release
        with:
          enable-cache: true                # caches uv's downloads, keyed on uv.lock

      # ruff and mypy are `repo: local` hooks that run through `uv run`.
      - name: Install dependencies
        run: uv sync --locked

      - name: Cache pre-commit environments
        uses: actions/cache@v6
        with:
          path: ~/.cache/pre-commit
          key: pre-commit-${{ hashFiles('.pre-commit-config.yaml') }}

      - name: Run pre-commit
        run: uv run pre-commit run --all-files --show-diff-on-failure --color=always

  test:
    runs-on: ubuntu-latest
    services:
      postgres:
        image: postgres:18
        env:
          POSTGRES_DB: django_starter
          POSTGRES_USER: django_starter
          POSTGRES_PASSWORD: ci-password
        ports: ["5432:5432"]
        options: >-
          --health-cmd pg_isready
          --health-interval 5s
          --health-timeout 5s
          --health-retries 10
    # The settings read these (Phase 4): tests run against real Postgres.
    env:
      POSTGRES_HOST: localhost
      POSTGRES_PORT: 5432
      POSTGRES_DB: django_starter
      POSTGRES_USER: django_starter
      POSTGRES_PASSWORD: ci-password
    steps:
      - name: Checkout
        uses: actions/checkout@v7

      - name: Set up uv
        uses: astral-sh/setup-uv@v10.4.2
        with:
          enable-cache: true

      - name: Install dependencies
        run: uv sync --locked

      - name: No missing migrations
        run: uv run python manage.py makemigrations --check --dry-run

      - name: Tests (with coverage floor)
        run: |
          uv run coverage run -m pytest
          uv run coverage report
```

🧠 **What each piece buys**
| Piece | Why |
|-------|-----|
| `on: pull_request` + `push: [main]` | yawmia uses plain `on: push` + `pull_request` → every PR commit runs **twice** |
| `concurrency … cancel-in-progress` | 3 quick pushes = 1 finished run, not 3 |
| `permissions: contents: read` | the auto `GITHUB_TOKEN` can't write anything if a step is compromised |
| `uv sync --locked` | fails if `uv.lock` doesn't match `pyproject.toml` (someone edited deps without `uv lock`) |
| `makemigrations --check --dry-run` | fails if a model changed without a migration |
| `services: postgres` | a real Postgres next to the job, reachable on `localhost:5432` (job runs on the VM, not in a container) |
| `coverage report` | fails under `fail_under` (90%) from `pyproject.toml` |
| `secrets`? | none needed: CI uses throwaway values. Real secrets never enter CI |

---

## 2. `.github/dependabot.yml`

```yaml
version: 2

updates:
  # Python packages (pyproject.toml + uv.lock)
  - package-ecosystem: uv
    directory: /
    schedule:
      interval: weekly
      day: monday
    groups:
      # Minor + patch bumps arrive as ONE PR; majors come one by one.
      python:
        update-types: [minor, patch]
    ignore:
      # A new Django feature release (6.1 → 6.2) is a decision, not a weekly chore.
      - dependency-name: django
        update-types: [version-update:semver-major, version-update:semver-minor]

  # Actions used in .github/workflows/
  - package-ecosystem: github-actions
    directory: /
    schedule:
      interval: weekly
      day: monday
    groups:
      github-actions:
        patterns: ["*"]

  # Base images in the Dockerfiles (python/uv, postgres, traefik, nginx)
  - package-ecosystem: docker
    directories:
      - /compose/local/django
      - /compose/production/django
      - /compose/production/postgres
      - /compose/production/traefik
      - /compose/production/nginx
    schedule:
      interval: weekly
      day: monday
    ignore:
      # Postgres 18 → 19 needs a data migration (pg_upgrade): do it by hand.
      - dependency-name: postgres
        update-types: [version-update:semver-major]

  # Images referenced directly in compose files (mailpit, redis…)
  - package-ecosystem: docker-compose
    directory: /
    schedule:
      interval: weekly
      day: monday
```

🧠 This is exactly the pile-up I saw in quiz_craft/yawmia: postgres 18→19 and python 3.13→3.15 PRs sitting open.
The `ignore` rules turn "decisions" (Django feature release, Postgres major) into deliberate manual work, and `groups`
turn ten patch PRs into one.

---

## 3. Repo settings (once, on GitHub)

```bash
gh repo edit --delete-branch-on-merge           # merged branches disappear
gh repo edit --enable-squash-merge --enable-merge-commit --enable-rebase-merge=false
```

**Branch protection / rulesets** ("require CI green before merge") need a **public** repo or GitHub Pro/Team
for private repos (checked on quiz_craft/yawmia: HTTP 403). Without it, the rule is mine to keep:

```bash
gh pr checks --watch            # wait for green
gh pr merge --squash --delete-branch
```

---

## ✅ Done when

```bash
git switch -c ci && git add .github && git commit -m "ci: lint and test workflows, dependabot" && git push -u origin HEAD
gh pr create --fill
gh pr checks --watch            # lint ✓  test ✓
gh run list --limit 3
```
Then break something on purpose (e.g. remove a migration file), push, and watch `test` fail, so you know the gate works.
