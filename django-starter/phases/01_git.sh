# shellcheck shell=bash
# Phase 1 — git repo skeleton. Guide: project-setup/02_git_repo_skeleton.md

phase_01() {
  phase_start 1 "Git repo skeleton"
  mkdir -p "$PROJECT_DIR"
  run "git init (branch main)" in_project git init -q
  in_project git symbolic-ref HEAD refs/heads/main   # works on any git version
  render_dir 01_git
  ok "README.md, .gitignore, .gitattributes (LF), .editorconfig"
  run ".env and .envs/.production/ are ignored before they exist" \
    in_project sh -c 'git check-ignore -q .env && git check-ignore -q .envs/.production/.django'
  commit_phase "chore: repo skeleton"
  phase_end 1 "Git repo skeleton" ok
}
