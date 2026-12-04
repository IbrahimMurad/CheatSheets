# shellcheck shell=bash
# Which OS / package manager, and how to install each tool on it.
#   OS_FAMILY: macos | linux | wsl | windows (Git Bash / MSYS) | unknown
#   PKG:       brew | apt | dnf | yum | pacman | zypper | apk | winget | none

detect_os() {
  case "$(uname -s)" in
    Darwin) OS_FAMILY=macos ;;
    Linux)
      if grep -qi microsoft /proc/version 2>/dev/null; then OS_FAMILY=wsl; else OS_FAMILY=linux; fi ;;
    MINGW* | MSYS* | CYGWIN*) OS_FAMILY=windows ;;
    *) OS_FAMILY=unknown ;;
  esac
  PKG=none
  case "$OS_FAMILY" in
    macos) command -v brew >/dev/null 2>&1 && PKG=brew ;;
    windows) command -v winget >/dev/null 2>&1 && PKG=winget ;;
    *)
      for pm in apt-get dnf yum pacman zypper apk; do
        if command -v "$pm" >/dev/null 2>&1; then
          PKG=$pm
          [ "$pm" = apt-get ] && PKG=apt
          break
        fi
      done ;;
  esac
  # uv and just (installed with uv) live here on every OS.
  PATH="$HOME/.local/bin:$PATH"
  export PATH
}

# Run as root: directly if we are root, else through sudo.
as_root() {
  if [ "$(id -u)" = 0 ]; then "$@"
  elif command -v sudo >/dev/null 2>&1; then sudo "$@"
  else echo "need root for: $* (no sudo found)" >&2; return 1
  fi
}

pkg_install() { # package names for the current PKG
  case "$PKG" in
    brew) brew install "$@" ;;
    apt) as_root apt-get update -qq && as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y "$@" ;;
    dnf | yum) as_root "$PKG" install -y "$@" ;;
    pacman) as_root pacman -S --noconfirm --needed "$@" ;;
    zypper) as_root zypper --non-interactive install "$@" ;;
    apk) as_root apk add "$@" ;;
    winget)
      local id
      for id in "$@"; do
        winget install -e --id "$id" --accept-source-agreements --accept-package-agreements
      done ;;
    *) echo "No supported package manager found ($OS_FAMILY)." >&2; return 1 ;;
  esac
}

ensure_brew() { # macOS: Homebrew is needed for gh and Docker Desktop
  [ "$PKG" = brew ] && return 0
  [ "$OS_FAMILY" = macos ] || return 0
  NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" || return 1
  local b
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    [ -x "$b" ] && eval "$("$b" shellenv)" && PKG=brew && return 0
  done
  return 1
}

# ---------------------------------------------------------------- one per tool

install_git() {
  case "$PKG" in
    winget) pkg_install Git.Git ;;
    none) [ "$OS_FAMILY" = macos ] && xcode-select --install ;; # opens a dialog; rerun after
    *) pkg_install git ;;
  esac
}

install_curl() {
  case "$PKG" in
    winget) pkg_install cURL.cURL ;;
    *) pkg_install curl ;;
  esac
}

install_uv() {
  case "$OS_FAMILY" in
    windows) powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex" ;;
    macos) if [ "$PKG" = brew ]; then brew install uv; else curl -LsSf https://astral.sh/uv/install.sh | sh; fi ;;
    *) curl -LsSf https://astral.sh/uv/install.sh | sh ;;
  esac
}

install_just() { uv tool install rust-just; } # same command on every OS

install_gh() {
  case "$PKG" in
    brew) brew install gh ;;
    winget) pkg_install GitHub.cli ;;
    pacman | apk) pkg_install github-cli ;;
    apt) # GitHub's own apt repo: the distro's gh is often old.
      as_root mkdir -p -m 755 /etc/apt/keyrings &&
        curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg |
        as_root tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null &&
        as_root chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg &&
        echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" |
        as_root tee /etc/apt/sources.list.d/github-cli.list >/dev/null &&
        pkg_install gh ;;
    *) pkg_install gh ;;
  esac
}

install_docker() {
  case "$OS_FAMILY" in
    macos) brew install --cask docker && open -a Docker ;;            # Docker Desktop
    windows) pkg_install Docker.DockerDesktop ;;                       # needs WSL 2
    wsl) # Docker Desktop on the Windows side, with WSL integration on.
      if command -v winget.exe >/dev/null 2>&1; then
        winget.exe install -e --id Docker.DockerDesktop --accept-source-agreements --accept-package-agreements
      else
        curl -fsSL https://get.docker.com | as_root sh
      fi ;;
    linux)
      curl -fsSL https://get.docker.com | as_root sh || return 1
      if command -v systemctl >/dev/null 2>&1; then as_root systemctl enable --now docker || true; fi
      # Use docker without sudo (takes effect at the next login).
      if [ "$(id -u)" != 0 ]; then as_root usermod -aG docker "$(id -un)"; fi ;;
    *) return 1 ;;
  esac
}
