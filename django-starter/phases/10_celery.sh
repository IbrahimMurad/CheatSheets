# shellcheck shell=bash
# Add-on — Redis cache + Celery. Guide: project-setup/11_addons.md

phase_10() {
  if [ "$A_use_celery" != y ]; then
    phase_start "+" "Add-on: Redis + Celery"
    skip "use_celery=n"
    phase_end "+" "Add-on: Redis + Celery" skipped
    return
  fi
  phase_start "+" "Add-on: Redis + Celery"
  run "uv add celery[redis] flower" in_project uv add "celery[redis]" flower
  run "uv add --dev watchfiles (worker reloads on code changes)" in_project uv add --dev watchfiles
  enable_feature celery
  # Same templates as before, rendered again with the celery blocks switched on.
  render_file 02_django config/settings/base.py
  render_file 02_django config/settings/test.py
  render_file 05_docker docker-compose.local.yml
  render_file 07_prod docker-compose.production.yml
  render_file 08_ghcr docker-compose.ghcr.yml
  render_dir 10_celery
  ok "config/celery_app.py, settings (CACHES, CELERY_*), users/tasks.py + test"
  ok "compose: redis, celeryworker, celerybeat (+ flower locally, --profile flower)"

  run "pytest (tasks run eagerly, no Redis needed)" in_project uv run pytest -q -p no:cacheprovider
  if [ "${DOCKER_OK:-0}" = 1 ]; then
    run "docker-compose.local.yml is valid" dc docker-compose.local.yml config -q
    run "docker-compose.production.yml is valid" with_prod_envs docker compose -f docker-compose.production.yml config -q
    run "Overlay: workers use the ghcr django image too" _ghcr_has_no_build
  fi
  commit_phase "feat: Redis cache + Celery worker/beat"
  phase_end "+" "Add-on: Redis + Celery" ok
}
