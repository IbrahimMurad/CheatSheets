# shellcheck shell=bash
# The questions, in cookiecutter order: each default can depend on earlier answers.
# Valid keys for key=value on the command line:
ANSWER_KEYS="project_name project_slug description github_owner domain time_zone python_version django_version use_celery github_repo run_docker_checks"

_slugify() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' |
    sed -e 's/[^a-z0-9]\{1,\}/_/g' -e 's/^[_0-9]*//' -e 's/_*$//'
}

_default_owner() {
  local u=""
  if [ "${GH_OK:-0}" = 1 ]; then u=$(gh api user --jq .login 2>/dev/null || true); fi
  [ -z "$u" ] && u=$(git config --get github.user 2>/dev/null || true)
  printf '%s' "${u:-your-github-user}"
}

_default_tz() {
  local tz="${TZ:-}"
  if [ -z "$tz" ] && [ -L /etc/localtime ]; then
    tz=$(readlink /etc/localtime | sed 's|.*zoneinfo/||')
  fi
  [ -z "$tz" ] && [ -f /etc/timezone ] && tz=$(cat /etc/timezone)
  printf '%s' "${tz:-UTC}"
}

ask_questions() {
  printf '\n%s━━ Project questions%s %s(Enter = the default in [brackets])%s\n' "$C_BOLD$C_BLUE" "$C_RESET" "$C_DIM" "$C_RESET"

  ask project_name "My Project" '^[^|@]+$' "anything except | and @"
  ask project_slug "$(_slugify "$A_project_name")" \
    '^[a-z][a-z0-9_]*$' "lowercase letters, digits and _, starting with a letter (it's a Python package)"
  case "$A_project_slug" in
    config | django | test | tests | celery | users | site | admin)
      die "project_slug \"$A_project_slug\" clashes with a Python/Django module name" ;;
  esac
  ask description "A Django project." '^[^|@]+$' "anything except | and @"
  ask github_owner "$(_default_owner)" '^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$' "a GitHub user or organization name"
  [ "$A_github_owner" = your-github-user ] && warn "github_owner is a placeholder: the GHCR image names will need fixing (docker-compose.ghcr.yml)"
  ask domain "example.com" '^[a-z0-9]([a-z0-9.-]*[a-z0-9])?\.[a-z]{2,}$' "a domain like example.com"
  ask time_zone "$(_default_tz)" '^(UTC|[A-Za-z_]+(/[A-Za-z0-9_+-]+)+)$' "an IANA time zone like Africa/Cairo or UTC"
  ask python_version "3.14" '^3\.1[2-9]$' "3.12 or newer, e.g. 3.14"
  ask django_version "6.1" '^[6-9]\.[0-9]$' "6.1 or newer (MAILERS needs 6.1), e.g. 6.1"
  case "$A_django_version" in 6.0) die "django_version must be 6.1 or newer (the settings use MAILERS)" ;; esac
  ask_yn use_celery n
  ask_choice github_repo none private public
  if [ "${DOCKER_OK:-0}" = 1 ]; then
    ask_yn run_docker_checks y
  else
    _set run_docker_checks n
  fi

  # Derived values
  DIST_NAME=$(printf '%s' "$A_project_slug" | tr '_' '-')
  OWNER_LC=$(printf '%s' "$A_github_owner" | tr '[:upper:]' '[:lower:]')
  PY_NODOT=$(printf '%s' "$A_python_version" | tr -d '.')
  DJANGO_MAJOR=${A_django_version%%.*}
  DJANGO_MINOR=${A_django_version#*.}
  DJANGO_SPEC="django>=$A_django_version,<$DJANGO_MAJOR.$((DJANGO_MINOR + 1))"
}

show_answers() {
  printf '\n  %-18s %s\n' "Folder:" "$PROJECT_DIR"
  local k
  for k in $ANSWER_KEYS; do printf '  %-18s %s\n' "$k:" "$(_get "$k")"; done
}
