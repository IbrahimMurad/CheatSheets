# pre-commit Cheat Sheet

A framework that runs checks on the files you're about to commit ([docs](https://pre-commit.com)).
Config: `.pre-commit-config.yaml`. My setup: [project-setup Phase 3](./project-setup/04_quality_gates.md).

---

## Mental model

- Git runs `.git/hooks/pre-commit` before every commit. `pre-commit install` writes that file.
- `.git/` isn't committed, so **every clone must run `install` once**. CI runs the same hooks anyway.
- Each `repo:` is cloned into `~/.cache/pre-commit` and run in its own isolated env, pinned by `rev`.
- By default hooks only see **staged** files. Unstaged changes are stashed during the run.

## Commands

| Command | What |
|---------|------|
| `uv run pre-commit install` | enable on `git commit` (once per clone) |
| `uv run pre-commit uninstall` | disable |
| `uv run pre-commit run` | run on staged files |
| `uv run pre-commit run --all-files` | run on everything (first setup, CI) |
| `uv run pre-commit run ruff-check --all-files` | one hook only |
| `uv run pre-commit run --from-ref main --to-ref HEAD` | only files changed on this branch |
| `uv run pre-commit autoupdate` | bump every `rev:` to the latest tag |
| `uv run pre-commit clean` | wipe cached hook envs (weird errors after updates) |
| `git commit --no-verify` | skip hooks once (emergency only: CI will still catch it) |
| `SKIP=mypy git commit …` | skip specific hooks once |

## Config anatomy

```yaml
exclude: "/migrations/"            # regex, applies to every hook
default_stages: [pre-commit]

repos:
  - repo: https://github.com/pre-commit/pre-commit-hooks   # remote: cloned, pinned by rev
    rev: v6.0.0
    hooks:
      - id: check-yaml
        args: [--unsafe]           # syntax only: allows compose's custom tags (`!reset`, `!override`)
      # other args: --allow-multiple-documents (k8s-style `---` files); `exclude: <regex>` skips paths

  - repo: local                    # local: runs a command from my environment
    hooks:
      - id: ruff-check
        name: ruff check
        entry: uv run ruff check --fix --exit-non-zero-on-fix
        language: system           # "just run this command"
        types_or: [python, pyi]    # which files it receives
        pass_filenames: true       # default: hook gets the staged file names
```

| Key | Meaning |
|-----|---------|
| `files` / `exclude` | regex filters on paths |
| `types` / `types_or` | file-type filters (`python`, `yaml`, `html`, `shell`…) |
| `pass_filenames: false` | run once on the whole project (mypy, pytest) |
| `always_run: true` | run even if no matching files changed |
| `stages: [pre-push]` | run on `git push` instead (good for slow hooks like tests); needs `pre-commit install --hook-type pre-push` |

## Remote vs `repo: local`

| | Remote hook | `repo: local` + `uv run` |
|-|-------------|--------------------------|
| Version source | `rev:` in the YAML | `uv.lock` |
| Needs project deps installed | no | yes (`uv sync`) |
| Good for | generic hooks (whitespace, yaml, django-upgrade) | tools also used outside hooks (ruff, mypy) |
| Risk | version drift vs `uv.lock` (quiz_craft: ruff 0.15 vs 0.16) | none |

## Useful hooks for Django projects

| Hook | Repo |
|------|------|
| `trailing-whitespace`, `end-of-file-fixer`, `check-yaml`, `check-toml`, `check-merge-conflict`, `detect-private-key`, `check-added-large-files`, `debug-statements` | `pre-commit/pre-commit-hooks` |
| `django-upgrade` (`--target-version auto`) | `adamchainz/django-upgrade` |
| `djlint-reformat-django`, `djlint-django` (templates) | `djlint/djLint` |
| `prettier` (JS/CSS/MD) | `rbubley/mirrors-prettier` |
| `shellcheck` (bash scripts in `compose/`) | `shellcheck-py/shellcheck-py` |
| `actionlint` (GitHub workflow files) | `rhysd/actionlint` |
| `gitleaks` (secrets) | `gitleaks/gitleaks` |

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| Hook "Failed" + "files were modified by this hook" | expected: review, `git add`, commit again |
| Hooks don't run at all | `pre-commit install` was never run in this clone |
| `uv: command not found` in a GUI git client | the client's PATH lacks `~/.local/bin`; commit from a terminal or fix the PATH |
| Passes locally, fails in CI | ran on staged files only locally → `run --all-files` |
| `An unexpected error has occurred: CalledProcessError` after autoupdate | `pre-commit clean` |
| Hook too slow | move it to `stages: [pre-push]` or CI only |
