# shellcheck shell=bash
# Optional — create the GitHub repo and push. Guide: project-setup/02_git_repo_skeleton.md §6

phase_11() {
  phase_start "gh" "GitHub repo"
  if [ "$A_github_repo" = none ]; then
    skip "github_repo=none. Later: gh repo create $A_github_owner/$A_project_slug --private --source=. --push"
    phase_end "gh" "GitHub repo" skipped
    return
  fi
  if [ "${GH_OK:-0}" != 1 ]; then
    warn "gh is missing or not logged in: run 'gh auth login', then in the project:"
    info "gh repo create $A_github_owner/$A_project_slug --$A_github_repo --source=. --push"
    phase_end "gh" "GitHub repo" skipped
    return
  fi
  run "gh repo create $A_github_owner/$A_project_slug ($A_github_repo) + push main" \
    in_project gh repo create "$A_github_owner/$A_project_slug" "--$A_github_repo" --source=. --remote=origin --push
  info "CI and 'Build images' are running now: gh run watch (in the project)"
  phase_end "gh" "GitHub repo" ok
}
