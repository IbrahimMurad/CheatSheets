# shellcheck shell=bash
# Phase 0 — machine tools. Guide: project-setup/01_machine_tools.md
# Required: git, curl, uv, just. Optional: docker (local stack, checks), gh (create the repo).

tool_version() {
  case "$1" in
    git) git --version | awk '{print $3}' ;;
    curl) curl --version | awk 'NR==1 {print $2}' ;;
    uv) uv --version | awk '{print $2}' ;;
    just) just --version | awk '{print $2}' ;;
    docker) docker --version | sed 's/^Docker version \([^,]*\).*/\1/' ;;
    gh) gh --version | awk 'NR==1 {print $3}' ;;
  esac
}

# need_tool <name> <required 1|0> <what it is for>
need_tool() {
  local name="$1" required="$2" why="$3"
  if command -v "$name" >/dev/null 2>&1; then
    ok "$(printf '%-6s %-10s %s' "$name" "$(tool_version "$name")" "$C_DIM$why$C_RESET")"
    return 0
  fi
  warn "$name is not installed ($why)"
  if [ "$INSTALL" = never ] || { [ "$required" = 0 ] && [ "$NO_INPUT" = 1 ] && [ "$INSTALL" != all ]; }; then
    [ "$required" = 1 ] && die "$name is required. Install it (project-setup/01_machine_tools.md) or drop --no-install."
    skip "installing $name"
    return 1
  fi
  if ! confirm "Install $name now?" y; then
    [ "$required" = 1 ] && die "$name is required."
    skip "installing $name"
    return 1
  fi
  case "$OS_FAMILY:$name" in macos:gh | macos:docker) run "Homebrew (needed for $name)" ensure_brew ;; esac
  run "Install $name ($OS_FAMILY, $PKG)" "install_$name"
  hash -r
  command -v "$name" >/dev/null 2>&1 || die "$name was installed but isn't on PATH yet: open a new terminal and run this again."
  ok "$name $(tool_version "$name") installed"
}

phase_00() {
  phase_start 0 "Machine tools"
  detect_os
  info "OS: $OS_FAMILY · package manager: $PKG"
  [ "$OS_FAMILY" = windows ] && warn "Git Bash works, but WSL 2 (Ubuntu) is the smoother path for Docker projects."

  need_tool git 1 "version control"
  need_tool curl 1 "downloads installers"
  need_tool uv 1 "Python, venvs, dependencies"
  need_tool just 1 "project commands (justfile)"

  DOCKER_OK=0
  if need_tool docker 0 "local stack + image checks"; then
    if ! docker compose version >/dev/null 2>&1; then
      warn "docker compose (v2 plugin) is missing: install docker-compose-plugin / Docker Desktop"
    elif ! docker info >/dev/null 2>&1; then
      warn "Docker is installed but the daemon isn't reachable (start Docker Desktop, or: sudo systemctl start docker; new docker group members must log in again)"
    else
      DOCKER_OK=1
      ok "$(printf '%-6s %-10s %s' compose "$(docker compose version --short)" "${C_DIM}daemon running$C_RESET")"
    fi
  fi

  GH_OK=0
  if need_tool gh 0 "creates the GitHub repo"; then
    if gh auth status >/dev/null 2>&1; then GH_OK=1; ok "gh is logged in"; else warn "gh is not logged in (gh auth login) — needed only to create the repo"; fi
  fi

  # Commits need an identity (shown in git log, so set once per machine).
  if [ -z "$(git config --get user.name || true)" ] || [ -z "$(git config --get user.email || true)" ]; then
    [ "$NO_INPUT" = 1 ] && die "git identity missing: git config --global user.name \"Your Name\" && git config --global user.email you@example.com"
    warn "git doesn't know who you are yet (needed for commits)"
    ask git_user_name "" '.' "required"
    ask git_user_email "" '^[^@ ]+@[^@ ]+$' "an email address"
    git config --global user.name "$A_git_user_name"
    git config --global user.email "$A_git_user_email"
  fi
  ok "git identity: $(git config user.name)"
  phase_end 0 "Machine tools" ok
}
