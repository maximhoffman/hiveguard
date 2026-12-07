#!/usr/bin/env bash
# tests/guard.test.sh — the shell guard (bin/hiveguard-guard.sh) in bash and
# zsh: npm/pnpm/yarn/bun, pip and go checked against hiveguard's list of
# compromised packages through bin/compromised-list. Every manager is a stub;
# the list is a fixture folder in the sandbox; no network.
#
# Usage: bash tests/guard.test.sh
set -uo pipefail
. "$(dirname "$0")/add-helpers.sh"
add_sandbox
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }
ZSH="$(type -P zsh 2>/dev/null || true)"

LIST="$SB/list"; P="$SB/proj"; mkdir -p "$LIST" "$P/.git" "$P/sub"
export HIVEGUARD_COMPROMISED="$LIST"
GUARD="$SB/bin/hiveguard-guard.sh"

entry() { jq -cn --arg e "$1" --arg p "$2" '{ecosystem: $e, package: $p, versions: $ARGS.positional}' --args "${@:3}"; }
own() { local f="$1"; shift; jq -n '{entries: $ARGS.positional | map(fromjson)}' --args "$@" > "$LIST/$f"; }
lock() {  # name@version… → $SB/lock.json (package-lock v3)
  local a obj='{}'
  for a in "$@"; do
    obj="$(jq -c --arg n "${a%@*}" --arg v "${a##*@}" '. + {("node_modules/" + $n): {version: $v}}' <<<"$obj")"
  done
  jq -n --argjson p "$obj" '{name: "proj", lockfileVersion: 3, packages: ({"": {name: "proj"}} + $p)}' > "$SB/lock.json"
}
export LOCKSRC="$SB/lock.json"

# Stubs: npm/pnpm/yarn/bun write the fixture lockfile on an install with
# --ignore-scripts; pip writes $PIPREPORT for --report; go writes $GOMOD.
for m in npm pnpm yarn bun; do
  stub_script "$m" <<'EOF'
case "$1" in
  root) echo "$GROOT"; exit 0 ;;
  --version) [ "$_n" = yarn ] && [ -n "${YARNV:-}" ] && { echo "$YARNV"; exit 0; }; echo 1.0.0; exit 0 ;;
esac
printf '%s\n' "${YARN_ENABLE_SCRIPTS:-unset}" >> "$_d/$_n.scripts"
quiet=""
grep -qx -- --ignore-scripts "$_d/$_n.argv" && quiet=1
[ "${YARN_ENABLE_SCRIPTS:-}" = false ] && quiet=1
if [ -n "$quiet" ] && [ -n "${NOLOCK:-}" ]; then exit 0; fi
if [ -n "$quiet" ] && [ -f "$LOCKSRC" ]; then
  case "$_n" in npm) cp "$LOCKSRC" "${LOCKDIR:-.}/package-lock.json" ;; esac
fi
if [ -n "$quiet" ] && [ "$_n" = yarn ] && [ -n "${YARNLOCK:-}" ]; then cp "$YARNLOCK" yarn.lock; fi
exit 0
EOF
done
stub_script pip <<'EOF'
prev=""
for a in "$@"; do
  if [ "$prev" = --report ]; then
    [ -n "${PIPFAIL:-}" ] && exit 1
    cp "$PIPREPORT" "$a"
  fi
  prev="$a"
done
exit 0
EOF
stub_script pip3 <<'EOF'
prev=""
for a in "$@"; do
  if [ "$prev" = --report ]; then
    [ -n "${PIPFAIL:-}" ] && exit 1
    cp "$PIPREPORT" "$a"
  fi
  prev="$a"
done
exit 0
EOF
# python, python3, python3.12: `-m pip` acts as the pip stub; anything else
# prints its arguments one per bracket, then stdin when PYSTDIN is set, and
# exits with PYEXIT.
for m in python python3 python3.12; do
  stub_script "$m" <<'EOF'
mod=""; prev=""
for a in "$@"; do
  [ "$prev" = -m ] && [ -z "$mod" ] && mod="$a"
  case "$a" in -mpip|-*mpip) [ -z "$mod" ] && mod=pip ;; esac
  prev="$a"
done
if [ "$mod" = pip ]; then
  prev=""
  for a in "$@"; do
    if [ "$prev" = --report ]; then
      [ -n "${PIPFAIL:-}" ] && exit 1
      cp "$PIPREPORT" "$a"
    fi
    prev="$a"
  done
  exit 0
fi
for a in "$@"; do printf '[%s]' "$a"; done; echo
[ -n "${PYSTDIN:-}" ] && cat
exit "${PYEXIT:-0}"
EOF
done
stub_script pip3.12 <<'EOF'
exit 0
EOF
stub_script go <<'EOF'
[ -n "${GOMOD:-}" ] && cp "$GOMOD" go.mod
exit 0
EOF
stub_script cargo <<'EOF'
exit 0
EOF
# uv, uvx: print their arguments one per bracket, then stdin when UVSTDIN is
# set, and exit with UVEXIT (a pass-through is compared byte for byte).
for m in uv uvx; do
  stub_script "$m" <<'EOF'
for a in "$@"; do printf '[%s]' "$a"; done; echo
[ -n "${UVSTDIN:-}" ] && cat
exit "${UVEXIT:-0}"
EOF
done
# No real uv anywhere on the test PATH: uv and uvx must be the stubs.
for m in uv uvx pip pip3; do
  [ "$(PATH="$HG_TEST_PATH" type -P "$m")" = "$STUBS/$m" ] || { echo "FAIL $m does not resolve to its stub on the test PATH"; exit 1; }
done
[ -z "$(PATH="$SB/sysbin" type -P uv)" ] && [ -z "$(PATH="$SB/sysbin" type -P uvx)" ] || { echo "FAIL a real uv in the sandbox's system folder"; exit 1; }

reset_all() { for m in npm pnpm yarn bun pip pip3 pip3.12 python python3 python3.12 go cargo uv uvx; do rm -f "$STUBS/$m".calls "$STUBS/$m".argv* "$STUBS/$m".scripts; done; rm -f "$P"/package-lock.json "$P"/go.mod "$P"/yarn.lock "$P"/sub/package-lock.json; }

# gb <shell> <command…> — the command in a fresh shell that sourced the guard,
# in the project folder → RC, OUT (stdout+stderr).
gb() {
  local sh="$1"; shift
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "${GBDIR:-$P}" && PATH="$HG_TEST_PATH" "$ZSH" -f -c 'source "$1"; shift; "$@"' zsh "$GUARD" "$@" 2>&1)"; RC=$?
  else
    OUT="$(cd "${GBDIR:-$P}" && PATH="$HG_TEST_PATH" bash --norc --noprofile -c '. "$1"; shift; "$@"' bash "$GUARD" "$@" 2>&1)"; RC=$?
  fi
}
argv_of() { [ -f "$STUBS/$1.argv.$2" ] && tr '\n' ' ' < "$STUBS/$1.argv.$2" | sed 's/ $//'; }
has() { case "$OUT" in *"$1"*) return 0 ;; *) return 1 ;; esac; }

# --- pass-through ---------------------------------------------------------------
gb bash npm run test
check "npm run: passed through, no check" "0|1|run test|" "$RC|$(stub_calls npm)|$(argv_of npm 1)|$OUT"
gb bash pip list
check "pip list: passed through" "0|1|list" "$RC|$(stub_calls pip)|$(argv_of pip 1)"
gb bash go test ./...
check "go test: passed through" "0|1|test ./...|" "$RC|$(stub_calls go)|$(argv_of go 1)|$OUT"

# --- no list folder: not checked, runs as typed --------------------------------
rm -rf "$LIST"
gb bash npm install left-pad
check "no list: the yellow not-checked line" "⚠ hiveguard: not checked: there is no list folder at $LIST yet: run \`hiveguard list update\`, or put your own files there" "$OUT"
check "no list: npm runs as typed (with its scripts)" "0|1|install left-pad" "$RC|$(stub_calls npm)|$(argv_of npm 1)"
check "no list: never a green line" '! has "✓"'
mkdir -p "$LIST"
gb bash npm install left-pad
check "an empty list folder: not checked, says so" "⚠ hiveguard: not checked: the list in $LIST is empty: run \`hiveguard list update\`, or put your own files there" "$OUT"

# --- the list -------------------------------------------------------------------
own a.json "$(entry npm evil 1.0.0)" "$(entry npm @bad/pkg '*')" "$(entry npm some 1.0.0 2.0.0)" \
  "$(entry pypi Evil_Py 1.0)" "$(entry pypi bad-all '*')" "$(entry go example.com/evil v1.2.3)"

gb bash npm install evil@1.0.0
check "listed exact version: stops before anything is downloaded" "2|0" "$RC|$(stub_calls npm)"
check "… the red banner" 'has "⛔ hiveguard: COMPROMISED PACKAGE"'
check "… the hit line" 'has "  ✖ evil@1.0.0 is on hiveguard'"'"'s list of compromised packages ($LIST/a.json)"'
check "… nothing installed" 'has "Nothing was installed."'

gb bash npm install @bad/pkg
check "scoped name with every version listed: stops" "2|0" "$RC|$(stub_calls npm)"
check "… the hit line" 'has "  ✖ @bad/pkg: every version is on hiveguard'"'"'s list of compromised packages ($LIST/a.json)"'
gb bash npm i -D @bad/pkg@^3
check "every version listed, a range asked: stops" "2|0" "$RC|$(stub_calls npm)"

lock some@1.5.0
gb bash npm install some
check "some versions listed, none asked: a warning naming them" \
  'has "⚠ hiveguard: some: some versions are on its list of compromised packages (1.0.0, 2.0.0), and no exact version was asked for — the version npm picks is checked after the install, before install scripts run; to check first: hiveguard add npm some"'
check "… then the install without scripts, the lockfile check and the scripts" \
  "0|install some --ignore-scripts|rebuild" "$RC|$(argv_of npm 1)|$(argv_of npm 2)"
check "… the green lockfile line says against what" \
  'has "✓ hiveguard: checked package-lock.json (1 package) against its list of compromised packages: none listed (3 entries for npm: 1 own file, the Datadog dataset not downloaded)"'

lock left-pad@1.3.0 evil@1.0.0
gb bash npm install left-pad
check "a listed package in the lockfile after the install: stops, no scripts" "2|1|install left-pad --ignore-scripts" "$RC|$(stub_calls npm)|$(argv_of npm 1)"
check "… names the lockfile" 'has "found in package-lock.json after npm installed:"'
check "… the hit" 'has "  ✖ evil@1.0.0 is on hiveguard'"'"'s list"'
check "… scripts did NOT run, roll back" 'has "install scripts did NOT run" && has "rm -rf node_modules"'
check "… the names line was green first" 'has "✓ hiveguard: checked left-pad against its list of compromised packages: not listed"'
check "no rebuild after a hit" "" "$(argv_of npm 2)"

lock left-pad@1.3.0
gb bash npm install left-pad
check "clean: names, lockfile, rebuild" "0|2|rebuild" "$RC|$(stub_calls npm)|$(argv_of npm 2)"
check "clean: the names line" 'has "✓ hiveguard: checked left-pad against its list of compromised packages: not listed (3 entries for npm: 1 own file, the Datadog dataset not downloaded)"'

gb bash npm ci
check "npm ci (no names): lockfile checked, then rebuild" "0|ci --ignore-scripts|rebuild" "$RC|$(argv_of npm 1)|$(argv_of npm 2)"

export NOLOCK=1
gb bash npm install left-pad
unset NOLOCK
check "no lockfile after the install: not checked, scripts not run" "0|1" "$RC|$(stub_calls npm)"
check "… says why" 'has "⚠ hiveguard: not checked: there is no package-lock.json in $P"'
check "… and how to run the scripts" 'has "the install scripts were NOT run, as the installed packages were not checked; when you trust them: npm rebuild"'

export GROOT="$SB/groot"; mkdir -p "$GROOT"; cp "$SB/lock.json" "$GROOT/.package-lock.json"
lock evil@1.0.0; cp "$SB/lock.json" "$GROOT/.package-lock.json"; rm -f "$SB/lock.json"
gb bash npm install -g left-pad
check "global install: the global lockfile is checked" "2" "$RC"
check "… names it" 'has "found in .package-lock.json after npm installed:"'
lock left-pad@1.3.0; cp "$SB/lock.json" "$GROOT/.package-lock.json"; rm -f "$SB/lock.json"
gb bash npm install -g left-pad
check "global, clean: the scripts run with the global flag" "0|install -g left-pad --ignore-scripts|root -g|rebuild -g" "$RC|$(argv_of npm 1)|$(argv_of npm 2)|$(argv_of npm 3)"
rm -rf "$GROOT"
gb bash npm install -g left-pad
check "global, nothing to read: not checked" 'has "⚠ hiveguard: not checked: the packages of a global npm install (there is no lockfile to read)"'

gb bash npm install github:someone/thing
check "a git spec: not checked, named" 'has "⚠ hiveguard: not checked: github:someone/thing is not a registry package name (git, path, URL, archive or alias)"'

gb bash pnpm add evil@1.0.0
check "pnpm: listed exact version stops" "2|0" "$RC|$(stub_calls pnpm)"
gb bash yarn add @bad/pkg
check "yarn: every version listed stops" "2|0" "$RC|$(stub_calls yarn)"
gb bash bun add left-pad
check "bun: no lockfile it can read → not checked, no rebuild" "0|1|add left-pad --ignore-scripts" "$RC|$(stub_calls bun)|$(argv_of bun 1)"
check "… says it" 'has "⚠ hiveguard: not checked: there is no bun lockfile in $P"'

# HIVEGUARD_GUARD_CONTEXT=add: honoured only when hiveguard's own safe-add (next
# to the guard) started this shell; the variable alone is ignored
export HIVEGUARD_GUARD_CONTEXT=add
gb bash npm install evil@1.0.0
unset HIVEGUARD_GUARD_CONTEXT
check "the variable alone (a non-interactive shell, no hiveguard add): the guard still stops" "2|0" "$RC|$(stub_calls npm)"
check "… and says the variable was ignored" 'has "hiveguard: HIVEGUARD_GUARD_CONTEXT=add is ignored: this shell was not started by hiveguard add; the guard checks this command"'
# hiveguard's own safe-add as the parent: a copy of bin/ whose safe-add hands over
rm -rf "$SB/bin2"; cp -R "$SB/bin" "$SB/bin2"
cat > "$SB/bin2/safe-add" <<'EOF'
#!/usr/bin/env bash
. "$(dirname "$0")/hiveguard-guard.sh"
export HIVEGUARD_GUARD_CONTEXT=add
npm "$@"
EOF
mkdir -p "$SB/fake"; cp "$SB/bin2/safe-add" "$SB/fake/safe-add"
sed -i.bak "s|\$(dirname \"\$0\")/hiveguard-guard.sh|$SB/bin2/hiveguard-guard.sh|" "$SB/fake/safe-add"; rm -f "$SB/fake/safe-add.bak"
reset_all
OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash "$SB/bin2/safe-add" install evil@1.0.0 2>&1)"; RC=$?
check "hiveguard add's own safe-add as the parent: steps aside with one line" "0|install evil@1.0.0|hiveguard: the shell guard steps aside: hiveguard add checks this install itself" "$RC|$(argv_of npm 1)|$OUT"
reset_all
OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash "$SB/fake/safe-add" install evil@1.0.0 2>&1)"; RC=$?
check "a parent named safe-add elsewhere: the guard still stops" "2|0" "$RC|$(stub_calls npm)"
check "… says the variable was ignored" 'has "HIVEGUARD_GUARD_CONTEXT=add is ignored: this shell was not started by hiveguard add"'
reset_all
OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash -c 'bash "$1" install evil@1.0.0' x "$SB/bin2/safe-add" 2>&1)"; RC=$?
check "the real safe-add one level up: still steps aside" "0|install evil@1.0.0" "$RC|$(argv_of npm 1)"
# a folder name with a space
rm -rf "$SB/with space"; mkdir -p "$SB/with space"; cp -R "$SB/bin2" "$SB/with space/bin"
reset_all
OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash "$SB/with space/bin/safe-add" install evil@1.0.0 2>&1)"; RC=$?
check "safe-add in a folder whose name has a space: steps aside" "0|install evil@1.0.0|hiveguard: the shell guard steps aside: hiveguard add checks this install itself" "$RC|$(argv_of npm 1)|$OUT"
# the guard loaded through a symlink in ~/bin, safe-add run from the checkout
rm -rf "$SB/bin3" "$SB/hbin" "$SB/bin3link"; cp -R "$SB/bin2" "$SB/bin3"; mkdir -p "$SB/hbin"
ln -s "$SB/bin3/hiveguard-guard.sh" "$SB/hbin/hiveguard-guard.sh"
sed -i.bak "s|\$(dirname \"\$0\")/hiveguard-guard.sh|$SB/hbin/hiveguard-guard.sh|" "$SB/bin3/safe-add"; rm -f "$SB/bin3/safe-add.bak"
reset_all
OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash "$SB/bin3/safe-add" install evil@1.0.0 2>&1)"; RC=$?
check "guard through a symlink in ~/bin, safe-add from the checkout: steps aside" "0|install evil@1.0.0|hiveguard: the shell guard steps aside: hiveguard add checks this install itself" "$RC|$(argv_of npm 1)|$OUT"
ln -s "$SB/bin3/safe-add" "$SB/hbin/safe-add"
reset_all
OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash "$SB/hbin/safe-add" install evil@1.0.0 2>&1)"; RC=$?
check "safe-add run through a symlink: steps aside" "0|install evil@1.0.0" "$RC|$(argv_of npm 1)"
ln -s "$SB/bin3" "$SB/bin3link"
reset_all
OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash "$SB/bin3link/safe-add" install evil@1.0.0 2>&1)"; RC=$?
check "safe-add run through a symlinked folder: steps aside" "0|install evil@1.0.0" "$RC|$(argv_of npm 1)"

for sh in bash zsh; do
  [ "$sh" = zsh ] && [ -z "$ZSH" ] && continue
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$P" && HIVEGUARD_GUARD_CONTEXT=add PATH="$HG_TEST_PATH" "$ZSH" -f -i -c 'source "$1"; shift; "$@"' zsh "$GUARD" npm install evil@1.0.0 2>&1 </dev/null)"; RC=$?
  else
    OUT="$(cd "$P" && HIVEGUARD_GUARD_CONTEXT=add PATH="$HG_TEST_PATH" bash --norc --noprofile -i -c '. "$1"; shift; "$@"' bash "$GUARD" npm install evil@1.0.0 2>&1 </dev/null)"; RC=$?
  fi
  check "$sh interactive: HIVEGUARD_GUARD_CONTEXT=add is ignored, the guard still stops" "2|0" "$RC|$(stub_calls npm)"
  check "… and says why once" 'has "hiveguard: HIVEGUARD_GUARD_CONTEXT=add is ignored in an interactive shell"'
done

# command shapes: flags before the command, aliases
gb bash npm --prefix "$P" install evil@1.0.0
check "npm --prefix x install <listed>: stops" "2|0" "$RC|$(stub_calls npm)"
gb bash npm -g i evil@1.0.0
check "npm -g i <listed>: stops" "2|0" "$RC|$(stub_calls npm)"
gb bash npm isntall evil@1.0.0
check "npm isntall <listed>: stops" "2|0" "$RC|$(stub_calls npm)"
lock left-pad@1.3.0
gb bash npm it
check "npm it: installed without scripts, checked, rebuilt" "0|it --ignore-scripts|rebuild" "$RC|$(argv_of npm 1)|$(argv_of npm 2)"
gb bash npm cit
check "npm cit: the same" "0|cit --ignore-scripts|rebuild" "$RC|$(argv_of npm 1)|$(argv_of npm 2)"
gb bash npm --version
check "npm --version: untouched" "0|1|--version|1.0.0" "$RC|$(stub_calls npm)|$(argv_of npm 1)|$OUT"
gb bash npm --weird install left-pad
check "an unknown flag before an install: not checked, runs as typed" "0|1|--weird install left-pad" "$RC|$(stub_calls npm)|$(argv_of npm 1)"
check "… never silently" 'has "⚠ hiveguard: not checked: hiveguard could not tell which npm command this is (--weird before it)"'

# the lockfile of the folder above (a workspace member, a subfolder)
export LOCKDIR="$P"
GBDIR="$P/sub" gb bash npm install left-pad
unset LOCKDIR
check "install from a subfolder: the project's lockfile above is checked" "0|rebuild" "$RC|$(argv_of npm 2)"
check "… and named" 'has "✓ hiveguard: checked ../package-lock.json (1 package) against its list of compromised packages: none listed"'

# yarn: classic has --ignore-scripts but no rebuild; berry has rebuild but not the flag
printf '# yarn lockfile v1\n\n\nleft-pad@^1.3.0:\n  version "1.3.0"\n  resolved "https://registry.yarnpkg.com/left-pad/-/left-pad-1.3.0.tgz"\n' > "$SB/yarn.lock"
export YARNLOCK="$SB/yarn.lock"
YARNV=1.22.22 gb bash yarn add left-pad
check "yarn 1: installed without scripts, checked, no rebuild" "0|2|add left-pad --ignore-scripts" "$RC|$(stub_calls yarn)|$(argv_of yarn 2)"
check "… says how to run the scripts" 'has "⚠ hiveguard: yarn 1 cannot run install scripts afterwards: they did NOT run; when you trust the packages: yarn install --force"'
YARNV=4.5.0 gb bash yarn add left-pad
check "yarn 2+: scripts switched off by its setting, then yarn rebuild" "0|add left-pad|false|rebuild" "$RC|$(argv_of yarn 2)|$(cat "$STUBS/yarn.scripts" 2>/dev/null | head -n1)|$(argv_of yarn 3)"
YARNV=garbage gb bash yarn add left-pad
check "yarn of an unknown version: not checked, runs as typed" "0|add left-pad" "$RC|$(argv_of yarn 2)"
check "… says why" 'has "⚠ hiveguard: not checked: the yarn version could not be read (garbage); yarn installs as typed"'
unset YARNLOCK

# no jq: not checked
OUT="$(cd "$P" && PATH="$HG_TEST_PATH_NOJQ" bash --norc --noprofile -c '. "$1"; shift; "$@"' bash "$GUARD" npm install evil@1.0.0 2>&1)"; RC=$?
check "no jq: not checked, runs as typed" "0|⚠ hiveguard: not checked: jq is not installed (brew install jq)" "$RC|$OUT"

# --- more command shapes ------------------------------------------------------
gb bash yarn global add evil@1.0.0
check "yarn global add <listed>: stops" "2|0" "$RC|$(stub_calls yarn)"
gb bash npm -gD i evil@1.0.0
check "npm -gD i <listed>: stops" "2|0" "$RC|$(stub_calls npm)"
export GROOT="$SB/groot"; mkdir -p "$GROOT"; lock left-pad@1.3.0; cp "$SB/lock.json" "$GROOT/.package-lock.json"
gb bash npm i -Dg left-pad
check "npm i -Dg: a global install, rebuilt with -g" "0|i -Dg left-pad --ignore-scripts|rebuild -g" "$RC|$(argv_of npm 1)|$(argv_of npm 3)"
rm -rf "$GROOT"; unset GROOT
gb bash npm i -- left-pad
check "npm i -- x: --ignore-scripts goes before --" "0|i --ignore-scripts -- left-pad" "$RC|$(argv_of npm 1)"
gb bash npm -Zq i left-pad
check "an unknown bundle of short flags: not checked, runs as typed" "0|-Zq i left-pad" "$RC|$(argv_of npm 1)"
check "… says so" 'has "⚠ hiveguard: not checked: hiveguard could not tell which npm command this is (-Zq before it)"'

# --- pip ------------------------------------------------------------------------
gb bash pip -v install evil.py==1.0
check "pip -v install <listed>: the flag is read, stops" "2|0" "$RC|$(stub_calls pip)"
gb bash pip -q install bad-all
check "pip -q install <listed>: stops" "2|0" "$RC|$(stub_calls pip)"
gb bash pip --version
check "pip --version alone: untouched" "0|1|--version|" "$RC|$(stub_calls pip)|$(argv_of pip 1)|$OUT"
gb bash pip -v list
check "pip -v list: not an install, untouched" "0|1|-v list|" "$RC|$(stub_calls pip)|$(argv_of pip 1)|$OUT"
gb bash pip --weird install bad-all
check "pip: an unknown flag before install: not checked, never silent" 'has "⚠ hiveguard: not checked: hiveguard could not tell which pip command this is (--weird before it)"'
gb bash pip install evil.py==1.0
check "pip: a listed exact version (PEP 503) stops before pip runs" "2|0" "$RC|$(stub_calls pip)"
check "… the hit" 'has "  ✖ evil.py@1.0 is on hiveguard'"'"'s list"'
gb bash pip install bad_all
check "pip: every version listed stops" "2|0" "$RC|$(stub_calls pip)"
export PIPREPORT="$SB/report.json"
printf '{"install":[{"metadata":{"name":"requests","version":"2.0"}},{"metadata":{"name":"evil-py","version":"1.0"}}]}' > "$PIPREPORT"
gb bash pip install requests
check "pip: a listed package in the plan stops before the install" "2|1" "$RC|$(stub_calls pip)"
check "… says so" 'has "pip install stopped before anything was installed:" && has "Install cancelled."'
printf '{"install":[{"metadata":{"name":"requests","version":"2.0"}}]}' > "$PIPREPORT"
gb bash pip install requests
check "pip: a clean plan → the install" "0|2|install requests" "$RC|$(stub_calls pip)|$(argv_of pip 2)"
check "… no green line from the command line (the plan decides)" '! has "✓ hiveguard: checked requests"'
check "… the green plan line" 'has "✓ hiveguard: checked pip'"'"'s plan (1 package) against its list of compromised packages: none listed (2 entries for pypi: 1 own file, the Datadog dataset not downloaded)"'
# pip that cannot plan (pip 21 of Apple's Command Line Tools): the names typed,
# and those of the requirement files, are checked; the line says it is partial
export PIPFAIL=1
gb bash pip install requests
check "pip: no plan → the named package checked, installs as typed" "0|2|install requests" "$RC|$(stub_calls pip)|$(argv_of pip 2)"
check "… exactly one warning line, and it is the partial-check line" "1|1" \
  "$(printf '%s\n' "$OUT" | grep -c '^⚠')|$(printf '%s\n' "$OUT" | grep -c '^⚠ hiveguard: partly checked: ')"
check "… the partial-check line" 'has "⚠ hiveguard: partly checked: only the packages named (requests) were checked against its list of compromised packages, none listed (2 entries for pypi: 1 own file, the Datadog dataset not downloaded); their dependencies were NOT checked: pip could not compute an install plan (--dry-run --report needs pip 23 or later); for a full check, upgrade pip: python -m pip install -U pip; pip installs as typed"'
check "… no green line, no 'not checked'" '! has "✓" && ! has "not checked"'
printf 'requests>=2 ; python_version > "3" # web\n# a comment\n\n-e ./local\ngit+https://example.com/x.git\nflask[async] == 3.0 \\\n    --hash=sha256:abc\n--index-url https://pypi.org/simple\n-c constraints.txt\n-r more.txt\n' > "$P/req.txt"
printf 'six\n' > "$P/more.txt"
gb bash pip install -r req.txt ./pkg
check "pip, no plan, -r: the file's names and a nested file's are checked" "0|2|install -r req.txt ./pkg" "$RC|$(stub_calls pip)|$(argv_of pip 2)"
check "… names what it read and what it could not" 'has "⚠ hiveguard: partly checked: only the packages named (requests, flask, six) were checked against its list of compromised packages, none listed (2 entries for pypi: 1 own file, the Datadog dataset not downloaded); not checkable by name, NOT checked: -e ./local, git+https://example.com/x.git, ./pkg; their dependencies were NOT checked"'
printf 'requests\nEvil.Py == 1.0  --hash=sha256:abc\n' > "$P/req.txt"
gb bash pip install -r req.txt
check "pip, no plan: a listed exact version in a requirement file stops (PEP 503 names)" "2|1" "$RC|$(stub_calls pip)"
check "… the block" 'has "⛔ hiveguard: COMPROMISED PACKAGE" && has "pip install stopped before anything was installed:" && has "  ✖ Evil.Py@1.0 is on hiveguard'"'"'s list" && has "Install cancelled."'
printf 'bad_all>=2\n' > "$P/more.txt"; printf -- '-r more.txt\n' > "$P/req.txt"
gb bash pip install -rreq.txt
check "pip, no plan: -rFILE, a nested file, every version listed: stops" "2|1" "$RC|$(stub_calls pip)"
mkdir -p "$P/reqs"; printf -- '-r inner.txt\n' > "$P/reqs/outer.txt"; printf 'bad-all\n' > "$P/reqs/inner.txt"
gb bash pip install --requirement=reqs/outer.txt
check "pip, no plan: a nested -r is read next to the file that names it" "2|1" "$RC|$(stub_calls pip)"
gb bash pip install -r missing.txt requests
check "pip, no plan: an unreadable requirement file is named" "0|2" "$RC|$(stub_calls pip)"
check "… in the partial line" 'has "partly checked: only the packages named (requests) were checked" && has "; requirement file missing.txt could not be read, NOT checked;"'
own b.json "$(entry pypi some-py 1.0 2.0)"
printf 'some_py\n' > "$P/req.txt"
gb bash pip install -r req.txt requests
check "pip, no plan: some versions listed, none asked (in a file) → named in the partial line" "0|2" "$RC|$(stub_calls pip)"
check "… the version pip picks was not checked" 'has "; some versions of some_py are on the list (1.0, 2.0): the version pip picks was NOT checked (to check first: hiveguard add pip some_py);"'
rm -f "$LIST/b.json"
gb bash pip install ./pkg
check "pip, no plan, nothing named: today's not-checked line, installs as typed" "0|2|install ./pkg" "$RC|$(stub_calls pip)|$(argv_of pip 2)"
check "… says why, naming what it could not check" 'has "⚠ hiveguard: not checked: pip could not compute an install plan (--dry-run --report needs pip 23 or later); not checkable by name: ./pkg; pip installs as typed"'
check "… nothing partial" '! has "partly checked"'
# review fix wave: short bundles, abbreviations, line ends, versions, bounds
printf 'bad-all\n' > "$P/req.txt"
gb bash pip install -Ur req.txt
check "pip, no plan: -Ur FILE (a bundle ending in r) reads the file and stops" "2|1" "$RC|$(stub_calls pip)"
gb bash pip install -qrreq.txt
check "pip, no plan: -qrFILE stops" "2|1" "$RC|$(stub_calls pip)"
gb bash pip install --requirem req.txt
check "pip, no plan: an unambiguous abbreviation of --requirement stops" "2|1" "$RC|$(stub_calls pip)"
gb bash pip install --req req.txt requests
check "pip, no plan: an ambiguous abbreviation: the file is never a checked name" "0|2" "$RC|$(stub_calls pip)"
check "… both named as NOT checked" 'has "not checkable by name, NOT checked: option --req, req.txt (after --req)" && has "packages named (requests)"'
gb bash pip install -Zx req.txt requests
check "pip, no plan: an unknown bundle: the next argument is named, not checked" 'has "NOT checked: option -Zx, req.txt (after -Zx)" && has "packages named (requests)"'
# (in the guard, check-command stops these first; check-pip-names must on its own)
(cd "$P" && PATH="$HG_TEST_PATH" "$SB/bin/compromised-list" check-pip-names why hint install --no-user bad-all >/dev/null 2>&1); RC=$?
check "check-pip-names: --no-user is a known no-value option: the name after it stops" "1" "$RC"
(cd "$P" && PATH="$HG_TEST_PATH" "$SB/bin/compromised-list" check-pip-names why hint install --foo bad-all >/dev/null 2>&1); RC=$?
check "check-pip-names: the argument after an unknown option is still checked: listed → stops" "1" "$RC"
(cd "$P" && PATH="$HG_TEST_PATH" "$SB/bin/compromised-list" check-pip-names why hint install --req bad-all >/dev/null 2>&1); RC=$?
check "check-pip-names: … after an ambiguous one too" "1" "$RC"
gb bash pip install --foo six
check "pip, no plan: … not listed → not checked, named with the option" "0|2" "$RC|$(stub_calls pip)"
check "… the line names them" 'has "⚠ hiveguard: not checked: pip could not compute an install plan (--dry-run --report needs pip 23 or later); not checkable by name: option --foo, six (after --foo); pip installs as typed"'
printf 'bad-all\r\nrequests\r\n' > "$P/req.txt"
gb bash pip install -r req.txt
check "pip, no plan: CRLF line ends" "2|1" "$RC|$(stub_calls pip)"
printf '\357\273\277bad-all\n' > "$P/req.txt"
gb bash pip install -r req.txt
check "pip, no plan: a UTF-8 BOM" "2|1" "$RC|$(stub_calls pip)"
printf 'bad\\\n-all\n' > "$P/req.txt"
gb bash pip install -r req.txt
check "pip, no plan: a continuation joins with nothing" "2|1" "$RC|$(stub_calls pip)"
gb bash pip install Evil_Py==1.0.0
check "pip, no plan: ==1.0.0 when 1.0 is listed (trailing .0): stopped by the first check, pip not run" "2|0" "$RC|$(stub_calls pip)"
check "… names the version asked" 'has "  ✖ Evil_Py@1.0.0 is on hiveguard'"'"'s list"'
gb bash pip install Evil_Py==2.0
check "pip, no plan: another exact version: the listed ones are named" "0|2" "$RC|$(stub_calls pip)"
check "… in the partial line" 'has "none listed for every version or for the version asked" && has "; some versions of Evil_Py are on the list (1.0): the version asked is not one of them as written"'
gb bash pip install 'evil-py==1.0;python_version>"3"'
check "pip, no plan: a marker on the command line keeps the version" "2|1" "$RC|$(stub_calls pip)"
gb bash pip install 'evil-py == 1.0'
check "pip, no plan: spaces on the command line keep the version" "2|1" "$RC|$(stub_calls pip)"
printf '${PKG}==1.0\nrequests\n' > "$P/req.txt"
gb bash pip install -r req.txt
check "pip, no plan: an environment variable in a line is named as not checked" 'has "NOT checked: \${PKG}==1.0"'
awk 'BEGIN { for (i = 0; i < 3000; i++) printf "pkg-%d==1.%d ; python_version > \"3\"  # c\n", i, i }' > "$P/req.txt"
t0=$(date +%s); gb bash pip install -r req.txt; t1=$(date +%s)
check "pip, no plan: a 3,000-line file in at most 3 s" "0|yes" "$RC|$([ $((t1 - t0)) -le 3 ] && echo yes || echo "no ($((t1 - t0)) s)")"
check "… counted" 'has "pkg-7, and 2992 more)"'
mkdir -p "$P/reqs"
gb bash pip install -r reqs
check "pip, no plan, no names, an unreadable file: the not-checked line names it" 'has "⚠ hiveguard: not checked: pip could not compute an install plan (--dry-run --report needs pip 23 or later); requirement file reqs could not be read; pip installs as typed"'
own b.json "$(entry pypi some-py 1.0 2.0)"
gb bash pip install some_py
check "pip, no plan: the some-versions warning once" "1" "$(printf '%s\n' "$OUT" | grep -c 'some versions')"
rm -f "$LIST/b.json"
gb bash pip install requests -e a -e b -e c -e d -e e -e f -e g
check "pip, no plan: the not-checked items are bounded" 'has "NOT checked: -e a, -e b, -e c, -e d, -e e, and 2 more;"'
gb bash pip install requests -r "$(printf 'x\342\200\256y.txt')"
check "pip, no plan: a bidi control in a file name is shown as ?" 'has "requirement file x?y.txt could not be read"'
unset PIPFAIL
rm -rf "$P/req.txt" "$P/more.txt" "$P/reqs"

# --- pip3, python -m pip (owner decision, 5 Dec 2026) ----------------------------
# gpy <sh> <guard|none> <stdin> <command…> — like gb, with stdin, and with or
# without the guard sourced (to compare a pass-through byte for byte).
gpy() {
  local sh="$1" g="$2" in="$3" src=':'
  shift 3
  reset_all
  [ "$g" = guard ] && src='source "$1"'
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" "$ZSH" -f -c "$src"'; shift; "$@"' zsh "$GUARD" "$@" 2>&1 <<<"$in")"; RC=$?
  else
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash --norc --noprofile -c "$src"'; shift; "$@"' bash "$GUARD" "$@" 2>&1 <<<"$in")"; RC=$?
  fi
}
printf '{"install":[{"metadata":{"name":"requests","version":"2.0"}}]}' > "$PIPREPORT"
for sh in bash zsh; do
  [ "$sh" = zsh ] && [ -z "$ZSH" ] && continue
  gb $sh pip3 install bad-all
  check "$sh: pip3 install <listed>: stops before pip3 runs" "2|0|0" "$RC|$(stub_calls pip3)|$(stub_calls pip)"
  check "$sh: … the block" 'has "⛔ hiveguard: COMPROMISED PACKAGE" && has "pip install stopped before anything was downloaded:" && has "Nothing was installed."'
  gb $sh pip3 install requests
  check "$sh: pip3, a clean plan: pip3's own plan, then the install (pip never runs)" "0|2|0|install requests" "$RC|$(stub_calls pip3)|$(stub_calls pip)|$(argv_of pip3 2)"
  check "$sh: … the plan was asked of pip3" 'case "$(argv_of pip3 1)" in "install requests --dry-run --quiet --report "*) true ;; *) false ;; esac'
  check "$sh: … the green plan line" 'has "✓ hiveguard: checked pip'"'"'s plan (1 package)"'
  export PIPFAIL=1
  gb $sh pip3 install requests
  check "$sh: pip3 that cannot plan: the partial line, installs as typed" "0|2|install requests" "$RC|$(stub_calls pip3)|$(argv_of pip3 2)"
  check "$sh: … the partial line" 'has "⚠ hiveguard: partly checked: only the packages named (requests) were checked" && has "their dependencies were NOT checked: pip could not compute an install plan"'
  gb $sh python3 -m pip install requests
  check "$sh: python3 -m pip that cannot plan: the partial line" "0|2|-m pip install requests" "$RC|$(stub_calls python3)|$(argv_of python3 2)"
  check "$sh: … the partial line" 'has "⚠ hiveguard: partly checked: only the packages named (requests) were checked"'
  unset PIPFAIL
  gb $sh pip3 list
  check "$sh: pip3 list: untouched" "0|1|list|" "$RC|$(stub_calls pip3)|$(argv_of pip3 1)|$OUT"

  gb $sh python3 -m pip install bad-all
  check "$sh: python3 -m pip install <listed>: stops before python runs" "2|0" "$RC|$(stub_calls python3)"
  check "$sh: … the block" 'has "⛔ hiveguard: COMPROMISED PACKAGE"'
  gb $sh python3 -I -m pip install bad-all
  check "$sh: python3 -I -m pip install <listed>: stops" "2|0" "$RC|$(stub_calls python3)"
  gb $sh python3 -Im pip install bad-all
  check "$sh: python3 -Im pip (a bundle ending in m): stops" "2|0" "$RC|$(stub_calls python3)"
  gb $sh python3 -X dev -W ignore -u -mpip install bad-all
  check "$sh: python3 -X dev -W ignore -u -mpip: stops" "2|0" "$RC|$(stub_calls python3)"
  gb $sh python3 -m pip -v install bad-all
  check "$sh: python3 -m pip -v install <listed>: stops" "2|0" "$RC|$(stub_calls python3)"
  gb $sh python -m pip install bad-all
  check "$sh: python -m pip install <listed>: stops" "2|0" "$RC|$(stub_calls python)"
  gb $sh python3.12 -m pip install bad-all
  check "$sh: python3.12 (found on PATH) -m pip install <listed>: stops" "2|0" "$RC|$(stub_calls python3.12)"
  gb $sh pip3.12 install bad-all
  check "$sh: pip3.12 (found on PATH) install <listed>: stops" "2|0" "$RC|$(stub_calls pip3.12)"
  gb $sh python3 -I -m pip install requests
  check "$sh: python3 -I -m pip, a clean plan: the plan and the install by the same interpreter, options kept" \
    "0|2|-I -m pip install requests" "$RC|$(stub_calls python3)|$(argv_of python3 2)"
  check "$sh: … the plan was asked of python3 -I -m pip" 'case "$(argv_of python3 1)" in "-I -m pip install requests --dry-run --quiet --report "*) true ;; *) false ;; esac'
  gb $sh python3 -m pip list
  check "$sh: python3 -m pip list: untouched" "0|1|-m pip list|" "$RC|$(stub_calls python3)|$(argv_of python3 1)|$OUT"

  # pass-through: byte for byte the same as without the guard
  for cmd in "script.py|a b|it's|\"q\"||  x  " "-c|print(\"x y\")|a  b" "-m|venv|.venv" "-I|script.py|--flag" \
             "-|arg" "" "-V" "--version" "-W|ignore|script.py" "-X|dev|-c|pass" "-m|json.tool" "-mvenv|x" "-bb|-c|1"; do
    IFS='|' read -r -a argv <<<"$cmd"
    [ -z "$cmd" ] && argv=()
    PYEXIT=7 PYSTDIN=1 gpy $sh none "in 1
in 2" python3 ${argv[@]+"${argv[@]}"}; want="$RC|$OUT"
    PYEXIT=7 PYSTDIN=1 gpy $sh guard "in 1
in 2" python3 ${argv[@]+"${argv[@]}"}
    check "$sh: python3 ${cmd//|/ }: passed through untouched (output, stdin, exit code)" "$want" "$RC|$OUT"
  done
  check "$sh: … the stub saw the arguments as typed" "[-I][script.py][--flag]" "$(PYEXIT=0 gpy $sh guard "" python3 -I script.py --flag; printf '%s' "$OUT")"
  gb $sh python3 -m venv .venv
  check "$sh: python3 -m venv: passed through, nothing said" "0|1|-m venv .venv|[-m][venv][.venv]" "$RC|$(stub_calls python3)|$(argv_of python3 1)|$OUT"

  # a name not on PATH gets no wrapper; a user's own function or alias is kept
  gb $sh type python3.99
  check "$sh: python3.99 (not on PATH): no wrapper defined" '[ "$RC" != 0 ]'
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" "$ZSH" -f -c 'python3() { echo mine "$@"; }; source "$1"; python3 -m pip install bad-all' zsh "$GUARD" 2>&1)"; RC=$?
  else
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash --norc --noprofile -c 'python3() { echo mine "$@"; }; . "$1"; python3 -m pip install bad-all' bash "$GUARD" 2>&1)"; RC=$?
  fi
  check "$sh: a user's own python3 function is kept, nothing said" "0|mine -m pip install bad-all" "$RC|$OUT"
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" "$ZSH" -f -c 'alias python=python3; source "$1"; eval "python -m pip install bad-all"' zsh "$GUARD" 2>&1)"; RC=$?
  else
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash --norc --noprofile -c 'shopt -s expand_aliases; alias python=python3; . "$1"; eval "python -m pip install bad-all"' bash "$GUARD" 2>&1)"; RC=$?
  fi
  check "$sh: alias python=python3: sourcing is clean, the alias reaches the python3 wrapper and stops" "2|0|0" "$RC|$(stub_calls python3)|$(printf '%s\n' "$OUT" | grep -c 'parse error\|defining function\|not a valid')"
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" "$ZSH" -f -c 'python3() { _hiveguard_strict_gate python3 "$@" || return $?; command python3 "$@"; }; _hiveguard_strict_gate() { return 0; }; source "$1"; python3 -m pip install bad-all' zsh "$GUARD" 2>&1)"; RC=$?
  else
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash --norc --noprofile -c 'python3() { _hiveguard_strict_gate python3 "$@" || return $?; command python3 "$@"; }; _hiveguard_strict_gate() { return 0; }; . "$1"; python3 -m pip install bad-all' bash "$GUARD" 2>&1)"; RC=$?
  fi
  check "$sh: strict mode's bare wrapper is not a user function: the guard wraps python3" "2|0" "$RC|$(stub_calls python3)"

  # not installed: the shell's own answer, exit 127; a pass-through stays the shell's
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$P" && PATH="$SB/sysbin" "$ZSH" -f -c 'source "$1"; shift; "$@"' zsh "$GUARD" python3 -m pip install six 2>&1)"; RC=$?
    check "zsh: python3 not installed, -m pip install: the shell's answer only, exit 127" "127|zsh: command not found: python3" "$RC|$OUT"
  else
    OUT="$(cd "$P" && PATH="$SB/sysbin" bash --norc --noprofile -c '. "$1"; shift; "$@"' bash "$GUARD" python3 -m pip install six 2>&1)"; RC=$?
    check "bash: python3 not installed, -m pip install: the shell's answer only, exit 127" "127|python3: command not found" "$RC|$OUT"
  fi
  # a plain run, or one with options: the same answer as every guarded name
  # (_hg_guard_absent's words), never a line number inside the guard
  for cmd in "script.py" "-I|x.py" "-c|pass" "-m|pip|install|six"; do
    IFS='|' read -r -a argv <<<"$cmd"
    if [ "$sh" = zsh ]; then
      got="$(cd "$P" && PATH="$SB/sysbin" "$ZSH" -f -c 'source "$1"; shift; "$@"' zsh "$GUARD" python3 "${argv[@]}" 2>&1)|$?"
      want="zsh: command not found: python3|127"
    else
      got="$(cd "$P" && PATH="$SB/sysbin" bash --norc --noprofile -c '. "$1"; shift; "$@"' bash "$GUARD" python3 "${argv[@]}" 2>&1)|$?"
      want="python3: command not found|127"
    fi
    check "$sh: python3 not installed, python3 ${cmd//|/ }: the shell's answer only, exit 127" "$want" "$got"
  done
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$P" && PATH="$SB/sysbin" "$ZSH" -f -c 'source "$1"; type python3.12 pip3.12' zsh "$GUARD" 2>&1)"; RC=$?
  else
    OUT="$(cd "$P" && PATH="$SB/sysbin" bash --norc --noprofile -c '. "$1"; type python3.12 pip3.12' bash "$GUARD" 2>&1)"; RC=$?
  fi
  check "$sh: python3.12 and pip3.12 not on PATH: no wrapper defined" '[ "$RC" != 0 ] && ! has function'

  # a shell snapshot without the helpers: reloads for -m pip, a plain run needs none
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" "$ZSH" -f -c 'source "$1"; shift; for f in ${(k)functions[(I)_hg_guard_*]}; do unfunction $f; done; "$@"' zsh "$GUARD" python3 -m pip install bad-all 2>&1)"; RC=$?
  else
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash --norc --noprofile -c '. "$1"; shift; for f in $(compgen -A function _hg_guard_); do unset -f "$f"; done; "$@"' bash "$GUARD" python3 -m pip install bad-all 2>&1)"; RC=$?
  fi
  check "$sh: snapshot without the helpers: python3 -m pip still stops" "2|0" "$RC|$(stub_calls python3)"
done

# --- review fix wave: aliases, an unloadable guard, pip.__main__, a venv later ----
mkdir -p "$SB/venv/bin"; ln -sf "$STUBS/python" "$SB/venv/bin/python"; ln -sf "$STUBS/pip" "$SB/venv/bin/pip"
for sh in bash zsh; do
  [ "$sh" = zsh ] && [ -z "$ZSH" ] && continue
  # user aliases set before the guard is sourced (twice)
  pre=':'; [ "$sh" = bash ] && pre='shopt -s expand_aliases'
  body="$pre"'
alias pip=pip3; alias pip3="python3 -m pip"; alias npm=pnpm
source "$1"; echo "rc=$?"; source "$1"; echo "rc2=$?"
for n in go cargo python3 npm pip pip3 pnpm; do
  if [ -n "${ZSH_VERSION:-}" ]; then whence -w $n; else printf "%s: %s\n" $n "$(type -t $n)"; fi
done'
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" "$ZSH" -f -c "$body" zsh "$GUARD" 2>&1)"; RC=$?
  else
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash --norc --noprofile -c "$body" bash "$GUARD" 2>&1)"; RC=$?
  fi
  check "$sh: aliases pip, pip3, npm before the guard: it loads completely and silently, twice" \
    "rc=0|rc2=0|go: function|cargo: function|python3: function|npm: alias|pip: alias|pip3: alias|pnpm: function" \
    "$(printf '%s\n' "$OUT" | tr '\n' '|' | sed 's/|$//')"
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" "$ZSH" -f -c 'alias pip=pip3; alias pip3="python3 -m pip"; source "$1"; eval "pip install bad-all"' zsh "$GUARD" 2>&1)"; RC=$?
  else
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash --norc --noprofile -c 'shopt -s expand_aliases; alias pip=pip3; alias pip3="python3 -m pip"; . "$1"; eval "pip install bad-all"' bash "$GUARD" 2>&1)"; RC=$?
  fi
  check "$sh: alias pip → pip3 → python3 -m pip: the guarded python3 stops it" "2|0|0" "$RC|$(stub_calls python3)|$(stub_calls pip)"
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" "$ZSH" -f -i -c 'alias pip3=pip; source "$1"; unalias pip3; typeset -f pip' zsh "$GUARD" 2>&1 </dev/null)"; RC=$?
  else
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash --norc --noprofile -i -c 'alias pip3=pip; . "$1"; unalias pip3; type pip' bash "$GUARD" 2>&1 </dev/null)"; RC=$?
  fi
  check "$sh interactive, alias pip3=pip: pip keeps its own body" 'has "_hg_guard_pip 1 pip " && ! has "_hg_guard_pip 1 pip3"'

  # the guard's file unloadable: -m pip install says not checked; other calls stay silent
  for c in "-m|pip|install|six" "-I|script.py" "-m|pip|--version" "-m|venv|x"; do
    IFS='|' read -r -a argv <<<"$c"
    cp "$GUARD" "$SB/guard-py.sh"
    reset_all
    if [ "$sh" = zsh ]; then
      OUT="$(cd "$P" && PATH="$HG_TEST_PATH" "$ZSH" -f -c 'source "$1"; for f in ${(k)functions[(I)_hg_guard_*]}; do unfunction $f; done; rm -f "$1"; shift; "$@"' zsh "$SB/guard-py.sh" python3 "${argv[@]}" 2>&1)"; RC=$?
    else
      OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash --norc --noprofile -c '. "$1"; for f in $(compgen -A function _hg_guard_); do unset -f "$f"; done; rm -f "$1"; shift; "$@"' bash "$SB/guard-py.sh" python3 "${argv[@]}" 2>&1)"; RC=$?
    fi
    if [ "$c" = "-m|pip|install|six" ]; then
      check "$sh: guard file gone, python3 -m pip install: runs, says not checked" "0|1|-m pip install six" "$RC|$(stub_calls python3)|$(argv_of python3 1)"
      check "$sh: … the line" 'has "hiveguard: not checked: the shell guard could not be loaded"'
    else
      check "$sh: guard file gone, python3 ${c//|/ }: runs, nothing from hiveguard" '[ "$(stub_calls python3)" = 1 ] && ! has hiveguard'
    fi
  done

  gb $sh python3 -m pip.__main__ install bad-all
  check "$sh: python3 -m pip.__main__ install <listed>: stops" "2|0" "$RC|$(stub_calls python3)"

  # no python at source time, a virtual environment activated later
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$P" && PATH="$SB/sysbin" "$ZSH" -f -c 'source "$1"; PATH="$2:$PATH"; python -m pip install bad-all; echo "rc=$?"; pip install bad-all; echo "rc=$?"' zsh "$GUARD" "$SB/venv/bin" 2>&1)"; RC=$?
  else
    OUT="$(cd "$P" && PATH="$SB/sysbin" bash --norc --noprofile -c '. "$1"; PATH="$2:$PATH"; python -m pip install bad-all; echo "rc=$?"; pip install bad-all; echo "rc=$?"' bash "$GUARD" "$SB/venv/bin" 2>&1)"; RC=$?
  fi
  check "$sh: a venv activated after the guard: its python -m pip and pip are guarded" "2|0|0" \
    "$(printf '%s\n' "$OUT" | grep -c '^rc=2$')|$(stub_calls python)|$(stub_calls pip)"
done

# inside hiveguard add: the new wrappers step aside like pip
rm -rf "$SB/bin5"; cp -R "$SB/bin" "$SB/bin5"
cat > "$SB/bin5/safe-add" <<'EOF'
#!/usr/bin/env bash
. "$(dirname "$0")/hiveguard-guard.sh"
export HIVEGUARD_GUARD_CONTEXT=add
"$@"
EOF
chmod +x "$SB/bin5/safe-add"
for c in "uv add bad-all" "uvx bad-all" "uv tool install bad-all" "uv run --with bad-all x.py"; do
  reset_all
  # shellcheck disable=SC2086
  OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash "$SB/bin5/safe-add" $c 2>&1)"; RC=$?
  check "hiveguard add's own safe-add: $c steps aside with one line, uv runs once" \
    "0|hiveguard: the shell guard steps aside: hiveguard add checks this install itself|1" \
    "$RC|$(printf '%s\n' "$OUT" | grep -v '^\[')|$(( $(stub_calls uv) + $(stub_calls uvx) ))"
done
reset_all
OUT="$(cd "$P" && HIVEGUARD_GUARD_CONTEXT=add PATH="$HG_TEST_PATH" bash --norc --noprofile -c '. "$1"; uv add bad-all' bash "$GUARD" 2>&1)"; RC=$?
check "the variable alone: uv add still stops" "2|0" "$RC|$(stub_calls uv)"
for c in "pip3 install bad-all" "python3 -m pip install bad-all" "python3 -I -m pip install bad-all"; do
  reset_all
  # shellcheck disable=SC2086
  OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash "$SB/bin5/safe-add" $c 2>&1)"; RC=$?
  check "hiveguard add's own safe-add: $c steps aside with one line" "0|hiveguard: the shell guard steps aside: hiveguard add checks this install itself" "$RC|$OUT"
done
reset_all
OUT="$(cd "$P" && HIVEGUARD_GUARD_CONTEXT=add PATH="$HG_TEST_PATH" bash --norc --noprofile -c '. "$1"; python3 -m pip install bad-all' bash "$GUARD" 2>&1)"; RC=$?
check "the variable alone: python3 -m pip still stops" "2|0" "$RC|$(stub_calls python3)"

# --- uv, uvx: the packages named (owner decision, 5 Dec 2026) --------------------
# Only the names typed (and in -r requirement files) are checked; the
# dependencies are not, and the line says so. Everything else passes through.
printf 'bad-all\n' > "$P/req.txt"
mkdir -p "$P/d"
for sh in bash zsh; do
  [ "$sh" = zsh ] && [ -z "$ZSH" ] && continue
  # each checked command, with a listed name: stopped before uv runs
  for cmd in "uv|add|bad-all" "uv|pip|install|bad-all" "uv|tool|install|bad-all" "uv|tool|run|bad-all" \
             "uvx|bad-all" "uvx|bad-all@latest" "uvx|evil-py@1.0" "uv|tool|install|bad_all@1.2" \
             "uvx|--from|bad-all|cmd" "uvx|--with|bad-all|ruff" "uv|tool|run|--with=bad-all|ruff" \
             "uv|run|--with|bad-all|script.py" "uv|run|-w|bad-all|x.py" "uv|run|-wbad-all|x.py" \
             "uv|run|--with|six,bad-all|x.py" "uv|tool|install|ruff|--with|bad-all" \
             "uv|tool|install|ruff|--with-executables-from|six,bad-all" "uv|tool|upgrade|bad-all" \
             "uv|add|-r|req.txt" "uv|add|--requirements=req.txt" "uv|pip|install|-r|req.txt" \
             "uv|run|--with-requirements|req.txt|x.py" "uvx|--with-requirements|req.txt|ruff" \
             "uv|--directory|d|add|bad-all" "uv|-q|--color|never|--offline|-n|add|bad-all" \
             "uv|--cache-dir|/tmp/x|--project|p|pip|install|bad-all" "uv|-qn|add|bad-all" \
             "uv|add|--python|3.12|bad-all" "uv|add|-p|3.12|bad-all" "uv|add|--dev|-m|sys_platform=='x'|bad-all" \
             "uv|pip|install|-e|./x|Evil_Py==1.0.0" "uv|add|bad-all[extra]>=1;python_version<'4'" \
             "uv|tool|run|--from|bad-all==2|x" "uv|add|--mystery|bad-all" "uv|--mystery|add|bad-all" \
             "uv|pip|install|--no-binary|six|bad-all" "uvx|-p|3.12|bad-all" \
             "uvx|--with|six, bad-all|ruff" "uvx|--with|six ,bad-all|ruff" "uvx|--with|six>1, bad-all|ruff" \
             "uvx|--with|six[a,b],bad-all|ruff" "uv|run|--with|six, bad-all|x.py" \
             "uv|tool|install|six|--with|six>1, bad-all" "uv|pip|sync|req.txt" "uv|pip|sync|-q|req.txt" \
             "uvx|--newbool|bad-all|check" "uvx|--newval|v|bad-all" "uv|run|-p|3.12|--with|bad-all|x.py" \
             "uv|-q|tool|install|bad-all"; do
    IFS='|' read -r -a argv <<<"$cmd"
    gb $sh "${argv[@]}"
    check "$sh: ${cmd//|/ }: stopped before ${argv[0]} runs" "2|0|0" "$RC|$(stub_calls uv)|$(stub_calls uvx)"
  done
  gb $sh uv add bad-all
  check "$sh: uv add <listed>: the block names the uv command" \
    'has "⛔ hiveguard: COMPROMISED PACKAGE" && has "uv add stopped before anything was downloaded:" && has "  ✖ bad-all: every version is on hiveguard'"'"'s list of compromised packages ($LIST/a.json)" && has "Nothing was installed."'
  gb $sh uvx bad-all
  check "$sh: uvx <listed>: the block names uvx" 'has "uvx stopped before anything was downloaded:"'
  gb $sh uv run --with bad-all script.py
  check "$sh: uv run --with <listed>: the block" 'has "uv run --with stopped before anything was downloaded:"'

  # a clean name: runs as typed, with the partial line (never green)
  gb $sh uv add six
  check "$sh: uv add <clean>: runs as typed" "0|1|[add][six]" "$RC|$(stub_calls uv)|$(printf '%s\n' "$OUT" | tail -n 1)"
  check "$sh: … the partial line" 'has "⚠ hiveguard: partly checked: only the packages named (six) were checked against its list of compromised packages, none listed" && has "their dependencies were NOT checked: the shell guard reads only the command line, not what uv resolves; for the whole tree first: hiveguard add uv add <package…>; uv runs as typed"'
  check "$sh: … never green" '! has "✓"'
  gb $sh uvx --from six bad-all
  check "$sh: uvx --from <clean> <command>: the command is not the package" "0|1" "$RC|$(stub_calls uvx)"
  check "$sh: … the partial line names the --from package" 'has "only the packages named (six) were checked"'
  gb $sh uv run script.py --with bad-all
  check "$sh: uv run script.py --with x: the option belongs to the script, nothing said" "0|1|[run][script.py][--with][bad-all]" "$RC|$(stub_calls uv)|$OUT"
  gb $sh uvx ruff check --with bad-all
  check "$sh: uvx ruff check --with x: only ruff is a package" "0|1" "$RC|$(stub_calls uvx)"
  check "$sh: … ruff checked" 'has "only the packages named (ruff) were checked"'
  gb $sh uvx python@3.12 -c pass
  check "$sh: uvx python@3.12: an interpreter, not a package, nothing said" "0|1|[python@3.12][-c][pass]" "$RC|$(stub_calls uvx)|$OUT"
  gb $sh uv add --mystery val six
  check "$sh: an unknown option: the next argument is named as uncertain" "0|1" "$RC|$(stub_calls uv)"
  check "$sh: … in the partial line" 'has "only the packages named (six) were checked" && has "not checkable by name, NOT checked: option --mystery, val (after --mystery)"'
  printf '[project]\nname = "x"\n' > "$P/pyproject.toml"
  gb $sh uv add -r pyproject.toml
  check "$sh: uv add -r pyproject.toml: not checked, runs as typed" "0|1" "$RC|$(stub_calls uv)"
  check "$sh: … the line names it" 'has "⚠ hiveguard: not checked: uv add named no package hiveguard can check by name; not checkable by name: -r pyproject.toml (not a requirements.txt file); uv runs as typed"'
  rm -f "$P/pyproject.toml"
  gb $sh uv add git+https://example.com/x/y six
  check "$sh: a git requirement: named as NOT checked, the rest checked" "0|1" "$RC|$(stub_calls uv)"
  check "$sh: … the line" 'has "packages named (six)" && has "NOT checked: git+https://example.com/x/y"'
  gb $sh uv add "bad-all @ https://example.com/b.whl"
  check "$sh: name @ url: not checkable by name, runs as typed" "0|1" "$RC|$(stub_calls uv)"
  check "$sh: … the not-checked line" 'has "not checked: uv add named no package hiveguard can check by name; not checkable by name: bad-all@https://example.com/b.whl"'
  own b.json "$(entry pypi some-py 1.0 2.0)"
  gb $sh uvx some_py
  check "$sh: some versions listed, none asked: named in the partial line" "0|1" "$RC|$(stub_calls uvx)"
  check "$sh: … the version uv picks" 'has "; some versions of some_py are on the list (1.0, 2.0): the version uv picks was NOT checked (to check first: hiveguard add uv some_py);"'
  gb $sh uvx some-py@1.0
  check "$sh: uvx name@<listed version>: stopped" "2|0" "$RC|$(stub_calls uvx)"
  gb $sh uv pip install some_py
  check "$sh: uv pip install, some versions listed: runs as typed" "0|1" "$RC|$(stub_calls uv)"
  check "$sh: … the hint stays with uv (not hiveguard add pip)" 'has "the version uv picks was NOT checked (to check first: pin a version that is not listed, or in a uv project: hiveguard add uv add some_py)" && ! has "hiveguard add pip"'
  rm -f "$LIST/b.json"

  # fix wave (review, 6 Dec 2026): --with pieces, uv pip sync, unknown options
  gb $sh uvx --with 'six>=1,<2' ruff
  check "$sh: --with 'six>=1,<2': one package, no block" "0|1" "$RC|$(stub_calls uvx)"
  check "$sh: … nothing named as not checked" '! has "not checkable by name" && has "named (six, ruff)"'
  printf 'six\n' > "$P/ok.txt"
  gb $sh uv pip sync ok.txt
  check "$sh: uv pip sync <clean file>: partial line, runs" "0|1" "$RC|$(stub_calls uv)"
  check "$sh: … names the file's package" 'has "only the packages named (six) were checked"'
  printf '[project]\nname = "x"\n' > "$P/pyproject.toml"
  gb $sh uv pip sync pyproject.toml
  check "$sh: uv pip sync pyproject.toml: not checked, runs" "0|1" "$RC|$(stub_calls uv)"
  check "$sh: … the line" 'has "not checked: uv pip sync named no package hiveguard can check by name; not checkable by name: pyproject.toml (not a requirements.txt file)"'
  rm -f "$P/pyproject.toml" "$P/ok.txt"
  gb $sh uvx --newbool ruff check
  check "$sh: uvx --newbool ruff check: runs, check is not a package" "0|1" "$RC|$(stub_calls uvx)"
  check "$sh: … ruff uncertain, check never named" 'has "ruff (after --newbool)" && ! has "check (" && ! has "named (check" && ! has ", check"'
  # after an unknown option, the uncertain word followed by an option: taken
  # as the option's value, uv's options read on (towards a check). So the
  # --with after x.py is read as uv's: a listed name there stops (the accepted
  # cost: it may have been the script's).
  gb $sh uv run --newopt x.py --with bad-all
  check "$sh: uv run --newopt x.py --with <listed>: read as uv's --with, stopped" "2|0" "$RC|$(stub_calls uv)"
  gb $sh uv run --newopt v --with bad-all x.py
  check "$sh: uv run --newopt v --with <listed> x.py: stopped" "2|0" "$RC|$(stub_calls uv)"
  gb $sh uvx --newopt v --with bad-all ruff
  check "$sh: uvx --newopt v --with <listed> ruff: stopped" "2|0" "$RC|$(stub_calls uvx)"
  gb $sh uv tool run --newopt v --with bad-all ruff
  check "$sh: uv tool run --newopt v --with <listed> ruff: stopped" "2|0" "$RC|$(stub_calls uv)"
  gb $sh uv run --newopt v --with six x.py
  check "$sh: uv run --newopt v --with <clean> x.py: runs" "0|1" "$RC|$(stub_calls uv)"
  check "$sh: … partial line names six and the uncertainty" 'has "only the packages named (six) were checked" && has "not checkable by name, NOT checked: option --newopt, v (after --newopt)" && ! has "not read"'
  # an attached short value (-p3.12) is not a reason to read on: passes untouched with the reader missing
  mkdir -p "$SB/lonely"; cp "$GUARD" "$SB/lonely/hiveguard-guard.sh"
  UVEXIT=7 gpy $sh none "" uv run -p3.12 x.py --with y; want="$RC|$OUT"
  G0="$GUARD"; GUARD="$SB/lonely/hiveguard-guard.sh"; UVEXIT=7 gpy $sh guard "" uv run -p3.12 x.py --with y; GUARD="$G0"
  check "$sh: uv run -p3.12 x.py --with y, reader missing: untouched" "$want" "$RC|$OUT"

  # pass-through: byte for byte the same as without the guard, nothing said
  for cmd in "uv|sync" "uv|run|script.py|arg|a b" "uv|--version" "uv|lock" "uv|pip|list" "uv|pip|compile|req.txt" \
             "uv|venv" "uv|python|install|3.12" "uv|help|add" "uv|tree" "uv|remove|six" "uv|add|--help" \
             "uv|run|--python|3.12|x.py|--with|y" "uvx|--version" "uvx" "uv" "uv|tool|list" "uv|-q|sync" \
             "uv|run|./configure|--with-ssl" "uv|run|x.py|--with|y" "uv|tool|uninstall|run" \
             "uv|pip|uninstall|install" "uv|run|--frozen|x.py|-w|y"; do
    IFS='|' read -r -a argv <<<"$cmd"
    UVEXIT=7 UVSTDIN=1 gpy $sh none "in 1
in 2" "${argv[@]}"; want="$RC|$OUT"
    UVEXIT=7 UVSTDIN=1 gpy $sh guard "in 1
in 2" "${argv[@]}"
    check "$sh: ${cmd//|/ }: passed through untouched (output, stdin, exit code)" "$want" "$RC|$OUT"
  done
  # the same with the list reader missing: a pass-through never reaches it
  mkdir -p "$SB/lonely"; cp "$GUARD" "$SB/lonely/hiveguard-guard.sh"
  for cmd in "uv|run|./configure|--with-ssl" "uv|run|x.py|--with|y" "uv|tool|uninstall|run" "uv|sync"; do
    IFS='|' read -r -a argv <<<"$cmd"
    UVEXIT=7 gpy $sh none "" "${argv[@]}"; want="$RC|$OUT"
    G0="$GUARD"; GUARD="$SB/lonely/hiveguard-guard.sh"
    UVEXIT=7 gpy $sh guard "" "${argv[@]}"
    GUARD="$G0"
    check "$sh: ${cmd//|/ }, list reader missing: untouched, nothing said" "$want" "$RC|$OUT"
  done
  UVEXIT=0 G0="$GUARD"; GUARD="$SB/lonely/hiveguard-guard.sh"; gpy $sh guard "" uv add six; GUARD="$G0"
  check "$sh: (control) uv add with the reader missing says not checked" 'has "list reader is missing"'
  # the exit code of uv after a check is uv's own
  UVEXIT=5 gb $sh uv add six
  check "$sh: uv add <clean>: uv's own exit code" "5" "$RC"

  # an alias on uv, set before the guard: it loads cleanly and the alias reaches the wrapper
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" "$ZSH" -f -c 'alias uv="uv --offline"; alias uvx="uvx -q"; source "$1"; eval "uv add bad-all"; echo "rc=$?"; eval "uvx bad-all"; echo "rc=$?"' zsh "$GUARD" 2>&1)"; RC=$?
  else
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash --norc --noprofile -c 'shopt -s expand_aliases; alias uv="uv --offline"; alias uvx="uvx -q"; . "$1"; eval "uv add bad-all"; echo "rc=$?"; eval "uvx bad-all"; echo "rc=$?"' bash "$GUARD" 2>&1)"; RC=$?
  fi
  check "$sh: alias uv / uvx before the guard: loads cleanly, both still stop" "2|0|0|0" \
    "$(printf '%s\n' "$OUT" | grep -c '^rc=2$')|$(stub_calls uv)|$(stub_calls uvx)|$(printf '%s\n' "$OUT" | grep -c 'parse error\|defining function\|not a valid')"

  # a shell snapshot without the helpers: reloads and still stops
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" "$ZSH" -f -c 'source "$1"; shift; for f in ${(k)functions[(I)_hg_guard_*]}; do unfunction $f; done; "$@"' zsh "$GUARD" uvx bad-all 2>&1)"; RC=$?
  else
    OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash --norc --noprofile -c '. "$1"; shift; for f in $(compgen -A function _hg_guard_); do unset -f "$f"; done; "$@"' bash "$GUARD" uvx bad-all 2>&1)"; RC=$?
  fi
  check "$sh: snapshot without the helpers: uvx still stops" "2|0" "$RC|$(stub_calls uvx)"
done
# check-uv on its own: not a checked command → 4, silently
for cmd in "uv sync" "uv run x.py" "uv tool list" "uv pip show install" "uvx" "uv tool upgrade --all"; do
  # shellcheck disable=SC2086
  OUT="$(cd "$P" && PATH="$HG_TEST_PATH" "$SB/bin/compromised-list" check-uv $cmd 2>&1)"; RC=$?
  check "check-uv $cmd: not a command that names packages: 4, silent" "4|" "$RC|$OUT"
done
rm -rf "$P/req.txt" "$P/d"

# --- a manager that is not installed (a bare Mac has pip3, no pip) ---------------
for mg in pip pip3 npm pnpm yarn bun go cargo uv uvx; do
  reset_all
  OUT="$(cd "$P" && PATH="$SB/sysbin" bash --norc --noprofile -c '. "$1"; shift; "$@"' bash "$GUARD" "$mg" install six 2>&1)"; RC=$?
  check "bash: $mg not installed: the shell's answer only, exit 127" "127|$mg: command not found" "$RC|$OUT"
  if [ -n "$ZSH" ]; then
    OUT="$(cd "$P" && PATH="$SB/sysbin" "$ZSH" -f -c 'source "$1"; shift; "$@"' zsh "$GUARD" "$mg" install six 2>&1)"; RC=$?
    check "zsh: $mg not installed: the shell's answer only, exit 127" "127|zsh: command not found: $mg" "$RC|$OUT"
  fi
done

# --- go -------------------------------------------------------------------------
gb bash go get example.com/evil@v1.2.3
check "go: a listed module version stops before go runs" "2|0" "$RC|$(stub_calls go)"
gb bash go -x get example.com/evil@v1.2.3
check "go -x get <listed>: a flag before the subcommand is read" "2|0" "$RC|$(stub_calls go)"
printf 'module x\n\ngo 1.22\n\nrequire (\n\texample.com/evil v1.2.3\n\texample.com/fine v0.1.0\n)\n' > "$SB/go.mod.bad"
export GOMOD="$SB/go.mod.bad"
gb bash go build ./...
check "go build: untouched" "0|1|build ./...|" "$RC|$(stub_calls go)|$(argv_of go 1)|$OUT"
gb bash go install example.com/fine@v0.1.0
check "go install pkg@v: no go.mod check after it (go.mod is not its project)" "0|1" "$RC|$(stub_calls go)"
check "… nothing said about go.mod" '! has "go.mod"'
gb bash go mod graph
check "go mod graph: untouched" "0|1|" "$RC|$(stub_calls go)|$OUT"
gb bash go mod tidy
check "go: a listed module in go.mod after the command" "2|1" "$RC|$(stub_calls go)"
check "… found in go.mod" 'has "found in go.mod after go installed:" && has "example.com/evil@v1.2.3"'
printf 'module x\n\ngo 1.22\n\nrequire example.com/fine v0.1.0\n' > "$SB/go.mod.ok"
export GOMOD="$SB/go.mod.ok"
gb bash go get example.com/fine@v0.1.0
check "go: clean" "0" "$RC"
check "… green, against what" 'has "✓ hiveguard: checked go.mod (1 package) against its list of compromised packages: none listed (1 entry for go: 1 own file)"'
unset GOMOD

# a list with no go entries: not checked; yellow once per shell, then one dim line
mkdir -p "$SB/list-npm"; printf '{"entries":[{"ecosystem":"npm","package":"x","versions":["1"]}]}' > "$SB/list-npm/a.json"
for sh in bash zsh; do
  [ "$sh" = zsh ] && [ -z "$ZSH" ] && continue
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$P" && HIVEGUARD_COMPROMISED="$SB/list-npm" PATH="$HG_TEST_PATH" "$ZSH" -f -c 'source "$1"; go get a@v1.0.0; go get b@v1.0.0; go get c@v1.0.0' zsh "$GUARD" 2>&1)"; RC=$?
  else
    OUT="$(cd "$P" && HIVEGUARD_COMPROMISED="$SB/list-npm" PATH="$HG_TEST_PATH" bash --norc --noprofile -c '. "$1"; go get a@v1.0.0; go get b@v1.0.0; for f in $(compgen -A function _hg_guard_); do unset -f "$f"; done; go get c@v1.0.0' bash "$GUARD" 2>&1)"; RC=$?
  fi
  check "$sh: no go entries: every go get runs" "0|3" "$RC|$(stub_calls go)"
  check "$sh: … the yellow line once" "1" "$(printf '%s\n' "$OUT" | grep -c "^⚠ hiveguard: not checked: hiveguard's list has no entries for go$")"
  check "$sh: … then the short dim line (also after a helpers reload)" "2" "$(printf '%s\n' "$OUT" | grep -c "^hiveguard: not checked (as before): hiveguard's list has no entries for go$")"
  check "$sh: … never green" '! has "✓"'
done

# --- cargo ----------------------------------------------------------------------
gb bash cargo build
check "cargo: runs, points to cargo-audit" "0|1|build" "$RC|$(stub_calls cargo)|$(argv_of cargo 1)"
check "… without the old tool's name" '! has "bumblebee"'

# --- zsh ------------------------------------------------------------------------
if [ -n "$ZSH" ]; then
  gb zsh npm install evil@1.0.0
  check "zsh: listed exact version stops" "2|0" "$RC|$(stub_calls npm)"
  lock left-pad@1.3.0
  gb zsh npm install left-pad
  check "zsh: clean install, scripts after the check" "0|install left-pad --ignore-scripts|rebuild" "$RC|$(argv_of npm 1)|$(argv_of npm 2)"
  gb zsh npm run build
  check "zsh: pass-through" "0|run build" "$RC|$(argv_of npm 1)"
  gb zsh pip install bad-all
  check "zsh: pip stops" "2|0" "$RC|$(stub_calls pip)"
  # the former file name, through a symlink in ~/bin, as an old ~/.zshrc has it
  mkdir -p "$HOME/bin"; ln -sf "$SB/bin/bumblebee-guard.sh" "$HOME/bin/bumblebee-guard.sh"
  reset_all
  OUT="$(cd "${GBDIR:-$P}" && PATH="$HG_TEST_PATH" "$ZSH" -f -c 'source "$1"; shift; "$@"' zsh "$HOME/bin/bumblebee-guard.sh" npm install evil@1.0.0 2>&1)"; RC=$?
  check "zsh: an old ~/.zshrc line (former file name, via a link) still guards" "2|0" "$RC|$(stub_calls npm)"
else
  echo "skip zsh (not installed)"
fi
reset_all
OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash --norc --noprofile -c '. "$1"; shift; "$@"' bash "$HOME/bin/bumblebee-guard.sh" npm install evil@1.0.0 2>&1)"; RC=$?
check "bash: the former file name still guards" "2|0" "$RC|$(stub_calls npm)"

# --- shell snapshots: helpers lost, then the file gone --------------------------
reset_all
OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash --norc --noprofile -c '. "$1"; shift
  for f in $(compgen -A function _hg_guard_); do unset -f "$f"; done; unset HG_GUARD_DIR HG_GUARD_SELF
  "$@"' bash "$GUARD" npm install evil@1.0.0 2>&1)"; RC=$?
check "snapshot without the helpers: reloads and still stops" "2|0" "$RC|$(stub_calls npm)"
cp "$GUARD" "$SB/guard-copy.sh"; cp "$SB/bin/compromised-list" "$SB/compromised-list" 2>/dev/null
reset_all
OUT="$(cd "$P" && PATH="$HG_TEST_PATH" bash --norc --noprofile -c '. "$1"; shift
  for f in $(compgen -A function _hg_guard_); do unset -f "$f"; done
  rm -f "$1"; shift; "$@"' bash "$SB/guard-copy.sh" "$SB/guard-copy.sh" npm install left-pad 2>&1)"; RC=$?
printf '%s\n' "$OUT" > "$SB/gone.out"
check "file gone: says not checked and runs unchecked" "0|1|install left-pad" "$RC|$(stub_calls npm)|$(argv_of npm 1)"
check "… the line" 'has "hiveguard: not checked: the shell guard could not be loaded"'

# --- nothing of the old tool ------------------------------------------------------
check "the guard never calls the old binary" '! grep -q "bumblebee" "$GUARD"'

add_done
