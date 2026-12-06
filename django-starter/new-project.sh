#!/usr/bin/env bash
# Create a new Django project with my standard setup, phase by phase
# (the same steps as CheatSheets/project-setup/, one git commit per phase).
#
#   ./new-project.sh                                   # asks the questions
#   ./new-project.sh --no-input project_name="Quiz Craft" use_celery=y
#   ./new-project.sh --tools-only                      # Phase 0 only: check/install tools
#
# Run with bash on Linux, macOS, WSL or Git Bash (bash 3.2+).

set -o errexit
set -o nounset
set -o pipefail

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
TEMPLATES_DIR="$SCRIPT_DIR/templates"
for f in "$SCRIPT_DIR"/lib/*.sh "$SCRIPT_DIR"/phases/*.sh; do
  # shellcheck source=/dev/null
  . "$f"
done

usage() {
  cat <<EOF
Usage: $(basename "$0") [options] [key=value ...]

Options:
  --no-input           Don't ask: use defaults and key=value answers (like cookiecutter)
  -o, --output-dir DIR Where to create the project folder (default: current folder)
  --tools-only         Run Phase 0 (check/install tools) and stop
  --no-install         Phase 0 only checks; never installs anything
  --install-all        With --no-input, also install the optional tools (docker, gh)
  -h, --help           This help

Answer keys (key=value):
  $ANSWER_KEYS

Examples:
  $(basename "$0")
  $(basename "$0") --no-input project_name="Quiz Craft" github_owner=me domain=quiz.example.com use_celery=y github_repo=private
EOF
}

OUTPUT_DIR=$(pwd)
INSTALL=ask
TOOLS_ONLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --no-input) NO_INPUT=1 ;;
    -o | --output-dir) [ $# -ge 2 ] || { usage; exit 2; }; OUTPUT_DIR="$2"; shift ;;
    --tools-only) TOOLS_ONLY=1 ;;
    --no-install) INSTALL=never ;;
    --install-all) INSTALL=all ;;
    -h | --help) usage; exit 0 ;;
    *=*)
      key=${1%%=*}
      case " $ANSWER_KEYS " in
        *" $key "*) printf -v "A_$key" '%s' "${1#*=}" ;;
        *) echo "Unknown answer key: $key (valid: $ANSWER_KEYS)" >&2; exit 2 ;;
      esac ;;
    *) echo "Unknown option: $1" >&2; usage; exit 2 ;;
  esac
  shift
done

if [ "$NO_INPUT" != 1 ] && [ ! -t 0 ]; then
  echo "stdin is not a terminal: pass --no-input (and key=value answers)." >&2
  exit 2
fi

# An activated venv from elsewhere would confuse uv.
unset VIRTUAL_ENV || true

WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/django-starter.XXXXXX")
PROJECT_DIR=""
on_exit() {
  local rc=$?
  rm -rf "$WORK_DIR"
  if [ "$rc" != 0 ] && [ -n "$PROJECT_DIR" ] && [ -d "$PROJECT_DIR/.git" ]; then
    printf '\n  The project is left in %s: `git log --oneline` shows the finished phases.\n' "$PROJECT_DIR" >&2
    printf '  Fix the cause, delete the folder, and run the same command again.\n' >&2
  fi
}
trap on_exit EXIT

log_init
printf '%sdjango-starter%s · my Django setup, phase by phase · log: %s\n' "$C_BOLD" "$C_RESET" "$LOG_FILE"

phase_00
if [ "$TOOLS_ONLY" = 1 ]; then print_summary; exit 0; fi

ask_questions
case "$OUTPUT_DIR" in /*) ;; *) OUTPUT_DIR="$(pwd)/$OUTPUT_DIR" ;; esac
target="${OUTPUT_DIR%/}/$A_project_slug"
if [ -e "$target" ] && [ -n "$(ls -A "$target" 2>/dev/null)" ]; then
  die "$target already exists and isn't empty."
fi
PROJECT_DIR=$target   # set only now, so on_exit never points at someone else's folder
show_answers
confirm "Create the project?" y || { info "Nothing created."; exit 0; }
render_init

phase_01
phase_02
phase_03
phase_04
phase_05
phase_06
phase_07
phase_08
phase_09
phase_10
phase_11

print_summary
cat <<EOF

${C_BOLD}Next:${C_RESET}
  cd $PROJECT_DIR
  uv sync                      # host venv for the editor (already done by the script)
  just build && just up        # http://localhost:8000 · Mailpit http://localhost:8025
  just manage createsuperuser
  git log --oneline            # one commit per phase

  Deploy later: project-setup/10_deploy_server.md (make-envs, deploy).
EOF
