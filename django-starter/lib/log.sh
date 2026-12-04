# shellcheck shell=bash
# Logging: phases, steps, a full log file, and a summary at the end.
# Screen = short status lines. LOG_FILE = every command and its full output.

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_RESET=$'\033[0m' C_BOLD=$'\033[1m' C_DIM=$'\033[2m'
  C_RED=$'\033[31m' C_GREEN=$'\033[32m' C_YELLOW=$'\033[33m' C_BLUE=$'\033[34m' C_CYAN=$'\033[36m'
  IS_TTY=1
else
  C_RESET='' C_BOLD='' C_DIM='' C_RED='' C_GREEN='' C_YELLOW='' C_BLUE='' C_CYAN=''
  IS_TTY=0
fi

LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/django-starter"
LOG_FILE="$LOG_DIR/$(date +%Y%m%d-%H%M%S).log"
CURRENT_PHASE=""
SUMMARY=""   # one "num|title|status|seconds" line per phase

log_init() {
  mkdir -p "$LOG_DIR"
  : >"$LOG_FILE"
  _to_log "django-starter $(date '+%Y-%m-%d %H:%M:%S') on $(uname -srm)"
}

_ts() { date +%H:%M:%S; }
_to_log() { printf '%s\n' "$*" >>"$LOG_FILE"; }

phase_start() { # num title
  CURRENT_PHASE="$1"
  PHASE_T0=$(date +%s)
  printf '\n%s━━ Phase %s · %s %s%s\n' "$C_BOLD$C_BLUE" "$1" "$2" "$(_ts)" "$C_RESET"
  _to_log "" "===== Phase $1 · $2 ($(_ts)) ====="
}

phase_end() { # num title status(ok|skipped)
  local secs=$(($(date +%s) - PHASE_T0))
  SUMMARY="$SUMMARY$1|$2|$3|$secs
"
  _to_log "===== Phase $1 $3 (${secs}s) ====="
}

info() { printf '  %s·%s %s\n' "$C_CYAN" "$C_RESET" "$*"; _to_log "INFO  $*"; }
ok()   { printf '  %s✓%s %s\n' "$C_GREEN" "$C_RESET" "$*"; _to_log "OK    $*"; }
warn() { printf '  %s⚠ %s%s\n' "$C_YELLOW" "$*" "$C_RESET"; _to_log "WARN  $*"; }
skip() { printf '  %s- %s (skipped)%s\n' "$C_DIM" "$*" "$C_RESET"; _to_log "SKIP  $*"; }
die()  { printf '\n  %s✗ %s%s\n' "$C_RED" "$*" "$C_RESET" >&2; _to_log "FAIL  $*"; exit 1; }

# run "what it does" cmd args...  → output goes to the log; ✓ or ✗ on screen.
run() {
  local msg="$1" t0 rc
  shift
  t0=$(date +%s)
  [ "$IS_TTY" = 1 ] && printf '  %s…%s %s' "$C_DIM" "$C_RESET" "$msg"
  _to_log "" "\$ $*"
  if "$@" >>"$LOG_FILE" 2>&1; then
    [ "$IS_TTY" = 1 ] && printf '\r\033[K'
    printf '  %s✓%s %s %s(%ss)%s\n' "$C_GREEN" "$C_RESET" "$msg" "$C_DIM" "$(($(date +%s) - t0))" "$C_RESET"
    _to_log "OK    $msg"
  else
    rc=$?
    [ "$IS_TTY" = 1 ] && printf '\r\033[K'
    printf '  %s✗ %s (exit %s)%s\n' "$C_RED" "$msg" "$rc" "$C_RESET"
    printf '%s    last lines of the log:%s\n' "$C_DIM" "$C_RESET"
    tail -n 20 "$LOG_FILE" | sed 's/^/    │ /'
    die "Phase $CURRENT_PHASE failed. Full log: $LOG_FILE"
  fi
}

# Like run, but a failure is only a warning (for optional checks).
try() {
  local msg="$1"
  shift
  _to_log "" "\$ $*"
  if "$@" >>"$LOG_FILE" 2>&1; then ok "$msg"; else warn "$msg: failed (see log)"; return 1; fi
}

print_summary() {
  printf '\n%s━━ Summary%s\n' "$C_BOLD$C_BLUE" "$C_RESET"
  printf '%s' "$SUMMARY" | while IFS='|' read -r num title status secs; do
    [ -z "$num" ] && continue
    case "$status" in
      ok) printf '  %s✓%s %-3s %-28s %s%4ss%s\n' "$C_GREEN" "$C_RESET" "$num" "$title" "$C_DIM" "$secs" "$C_RESET" ;;
      *) printf '  %s- %-3s %-28s skipped%s\n' "$C_DIM" "$num" "$title" "$C_RESET" ;;
    esac
  done
  printf '  %sLog: %s%s\n' "$C_DIM" "$LOG_FILE" "$C_RESET"
}
