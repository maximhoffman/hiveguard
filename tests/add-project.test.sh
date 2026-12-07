#!/usr/bin/env bash
# add-project.test.sh — bin/add-project.sh (plan task T11 and its fix brief,
# design D§4.1): project detection, the per-manager copy, the stops, the
# settle step, the baseline and the "real project unchanged" check.
#
# Real temp folders only: no manager, no stub, no network. HOME is a throwaway
# folder, every project lives under it (or under the test's own temp folder),
# and nothing outside them is read or written. bash 3.2 compatible.
# "Simulate the manager" = the test itself writes or changes a lockfile in the
# copy, then calls hg_project_settle.
# The plan puts shared test helpers in tests/add-helpers.sh (task T1); this
# file keeps its own small ones (check, listing, tree checksum).
set -uo pipefail          # deliberately not -e: a failed check must not abort

HG="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../bin/add-project.sh
. "$HG/bin/add-project.sh"

FAILS=0
OKS=0
ok()   { printf 'ok   %s\n' "$1"; OKS=$((OKS + 1)); }
bad()  { printf 'FAIL %s\n' "$1"; FAILS=$((FAILS + 1)); }
check() {  # label expected actual
  if [ "$2" = "$3" ]; then ok "$1"; else bad "$1
       expected: [$2]
       got:      [$3]"; fi
}
truth() {  # label condition...  (runs the condition; ok when it succeeds)
  local l="$1"; shift
  if "$@"; then ok "$l"; else bad "$l"; fi
}
has() {  # label haystack needle — the actual text contains the needle
  case "$2" in *"$3"*) ok "$1" ;; *) bad "$1
       expected to contain: [$3]
       got:                 [$2]" ;; esac
}

. "$(dirname "${BASH_SOURCE[0]}")/sandbox.sh" || exit 1
hg_sandbox hg-test; T="$HG_SANDBOX"; trap 'hg_sandbox_cleanup' EXIT
export HOME="$T/home"; mkdir -p "$HOME"
unset HIVEGUARD_ADD_MAX_MANIFESTS

N=0
fresh() { N=$((N + 1)); TMP="$T/run$N"; mkdir -p "$TMP"; UNCHECKED_REASON=""; UNCHECKED_HINT=""; }
prep() {  # <manager> <cwd>  → RC, plus the PROJ_* variables
  fresh; HG_CWD="$2"; hg_project_prepare "$1"; RC=$?
}
settle() { hg_project_settle "$1"; SR=$?; }
bump() {  # <rel> — simulate the manager writing a lockfile in the copy
  mkdir -p "$(dirname "$PROJ_COPY/$1")"; printf 'changed\n' >> "$PROJ_COPY/$1"
}
listing() {  # every file and link below a folder, relative, sorted, one line
  (cd "$1" && find . \( -type f -o -type l \) | sed 's|^\./||' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')
}
expect() { printf '%s\n' "$@" | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//'; }
treesum() {  # checksum listing of a whole folder (files, links, folders)
  (cd "$1" && find . -print | LC_ALL=C sort | while IFS= read -r p; do
    if [ -L "$p" ]; then printf 'L %s -> %s\n' "$p" "$(readlink "$p")"
    elif [ -f "$p" ]; then printf 'F %s %s\n' "$p" "$(shasum -a 256 < "$p" | cut -c1-64)"
    else printf 'D %s\n' "$p"; fi
  done)
}
sum_of() { shasum -a 256 < "$1" | cut -c1-64; }
w() { mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" > "$1"; }   # write a file
LINKR="is a symbolic link or lies behind one"
NOCHG="reported success but did not change a lockfile; there is no tree from this add to check"
NOCHGH="if everything you named is already in the project there is nothing to add. To look at the project as it is: hiveguard scan"
UVH="the check does not run build code. To look at the project as it is: hiveguard scan"

# --- 1. manifest in the current folder, .git there --------------------------
P="$HOME/t1/app"; mkdir -p "$P/.git"; w "$P/package.json" '{"name":"app"}'
prep npm "$P"
check "1 rc" 0 "$RC"
check "1 mode" project "$PROJ_MODE"
check "1 copy top" "$P" "$PROJ_TOP"
check "1 package folder" . "$PROJ_PKG"
check "1 candidates" . "$PROJ_CANDS"
check "1 copy folder" "$TMP/npm/proj" "$PROJ_COPY"
check "1 working folder = copy top" "$PROJ_COPY" "$PROJ_COPY_CWD"
check "1 copied" "package.json" "$(listing "$PROJ_COPY")"
check "1 settle variables empty after prepare" "|||||" "$PROJ_ROOT|$PROJ_NEW_LOCK|$PROJ_BASE|$PROJ_BASE_SUM|$PROJ_LOCK_NAME|$PROJ_SETTLED"

# --- 2. current folder is src/ below the manifest ----------------------------
mkdir -p "$P/src/deep"; w "$P/src/deep/index.js" 'x'
prep npm "$P/src"
check "2 rc" 0 "$RC"
check "2 copy top is the manifest's folder" "$P" "$PROJ_TOP"
check "2 package folder" . "$PROJ_PKG"
check "2 working folder" "$TMP/npm/proj/src" "$PROJ_COPY_CWD"
truth "2 working folder exists" test -d "$PROJ_COPY_CWD"
check "2 no source copied" "package.json" "$(listing "$PROJ_COPY")"
check "2 settle variables empty after prepare" "|||" "$PROJ_ROOT|$PROJ_NEW_LOCK|$PROJ_BASE|$PROJ_SETTLED"

# --- 3. workspace member: root manifest, lockfile, workspace file, .git -----
R="$HOME/t3/repo"; mkdir -p "$R/.git"
w "$R/package.json" '{"name":"root","workspaces":["packages/*"]}'
w "$R/pnpm-lock.yaml" "lockfileVersion: '9.0'"; w "$R/pnpm-workspace.yaml" "packages: ['packages/*']"
w "$R/packages/a/package.json" '{"name":"a"}'
prep pnpm "$R/packages/a"
check "3 pnpm rc" 0 "$RC"
check "3 pnpm copy top = the root" "$R" "$PROJ_TOP"
check "3 pnpm copy" "package.json packages/a/package.json pnpm-lock.yaml pnpm-workspace.yaml" "$(listing "$PROJ_COPY")"
check "3 pnpm working folder = member in the copy" "$TMP/pnpm/proj/packages/a" "$PROJ_COPY_CWD"
check "3 pnpm package folder" packages/a "$PROJ_PKG"
check "3 pnpm candidates: member and root (workspace file)" "packages/a
." "$PROJ_CANDS"
check "3 pnpm no new lock before the settle" "" "$PROJ_NEW_LOCK"
# npm has no workspace file: the root lockfile marks the top, "workspaces" the candidate
R2="$HOME/t3/npmrepo"; mkdir -p "$R2/.git"
w "$R2/package-lock.json" '{"lockfileVersion":3}'; w "$R2/package.json" '{"workspaces":["m"]}'
w "$R2/m/package.json" '{"name":"m"}'
prep npm "$R2/m"
check "3 npm copy top = the root" "$R2" "$PROJ_TOP"
check "3 npm working folder" "$TMP/npm/proj/m" "$PROJ_COPY_CWD"
check "3 npm candidates: member and root" "m
." "$PROJ_CANDS"
# control: a root manifest without "workspaces" is the top but not a candidate
R4="$HOME/t3/nows"; mkdir -p "$R4/.git"; w "$R4/package.json" '{"name":"tooling"}'; w "$R4/m/package.json" '{}'
prep npm "$R4/m"
check "3 control: root without workspaces → one candidate" "$R4 m" "$PROJ_TOP $PROJ_CANDS"
# control: a member whose root holds no project file is its own top
R3="$HOME/t3/plain"; mkdir -p "$R3/.git" "$R3/m"; w "$R3/m/package.json" '{"name":"m"}'
prep npm "$R3/m"
check "3 control: no root marker → member is the top, one candidate" "$R3/m ." "$PROJ_TOP $PROJ_CANDS"

# --- 4. a manifest above the folder holding .git ------------------------------
# (after P8 a package.json above without "workspaces" is passed over for npm:
# test 48; this one declares a workspace)
A="$HOME/t4"; mkdir -p "$A/inner/.git"; w "$A/inner/package.json" '{}'; w "$A/package.json" '{"workspaces":[]}'
prep npm "$A/inner"
check "4 rc" 1 "$RC"
check "4 reason" "a package.json above the project ($A/package.json) may change what gets installed; not covered" "$UNCHECKED_REASON"
check "4 mode not project" "" "$PROJ_MODE"
rm "$A/package.json"; w "$A/pnpm-workspace.yaml" 'packages: []'
prep pnpm "$A/inner"
check "4 workspace file above (pnpm)" "a pnpm-workspace.yaml above the project ($A/pnpm-workspace.yaml) may change what gets installed; not covered" "$UNCHECKED_REASON"
prep npm "$A/inner"
check "4 control: not a file of npm → no stop" 0 "$RC"
rm "$A/pnpm-workspace.yaml"

# --- 5. no .git anywhere, inside HOME -----------------------------------------
F="$HOME/t5"; mkdir -p "$F/a/b"; w "$F/package.json" '{}'
prep npm "$F/a/b"
check "5 found two levels up" "0 $F" "$RC $PROJ_TOP"
check "5 working folder" "$TMP/npm/proj/a/b" "$PROJ_COPY_CWD"
w "$HOME/package.json" '{"workspaces":["t5"]}'
prep npm "$F/a/b"
check "5 manifest directly in HOME → above stop" "1 a package.json above the project ($HOME/package.json) may change what gets installed; not covered" "$RC $UNCHECKED_REASON"
mkdir -p "$HOME/t5b/x"
prep npm "$HOME/t5b/x"
check "5 HOME manifest, no project below → above stop" "1 a package.json above this folder ($HOME/package.json) may change what gets installed; not covered" "$RC $UNCHECKED_REASON"
prep npm "$HOME"
check "5 current folder = HOME: HOME is never the copy top" "1 a package.json above this folder ($HOME/package.json) may change what gets installed; not covered" "$RC $UNCHECKED_REASON"
rm "$HOME/package.json"
prep npm "$HOME/t5b/x"
check "5 control: without it → none" "0 none" "$RC $PROJ_MODE"

# --- 6. no manifest up to the boundary ----------------------------------------
G="$HOME/t6"; mkdir -p "$G/.git" "$G/x/y"
prep npm "$G/x/y"
check "6 rc" 0 "$RC"
check "6 mode none" none "$PROJ_MODE"
check "6 nothing set" "|||" "$PROJ_COPY|$PROJ_TOP|$PROJ_ROOT|$PROJ_BASE"
truth "6 nothing copied" test ! -e "$TMP/npm"
O="$T/outside/repo"; mkdir -p "$O/.git" "$O/sub"; w "$O/package.json" '{}'
prep npm "$O/sub"
check "6 outside HOME: project bounded by .git" "0 $O" "$RC $PROJ_TOP"

# --- 7. the copy, per manager row (settings and lockfiles of sub-folders) -----
K="$HOME/t7/proj"; mkdir -p "$K/.git"
w "$K/package.json" '{"name":"k","workspaces":["packages/*"]}'
w "$K/packages/a/package.json" '{"name":"a"}'
w "$K/packages/a/pyproject.toml" '[project]
name = "a"'
w "$K/pyproject.toml" '[project]
name = "k"
version = "1.0"'
w "$K/composer.json" '{"require":{"psr/log":"^1.1"},"repositories":[{"type":"vcs","url":"https://example.invalid/x"}]}'
w "$K/composer.lock" '{"packages":[{"name":"psr/log","version":"1.1.4"}],"packages-dev":[]}'
for f in package-lock.json pnpm-lock.yaml yarn.lock bun.lock uv.lock .npmrc .yarnrc bunfig.toml \
         pnpm-workspace.yaml uv.toml .python-version; do w "$K/$f" "$f"; done
w "$K/.yarnrc.yml" 'npmScopes:
  hg:
    npmRegistryServer: "http://127.0.0.1:9/"'
# settings files and a second lockfile in a member folder
for f in .npmrc package-lock.json pnpm-lock.yaml yarn.lock bun.lock uv.lock bunfig.toml .python-version; do
  w "$K/packages/a/$f" "member $f"; done
w "$K/packages/a/.yarnrc.yml" 'npmRegistryServer: "http://127.0.0.1:9/"'
# never copied
w "$K/node_modules/x/package.json" '{}'; w "$K/node_modules/x/pyproject.toml" 'x'
w "$K/vendor/autoload.php" '<?php'; w "$K/vendor/x/composer.json" '{}'
w "$K/.venv/lib/pyproject.toml" 'x'; w "$K/src/index.js" 'x'; w "$K/auth.json" '{}'; w "$K/.env" 'TOKEN=x'
w "$K/.git/package.json" '{}'
truth "7 positive control: the planted files are in the real tree" \
  test -f "$K/node_modules/x/package.json" -a -f "$K/vendor/autoload.php" -a -f "$K/.venv/lib/pyproject.toml" \
       -a -f "$K/src/index.js" -a -f "$K/auth.json" -a -f "$K/.env" -a -f "$K/packages/a/.npmrc"
TREE7="$(treesum "$K")"
prep npm "$K"
check "7 npm" "$(expect .npmrc package-lock.json package.json packages/a/.npmrc packages/a/package-lock.json packages/a/package.json)" "$(listing "$PROJ_COPY")"
prep pnpm "$K"
check "7 pnpm" "$(expect .npmrc package.json packages/a/.npmrc packages/a/package.json packages/a/pnpm-lock.yaml pnpm-lock.yaml pnpm-workspace.yaml)" "$(listing "$PROJ_COPY")"
prep yarn "$K"
check "7 yarn" "$(expect .npmrc .yarnrc .yarnrc.yml package.json packages/a/.npmrc packages/a/.yarnrc.yml packages/a/package.json packages/a/yarn.lock yarn.lock)" "$(listing "$PROJ_COPY")"
prep bun "$K"
check "7 bun" "$(expect .npmrc bun.lock bunfig.toml package.json packages/a/.npmrc packages/a/bun.lock packages/a/bunfig.toml packages/a/package.json)" "$(listing "$PROJ_COPY")"
prep uv "$K"
check "7 uv" "$(expect .python-version packages/a/.python-version packages/a/pyproject.toml packages/a/uv.lock pyproject.toml uv.lock uv.toml)" "$(listing "$PROJ_COPY")"
prep composer "$K"
check "7 composer" "composer.json composer.lock" "$(listing "$PROJ_COPY")"
check "7 composer rc" 0 "$RC"
# npm: a yarn.lock is copied only from a folder without an npm lockfile
w "$K/tools/package.json" '{}'; w "$K/tools/yarn.lock" 'hint'
prep npm "$K"
check "7 npm: yarn.lock beside no npm lockfile is copied" "$(expect .npmrc package-lock.json package.json packages/a/.npmrc packages/a/package-lock.json packages/a/package.json tools/package.json tools/yarn.lock)" "$(listing "$PROJ_COPY")"
check "7 npm: that yarn.lock is not watched" "package-lock.json packages/a/package-lock.json" "$(cut -c66- "$TMP/npm/pre.sums" | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')"
rm -r "$K/tools"
# a settings file that is a symbolic link is not silently left out
mv "$K/.npmrc" "$K/.npmrc.real"; ln -s .npmrc.real "$K/.npmrc"
prep npm "$K"
check "7 symlinked .npmrc stops" "1 the project could not be copied: .npmrc $LINKR" "$RC $UNCHECKED_REASON"
rm "$K/.npmrc"; mv "$K/.npmrc.real" "$K/.npmrc"
mkdir "$K/packages/a/package-lock.json.d"; mv "$K/packages/a/bunfig.toml" "$K/packages/a/bunfig.real"; mkdir "$K/packages/a/bunfig.toml"
prep bun "$K"
check "7 a folder named like a settings file stops" "1 the project could not be copied: packages/a/bunfig.toml is not a regular file" "$RC $UNCHECKED_REASON"
rmdir "$K/packages/a/bunfig.toml" "$K/packages/a/package-lock.json.d"; mv "$K/packages/a/bunfig.real" "$K/packages/a/bunfig.toml"
# the current folder inside a folder the copy skips
prep npm "$K/node_modules/x"
check "7 inside node_modules stops" "1 the project could not be copied: node_modules/x/package.json lies in a folder the check does not copy" "$RC $UNCHECKED_REASON"

# --- 8. stop files, and the same files under another manager -----------------
S="$HOME/t8/proj"; mkdir -p "$S/.git"; w "$S/package.json" '{}'; w "$S/.pnpmfile.cjs" 'module.exports={}'
prep pnpm "$S"
check "8 .pnpmfile.cjs (pnpm)" "1 this project changes resolution with .pnpmfile.cjs; the check does not run project code" "$RC $UNCHECKED_REASON"
prep npm "$S"
check "8 .pnpmfile.cjs under npm: no stop, not copied" "0 package.json" "$RC $(listing "$PROJ_COPY")"
mv "$S/.pnpmfile.cjs" "$S/.pnpmfile.mjs"
prep pnpm "$S"
check "8 .pnpmfile.mjs (pnpm)" "1 this project changes resolution with .pnpmfile.mjs; the check does not run project code" "$RC $UNCHECKED_REASON"
rm "$S/.pnpmfile.mjs"
prep pnpm "$S"
check "8 control: pnpm without a pnpmfile" 0 "$RC"
w "$S/.yarnrc.yml" 'yarnPath: .yarn/releases/yarn-4.19.0.cjs
plugins:
  - path: .yarn/plugins/p.cjs'
prep yarn "$S"
check "8 plugins: in .yarnrc.yml (yarn)" "1 this project changes resolution with .yarnrc.yml (plugins); the check does not run project code" "$RC $UNCHECKED_REASON"
prep npm "$S"
check "8 the same .yarnrc.yml under npm: no stop" 0 "$RC"
w "$S/.yarnrc.yml" 'nodeLinker: node-modules'
prep yarn "$S"
check "8 control: .yarnrc.yml without plugins" 0 "$RC"
w "$S/bun.lockb" 'binary'
prep bun "$S"
check "8 bun.lockb without bun.lock (bun)" "1 this project's lockfile is the binary bun.lockb, which the scanner cannot read; not covered" "$RC $UNCHECKED_REASON"
prep npm "$S"
check "8 bun.lockb under npm: no stop" 0 "$RC"
w "$S/bun.lock" '{}'
prep bun "$S"
check "8 control: bun.lockb with bun.lock" 0 "$RC"
check "8 both bun lockfiles copied (bun.lockb is watched)" "bun.lock bun.lockb package.json" "$(listing "$PROJ_COPY")"
mkdir -p "$S/pkg"; w "$S/pkg/package.json" '{}'; w "$S/pkg/.pnpmfile.cjs" 'x'; rm -f "$S/bun.lockb" "$S/bun.lock"
prep pnpm "$S/pkg"
check "8 pnpmfile in the current member folder" "1 this project changes resolution with pkg/.pnpmfile.cjs; the check does not run project code" "$RC $UNCHECKED_REASON"
prep pnpm "$S"
check "8 pnpmfile in a member folder, current folder = root" "1 this project changes resolution with pkg/.pnpmfile.cjs; the check does not run project code" "$RC $UNCHECKED_REASON"
rm "$S/pkg/.pnpmfile.cjs"
w "$S/pkg/.yarnrc.yml" 'plugins:
  - path: p.cjs'
mkdir -p "$S/other"; w "$S/other/package.json" '{}'
prep yarn "$S"
check "8 plugins: in a member .yarnrc.yml, current folder = root" "1 this project changes resolution with pkg/.yarnrc.yml (plugins); the check does not run project code" "$RC $UNCHECKED_REASON"
prep yarn "$S/other"
check "8 plugins: in a member .yarnrc.yml, current folder = another member" "1 this project changes resolution with pkg/.yarnrc.yml (plugins); the check does not run project code" "$RC $UNCHECKED_REASON"
w "$S/pkg/.yarnrc.yml" 'nodeLinker: pnp'
prep yarn "$S/other"
check "8 control: member .yarnrc.yml without plugins" 0 "$RC"

# --- 9. npm-shrinkwrap.json: the baseline through the settle ------------------
W="$HOME/t9/proj"; mkdir -p "$W/.git"; w "$W/package.json" '{}'; w "$W/npm-shrinkwrap.json" '{"shrink":1}'
prep npm "$W"
check "9 nothing chosen at prepare" "0 ||" "$RC $PROJ_BASE|$PROJ_NEW_LOCK|$PROJ_LOCK_NAME"
bump npm-shrinkwrap.json; settle npm
check "9 settle" 0 "$SR"
check "9 baseline under the name package-lock.json" "$TMP/npm/before/package-lock.json" "$PROJ_BASE"
truth "9 baseline = the original shrinkwrap" cmp -s "$W/npm-shrinkwrap.json" "$PROJ_BASE"
check "9 baseline checksum" "$(sum_of "$W/npm-shrinkwrap.json")" "$PROJ_BASE_SUM"
check "9 lock name" npm-shrinkwrap.json "$PROJ_LOCK_NAME"
check "9 the lockfile npm wrote in the copy" "$TMP/npm/proj/npm-shrinkwrap.json" "$PROJ_NEW_LOCK"
check "9 where line folder" "$W" "$PROJ_ROOT"
check "9 settled" 1 "$PROJ_SETTLED"
w "$W/package-lock.json" '{"lock":1}'
prep npm "$W"
check "9 both present: both copied" "npm-shrinkwrap.json package-lock.json package.json" "$(listing "$PROJ_COPY")"
bump npm-shrinkwrap.json; settle npm
truth "9 both present, npm rewrote the shrinkwrap: baseline = shrinkwrap" cmp -s "$W/npm-shrinkwrap.json" "$PROJ_BASE"
prep npm "$W"; bump package-lock.json; settle npm
truth "9 both present, npm rewrote package-lock.json: baseline = that file" cmp -s "$W/package-lock.json" "$PROJ_BASE"
check "9 its name" "package-lock.json $TMP/npm/before/package-lock.json" "$PROJ_LOCK_NAME $PROJ_BASE"

# --- 10. lockfile present: the baseline -----------------------------------------
L="$HOME/t10/proj"; mkdir -p "$L/.git"; w "$L/package.json" '{}'; w "$L/yarn.lock" '# yarn lockfile v1'
prep yarn "$L"; bump yarn.lock; settle yarn
check "10 settle" 0 "$SR"
check "10 baseline path" "$TMP/yarn/before/yarn.lock" "$PROJ_BASE"
truth "10 baseline equals the original" cmp -s "$L/yarn.lock" "$PROJ_BASE"
check "10 baseline checksum" "$(sum_of "$L/yarn.lock")" "$PROJ_BASE_SUM"
check "10 hg_sum agrees with shasum" "$(sum_of "$L/yarn.lock")" "$(hg_sum "$L/yarn.lock")"
truth "10 baseline is not the new lock" test "$PROJ_BASE" != "$PROJ_NEW_LOCK"
printf 'changed again\n' >> "$PROJ_NEW_LOCK"
check "10 baseline unchanged after the copy's lockfile changed" "$PROJ_BASE_SUM" "$(sum_of "$PROJ_BASE")"
for m in npm pnpm bun uv composer; do
  case $m in npm) lf=package-lock.json; mf=package.json ;; pnpm) lf=pnpm-lock.yaml; mf=package.json ;;
             bun) lf=bun.lock; mf=package.json ;; uv) lf=uv.lock; mf=pyproject.toml ;;
             composer) lf=composer.lock; mf=composer.json ;; esac
  B="$HOME/t10/$m"; mkdir -p "$B/.git"
  if [ $m = composer ]; then w "$B/$mf" '{}'; w "$B/$lf" '{"packages":[{"name":"a/b","version":"1.0.0"}]}'
  elif [ $m = uv ]; then w "$B/$mf" '[project]
name = "x"'; w "$B/$lf" "lock of $m"
  else w "$B/$mf" '{"name":"x"}'; w "$B/$lf" "lock of $m"; fi
  prep $m "$B"; bump "$lf"; settle $m
  check "10 $m baseline" "0 0 $TMP/$m/before/$lf $(sum_of "$B/$lf") $B" "$RC $SR $PROJ_BASE $PROJ_BASE_SUM $PROJ_ROOT"
done
w "$HOME/t10/composer/composer.lock" '{"packages":[],"packages-dev":[]}'
prep composer "$HOME/t10/composer"; bump composer.lock; settle composer
check "10 composer lock listing no package: no baseline (D§5.7)" "0 0 |composer.lock" "$RC $SR $PROJ_BASE|$PROJ_LOCK_NAME"
w "$HOME/t10/composer/composer.lock" 'not json'
prep composer "$HOME/t10/composer"
check "10 composer lock that is not JSON" "1 the project could not be copied: composer.lock could not be read" "$RC ${UNCHECKED_REASON% (*}"

# --- 11. no lockfile -------------------------------------------------------------
prep npm "$P"; bump package-lock.json; settle npm
check "11 new lockfile accepted" "0 $TMP/npm/proj/package-lock.json package-lock.json" "$SR $PROJ_NEW_LOCK $PROJ_LOCK_NAME"
check "11 no baseline" "|" "$PROJ_BASE|$PROJ_BASE_SUM"
truth "11 no before folder" test ! -e "$TMP/npm/before"

# --- 12. the manifest limit --------------------------------------------------------
M="$HOME/t12/proj"; mkdir -p "$M/.git"; w "$M/package.json" '{}'
for i in 1 2 3; do w "$M/p$i/package.json" '{}'; done
HIVEGUARD_ADD_MAX_MANIFESTS=3; prep npm "$M"
check "12 more than the limit" "1 the project has more than 3 package.json files; not covered" "$RC $UNCHECKED_REASON"
HIVEGUARD_ADD_MAX_MANIFESTS=4; prep npm "$M"
check "12 control: at the limit" 0 "$RC"
unset HIVEGUARD_ADD_MAX_MANIFESTS

# --- 13. hg_project_verify ------------------------------------------------------------
V="$HOME/t13/proj"; mkdir -p "$V/.git"; w "$V/package.json" '{}'; w "$V/package-lock.json" '{"v":1}'
w "$V/m/package.json" '{"name":"m"}'
NC="internal: the resolver did not confirm where the lockfile was written"
prep npm "$V"; hg_project_verify; vr=$?
check "13 before a settle → refused" "1 $NC" "$vr $UNCHECKED_REASON"
bump package-lock.json; settle npm; hg_project_verify; vr=$?
check "13 settled, untouched → 0" "0 0" "$SR $vr"
settle npm
check "13 settle twice → internal" "1 internal: the lockfile was already settled" "$SR $UNCHECKED_REASON"
printf ' ' >> "$V/package-lock.json"
hg_project_verify; vr=$?
check "13 lockfile changed" "1 internal: package-lock.json in your project changed during the check" "$vr $UNCHECKED_REASON"
w "$V/package-lock.json" '{"v":1}'
prep npm "$V"; bump package-lock.json; settle npm; printf ' ' >> "$V/m/package.json"
hg_project_verify; vr=$?
check "13 a manifest changed" "1 internal: m/package.json in your project changed during the check" "$vr $UNCHECKED_REASON"
w "$V/m/package.json" '{"name":"m"}'
prep npm "$V"; bump package-lock.json; settle npm; printf ' ' >> "$V/package.json"
hg_project_verify; vr=$?
check "13 the root manifest changed" "1 internal: package.json in your project changed during the check" "$vr $UNCHECKED_REASON"
w "$V/package.json" '{}'
prep npm "$V"; bump package-lock.json; settle npm; rm "$V/m/package.json"
hg_project_verify; vr=$?
check "13 a manifest removed" "1 internal: m/package.json in your project changed during the check" "$vr $UNCHECKED_REASON"
w "$V/m/package.json" '{"name":"m"}'
prep npm "$P"; bump package-lock.json; settle npm; w "$P/package-lock.json" '{}'
hg_project_verify; vr=$?
check "13 a lockfile appeared" "1 internal: package-lock.json appeared in your project during the check" "$vr $UNCHECKED_REASON"
rm "$P/package-lock.json"
prep npm "$P"; bump package-lock.json; settle npm; hg_project_verify; vr=$?
check "13 control after removing it" 0 "$vr"
SUMS13="$PROJ_SUMS"; PROJ_SUMS=""; hg_project_verify; vr=$?
check "13 no record → refused" "1 internal: the project's checksums were not recorded" "$vr $UNCHECKED_REASON"
PROJ_SUMS="$SUMS13"; PROJ_SETTLED=1; PROJ_MODE=""; hg_project_verify; vr=$?
check "13 no mode → refused" "1 internal: the project's checksums were not recorded" "$vr $UNCHECKED_REASON"
fresh; HG_CWD="$P"; _hgp_reset; settle npm
check "13 settle before prepare → internal" "1 internal: settle without a project copy for 'npm'" "$SR $UNCHECKED_REASON"
prep npm "$P"; bump package-lock.json; settle pnpm
check "13 settle for another manager → internal" "1 internal: settle without a project copy for 'pnpm'" "$SR $UNCHECKED_REASON"
prep npm "$G/x/y"; settle npm
check "13 settle after a 'none' prepare without the empty project → internal" "1 internal: settle without a project copy for 'npm'" "$SR $UNCHECKED_REASON"

# --- 14. Composer: the current folder only ----------------------------------------------
C="$HOME/t14/proj"; mkdir -p "$C/.git" "$C/sub"; w "$C/composer.json" '{}'
prep composer "$C/sub"
check "14 composer.json only above → none, no stop" "0 none " "$RC $PROJ_MODE $UNCHECKED_REASON"
prep composer "$C"
check "14 control: in the current folder → project" "0 project $C . ." "$RC $PROJ_MODE $PROJ_TOP $PROJ_PKG $PROJ_CANDS"
w "$C/sub/composer.json" '{}'; w "$HOME/composer.json" '{}'
prep composer "$C/sub"
check "14 composer: no above stop" "0 project $C/sub" "$RC $PROJ_MODE $PROJ_TOP"
prep composer "$HOME"
check "14 H3: current folder = HOME with composer.json → project" "0 project $HOME" "$RC $PROJ_MODE $PROJ_TOP"
check "14 H3: only composer.json copied" "composer.json" "$(listing "$PROJ_COPY")"
bump composer.lock; settle composer; hg_project_verify; vr=$?
check "14 H3: settle and verify in HOME" "0 0 $HOME" "$SR $vr $PROJ_ROOT"
rm "$HOME/composer.json"
prep composer "$HOME"
check "14 H3: HOME without composer.json → none" "0 none" "$RC $PROJ_MODE"

# --- 15. the real project is not written --------------------------------------------------
for m in npm pnpm yarn bun uv composer; do
  prep $m "$K"; hg_project_verify
  prep $m "$K/packages/a"; hg_project_verify
done
check "15 the whole real tree identical after prepare and verify (all managers)" "$TREE7" "$(treesum "$K")"
printf 'x' >> "$K/src/index.js"
truth "15 positive control: the listing sees a change" test "$TREE7" != "$(treesum "$K")"

# --- 16. hg_project_empty ------------------------------------------------------------------
for m in npm pnpm yarn bun; do
  fresh; hg_project_empty $m; RC=$?
  check "16 $m empty project" "0 package.json" "$RC $(listing "$PROJ_COPY")"
  check "16 $m package.json" '{"name":"hiveguard-resolve","private":true}' "$(cat "$PROJ_COPY/package.json")"
done
check "16 bun paths" "$TMP/bun/proj $TMP/bun/proj . none" "$PROJ_COPY $PROJ_COPY_CWD $PROJ_CANDS $PROJ_MODE"
fresh; hg_project_empty composer; RC=$?
check "16 composer empty folder" "0 " "$RC $(listing "$PROJ_COPY")"
fresh; hg_project_empty uv; RC=$?
check "16 uv has no empty project" 1 "$RC"
fresh; hg_project_empty npm; hg_project_verify; vr=$?
check "16 verify before the settle → refused" "1 $NC" "$vr $UNCHECKED_REASON"
bump package-lock.json; settle npm; hg_project_verify; vr=$?
check "16 npm: new package-lock.json accepted" "0 $TMP/npm/proj/package-lock.json" "$SR $PROJ_NEW_LOCK"
check "16 npm: no baseline, no where folder, verify passes" "||0" "$PROJ_BASE|$PROJ_ROOT|$vr"
fresh; hg_project_empty npm; settle npm
check "16 empty project, nothing written → not checked" "1 npm $NOCHG" "$SR $UNCHECKED_REASON"

# --- 17. uv: the content stops ------------------------------------------------------------
U="$HOME/t17/proj"; mkdir -p "$U/.git"
uvcase() {  # <label> <root pyproject> [<member pyproject>]
  rm -rf "$U/member"; w "$U/pyproject.toml" "$2"
  [ -n "${3:-}" ] && w "$U/member/pyproject.toml" "$3"
  prep uv "$U"
}
DYNR="this project computes its own metadata at build time ('dynamic' in"
ESCR="writes text with escaped characters; the check cannot rule out that it declares 'dynamic' that way"
uvcase root '[project]
name = "u"
dynamic = ["version"]'
check "17 root dynamic" "1 $DYNR $U/pyproject.toml); uv would have to run the project's build to resolve it" "$RC $UNCHECKED_REASON"
check "17 hint" "$UVH" "$UNCHECKED_HINT"
uvcase member '[project]
name = "u"
version = "1"' '[project]
name = "m"
dynamic = ["version"]'
check "17 member dynamic" "1 $DYNR $U/member/pyproject.toml); uv would have to run the project's build to resolve it" "$RC $UNCHECKED_REASON"
uvcase nospace '[project]
name = "u"
dynamic=["version"]'
check "17 dynamic= without spaces" 1 "$RC"
uvcase quoted '[project]
name = "u"
"dynamic" = ["version"]'
check "17 quoted key \"dynamic\"" 1 "$RC"
for esc in '\u0079' '\U00000079' '\x79'; do
  uvcase escaped "[project]
name = \"u\"
\"d${esc}namic\" = [\"version\"]"
  truth "17 fixture $esc: the file does not contain the letters dynamic" test -z "$(grep dynamic "$U/pyproject.toml")"
  check "17 escaped key d${esc}namic" "1 $U/pyproject.toml $ESCR" "$RC $UNCHECKED_REASON"
  check "17 escaped: hint" "$UVH" "$UNCHECKED_HINT"
done
uvcase backslash '[project]
name = "u"
version = "1"
description = "C:\\users"'
check "17 a doubled backslash before u stops too (recorded over-match)" "1 $U/pyproject.toml $ESCR" "$RC $UNCHECKED_REASON"
w "$U/.python-version" 3.13
uvcase clean '[project]
name = "u"
version = "1.0"
description = "static"'
check "17 without the word → copies" "0 project .python-version pyproject.toml" "$RC $PROJ_MODE $(listing "$PROJ_COPY")"
uvcase noproject '[tool.ruff]
line-length = 100'
check "17 the package folder's file without [project]: copies (P8 R5 d)" "0 project" "$RC $PROJ_MODE"
uvcase spaced '[ "project" ]
name = "u"
version = "1"'
check "17 a spaced, quoted [project] header counts" 0 "$RC"
rm "$U/.python-version"
w "$U/package.json" '{}'; w "$U/pyproject.toml" '[project]
dynamic = ["version"]'
prep npm "$U"
check "17 the same file under npm: no stop" 0 "$RC"

# --- 18. Composer: the local-repository content stop ------------------------------------
Q="$HOME/t18/proj"; mkdir -p "$Q/.git"
w "$Q/composer.json" '{"repositories":[{"type":"vcs","url":"https://example.invalid/a"},{"type":"path","url":"pkgs/*"}]}'
prep composer "$Q"
check "18 list with a path entry" "1 this project takes packages from a local folder (pkgs/*); the check copies only composer.json and composer.lock" "$RC $UNCHECKED_REASON"
w "$Q/composer.json" '{"repositories":{"local":{"type":"artifact","url":"artifacts/"},"packagist.org":false}}'
prep composer "$Q"
check "18 object with an artifact entry" "1 this project takes packages from a local folder (artifacts/); the check copies only composer.json and composer.lock" "$RC $UNCHECKED_REASON"
w "$Q/composer.json" '{"repositories":[{"type":"vcs","url":"https://example.invalid/a"},{"type":"composer","url":"https://repo.example.invalid"}]}'
prep composer "$Q"
check "18 vcs / composer entries only → copies" "0 composer.json" "$RC $(listing "$PROJ_COPY")"
w "$Q/composer.json" '{"repositories":[{"type":"Path","url":"x"}]}'
prep composer "$Q"
check "18 type in another case" 1 "$RC"
w "$Q/composer.json" '{"require": '
prep composer "$Q"
check "18 not JSON → could not be copied" "1 the project could not be copied: composer.json could not be read" "$RC ${UNCHECKED_REASON% (*}"
rm "$Q/composer.json"; ln -s "$C/composer.json" "$Q/composer.json"
prep composer "$Q"
check "18 composer.json that is a link" "1 the project could not be copied: composer.json $LINKR" "$RC $UNCHECKED_REASON"
rm "$Q/composer.json"

# --- 19. yarn: the project's own Yarn is copied, its cache and state are not ------------
Y="$HOME/t19/proj"; mkdir -p "$Y/.git"; w "$Y/package.json" '{}'
w "$Y/.yarnrc.yml" 'yarnPath: .yarn/releases/yarn-4.19.0.cjs'
w "$Y/.yarn/releases/yarn-4.19.0.cjs" '// yarn'
w "$Y/.yarn/cache/left-pad.zip" 'zip'; w "$Y/.yarn/install-state.gz" 'gz'; w "$Y/.pnp.cjs" 'x'
prep yarn "$Y"
check "19 yarn copy" ".yarn/releases/yarn-4.19.0.cjs .yarnrc.yml package.json" "$(listing "$PROJ_COPY")"
prep npm "$Y"
check "19 npm does not copy Yarn's files" "package.json" "$(listing "$PROJ_COPY")"
w "$Y/m/package.json" '{}'; w "$Y/m/.yarnrc.yml" 'yarnPath: .yarn/releases/y.cjs'; w "$Y/m/.yarn/releases/y.cjs" '// y'
prep yarn "$Y/m"
check "19 a member's own Yarn is copied next to its .yarnrc.yml" "$(expect .yarn/releases/yarn-4.19.0.cjs .yarnrc.yml package.json m/.yarn/releases/y.cjs m/.yarnrc.yml m/package.json)" "$(listing "$PROJ_COPY")"
rm -r "$Y/m"

# --- 20. H1: a project nested in a repository whose top has its own manifest ------------
h1() {  # <manager> <repo>
  local m="$1" r="$2"
  mkdir -p "$r/.git" "$r/frontend"
  case $m in
    npm) LF=package-lock.json; SF=.npmrc ;; pnpm) LF=pnpm-lock.yaml; SF=.npmrc ;;
    yarn) LF=yarn.lock; SF=.npmrc ;; bun) LF=bun.lock; SF=.npmrc ;; uv) LF=uv.lock; SF=.python-version ;;
  esac
  if [ "$m" = uv ]; then
    MF=pyproject.toml
    w "$r/pyproject.toml" '[tool.ruff]
line-length = 100'
    w "$r/frontend/pyproject.toml" '[project]
name = "fe"
version = "1"'
  else
    MF=package.json
    w "$r/package.json" '{"name":"tooling","private":true}'
    w "$r/frontend/package.json" '{"name":"frontend"}'
  fi
  w "$r/$LF" "root lock of $m"; w "$r/frontend/$LF" "frontend lock of $m"; w "$r/frontend/$SF" "frontend $SF"
}
for m in npm pnpm yarn bun uv; do
  H="$HOME/t20/$m"; h1 $m "$H"
  prep $m "$H/frontend"
  check "20 $m: project, top = repo" "0 project $H" "$RC $PROJ_MODE $PROJ_TOP"
  check "20 $m: both manifests, both lockfiles, the member's settings" "$(expect $MF $LF frontend/$MF frontend/$LF frontend/$SF)" "$(listing "$PROJ_COPY")"
  check "20 $m: candidates = frontend only" frontend "$PROJ_CANDS"
  bump frontend/$LF; settle $m
  check "20 $m: settle accepts the frontend lockfile" "0 $H/frontend $TMP/$m/proj/frontend/$LF" "$SR $PROJ_ROOT $PROJ_NEW_LOCK"
  truth "20 $m: baseline = the original frontend lockfile" cmp -s "$H/frontend/$LF" "$PROJ_BASE"
done

# --- 21. H1, the manager changed the root lockfile instead --------------------------------
for m in npm pnpm yarn bun uv; do
  H="$HOME/t20/$m"; case $m in npm) LF=package-lock.json ;; pnpm) LF=pnpm-lock.yaml ;; yarn) LF=yarn.lock ;;
    bun) LF=bun.lock ;; uv) LF=uv.lock ;; esac
  prep $m "$H/frontend"; bump $LF; settle $m
  check "21 $m: root lockfile changed → refused" "1 $m wrote its lockfile to $LF, not where this folder's project keeps it; the check cannot tell which project the package goes into" "$SR $UNCHECKED_REASON"
  check "21 $m: nothing handed on" "|||" "$PROJ_NEW_LOCK|$PROJ_BASE|$PROJ_ROOT|$PROJ_SETTLED"
done

# --- 22. settle without any change ----------------------------------------------------------
# (a) a single project with a lockfile, nothing touched: the add changed nothing (P8 R7)
S22="$HOME/t22/single"; mkdir -p "$S22/.git"; w "$S22/package.json" '{"name":"s"}'; w "$S22/package-lock.json" '{"s":1}'
prep npm "$S22"; settle npm
check "22a single project, nothing touched → accepted as no change" "0 1 1" "$SR $PROJ_NOCHANGE $PROJ_SETTLED"
check "22a the copy's lockfile" "$TMP/npm/proj/package-lock.json package-lock.json $S22" "$PROJ_NEW_LOCK $PROJ_LOCK_NAME $PROJ_ROOT"
check "22a baseline under before/" "$TMP/npm/before/package-lock.json $(sum_of "$S22/package-lock.json")" "$PROJ_BASE $PROJ_BASE_SUM"
truth "22a baseline = the original bytes" cmp -s "$S22/package-lock.json" "$PROJ_BASE"
# (b) a workspace member, the lockfile at the root: two candidates
W22="$HOME/t22/ws"; mkdir -p "$W22/.git"
w "$W22/package.json" '{"workspaces":["packages/*"]}'; w "$W22/package-lock.json" '{"v":1}'
w "$W22/packages/a/package.json" '{"name":"a"}'
prep npm "$W22/packages/a"; settle npm
check "22b workspace member, nothing touched" "1 npm $NOCHG" "$SR $UNCHECKED_REASON"
check "22b hint" "$NOCHGH" "$UNCHECKED_HINT"
check "22b nothing handed on" "||" "$PROJ_NOCHANGE|$PROJ_NEW_LOCK|$PROJ_SETTLED"
w "$W22/packages/a/package-lock.json" '{"a":1}'
prep npm "$W22/packages/a"; settle npm
check "22b the member has its own lockfile too, two candidates → still refused" "1 npm $NOCHG" "$SR $UNCHECKED_REASON"
rm "$W22/packages/a/package-lock.json"
# (c) a single project without a lockfile
prep npm "$P"; settle npm
check "22c single project without a lockfile" "1 npm $NOCHG" "$SR $UNCHECKED_REASON"
check "22c hint" "$NOCHGH" "$UNCHECKED_HINT"

# --- 23. a workspace: more than one change, a lockfile gone, node_modules ---------------
WS="$HOME/t23/ws"; mkdir -p "$WS/.git"
w "$WS/package.json" '{"workspaces":["packages/*"]}'; w "$WS/package-lock.json" '{"v":1}'
w "$WS/packages/a/package.json" '{"name":"a"}'
prep npm "$WS/packages/a"
check "23 candidates: member and root" "packages/a
." "$PROJ_CANDS"
bump package-lock.json; bump packages/a/package-lock.json; settle npm
check "23 two changed → refused" 1 "$SR"
has "23 reason" "$UNCHECKED_REASON" "npm changed more than one lockfile ("
has "23 names the root lockfile" "$UNCHECKED_REASON" "package-lock.json"
has "23 names the member lockfile" "$UNCHECKED_REASON" "packages/a/package-lock.json"
has "23 reason end" "$UNCHECKED_REASON" "); the check cannot tell which tree gets installed"
prep npm "$WS/packages/a"; bump package-lock.json; settle npm
check "23 control: only the root lockfile (a candidate) → accepted" "0 $WS" "$SR $PROJ_ROOT"
prep npm "$WS/packages/a"; rm "$PROJ_COPY/package-lock.json"; bump packages/a/package-lock.json; settle npm
check "23 a recorded lockfile deleted from the copy" "1 internal: a lockfile disappeared from the copy (package-lock.json)" "$SR $UNCHECKED_REASON"
prep npm "$WS/packages/a"; mkdir -p "$PROJ_COPY/node_modules/x"; printf '{}\n' > "$PROJ_COPY/node_modules/x/package-lock.json"; settle npm
check "23 a new lockfile inside node_modules only → not counted" "1 npm $NOCHG" "$SR $UNCHECKED_REASON"

# --- 24. M3: symbolic links in the copy area ------------------------------------------------
L1="$HOME/t24/a"; mkdir -p "$L1/.git" "$L1/m"; w "$L1/package.json" '{}'; w "$L1/real.json" '{}'
ln -s ../real.json "$L1/m/package.json"
prep npm "$L1"
check "24 a link named package.json in a member folder" "1 the project could not be copied: m/package.json $LINKR" "$RC $UNCHECKED_REASON"
L2="$HOME/t24/b"; mkdir -p "$L2/.git" "$L2/packages" "$T/elsewhere/b"; w "$L2/package.json" '{"workspaces":["packages/*"]}'
w "$T/elsewhere/b/package.json" '{"name":"b"}'; ln -s "$T/elsewhere/b" "$L2/packages/b"
prep npm "$L2"
check "24 a member folder that is a link" "1 the project could not be copied: packages/b/package.json $LINKR" "$RC $UNCHECKED_REASON"
L3="$HOME/t24/c"; mkdir -p "$L3/.git" "$L3/app"; w "$L3/app/real.json" '{}'; ln -s real.json "$L3/app/package.json"
prep npm "$L3/app"
check "24 a link package.json in the current folder itself" "1 the project could not be copied: package.json $LINKR" "$RC $UNCHECKED_REASON"
L4="$HOME/t24/d"; mkdir -p "$L4/.git" "$L4/a"; w "$L4/package.json" '{}'; ln -s .. "$L4/a/b"
prep npm "$L4"
check "24 a link loop (a/b -> ..)" 1 "$RC"
has "24 link loop: names the path" "$UNCHECKED_REASON" "the project could not be copied: a/b"
has "24 link loop: the link reason" "$UNCHECKED_REASON" "$LINKR"
L5="$HOME/t24/e"; mkdir -p "$L5/.git" "$T/assets"; w "$L5/package.json" '{}'; w "$T/assets/x.png" 'png'
ln -s "$T/assets" "$L5/assets"; ln -s "$T/nowhere" "$L5/dangling"
prep npm "$L5"
check "24 a link to a folder with no watched file, a dangling link → no stop" 0 "$RC"
for m in pnpm yarn bun; do prep $m "$L2"
  check "24 $m: a member folder that is a link" "1 the project could not be copied: packages/b/package.json $LINKR" "$RC $UNCHECKED_REASON"; done
L6="$HOME/t24/f"; mkdir -p "$L6/.git" "$T/pyelse/svc"; w "$L6/pyproject.toml" '[project]
name = "r"
version = "1"'
w "$T/pyelse/svc/pyproject.toml" '[project]'; ln -s "$T/pyelse/svc" "$L6/svc"
prep uv "$L6"
check "24 uv: a member folder that is a link" "1 the project could not be copied: svc/pyproject.toml $LINKR" "$RC $UNCHECKED_REASON"
ln -s "$T/elsewhere/b/package.json" "$L5/.npmrc"
prep npm "$L5"
check "24 a settings file that is a link" "1 the project could not be copied: .npmrc $LINKR" "$RC $UNCHECKED_REASON"
rm "$L5/.npmrc"

# --- 25. H2: settings files above the copy area ---------------------------------------------
H2="$HOME/work"; mkdir -p "$H2/app/.git"; w "$H2/app/package.json" '{}'
w "$H2/app/pyproject.toml" '[project]
name = "app"
version = "1"'
# (after P8: npm, pnpm, bun do not read these above the project — no stop, not
# copied; the yarn and uv rows are copied above the copy: test 43)
for pair in npm:.npmrc pnpm:.npmrc bun:.npmrc bun:bunfig.toml; do
  m="${pair%%:*}"; f="${pair#*:}"
  w "$H2/$f" 'npmScopes: {}'
  prep $m "$H2/app"
  check "25 $m: $f above the project → no stop" "0 project $TMP/$m/proj" "$RC $PROJ_MODE $PROJ_COPY"
  truth "25 $m: $f neither in the copy nor above it" test ! -e "$PROJ_COPY/$f" -a ! -e "$TMP/$m/$f" -a ! -e "$TMP/$m/up"
  rm "$H2/$f"
done
w "$H2/.yarnrc.yml" 'npmScopes: {}'
prep npm "$H2/app"
check "25 .yarnrc.yml above under npm: no stop" 0 "$RC"
rm "$H2/.yarnrc.yml"
for f in .npmrc .yarnrc .yarnrc.yml; do w "$HOME/$f" 'registry=https://registry.npmjs.org/'; done
for m in npm yarn pnpm bun; do
  prep $m "$H2/app"
  check "25 $m: user-level files directly in HOME do not stop" 0 "$RC"
done
rm "$HOME/.yarnrc" "$HOME/.yarnrc.yml"   # $HOME/.npmrc stays for group 27's exception check
w "$HOME/bunfig.toml" 'x'
prep bun "$H2/app"
check "25 bunfig.toml in HOME: bun does not read it above the project → no stop" "0 project" "$RC $PROJ_MODE"
rm "$HOME/bunfig.toml"

# --- 26. uv: .python-version above the top ---------------------------------------------------
PV="$HOME/t26/w"; mkdir -p "$PV/app/.git" "$PV/app/src"; w "$PV/app/pyproject.toml" '[project]
name = "app"
version = "1"'
w "$PV/.python-version" 3.12
prep uv "$PV/app"
check "26 .python-version above, none inside → no stop (P8 R5 c)" "0 project $TMP/uv/proj" "$RC $PROJ_MODE $PROJ_COPY"
truth "26 not copied, nothing above the copy" test ! -e "$PROJ_COPY/.python-version" -a ! -e "$TMP/uv/up" -a ! -e "$TMP/uv/.python-version"
prep npm "$PV/app"
check "26 the same file under npm: no stop" 0 "$RC"
w "$PV/app/src/.python-version" 3.13
prep uv "$PV/app"
check "26 one in a sub-folder → no stop, copied there" "0 project" "$RC $PROJ_MODE"
truth "26 the sub-folder file is in the copy" test -f "$PROJ_COPY/src/.python-version"

# --- 27. no project, a settings file here or above -----------------------------------------
NP="$HOME/t27/repo"; mkdir -p "$NP/.git" "$NP/x"
w "$NP/x/.npmrc" 'registry=http://127.0.0.1:9/'
prep npm "$NP/x"
check "27 .npmrc in the current folder" "1 a .npmrc in $NP/x may change what gets installed, and there is no project here to copy it with; not covered" "$RC $UNCHECKED_REASON"
rm "$NP/x/.npmrc"; w "$HOME/t27/.npmrc" 'x'
prep npm "$NP/x"
check "27 .npmrc in a folder above" "1 a .npmrc in $HOME/t27 may change what gets installed, and there is no project here to copy it with; not covered" "$RC $UNCHECKED_REASON"
prep pnpm "$NP/x"
check "27 the same for pnpm" 1 "$RC"
rm "$HOME/t27/.npmrc"; w "$NP/.yarnrc.yml" 'x'
prep yarn "$NP/x"
check "27 yarn: .yarnrc.yml above" "1 a .yarnrc.yml in $NP may change what gets installed, and there is no project here to copy it with; not covered" "$RC $UNCHECKED_REASON"
rm "$NP/.yarnrc.yml"
prep npm "$NP/x"
check "27 control: only the user-level HOME/.npmrc → none" "0 none" "$RC $PROJ_MODE"
w "$NP/x/package-lock.json" '{}'
prep npm "$NP/x"
check "27 a lockfile in the current folder without a manifest" "1 a package-lock.json above this folder ($NP/x/package-lock.json) may change what gets installed; not covered" "$RC $UNCHECKED_REASON"
rm "$NP/x/package-lock.json"
rm "$HOME/.npmrc"

# --- 28. stop 4: files above hiveguard's temporary folder ----------------------------------
TX="$T/x"; mkdir -p "$TX/tmp"
TMPR="above hiveguard's temporary folder"
TMPH="remove that file, or point TMPDIR at another folder"
tx() {  # <manager> <cwd> — prepare with TMP below $TX
  rm -rf "$TX/tmp"; mkdir -p "$TX/tmp"; TMP="$TX/tmp"; HG_CWD="$2"; UNCHECKED_REASON=""; UNCHECKED_HINT=""
  hg_project_prepare "$1"; RC=$?
}
tx_stop() {  # <label> <manager> <cwd> <file> — the stop 4 reason, also for the empty project
  tx "$2" "$3"
  check "28 $1: prepare" "1 a $4 $TMPR ($TX/$4) would change what the check resolves; not covered" "$RC $UNCHECKED_REASON"
  check "28 $1: hint" "$TMPH" "$UNCHECKED_HINT"
  if [ "$2" != uv ]; then
    rm -rf "$TX/tmp"; mkdir -p "$TX/tmp"; UNCHECKED_REASON=""; UNCHECKED_HINT=""; hg_project_empty "$2"; RC=$?
    check "28 $1: empty project" "1 a $4 $TMPR ($TX/$4) would change what the check resolves; not covered" "$RC $UNCHECKED_REASON"
    truth "28 $1: nothing made" test ! -e "$TX/tmp/$2"
  fi
  tx "$2" "$G/x/y"
  check "28 $1: prepare outside a project" 1 "$RC"
}
# .npmrc: yarn reads it from above (stop), npm, pnpm, bun do not (P8 R1 e, R2 c, R4)
w "$TX/.npmrc" 'x'
tx_stop "yarn .npmrc" yarn "$P" .npmrc
for m in npm pnpm bun; do tx $m "$P"; check "28 $m: .npmrc above the temp folder → no stop" 0 "$RC"; done
rm "$TX/.npmrc"; w "$TX/uv.toml" 'x'
tx_stop "uv uv.toml" uv "$PV/app" uv.toml
rm "$TX/uv.toml"
# package.json without "workspaces": passed over by npm, pnpm, bun; yarn stops
w "$TX/package.json" '{"name":"tools"}'
for m in npm pnpm bun; do tx $m "$P"; check "28 $m: package.json without workspaces above → no stop" 0 "$RC"; done
tx_stop "yarn package.json" yarn "$P" package.json
# with "workspaces": a stop for all four
w "$TX/package.json" '{"workspaces":["a"]}'
for m in npm pnpm yarn bun; do tx_stop "$m package.json with workspaces" $m "$P" package.json; done
rm "$TX/package.json"; rm -rf "$TX/tmp"; mkdir -p "$TX/tmp"; w "$TX/.npmrc" 'x'
HG_CWD="$C"; hg_project_prepare composer; RC=$?
check "28 composer: .npmrc is not Composer's → no stop" 0 "$RC"
rm -rf "$TX/tmp"; mkdir -p "$TX/tmp"; w "$TX/composer.json" '{}'; hg_project_prepare composer; RC=$?
check "28 composer: composer.json above the temp folder" "1 a composer.json $TMPR ($TX/composer.json) would change what the check resolves; not covered" "$RC $UNCHECKED_REASON"
rm -rf "$TX"

# --- 29. M1: a pnpm hook file named by path ----------------------------------------------
PH="$HOME/t29/p"; mkdir -p "$PH/.git"; w "$PH/package.json" '{}'
HOOKR="the check does not run project code"
w "$PH/pnpm-workspace.yaml" 'packages: []
pnpmfile: hooks/pf.cjs'
prep pnpm "$PH"
check "29 pnpmfile: in pnpm-workspace.yaml" "1 this project names a pnpm hook file in pnpm-workspace.yaml (pnpmfile); $HOOKR" "$RC $UNCHECKED_REASON"
rm "$PH/pnpm-workspace.yaml"
for line in 'pnpmfile=x.cjs' 'global-pnpmfile=/x.cjs' 'PNPMFILE=x.cjs'; do
  w "$PH/.npmrc" "registry=https://registry.npmjs.org/
$line"
  prep pnpm "$PH"
  check "29 $line in .npmrc" "1 this project names a pnpm hook file in .npmrc (pnpmfile); $HOOKR" "$RC $UNCHECKED_REASON"
done
w "$PH/.npmrc" '# pnpmfile=x.cjs
  ; pnpmfile=y.cjs
registry=https://registry.npmjs.org/'
prep pnpm "$PH"
check "29 the word only in comment lines → no stop" 0 "$RC"
w "$PH/.npmrc" 'pnpmfile=x.cjs'
prep npm "$PH"
check "29 the same .npmrc under npm → no stop" 0 "$RC"
rm "$PH/.npmrc"; w "$PH/m/package.json" '{}'; w "$PH/m/.npmrc" 'pnpmfile=m.cjs'
prep pnpm "$PH"
check "29 in a member .npmrc" "1 this project names a pnpm hook file in m/.npmrc (pnpmfile); $HOOKR" "$RC $UNCHECKED_REASON"
rm -r "$PH/m"

# --- 30. M4: uv files without a [project] table --------------------------------------------
U3="$HOME/t30/a"; mkdir -p "$U3/.git"; w "$U3/pyproject.toml" '[project]
name = "r"
version = "1"
[tool.uv.workspace]
members = ["m"]'
w "$U3/m/pyproject.toml" '[build-system]
requires = ["setuptools"]'
# (after P8 R5 d every row copies: uv's own --no-build refuses such a project)
prep uv "$U3"
check "30 member with only [build-system] → copies" "0 project" "$RC $PROJ_MODE"
truth "30 the reason text is gone" test -z "$(grep -F 'no [project] table' "$HG/bin/add-project.sh")"
U4="$HOME/t30/b"; mkdir -p "$U4/.git"; w "$U4/pyproject.toml" '[tool.uv.workspace]
members = ["m"]'
w "$U4/m/pyproject.toml" '[project]
name = "m"
version = "1"'
prep uv "$U4/m"
check "30 a root with only [tool.uv.workspace] → copies" "0 m
." "$RC $PROJ_CANDS"
U5="$HOME/t30/c"; mkdir -p "$U5/.git"; w "$U5/pyproject.toml" '[tool.ruff]
line-length = 100'
w "$U5/svc/pyproject.toml" '[project]
name = "svc"
version = "1"'
prep uv "$U5/svc"
check "30 a tool-settings file above a nested static project → copies" "0 $U5 svc" "$RC $PROJ_TOP $PROJ_CANDS"
w "$U5/pyproject.toml" '[tool.ruff]
line-length = 100
[build-system]
requires = ["setuptools"]'
prep uv "$U5/svc"
check "30 the same top file with [build-system] → copies" "0 $U5 svc" "$RC $PROJ_TOP $PROJ_CANDS"
w "$U5/svc/sub/pyproject.toml" '[tool.black]'
w "$U5/pyproject.toml" '[tool.ruff]'
prep uv "$U5/svc"
check "30 a file below the package folder without [project] → copies" "0 project" "$RC $PROJ_MODE"
truth "30 that file is in the copy" test -f "$PROJ_COPY/svc/sub/pyproject.toml"

# --- 31. npm stop 7: node_modules without package.json -----------------------------------
N7="$HOME/t31/p"; mkdir -p "$N7/.git" "$N7/src/node_modules" "$N7/src/deep"; w "$N7/package.json" '{}'
NMR="may make npm install there instead of in this project; not covered"
prep npm "$N7/src/deep"
check "31 between the current folder and the package folder" "1 a node_modules folder without a package.json ($N7/src/node_modules) $NMR" "$RC $UNCHECKED_REASON"
prep pnpm "$N7/src/deep"
check "31 not a stop for pnpm" 0 "$RC"
w "$N7/src/package.json" '{}'; w "$N7/src/package-lock.json" '{}'   # (M3b: node_modules needs a lockfile beside it)
prep npm "$N7/src/deep"
check "31 with src/package.json: src is the package folder" "0 src" "$RC $PROJ_PKG"
N8="$HOME/t31/q"; mkdir -p "$N8/.git" "$N8/x/node_modules"
prep npm "$N8/x"
check "31 outside a project, up to the boundary" "1 a node_modules folder without a package.json ($N8/x/node_modules) $NMR" "$RC $UNCHECKED_REASON"

# --- 32. bun: bun.lockb in candidate folders; a changed bun.lockb ---------------------------
BUNR="this project's lockfile is the binary bun.lockb, which the scanner cannot read; not covered"
B1="$HOME/t32/a"; mkdir -p "$B1/.git"; w "$B1/package.json" '{"workspaces":["packages/*"]}'; w "$B1/bun.lockb" 'bin'
w "$B1/packages/m/package.json" '{}'; w "$B1/packages/m/bun.lock" '{}'
prep bun "$B1/packages/m"
check "32 bun.lockb only at the workspace root (a candidate)" "1 $BUNR" "$RC $UNCHECKED_REASON"
B2="$HOME/t32/b"; mkdir -p "$B2/.git"; w "$B2/package.json" '{}'; w "$B2/bun.lock" '{}'
w "$B2/tools/x/package.json" '{}'; w "$B2/tools/x/bun.lockb" 'bin'
prep bun "$B2"
check "32 bun.lockb only in a nested folder that is not a candidate" 0 "$RC"
B3="$HOME/t32/c"; mkdir -p "$B3/.git"; w "$B3/package.json" '{}'; w "$B3/bun.lock" '{}'; w "$B3/bun.lockb" 'bin'
prep bun "$B3"; bump bun.lockb; settle bun
check "32 settle: a changed bun.lockb" "1 $BUNR" "$SR $UNCHECKED_REASON"

# --- 33. yarn: links around the project's own Yarn ----------------------------------------
Y3="$HOME/t33/p"; mkdir -p "$Y3/.git" "$T/ystore/releases"; w "$Y3/package.json" '{}'
w "$Y3/.yarnrc.yml" 'yarnPath: .yarn/releases/y.cjs'; w "$T/ystore/releases/y.cjs" '// y'
ln -s "$T/ystore" "$Y3/.yarn"
prep yarn "$Y3"
check "33 .yarn is a link" "1 the project could not be copied: .yarn $LINKR" "$RC $UNCHECKED_REASON"
rm "$Y3/.yarn"; mkdir "$Y3/.yarn"; ln -s "$T/ystore/releases" "$Y3/.yarn/releases"
prep yarn "$Y3"
check "33 .yarn/releases is a link" "1 the project could not be copied: .yarn/releases $LINKR" "$RC $UNCHECKED_REASON"
rm "$Y3/.yarn/releases"; mkdir "$Y3/.yarn/releases"; ln -s "$T/ystore/releases/y.cjs" "$Y3/.yarn/releases/y.cjs"
prep yarn "$Y3"
check "33 a file in .yarn/releases is a link" "1 the project could not be copied: .yarn/releases/y.cjs $LINKR" "$RC $UNCHECKED_REASON"
rm "$Y3/.yarn/releases/y.cjs"; w "$Y3/.yarn/releases/y.cjs" '// y'
prep yarn "$Y3"
check "33 control: a plain file is copied" "0 .yarn/releases/y.cjs .yarnrc.yml package.json" "$RC $(listing "$PROJ_COPY")"

# --- 34. the copy folder exists already ---------------------------------------------------
fresh; mkdir -p "$TMP/npm/proj"; HG_CWD="$P"; hg_project_prepare npm; RC=$?
check "34 prepare" "1 internal: $TMP/npm/proj exists before the copy" "$RC $UNCHECKED_REASON"
fresh; mkdir -p "$TMP/npm/proj"; hg_project_empty npm; RC=$?
check "34 empty project" "1 internal: $TMP/npm/proj exists before the copy" "$RC $UNCHECKED_REASON"

# --- 35. the record check: a checksum that differs between the three reads ----------------
eval "_saved_hg_sum() $(declare -f hg_sum | tail -n +2)"
SUMN="$T/sumcount"
hg_sum() {  # the call number $FLAKY_AT answers a wrong checksum
  local c; c=$(( $(cat "$SUMN" 2>/dev/null || echo 0) + 1 )); echo "$c" > "$SUMN"
  if [ "$c" = "$FLAKY_AT" ]; then echo 0000000000000000000000000000000000000000000000000000000000000000; return 0; fi
  _saved_hg_sum "$1"
}
for FLAKY_AT in 1 2 3; do
  echo 0 > "$SUMN"; prep npm "$V"
  check "35 read $FLAKY_AT of the lockfile differs → refused" "1 internal: package-lock.json in your project changed during the check" "$RC $UNCHECKED_REASON"
done
FLAKY_AT=99; echo 0 > "$SUMN"; prep npm "$V"
check "35 control: all three reads agree" 0 "$RC"
check "35 the record holds one lockfile" "package-lock.json" "$(cut -c66- "$TMP/npm/pre.sums")"
eval "hg_sum() $(declare -f _saved_hg_sum | tail -n +2)"

# --- 36. settle: the pre-run copy altered -------------------------------------------------
prep npm "$V"; printf 'tampered\n' >> "$TMP/npm/pre/package-lock.json"; bump package-lock.json; settle npm
check "36 altered pre-run copy" "1 internal: the saved lockfile does not match its record" "$SR $UNCHECKED_REASON"
check "36 nothing handed on" "||" "$PROJ_BASE|$PROJ_SETTLED|$PROJ_BASE_SUM"

# --- 37. odd characters in paths ---------------------------------------------------------
ODD="$HOME/t37/a b 'q' [x] *"
HOMESUM37="$(treesum "$HOME")"
mkdir -p "$ODD/ws/.git" "$ODD/h1/.git"
w "$ODD/ws/package.json" '{"workspaces":["*"]}'; w "$ODD/ws/package-lock.json" '{}'
w "$ODD/ws/-dash/package.json" '{}'; w "$ODD/ws/ü ñ/package.json" '{}'
prep npm "$ODD/ws"
check "37 shape 1: copy top" "0 $ODD/ws" "$RC $PROJ_TOP"
check "37 shape 1: the copy, byte for byte" "$(expect -- -dash/package.json package-lock.json package.json 'ü ñ/package.json' | sed 's/^-- //')" "$(listing "$PROJ_COPY")"
prep npm "$ODD/ws/-dash"
check "37 shape 3: member -dash" "0 -dash
. $TMP/npm/proj/-dash" "$RC $PROJ_CANDS $PROJ_COPY_CWD"
bump package-lock.json; settle npm; hg_project_verify; vr=$?
check "37 shape 3: settle and verify" "0 0 $ODD/ws" "$SR $vr $PROJ_ROOT"
w "$ODD/h1/package.json" '{}'; w "$ODD/h1/package-lock.json" '{}'
w "$ODD/h1/ü ñ/package.json" '{}'; w "$ODD/h1/ü ñ/package-lock.json" '{"own":1}'; w "$ODD/h1/ü ñ/.npmrc" 'x'
prep npm "$ODD/h1/ü ñ"
check "37 shape 20: candidates" "0 ü ñ" "$RC $PROJ_CANDS"
bump "ü ñ/package-lock.json"; settle npm; hg_project_verify; vr=$?
check "37 shape 20: settle and verify" "0 0 $ODD/h1/ü ñ" "$SR $vr $PROJ_ROOT"
truth "37 shape 20: baseline = the member lockfile" cmp -s "$ODD/h1/ü ñ/package-lock.json" "$PROJ_BASE"
rm -rf "$HOME/t37"
check "37 nothing created outside the temp folders" "$HOMESUM37" "$(treesum "$HOME")"

# --- 38. outside HOME without .git -------------------------------------------------------
OUT="$T/out"; mkdir -p "$OUT/a/b"; w "$OUT/a/package.json" '{}'
prep npm "$OUT/a/b"
check "38 project, top = a" "0 project $OUT/a" "$RC $PROJ_MODE $PROJ_TOP"
w "$OUT/package.json" '{}'
prep npm "$OUT/a/b"
check "38 a manifest in out → top = out" "0 $OUT" "$RC $PROJ_TOP"
rm "$OUT/package.json" "$OUT/a/package.json"
prep npm "$OUT/a/b"
check "38 none at all → none" "0 none" "$RC $PROJ_MODE"

# --- 39. no usable temp folder -----------------------------------------------------------
TLIST="$(ls -A "$T")"
for how in unset file; do
  if [ $how = unset ]; then unset TMP; else TMP="$T/afile"; : > "$TMP"; fi
  HG_CWD="$P"; hg_project_prepare npm; RC=$?
  check "39 TMP $how: prepare" "1 internal: no temp folder for the project copy" "$RC $UNCHECKED_REASON"
  hg_project_empty npm; RC=$?
  check "39 TMP $how: empty" "1 internal: no temp folder for the project copy" "$RC $UNCHECKED_REASON"
  hg_project_settle npm; RC=$?
  check "39 TMP $how: settle" "1 internal: no temp folder for the project copy" "$RC $UNCHECKED_REASON"
  [ $how = file ] && rm "$TMP"
done
check "39 nothing created" "$TLIST" "$(ls -A "$T")"

# --- 40. verify: something appeared in the real project ---------------------------------
AP="$HOME/t40/p"; mkdir -p "$AP/.git" "$AP/sub"; w "$AP/package.json" '{}'; w "$AP/package-lock.json" '{}'
prep npm "$AP/sub"; bump package-lock.json; settle npm; mkdir "$AP/node_modules"
hg_project_verify; vr=$?
check "40 node_modules in the package folder" "1 internal: node_modules appeared in your project during the check" "$vr $UNCHECKED_REASON"
rmdir "$AP/node_modules"
prep yarn "$AP/sub"; w "$PROJ_COPY/yarn.lock" 'new'; settle yarn; w "$AP/sub/yarn.lock" 'x'
hg_project_verify; vr=$?
check "40 a new yarn.lock in the current folder" "1 internal: sub/yarn.lock appeared in your project during the check" "$vr $UNCHECKED_REASON"
prep npm "$AP/sub"; bump package-lock.json; settle npm; hg_project_verify; vr=$?
check "40 one that existed before prepare → no failure" "0 0" "$SR $vr"
rm "$AP/sub/yarn.lock"
prep uv "$HOME/t20/uv/frontend"; bump frontend/uv.lock; settle uv; mkdir "$HOME/t20/uv/frontend/.venv"
hg_project_verify; vr=$?
check "40 uv: .venv in the package folder" "1 internal: frontend/.venv appeared in your project during the check" "$vr $UNCHECKED_REASON"
rmdir "$HOME/t20/uv/frontend/.venv"

# --- 41. M2: settings below the top are copied at their relative path --------------------
SB="$HOME/t41/p"; mkdir -p "$SB/.git"; w "$SB/package.json" '{"workspaces":["m"]}'
w "$SB/m/package.json" '{}'; w "$SB/m/.npmrc" '@hg:registry=http://127.0.0.1:9/'
prep npm "$SB/m"
truth "41 member .npmrc with a scoped registry, bytes equal" cmp -s "$SB/m/.npmrc" "$PROJ_COPY/m/.npmrc"
w "$SB/pyproject.toml" '[project]
name = "r"
version = "1"
[tool.uv.workspace]
members = ["m"]'
w "$SB/m/pyproject.toml" '[project]
name = "m"
version = "1"'
w "$SB/m/.python-version" '3.11'
prep uv "$SB/m"
truth "41 uv member .python-version, bytes equal" cmp -s "$SB/m/.python-version" "$PROJ_COPY/m/.python-version"

# --- 42. the whole real tree and HOME, before prepare and after settle + verify -------------
for lay in h1 ws; do
  if [ $lay = h1 ]; then D42="$HOME/t20/npm"; C42="$D42/frontend"; L42=frontend/package-lock.json
  else D42="$WS"; C42="$WS/packages/a"; L42=package-lock.json; fi
  S42="$(treesum "$HOME")"
  prep npm "$C42"; bump "$L42"; settle npm; hg_project_verify; vr=$?
  check "42 $lay: settle and verify" "0 0 0" "$RC $SR $vr"
  check "42 $lay: HOME and the project identical" "$S42" "$(treesum "$HOME")"
done

# ===== T11 delta after P8: tests 43-56 (the fix brief's own group 43 is now 57) =====

# --- 43. yarn, uv: settings above the top are copied above the copy -----------------------
R43="$HOME/t43/repo"; mkdir -p "$R43/.git"; w "$R43/app/package.json" '{"name":"app"}'; w "$R43/app/yarn.lock" '# yarn lockfile v1'
for f in .yarnrc.yml .yarnrc .npmrc; do
  w "$R43/$f" '"@hg:registry" "http://127.0.0.1:9/"'
  prep yarn "$R43/app"
  check "43 yarn $f: project, copy under up/" "0 project $TMP/yarn/up/proj $TMP/yarn/up/proj" "$RC $PROJ_MODE $PROJ_COPY $PROJ_COPY_CWD"
  truth "43 yarn $f: the file in the parent of the copy, bytes equal" cmp -s "$R43/$f" "$TMP/yarn/up/$f"
  check "43 yarn $f: nothing else in up/" "$(expect "$f" proj/package.json proj/yarn.lock)" "$(listing "$TMP/yarn/up")"
  truth "43 yarn $f: no proj/ beside up/" test ! -e "$TMP/yarn/proj"
  rm "$R43/$f"
done
w "$R43/.yarnrc.yml" 'npmScopes: {}'
fresh; mkdir -p "$TMP/yarn/up"; HG_CWD="$R43/app"; hg_project_prepare yarn; RC=$?
check "43 up/ exists before prepare" "1 internal: $TMP/yarn/up exists before the copy" "$RC $UNCHECKED_REASON"
rm "$R43/.yarnrc.yml"
U43="$HOME/t43/py"; mkdir -p "$U43/.git"; w "$U43/uv.toml" 'index-url = "http://127.0.0.1:9/"'
w "$U43/svc/pyproject.toml" '[project]
name = "svc"
version = "1"'
prep uv "$U43/svc"
check "43 uv uv.toml: project, copy under up/" "0 project $TMP/uv/up/proj" "$RC $PROJ_MODE $PROJ_COPY"
truth "43 uv uv.toml: bytes equal" cmp -s "$U43/uv.toml" "$TMP/uv/up/uv.toml"
check "43 uv: nothing else in up/" "$(expect uv.toml proj/pyproject.toml)" "$(listing "$TMP/uv/up")"

# --- 44. two levels; the user-level names in HOME are not copied ---------------------------
R44="$HOME/w44"; mkdir -p "$R44/co/app/.git"
w "$R44/.yarnrc.yml" 'npmRegistryServer: "http://127.0.0.1:9/"'; w "$R44/co/.yarnrc" 'registry "http://127.0.0.1:9/"'
w "$R44/co/app/package.json" '{"name":"app"}'; w "$R44/co/app/yarn.lock" '# yarn lockfile v1'
w "$HOME/.yarnrc.yml" 'npmRegistryServer: "http://127.0.0.1:8/"'
prep yarn "$R44/co/app"
check "44 two levels: copy under up/u/" "0 $TMP/yarn/up/u/proj" "$RC $PROJ_COPY"
truth "44 .yarnrc one above proj" cmp -s "$R44/co/.yarnrc" "$TMP/yarn/up/u/.yarnrc"
truth "44 .yarnrc.yml two above proj" cmp -s "$R44/.yarnrc.yml" "$TMP/yarn/up/.yarnrc.yml"
check "44 HOME's .yarnrc.yml not copied, nothing else" "$(expect .yarnrc.yml u/.yarnrc u/proj/package.json u/proj/yarn.lock)" "$(listing "$TMP/yarn/up")"
truth "44 no proj/ beside up/, no settings file beside up/" test ! -e "$TMP/yarn/proj" -a ! -e "$TMP/yarn/.yarnrc.yml" -a ! -e "$TMP/yarn/.yarnrc"

# --- 45. a file above that is a link, a folder, plugins; Yarn's own release above -----------
R45="$HOME/t45/repo"; mkdir -p "$R45/.git"; w "$R45/app/package.json" '{}'
w "$T/y45.yml" 'x'; ln -s "$T/y45.yml" "$R45/.yarnrc.yml"
prep yarn "$R45/app"
check "45 a link above" "1 the project could not be copied: $R45/.yarnrc.yml is a symbolic link" "$RC $UNCHECKED_REASON"
rm "$R45/.yarnrc.yml"; mkdir "$R45/.yarnrc"
prep yarn "$R45/app"
check "45 a folder above" "1 the project could not be copied: $R45/.yarnrc is not a regular file" "$RC $UNCHECKED_REASON"
rmdir "$R45/.yarnrc"; w "$R45/.yarnrc.yml" 'plugins:
  - path: .yarn/plugins/p.cjs'
prep yarn "$R45/app"
check "45 plugins in a .yarnrc.yml above" "1 this project changes resolution with $R45/.yarnrc.yml (plugins); the check does not run project code" "$RC $UNCHECKED_REASON"
w "$R45/.yarnrc.yml" 'yarnPath: .yarn/releases/yarn-4.cjs'; w "$R45/.yarn/releases/yarn-4.cjs" 'release'
prep yarn "$R45/app"
check "45 a release beside the settings above: copied beside the copied file" "0 $(expect .yarn/releases/yarn-4.cjs .yarnrc.yml proj/package.json)" "$RC $(listing "$TMP/yarn/up")"
truth "45 the release bytes" cmp -s "$R45/.yarn/releases/yarn-4.cjs" "$TMP/yarn/up/.yarn/releases/yarn-4.cjs"
ln -s "$T/y45.yml" "$R45/.yarn/releases/linked.cjs"
prep yarn "$R45/app"
check "45 a link among the releases above" "1 the project could not be copied: $R45/.yarn/releases/linked.cjs $LINKR" "$RC $UNCHECKED_REASON"
rm "$R45/.yarn/releases/linked.cjs"

# --- 46. verify covers the files copied above ----------------------------------------------
w "$R43/.yarnrc.yml" 'npmScopes: {}'
prep yarn "$R43/app"; bump yarn.lock; settle yarn; hg_project_verify; vr=$?
check "46 settled, untouched → 0" "0 0 0" "$RC $SR $vr"
printf 'x\n' >> "$R43/.yarnrc.yml"
hg_project_verify; vr=$?
check "46 the real file above changed" "1 internal: $R43/.yarnrc.yml in your project changed during the check" "$vr $UNCHECKED_REASON"
w "$R43/.yarnrc.yml" 'npmScopes: {}'
prep yarn "$R45/app"; w "$PROJ_COPY/yarn.lock" 'new'; settle yarn
printf 'x' >> "$R45/.yarn/releases/yarn-4.cjs"; hg_project_verify; vr=$?
check "46 the release above changed" "1 internal: $R45/.yarn/releases/yarn-4.cjs in your project changed during the check" "$vr $UNCHECKED_REASON"
rm "$R43/.yarnrc.yml"

# --- 47. whole-tree checksums for the test 44 layout -----------------------------------------
S47="$(treesum "$HOME")"; O47="$(ls -A "$T" | grep -v '^run')"
prep yarn "$R44/co/app"; bump yarn.lock; settle yarn; hg_project_verify; vr=$?
check "47 settle and verify" "0 0 0" "$RC $SR $vr"
check "47 HOME and the project identical" "$S47" "$(treesum "$HOME")"
check "47 nothing created outside the temp folder" "$O47" "$(ls -A "$T" | grep -v '^run')"
rm "$HOME/.yarnrc.yml"

# --- 48. stop 1 passed over: a package.json without workspaces above (npm, pnpm, bun) --------
A48="$HOME/p48/app"; mkdir -p "$A48/.git"; w "$A48/package.json" '{"name":"app"}'
w "$HOME/package.json" '{"name":"home","dependencies":{"x":"1"}}'
for pair in npm:package-lock.json pnpm:pnpm-lock.yaml bun:bun.lock; do
  m="${pair%%:*}"; lf="${pair#*:}"; w "$HOME/$lf" "home lock"
  prep $m "$A48"
  check "48 $m: manifest and $lf above → no stop" "0 project $A48 $TMP/$m/proj" "$RC $PROJ_MODE $PROJ_TOP $PROJ_COPY"
  check "48 $m: neither file in the copy" package.json "$(listing "$PROJ_COPY")"
  rm "$HOME/$lf"
done

# --- 49. these still stop ------------------------------------------------------------------
ABOVE49="may change what gets installed; not covered"
w "$HOME/package.json" '{"name":"home","workspaces":["p48/*"]}'
prep npm "$A48"
check "49 with \"workspaces\"" "1 a package.json above the project ($HOME/package.json) $ABOVE49" "$RC $UNCHECKED_REASON"
rm "$HOME/package.json"; w "$HOME/package-lock.json" '{}'
prep npm "$A48"
check "49 a lockfile with no manifest beside it" "1 a package-lock.json above the project ($HOME/package-lock.json) $ABOVE49" "$RC $UNCHECKED_REASON"
rm "$HOME/package-lock.json"; w "$HOME/package.json" '{"name":"home"}'; w "$HOME/pnpm-workspace.yaml" 'packages: []'
prep pnpm "$A48"
check "49 pnpm: pnpm-workspace.yaml beside it" "1 a package.json above the project ($HOME/package.json) $ABOVE49" "$RC $UNCHECKED_REASON"
rm "$HOME/pnpm-workspace.yaml" "$HOME/package.json"; w "$T/home49.json" '{"name":"home"}'; ln -s "$T/home49.json" "$HOME/package.json"
for m in npm pnpm bun; do prep $m "$A48"
  check "49 $m: the manifest above is a symbolic link" "1 a package.json above the project ($HOME/package.json) $ABOVE49" "$RC $UNCHECKED_REASON"; done
rm "$HOME/package.json"; w "$HOME/package.json" '{"name":"home"}'; w "$HOME/yarn.lock" 'home lock'
prep yarn "$A48"
check "49 the test 48 layout under yarn" "1 a package.json above the project ($HOME/package.json) $ABOVE49" "$RC $UNCHECKED_REASON"
rm "$HOME/yarn.lock" "$HOME/package.json"
w "$A48/pyproject.toml" '[project]
name = "app"
version = "1"'
w "$HOME/pyproject.toml" '[project]
name = "home"'
prep uv "$A48"
check "49 uv: pyproject.toml above" "1 a pyproject.toml above the project ($HOME/pyproject.toml) $ABOVE49" "$RC $UNCHECKED_REASON"
rm "$HOME/pyproject.toml" "$A48/pyproject.toml"

# --- 50. no-project mode still stops on a package.json above --------------------------------
mkdir -p "$HOME/p50/x/.git"; w "$HOME/package.json" '{"name":"home"}'
prep npm "$HOME/p50/x"
check "50 no project, package.json without workspaces above" "1 a package.json above this folder ($HOME/package.json) $ABOVE49" "$RC $UNCHECKED_REASON"
rm "$HOME/package.json"
prep npm "$HOME/p50/x"
check "50 control: without it → none" "0 none" "$RC $PROJ_MODE"

# --- 51. stop 12: the project tells the manager not to write a lockfile ----------------------
B51="$HOME/t51/b"; mkdir -p "$B51/.git"; w "$B51/package.json" '{"workspaces":["m"]}'; w "$B51/bun.lock" '{}'
w "$B51/m/package.json" '{"name":"m"}'
BSAVE="the check has no tree to read"
w "$B51/bunfig.toml" '[install.lockfile]
save = false'
prep bun "$B51"
check "51 bun: save = false" "1 this project tells bun not to write a lockfile (save = false in bunfig.toml); $BSAVE" "$RC $UNCHECKED_REASON"
rm "$B51/bunfig.toml"; w "$B51/m/bunfig.toml" 'save=false'
prep bun "$B51"
check "51 bun: save=false in a member bunfig.toml" "1 this project tells bun not to write a lockfile (save = false in m/bunfig.toml); $BSAVE" "$RC $UNCHECKED_REASON"
rm "$B51/m/bunfig.toml"
for line in '  # save = false' 'saveTextLockfile = false' 'save = true'; do
  w "$B51/bunfig.toml" "[install.lockfile]
$line"
  prep bun "$B51"
  check "51 bun: '$line' → no stop" 0 "$RC"
done
prep npm "$B51"
check "51 the same file under npm: no stop" 0 "$RC"
rm "$B51/bunfig.toml"
C51="$HOME/t51/c"; mkdir -p "$C51"
CLOCK="this project tells Composer not to write a lockfile (config.lock in composer.json); $BSAVE"
w "$C51/composer.json" '{"config": {"lock": false}}'
prep composer "$C51"
check "51 composer: config.lock false" "1 $CLOCK" "$RC $UNCHECKED_REASON"
w "$C51/composer.json" '{"config": {"lock": "false"}}'
prep composer "$C51"
check "51 composer: config.lock \"false\"" "1 $CLOCK" "$RC $UNCHECKED_REASON"
for j in '{"config": {"lock": true}}' '{"require": {}}'; do
  w "$C51/composer.json" "$j"
  prep composer "$C51"
  check "51 composer: $j → no stop" 0 "$RC"
done

# --- 52. the manifest changed and no lockfile was written -----------------------------------
prep npm "$S22"; w "$PROJ_COPY/package.json" '{"name":"s","dependencies":{"left-pad":"^1.3.0"}}'; settle npm
check "52 manifest changed, no lockfile" "1 npm changed package.json and wrote no lockfile; the check cannot tell what this add would install" "$SR $UNCHECKED_REASON"
check "52 hint" "a setting may be telling npm not to write a lockfile" "$UNCHECKED_HINT"
check "52 nothing handed on" "|||" "$PROJ_NOCHANGE|$PROJ_NEW_LOCK|$PROJ_BASE|$PROJ_SETTLED"
prep npm "$W22/packages/a"; w "$PROJ_COPY/packages/a/package.json" '{"name":"a","dependencies":{"x":"1"}}'; settle npm
check "52 a member's manifest changed, two candidates → the same reason" "1 npm changed package.json and wrote no lockfile; the check cannot tell what this add would install" "$SR $UNCHECKED_REASON"
prep npm "$S22"; rm "$PROJ_COPY/package.json"; settle npm
check "52 the manifest removed from the copy counts as changed" 1 "$SR"
has "52 removed: reason" "$UNCHECKED_REASON" "changed package.json and wrote no lockfile"

# --- 53. the manifest rewritten in another layout -------------------------------------------
U53="$HOME/t53/u"; mkdir -p "$U53/.git"; w "$U53/pyproject.toml" '[project]
name = "u"
version = "1"
dependencies = ["idna>=3"]'
w "$U53/uv.lock" 'version = 1'
prep uv "$U53"; w "$PROJ_COPY/pyproject.toml" '[project]
name = "u"
version = "1"
dependencies = [
    "idna>=3",
]'
settle uv
check "53 uv: multi-line array with a trailing comma → no change" "0 1 $TMP/uv/proj/uv.lock" "$SR $PROJ_NOCHANGE $PROJ_NEW_LOCK"
Y53="$HOME/t53/y"; mkdir -p "$Y53/.git"; w "$Y53/package.json" '{"name":"y","dependencies":{"a":"1"}}'; w "$Y53/yarn.lock" '# yarn lockfile v1'
prep yarn "$Y53"; w "$PROJ_COPY/package.json" '{
  "name": "y",
  "dependencies": {
    "a": "1"
  }
}'
settle yarn
check "53 yarn: package.json re-indented → no change" "0 1 $TMP/yarn/proj/yarn.lock" "$SR $PROJ_NOCHANGE $PROJ_NEW_LOCK"
prep uv "$U53"; w "$PROJ_COPY/pyproject.toml" '[project]
name = "u"
version = "1"
dependencies = [
    "idna>=4",
]'
settle uv
check "53 control: one character changed in a requirement" "1 uv changed pyproject.toml and wrote no lockfile; the check cannot tell what this add would install" "$SR $UNCHECKED_REASON"

# --- 54. no change: two lockfiles; bun.lockb; Composer; no project --------------------------
D54="$HOME/t54/two"; mkdir -p "$D54/.git"; w "$D54/package.json" '{}'; w "$D54/npm-shrinkwrap.json" '{"s":1}'; w "$D54/package-lock.json" '{"l":1}'
prep npm "$D54"; settle npm
check "54 two watched lockfiles in the package folder" "1 npm $NOCHG" "$SR $UNCHECKED_REASON"
B54="$HOME/t54/bunb"; mkdir -p "$B54/.git"; w "$B54/package.json" '{}'; w "$B54/bun.lockb" 'bin'
prep bun "$B54"
check "54 bun.lockb alone: the bun.lockb reason (stop 8 at prepare, before any settle)" "1 $BUNR" "$RC $UNCHECKED_REASON"
C54="$HOME/t54/c"; mkdir -p "$C54"; w "$C54/composer.json" '{"require":{"psr/log":"^3"}}'
w "$C54/composer.lock" '{"packages":[{"name":"psr/log","version":"3.0.2"}]}'
prep composer "$C54"; settle composer
check "54 composer, nothing touched → no change" "0 1 $TMP/composer/proj/composer.lock composer.lock $C54" "$SR $PROJ_NOCHANGE $PROJ_NEW_LOCK $PROJ_LOCK_NAME $PROJ_ROOT"
truth "54 composer: baseline = the original lockfile" cmp -s "$C54/composer.lock" "$PROJ_BASE"
w "$C54/composer.lock" '{"packages":[],"packages-dev":[]}'
prep composer "$C54"; settle composer
check "54 composer lock without packages, nothing touched → no change, no baseline" "0 1 " "$SR $PROJ_NOCHANGE $PROJ_BASE"
fresh; hg_project_empty npm; settle npm
check "54 no project, nothing written" "1 npm $NOCHG" "$SR $UNCHECKED_REASON"
# PROJ_NOCHANGE never survives from an earlier call
prep npm "$S22"; settle npm
check "54 no change first" 1 "$PROJ_NOCHANGE"
prep npm "$S22"
check "54 prepare resets PROJ_NOCHANGE" "" "$PROJ_NOCHANGE"
PROJ_NOCHANGE=1; w "$PROJ_COPY/package.json" '{"x":1}'; settle npm
check "54 a refused settle resets PROJ_NOCHANGE" "1 " "$SR $PROJ_NOCHANGE"
fresh; PROJ_NOCHANGE=1; hg_project_empty npm
check "54 the empty project resets PROJ_NOCHANGE" "" "$PROJ_NOCHANGE"

# --- 55. npm rewrites a copied yarn.lock as well (R1 f) ---------------------------------------
N55="$HOME/t55/p"; mkdir -p "$N55/.git"; w "$N55/package.json" '{}'; w "$N55/yarn.lock" '# yarn lockfile v1'
prep npm "$N55"; bump package-lock.json; w "$PROJ_COPY/yarn.lock" 'rewritten by npm'; settle npm
check "55 settle takes package-lock.json, yarn.lock not counted" "0 $TMP/npm/proj/package-lock.json package-lock.json" "$SR $PROJ_NEW_LOCK $PROJ_LOCK_NAME"
check "55 no baseline, not a no-change" "||" "$PROJ_BASE|$PROJ_BASE_SUM|$PROJ_NOCHANGE"

# --- 56. H1, nothing touched → frontend's lockfile ------------------------------------------
for m in npm pnpm yarn bun uv; do
  H="$HOME/t20/$m"; case $m in npm) LF=package-lock.json ;; pnpm) LF=pnpm-lock.yaml ;; yarn) LF=yarn.lock ;;
    bun) LF=bun.lock ;; uv) LF=uv.lock ;; esac
  prep $m "$H/frontend"; settle $m
  check "56 $m: no change, frontend's lockfile" "0 1 $TMP/$m/proj/frontend/$LF $H/frontend" "$SR $PROJ_NOCHANGE $PROJ_NEW_LOCK $PROJ_ROOT"
  truth "56 $m: baseline = frontend's original" cmp -s "$H/frontend/$LF" "$PROJ_BASE"
done

# --- 57. (fix brief, was 43) stop 11: copy errors; a lockfile that is no longer a file -----------------------
NL="$HOME/t43/nl"; mkdir -p "$NL/.git"; w "$NL/package.json" '{}'; w "$NL/a"$'\n'"b/package.json" '{}'
prep npm "$NL"
check "57 a line break in a file name" "1 the project could not be copied: a file name below $NL holds a line break or a tab" "$RC $UNCHECKED_REASON"
rm -r "$NL/a"$'\n'"b"; w "$NL/a"$'\t'"b/.npmrc" 'x'
prep npm "$NL"
check "57 a tab in a file name" "1 the project could not be copied: a file name below $NL holds a line break or a tab" "$RC $UNCHECKED_REASON"
rm -r "$NL/a"$'\t'"b"
mkdir -p "$NL/locked"; chmod 000 "$NL/locked"
prep npm "$NL"
chmod 755 "$NL/locked"
check "57 an unreadable folder in the copy area" 1 "$RC"
has "57 unreadable: the find error is named" "$UNCHECKED_REASON" "the project could not be copied: find: $NL/locked"
rmdir "$NL/locked"
mkdir -p "$T/lockedhome/sub"; chmod 000 "$T/lockedhome/sub"; ln -s "$T/lockedhome" "$NL/linked"
prep npm "$NL"
chmod 755 "$T/lockedhome/sub"
check "57 a linked folder that cannot be searched" "1 the project could not be copied: linked $LINKR" "$RC $UNCHECKED_REASON"
rm "$NL/linked"
prep npm "$V"; rm "$PROJ_COPY/package-lock.json"; mkdir "$PROJ_COPY/package-lock.json"; settle npm
check "57 settle: a lockfile in the copy replaced by a folder" "1 internal: package-lock.json in the copy is not a regular file" "$SR $UNCHECKED_REASON"
prep npm "$P"; ln -s "$T/nowhere" "$PROJ_COPY/package-lock.json"; settle npm
check "57 settle: a new lockfile in the copy that is a dangling link" "1 internal: package-lock.json in the copy is not a regular file" "$SR $UNCHECKED_REASON"
w "$T/realfile.json" '{}'
prep npm "$P"; ln -s "$T/realfile.json" "$PROJ_COPY/package-lock.json"; settle npm
check "57 settle: a new lockfile in the copy that links to a file" "1 internal: package-lock.json in the copy is not a regular file" "$SR $UNCHECKED_REASON"
# composer: the manifest tested directly is a folder
CD="$HOME/t43/cd"; mkdir -p "$CD/composer.json"
prep composer "$CD"
check "57 composer.json that is a folder" "1 the project could not be copied: composer.json is not a regular file" "$RC $UNCHECKED_REASON"
# a dangling link named like the manifest gets the link reason, not "not a regular file"
DL="$HOME/t43/dl"; mkdir -p "$DL/.git" "$DL/m"; w "$DL/package.json" '{}'; ln -s "$T/nowhere" "$DL/m/package.json"
prep npm "$DL"
check "57 a dangling link named package.json" "1 the project could not be copied: m/package.json $LINKR" "$RC $UNCHECKED_REASON"
# a folder named like a stop file gets the not-a-file reason before the stop-file reason
SF="$HOME/t43/sf"; mkdir -p "$SF/.git" "$SF/.pnpmfile.cjs"; w "$SF/package.json" '{}'
prep pnpm "$SF"
check "57 a folder named .pnpmfile.cjs" "1 the project could not be copied: .pnpmfile.cjs is not a regular file" "$RC $UNCHECKED_REASON"
# bun stop 8 in a member candidate folder (not the top)
B4="$HOME/t43/bun"; mkdir -p "$B4/.git"; w "$B4/package.json" '{"workspaces":["m"]}'; w "$B4/bun.lock" '{}'
w "$B4/m/package.json" '{}'; w "$B4/m/bun.lockb" 'bin'
prep bun "$B4/m"
check "57 bun.lockb without bun.lock in the member folder" "1 $BUNR" "$RC $UNCHECKED_REASON"
# stop 4 for composer outside a project
TX="$T/x43"; mkdir -p "$TX/tmp"; w "$TX/composer.json" '{}'; TMP="$TX/tmp"; HG_CWD="$G/x/y"; UNCHECKED_REASON=""
hg_project_prepare composer; RC=$?
check "57 composer outside a project: composer.json above the temp folder" "1 a composer.json above hiveguard's temporary folder ($TX/composer.json) would change what the check resolves; not covered" "$RC $UNCHECKED_REASON"
rm -rf "$TX"

# ===== second fix wave after the Fable re-review: tests 58-67 =====

# --- 58. M1: the workspace key written with an escape ---------------------------------------
BSL="$(printf '\\')"     # one backslash; the escapes below are built from it
B58="$HOME/t58/ws"; mkdir -p "$B58/.git"
w "$B58/package.json" '{"name":"root","w'"${BSL}"'u006frkspaces":["packages/*"]}'
w "$B58/packages/a/package.json" '{"name":"a"}'
truth "58 fixture: the manifest does not contain the text \"workspaces\"" test -z "$(grep -F '"workspaces"' "$B58/package.json")"
for pair in bun:bun.lock yarn:yarn.lock; do
  m="${pair%%:*}"; lf="${pair#*:}"
  w "$B58/$lf" "root lock"; w "$B58/packages/a/$lf" "stale member lock"
  prep $m "$B58/packages/a"
  check "58 $m: an escaped key declares a workspace → member and root are candidates" "0 packages/a
." "$RC $PROJ_CANDS"
  settle $m
  check "58 $m: nothing touched → the member's stale lockfile is not taken" "1 $m $NOCHG" "$SR $UNCHECKED_REASON"
  rm "$B58/$lf" "$B58/packages/a/$lf"
done
A58="$HOME/p58/app"; mkdir -p "$A58/.git"; w "$A58/package.json" '{"name":"app"}'
w "$HOME/package.json" '{"name":"home","w'"${BSL}"'u006frkspaces":["p58/*"]}'
for m in npm pnpm bun; do
  prep $m "$A58"
  check "58 $m: a manifest above with an escaped key is not passed over" "1 a package.json above the project ($HOME/package.json) may change what gets installed; not covered" "$RC $UNCHECKED_REASON"
done
w "$HOME/package.json" '{"name":"home","description":"line\nbreak"}'
prep npm "$A58"
check "58 control: another escape (\\n) above → passed over" 0 "$RC"
rm "$HOME/package.json"

# --- 59. M2: npm without a project, node_modules up to / ------------------------------------
mkdir -p "$HOME/scratch" "$HOME/node_modules"
prep npm "$HOME/scratch"
check "59 ~/scratch with ~/node_modules" "1 a node_modules folder without a package.json ($HOME/node_modules) $NMR" "$RC $UNCHECKED_REASON"
prep npm "$HOME"
check "59 the current folder = HOME with ~/node_modules" "1 a node_modules folder without a package.json ($HOME/node_modules) $NMR" "$RC $UNCHECKED_REASON"
prep pnpm "$HOME/scratch"
check "59 not a stop for pnpm" "0 none" "$RC $PROJ_MODE"
rmdir "$HOME/node_modules"
prep npm "$HOME/scratch"
check "59 control: without it → none" "0 none" "$RC $PROJ_MODE"
N59="$HOME/t59"; mkdir -p "$N59/node_modules" "$N59/repo/.git" "$N59/repo/x"
prep npm "$N59/repo/x"
check "59 node_modules above the .git boundary" "1 a node_modules folder without a package.json ($N59/node_modules) $NMR" "$RC $UNCHECKED_REASON"
O59="$T/o59"; mkdir -p "$O59/node_modules" "$O59/r/.git"
prep npm "$O59/r"
check "59 outside HOME, above the boundary" "1 a node_modules folder without a package.json ($O59/node_modules) $NMR" "$RC $UNCHECKED_REASON"
rm -r "$O59"

# (60 and 61, the interim stops M3a and M3b, are replaced after P9 by tests 70 and 76/77)

# --- 62. M3c: pnpm configDependencies -------------------------------------------------------
C62="$HOME/t62/p"; mkdir -p "$C62/.git"; w "$C62/package.json" '{"name":"p"}'
CDR="(configDependencies); the check does not run project code"
w "$C62/pnpm-workspace.yaml" 'packages: []
configDependencies:
  my-hooks: "1.0.0+sha512-x"'
prep pnpm "$C62"
check "62 pnpm: configDependencies in pnpm-workspace.yaml" "1 this project loads configuration dependencies in pnpm-workspace.yaml $CDR" "$RC $UNCHECKED_REASON"
w "$C62/pnpm-workspace.yaml" 'packages: []
# configDependencies:
#   my-hooks: "1.0.0"'
prep pnpm "$C62"
check "62 pnpm: only in a comment → no stop" 0 "$RC"
rm "$C62/pnpm-workspace.yaml"
w "$C62/package.json" '{"name":"p","pnpm":{"configDependencies":{"my-hooks":"1.0.0+sha512-x"}}}'
prep pnpm "$C62"
check "62 pnpm: configDependencies in package.json" "1 this project loads configuration dependencies in package.json $CDR" "$RC $UNCHECKED_REASON"
prep npm "$C62"
check "62 the same package.json under npm: no stop" 0 "$RC"
w "$C62/package.json" '{"name":"p"}'; w "$C62/m/package.json" '{"pnpm":{"configDependencies":{}}}'
prep pnpm "$C62"
check "62 pnpm: in a member package.json" "1 this project loads configuration dependencies in m/package.json $CDR" "$RC $UNCHECKED_REASON"
rm -r "$C62/m"
ESCP="writes text with escaped characters; the check cannot rule out that it names a pnpm hook file or configDependencies that way"
w "$C62/pnpm-workspace.yaml" 'packages: []
"configDependenci\x65s":
  my-hooks: "1.0.0"'
prep pnpm "$C62"
check "62 pnpm: an escaped key in pnpm-workspace.yaml" "1 pnpm-workspace.yaml $ESCP" "$RC $UNCHECKED_REASON"
rm "$C62/pnpm-workspace.yaml"
w "$C62/package.json" '{"name":"p","pnpm":{"configDependenci'"${BSL}"'u0065s":{"x":"1"}}}'
prep pnpm "$C62"
check "62 pnpm: an escaped key in package.json" "1 package.json $ESCP" "$RC $UNCHECKED_REASON"
w "$C62/package.json" '{"name":"p"}'

# --- 63. L1: the "nothing changed" comparison keeps white space inside strings ---------------
SAMED="$T/same63"; mkdir -p "$SAMED"
same() {  # <label> <expected: same|changed> <text a> <text b>
  local r; printf '%s\n' "$3" > "$SAMED/a"; printf '%s\n' "$4" > "$SAMED/b"
  _HGP_DIR="$SAMED"; if _hgp_samefile "$SAMED/a" "$SAMED/b"; then r=same; else r=changed; fi
  check "63 $1" "$2" "$r"
}
same "a range respaced inside a string" changed '{"dependencies":{"a":"1.0.0-2.0.0"}}' '{"dependencies":{"a":"1.0.0 - 2.0.0"}}'
same "a path with a space inside a string" changed '{"dependencies":{"a":"file:../my lib"}}' '{"dependencies":{"a":"file:../mylib"}}'
same "an escaped quote does not end the string" changed '{"d":"say \"a b\" now"}' '{"d":"say \"ab\" now"}'
same "a trailing comma inside a string is kept" changed '{"d":"a,]"}' '{"d":"a]"}'
same "TOML literal string respaced" changed "dependencies = ['idna >=3']" "dependencies = ['idna>=3']"
same "TOML multi-line string respaced" changed 'description = """a
b c"""' 'description = """a
bc"""'
same "JSON re-indented" same '{"name":"y","dependencies":{"a":"1"}}' '{
  "name": "y",
  "dependencies": {
    "a": "1"
  }
}'
same "TOML respaced outside strings, trailing comma" same '[project]
name="u"
dependencies = ["idna>=3"]' '[project]
name = "u"
dependencies = [
    "idna>=3",
]'
same "JSON trailing comma before }" same '{"a":"1"}' '{"a":"1",}'
same "control: one character changed" changed '{"a":"1"}' '{"a":"2"}'
Y63="$HOME/t63/y"; mkdir -p "$Y63/.git"; w "$Y63/package.json" '{"name":"y","dependencies":{"a":"1.0.0-2.0.0"}}'; w "$Y63/yarn.lock" '# yarn lockfile v1'
prep yarn "$Y63"; w "$PROJ_COPY/package.json" '{"name":"y","dependencies":{"a":"1.0.0 - 2.0.0"}}'; settle yarn
check "63 settle: a range respaced inside its string → changed" "1 yarn changed package.json and wrote no lockfile; the check cannot tell what this add would install" "$SR $UNCHECKED_REASON"

# --- 64. L2: the settled lockfile rewritten afterwards ------------------------------------
LCH="in the copy changed after it was settled"
prep npm "$S22"; settle npm; printf 'late\n' >> "$PROJ_NEW_LOCK"; hg_project_verify; vr=$?
check "64 no-change settle, lockfile written afterwards" "0 1 internal: package-lock.json $LCH" "$SR $vr $UNCHECKED_REASON"
prep npm "$S22"; bump package-lock.json; settle npm; printf 'late\n' >> "$PROJ_NEW_LOCK"; hg_project_verify; vr=$?
check "64 changed lockfile, rewritten after the settle" "0 1 internal: package-lock.json $LCH" "$SR $vr $UNCHECKED_REASON"
prep npm "$S22"; bump package-lock.json; settle npm; rm "$PROJ_NEW_LOCK"; hg_project_verify; vr=$?
check "64 lockfile removed after the settle" "1 internal: package-lock.json $LCH" "$vr $UNCHECKED_REASON"
fresh; hg_project_empty npm; bump package-lock.json; settle npm; printf 'late\n' >> "$PROJ_NEW_LOCK"; hg_project_verify; vr=$?
check "64 no project: rewritten after the settle" "0 1 internal: package-lock.json $LCH" "$SR $vr $UNCHECKED_REASON"
prep npm "$S22"; bump package-lock.json; settle npm; hg_project_verify; vr=$?
check "64 control: untouched after the settle" "0 0" "$SR $vr"

# --- 65. L3: quoted keys in bunfig.toml and pnpm-workspace.yaml ----------------------------
B65="$HOME/t65/b"; mkdir -p "$B65/.git"; w "$B65/package.json" '{}'; w "$B65/bun.lock" '{}'
for line in '"save" = false' "'save' = false" '"save"=false' 'install.lockfile."save" = false'; do
  w "$B65/bunfig.toml" "[install.lockfile]
$line"
  prep bun "$B65"
  check "65 bun: $line" "1 this project tells bun not to write a lockfile (save = false in bunfig.toml); the check has no tree to read" "$RC $UNCHECKED_REASON"
done
w "$B65/bunfig.toml" '[install.lockfile]
"saveTextLockfile" = false'
prep bun "$B65"
check "65 bun: control, another key → no stop" 0 "$RC"
P65="$HOME/t65/p"; mkdir -p "$P65/.git"; w "$P65/package.json" '{}'
for line in '"pnpmfile": hooks/pf.cjs' "'pnpmfile': hooks/pf.cjs" '{ "pnpmfile": "x.cjs" }'; do
  w "$P65/pnpm-workspace.yaml" "packages: []
$line"
  prep pnpm "$P65"
  check "65 pnpm: $line" "1 this project names a pnpm hook file in pnpm-workspace.yaml (pnpmfile); $HOOKR" "$RC $UNCHECKED_REASON"
done
w "$P65/pnpm-workspace.yaml" 'packages: []
"pnpmfil\x65": hooks/pf.cjs'
prep pnpm "$P65"
check "65 pnpm: the key written with an escape" "1 pnpm-workspace.yaml $ESCP" "$RC $UNCHECKED_REASON"
w "$P65/pnpm-workspace.yaml" 'packages: []
# "pnpmfil\x65": hooks/pf.cjs'
prep pnpm "$P65"
check "65 pnpm: the escape only in a comment → no stop" 0 "$RC"

# --- 66. L4: the current folder inside a folder the copy skips ----------------------------
L66="$HOME/t66/p"; mkdir -p "$L66/.git" "$L66/node_modules/.bin" "$L66/.venv/bin"
w "$L66/package.json" '{"name":"p"}'; w "$L66/package-lock.json" '{}'
w "$L66/pyproject.toml" '[project]
name = "p"
version = "1"'
for m in npm pnpm yarn bun; do
  prep $m "$L66/node_modules/.bin"
  check "66 $m: current folder in node_modules/.bin" "1 the project could not be copied: the current folder lies in node_modules, which the check does not copy" "$RC $UNCHECKED_REASON"
  truth "66 $m: no node_modules made in the copy" test ! -e "$TMP/$m/proj/node_modules"
done
prep uv "$L66/.venv/bin"
check "66 uv: current folder in .venv/bin" "1 the project could not be copied: the current folder lies in .venv, which the check does not copy" "$RC $UNCHECKED_REASON"
mkdir -p "$L66/src/node_modules/x"
prep pnpm "$L66/src/node_modules/x"
check "66 pnpm: a nested node_modules" "1 the project could not be copied: the current folder lies in src/node_modules, which the check does not copy" "$RC $UNCHECKED_REASON"
mkdir -p "$L66/src/lib"; w "$L66/pnpm-lock.yaml" 'x'   # (P9: without it, stop 13 for pnpm)
prep pnpm "$L66/src/lib"
check "66 control: an ordinary sub-folder" 0 "$RC"

# --- 67. no project, nothing written: the reason without the "already in the project" hint ----
fresh; hg_project_empty npm; settle npm
check "67 no project: the reason" "1 npm $NOCHG" "$SR $UNCHECKED_REASON"
check "67 no project: no hint about the project" "" "$UNCHECKED_HINT"
prep npm "$P"; settle npm
check "67 control: project mode keeps the hint" "$NOCHGH" "$UNCHECKED_HINT"

# ===== T11 delta after P9: tests 70-83 =====
MIG() { printf '%s' "${PROJ_MIGRATED_FROM-unset}"; }   # unset before the delta exists

# --- 70. bun without bun.lock: another manager's lockfile is copied and is the baseline -----
F70="$HOME/t70/b"; mkdir -p "$F70/.git"; w "$F70/package.json" '{"name":"b"}'
for lf in package-lock.json yarn.lock pnpm-lock.yaml; do
  w "$F70/$lf" "original $lf"
  prep bun "$F70"
  check "70 bun, $lf: no stop" "0 project" "$RC $PROJ_MODE"
  truth "70 bun, $lf: in the copy, bytes equal" cmp -s "$F70/$lf" "$PROJ_COPY/$lf"
  w "$PROJ_COPY/bun.lock" '{"lockfileVersion":1}'
  settle bun
  check "70 bun, $lf: settle" "0 $PROJ_COPY/bun.lock bun.lock $TMP/bun/before/$lf $lf ." \
    "$SR $PROJ_NEW_LOCK $PROJ_LOCK_NAME $PROJ_BASE $(MIG) $PROJ_NOCHANGE."
  truth "70 bun, $lf: the baseline holds the original bytes" cmp -s "$F70/$lf" "$PROJ_BASE"
  check "70 bun, $lf: the baseline checksum" "$(sum_of "$F70/$lf")" "$PROJ_BASE_SUM"
  hg_project_verify; check "70 bun, $lf: verify" 0 "$?"
  rm "$F70/$lf"
done

# --- 71. two other-manager lockfiles: both copied, no baseline ------------------------------
w "$F70/package-lock.json" 'npm one'; w "$F70/yarn.lock" 'yarn one'
prep bun "$F70"
truth "71 both copied" test -f "$PROJ_COPY/package-lock.json" -a -f "$PROJ_COPY/yarn.lock"
w "$PROJ_COPY/bun.lock" '{}'; settle bun
check "71 settle 0, no baseline" "0 ." "$SR $PROJ_BASE."
check "71 PROJ_MIGRATED_FROM lists both" "package-lock.json yarn.lock" "$(printf '%s\n' $(MIG) | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')"
# a second settle of the same run resets it, also when it refuses
rm "$PROJ_COPY/bun.lock"; settle bun
check "71 a second settle of the same run (refused) resets PROJ_MIGRATED_FROM" "1 ." "$SR $(MIG)."
# an earlier call's value does not survive: a plain npm settle right after
prep npm "$F70"; bump package-lock.json; settle npm
check "71 the next settle (npm) resets PROJ_MIGRATED_FROM" "0 ." "$SR $(MIG)."
rm "$F70/yarn.lock"

# --- 72. bun.lock or bun.lockb present: nothing of this ----------------------------------------
w "$F70/bun.lock" 'old bun lock'
prep bun "$F70"
truth "72 bun.lock present: package-lock.json not in the copy" test ! -e "$PROJ_COPY/package-lock.json"
bump bun.lock; settle bun
check "72 bun.lock present: the bun.lock baseline, PROJ_MIGRATED_FROM empty" "0 $TMP/bun/before/bun.lock ." "$SR $PROJ_BASE $(MIG)."
rm "$F70/bun.lock"; w "$F70/bun.lockb" 'binary'
prep bun "$F70"
check "72 bun.lockb present: the bun.lockb reason" "1 this project's lockfile is the binary bun.lockb, which the scanner cannot read; not covered" "$RC $UNCHECKED_REASON"
truth "72 bun.lockb present: package-lock.json not copied" test ! -e "$TMP/bun/proj/package-lock.json"
rm "$F70/bun.lockb"

# --- 73. the copied lockfile rewritten; a link; the real one altered --------------------------
prep bun "$F70"
w "$PROJ_COPY/bun.lock" '{}'; printf 'rewritten\n' > "$PROJ_COPY/package-lock.json"; settle bun
check "73 bun rewrote the copied package-lock.json: settle 0, baseline kept" "0 $TMP/bun/before/package-lock.json" "$SR $PROJ_BASE"
truth "73 the baseline holds the original bytes" cmp -s "$F70/package-lock.json" "$PROJ_BASE"
prep bun "$F70"; w "$PROJ_COPY/bun.lock" '{}'; settle bun
printf 'altered\n' >> "$F70/package-lock.json"; hg_project_verify; vr=$?
check "73 the real package-lock.json altered after settle" "0 1 internal: package-lock.json in your project changed during the check" "$SR $vr $UNCHECKED_REASON"
w "$T/pl73" 'elsewhere'; rm "$F70/package-lock.json"; ln -s "$T/pl73" "$F70/package-lock.json"
prep bun "$F70"
check "73 the real package-lock.json is a link" "1 the project could not be copied: package-lock.json $LINKR" "$RC $UNCHECKED_REASON"
rm "$F70/package-lock.json"; w "$F70/package-lock.json" 'original package-lock.json'

# --- 74. a pnpm workspace that bun would convert ---------------------------------------------
PWR="without a bun.lock: bun would convert it, and the check does not copy that file; not covered"
G74="$HOME/t74/p"; mkdir -p "$G74/.git"; w "$G74/package.json" '{}'; w "$G74/pnpm-lock.yaml" 'x'; w "$G74/pnpm-workspace.yaml" 'packages: []'
prep bun "$G74"
check "74 pnpm-lock.yaml + pnpm-workspace.yaml, no bun.lock" "1 a pnpm workspace (pnpm-workspace.yaml) $PWR" "$RC $UNCHECKED_REASON"
w "$G74/bun.lock" '{}'
prep bun "$G74"
check "74 the same with bun.lock → no stop" 0 "$RC"
rm "$G74/bun.lock" "$G74/pnpm-lock.yaml" "$G74/pnpm-workspace.yaml"
w "$G74/tools/package.json" '{}'; w "$G74/tools/pnpm-lock.yaml" 'x'; ln -s "$T/pl73" "$G74/tools/pnpm-workspace.yaml"
prep bun "$G74"
check "74 in a sub-folder, the workspace file a link" "1 a pnpm workspace (tools/pnpm-workspace.yaml) $PWR" "$RC $UNCHECKED_REASON"
rm -r "$G74/tools"

# --- 75. a workspace: where bun.lock appears decides the baseline -----------------------------
W75="$HOME/t75/ws"; mkdir -p "$W75/.git"; w "$W75/package.json" '{"workspaces":["m"]}'; w "$W75/package-lock.json" 'root lock'
w "$W75/m/package.json" '{"name":"m"}'
prep bun "$W75/m"; w "$PROJ_COPY/bun.lock" '{}'; settle bun
check "75 (a) bun.lock at the root: the root's package-lock.json" "0 $TMP/bun/before/package-lock.json package-lock.json" "$SR $PROJ_BASE $(MIG)"
truth "75 (a) baseline bytes" cmp -s "$W75/package-lock.json" "$PROJ_BASE"
prep bun "$W75/m"; w "$PROJ_COPY/m/bun.lock" '{}'; settle bun
check "75 (b) bun.lock in the member: no baseline" "0 . ." "$SR $PROJ_BASE. $(MIG)."

# --- 76. stop 13 before the run ---------------------------------------------------------------
NMI="would start from the installed versions, which the check does not copy"
NPMH13="write the lockfile first (npm install --package-lock-only --ignore-scripts), then repeat"
PNPMH13="create pnpm-lock.yaml first, then repeat"
N76="$HOME/t76/p"; mkdir -p "$N76/.git" "$N76/node_modules/x"; w "$N76/package.json" '{"name":"p"}'
prep npm "$N76"
check "76 npm: node_modules, no lockfile" "1 this project has installed packages (~/t76/p/node_modules) and no package-lock.json; npm $NMI" "$RC $UNCHECKED_REASON"
check "76 npm: hint" "$NPMH13" "$UNCHECKED_HINT"
w "$N76/yarn.lock" 'hint'
prep npm "$N76"
check "76 npm: only a yarn.lock → stop" "1 this project has installed packages (~/t76/p/node_modules) and no package-lock.json; npm $NMI" "$RC $UNCHECKED_REASON"
rm "$N76/yarn.lock"
for lf in package-lock.json npm-shrinkwrap.json; do
  w "$N76/$lf" '{}'; prep npm "$N76"; check "76 npm: with $lf → no stop" 0 "$RC"; rm "$N76/$lf"
done
prep pnpm "$N76"
check "76 pnpm: node_modules, no pnpm-lock.yaml" "1 this project has installed packages (~/t76/p/node_modules) and no pnpm-lock.yaml; pnpm $NMI" "$RC $UNCHECKED_REASON"
check "76 pnpm: hint" "$PNPMH13" "$UNCHECKED_HINT"
w "$N76/pnpm-lock.yaml" 'x'; prep pnpm "$N76"; check "76 pnpm: with pnpm-lock.yaml → no stop" 0 "$RC"; rm "$N76/pnpm-lock.yaml"

# --- 77. a member with its own node_modules is not refused ------------------------------------
W77="$HOME/t77/ws"; mkdir -p "$W77/.git" "$W77/node_modules" "$W77/m/node_modules"
w "$W77/package.json" '{"workspaces":["m"]}'; w "$W77/package-lock.json" '{}'; w "$W77/m/package.json" '{"name":"m"}'
prep npm "$W77/m"
check "77 prepare" 0 "$RC"
bump package-lock.json; settle npm
check "77 the root lockfile changed: settle 0 with the root baseline" "0 $TMP/npm/before/package-lock.json" "$SR $PROJ_BASE"

# --- 78. stop 13 in the settle step -----------------------------------------------------------
W78="$HOME/t78/ws"; mkdir -p "$W78/.git" "$W78/m/node_modules"
w "$W78/package.json" '{"workspaces":["m"]}'; w "$W78/m/package.json" '{"name":"m"}'
prep npm "$W78/m"
check "78 prepare" 0 "$RC"
w "$PROJ_COPY/package-lock.json" '{}'; settle npm
check "78 a new root lockfile, the member has node_modules" "1 this project has installed packages (~/t78/ws/m/node_modules) and no package-lock.json; npm $NMI" "$SR $UNCHECKED_REASON"
check "78 hint" "$NPMH13" "$UNCHECKED_HINT"
# the lockfile was there before the run (not new): the settle half does not fire
w "$W78/package-lock.json" '{"old":1}'
prep npm "$W78/m"; w "$PROJ_COPY/package-lock.json" '{"new":1}'; settle npm
check "78 a lockfile that is not new, the member has node_modules → settle 0 with the baseline" "0 $TMP/npm/before/package-lock.json" "$SR $PROJ_BASE"
rm "$W78/package-lock.json"
rmdir "$W78/m/node_modules"
prep npm "$W78/m"; w "$PROJ_COPY/package-lock.json" '{}'; settle npm
check "78 control: no node_modules anywhere → settle 0, no baseline" "0 ." "$SR $PROJ_BASE."
mkdir -p "$W78/node_modules"
prep npm "$W78/m"; w "$PROJ_COPY/package-lock.json" '{}'; settle npm
check "78 node_modules only at the root" "1 this project has installed packages (~/t78/ws/node_modules) and no package-lock.json; npm $NMI" "$SR $UNCHECKED_REASON"
mkdir -p "$W78/m/node_modules"; rmdir "$W78/node_modules"
prep pnpm "$W78/m"
check "78 pnpm: no workspace file, the member is the only candidate → stop before the run" "1 this project has installed packages (~/t78/ws/m/node_modules) and no pnpm-lock.yaml; pnpm $NMI" "$RC $UNCHECKED_REASON"
w "$W78/pnpm-workspace.yaml" 'packages: [m]'
prep pnpm "$W78/m"
check "78 pnpm workspace: prepare 0" 0 "$RC"
w "$PROJ_COPY/pnpm-lock.yaml" 'new'; settle pnpm
check "78 pnpm workspace: a new root lockfile, the member has node_modules" "1 this project has installed packages (~/t78/ws/m/node_modules) and no pnpm-lock.yaml; pnpm $NMI" "$SR $UNCHECKED_REASON"
check "78 pnpm workspace: hint" "$PNPMH13" "$UNCHECKED_HINT"
rm "$W78/pnpm-workspace.yaml"

# --- 79. yarn and bun are not under stop 13 ---------------------------------------------------
for m in yarn bun; do
  lk=yarn.lock; [ $m = bun ] && lk=bun.lock
  prep $m "$N76"; check "79 $m: test 76's layout → prepare 0" 0 "$RC"
  w "$PROJ_COPY/$lk" 'new'; settle $m; check "79 $m: test 76's layout → settle 0" 0 "$SR"
  prep $m "$W78/m"; check "79 $m: test 78's layout → prepare 0" 0 "$RC"
  w "$PROJ_COPY/$lk" 'new'; settle $m; check "79 $m: test 78's layout → settle 0" 0 "$SR"
done

# --- 80. pnpm: a packageManager entry above -----------------------------------------------------
PMR='names the package manager for this folder ("packageManager"); the check'"'"'s copy would not see it; not covered'
PMH='put a "packageManager" entry into this project'"'"'s package.json, then repeat'
A80="$HOME/work/app"; mkdir -p "$A80/.git" "$A80/sub"
w "$HOME/work/package.json" '{"packageManager":"pnpm@9.15.0"}'; w "$A80/package.json" '{"name":"app"}'
prep pnpm "$A80"
check "80 pnpm: stop" "1 a package.json above the project ($HOME/work/package.json) $PMR" "$RC $UNCHECKED_REASON"
check "80 pnpm: hint" "$PMH" "$UNCHECKED_HINT"
for m in npm bun; do prep $m "$A80"; check "80 $m: no stop" 0 "$RC"; done
prep yarn "$A80"
check "80 yarn: the existing reason" "1 a package.json above the project ($HOME/work/package.json) may change what gets installed; not covered" "$RC $UNCHECKED_REASON"
w "$A80/sub/package.json" '{"name":"sub"}'
prep pnpm "$A80/sub"
check "80 pnpm from sub/, neither manifest has the entry" 1 "$RC"
w "$A80/package.json" '{"name":"app","packageManager":"pnpm@8.15.9"}'
prep pnpm "$A80/sub"
check "80 pnpm from sub/, only app/package.json has the entry → no stop" 0 "$RC"
rm "$A80/sub/package.json"
prep pnpm "$A80"
check "80 pnpm: the entry also in app/package.json → no stop" 0 "$RC"
w "$A80/package.json" '{"name":"app"}'
X80="$T/x80"; mkdir -p "$X80"; w "$X80/package.json" '{"packageManager":"pnpm@9.15.0"}'
tx80() { rm -rf "$X80/tmp"; mkdir -p "$X80/tmp"; TMP="$X80/tmp"; HG_CWD="$2"; UNCHECKED_REASON=""; UNCHECKED_HINT=""; hg_project_prepare "$1"; RC=$?; }
X80R="1 a package.json above hiveguard's temporary folder ($X80/package.json) would change what the check resolves; not covered"
tx80 pnpm "$A58"
check "80 above \$TMP: pnpm in project mode" "$X80R" "$RC $UNCHECKED_REASON"
rm -rf "$X80/tmp"; mkdir -p "$X80/tmp"; hg_project_empty pnpm; RC=$?
check "80 above \$TMP: pnpm empty project" "$X80R" "$RC $UNCHECKED_REASON"
tx80 npm "$A58"
check "80 above \$TMP: npm → no stop" 0 "$RC"
w "$A58/package.json" '{"name":"app","packageManager":"pnpm@9.15.0"}'
tx80 pnpm "$A58"
check "80 above \$TMP: pnpm, the project has its own entry → no stop" 0 "$RC"
w "$A58/package.json" '{"name":"app"}'
rm -rf "$X80" "$HOME/work"

# --- 81. stop 14 (a): a .env that sets BUN_CONFIG_ / NPM_CONFIG_ --------------------------------
E81="$HOME/t81/p"; mkdir -p "$E81/.git" "$E81/sub"; w "$E81/package.json" '{"name":"p"}'; w "$E81/bun.lock" '{}'
ENVR="when it resolves; the check never copies .env files"
OUT="$T/out81"
nosecret() {  # <label> — no .env file and no value anywhere the check wrote
  truth "$1: no .env file under \$TMP" test -z "$(find "$TMP" -name '.env*' 2>/dev/null)"
  truth "$1: no value under \$TMP" test -z "$(grep -rlE 's3cr3t-value|r\.example|hunter2' "$TMP" 2>/dev/null)"
  truth "$1: no value in the output" test -z "$(grep -lE 's3cr3t-value|r\.example|hunter2' "$OUT")"
  case "$UNCHECKED_REASON $UNCHECKED_HINT" in *s3cr3t*|*r.example*|*hunter2*) bad "$1: a value in the reason" ;; *) ok "$1: no value in the reason" ;; esac
}
row81() {  # <label> <manager> <cwd> <expected rc + reason> [<hint>]
  prep "$2" "$3" > "$OUT" 2>&1
  check "$1" "$4" "$RC $UNCHECKED_REASON"
  [ $# -ge 5 ] && check "$1: hint" "$5" "$UNCHECKED_HINT"
  nosecret "$1"
}
SEC='SECRET=s3cr3t-value
BUN_CONFIG_REGISTRY=http://r.example/'
w "$E81/.env" "$SEC"
row81 "81 BUN_CONFIG_REGISTRY in .env" bun "$E81" "1 bun would read BUN_CONFIG_REGISTRY from .env $ENVR" "set BUN_CONFIG_REGISTRY in your shell instead of in .env, then repeat"
w "$E81/.env" 'SECRET=s3cr3t-value
npm_config_registry=http://r.example/'
row81 "81 npm_config_registry" bun "$E81" "1 bun would read npm_config_registry from .env $ENVR"
w "$E81/.env" '  export NPM_CONFIG_REGISTRY=http://r.example/'
row81 "81 export NPM_CONFIG_REGISTRY" bun "$E81" "1 bun would read NPM_CONFIG_REGISTRY from .env $ENVR"
w "$E81/.env" 'SECRET=s3cr3t-value
  # BUN_CONFIG_REGISTRY=http://r.example/'
row81 "81 only in a comment" bun "$E81" "0 "
w "$E81/.env" 'MY_BUN_CONFIG_X=1'
row81 "81 inside a longer name" bun "$E81" "0 "
w "$E81/.env" 'DATABASE_URL=postgres://s3cr3t-value@db'
row81 "81 an application setting only" bun "$E81" "0 "
rm "$E81/.env"
for f in .env.local .env.production.local; do
  w "$E81/$f" "$SEC"
  row81 "81 in $f" bun "$E81" "1 bun would read BUN_CONFIG_REGISTRY from $f $ENVR" "set BUN_CONFIG_REGISTRY in your shell instead of in $f, then repeat"
  rm "$E81/$f"
done
w "$E81/.env" "$SEC"
row81 "81 .env one folder above the current folder, inside the top" bun "$E81/sub" "1 bun would read BUN_CONFIG_REGISTRY from .env $ENVR"
w "$E81/sub/.env" "$SEC"; rm "$E81/.env"
row81 "81 .env in the current folder below the top" bun "$E81/sub" "1 bun would read BUN_CONFIG_REGISTRY from sub/.env $ENVR"
rm "$E81/sub/.env"
w "$HOME/t81/.env" "$SEC"
row81 "81 .env above the top" bun "$E81" "0 "
rm "$HOME/t81/.env"; w "$E81/.env" "$SEC"
for m in npm pnpm yarn; do row81 "81 the first layout under $m" $m "$E81" "0 "; done
rm "$E81/.env"

# --- 82. stop 14 (b): a name the project's bunfig.toml or .npmrc uses ---------------------------
w "$E81/bunfig.toml" '[install]
registry = "$MY_REG"'
w "$E81/.env" 'MY_REG=https://s3cr3t-value.invalid/'
row81 "82 \$MY_REG in bunfig.toml, set in .env" bun "$E81" "1 bun would read MY_REG from .env $ENVR" "set MY_REG in your shell instead of in .env, then repeat"
w "$E81/.env" 'MY_REGISTRY=https://s3cr3t-value.invalid/'
row81 "82 a longer name in .env (whole word)" bun "$E81" "0 "
w "$E81/.env" 'OTHER=1'
row81 "82 the reference without the .env line" bun "$E81" "0 "
rm "$E81/bunfig.toml"; w "$E81/.env" 'MY_REG=https://s3cr3t-value.invalid/'
row81 "82 the .env line without the reference" bun "$E81" "0 "
w "$E81/.npmrc" '//reg.invalid/:_authToken=${NPM_TOKEN}'
w "$E81/.env" 'NPM_TOKEN=s3cr3t-value'
row81 "82 \${NPM_TOKEN} in .npmrc, set in .env" bun "$E81" "1 bun would read NPM_TOKEN from .env $ENVR"
rm "$E81/.npmrc" "$E81/.env"
mkdir -p "$E81/.env"
row81 "82 a .env that is a folder" bun "$E81" "1 .env could not be read; the check cannot tell whether bun takes settings from it"
rmdir "$E81/.env"
# (re-review F1) only a name being defined counts; nothing right of "=" is matched or printed
ENVU="has a line the check cannot read as a setting; the check cannot tell whether bun takes settings from it"
w "$E81/.env" 'K="-NPM_CONFIG_hunter2"'
row81 "82 F1 (a): the pattern inside a quoted value" bun "$E81" "0 "
w "$E81/.env" 'K=x-BUN_CONFIG_hunter2=1'
row81 "82 F1 (a): the pattern inside an unquoted value" bun "$E81" "0 "
w "$E81/.env" 'export   BUN_CONFIG_REGISTRY = http://r.example/'
row81 "82 F1 (a): export and blanks around =" bun "$E81" "1 bun would read BUN_CONFIG_REGISTRY from .env $ENVR"
w "$E81/bunfig.toml" '[install]
registry = "$MY_REG"'
w "$E81/.env" 'K="MY_REG hunter2"'
row81 "82 F1 (b): the referenced name inside a value" bun "$E81" "0 "
w "$E81/.env" 'export MY_REG=hunter2'
row81 "82 F1 (b): the referenced name defined with export" bun "$E81" "1 bun would read MY_REG from .env $ENVR"
rm "$E81/bunfig.toml"
w "$E81/.env" 'NPM_CONFIG_hunter2'
row81 "82 F1: a line without = → stop, the file named only" bun "$E81" "1 .env $ENVU"
w "$E81/.env" 'K="first
NPM_CONFIG_hunter2=x
"'
row81 "82 F1: a quoted value over several lines → stop, the file named only" bun "$E81" "1 .env $ENVU"
w "$E81/.env" 'K=abc\
NPM_CONFIG_hunter2=x'
row81 "82 F1: a continuation line → stop, the file named only" bun "$E81" "1 .env $ENVU"
w "$E81/.env" '
# a comment, a blank line above
K="a \"quoted\" hunter2" # trailing comment
J='"'"'single hunter2'"'"''
row81 "82 F1: ordinary shapes are read → no stop" bun "$E81" "0 "
# (re-review F2) a NUL byte: grep would call the file binary
ENVN="1 .env could not be read; the check cannot tell whether bun takes settings from it"
printf 'A=1\0\nBUN_CONFIG_REGISTRY=x\n' > "$E81/.env"
row81 "82 F2 (a): a NUL byte → could not be read" bun "$E81" "$ENVN"
w "$E81/bunfig.toml" '[install]
registry = "$MY_REG"'
printf 'A=1\0\nMY_REG=x\n' > "$E81/.env"
row81 "82 F2 (b): a NUL byte → could not be read" bun "$E81" "$ENVN"
rm "$E81/bunfig.toml" "$E81/.env"
# (re-review F3) a FIFO: no read before the regular-file test (a time limit: a regression fails, not hangs)
mkfifo "$E81/.env"
( prep bun "$E81" > "$OUT" 2>&1; printf '%s %s' "$RC" "$UNCHECKED_REASON" > "$T/fifo82" ) &
FP=$!; n=0
while kill -0 "$FP" 2>/dev/null && [ "$n" -lt 150 ]; do perl -e 'select(undef, undef, undef, 0.2)'; n=$((n + 1)); done
if kill -0 "$FP" 2>/dev/null; then
  kill "$FP" 2>/dev/null; printf '' > "$E81/.env"; wait "$FP" 2>/dev/null
  bad "82 F3: a .env that is a FIFO → the check hung"
else
  wait "$FP" 2>/dev/null
  check "82 F3: a .env that is a FIFO → could not be read" "$ENVN" "$(cat "$T/fifo82" 2>/dev/null)"
fi
rm -f "$E81/.env" "$T/fifo82"
Z82="$HOME/t82/none"; mkdir -p "$Z82"
w "$Z82/.env" "$SEC"
row81 "82 no project: BUN_CONFIG_REGISTRY" bun "$Z82" "1 bun would read BUN_CONFIG_REGISTRY from .env $ENVR"
w "$Z82/.env" 'NPM_TOKEN=s3cr3t-value'
row81 "82 no project: NPM_TOKEN only" bun "$Z82" "0 "
check "82 no project: mode" none "$PROJ_MODE"
rm -r "$HOME/t82"

# --- 83. the whole real tree and HOME around the P9 layouts -------------------------------------
outside() { ls -A "$T" | grep -v '^run[0-9]*$' | grep -v '^out81$'; }
O83="$(outside)"
S83="$(treesum "$HOME")"
prep bun "$F70"; w "$PROJ_COPY/bun.lock" '{}'; settle bun; hg_project_verify; vr=$?
check "83 layout 70: prepare, settle, verify" "0 0 0" "$RC $SR $vr"
check "83 layout 70: HOME identical" "$S83" "$(treesum "$HOME")"
S83="$(treesum "$HOME")"
prep npm "$W78/m"; w "$PROJ_COPY/package-lock.json" '{}'; settle npm
check "83 layout 78: prepare 0, settle 1" "0 1" "$RC $SR"
check "83 layout 78: HOME identical" "$S83" "$(treesum "$HOME")"
w "$E81/.env" "$SEC"; S83="$(treesum "$HOME")"
prep bun "$E81"
check "83 layout 81: prepare 1" 1 "$RC"
check "83 layout 81: HOME identical" "$S83" "$(treesum "$HOME")"
check "83 nothing created outside \$TMP" "$O83" "$(outside)"
rm "$E81/.env"

echo
if [ "$FAILS" -eq 0 ]; then echo "add-project: all checks passed ($OKS ok)"; else echo "add-project: $FAILS check(s) failed ($OKS ok)"; fi
[ "$FAILS" -eq 0 ]
