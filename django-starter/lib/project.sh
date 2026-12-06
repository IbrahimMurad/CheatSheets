# shellcheck shell=bash
# Helpers that act inside the new project folder.

in_project() { (cd "$PROJECT_DIR" && "$@"); }

# Compose on a given file, from the project folder.
dc() { # dc <compose file> args...
  local file="$1"
  shift
  (cd "$PROJECT_DIR" && docker compose -f "$file" "$@")
}

# The pre-commit hooks may fix files (formatting, final newline) on a first
# pass; the second pass must be clean. Then one commit per phase.
commit_phase() {
  in_project git add -A
  if [ -f "$PROJECT_DIR/.git/hooks/pre-commit" ]; then
    _to_log "" "\$ uv run pre-commit run --all-files   (first pass, may fix files)"
    in_project uv run pre-commit run --all-files >>"$LOG_FILE" 2>&1 || true
    in_project git add -A
    run "pre-commit hooks pass on every file" in_project uv run pre-commit run --all-files
  fi
  run "git commit: $1" in_project git commit -q -m "$1"
}

docker_checks() { [ "${A_run_docker_checks:-n}" = y ] && [ "${DOCKER_OK:-0}" = 1 ]; }

# Settings need these to load in production mode; nothing connects anywhere.
PROD_CHECK_ENV="DJANGO_SETTINGS_MODULE=config.settings.production DJANGO_SECRET_KEY=check-only DJANGO_ALLOWED_HOSTS=check DJANGO_EMAIL_HOST=check POSTGRES_HOST=check POSTGRES_DB=check POSTGRES_USER=check POSTGRES_PASSWORD=check"

# Production compose needs .envs/.production/* (only on servers). For checks,
# use throwaway copies of the examples (gitignored), removed right after.
with_prod_envs() {
  local rc=0 created=0
  if [ ! -d "$PROJECT_DIR/.envs/.production" ]; then
    mkdir -p "$PROJECT_DIR/.envs/.production"
    cp "$PROJECT_DIR/.envs/.production.example/.django" "$PROJECT_DIR/.envs/.production.example/.postgres" \
      "$PROJECT_DIR/.envs/.production/"
    created=1
  fi
  (cd "$PROJECT_DIR" && env DOMAIN="$A_domain" ACME_EMAIL=check@example.com "$@") || rc=$?
  [ "$created" = 1 ] && rm -rf "$PROJECT_DIR/.envs/.production"
  return "$rc"
}
