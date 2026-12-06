# shellcheck shell=bash
# Phase 6 — CI on GitHub Actions + Dependabot. Guide: project-setup/07_ci_github_actions.md

phase_06() {
  phase_start 6 "CI (GitHub Actions)"
  render_dir 06_ci
  ok ".github/workflows/ci.yml: pre-commit job + tests against a Postgres service"
  ok ".github/dependabot.yml: uv, actions, Dockerfiles, compose images (weekly)"
  run "No missing migrations (same as CI)" in_project uv run python manage.py makemigrations --check --dry-run
  commit_phase "ci: lint + tests on GitHub Actions, Dependabot"
  phase_end 6 "CI (GitHub Actions)" ok
}
