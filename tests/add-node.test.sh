#!/usr/bin/env bash
# tests/add-node.test.sh — the node resolver (bin/add-resolve-node.sh): npm and
# pnpm, and the interim answer for yarn and bun (plan §6, T3; design D§5.1).
# Stub managers and the stub scanner only (tests/add-helpers.sh): no real
# manager, no network, nothing written outside the sandbox.
set -uo pipefail
. "$(dirname "$0")/add-helpers.sh"
add_sandbox

# The caller's own hook routes must not leak into the cases.
unset XDG_CONFIG_HOME
for _v in $(compgen -e); do
  case "$(printf '%s' "$_v" | tr '[:upper:]' '[:lower:]')" in
    pnpm_config_*pnpmfile|npm_config_*pnpmfile|pnpm_pnpmfile|*_config_userconfig|*_config_globalconfig|*_config_*modules_dir|*_config_*virtual_store_dir) unset "$_v" ;;
  esac
done

R="$SB/bin/add-resolve-node.sh"
# Every node manager is a stub from the start: safe-add's own PATH also holds
# the machine's real managers, which must never run here.
for _m in npm pnpm yarn bun; do stub_tool "$_m" 0; done
# Safety (fix wave 7): every run through safe-add first asserts that each node
# manager's stub exists and is executable; otherwise the case fails loudly and
# safe-add is not started (its PATH would reach the machine's real manager).
stubs_ok() {
  local m
  for m in npm pnpm yarn bun; do
    if [ ! -f "$STUBS/$m" ] || [ ! -x "$STUBS/$m" ]; then
      check "SAFETY: the $m stub exists and is executable before the run" "stub present" "stub missing"
      printf 'SAFETY: the %s stub is missing; the run was refused\n' "$m" >&2
      return 1
    fi
  done
  return 0
}
eval "_node_run_add() $(declare -f run_add | sed '1d')"
run_add() {
  if ! stubs_ok; then ADD_RC=99; ADD_OUT=""; ADD_ERR=""; return 1; fi
  _node_run_add "$@"
}
t() {  # label command… — the command's status is the verdict
  local l="$1"; shift
  if "$@"; then check "$l" 0 0; else check "$l" "true" "false: $*"; fi
}
outl() { printf '%s\n' "$ADD_OUT" | grep -F -x -q -- "$1"; }
outh() { printf '%s\n' "$ADD_OUT" | grep -F -q -- "$1"; }
nouth() { ! outh "$1"; }
why() { outl "✖ NOT CHECKED — $1"; }
filel() { [ -f "$1" ] && [ "$(cat "$1")" = "$2" ]; }       # file content exactly
calls() { [ "$(stub_calls "$1")" = "$2" ]; }
notrun() { [ ! -e "$STUBS/$1.argv" ]; }
clr() {
  rm -f "$STUBS"/*.argv "$STUBS"/*.argv.* "$STUBS"/*.cwd "$STUBS"/*.env "$STUBS"/*.calls \
        "$STUBS"/*.rescwd "$STUBS"/*.respkg "$STUBS"/*.tmpstate "$STUBS"/L.* "$STUBS"/osv.L
}
nl() { printf '%s\n' "$@"; }

# nstub <manager> <exit> <shell body run on the resolution call, in its cwd>
# The resolution call is told apart by its no-install switch; every other call
# is the install: it records whether the run's temp folder still exists.
nstub() {
  local mgr="$1" rc="$2" body="${3:-}" flag
  case "$mgr" in npm) flag=--package-lock-only ;; *) flag=--lockfile-only ;; esac
  stub_reset "$mgr"
  stub_script "$mgr" <<EOF
for _w in "\$@"; do
  if [ "\$_w" = $flag ]; then
    pwd > "\$_d/$mgr.rescwd"
    cp "\$_d/$mgr.env" "\$_d/$mgr.env.res"
    cp package.json "\$_d/$mgr.respkg" 2>/dev/null
    $body
    exit $rc
  fi
done
_t=\$(sed -n 's|^\(.*/hiveguard-add\.[^/]*\).*|\1|p' "\$_d/$mgr.rescwd" 2>/dev/null)
if [ -n "\$_t" ] && [ -d "\$_t" ]; then echo present; else echo gone; fi > "\$_d/$mgr.tmpstate"
exit 0
EOF
  if [ ! -f "$STUBS/$mgr" ] || [ ! -x "$STUBS/$mgr" ]; then
    check "SAFETY: nstub $mgr wrote an executable stub" "stub present" "stub missing"
  fi
}
cpto() { printf 'cp %s %s || exit 9' "$(_add_sq "$1")" "$(_add_sq "$2")"; }   # stub body: write a fixture
NPML="$HG_FIX/npm-leftpad.package-lock.json"
PNPL="$HG_FIX/pnpm-leftpad.pnpm-lock.yaml"

spec() { local f="$SB/spec.$1"; shift; nl "$@" > "$f"; printf '%s' "$f"; }
SP_LP="$(spec lp '1 left-pad 1.3.0')"
# osv_keep: after stub_osv, keep a copy of every -L file the scanner got (L.1, L.2…)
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
osv() { stub_osv "${2:-0}" "$1"; osv_keep; }   # spec [scanner exit: 1 = findings]
# spec lines from a fixture: the named package first, then the others, $2 lines in all
spec_npm() {  # fixture count named → spec file
  local f="$SB/spec.npm.$2"
  { printf '1 %s\n' "$3"
    jq -r '[ (.packages // {}) | to_entries[] | select(.key != "") | select((.value.link // false) != true)
             | ((.value.name // (.key | split("node_modules/") | last)) + " " + (.value.version // "0")) ]
           | unique | .[]' "$1" | grep -v -F -x -- "$3" | sed 's/^/1 /'; } | head -n "$2" > "$f"
  printf '%s' "$f"
}
spec_pnpm() {  # fixture count named
  local f="$SB/spec.pnpm.$2"
  { printf '1 %s\n' "$3"
    awk '/^packages:/ {p=1; next} p && /^[^[:space:]#]/ {p=0} p && /^  [^ ].*:$/ {print}' "$1" \
      | sed -e 's/^  //' -e 's/:$//' -e "s/^'//" -e "s/'\$//" -e 's/@\([^@]*\)$/ \1/' \
      | grep -v -F -x -- "$3" | sed 's/^/1 /'; } | head -n "$2" > "$f"
  printf '%s' "$f"
}

mkproj() {  # dir [package.json text]
  mkdir -p "$1/.git"; printf '%s\n' "${2:-{\"name\":\"app\"\}}" > "$1/package.json"
}
P="$HOME/p1"; mkproj "$P"
cd "$P" || exit 1

# --- 1. a clean tree (npm): where line, argv, switches, install, environment ---------
clr; nstub npm 0 "$(cpto "$NPML" package-lock.json)"; osv "$SP_LP"
snapshot_tree "$P" "$SB/p1.before"
run_add npm left-pad
check "npm clean: exit 0" 0 "$ADD_RC"
t "npm clean: first line" outl "hiveguard add: checking left-pad (npm) before installing"
t "npm clean: where line (project, with ~)" outl "resolved by npm in a throwaway copy of this project (~/p1) — your project was not touched"
t "npm clean: no lockfile line" outl "this project has no package-lock.json: every package in the tree counts, not only what this add brings"
t "npm clean: count line" outl "tree checked: 1 packages (npm)"
t "npm clean: outcome" outl "✓ checked and clean — no known vulnerabilities in the tree"
t "npm clean: resolution argv, the four switches last" filel "$STUBS/npm.argv.1" "$(nl install left-pad --package-lock-only --ignore-scripts --no-audit --no-fund)"
t "npm clean: resolution ran in the copy under the temp folder" grep -q '/hiveguard-add\.[^/]*/npm/proj$' "$STUBS/npm.rescwd"
t "npm clean: install argv, pinned to the checked version" filel "$STUBS/npm.argv.2" "$(nl install left-pad@1.3.0)"
t "npm clean: the guard word" outl "→ installing: npm install left-pad@1.3.0"
t "npm clean: the pin note" outl "checked left-pad@latest = 1.3.0; installing exactly that"
t "install env: cwd is the current folder" filel "$STUBS/npm.cwd" "$P"
t "install env: the temp folder is gone when the install runs" filel "$STUBS/npm.tmpstate" gone
t "install env: nothing of the temp folder in the environment" eval '! grep -q "hiveguard-add\." "$STUBS/npm.env"'
t "install env: no argv word in the temp folder" eval '! grep -q "hiveguard-add\." "$STUBS/npm.argv.2"'
assert_tree_unchanged "$P" "$SB/p1.before"
t "scanner got the copy's lockfile" cmp -s "$STUBS/L.1" "$NPML"
t "no baseline without a lockfile" eval '[ ! -e "$STUBS/L.2" ]'

# --- 2. a clean tree (pnpm): switches, XDG, store ----------------------------------
clr; nstub pnpm 0 "$(cpto "$PNPL" pnpm-lock.yaml)"; osv "$SP_LP"
run_add pnpm left-pad
check "pnpm clean: exit 0" 0 "$ADD_RC"
t "pnpm clean: where line" outl "resolved by pnpm in a throwaway copy of this project (~/p1) — your project was not touched"
TMPR="$(sed -n 's|^\(.*/hiveguard-add\.[^/]*\).*|\1|p' "$STUBS/pnpm.rescwd")"
t "pnpm clean: the temp folder was read from the resolution cwd" [ -n "$TMPR" ]
t "pnpm clean: resolution argv, the four switches last" filel "$STUBS/pnpm.argv.1" "$(nl add left-pad --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir "$TMPR/pnpm/store")"
t "pnpm clean: XDG_CACHE_HOME passed" grep -q -x "XDG_CACHE_HOME=$TMPR/pnpm/xdg/cache" "$STUBS/pnpm.env.res"
t "pnpm clean: XDG_STATE_HOME passed" grep -q -x "XDG_STATE_HOME=$TMPR/pnpm/xdg/state" "$STUBS/pnpm.env.res"
t "pnpm clean: install argv, pinned" filel "$STUBS/pnpm.argv.2" "$(nl add left-pad@1.3.0)"
t "pnpm clean: the guard word" outl "→ installing: pnpm add left-pad@1.3.0"
t "pnpm clean: the pin note" outl "checked left-pad@latest = 1.3.0; installing exactly that"
t "pnpm install env: no XDG or temp path in the environment" eval '! grep -q "hiveguard-add\.\|^XDG_CACHE_HOME=\|^XDG_STATE_HOME=" "$STUBS/pnpm.env"'
t "pnpm install env: temp folder gone" filel "$STUBS/pnpm.tmpstate" gone
t "pnpm install env: cwd" filel "$STUBS/pnpm.cwd" "$P"
t "pnpm: lockfile handed over" cmp -s "$STUBS/L.1" "$PNPL"

# --- 3. failures of the manager --------------------------------------------------------
clr; nstub npm 1 "printf 'npm warn x\nnpm error code E404\nnpm error 404 Not Found\nnpm error log at /x\n' >&2"; osv "$SP_LP"
run_add npm left-pad
check "npm exits 1: exit 3" 3 "$ADD_RC"
t "npm exits 1: message is the npm error line" why "npm could not resolve the tree (exit 1): npm error code E404"
t "npm exits 1: install not run" calls npm 1
t "npm exits 1: scanner not run" notrun osv-scanner

clr; nstub pnpm 254 "printf ' WARN  something\n[ENOENT] ENOENT: no such file, open x\nProgress: done\n' >&2"
run_add pnpm left-pad
t "pnpm [ENOENT] picked although it has no ERR_PNPM_ prefix" why "pnpm could not resolve the tree (exit 254): [ENOENT] ENOENT: no such file, open x"
clr; nstub pnpm 1 "printf 'Progress: resolved 1\n ERR_PNPM_FETCH_404  GET x: Not Found\nlast\n' >&2"
run_add pnpm left-pad
t "pnpm ERR_PNPM_ line picked from the middle" why "pnpm could not resolve the tree (exit 1): ERR_PNPM_FETCH_404  GET x: Not Found"
clr; nstub pnpm 1 "printf '[ENOENT] first\n ERR_PNPM_NO_MATCHING_VERSION  later\n' >&2"
run_add pnpm left-pad
t "pnpm: an ERR_PNPM_ line wins over an earlier bracket line" why "pnpm could not resolve the tree (exit 1): ERR_PNPM_NO_MATCHING_VERSION  later"
clr; nstub pnpm 1 "printf '[ENOENT] on stderr\n' >&2; printf ' ERR_PNPM_X  on stdout\n'"
run_add pnpm left-pad
t "pnpm: an ERR_PNPM_ line on stdout wins over a bracket line on stderr" why "pnpm could not resolve the tree (exit 1): ERR_PNPM_X  on stdout"

clr; nstub npm 3 "echo 'last words' >&2"
run_add npm left-pad
check "return codes: npm exits 3 → exit 3" 3 "$ADD_RC"
t "return codes: the could-not-resolve reason" why "npm could not resolve the tree (exit 3): last words"
t "return codes: not internal, not nothing" eval '! outh internal && ! outh "nothing to check"'

SLP="6.$$$RANDOM"   # unique: parallel runs of this file must not see each other
clr; nstub npm 0 "sleep $SLP"
HIVEGUARD_ADD_TIMEOUT=1 run_add npm left-pad
check "time limit: exit 3" 3 "$ADD_RC"
t "time limit: reason" why "resolving took longer than 1s"
t "time limit: install not run (the stub may be stopped before it records itself)" eval '[ ! -e "$STUBS/npm.tmpstate" ] && [ "$(stub_calls npm)" -le 1 ]'
sleep 1
t "time limit: the stub's process is gone" eval '! pgrep -f "sleep $SLP" >/dev/null 2>&1'

# --- 4. status checks: nothing written, unreadable, empty -------------------------
clr; nstub npm 0 ":"
run_add npm left-pad
check "npm writes nothing: exit 3" 3 "$ADD_RC"
t "npm writes nothing: the settle reason" why "npm reported success but did not change a lockfile; there is no tree from this add to check"
t "npm writes nothing: the hint" outl "  if everything you named is already in the project there is nothing to add. To look at the project as it is: hiveguard scan"
t "npm writes nothing: scanner not run, install not run" eval 'notrun osv-scanner && calls npm 1'
clr; nstub npm 0 "printf '\\000\\001\\377noise\\n' > package-lock.json"
run_add npm left-pad
check "npm binary noise: exit 3" 3 "$ADD_RC"
t "npm binary noise: could not be read" why "npm could not resolve the tree (exit 0): its lockfile package-lock.json could not be read"
t "npm binary noise: scanner not run" notrun osv-scanner
clr; nstub npm 0 ": > package-lock.json"
run_add npm left-pad
check "npm empty lockfile: exit 3" 3 "$ADD_RC"
t "npm empty lockfile: could not be read" why "npm could not resolve the tree (exit 0): its lockfile package-lock.json could not be read"
clr; nstub npm 0 "echo '{\"packages\":{\"\":{}}}' > package-lock.json"
run_add npm left-pad
t "npm lockfile with no packages: not checked" why "npm could not resolve the tree (exit 0): its lockfile package-lock.json lists no packages"
clr; nstub pnpm 0 "printf '\\000\\001\\377noise\\n' > pnpm-lock.yaml"
run_add pnpm left-pad
check "pnpm binary noise: exit 3" 3 "$ADD_RC"
t "pnpm binary noise: lists no packages" why "pnpm could not resolve the tree (exit 0): its lockfile pnpm-lock.yaml lists no packages"

# --- 5. arguments: flags, specs, hostile words -----------------------------------------
clr; nstub npm 0 "$(cpto "$NPML" package-lock.json)"; osv "$SP_LP"
run_add npm left-pad --foo
check "unknown flag: exit 3" 3 "$ADD_RC"
t "unknown flag: reason" why "'--foo' is not understood by the check (npm)"
t "unknown flag: manager not run" notrun npm
run_add --allow-unchecked npm left-pad --foo
t "unknown flag + --allow-unchecked: the plain install" filel "$STUBS/npm.argv" "$(nl install left-pad --foo)"
clr; run_add npm left-pad --registry
t "a value flag without its value: not understood" why "'--registry' is not understood by the check (npm)"
run_add npm left-pad --registry=
t "--registry= empty: not understood" why "'--registry=' is not understood by the check (npm)"
run_add npm -D
check "no package named: usage, exit 2" 2 "$ADD_RC"
t "no package named: message" eval 'printf "%s\n" "$ADD_ERR" | grep -q -F "no package named"'

mkdir -p "$SB/globdir"; : > "$SB/globdir/a b1"; : > "$SB/globdir/a bc"
( cd "$SB/globdir" && clr && run_add npm 'a b*' && printf '%s\n%s\n' "$ADD_RC" "$ADD_OUT" > "$SB/glob.out" )
t "hostile: blank and * refused, named as typed" grep -q -F -x "✖ NOT CHECKED — 'a b*' is not a registry package (git, URL, file and alias installs are not covered)" "$SB/glob.out"
t "hostile: manager not run" notrun npm
clr; run_add npm left-pad ''
t "hostile: empty argument refused" why "'' is not understood by the check (npm)"
t "hostile: empty argument, manager not run" notrun npm
run_add npm left-pad --
t "hostile: -- refused" why "'--' is not understood by the check (npm)"
run_add npm $'left\npad'
t "hostile: a newline is not printed, the reason stays one line" why "'left?pad' is not understood by the check (npm)"
run_add pnpm $'x\ty'
t "hostile: a tab (pnpm)" why "'x?y' is not understood by the check (pnpm)"
t "hostile: nothing run" eval 'notrun npm && notrun pnpm'
for s in 'git+https://github.com/x/y.git' './dir' 'user/repo' 'name@npm:other' 'file:../x' \
         'https://example.com/x.tgz' 'x.tgz' 'left-pad@github:x/y' '@scope' '@scope/' 'left-pad@' '_x' '.x' \
         'foo@x.tgz' 'foo@1.0.0.tar' 'foo@a.tar.gz' '@s/foo@b.TGZ'; do
  clr; run_add npm "$s"
  t "not a registry package: $s" why "'$s' is not a registry package (git, URL, file and alias installs are not covered)"
  t "not a registry package: $s — manager not run" notrun npm
done

clr; nstub npm 0 "$(cpto "$NPML" package-lock.json)"; osv "$(spec scoped '1 @types/node 20.1.0' '1 left-pad 1.3.0')"
run_add npm '@types/node@^20.1.0' left-pad@1.3.0
check "scoped spec with a range: exit 0" 0 "$ADD_RC"
t "scoped spec: label" outl "hiveguard add: checking @types/node@^20.1.0, left-pad@1.3.0 (npm) before installing"
t "scoped spec: resolution argv" filel "$STUBS/npm.argv.1" "$(nl install '@types/node@^20.1.0' left-pad@1.3.0 --package-lock-only --ignore-scripts --no-audit --no-fund)"
clr; nstub npm 0 "$(cpto "$NPML" package-lock.json)"; osv "$SP_LP"
run_add npm '@types/node@^20.1.0' left-pad
t "the named packages are required names (the scanner did not list @types/node)" why "the scanner did not see '@types/node' in the resolved tree"
clr; nstub npm 0 "$(cpto "$NPML" package-lock.json)"; osv "$(spec two '1 left-pad 1.3.0' '1 ms 2.0.0')"
run_add npm left-pad 'ms@>=1 <3'
t "several packages: label" outl "hiveguard add: checking left-pad, ms@>=1 <3 (npm) before installing"
t "several packages: both in the resolution argv" filel "$STUBS/npm.argv.1" "$(nl install left-pad 'ms@>=1 <3' --package-lock-only --ignore-scripts --no-audit --no-fund)"
t "several packages: both in the install argv, the range one word and as typed" filel "$STUBS/npm.argv.2" "$(nl install left-pad@1.3.0 'ms@>=1 <3')"

NF=(-D --save-dev -E --save-exact -S --save -P --save-prod -O --save-optional --save-peer --no-save
    --registry https://r.example/ --registry=https://r2.example/ --legacy-peer-deps -w ws-a --workspace ws-b)
clr; nstub npm 0 "$(cpto "$NPML" package-lock.json)"; osv "$SP_LP"
run_add npm left-pad@1.3.0 "${NF[@]}"
check "npm flags: exit 0" 0 "$ADD_RC"
t "npm flags: every flag carried into the resolution" filel "$STUBS/npm.argv.1" "$(nl install left-pad@1.3.0 "${NF[@]}" --package-lock-only --ignore-scripts --no-audit --no-fund)"
t "npm flags: every flag kept in the install" filel "$STUBS/npm.argv.2" "$(nl install left-pad@1.3.0 "${NF[@]}")"
PF=(-D --save-dev -P --save-prod -O --save-optional --save-peer -E --save-exact -w --workspace-root)
clr; nstub pnpm 0 "$(cpto "$PNPL" pnpm-lock.yaml)"; osv "$SP_LP"
run_add pnpm "${PF[@]}" left-pad
check "pnpm flags: exit 0" 0 "$ADD_RC"
t "pnpm flags: -w takes no value, every flag carried" filel "$STUBS/pnpm.argv.1" "$(nl add "${PF[@]}" left-pad --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir "$(sed -n 's|^\(.*/hiveguard-add\.[^/]*\).*|\1|p' "$STUBS/pnpm.rescwd")/pnpm/store")"
t "pnpm flags: kept in the install (-w: the root importer gives the pin)" filel "$STUBS/pnpm.argv.2" "$(nl add "${PF[@]}" left-pad@1.3.0)"
clr; run_add pnpm left-pad --registry https://r.example/
t "pnpm: --registry is not on pnpm's list" why "'--registry' is not understood by the check (pnpm)"
run_add pnpm left-pad --legacy-peer-deps
t "pnpm: an npm-only flag is refused" why "'--legacy-peer-deps' is not understood by the check (pnpm)"

# --- 6. -g: hiveguard's empty project, never the project copy -------------------------
G="$HOME/pg"; mkproj "$G"; mkdir -p "$G/node_modules"   # prepare would stop here (stop 13)
cd "$G" || exit 1
for m in npm pnpm; do
  case "$m" in npm) lf="$NPML"; ln=package-lock.json; vb=install ;; pnpm) lf="$PNPL"; ln=pnpm-lock.yaml; vb=add ;; esac
  clr; nstub "$m" 0 "$(cpto "$lf" "$ln")"; osv "$SP_LP"
  run_add "$m" -g left-pad
  check "$m -g: exit 0 (prepare not used: its stop 13 would refuse this folder)" 0 "$ADD_RC"
  t "$m -g: where line" outl "global install: resolved by $m in an empty project"
  t "$m -g: no no-lockfile line" nouth "this project has no"
  t "$m -g: resolved in the empty project" grep -q "/hiveguard-add\.[^/]*/$m/proj\$" "$STUBS/$m.rescwd"
  t "$m -g: hiveguard's own package.json" filel "$STUBS/$m.respkg" '{"name":"hiveguard-resolve","private":true}'
  t "$m -g: -g not in the resolution argv" eval '! grep -q -x -- -g "$STUBS/$m.argv.1"'
  t "$m -g: -g kept in the install, the package pinned" filel "$STUBS/$m.argv.2" "$(nl "$vb" -g left-pad@1.3.0)"
  t "$m -g: settled (the scanner got the lockfile)" cmp -s "$STUBS/L.1" "$lf"
done
clr; nstub npm 0 "$(cpto "$NPML" package-lock.json)"; osv "$SP_LP"
run_add npm left-pad --global
t "npm --global: where line" outl "global install: resolved by npm in an empty project"
t "npm --global: not in the resolution argv" filel "$STUBS/npm.argv.1" "$(nl install left-pad --package-lock-only --ignore-scripts --no-audit --no-fund)"

# --- 7. outside a project ------------------------------------------------------------
cd "$SB/work" || exit 1
snapshot_tree "$SB/work" "$SB/work.before"
clr; nstub npm 0 "$(cpto "$NPML" package-lock.json)"; osv "$SP_LP"
run_add npm left-pad
check "outside: exit 0" 0 "$ADD_RC"
t "outside: where line" outl "no package.json in this folder or above: resolved by npm in an empty project — the newest mutually compatible versions, as installing here would"
t "outside: no no-lockfile line" nouth "this project has no"
t "outside: no baseline" eval '[ -e "$STUBS/L.1" ] && [ ! -e "$STUBS/L.2" ]'
t "outside: hiveguard's package.json" filel "$STUBS/npm.respkg" '{"name":"hiveguard-resolve","private":true}'
t "outside: install in the current folder" filel "$STUBS/npm.cwd" "$SB/work"
assert_tree_unchanged "$SB/work" "$SB/work.before"
clr; nstub pnpm 0 ":"
run_add pnpm left-pad
t "outside, nothing written: reason without the project hint" why "pnpm reported success but did not change a lockfile; there is no tree from this add to check"
t "outside, nothing written: no hint" nouth "hiveguard scan"

# --- 8. project copy: baseline, findings split, nested layout, members ----------------
B="$HOME/pb"; mkproj "$B"; cp "$NPML" "$B/package-lock.json"
LPMS="$SB/lpms.package-lock.json"
jq '.packages["node_modules/ms"] = {"version":"2.0.0","resolved":"https://registry.npmjs.org/ms/-/ms-2.0.0.tgz"}' "$NPML" > "$LPMS"
cd "$B" || exit 1
clr; nstub npm 0 "$(cpto "$LPMS" package-lock.json)"
osv "$(spec split '1 left-pad 1.3.0 GHSA-old 5.0' '1 ms 2.0.0 GHSA-new 5.0' '2 left-pad 1.3.0 GHSA-old 5.0')" 1
run_add npm ms
check "split: exit 0 (findings, not critical)" 0 "$ADD_RC"
t "split: no no-lockfile line" nouth "this project has no"
t "split: the finding of the add" eval 'outh "ms@2.0.0" && ! outh "left-pad@1.3.0 "'
t "split: findings line counts only the new one" outl "⚠ findings: 1 known vulnerabilities in 1 packages (high: 0), none critical — proceeding"
t "split: the dim line" outl "already in your project and unchanged by this add: 1 packages with known vulnerabilities — not counted here, see the daily report (or run: hiveguard scan)"
t "split: baseline handed over (the project's lockfile as it was)" cmp -s "$STUBS/L.2" "$NPML"
t "split: baseline under before/" grep -q '/npm/before/package-lock.json$' "$STUBS/L.2.path"
clr; osv "$(spec old '1 left-pad 1.3.0 GHSA-old 5.0' '1 ms 2.0.0' '2 left-pad 1.3.0 GHSA-old 5.0')" 1
nstub npm 0 "$(cpto "$LPMS" package-lock.json)"
run_add npm ms
check "only an old finding: exit 0" 0 "$ADD_RC"
t "only an old finding: clean" outl "✓ checked and clean — no known vulnerabilities in the tree"
t "only an old finding: the dim line" outh "already in your project and unchanged by this add: 1 packages"
t "only an old finding: installed" filel "$STUBS/npm.argv.2" "$(nl install ms@2.0.0)"
clr; osv "$(spec named '1 left-pad 1.3.0 GHSA-old 5.0' '2 left-pad 1.3.0 GHSA-old 5.0')" 1
nstub npm 0 "$(cpto "$NPML" package-lock.json); echo >> package-lock.json"
run_add npm left-pad
t "named package already present with a finding: counted" outl "⚠ findings: 1 known vulnerabilities in 1 packages (high: 0), none critical — proceeding"
t "named package already present: not in the dim line" nouth "already in your project"

# NOCHANGE: the manager touches nothing, the lockfile already holds the package
clr; nstub npm 0 ":"; osv "$(spec nochg '1 left-pad 1.3.0' '2 left-pad 1.3.0')"
run_add npm left-pad
check "nothing changes: exit 0" 0 "$ADD_RC"
t "nothing changes: the note" outl "this add changes nothing: left-pad already in package-lock.json; checked as the lockfile has it"
t "nothing changes: clean" outl "✓ checked and clean — no known vulnerabilities in the tree"
t "nothing changes: count" outl "tree checked: 1 packages (npm)"
clr; nstub pnpm 0 ":"; osv "$(spec nochgp '1 left-pad 1.3.0' '1 ms 2.0.0' '2 left-pad 1.3.0' '2 ms 2.0.0')"
PN="$HOME/pn"; mkproj "$PN"
nl "lockfileVersion: '9.0'" "" "importers:" "" "  .:" "    dependencies:" \
   "      left-pad:" "        specifier: ^1.3.0" "        version: 1.3.0" \
   "      ms:" "        specifier: ^2.0.0" "        version: 2.0.0" "" \
   "packages:" "" "  left-pad@1.3.0:" "    resolution: {integrity: sha512-B}" "" \
   "  ms@2.0.0:" "    resolution: {integrity: sha512-C}" > "$PN/pnpm-lock.yaml"
cd "$PN" || exit 1
run_add pnpm left-pad ms
t "nothing changes (pnpm, two names): the note" outl "this add changes nothing: left-pad, ms already in pnpm-lock.yaml; checked as the lockfile has it"
cd "$B" || exit 1
clr; nstub npm 0 "printf '{\"name\":\"app\",\"dependencies\":{\"ms\":\"2\"}}\n' > package.json"
run_add npm ms
check "manifest only: exit 3" 3 "$ADD_RC"
t "manifest only: reason" why "npm changed package.json and wrote no lockfile; the check cannot tell what this add would install"
t "manifest only: scanner not run" notrun osv-scanner

# nested layout: top-level manifest and lockfile, the current folder a nested project
N="$HOME/pnest"; mkproj "$N"; printf '{"top":1}\n' > "$N/package-lock.json"
mkdir -p "$N/sub"; printf '{"name":"sub"}\n' > "$N/sub/package.json"; cp "$NPML" "$N/sub/package-lock.json"
cd "$N/sub" || exit 1
clr; nstub npm 0 "$(cpto "$LPMS" package-lock.json)"; osv "$(spec nest '1 left-pad 1.3.0' '1 ms 2.0.0' '2 left-pad 1.3.0')"
run_add npm ms
check "nested: exit 0" 0 "$ADD_RC"
t "nested: where line names the nested folder" outl "resolved by npm in a throwaway copy of this project (~/pnest/sub) — your project was not touched"
t "nested: the lockfile the stub wrote" cmp -s "$STUBS/L.1" "$LPMS"
t "nested: baseline is the nested lockfile's old content" cmp -s "$STUBS/L.2" "$NPML"
clr; nstub npm 0 "$(cpto "$LPMS" ../package-lock.json)"; osv "$SP_LP"
run_add npm ms
check "nested, top lockfile changed: exit 3" 3 "$ADD_RC"
t "nested, top lockfile changed: reason" why "npm wrote its lockfile to package-lock.json, not where this folder's project keeps it; the check cannot tell which project the package goes into"
t "nested, top lockfile changed: scanner not run" notrun osv-scanner

# workspace members: the stub changes the root lockfile
W="$HOME/pws"; mkproj "$W" '{"name":"root","workspaces":["packages/*"]}'
mkdir -p "$W/packages/a"; printf '{"name":"member-a"}\n' > "$W/packages/a/package.json"
cp "$NPML" "$W/package-lock.json"
cd "$W/packages/a" || exit 1
clr; nstub npm 0 "$(cpto "$LPMS" ../../package-lock.json)"; osv "$(spec ws '1 left-pad 1.3.0' '1 ms 2.0.0' '2 left-pad 1.3.0')"
run_add npm ms
check "npm member: exit 0" 0 "$ADD_RC"
t "npm member: where line names the root" outl "resolved by npm in a throwaway copy of this project (~/pws) — your project was not touched"
t "npm member: ran in the member folder of the copy" grep -q '/npm/proj/packages/a$' "$STUBS/npm.rescwd"
WP="$HOME/pwsp"; mkproj "$WP" '{"name":"root"}'; printf 'packages:\n  - "packages/*"\n' > "$WP/pnpm-workspace.yaml"
mkdir -p "$WP/packages/a"; printf '{"name":"member-a"}\n' > "$WP/packages/a/package.json"
cd "$WP/packages/a" || exit 1
clr; nstub pnpm 0 "$(cpto "$HG_FIX/pnpm-ws-member-leftpad.pnpm-lock.yaml" ../../pnpm-lock.yaml)"
osv "$(spec_pnpm "$HG_FIX/pnpm-ws-member-leftpad.pnpm-lock.yaml" 2 'left-pad 1.3.0')"
run_add pnpm left-pad
check "pnpm member: exit 0" 0 "$ADD_RC"
t "pnpm member: pinned from the member's importer" filel "$STUBS/pnpm.argv.2" "$(nl add left-pad@1.3.0)"
t "pnpm member: where line names the root" outl "resolved by pnpm in a throwaway copy of this project (~/pwsp) — your project was not touched"
t "pnpm member: no lockfile before → the no-lockfile line" outl "this project has no pnpm-lock.yaml: every package in the tree counts, not only what this add brings"
clr; nstub pnpm 0 "$(cpto "$HG_FIX/pnpm-ws-leftpad.pnpm-lock.yaml" ../../pnpm-lock.yaml)"
osv "$(spec_pnpm "$HG_FIX/pnpm-ws-leftpad.pnpm-lock.yaml" 3 'left-pad 1.3.0')"
run_add pnpm left-pad
t "pnpm member: left-pad only under the root importer → not certain" why "the version pnpm chose for left-pad could not be read from pnpm-lock.yaml with certainty; installing it as typed could pick a different one"
t "pnpm member, not certain: nothing installed" calls pnpm 1

# --- 9. stops of the project helper reach the output unchanged --------------------------
S13="$HOME/p13"; mkproj "$S13"; mkdir -p "$S13/node_modules/x"
cd "$S13" || exit 1
clr; nstub npm 0 "$(cpto "$NPML" package-lock.json)"; osv "$SP_LP"
run_add npm left-pad
check "stop 13 from prepare: exit 3" 3 "$ADD_RC"
t "stop 13 from prepare: reason" why "this project has installed packages (~/p13/node_modules) and no package-lock.json; npm would start from the installed versions, which the check does not copy"
t "stop 13 from prepare: hint" outl "  write the lockfile first (npm install --package-lock-only --ignore-scripts), then repeat"
t "stop 13 from prepare: manager not run" notrun npm
S13W="$HOME/p13w"; mkproj "$S13W" '{"name":"root","workspaces":["m"]}'
mkdir -p "$S13W/m/node_modules/x"; printf '{"name":"m"}\n' > "$S13W/m/package.json"
cd "$S13W/m" || exit 1
clr; nstub npm 0 "$(cpto "$NPML" ../package-lock.json)"; osv "$SP_LP"
run_add npm left-pad
check "stop 13 from settle: exit 3" 3 "$ADD_RC"
t "stop 13 from settle: reason" why "this project has installed packages (~/p13w/m/node_modules) and no package-lock.json; npm would start from the installed versions, which the check does not copy"
t "stop 13 from settle: hint" outl "  write the lockfile first (npm install --package-lock-only --ignore-scripts), then repeat"
t "stop 13 from settle: scanner not run" notrun osv-scanner
HP="$HOME/phook"; mkproj "$HP"; printf 'module.exports = {}\n' > "$HP/.pnpmfile.cjs"
cd "$HP" || exit 1
clr; nstub pnpm 0 "$(cpto "$PNPL" pnpm-lock.yaml)"; osv "$SP_LP"
run_add pnpm left-pad
check "prepare stop (project hook file): exit 3" 3 "$ADD_RC"
t "prepare stop: its reason names the file" outh ".pnpmfile.cjs"
t "prepare stop: manager not run" notrun pnpm

# npm-shrinkwrap.json: copied to package-lock.json for the scanner, never renamed
SW="$HOME/psw"; mkproj "$SW"; cp "$NPML" "$SW/npm-shrinkwrap.json"
cd "$SW" || exit 1
clr; nstub npm 0 "$(cpto "$LPMS" npm-shrinkwrap.json)"; osv "$(spec sw '1 left-pad 1.3.0' '1 ms 2.0.0' '2 left-pad 1.3.0')"
run_add npm ms
check "shrinkwrap: exit 0" 0 "$ADD_RC"
t "shrinkwrap: handed over as package-lock.json in a folder of its own" grep -q '/npm/scan/package-lock.json$' "$STUBS/L.1.path"
t "shrinkwrap: the content npm wrote" cmp -s "$STUBS/L.1" "$LPMS"
t "shrinkwrap: baseline is the old shrinkwrap" cmp -s "$STUBS/L.2" "$NPML"
t "shrinkwrap: no no-lockfile line" nouth "this project has no"

# npm also rewrites a copied yarn.lock: never read, never handed over
Y="$HOME/pyl"; mkproj "$Y"; cp "$NPML" "$Y/package-lock.json"; printf '# yarn lockfile v1\n' > "$Y/yarn.lock"
cd "$Y" || exit 1
clr; nstub npm 0 "$(cpto "$LPMS" package-lock.json); echo 'rewritten' >> yarn.lock"
osv "$(spec yl '1 left-pad 1.3.0' '1 ms 2.0.0' '2 left-pad 1.3.0')"
run_add npm ms
check "npm rewrites yarn.lock too: exit 0" 0 "$ADD_RC"
t "npm rewrites yarn.lock too: only package-lock.json and its baseline scanned" eval '[ -e "$STUBS/L.2" ] && [ ! -e "$STUBS/L.3" ] && ! grep -q yarn.lock "$STUBS/osv.L"'

# --- 10. the node_modules tripwire ---------------------------------------------------
cd "$P" || exit 1
clr; nstub npm 0 "$(cpto "$NPML" package-lock.json); mkdir -p node_modules/left-pad"; osv "$SP_LP"
run_add npm left-pad
check "tripwire npm: exit 3" 3 "$ADD_RC"
t "tripwire npm: reason" why "internal: npm installed packages into the copy instead of only resolving"
t "tripwire npm: scanner not run" notrun osv-scanner
clr; nstub npm 0 "mkdir -p node_modules/left-pad"
run_add npm left-pad
t "tripwire before the settle (no lockfile written either)" why "internal: npm installed packages into the copy instead of only resolving"
clr; nstub pnpm 0 "$(cpto "$PNPL" pnpm-lock.yaml); mkdir -p node_modules/.pnpm"; osv "$SP_LP"
run_add pnpm left-pad
check "tripwire pnpm, switch closed: exit 3" 3 "$ADD_RC"
t "tripwire pnpm, switch closed: reason" why "internal: pnpm installed packages into the copy instead of only resolving"
cp "$R" "$SB/node.keep"
sed 's/^_HGR_NODE_PNPM_WS_OPEN=0$/_HGR_NODE_PNPM_WS_OPEN=1/' "$SB/node.keep" > "$R"
t "the switch constant exists and ships closed" eval '! cmp -s "$R" "$SB/node.keep"'
clr; run_add pnpm left-pad
check "tripwire pnpm, switch open: exit 0" 0 "$ADD_RC"
t "tripwire pnpm, switch open: the note" outl "note: pnpm resolves a workspace only by installing it — the packages were downloaded into a temporary folder and deleted; no script was run"
clr; run_add npm left-pad
t "switch open: npm still stops" why "internal: npm installed packages into the copy instead of only resolving"
cp "$SB/node.keep" "$R"
clr; nstub pnpm 0 "$(cpto "$PNPL" pnpm-lock.yaml)"; run_add pnpm left-pad
t "no node_modules: no note" nouth "note: pnpm resolves a workspace"

# --- 11. the pnpm hook-file stop (user level) -----------------------------------------
hook_stop() {  # label where — expects the stop and pnpm not run
  t "$1: stop" why "your pnpm settings name a hook file ($2); the check does not run it and the install would"
  t "$1: pnpm not run" notrun pnpm
}
clr; nstub pnpm 0 "$(cpto "$PNPL" pnpm-lock.yaml)"; osv "$SP_LP"
pnpm_config_pnpmfile=/x.cjs run_add pnpm left-pad;         hook_stop "env pnpm_config_pnpmfile" "pnpm_config_pnpmfile"
clr; pnpm_config_global_pnpmfile=/x.cjs run_add pnpm left-pad; hook_stop "env pnpm_config_global_pnpmfile" "pnpm_config_global_pnpmfile"
clr; NPM_CONFIG_PNPMFILE=/x.cjs run_add pnpm left-pad;       hook_stop "env NPM_CONFIG_PNPMFILE (upper case)" "NPM_CONFIG_PNPMFILE"
clr; npm_config_global_pnpmfile= run_add pnpm left-pad;       hook_stop "env npm_config_global_pnpmfile (empty)" "npm_config_global_pnpmfile"
clr; PNPM_PNPMFILE=/x.cjs run_add pnpm left-pad
check "PNPM_PNPMFILE is not a route: exit 0" 0 "$ADD_RC"
clr; nstub npm 0 "$(cpto "$NPML" package-lock.json)"; npm_config_pnpmfile=/x.cjs run_add npm left-pad
check "the hook stop is pnpm's only (npm unaffected)" 0 "$ADD_RC"
mkdir -p "$HOME/.config/pnpm"; printf 'storeDir: /s\nglobalPnpmfile: /x.cjs\n' > "$HOME/.config/pnpm/config.yaml"
clr; run_add pnpm left-pad; hook_stop "~/.config/pnpm/config.yaml" "~/.config/pnpm/config.yaml"
rm -f "$HOME/.config/pnpm/config.yaml"
mkdir -p "$SB/xdg/pnpm"; printf 'pnpmfile: /x.cjs\n' > "$SB/xdg/pnpm/config.yaml"
clr; XDG_CONFIG_HOME="$SB/xdg" run_add pnpm left-pad; hook_stop "\$XDG_CONFIG_HOME/pnpm/config.yaml" "$SB/xdg/pnpm/config.yaml"
mkdir -p "$HOME/Library/Preferences/pnpm"; printf 'globalPnpmfile: /x.cjs\n' > "$HOME/Library/Preferences/pnpm/config.yaml"
clr; run_add pnpm left-pad; hook_stop "~/Library/Preferences/pnpm/config.yaml" "~/Library/Preferences/pnpm/config.yaml"
rm -f "$HOME/Library/Preferences/pnpm/config.yaml"
printf 'registry=https://r.example/\nglobal-pnpmfile=/x.cjs\n' > "$HOME/.npmrc"
clr; run_add pnpm left-pad; hook_stop "~/.npmrc" "~/.npmrc"
printf '# pnpmfile=/x.cjs\n  ; global-pnpmfile=/y.cjs\nregistry=https://r.example/\n' > "$HOME/.npmrc"
printf '# globalPnpmfile: /x.cjs\n' > "$HOME/Library/Preferences/pnpm/config.yaml"
clr; run_add pnpm left-pad
check "comment lines only: no stop, exit 0" 0 "$ADD_RC"
rm -f "$HOME/.npmrc" "$HOME/Library/Preferences/pnpm/config.yaml"

# --- 12. minimum counts from the wave 0 fixtures (D§5.1, N5) ---------------------------
mincase() {  # manager fixture lockname named minimum
  local m="$1" fx="$2" ln="$3" nm="$4" min="$5"
  cd "$SB/work" || exit 1
  clr; nstub "$m" 0 "$(cpto "$fx" "$ln")"
  if [ "$min" -gt 1 ]; then
    if [ "$m" = npm ]; then osv "$(spec_npm "$fx" $((min - 1)) "$nm")"; else osv "$(spec_pnpm "$fx" $((min - 1)) "$nm")"; fi
    run_add "$m" "${nm%% *}"
    t "minimum ${fx##*/}: $min (the scanner listing $((min - 1)) is too few)" why "the scanner read fewer packages than were resolved ($((min - 1)) of $min)"
  fi
  clr
  if [ "$m" = npm ]; then stub_osv 0 "$(spec_npm "$fx" "$min" "$nm")"; else stub_osv 0 "$(spec_pnpm "$fx" "$min" "$nm")"; fi
  { cat "$SB"/spec."$m".$min; printf '1 extra-a 9.9.9\n1 extra-b 9.9.9\n'; } > "$SB/spec.more"
  stub_osv 0 "$SB/spec.more"
  run_add "$m" "${nm%% *}"
  t "minimum ${fx##*/}: the scanner listing more ($((min + 2))) is accepted" outl "tree checked: $((min + 2)) packages ($m)"
}
mincase npm "$NPML" package-lock.json 'left-pad 1.3.0' 1
mincase npm "$HG_FIX/npm-express.package-lock.json" package-lock.json 'express 5.2.1' 65
mincase npm "$HG_FIX/npm-ws-leftpad.package-lock.json" package-lock.json 'left-pad 1.3.0' 5
mincase pnpm "$PNPL" pnpm-lock.yaml 'left-pad 1.3.0' 1
mincase pnpm "$HG_FIX/pnpm-express.pnpm-lock.yaml" pnpm-lock.yaml 'express 5.2.1' 65
mincase pnpm "$HG_FIX/pnpm-ws-leftpad.pnpm-lock.yaml" pnpm-lock.yaml 'left-pad 1.3.0' 3

# --- 12b. fix wave: user settings routes, install folders, the version pin ------------
cd "$P" || exit 1
# (1) pnpm's rc files, both places, and the settings-file variables
mkdir -p "$SB/xdg/pnpm" "$HOME/.config/pnpm" "$HOME/Library/Preferences/pnpm"
rm -f "$SB/xdg/pnpm/config.yaml"   # left by section 11
clr; nstub pnpm 0 "$(cpto "$PNPL" pnpm-lock.yaml)"; osv "$SP_LP"
printf 'pnpmfile=/x.cjs\n' > "$SB/xdg/pnpm/rc"
XDG_CONFIG_HOME="$SB/xdg" run_add pnpm left-pad; hook_stop "\$XDG_CONFIG_HOME/pnpm/rc" "$SB/xdg/pnpm/rc"
rm -f "$SB/xdg/pnpm/rc"
printf 'global-pnpmfile=/x.cjs\n' > "$HOME/.config/pnpm/rc"
clr; run_add pnpm left-pad; hook_stop "~/.config/pnpm/rc" "~/.config/pnpm/rc"
rm -f "$HOME/.config/pnpm/rc"
printf 'store-dir=/s\npnpmfile=/x.cjs\n' > "$HOME/Library/Preferences/pnpm/rc"
clr; run_add pnpm left-pad; hook_stop "~/Library/Preferences/pnpm/rc" "~/Library/Preferences/pnpm/rc"
rm -f "$HOME/Library/Preferences/pnpm/rc"
for v in npm_config_userconfig NPM_CONFIG_GLOBALCONFIG pnpm_config_userconfig Pnpm_Config_GlobalConfig; do
  clr; eval "$v=/elsewhere/rc run_add pnpm left-pad"   # $v: one of the four literal names above
  t "env $v: stop" why "$v points pnpm at another settings file; the check does not read it; not covered"
  t "env $v: hint" outl "  to check, unset $v and repeat"
  t "env $v: pnpm not run" notrun pnpm
done
clr; nstub npm 0 "$(cpto "$NPML" package-lock.json)"; npm_config_userconfig=/elsewhere/rc run_add npm left-pad
check "npm_config_userconfig: npm unaffected" 0 "$ADD_RC"
# (4) any *pnpmfile variable; strict reading of config.yaml and rc
clr; nstub pnpm 0 "$(cpto "$PNPL" pnpm-lock.yaml)"
Npm_Config_Other_Pnpmfile=/x.cjs run_add pnpm left-pad; hook_stop "env Npm_Config_Other_Pnpmfile" "Npm_Config_Other_Pnpmfile"
unr() {  # label where
  t "$1: stop" why "$2 could not be read by the check (a backslash or a quoted key); it could name a pnpm hook file that way; not covered"
  t "$1: pnpm not run" notrun pnpm
}
printf 'storeDir: "C:\\\\x"\n' > "$HOME/.config/pnpm/config.yaml"
clr; run_add pnpm left-pad; unr "config.yaml with a backslash" "~/.config/pnpm/config.yaml"
printf '# a comment with \\ in it\nstoreDir: /s\n' > "$HOME/.config/pnpm/config.yaml"
clr; run_add pnpm left-pad; unr "config.yaml: a backslash in a comment counts too" "~/.config/pnpm/config.yaml"
printf "'storeDir': /s\n" > "$HOME/.config/pnpm/config.yaml"
clr; run_add pnpm left-pad; unr "config.yaml with a quoted key" "~/.config/pnpm/config.yaml"
rm -f "$HOME/.config/pnpm/config.yaml"
printf '"store-dir"=/s\n' > "$HOME/Library/Preferences/pnpm/rc"
clr; run_add pnpm left-pad; unr "rc with a quoted key" "~/Library/Preferences/pnpm/rc"
printf 'store-dir=/s\\x\n' > "$HOME/Library/Preferences/pnpm/rc"
clr; run_add pnpm left-pad; unr "rc with a backslash" "~/Library/Preferences/pnpm/rc"
printf 'store-dir=/s\nregistry="https://r.example/"\n' > "$HOME/Library/Preferences/pnpm/rc"
clr; run_add pnpm left-pad
check "rc: a quoted value is fine" 0 "$ADD_RC"
rm -f "$HOME/Library/Preferences/pnpm/rc"
# (2) install folders named in copied settings files, user files, the environment
dirstop() {  # label where key
  t "$1: stop" why "$2 sets $3, which moves pnpm's installed packages where the check does not look; not covered"
  t "$1: pnpm not run" notrun pnpm
}
MD="$HOME/pmd"; mkproj "$MD"; cd "$MD" || exit 1
for kv in 'pnpm-workspace.yaml|modulesDir: ../elsewhere|modulesDir' 'pnpm-workspace.yaml|virtualStoreDir: /v|virtualStoreDir' \
          '.npmrc|modules-dir=../elsewhere|modules-dir' '.npmrc|virtual-store-dir=/v|virtual-store-dir'; do
  f="${kv%%|*}"; r="${kv#*|}"; line="${r%%|*}"; key="${r#*|}"
  rm -f "$MD/.npmrc" "$MD/pnpm-workspace.yaml"; printf '%s\n' "$line" > "$MD/$f"
  clr; nstub pnpm 0 "$(cpto "$PNPL" pnpm-lock.yaml)"; osv "$SP_LP"
  run_add pnpm left-pad; dirstop "copied $f, $key" "$f" "$key"
done
rm -f "$MD/pnpm-workspace.yaml"; printf '# modules-dir=../x\n; virtual-store-dir=/v\n' > "$MD/.npmrc"
clr; run_add pnpm left-pad
check "copied .npmrc: the keys in comments only → exit 0" 0 "$ADD_RC"
printf 'modules-dir=../elsewhere\n' > "$MD/.npmrc"
clr; nstub npm 0 "$(cpto "$NPML" package-lock.json)"; run_add npm left-pad
check "copied .npmrc with modules-dir: npm unaffected" 0 "$ADD_RC"
rm -f "$MD/.npmrc"; cd "$P" || exit 1
clr; nstub pnpm 0 "$(cpto "$PNPL" pnpm-lock.yaml)"
printf 'virtual-store-dir=/v\n' > "$HOME/.npmrc"
run_add pnpm left-pad; dirstop "~/.npmrc virtual-store-dir" "~/.npmrc" "virtual-store-dir"
rm -f "$HOME/.npmrc"
printf 'modulesDir: /m\n' > "$HOME/Library/Preferences/pnpm/config.yaml"
clr; run_add pnpm left-pad; dirstop "config.yaml modulesDir" "~/Library/Preferences/pnpm/config.yaml" "modulesDir"
rm -f "$HOME/Library/Preferences/pnpm/config.yaml"
clr; PNPM_CONFIG_MODULES_DIR=/m run_add pnpm left-pad; dirstop "env PNPM_CONFIG_MODULES_DIR" "PNPM_CONFIG_MODULES_DIR" "PNPM_CONFIG_MODULES_DIR"
clr; npm_config_virtual_store_dir=/v run_add pnpm left-pad; dirstop "env npm_config_virtual_store_dir" "npm_config_virtual_store_dir" "npm_config_virtual_store_dir"
# (7) -g with the hook stop; the environment cannot open the workspace switch
cd "$G" || exit 1
clr; nstub pnpm 0 "$(cpto "$PNPL" pnpm-lock.yaml)"; osv "$SP_LP"
pnpm_config_pnpmfile=/x.cjs run_add pnpm -g left-pad; hook_stop "-g, env pnpm_config_pnpmfile" "pnpm_config_pnpmfile"
cd "$P" || exit 1
clr; nstub pnpm 0 "$(cpto "$PNPL" pnpm-lock.yaml); mkdir -p node_modules/.pnpm"
_HGR_NODE_PNPM_WS_OPEN=1 run_add pnpm left-pad
check "the switch from the environment: exit 3" 3 "$ADD_RC"
t "the switch from the environment: still the tripwire" why "internal: pnpm installed packages into the copy instead of only resolving"
# (6) the version pin
clr; nstub npm 0 "$(cpto "$NPML" package-lock.json)"; osv "$SP_LP"
run_add npm left-pad@next
check "pin, dist-tag: exit 0" 0 "$ADD_RC"
t "pin, dist-tag: the note" outl "checked left-pad@next = 1.3.0; installing exactly that"
t "pin, dist-tag: installed exactly" filel "$STUBS/npm.argv.2" "$(nl install left-pad@1.3.0)"
t "pin, dist-tag: the resolution keeps the tag" filel "$STUBS/npm.argv.1" "$(nl install left-pad@next --package-lock-only --ignore-scripts --no-audit --no-fund)"
for r in 1.3.0 '^1.0.0' '~1.3' '1.x' 'x' '*' '>=1.0.0 <2' '1.0.0 - 2.0.0' '^1 || ^2' 'v1.3.0' '1.3.0-beta.1'; do
  clr; run_add npm "left-pad@$r"
  t "pin: a version or range stays as typed ($r)" filel "$STUBS/npm.argv.2" "$(nl install "left-pad@$r")"
  t "pin: no note ($r)" nouth "installing exactly that"
done
clr; run_add --allow-unchecked npm left-pad --foo
t "pin: --allow-unchecked keeps the user's words" filel "$STUBS/npm.argv" "$(nl install left-pad --foo)"
jq '.packages["node_modules/left-pad"].link = true | .packages["node_modules/ms"] = {"version":"2.0.0"}' "$NPML" > "$SB/link.lock"
jq 'del(.packages["node_modules/left-pad"]) | .packages["node_modules/ms"] = {"version":"2.0.0"}' "$NPML" > "$SB/nolp.lock"
jq '.packages["node_modules/left-pad"].version = "file:../x"' "$NPML" > "$SB/badv.lock"
jq '.packages["node_modules/left-pad"].name = "other"' "$NPML" > "$SB/alias.lock"
for c in link nolp badv alias; do
  clr; nstub npm 0 "$(cpto "$SB/$c.lock" package-lock.json)"; osv "$SP_LP"
  run_add npm left-pad
  t "pin, npm lockfile '$c': not certain" why "the version npm chose for left-pad could not be read from package-lock.json with certainty; installing it as typed could pick a different one"
  t "pin, npm lockfile '$c': nothing installed" calls npm 1
done
clr; run_add --allow-unchecked npm left-pad
t "pin not certain + --allow-unchecked: the user's words" filel "$STUBS/npm.argv.2" "$(nl install left-pad)"
clr; nstub npm 0 "$(cpto "$NPML" package-lock.json)"; osv "$SP_LP"
run_add npm left-pad -w ws-a
t "pin, npm -w: the workspace is not followed → not certain" why "the version npm chose for left-pad could not be read from package-lock.json with certainty; installing it as typed could pick a different one"
# npm member: the member's own node_modules first, then the root
cd "$W/packages/a" || exit 1
jq '.packages["packages/a/node_modules/ms"] = {"version":"3.0.0"}' "$LPMS" > "$SB/memb.lock"
clr; nstub npm 0 "$(cpto "$SB/memb.lock" ../../package-lock.json)"; osv "$(spec memb '1 left-pad 1.3.0' '1 ms 2.0.0' '1 ms 3.0.0' '2 left-pad 1.3.0')"
run_add npm ms
t "pin, npm member: the member's own copy" filel "$STUBS/npm.argv.2" "$(nl install ms@3.0.0)"
clr; nstub npm 0 "$(cpto "$LPMS" ../../package-lock.json)"; osv "$(spec ws '1 left-pad 1.3.0' '1 ms 2.0.0' '2 left-pad 1.3.0')"
run_add npm ms
t "pin, npm member: hoisted to the root" filel "$STUBS/npm.argv.2" "$(nl install ms@2.0.0)"
cd "$P" || exit 1
clr; nstub pnpm 0 "$(cpto "$HG_FIX/pnpm-pin-peer-scoped.pnpm-lock.yaml" pnpm-lock.yaml)"; osv "$(spec ps '1 @types/node 20.1.0' '1 left-pad 1.3.0')"
run_add pnpm left-pad @types/node@latest
check "pin, pnpm peer suffix and scoped name: exit 0" 0 "$ADD_RC"
t "pin, pnpm: the peer suffix left out, the scoped name read" filel "$STUBS/pnpm.argv.2" "$(nl add left-pad@1.3.0 @types/node@20.1.0)"
t "pin, pnpm: the scoped note" outl "checked @types/node@latest = 20.1.0; installing exactly that"
clr; nstub pnpm 0 "$(cpto "$HG_FIX/pnpm-pin-conflict.pnpm-lock.yaml" pnpm-lock.yaml)"; osv "$(spec pc '1 left-pad 1.3.0' '1 left-pad 1.2.0')"
run_add pnpm left-pad
t "pin, pnpm: two versions listed → not certain" why "the version pnpm chose for left-pad could not be read from pnpm-lock.yaml with certainty; installing it as typed could pick a different one"
t "pin, pnpm not certain: nothing installed" calls pnpm 1

# --- 13. pnpm missing although npm is present (resolver called directly: safe-add's
# own PATH would find the machine's real pnpm; none is run here) ------------------------
cd "$SB/work" || exit 1
# Safety: these two cases run with a PATH of their own. Before each, no node
# manager may resolve on that PATH outside the sandbox; otherwise the case is
# skipped visibly instead of risking a real manager on the host.
real_free() {  # PATH value — 0 when npm, pnpm, yarn, bun, node and corepack resolve only inside $SB
  local m p
  for m in npm pnpm yarn bun node corepack; do
    p="$(PATH="$1" command -v "$m" 2>/dev/null)" || continue
    case "$p" in "$SB"/*) ;; *) printf 'real %s at %s\n' "$m" "$p"; return 1 ;; esac
  done
  return 0
}
clr; nstub npm 0 ":"; mkdir -p "$SB/onlynpm"; cp "$STUBS/npm" "$SB/onlynpm/npm"
if real_free "$SB/onlynpm:$SB/sysbin" && [ -z "$(PATH="$SB/onlynpm:$SB/sysbin" command -v pnpm)" ]; then
out="$(PATH="$SB/onlynpm:$SB/sysbin" HG_TIMEOUT=5 TMP="$SB/tmpd" HG_CWD="$SB/work" MGR=pnpm bash -c '
  set -u; mkdir -p "$TMP"
  . "$1/add-gate.sh"; . "$1/add-project.sh"; . "$1/add-resolve-node.sh"
  USER_ARGS=(left-pad); UNCHECKED_REASON=""; INSTALL_ARGV=()
  hg_plan_node; p=$?
  hg_resolve_node; echo "plan=$p rc=$? reason=$UNCHECKED_REASON install=${INSTALL_ARGV[*]}"' _ "$SB/bin" 2>&1)"
check "pnpm missing, npm present: pnpm is not installed" "plan=0 rc=1 reason=pnpm is not installed install=pnpm add left-pad" "$out"
t "pnpm missing: npm not run" notrun npm
else
  printf 'skip pnpm missing: a real node manager is reachable on the case PATH\n'
fi
if real_free "$SB/sysbin" && [ -z "$(PATH="$SB/sysbin" command -v npm)" ]; then
out="$(PATH="$SB/sysbin" HG_TIMEOUT=5 TMP="$SB/tmpe" HG_CWD="$SB/work" MGR=npm bash -c '
  set -u; mkdir -p "$TMP"
  . "$1/add-gate.sh"; . "$1/add-project.sh"; . "$1/add-resolve-node.sh"
  USER_ARGS=(left-pad); UNCHECKED_REASON=""; INSTALL_ARGV=()
  hg_plan_node; p=$?
  hg_resolve_node; echo "plan=$p rc=$? reason=$UNCHECKED_REASON"' _ "$SB/bin" 2>&1)"
check "npm missing: npm is not installed" "plan=0 rc=1 reason=npm is not installed" "$out"
else
  printf 'skip npm missing: a real node manager is reachable on the case PATH\n'
fi

# --- 14. yarn and bun: a word the check refuses (their branch: add-node-yarn-bun.test.sh)
for m in yarn bun; do
  clr; stub_reset "$m"; stub_tool "$m" 0
  run_add "$m" left-pad --foo
  check "$m: exit 3" 3 "$ADD_RC"
  t "$m: an unknown flag is refused" why "'--foo' is not understood by the check ($m)"
  t "$m: no first line (no label)" nouth "hiveguard add: checking"
  t "$m: nothing run" notrun "$m"
  run_add --allow-unchecked "$m" left-pad --foo
  check "$m --allow-unchecked: exit 0" 0 "$ADD_RC"
  t "$m --allow-unchecked: the plain install" filel "$STUBS/$m.argv" "$(nl add left-pad --foo)"
  t "$m --allow-unchecked: the guard word" outl "→ installing: $m add left-pad --foo"
done

# --- 15. names and state (rules 2, 3): a static check of the resolver's text ----------
# Comment lines and single-quoted text (awk and jq programs) are left out.
SRC="$(grep -v -E '^[[:space:]]*#' "$HG_REPO/bin/add-resolve-node.sh" | sed "s/'[^']*'/''/g")"
_srcq() { grep -q "$@" <<< "$SRC"; }  # a here-string: no early-closed pipe under pipefail
bad="$(printf '%s\n' "$SRC" | sed -n 's/^[[:space:]]*\([A-Za-z_][A-Za-z0-9_]*\)[[:space:]]*()[[:space:]]*{.*/\1/p' \
       | grep -v -E '^(hg_plan_node|hg_resolve_node|_hgr_node_[A-Za-z0-9_]+)$')"
check "names: every function is hg_plan_node, hg_resolve_node or _hgr_node_*" "" "$bad"
t "names: both public functions defined" eval 'grep -q "^hg_plan_node()" <<< "$SRC" && grep -q "^hg_resolve_node()" <<< "$SRC"'
CMDPOS='(^|[;&|{(]|[[:space:]](then|do|else|\|\||&&))[[:space:]]*'
bad="$(printf '%s\n' "$SRC" | grep -E "${CMDPOS}(export|declare[[:space:]]+-x|exit|hg_exit|trap|umask|shopt|eval|pushd|ulimit|set[[:space:]]+[-+])([[:space:]]|;|\$)")"
check "state: no export, exit, trap, umask, shopt, eval, set" "" "$bad"
bad="$(printf '%s\n' "$SRC" | grep -E "${CMDPOS}cd([[:space:]]|\$)" | grep -v '^_hgr_node_in()')"
check "state: no cd outside _hgr_node_in" "" "$bad"
bad="$(printf '%s\n' "$SRC" | grep -E '(^|[^A-Za-z0-9_$])(PATH|IFS|TMP|MGR|USER_ARGS|LANG|HOME|TMPDIR|LC_[A-Z_]*|_HG_[A-Za-z0-9_]*|_HGP_[A-Za-z0-9_]*|HG_[A-Za-z0-9_]*|GATE_[A-Za-z0-9_]*|PROJ_[A-Za-z0-9_]*)(\[[^]]*\])?\+?=' \
       | grep -v -E '(^|[^A-Za-z0-9_])IFS= read|local IFS|env LC_ALL=C')"
check "state: no assignment to the protected names" "" "$bad"
t "rule 4: INSTALL_ARGV built in one assignment per manager" eval '[ "$(printf "%s\n" "$SRC" | grep -c "INSTALL_ARGV=(")" -ge 4 ] && ! _srcq "INSTALL_ARGV+="'
t "rule 6: never return \"\$rc\"" eval '! _srcq -E "return \"?\\\$"'
bad="$(printf '%s\n' "$SRC" | grep -E 'USER_ARGS' | grep -v -E '"\$\{USER_ARGS\[@\]\}"|"\$\{USER_ARGS\[\$[a-z_]+\]\}"|\$\{#USER_ARGS\[@\]\}')"
check "rule 5: USER_ARGS only as \"\${USER_ARGS[@]}\", by index or counted" "" "$bad"

add_done
