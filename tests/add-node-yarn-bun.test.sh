#!/usr/bin/env bash
# tests/add-node-yarn-bun.test.sh — the yarn (Yarn 1 and the newer line) and bun
# branches of the node resolver (bin/add-resolve-node.sh; plan T12, design
# D§5.1), and the npm/pnpm follow-ups of the T3 review (G1–G3).
# Stub managers and the stub scanner only (tests/add-helpers.sh): no real
# manager runs, not even `--version`; no network; nothing written outside the
# sandbox (HOME and TMPDIR are under it).
set -uo pipefail
. "$(dirname "$0")/add-helpers.sh"
add_sandbox
export TMPDIR="$SB/tmpdir"; mkdir -p "$TMPDIR"

# The caller's own settings must not leak into the cases.
unset XDG_CONFIG_HOME
for _v in $(compgen -e); do
  case "$(printf '%s' "$_v" | tr '[:upper:]' '[:lower:]')" in
    yarn_*|bun_*|npm_config_*|pnpm_config_*|pnpm_pnpmfile|corepack_*) unset "$_v" ;;
  esac
done

R="$SB/bin/add-resolve-node.sh"
for _m in npm pnpm yarn bun; do stub_tool "$_m" 0; done
# Safety: every run through safe-add first asserts that each node manager's
# stub exists and is executable; otherwise the case fails loudly and safe-add
# is not started (its PATH would reach the machine's real manager).
stubs_ok() {
  local m
  for m in npm pnpm yarn bun; do
    if [ ! -f "$STUBS/$m" ] || [ ! -x "$STUBS/$m" ]; then
      check "SAFETY: the $m stub exists and is executable before the run" "stub present" "stub missing"
      printf 'SAFETY: the %s stub is missing; the run was refused\n' "$m" >&2
      return 1
    fi
  done
  no_real npm pnpm yarn bun || return 1
  return 0
}
eval "_yb_run_add() $(declare -f run_add | sed '1d')"
run_add() {
  if ! stubs_ok; then ADD_RC=99; ADD_OUT=""; ADD_ERR=""; return 1; fi
  _yb_run_add "$@"
}
t() {  # label command… — the command's status is the verdict
  local l="$1"; shift
  if "$@"; then check "$l" 0 0; else check "$l" "true" "false: $*"; fi
}
outl() { printf '%s\n' "$ADD_OUT" | grep -F -x -q -- "$1"; }
outh() { printf '%s\n' "$ADD_OUT" | grep -F -q -- "$1"; }
nouth() { ! outh "$1"; }
why() { outl "✖ NOT CHECKED — $1"; }
hint() { outl "  $1"; }
filel() { [ -f "$1" ] && [ "$(cat "$1")" = "$2" ]; }
calls() { [ "$(stub_calls "$1")" = "$2" ]; }
notrun() { [ ! -e "$STUBS/$1.argv" ]; }
clr() {
  rm -f "$STUBS"/*.argv "$STUBS"/*.argv.* "$STUBS"/*.cwd "$STUBS"/*.env "$STUBS"/*.env.* "$STUBS"/*.calls \
        "$STUBS"/*.rescwd "$STUBS"/*.vercwd "$STUBS"/*.vercwd.* "$STUBS"/*.respkg "$STUBS"/*.tmpstate "$STUBS"/L.* "$STUBS"/osv.L
}
nl() { printf '%s\n' "$@"; }
cpto() { printf 'cp %s %s || exit 9' "$(_add_sq "$1")" "$(_add_sq "$2")"; }
tmpr() { sed -n 's|^\(.*/hiveguard-add\.[^/]*\).*|\1|p' "$STUBS/$1.rescwd" 2>/dev/null; }

# ystub <version answer (printf %b)> <version exit> <add exit> [body on the resolution call]
#       [answer in the real folder (default: the same)] [YN0073 line on the newer line: 1|0]
#       [body on the install call, in its cwd]
# The version calls are `yarn --version`: in the copy (under the temp folder)
# and in the real folder; the resolution call is told apart by
# --mode=update-lockfile (newer line, which prints Yarn's YN0073 line) or
# --non-interactive (Yarn 1); every other call is the install. Every call
# keeps its environment as yarn.env.<n>; version calls their cwd as yarn.vercwd.<n>.
ystub() {
  local ver="$1" vrc="$2" rc="$3" body="${4:-}" rver="${5-$1}" yn="${6:-1}" inst="${7:-:}"
  stub_reset yarn
  stub_script yarn <<EOF
cp "\$_d/yarn.env" "\$_d/yarn.env.\$HG_STUB_CALL"
if [ "\$#" = 1 ] && [ "\$1" = --version ]; then
  pwd > "\$_d/yarn.vercwd.\$HG_STUB_CALL"
  case "\$(pwd)" in
    */hiveguard-add.*) printf '%b' $(_add_sq "$ver") ;;
    *) printf '%b' $(_add_sq "$rver") ;;
  esac
  exit $vrc
fi
for _w in "\$@"; do
  case "\$_w" in
    --mode=update-lockfile|--non-interactive)
      [ "\$_w" = --mode=update-lockfile ] && [ $yn = 1 ] && printf '%s\n' '➤ YN0073: │ Skipped due to mode=update-lockfile'
      pwd > "\$_d/yarn.rescwd"
      cp "\$_d/yarn.env" "\$_d/yarn.env.res"
      cp package.json "\$_d/yarn.respkg" 2>/dev/null
      $body
      exit $rc ;;
  esac
done
$inst
_t=\$(sed -n 's|^\(.*/hiveguard-add\.[^/]*\).*|\1|p' "\$_d/yarn.rescwd" 2>/dev/null)
if [ -n "\$_t" ] && [ -d "\$_t" ]; then echo present; else echo gone; fi > "\$_d/yarn.tmpstate"
exit 0
EOF
  [ -x "$STUBS/yarn" ] || check "SAFETY: ystub wrote an executable stub" "stub present" "stub missing"
}
# bstub <exit> [body on the resolution call] [body on the install call] — told
# apart by --lockfile-only
bstub() {
  local rc="$1" body="${2:-}" inst="${3:-:}"
  stub_reset bun
  stub_script bun <<EOF
for _w in "\$@"; do
  if [ "\$_w" = --lockfile-only ]; then
    pwd > "\$_d/bun.rescwd"
    cp "\$_d/bun.env" "\$_d/bun.env.res"
    cp package.json "\$_d/bun.respkg" 2>/dev/null
    $body
    exit $rc
  fi
done
$inst
_t=\$(sed -n 's|^\(.*/hiveguard-add\.[^/]*\).*|\1|p' "\$_d/bun.rescwd" 2>/dev/null)
if [ -n "\$_t" ] && [ -d "\$_t" ]; then echo present; else echo gone; fi > "\$_d/bun.tmpstate"
exit 0
EOF
  [ -x "$STUBS/bun" ] || check "SAFETY: bstub wrote an executable stub" "stub present" "stub missing"
}

Y1L="$HG_FIX/yarn1-leftpad.yarn.lock"
Y4L="$HG_FIX/yarn4-leftpad.yarn.lock"
BNL="$HG_FIX/bun-leftpad.bun.lock"
# the manifest a yarn add of left-pad leaves behind (the pin reads its range)
PKGLP="printf '%s\n' '{\"name\":\"app\",\"dependencies\":{\"left-pad\":\"^1.3.0\"}}' > package.json"
YW1="$PKGLP; $(cpto "$Y1L" yarn.lock)"
YW4="$PKGLP; $(cpto "$Y4L" yarn.lock)"

spec() { local f="$SB/spec.$1"; shift; nl "$@" > "$f"; printf '%s' "$f"; }
SP_LP="$(spec lp '1 left-pad 1.3.0')"
osv_keep() {
  mv "$STUBS/osv-scanner" "$STUBS/osv-inner"
  cat > "$STUBS/osv-scanner" <<EOF
#!/bin/sh
_n=0; _p=""
for _a in "\$@"; do
  if [ "\$_p" = -L ]; then _n=\$((_n + 1)); cp "\$_a" "$STUBS/L.\$_n"; printf '%s\n' "\$_a" > "$STUBS/L.\$_n.path"; fi
  _p="\$_a"
done
exec "$STUBS/osv-inner" "\$@"
EOF
  chmod +x "$STUBS/osv-scanner"
}
osv() { stub_osv "${2:-0}" "$1"; osv_keep; }
mkproj() {  # dir [package.json text]
  local j='{"name":"app"}'
  mkdir -p "$1/.git"; printf '%s\n' "${2:-$j}" > "$1/package.json"
}
# seven_ok <env file> <temp root> — the seven settings of D§5.1 (folders under
# the temp root) and Corepack's auto-pin switched off
seven_ok() {
  grep -q -x 'YARN_ENABLE_SCRIPTS=false' "$1" && grep -q -x 'YARN_ENABLE_IMMUTABLE_INSTALLS=false' "$1" \
    && grep -q -x 'YARN_ENABLE_GLOBAL_CACHE=false' "$1" && grep -q -x "YARN_CACHE_FOLDER=$2/yarn/cache" "$1" \
    && grep -q -x 'YARN_ENABLE_MIRROR=false' "$1" && grep -q -x "YARN_GLOBAL_FOLDER=$2/yarn/global" "$1" \
    && grep -q -x 'YARN_DISABLE_SELF_UPDATE_CHECK=true' "$1" && grep -q -x 'COREPACK_ENABLE_AUTO_PIN=0' "$1"
}
# berry_ok <env file> <temp root> — the newer line's resolution (final wave A4):
# the six settings and no auto-pin, NOT the Yarn 1 setting
# YARN_DISABLE_SELF_UPDATE_CHECK (Yarn 3/4 reject an unknown YARN_* setting),
# and every YARN_* name a real setting of the newer line.
BERRY_SETS=" YARN_ENABLE_SCRIPTS YARN_ENABLE_IMMUTABLE_INSTALLS YARN_ENABLE_GLOBAL_CACHE YARN_CACHE_FOLDER YARN_ENABLE_MIRROR YARN_GLOBAL_FOLDER YARN_ENABLE_TELEMETRY YARN_NPM_REGISTRY_SERVER "
berry_ok() {
  local n
  grep -q -x 'YARN_ENABLE_SCRIPTS=false' "$1" && grep -q -x 'YARN_ENABLE_IMMUTABLE_INSTALLS=false' "$1" \
    && grep -q -x 'YARN_ENABLE_GLOBAL_CACHE=false' "$1" && grep -q -x "YARN_CACHE_FOLDER=$2/yarn/cache" "$1" \
    && grep -q -x 'YARN_ENABLE_MIRROR=false' "$1" && grep -q -x "YARN_GLOBAL_FOLDER=$2/yarn/global" "$1" \
    && ! grep -q '^YARN_DISABLE_SELF_UPDATE_CHECK=' "$1" && grep -q -x 'COREPACK_ENABLE_AUTO_PIN=0' "$1" || return 1
  for n in $(grep -E '^YARN_' "$1" | sed 's/=.*//'); do
    case "$BERRY_SETS" in *" $n "*) ;; *) return 1 ;; esac
  done
  return 0
}
# gitoff_ok <env file> (final wave A7, A8): git refuses every transport and
# reads no system or user configuration; Corepack never asks to download.
gitoff_ok() {
  grep -q -x 'GIT_ALLOW_PROTOCOL=hiveguard-none' "$1" && grep -q -x 'GIT_TERMINAL_PROMPT=0' "$1" \
    && grep -q -x 'GIT_CONFIG_NOSYSTEM=1' "$1" && grep -q -x 'GIT_CONFIG_GLOBAL=/dev/null' "$1" \
    && grep -q -x 'COREPACK_ENABLE_DOWNLOAD_PROMPT=0' "$1" \
    && ! grep -q '^GIT_CONFIG_PARAMETERS=\|^GIT_CONFIG_COUNT=' "$1"
}
gitoff_none() { [ -f "$1" ] && ! grep -q '^GIT_ALLOW_PROTOCOL=hiveguard-none\|^GIT_CONFIG_GLOBAL=/dev/null\|^COREPACK_ENABLE_DOWNLOAD_PROMPT=' "$1"; }
yenv() { grep -E '^(YARN_|COREPACK_ENABLE_AUTO_PIN=)' "$1" | sort; }
# the same settings apart from the Yarn 1 one (version calls keep it)
yenv1() { yenv "$1" | grep -v '^YARN_DISABLE_SELF_UPDATE_CHECK='; }
sameyenv1() { [ -f "$1" ] && [ -f "$2" ] && [ "$(yenv1 "$1")" = "$(yenv1 "$2")" ] && [ -n "$(yenv1 "$1")" ]; }
ypin() { printf 'checked %s = %s; installing exactly that; yarn saves exactly %s to package.json (not a range)' "$1" "$2" "$2"; }
sameyenv() { [ -f "$1" ] && [ -f "$2" ] && [ "$(yenv "$1")" = "$(yenv "$2")" ] && [ -n "$(yenv "$1")" ]; }
noargv() {  # stub word — no recorded call holds the word
  local f
  for f in "$STUBS/$1".argv.*; do [ -f "$f" ] || continue; grep -q -x -F -- "$2" "$f" && return 1; done
  return 0
}

P="$HOME/y1"; mkproj "$P"
cd "$P" || exit 1

# --- 1. Yarn 1: the generation, the line, the install ------------------------------------
clr; ystub '1.22.22\n' 0 0 "$YW1"; osv "$SP_LP"
snapshot_tree "$P" "$SB/y1.before"
run_add yarn left-pad
check "yarn1 clean: exit 0" 0 "$ADD_RC"
TR="$(tmpr yarn)"
t "yarn1: the temp root was read from the resolution cwd" [ -n "$TR" ]
t "yarn1: first line" outl "hiveguard add: checking left-pad (yarn) before installing"
t "yarn1: where line" outl "resolved by yarn in a throwaway copy of this project (~/y1) — your project was not touched"
t "yarn1: no lockfile line" outl "this project has no yarn.lock: every package in the tree counts, not only what this add brings"
t "yarn1: count line" outl "tree checked: 1 packages (yarn)"
t "yarn1: outcome" outl "✓ checked and clean — no known vulnerabilities in the tree"
t "yarn1: call 1 is the version call" filel "$STUBS/yarn.argv.1" "--version"
t "yarn1: call 2 is the version call in the real folder" filel "$STUBS/yarn.argv.2" "--version"
t "yarn1: the first version call ran in the copy" eval '[ "$(cat "$STUBS/yarn.vercwd.1")" = "$(cat "$STUBS/yarn.rescwd")" ]'
t "yarn1: the second version call ran in the real folder (HG_CWD)" filel "$STUBS/yarn.vercwd.2" "$P"
t "yarn1: the copy is under the temp folder" grep -q '/hiveguard-add\.[^/]*/yarn/proj$' "$STUBS/yarn.rescwd"
t "yarn1: the Yarn 1 line, folders under the temp folder" filel "$STUBS/yarn.argv.3" \
  "$(nl add left-pad --ignore-scripts --non-interactive --modules-folder "$TR/yarn/modules" --cache-folder "$TR/yarn/cache")"
t "yarn1: both version calls had the settings the add had" eval 'sameyenv "$STUBS/yarn.env.1" "$STUBS/yarn.env.3" && sameyenv "$STUBS/yarn.env.2" "$STUBS/yarn.env.3"'
t "yarn1: the seven settings and no auto-pin in every call before the install" eval 'seven_ok "$STUBS/yarn.env.1" "$TR" && seven_ok "$STUBS/yarn.env.2" "$TR" && seven_ok "$STUBS/yarn.env.3" "$TR"'
t "yarn1: install argv, pinned" filel "$STUBS/yarn.argv.4" "$(nl add left-pad@1.3.0)"
t "yarn1: the guard word" outl "→ installing: yarn add left-pad@1.3.0"
t "yarn1: the pin note" outl "$(ypin left-pad@latest 1.3.0)"
t "yarn1: four calls in all" calls yarn 4
t "yarn1 install env: cwd" filel "$STUBS/yarn.cwd" "$P"
t "yarn1 install env: temp folder gone" filel "$STUBS/yarn.tmpstate" gone
t "yarn1 install env: no YARN_ setting, no temp path" eval '! grep -q "^YARN_\|hiveguard-add\." "$STUBS/yarn.env.4"'
t "yarn1: lockfile handed over" cmp -s "$STUBS/L.1" "$Y1L"
t "A7/A8 yarn1: git off and no Corepack prompt in all three calls before the install" eval 'gitoff_ok "$STUBS/yarn.env.1" && gitoff_ok "$STUBS/yarn.env.2" && gitoff_ok "$STUBS/yarn.env.3"'
t "A7/A8 yarn1: none of it in the install's environment" gitoff_none "$STUBS/yarn.env.4"
assert_tree_unchanged "$P" "$SB/y1.before"

# --- 2. the newer line: 3.8.7, 4.0.0, 4.19.0, 5.0.0 -------------------------------------------
for v in 3.8.7 4.0.0 4.19.0; do
  clr; ystub "$v\n" 0 0 "$YW4"; osv "$SP_LP"
  run_add yarn left-pad
  check "yarn $v: exit 0" 0 "$ADD_RC"
  TR="$(tmpr yarn)"
  t "yarn $v: the newer line" filel "$STUBS/yarn.argv.3" "$(nl add left-pad --mode=update-lockfile)"
  t "yarn $v: the six settings without the Yarn 1 one, folders under the temp folder" berry_ok "$STUBS/yarn.env.res" "$TR"
  t "yarn $v: both version calls had the seven settings" eval 'seven_ok "$STUBS/yarn.env.1" "$TR" && seven_ok "$STUBS/yarn.env.2" "$TR"'
  t "yarn $v: both version calls had the add's settings apart from the Yarn 1 one" eval 'sameyenv1 "$STUBS/yarn.env.1" "$STUBS/yarn.env.res" && sameyenv1 "$STUBS/yarn.env.2" "$STUBS/yarn.env.res"'
  t "yarn $v: the version calls ran in the copy and in the real folder" eval '[ "$(cat "$STUBS/yarn.vercwd.1")" = "$(cat "$STUBS/yarn.rescwd")" ] && filel "$STUBS/yarn.vercwd.2" "$P"'
  t "yarn $v: install pinned" filel "$STUBS/yarn.argv.4" "$(nl add left-pad@1.3.0)"
  t "yarn $v: install env without the seven" eval '! grep -q "^YARN_" "$STUBS/yarn.env.4"'
  t "yarn $v: cross-over — no Yarn 1 switch in any call" eval 'noargv yarn --modules-folder && noargv yarn --ignore-scripts && noargv yarn --non-interactive'
  t "yarn $v: lockfile handed over" cmp -s "$STUBS/L.1" "$Y4L"
  t "A7/A8 yarn $v: git off and no Corepack prompt in the version calls and the add" eval 'gitoff_ok "$STUBS/yarn.env.1" && gitoff_ok "$STUBS/yarn.env.2" && gitoff_ok "$STUBS/yarn.env.res"'
  t "A7/A8 yarn $v: none of it in the install's environment" gitoff_none "$STUBS/yarn.env.4"
done
clr; ystub '1.22.22\n' 0 0 "$YW1"; osv "$SP_LP"; run_add yarn left-pad
t "cross-over 1.x: no call carries --mode" noargv yarn --mode=update-lockfile
t "cross-over 1.x: still the scripts setting in its environment (same as the version call)" grep -q -x YARN_ENABLE_SCRIPTS=false "$STUBS/yarn.env.res"
clr; ystub '4.19.0\n' 0 0 "$YW4"; osv "$SP_LP"; run_add yarn left-pad
t "cross-over 4.x: every call before the install has YARN_ENABLE_SCRIPTS=false" eval 'grep -q -x YARN_ENABLE_SCRIPTS=false "$STUBS/yarn.env.1" && grep -q -x YARN_ENABLE_SCRIPTS=false "$STUBS/yarn.env.2" && grep -q -x YARN_ENABLE_SCRIPTS=false "$STUBS/yarn.env.3"'
# A1: the same Yarn must answer in the copy and in the real folder
clr; ystub '4.19.0\n' 0 0 "$YW4" '1.22.22\n'; osv "$SP_LP"
snapshot_tree "$P" "$SB/a1.before"
run_add yarn left-pad
check "A1 another Yarn in the real folder: exit 3" 3 "$ADD_RC"
t "A1 another Yarn in the real folder: reason" why "another Yarn answers in the check's copy (4.19.0) than in this project (1.22.22); not covered"
t "A1 another Yarn: the add not started" calls yarn 2
t "A1 another Yarn: scanner not run" notrun osv-scanner
t "A1: the real-folder call ran in HG_CWD" filel "$STUBS/yarn.vercwd.2" "$P"
assert_tree_unchanged "$P" "$SB/a1.before"
clr; ystub '4.19.0\n' 0 0 "$YW4" '4.19.1\n'; run_add yarn left-pad
t "A1 a patch release apart: reason" why "another Yarn answers in the check's copy (4.19.0) than in this project (4.19.1); not covered"
clr; ystub '4.19.0\n' 0 0 "$YW4" 'oops\n'; run_add yarn left-pad
t "A1 the real folder answers no version: reason" why "the Yarn version in this project could not be read: oops"
t "A1 the real folder answers no version: the add not started" calls yarn 2
clr; ystub '1.22.22\n' 0 0 "$YW1" ''; run_add yarn left-pad
t "A1 the real folder answers nothing: reason" why "the Yarn version in this project could not be read: no output"
# A4: majors 5 and up are not covered yet
for v in 5.0.0 6.1.2; do
  clr; ystub "$v\n" 0 0 "$YW4"; osv "$SP_LP"
  run_add yarn left-pad
  check "yarn $v: exit 3" 3 "$ADD_RC"
  t "yarn $v: reason" why "Yarn $v is not covered yet"
  t "yarn $v: no second yarn call" calls yarn 1
done

# --- 3. versions that are not covered or not readable ------------------------------------------
clr; ystub '2.4.3\n' 0 0 "$YW4"; osv "$SP_LP"
run_add yarn left-pad
check "yarn 2.4.3: exit 3" 3 "$ADD_RC"
t "yarn 2.4.3: reason" why "Yarn 2.4.3 is not covered: 'yarn add' of Yarn 2 cannot resolve without installing"
t "yarn 2.4.3: no second yarn call" calls yarn 1
t "yarn 2.4.3: scanner not run" notrun osv-scanner
vcase() {  # label answer exit shown
  clr; ystub "$2" "$3" 0 "$YW1"; osv "$SP_LP"
  run_add yarn left-pad
  check "version $1: exit 3" 3 "$ADD_RC"
  t "version $1: reason" why "the Yarn version could not be read: $4"
  t "version $1: no second yarn call" calls yarn 1
}
vcase "0.9" '0.9\n' 0 "0.9"
vcase "0.9.0" '0.9.0\n' 0 "0.9.0"
vcase "empty" '' 0 "no output"
vcase "text" 'hello world\n' 0 "hello world"
vcase "non-zero exit" '1.22.22\n' 1 "1.22.22"
vcase "two lines" '1.22.22\n4.19.0\n' 0 "1.22.22"
vcase "v prefix" 'v4.19.0\n' 0 "v4.19.0"
vcase "two parts" '4.19\n' 0 "4.19"
vcase "leading zero" '01.22.22\n' 0 "01.22.22"
vcase "huge first number" '99999999999999999999.0.0\n' 0 "99999999999999999999.0.0"
clr; ystub '1.22.22 extra\n' 0 0 "$YW1"; run_add yarn left-pad
t "version with trailing words: not read" why "the Yarn version could not be read: 1.22.22 extra"
SLP="7.$$$RANDOM"
clr; stub_reset yarn; stub_script yarn <<EOF
sleep $SLP
EOF
HIVEGUARD_ADD_TIMEOUT=1 run_add yarn left-pad
check "version call time limit: exit 3" 3 "$ADD_RC"
t "version call time limit: reason" why "the Yarn version could not be read: no answer within 1s"
t "version call time limit: one call" eval '[ "$(stub_calls yarn)" -le 1 ]'
sleep 1
t "version call time limit: the stub's process is gone" eval '! pgrep -f "sleep $SLP" >/dev/null 2>&1'
SLP="8.$$$RANDOM"
clr; ystub '4.19.0\n' 0 0 "sleep $SLP"
# 3s: the version call (a stub) must answer within the limit even on a busy machine.
HIVEGUARD_ADD_TIMEOUT=3 run_add yarn left-pad
t "add time limit: reason" why "resolving took longer than 3s"
sleep 1
t "add time limit: the stub's process is gone" eval '! pgrep -f "sleep $SLP" >/dev/null 2>&1'

# --- 4. -W, yarn global add ----------------------------------------------------------------------
clr; ystub '1.22.22\n' 0 0 "$YW1"; osv "$SP_LP"
run_add yarn -W left-pad
check "yarn1 -W: exit 0" 0 "$ADD_RC"
t "yarn1 -W: carried" filel "$STUBS/yarn.argv.3" "$(nl add -W left-pad --ignore-scripts --non-interactive --modules-folder "$(tmpr yarn)/yarn/modules" --cache-folder "$(tmpr yarn)/yarn/cache")"
t "yarn1 -W: kept in the install" filel "$STUBS/yarn.argv.4" "$(nl add -W left-pad@1.3.0)"
for w in -W --ignore-workspace-root-check; do
  clr; ystub '4.19.0\n' 0 0 "$YW4"; osv "$SP_LP"
  run_add yarn "$w" left-pad
  check "yarn 4 $w: exit 3" 3 "$ADD_RC"
  t "yarn 4 $w: reason" why "'$w' does not exist in Yarn 4.19.0"
  t "yarn 4 $w: the add not started" calls yarn 2
done
clr; ystub '1.22.22\n' 0 0 "$YW1"
run_add yarn global add left-pad
check "yarn global add: exit 3" 3 "$ADD_RC"
t "yarn global add: reason" why "'yarn global add' is a different command form and is not covered"
t "yarn global add: nothing run" notrun yarn
run_add --allow-unchecked yarn global add left-pad
t "yarn global add + --allow-unchecked: the user's command" filel "$STUBS/yarn.argv" "$(nl global add left-pad)"
clr; run_add yarn -g left-pad
t "yarn -g: not on yarn's list" why "'-g' is not understood by the check (yarn)"

# --- 5. the tripwire -------------------------------------------------------------------------------
for v in 1.22.22 4.19.0; do
  case "$v" in 1.*) b="$YW1" ;; *) b="$YW4" ;; esac
  clr; ystub "$v\n" 0 0 "$b; mkdir -p node_modules/left-pad"; osv "$SP_LP"
  run_add yarn left-pad
  check "tripwire yarn $v: exit 3" 3 "$ADD_RC"
  t "tripwire yarn $v: reason" why "internal: yarn installed packages into the copy instead of only resolving"
  t "tripwire yarn $v: scanner not run" notrun osv-scanner
  t "tripwire yarn $v: no install" calls yarn 3
done
# A4: Plug'n'Play files that appear in the copy count as installed packages
for mk in ': > .pnp.cjs' ': > .pnp.loader.mjs' 'mkdir -p .yarn/unplugged/left-pad-npm-1.3.0' 'mkdir -p sub && : > sub/.pnp.cjs'; do
  clr; ystub '4.19.0\n' 0 0 "$YW4; $mk"; osv "$SP_LP"
  run_add yarn left-pad
  t "tripwire PnP ($mk): reason" why "internal: yarn installed packages into the copy instead of only resolving"
  t "tripwire PnP ($mk): scanner not run" notrun osv-scanner
  t "tripwire PnP ($mk): no install" calls yarn 3
done
# A4: the newer line must confirm it only updated the lockfile
clr; ystub '4.19.0\n' 0 0 "$YW4" '4.19.0\n' 0; osv "$SP_LP"
run_add yarn left-pad
check "no YN0073 line: exit 3" 3 "$ADD_RC"
t "no YN0073 line: reason" why "Yarn 4.19.0 did not confirm that it only updated the lockfile (no YN0073 line); not covered"
t "no YN0073 line: scanner not run" notrun osv-scanner
t "no YN0073 line: no install" calls yarn 3
clr; ystub '3.8.7\n' 0 0 "$YW4; printf '%s\n' '➤ YN0073: │ Skipped due to mode=update-lockfile' >&2" '3.8.7\n' 0; osv "$SP_LP"
run_add yarn left-pad
check "YN0073 on stderr is read: exit 0" 0 "$ADD_RC"
clr; bstub 0 "$(cpto "$BNL" bun.lock); mkdir -p node_modules/left-pad"; osv "$SP_LP"
run_add bun left-pad
check "tripwire bun: exit 3" 3 "$ADD_RC"
t "tripwire bun: reason" why "internal: bun installed packages into the copy instead of only resolving"
t "tripwire bun: scanner not run" notrun osv-scanner

# --- 6. bun: the line, the install, bun.lockb, -g, flags --------------------------------------------
clr; bstub 0 "$(cpto "$BNL" bun.lock)"; osv "$SP_LP"
run_add bun left-pad
check "bun clean: exit 0" 0 "$ADD_RC"
t "bun: where line" outl "resolved by bun in a throwaway copy of this project (~/y1) — your project was not touched"
t "bun: argv ends with the two switches" filel "$STUBS/bun.argv.1" "$(nl add left-pad --lockfile-only --ignore-scripts)"
t "bun: ran in the copy" grep -q '/hiveguard-add\.[^/]*/bun/proj$' "$STUBS/bun.rescwd"
t "bun: install pinned" filel "$STUBS/bun.argv.2" "$(nl add left-pad@1.3.0)"
t "bun: the guard word" outl "→ installing: bun add left-pad@1.3.0"
t "bun: the pin note" outl "checked left-pad@latest = 1.3.0; installing exactly that"
t "bun: count line" outl "tree checked: 1 packages (bun)"
t "bun install env: temp folder gone, no temp path" eval 'filel "$STUBS/bun.tmpstate" gone && ! grep -q "hiveguard-add\." "$STUBS/bun.env"'
t "bun: lockfile handed over" cmp -s "$STUBS/L.1" "$BNL"
clr; bstub 0 "printf 'binary\\000' > bun.lockb"; osv "$SP_LP"
run_add bun left-pad
check "bun writes only bun.lockb: exit 3" 3 "$ADD_RC"
t "bun writes only bun.lockb: reason" why "this project's lockfile is the binary bun.lockb, which the scanner cannot read; not covered"
t "bun writes only bun.lockb: scanner not run" notrun osv-scanner
BF=(-d --dev --optional --peer -E --exact --registry https://r.example/ --registry=https://r2.example/)
clr; bstub 0 "$(cpto "$BNL" bun.lock)"; osv "$SP_LP"
run_add bun left-pad@1.3.0 "${BF[@]}"
check "bun flags: exit 0" 0 "$ADD_RC"
t "bun flags: carried" filel "$STUBS/bun.argv.1" "$(nl add left-pad@1.3.0 "${BF[@]}" --lockfile-only --ignore-scripts)"
t "bun flags: kept in the install" filel "$STUBS/bun.argv.2" "$(nl add left-pad@1.3.0 "${BF[@]}")"
YF=(-D --dev -P --peer -O --optional -E --exact -T --tilde)
clr; ystub '4.19.0\n' 0 0 "$YW4"; osv "$SP_LP"
run_add yarn "${YF[@]}" left-pad@1.3.0
check "yarn flags: exit 0" 0 "$ADD_RC"
t "yarn flags: carried" filel "$STUBS/yarn.argv.3" "$(nl add "${YF[@]}" left-pad@1.3.0 --mode=update-lockfile)"
clr; run_add bun left-pad -D
t "bun: -D is not on bun's list" why "'-D' is not understood by the check (bun)"
G="$HOME/yg"; mkproj "$G"; mkdir -p "$G/node_modules"
cd "$G" || exit 1
clr; bstub 0 "$(cpto "$BNL" bun.lock)"; osv "$SP_LP"
run_add bun -g left-pad
check "bun -g: exit 0" 0 "$ADD_RC"
t "bun -g: where line" outl "global install: resolved by bun in an empty project"
t "bun -g: hiveguard's own package.json" filel "$STUBS/bun.respkg" '{"name":"hiveguard-resolve","private":true}'
t "bun -g: not in the resolution argv" filel "$STUBS/bun.argv.1" "$(nl add left-pad --lockfile-only --ignore-scripts)"
t "bun -g: kept in the install, pinned" filel "$STUBS/bun.argv.2" "$(nl add -g left-pad@1.3.0)"
cd "$SB/work" || exit 1
clr; ystub '1.22.22\n' 0 0 "$YW1"; osv "$SP_LP"
run_add yarn left-pad
check "yarn outside: exit 0" 0 "$ADD_RC"
t "yarn outside: where line" outl "no package.json in this folder or above: resolved by yarn in an empty project — the newest mutually compatible versions, as installing here would"
t "yarn outside: the version call in the empty project" grep -q '/yarn/proj$' "$STUBS/yarn.vercwd.1"
t "yarn outside: the second version call in the current folder" filel "$STUBS/yarn.vercwd.2" "$SB/work"
t "yarn outside: install in the current folder" filel "$STUBS/yarn.cwd" "$SB/work"
cd "$P" || exit 1

# --- 7. minimum counts (D§5.1, N5, N7) ------------------------------------------------------------------
fill() {  # first-line count → spec file: the named package, then fillers
  local f="$SB/spec.fill.$2" i=1
  { printf '1 %s\n' "$1"; while [ "$i" -lt "$2" ]; do printf '1 fill-%s 1.0.0\n' "$i"; i=$((i + 1)); done; } > "$f"
  printf '%s' "$f"
}
mincase() {  # manager version-answer fixture lockname 'name version' minimum
  local m="$1" va="$2" fx="$3" ln="$4" nm="$5" min="$6" lab
  lab="${fx##*/}"
  cd "$SB/work" || exit 1
  if [ "$min" -gt 1 ]; then
    clr; if [ "$m" = yarn ]; then ystub "$va" 0 0 "$(cpto "$fx" "$ln")"; else bstub 0 "$(cpto "$fx" "$ln")"; fi
    osv "$(fill "$nm" $((min - 1)))"
    run_add "$m" "${nm%% *}@${nm#* }"
    t "minimum $lab: $min (the scanner listing $((min - 1)) is too few)" why "the scanner read fewer packages than were resolved ($((min - 1)) of $min)"
  fi
  clr; if [ "$m" = yarn ]; then ystub "$va" 0 0 "$(cpto "$fx" "$ln")"; else bstub 0 "$(cpto "$fx" "$ln")"; fi
  osv "$(fill "$nm" $((min + 2)))"
  run_add "$m" "${nm%% *}@${nm#* }"
  t "minimum $lab: the scanner listing more ($((min + 2))) is accepted" outl "tree checked: $((min + 2)) packages ($m)"
}
mincase yarn '1.22.22\n' "$Y1L" yarn.lock 'left-pad 1.3.0' 1
mincase yarn '1.22.22\n' "$HG_FIX/yarn1-express.yarn.lock" yarn.lock 'express 5.3.0' 66
mincase yarn '1.22.22\n' "$HG_FIX/yarn1-ws-express.yarn.lock" yarn.lock 'express 5.3.0' 66
mincase yarn '4.19.0\n' "$Y4L" yarn.lock 'left-pad 1.3.0' 1
mincase yarn '4.19.0\n' "$HG_FIX/yarn4-express.yarn.lock" yarn.lock 'express 5.3.0' 69
mincase yarn '4.19.0\n' "$HG_FIX/yarn4-ws-isodd.yarn.lock" yarn.lock 'is-odd 3.0.1' 3
mincase yarn '3.8.7\n' "$HG_FIX/yarn4-alias.yarn.lock" yarn.lock 'ms 2.0.0' 2
mincase bun '' "$BNL" bun.lock 'left-pad 1.3.0' 1
mincase bun '' "$HG_FIX/bun-express.bun.lock" bun.lock 'express 5.3.0' 65
mincase bun '' "$HG_FIX/bun-ws-leftpad.bun.lock" bun.lock 'left-pad 1.3.0' 5
# the format must match the generation that wrote it
clr; ystub '4.19.0\n' 0 0 "$(cpto "$Y1L" yarn.lock)"; osv "$SP_LP"; run_add yarn left-pad@1.3.0
t "a Yarn 1 lockfile from a 4.x answer: not read" why "yarn could not resolve the tree (exit 0): its lockfile yarn.lock is not in the format of Yarn 4.19.0"
clr; ystub '1.22.22\n' 0 0 "$(cpto "$Y4L" yarn.lock)"; osv "$SP_LP"; run_add yarn left-pad@1.3.0
t "a newer lockfile from a 1.x answer: not read" why "yarn could not resolve the tree (exit 0): its lockfile yarn.lock is not in the format of Yarn 1.22.22"
clr; ystub '1.22.22\n' 0 0 "printf 'left-pad@^1.3.0:\n  version \"1.3.0\"\n' > yarn.lock"; run_add yarn left-pad@1.3.0
t "a yarn.lock without either header: not read" why "yarn could not resolve the tree (exit 0): its lockfile yarn.lock is not in the format of Yarn 1.22.22"
clr; ystub '1.22.22\n' 0 0 "printf '# yarn lockfile v1\n\n' > yarn.lock"; run_add yarn left-pad@1.3.0
t "a Yarn 1 lockfile without entries" why "yarn could not resolve the tree (exit 0): its lockfile yarn.lock lists no packages"
clr; bstub 0 "printf '{\n  \"lockfileVersion\": 1,\n  \"packages\": {\n  }\n}\n' > bun.lock"; run_add bun left-pad@1.3.0
t "a bun.lock without packages" why "bun could not resolve the tree (exit 0): its lockfile bun.lock lists no packages"
cd "$P" || exit 1

# --- 8. message selection, no retry -------------------------------------------------------------------------
msgcase() {  # label version-answer exit stderr-text expected-reason [yarn calls]
  clr; ystub "$2" 0 "$3" "printf '%b' $(_add_sq "$4") >&2" "$2" 0
  run_add yarn left-pad
  t "message $1" why "$5"
  t "message $1: no retry" calls yarn "${6:-3}"
}
msgcase "yarn1 error line" '1.22.22\n' 1 'warning x\nerror An unexpected error occurred: "404".\ninfo Visit https://x\n' \
  'yarn could not resolve the tree (exit 1): error An unexpected error occurred: "404".'
LONGW='error Running this command will add the dependency to the workspace root rather than the workspace itself, which might not be what you want - if you really meant it, make it explicit by running this command again with the -W flag (or --ignore-workspace-root-check).'
msgcase "yarn1 -W refusal (cut at 200)" '1.22.22\n' 1 "$LONGW\n" "yarn could not resolve the tree (exit 1): ${LONGW:0:200}"
msgcase "yarn 4 usage error" '4.19.0\n' 1 '➤ YN0000: · Yarn 4.19.0\nUsage Error: Missing source for the p plugin\n' \
  'yarn could not resolve the tree (exit 1): Usage Error: Missing source for the p plugin'
msgcase "yarn 4 non-YN0000 line" '4.19.0\n' 1 '➤ YN0000: ┌ Resolution step\n➤ YN0035: │ left-pad@npm:9: No candidates found\n➤ YN0000: └ Completed\n' \
  'yarn could not resolve the tree (exit 1): ➤ YN0035: │ left-pad@npm:9: No candidates found'
msgcase "yarn 4 internal error before a YN line" '4.19.0\n' 1 '➤ YN0001: x\nInternal Error: ENOENT stat .yarn/releases/yarn-x.cjs\n' \
  'yarn could not resolve the tree (exit 1): Internal Error: ENOENT stat .yarn/releases/yarn-x.cjs'
msgcase "yarn 3.8.7 rejects --mode (no retry without it)" '3.8.7\n' 1 'Unknown Syntax Error: Unsupported option name ("--mode").\n' \
  'yarn could not resolve the tree (exit 1): Unknown Syntax Error: Unsupported option name ("--mode").'
msgcase "yarn 4 nested project refusal" '4.19.0\n' 1 "Usage Error: The nearest package directory (/x/sub) doesn't seem to be part of the project declared in /x.\n" \
  "yarn could not resolve the tree (exit 1): Usage Error: The nearest package directory (/x/sub) doesn't seem to be part of the project declared in /x."
msgcase "yarn 4 -D refusal" '4.19.0\n' 1 'Usage Error: Package "ms" is already listed as a regular dependency - remove the -D flag or remove it from your dependencies first\n' \
  'yarn could not resolve the tree (exit 1): Usage Error: Package "ms" is already listed as a regular dependency - remove the -D flag or remove it from your dependencies first'
msgcase "yarn 4 fallback: the last line" '4.19.0\n' 1 '➤ YN0000: a\nsomething broke\n' \
  'yarn could not resolve the tree (exit 1): something broke'
clr; bstub 1 "printf 'bun add v1.4.4\nerror: GET https://registry.npmjs.org/x - 404\nmore\n' >&2"
run_add bun left-pad
t "message bun error: line" why "bun could not resolve the tree (exit 1): error: GET https://registry.npmjs.org/x - 404"
t "message bun: no retry" calls bun 1

# --- 9. manager missing (resolver called directly, a PATH of its own) ----------------------------------------
real_free() {
  local m p
  for m in npm pnpm yarn bun node corepack; do
    p="$(PATH="$1" command -v "$m" 2>/dev/null)" || continue
    case "$p" in "$SB"/*) ;; *) printf 'real %s at %s\n' "$m" "$p"; return 1 ;; esac
  done
  return 0
}
cd "$SB/work" || exit 1
for m in yarn bun; do
  clr; stub_reset npm; stub_tool npm 0; mkdir -p "$SB/only-$m"; cp "$STUBS/npm" "$SB/only-$m/npm"
  if real_free "$SB/only-$m:$SB/sysbin"; then
    out="$(PATH="$SB/only-$m:$SB/sysbin" HG_TIMEOUT=5 TMP="$SB/tmp-$m" HG_CWD="$SB/work" MGR="$m" bash -c '
      set -u; mkdir -p "$TMP"
      . "$1/add-gate.sh"; . "$1/add-project.sh"; . "$1/add-resolve-node.sh"
      USER_ARGS=(left-pad); UNCHECKED_REASON=""; INSTALL_ARGV=()
      hg_plan_node; p=$?
      hg_resolve_node; echo "plan=$p rc=$? reason=$UNCHECKED_REASON install=${INSTALL_ARGV[*]}"' _ "$SB/bin" 2>&1)"
    check "$m missing, npm present: $m is not installed" "plan=0 rc=1 reason=$m is not installed install=$m add left-pad" "$out"
    t "$m missing: npm not run" notrun npm
  else
    printf 'skip %s missing: a real node manager is reachable on the case PATH\n' "$m"
  fi
done
cd "$P" || exit 1

# --- 10. arguments: hostile words, refused specs ------------------------------------------------------------
for m in yarn bun; do
  clr; ystub '1.22.22\n' 0 0 "$YW1"; bstub 0 "$(cpto "$BNL" bun.lock)"
  for s in 'x.tgz' 'foo@x.tgz' 'left-pad@npm:other' 'file:../x' 'link:../x' 'portal:../x' 'patch:x' \
           'workspace:*' 'left-pad@workspace:*' 'git+https://x/y.git' 'https://x/y.tgz' './dir' 'user/repo' 'x@github:a/b'; do
    run_add "$m" "$s"
    t "$m not a registry package: $s" why "'$s' is not a registry package (git, URL, file and alias installs are not covered)"
  done
  run_add "$m" left-pad --foo;   t "$m unknown flag" why "'--foo' is not understood by the check ($m)"
  run_add "$m" left-pad '';      t "$m empty word" why "'' is not understood by the check ($m)"
  run_add "$m" $'a\nb';          t "$m newline" why "'a?b' is not understood by the check ($m)"
  run_add "$m" left-pad --;      t "$m --" why "'--' is not understood by the check ($m)"
  t "$m hostile: nothing run" eval 'notrun yarn && notrun bun'
  run_add "$m" -E;               check "$m no package named: usage, exit 2" 2 "$ADD_RC"
  run_add --allow-unchecked "$m" left-pad --foo
  t "$m --allow-unchecked: the plain install" filel "$STUBS/$m.argv" "$(nl add left-pad --foo)"
done
clr; bstub 0 "$(cpto "$BNL" bun.lock)"; run_add bun left-pad --registry
t "bun --registry without a value" why "'--registry' is not understood by the check (bun)"

# --- 11. status checks: nothing written, manifest only, NOCHANGE --------------------------------------------
clr; ystub '4.19.0\n' 0 0 ":"
run_add yarn left-pad
check "yarn writes nothing: exit 3" 3 "$ADD_RC"
t "yarn writes nothing: the settle reason" why "yarn reported success but did not change a lockfile; there is no tree from this add to check"
t "yarn writes nothing: scanner not run" notrun osv-scanner
clr; ystub '1.22.22\n' 0 0 "$PKGLP"
run_add yarn left-pad
check "yarn manifest only: exit 3" 3 "$ADD_RC"
t "yarn manifest only: reason" why "yarn changed package.json and wrote no lockfile; the check cannot tell what this add would install"
clr; bstub 0 "$PKGLP"
run_add bun left-pad
t "bun manifest only (save = false where the copy cannot see it): reason" why "bun changed package.json and wrote no lockfile; the check cannot tell what this add would install"
t "bun manifest only: the hint" hint "a setting may be telling bun not to write a lockfile"
nochange() {  # label dir mgr answer lockfixture lockname extra-flag
  local lab="$1" d="$2" m="$3" a="$4" fx="$5" ln="$6"
  mkproj "$d" '{"name":"app","dependencies":{"left-pad":"^1.3.0"},"devDependencies":{"ms":"2.0.0"}}'
  cp "$fx" "$d/$ln"
  cd "$d" || exit 1
  clr; osv "$(spec "nc$m" '1 left-pad 1.3.0' '2 left-pad 1.3.0')"
  if [ "$m" = yarn ]; then ystub "$a" 0 0 ":"; else bstub 0 ":"; fi
  run_add "$m" ${7:+"$7"} left-pad
  check "nothing changes ($lab): exit 0" 0 "$ADD_RC"
  t "nothing changes ($lab): the note" outl "this add changes nothing: left-pad already in $ln; checked as the lockfile has it"
  t "nothing changes ($lab): pinned from the unchanged lockfile" outl "→ installing: $m add ${7:+$7 }left-pad@1.3.0"
  t "nothing changes ($lab): no no-lockfile line" nouth "this project has no"
}
nochange "Yarn 1" "$HOME/nc1" yarn '1.22.22\n' "$Y1L" yarn.lock
nochange "Yarn 1, -D" "$HOME/nc1d" yarn '1.22.22\n' "$Y1L" yarn.lock -D
nochange "Yarn 4" "$HOME/nc4" yarn '4.19.0\n' "$Y4L" yarn.lock
nochange "bun" "$HOME/ncb" bun '' "$BNL" bun.lock
cd "$P" || exit 1

# --- 12. nested project, .yarnrc.yml above the top (P8) ------------------------------------------------------
WK="$HOME/wk"; mkdir -p "$WK/app"; printf 'npmRegistryServer: "https://r.example/"\n' > "$WK/.yarnrc.yml"
mkproj "$WK/app"; mkdir -p "$WK/app/sub"
cd "$WK/app/sub" || exit 1
clr; ystub '4.19.0\n' 0 0 "cd .. && $YW4"; osv "$SP_LP"
run_add yarn left-pad
check "above the top: exit 0" 0 "$ADD_RC"
TR="$(tmpr yarn)"
t "above the top: version call and add in the copy's current folder" eval '[ "$(cat "$STUBS/yarn.vercwd.1")" = "$(cat "$STUBS/yarn.rescwd")" ] && grep -q -E "/yarn/up/(u/)*proj/sub\$" "$STUBS/yarn.rescwd"'
t "above the top: the settings folders directly under \$TMP/yarn" berry_ok "$STUBS/yarn.env.res" "$TR"
t "above the top: no resolver folder under \$TMP/yarn/up" eval '! grep "^YARN_" "$STUBS/yarn.env.res" | grep -q "/yarn/up/"'
t "above the top: where line" outl "resolved by yarn in a throwaway copy of this project (~/wk/app) — your project was not touched"
cd "$WK/app/sub" || exit 1
clr; ystub '1.22.22\n' 0 0 "cd .. && $YW1"; osv "$SP_LP"
run_add yarn left-pad
t "above the top, Yarn 1: modules and cache directly under \$TMP/yarn" filel "$STUBS/yarn.argv.3" \
  "$(nl add left-pad --ignore-scripts --non-interactive --modules-folder "$(tmpr yarn)/yarn/modules" --cache-folder "$(tmpr yarn)/yarn/cache")"
rm -f "$WK/.yarnrc.yml"
cd "$P" || exit 1

# --- 13. bun: another manager's lockfile, .env, save = false --------------------------------------------------
BM="$HOME/bm"; mkproj "$BM"; cp "$HG_FIX/npm-leftpad.package-lock.json" "$BM/package-lock.json"
nl '{' '  "lockfileVersion": 1,' '  "workspaces": {' '    "": {' '      "name": "app",' \
   '      "dependencies": {' '        "left-pad": "^1.3.0",' '        "ms": "^2.0.0",' '      },' '    },' '  },' \
   '  "packages": {' '    "left-pad": ["left-pad@1.3.0", "", {}, "sha512-A"],' '' \
   '    "ms": ["ms@2.0.0", "", {}, "sha512-B"],' '  }' '}' > "$SB/bun-lpms.bun.lock"
cd "$BM" || exit 1
clr; bstub 0 "$(cpto "$SB/bun-lpms.bun.lock" bun.lock)"
osv "$(spec bmig '1 left-pad 1.3.0 GHSA-old 5.0' '1 ms 2.0.0' '2 left-pad 1.3.0 GHSA-old 5.0')" 1
run_add bun ms
check "bun from package-lock.json: exit 0" 0 "$ADD_RC"
t "bun from package-lock.json: the note" outl "note: this project has no bun.lock: bun starts from package-lock.json and writes a new bun.lock"
t "bun from package-lock.json: baseline is the old package-lock.json" eval 'cmp -s "$STUBS/L.2" "$HG_FIX/npm-leftpad.package-lock.json" && grep -q "/bun/before/package-lock.json\$" "$STUBS/L.2.path"'
t "bun from package-lock.json: the package on both sides is already in the project" outh "already in your project and unchanged by this add: 1 packages"
t "bun from package-lock.json: clean" outl "✓ checked and clean — no known vulnerabilities in the tree"
t "bun from package-lock.json: no no-lockfile line" nouth "this project has no bun.lock: every package"
t "bun from package-lock.json: pinned" outl "→ installing: bun add ms@2.0.0"
printf '# yarn lockfile v1\n' > "$BM/yarn.lock"
clr; bstub 0 "$(cpto "$SB/bun-lpms.bun.lock" bun.lock)"; osv "$(spec bmig2 '1 left-pad 1.3.0' '1 ms 2.0.0')"
run_add bun ms
check "bun from two lockfiles: exit 0" 0 "$ADD_RC"
t "bun from two lockfiles: the note names both" eval 'outl "note: this project has no bun.lock: bun starts from one of package-lock.json, yarn.lock and writes a new bun.lock" || outl "note: this project has no bun.lock: bun starts from one of yarn.lock, package-lock.json and writes a new bun.lock"'
t "bun from two lockfiles: no baseline, the no-lockfile line" outl "this project has no bun.lock: every package in the tree counts, not only what this add brings"
rm -f "$BM/yarn.lock"
printf 'SECRET=s3cr3t-value\nBUN_CONFIG_REGISTRY=http://r.example/\n' > "$BM/.env"
clr; bstub 0 "$(cpto "$SB/bun-lpms.bun.lock" bun.lock)"; osv "$SP_LP"
run_add bun ms
check "bun .env with BUN_CONFIG_REGISTRY: exit 3" 3 "$ADD_RC"
t "bun .env: reason" why "bun would read BUN_CONFIG_REGISTRY from .env when it resolves; the check never copies .env files"
t "bun .env: hint" hint "set BUN_CONFIG_REGISTRY in your shell instead of in .env, then repeat"
t "bun .env: stub not called" notrun bun
t "bun .env: the value is not printed" eval '! printf "%s\n%s\n" "$ADD_OUT" "$ADD_ERR" | grep -q "s3cr3t\|r\.example"'
# (final wave A9) the cache folder from a .env: the check's writes would go there
for e in 'BUN_INSTALL_CACHE_DIR=/srv/cache' 'BUN_INSTALL=/srv/bun' 'export BUN_INSTALL_CACHE_DIR = "/srv/cache"'; do
  printf '%s\n' "$e" > "$BM/.env"
  clr; bstub 0 "$(cpto "$SB/bun-lpms.bun.lock" bun.lock)"; osv "$SP_LP"
  run_add bun ms
  check "A9 bun .env cache folder ($e): exit 3" 3 "$ADD_RC"
  n="${e#export }"; n="${n%%[ =]*}"
  t "A9 bun .env cache folder ($e): reason" why ".env sets $n, which moves what bun reads or writes where the check does not look; not covered"
  t "A9 bun .env cache folder ($e): stub not called" notrun bun
  t "A9 bun .env cache folder ($e): the value is not printed" eval '! printf "%s\n%s\n" "$ADD_OUT" "$ADD_ERR" | grep -q "/srv/"'
done
rm -f "$BM/.env"
printf '[install.lockfile]\nsave = false\n' > "$BM/bunfig.toml"
clr; run_add bun ms
check "bun save = false: exit 3" 3 "$ADD_RC"
t "bun save = false: the helper's stop" why "this project tells bun not to write a lockfile (save = false in bunfig.toml); the check has no tree to read"
t "bun save = false: stub not called" notrun bun
rm -f "$BM/bunfig.toml"
cd "$P" || exit 1

# --- 14. the version pin -------------------------------------------------------------------------------------------
clr; ystub '1.22.22\n' 0 0 "$YW1"; osv "$SP_LP"
run_add yarn left-pad@next
check "yarn pin, dist-tag: exit 0" 0 "$ADD_RC"
t "yarn pin, dist-tag: the note" outl "$(ypin left-pad@next 1.3.0)"
t "yarn pin, dist-tag: installed exactly" filel "$STUBS/yarn.argv.4" "$(nl add left-pad@1.3.0)"
t "yarn pin, dist-tag: the resolution keeps the tag" eval 'head -n 2 "$STUBS/yarn.argv.3" | tail -n 1 | grep -q -x "left-pad@next"'
for r in 1.3.0 '^1.0.0' '~1.3' '>=1 <2'; do
  clr; run_add yarn "left-pad@$r"
  t "yarn pin: a range stays as typed ($r)" filel "$STUBS/yarn.argv.4" "$(nl add "left-pad@$r")"
done
pincase() {  # label mgr answer body — expects "not certain", nothing installed
  clr; if [ "$2" = yarn ]; then ystub "$3" 0 0 "$4"; else bstub 0 "$4"; fi; osv "$SP_LP"
  run_add "$2" left-pad
  t "pin $1: not certain" why "the version $2 chose for left-pad could not be read from ${5:-yarn.lock} with certainty; installing it as typed could pick a different one"
  t "pin $1: nothing installed" calls "$2" "${6:-3}"
}
pincase "yarn1, two ranges in the manifest" yarn '1.22.22\n' "printf '%s\n' '{\"dependencies\":{\"left-pad\":\"^1.3.0\"},\"devDependencies\":{\"left-pad\":\"^1.2.0\"}}' > package.json; $(cpto "$Y1L" yarn.lock)"
nl '# yarn lockfile v1' '' '"left-pad@^1.3.0", left-pad@1.3.0:' '  version "1.3.0"' > "$SB/y1both.lock"
pincase "yarn1, two ranges, both in the lockfile" yarn '1.22.22\n' "printf '%s\n' '{\"dependencies\":{\"left-pad\":\"^1.3.0\"},\"devDependencies\":{\"left-pad\":\"1.3.0\"}}' > package.json; $(cpto "$SB/y1both.lock" yarn.lock)"
pincase "yarn1, alias in the manifest" yarn '1.22.22\n' "printf '%s\n' '{\"dependencies\":{\"left-pad\":\"npm:other@^1\"}}' > package.json; $(cpto "$Y1L" yarn.lock)"
pincase "yarn1, not in the manifest" yarn '1.22.22\n' "$(cpto "$Y1L" yarn.lock)"
pincase "yarn1, no lockfile entry for the range" yarn '1.22.22\n' "printf '%s\n' '{\"dependencies\":{\"left-pad\":\"^1.2.0\"}}' > package.json; $(cpto "$Y1L" yarn.lock)"
nl '# yarn lockfile v1' '' 'left-pad@^1.3.0:' '  version "1.3.0"' '' '"left-pad@^1.3.0", left-pad@^1.0.0:' '  version "1.3.1"' > "$SB/y1two.lock"
pincase "yarn1, two entries with the range" yarn '1.22.22\n' "$PKGLP; $(cpto "$SB/y1two.lock" yarn.lock)"
pincase "yarn 4, alias entry only" yarn '4.19.0\n' "printf '%s\n' '{\"dependencies\":{\"left-pad\":\"npm:left-pad@1.3.0\"}}' > package.json; $(cpto "$Y4L" yarn.lock)"
sed 's/resolution: "left-pad@npm:1.3.0"/resolution: "other-pad@npm:1.3.0"/' "$Y4L" > "$SB/y4res.lock"
pincase "yarn 4, the entry resolves to another package" yarn '4.19.0\n' "$PKGLP; $(cpto "$SB/y4res.lock" yarn.lock)"
pincase "yarn 4, workspace range" yarn '4.19.0\n' "printf '%s\n' '{\"dependencies\":{\"left-pad\":\"workspace:^\"}}' > package.json; $(cpto "$Y4L" yarn.lock)"
nl '# yarn lockfile v1' '' '"left-pad@^1.3.0", left-pad@^1.0.0:' '  version "1.3.0"' > "$SB/y1multi.lock"
clr; ystub '1.22.22\n' 0 0 "$PKGLP; $(cpto "$SB/y1multi.lock" yarn.lock)"; osv "$SP_LP"
run_add yarn left-pad
t "yarn1 pin: a head with several ranges" filel "$STUBS/yarn.argv.4" "$(nl add left-pad@1.3.0)"
nl '__metadata:' '  version: 10' '' '"@types/node@npm:^20.1.0, @types/node@npm:^20":' '  version: 20.1.0' '  resolution: "@types/node@npm:20.1.0"' \
   '' '"left-pad@npm:^1.3.0":' '  version: 1.3.0' '  resolution: "left-pad@npm:1.3.0"' > "$SB/y4scoped.lock"
clr; ystub '4.19.0\n' 0 0 "printf '%s\n' '{\"dependencies\":{\"left-pad\":\"^1.3.0\",\"@types/node\":\"^20\"}}' > package.json; $(cpto "$SB/y4scoped.lock" yarn.lock)"
osv "$(spec ys '1 @types/node 20.1.0' '1 left-pad 1.3.0')"
run_add yarn left-pad @types/node@latest
check "yarn 4 pin, scoped: exit 0" 0 "$ADD_RC"
t "yarn 4 pin, scoped: both pinned" filel "$STUBS/yarn.argv.4" "$(nl add left-pad@1.3.0 @types/node@20.1.0)"
t "yarn 4 pin, scoped: the note" outl "$(ypin @types/node@latest 20.1.0)"
sed 's/"left-pad": \["left-pad@1.3.0"/"left-pad": ["other@1.3.0"/' "$BNL" > "$SB/bun-alias.lock"
pincase "bun, alias entry" bun '' "$(cpto "$SB/bun-alias.lock" bun.lock)" bun.lock 1
sed 's/"left-pad": \["left-pad@1.3.0"/"left-pad": ["left-pad@workspace:x"/' "$BNL" > "$SB/bun-wsv.lock"
pincase "bun, not a version" bun '' "$(cpto "$SB/bun-wsv.lock" bun.lock)" bun.lock 1
pincase "bun, no entry" bun '' "$(cpto "$HG_FIX/bun-express.bun.lock" bun.lock)" bun.lock 1
clr; run_add --allow-unchecked bun left-pad
t "bun pin not certain + --allow-unchecked: the user's words" filel "$STUBS/bun.argv.2" "$(nl add left-pad)"
# bun member: a key of its own for the member → not certain; the hoisted key → read
BW="$HOME/bw"; mkproj "$BW" '{"name":"root","workspaces":["packages/*"]}'
mkdir -p "$BW/packages/a"; printf '{"name":"member-a"}\n' > "$BW/packages/a/package.json"
cd "$BW/packages/a" || exit 1
clr; bstub 0 "$(cpto "$HG_FIX/bun-ws-leftpad.bun.lock" ../../bun.lock)"; osv "$(spec bws '1 left-pad 1.3.0' '1 ms 2.0.0' '1 m 1.0.0' '1 n 1.0.0' '1 o 1.0.0')"
run_add bun ms
check "bun member, hoisted: exit 0" 0 "$ADD_RC"
t "bun member, hoisted: pinned" outl "→ installing: bun add ms@2.0.0"
awk '/^    "ms": \[/ { print "    \"member-a/ms\": [\"ms@2.0.1\", \"\", {}, \"x\"],"; print "" } { print }' "$HG_FIX/bun-ws-leftpad.bun.lock" > "$SB/bun-wsown.lock"
clr; bstub 0 "$(cpto "$SB/bun-wsown.lock" ../../bun.lock)"; osv "$(spec bws2 '1 left-pad 1.3.0' '1 ms 2.0.0' '1 ms 2.0.1' '1 m 1.0.0' '1 n 1.0.0' '1 o 1.0.0')"
run_add bun ms
t "bun member with a key of its own: not certain" why "the version bun chose for ms could not be read from bun.lock with certainty; installing it as typed could pick a different one"
cd "$P" || exit 1

# --- 15. settings that the check does not follow ---------------------------------------------------------------
envstop() {  # label manager assignment name
  clr; ystub '4.19.0\n' 0 0 "$YW4"; bstub 0 "$(cpto "$BNL" bun.lock)"; osv "$SP_LP"
  eval "$3 run_add $2 left-pad"   # $3: one literal NAME=value from this file
  t "env $1: stop" why "$4 is set in your environment and changes what $2 reads or writes; the check does not follow it; not covered"
  t "env $1: hint" hint "to check, unset $4 and repeat"
  t "env $1: nothing run" eval 'notrun yarn && notrun bun'
}
envstop "YARN_RC_FILENAME" yarn "YARN_RC_FILENAME=.yarnrc-ci.yml" YARN_RC_FILENAME
envstop "YARN_YARN_PATH" yarn "YARN_YARN_PATH=/x/yarn.cjs" YARN_YARN_PATH
envstop "YARN_LOCKFILE_FILENAME" yarn "YARN_LOCKFILE_FILENAME=x.lock" YARN_LOCKFILE_FILENAME
envstop "yarn_modules_folder (lower case)" yarn "yarn_modules_folder=/m" yarn_modules_folder
envstop "BUN_OPTIONS" bun "BUN_OPTIONS=--no-ignore-scripts" BUN_OPTIONS
envstop "BUN_CONFIG_SKIP_SAVE_LOCKFILE" bun "BUN_CONFIG_SKIP_SAVE_LOCKFILE=1" BUN_CONFIG_SKIP_SAVE_LOCKFILE
clr; ystub '4.19.0\n' 0 0 "$YW4"; osv "$SP_LP"
YARN_ENABLE_SCRIPTS=true YARN_CACHE_FOLDER=/elsewhere YARN_ENABLE_TELEMETRY=0 YARN_DISABLE_SELF_UPDATE_CHECK=false YARN_NPM_REGISTRY_SERVER=https://r.example/ run_add yarn left-pad
check "env: the six and display settings do not stop: exit 0" 0 "$ADD_RC"
t "env: the user's YARN_ENABLE_SCRIPTS=true is overridden in the check" berry_ok "$STUBS/yarn.env.res" "$(tmpr yarn)"
t "env: the user's Yarn 1 setting is removed from the newer line's add" eval '! grep -q "^YARN_DISABLE_SELF_UPDATE_CHECK=" "$STUBS/yarn.env.res"'
t "env: the user's YARN_ENABLE_SCRIPTS=true is overridden in the version call" grep -q -x YARN_ENABLE_SCRIPTS=false "$STUBS/yarn.env.1"
clr; bstub 0 "$(cpto "$BNL" bun.lock)"; osv "$SP_LP"
BUN_INSTALL="$HOME/.bun" BUN_CONFIG_REGISTRY=https://r.example/ run_add bun left-pad
check "env: BUN_INSTALL and BUN_CONFIG_REGISTRY do not stop" 0 "$ADD_RC"
clr; ystub '4.19.0\n' 0 0 "$YW4"; osv "$SP_LP"
BUN_OPTIONS=x run_add yarn left-pad
check "env: a BUN_ name does not stop yarn" 0 "$ADD_RC"
filestop() {  # label manager reason
  t "$1: stop" why "$3"
  t "$1: nothing run" eval 'notrun yarn && notrun bun'
}
fileok() {  # label manager
  check "$1: no stop, exit 0" 0 "$ADD_RC"
}
yrun() { clr; ystub "${1:-4.19.0\n}" 0 0 "${2:-$YW4}"; osv "$SP_LP"; run_add yarn left-pad; }
brun() { clr; bstub 0 "$(cpto "$BNL" bun.lock)"; osv "$SP_LP"; run_add bun left-pad; }
printf 'plugins:\n  - path: /x/plugin.cjs\n' > "$HOME/.yarnrc.yml"
yrun; filestop "~/.yarnrc.yml plugins" yarn "~/.yarnrc.yml loads Yarn plugins (plugins); the check does not run plugin code; not covered"
printf 'yarnPath: /opt/yarn/yarn-4.cjs\n' > "$HOME/.yarnrc.yml"
yrun; filestop "~/.yarnrc.yml yarnPath absolute" yarn "~/.yarnrc.yml starts a Yarn release outside the project (yarnPath); not covered"
printf '"injectEnvironmentFiles":\n  - .env\n' > "$HOME/.yarnrc.yml"
yrun; filestop "~/.yarnrc.yml injectEnvironmentFiles (quoted key)" yarn "~/.yarnrc.yml sets injectEnvironmentFiles, which moves what Yarn reads or writes where the check does not look; not covered"
printf '"yarn\\u0050ath": /x\n' > "$HOME/.yarnrc.yml"
yrun; filestop "~/.yarnrc.yml escaped key" yarn "~/.yarnrc.yml could not be read by the check (a key it cannot read); not covered"
printf '# plugins:\n#yarnPath: /x\nnpmRegistryServer: "https://r.example/modules-folder"\nenableTelemetry: false\n' > "$HOME/.yarnrc.yml"
yrun; fileok "~/.yarnrc.yml comments, registry, telemetry"
rm -f "$HOME/.yarnrc.yml"
for kv in 'lockfileFilename: x.lock|lockfileFilename' 'installStatePath: /s/state.gz|installStatePath' \
          'pnpUnpluggedFolder: /u|pnpUnpluggedFolder' 'virtualFolder: /v|virtualFolder' 'pnpDataPath: /p|pnpDataPath' 'patchFolder: /pp|patchFolder'; do
  printf '%s\n' "${kv%%|*}" > "$P/.yarnrc.yml"
  yrun; filestop "copied .yarnrc.yml ${kv#*|}" yarn ".yarnrc.yml sets ${kv#*|}, which moves what Yarn reads or writes where the check does not look; not covered"
done
printf 'yarnPath: ../../outside/yarn.cjs\n' > "$P/.yarnrc.yml"
yrun; filestop "copied .yarnrc.yml yarnPath with .." yarn ".yarnrc.yml starts a Yarn release outside the project (yarnPath); not covered"
mkdir -p "$P/.yarn/releases"; printf 'x\n' > "$P/.yarn/releases/yarn-4.19.0.cjs"
printf 'yarnPath: .yarn/releases/yarn-4.19.0.cjs\nenableScripts: true\ncacheFolder: /c\n' > "$P/.yarnrc.yml"
yrun; fileok "copied .yarnrc.yml: a relative yarnPath and the six settings (overridden)"
printf 'plugins:\n  - path: .yarn/plugins/p.cjs\n' > "$P/.yarnrc.yml"
yrun; filestop "project .yarnrc.yml plugins (the helper's stop)" yarn "this project changes resolution with .yarnrc.yml (plugins); the check does not run project code"
rm -rf "$P/.yarnrc.yml" "$P/.yarn"
printf 'FOO=1\n' > "$P/.env.yarn"
yrun; t ".env.yarn with the newer line: stop" why "Yarn reads .env.yarn in this project when it starts; the check never copies .env files; not covered"
t ".env.yarn: hint" hint "set those variables in your shell instead of in .env.yarn, then repeat"
t ".env.yarn: only the two version calls" calls yarn 2
yrun '1.22.22\n' "$YW1"; fileok ".env.yarn with Yarn 1 (not read by it)"
rm -f "$P/.env.yarn"
for kv in '--modules-folder /m|--modules-folder' '"--install.modules-folder" /m|--install.modules-folder' '--add.ignore-scripts false|--add.ignore-scripts'; do
  printf '%s\n' "${kv%%|*}" > "$HOME/.yarnrc"
  yrun '1.22.22\n' "$YW1"; filestop "~/.yarnrc ${kv#*|}" yarn "~/.yarnrc adds command-line options to Yarn (${kv#*|}); the check does not follow them; not covered"
done
rm -f "$HOME/.yarnrc"
printf 'yarn-offline-mirror "/m"\n' > "$P/.yarnrc"
yrun '1.22.22\n' "$YW1"; filestop "copied .yarnrc yarn-offline-mirror" yarn ".yarnrc sets yarn-offline-mirror, which moves what Yarn reads or writes where the check does not look; not covered"
printf 'modules-folder "/m"\n' > "$P/.yarnrc"
yrun '1.22.22\n' "$YW1"; filestop "copied .yarnrc modules-folder" yarn ".yarnrc sets modules-folder, which moves what Yarn reads or writes where the check does not look; not covered"
printf 'yarn-path "/opt/yarn.js"\n' > "$P/.yarnrc"
yrun '1.22.22\n' "$YW1"; filestop "copied .yarnrc yarn-path absolute" yarn ".yarnrc starts a Yarn release outside the project (yarn-path); not covered"
printf '# --modules-folder /m\nregistry "https://r.example/"\n"@s:registry" "https://r2.example/"\nyarn-path ".yarn/releases/yarn-1.22.22.cjs"\n' > "$P/.yarnrc"
mkdir -p "$P/.yarn/releases"; printf 'x\n' > "$P/.yarn/releases/yarn-1.22.22.cjs"
yrun '1.22.22\n' "$YW1"; fileok "copied .yarnrc: comment, registry, scope, a relative yarn-path"
rm -rf "$P/.yarnrc" "$P/.yarn"
# B1: a .yarnrc.yml whose whole top level is indented is read at that indent
YMLR=".yarnrc.yml loads Yarn plugins (plugins); the check does not run plugin code; not covered"
for where in home copy; do
  if [ "$where" = home ]; then yf="$HOME/.yarnrc.yml"; ys="~/.yarnrc.yml"; else yf="$P/.yarnrc.yml"; ys=".yarnrc.yml"; fi
  printf '  injectEnvironmentFiles:\n    - .env\n' > "$yf"
  yrun; filestop "B1 $where: indented injectEnvironmentFiles" yarn "$ys sets injectEnvironmentFiles, which moves what Yarn reads or writes where the check does not look; not covered"
  printf '    yarnPath: /opt/yarn.cjs\n' > "$yf"
  yrun; filestop "B1 $where: indented yarnPath" yarn "$ys starts a Yarn release outside the project (yarnPath); not covered"
  printf '  # a comment\n  enableTelemetry: false\n  plugins:\n    - path: x.cjs\n' > "$yf"
  yrun
  t "B1 $where: indented plugins: stop" eval 'why "$ys loads Yarn plugins (plugins); the check does not run plugin code; not covered" || why "this project changes resolution with .yarnrc.yml (plugins); the check does not run project code"'
  t "B1 $where: indented plugins: nothing run" notrun yarn
  printf '  enableTelemetry: false\nnpmRegistryServer: x\n' > "$yf"
  yrun; filestop "B1 $where: a line left of the first one" yarn "$ys could not be read by the check (a key it cannot read); not covered"
  printf '\t enableTelemetry: false\n' > "$yf"
  yrun; filestop "B1 $where: a tab in the indent" yarn "$ys could not be read by the check (a key it cannot read); not covered"
  printf 'npmScopes:\n  s:\n    npmRegistryServer: "https://r.example/"\n' > "$yf"
  yrun; fileok "B1 $where: nested keys below a top-level key"
  printf '  npmScopes:\n    s:\n      injectEnvironmentFiles: x\n' > "$yf"
  yrun; fileok "B1 $where: a nested key named like a stop is not top-level"
  rm -f "$yf"
done
# A3: yarnPath must be one plain line naming a regular file in the copy (or on disk for ~)
printf 'yarnPath: .yarn/releases/missing.cjs\n' > "$P/.yarnrc.yml"
yrun; filestop "A3 copied yarnPath to a missing file" yarn ".yarnrc.yml starts a Yarn release (yarnPath: .yarn/releases/missing.cjs) that the check cannot find as a regular file; not covered"
mkdir -p "$P/tools/dir.cjs"
printf 'yarnPath: tools/dir.cjs\n' > "$P/.yarnrc.yml"
yrun; filestop "A3 copied yarnPath to a folder" yarn ".yarnrc.yml starts a Yarn release (yarnPath: tools/dir.cjs) that the check cannot find as a regular file; not covered"
rm -rf "$P/.yarn" "$P/tools"
for yv in '>-\n  .yarn/releases/y.cjs' '|\n  .yarn/releases/y.cjs' '\n  .yarn/releases/y.cjs' '"a b.cjs"' '[x]' '&a x.cjs'; do
  printf "yarnPath: $yv\n" > "$P/.yarnrc.yml"
  yrun; filestop "A3 copied yarnPath not one plain line ($yv)" yarn ".yarnrc.yml names a Yarn release (yarnPath) in a form the check cannot read; not covered"
done
printf 'yarnPath: a.cjs\nyarnPath: b.cjs\n' > "$P/.yarnrc.yml"
yrun; filestop "A3 yarnPath twice" yarn ".yarnrc.yml could not be read by the check (a key it cannot read); not covered"
rm -f "$P/.yarnrc.yml"
mkdir -p "$HOME/.yrel"; printf 'x\n' > "$HOME/.yrel/yarn.cjs"
printf 'yarnPath: .yrel/yarn.cjs\n' > "$HOME/.yarnrc.yml"
yrun; fileok "A3 ~/.yarnrc.yml yarnPath to a file under the home folder"
printf 'yarnPath: .yrel/none.cjs\n' > "$HOME/.yarnrc.yml"
yrun; filestop "A3 ~/.yarnrc.yml yarnPath to a missing file" yarn "~/.yarnrc.yml starts a Yarn release (yarnPath: .yrel/none.cjs) that the check cannot find as a regular file; not covered"
rm -rf "$HOME/.yarnrc.yml" "$HOME/.yrel"
printf 'yarn-path ".yarn/releases/none.cjs"\n' > "$P/.yarnrc"
yrun '1.22.22\n' "$YW1"; filestop "A3 copied .yarnrc yarn-path to a missing file" yarn ".yarnrc starts a Yarn release (yarn-path: .yarn/releases/none.cjs) that the check cannot find as a regular file; not covered"
printf 'yarn-path "a b"\n' > "$P/.yarnrc"
yrun '1.22.22\n' "$YW1"; filestop "A3 copied .yarnrc yarn-path not plain" yarn ".yarnrc names a Yarn release (yarn-path) in a form the check cannot read; not covered"
# B2: the .yarnrc reader with colons, quoted keys and commas
for kv in 'yarn-offline-mirror: "/abs"' 'yarn-offline-mirror:/abs' 'YARN_OFFLINE_MIRROR /abs' '"yarn-offline-mirror": "/abs"'; do
  printf '%s\n' "$kv" > "$P/.yarnrc"
  kk="${kv%%[: ]*}"; kk="${kk//\"/}"
  yrun '1.22.22\n' "$YW1"; filestop "B2 .yarnrc $kv" yarn ".yarnrc sets $kk, which moves what Yarn reads or writes where the check does not look; not covered"
done
printf '"yarn-path": "/abs/yarn.js"\n' > "$P/.yarnrc"
yrun '1.22.22\n' "$YW1"; filestop "B2 .yarnrc quoted yarn-path with a colon" yarn ".yarnrc starts a Yarn release outside the project (yarn-path); not covered"
printf 'yarn-path:/abs/yarn.js\n' > "$P/.yarnrc"
yrun '1.22.22\n' "$YW1"; filestop "B2 .yarnrc yarn-path:/abs" yarn ".yarnrc starts a Yarn release outside the project (yarn-path); not covered"
for kv in 'registry, yarn-offline-mirror "/abs"' '"registry", "yarn-path" "/abs"'; do
  printf '%s\n' "$kv" > "$P/.yarnrc"
  yrun '1.22.22\n' "$YW1"; filestop "B2 .yarnrc key with a comma ($kv)" yarn ".yarnrc could not be read by the check (a key it cannot read); not covered"
done
rm -f "$P/.yarnrc"
# B2: yarn-offline-mirror in .npmrc and npm_config_ names, Yarn 1 line only
NPMR="sets yarn-offline-mirror, which moves what Yarn reads or writes where the check does not look; not covered"
for kv in 'yarn-offline-mirror=/m' 'YARN_OFFLINE_MIRROR = /m' '"yarn_offline-mirror"=/m'; do
  printf '%s\n' "$kv" > "$P/.npmrc"
  yrun '1.22.22\n' "$YW1"; t "B2 copied .npmrc $kv: stop" why ".npmrc $NPMR"
  t "B2 copied .npmrc $kv: no add" calls yarn 2
done
yrun; fileok "B2 copied .npmrc yarn-offline-mirror with the newer line (not read by it)"
rm -f "$P/.npmrc"
printf 'registry=https://r.example/\nyarn-offline-mirror=/m\n' > "$HOME/.npmrc"
yrun '1.22.22\n' "$YW1"; t "B2 ~/.npmrc: stop" why "~/.npmrc $NPMR"
rm -f "$HOME/.npmrc"
for n in npm_config_yarn_offline_mirror NPM_CONFIG_YARN_OFFLINE_MIRROR; do
  clr; ystub '1.22.22\n' 0 0 "$YW1"; osv "$SP_LP"
  eval "$n=/m run_add yarn left-pad"   # $n: a literal name from this file
  t "B2 env $n: stop" why "$n is set in your environment and changes what yarn reads or writes; the check does not follow it; not covered"
  t "B2 env $n: hint" hint "to check, unset $n and repeat"
  t "B2 env $n: no add" calls yarn 2
done
clr; ystub '4.19.0\n' 0 0 "$YW4"; osv "$SP_LP"
npm_config_yarn_offline_mirror=/m run_add yarn left-pad
check "B2 env npm_config_yarn_offline_mirror with the newer line: exit 0" 0 "$ADD_RC"
# A2: the project's yarn.lock must be in the format of the Yarn that answers
A2="$HOME/a2"; mkproj "$A2" '{"name":"app","dependencies":{"left-pad":"^1.3.0"}}'
cd "$A2" || exit 1
for c in "1|$Y4L|1.22.22" "4|$Y1L|4.19.0"; do
  IFS='|' read -r g fx v <<< "$c"
  cp "$fx" "$A2/yarn.lock"
  clr; ystub "$v\n" 0 0 ":"; osv "$SP_LP"
  run_add yarn left-pad
  check "A2 Yarn $v with a lockfile of the other generation: exit 3" 3 "$ADD_RC"
  t "A2 Yarn $v: reason" why "yarn.lock is in the format of another Yarn generation than Yarn $v, which runs here; not covered"
  t "A2 Yarn $v: hint" hint "run 'yarn install' once, then repeat"
  t "A2 Yarn $v: the add not started" calls yarn 2
done
cd "$P" || exit 1
# C: packages fetched from a git repository (code that runs during the check)
gitcase() {  # label manager dir package.json [lock name] [lock text]
  local lab="$1" m="$2" dd="$3"
  rm -rf "$dd"; mkproj "$dd" "$4"
  [ -n "${5:-}" ] && printf '%s\n' "$6" > "$dd/$5"
  cd "$dd" || exit 1
  clr; ystub '4.19.0\n' 0 0 "$YW4"; bstub 0 "$(cpto "$BNL" bun.lock)"; osv "$SP_LP"
  run_add "$m" left-pad
  check "C $lab: exit 3" 3 "$ADD_RC"
  t "C $lab: nothing run" eval 'notrun yarn && notrun bun'
  t "C $lab: scanner not run" notrun osv-scanner
  cd "$P" || exit 1
}
GY="yarn would run that repository's own build steps during the check; not covered"
GB="bun would fetch and unpack that repository during the check; not covered"
for s in 'github:a/b' 'git+https://h.example/a/b.git' 'git://h.example/a/b' 'gitlab:a/b' 'bitbucket:a/b' 'https://h.example/a/b.git#v1' \
         'git@h.example:a/b.git' 'a/b' 'a/b#main' 'exec:./gen.js' 'portal:../x' 'npm:foo@github:a/b' 'ssh://git@h.example/a/b'; do
  gitcase "yarn dependencies $s" yarn "$HOME/gy" "{\"name\":\"app\",\"dependencies\":{\"foo\":\"$s\"}}"
  t "C yarn dependencies $s: reason" why "package.json names a package fetched from a git repository (foo); $GY"
done
gitcase "yarn devDependencies" yarn "$HOME/gy" '{"name":"app","devDependencies":{"foo":"github:a/b"}}'
t "C yarn devDependencies: reason" why "package.json names a package fetched from a git repository (foo); $GY"
gitcase "yarn resolutions" yarn "$HOME/gy" '{"name":"app","resolutions":{"**/bar":"git+https://h.example/a/b.git"}}'
t "C yarn resolutions: reason" why "package.json names a package fetched from a git repository (**/bar); $GY"
gitcase "bun overrides, nested" bun "$HOME/gb" '{"name":"app","overrides":{"a":{"b":"github:x/y"}}}'
t "C bun overrides, nested: reason" why "package.json names a package fetched from a git repository (b); $GB"
gitcase "bun optionalDependencies" bun "$HOME/gb" '{"name":"app","optionalDependencies":{"foo":"git+ssh://git@h.example/a/b.git"}}'
t "C bun optionalDependencies: reason" why "package.json names a package fetched from a git repository (foo); $GB"
rm -rf "$HOME/gw"; mkproj "$HOME/gw" '{"name":"root","private":true,"workspaces":["packages/*"]}'
mkdir -p "$HOME/gw/packages/m"; printf '{"name":"m","dependencies":{"foo":"github:a/b"}}\n' > "$HOME/gw/packages/m/package.json"
cd "$HOME/gw" || exit 1
clr; ystub '4.19.0\n' 0 0 "$YW4"; osv "$SP_LP"; run_add yarn left-pad
t "C yarn workspace member: reason names the member's package.json" why "packages/m/package.json names a package fetched from a git repository (foo); $GY"
t "C yarn workspace member: nothing run" notrun yarn
cd "$P" || exit 1
gitcase "yarn1 baseline lock" yarn "$HOME/gy" '{"name":"app"}' yarn.lock \
  "$(nl '# yarn lockfile v1' '' '"foo@github:a/b":' '  version "1.0.0"' '  resolved "https://codeload.github.com/a/b/tar.gz/0123abc"')"
t "C yarn1 baseline lock: reason" why "yarn.lock names a package fetched from a git repository (foo@github:a/b); $GY"
gitcase "yarn1 baseline lock, resolved line only" yarn "$HOME/gy" '{"name":"app"}' yarn.lock \
  "$(nl '# yarn lockfile v1' '' 'foo@^1.0.0:' '  version "1.0.0"' '  resolved "git+https://h.example/a/b.git#0123abc"')"
t "C yarn1 baseline lock, resolved line only: reason" why "yarn.lock names a package fetched from a git repository (foo@^1.0.0); $GY"
gitcase "berry baseline lock" yarn "$HOME/gy" '{"name":"app"}' yarn.lock \
  "$(nl '__metadata:' '  version: 8' '' '"foo@https://github.com/a/b.git#commit=0123abc":' '  version: 1.0.0' '  resolution: "foo@https://github.com/a/b.git#commit=0123abc"')"
t "C berry baseline lock: reason" why "yarn.lock names a package fetched from a git repository (foo@https://github.com/a/b.git#commit=0123abc); $GY"
gitcase "bun baseline bun.lock" bun "$HOME/gb" '{"name":"app"}' bun.lock \
  "$(nl '{' '  "lockfileVersion": 1,' '  "packages": {' '    "foo": ["foo@github:a/b#0123abc", {}, "a-b-0123abc"],' '  }' '}')"
t "C bun baseline bun.lock: reason" why "bun.lock names a package fetched from a git repository (foo); $GB"
# a registry lockfile whose integrity text happens to hold git+ is not a git package
GIT_LIKE="$(nl '# yarn lockfile v1' '' 'left-pad@^1.3.0:' '  version "1.3.0"' '  resolved "https://registry.yarnpkg.com/left-pad/-/left-pad-1.3.0.tgz#a"' \
  '  integrity sha512-Xgit+abcGitHub+gitlab+Exec+x/Y==')"
rm -rf "$HOME/gn"; mkproj "$HOME/gn" '{"name":"app","dependencies":{"left-pad":"^1.3.0","x":"1.2.3","y":"latest","v":"^2 || ~3.1"}}'
printf '%s\n' "$GIT_LIKE" > "$HOME/gn/yarn.lock"
cd "$HOME/gn" || exit 1
clr; ystub '1.22.22\n' 0 0 ":"; osv "$(spec gn '1 left-pad 1.3.0' '2 left-pad 1.3.0')"
run_add yarn left-pad
check "C registry entries and integrity text: no stop, exit 0" 0 "$ADD_RC"
cd "$P" || exit 1
# after the run: a git entry in the resolved tree that was not there before
for v in 1.22.22 4.19.0; do
  case "$v" in
    1.*) gl="$(nl '# yarn lockfile v1' '' 'left-pad@^1.3.0:' '  version "1.3.0"' '' 'dep@github:a/b:' '  version "2.0.0"')" ;;
    *) gl="$(nl '__metadata:' '  version: 8' '' '"left-pad@npm:^1.3.0":' '  version: 1.3.0' '  resolution: "left-pad@npm:1.3.0"' '' '"dep@github:a/b":' '  version: 2.0.0' '  resolution: "dep@https://github.com/a/b.git#commit=0123abc"')" ;;
  esac
  printf '%s\n' "$gl" > "$SB/gitafter.lock"
  clr; ystub "$v\n" 0 0 "$PKGLP; $(cpto "$SB/gitafter.lock" yarn.lock)"; osv "$SP_LP"
  run_add yarn left-pad
  check "C after the run, Yarn $v: exit 3" 3 "$ADD_RC"
  t "C after the run, Yarn $v: reason" why "the tree yarn resolved names a package fetched from a git repository (dep@github:a/b); the check does not cover git packages; not covered"
  t "C after the run, Yarn $v: scanner not run" notrun osv-scanner
  t "C after the run, Yarn $v: no install" calls yarn 3
done
nl '{' '  "lockfileVersion": 1,' '  "packages": {' '    "left-pad": ["left-pad@1.3.0", "", {}, "sha512-A"],' '    "dep": ["dep@git+https://h.example/a/b.git#0123abc", {}, "0123abc"],' '  }' '}' > "$SB/gitafter.bun.lock"
clr; bstub 0 "$(cpto "$SB/gitafter.bun.lock" bun.lock)"; osv "$SP_LP"
run_add bun left-pad
t "C after the run, bun: reason" why "the tree bun resolved names a package fetched from a git repository (dep); the check does not cover git packages; not covered"
t "C after the run, bun: scanner not run" notrun osv-scanner
# (final wave A10) a tarball URL must name the entry's own package and version,
# on a registry this run uses
TA() { printf 'the tree %s resolved fetches %s from a URL (%s) that this project did not name before the add; the scanner would trust the version that file claims; not covered' "$@"; }
MA() { printf 'the tree %s resolved names %s but fetches it from an archive named for another package or version (%s); not covered' "$@"; }
a10y() {  # label header version url expected(ok|reason)
  printf '%s\n' "$(nl '# yarn lockfile v1' '' 'left-pad@^1.3.0:' '  version "1.3.0"' \
    '  resolved "https://registry.yarnpkg.com/left-pad/-/left-pad-1.3.0.tgz#5b8a"' '  integrity sha512-A' '' \
    "$2:" "  version \"$3\"" "  resolved \"$4\"" '  integrity sha512-B')" > "$SB/a10y.lock"
  clr; ystub '1.22.22\n' 0 0 "$PKGLP; $(cpto "$SB/a10y.lock" yarn.lock)"
  if [ -n "${6:-}" ]; then osv "$(spec a10y '1 left-pad 1.3.0' "1 $6 $3")"; else osv "$SP_LP"; fi
  run_add yarn left-pad
  [ "$5" != ok ] || [ "$ADD_RC" = 0 ] || printf "  diag: %s\n" "$(printf "%s\n" "$ADD_OUT" "$ADD_ERR" | grep -m 2 "NOT CHECKED\|✖")"
  if [ "$5" = ok ]; then check "A10 yarn1 $1: exit 0" 0 "$ADD_RC"
  else check "A10 yarn1 $1: exit 3" 3 "$ADD_RC"; t "A10 yarn1 $1: reason" why "$5"; t "A10 yarn1 $1: scanner not run" notrun osv-scanner; fi
}
U='https://registry.yarnpkg.com/zzz/-/zzz-4.17.21.tgz#abc'
a10y "name mismatch" 'lodash@^4.17.0' 4.17.21 "$U" "$(MA yarn 'lodash@^4.17.0' "$U")"
U='https://registry.yarnpkg.com/lodash/-/lodash-4.17.20.tgz'
a10y "version mismatch" 'lodash@^4.17.0' 4.17.21 "$U" "$(MA yarn 'lodash@^4.17.0' "$U")"
U='https://evil.example/lodash/-/lodash-4.17.21.tgz'
a10y "foreign host" 'lodash@^4.17.0' 4.17.21 "$U" "$(TA yarn 'lodash@^4.17.0' "$U")"
U='http://registry.yarnpkg.com/lodash/-/lodash-4.17.21.tgz'
a10y "http scheme" 'lodash@^4.17.0' 4.17.21 "$U" "$(TA yarn 'lodash@^4.17.0' "$U")"
a10y "uppercase public host, two specs" 'lodash@^4.17.0, lodash@~4.17.1' 4.17.21 'https://REGISTRY.npmjs.org/lodash/-/lodash-4.17.21.tgz' ok lodash
a10y "alias entry" '"foo@npm:lodash@^4"' 4.17.21 'https://registry.yarnpkg.com/lodash/-/lodash-4.17.21.tgz' ok
U='https://registry.yarnpkg.com/foo/-/foo-4.17.21.tgz'
a10y "alias entry, the alias in the URL" '"foo@npm:lodash@^4"' 4.17.21 "$U" "$(MA yarn 'foo@npm:lodash@^4' "$U")"
a10y "scoped" '"@s/x@^1"' 1.0.0 'https://registry.yarnpkg.com/@s/x/-/x-1.0.0.tgz' ok @s/x
printf '"@s:registry" "https://r.corp.example/"\n' > "$P/.yarnrc"
a10y "scoped registry host from the project .yarnrc" '"@s/x@^1"' 1.0.0 'https://r.corp.example/@s%2fx/-/x-1.0.0.tgz' ok @s/x
rm -f "$P/.yarnrc"
printf '@s:registry=https://r.corp.example/\n' > "$P/.npmrc"
a10y "scoped registry host from the project .npmrc" '"@s/x@^1"' 1.0.0 'https://r.corp.example/@s/x/-/x-1.0.0.tgz' ok @s/x
rm -f "$P/.npmrc"
U='https://registry.npmjs.org/x/-/x-1.0.0.tgz'
a10y "a URL spec on the public registry" "\"x@$U\"" 1.0.0 "$U" ok x
# Yarn 3/4 and bun keep no tarball URL for a registry package: any URL resolution stops
for v in 4.19.0; do
  printf '%s\n' "$(nl '__metadata:' '  version: 8' '' '"left-pad@npm:^1.3.0":' '  version: 1.3.0' '  resolution: "left-pad@npm:1.3.0"' '' \
    '"x@https://registry.npmjs.org/x/-/x-1.0.0.tgz":' '  version: 1.0.0' '  resolution: "x@https://registry.npmjs.org/x/-/x-1.0.0.tgz"')" > "$SB/a10b.lock"
  clr; ystub "$v\n" 0 0 "$PKGLP; $(cpto "$SB/a10b.lock" yarn.lock)"; osv "$SP_LP"
  run_add yarn left-pad
  t "A10 Yarn $v: a registry-form URL resolution: reason" why "$(TA yarn x@https://registry.npmjs.org/x/-/x-1.0.0.tgz https://registry.npmjs.org/x/-/x-1.0.0.tgz)"
done
nl '{' '  "lockfileVersion": 1,' '  "packages": {' '    "left-pad": ["left-pad@1.3.0", "", {}, "sha512-A"],' \
  '    "x": ["x@https://registry.npmjs.org/x/-/x-1.0.0.tgz", {}],' '  }' '}' > "$SB/a10.bun.lock"
clr; bstub 0 "$(cpto "$SB/a10.bun.lock" bun.lock)"; osv "$SP_LP"
run_add bun left-pad
t "A10 bun: a registry-form URL resolution: reason" why "$(TA bun x https://registry.npmjs.org/x/-/x-1.0.0.tgz)"
# (final wave A11) Yarn 1 skips an optional git dependency it could not fetch
# and exits 0: the run's git stub keeps the trace. The stub body calls git only
# when the git it finds is the run's stub.
clr; ystub '1.22.22\n' 0 0 "$YW1; case \"\$(command -v git)\" in */hiveguard-add.*/gitbin/git) git clone -q https://h.example/x.git x >/dev/null 2>&1 ;; esac"; osv "$SP_LP"
run_add yarn left-pad
check "A11 yarn1: a skipped git fetch: exit 3" 3 "$ADD_RC"
t "A11 yarn1: reason" why "yarn needed a git repository to resolve the tree (git clone -q https://h.example/x.git x); packages fetched from git are not covered"
t "A11 yarn1: no install" calls yarn 3
clr; ystub '4.19.0\n' 0 0 "$YW4; case \"\$(command -v git)\" in */hiveguard-add.*/gitbin/git) git --version >/dev/null ;; esac"; osv "$SP_LP"
run_add yarn left-pad
check "A11 Yarn 4: a git --version probe only: exit 0" 0 "$ADD_RC"
t "A11 Yarn 4: the install's PATH has no stub folder" eval '! grep -q gitbin "$STUBS/yarn.env.4"'
# R1: git hosts over https, gist, patch over git, any case
for s in 'https://github.com/u/r' 'https://github.com/u/r#main' 'https://github.com/u/r/tarball/main' 'https://gitlab.com/u/r' \
         'https://www.github.com/u/r' 'https://me@bitbucket.org/u/r' 'http://GitHub.com/u/r' 'gist:abc' 'GIT+https://h.example/r' \
         'Github:u/r' 'GITLAB:u/r' 'patch:a@github:u/r#p' 'patch:a@npm%3A1.0.0#~/gist.patch' 'NPM:foo@GitHub:a/b'; do
  gitcase "R1 yarn $s" yarn "$HOME/gy" "{\"name\":\"app\",\"dependencies\":{\"foo\":\"$s\"}}"
  t "C R1 yarn $s: reason" why "package.json names a package fetched from a git repository (foo); $GY"
done
for s in 'https://github.com/u/r/tarball/main' 'gist:abc' 'Github:u/r'; do
  gitcase "R1 bun $s" bun "$HOME/gb" "{\"name\":\"app\",\"dependencies\":{\"foo\":\"$s\"}}"
  t "C R1 bun $s: reason" why "package.json names a package fetched from a git repository (foo); $GB"
done
# R1: catalogs in package.json (bun and Yarn read them) are scanned the same way
gitcase "R1 bun workspaces.catalog" bun "$HOME/gb" '{"name":"app","workspaces":{"packages":[],"catalog":{"foo":"github:a/b"}},"dependencies":{"foo":"catalog:"}}'
t "C R1 bun workspaces.catalog: reason" why "package.json names a package fetched from a git repository (foo); $GB"
gitcase "R1 bun workspaces.catalogs" bun "$HOME/gb" '{"name":"app","workspaces":{"packages":[],"catalogs":{"t":{"foo":"https://github.com/u/r"}}},"dependencies":{"foo":"catalog:t"}}'
t "C R1 bun workspaces.catalogs: reason" why "package.json names a package fetched from a git repository (foo); $GB"
gitcase "R1 bun top-level catalogs" bun "$HOME/gb" '{"name":"app","catalogs":{"t":{"foo":"gist:abc"}}}'
t "C R1 bun top-level catalogs: reason" why "package.json names a package fetched from a git repository (foo); $GB"
gitcase "R1 yarn catalog" yarn "$HOME/gy" '{"name":"app","catalog":{"foo":"Github:u/r"},"dependencies":{"foo":"catalog:"}}'
t "C R1 yarn catalog: reason" why "package.json names a package fetched from a git repository (foo); $GY"
for s in 'catalog:' 'catalog:default' 'CATALOG:x'; do
  gitcase "R1 yarn $s with no catalog" yarn "$HOME/gy" "{\"name\":\"app\",\"dependencies\":{\"foo\":\"$s\"}}"
  t "C R1 yarn $s with no catalog: reason" why "package.json takes a package from a catalog (foo) that the check cannot read; not covered"
done
gitcase "R1 bun catalog: with no catalog" bun "$HOME/gb" '{"name":"app","devDependencies":{"foo":"catalog:"}}'
t "C R1 bun catalog: with no catalog: reason" why "package.json takes a package from a catalog (foo) that the check cannot read; not covered"
# R1 controls: registry ranges, a tarball on another host, a registry patch, a catalog of registry ranges
rm -rf "$HOME/gc"; mkproj "$HOME/gc" '{"name":"app","catalog":{"left-pad":"^1.3.0"},"dependencies":{"x":"https://h.example/x-1.0.0.tgz","y":"patch:y@npm%3A1.0.0#./p.patch","z":"npm:left-pad@^1","left-pad":"catalog:","w":"^2.0.0"}}'
cd "$HOME/gc" || exit 1
clr; ystub '4.19.0\n' 0 0 "$YW4"; osv "$SP_LP"; run_add yarn left-pad
check "C R1 controls, yarn: no stop, exit 0" 0 "$ADD_RC"
clr; bstub 0 "$(cpto "$BNL" bun.lock)"; osv "$SP_LP"; run_add bun left-pad
check "C R1 controls, bun: no stop, exit 0" 0 "$ADD_RC"
cd "$P" || exit 1
# R1: git hosts in a baseline lockfile
gitcase "R1 berry baseline lock, github tarball" yarn "$HOME/gy" '{"name":"app"}' yarn.lock \
  "$(nl '__metadata:' '  version: 8' '' '"foo@https://github.com/u/r/tarball/main":' '  version: 1.0.0' '  resolution: "foo@https://github.com/u/r/tarball/main"')"
t "C R1 berry baseline lock, github tarball: reason" why "yarn.lock names a package fetched from a git repository (foo@https://github.com/u/r/tarball/main); $GY"
# R1: .yarnrc.yml keys that change what packages depend on
for where in home copy; do
  if [ "$where" = home ]; then yf="$HOME/.yarnrc.yml"; ys="~/.yarnrc.yml"; else yf="$P/.yarnrc.yml"; ys=".yarnrc.yml"; fi
  for k in packageExtensions catalog catalogs; do
    printf '%s:\n  "a@*":\n    x: github:u/r\n' "$k" > "$yf"
    yrun; filestop "R1 $where .yarnrc.yml $k" yarn "$ys sets $k, which changes what packages depend on; not covered"
  done
  printf '  enableTelemetry: false\n  catalog:\n    a: ^1\n' > "$yf"
  yrun; filestop "R1 $where .yarnrc.yml indented catalog" yarn "$ys sets catalog, which changes what packages depend on; not covered"
  rm -f "$yf"
done
# R2: a UTF-8 BOM before the first key is not read
printf '\357\273\277yarn-offline-mirror /x\n' > "$P/.yarnrc"
yrun '1.22.22\n' "$YW1"; filestop "R2 .yarnrc with a BOM" yarn ".yarnrc could not be read by the check (a key it cannot read); not covered"
rm -f "$P/.yarnrc"
printf '\357\273\277yarn-offline-mirror=/m\n' > "$P/.npmrc"
yrun '1.22.22\n' "$YW1"
t "R2 .npmrc with a BOM: stop" eval 'why ".npmrc could not be read by the check (a key it cannot read); not covered" || outh "✖ NOT CHECKED — this project"'
t "R2 .npmrc with a BOM: no add" eval '[ "$(stub_calls yarn)" -le 2 ]'
rm -f "$P/.npmrc"
printf '\357\273\277yarn-offline-mirror=/m\n' > "$HOME/.npmrc"
yrun '1.22.22\n' "$YW1"
t "R2 ~/.npmrc with a BOM: stop" why "~/.npmrc could not be read by the check (a key it cannot read); not covered"
t "R2 ~/.npmrc with a BOM: no add" calls yarn 2
rm -f "$HOME/.npmrc"
# R3: yarnPath forms that pass, a parent path, command-line sections, a document marker
mkdir -p "$P/.yarn/releases"; printf 'x\n' > "$P/.yarn/releases/y.cjs"
printf 'yarnPath: ".yarn/releases/y.cjs"\n' > "$P/.yarnrc.yml"
yrun; fileok "R3 yarnPath quoted"
printf 'yarnPath: .yarn/releases/y.cjs # the pinned release\n' > "$P/.yarnrc.yml"
yrun; fileok "R3 yarnPath with a trailing comment"
printf -- '---\nyarnPath: .yarn/releases/y.cjs\n' > "$P/.yarnrc.yml"
yrun; fileok "R3 .yarnrc.yml opening with ---"
printf -- '---\nyarnPath: /opt/y.cjs\n' > "$P/.yarnrc.yml"
yrun; filestop "R3 --- then an absolute yarnPath" yarn ".yarnrc.yml starts a Yarn release outside the project (yarnPath); not covered"
printf 'yarnPath: .yarn/../../y.cjs\n' > "$P/.yarnrc.yml"
yrun; filestop "R3 yarnPath with .." yarn ".yarnrc.yml starts a Yarn release outside the project (yarnPath); not covered"
rm -rf "$P/.yarnrc.yml" "$P/.yarn"
for o in '--install.ignore-engines true' '--add.exact true' '"--install.frozen-lockfile" false'; do
  printf '%s\n' "$o" > "$P/.yarnrc"
  k="${o%% *}"; k="${k//\"/}"
  yrun '1.22.22\n' "$YW1"; filestop "R3 .yarnrc $k" yarn ".yarnrc adds command-line options to Yarn ($k); the check does not follow them; not covered"
done
rm -f "$P/.yarnrc"
printf 'preload = ["./x.ts"]\n' > "$HOME/.bunfig.toml"
brun; filestop "~/.bunfig.toml preload" bun "~/.bunfig.toml names code bun loads before it runs (preload); the check does not run it; not covered"
rm -f "$HOME/.bunfig.toml"
mkdir -p "$SB/xdgb"; printf '[install]\n"preload" = ["x"]\n' > "$SB/xdgb/.bunfig.toml"
clr; bstub 0 "$(cpto "$BNL" bun.lock)"; osv "$SP_LP"; XDG_CONFIG_HOME="$SB/xdgb" run_add bun left-pad
filestop "\$XDG_CONFIG_HOME/.bunfig.toml preload" bun "$SB/xdgb/.bunfig.toml names code bun loads before it runs (preload); the check does not run it; not covered"
rm -f "$SB/xdgb/.bunfig.toml"
printf 'preload = ["./setup.ts"]\n' > "$P/bunfig.toml"
brun; filestop "project bunfig.toml preload" bun "bunfig.toml names code bun loads before it runs (preload); the check does not run it; not covered"
printf '# preload = ["x"]\n[install]\nregistry = "https://r.example/"\n' > "$P/bunfig.toml"
brun; fileok "project bunfig.toml: a comment and a registry"
t "A7/A8 bun: git off and no Corepack prompt in the check call" gitoff_ok "$STUBS/bun.env.res"
t "A7/A8 bun: none of it in the install's environment" gitoff_none "$STUBS/bun.env"
# (final wave A9) the cache folder named in a bunfig: the check's writes would go there
for c in '[install]|cache = "/srv/cache"' '[install.cache]|dir = "/srv/cache"' '[ "install" . cache ]|dir = "/srv/cache"' \
         '[install]|cache.dir = "/srv/cache"' '[install]|"cache" = { dir = "/srv/cache" }' '|install.cache = "/srv/cache"'; do
  printf '%s\n%s\n' "${c%%|*}" "${c#*|}" > "$P/bunfig.toml"
  brun; filestop "A9 project bunfig.toml cache ($c)" bun "bunfig.toml sets the bun cache folder (install.cache), which moves what bun reads or writes where the check does not look; not covered"
done
printf '[install.cache]\ndir = "/srv/cache"\n' > "$HOME/.bunfig.toml"
brun; filestop "A9 ~/.bunfig.toml cache dir" bun "~/.bunfig.toml sets the bun cache folder (install.cache), which moves what bun reads or writes where the check does not look; not covered"
rm -f "$HOME/.bunfig.toml"
printf '[install.cache]\ndisableManifest = true\n# dir = "/x"\n[install]\nregistry = "https://r.example/"\n' > "$P/bunfig.toml"
brun; fileok "A9 project bunfig.toml: other cache keys and a comment"
rm -f "$P/bunfig.toml"
clr; bstub 1 "printf 'error: git clone failed\nfatal: transport '\\''https'\\'' not allowed\n' >&2"; osv "$SP_LP"; run_add bun left-pad
t "A7 bun git refused: reason" why "bun needed a git repository to resolve the tree (fatal: transport 'https' not allowed); packages fetched from git are not covered"

# --- 16. npm/pnpm follow-ups (G1–G3) -----------------------------------------------------------------------------------
PNPL="$HG_FIX/pnpm-leftpad.pnpm-lock.yaml"
dirstop() {  # label where key
  t "$1: stop" why "$2 sets $3, which moves pnpm's installed packages where the check does not look; not covered"
  t "$1: pnpm not run" notrun pnpm
}
prun() { stub_reset pnpm; stub_script pnpm <<EOF
for _w in "\$@"; do [ "\$_w" = --lockfile-only ] && { cp $(_add_sq "$PNPL") pnpm-lock.yaml || exit 9; exit 0; }; done
exit 0
EOF
}
# G1: hyphenated install-folder variable names
for v in npm_config_virtual-store-dir npm_config_modules-dir pnpm_config_virtual-store-dir NPM_CONFIG_MODULES-DIR; do
  clr; prun; osv "$SP_LP"
  stubs_ok || continue
  env "$v=/elsewhere" PATH="$HG_TEST_PATH" bash "$SB/bin/safe-add" pnpm left-pad > "$SB/add.out" 2> "$SB/add.err"; ADD_RC=$?
  ADD_OUT="$(_add_strip < "$SB/add.out")"
  dirstop "G1 env $v" "$v" "$v"
done
clr; prun; osv "$SP_LP"
if stubs_ok; then
  env npm_config_virtual_store_dir_max_length=60 PATH="$HG_TEST_PATH" bash "$SB/bin/safe-add" pnpm left-pad > "$SB/add.out" 2> "$SB/add.err"; ADD_RC=$?
  check "G1: a longer name ending elsewhere does not stop" 0 "$ADD_RC"
fi
# G2: ~/.npmrc read strictly
printf '"global-pnpmfile"=/x.cjs\n' > "$HOME/.npmrc"
clr; prun; run_add pnpm left-pad
t "G2 ~/.npmrc quoted key: stop" why "~/.npmrc could not be read by the check (a backslash or a quoted key); it could name a pnpm hook file that way; not covered"
t "G2 ~/.npmrc quoted key: pnpm not run" notrun pnpm
printf 'global-pnpm\\\nfile=/x.cjs\n' > "$HOME/.npmrc"
clr; prun; run_add pnpm left-pad
t "G2 ~/.npmrc backslash: stop" why "~/.npmrc could not be read by the check (a backslash or a quoted key); it could name a pnpm hook file that way; not covered"
printf 'registry="https://r.example/"\n' > "$HOME/.npmrc"
clr; prun; osv "$SP_LP"; run_add pnpm left-pad
check "G2 ~/.npmrc quoted value: no stop" 0 "$ADD_RC"
printf '"registry"=https://r.example/\n' > "$HOME/.npmrc"
clr; nstub_npm_lock="$(cpto "$HG_FIX/npm-leftpad.package-lock.json" package-lock.json)"
stub_reset npm; stub_script npm <<EOF
for _w in "\$@"; do [ "\$_w" = --package-lock-only ] && { $nstub_npm_lock; exit 0; }; done
exit 0
EOF
osv "$SP_LP"; run_add npm left-pad
check "G2: npm does not read ~/.npmrc strictly (pnpm only)" 0 "$ADD_RC"
rm -f "$HOME/.npmrc"
# G3: only the key decides
mkdir -p "$HOME/Library/Preferences/pnpm"
printf 'virtualStoreDirMaxLength: 60\n' > "$HOME/Library/Preferences/pnpm/config.yaml"
clr; prun; osv "$SP_LP"; run_add pnpm left-pad
check "G3: virtualStoreDirMaxLength does not stop" 0 "$ADD_RC"
rm -f "$HOME/Library/Preferences/pnpm/config.yaml"
printf 'registry=https://r.example/modules-dir/\n' > "$HOME/.npmrc"
clr; prun; osv "$SP_LP"; run_add pnpm left-pad
check "G3: a URL containing modules-dir does not stop" 0 "$ADD_RC"
printf '@s:registry=https://r.example/virtual-store-dir\n' > "$HOME/.npmrc"
clr; prun; osv "$SP_LP"; run_add pnpm left-pad
check "G3: a scope URL containing virtual-store-dir does not stop" 0 "$ADD_RC"
printf ' modules-dir = /m\n' > "$HOME/.npmrc"
clr; prun; run_add pnpm left-pad
dirstop "G3: the key with blanks around it still stops" "~/.npmrc" "modules-dir"
rm -f "$HOME/.npmrc"
GP="$HOME/g3p"; mkproj "$GP"; printf 'virtualStoreDirMaxLength: 60\nvirtualStoreDir: /v\n' > "$GP/pnpm-workspace.yaml"
cd "$GP" || exit 1
clr; prun; run_add pnpm left-pad
dirstop "G3: the real key after a longer one" "pnpm-workspace.yaml" "virtualStoreDir"
cd "$P" || exit 1

# --- 16b. (16.11 b) the installed tree compared with the checked tree: yarn, bun ----------------------------------
# The install call writes the lockfile the manager would leave in the project.
CMP_EQ="installed tree equals the checked tree (1 packages)"
CMP_DIFF1="⚠ the installed tree differs from the checked tree: 1 packages were installed that the check did not see"
SP_MS="$(spec cms '1 ms 2.0.0')"
SP_MSC="$(spec cmsc '1 ms 2.0.0 GHSA-cms-0001 9.4')"
SP_MSM="$(spec cmsm '1 ms 2.0.0 MAL-2026-0002 0')"
cmp_clean() { rm -f "$P/yarn.lock" "$P/bun.lock"; }
# Yarn 1
{ cat "$Y1L"; nl "" "ms@^2.0.0:" '  version "2.0.0"' '  resolved "https://registry.yarnpkg.com/ms/-/ms-2.0.0.tgz#abc"'; } > "$SB/y1-ms.lock"
cmp_clean; clr; ystub '1.22.22\n' 0 0 "$YW1" '1.22.22\n' 1 "$(cpto "$Y1L" yarn.lock)"; osv "$SP_LP"
run_add yarn left-pad
check "cmp yarn1 equal: exit 0" 0 "$ADD_RC"
t "cmp yarn1 equal: the line" outl "$CMP_EQ"
cmp_clean; clr; ystub '1.22.22\n' 0 0 "$YW1" '1.22.22\n' 1 "$(cpto "$SB/y1-ms.lock" yarn.lock)"
stub_osv_seq 0 "$SP_LP" "" 0 "$SP_MS" ""; osv_keep
run_add yarn left-pad
check "cmp yarn1 extra, clean: exit 0" 0 "$ADD_RC"
t "cmp yarn1 extra: the warning" outl "$CMP_DIFF1"
t "cmp yarn1 extra: the pair" outl "  ms@2.0.0"
t "cmp yarn1 extra: scanned as yarn" outl "checked after the install: 1 packages (yarn)"
t "cmp yarn1 extra: clean" outl "✓ the packages added at install are clean — no known vulnerabilities"
t "cmp yarn1 extra: the scanner got exactly the extra pair" eval '[ "$(jq -c "[.packages | to_entries[] | select(.key != \"\") | [.key, .value.version]]" "$STUBS/L.1")" = "[[\"node_modules/ms\",\"2.0.0\"]]" ]'
# Yarn Berry: the installed lockfile names the project itself and an npm: alias.
{ cat "$Y4L"; nl "" '"x@npm:left-pad@1.3.0":' "  version: 1.3.0" '  resolution: "left-pad@npm:1.3.0"' \
  "" '"ms@npm:^2.0.0":' "  version: 2.0.0" '  resolution: "ms@npm:2.0.0"'; } \
  | sed 's/hiveguard-resolve@workspace/app@workspace/g' > "$SB/y4-ms.lock"
cmp_clean; clr; ystub '4.5.0\n' 0 0 "$YW4" '4.5.0\n' 1 "$(cpto "$Y4L" yarn.lock)"; osv "$SP_LP"
run_add yarn left-pad
check "cmp berry equal: exit 0" 0 "$ADD_RC"
t "cmp berry equal: the line" outl "$CMP_EQ"
cmp_clean; clr; ystub '4.5.0\n' 0 0 "$YW4" '4.5.0\n' 1 "$(cpto "$SB/y4-ms.lock" yarn.lock)"
stub_osv_seq 0 "$SP_LP" "" 1 "$SP_MSC" ""; osv_keep
run_add yarn left-pad
check "cmp berry extra, critical: exit 1" 1 "$ADD_RC"
t "cmp berry extra: only ms is new (the alias is the checked left-pad)" outl "$CMP_DIFF1"
t "cmp berry extra: the pair" outl "  ms@2.0.0"
t "cmp berry extra: the critical line" outl "✖ findings in the packages added at install: critical (CVSS≥9): 1 — they are installed; remove or update them"
cmp_clean; clr; ystub '4.5.0\n' 0 0 "$YW4" '4.5.0\n' 1 "$(cpto "$SB/y4-ms.lock" yarn.lock)"
stub_osv_seq 0 "$SP_LP" "" 1 "$SP_MSC" ""; osv_keep
run_add --force yarn left-pad
check "cmp berry extra, critical, --force: exit 0" 0 "$ADD_RC"
t "cmp berry extra --force: accepted" outl "--force: accepting the findings above"
# bun
{ sed '/^  }$/,$d' "$BNL"; nl '    "ms": ["ms@2.0.0", "", {}, "sha512-MS"],' "  }" "}"; } > "$SB/bun-ms.lock"
cmp_clean; clr; bstub 0 "$(cpto "$BNL" bun.lock)" "$(cpto "$BNL" bun.lock)"; osv "$SP_LP"
run_add bun left-pad
check "cmp bun equal: exit 0" 0 "$ADD_RC"
t "cmp bun equal: the line" outl "$CMP_EQ"
cmp_clean; clr; bstub 0 "$(cpto "$BNL" bun.lock)" "$(cpto "$SB/bun-ms.lock" bun.lock)"
stub_osv_seq 0 "$SP_LP" "" 1 "$SP_MSM" ""; osv_keep
run_add bun left-pad
check "cmp bun extra, malicious: exit 1" 1 "$ADD_RC"
t "cmp bun extra: the pair" outl "  ms@2.0.0"
t "cmp bun extra: scanned as bun" outl "checked after the install: 1 packages (bun)"
t "cmp bun extra: the malicious line" outl "✖ findings in the packages added at install: MALICIOUS packages (MAL): 1 — they are installed; remove them"
cmp_clean; clr; bstub 0 "$(cpto "$BNL" bun.lock)" "printf 'binary\\000' > bun.lockb"; osv "$SP_LP"
run_add bun left-pad
check "cmp bun, only bun.lockb after the install: exit 0" 0 "$ADD_RC"
t "cmp bun, only bun.lockb after: could not compare" outl "could not compare the installed tree with the checked one: the project has no bun.lock after the install (~/y1/bun.lock)"
rm -f "$P/bun.lockb"; cmp_clean
# An entry not from a registry that only the install brought: never equal, exit 3.
CMP_S_NC="✖ NOT CHECKED after install: 1 installed entries do not come from a registry and were not in the checked tree"
{ cat "$Y1L"; nl "" '"g@https://e.example/g.git":' '  version "1.0.0"' '  resolved "https://codeload.e.example/g/tar.gz/aaa"'; } > "$SB/y1-git.lock"
cmp_clean; clr; ystub '1.22.22\n' 0 0 "$YW1" '1.22.22\n' 1 "$(cpto "$SB/y1-git.lock" yarn.lock)"; osv "$SP_LP"
run_add yarn left-pad
check "cmp yarn1 git entry added: exit 3" 3 "$ADD_RC"
t "cmp yarn1 git entry added: the identity" outl "  g@https://e.example/g.git https://codeload.e.example/g/tar.gz/aaa 1.0.0"
t "cmp yarn1 git entry added: not checked" outl "$CMP_S_NC"
t "cmp yarn1 git entry added: never equal" nouth "installed tree equals"
{ cat "$Y4L"; nl "" '"g@https://e.example/g.git":' "  version: 1.0.0" '  resolution: "g@https://e.example/g.git#commit=aaa"'; } > "$SB/y4-git.lock"
cmp_clean; clr; ystub '4.5.0\n' 0 0 "$YW4" '4.5.0\n' 1 "$(cpto "$SB/y4-git.lock" yarn.lock)"; osv "$SP_LP"
run_add yarn left-pad
check "cmp berry git entry added: exit 3" 3 "$ADD_RC"
t "cmp berry git entry added: the identity" outl "  g@https://e.example/g.git#commit=aaa"
t "cmp berry git entry added: not checked" outl "$CMP_S_NC"
{ sed '/^  }$/,$d' "$BNL"; nl '    "g": ["g@github:u/g#aaa", {}, "u-g-aaa"],' "  }" "}"; } > "$SB/bun-git.lock"
cmp_clean; clr; bstub 0 "$(cpto "$BNL" bun.lock)" "$(cpto "$SB/bun-git.lock" bun.lock)"; osv "$SP_LP"
run_add bun left-pad
check "cmp bun github entry added: exit 3" 3 "$ADD_RC"
t "cmp bun github entry added: the identity" outl "  g@github:u/g#aaa"
t "cmp bun github entry added: not checked" outl "$CMP_S_NC"
cmp_clean; clr; bstub 0 "$(cpto "$BNL" bun.lock)" "$(cpto "$SB/bun-git.lock" bun.lock)"; osv "$SP_LP"
run_add --allow-unchecked bun left-pad
check "cmp bun github entry added, --allow-unchecked: exit 0" 0 "$ADD_RC"
cmp_clean

# --- 16c. hiveguard's list of compromised packages (design 16.6 c): yarn and bun ------------------------------------------------------
# Ecosystem npm, names exactly; the checked yarn.lock / bun.lock before the
# install, the packages the install added after it.
YCAT="$SB/ycat"; mkdir -p "$YCAT"; export HIVEGUARD_COMPROMISED="$YCAT"
ycat() {  # package version…
  local p="$1"; shift
  jq -n --arg p "$p" '{schema_version: "0.2.0", entries: [{id: "x", ecosystem: "npm", package: $p, versions: $ARGS.positional}]}' --args "$@" > "$YCAT/a.json"
}
ycat left-pad 1.3.0
cmp_clean; clr; ystub '1.22.22\n' 0 0 "$YW1" '1.22.22\n' 1 "$(cpto "$Y1L" yarn.lock)"; osv "$SP_LP"
run_add yarn left-pad
check "cat yarn1: the package named is listed → exit 1" 1 "$ADD_RC"
t "cat yarn1: the hit line" outl "  ✖ left-pad@1.3.0 is on hiveguard's list of compromised packages ($YCAT/a.json)"
t "cat yarn1: the note" outl "note: hiveguard compared the checked versions with its list of compromised packages (1 entry for npm in $YCAT: 1 own file, the Datadog dataset not downloaded)"
cmp_clean; clr; ystub '4.5.0\n' 0 0 "$YW4" '4.5.0\n' 1 "$(cpto "$Y4L" yarn.lock)"; osv "$SP_LP"
run_add yarn left-pad
check "cat berry: listed → exit 1" 1 "$ADD_RC"
cmp_clean; clr; bstub 0 "$(cpto "$BNL" bun.lock)" "$(cpto "$BNL" bun.lock)"; osv "$SP_LP"
run_add bun left-pad
check "cat bun: listed → exit 1" 1 "$ADD_RC"
ycat ms '*'
cmp_clean; clr; bstub 0 "$(cpto "$BNL" bun.lock)" "$(cpto "$SB/bun-ms.lock" bun.lock)"
stub_osv_seq 0 "$SP_LP" "" 0 "$SP_MS" ""; osv_keep
run_add bun left-pad
check "cat bun: a package added at install is listed (\"*\") → exit 1" 1 "$ADD_RC"
t "cat bun: the hit line" outl "  ✖ ms@2.0.0 is on hiveguard's list of compromised packages ($YCAT/a.json)"
t "cat bun: the outcome line" outl "✖ findings in the packages added at install: on hiveguard's list of compromised packages: 1 — they are installed; remove them"
cmp_clean; clr; bstub 0 "$(cpto "$BNL" bun.lock)" "$(cpto "$SB/bun-ms.lock" bun.lock)"
stub_osv_seq 0 "$SP_LP" "" 0 "$SP_MS" ""; osv_keep
run_add --force bun left-pad
check "cat bun: added at install, --force → exit 0" 0 "$ADD_RC"
cmp_clean
unset HIVEGUARD_COMPROMISED

# --- 17. the resolver's text: names, state, core E ---------------------------------------------------------------------
SRC="$(grep -v -E '^[[:space:]]*#' "$HG_REPO/bin/add-resolve-node.sh" | sed "s/'[^']*'/''/g")"
_srcq() { grep -q "$@" <<< "$SRC"; }  # a here-string: no early-closed pipe under pipefail
bad="$(printf '%s\n' "$SRC" | sed -n 's/^[[:space:]]*\([A-Za-z_][A-Za-z0-9_]*\)[[:space:]]*()[[:space:]]*{.*/\1/p' \
       | grep -v -E '^(hg_plan_node|hg_resolve_node|_hgr_node_[A-Za-z0-9_]+)$')"
check "names: every function is hg_plan_node, hg_resolve_node or _hgr_node_*" "" "$bad"
t "names: the generation function exists" eval '_srcq "^_hgr_node_yarn_generation()"'
t "core E: the generation function is never called inside \$(…)" eval '! _srcq "\$([^)]*_hgr_node_yarn_generation"'
t "core E: no yarn install anywhere" eval '! _srcq -E "yarn[[:space:]]+install"'
CMDPOS='(^|[;&|{(]|[[:space:]](then|do|else|\|\||&&))[[:space:]]*'
bad="$(printf '%s\n' "$SRC" | grep -E "${CMDPOS}(export|declare[[:space:]]+-x|exit|hg_exit|trap|umask|shopt|eval|pushd|ulimit|set[[:space:]]+[-+])([[:space:]]|;|\$)")"
check "state: no export, exit, trap, umask, shopt, eval, set" "" "$bad"
bad="$(printf '%s\n' "$SRC" | grep -E "${CMDPOS}cd([[:space:]]|\$)" | grep -v '^_hgr_node_in()')"
check "state: no cd outside _hgr_node_in" "" "$bad"
bad="$(printf '%s\n' "$SRC" | grep -E 'USER_ARGS' | grep -v -E '"\$\{USER_ARGS\[@\]\}"|"\$\{USER_ARGS\[\$[a-z_]+\]\}"|\$\{#USER_ARGS\[@\]\}')"
check "rule 5: USER_ARGS only as \"\${USER_ARGS[@]}\", by index or counted" "" "$bad"
t "rule 4: INSTALL_ARGV built in one assignment per form" eval '[ "$(printf "%s\n" "$SRC" | grep -c "INSTALL_ARGV=(")" = 6 ] && ! _srcq "INSTALL_ARGV+="'
# The builders, called directly: every newer-line argv holds add and the mode;
# none of the Yarn 1 switches; the builders refuse any other generation value.
out="$(PATH="$SB/sysbin" bash -c '
  set -u; . "$1/add-gate.sh"; . "$1/add-project.sh"; . "$1/add-resolve-node.sh"
  for g in 1 berry "" 2 Berry " 1" yarn1; do
    for res in "left-pad" "-D left-pad" "-E -T left-pad ms" "-O @s/x@^1"; do
      _HGR_NODE_YARN_GEN="$g"; _HGR_NODE_YARN_VER=4.19.0; UNCHECKED_REASON=""
      read -r -a _HGR_NODE_RES <<< "$res"
      if _hgr_node_yarn_line /T; then echo "$g|ok|${_HGR_NODE_YARGV[*]}"; else echo "$g|no|$UNCHECKED_REASON|${#_HGR_NODE_YARGV[@]}"; fi
    done
  done' _ "$SB/bin" 2>&1)"
t "builder: berry lines hold add first and --mode=update-lockfile last, no Yarn 1 switch" eval '
  [ "$(printf "%s\n" "$out" | grep -c "^berry|ok|add .* --mode=update-lockfile\$")" = 4 ] && ! printf "%s\n" "$out" | grep "^berry|" | grep -q -e --ignore-scripts -e --modules-folder -e --non-interactive'
t "builder: Yarn 1 lines hold its four switches, never the mode" eval '
  [ "$(printf "%s\n" "$out" | grep -c "^1|ok|add .* --ignore-scripts --non-interactive --modules-folder /T/modules --cache-folder /T/cache\$")" = 4 ] && ! printf "%s\n" "$out" | grep "^1|" | grep -q -e --mode'
t "builder: any other value is refused with no argv" eval '[ "$(printf "%s\n" "$out" | grep -c "|no|internal: the Yarn generation is not known|0\$")" = 20 ]'
# B3: the settings scan fails closed when the copy's root is not where the
# project-copy variables say (never a silent "no settings file").
mkdir -p "$SB/b3/yarn/proj" "$SB/b3/yarn/up/u/proj" "$SB/b3/elsewhere"
printf 'plugins: []\n' > "$SB/b3/yarn/proj/.yarnrc.yml"
out="$(PATH="$SB/sysbin" bash -c '
  set -u; . "$1/add-gate.sh"; . "$1/add-project.sh"; . "$1/add-resolve-node.sh"
  d="$2/yarn"
  for c in "" "$d/proj" "$d/up/u/proj" "$2/elsewhere" "$d/gone/proj" "$d/up"; do
    PROJ_COPY="$c"
    if _hgr_node_sets_found "$d" .yarnrc.yml .yarnrc; then echo "ok:$(wc -l < "$d/hgr.sets" | tr -d " ")"; else echo no; fi
  done
  rm -rf "$d/proj"; PROJ_COPY="$d/proj"
  if _hgr_node_sets_found "$d" .yarnrc.yml; then echo ok; else echo no; fi' _ "$SB/bin" "$SB/b3" 2>&1)"
check "B3: roots from PROJ_COPY; unknown or missing roots fail closed" "$(nl no ok:1 ok:0 no no no no)" "$out"
# the pnpm settings scan takes its root the same way
mkdir -p "$SB/b3/pnpm/proj"
out="$(PATH="$SB/sysbin" bash -c '
  set -u; . "$1/add-gate.sh"; . "$1/add-project.sh"; . "$1/add-resolve-node.sh"
  d="$2/pnpm"
  for c in "" "$2/elsewhere" "$d/proj"; do
    PROJ_COPY="$c"; UNCHECKED_REASON=""
    if _hgr_node_pnpm_dirs "$d"; then echo ok; else echo "no:$UNCHECKED_REASON"; fi
  done' _ "$SB/bin" "$SB/b3" 2>&1)"
check "B3: the pnpm scan fails closed on an unknown root" \
  "$(nl 'no:internal: the copy could not be read before pnpm ran' 'no:internal: the copy could not be read before pnpm ran' ok)" "$out"
# F: bun.lockb named by the settle step is refused (direct call, settle stubbed)
cd "$P" || exit 1
clr; bstub 0 "$(cpto "$BNL" bun.lock)"
if stubs_ok; then
  out="$(PATH="$HG_TEST_PATH" HG_TIMEOUT=10 TMP="$SB/tmp-lockb" HG_CWD="$P" MGR=bun bash -c '
    set -u; mkdir -p "$TMP"
    . "$1/add-gate.sh"; . "$1/add-project.sh"; . "$1/add-resolve-node.sh"
    hg_project_settle() { PROJ_NEW_LOCK="$PROJ_COPY/bun.lockb"; PROJ_LOCK_NAME=bun.lockb; PROJ_SETTLED=1; printf "x" > "$PROJ_NEW_LOCK"; return 0; }
    USER_ARGS=(left-pad); UNCHECKED_REASON=""; INSTALL_ARGV=()
    hg_plan_node
    hg_resolve_node; echo "rc=$? reason=$UNCHECKED_REASON"' _ "$SB/bin" 2>&1 | tail -n 1)"
  check "F: bun.lockb from the settle step is an unexpected lockfile" "rc=1 reason=internal: bun wrote an unexpected lockfile (bun.lockb)" "$out"
  t "F: bun.lockb: bun ran once (the resolution)" calls bun 1
fi

add_done
