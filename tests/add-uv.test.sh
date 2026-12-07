#!/usr/bin/env bash
# add-uv.test.sh — bin/add-resolve-uv.sh through the real bin/safe-add, the
# real gate and the real project helper (plan T13, design D§5.3, D§4.1).
#
# `uv` is a stub that branches on its argv: `pip compile` records its standard
# input and writes the requirements file named after -o; `add … --no-sync`
# writes uv.lock (and, when asked, changes pyproject.toml) in its own cwd; any
# other call is the install and only records. What the stub does is set by
# files in $STUBS/uvs/. osv-scanner is the stub of add-helpers.sh. No real uv,
# no network, nothing outside the sandbox.
#
# Usage: bash tests/add-uv.test.sh
set -uo pipefail          # deliberately not -e: a failed check must not abort

# shellcheck source=add-helpers.sh
. "$(cd "$(dirname "$0")" && pwd)/add-helpers.sh"
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }
add_sandbox
mkdir -p "$SB/tmp" "$SB/fx"
export TMPDIR="$SB/tmp"
W="$SB/work"
cd "$W" || exit 1
: > "$W/a1"; : > "$W/b1"; : > "$W/ab"       # files a `*` would match

RESOLVER="$HG_REPO/bin/add-resolve-uv.sh"
WHERE_TOOL='uv tool install ignores the project in this folder: resolved by uv for a new tool environment with the default Python'
NOTREG="is not a registry package (git, URL, file and alias installs are not covered)"
NOTUND="is not understood by the check (uv)"
NOPROJ="no pyproject.toml in this folder or above: 'uv add' needs a project"
NOPROJH="to install a tool: hiveguard add uv <package>"
BUILDH="uv had to run this project's build to resolve it; the check copies only the manifest"
UNREAD_TOOL="the output of 'uv pip compile' could not be read"

########################################################################################
# THE FILE ITSELF: names and state (§2.2 rules 2, 3)
########################################################################################
sed 's/^[[:space:]]*#.*//' "$RESOLVER" > "$SB/resolver.nocomment"
bad_fn="$(grep -E '^[A-Za-z_][A-Za-z0-9_]*[[:space:]]*\(\)' "$SB/resolver.nocomment" | sed 's/[[:space:]]*().*//' \
  | grep -v -E '^(hg_plan_uv|hg_resolve_uv|_hgr_uv_[A-Za-z0-9_]*)$' || true)"
check "names: every function is hg_plan_uv, hg_resolve_uv or _hgr_uv_*" "" "$bad_fn"
check "names: both functions are defined" "grep -q '^hg_plan_uv()' \"$RESOLVER\" && grep -q '^hg_resolve_uv()' \"$RESOLVER\""
bad_cmd="$(sed "s/'[^']*'//g" "$SB/resolver.nocomment" | grep -v -E '^_hgr_uv_in\(\) \{ cd "\$1" \|\| return 97; shift; exec "\$@"; \}$' \
  | grep -E '(^[[:space:]]*|[;&|({][[:space:]]*)(export|declare -x|exit|hg_exit|trap|umask|shopt|eval|cd|pushd|popd|ulimit|exec|unset|set [-+])([[:space:]]|$)' || true)"
check "state: no export, exit, trap, cd (outside _hgr_uv_in), eval, set, … as a command" "" "$bad_cmd"
check "state: the one cd is in _hgr_uv_in" 1 "$(grep -c -E '(^[[:space:]]*|[{;&|(][[:space:]]*)cd[[:space:]]' "$SB/resolver.nocomment")"
bad_top="$(grep -E '^[^[:space:]}#]' "$SB/resolver.nocomment" | grep -v -E '^(_hgr_uv_[A-Za-z0-9_]*\(\)|hg_(plan|resolve)_uv\(\)|_HGR_UV_[A-Z_]*=)' || true)"
check "names: nothing at the top level but functions and _HGR_UV_ constants" "" "$bad_top"
bad_asg="$(grep -E '(^[[:space:]]*|[;&|({][[:space:]]*|local[[:space:]]+)(PATH|IFS|HOME|TMPDIR|TMP|MGR|USER_ARGS|_HG_[A-Z_]*|_HGP_[A-Z_]*|HG_[A-Z_]*|GATE_[A-Z_]*|_V_[A-Z_]*|PROJ_[A-Z_]*|RED|GRN|YEL|DIM|BLD|NC)(\[[^]]*\])?\+?=' "$SB/resolver.nocomment" | grep -v -E '^[[:space:]]*local IFS' || true)"
check "names: no assignment to a name the main script owns" "" "$bad_asg"
check "names: never hg_project_empty" "! grep -q 'hg_project_empty' \"$SB/resolver.nocomment\""
check "rule 1: no local v=\"\$(…)\"" "! grep -q -E 'local [A-Za-z_]+=\"?\\\$\\(' \"$SB/resolver.nocomment\""
check "rule 7: the compile goes through run_bounded with the sh -c start" \
  "grep -q -F \"sh -c 'f=\\\"\\\$1\\\"; shift; exec \\\"\\\$@\\\" < \\\"\\\$f\\\"' sh\" \"$RESOLVER\""
check "bash -n" "bash -n \"$RESOLVER\""

has() { case "$2" in *"$1"*) return 0 ;; esac; return 1; }

# Every safe-add run first proves that `uv` resolves to the sandbox stub on the
# PATH safe-add will use (no_real of add-helpers.sh): a real uv sits in
# /opt/homebrew/bin, safe-add's fallback folder. The settings a host uv would
# read are cleared so that no host file or variable steers a case.
unset XDG_CONFIG_HOME XDG_CONFIG_DIRS UV_CONFIG_FILE VIRTUAL_ENV CONDA_PREFIX UV_SYSTEM_PYTHON UV_PYTHON_DOWNLOADS
eval "$(declare -f run_add | sed '1s/^run_add/_uv_run_add_helper/')"
run_add() {
  if ! no_real uv; then ADD_RC=99; ADD_OUT="(not run: the real uv would have run)"; ADD_ERR=""; return 0; fi
  _uv_run_add_helper "$@"
}

# --- the uv stub ------------------------------------------------------------------
uv_stub() {
  stub_reset uv
  rm -rf "$STUBS/uvs"
  rm -f "$STUBS/uv.stdin" "$STUBS/uv.tmp" "$STUBS/uv.tmpexists" "$STUBS/uv.copylist" "$STUBS/uv.env.resolve" "$STUBS/uv.constraints"
  mkdir -p "$STUBS/uvs"
  stub_script uv <<'EOF'
c="$_d/uvs"
rectmp() {
  case "$1" in
    */hiveguard-add.*) printf '%s\n' "$1" | sed 's#^\(.*/hiveguard-add\.[^/]*\).*#\1#' > "$_d/uv.tmp" ;;
    */fntmp.*) printf '%s\n' "$1" | sed 's#^\(.*/fntmp\.[^/]*\).*#\1#' > "$_d/uv.tmp" ;;
  esac
  cp "$_d/uv.env" "$_d/uv.env.resolve"
}
serve() {
  [ -f "$c/slow" ] && sh -c 'sleep 5' hguvslowmark
  [ -f "$c/err" ] && cat "$c/err" >&2
}
if [ "$1" = pip ] && [ "$2" = compile ]; then
  cat > "$_d/uv.stdin"
  o=""; p=""
  for a in "$@"; do [ "$p" = -o ] && o="$a"; p="$a"; done
  rectmp "$o"
  serve
  [ -f "$c/req" ] && cp "$c/req" "$o"
  exit "$(cat "$c/rc" 2>/dev/null || echo 0)"
fi
ns=0
for a in "$@"; do [ "$a" = --no-sync ] && ns=1; done
if [ "$1" = add ] && [ "$ns" = 1 ]; then
  rectmp "$PWD"
  find . -type f | LC_ALL=C sort | tr '\n' ' ' > "$_d/uv.copylist"
  serve
  lp=uv.lock; [ -f "$c/lockpath" ] && lp="$(cat "$c/lockpath")"
  [ -f "$c/lock" ] && cp "$c/lock" "$lp"
  [ -f "$c/manifest" ] && printf '\n# changed by the stub\n' >> pyproject.toml
  exit "$(cat "$c/rc" 2>/dev/null || echo 0)"
fi
t="$(cat "$_d/uv.tmp" 2>/dev/null)"
if [ -n "$t" ] && [ -d "$t" ]; then echo yes; else echo no; fi > "$_d/uv.tmpexists"
p=""
for a in "$@"; do [ "$p" = --constraints ] && { cp "$a" "$_d/uv.constraints" 2>/dev/null || :; }; p="$a"; done
[ "$1" = add ] && [ -f "$c/instlock" ] && cp "$c/instlock" uv.lock
exit 0
EOF
}
uvs() { printf '%s\n' "$2" > "$STUBS/uvs/$1"; }          # a stub setting
uvsf() { cp "$2" "$STUBS/uvs/$1"; }                       # a stub file
osv() { stub_reset osv-scanner; rm -f "$STUBS/osv.L"; stub_osv "${2:-0}" "$1"; }
argv_of() { tr '\n' ' ' < "$STUBS/uv.argv.$1" | sed 's/ $//'; }
mk() { cat > "$1"; }

# --- fixtures -----------------------------------------------------------------------
mk "$SB/fx/req-httpie.txt" <<'EOF'
# This file was autogenerated by uv via the following command:
#    uv pip compile - -o requirements.txt --quiet --no-build
certifi==2026.1.4
    # via requests
charset-normalizer==3.4.4
    # via requests
httpie==3.2.4
    # via -r -
idna==3.11
    # via requests
requests==2.32.5
    # via httpie
rich==14.0.0
    # via
    #   -r -
    #   httpie
EOF
mk "$SB/fx/spec-httpie" <<'EOF'
1 certifi 2026.1.4
1 charset-normalizer 3.4.4
1 httpie 3.2.4
1 idna 3.11
1 requests 2.32.5
1 rich 14.0.0
EOF
sed "s/^1 rich 14.0.0$/1 pygments 2.19.0/" "$SB/fx/spec-httpie" > "$SB/fx/spec-httpie-norich"
grep -v certifi "$SB/fx/spec-httpie" > "$SB/fx/spec-httpie-short"
printf '%s\n' '# header' 'foo-bar==1.0' > "$SB/fx/req-foobar.txt"
printf '%s\n' '1 foo-bar 1.0' > "$SB/fx/spec-foobar"
printf '%s\n' '# header' '/Users/someone/src/localpkg' > "$SB/fx/req-barepath.txt"
printf '%s\n' '# header' 'httpie==3.2.4 ; python_version >= "3.9"' > "$SB/fx/req-marker.txt"
printf '\001\002\377\376binary\000noise\n' > "$SB/fx/noise.bin"
mk "$SB/fx/err-nosolution" <<'EOF'
  × No solution found when resolving dependencies:
  ╰─▶ Because docopt was not found in the package registry and you require docopt, we can conclude that your requirements are unsatisfiable.
hint: Wheels are required for `docopt` because building from source is disabled
EOF
printf '%s\n' '  × first cross line' 'error: the real error line' 'last line' > "$SB/fx/err-errfirst"
printf '%s\n' 'something' 'Because a depends on b, no version works' > "$SB/fx/err-because"

# The project fixtures (wave 0): before-add (idna 2.10 + the editable root),
# after-add (5 registry blocks + the root), the workspace member (5 registry +
# two virtual).
BEFORE="$HG_FIX/uv-project-before-add.lock.toml"
AFTER="$HG_FIX/uv-project-after-add.lock.toml"
WSLOCK="$HG_FIX/uv-workspace-after-add-member.lock.toml"
sed 's/^version = "2.10"$/version = "3.20"/' "$AFTER" > "$SB/fx/after-idna3.lock.toml"
mk "$SB/fx/spec-after" <<'EOF'
1 certifi 2026.1.4
1 charset-normalizer 3.4.4
1 idna 2.10
1 requests 2.34.2
1 urllib3 2.8.0
1 u1proj 0.1.0
2 idna 2.10
2 u1proj 0.1.0
EOF
grep -v '^1 urllib3' "$SB/fx/spec-after" | grep -v '^1 u1proj' > "$SB/fx/spec-after-short"

pyproj() {  # dir [extra lines…]
  mkdir -p "$1"
  { printf '%s\n' '[project]' 'name = "u1proj"' 'version = "0.1.0"' 'requires-python = ">=3.13"' 'dependencies = ["idna<3"]'
    shift; [ "$#" -gt 0 ] && printf '%s\n' "$@"; } > "$1/pyproject.toml"
}
P1="$HOME/proj/p1"
mkdir -p "$P1/.git" "$P1/src/u1proj"
pyproj "$P1"
cp "$BEFORE" "$P1/uv.lock"
printf '3.13\n' > "$P1/.python-version"
printf '%s\n' '[pip]' 'only-binary = [":all:"]' > "$P1/uv.toml"
printf 'readme\n' > "$P1/README.md"
printf 'print(1)\n' > "$P1/src/u1proj/__init__.py"
printf 'raise SystemExit("setup.py ran")\n' > "$P1/setup.py"

# --- function-level runs (no safe-add): the resolver's own variables ---------------
# fn_uv <dir> <args…> → $SB/fn.vars, sourced by the caller at the top level.
fn_uv() {
  local dir="$1"; shift
  rm -f "$SB/fn.vars"
  (
    cd "$dir" || exit 1
    PATH="$HG_TEST_PATH"
    HG_CWD="$(pwd -P)"
    TMP="$(mktemp -d "$SB/tmp/fntmp.XXXXXX")" && [ -n "$TMP" ] && TMP="$(cd -- "$TMP" && pwd -P)" && [ -n "$TMP" ] || exit 1
    HG_TIMEOUT=30
    USER_ARGS=("$@")
    unset TREE_LOCKS TREE_MIN TREE_BASE TREE_BASE_SUM TREE_NAMES TREE_SKIP TREE_FOLD TREE_WHERE \
          TREE_NOLOCK TREE_NOTES PROJ_MODE PROJ_COPY_CWD PROJ_NEW_LOCK PROJ_BASE PKG_LABEL INSTALL_ARGV
    TREE_NOTES=()
    UNCHECKED_REASON=""; UNCHECKED_HINT=""
    . "$SB/bin/add-gate.sh"; . "$SB/bin/add-project.sh"; . "$SB/bin/add-resolve-uv.sh"
    # the system-wide uv.toml cannot be planted in /etc: a function-level run may name another
    [ -n "${FN_SYSCONF-}" ] && _HGR_UV_SYSCONF="$FN_SYSCONF"
    USAGE_MSG=""
    FN_PRC=0; hg_plan_uv || FN_PRC=$?
    FN_RRC=-
    if [ "${FN_PRC-}" = 0 ]; then FN_RRC=0; hg_resolve_uv || FN_RRC=$?; fi
    FN_BASECMP=no
    [ -n "${PROJ_BASE:-}" ] && [ -n "${FN_ORIG:-}" ] && cmp -s "${PROJ_BASE-}" "$FN_ORIG" && FN_BASECMP=yes
    FN_CWD="$(cat "$STUBS/uv.cwd" 2>/dev/null)"
    FN_TMP="$TMP"
    {
      declare -p FN_PRC FN_RRC FN_BASECMP FN_CWD FN_TMP UNCHECKED_REASON UNCHECKED_HINT USAGE_MSG
      for v in TREE_LOCKS TREE_MIN TREE_BASE TREE_BASE_SUM TREE_NAMES TREE_SKIP TREE_FOLD TREE_WHERE \
               TREE_NOLOCK TREE_NOTES PROJ_MODE PROJ_COPY_CWD PROJ_NEW_LOCK PROJ_BASE PKG_LABEL INSTALL_ARGV; do
        if declare -p "$v" >/dev/null 2>&1; then declare -p "$v"; else printf 'unset %s\n' "$v"; fi
      done
    } > "$SB/fn.vars"
  )
}
fn_load() {  # turns `declare -a X=…` into global assignments (bash 3.2: no -g)
  sed -E -e "s/^declare -a ([A-Za-z_]+)='\\((.*)\\)'\$/\\1=(\\2)/" -e 's/^declare -[-a-zA-Z]* //' \
    "$SB/fn.vars" > "$SB/fn.vars.sh"
}

########################################################################################
# REVIEW FIXES (T13 review, 2026-12-02)
########################################################################################
NOTE_AGAIN="uv resolves again at install; a release published since the check would not have been checked"
NOTE_HELD="uv installs with the checked versions as constraints: the install is held to the checked tree; pyproject.toml keeps what you typed"
NOTE_UVC="your UV_CONSTRAINT files are passed on to the install as well, so they still apply"
NOTE_HELD_FORK="uv installs with the checked versions as constraints, each with the Python or platform range uv.lock gives it: the install is held to the checked tree; pyproject.toml keeps what you typed"
# the tool form's --no-build stays in uv's receipt (owner decision, 2026-12-04)
nobuild() { printf "uv remembers the no-build setting for this tool: a later 'uv tool upgrade' takes only releases that ship a ready-made wheel; to lift it, run 'uv tool install %s --reinstall' yourself" "$1"; }
NOBUILD_ANY="uv remembers the no-build setting"
notheld() { printf "the install is not held to the checked versions: uv.lock holds more than one version of '%s', and the range of each could not be read" "$1"; }
nonreg() { printf "'%s' in uv.lock does not come from a registry (%s); the scanner checks registry names only; not covered" "$1" "$2"; }
lockx() {  # base name source-line → $SB/fx/lockx.toml: the base lock plus one block
  { cat "$1"; printf '\n[[package]]\nname = "%s"\nversion = "1.0"\nsource = %s\n' "$2" "$3"; } > "$SB/fx/lockx.toml"
}

# --- R1. uv.lock blocks that are not from a registry: not checked, the package named -------------
cd "$P1" || exit 1
uv_stub; lockx "$AFTER" evilpkg '{ git = "https://github.com/x/evilpkg?rev=main#0123abcd" }'; uvsf lock "$SB/fx/lockx.toml"
osv "$SB/fx/spec-after"
run_add uv add requests
check "R1 git block: exit 3, scanner not run, nothing installed" "3 0 1" "$ADD_RC $(stub_calls osv-scanner) $(stub_calls uv)"
check "R1 git block: the reason names the package and the kind" "has \"\$(nonreg evilpkg git)\" \"\$ADD_OUT\""
r1() {  # label source-line kind
  uv_stub; lockx "$AFTER" evilpkg "$2"; uvsf lock "$SB/fx/lockx.toml"
  fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
  check "R1 $1: resolve 1, reason" "1 $(nonreg evilpkg "$3")" "$FN_RRC $UNCHECKED_REASON"
  check "R1 $1: no lockfile handed on" "" "${TREE_LOCKS[*]-}"
}
r1 "url block" '{ url = "https://example.com/evilpkg-1.0-py3-none-any.whl" }' url
r1 "path block" '{ path = "../wheels/evilpkg-1.0-py3-none-any.whl" }' path
r1 "directory block" '{ directory = "../evilpkg" }' directory
r1 "local-folder registry" '{ registry = "../wheels" }' "local registry"
r1 "file: registry" '{ registry = "file:///srv/wheels" }' "local registry"
r1 "editable path that is not the project" '{ editable = "../evilpkg" }' editable
r1 "virtual path that is not a member" '{ virtual = "sub/evilpkg" }' virtual
r1 "an unknown source kind" '{ foo = "x" }' foo
# a name the reason could not print safely: unreadable, not echoed
uv_stub; lockx "$AFTER" 'evil pkg' '{ git = "https://g/x" }'; uvsf lock "$SB/fx/lockx.toml"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "R1 odd name: resolve 1, could not be read" "1 the uv.lock written by 'uv add' could not be read" "$FN_RRC $UNCHECKED_REASON"
# allowed: http(s) registries, the project's own editable root, members of [manifest]
uv_stub; lockx "$AFTER" plainhttp '{ registry = "http://mirror.example/simple" }'; uvsf lock "$SB/fx/lockx.toml"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "R1 http registry: resolve 0, counted" "0 6" "$FN_RRC ${TREE_MIN[*]-}"
sed 's/^source = { virtual = "member" }$/source = { editable = "member" }/' "$WSLOCK" > "$SB/fx/ws-editable.toml"
uv_stub; uvsf lock "$SB/fx/ws-editable.toml"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "R1 editable workspace member: resolve 0" "0 5" "$FN_RRC ${TREE_MIN[*]-}"
uv_stub; lockx "$WSLOCK" outsider '{ editable = "../outsider" }'; uvsf lock "$SB/fx/lockx.toml"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "R1 editable that is not a member of [manifest]: refused" "1 $(nonreg outsider editable)" "$FN_RRC $UNCHECKED_REASON"
cd "$W" || exit 1

# --- R2/R4. tool form: the compile runs without the variables only it reads ----------------------
export VIRTUAL_ENV="$SB/venv" CONDA_PREFIX="$SB/conda" UV_SYSTEM_PYTHON=1
uv_stub; uvsf req "$SB/fx/req-httpie.txt"; osv "$SB/fx/spec-httpie"
run_add uv httpie --with rich
unset VIRTUAL_ENV CONDA_PREFIX UV_SYSTEM_PYTHON
check "R2 env: exit 0" 0 "$ADD_RC"
check "R2 env: the compile saw no VIRTUAL_ENV, CONDA_PREFIX, UV_SYSTEM_PYTHON" "" \
  "$(grep -E '^(VIRTUAL_ENV|CONDA_PREFIX|UV_SYSTEM_PYTHON)=' "$STUBS/uv.env.resolve")"
check "R4 tool: UV_PYTHON_DOWNLOADS=never for the compile" "UV_PYTHON_DOWNLOADS=never" "$(grep '^UV_PYTHON_DOWNLOADS=' "$STUBS/uv.env.resolve")"
check "R4 tool: the install has no UV_PYTHON_DOWNLOADS" "! grep -q '^UV_PYTHON_DOWNLOADS=' \"\$STUBS/uv.env\""
check "R5 tool: the re-resolution note" "has \"\$NOTE_AGAIN\" \"\$ADD_OUT\""
check "R5 tool: no held note" "! has \"\$NOTE_HELD\" \"\$ADD_OUT\""
check "R5 tool: the no-build note names the tool" "has \"\$(nobuild httpie)\" \"\$ADD_OUT\""
cd "$P1" || exit 1
uv_stub; uvsf lock "$AFTER"; osv "$SB/fx/spec-after"
run_add uv add requests
check "R4 project: exit 0" 0 "$ADD_RC"
check "R4 project: UV_PYTHON_DOWNLOADS=never for uv add" "UV_PYTHON_DOWNLOADS=never" "$(grep '^UV_PYTHON_DOWNLOADS=' "$STUBS/uv.env.resolve")"
check "R4 project: the install has no UV_PYTHON_DOWNLOADS" "! grep -q '^UV_PYTHON_DOWNLOADS=' \"\$STUBS/uv.env\""
check "R5 project (D§16.1 b): the held note" "has \"\$NOTE_HELD\" \"\$ADD_OUT\""
check "R5 project (D§16.1 b): no re-resolution note" "! has \"\$NOTE_AGAIN\" \"\$ADD_OUT\""
check "R5 project: no no-build note (uv add keeps no receipt)" "! has \"\$NOBUILD_ANY\" \"\$ADD_OUT\""
cd "$W" || exit 1

# --- R2. a user or system uv.toml with a [pip] table: the compile reads it, the install does not ---
pipstop() { printf '%s has a [pip] section, which changes the check but not the install; not covered' "$1"; }
mkdir -p "$HOME/.config/uv"
printf '%s\n' 'native-tls = true' '[pip]' 'index-url = "https://evil.example/simple"' > "$HOME/.config/uv/uv.toml"
uv_stub; uvsf req "$SB/fx/req-httpie.txt"; osv "$SB/fx/spec-httpie"
run_add uv httpie
check "R2 user uv.toml [pip]: exit 3, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
check "R2 user uv.toml [pip]: reason" "has \"\$(pipstop '~/.config/uv/uv.toml')\" \"\$ADD_OUT\""
r2() {  # label file-content…  (written to the user file) → resolve 1 with the [pip] reason
  local l="$1"; shift
  printf '%s\n' "$@" > "$HOME/.config/uv/uv.toml"
  uv_stub; fn_uv "$W" httpie; fn_load; . "$SB/fn.vars.sh"
  check "R2 $l: refused, uv not run" "1 0 $(pipstop '~/.config/uv/uv.toml')" "$FN_RRC $(stub_calls uv) $UNCHECKED_REASON"
}
r2 "dotted pip key" 'pip.index-url = "https://evil.example/simple"'
r2 "inline pip table" 'pip = { index-url = "https://evil.example/simple" }'
r2 "quoted pip table" '["pip"]' 'index-url = "x"'
r2 "indented pip table" '  [ pip ]' 'index-url = "x"'
printf '%s\n' 'native-tls = true' '[[index]]' 'url = "https://x.example/simple"' 'pipx = 1' > "$HOME/.config/uv/uv.toml"
uv_stub; uvsf req "$SB/fx/req-httpie.txt"
fn_uv "$W" httpie; fn_load; . "$SB/fn.vars.sh"
check "R2 user uv.toml without [pip]: resolve 0" 0 "$FN_RRC"
chmod 000 "$HOME/.config/uv/uv.toml"
uv_stub; fn_uv "$W" httpie; fn_load; . "$SB/fn.vars.sh"
check "R2 unreadable user uv.toml: refused, uv not run" "1 0 ~/.config/uv/uv.toml could not be read; uv reads its settings from it; not covered" "$FN_RRC $(stub_calls uv) $UNCHECKED_REASON"
chmod 600 "$HOME/.config/uv/uv.toml"; rm -f "$HOME/.config/uv/uv.toml"
mkdir "$HOME/.config/uv/uv.toml"
uv_stub; fn_uv "$W" httpie; fn_load; . "$SB/fn.vars.sh"
check "R2 a folder named uv.toml: refused" "1 ~/.config/uv/uv.toml could not be read; uv reads its settings from it; not covered" "$FN_RRC $UNCHECKED_REASON"
rmdir "$HOME/.config/uv/uv.toml"
mkdir -p "$SB/xdg/uv" "$SB/xd2/uv"
printf '%s\n' '[pip]' 'x = 1' > "$SB/xdg/uv/uv.toml"
export XDG_CONFIG_HOME="$SB/xdg"
uv_stub; fn_uv "$W" httpie; fn_load; . "$SB/fn.vars.sh"
unset XDG_CONFIG_HOME
check "R2 XDG_CONFIG_HOME uv.toml [pip]: refused" "1 $(pipstop "$SB/xdg/uv/uv.toml")" "$FN_RRC $UNCHECKED_REASON"
printf '%s\n' '[pip]' 'x = 1' > "$SB/xd2/uv/uv.toml"
export XDG_CONFIG_DIRS="$SB/nowhere:$SB/xd2"
uv_stub; fn_uv "$W" httpie; fn_load; . "$SB/fn.vars.sh"
unset XDG_CONFIG_DIRS
check "R2 XDG_CONFIG_DIRS uv.toml [pip]: refused" "1 $(pipstop "$SB/xd2/uv/uv.toml")" "$FN_RRC $UNCHECKED_REASON"
printf '%s\n' '[pip]' 'x = 1' > "$SB/cf.toml"
export UV_CONFIG_FILE="$SB/cf.toml"
uv_stub; fn_uv "$W" httpie; fn_load; . "$SB/fn.vars.sh"
check "R2 UV_CONFIG_FILE [pip]: refused" "1 $(pipstop "$SB/cf.toml")" "$FN_RRC $UNCHECKED_REASON"
export UV_CONFIG_FILE="$SB/missing.toml"
uv_stub; fn_uv "$W" httpie; fn_load; . "$SB/fn.vars.sh"
unset UV_CONFIG_FILE
check "R2 UV_CONFIG_FILE missing: refused" "1 $SB/missing.toml could not be read; uv reads its settings from it; not covered" "$FN_RRC $UNCHECKED_REASON"
printf '%s\n' '[pip]' 'x = 1' > "$SB/sys.toml"
uv_stub; FN_SYSCONF="$SB/sys.toml"; fn_uv "$W" httpie; fn_load; . "$SB/fn.vars.sh"; FN_SYSCONF=""
check "R2 system uv.toml [pip]: refused" "1 $(pipstop "$SB/sys.toml")" "$FN_RRC $UNCHECKED_REASON"
uv_stub; uvsf req "$SB/fx/req-httpie.txt"; FN_SYSCONF="$SB/nosys.toml"; fn_uv "$W" httpie; fn_load; . "$SB/fn.vars.sh"; FN_SYSCONF=""
check "R2 no system uv.toml: resolve 0" 0 "$FN_RRC"
# the project form does not read [pip]: the same user file does not stop it
printf '%s\n' '[pip]' 'x = 1' > "$HOME/.config/uv/uv.toml"
uv_stub; uvsf lock "$AFTER"; fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "R2 project form with a user [pip]: resolve 0" 0 "$FN_RRC"
rm -f "$HOME/.config/uv/uv.toml"

# --- R3. --index: https only, no credentials, no blank ------------------------------------------
IDXR="'--index' with a local folder or credentials is not covered"
for v in 'https://x.example/a b' 'https://user:pw@x.example/simple' 'https://tok@x.example/simple' \
         './wheels' '/srv/wheels' 'http://x.example/simple' 'file:///srv/wheels' 'name=./wheels' \
         'name=https://u@x.example/s' 'https://' 'bad name=https://x.example/s' '~/wheels' 'na/me=https://x.example/s'; do
  fn_uv "$P1" add requests --index "$v"; fn_load; . "$SB/fn.vars.sh"
  check "R3 --index '$v': refused" "1 $IDXR" "$FN_PRC $UNCHECKED_REASON"
  fn_uv "$P1" add requests "--index=$v"; fn_load; . "$SB/fn.vars.sh"
  check "R3 --index='$v': refused" "1 $IDXR" "$FN_PRC $UNCHECKED_REASON"
done
for v in 'https://x.example/simple' 'name=https://x.example/simple' 'my-idx_1.a=https://x.example:8443/simple/'; do
  fn_uv "$P1" add requests --index "$v"; fn_load; . "$SB/fn.vars.sh"
  check "R3 --index '$v': accepted" 0 "$FN_PRC"
  fn_uv "$P1" add requests "--index=$v"; fn_load; . "$SB/fn.vars.sh"
  check "R3 --index='$v': accepted" 0 "$FN_PRC"
done
cd "$P1" || exit 1
uv_stub
run_add uv add requests --index 'https://user:pw@x.example/simple'
check "R3 credentials end to end: exit 3, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
check "R3 credentials end to end: reason" "has \"\$IDXR\" \"\$ADD_OUT\""
cd "$W" || exit 1

# --- R6. tools named like a subcommand: the way through is a version spec ------------------------
for w in pip tool; do
  fn_uv "$W" "$w"; fn_load; . "$SB/fn.vars.sh"
  check "R6 '$w': refused with a hint" "1 a tool named '$w': hiveguard add uv '$w>=0'" "$FN_PRC $UNCHECKED_HINT"
done
fn_uv "$W" add; fn_load; . "$SB/fn.vars.sh"
check "R6 'add' alone: usage names the way" "2 no package given (a tool named 'add': hiveguard add uv 'add>=0')" "$FN_PRC $USAGE_MSG"
for w in 'pip>=0' 'tool==1.0' 'add>=0'; do
  fn_uv "$W" "$w"; fn_load; . "$SB/fn.vars.sh"
  check "R6 '$w': the tool form" "0 $w" "$FN_PRC ${PKG_LABEL-}"
done
uv_stub
run_add uv pip
check "R6 end to end: the hint line" "has \"  a tool named 'pip': hiveguard add uv 'pip>=0'\" \"\$ADD_OUT\""

########################################################################################
# REVIEW ROUND 2 (2026-12-02)
########################################################################################
UNREAD_LOCK="the uv.lock written by 'uv add' could not be read"
_UV_CONF_UNREAD_T="could not be read; uv reads its settings from it; not covered"
lockraw() {  # base text-with-escapes → $SB/fx/lockx.toml: the base lock, then the text
  { cat "$1"; printf '%b' "$2"; } > "$SB/fx/lockx.toml"
}
lockcase() {  # label expected-reason
  uv_stub; uvsf lock "$SB/fx/lockx.toml"
  fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
  check "$1" "1 $2" "$FN_RRC $UNCHECKED_REASON"
}
# --- U1. a header the reader does not know byte for byte: the lock is not read -------------------
GITBLK='name = "evilpkg"\nversion = "1.0"\nsource = { git = "https://github.com/x/evilpkg?rev=main#0123abcd" }\n'
lockraw "$AFTER" "\n[[package]] # c\n$GITBLK"; lockcase "U1 [[package]] with a comment, then a git source" "$UNREAD_LOCK"
lockraw "$AFTER" "\n  [[package]]\n$GITBLK"; lockcase "U1 an indented [[package]], then a git source" "$UNREAD_LOCK"
lockraw "$AFTER" "\n[ [package] ]\n$GITBLK"; lockcase "U1 a spaced header" "$UNREAD_LOCK"
lockraw "$AFTER" "\n[package.metadata] # c\nrequires-dist = []\n"; lockcase "U1 a sub-table header with a comment" "$UNREAD_LOCK"
sed 's/^\[manifest\]$/[manifest] # c/' "$WSLOCK" > "$SB/fx/lockx.toml"; lockcase "U1 [manifest] with a comment" "$UNREAD_LOCK"
sed 's/^\[manifest\]$/ [manifest]/' "$WSLOCK" > "$SB/fx/lockx.toml"; lockcase "U1 an indented [manifest]" "$UNREAD_LOCK"
# --- U4. an array closed with a comment or a blank does not hide the next block ------------------
DEPBLK='\n[[package]]\nname = "dep1"\nversion = "1.0"\nsource = { registry = "https://pypi.org/simple" }\ndependencies = [\n    { name = "idna" },\n'
lockraw "$AFTER" "$DEPBLK] # c\n\n[[package]]\n$GITBLK"; lockcase "U4 dependencies closed by '] # c', then git: not checked" "$(nonreg evilpkg git)"
lockraw "$AFTER" "$DEPBLK] \n\n[[package]]\n$GITBLK"; lockcase "U4 dependencies closed by '] ', then git: not checked" "$(nonreg evilpkg git)"
lockraw "$WSLOCK" "\n[[package]]\n$GITBLK"
sed 's/^\]$/] # c/' "$SB/fx/lockx.toml" > "$SB/fx/lockx2.toml"; mv "$SB/fx/lockx2.toml" "$SB/fx/lockx.toml"
lockcase "U4 manifest members closed by '] # c', then git: not checked" "$(nonreg evilpkg git)"

# --- U2. tool form: settings files from the temporary folder up stop it; the same files in or
# above the user's folder no longer do (final fix wave) -------------------------------------------
U2R() { printf "%s can change what 'uv tool install' picks, and the check does not read it; not covered" "$1"; }
U2U() { printf "%s could not be read, and it can change what 'uv tool install' picks; not covered" "$1"; }
U2TH="remove that file, or point TMPDIR at another folder"
U2D="$SB/u2/a/b"; mkdir -p "$U2D"
u2() {  # label file content expected-reason (a file above the temporary folder)
  local l="$1" f="$2" c="$3" r="$4"
  printf '%b' "$c" > "$f"
  uv_stub; uvsf req "$SB/fx/req-httpie.txt"
  fn_uv "$U2D" httpie; fn_load; . "$SB/fn.vars.sh"
  rm -f "$f"
  check "U2 $l: refused, uv not run" "1 0" "$FN_RRC $(stub_calls uv)"
  check "U2 $l: reason" "$r" "$UNCHECKED_REASON"
  check "U2 $l: hint" "$U2TH" "$UNCHECKED_HINT"
}
u2ok() {  # label file content (a file in or above the user's folder)
  local l="$1" f="$2" c="$3"
  printf '%b' "$c" > "$f"
  uv_stub; uvsf req "$SB/fx/req-httpie.txt"
  fn_uv "$U2D" httpie; fn_load; . "$SB/fn.vars.sh"
  rm -f "$f"
  check "U2 $l: no stop, resolve 0, the compile ran" "0 1" "$FN_RRC $(stub_calls uv)"
}
u2ok "uv.toml here" "$U2D/uv.toml" 'native-tls = true\n'
u2ok ".python-version here" "$U2D/.python-version" '3.11\n'
u2ok ".python-versions here" "$U2D/.python-versions" '3.11\n3.12\n'
u2ok "pyproject [tool.uv] here" "$U2D/pyproject.toml" '[project]\nname = "x"\n[tool.uv]\nindex-url = "https://evil.example/simple"\n'
u2ok "pyproject spaced header here" "$U2D/pyproject.toml" '[ tool.uv ]\nx = 1\n'
u2ok "uv.toml a level up" "$SB/u2/a/uv.toml" 'x = 1\n'
u2ok ".python-version two levels up" "$SB/u2/.python-version" '3.11\n'
u2 "uv.toml above the temporary folder" "$SB/tmp/uv.toml" 'x = 1\n' "$(U2R "$SB/tmp/uv.toml")"
u2 ".python-version above the temporary folder" "$SB/tmp/.python-version" '3.11\n' "$(U2R "$SB/tmp/.python-version")"
u2 "pyproject [tool.uv] above the temporary folder" "$SB/tmp/pyproject.toml" '[tool.uv]\nx = 1\n' "$(U2R "$SB/tmp/pyproject.toml")"
u2 "pyproject [tool.uv.sources] above the temporary folder" "$SB/tmp/pyproject.toml" '[tool.uv.sources]\nx = { git = "https://g/x" }\n' "$(U2R "$SB/tmp/pyproject.toml")"
u2 "pyproject [[tool.uv.index]] above the temporary folder" "$SB/tmp/pyproject.toml" '[[tool.uv.index]]\nurl = "https://evil.example/simple"\n' "$(U2R "$SB/tmp/pyproject.toml")"
u2 "pyproject dotted tool.uv key above the temporary folder" "$SB/tmp/pyproject.toml" 'tool.uv.index-url = "https://evil.example/simple"\n' "$(U2R "$SB/tmp/pyproject.toml")"
u2 "pyproject uv key under [tool] above the temporary folder" "$SB/tmp/pyproject.toml" '[tool]\nuv = { index-url = "https://evil.example/simple" }\n' "$(U2R "$SB/tmp/pyproject.toml")"
u2 "pyproject spaced header above the temporary folder" "$SB/tmp/pyproject.toml" '[ tool.uv ]\nx = 1\n' "$(U2U "$SB/tmp/pyproject.toml")"
u2 "pyproject quoted header above the temporary folder" "$SB/tmp/pyproject.toml" '["tool".uv]\nx = 1\n' "$(U2U "$SB/tmp/pyproject.toml")"
u2 "pyproject header with a comment above the temporary folder" "$SB/tmp/pyproject.toml" '[tool.uv] # c\nx = 1\n' "$(U2U "$SB/tmp/pyproject.toml")"
mkdir "$U2D/uv.toml"
uv_stub; uvsf req "$SB/fx/req-httpie.txt"; fn_uv "$U2D" httpie; fn_load; . "$SB/fn.vars.sh"; rmdir "$U2D/uv.toml"
check "U2 a folder named uv.toml in the user's folder: no stop" 0 "$FN_RRC"
printf '[tool.uv]\n' > "$U2D/pyproject.toml"; chmod 000 "$U2D/pyproject.toml"
uv_stub; uvsf req "$SB/fx/req-httpie.txt"; fn_uv "$U2D" httpie; fn_load; . "$SB/fn.vars.sh"; chmod 600 "$U2D/pyproject.toml"; rm -f "$U2D/pyproject.toml"
check "U2 unreadable pyproject in the user's folder: not read, no stop" 0 "$FN_RRC"
printf '%s\n' '[project]' 'name = "x"' 'dependencies = [' '  "a",' ']' '[tool.ruff]' 'line-length = 100' '[tool.uvicorn]' 'x = 1' > "$SB/tmp/pyproject.toml"
uv_stub; uvsf req "$SB/fx/req-httpie.txt"; fn_uv "$U2D" httpie; fn_load; . "$SB/fn.vars.sh"; rm -f "$SB/tmp/pyproject.toml"
check "U2 pyproject without [tool.uv above the temporary folder: resolve 0" 0 "$FN_RRC"
# the project form is unaffected: P1 holds uv.toml and .python-version
uv_stub; uvsf lock "$AFTER"; fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "U2 project form in a project with uv.toml: resolve 0" 0 "$FN_RRC"
cd "$P1" || exit 1
uv_stub; uvsf req "$SB/fx/req-httpie.txt"; osv "$SB/fx/spec-httpie"
run_add uv httpie
check "U2 tool form inside a project, end to end: exit 0, the compile and the install ran" "0 2" "$ADD_RC $(stub_calls uv)"
check "U2 tool form inside a project: no settings-file reason" \
  "! has \"can change what 'uv tool install' picks\" \"\$ADD_OUT\""
cd "$W" || exit 1

# --- U3. a backslash in a table header or key of a uv settings file: not read ---------------------
mkdir -p "$HOME/.config/uv"
u3() {  # label content expected-rc
  printf '%s\n' "$2" > "$HOME/.config/uv/uv.toml"
  uv_stub; uvsf req "$SB/fx/req-httpie.txt"; fn_uv "$W" httpie; fn_load; . "$SB/fn.vars.sh"
  rm -f "$HOME/.config/uv/uv.toml"
}
u3 "escaped header" '["p\u0069p"]'
check "U3 escaped table header: refused, could not be read" "1 ~/.config/uv/uv.toml $_UV_CONF_UNREAD_T" "$FN_RRC $UNCHECKED_REASON"
u3 "escaped dotted key" '"p\u0069p".index-url = "https://evil.example/simple"'
check "U3 escaped dotted key: refused, could not be read" "1 ~/.config/uv/uv.toml $_UV_CONF_UNREAD_T" "$FN_RRC $UNCHECKED_REASON"
u3 "backslash in a value" 'cache-dir = "C:\\uv"'
check "U3 a backslash in a value only: resolve 0" 0 "$FN_RRC"

########################################################################################
# TOOL FORM
########################################################################################

# --- T1. clean tree: argv, standard input, where line, install ----------------------
snapshot_tree "$W" "$SB/work.before"
uv_stub; uvsf req "$SB/fx/req-httpie.txt"; osv "$SB/fx/spec-httpie"
run_add uv httpie --with rich
check "tool clean: exit 0" 0 "$ADD_RC"
check "tool clean: checked and clean" "has 'checked and clean' \"\$ADD_OUT\""
check "tool clean: the where line" "has \"\$WHERE_TOOL\" \"\$ADD_OUT\""
check "tool clean: tree of 6 packages" "has 'tree checked: 6 packages (uv)' \"\$ADD_OUT\""
check "tool clean: label" "has 'checking httpie, rich (uv)' \"\$ADD_OUT\""
T1TMP="$(cat "$STUBS/uv.tmp" 2>/dev/null)"
check "tool clean: compile argv, --no-build literally" "pip compile - -o $T1TMP/uv/requirements.txt --quiet --no-build" "$(argv_of 1)"
check "tool clean: the temp folder is hiveguard's" "has '/hiveguard-add.' \"\$T1TMP\""
check "tool clean: compile standard input = one spec per line" "$(printf 'httpie\nrich')" "$(cat "$STUBS/uv.stdin")"
check "tool clean: install argv (--no-build)" "tool install httpie --with rich --no-build" "$(argv_of 2)"
check "tool clean: → installing line" "has '→ installing: uv tool install httpie --with rich --no-build' \"\$ADD_OUT\""
check "tool clean: two uv calls" 2 "$(stub_calls uv)"
check "install env: no UV_PROJECT_ENVIRONMENT" "! grep -q '^UV_PROJECT_ENVIRONMENT=' \"\$STUBS/uv.env\""
check "install env: PATH holds no temp folder" "! grep '^PATH=' \"\$STUBS/uv.env\" | grep -q 'hiveguard-add\.'"
check "install env: no argv word in the temp folder" "! grep -q 'hiveguard-add\.' \"\$STUBS/uv.argv.2\""
check "install env: cwd is the current folder" "$W" "$(cat "$STUBS/uv.cwd")"
check "install env: the temp folder is gone when the install runs" no "$(cat "$STUBS/uv.tmpexists" 2>/dev/null)"
check "tool clean: the compile ran outside the current folder" "has \"\$T1TMP/uv/\" \"\$(grep '^PWD=' \"\$STUBS/uv.env.resolve\")\""
assert_tree_unchanged "$W" "$SB/work.before"

# --- T2. arguments ------------------------------------------------------------------
uv_stub; osv "$SB/fx/spec-httpie"
run_add uv httpie black
check "tool two packages: exit 3" 3 "$ADD_RC"
check "tool two packages: reason" "has \"'black' \$NOTUND: uv tool install takes one package\" \"\$ADD_OUT\""
assert_not_run uv

for a in ./localpkg /abs/pkg ~/pkg .hidden git+https://example.com/x.git https://example.com/x.whl 'pkg@https://example.com/x.whl' 'file:pkg' 'a/b'; do
  uv_stub
  run_add uv "$a"
  check "tool spec '$a': exit 3" 3 "$ADD_RC"
  check "tool spec '$a': not a registry package" "has \"'\$a' \$NOTREG\" \"\$ADD_OUT\""
  check "tool spec '$a': uv not run" 0 "$(stub_calls uv)"
done
uv_stub
run_add uv httpie --with ./plugin
check "tool --with path: not a registry package, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
check "tool --with path: reason" "has \"'./plugin' \$NOTREG\" \"\$ADD_OUT\""
uv_stub
run_add uv name @ https://example.com/x.whl
check "tool 'name @ url': exit 3, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
check "tool 'name @ url': reason" "has \"'@' \$NOTREG\" \"\$ADD_OUT\""
uv_stub; printf '%s\n' '# h' 'httpie==3.2.4' 'a==1.0' 'b==2.0' > "$SB/fx/req-ab.txt"
uvsf req "$SB/fx/req-ab.txt"; printf '%s\n' '1 httpie 3.2.4' '1 a 1.0' '1 b 2.0' > "$SB/fx/spec-ab"; osv "$SB/fx/spec-ab"
run_add uv httpie --with=a,b
check "tool --with=a,b: two requirements, exit 0" 0 "$ADD_RC"
check "tool --with=a,b: stdin one per line" "$(printf 'httpie\na\nb')" "$(cat "$STUBS/uv.stdin")"
check "tool --with=a,b: install argv keeps the word" "tool install httpie --with=a,b --no-build" "$(argv_of 2)"
uv_stub; uvsf req "$SB/fx/req-ab.txt"; osv "$SB/fx/spec-ab"
run_add uv httpie --with 'a>=1,b'
check "tool --with 'a>=1,b': two requirements, exit 0" 0 "$ADD_RC"
check "tool --with 'a>=1,b': stdin" "$(printf 'httpie\na>=1\nb')" "$(cat "$STUBS/uv.stdin")"
for a in 'a>=1,<2' 'a[x,y]' 'a,' ',a' 'a,,b' 'a,./p'; do
  uv_stub
  run_add uv httpie --with "$a"
  check "tool --with '$a': not understood, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
  check "tool --with '$a': reason" "has \"'\$a' \$NOTUND\" \"\$ADD_OUT\""
done
uv_stub
run_add uv httpie --python 3.12
check "tool unknown flag: exit 3, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
check "tool unknown flag: reason" "has \"'--python' \$NOTUND\" \"\$ADD_OUT\""
uv_stub
run_add uv httpie --with
check "tool --with without a value: exit 3, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
uv_stub
run_add uv --with rich
check "tool: no package → usage, exit 2" 2 "$ADD_RC"
check "tool: no package → uv not run" 0 "$(stub_calls uv)"

# --with carried, = form, specs with versions and extras
uv_stub; printf '%s\n' '# h' 'httpie==3.2.4' 'rich==14.0.0' 'pygments==2.19.0' > "$SB/fx/req-3.txt"
uvsf req "$SB/fx/req-3.txt"; printf '%s\n' '1 httpie 3.2.4' '1 rich 14.0.0' '1 pygments 2.19.0' > "$SB/fx/spec-3"; osv "$SB/fx/spec-3"
run_add uv 'httpie[socks]>=3,<4' --with=rich~=14.0 --with 'Pygments!=2.0'
check "tool versions/extras/--with=: exit 0" 0 "$ADD_RC"
check "tool versions/extras/--with=: stdin" "$(printf 'httpie[socks]>=3,<4\nrich~=14.0\nPygments!=2.0')" "$(cat "$STUBS/uv.stdin")"
check "tool versions/extras/--with=: the no-build note names the tool only" "has \"\$(nobuild httpie)\" \"\$ADD_OUT\""
check "tool versions/extras/--with=: install argv" "tool install httpie[socks]>=3,<4 --with=rich~=14.0 --with Pygments!=2.0 --no-build" "$(argv_of 2)"

# --allow-unchecked on a refusal: the plain install, without --no-build
uv_stub
run_add --allow-unchecked uv httpie black
check "tool unchecked install: exit 0" 0 "$ADD_RC"
check "tool unchecked install: plain argv" "tool install httpie black" "$(argv_of 1)"
check "tool unchecked install: one uv call" 1 "$(stub_calls uv)"

# the no-build note: the tool's name folded; not for a --no-build the user typed,
# not for 'uv tool run', not for an unchecked install (it has no --no-build)
uv_stub; printf '%s\n' '# h' 'my-tool==1' > "$SB/fx/req-mt.txt"; uvsf req "$SB/fx/req-mt.txt"
printf '%s\n' '1 my-tool 1' > "$SB/fx/spec-mt"; osv "$SB/fx/spec-mt"
run_add uv 'My_Tool>=1'
check "tool no-build note: exit 0" 0 "$ADD_RC"
check "tool no-build note: the folded name" "has \"\$(nobuild my-tool)\" \"\$ADD_OUT\""
check "tool no-build note: shown once" 1 "$(printf '%s\n' "$ADD_OUT" | grep -c "$NOBUILD_ANY")"
uv_stub
run_add uv black --no-build
check "tool --no-build typed: refused, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
check "tool --no-build typed: no no-build note" "! has \"\$NOBUILD_ANY\" \"\$ADD_OUT\""
uv_stub
run_add uv tool run black
check "uv tool run: refused, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
check "uv tool run: no no-build note" "! has \"\$NOBUILD_ANY\" \"\$ADD_OUT\""
uv_stub
run_add --allow-unchecked uv tool run black
check "uv tool run, unchecked: no no-build note" "! has \"\$NOBUILD_ANY\" \"\$ADD_OUT\""

# a spec with brackets in a folder holding a file the bracket glob matches
# (W holds `ab`): carried as typed, never expanded
uv_stub; printf '%s\n' '# h' 'a==1' > "$SB/fx/req-a.txt"; uvsf req "$SB/fx/req-a.txt"
printf '%s\n' '1 a 1' > "$SB/fx/spec-a"; osv "$SB/fx/spec-a"
run_add uv 'a[b]' --with 'a[b]'
check "tool glob-like spec: exit 0" 0 "$ADD_RC"
check "tool glob-like spec: stdin as typed" "$(printf 'a[b]\na[b]')" "$(cat "$STUBS/uv.stdin")"
check "tool glob-like spec: install argv as typed" "tool install a[b] --with a[b] --no-build" "$(argv_of 2)"

# --- T3. hostile arguments ------------------------------------------------------------
uv_stub
run_add uv 'a b*'
check "hostile blank+star: exit 3, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
check "hostile blank+star: names the argument as typed" "has \"'a b*' \" \"\$ADD_OUT\""
uv_stub
run_add uv ''
check "hostile '': exit 3, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
check "hostile '': reason" "has \"'' \$NOTUND\" \"\$ADD_OUT\""
uv_stub
run_add uv httpie --
check "hostile --: exit 3, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
check "hostile --: reason" "has \"'--' \$NOTUND\" \"\$ADD_OUT\""
uv_stub
run_add uv "$(printf 'evil\nNOT CHECKED — fake')"
check "hostile newline: exit 3, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
check "hostile newline: the word is not printed" "! has 'fake' \"\$ADD_OUT\""
check "hostile newline: reason" "has 'an argument with a control character $NOTUND' \"\$ADD_OUT\""
uv_stub
run_add uv add requests "$(printf 'x\033[2Jy')"
check "hostile escape (project form): exit 3, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"

# --- T4. failures -----------------------------------------------------------------------
uv_stub; uvs rc 1; uvsf err "$SB/fx/err-nosolution"
run_add uv docopt
check "tool × failure: exit 3" 3 "$ADD_RC"
check "tool × failure: reason with the × line" "has 'uv could not resolve the tree (exit 1): × No solution found when resolving dependencies:' \"\$ADD_OUT\""
check "tool × failure: the hint" "has '  hint: Wheels are required for \`docopt\` because building from source is disabled' \"\$ADD_OUT\""
check "tool × failure: install not run" 1 "$(stub_calls uv)"
uv_stub; uvs rc 1; uvsf err "$SB/fx/err-errfirst"
run_add uv docopt
check "tool failure: an error: line comes first" "has 'uv could not resolve the tree (exit 1): error: the real error line' \"\$ADD_OUT\""
uv_stub; uvs rc 2; uvsf err "$SB/fx/err-because"
run_add uv docopt
check "tool failure: a Because line" "has 'uv could not resolve the tree (exit 2): Because a depends on b, no version works' \"\$ADD_OUT\""
uv_stub; uvs rc 1; printf '%s\n' 'first' 'the last line' '' > "$SB/fx/err-plain"; uvsf err "$SB/fx/err-plain"
run_add uv docopt
check "tool failure: else the last non-empty line" "has 'uv could not resolve the tree (exit 1): the last line' \"\$ADD_OUT\""
uv_stub; uvs rc 3
run_add uv docopt
check "tool rc 3: exit 3" 3 "$ADD_RC"
check "tool rc 3: could not resolve (exit 3)" "has 'uv could not resolve the tree (exit 3)' \"\$ADD_OUT\""
check "tool rc 3: not an internal reason" "! has 'internal' \"\$ADD_OUT\""

# --- T5. status checks: nothing written, a bare path, noise ------------------------------
uv_stub
run_add uv httpie
check "tool compile writes nothing: exit 3" 3 "$ADD_RC"
check "tool compile writes nothing: could not be read" "has \"\$UNREAD_TOOL\" \"\$ADD_OUT\""
check "tool compile writes nothing: no clean line" "! has 'checked and clean' \"\$ADD_OUT\""
uv_stub; uvsf req "$SB/fx/req-barepath.txt"; osv "$SB/fx/spec-httpie"
run_add uv httpie
check "tool bare path line (V3): exit 3" 3 "$ADD_RC"
check "tool bare path line (V3): could not be read" "has \"\$UNREAD_TOOL\" \"\$ADD_OUT\""
uv_stub; uvsf req "$SB/fx/noise.bin"; osv "$SB/fx/spec-httpie"
run_add uv httpie
check "tool binary noise: exit 3, could not be read" "3 1" "$ADD_RC $(has "$UNREAD_TOOL" "$ADD_OUT" && echo 1)"
uv_stub; uvsf req "$SB/fx/req-marker.txt"; osv "$SB/fx/spec-httpie"
run_add uv httpie
check "tool a line with a marker: exit 3, could not be read" "3 1" "$ADD_RC $(has "$UNREAD_TOOL" "$ADD_OUT" && echo 1)"

# --- T6. required names and the minimum ----------------------------------------------------
uv_stub; uvsf req "$SB/fx/req-foobar.txt"; osv "$SB/fx/spec-foobar"
run_add uv Foo_Bar
check "tool folded name: exit 0" 0 "$ADD_RC"
fn_uv "$W" Foo_Bar; fn_load; . "$SB/fn.vars.sh"
check "tool folded name: handed to the gate as foo-bar" "foo-bar" "${TREE_NAMES[*]-}"
check "tool: fold is pep503, no baseline, no PROJ_MODE" "pep503 || unset" "${TREE_FOLD-} ${TREE_BASE[*]-}|${TREE_BASE_SUM[*]-}| $(grep -q '^unset PROJ_MODE' "$SB/fn.vars" && echo unset)"
uv_stub; uvsf req "$SB/fx/req-httpie.txt"; osv "$SB/fx/spec-httpie-norich"
run_add uv httpie --with rich
check "tool: a --with name is required" "3 1" "$ADD_RC $(has "did not see 'rich'" "$ADD_OUT" && echo 1)"
uv_stub; uvsf req "$SB/fx/req-httpie.txt"; osv "$SB/fx/spec-httpie-short"
run_add uv httpie --with rich
check "tool minimum: 5 listed of 6 lines → not checked" "3 1" "$ADD_RC $(has 'read fewer packages than were resolved (5 of 6)' "$ADD_OUT" && echo 1)"

# --- T7. time limit ----------------------------------------------------------------------------
uv_stub; uvs slow 1; uvsf req "$SB/fx/req-httpie.txt"; osv "$SB/fx/spec-httpie"
HIVEGUARD_ADD_TIMEOUT=1 run_add uv httpie
check "tool time limit: exit 3" 3 "$ADD_RC"
check "tool time limit: reason" "has 'resolving took longer than 1s' \"\$ADD_OUT\""
check "tool time limit: the process is gone" "! pgrep -f hguvslowmark >/dev/null"

# --- T8. the first word pip or tool ------------------------------------------------------------
for w in pip tool; do
  uv_stub
  run_add uv "$w" install httpie
  check "uv $w: exit 3, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
  check "uv $w: not covered" "has \"'uv $w' is not covered — a tool: hiveguard add uv <package>; a project dependency: hiveguard add uv add <package>\" \"\$ADD_OUT\""
  uv_stub
  run_add --allow-unchecked uv "$w" install httpie
  check "uv $w --allow-unchecked: does not apply, nothing run" "3 0" "$ADD_RC $(stub_calls uv)"
  check "uv $w --allow-unchecked: message" "has '--allow-unchecked does not apply' \"\$ADD_OUT\""
done

# --- T9. uv not installed (function level: a real uv may sit in /opt/homebrew/bin) -------------
stub_reset uv
fn_uv "$W" httpie; fn_load; . "$SB/fn.vars.sh"
check "uv missing (tool): resolve 1, reason" "1 uv is not installed" "$FN_RRC $UNCHECKED_REASON"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "uv missing (project): resolve 1, reason" "1 uv is not installed" "$FN_RRC $UNCHECKED_REASON"

# --- return codes: whatever uv exits with, the resolver answers 1 (never 2, never 3) ---------
for c in 2 3; do
  uv_stub; uvs rc "$c"; printf '%s\n' 'error: stub refusal' > "$STUBS/uvs/err"
  fn_uv "$W" httpie; fn_load; . "$SB/fn.vars.sh"
  check "return code (tool, uv exit $c): resolve 1" "1" "$FN_RRC"
  uv_stub; uvs rc "$c"; printf '%s\n' 'error: stub refusal' > "$STUBS/uvs/err"
  fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
  check "return code (project, uv exit $c): resolve 1" "1" "$FN_RRC"
done

########################################################################################
# PROJECT FORM
########################################################################################

# --- P1. clean, inside a project ----------------------------------------------------------
cd "$P1" || exit 1
snapshot_tree "$P1" "$SB/p1.before"
uv_stub; uvsf lock "$AFTER"; osv "$SB/fx/spec-after"
run_add uv add requests
check "project clean: exit 0" 0 "$ADD_RC"
check "project clean: checked and clean" "has 'checked and clean' \"\$ADD_OUT\""
check "project clean: where line with ~" "has 'resolved by uv in a throwaway copy of this project (~/proj/p1) — your project was not touched' \"\$ADD_OUT\""
check "project clean: no 'no lockfile' line" "! has 'this project has no uv.lock' \"\$ADD_OUT\""
check "project clean: uv argv" "add requests --no-sync --no-build" "$(argv_of 1)"
P1TMP="$(cat "$STUBS/uv.tmp" 2>/dev/null)"
check "project clean: uv ran in the copy" "$P1TMP/uv/proj" "$(cat "$STUBS/uv.cwd.1" 2>/dev/null || grep '^PWD=' "$STUBS/uv.env.resolve" | sed 's/^PWD=//')"
check "project clean: UV_PROJECT_ENVIRONMENT under \$TMP/uv/" "UV_PROJECT_ENVIRONMENT=$P1TMP/uv/env" "$(grep '^UV_PROJECT_ENVIRONMENT=' "$STUBS/uv.env.resolve")"
check "project clean: the copy holds the uv row only" "./.python-version ./pyproject.toml ./uv.lock ./uv.toml " "$(cat "$STUBS/uv.copylist")"
check "project clean: install argv, held by the checked tree (D§16.1 b)" "add requests --no-build --constraints $P1TMP/uv/constraints.txt" "$(argv_of 2)"
check "project clean: the constraints file = every registry package of the checked tree, exact" \
  "$(printf '%s\n' certifi==2026.11.20 charset-normalizer==3.5.3 idna==2.10 requests==2.34.2 urllib3==2.8.0)" "$(cat "$STUBS/uv.constraints" 2>/dev/null)"
check "project clean: the project itself is not constrained" "! grep -q u1proj \"\$STUBS/uv.constraints\""
check "project clean: → installing line names the constraints" "has \"→ installing: uv add requests --no-build --constraints \$P1TMP/uv/constraints.txt\" \"\$ADD_OUT\""
check "project clean: install in the user's folder" "$P1" "$(cat "$STUBS/uv.cwd")"
check "project install env: no UV_PROJECT_ENVIRONMENT" "! grep -q '^UV_PROJECT_ENVIRONMENT=' \"\$STUBS/uv.env\""
check "project install env: PATH holds no temp folder" "! grep '^PATH=' \"\$STUBS/uv.env\" | grep -q 'hiveguard-add\.'"
check "project install env: the temp folder is kept while the install runs (it holds the constraints)" yes "$(cat "$STUBS/uv.tmpexists" 2>/dev/null)"
check "project install env: the temp folder is gone after the run" "[ -n \"\$P1TMP\" ] && [ ! -e \"\$P1TMP\" ]"
check "project clean: the scanner got the copy's lockfile and the baseline" "$P1TMP/uv/proj/uv.lock $P1TMP/uv/before/uv.lock" "$(tr '\n' ' ' < "$STUBS/osv.L" | sed 's/ $//')"
assert_tree_unchanged "$P1" "$SB/p1.before"
FN_ORIG="$P1/uv.lock"; export FN_ORIG
uv_stub; uvsf lock "$AFTER"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "project fn: plan 0, resolve 0" "0 0" "$FN_PRC $FN_RRC"
check "project fn: uv's cwd = PROJ_COPY_CWD" "${PROJ_COPY_CWD-}" "${FN_CWD-}"
check "project fn: lock = PROJ_NEW_LOCK" "${PROJ_NEW_LOCK-}" "${TREE_LOCKS[*]-}"
check "project fn: minimum = 5 registry blocks" 5 "${TREE_MIN[*]-}"
check "project fn: baseline = the project's lockfile, by checksum" "yes $PROJ_BASE" "$FN_BASECMP ${TREE_BASE[*]-}"
check "project fn: baseline checksum" "$(shasum -a 256 < "$P1/uv.lock" | cut -c1-64)" "${TREE_BASE_SUM[*]-}"
check "project fn: PROJ_MODE project" project "${PROJ_MODE-}"
unset FN_ORIG

# minimum from the fixture: 4 listed of 5 registry blocks → not checked
uv_stub; uvsf lock "$AFTER"; osv "$SB/fx/spec-after-short"
run_add uv add requests
check "project minimum: 4 listed of 5 → not checked" "3 1" "$ADD_RC $(has 'read fewer packages than were resolved (4 of 5)' "$ADD_OUT" && echo 1)"

# --- P2. several packages, extras, versions, flags -------------------------------------------
uv_stub; uvsf lock "$AFTER"
printf '%s\n' '1 foo-bar 1.0' '1 requests 2.34.2' '1 certifi 1' '1 idna 2.10' '1 urllib3 2' '1 charset-normalizer 3' > "$SB/fx/spec-p2"
osv "$SB/fx/spec-p2"
run_add uv add 'Foo_Bar[extra,other]>=1' requests==2.34.2 --dev --group g --optional=o --package p --index https://pypi.example/simple
check "project flags: exit 0" 0 "$ADD_RC"
check "project flags: uv argv = specs, flags, then the two switches" \
  "add Foo_Bar[extra,other]>=1 requests==2.34.2 --dev --group g --optional=o --package p --index https://pypi.example/simple --no-sync --no-build" "$(argv_of 1)"
check "project flags: label" "has 'checking Foo_Bar[extra,other]>=1, requests==2.34.2 (uv)' \"\$ADD_OUT\""
check "project flags: install argv as typed + --no-build + the constraints" \
  "add Foo_Bar[extra,other]>=1 requests==2.34.2 --dev --group g --optional=o --package p --index https://pypi.example/simple --no-build --constraints $(cat "$STUBS/uv.tmp" 2>/dev/null)/uv/constraints.txt" "$(argv_of 2)"
uv_stub; uvsf lock "$AFTER"
fn_uv "$P1" add 'Foo_Bar[extra]>=1' Requests; fn_load; . "$SB/fn.vars.sh"
check "project fn: required names folded, without extras and version" "foo-bar requests" "${TREE_NAMES[*]-}"
uv_stub; uvsf lock "$AFTER"
printf '%s\n' '1 requests 2.34.2' '1 certifi 1' '1 idna 2.10' '1 urllib3 2' '1 charset-normalizer 3' > "$SB/fx/spec-nofoo"
osv "$SB/fx/spec-nofoo"
run_add uv add 'Foo_Bar[extra]>=1' requests
check "project: a named package missing from the scan → not checked" "3 1" "$ADD_RC $(has "did not see 'foo-bar'" "$ADD_OUT" && echo 1)"

# glob-like spec and flag value, in a project folder holding `ab` (a blank in --index is refused: R3)
PG="$HOME/proj/pg"; mkdir -p "$PG/.git"; pyproj "$PG"; cp "$BEFORE" "$PG/uv.lock"; : > "$PG/ab"
cd "$PG" || exit 1
uv_stub; uvsf lock "$AFTER"
{ cat "$SB/fx/spec-after"; printf '%s\n' '1 a 1'; } > "$SB/fx/spec-pg"; osv "$SB/fx/spec-pg"
run_add uv add 'a[b]' --index 'https://x.example/[ab]'
check "project glob-like spec: exit 0" 0 "$ADD_RC"
check "project glob-like spec: uv argv as typed" "$(printf 'add\na[b]\n--index\nhttps://x.example/[ab]\n--no-sync\n--no-build')" "$(cat "$STUBS/uv.argv.1")"
check "project glob-like spec: install argv as typed" "$(printf 'add\na[b]\n--index\nhttps://x.example/[ab]\n--no-build\n--constraints\n%s/uv/constraints.txt' "$(cat "$STUBS/uv.tmp" 2>/dev/null)")" "$(cat "$STUBS/uv.argv.2" 2>/dev/null)"
cd "$P1" || exit 1

# the builder: every flag combination ends in --no-sync --no-build
bad=""
for m in 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31; do
  args=(add requests)
  [ $((m & 1)) = 0 ] || args+=(--dev)
  [ $((m & 2)) = 0 ] || args+=(--group g)
  [ $((m & 4)) = 0 ] || args+=(--optional=o)
  [ $((m & 8)) = 0 ] || args+=(--package p)
  [ $((m & 16)) = 0 ] || args+=(--index https://x.example/simple)
  uv_stub; uvsf lock "$AFTER"
  fn_uv "$P1" "${args[@]}"
  last="$(tail -n 2 "$STUBS/uv.argv.1" 2>/dev/null | tr '\n' ' ')"
  [ "$last" = "--no-sync --no-build " ] && [ "$(head -n 1 "$STUBS/uv.argv.1")" = add ] || bad="$bad $m"
done
check "project builder: --no-sync --no-build end every resolution argv (32 combinations)" "" "$bad"

# refusals: flags and specs
for args in "add x --frozen" "add --script s.py x" "add -r reqs.txt" "add --editable x" "add x --no-sync" "add x --raw-sources" \
            "add x --constraints c.txt" "add x --constraint c.txt" "add x -c c.txt" "add x --constraints=c.txt"; do
  uv_stub
  # shellcheck disable=SC2086
  run_add uv $args
  check "project '$args': exit 3, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
  check "project '$args': not understood" "has \"\$NOTUND\" \"\$ADD_OUT\""
done
for a in ./local ../pkg /abs git+https://example.com/x 'x@https://example.com/x.whl' '~/x'; do
  uv_stub
  run_add uv add "$a"
  check "project spec '$a': not a registry package, uv not run" "3 0 1" "$ADD_RC $(stub_calls uv) $(has "'$a' $NOTREG" "$ADD_OUT" && echo 1)"
done
uv_stub
run_add uv add requests @ https://example.com/r.whl
check "project 'name @ url': not a registry package, uv not run" "3 0 1" "$ADD_RC $(stub_calls uv) $(has "'@' $NOTREG" "$ADD_OUT" && echo 1)"
uv_stub
run_add uv add 'a b*'
check "project hostile blank+star: named as typed, uv not run" "3 0 1" "$ADD_RC $(stub_calls uv) $(has "'a b*' " "$ADD_OUT" && echo 1)"
uv_stub
run_add uv add requests --group
check "project --group without a value: exit 3, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
uv_stub
run_add uv add --dev
check "project: no package → usage, exit 2, uv not run" "2 0" "$ADD_RC $(stub_calls uv)"
uv_stub
run_add --allow-unchecked uv add x --frozen
check "project unchecked install: plain argv, no --no-build" "0 add x --frozen" "$ADD_RC $(argv_of 1)"

# --- P3. failures ----------------------------------------------------------------------------
uv_stub; uvs rc 1
printf '%s\n' '  × Failed to build `u1proj @ file:///x`' '  ├─▶ The build backend returned an error' '  ╰─▶ Call to `setuptools.build_meta.get_requires_for_build_editable` failed (exit status: 1)' 'hint: something from uv' > "$SB/fx/err-backend"
uvsf err "$SB/fx/err-backend"
run_add uv add requests
check "project build backend: exit 3" 3 "$ADD_RC"
check "project build backend: ordinary reason" "has 'uv could not resolve the tree (exit 1): × Failed to build \`u1proj @ file:///x\`' \"\$ADD_OUT\""
check "project build backend: the build hint" "has \"  \$BUILDH\" \"\$ADD_OUT\""
for e in 'error: No `project` table found in: `/x/pyproject.toml`' 'error: Building source distributions for `member` is disabled' 'error: Workspace member `/x/m` is missing a `pyproject.toml` (matches: `m`)'; do
  uv_stub; uvs rc 2; printf '%s\n' "$e" > "$SB/fx/err-one"; uvsf err "$SB/fx/err-one"
  run_add uv add requests
  check "project uv refusal '${e:0:30}…': ordinary reason with the line" "3 1" "$ADD_RC $(has "uv could not resolve the tree (exit 2): $e" "$ADD_OUT" && echo 1)"
done
uv_stub; uvs rc 3
run_add uv add requests
check "project rc 3: could not resolve (exit 3)" "3 1" "$ADD_RC $(has 'uv could not resolve the tree (exit 3)' "$ADD_OUT" && echo 1)"
uv_stub; uvs slow 1; uvsf lock "$AFTER"; osv "$SB/fx/spec-after"
HIVEGUARD_ADD_TIMEOUT=1 run_add uv add requests
check "project time limit: exit 3, reason" "3 1" "$ADD_RC $(has 'resolving took longer than 1s' "$ADD_OUT" && echo 1)"
check "project time limit: the process is gone" "! pgrep -f hguvslowmark >/dev/null"
assert_tree_unchanged "$P1" "$SB/p1.before"

# status checks: binary noise as uv.lock (uv writing nothing: P6)
uv_stub; uvsf lock "$SB/fx/noise.bin"; osv "$SB/fx/spec-after"
run_add uv add requests
check "project binary noise lockfile: exit 3" 3 "$ADD_RC"
check "project binary noise lockfile: could not be read" "has \"the uv.lock written by 'uv add' could not be read\" \"\$ADD_OUT\""
printf '%s\n' 'version = 1' '[[package]]' 'name = "x"' 'version = "1"' > "$SB/fx/nosource.lock"
uv_stub; uvsf lock "$SB/fx/nosource.lock"; osv "$SB/fx/spec-after"
run_add uv add requests
check "project a block without a source: could not be read" "3 1" "$ADD_RC $(has "the uv.lock written by 'uv add' could not be read" "$ADD_OUT" && echo 1)"

# --- P4. the named package already in the project, at another version -------------------------
uv_stub; uvsf lock "$SB/fx/after-idna3.lock.toml"
mk "$SB/fx/spec-idna3" <<'EOF'
1 certifi 2026.1.4
1 charset-normalizer 3.4.4
1 idna 3.20 GHSA-idna-new 9.8
1 requests 2.34.2
1 urllib3 2.8.0
1 u1proj 0.1.0
2 idna 2.10
2 u1proj 0.1.0
EOF
osv "$SB/fx/spec-idna3" 1
run_add uv add 'idna>=3'
check "named package moved, finding on the new version: blocked (counted)" 1 "$ADD_RC"
check "named package moved: not in the dim line" "! has 'already in your project' \"\$ADD_OUT\""
# a finding only on a package the project already had → clean plus the dim line
uv_stub; uvsf lock "$AFTER"
sed 's/^1 idna 2.10$/1 idna 2.10 GHSA-idna-old 9.8/' "$SB/fx/spec-after" > "$SB/fx/spec-old"
osv "$SB/fx/spec-old" 1
run_add uv add requests
check "finding only on what the project had: exit 0, clean" "0 1" "$ADD_RC $(has 'checked and clean' "$ADD_OUT" && echo 1)"
check "finding only on what the project had: the dim line" "has 'already in your project and unchanged by this add: 1 packages' \"\$ADD_OUT\""
uv_stub; uvsf lock "$AFTER"
sed 's/^1 urllib3 2.8.0$/1 urllib3 2.8.0 GHSA-u3 7.5/' "$SB/fx/spec-old" > "$SB/fx/spec-both"
osv "$SB/fx/spec-both" 1
run_add uv add requests
check "finding on new and old: findings name the new one, dim line 1" "0 1 1" "$ADD_RC $(has 'findings: 1 known vulnerabilities in 1 packages' "$ADD_OUT" && echo 1) $(has 'already in your project and unchanged by this add: 1 packages' "$ADD_OUT" && echo 1)"
# the named package at the same version, with a finding: counted
uv_stub; uvsf lock "$AFTER"; osv "$SB/fx/spec-old" 1
run_add uv add idna
check "named package unchanged with a finding: counted, blocked" 1 "$ADD_RC"
check "named package unchanged: not in the dim line" "! has 'already in your project' \"\$ADD_OUT\""

# --- P5. no change; manifest only -----------------------------------------------------------
P5="$HOME/proj/p5"; mkdir -p "$P5/.git"; pyproj "$P5"; cp "$AFTER" "$P5/uv.lock"
cd "$P5" || exit 1
uv_stub; osv "$SB/fx/spec-after"
run_add uv add requests
check "no change: exit 0" 0 "$ADD_RC"
check "no change: the note" "has 'this add changes nothing: requests already in uv.lock; checked as the lockfile has it' \"\$ADD_OUT\""
uv_stub; uvs manifest 1; osv "$SB/fx/spec-after"
run_add uv add requests
check "manifest only: exit 3" 3 "$ADD_RC"
check "manifest only: reason" "has 'uv changed pyproject.toml and wrote no lockfile; the check cannot tell what this add would install' \"\$ADD_OUT\""
check "manifest only: scanner not called" 0 "$(stub_calls osv-scanner)"

# --- P6. a project without uv.lock ----------------------------------------------------------
P6="$HOME/proj/p6"; mkdir -p "$P6/.git"; pyproj "$P6"
cd "$P6" || exit 1
uv_stub; uvsf lock "$AFTER"; grep -v '^2 ' "$SB/fx/spec-after" > "$SB/fx/spec-nobase"; osv "$SB/fx/spec-nobase"
run_add uv add requests
check "no lockfile: exit 0" 0 "$ADD_RC"
check "no lockfile: the line" "has 'this project has no uv.lock: every package in the tree counts' \"\$ADD_OUT\""
check "no lockfile: no uv.lock appeared in the project" "[ ! -e \"$P6/uv.lock\" ]"
uv_stub; osv "$SB/fx/spec-nobase"
run_add uv add requests
check "uv exits 0 and writes nothing: exit 3, never clean" "3 0" "$ADD_RC $(has 'checked and clean' "$ADD_OUT" && echo 1 || echo 0)"
check "uv writes nothing: the did-not-change reason" "has 'uv reported success but did not change a lockfile; there is no tree from this add to check' \"\$ADD_OUT\""
check "uv writes nothing: the hint" "has 'if everything you named is already in the project there is nothing to add' \"\$ADD_OUT\""
check "uv writes nothing: scanner not called, install not run" "0 1" "$(stub_calls osv-scanner) $(stub_calls uv)"

# --- P7. nested layout (T11 test 20) ---------------------------------------------------------
R="$HOME/proj/repo"; mkdir -p "$R/.git" "$R/frontend"
printf '%s\n' '[tool.ruff]' 'line-length = 100' > "$R/pyproject.toml"
printf 'root lock\n' > "$R/uv.lock"
pyproj "$R/frontend"; cp "$BEFORE" "$R/frontend/uv.lock"; printf '3.13\n' > "$R/frontend/.python-version"
cd "$R/frontend" || exit 1
uv_stub; uvsf lock "$AFTER"; osv "$SB/fx/spec-old" 1
run_add uv add requests
check "nested: exit 0, clean" "0 1" "$ADD_RC $(has 'checked and clean' "$ADD_OUT" && echo 1)"
check "nested: where line names the nested folder" "has '(~/proj/repo/frontend) — your project was not touched' \"\$ADD_OUT\""
check "nested: baseline from the nested lockfile (old finding → dim line)" "has 'already in your project and unchanged by this add: 1 packages' \"\$ADD_OUT\""
FN_ORIG="$R/frontend/uv.lock"; export FN_ORIG
uv_stub; uvsf lock "$AFTER"
fn_uv "$R/frontend" add requests; fn_load; . "$SB/fn.vars.sh"
check "nested fn: baseline = the nested lockfile's bytes" yes "${FN_BASECMP-}"
unset FN_ORIG
uv_stub; uvsf lock "$AFTER"; uvs lockpath ../uv.lock; osv "$SB/fx/spec-after"
run_add uv add requests
check "nested, root lockfile changed: exit 3" 3 "$ADD_RC"
check "nested, root lockfile changed: reason" "has \"uv wrote its lockfile to uv.lock, not where this folder's project keeps it\" \"\$ADD_OUT\""
check "nested, root lockfile changed: scanner not called" 0 "$(stub_calls osv-scanner)"

# --- P8. a workspace member: the root lockfile --------------------------------------------------
WS="$HOME/proj/ws"; mkdir -p "$WS/.git" "$WS/member"
printf '%s\n' '[project]' 'name = "wsroot"' 'version = "0.1.0"' 'dependencies = ["idna<3"]' '' '[tool.uv.workspace]' 'members = ["member"]' > "$WS/pyproject.toml"
cp "$BEFORE" "$WS/uv.lock"
printf '%s\n' '[project]' 'name = "wsmember"' 'version = "0.1.0"' 'dependencies = ["certifi"]' > "$WS/member/pyproject.toml"
cd "$WS/member" || exit 1
mk "$SB/fx/spec-ws" <<'EOF'
1 certifi 2026.1.4
1 charset-normalizer 3.4.4
1 idna 2.10
1 requests 2.34.2
1 urllib3 2.8.0
1 wsmember 0.1.0
1 wsroot 0.1.0
2 idna 2.10
EOF
uv_stub; uvsf lock "$WSLOCK"; uvs lockpath ../uv.lock; osv "$SB/fx/spec-ws"
run_add uv add requests
check "workspace member: exit 0 (7 listed ≥ 5)" 0 "$ADD_RC"
check "workspace member: where line names the root" "has '(~/proj/ws) — your project was not touched' \"\$ADD_OUT\""
check "workspace member: uv ran in the member folder of the copy" "has '/uv/proj/member' \"\$(cat \"\$STUBS/uv.argv.1\" >/dev/null; grep '^PWD=' \"\$STUBS/uv.env.resolve\")\""
uv_stub; uvsf lock "$WSLOCK"; uvs lockpath ../uv.lock
fn_uv "$WS/member" add requests; fn_load; . "$SB/fn.vars.sh"
check "workspace fn: minimum 5 (7 blocks, 5 registry)" 5 "${TREE_MIN[*]-}"

# --- P9. prepare stops: dynamic metadata, the escaped key ---------------------------------------
P9="$HOME/proj/p9"; mkdir -p "$P9/.git"; pyproj "$P9" 'dynamic = ["version"]'; cp "$BEFORE" "$P9/uv.lock"
cd "$P9" || exit 1
uv_stub
run_add uv add requests
check "dynamic: exit 3, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
check "dynamic: the D§4.1 reason" "has \"uv would have to run the project's build to resolve it\" \"\$ADD_OUT\""
check "dynamic: the hint" "has 'the check does not run build code. To look at the project as it is: hiveguard scan' \"\$ADD_OUT\""

# --- P10. outside a project -------------------------------------------------------------------
cd "$W" || exit 1
uv_stub
run_add uv add requests
check "outside a project: exit 3, uv not run" "3 0" "$ADD_RC $(stub_calls uv)"
check "outside a project: reason" "has \"\$NOPROJ\" \"\$ADD_OUT\""
check "outside a project: hint" "has \"  \$NOPROJH\" \"\$ADD_OUT\""
fn_uv "$W" add requests; fn_load; . "$SB/fn.vars.sh"
check "outside fn: the resolver's own reason, not the empty-project helper's" "1 $NOPROJ" "$FN_RRC $UNCHECKED_REASON"
check "outside fn: no lockfile handed on" "" "${TREE_LOCKS[*]-}"

# --- P11. a uv.toml above the project: the copy sits deeper, the env stays under $TMP/uv/ ----
UP="$HOME/proj/up"; mkdir -p "$UP/inner/.git"
printf '%s\n' '[pip]' 'only-binary = [":all:"]' > "$UP/uv.toml"
pyproj "$UP/inner"; cp "$BEFORE" "$UP/inner/uv.lock"
uv_stub; uvsf lock "$AFTER"
fn_uv "$UP/inner" add requests; fn_load; . "$SB/fn.vars.sh"
check "uv.toml above: resolve 0" 0 "${FN_RRC-}"
check "uv.toml above: uv's cwd = PROJ_COPY_CWD" "${PROJ_COPY_CWD-}" "${FN_CWD-}"
check "uv.toml above: the copy is not at \$TMP/uv/proj" "[ \"\$PROJ_COPY_CWD\" != \"\$FN_TMP/uv/proj\" ]"
check "uv.toml above: UV_PROJECT_ENVIRONMENT = \$TMP/uv/env" "UV_PROJECT_ENVIRONMENT=$FN_TMP/uv/env" "$(grep '^UV_PROJECT_ENVIRONMENT=' "$STUBS/uv.env.resolve")"
cd "$W" || exit 1

# --- P12. the install held to the checked versions (D§16.1 b, 2026-12-03) --------------------------
cd "$P1" || exit 1
uv_stub; uvsf lock "$WSLOCK"; uvs lockpath ../uv.lock
fn_uv "$WS/member" add requests; fn_load; . "$SB/fn.vars.sh"
check "P12 workspace: install argv ends with the constraints" "uv add requests --no-build --constraints $FN_TMP/uv/constraints.txt" "${INSTALL_ARGV[*]-}"
check "P12 workspace: members and the root are not constrained, registry packages are" \
  "$(printf '%s\n' certifi==2026.11.20 charset-normalizer==3.5.3 idna==2.10 requests==2.34.2 urllib3==2.8.0)" "$(cat "$FN_TMP/uv/constraints.txt" 2>/dev/null)"
check "P12 workspace: the held note, not the re-resolution note" "$NOTE_HELD" "${TREE_NOTES[*]-}"
uv_stub; lockx "$AFTER" 'Foo.Bar' '{ registry = "https://pypi.org/simple" }'; uvsf lock "$SB/fx/lockx.toml"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "P12 name folded in the constraints" "0 1" "$FN_RRC $(grep -c -x 'foo-bar==1.0' "$FN_TMP/uv/constraints.txt" 2>/dev/null)"
# two versions of one package without resolution-markers (no range to pass on): not held, the note stays
uv_stub; lockx "$AFTER" idna '{ registry = "https://pypi.org/simple" }'; uvsf lock "$SB/fx/lockx.toml"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "P12 two versions: resolve 0" 0 "$FN_RRC"
check "P12 two versions: install argv without constraints" "uv add requests --no-build" "${INSTALL_ARGV[*]-}"
check "P12 two versions: no constraints file" "[ ! -e \"\$FN_TMP/uv/constraints.txt\" ]"
# bash 3.2's declare -p writes a quote inside an array element as '\'' and fn_load keeps it: undo that
fn_notes() { printf '%s' "${TREE_NOTES[*]-}" | sed "s/'\\\\''/'/g"; }
check "P12 two versions: the not-held and re-resolution notes" "$(notheld idna) $NOTE_AGAIN" "$(fn_notes)"
# a forked lock (a wide requires-python): each version held with the range uv.lock gives it.
# lockf base markers-of-idna-2.10 markers-of-idna-1.0 → $SB/fx/lockf.toml; a marker argument is
# the raw text of the array's lines ("-" = no resolution-markers line on that block)
lockf() {
  LC_ALL=C awk -v m="$2" '
    { print }
    $0 == "version = \"2.10\"" && m != "-" { print "resolution-markers = ["; n = split(m, a, "\n"); for (i = 1; i <= n; i++) print a[i]; print "]" }
  ' "$1" > "$SB/fx/lockf.toml"
  { printf '\n[[package]]\nname = "idna"\nversion = "1.0"\nsource = { registry = "https://pypi.org/simple" }\n'
    [ "$3" = - ] || printf 'resolution-markers = [\n%s\n]\n' "$3"
    printf 'sdist = { url = "https://x.example/idna-1.0.tar.gz" }\n'
  } >> "$SB/fx/lockf.toml"
}
GE310="    \"python_full_version >= '3.10'\","
LT310="    \"python_full_version < '3.10'\","
uv_stub; lockf "$AFTER" "$GE310" "$LT310"; uvsf lock "$SB/fx/lockf.toml"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "P12 forked: resolve 0, install argv held" "0 uv add requests --no-build --constraints $FN_TMP/uv/constraints.txt" "$FN_RRC ${INSTALL_ARGV[*]-}"
check "P12 forked: each version with its marker, the rest plain, in lock order" \
  "$(printf '%s\n' certifi==2026.11.20 charset-normalizer==3.5.3 "idna==2.10 ; python_full_version >= '3.10'" requests==2.34.2 urllib3==2.8.0 "idna==1.0 ; python_full_version < '3.10'")" \
  "$(cat "$FN_TMP/uv/constraints.txt" 2>/dev/null)"
check "P12 forked: the per-range held note only" "$NOTE_HELD_FORK" "${TREE_NOTES[*]-}"
# several markers on one entry: joined by or, each in parentheses
uv_stub; lockf "$AFTER" "$GE310" "$(printf '%s\n%s' "    \"python_full_version < '3.10' and sys_platform == 'win32'\"," "    \"python_full_version < '3.10' and sys_platform != 'win32'\",")"; uvsf lock "$SB/fx/lockf.toml"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "P12 forked, two markers: joined by or" \
  "idna==1.0 ; (python_full_version < '3.10' and sys_platform == 'win32') or (python_full_version < '3.10' and sys_platform != 'win32')" \
  "$(tail -n 1 "$FN_TMP/uv/constraints.txt" 2>/dev/null)"
check "P12 forked, two markers: 6 lines" 6 "$(wc -l < "$FN_TMP/uv/constraints.txt" 2>/dev/null | tr -d ' ')"
# fail closed: one forked entry without a marker, or a marker the check will not pass on
for mk1 in - "    \"\"," "    \"python_full_version < '3.10' --index-url https://evil.example/simple\"," \
    "    \"python_full_version < '3.10' -i https://evil.example\"," "    \"python_full_version < '\`id\`'\"," \
    "    \"python_full_version < '\$(id)'\"," "    \"python_full_version < '3.10'\\\\nevil==1\"," \
    "    \"python_full_version < '3.10' # c\"," "    \"python_full_version < '3.10' ; x\"," \
    "    \"python_full_version < \\\"3.10\\\"\"," "    \"python_full_version < '3.10'\", \"x\"," \
    "    'python_full_version < \"3.10\"'," "  \"python_full_version < '3.10'\"," \
    "$(printf '%s\n%s' "$LT310" 'evil==1')"; do
  uv_stub; lockf "$AFTER" "$GE310" "$mk1"; uvsf lock "$SB/fx/lockf.toml"
  fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
  check "P12 forked, marker [$mk1]: not held, no constraints file, the fallback notes" \
    "0 uv add requests --no-build no $(notheld idna) $NOTE_AGAIN" \
    "$FN_RRC ${INSTALL_ARGV[*]-} $([ -e "$FN_TMP/uv/constraints.txt" ] && echo yes || echo no) $(fn_notes)"
done
# the resolution-markers line in one-line form is not read: fallback
uv_stub; lockf "$AFTER" "$GE310" "$LT310"; sed "s/^resolution-markers = \\[\$/resolution-markers = [ \"python_full_version < '3.10'\" ]/" "$SB/fx/lockf.toml" > "$SB/fx/lockf1.toml"; uvsf lock "$SB/fx/lockf1.toml"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "P12 forked, one-line markers array: not held" "uv add requests --no-build" "${INSTALL_ARGV[*]-}"
# markers on a package with one version only: a plain pin, byte for byte as before
uv_stub; LC_ALL=C awk '{ print } $0 == "version = \"2.10\"" { print "resolution-markers = ["; print "    \"python_full_version >= '"'"'3.10'"'"'\","; print "]" }' "$AFTER" > "$SB/fx/lock1m.toml"; uvsf lock "$SB/fx/lock1m.toml"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "P12 one version with markers: the plain pins" \
  "$(printf '%s\n' certifi==2026.11.20 charset-normalizer==3.5.3 idna==2.10 requests==2.34.2 urllib3==2.8.0)" "$(cat "$FN_TMP/uv/constraints.txt" 2>/dev/null)"
check "P12 one version with markers: the plain held note" "$NOTE_HELD" "${TREE_NOTES[*]-}"
# forked + the user's UV_CONSTRAINT: both apply
export UV_CONSTRAINT="/abs/u1.txt"
uv_stub; lockf "$AFTER" "$GE310" "$LT310"; uvsf lock "$SB/fx/lockf.toml"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
unset UV_CONSTRAINT
check "P12 forked + UV_CONSTRAINT: both apply" "uv add requests --no-build --constraints /abs/u1.txt --constraints $FN_TMP/uv/constraints.txt" "${INSTALL_ARGV[*]-}"
check "P12 forked + UV_CONSTRAINT: the notes" "$NOTE_HELD_FORK $NOTE_UVC" "${TREE_NOTES[*]-}"
# forked, full run: the per-range note printed, the not-held line absent
uv_stub; uvsf lock "$SB/fx/lockf.toml"; { cat "$SB/fx/spec-after"; printf '%s\n' '1 idna 1.0'; } > "$SB/fx/spec-2idna"; osv "$SB/fx/spec-2idna"
run_add uv add requests
check "P12 forked, full run: exit 0, held install" "0 add requests --no-build --constraints $(cat "$STUBS/uv.tmp" 2>/dev/null)/uv/constraints.txt" "$ADD_RC $(argv_of 2)"
check "P12 forked, full run: the per-range note" "has \"\$NOTE_HELD_FORK\" \"\$ADD_OUT\""
check "P12 forked, full run: no not-held line" "! has 'the install is not held' \"\$ADD_OUT\""
check "P12 forked, full run: the file uv got carries the markers" "has \"idna==1.0 ; python_full_version < '3.10'\" \"\$(cat \"\$STUBS/uv.constraints\" 2>/dev/null)\""
uv_stub; uvsf lock "$SB/fx/lockx.toml"; { cat "$SB/fx/spec-after"; printf '%s\n' '1 idna 1.0'; } > "$SB/fx/spec-2idna"; osv "$SB/fx/spec-2idna"
run_add uv add requests
check "P12 two versions, full run: exit 0, plain install" "0 add requests --no-build" "$ADD_RC $(argv_of 2)"
check "P12 two versions, full run: the not-held line" "has \"\$(notheld idna)\" \"\$ADD_OUT\""
check "P12 two versions, full run: the re-resolution note" "has \"\$NOTE_AGAIN\" \"\$ADD_OUT\""
check "P12 two versions, full run: no held note" "! has \"\$NOTE_HELD\" \"\$ADD_OUT\""
# the same version twice (two indexes): one line, held
uv_stub; { cat "$AFTER"; printf '\n[[package]]\nname = "idna"\nversion = "2.10"\nsource = { registry = "https://mirror.example/simple" }\n'; } > "$SB/fx/lockdup.toml"; uvsf lock "$SB/fx/lockdup.toml"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "P12 same version twice: held, one line" "0 1" "$FN_RRC $(grep -c -x 'idna==2.10' "$FN_TMP/uv/constraints.txt" 2>/dev/null)"
# a registry block the writer cannot read: fail closed
for v in 'version = "1 0"' 'version = "1.0" # c' 'version = 1' ''; do
  uv_stub; { cat "$AFTER"; printf '\n[[package]]\nname = "odd"\n%s\nsource = { registry = "https://pypi.org/simple" }\n' "$v"; } > "$SB/fx/lockodd.toml"; uvsf lock "$SB/fx/lockodd.toml"
  fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
  check "P12 registry block with '$v': could not be read" "1 the uv.lock written by 'uv add' could not be read" "$FN_RRC $UNCHECKED_REASON"
done
# a version line inside a sub-table does not count as the block's version
uv_stub; { cat "$AFTER"; printf '\n[[package]]\nname = "odd"\nsource = { registry = "https://pypi.org/simple" }\n\n[package.metadata]\nversion = "9.9"\n'; } > "$SB/fx/locksub.toml"; uvsf lock "$SB/fx/locksub.toml"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
check "P12 version only in a sub-table: could not be read" "1 the uv.lock written by 'uv add' could not be read" "$FN_RRC $UNCHECKED_REASON"
# the user's UV_CONSTRAINT: a flag on the command line replaces the variable, so its files are passed on
export UV_CONSTRAINT="/abs/u1.txt rel/u2.txt"
uv_stub; uvsf lock "$AFTER"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
unset UV_CONSTRAINT
check "P12 UV_CONSTRAINT: both apply" "uv add requests --no-build --constraints /abs/u1.txt --constraints rel/u2.txt --constraints $FN_TMP/uv/constraints.txt" "${INSTALL_ARGV[*]-}"
check "P12 UV_CONSTRAINT: the notes" "$NOTE_HELD $NOTE_UVC" "${TREE_NOTES[*]-}"
export UV_CONSTRAINT=" "
uv_stub; uvsf lock "$AFTER"
fn_uv "$P1" add requests; fn_load; . "$SB/fn.vars.sh"
unset UV_CONSTRAINT
check "P12 UV_CONSTRAINT blank: only ours" "uv add requests --no-build --constraints $FN_TMP/uv/constraints.txt" "${INSTALL_ARGV[*]-}"
# no change: still held
P12="$HOME/proj/p12"; mkdir -p "$P12/.git"; pyproj "$P12"; cp "$AFTER" "$P12/uv.lock"
uv_stub
fn_uv "$P12" add requests; fn_load; . "$SB/fn.vars.sh"
check "P12 no change: held" "uv add requests --no-build --constraints $FN_TMP/uv/constraints.txt" "${INSTALL_ARGV[*]-}"
# the tool form is not changed: no constraints, the re-resolution note
cd "$W" || exit 1
uv_stub; uvsf req "$SB/fx/req-httpie.txt"
fn_uv "$W" httpie --with rich; fn_load; . "$SB/fn.vars.sh"
check "P12 tool form: not held" "uv tool install httpie --with rich --no-build" "${INSTALL_ARGV[*]-}"
check "P12 tool form: the re-resolution and no-build notes" "$NOTE_AGAIN $(nobuild httpie)" "$(fn_notes)"

# --- P13. (16.11 b) the installed uv.lock compared with the checked one ---------------------------
# The install call writes $STUBS/uvs/instlock as the project's uv.lock; the
# project's own lockfile is put back after each run.
cd "$P1" || exit 1
CMP_NOTE="after the install, the tree installed in your project is compared with this checked tree; anything new is checked then"
# uv spells a name its own way: the comparison folds case and separators.
sed -e 's/^name = "charset-normalizer"$/name = "Charset_Normalizer"/' "$AFTER" > "$SB/fx/after-spelled.lock.toml"
{ cat "$AFTER"; printf '%s\n' '' '[[package]]' 'name = "six"' 'version = "1.16.0"' 'source = { registry = "https://pypi.org/simple" }' \
  '' '[[package]]' 'name = "urllib3"' 'version = "1.26.20"' 'source = { registry = "https://pypi.org/simple" }' \
  'resolution-markers = [' "    \"python_full_version < '3.14'\"," ']'; } > "$SB/fx/after-forked.lock.toml"
printf '%s\n' '1 six 1.16.0' '1 urllib3 1.26.20' > "$SB/fx/spec-forked"
printf '%s\n' '1 six 1.16.0 GHSA-six-0001 9.0' '1 urllib3 1.26.20' > "$SB/fx/spec-forked-crit"
osv_last() {  # after stub_osv_seq: keep a copy of the last -L file the scanner got
  mv "$STUBS/osv-scanner" "$STUBS/osv-inner"
  cat > "$STUBS/osv-scanner" <<EOF
#!/bin/sh
_p=""
for _a in "\$@"; do [ "\$_p" = -L ] && cp "\$_a" "$STUBS/osv.last"; _p="\$_a"; done
exec "$STUBS/osv-inner" "\$@"
EOF
  chmod +x "$STUBS/osv-scanner"; rm -f "$STUBS/osv.last"
}

uv_stub; uvsf lock "$AFTER"; uvsf instlock "$SB/fx/after-spelled.lock.toml"; osv "$SB/fx/spec-after"
run_add uv add requests
check "P13 equal: exit 0" 0 "$ADD_RC"
check "P13 equal: the note" "has '$CMP_NOTE' \"\$ADD_OUT\""
check "P13 equal (another spelling of a name): the line" "has 'installed tree equals the checked tree (5 packages)' \"\$ADD_OUT\""
cp "$BEFORE" "$P1/uv.lock"

uv_stub; uvsf lock "$AFTER"; uvsf instlock "$SB/fx/after-forked.lock.toml"
stub_reset osv-scanner; rm -f "$STUBS/osv.L"; stub_osv_seq 0 "$SB/fx/spec-after" "" 0 "$SB/fx/spec-forked" ""; osv_last
run_add uv add requests
check "P13 forked extra, clean: exit 0" 0 "$ADD_RC"
check "P13 forked extra: the warning" "has '⚠ the installed tree differs from the checked tree: 2 packages were installed that the check did not see' \"\$ADD_OUT\""
check "P13 forked extra: the second version of urllib3" "has '  urllib3@1.26.20' \"\$ADD_OUT\""
check "P13 forked extra: six" "has '  six@1.16.0' \"\$ADD_OUT\""
check "P13 forked extra: already happened" "has 'the install has ALREADY happened: install scripts of these packages may have run' \"\$ADD_OUT\""
check "P13 forked extra: scanned" "has 'checked after the install: 2 packages (uv)' \"\$ADD_OUT\""
check "P13 forked extra: the scanner read a requirements list of exactly the new pairs" \
  "$(printf '%s\n' six==1.16.0 urllib3==1.26.20)" "$(cat "$STUBS/osv.last" 2>/dev/null || echo none)"
check "P13 forked extra: clean" "has '✓ the packages added at install are clean — no known vulnerabilities' \"\$ADD_OUT\""
cp "$BEFORE" "$P1/uv.lock"

uv_stub; uvsf lock "$AFTER"; uvsf instlock "$SB/fx/after-forked.lock.toml"
stub_reset osv-scanner; rm -f "$STUBS/osv.L"; stub_osv_seq 0 "$SB/fx/spec-after" "" 1 "$SB/fx/spec-forked-crit" ""
run_add uv add requests
check "P13 forked extra, critical: exit 1" 1 "$ADD_RC"
check "P13 forked extra, critical: the line" "has '✖ findings in the packages added at install: critical (CVSS≥9): 1 — they are installed; remove or update them' \"\$ADD_OUT\""
cp "$BEFORE" "$P1/uv.lock"

# An entry not from a registry that only the install brought: never equal, exit 3.
{ cat "$AFTER"; printf '%s\n' '' '[[package]]' 'name = "g"' 'version = "1.0.0"' 'source = { git = "https://e.example/g.git?rev=aaa#aaa" }'; } > "$SB/fx/after-git.lock.toml"
uv_stub; uvsf lock "$AFTER"; uvsf instlock "$SB/fx/after-git.lock.toml"; osv "$SB/fx/spec-after"
run_add uv add requests
check "P13 git entry added: exit 3" 3 "$ADD_RC"
check "P13 git entry added: the identity" "has '  g git https://e.example/g.git?rev=aaa#aaa' \"\$ADD_OUT\""
check "P13 git entry added: not checked" "has '✖ NOT CHECKED after install: 1 installed entries do not come from a registry and were not in the checked tree' \"\$ADD_OUT\""
check "P13 git entry added: never equal" "! has 'installed tree equals' \"\$ADD_OUT\""
cp "$BEFORE" "$P1/uv.lock"
uv_stub; uvsf lock "$AFTER"; uvsf instlock "$SB/fx/after-git.lock.toml"; osv "$SB/fx/spec-after"
run_add --allow-unchecked uv add requests
check "P13 git entry added, --allow-unchecked: exit 0" 0 "$ADD_RC"
cp "$BEFORE" "$P1/uv.lock"

uv_stub; uvsf lock "$AFTER"; printf 'not a lockfile\n' > "$STUBS/uvs/instlock"; osv "$SB/fx/spec-after"
run_add uv add requests
check "P13 unreadable after: exit 0" 0 "$ADD_RC"
check "P13 unreadable after: could not compare" "has 'could not compare the installed tree with the checked one: the installed uv.lock' \"\$ADD_OUT\""
check "P13 unreadable after: never equal" "! has 'installed tree equals' \"\$ADD_OUT\""
cp "$BEFORE" "$P1/uv.lock"

uv_stub; uvsf lock "$AFTER"; uvsf instlock "$SB/fx/after-forked.lock.toml"; osv "$SB/fx/spec-after"
run_add --check-only uv add requests
check "P13 --check-only: exit 0, nothing compared" "0 1" "$ADD_RC $(! has 'installed tree' "$ADD_OUT" && ! has 'could not compare' "$ADD_OUT" && ! has "$CMP_NOTE" "$ADD_OUT" && echo 1)"
cp "$BEFORE" "$P1/uv.lock"
uv_stub; uvsf req "$SB/fx/req-httpie.txt"; osv "$SB/fx/spec-httpie"
run_add uv httpie
check "P13 tool form: nothing about the comparison" "0 1" "$ADD_RC $(! has 'installed tree' "$ADD_OUT" && ! has 'could not compare' "$ADD_OUT" && echo 1)"

# --- P14. hiveguard's list of compromised packages (design 16.6 c): ecosystem pypi, both forms ----------------------
# Names in PyPI's normal form, versions as written; the requirements list
# (tool form) or the checked uv.lock (project form) before the install, the
# packages `uv add` added after it.
UCAT="$SB/ucat"; mkdir -p "$UCAT"; export HIVEGUARD_COMPROMISED="$UCAT"
ucat() {  # package version…
  local p="$1"; shift
  jq -n --arg p "$p" '{schema_version: "0.2.0", entries: [{id: "x", ecosystem: "pypi", package: $p, versions: $ARGS.positional}]}' --args "$@" > "$UCAT/a.json"
}
U_NOTE="note: hiveguard compared the checked versions with its list of compromised packages (1 entry for Python in $UCAT: 1 own file, the Datadog dataset not downloaded)"
ucat Charset_Normalizer 3.4.4
uv_stub; uvsf req "$SB/fx/req-httpie.txt"; osv "$SB/fx/spec-httpie"
run_add uv httpie
check "P14 tool form: a dependency listed → exit 1" 1 "$ADD_RC"
check "P14 tool form: the hit line" "has \"  ✖ charset-normalizer@3.4.4 is on hiveguard's list of compromised packages ($UCAT/a.json)\" \"\$ADD_OUT\""
check "P14 tool form: the note" "has \"\$U_NOTE\" \"\$ADD_OUT\""
check "P14 tool form: one uv call (no install)" 1 "$(stub_calls uv)"
ucat requests 2.34.2
uv_stub; uvsf lock "$AFTER"; uvsf instlock "$AFTER"; osv "$SB/fx/spec-after"
run_add uv add requests
check "P14 project form: the checked uv.lock has it → exit 1" 1 "$ADD_RC"
check "P14 project form: the hit line" "has \"  ✖ requests@2.34.2 is on hiveguard's list\" \"\$ADD_OUT\""
cp "$BEFORE" "$P1/uv.lock"
ucat Six '*'
uv_stub; uvsf lock "$AFTER"; uvsf instlock "$SB/fx/after-forked.lock.toml"
stub_reset osv-scanner; rm -f "$STUBS/osv.L"; stub_osv_seq 0 "$SB/fx/spec-after" "" 0 "$SB/fx/spec-forked" ""
run_add uv add requests
check "P14 added at install (Six \"*\"): exit 1" 1 "$ADD_RC"
check "P14 added at install: the hit line" "has \"  ✖ six@1.16.0 is on hiveguard's list of compromised packages ($UCAT/a.json)\" \"\$ADD_OUT\""
check "P14 added at install: the outcome line" "has \"✖ findings in the packages added at install: on hiveguard's list of compromised packages: 1 — they are installed; remove them\" \"\$ADD_OUT\""
cp "$BEFORE" "$P1/uv.lock"
unset HIVEGUARD_COMPROMISED

# --- no real uv ran: a real uv would have written its cache under the sandbox HOME --------------
check "no real uv: no uv cache or data under the sandbox HOME" \
  "[ ! -e \"\$HOME/.cache/uv\" ] && [ ! -e \"\$HOME/.local/share/uv\" ] && [ ! -e \"\$HOME/Library/Caches/uv\" ]"
check "no real uv: none in the sandbox's system folder" "[ ! -e \"\$SB/sysbin/uv\" ]"


add_done
