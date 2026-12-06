# Phase 0 — Machine Tools (once per computer)

Goal: install the tools that **every** project needs. Nothing here belongs to a project.
Commands are for **Ubuntu/Debian**; macOS alternatives are in comments.

| Tool | Role in my setup | Replaces |
|------|------------------|----------|
| `git` | version control | — |
| Docker Engine + Compose | runs Postgres, Redis, the app… in containers | installing Postgres/Redis on the laptop |
| `uv` | Python versions, venvs, dependencies, CLI tools | `pyenv` + `venv` + `pip` + `pip-tools` + `pipx` |
| `just` | short names for long commands (`just up`, `just manage migrate`) | `make`, or remembering commands |
| `gh` | GitHub from the terminal (repos, PRs, Actions logs) | the browser |

> **Not installed globally:** Python and pre-commit.
> `uv` downloads the Python version that `.python-version` asks for, and pre-commit is a **dev dependency**
> of each project (`uv run pre-commit …`). Every project then pins its own versions, and the laptop doesn't care.

---

## 1. git

```bash
sudo apt update && sudo apt install -y git curl     # macOS: xcode-select --install
```

One-time identity and defaults:

```bash
git config --global user.name "Your Name"
git config --global user.email "you@example.com"
git config --global init.defaultBranch main
git config --global pull.rebase false
```

SSH key for GitHub: see [ssh_cheat_sheet.md](../ssh_cheat_sheet.md) (or let `gh auth login` do it, step 5).

---

## 2. Docker Engine + Compose plugin

```bash
curl -fsSL https://get.docker.com | sh               # official convenience script (adds Docker's apt repo)
sudo usermod -aG docker "$USER"                      # run docker without sudo
newgrp docker                                        # or log out and back in
```

macOS: install **Docker Desktop** or **OrbStack** (lighter); both include Compose.

🧠 **Concepts**
- `docker` is only a **client**; it talks to the **daemon** (`dockerd`) that actually runs containers.
  "Cannot connect to the Docker daemon" = the daemon isn't running (`sudo systemctl start docker`).
- Being in the `docker` group is **equivalent to root**. Fine on a laptop; think twice on a shared server.
- Compose v2 is a plugin: **`docker compose`** (space). The old `docker-compose` (dash) is v1 and dead.

---

## 3. uv

```bash
curl -LsSf https://astral.sh/uv/install.sh | sh      # macOS: same, or brew install uv
source ~/.bashrc                                     # puts ~/.local/bin on PATH
```

Keep it current:

```bash
uv self update
```

🧠 **Concepts**
- One binary, written in Rust → 10–100× faster than pip.
- `uv python install 3.13` downloads a Python build. You rarely run it by hand: `uv sync` does it when needed.
- `uv tool install X` = a CLI tool in its **own isolated venv**, put on PATH (like `pipx`). Used next for `just`.

---

## 4. just

```bash
uv tool install rust-just                            # macOS: brew install just
```

(`rust-just` is the PyPI package that ships the `just` binary; nice because it reuses uv.)

🧠 **Concept:** `just` is a **command runner**, not a build system. Unlike `make`, it doesn't track files or
timestamps; a recipe always runs. That's exactly what `just up` / `just manage …` need.

---

## 5. gh (GitHub CLI)

```bash
sudo apt install -y gh                               # macOS: brew install gh
gh auth login                                        # GitHub.com → SSH → generate/upload key → browser
```

Apt's version can be old; for the latest, use GitHub's apt repo:
https://github.com/cli/cli/blob/trunk/docs/install_linux.md

---

## ✅ Done when

```bash
git --version
docker run --rm hello-world          # proves client + daemon + no-sudo all work
docker compose version
uv --version
just --version
gh auth status
ssh -T git@github.com                # "Hi <user>! You've successfully authenticated"
```

## Upgrading everything later

```bash
sudo apt update && sudo apt upgrade   # git, docker, gh
uv self update                        # uv
uv tool upgrade --all                 # just (and any other uv tools)
```
