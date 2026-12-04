# shellcheck shell=bash
# Phase 3 — quality gates. Guide: project-setup/04_quality_gates.md

phase_03() {
  phase_start 3 "Quality gates"
  run "uv add --dev ruff mypy django-stubs pytest pytest-django factory-boy coverage pre-commit" \
    in_project uv add --dev ruff mypy "django-stubs[compatible-mypy]" pytest pytest-django factory-boy coverage pre-commit
  printf '\n' >>"$PROJECT_DIR/pyproject.toml"
  render_append 03_quality pyproject.toml.fragment pyproject.toml
  ok "[tool.ruff] [tool.mypy] [tool.pytest] [tool.coverage] in pyproject.toml"
  render_dir 03_quality
  ok ".pre-commit-config.yaml, users/tests/ (factory + tests)"

  run "Install the git hook (pre-commit install)" in_project uv run pre-commit install
  run "Tests + coverage floor (same as CI)" in_project sh -c "uv run coverage run -m pytest -q -p no:cacheprovider && uv run coverage report"
  commit_phase "chore: ruff, mypy, pytest, pre-commit"
  phase_end 3 "Quality gates" ok
}
