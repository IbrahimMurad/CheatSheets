# shellcheck shell=bash
# Cookiecutter-style questions:   project_name [My Project]: _
# Every answer is stored in A_<key>. A key=value given on the command line
# becomes the default; with --no-input nothing is asked at all.

NO_INPUT=${NO_INPUT:-0}

_get() { eval "printf '%s' \"\${A_$1:-}\""; }
_set() { printf -v "A_$1" '%s' "$2"; _to_log "ANSWER $1=$2"; }

# ask key default [regex] [error hint]
ask() {
  local key="$1" default="$2" pattern="${3:-}" hint="${4:-invalid value}" value preset
  preset=$(_get "$key")
  [ -n "$preset" ] && default="$preset"
  while :; do
    if [ "$NO_INPUT" = 1 ]; then
      value="$default"
    else
      printf '  %s%s%s [%s]: ' "$C_BOLD" "$key" "$C_RESET" "$default"
      IFS= read -r value || value=""
      [ -z "$value" ] && value="$default"
    fi
    if [ -z "$pattern" ] || printf '%s' "$value" | grep -Eq "$pattern"; then
      break
    fi
    [ "$NO_INPUT" = 1 ] && die "$key=\"$value\": $hint"
    warn "$hint"
  done
  _set "$key" "$value"
}

# ask_yn key default(y|n)  → stores y or n
ask_yn() {
  ask "$1" "$2" '^([yY]([eE][sS])?|[nN][oO]?)$' "answer y or n"
  case "$(_get "$1")" in [yY]*) printf -v "A_$1" y ;; *) printf -v "A_$1" n ;; esac
}

# ask_choice key option1 option2 …  → stores the option's text (1st = default)
ask_choice() {
  local key="$1" i=1 opt preset default=1 choice
  shift
  preset=$(_get "$key")
  for opt in "$@"; do
    [ "$opt" = "$preset" ] && default=$i
    i=$((i + 1))
  done
  if [ "$NO_INPUT" != 1 ]; then
    printf '  %sSelect %s%s\n' "$C_BOLD" "$key" "$C_RESET"
    i=1
    for opt in "$@"; do printf '      %s - %s\n' "$i" "$opt"; i=$((i + 1)); done
  fi
  while :; do
    if [ "$NO_INPUT" = 1 ]; then
      choice=$default
    else
      printf '      Choose from [%s]: ' "$default"
      IFS= read -r choice || choice=""
      [ -z "$choice" ] && choice=$default
    fi
    if printf '%s' "$choice" | grep -Eq '^[0-9]+$' && [ "$choice" -ge 1 ] && [ "$choice" -le $# ]; then
      break
    fi
    [ "$NO_INPUT" = 1 ] && die "$key: \"$preset\" is not one of: $*"
    warn "pick a number from 1 to $#"
  done
  i=1
  for opt in "$@"; do
    [ "$i" = "$choice" ] && _set "$key" "$opt"
    i=$((i + 1))
  done
}

# confirm "question" default(y|n)  → exit status. Always "yes" to the default with --no-input.
confirm() {
  local answer
  if [ "$NO_INPUT" = 1 ]; then [ "$2" = y ]; return; fi
  printf '  %s [%s]: ' "$1" "$2"
  IFS= read -r answer || answer=""
  [ -z "$answer" ] && answer="$2"
  case "$answer" in [yY]*) return 0 ;; *) return 1 ;; esac
}
