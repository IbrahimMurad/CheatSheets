# shellcheck shell=bash
# Phase 7 — production images. Guide: project-setup/08_production_images.md

phase_07() {
  phase_start 7 "Production images"
  run "uv add gunicorn whitenoise" in_project uv add gunicorn whitenoise
  enable_feature whitenoise
  render_file 02_django config/settings/base.py   # now with WhiteNoise's middleware
  render_dir 07_prod
  ok "config/settings/production.py, compose/production/{django,traefik,nginx}"
  ok "docker-compose.production.yml (traefik → django + nginx, postgres)"

  # shellcheck disable=SC2086  # PROD_CHECK_ENV is a list of VAR=value words
  run "Production settings load (manage.py check)" in_project env $PROD_CHECK_ENV uv run python manage.py check
  if [ "${DOCKER_OK:-0}" = 1 ]; then
    run "docker-compose.production.yml is valid" \
      with_prod_envs docker compose -f docker-compose.production.yml config -q
  fi
  if docker_checks; then
    # The build runs collectstatic + compilemessages: the real test of this phase.
    run "Build the production django image" \
      with_prod_envs docker compose -f docker-compose.production.yml build django
  else
    skip "building the production image"
  fi
  commit_phase "feat: production images (gunicorn, WhiteNoise, Traefik, nginx)"
  phase_end 7 "Production images" ok
}
