# shellcheck shell=bash
# Phase 2 — Python + Django via uv. Guide: project-setup/03_uv_django_project.md

phase_02() {
  phase_start 2 "Python + Django (uv)"
  run "uv project: pyproject.toml" in_project uv init --bare --no-workspace \
    --name "$DIST_NAME" --description "$A_description" --python "$A_python_version"
  run "Pin Python $A_python_version (.python-version)" in_project uv python pin "$A_python_version"

  # An application runs on ONE Python minor: ">=3.14" → "==3.14.*"
  awk -v v="$A_python_version" '/^requires-python/ { print "requires-python = \"==" v ".*\""; next } { print }' \
    "$PROJECT_DIR/pyproject.toml" >"$WORK_DIR/pyproject.toml" && mv "$WORK_DIR/pyproject.toml" "$PROJECT_DIR/pyproject.toml"
  ok "requires-python = \"==$A_python_version.*\""

  run "uv add $DJANGO_SPEC django-environ" in_project uv add "$DJANGO_SPEC" django-environ
  render_dir 02_django
  ok "manage.py, config/ (settings: base/local/test), $A_project_slug/users (custom User)"

  run "makemigrations users (before the first migrate!)" in_project uv run python manage.py makemigrations users
  run "manage.py check" in_project uv run python manage.py check
  commit_phase "feat: Django project with uv, split settings, custom user"
  phase_end 2 "Python + Django (uv)" ok
}
