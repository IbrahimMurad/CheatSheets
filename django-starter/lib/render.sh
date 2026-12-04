# shellcheck shell=bash
# Template rendering, cookiecutter-style but in plain bash + sed + awk.
#
#   @@SLUG@@ …         tokens, replaced in file contents AND paths
#   # >>> celery       a feature block: kept only when the feature is enabled
#   # <<< celery       (the marker lines themselves are always dropped)
#
# Templates live in templates/<phase>/, mirroring the project tree.

FEATURES=" "   # enabled feature blocks, space separated

enable_feature() { FEATURES="$FEATURES$1 "; }

_sed_escape() { printf '%s' "$1" | sed -e 's/[\\|&]/\\&/g'; }

# Build the sed script once, after the questions are answered.
render_init() {
  SED_SCRIPT="$WORK_DIR/tokens.sed"
  : >"$SED_SCRIPT"
  local pair key value
  for pair in \
    "NAME=$A_project_name" "SLUG=$A_project_slug" "DIST=$DIST_NAME" \
    "DESCRIPTION=$A_description" "OWNER=$OWNER_LC" "DOMAIN=$A_domain" \
    "TZ=$A_time_zone" "PY=$A_python_version" "PY_NODOT=$PY_NODOT"; do
    key=${pair%%=*}
    value=${pair#*=}
    printf 's|@@%s@@|%s|g\n' "$key" "$(_sed_escape "$value")" >>"$SED_SCRIPT"
  done
}

# render_file <phase dir> <path inside it>
render_file() {
  local src="$TEMPLATES_DIR/$1/$2" dest
  dest="$PROJECT_DIR/$(printf '%s' "$2" | sed -f "$SED_SCRIPT")"
  [ -f "$src" ] || die "template missing: $1/$2"
  mkdir -p "$(dirname "$dest")"
  awk -v features="$FEATURES" '
    match($0, /^[[:space:]]*# >>> [a-z_]+[[:space:]]*$/) { split($0, w, " "); stack[++depth] = w[3]; next }
    match($0, /^[[:space:]]*# <<< [a-z_]+[[:space:]]*$/) { depth--; next }
    {
      for (i = 1; i <= depth; i++) if (index(features, " " stack[i] " ") == 0) next
      print
    }' "$src" | sed -f "$SED_SCRIPT" >"$dest"
  if [ -x "$src" ]; then chmod +x "$dest"; fi
}

# render_dir <phase dir>: every file in it
render_dir() {
  local f
  for f in $(cd "$TEMPLATES_DIR/$1" && find . -type f ! -name "*.fragment" | sed 's|^\./||' | sort); do
    render_file "$1" "$f"
  done
}

# Append a rendered template to an existing project file.
render_append() { # <phase dir> <template file> <project file>
  sed -f "$SED_SCRIPT" "$TEMPLATES_DIR/$1/$2" >>"$PROJECT_DIR/$3"
}
