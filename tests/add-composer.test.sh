#!/usr/bin/env bash
# add-composer.test.sh — bin/add-resolve-composer.sh through the real
# bin/safe-add, the real project helper and the real gate (plan T8, design
# D§5.7, D§4.1).
#
# `composer` is a stub: for the resolution call (it carries --no-install) it
# writes the lockfile of a fixture into its current folder and prints what the
# test asks for; the install call only records. osv-scanner is the stub of
# add-helpers.sh. `svn` is a stub where a test needs one on PATH. No real
# composer, no network, nothing outside the sandbox (HOME is inside it).
#
# Usage: bash tests/add-composer.test.sh
set -uo pipefail          # deliberately not -e: a failed check must not abort

# shellcheck source=add-helpers.sh
. "$(cd "$(dirname "$0")" && pwd)/add-helpers.sh"
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }
add_sandbox
# Cases remove the composer and svn stubs on purpose; a real composer, php or
# svn of the host (Homebrew's /opt/homebrew/bin, /usr/local/bin, /usr/bin)
# must stay out of reach: safe-add's fallback folders become $SB/sysbin.
add_seal_fallback paste
mkdir -p "$SB/tmp" "$SB/fx"
export TMPDIR="$SB/tmp"
unset COMPOSER COMPOSER_HOME COMPOSER_NO_SECURITY_BLOCKING XDG_CONFIG_HOME HIVEGUARD_ADD_TIMEOUT
cd "$SB/work" || exit 1

RESOLVER="$HG_REPO/bin/add-resolve-composer.sh"
W_EMPTY='no composer.json in this folder: resolved in an empty project — Composer picked the newest mutually compatible versions, as installing here would'
W_COPY="resolved in a throwaway copy of this project's composer.json and composer.lock"
W_RUNS="the install runs this project's scripts and allowed plugins, which the check ran without"
N_AGAIN="composer resolves again at install; a release published since the check would not have been checked"
NOT_TOUCHED='your project was not touched'
L_NOTHING='Nothing was installed. To install without this check, repeat the command with --allow-unchecked'
SVN_HINT='the check hid svn from Composer so that it would not write into ~/.subversion; run svn once yourself, then repeat'
ADV_HINT='Composer would refuse the install as well — --allow-unchecked does not change that; choose another version'

has() { case "$2" in *"$1"*) return 0 ;; *) return 1 ;; esac; }

# --- the composer stub -------------------------------------------------------------
# cz <lock-fixture|""> <exit> [<stdout-file>] [<stderr-file>] — the next
# resolution writes <lock-fixture> as composer.lock (and a composer.json) into
# its folder, prints the files and exits <exit>. Extra knobs, as files:
#   $STUBS/cz.sleep   seconds to sleep first
#   $STUBS/cz.svn     "mkdir" creates ~/.subversion, "readme" adds README.txt
#   $STUBS/cz.nolock  write no lockfile at all
#   $STUBS/cz.binary  print binary noise as the "lockfile"
#   $STUBS/cz.instlock  the install call writes it as composer.lock
cz() {
  stub_reset composer
  rm -f "$STUBS"/cz.* "$STUBS"/composer.env.* "$STUBS"/composer.cwd.*
  [ -n "${1:-}" ] && cp "$1" "$STUBS/cz.lock"
  printf '%s\n' "$2" > "$STUBS/cz.rc"
  [ -n "${3:-}" ] && cp "$3" "$STUBS/cz.out"
  [ -n "${4:-}" ] && cp "$4" "$STUBS/cz.err"
  stub_script composer <<'EOF'
env > "$_d/composer.env.$HG_STUB_CALL"
pwd -P > "$_d/composer.cwd.$HG_STUB_CALL"
_res=0
for _a in "$@"; do [ "$_a" = "--no-install" ] && _res=1; done
if [ "$_res" = 1 ]; then
  [ -f "$_d/cz.sleep" ] && sleep "$(cat "$_d/cz.sleep")"
  if [ -f "$_d/cz.svn" ]; then
    case "$(cat "$_d/cz.svn")" in
      mkdir) mkdir -p "$HOME/.subversion" ;;
      readme) : > "$HOME/.subversion/README.txt" ;;
    esac
  fi
  [ -f "$_d/cz.out" ] && cat "$_d/cz.out"
  [ -f "$_d/cz.err" ] && cat "$_d/cz.err" >&2
  _rc="$(cat "$_d/cz.rc")"
  if [ "$_rc" = 0 ]; then
    if [ -f "$_d/cz.binary" ]; then
      printf '\000\001\002\377\376garbage\000' > composer.lock
    elif [ ! -f "$_d/cz.nolock" ] && [ -f "$_d/cz.lock" ]; then
      cp "$_d/cz.lock" composer.lock
    fi
    [ -f composer.json ] || printf '{"require":{}}\n' > composer.json
  fi
  exit "$_rc"
fi
[ -n "${TMPDIR:-}" ] && ls "$TMPDIR" > "$_d/cz.tmpls"
[ -f "$_d/cz.instlock" ] && cp "$_d/cz.instlock" composer.lock
exit 0
EOF
}

spec() { cat > "$1"; }   # file ; spec lines on stdin

spec "$SB/spec-monolog" <<'EOF'
1 monolog/monolog 3.13.0
1 psr/log 3.0.2
EOF
spec "$SB/spec-after" <<'EOF'
1 monolog/monolog 2.11.1
1 psr/log 1.1.4 GHSA-old 7.5
2 psr/log 1.1.4 GHSA-old 7.5
EOF
spec "$SB/spec-after-newbad" <<'EOF'
1 monolog/monolog 2.11.1 GHSA-mono 9.8
1 psr/log 1.1.4
2 psr/log 1.1.4
EOF

newproj() {  # dir before-lock|"" — a Composer project at <dir>
  rm -rf "$1"; mkdir -p "$1"
  printf '{"require":{"psr/log":"^1.1"}}\n' > "$1/composer.json"
  [ -n "${2:-}" ] && cp "$2" "$1/composer.lock"
  return 0
}

snapshot_tree "$SB/work" "$SB/work.before"

# ============================================================================
# 0. static: names, no top-level code, no state change (plan §2.2)
# ============================================================================
check "resolver file exists" "[ -f \"\$RESOLVER\" ]"
check "bash -n" "/bin/bash -n \"\$RESOLVER\""
bad="$(grep -n -E '^[[:space:]]*(export|declare -x|cd |set |shopt|trap|umask|eval|exit|hg_exit)\b' "$RESOLVER" | grep -v '_hgr_composer_in()' || true)"
check "no export/cd/set/shopt/trap/umask/eval/exit outside the folder helper" "" "$bad"
bad="$(grep -n -E '(^|[[:space:];])(PATH|IFS|HOME|TMP|MGR|USER_ARGS|_HG_[A-Z_]*|_HGP_[A-Z_]*|HG_[A-Z_]*|GATE_[A-Z_]*|PROJ_[A-Z_]*)\+?=' "$RESOLVER" | grep -v -E '"(PATH|COMPOSER_HOME|COMPOSER_CACHE_DIR)=|IFS= read ' || true)"
check "no assignment to the main shell's names" "" "$bad"
fns="$(grep -E -o '^[A-Za-z_][A-Za-z0-9_]*\(\)' "$RESOLVER" | grep -v -E '^(hg_plan_composer|hg_resolve_composer|_hgr_composer_[a-z_]+)\(\)$' || true)"
check "only hg_plan_composer, hg_resolve_composer, _hgr_composer_*" "" "$fns"
glob="$(grep -E '^[A-Za-z_][A-Za-z0-9_]*=' "$RESOLVER" | grep -v -E '^_HGR_COMPOSER_[A-Z_]+=' || true)"
check "top-level constants are _HGR_COMPOSER_*" "" "$glob"
check "no 'local v=\$(…)'" "! grep -n -E 'local [A-Za-z_]+=\"?\\\$\\(' \"\$RESOLVER\""
check "no return \"\$rc\"" "! grep -n -E 'return \"?\\\$rc' \"\$RESOLVER\""
check "the svn hiding never assigns PATH" "! grep -n -E '(^|[[:space:];])PATH=' \"\$RESOLVER\""

# ============================================================================
# 1. clean tree, outside a project (empty-project mode)
# ============================================================================
cz "$HG_FIX/composer-bare-monolog.lock.json" 0
stub_osv 0 "$SB/spec-monolog"
run_add composer monolog/monolog
check "1 clean: exit 0" 0 "$ADD_RC"
check "1 clean: checked and clean" "has 'checked and clean' \"\$ADD_OUT\""
check "1 clean: label" "has 'checking monolog/monolog (composer) before installing' \"\$ADD_OUT\""
check "1 clean: count line" "has 'tree checked: 2 packages (composer)' \"\$ADD_OUT\""
check "1 empty-project where line" "has \"\$W_EMPTY\" \"\$ADD_OUT\""
check "1 no 'no lockfile' line outside a project" "! has 'this project has no composer.lock' \"\$ADD_OUT\""
check "1 resolves-again note (final fix wave B3)" "has \"\$N_AGAIN\" \"\$ADD_OUT\""
check "1 empty project: no project-scripts clause" "! has \"\$W_RUNS\" \"\$ADD_OUT\""
check "1 composer ran twice" 2 "$(stub_calls composer)"
check "1 resolution argv" "$(printf 'require\n--no-install\n--no-scripts\n--no-plugins\n--no-interaction\nmonolog/monolog\n')" "$(cat "$STUBS/composer.argv.1")"
check "1 install argv: composer require <args>" "$(printf 'require\nmonolog/monolog\n')" "$(cat "$STUBS/composer.argv.2")"
check "1 install line printed" "has '→ installing: composer require monolog/monolog' \"\$ADD_OUT\""
e1="$STUBS/composer.env.1"
check "1 resolution: COMPOSER_HOME under the temp folder" "grep -q -E '^COMPOSER_HOME=$SB/tmp/hiveguard-add\.[^/]+/composer/home\$' \"\$e1\""
check "1 resolution: COMPOSER_CACHE_DIR under the temp folder" "grep -q -E '^COMPOSER_CACHE_DIR=$SB/tmp/hiveguard-add\.[^/]+/composer/cache\$' \"\$e1\""
check "1 resolution: no COMPOSER" "! grep -q '^COMPOSER=' \"\$e1\""
check "1 resolution: no COMPOSER_NO_SECURITY_BLOCKING" "! grep -q '^COMPOSER_NO_SECURITY_BLOCKING=' \"\$e1\""
check "1 resolution: cwd under the temp folder" "grep -q -E '^$SB/tmp/hiveguard-add\.[^/]+/composer/proj\$' \"\$STUBS/composer.cwd.1\""
check "1 resolution: no nosvn without svn on PATH" "! grep '^PATH=' \"\$e1\" | grep -q nosvn"
e2="$STUBS/composer.env.2"
check "1 install: cwd is the user's folder" "$SB/work" "$(cat "$STUBS/composer.cwd")"
check "1 install: no hiveguard variable" "! grep -E -q '^(TMP|HG_[A-Z_]*|GATE_[A-Z_]*|TREE_[A-Z_]*|PROJ_[A-Z_]*|USER_ARGS|MGR)=' \"\$e2\""
check "1 install: no temp folder in its environment" "! grep -q 'hiveguard-add' \"\$e2\""
check "1 install: COMPOSER_HOME not set by hiveguard" "! grep -q '^COMPOSER_HOME=' \"\$e2\""
check "1 install: PATH has no nosvn and no temp folder" "! grep '^PATH=' \"\$e2\" | grep -q -E 'nosvn|hiveguard-add'"
check "1 install: argv has no temp folder" "! grep -q 'hiveguard-add' \"\$STUBS/composer.argv.2\""
check "1 install: temp folder gone when it ran" "! grep -q 'hiveguard-add' \"\$STUBS/cz.tmpls\""
assert_tree_unchanged "$SB/work" "$SB/work.before"
check "1 nothing left in TMPDIR" "" "$(ls "$SB/tmp")"
check "1 nothing written to HOME (no .subversion, .composer, .config)" "[ ! -e \"\$HOME/.subversion\" ] && [ ! -e \"\$HOME/.composer\" ] && [ ! -e \"\$HOME/.config\" ]"

# ============================================================================
# 2. preconditions
# ============================================================================
stub_reset composer
no_real composer php
run_add composer monolog/monolog
check "2 composer missing: exit 3" 3 "$ADD_RC"
check "2 composer missing: reason" "has 'NOT CHECKED — composer is not installed' \"\$ADD_OUT\""

# (jq missing is not testable here: safe-add puts the system folders on PATH,
# and macOS ships /usr/bin/jq.)

cz "$HG_FIX/composer-bare-monolog.lock.json" 0
COMPOSER=other.json run_add composer monolog/monolog
check "2 COMPOSER set: exit 3" 3 "$ADD_RC"
check "2 COMPOSER set: reason" "has 'the COMPOSER variable points Composer at another manifest; not covered' \"\$ADD_OUT\""
check "2 COMPOSER set: stub not run" 0 "$(stub_calls composer)"
COMPOSER= run_add composer monolog/monolog
check "2 COMPOSER set but empty: still stops" 3 "$ADD_RC"
check "2 COMPOSER empty: stub not run" 0 "$(stub_calls composer)"

# COMPOSER_NO_SECURITY_BLOCKING (design D§5.7): inherited unchanged by the
# check and by the install, so both see the same set of versions.
for _v in 1 ''; do
  cz "$HG_FIX/composer-bare-monolog.lock.json" 0
  stub_osv 0 "$SB/spec-monolog"
  COMPOSER_NO_SECURITY_BLOCKING="$_v" run_add composer monolog/monolog
  check "2 COMPOSER_NO_SECURITY_BLOCKING='$_v': the check runs" 0 "$ADD_RC"
  check "2 COMPOSER_NO_SECURITY_BLOCKING='$_v': resolution inherits it" "grep -q -x 'COMPOSER_NO_SECURITY_BLOCKING=$_v' \"\$STUBS/composer.env.1\""
  check "2 COMPOSER_NO_SECURITY_BLOCKING='$_v': install inherits it" "grep -q -x 'COMPOSER_NO_SECURITY_BLOCKING=$_v' \"\$STUBS/composer.env.2\""
  check "2 COMPOSER_NO_SECURITY_BLOCKING='$_v': the same in both calls" "[ \"\$(grep '^COMPOSER_NO_SECURITY_BLOCKING=' \"\$STUBS/composer.env.1\")\" = \"\$(grep '^COMPOSER_NO_SECURITY_BLOCKING=' \"\$STUBS/composer.env.2\")\" ]"
done

# ============================================================================
# 3. the plan: allowlist, hostile arguments
# ============================================================================
cz "$HG_FIX/composer-bare-monolog.lock.json" 0
stub_osv 0 "$SB/spec-monolog"
run_add composer --dev -W monolog/monolog:^3.0
check "3 --dev -W: exit 0" 0 "$ADD_RC"
check "3 --dev -W carried to the resolution" "$(printf 'require\n--no-install\n--no-scripts\n--no-plugins\n--no-interaction\n--dev\n-W\nmonolog/monolog:^3.0\n')" "$(cat "$STUBS/composer.argv.1")"
check "3 --dev -W carried to the install" "$(printf 'require\n--dev\n-W\nmonolog/monolog:^3.0\n')" "$(cat "$STUBS/composer.argv.2")"

for a in "-d x" "--working-dir=x" "global" "--frobnicate" "--no-scripts" "--prefer-source" "-n"; do
  cz "$HG_FIX/composer-bare-monolog.lock.json" 0
  # shellcheck disable=SC2086
  set -- $a
  if [ "$1" = global ]; then run_add composer global monolog/monolog; else run_add composer "$@" monolog/monolog; fi
  check "3 '$a': exit 3" 3 "$ADD_RC"
  check "3 '$a': not understood" "has \"'$1' is not understood by the check (composer)\" \"\$ADD_OUT\""
  check "3 '$a': stub not run" 0 "$(stub_calls composer)"
done
set --

for a in "monolog/monolog=2.0" "monolog/monolog@beta" "monolog/monolog:^3.0@RC" "monolog/monolog:@stable" "Monolog/Monolog" "--ignore-platform-req=ext-intl" "--prefer-lowest" "--sort-packages"; do
  cz "$HG_FIX/composer-bare-monolog.lock.json" 0
  stub_osv 0 "$SB/spec-monolog"
  if has / "$a"; then run_add composer "$a"; else run_add composer "$a" monolog/monolog; fi
  check "3 '$a' accepted: exit 0" 0 "$ADD_RC"
done

# development branches, inline aliases and commit pins (F3)
for a in "monolog/monolog:dev-main" "monolog/monolog=dev-main" "monolog/monolog:3.x-dev" "monolog/monolog:1.0-dev" \
         "monolog/monolog:^3.0@dev" "monolog/monolog@dev" "monolog/monolog:@DEV" "monolog/monolog:DEV-Main" \
         "monolog/monolog:dev-main as 3.0.0" "monolog/monolog:dev-main#abc123" "monolog/monolog:3.0#abc123" \
         "monolog/monolog:^2.0 || dev-main" "monolog/monolog:^2.0 || 3.x-dev" "monolog/monolog:^2.0@dev || ^3.0"; do
  cz "$HG_FIX/composer-bare-monolog.lock.json" 0
  run_add composer "$a"
  check "3 '$a': exit 3" 3 "$ADD_RC"
  _dx="NOT CHECKED — '$a' asks for a development branch; the scanner cannot match a branch to advisories; not covered"
  check "3 '$a': development-branch reason" "has \"\$_dx\" \"\$ADD_OUT\""
  check "3 '$a': stub not run" 0 "$(stub_calls composer)"
done

for a in "https://example.invalid/x.git" "./pkgs/x" "/abs/pkg" "x.zip"; do
  cz "" 0
  run_add composer "$a"
  check "3 '$a': not a registry package" "has \"'$a' is not a registry package (git, URL, file and alias installs are not covered)\" \"\$ADD_OUT\""
  check "3 '$a': stub not run" 0 "$(stub_calls composer)"
done
# a name that merely contains "dev-" is not a branch
cz "" 0
run_add composer 'acme/dev-tools:^1.0'
check "3 'dev-' in the name only: not refused as a branch" "! has 'development branch' \"\$ADD_OUT\" && [ \"\$(stub_calls composer)\" -ge 1 ]"

cz "" 0
run_add composer --dev
check "3 no package: usage, exit 2" 2 "$ADD_RC"
check "3 no package: stub not run" 0 "$(stub_calls composer)"

# hostile words: a blank plus *, an empty word, --, a line break
touch "$SB/work/zz-a.json" "$SB/work/zz-b.json"
snapshot_tree "$SB/work" "$SB/work.before2"
cz "" 0
run_add composer 'monolog/monolog *'
check "3 blank plus *: exit 3, not expanded" "[ \"\$ADD_RC\" = 3 ] && ! has 'zz-a' \"\$ADD_OUT\""
check "3 blank plus *: stub not run" 0 "$(stub_calls composer)"
run_add composer ''
check "3 empty word: exit 3" 3 "$ADD_RC"
check "3 empty word: not understood" "has \"'' is not understood by the check (composer)\" \"\$ADD_OUT\""
check "3 empty word: stub not run" 0 "$(stub_calls composer)"
run_add composer -- monolog/monolog
check "3 --: exit 3" 3 "$ADD_RC"
check "3 --: stub not run" 0 "$(stub_calls composer)"
run_add composer $'monolog/monolog\n--working-dir=/x'
check "3 line break: exit 3" 3 "$ADD_RC"
check "3 line break: reason" "has 'line break or another control character' \"\$ADD_OUT\""
check "3 line break: stub not run" 0 "$(stub_calls composer)"
assert_tree_unchanged "$SB/work" "$SB/work.before2"
rm -f "$SB/work/zz-a.json" "$SB/work/zz-b.json"

# an accepted word with blanks and a * reaches composer as one word, both calls
H="$SB/hostile"; mkdir -p "$H"; : > "$H/2.x"; : > "$H/3.y"; cd "$H" || exit 1
cz "$HG_FIX/composer-bare-monolog.lock.json" 0
stub_osv 0 "$SB/spec-monolog"
run_add composer 'monolog/monolog:2.* || 3.*'
check "3 constraint with blanks and *: exit 0" 0 "$ADD_RC"
check "3 constraint with blanks and *: one word in the resolution" "$(printf 'require\n--no-install\n--no-scripts\n--no-plugins\n--no-interaction\nmonolog/monolog:2.* || 3.*\n')" "$(cat "$STUBS/composer.argv.1")"
check "3 constraint with blanks and *: one word in the install" "$(printf 'require\nmonolog/monolog:2.* || 3.*\n')" "$(cat "$STUBS/composer.argv.2")"
cd "$SB/work" || exit 1; rm -rf "$H"

# literal safety switches are hiveguard's, never composer's
cz "$HG_FIX/composer-bare-monolog.lock.json" 0
stub_osv 0 "$SB/spec-monolog"
run_add composer --check-only monolog/monolog
check "3 --check-only: exit 0, no install" "[ \"\$ADD_RC\" = 0 ] && [ \"\$(stub_calls composer)\" = 1 ]"
check "3 --check-only not passed to composer" "! grep -q -e '--check-only' \"\$STUBS/composer.argv.1\""

# several packages
cz "$HG_FIX/composer-bare-monolog.lock.json" 0
stub_osv 0 "$SB/spec-monolog"
run_add composer monolog/monolog psr/log:^3.0
check "3 two packages: exit 0" 0 "$ADD_RC"
check "3 two packages: label" "has 'checking monolog/monolog, psr/log:^3.0 (composer)' \"\$ADD_OUT\""
check "3 two packages: both in the install" "$(printf 'require\nmonolog/monolog\npsr/log:^3.0\n')" "$(cat "$STUBS/composer.argv.2")"

# ============================================================================
# 4. resolution status checks
# ============================================================================
cz "" 0; touch "$STUBS/cz.nolock"
run_add composer monolog/monolog
check "4 exit 0, no lockfile: exit 3" 3 "$ADD_RC"
check "4 exit 0, no lockfile: reason" "has 'did not change a lockfile' \"\$ADD_OUT\""
check "4 exit 0, no lockfile: no install" 1 "$(stub_calls composer)"

cz "" 0; touch "$STUBS/cz.binary"
stub_osv 0 "$SB/spec-monolog"
run_add composer monolog/monolog
check "4 binary noise: exit 3" 3 "$ADD_RC"
check "4 binary noise: not clean" "! has 'checked and clean' \"\$ADD_OUT\""
check "4 binary noise: reason" "has 'composer wrote a lockfile the check cannot read' \"\$ADD_OUT\""

printf '{"packages":[],"packages-dev":[]}\n' > "$SB/fx/empty.lock.json"
cz "$SB/fx/empty.lock.json" 0
run_add composer monolog/monolog
check "4 lockfile without packages: exit 3" 3 "$ADD_RC"
check "4 lockfile without packages: reason" "has 'composer wrote a lockfile without packages' \"\$ADD_OUT\""

printf '{"packages":[{"name":"a/b"}]}\n' > "$SB/fx/noversion.lock.json"
cz "$SB/fx/noversion.lock.json" 0
run_add composer monolog/monolog
check "4 entry without a version: exit 3" 3 "$ADD_RC"

cz "" 3
run_add composer monolog/monolog
check "4 stub exits 3: exit 3" 3 "$ADD_RC"
check "4 stub exits 3: could not resolve (exit 3)" "has 'composer could not resolve the tree (exit 3)' \"\$ADD_OUT\""
check "4 stub exits 3: no install" 1 "$(stub_calls composer)"

cz "$HG_FIX/composer-bare-monolog.lock.json" 0
printf '5\n' > "$STUBS/cz.sleep"
HIVEGUARD_ADD_TIMEOUT=1 run_add composer monolog/monolog
check "4 time limit: exit 3" 3 "$ADD_RC"
check "4 time limit: reason" "has 'resolving took longer than 1s' \"\$ADD_OUT\""
check "4 time limit: the stub is gone afterwards" "! pgrep -f \"\$STUBS/composer\" >/dev/null 2>&1"
check "4 time limit: no install" "[ \"\$(stub_calls composer)\" -le 1 ] && [ ! -e \"\$STUBS/composer.env.2\" ]"
check "4 time limit without svn: no svn hint" "! has 'hid svn' \"\$ADD_OUT\""

# ============================================================================
# 5. message selection (D§5.7), one per rule
# ============================================================================
msg_case() {  # label exit stderr-file expected
  cz "" "$2" "" "$3"
  run_add composer monolog/monolog
  check "5 $1: exit 3" 3 "$ADD_RC"
  _mx="NOT CHECKED — composer could not resolve the tree (exit $2): $4"
  check "5 $1: reason" "has \"\$_mx\" \"\$ADD_OUT\""
  check "5 $1: usage line never the reason" "! has 'NOT CHECKED — composer could not resolve the tree (exit $2): require [' \"\$ADD_OUT\""
}
cat > "$SB/fx/m1.txt" <<'EOF'

  [InvalidArgumentException]
  Could not find a matching version of package nonexistent-vendor-zzz/nonexistent-pkg-zzz. Check the package spelling, your version constraint and that the package is available in a stability which matches your minimum-stability (stable).

require [--dev] [--dry-run] [--prefer-source] [--prefer-dist] [--prefer-install PREFER-INSTALL] [--] [<packages>...]
EOF
msg_case "rule 1 (no matching version)" 1 "$SB/fx/m1.txt" "Could not find a matching version of package nonexistent-vendor-zzz/nonexistent-pkg-zzz."
cat > "$SB/fx/m2.txt" <<'EOF'
./composer.json has been created
Running composer update monolog/monolog
Loading composer repositories with package information
Updating dependencies
Your requirements could not be resolved to an installable set of packages.

  Problem 1
    - Root composer.json requires monolog/monolog ^99, found monolog/monolog[1.0.0, ..., 3.13.0]
      but it does not match the constraint.

Installation failed, deleting ./composer.json.
EOF
msg_case "rule 2 (Problem 1, continuation joined)" 2 "$SB/fx/m2.txt" "Root composer.json requires monolog/monolog ^99, found monolog/monolog[1.0.0, ..., 3.13.0] but it does not match the constraint."
cat > "$SB/fx/m3.txt" <<'EOF'
Loading composer repositories with package information

  [Composer\Downloader\TransportException]
  curl error 6 while downloading https://repo.packagist.org/packages.json: Could not resolve host: repo.packagist.org

require [--dev] [--dry-run] [--] [<packages>...]
EOF
msg_case "rule 3 (curl error)" 100 "$SB/fx/m3.txt" "curl error 6 while downloading https://repo.packagist.org/packages.json: Could not resolve host: repo.packagist.org"
cat > "$SB/fx/m4.txt" <<'EOF'

In PathRepository.php line 163:

  The `url` supplied for the path (pkgs/*) repository does not exist


require [--dev] [--dry-run] [--] [<packages>...]

EOF
msg_case "rule 4 (In <File>.php line <N>:)" 1 "$SB/fx/m4.txt" 'The `url` supplied for the path (pkgs/*) repository does not exist'
cat > "$SB/fx/m5.txt" <<'EOF'
Something odd happened here
Plugins have been disabled.
Installation failed, deleting ./composer.json.
require [--dev] [--dry-run] [--] [<packages>...]

EOF
msg_case "rule 5 (last line, notices and usage skipped)" 1 "$SB/fx/m5.txt" "Something odd happened here"
printf 'require [--dev] [--dry-run] [--] [<packages>...]\n' > "$SB/fx/m6.txt"
cz "" 1 "" "$SB/fx/m6.txt"
run_add composer monolog/monolog
check "5 only the usage line: bare reason" "has 'NOT CHECKED — composer could not resolve the tree (exit 1)' \"\$ADD_OUT\" && ! has 'require [' \"\$ADD_OUT\""

# Composer's own advisory refusal (V9)
cat > "$SB/fx/v9.txt" <<'EOF'
./composer.json has been created
Running composer update guzzlehttp/guzzle
Loading composer repositories with package information
Updating dependencies
Your requirements could not be resolved to an installable set of packages.

  Problem 1
    - Root composer.json requires guzzlehttp/guzzle 6.5.0 (exact version match: 6.5.0 or 6.5.0.0), found
      guzzlehttp/guzzle[6.5.0] but these were not loaded, because they are affected by security advisories
      ("PKSA-cnw1-2ytm-cgr8", "PKSA-gcrk-3vtt-1r14", "PKSA-yfw5-9gnj-n2c7", "PKSA-zzzz-zzzz-zzzz"). Go to https://packagist.org/security-advisories/ to find advisory details.

Installation failed, deleting ./composer.json.
EOF
cz "" 2 "" "$SB/fx/v9.txt"
stub_osv 0 "$SB/spec-monolog"
rm -f "$STUBS/osv-scanner.argv"; run_add composer guzzlehttp/guzzle:6.5.0
check "5 advisory refusal: exit 3" 3 "$ADD_RC"
check "5 advisory refusal: reason" "has 'NOT CHECKED — Composer itself refuses guzzlehttp/guzzle: every version that matches has known security advisories (PKSA-cnw1-2ytm-cgr8, PKSA-gcrk-3vtt-1r14, PKSA-yfw5-9gnj-n2c7)' \"\$ADD_OUT\""
check "5 advisory refusal: hint" "has \"\$ADV_HINT\" \"\$ADD_OUT\""
check "5 advisory refusal: never findings" "! has 'findings' \"\$ADD_OUT\""
check "5 advisory refusal: scanner not run" "[ ! -e \"\$STUBS/osv-scanner.argv\" ]"
check "5 advisory refusal: no retry with a switch" 1 "$(stub_calls composer)"
check "5 advisory refusal: no blocking switch on the call" "! grep -q -i 'blocking' \"\$STUBS/composer.argv.1\""
rm -f "$STUBS/osv-scanner.argv"

# F5: advisories plus another requirement in the Problem text → the standard reason
ADV_LINE='    - Root composer.json requires guzzlehttp/guzzle 6.5.0, found guzzlehttp/guzzle[6.5.0] but these were not loaded, because they are affected by security advisories ("PKSA-cnw1-2ytm-cgr8").'
adv_mixed() {  # label file
  cz "" 2 "" "$2"
  run_add composer guzzlehttp/guzzle:6.5.0
  check "5 $1: exit 3" 3 "$ADD_RC"
  check "5 $1: standard reason" "has 'NOT CHECKED — composer could not resolve the tree (exit 2): ' \"\$ADD_OUT\""
  check "5 $1: not the advisory reason" "! has 'Composer itself refuses' \"\$ADD_OUT\" && ! has \"\$ADV_HINT\" \"\$ADD_OUT\""
}
printf '  Problem 1\n%s\n    - Root composer.json requires acme/other ^2, it is satisfiable by acme/other[2.0] from lock but acme/other 3.0 is required.\n' "$ADV_LINE" > "$SB/fx/v9-two-items.txt"
adv_mixed "advisories plus a second item" "$SB/fx/v9-two-items.txt"
printf '  Problem 1\n%s\n  Problem 2\n    - Root composer.json requires acme/other ^2, found acme/other[1.0] but it does not match the constraint.\n' "$ADV_LINE" > "$SB/fx/v9-two-problems.txt"
adv_mixed "advisories plus a second problem" "$SB/fx/v9-two-problems.txt"
printf '  Problem 1\n    - acme/app 1.0 requires php ^5.6 -> your php version does not satisfy that requirement; acme/app 1.0 requires guzzlehttp/guzzle 6.5.0, found guzzlehttp/guzzle[6.5.0] but these were not loaded, because they are affected by security advisories ("PKSA-cnw1-2ytm-cgr8").\n' > "$SB/fx/v9-two-requires.txt"
adv_mixed "advisories plus another requirement in the same item" "$SB/fx/v9-two-requires.txt"

# ============================================================================
# 6. findings: guzzle, --all-packages form (5 listed, 2 with findings)
# ============================================================================
cz "$HG_FIX/composer-guzzle-6.5.0.lock.json" 0
stub_osv 1 "$HG_FIX/composer-osv-guzzle-all.json"
rm -f "$STUBS/osv-scanner.argv"; run_add composer guzzlehttp/guzzle:6.5.0
check "6 guzzle: findings outcome" "has 'findings' \"\$ADD_OUT\""
check "6 guzzle: not clean" "! has 'checked and clean' \"\$ADD_OUT\""
check "6 guzzle: names guzzlehttp/guzzle" "has 'guzzlehttp/guzzle' \"\$ADD_OUT\""
check "6 guzzle: names guzzlehttp/psr7" "has 'guzzlehttp/psr7' \"\$ADD_OUT\""
check "6 guzzle: count is 5" "has 'tree checked: 5 packages (composer)' \"\$ADD_OUT\""

cz "$HG_FIX/composer-guzzle-6.5.0-dev.lock.json" 0
stub_osv 1 "$HG_FIX/composer-osv-guzzle-all.json"
run_add composer --dev guzzlehttp/guzzle:6.5.0
check "6 guzzle in packages-dev is counted" "has 'guzzlehttp/guzzle' \"\$ADD_OUT\" && ! has 'checked and clean' \"\$ADD_OUT\""

# the minimum: the original fixture lists only the 2 vulnerable packages of 5
cz "$HG_FIX/composer-guzzle-6.5.0.lock.json" 0
stub_osv 1 "$HG_FIX/osv-composer-guzzle.json"
run_add composer guzzlehttp/guzzle:6.5.0
check "6 minimum: 2 listed for 5 locked is not checked" 3 "$ADD_RC"
check "6 minimum: reason" "has 'the scanner read fewer packages than were resolved (2 of 5)' \"\$ADD_OUT\""
# distinct name@version: the same package in packages and packages-dev counts once
jq '."packages-dev" = [.packages[0]]' "$HG_FIX/composer-guzzle-6.5.0.lock.json" > "$SB/fx/guzzle-dup.lock.json"
cz "$SB/fx/guzzle-dup.lock.json" 0
stub_osv 1 "$HG_FIX/composer-osv-guzzle-all.json"
run_add composer guzzlehttp/guzzle:6.5.0
check "6 minimum: a package in both lists counts once" "has 'tree checked: 5 packages (composer)' \"\$ADD_OUT\""

# the lockfile check (F2, F3): every entry a zip/tar archive from a known host
lock_case() {  # label jq-filter expect(stop|run) [needle]
  jq "$2" "$HG_FIX/composer-bare-monolog.lock.json" > "$SB/fx/lc.lock.json" || { echo "FAIL jq in lock_case $1"; return; }
  cz "$SB/fx/lc.lock.json" 0
  stub_osv 0 "$SB/spec-monolog"
  run_add composer monolog/monolog
  if [ "$3" = stop ]; then
    check "6 lock $1: exit 3" 3 "$ADD_RC"
    _lx="NOT CHECKED — $4"
    check "6 lock $1: reason" "has \"\$_lx\" \"\$ADD_OUT\""
    check "6 lock $1: no install" 1 "$(stub_calls composer)"
  else
    check "6 lock $1: the check runs" "[ \"\$ADD_RC\" = 0 ] && has 'checked and clean' \"\$ADD_OUT\""
  fi
}
LDEV='the scanner cannot match a branch to advisories; not covered'
lock_case "dev- version" '.packages[1].version = "dev-main"' stop "composer resolved psr/log to the development version dev-main; $LDEV"
lock_case "-dev version" '.packages[1].version = "3.x-dev"' stop "composer resolved psr/log to the development version 3.x-dev; $LDEV"
lock_case "dev version in packages-dev" '."packages-dev" = [.packages[1] | .version = "dev-feature"] | .packages = [.packages[0]]' stop "composer resolved psr/log to the development version dev-feature"
lock_case "source only" 'del(.packages[1].dist)' stop "psr/log has no downloadable archive in the lockfile (a source checkout or no dist); the scanner checks registry packages only; not covered"
lock_case "dist null" '.packages[1].dist = null' stop "psr/log has no downloadable archive in the lockfile"
lock_case "path dist" '.packages[1].dist = {"type":"path","url":"../log"}' stop "psr/log is locked to a 'path' dist; the scanner checks registry packages only; not covered"
lock_case "unknown host" '.packages[1].dist.url = "https://evil.example.invalid/log.zip"' stop "psr/log is downloaded from evil.example.invalid, neither a Packagist download host nor a composer repository this project declares; not covered"
lock_case "userinfo before the host" '.packages[1].dist.url = "https://api.github.com@evil.example.invalid/log.zip"' stop "psr/log is downloaded from evil.example.invalid"
lock_case "no url" 'del(.packages[1].dist.url)' stop "psr/log is downloaded from (no host)"
lock_case "tar dist" '.packages[1].dist.type = "tar"' run
lock_case "host in capitals" '.packages[1].dist.url = "https://API.GitHub.com/repos/php-fig/log/zipball/x"' run
lock_case "gitlab host" '.packages[1].dist.url = "https://gitlab.com/api/v4/projects/1/repository/archive.zip"' run
# a metapackage has no archive and installs no code: not stopped, not in the minimum
lock_case "metapackage" '.packages += [{"name":"acme/meta","version":"1.0.0","type":"metapackage"}]' run
lock_case "metapackage on a dev version" '.packages += [{"name":"acme/meta","version":"dev-main","type":"metapackage"}]' stop "composer resolved acme/meta to the development version dev-main"

# ============================================================================
# 7. inside a project: copy, baseline, no lockfile, nochange, stops
# ============================================================================
P="$SB/work/proj"
cd "$SB/work" && newproj "$P" "$HG_FIX/composer-project-before.lock.json" && cd "$P"
mkdir -p "$P/vendor/x"; printf '<?php\n' > "$P/vendor/autoload.php"
printf '{"http-basic":{"x":{"username":"u","password":"p"}}}\n' > "$P/auth.json"
snapshot_tree "$P" "$SB/proj.before"
cd "$P" || exit 1
cz "$HG_FIX/composer-project-after.lock.json" 0
stub_osv 1 "$SB/spec-after"
run_add composer monolog/monolog
check "7 baseline: old finding only → clean" "has 'checked and clean' \"\$ADD_OUT\""
check "7 baseline: exit 0" 0 "$ADD_RC"
check "7 baseline: dim line for the old finding" "has 'already in your project and unchanged by this add: 1 packages' \"\$ADD_OUT\""
check "7 copy where line" "has \"\$W_COPY\" \"\$ADD_OUT\" && has \"\$NOT_TOUCHED\" \"\$ADD_OUT\""
check "7 where line names the folder with ~" "has '(~' \"\$ADD_OUT\" || has \"(\$P)\" \"\$ADD_OUT\""
check "7 where line: the install runs the project's scripts and allowed plugins" "has \"— your project was not touched; \$W_RUNS\" \"\$ADD_OUT\""
check "7 copy: resolves-again note" "has \"\$N_AGAIN\" \"\$ADD_OUT\""
check "7 resolution cwd is the copy, not the project" "grep -q -E '^$SB/tmp/hiveguard-add\.[^/]+/composer/proj\$' \"\$STUBS/composer.cwd.1\""
check "7 scanner given the new lock and the baseline" 2 "$(grep -c '^-L$' "$STUBS/osv-scanner.argv")"
check "7 install runs in the project" "$P" "$(cat "$STUBS/composer.cwd")"
# the copy: what the stub saw — vendor/ and auth.json were not copied
cz "$HG_FIX/composer-project-after.lock.json" 0
stub_script composer <<'EOF'
for _a in "$@"; do [ "$_a" = "--no-install" ] && { ls -A > "$_d/cz.ls"; cp "$_d/cz.lock" composer.lock; exit 0; }; done
exit 0
EOF
stub_osv 1 "$SB/spec-after"
run_add composer monolog/monolog
check "7 the copy holds composer.json and composer.lock only" "$(printf 'composer.json\ncomposer.lock\n')" "$(cat "$STUBS/cz.ls")"
assert_tree_unchanged "$P" "$SB/proj.before"

cz "$HG_FIX/composer-project-after.lock.json" 0
stub_osv 1 "$SB/spec-after-newbad"
run_add composer monolog/monolog
check "7 new package with a critical finding: exit 1" 1 "$ADD_RC"
check "7 new package: findings name monolog" "has 'monolog/monolog' \"\$ADD_OUT\" && has 'findings' \"\$ADD_OUT\""
check "7 new package: install not run" 1 "$(stub_calls composer)"

cz "$HG_FIX/composer-project-after.lock.json" 0
stub_osv 1 "$SB/spec-after"
run_add composer psr/log
check "7 named package already present with a finding → counted" "has 'findings' \"\$ADD_OUT\" && ! has 'checked and clean' \"\$ADD_OUT\""

# NOCHANGE: the stub writes nothing in a project with a lockfile
cz "" 0; touch "$STUBS/cz.nolock"
spec "$SB/spec-before" <<'EOF'
1 psr/log 1.1.4
2 psr/log 1.1.4
EOF
stub_osv 0 "$SB/spec-before"
run_add composer psr/log
check "7 nochange: exit 0" 0 "$ADD_RC"
check "7 nochange: the note" "has 'this add changes nothing: psr/log already in composer.lock; checked as the lockfile has it' \"\$ADD_OUT\""
check "7 nochange: the resolves-again note too" "has \"\$N_AGAIN\" \"\$ADD_OUT\""

# a manifest-only change: the helper's reason
cz "" 0; touch "$STUBS/cz.nolock"
stub_script composer <<'EOF'
for _a in "$@"; do [ "$_a" = "--no-install" ] && { printf '{"require":{"psr/log":"^1.1","a/b":"^1"}}\n' > composer.json; exit 0; }; done
exit 0
EOF
run_add composer a/b
check "7 manifest changed, no lockfile: exit 3" 3 "$ADD_RC"
check "7 manifest changed, no lockfile: helper reason" "has 'composer changed composer.json and wrote no lockfile' \"\$ADD_OUT\""
assert_tree_unchanged "$P" "$SB/proj.before"

# no lockfile in the project → every package counts
cd "$SB/work" && newproj "$P" "" && cd "$P"
cz "$HG_FIX/composer-project-after.lock.json" 0
spec "$SB/spec-after-1" <<'EOF'
1 monolog/monolog 2.11.1
1 psr/log 1.1.4
EOF
stub_osv 0 "$SB/spec-after-1"
run_add composer monolog/monolog
check "7 no lockfile: exit 0" 0 "$ADD_RC"
check "7 no lockfile: the 'no lockfile' line" "has 'this project has no composer.lock: every package in the tree counts' \"\$ADD_OUT\""
check "7 no lockfile: one -L only" 1 "$(grep -c '^-L$' "$STUBS/osv-scanner.argv")"

# a lockfile listing no package → no baseline (helper rule)
cd "$SB/work" && newproj "$P" "$SB/fx/empty.lock.json" && cd "$P"
cz "$HG_FIX/composer-project-after.lock.json" 0
stub_osv 0 "$SB/spec-after-1"
run_add composer monolog/monolog
check "7 empty old lockfile: no baseline, one -L" 1 "$(grep -c '^-L$' "$STUBS/osv-scanner.argv")"
check "7 empty old lockfile: 'no lockfile' line" "has 'this project has no composer.lock' \"\$ADD_OUT\""

# a prepare stop: path repository
cd "$SB/work" && newproj "$P" "$HG_FIX/composer-project-before.lock.json" && cd "$P"
printf '{"require":{"psr/log":"^1.1"},"repositories":[{"type":"path","url":"pkgs/*"}]}\n' > "$P/composer.json"
cz "$HG_FIX/composer-project-after.lock.json" 0
run_add composer monolog/monolog
check "7 path repository: exit 3" 3 "$ADD_RC"
check "7 path repository: helper reason" "has 'this project takes packages from a local folder (pkgs/*)' \"\$ADD_OUT\""
check "7 path repository: stub not run" 0 "$(stub_calls composer)"

cd "$SB/work" && newproj "$P" "$HG_FIX/composer-project-before.lock.json" && cd "$P"
printf '{"require":{"psr/log":"^1.1"},"config":{"lock":false}}\n' > "$P/composer.json"
cz "$HG_FIX/composer-project-after.lock.json" 0
run_add composer monolog/monolog
check "7 config.lock false: exit 3, stub not run" "[ \"\$ADD_RC\" = 3 ] && [ \"\$(stub_calls composer)\" = 0 ]"

# content stops of the resolver (F1 plugins, F2 repositories): before Composer runs
pcase() {  # label composer.json expect(stop|run) [needle]
  cd "$SB/work" && newproj "$P" "" && cd "$P"
  printf '%s\n' "$2" > "$P/composer.json"
  cz "$HG_FIX/composer-project-after.lock.json" 0
  stub_osv 0 "$SB/spec-after-1"
  run_add composer monolog/monolog
  if [ "$3" = stop ]; then
    check "7 $1: exit 3" 3 "$ADD_RC"
    _px="NOT CHECKED — $4"
    check "7 $1: reason" "has \"\$_px\" \"\$ADD_OUT\""
    check "7 $1: stub not run" 0 "$(stub_calls composer)"
  else
    check "7 $1: the check runs" "[ \"\$ADD_RC\" = 0 ] && has 'checked and clean' \"\$ADD_OUT\""
  fi
}
FLEX="this project pins Symfony versions through the Flex plugin (extra.symfony.require); the check runs without plugins and would resolve another tree; not covered"
pcase "extra.symfony.require" '{"require":{"psr/log":"^1.1"},"extra":{"symfony":{"require":"6.4.*"}}}' stop "$FLEX"
pcase "flex allowed with extra.symfony.require" '{"config":{"allow-plugins":{"symfony/flex":true}},"extra":{"symfony":{"require":"6.4.*","allow-contrib":false}}}' stop "$FLEX"
pcase "extra.symfony without require" '{"config":{"allow-plugins":{"symfony/flex":true}},"extra":{"symfony":{"allow-contrib":false}}}' run
pcase "extra.merge-plugin" '{"extra":{"merge-plugin":{"include":["modules/*/composer.json"]}}}' stop "this project merges other composer.json files through the merge plugin (extra.merge-plugin); the check runs without plugins and would resolve another tree; not covered"
pcase "extra not an object" '{"extra":"x"}' run
pcase "allowed plugin" '{"config":{"allow-plugins":{"composer/installers":true,"acme/plug":true}}}' stop "plugin 'acme/plug' is allowed in this project; the check runs without plugins and cannot tell whether it changes what is installed"
pcase "allowed plugin pattern" '{"config":{"allow-plugins":{"symfony/*":true}}}' stop "plugin 'symfony/*' is allowed in this project"
pcase "allow-plugins true" '{"config":{"allow-plugins":true}}' stop "plugin '*' is allowed in this project"
pcase "allow-plugins entry not false" '{"config":{"allow-plugins":{"acme/plug":"yes"}}}' stop "plugin 'acme/plug' is allowed in this project"
pcase "inert plugins only, others false" '{"config":{"allow-plugins":{"composer/installers":true,"phpstan/extension-installer":true,"dealerdirect/phpcodesniffer-composer-installer":true,"composer/package-versions-deprecated":true,"ergebnis/composer-normalize":true,"bamarni/composer-bin-plugin":true,"pestphp/pest-plugin":true,"infection/extension-installer":true,"symfony/runtime":true,"symfony/flex":true,"acme/plug":false}}}' run
pcase "allow-plugins false" '{"config":{"allow-plugins":false}}' run
# bamarni/composer-bin-plugin is inert only without extra.bamarni-bin (it forwards commands)
pcase "bin plugin with extra.bamarni-bin" '{"config":{"allow-plugins":{"bamarni/composer-bin-plugin":true}},"extra":{"bamarni-bin":{"forward-command":true}}}' stop "plugin 'bamarni/composer-bin-plugin' is allowed in this project; the check runs without plugins and cannot tell whether it changes what is installed"
pcase "bin plugin with an empty extra.bamarni-bin" '{"config":{"allow-plugins":{"bamarni/composer-bin-plugin":true}},"extra":{"bamarni-bin":{}}}' stop "plugin 'bamarni/composer-bin-plugin' is allowed in this project"
pcase "bin plugin without extra.bamarni-bin" '{"config":{"allow-plugins":{"bamarni/composer-bin-plugin":true}},"extra":{"other":{"x":1}}}' run
pcase "extra.bamarni-bin, plugin not allowed" '{"config":{"allow-plugins":{"bamarni/composer-bin-plugin":false}},"extra":{"bamarni-bin":{"forward-command":true}}}' run
REPOX="repository; the scanner checks registry names only; not covered"
pcase "vcs repository" '{"repositories":[{"type":"vcs","url":"https://github.com/acme/x"}]}' stop "this project takes packages from a 'vcs' $REPOX"
pcase "git repository, capitals" '{"repositories":[{"type":"Git","url":"https://example.invalid/x.git"}]}' stop "this project takes packages from a 'git' $REPOX"
pcase "package repository, object form" '{"repositories":{"x":{"type":"package","package":{"name":"a/b","version":"1.0"}}}}' stop "this project takes packages from a 'package' $REPOX"
pcase "repository without a type" '{"repositories":[{"url":"https://example.invalid"}]}' stop "this project takes packages from a '(no type)' $REPOX"
pcase "repository not an object" '{"repositories":["https://example.invalid"]}' stop "this project takes packages from a '(no type)' $REPOX"
pcase "second entry vcs" '{"repositories":[{"type":"composer","url":"https://repo.example.invalid"},{"type":"vcs","url":"x"}]}' stop "this project takes packages from a 'vcs' $REPOX"
pcase "packagist.org false, object form" '{"repositories":{"packagist.org":false}}' run
pcase "packagist.org false, array form" '{"repositories":[{"packagist.org":false}]}' run
pcase "composer repository" '{"repositories":[{"type":"composer","url":"https://repo.example.invalid"}]}' run
# a dist from a composer repository the project declares is accepted; elsewhere not
jq '.packages[0].dist.url = "https://repo.example.invalid/dists/monolog.zip"' "$HG_FIX/composer-project-after.lock.json" > "$SB/fx/repo-dist.lock.json"
cd "$SB/work" && newproj "$P" "" && cd "$P"
printf '%s\n' '{"repositories":[{"type":"composer","url":"https://Repo.Example.Invalid/"}],"require":{"psr/log":"^1.1"}}' > "$P/composer.json"
cz "$SB/fx/repo-dist.lock.json" 0
stub_osv 0 "$SB/spec-after-1"
run_add composer monolog/monolog
check "7 dist from the declared composer repository: the check runs" "[ \"\$ADD_RC\" = 0 ] && has 'checked and clean' \"\$ADD_OUT\""
cd "$SB/work" && newproj "$P" "" && cd "$P"
cz "$SB/fx/repo-dist.lock.json" 0
stub_osv 0 "$SB/spec-after-1"
run_add composer monolog/monolog
check "7 the same dist without that repository: stops" "has 'monolog/monolog is downloaded from repo.example.invalid' \"\$ADD_OUT\" && [ \"\$ADD_RC\" = 3 ]"

# composer.json only above the current folder: Composer uses the current folder only
cd "$SB/work" && newproj "$P" "$HG_FIX/composer-project-before.lock.json" && cd "$P"
mkdir -p "$P/sub"; cd "$P/sub" || exit 1
cz "$HG_FIX/composer-bare-monolog.lock.json" 0
stub_osv 0 "$SB/spec-monolog"
run_add composer monolog/monolog
check "7 subfolder of a project: empty-project where line" "has \"\$W_EMPTY\" \"\$ADD_OUT\""
cd "$SB/work" || exit 1
rm -rf "$P"

# ============================================================================
# 8. global Composer configuration (each alone)
# ============================================================================
gcase() {  # label file content expect(stop|run) [needle]
  rm -rf "$HOME/.composer" "$HOME/.config" "$SB/ch" "$SB/xdg"
  mkdir -p "$(dirname "$2")"; printf '%s\n' "$3" > "$2"
  cz "$HG_FIX/composer-bare-monolog.lock.json" 0
  stub_osv 0 "$SB/spec-monolog"
  run_add composer monolog/monolog
  if [ "$4" = stop ]; then
    check "8 $1: exit 3" 3 "$ADD_RC"
    _gn="$5"
    check "8 $1: reason" "has \"\$_gn\" \"\$ADD_OUT\""
    check "8 $1: stub not run" 0 "$(stub_calls composer)"
  else
    check "8 $1: the check runs" "[ \"\$ADD_RC\" = 0 ] && has 'checked and clean' \"\$ADD_OUT\""
  fi
}
REPO='{"repositories":[{"type":"composer","url":"https://repo.example.invalid"}]}'
BADK='{"config":{"secure-http":false}}'
GOOD='{"config":{"process-timeout":600,"github-oauth":{"github.com":"x"},"sort-packages":true}}'
gcase "~/.composer repositories" "$HOME/.composer/config.json" "$REPO" stop "your global Composer configuration adds package repositories (~/.composer/config.json); the check runs with an empty Composer home and would not see them"
gcase "~/.config/composer repositories" "$HOME/.config/composer/config.json" "$REPO" stop "adds package repositories (~/.config/composer/config.json)"
export XDG_CONFIG_HOME="$SB/xdg"
gcase "XDG repositories" "$SB/xdg/composer/config.json" "$REPO" stop "adds package repositories ($SB/xdg/composer/config.json)"
gcase "XDG non-harmless key" "$SB/xdg/composer/config.json" "$BADK" stop "your global Composer configuration sets 'secure-http' ($SB/xdg/composer/config.json), which may change what gets installed; the check runs with an empty Composer home"
unset XDG_CONFIG_HOME
gcase "~/.composer non-harmless key" "$HOME/.composer/config.json" "$BADK" stop "sets 'secure-http' (~/.composer/config.json)"
gcase "~/.config/composer non-harmless key" "$HOME/.config/composer/config.json" '{"config":{"preferred-install":"source"}}' stop "sets 'preferred-install'"
gcase "~/.composer harmless keys only" "$HOME/.composer/config.json" "$GOOD" run
gcase "~/.config/composer harmless keys only" "$HOME/.config/composer/config.json" "$GOOD" run
gcase "~/.composer not JSON" "$HOME/.composer/config.json" '{not json' stop "your global Composer configuration (~/.composer/config.json) could not be read"
gcase "~/.composer not an object" "$HOME/.composer/config.json" '[1]' stop "could not be read"
export COMPOSER_HOME="$SB/ch"
gcase "COMPOSER_HOME repositories" "$SB/ch/config.json" "$REPO" stop "adds package repositories ($SB/ch/config.json)"
gcase "COMPOSER_HOME non-harmless key" "$SB/ch/config.json" "$BADK" stop "sets 'secure-http' ($SB/ch/config.json)"
# with COMPOSER_HOME set, the other two files are not read
rm -rf "$SB/ch"; mkdir -p "$HOME/.composer"; printf '%s\n' "$REPO" > "$HOME/.composer/config.json"
cz "$HG_FIX/composer-bare-monolog.lock.json" 0
stub_osv 0 "$SB/spec-monolog"
run_add composer monolog/monolog
check "8 COMPOSER_HOME set: ~/.composer not read" 0 "$ADD_RC"
check "8 COMPOSER_HOME set: the check still uses its own home" "grep -q -E '^COMPOSER_HOME=$SB/tmp/hiveguard-add' \"\$STUBS/composer.env.1\""
check "8 COMPOSER_HOME set: the install keeps the user's" "grep -q -x \"COMPOSER_HOME=\$SB/ch\" \"\$STUBS/composer.env.2\""
unset COMPOSER_HOME
rm -rf "$HOME/.composer" "$HOME/.config" "$SB/ch" "$SB/xdg"

# global packages and plugins in the Composer home (the check runs without plugins)
GNOLIST="requires global packages, but the list of installed ones (vendor/composer/installed.json) is missing; the check cannot tell whether one is a Composer plugin, which the check runs without; not covered"
gcase2() {  # label home composer.json installed.json expect(stop|run) [needle]
  rm -rf "$HOME/.composer" "$HOME/.config" "$SB/ch" "$SB/xdg"
  mkdir -p "$2/vendor/composer"
  printf '%s\n' "$3" > "$2/composer.json"
  printf '%s\n' "$4" > "$2/vendor/composer/installed.json"
  cz "$HG_FIX/composer-bare-monolog.lock.json" 0
  stub_osv 0 "$SB/spec-monolog"
  run_add composer monolog/monolog
  if [ "$5" = stop ]; then
    check "8 $1: exit 3" 3 "$ADD_RC"
    _gn="$6"
    check "8 $1: reason" "has \"\$_gn\" \"\$ADD_OUT\""
    check "8 $1: stub not run" 0 "$(stub_calls composer)"
  else
    check "8 $1: the check runs" "[ \"\$ADD_RC\" = 0 ] && has 'checked and clean' \"\$ADD_OUT\""
  fi
}
GREQ='{"require":{"acme/tool":"^1.0"}}'
IPLUG='{"packages":[{"name":"acme/lib","type":"library"},{"name":"acme/plug","type":"composer-plugin"}],"dev":true,"dev-package-names":[]}'
ILIB='{"packages":[{"name":"acme/lib","type":"library"},{"name":"acme/meta","type":"metapackage"}],"dev":true}'
# D§16.3 (b): a required global package stops only when the list of installed
# ones names a plugin, or when that list is missing or may lie elsewhere.
gcase "~/.composer composer.json require, no installed list" "$HOME/.composer/composer.json" "$GREQ" stop "~/.composer/composer.json $GNOLIST"
gcase "~/.config/composer composer.json allow-plugins, nothing required" "$HOME/.config/composer/composer.json" '{"require":{},"config":{"allow-plugins":{"acme/plug":true}}}' run
gcase "~/.composer composer.json allow-plugins false" "$HOME/.composer/composer.json" '{"config":{"allow-plugins":false}}' run
gcase "~/.composer composer.json require-dev, no installed list" "$HOME/.composer/composer.json" '{"require-dev":{"acme/tool":"^1.0"}}' stop "~/.composer/composer.json $GNOLIST"
gcase "~/.composer composer.json config not an object" "$HOME/.composer/composer.json" '{"require":{"acme/tool":"^1.0"},"config":[1]}' stop "your global Composer configuration (~/.composer/composer.json) could not be read"
gcase2 "~/.composer require + libraries installed" "$HOME/.composer" "$GREQ" "$ILIB" run
gcase2 "~/.composer require-dev + libraries installed" "$HOME/.composer" '{"require-dev":{"acme/tool":"^1.0"}}' "$ILIB" run
gcase2 "~/.config/composer require + allow-plugins + libraries installed" "$HOME/.config/composer" '{"require":{"acme/tool":"^1.0"},"config":{"allow-plugins":{"acme/plug":true}}}' "$ILIB" run
gcase2 "~/.composer require + a plugin installed" "$HOME/.composer" "$GREQ" "$IPLUG" stop "~/.composer/vendor/composer/installed.json installs the global Composer plugin 'acme/plug', which the check runs without; not covered"
gcase2 "~/.composer require + plugin type in capitals" "$HOME/.composer" "$GREQ" '{"packages":[{"name":"acme/plug","type":"Composer-Plugin"}]}' stop "installs the global Composer plugin 'acme/plug'"
gcase2 "~/.composer require + installed list unreadable" "$HOME/.composer" "$GREQ" '{not json' stop "your global Composer configuration (~/.composer/vendor/composer/installed.json) could not be read"
gcase2 "~/.composer require + installed entry not an object" "$HOME/.composer" "$GREQ" '{"packages":["acme/plug"]}' stop "your global Composer configuration (~/.composer/vendor/composer/installed.json) could not be read"
gcase2 "~/.composer require + own vendor-dir" "$HOME/.composer" '{"require":{"acme/tool":"^1.0"},"config":{"vendor-dir":"lib"}}' "$ILIB" stop "~/.composer/composer.json requires global packages and sets its own vendor-dir; the check reads which of them are Composer plugins only from vendor/composer/installed.json; not covered"
export COMPOSER_VENDOR_DIR="$SB/elsewhere"
gcase2 "~/.composer require + COMPOSER_VENDOR_DIR" "$HOME/.composer" "$GREQ" "$ILIB" stop "~/.composer/composer.json requires global packages and COMPOSER_VENDOR_DIR is set; the check reads which of them are Composer plugins only from vendor/composer/installed.json; not covered"
gcase "COMPOSER_VENDOR_DIR, nothing required" "$HOME/.composer/composer.json" '{"require":{}}' run
unset COMPOSER_VENDOR_DIR
gcase "~/.composer composer.json empty require" "$HOME/.composer/composer.json" '{"require":{},"config":{"sort-packages":true}}' run
gcase "~/.composer composer.json empty object" "$HOME/.composer/composer.json" '{}' run
gcase "~/.composer composer.json not JSON" "$HOME/.composer/composer.json" '{not json' stop "your global Composer configuration (~/.composer/composer.json) could not be read"
gcase "~/.composer composer.json not an object" "$HOME/.composer/composer.json" '[1]' stop "your global Composer configuration (~/.composer/composer.json) could not be read"
gcase "~/.composer composer.json require not an object" "$HOME/.composer/composer.json" '{"require":"acme/tool"}' stop "your global Composer configuration (~/.composer/composer.json) could not be read"
gcase "~/.composer installed plugin" "$HOME/.composer/vendor/composer/installed.json" "$IPLUG" stop "~/.composer/vendor/composer/installed.json installs the global Composer plugin 'acme/plug', which the check runs without; not covered"
gcase "~/.config/composer installed plugin, Composer 1 list" "$HOME/.config/composer/vendor/composer/installed.json" '[{"name":"acme/plug","type":"composer-plugin"}]' stop "~/.config/composer/vendor/composer/installed.json installs the global Composer plugin 'acme/plug'"
gcase "~/.composer installed libraries only" "$HOME/.composer/vendor/composer/installed.json" "$ILIB" run
gcase "~/.composer installed empty" "$HOME/.composer/vendor/composer/installed.json" '{"packages":[],"dev":true}' run
gcase "~/.composer installed not JSON" "$HOME/.composer/vendor/composer/installed.json" '{not json' stop "your global Composer configuration (~/.composer/vendor/composer/installed.json) could not be read"
gcase "~/.composer installed packages not a list" "$HOME/.composer/vendor/composer/installed.json" '{"packages":"x"}' stop "your global Composer configuration (~/.composer/vendor/composer/installed.json) could not be read"
export XDG_CONFIG_HOME="$SB/xdg"
gcase "XDG composer.json require, no installed list" "$SB/xdg/composer/composer.json" "$GREQ" stop "$SB/xdg/composer/composer.json $GNOLIST"
gcase2 "XDG require + libraries installed" "$SB/xdg/composer" "$GREQ" "$ILIB" run
gcase "XDG installed plugin" "$SB/xdg/composer/vendor/composer/installed.json" "$IPLUG" stop "$SB/xdg/composer/vendor/composer/installed.json installs the global Composer plugin 'acme/plug'"
unset XDG_CONFIG_HOME
export COMPOSER_HOME="$SB/ch"
gcase "COMPOSER_HOME composer.json require, no installed list" "$SB/ch/composer.json" "$GREQ" stop "$SB/ch/composer.json $GNOLIST"
gcase2 "COMPOSER_HOME require + libraries installed" "$SB/ch" "$GREQ" "$ILIB" run
gcase2 "COMPOSER_HOME require + a plugin installed" "$SB/ch" "$GREQ" "$IPLUG" stop "$SB/ch/vendor/composer/installed.json installs the global Composer plugin 'acme/plug'"
gcase "COMPOSER_HOME installed plugin" "$SB/ch/vendor/composer/installed.json" "$IPLUG" stop "$SB/ch/vendor/composer/installed.json installs the global Composer plugin 'acme/plug'"
gcase "COMPOSER_HOME composer.json empty require" "$SB/ch/composer.json" '{"require":{}}' run
# a folder where the file should be: could not be read
rm -rf "$SB/ch"; mkdir -p "$SB/ch/composer.json"
cz "$HG_FIX/composer-bare-monolog.lock.json" 0
stub_osv 0 "$SB/spec-monolog"
run_add composer monolog/monolog
check "8 COMPOSER_HOME composer.json a folder: exit 3" 3 "$ADD_RC"
check "8 COMPOSER_HOME composer.json a folder: reason" "has \"your global Composer configuration (\$SB/ch/composer.json) could not be read\" \"\$ADD_OUT\""
# with COMPOSER_HOME set, the default homes are not read
rm -rf "$SB/ch"; mkdir -p "$HOME/.composer/vendor/composer"
printf '%s\n' "$GREQ" > "$HOME/.composer/composer.json"
printf '%s\n' "$IPLUG" > "$HOME/.composer/vendor/composer/installed.json"
cz "$HG_FIX/composer-bare-monolog.lock.json" 0
stub_osv 0 "$SB/spec-monolog"
run_add composer monolog/monolog
check "8 COMPOSER_HOME set: ~/.composer packages not read" 0 "$ADD_RC"
unset COMPOSER_HOME
rm -rf "$HOME/.composer" "$HOME/.config" "$SB/ch" "$SB/xdg"

# ============================================================================
# 9. svn (D§5.7, P9 C2)
# ============================================================================
stub_tool svn 0
svn_run() {  # stub-lock exit [stderr]
  cz "$1" "$2" "" "${3:-}"
  stub_osv 0 "$SB/spec-monolog"
  run_add composer monolog/monolog
}
svnpath() { grep '^PATH=' "$STUBS/composer.env.1" | sed 's/^PATH=//'; }

rm -rf "$HOME/.subversion"
svn_run "$HG_FIX/composer-bare-monolog.lock.json" 0
check "9 absent + svn: exit 0" 0 "$ADD_RC"
check "9 absent + svn: nosvn first in PATH" "case \"\$(svnpath)\" in $SB/tmp/hiveguard-add.*/composer/nosvn:*) true ;; *) false ;; esac"
check "9 absent + svn: the svn stub never ran" "[ ! -e \"\$STUBS/svn.argv\" ]"
check "9 absent + svn: install PATH has no nosvn" "! grep '^PATH=' \"\$STUBS/composer.env.2\" | grep -q nosvn"
check "9 absent + svn: ~/.subversion still absent" "[ ! -e \"\$HOME/.subversion\" ]"

mkdir -p "$HOME/.subversion"; : > "$HOME/.subversion/config"; : > "$HOME/.subversion/servers"
svn_run "$HG_FIX/composer-bare-monolog.lock.json" 0
check "9 config+servers only: hidden" "svnpath | grep -q nosvn"

: > "$HOME/.subversion/README.txt"; mkdir -p "$HOME/.subversion/auth"
svn_run "$HG_FIX/composer-bare-monolog.lock.json" 0
check "9 complete: not hidden" "! svnpath | grep -q nosvn"
check "9 complete: exit 0" 0 "$ADD_RC"
for n in README.txt config servers auth; do
  rm -rf "$HOME/.subversion"; mkdir -p "$HOME/.subversion/auth"
  : > "$HOME/.subversion/README.txt"; : > "$HOME/.subversion/config"; : > "$HOME/.subversion/servers"
  rm -rf "${HOME:?}/.subversion/$n"
  svn_run "$HG_FIX/composer-bare-monolog.lock.json" 0
  check "9 complete but $n missing: hidden" "svnpath | grep -q nosvn"
done
rm -rf "$HOME/.subversion"; mkdir -p "$HOME/.subversion/README.txt" "$HOME/.subversion/auth"
: > "$HOME/.subversion/config"; : > "$HOME/.subversion/servers"
svn_run "$HG_FIX/composer-bare-monolog.lock.json" 0
check "9 README.txt a folder: incomplete, hidden" "svnpath | grep -q nosvn"
rm -rf "$HOME/.subversion"; mkdir -p "$HOME/.subversion"
: > "$HOME/.subversion/README.txt"; : > "$HOME/.subversion/config"; : > "$HOME/.subversion/servers"; : > "$HOME/.subversion/auth"
svn_run "$HG_FIX/composer-bare-monolog.lock.json" 0
check "9 auth a file: incomplete, hidden" "svnpath | grep -q nosvn"

rm -rf "$HOME/.subversion"
cz "$HG_FIX/composer-bare-monolog.lock.json" 0; printf 'mkdir\n' > "$STUBS/cz.svn"
stub_osv 0 "$SB/spec-monolog"
run_add composer monolog/monolog
check "9 the run created ~/.subversion: exit 3" 3 "$ADD_RC"
check "9 the run created ~/.subversion: reason" "has 'internal: the check created ~/.subversion' \"\$ADD_OUT\""
check "9 created: no install" 1 "$(stub_calls composer)"

rm -rf "$HOME/.subversion"; mkdir -p "$HOME/.subversion"; : > "$HOME/.subversion/config"; : > "$HOME/.subversion/servers"
cz "$HG_FIX/composer-bare-monolog.lock.json" 0; printf 'readme\n' > "$STUBS/cz.svn"
stub_osv 0 "$SB/spec-monolog"
run_add composer monolog/monolog
check "9 the run wrote README.txt: exit 3" 3 "$ADD_RC"
check "9 wrote into: reason" "has 'internal: the check wrote into ~/.subversion' \"\$ADD_OUT\""

rm -rf "$HOME/.subversion"
svn_run "" 1 "$SB/fx/m5.txt"
check "9 failure while hidden: exit 3" 3 "$ADD_RC"
check "9 failure while hidden: hint" "has \"\$SVN_HINT\" \"\$ADD_OUT\""
# a timeout while svn is hidden: a VCS fallback may be what hung (F6)
rm -rf "$HOME/.subversion"
cz "$HG_FIX/composer-bare-monolog.lock.json" 0; printf '5\n' > "$STUBS/cz.sleep"
HIVEGUARD_ADD_TIMEOUT=1 run_add composer monolog/monolog
check "9 timeout while hidden: exit 3" 3 "$ADD_RC"
check "9 timeout while hidden: time-limit reason" "has 'resolving took longer than 1s' \"\$ADD_OUT\""
check "9 timeout while hidden: hint" "has \"\$SVN_HINT\" \"\$ADD_OUT\""

stub_reset svn
no_real svn
svn_run "" 1 "$SB/fx/m5.txt"
check "9 no svn: no hint" "! has 'hid svn' \"\$ADD_OUT\""
svn_run "$HG_FIX/composer-bare-monolog.lock.json" 0
check "9 no svn: nothing prepended" "! svnpath | grep -q nosvn"
rm -rf "$HOME/.subversion"

# ============================================================================
# 10. --allow-unchecked keeps an install command after a plan refusal
# ============================================================================
cz "" 0
run_add composer --allow-unchecked --frobnicate monolog/monolog
check "10 allow-unchecked after a plan refusal: installs" 0 "$ADD_RC"
check "10 allow-unchecked: the user's words" "$(printf 'require\n--frobnicate\nmonolog/monolog\n')" "$(cat "$STUBS/composer.argv.1")"

# ============================================================================
# 10b. (16.11 b) the installed composer.lock compared with the checked one
# ============================================================================
# A project outside $SB/work (whose tree must stay unchanged); the install
# call writes $STUBS/cz.instlock as the project's composer.lock.
CP="$SB/cmpproj"
CMP_NOTE="after the install, the tree installed in your project is compared with this checked tree; anything new is checked then"
AFTERC="$HG_FIX/composer-project-after.lock.json"
jq '.packages[0].name = "Monolog/Monolog"' "$AFTERC" > "$SB/fx/after-case.lock.json"
jq '."packages-dev" = [{"name":"PSR/Container","version":"2.0.2","dist":{"type":"zip","url":"https://api.github.com/repos/php-fig/container/zipball/x"}}]' \
  "$AFTERC" > "$SB/fx/after-dev.lock.json"
spec "$SB/spec-cont" <<'EOF'
1 psr/container 2.0.2
EOF
spec "$SB/spec-cont-mal" <<'EOF'
1 psr/container 2.0.2 MAL-2026-0003 0
EOF
newproj "$CP" "$HG_FIX/composer-project-before.lock.json"; cd "$CP" || exit 1
cz "$AFTERC" 0; cp "$SB/fx/after-case.lock.json" "$STUBS/cz.instlock"
stub_osv 1 "$SB/spec-after"
run_add composer monolog/monolog
check "10b equal: exit 0" 0 "$ADD_RC"
check "10b: the resolves-again note stays" "has \"\$N_AGAIN\" \"\$ADD_OUT\""
check "10b: and says the installed tree is compared" "has \"\$CMP_NOTE\" \"\$ADD_OUT\""
check "10b equal (a name in another case): the line" "has 'installed tree equals the checked tree (2 packages)' \"\$ADD_OUT\""
newproj "$CP" "$HG_FIX/composer-project-before.lock.json"; cd "$CP" || exit 1
cz "$AFTERC" 0; cp "$SB/fx/after-dev.lock.json" "$STUBS/cz.instlock"
stub_reset osv-scanner; stub_osv_seq 1 "$SB/spec-after" "" 0 "$SB/spec-cont" ""
run_add composer monolog/monolog
check "10b packages-dev extra, clean: exit 0" 0 "$ADD_RC"
check "10b extra: the warning" "has '⚠ the installed tree differs from the checked tree: 1 packages were installed that the check did not see' \"\$ADD_OUT\""
check "10b extra: the pair, in lower case" "has '  psr/container@2.0.2' \"\$ADD_OUT\""
check "10b extra: scanned" "has 'checked after the install: 1 packages (composer)' \"\$ADD_OUT\""
check "10b extra: clean" "has '✓ the packages added at install are clean — no known vulnerabilities' \"\$ADD_OUT\""
check "10b extra: two scans" 2 "$(stub_calls osv-scanner)"
newproj "$CP" "$HG_FIX/composer-project-before.lock.json"; cd "$CP" || exit 1
cz "$AFTERC" 0; cp "$SB/fx/after-dev.lock.json" "$STUBS/cz.instlock"
stub_reset osv-scanner; stub_osv_seq 1 "$SB/spec-after" "" 1 "$SB/spec-cont-mal" ""
run_add composer monolog/monolog
check "10b extra, malicious: exit 1" 1 "$ADD_RC"
check "10b extra, malicious: the line" "has '✖ findings in the packages added at install: MALICIOUS packages (MAL): 1 — they are installed; remove them' \"\$ADD_OUT\""
newproj "$CP" "$HG_FIX/composer-project-before.lock.json"; cd "$CP" || exit 1
cz "$AFTERC" 0; cp "$SB/fx/after-dev.lock.json" "$STUBS/cz.instlock"
stub_reset osv-scanner; stub_osv_seq 1 "$SB/spec-after" "" 1 "$SB/spec-cont-mal" ""
run_add composer --force monolog/monolog
check "10b extra, malicious, --force: exit 0" 0 "$ADD_RC"
# An entry not from a registry that only the install brought: never equal, exit 3.
jq '."packages-dev" = [{"name":"acme/local","version":"dev-main","dist":{"type":"path","url":"../local","reference":"r1"}}]' \
  "$AFTERC" > "$SB/fx/after-path.lock.json"
newproj "$CP" "$HG_FIX/composer-project-before.lock.json"; cd "$CP" || exit 1
cz "$AFTERC" 0; cp "$SB/fx/after-path.lock.json" "$STUBS/cz.instlock"
stub_osv 1 "$SB/spec-after"
run_add composer monolog/monolog
check "10b path entry added: exit 3" 3 "$ADD_RC"
check "10b path entry added: the identity" "has '  acme/local dev-main path r1' \"\$ADD_OUT\""
check "10b path entry added: not checked" "has '✖ NOT CHECKED after install: 1 installed entries do not come from a registry and were not in the checked tree' \"\$ADD_OUT\""
check "10b path entry added: never equal" "! has 'installed tree equals' \"\$ADD_OUT\""
newproj "$CP" "$HG_FIX/composer-project-before.lock.json"; cd "$CP" || exit 1
cz "$AFTERC" 0; cp "$SB/fx/after-path.lock.json" "$STUBS/cz.instlock"
stub_osv 1 "$SB/spec-after"
run_add composer --allow-unchecked monolog/monolog
check "10b path entry added, --allow-unchecked: exit 0" 0 "$ADD_RC"
newproj "$CP" "$HG_FIX/composer-project-before.lock.json"; cd "$CP" || exit 1
cz "$AFTERC" 0; printf '{"not":"a lock"}\n' > "$STUBS/cz.instlock"
stub_osv 1 "$SB/spec-after"
run_add composer monolog/monolog
check "10b unreadable after: exit 0" 0 "$ADD_RC"
check "10b unreadable after: could not compare" "has 'could not compare the installed tree with the checked one: the installed composer.lock' \"\$ADD_OUT\""
cd "$SB/work" || exit 1
cz "$HG_FIX/composer-bare-monolog.lock.json" 0
stub_osv 0 "$SB/spec-monolog"
run_add composer monolog/monolog
check "10b outside a project: could not compare, said" "has 'could not compare the installed tree with the checked one: there is no project lockfile to read' \"\$ADD_OUT\""
rm -rf "$CP"

# ============================================================================
# 11. a "real" composer, php and svn on the host are never reached
# ============================================================================
# A fake host folder stands where Homebrew's /opt/homebrew/bin stands in
# safe-add's PATH line; its composer, php and svn only leave a marker.
FH="$SB/fakehost"; mkdir -p "$FH"
for _t in composer php svn; do
  printf '#!/bin/sh\necho ran >> %s\nexit 0\n' "$(_add_sq "$FH/ran.$_t")" > "$FH/$_t"; chmod 755 "$FH/$_t"
done
cp "$SB/bin/safe-add" "$SB/safe-add.sealed"
sed "s|/opt/homebrew/bin:|$FH:|" "$HG_REPO/bin/safe-add" > "$SB/bin/safe-add"
check "11 control: the unsealed copy names the fake host folder" "grep -q -F -e '$FH:/usr/local/bin' \"\$SB/bin/safe-add\""
stub_reset composer
run_add composer monolog/monolog
check "11 control: unsealed, the fake host composer is reached" "[ -s \"\$FH/ran.composer\" ]"
rm -f "$FH"/ran.*
_ADD_FALLBACK_KEEP="$_ADD_FALLBACK"
add_seal_fallback paste
check "11 sealed: no_real composer php svn" "no_real composer php svn"
check "11 sealed: the PATH line names no host folder" "! grep -q -F -e '$FH' \"\$SB/bin/safe-add\""
run_add composer monolog/monolog
check "11 sealed, no stub: exit 3" 3 "$ADD_RC"
check "11 sealed, no stub: composer is not installed" "has 'NOT CHECKED — composer is not installed' \"\$ADD_OUT\""
cz "$HG_FIX/composer-bare-monolog.lock.json" 0
stub_reset svn
run_add composer monolog/monolog
check "11 sealed, stub: exit 0" 0 "$ADD_RC"
check "11 sealed, stub: the resolution's PATH has no fake host folder" "! grep '^PATH=' \"\$STUBS/composer.env.1\" | grep -q -F -e '$FH'"
check "11 sealed, stub: no svn was found to hide" "! grep '^PATH=' \"\$STUBS/composer.env.1\" | grep -q nosvn"
check "11 sealed: the fake host composer, php and svn never ran" "[ ! -e \"\$FH/ran.composer\" ] && [ ! -e \"\$FH/ran.php\" ] && [ ! -e \"\$FH/ran.svn\" ]"
cp "$SB/safe-add.sealed" "$SB/bin/safe-add"; rm -f "$SB/safe-add.sealed"
_ADD_FALLBACK="$_ADD_FALLBACK_KEEP"
rm -rf "$FH"

assert_tree_unchanged "$SB/work" "$SB/work.before"
check "nothing left in TMPDIR at the end" "" "$(ls "$SB/tmp")"
add_done
