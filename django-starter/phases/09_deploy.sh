# shellcheck shell=bash
# Phase 9 — server scripts. Guide: project-setup/10_deploy_server.md

phase_09() {
  phase_start 9 "Deploy scripts"
  render_dir 09_deploy
  ok "compose/production/make-envs (writes the server's secrets once)"
  ok "compose/production/deploy (pull :<sha> → migrate → up -d)"
  run "Both scripts parse (bash -n)" in_project sh -c 'bash -n compose/production/make-envs && bash -n compose/production/deploy'
  commit_phase "feat: server scripts make-envs and deploy"
  phase_end 9 "Deploy scripts" ok
}
