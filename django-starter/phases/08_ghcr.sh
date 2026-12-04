# shellcheck shell=bash
# Phase 8 — publish images to GHCR. Guide: project-setup/09_ghcr_registry.md

# The server overlay must remove every build: (the server never builds).
_ghcr_has_no_build() {
  IMAGE_TAG=check with_prod_envs \
    docker compose -f docker-compose.production.yml -f docker-compose.ghcr.yml config >"$WORK_DIR/ghcr.yml" &&
    ! grep -q '^ *build:' "$WORK_DIR/ghcr.yml" &&
    grep -q "ghcr.io/$OWNER_LC/$A_project_slug-django:check" "$WORK_DIR/ghcr.yml"
}

phase_08() {
  phase_start 8 "Publish to GHCR"
  render_dir 08_ghcr
  ok ".github/workflows/build-images.yml: 4 images, pushed from main as :<sha> + :latest"
  ok "docker-compose.ghcr.yml (server overlay) + .envs/.production.example/server.env"
  if [ "${DOCKER_OK:-0}" = 1 ]; then
    run "Overlay: only ghcr.io/$OWNER_LC images, no build:" _ghcr_has_no_build
  fi
  commit_phase "ci: build images and publish them to GHCR"
  phase_end 8 "Publish to GHCR" ok
}
