# shellcheck shell=bash
# Phase 4 — env files + settings. Guide: project-setup/05_env_settings.md

phase_04() {
  phase_start 4 "Env files"
  render_dir 04_env
  ok ".envs/.local/ (committed, dev only) + .envs/.production.example/ (templates)"
  run "uv add psycopg[binary] (Postgres driver)" in_project uv add "psycopg[binary]"
  run "Real secrets (.envs/.production/, *.secrets) are ignored" \
    in_project sh -c 'git check-ignore -q .envs/.production/.postgres && git check-ignore -q .envs/.local/.django.secrets'
  commit_phase "feat: env files, settings read POSTGRES_* and DJANGO_*"
  phase_end 4 "Env files" ok
}
