# shellcheck shell=bash
# Phase 5 — local Docker stack + justfile. Guide: project-setup/06_local_docker.md

phase_05() {
  phase_start 5 "Local Docker"
  render_dir 05_docker
  ok "compose/local/django, compose/production/postgres (+ backup scripts), docker-compose.local.yml"
  ok ".dockerignore, justfile"

  if [ "${DOCKER_OK:-0}" = 1 ]; then
    run "docker-compose.local.yml is valid" dc docker-compose.local.yml config -q
  fi
  if docker_checks; then
    run "Build the local images" dc docker-compose.local.yml build
    run "pytest inside Docker, against Postgres" dc docker-compose.local.yml run --rm django pytest -q -p no:cacheprovider
    run "Clean up (containers + test volumes)" dc docker-compose.local.yml down -v
  else
    skip "building and testing in Docker"
  fi
  commit_phase "feat: local Docker stack (django, postgres, mailpit) + justfile"
  phase_end 5 "Local Docker" ok
}
