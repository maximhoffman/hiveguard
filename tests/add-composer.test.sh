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
unset SYMFONY_REQUIRE SYMFONY_ENDPOINT COMPOSER_PREFER_DEV_OVER_PRERELEASE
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
  rm -f "$STUBS"/cz.* "$STUBS"/composer.env.* "$STUBS"/composer.cwd.* "$STUBS"/composer.json.*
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
  [ -f composer.json ] && cp composer.json "$_d/composer.json.$HG_STUB_CALL"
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
FLEX="this project pins Symfony versions through the Flex plugin (extra.symfony.require), but the check cannot tell that Flex runs at install (it must be allowed in allow-plugins and locked in composer.lock); not covered"
pcase "extra.symfony.require" '{"require":{"psr/log":"^1.1"},"extra":{"symfony":{"require":"6.4.*"}}}' stop "$FLEX"
# allowed, but this project has no composer.lock with symfony/flex (section 12 has the rest)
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
# 7c. an allowed plugin that is installed nowhere (D§16.3, 2026-12-04): it
#     cannot act, so it no longer stops; one arriving with the add does
# ============================================================================
AP_OLD="is allowed in this project; the check runs without plugins and cannot tell whether it changes what is installed"
AP_NOTE1="plugin 'php-http/discovery' is allowed by the project but not installed and not part of this install; it cannot act"
AP_LATE="plugin 'php-http/discovery' arrives with this install (one of the 3 packages of the checked tree) and this project allows it in allow-plugins; it runs at install and may add packages the check cannot see; not covered"
AP_HINT_DISC="to make the result predictable, set \"php-http/discovery\": false in config.allow-plugins of composer.json, or require the HTTP client and PSR-17 factory packages yourself (such as symfony/http-client and nyholm/psr7)"
DISC='{"name":"php-http/discovery","version":"1.21.0","type":"composer-plugin","dist":{"type":"zip","url":"https://api.github.com/repos/php-http/discovery/zipball/x"}}'
APLUG='{"name":"acme/plug","version":"1.0.0","type":"composer-plugin","dist":{"type":"zip","url":"https://api.github.com/repos/acme/plug/zipball/x"}}'
AFLEX='{"name":"symfony/flex","version":"v2.12.0","type":"composer-plugin","dist":{"type":"zip","url":"https://api.github.com/repos/symfony/flex/zipball/x"}}'
jq --argjson p "$DISC" '.packages += [$p]' "$HG_FIX/composer-project-after.lock.json" > "$SB/fx/ap-after-disc.lock.json"
jq --argjson p "$APLUG" '.packages += [$p]' "$HG_FIX/composer-project-after.lock.json" > "$SB/fx/ap-after-plug.lock.json"
jq --argjson p "$AFLEX" '.packages += [$p]' "$HG_FIX/composer-project-after.lock.json" > "$SB/fx/ap-after-flex.lock.json"
jq --argjson p "$DISC" '.packages += [$p]' "$HG_FIX/composer-project-before.lock.json" > "$SB/fx/ap-before-disc.lock.json"
jq --argjson p "$DISC" '."packages-dev" = [$p | .name = "PHP-HTTP/Discovery"]' "$HG_FIX/composer-project-before.lock.json" > "$SB/fx/ap-before-disc-dev.lock.json"
jq --argjson p "$APLUG" '.packages += [$p]' "$HG_FIX/composer-project-before.lock.json" > "$SB/fx/ap-before-plug.lock.json"
jq --argjson p "$AFLEX" '.packages += [$p]' "$HG_FIX/composer-project-before.lock.json" > "$SB/fx/ap-before-flex.lock.json"
AP_DISC='{"require":{"psr/log":"^1.1"},"config":{"allow-plugins":{"php-http/discovery":true,"symfony/runtime":true}}}'

# apcase label composer.json before-lock|"" resolved-lock expect [needle] [env]
#   expect: run (checked, with needle as a dim note when given), stop (before
#   Composer), late (after the resolution: Composer ran once, no install)
apcase() {
  local _l="$1" _j="$2" _b="$3" _r="$4" _x="$5" _n="${6:-}" _e="${7:-}"
  cd "$SB/work" && newproj "$P" "$_b" && cd "$P"
  printf '%s\n' "$_j" > "$P/composer.json"
  [ -z "${AP_VENDOR:-}" ] || { mkdir -p "$P/vendor/composer" && printf '%s\n' "$AP_VENDOR" > "$P/vendor/composer/installed.json"; }
  cz "$_r" 0
  jq -r '.packages[] | "1 \(.name) \(.version)"' "$_r" > "$SB/spec-ap"
  [ -z "$_b" ] || jq -r '.packages[] | "2 \(.name) \(.version)"' "$_b" >> "$SB/spec-ap"
  stub_osv 0 "$SB/spec-ap"
  if [ -n "$_e" ]; then
    env "$_e" PATH="$HG_TEST_PATH" bash "$SB/bin/safe-add" composer monolog/monolog > "$SB/add.out" 2> "$SB/add.err"; ADD_RC=$?
    ADD_OUT="$(_add_strip < "$SB/add.out")"
  else
    run_add composer monolog/monolog
  fi
  case "$_x" in
    run)
      check "7c $1: the check runs" "[ \"\$ADD_RC\" = 0 ] && has 'checked and clean' \"\$ADD_OUT\""
      if [ -n "$_n" ]; then check "7c $1: the note" "has \"\$_n\" \"\$ADD_OUT\""
      else check "7c $1: no plugin note" "! has 'it cannot act' \"\$ADD_OUT\" && ! has 'none can act' \"\$ADD_OUT\""; fi ;;
    stop)
      check "7c $1: exit 3" 3 "$ADD_RC"
      _px="NOT CHECKED — $_n"
      check "7c $1: reason" "has \"\$_px\" \"\$ADD_OUT\""
      check "7c $1: stub not run" 0 "$(stub_calls composer)" ;;
    late)
      check "7c $1: exit 3" 3 "$ADD_RC"
      _px="NOT CHECKED — $_n"
      check "7c $1: reason" "has \"\$_px\" \"\$ADD_OUT\""
      check "7c $1: resolved once, nothing installed" 1 "$(stub_calls composer)"
      check "7c $1: nothing installed line" "has \"\$L_NOTHING\" \"\$ADD_OUT\"" ;;
  esac
  rm -rf "$P/vendor"
}
B="$HG_FIX/composer-project-before.lock.json"
A="$HG_FIX/composer-project-after.lock.json"

# absent from the lock and from the resolved tree: runs, with the note
apcase "discovery allowed, installed nowhere" "$AP_DISC" "$B" "$A" run "$AP_NOTE1"
AP_DIM="$(printf '\033[2m')$AP_NOTE1"
check "7c discovery allowed, installed nowhere: the note is dim" "grep -q -F -e \"\$AP_DIM\" \"\$SB/add.out\""
apcase "key in capitals, installed nowhere" '{"config":{"allow-plugins":{"PHP-HTTP/Discovery":true}}}' "$B" "$A" run "plugin 'php-http/discovery' is allowed by the project but not installed and not part of this install; it cannot act"
apcase "two allowed, installed nowhere: one note" '{"config":{"allow-plugins":{"php-http/discovery":true,"acme/plug":true}}}' "$B" "$A" run "plugins 'php-http/discovery', 'acme/plug' are allowed by the project but not installed and not part of this install; they cannot act"
apcase "only inert plugins: no note" '{"config":{"allow-plugins":{"symfony/runtime":true,"composer/installers":true}}}' "$B" "$A" run ""
# present in the project's lock (packages or packages-dev, any case): stops as before
apcase "discovery in the lock" "$AP_DISC" "$SB/fx/ap-before-disc.lock.json" "$SB/fx/ap-after-disc.lock.json" stop "plugin 'php-http/discovery' $AP_OLD"
apcase "discovery in packages-dev, other case" "$AP_DISC" "$SB/fx/ap-before-disc-dev.lock.json" "$A" stop "plugin 'php-http/discovery' $AP_OLD"
# installed in vendor/ although the lock does not list it: Composer loads plugins from there
AP_VENDOR="{\"packages\":[$DISC],\"dev\":true,\"dev-package-names\":[]}" \
  apcase "discovery in vendor/composer/installed.json" "$AP_DISC" "$B" "$A" stop "plugin 'php-http/discovery' $AP_OLD"
AP_VENDOR="[$DISC]" apcase "discovery in a Composer 1 installed.json" "$AP_DISC" "$B" "$A" stop "plugin 'php-http/discovery' $AP_OLD"
AP_VENDOR='{"packages":[{"name":"psr/log","version":"1.1.4","type":"library"}]}' \
  apcase "installed.json without it" "$AP_DISC" "$B" "$A" run "$AP_NOTE1"
AP_VENDOR='{not json' apcase "installed.json unreadable" "$AP_DISC" "$B" "$A" stop "the project's vendor/composer/installed.json could not be read"
# where vendor/ may lie elsewhere, absence cannot be shown: stops as before
apcase "own vendor-dir" '{"config":{"vendor-dir":"lib","allow-plugins":{"php-http/discovery":true}}}' "$B" "$A" stop "plugin 'php-http/discovery' $AP_OLD"
apcase "COMPOSER_VENDOR_DIR" "$AP_DISC" "$B" "$A" stop "plugin 'php-http/discovery' $AP_OLD" "COMPOSER_VENDOR_DIR=lib"
# no composer.lock: stops as before (what is installed cannot be told from a lock)
apcase "no composer.lock" "$AP_DISC" "" "$A" stop "plugin 'php-http/discovery' $AP_OLD"
# the project is itself a plugin: stops as before
apcase "root package is a plugin" '{"type":"composer-plugin","config":{"allow-plugins":{"php-http/discovery":true}}}' "$B" "$A" stop "plugin 'php-http/discovery' $AP_OLD"
# arrives with the package being added: stops after the resolution
apcase "discovery arrives with the add" "$AP_DISC" "$B" "$SB/fx/ap-after-disc.lock.json" late "$AP_LATE"
check "7c discovery arrives: the discovery hint" "has \"\$AP_HINT_DISC\" \"\$ADD_OUT\""
apcase "another plugin arrives" '{"config":{"allow-plugins":{"acme/plug":true}}}' "$B" "$SB/fx/ap-after-plug.lock.json" late "plugin 'acme/plug' arrives with this install (one of the 3 packages of the checked tree) and this project allows it in allow-plugins; it runs at install and may add packages the check cannot see; not covered"
check "7c another plugin arrives: the generic hint" "has 'to make the result predictable, set \"acme/plug\": false in config.allow-plugins of composer.json if this project does not need the plugin' \"\$ADD_OUT\""
# --allow-unchecked installs as for any other stop
cd "$SB/work" && newproj "$P" "$B" && cd "$P"
printf '%s\n' "$AP_DISC" > "$P/composer.json"
cz "$SB/fx/ap-after-disc.lock.json" 0
stub_osv 0 "$SB/spec-after-1"
run_add composer --allow-unchecked monolog/monolog
check "7c discovery arrives, --allow-unchecked: exit 0" 0 "$ADD_RC"
check "7c discovery arrives, --allow-unchecked: installs the user's words" "$(printf 'require\nmonolog/monolog\n')" "$(cat "$STUBS/composer.argv.2" 2>/dev/null)"

# wildcards: every plugin counts as allowed; any non-inert plugin installed or arriving stops
AP_W="Composer plugins are allowed in this project by '*', but none outside the known harmless ones is installed or part of this install; none can act"
apcase "'*': true, no plugin anywhere" '{"config":{"allow-plugins":{"*":true}}}' "$B" "$A" run "$AP_W"
apcase "allow-plugins true, no plugin anywhere" '{"config":{"allow-plugins":true}}' "$B" "$A" run "$AP_W"
apcase "pattern, no plugin anywhere" '{"config":{"allow-plugins":{"symfony/*":true}}}' "$B" "$A" run "Composer plugins are allowed in this project by 'symfony/*', but none outside the known harmless ones is installed or part of this install; none can act"
apcase "'*': true, only inert flex in the lock" '{"config":{"allow-plugins":{"*":true}}}' "$SB/fx/ap-before-flex.lock.json" "$SB/fx/ap-after-flex.lock.json" run "$AP_W"
apcase "'*': true, a plugin in the lock" '{"config":{"allow-plugins":{"*":true}}}' "$SB/fx/ap-before-plug.lock.json" "$SB/fx/ap-after-plug.lock.json" stop "plugin '*' $AP_OLD"
apcase "pattern of another vendor, a plugin in the lock (any plugin counts)" '{"config":{"allow-plugins":{"symfony/*":true}}}' "$SB/fx/ap-before-plug.lock.json" "$SB/fx/ap-after-plug.lock.json" stop "plugin 'symfony/*' $AP_OLD"
apcase "allow-plugins not a table, a plugin in the lock" '{"config":{"allow-plugins":"yes"}}' "$SB/fx/ap-before-plug.lock.json" "$SB/fx/ap-after-plug.lock.json" stop "plugin '*' $AP_OLD"
apcase "'*': true, discovery arrives" '{"config":{"allow-plugins":{"*":true}}}' "$B" "$SB/fx/ap-after-disc.lock.json" late "plugin 'php-http/discovery' arrives with this install (one of the 3 packages of the checked tree) and this project allows it in allow-plugins ('*'); it runs at install and may add packages the check cannot see; not covered"
apcase "'*': true with extra.bamarni-bin, bin plugin locked" '{"config":{"allow-plugins":{"*":true}},"extra":{"bamarni-bin":{"forward-command":true}}}' \
  "$(jq '.packages += [{"name":"bamarni/composer-bin-plugin","version":"1.8.2","type":"composer-plugin","dist":{"type":"zip","url":"https://api.github.com/repos/b/c/zipball/x"}}]' "$B" > "$SB/fx/ap-before-bin.lock.json"; printf '%s' "$SB/fx/ap-before-bin.lock.json")" "$A" stop "plugin '*' $AP_OLD"
apcase "'*': true, no lock" '{"config":{"allow-plugins":{"*":true}}}' "" "$A" stop "plugin '*' $AP_OLD"
# an untrusted plugin's stop says how to trust it (no config file at all here)
T_HOW="to trust it, put this line in your hiveguard settings (~/.hiveguard/config): composer_trusted_plugins="
apcase "untrusted in the lock: the trust hint" "$AP_DISC" "$SB/fx/ap-before-disc.lock.json" "$SB/fx/ap-after-disc.lock.json" stop "plugin 'php-http/discovery' $AP_OLD"
check "7c untrusted in the lock: the trust hint" "has \"  \${T_HOW}php-http/discovery\" \"\$ADD_OUT\""
apcase "untrusted arrives: both hints" "$AP_DISC" "$B" "$SB/fx/ap-after-disc.lock.json" late "$AP_LATE"
check "7c untrusted arrives: the discovery hint stays" "has \"  \$AP_HINT_DISC\" \"\$ADD_OUT\""
check "7c untrusted arrives: the trust hint on its own line" "has \"  \${T_HOW}php-http/discovery\" \"\$ADD_OUT\""
apcase "'*': true, a plugin in the lock: the trust hint names the package" '{"config":{"allow-plugins":{"*":true}}}' "$SB/fx/ap-before-plug.lock.json" "$SB/fx/ap-after-plug.lock.json" stop "plugin '*' $AP_OLD"
check "7c wildcard stop: the trust hint names acme/plug" "has \"\${T_HOW}acme/plug\" \"\$ADD_OUT\""
apcase "fail-closed stop without a trust list: no trust hint" "$AP_DISC" "" "$A" stop "plugin 'php-http/discovery' $AP_OLD"
check "7c fail-closed, no trust list: no trust hint" "! has 'trust' \"\$ADD_OUT\""
cd "$SB/work" || exit 1
rm -rf "$P"

# ============================================================================
# 7d. trusted plugins (D§16.3, variant 2, second half): composer_trusted_plugins=
#     in the user's own hiveguard settings (HIVEGUARD_CONFIG, never the project)
# ============================================================================
CFG="$HIVEGUARD_CONFIG"
case "$CFG" in "$SB"/*) ;; *) echo "FAIL HIVEGUARD_CONFIG is not inside the sandbox"; exit 1 ;; esac
mkdir -p "$(dirname "$CFG")"
setcfg() { printf '%s\n' "$@" > "$CFG"; }
T_WARN="⚠ plugin 'php-http/discovery' is allowed by this project and trusted in your hiveguard settings (~/.hiveguard/config); it runs at install and may add packages the check did not see; the installed tree is compared with the checked one afterwards"
T_DISC="  php-http/discovery adds HTTP client and PSR-17 factory packages at install when the project requires none; to make the result predictable, require them yourself (such as symfony/http-client and nyholm/psr7)"
T_NOREAD="hiveguard settings (~/.hiveguard/config) could not be read; no Composer plugin is trusted"
T_WILD="hiveguard settings (~/.hiveguard/config): 'php-http/*' in composer_trusted_plugins is ignored — name each trusted plugin exactly as vendor/name, without wildcards"
T_NOLIFT="trusting a plugin in your hiveguard settings does not lift this stop"
T_NOCMP="⚠ what the trusted plugin 'php-http/discovery' may have added at install was not compared with the checked tree and not checked"
T_YEL="$(printf '\033[33m')"
CMP_NOTE_7D="after the install, the tree installed in your project is compared with this checked tree; anything new is checked then"

# trusted and installed in the lock: the check runs, with the warning (yellow, not dim)
setcfg 'mark_finder=0' 'composer_trusted_plugins=php-http/discovery'
apcase "trusted, in the lock" "$AP_DISC" "$SB/fx/ap-before-disc.lock.json" "$SB/fx/ap-after-disc.lock.json" run ""
check "7d trusted, in the lock: the warning" "has \"\$T_WARN\" \"\$ADD_OUT\""
check "7d trusted, in the lock: the warning is yellow" "grep -q -F -e \"\${T_YEL}\$T_WARN\" \"\$SB/add.out\""
check "7d trusted, in the lock: the discovery hint" "has \"\$T_DISC\" \"\$ADD_OUT\""
check "7d trusted, in the lock: the warning once" 1 "$(grep -c -F -e "plugin 'php-http/discovery' is allowed by this project and trusted" "$SB/add.out")"
check "7d trusted, in the lock: installed" 2 "$(stub_calls composer)"
check "7d trusted, in the lock: the check still ran without plugins" "grep -q -x -e '--no-plugins' \"\$STUBS/composer.argv.1\""
check "7d trusted, in the lock: no ignored-entry note" "! has 'is ignored' \"\$ADD_OUT\" && ! has 'could not be read' \"\$ADD_OUT\""
# in vendor/composer/installed.json only
AP_VENDOR="{\"packages\":[$DISC]}" apcase "trusted, in installed.json" "$AP_DISC" "$B" "$A" run ""
check "7d trusted, in installed.json: the warning" "has \"\$T_WARN\" \"\$ADD_OUT\""
# arrives with the add: no stop after the resolve
apcase "trusted, arrives" "$AP_DISC" "$B" "$SB/fx/ap-after-disc.lock.json" run ""
check "7d trusted, arrives: the warning" "has \"\$T_WARN\" \"\$ADD_OUT\""
check "7d trusted, arrives: no 'arrives' stop" "! has 'arrives with this install' \"\$ADD_OUT\""
# the name in the settings in capitals, among other entries, tabs between them
setcfg $'composer_trusted_plugins=acme/other\tPHP-HTTP/Discovery  zz/yy'
apcase "trusted in capitals" "$AP_DISC" "$B" "$SB/fx/ap-after-disc.lock.json" run ""
check "7d trusted in capitals: the warning" "has \"\$T_WARN\" \"\$ADD_OUT\""
# trusted but installed nowhere: the old note, no warning
setcfg 'composer_trusted_plugins=php-http/discovery'
apcase "trusted, installed nowhere" "$AP_DISC" "$B" "$A" run "$AP_NOTE1"
check "7d trusted, installed nowhere: no warning" "! has 'trusted in your hiveguard settings' \"\$ADD_OUT\""
# two allowed plugins in the lock, one trusted: the other stops, with its trust hint
jq --argjson p "$APLUG" '.packages += [$p]' "$SB/fx/ap-before-disc.lock.json" > "$SB/fx/ap-before-both.lock.json"
apcase "one trusted, one not" '{"config":{"allow-plugins":{"php-http/discovery":true,"acme/plug":true}}}' "$SB/fx/ap-before-both.lock.json" "$A" stop "plugin 'acme/plug' $AP_OLD"
check "7d one trusted, one not: the line keeps the trusted entry" "has \"\${T_HOW}php-http/discovery acme/plug\" \"\$ADD_OUT\""
apcase "one trusted, the other arrives" '{"config":{"allow-plugins":{"php-http/discovery":true,"acme/plug":true}}}' "$SB/fx/ap-before-disc.lock.json" \
  "$(jq --argjson p "$APLUG" '.packages += [$p]' "$SB/fx/ap-after-disc.lock.json" > "$SB/fx/ap-after-both.lock.json"; printf '%s' "$SB/fx/ap-after-both.lock.json")" late \
  "plugin 'acme/plug' arrives with this install (one of the 4 packages of the checked tree)"
# wildcards: a plugin found by type passes only when its exact name is trusted
setcfg 'composer_trusted_plugins=acme/plug'
apcase "'*': true, trusted plugin in the lock" '{"config":{"allow-plugins":{"*":true}}}' "$SB/fx/ap-before-plug.lock.json" "$SB/fx/ap-after-plug.lock.json" run ""
check "7d wildcard, trusted: the warning names the package" "has \"⚠ plugin 'acme/plug' is allowed by this project and trusted in your hiveguard settings\" \"\$ADD_OUT\""
check "7d wildcard, trusted: no discovery hint" "! has 'PSR-17' \"\$ADD_OUT\""
check "7d wildcard, trusted: no 'none can act' note" "! has 'none can act' \"\$ADD_OUT\""
apcase "'*': true, untrusted plugin arrives" '{"config":{"allow-plugins":{"*":true}}}' "$B" "$SB/fx/ap-after-disc.lock.json" late "plugin 'php-http/discovery' arrives with this install"
check "7d wildcard, untrusted: trust line keeps acme/plug" "has \"\${T_HOW}acme/plug php-http/discovery\" \"\$ADD_OUT\""
# no wildcards in the settings: the entry is ignored with a note
setcfg 'composer_trusted_plugins=php-http/*'
apcase "wildcard entry in the settings" "$AP_DISC" "$B" "$SB/fx/ap-after-disc.lock.json" late "$AP_LATE"
check "7d wildcard entry: the note" "has \"\$T_WILD\" \"\$ADD_OUT\""
setcfg 'composer_trusted_plugins=*'
apcase "'*' in the settings" "$AP_DISC" "$B" "$SB/fx/ap-after-disc.lock.json" late "$AP_LATE"
check "7d '*' entry: the note" "has \"'*' in composer_trusted_plugins is ignored — name each trusted plugin exactly as vendor/name, without wildcards\" \"\$ADD_OUT\""
setcfg 'composer_trusted_plugins=discovery php-http/discovery/x -bad/x'
apcase "malformed entries" "$AP_DISC" "$B" "$SB/fx/ap-after-disc.lock.json" late "$AP_LATE"
check "7d malformed entries: each named" "has \"'discovery' in composer_trusted_plugins is ignored — not a package name vendor/name\" \"\$ADD_OUT\" && has \"'php-http/discovery/x' in composer_trusted_plugins is ignored\" \"\$ADD_OUT\" && has \"'-bad/x' in composer_trusted_plugins is ignored\" \"\$ADD_OUT\""
setcfg $'composer_trusted_plugins=a\033[31m/b php-http/discovery'
apcase "an entry with a control character" "$AP_DISC" "$B" "$SB/fx/ap-after-disc.lock.json" run ""
check "7d control character: shown as ?" "has \"'a?[31m/b' in composer_trusted_plugins is ignored\" \"\$ADD_OUT\""
check "7d control character: the valid entry still counts" "has \"\$T_WARN\" \"\$ADD_OUT\""
check "7d control character: no raw escape in the output" "! grep -q -F -e \"\$(printf 'a\\033[31m/b')\" \"\$SB/add.out\""
# data only: the settings file is never run
setcfg 'touch '"$SB"'/pwned1' 'composer_trusted_plugins=$(touch '"$SB"'/pwned2) php-http/discovery'
apcase "the settings are not sourced" "$AP_DISC" "$B" "$SB/fx/ap-after-disc.lock.json" run ""
check "7d not sourced: nothing ran" "[ ! -e \"\$SB/pwned1\" ] && [ ! -e \"\$SB/pwned2\" ]"
check "7d not sourced: the odd entry ignored" "has \"'\\\$(touch' in composer_trusted_plugins is ignored\" \"\$ADD_OUT\""
# the last line wins (as config_get); an empty value trusts nothing
setcfg 'composer_trusted_plugins=php-http/discovery' 'composer_trusted_plugins='
apcase "the last line, empty" "$AP_DISC" "$B" "$SB/fx/ap-after-disc.lock.json" late "$AP_LATE"
check "7d last line empty: no note" "! has 'is ignored' \"\$ADD_OUT\""
# a settings file that cannot be read: nothing trusted, with a note
rm -f "$CFG"; mkdir -p "$CFG"
apcase "settings not a file" "$AP_DISC" "$B" "$SB/fx/ap-after-disc.lock.json" late "$AP_LATE"
check "7d settings not a file: the note" "has \"\$T_NOREAD\" \"\$ADD_OUT\""
rmdir "$CFG"
setcfg 'composer_trusted_plugins=php-http/discovery'; chmod 000 "$CFG"
if [ -r "$CFG" ]; then
  check "7d settings unreadable: (skipped, running as root)" 0 0
else
  apcase "settings unreadable" "$AP_DISC" "$B" "$SB/fx/ap-after-disc.lock.json" late "$AP_LATE"
  check "7d settings unreadable: the note" "has \"\$T_NOREAD\" \"\$ADD_OUT\""
fi
chmod 600 "$CFG"
# HIVEGUARD_CONFIG decides which file is read
setcfg 'composer_trusted_plugins=acme/other'
printf 'composer_trusted_plugins=php-http/discovery\n' > "$SB/other.config"
apcase "HIVEGUARD_CONFIG elsewhere" "$AP_DISC" "$B" "$SB/fx/ap-after-disc.lock.json" run "" "HIVEGUARD_CONFIG=$SB/other.config"
check "7d HIVEGUARD_CONFIG: its path shown in the warning" "has \"trusted in your hiveguard settings (\$SB/other.config)\" \"\$ADD_OUT\""
# a composer.json cannot trust its own plugins
setcfg 'mark_finder=0'
apcase "the project's own settings key is not read" '{"require":{"psr/log":"^1.1"},"config":{"allow-plugins":{"php-http/discovery":true}},"extra":{"hiveguard":{"composer_trusted_plugins":"php-http/discovery"}},"composer_trusted_plugins":"php-http/discovery"}' \
  "$B" "$SB/fx/ap-after-disc.lock.json" late "$AP_LATE"
# fail-closed stops stay, trust or not
setcfg 'composer_trusted_plugins=php-http/discovery'
apcase "trusted, no composer.lock" "$AP_DISC" "" "$A" stop "plugin 'php-http/discovery' $AP_OLD"
check "7d trusted, no lock: does not lift" "has \"\$T_NOLIFT: this project has no composer.lock, so the check cannot tell which plugins are installed\" \"\$ADD_OUT\""
apcase "trusted, own vendor-dir" '{"config":{"vendor-dir":"lib","allow-plugins":{"php-http/discovery":true}}}' "$B" "$A" stop "plugin 'php-http/discovery' $AP_OLD"
check "7d trusted, vendor-dir: does not lift" "has \"\$T_NOLIFT: this project installs its packages into its own vendor folder (config.vendor-dir or COMPOSER_VENDOR_DIR), where the check does not look for plugins\" \"\$ADD_OUT\""
apcase "trusted, COMPOSER_VENDOR_DIR" "$AP_DISC" "$B" "$A" stop "plugin 'php-http/discovery' $AP_OLD" "COMPOSER_VENDOR_DIR=lib"
apcase "trusted, root package is a plugin" '{"type":"composer-plugin","config":{"allow-plugins":{"php-http/discovery":true}}}' "$B" "$A" stop "plugin 'php-http/discovery' $AP_OLD"
check "7d trusted, root plugin: does not lift" "has \"\$T_NOLIFT: this project is a Composer plugin itself\" \"\$ADD_OUT\""
setcfg 'composer_trusted_plugins=wikimedia/composer-merge-plugin'
apcase "trusted merge plugin" '{"extra":{"merge-plugin":{"include":["x/composer.json"]}},"config":{"allow-plugins":{"wikimedia/composer-merge-plugin":true}}}' "$B" "$A" stop "this project merges other composer.json files through the merge plugin"

# --check-only: the same warning, nothing installed
setcfg 'composer_trusted_plugins=php-http/discovery'
cd "$SB/work" && newproj "$P" "$B" && cd "$P"
printf '%s\n' "$AP_DISC" > "$P/composer.json"
cz "$SB/fx/ap-after-disc.lock.json" 0
jq -r '.packages[] | "1 \(.name) \(.version)"' "$SB/fx/ap-after-disc.lock.json" > "$SB/spec-ap"
stub_osv 0 "$SB/spec-ap"
run_add composer --check-only monolog/monolog
check "7d --check-only: exit 0, checked" "[ \"\$ADD_RC\" = 0 ] && has 'checked and clean' \"\$ADD_OUT\""
check "7d --check-only: the warning" "has \"\$T_WARN\" \"\$ADD_OUT\" && has \"\$T_DISC\" \"\$ADD_OUT\""
check "7d --check-only: nothing installed" 1 "$(stub_calls composer)"

# after the install: what the plugin added is compared and scanned
jq '.packages += [{"name":"nyholm/psr7","version":"1.8.2","dist":{"type":"zip","url":"https://api.github.com/repos/Nyholm/psr7/zipball/x"}},{"name":"symfony/http-client","version":"v7.4.0","dist":{"type":"zip","url":"https://api.github.com/repos/symfony/http-client/zipball/x"}}]' \
  "$SB/fx/ap-after-disc.lock.json" > "$SB/fx/ap-inst-disc.lock.json"
spec "$SB/spec-plugadd" <<'EOF'
1 nyholm/psr7 1.8.2
1 symfony/http-client v7.4.0
EOF
spec "$SB/spec-plugadd-mal" <<'EOF'
1 nyholm/psr7 1.8.2 MAL-2026-0042 0
1 symfony/http-client v7.4.0
EOF
cd "$SB/work" && newproj "$P" "$B" && cd "$P"
printf '%s\n' "$AP_DISC" > "$P/composer.json"
cz "$SB/fx/ap-after-disc.lock.json" 0; cp "$SB/fx/ap-inst-disc.lock.json" "$STUBS/cz.instlock"
stub_reset osv-scanner; stub_osv_seq 0 "$SB/spec-ap" "" 0 "$SB/spec-plugadd" ""
run_add composer monolog/monolog
check "7d plugin added packages: exit 0" 0 "$ADD_RC"
check "7d plugin added packages: the compare line" "has \"\$CMP_NOTE_7D\" \"\$ADD_OUT\""
check "7d plugin added packages: listed" "has '⚠ the installed tree differs from the checked tree: 2 packages were installed that the check did not see' \"\$ADD_OUT\" && has '  nyholm/psr7@1.8.2' \"\$ADD_OUT\" && has '  symfony/http-client@v7.4.0' \"\$ADD_OUT\""
check "7d plugin added packages: scanned" "has 'checked after the install: 2 packages (composer)' \"\$ADD_OUT\" && has '✓ the packages added at install are clean' \"\$ADD_OUT\""
check "7d plugin added packages: two scans" 2 "$(stub_calls osv-scanner)"
cd "$SB/work" && newproj "$P" "$B" && cd "$P"
printf '%s\n' "$AP_DISC" > "$P/composer.json"
cz "$SB/fx/ap-after-disc.lock.json" 0; cp "$SB/fx/ap-inst-disc.lock.json" "$STUBS/cz.instlock"
stub_reset osv-scanner; stub_osv_seq 0 "$SB/spec-ap" "" 1 "$SB/spec-plugadd-mal" ""
run_add composer monolog/monolog
check "7d plugin added a malicious package: exit 1" 1 "$ADD_RC"
check "7d plugin added a malicious package: the line" "has 'MALICIOUS packages (MAL): 1 — they are installed; remove them' \"\$ADD_OUT\""
cd "$SB/work" && newproj "$P" "$B" && cd "$P"
printf '%s\n' "$AP_DISC" > "$P/composer.json"
cz "$SB/fx/ap-after-disc.lock.json" 0; cp "$SB/fx/ap-inst-disc.lock.json" "$STUBS/cz.instlock"
stub_reset osv-scanner; stub_osv_seq 0 "$SB/spec-ap" "" 128 "$SB/spec-plugadd" ""
run_add composer monolog/monolog
check "7d plugin added packages, scan fails: exit 3" 3 "$ADD_RC"
check "7d plugin added packages, scan fails: not checked after install" "has 'NOT CHECKED after install' \"\$ADD_OUT\""
# the comparison cannot run: never reads as clean
cd "$SB/work" && newproj "$P" "$B" && cd "$P"
printf '%s\n' "$AP_DISC" > "$P/composer.json"
cz "$SB/fx/ap-after-disc.lock.json" 0; printf '{"not":"a lock"}\n' > "$STUBS/cz.instlock"
stub_reset osv-scanner; stub_osv 0 "$SB/spec-ap"
run_add composer monolog/monolog
check "7d cannot compare: exit 0 (as any could-not-compare)" 0 "$ADD_RC"
check "7d cannot compare: said" "has 'could not compare the installed tree with the checked one: the installed composer.lock' \"\$ADD_OUT\""
check "7d cannot compare: the trusted plugin's additions named as not checked" "has \"\$T_NOCMP\" \"\$ADD_OUT\""
# without a trusted plugin the could-not-compare output is unchanged
setcfg 'mark_finder=0'
cd "$SB/work" && newproj "$P" "$B" && cd "$P"
printf '{"require":{"psr/log":"^1.1"}}\n' > "$P/composer.json"
cz "$A" 0; printf '{"not":"a lock"}\n' > "$STUBS/cz.instlock"
stub_reset osv-scanner; stub_osv 0 "$SB/spec-after-1"
run_add composer monolog/monolog
check "7d cannot compare, no trusted plugin: no trusted line" "! has 'trusted plugin' \"\$ADD_OUT\""
rm -f "$CFG" "$SB/other.config"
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
# hiveguard's list of compromised packages (design 16.6 c): ecosystem packagist, names in lower
# case, a leading v of a version on either side dropped; before the install on
# the checked composer.lock, after it on the packages the install added.
CCAT="$SB/ccat"; mkdir -p "$CCAT"; export HIVEGUARD_COMPROMISED="$CCAT"
ccat() {  # package version…
  local p="$1"; shift
  jq -n --arg p "$p" '{schema_version: "0.2.0", entries: [{id: "x", ecosystem: "packagist", package: $p, versions: $ARGS.positional}, {id: "y", ecosystem: "npm", package: "psr/log", versions: ["1.1.4"]}]}' --args "$@" > "$CCAT/a.json"
}
ccat Monolog/Monolog v2.11.1
newproj "$CP" "$HG_FIX/composer-project-before.lock.json"; cd "$CP" || exit 1
cz "$AFTERC" 0; cp "$SB/fx/after-dev.lock.json" "$STUBS/cz.instlock"
stub_osv 1 "$SB/spec-after"
run_add composer monolog/monolog
check "10c catalogue, checked tree: exit 1" 1 "$ADD_RC"
check "10c catalogue: the hit line (v2.11.1 in the catalogue, 2.11.1 in the lock)" "has \"  ✖ monolog/monolog@2.11.1 is on hiveguard's list of compromised packages ($CCAT/a.json)\" \"\$ADD_OUT\""
check "10c catalogue: the note (npm entries not counted)" "has \"note: hiveguard compared the checked versions with its list of compromised packages (1 entry for Packagist in $CCAT: 1 own file)\" \"\$ADD_OUT\""
check "10c catalogue: the resolves-again note stays" "has \"\$N_AGAIN\" \"\$ADD_OUT\""
check "10c catalogue: install stopped" "has \"✖ findings: on hiveguard's list of compromised packages: 1 — install stopped. Override deliberately with --force\" \"\$ADD_OUT\""
ccat psr/container '*'
newproj "$CP" "$HG_FIX/composer-project-before.lock.json"; cd "$CP" || exit 1
cz "$AFTERC" 0; cp "$SB/fx/after-dev.lock.json" "$STUBS/cz.instlock"
stub_reset osv-scanner; stub_osv_seq 1 "$SB/spec-after" "" 0 "$SB/spec-cont" ""
run_add composer monolog/monolog
check "10c catalogue, added at install (\"*\"): exit 1" 1 "$ADD_RC"
check "10c catalogue after: the hit line" "has \"  ✖ psr/container@2.0.2 is on hiveguard's list of compromised packages ($CCAT/a.json)\" \"\$ADD_OUT\""
check "10c catalogue after: the outcome line" "has \"✖ findings in the packages added at install: on hiveguard's list of compromised packages: 1 — they are installed; remove them\" \"\$ADD_OUT\""
unset HIVEGUARD_COMPROMISED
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

# ============================================================================
# 12. the Symfony Flex pin (D§16.3 (b), probe of 2026-12-04): the check puts
#     the pin into the copy's composer.json as conflict rules
# ============================================================================
FLEX_MAIN_URL="https://raw.githubusercontent.com/symfony/recipes/flex/main/index.json"
FLEX_CONTRIB_URL="https://raw.githubusercontent.com/symfony/recipes-contrib/flex/main/index.json"
# The index: console has 8.1 and others (restricted), only81 has 8.1 alone and
# old has no 8.1 (both left alone by Flex), the bridge keeps its pre-6.4 versions.
printf '%s\n' '{"recipes":{},"versions":{"lts":"7.4","next":"8.3","splits":{"symfony/console":["7.4","8.0","8.1","8.2"],"symfony/only81":["8.1"],"symfony/old":["5.4","6.4"],"symfony/psr-http-message-bridge":["6.4","7.4","8.1","8.2"],"symfony/http-client":["8.0","8.1"]}}}' > "$SB/fx/flex-main.json"
printf '%s\n' '{"recipes":{},"versions":[]}' > "$SB/fx/flex-contrib.json"
# curl stub: serves the two index files by URL; $STUBS/curl.mode = fail | nosplits | oddline | notjson
stub_curl() {
  stub_reset curl
  rm -f "$STUBS/curl.mode"
  [ -n "${1:-}" ] && printf '%s\n' "$1" > "$STUBS/curl.mode"
  stub_script curl <<EOF
_o=""; _u=""; _prev=""
for _a in "\$@"; do [ "\$_prev" = "-o" ] && _o="\$_a"; _u="\$_a"; _prev="\$_a"; done
_m="\$(cat "\$_d/curl.mode" 2>/dev/null)"
[ "\$_m" = fail ] && { echo "curl: (6) Could not resolve host: raw.githubusercontent.com" >&2; exit 6; }
case "\$_u" in
  $FLEX_MAIN_URL) _f=$(_add_sq "$SB/fx/flex-main.json") ;;
  $FLEX_CONTRIB_URL) _f=$(_add_sq "$SB/fx/flex-contrib.json") ;;
  *) echo "curl: (22) unexpected URL" >&2; exit 22 ;;
esac
case "\$_m" in
  nosplits) printf '{"versions":{"lts":"7.4"}}\n' > "\$_o" ;;
  oddline) printf '{"versions":{"splits":{"symfony/console":["8.1","8.x"]}}}\n' > "\$_o" ;;
  notjson) printf '<html>\n' > "\$_o" ;;
  *) cp "\$_f" "\$_o" ;;
esac
exit 0
EOF
}
# The project's lockfile: psr/log, symfony/flex 2.12.0 and symfony/console 8.1.3.
jq '.packages += [{"name":"symfony/flex","version":"v2.12.0","type":"composer-plugin","dist":{"type":"zip","url":"https://api.github.com/repos/symfony/flex/zipball/x"}},
                  {"name":"symfony/console","version":"v8.1.3","type":"library","dist":{"type":"zip","url":"https://api.github.com/repos/symfony/console/zipball/x"}}]' \
  "$HG_FIX/composer-project-before.lock.json" > "$SB/fx/flex-before.lock.json"
jq --slurpfile b "$SB/fx/flex-before.lock.json" '.packages = ($b[0].packages + [.packages[] | select(.name == "monolog/monolog")])' \
  "$HG_FIX/composer-project-after.lock.json" > "$SB/fx/flex-after.lock.json"
spec "$SB/spec-flex" <<'EOF'
1 monolog/monolog 2.11.1
1 psr/log 1.1.4
1 symfony/flex v2.12.0
1 symfony/console v8.1.3
2 psr/log 1.1.4
2 symfony/flex v2.12.0
2 symfony/console v8.1.3
EOF
FLEX_JSON='{"require":{"psr/log":"^1.1","symfony/flex":"^2","symfony/console":"8.1.*"},"conflict":{"symfony/symfony":"*"},"config":{"allow-plugins":{"symfony/flex":true,"symfony/runtime":true}},"extra":{"symfony":{"allow-contrib":false,"require":"8.1.*"}}}'
flexproj() {  # [jq filter on composer.json] [jq filter on composer.lock]
  cd "$SB/work" && rm -rf "$P" && mkdir -p "$P"
  printf '%s\n' "$FLEX_JSON" | jq "${1:-.}" > "$P/composer.json"
  jq "${2:-.}" "$SB/fx/flex-before.lock.json" > "$P/composer.lock"
  cd "$P" || exit 1
  cz "$SB/fx/flex-after.lock.json" 0
  stub_osv 0 "$SB/spec-flex"
  stub_curl "${FLEX_CURL:-}"
}
PIN_NOTE='Symfony packages limited to 8.1.*, as the Flex plugin does at install (extra.symfony.require)'
PIN_HINT='the check limited Symfony packages to 8.1.*, as Flex does; a constraint in composer.json outside that pin is not covered'

flexproj
snapshot_tree "$P" "$SB/flexproj.before"
run_add composer monolog/monolog
check "12 pin: exit 0, checked and clean" "[ \"\$ADD_RC\" = 0 ] && has 'checked and clean' \"\$ADD_OUT\""
check "12 pin: the note names the pin" "has \"\$PIN_NOTE\" \"\$ADD_OUT\""
check "12 pin: curl fetched the two index files" 2 "$(stub_calls curl)"
check "12 pin: first the recipes index" "grep -q -x -F '$FLEX_MAIN_URL' \"\$STUBS/curl.argv.1\""
check "12 pin: then the contrib index" "grep -q -x -F '$FLEX_CONTRIB_URL' \"\$STUBS/curl.argv.2\""
check "12 pin: curl ignores ~/.curlrc and takes https only" "grep -q -x -F -e '-q' \"\$STUBS/curl.argv.1\" && grep -q -x -F -e '=https' \"\$STUBS/curl.argv.1\""
J="$STUBS/composer.json.1"
check "12 pin: console restricted" '<8.1 || >=8.2' "$(jq -r '.conflict["symfony/console"]' "$J" 2>/dev/null)"
check "12 pin: http-client restricted" '<8.1 || >=8.2' "$(jq -r '.conflict["symfony/http-client"]' "$J" 2>/dev/null)"
check "12 pin: the bridge keeps its versions below 6.4" '>=6.4, <8.1 || >=8.2' "$(jq -r '.conflict["symfony/psr-http-message-bridge"]' "$J" 2>/dev/null)"
check "12 pin: a split with 8.1 only is left alone" "null" "$(jq -r '.conflict["symfony/only81"]' "$J" 2>/dev/null)"
check "12 pin: a split without 8.1 is left alone" "null" "$(jq -r '.conflict["symfony/old"]' "$J" 2>/dev/null)"
check "12 pin: the project's own conflict kept" '*' "$(jq -r '.conflict["symfony/symfony"]' "$J" 2>/dev/null)"
check "12 pin: the rest of composer.json unchanged" "$(printf '%s\n' "$FLEX_JSON" | jq -S 'del(.conflict)')" "$(jq -S 'del(.conflict)' "$J" 2>/dev/null)"
check "12 pin: the resolution prefers dev over prerelease, as Flex sets it" "grep -q -x 'COMPOSER_PREFER_DEV_OVER_PRERELEASE=1' \"\$STUBS/composer.env.1\""
check "12 pin: the resolution still runs without plugins" "grep -q -x -e '--no-plugins' \"\$STUBS/composer.argv.1\""
check "12 pin: install argv is the user's words" "$(printf 'require\nmonolog/monolog\n')" "$(cat "$STUBS/composer.argv")"
check "12 pin: install env gets no added variable" "! grep -q '^COMPOSER_PREFER_DEV_OVER_PRERELEASE=' \"\$STUBS/composer.env\""
assert_tree_unchanged "$P" "$SB/flexproj.before"

# the pin from SYMFONY_REQUIRE as well, equal → runs
flexproj
SYMFONY_REQUIRE='8.1.*' run_add composer monolog/monolog
check "12 SYMFONY_REQUIRE equal to the pin: runs" "[ \"\$ADD_RC\" = 0 ] && has \"\$PIN_NOTE\" \"\$ADD_OUT\""

# a resolution failure with the pin applied carries the pin hint
flexproj
printf 'Your requirements could not be resolved.\n  Problem 1\n    - Root composer.json requires symfony/clock ^8.0 -> satisfiable by symfony/clock[v8.2.0].\n' > "$SB/fx/pin-fail.err"
cz "" 2 "" "$SB/fx/pin-fail.err"
run_add composer 'symfony/clock:^8.0'
check "12 pin, resolution fails: exit 3" 3 "$ADD_RC"
check "12 pin, resolution fails: the pin hint" "has \"\$PIN_HINT\" \"\$ADD_OUT\""

# stops: each before Composer runs
fcase() {  # label expect-needle [composer.json filter] [lock filter] [env assignment] [args…]
  local _l="$1" _n="$2" _jf="${3:-.}" _lf="${4:-.}" _e="${5:-}"
  shift 5
  flexproj "$_jf" "$_lf"
  if [ -n "$_e" ]; then
    env "$_e" PATH="$HG_TEST_PATH" bash "$SB/bin/safe-add" composer "$@" > "$SB/add.out" 2> "$SB/add.err"; ADD_RC=$?
    ADD_OUT="$(_add_strip < "$SB/add.out")"
  else
    run_add composer "$@"
  fi
  check "12 $_l: exit 3" 3 "$ADD_RC"
  _fx="NOT CHECKED — $_n"
  check "12 $_l: reason" "has \"\$_fx\" \"\$ADD_OUT\""
  check "12 $_l: resolution not run" 0 "$(stub_calls composer)"
}
fcase "SYMFONY_REQUIRE differs" "SYMFONY_REQUIRE ('8.2.*') differs from this project's extra.symfony.require ('8.1.*'); the check cannot tell which pin Flex applies; not covered" . . 'SYMFONY_REQUIRE=8.2.*' monolog/monolog
fcase "SYMFONY_REQUIRE without extra.symfony.require" "SYMFONY_REQUIRE is set and this project uses the Flex plugin; the check applies a Symfony pin only from extra.symfony.require in composer.json; not covered" 'del(.extra.symfony.require)' . 'SYMFONY_REQUIRE=8.1.*' monolog/monolog
fcase "pin ^8.1" "this project pins Symfony versions through Flex as '^8.1'; the check applies only the form X.Y.* (such as 8.1.*); not covered" '.extra.symfony.require = "^8.1"' . '' monolog/monolog
fcase "pin 8.1" "this project pins Symfony versions through Flex as '8.1'; the check applies only the form X.Y.*" '.extra.symfony.require = "8.1"' . '' monolog/monolog
fcase "pin 10.1.*" "this project pins Symfony versions through Flex as '10.1.*'; the check applies only the form X.Y.*" '.extra.symfony.require = "10.1.*"' . '' monolog/monolog
fcase "pin not a string" "this project pins Symfony versions through Flex as '(not a string)'" '.extra.symfony.require = 8.1' . '' monolog/monolog
fcase "flex not allowed" "$FLEX" 'del(.config["allow-plugins"]["symfony/flex"])' . '' monolog/monolog
fcase "flex allowed false" "$FLEX" '.config["allow-plugins"]["symfony/flex"] = false' . '' monolog/monolog
fcase "flex not locked" "$FLEX" . 'del(.packages[] | select(.name == "symfony/flex"))' '' monolog/monolog
fcase "flex 2.11" "this project locks Symfony Flex v2.11.0; the check reproduces the Symfony pin of Flex 2.12 only; not covered" . '(.packages[] | select(.name == "symfony/flex") | .version) = "v2.11.0"' '' monolog/monolog
fcase "endpoint in extra" "this project or SYMFONY_ENDPOINT points Flex at another index; the check reads only the default Symfony Flex index; not covered" '.extra.symfony.endpoint = ["https://example.invalid/index.json","flex://defaults"]' . '' monolog/monolog
fcase "SYMFONY_ENDPOINT" "this project or SYMFONY_ENDPOINT points Flex at another index" . . 'SYMFONY_ENDPOINT=https://example.invalid/index.json' monolog/monolog
fcase "minimum-stability dev" "this project sets minimum-stability 'dev'; the check applies the Flex pin only with stable packages; not covered" '.["minimum-stability"] = "dev"' . '' monolog/monolog
fcase "symfony/symfony required" "this project requires symfony/symfony, which Flex treats apart from its pin; not covered" '.require["symfony/symfony"] = "8.1.*" | del(.conflict)' . '' monolog/monolog
fcase "--prefer-lowest" "--prefer-lowest with a Flex pin is not covered by the check" . . '' monolog/monolog --prefer-lowest
fcase "own conflict on a restricted split" "this project's composer.json already declares a conflict for symfony/console; the check cannot add the Flex pin to it; not covered" '.conflict["symfony/console"] = "<8.1.2"' . '' monolog/monolog
fcase "locked outside the pin" "composer.lock holds symfony/console v8.0.5, outside this project's Symfony pin 8.1.*; Flex keeps it and the check cannot; not covered" . '(.packages[] | select(.name == "symfony/console") | .version) = "v8.0.5"' '' monolog/monolog
FLEX_CURL=fail fcase "index not fetched" "the Symfony Flex index could not be fetched (curl: (6) Could not resolve host: raw.githubusercontent.com); the check needs it to apply this project's Symfony pin" . . '' monolog/monolog
FLEX_CURL=nosplits fcase "index without splits" "the Symfony Flex index could not be read: the index has no splits" . . '' monolog/monolog
FLEX_CURL=oddline fcase "index with an odd line" "the Symfony Flex index could not be read: the index lists symfony/console with versions the check does not understand" . . '' monolog/monolog
FLEX_CURL=notjson fcase "index not JSON" "the Symfony Flex index could not be read" . . '' monolog/monolog

# the bridge locked below 6.4 is kept by Flex and by the check
flexproj . '.packages += [{"name":"symfony/psr-http-message-bridge","version":"v2.3.1","type":"symfony-bridge","dist":{"type":"zip","url":"https://api.github.com/repos/symfony/psr-http-message-bridge/zipball/x"}}]'
# the checked tree keeps the bridge too, so the comparison after the install is equal
jq --slurpfile b "$P/composer.lock" '.packages += [$b[0].packages[] | select(.name == "symfony/psr-http-message-bridge")]' \
  "$SB/fx/flex-after.lock.json" > "$SB/fx/flex-after-bridge.lock.json"
cz "$SB/fx/flex-after-bridge.lock.json" 0
{ cat "$SB/spec-flex"; printf '1 symfony/psr-http-message-bridge v2.3.1\n2 symfony/psr-http-message-bridge v2.3.1\n'; } > "$SB/spec-flex-bridge"
stub_osv 0 "$SB/spec-flex-bridge"
run_add composer monolog/monolog
check "12 bridge locked at 2.3.1: runs" "[ \"\$ADD_RC\" = 0 ] && has \"\$PIN_NOTE\" \"\$ADD_OUT\""

# SYMFONY_REQUIRE in a project without Flex anywhere: nothing to apply
cd "$SB/work" && newproj "$P" "$HG_FIX/composer-project-before.lock.json" && cd "$P"
cz "$HG_FIX/composer-project-after.lock.json" 0
stub_osv 0 "$SB/spec-after-1"
stub_curl
SYMFONY_REQUIRE='8.1.*' run_add composer monolog/monolog
check "12 SYMFONY_REQUIRE, no Flex in the project: runs, no pin" "[ \"\$ADD_RC\" = 0 ] && ! has 'Symfony packages limited' \"\$ADD_OUT\""
check "12 SYMFONY_REQUIRE, no Flex in the project: no index fetched" 0 "$(stub_calls curl)"
check "12 SYMFONY_REQUIRE, no Flex: no conflict added" "null" "$(jq -r '.conflict' "$STUBS/composer.json.1" 2>/dev/null)"

# curl missing
flexproj
stub_reset curl
if no_real curl; then
  run_add composer monolog/monolog
  check "12 curl missing: exit 3, curl is not installed" "[ \"\$ADD_RC\" = 3 ] && has 'NOT CHECKED — curl is not installed' \"\$ADD_OUT\""
fi
cd "$SB/work" || exit 1
rm -rf "$P"

assert_tree_unchanged "$SB/work" "$SB/work.before"
check "nothing left in TMPDIR at the end" "" "$(ls "$SB/tmp")"
add_done
