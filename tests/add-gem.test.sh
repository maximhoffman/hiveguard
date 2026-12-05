#!/usr/bin/env bash
# add-gem.test.sh — bin/add-resolve-gem.sh through the real bin/safe-add and
# the real gate (plan T4, design D§5.4; the readings are critical core C).
#
# `gem` is a stub that prints a fixture for `install --explain` and only
# records for the real install; osv-scanner is a stub that also keeps a copy
# of the Gemfile.lock it was given. No real gem, no network, nothing outside
# the sandbox.
#
# Usage: bash tests/add-gem.test.sh
set -uo pipefail          # deliberately not -e: a failed check must not abort

# shellcheck source=add-helpers.sh
. "$(cd "$(dirname "$0")" && pwd)/add-helpers.sh"
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }
add_sandbox
# Safety: safe-add puts the machine's folders (/usr/bin holds a real gem on
# macOS) after the stubs on PATH, so a run without the stub gem would reach the
# real one. Every run_add here first makes sure the stub is in place.
eval "_hg_run_add_unguarded() $(declare -f run_add | tail -n +2)"
run_add() {
  if [ ! -x "$STUBS/gem" ]; then
    printf 'FAIL run_add without the stub gem in place (not run): %s\n' "$*"; FAILED=1
    ADD_RC=99; ADD_OUT=""; ADD_ERR=""
    return 0
  fi
  _hg_run_add_unguarded "$@"
}
mkdir -p "$SB/tmp" "$SB/fx"
export TMPDIR="$SB/tmp"
cd "$SB/work" || exit 1

RESOLVER="$HG_REPO/bin/add-resolve-gem.sh"
WHERE_LINE='checked: every gem this install would use — also the ones already installed, at the version that is installed.'

# --- stubs -----------------------------------------------------------------------
# gem_stub <fixture-or-empty> <exit> [<stderr-file>] [<sleep seconds>]
gem_stub() {
  stub_reset gem
  rm -f "$STUBS/gem.fixture" "$STUBS/gem.stderr" "$STUBS/gem.sleep" "$STUBS/gem.rc" "$STUBS/gem.tmpls" \
        "$STUBS/gem.envq" "$STUBS/gem.gemdir" "$STUBS/gem.installrc"
  [ -n "${1:-}" ] && cp "$1" "$STUBS/gem.fixture"
  printf '%s\n' "$2" > "$STUBS/gem.rc"
  [ -n "${3:-}" ] && cp "$3" "$STUBS/gem.stderr"
  [ -n "${4:-}" ] && printf '%s\n' "$4" > "$STUBS/gem.sleep"
  stub_script gem <<'EOF'
if [ "$2" = "--explain" ]; then
  [ -f "$_d/gem.sleep" ] && sleep "$(cat "$_d/gem.sleep")"
  [ -f "$_d/gem.fixture" ] && cat "$_d/gem.fixture"
  [ -f "$_d/gem.stderr" ] && cat "$_d/gem.stderr" >&2
  exit "$(cat "$_d/gem.rc")"
fi
# `gem env gemdir` (the folder the install would write to): recorded in
# gem.envq and answered from gem.gemdir; it is not counted as a call, so the
# numbering of the check and install calls stays as it is.
if [ "$1" = env ]; then
  printf '%s\n' "$*" >> "$_d/gem.envq"
  sed '$d' "$_d/gem.calls" > "$_d/gem.calls.t" && mv "$_d/gem.calls.t" "$_d/gem.calls"
  rm -f "$_d/gem.argv.$HG_STUB_CALL"
  _p=$((HG_STUB_CALL - 1))
  if [ -f "$_d/gem.argv.$_p" ]; then cp "$_d/gem.argv.$_p" "$_d/gem.argv"; else rm -f "$_d/gem.argv"; fi
  [ -f "$_d/gem.gemdir" ] && cat "$_d/gem.gemdir"
  exit 0
fi
[ -n "${TMPDIR:-}" ] && ls "$TMPDIR" > "$_d/gem.tmpls"
[ -f "$_d/gem.installrc" ] && exit "$(cat "$_d/gem.installrc")"
exit 0
EOF
}
# gem_dir <folder> [<install exit>]: what `gem env gemdir` answers, and the
# exit code of the real install (default 0); after gem_stub.
gem_dir() {
  printf '%s\n' "$1" > "$STUBS/gem.gemdir"
  printf '%s\n' "${2:-0}" > "$STUBS/gem.installrc"
}

# osv_copy <spec-file>: the scanner stub of add-helpers.sh, plus a copy of the
# lockfile it is asked about (-L #1) in $STUBS/lock.copy.
osv_copy() {
  rm -f "$STUBS/lock.copy" "$STUBS/osv-scanner.argv"
  stub_reset osv-scanner
  _stub_install osv-scanner "$(_osv_collect
    echo 'cp "$(sed -n 1p "$_d/osv.L")" "$_d/lock.copy"'
    _osv_serve "${2:-0}" "$1" "")"
}

mkspec() {  # file ; lines on stdin
  cat > "$1"
}

argv_eq() {  # file printf-format — exact comparison, trailing blank lines included
  printf "$2" | cmp -s - "$1"
}

has() {  # needle haystack — fixed-string containment
  case "$2" in *"$1"*) return 0 ;; *) return 1 ;; esac
}

# fixtures cut out of the probe logs that hold several outputs
sed -n '/^=== two gems/,$p' "$HG_FIX/gem-explain-current.txt" | sed 1d > "$SB/fx/current-two.txt"
sed -n '1,/^===/p' "$HG_FIX/gem-explain-platform.txt" | sed -n '/^Gems to install:/,/^===/p' | grep -v '^===' > "$SB/fx/platform-1.txt"
grep -v '^  weird$' "$HG_FIX/gem-explain-ambiguous.txt" > "$SB/fx/ambiguous-clean.txt"

snapshot_tree "$SB/work" "$SB/work.before"

# --- 1. clean tree, every gem of the explain list in the lockfile ----------------
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
mkspec "$SB/spec-sinatra" <<'EOF'
1 ruby2_keywords 0.0.5
1 mustermann 1.1.2
1 rack 2.2.26
1 rack-protection 2.0.0
1 tilt 2.9.0
1 sinatra 2.0.0
EOF
osv_copy "$SB/spec-sinatra"
run_add gem sinatra
check "clean tree: exit 0" 0 "$ADD_RC"
check "clean tree: checked and clean" "has 'checked and clean' \"\$ADD_OUT\""
check "clean tree: label" "has 'checking sinatra (gem) before installing' \"\$ADD_OUT\""
check "clean tree: count line" "has 'tree checked: 6 packages (gem)' \"\$ADD_OUT\""
check "where line (D§5.4, P7), verbatim" "has \"\$WHERE_LINE\" \"\$ADD_OUT\""
check "where line does not claim a split" "! has 'already installed packages were not checked' \"\$ADD_OUT\""
check "resolution call: install, --explain, the gem" "$(printf 'install\n--explain\nsinatra\n')" "$(cat "$STUBS/gem.argv.1")"
check "install call: the gem install line" "$(printf 'install\nsinatra\n')" "$(cat "$STUBS/gem.argv.2")"
check "install line printed" "has '→ installing: gem install sinatra' \"\$ADD_OUT\""
check "gem ran twice" 2 "$(stub_calls gem)"
check "every gem is a lockfile entry" 6 "$(grep -c '^    ' "$STUBS/lock.copy")"
check "lockfile entry: sinatra" "grep -q -F '    sinatra (2.0.0)' \"\$STUBS/lock.copy\""
check "lockfile entry: rack-protection" "grep -q -F '    rack-protection (2.0.0)' \"\$STUBS/lock.copy\""
check "lockfile is a GEM/specs block" "$(printf 'GEM\n  remote: https://rubygems.org/\n  specs:')" "$(sed -n 1,3p "$STUBS/lock.copy")"
check "the scanner was given a file named Gemfile.lock" "grep -q '^-L\$' \"\$STUBS/osv-scanner.argv\" && grep -q '/gem/Gemfile.lock\$' \"\$STUBS/osv-scanner.argv\""

# install environment (§2.2 rules 2, 8): nothing of the check reaches the install
check "install: no hiveguard temp folder in its environment" "! grep -q 'hiveguard-add' \"\$STUBS/gem.env\""
check "install: no hiveguard variable in its environment" "! grep -E -q '^(TMP|HG_[A-Z_]*|GATE_[A-Z_]*|TREE_[A-Z_]*|PROJ_[A-Z_]*|USER_ARGS|MGR)=' \"\$STUBS/gem.env\""
check "install: PATH has no temp folder" "! grep '^PATH=' \"\$STUBS/gem.env\" | grep -q 'hiveguard-add'"
check "install: cwd is the user's folder" "$SB/work" "$(cat "$STUBS/gem.cwd")"
check "install: temp folder was gone when it ran" "! grep -q 'hiveguard-add' \"\$STUBS/gem.tmpls\""
check "clean tree: resolves-again note (final fix wave B3)" "has 'gem resolves again at install; a release published since the check would not have been checked' \"\$ADD_OUT\""

# Every gem written to the lockfile must come back from the scanner (B2): the
# right count with one name swapped is not enough.
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
sed 's/^1 tilt 2.9.0$/1 not-tilt 2.9.0/' "$SB/spec-sinatra" > "$SB/spec-sinatra-swap"
osv_copy "$SB/spec-sinatra-swap"
run_add gem sinatra
check "scanner missed tilt, count still 6: exit 3" 3 "$ADD_RC"
check "… the missing name" "has \"did not see 'tilt'\" \"\$ADD_OUT\""
check "… gem ran once (no install)" 1 "$(stub_calls gem)"
sed 's/^1 tilt 2.9.0$/1 Tilt 2.9.0/' "$SB/spec-sinatra" > "$SB/spec-sinatra-case"
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
osv_copy "$SB/spec-sinatra-case"
run_add gem sinatra
check "names compared exactly (gem): 'Tilt' is not 'tilt', exit 3" 3 "$ADD_RC"
check "check call: gem is started with no variable of its own" "! grep -q 'hiveguard-add' \"\$STUBS/gem.argv.1\""

# --- 2. two headers (V7a/V7b): the repeated rack line is one entry ---------------
gem_stub "$HG_FIX/gem-explain-two-headers.txt" 0
mkspec "$SB/spec-two" <<'EOF'
1 rack 3.2.9
1 tilt 2.10.0
1 base64 0.2.0
1 rack-session 2.1.2
1 logger 1.6.0
1 rack-protection 4.2.2
1 mustermann 3.1.1
1 sinatra 4.2.2
EOF
osv_copy "$SB/spec-two"
run_add gem rack sinatra
check "two headers: exit 0" 0 "$ADD_RC"
check "two headers: label has both gems" "has 'checking rack, sinatra (gem)' \"\$ADD_OUT\""
check "two headers: every gem of both blocks, rack once" 8 "$(grep -c '^    ' "$STUBS/lock.copy")"
check "two headers: rack appears once" 1 "$(grep -c -F '    rack (3.2.9)' "$STUBS/lock.copy")"
check "two headers: second block's last gem is there" "grep -q -F '    sinatra (4.2.2)' \"\$STUBS/lock.copy\""
check "two headers: count line is the distinct number" "has 'tree checked: 8 packages (gem)' \"\$ADD_OUT\""
check "two headers: both gems on the install line" "$(printf 'install\nrack\nsinatra\n')" "$(cat "$STUBS/gem.argv.2")"
# the minimum is the number of distinct explain lines (8, not 9 lines, not readings)
head -7 "$SB/spec-two" > "$SB/spec-two-short"
osv_copy "$SB/spec-two-short"
gem_stub "$HG_FIX/gem-explain-two-headers.txt" 0
run_add gem rack sinatra
check "minimum = distinct lines: a scanner list of 7 for 8 gems is not checked" 3 "$ADD_RC"
check "minimum: NOT CHECKED printed" "has 'NOT CHECKED' \"\$ADD_OUT\""
check "minimum: install not run" 1 "$(stub_calls gem)"

# --- 3. ambiguous readings: every reading is an entry -----------------------------
gem_stub "$SB/fx/ambiguous-clean.txt" 0
mkspec "$SB/spec-amb" <<'EOF'
1 ruby2_keywords 0.0.5
1 http-2 1.3.0
1 nokogiri 1.19.7
1 sorbet-static-0.5.11000-universal-darwin 20
1 nokogiri 1.16.0
1 rack 2.2.26
1 google-protobuf 4.29.0
1 http 2
1 sorbet-static 0.5.11000
EOF
osv_copy "$SB/spec-amb"
run_add gem http-2 nokogiri
check "ambiguous: exit 0" 0 "$ADD_RC"
check "ambiguous: http-2 as the gem http-2 (1.3.0)" "grep -q -F '    http-2 (1.3.0)' \"\$STUBS/lock.copy\""
check "ambiguous: http-2-1.3.0 also as http (2)" "grep -q -F '    http (2)' \"\$STUBS/lock.copy\""
check "ambiguous: platform line gives the true pair" "grep -q -F '    nokogiri (1.19.7)' \"\$STUBS/lock.copy\""
check "ambiguous: second platform line, true pair" "grep -q -F '    nokogiri (1.16.0)' \"\$STUBS/lock.copy\""
check "ambiguous: a second digit segment is a reading too" "grep -q -F '    sorbet-static-0.5.11000-universal-darwin (20)' \"\$STUBS/lock.copy\""
check "ambiguous: and the first one" "grep -q -F '    sorbet-static (0.5.11000)' \"\$STUBS/lock.copy\""
check "ambiguous: more entries than lines" "[ \"\$(grep -c '^    ' \"\$STUBS/lock.copy\")\" -gt 7 ]"
# the minimum is the number of distinct pairs written (9), not of lines (7)
check "ambiguous: 9 pairs written, 9 listed → clean" "[ \"\$(grep -c '^    ' \"\$STUBS/lock.copy\")\" = 9 ] && has 'checked and clean' \"\$ADD_OUT\""
head -7 "$SB/spec-amb" > "$SB/spec-amb-short"
osv_copy "$SB/spec-amb-short"
gem_stub "$SB/fx/ambiguous-clean.txt" 0
run_add gem http-2 nokogiri
check "minimum: 7 listed for 9 pairs is not checked (the line count would pass)" 3 "$ADD_RC"

# the platform fixture (first block of the probe log)
gem_stub "$SB/fx/platform-1.txt" 0
mkspec "$SB/spec-plat" <<'EOF'
1 racc 1.7.3
1 nokogiri 1.19.7
EOF
osv_copy "$SB/spec-plat"
run_add gem nokogiri
check "platform fixture: exit 0" 0 "$ADD_RC"
check "platform fixture: true pair is an entry" "grep -q -F '    nokogiri (1.19.7)' \"\$STUBS/lock.copy\""
check "platform fixture: racc is an entry" "grep -q -F '    racc (1.7.3)' \"\$STUBS/lock.copy\""

# a line with no reading → not checked
gem_stub "$HG_FIX/gem-explain-ambiguous.txt" 0
osv_copy "$SB/spec-amb"
run_add gem http-2
check "line with no reading (weird): exit 3" 3 "$ADD_RC"
check "line with no reading: the unreadable reason" "has \"the output of 'gem install --explain' could not be read\" \"\$ADD_OUT\""
check "line with no reading: install not run" 1 "$(stub_calls gem)"
check "line with no reading: scanner not run" "[ ! -e \"\$STUBS/osv-scanner.argv\" ]"

# --- 4. P7 third state: an older installed rack is on the list -------------------
gem_stub "$HG_FIX/gem-explain-rack-installed-old.txt" 0
mkspec "$SB/spec-old" <<'EOF'
1 tilt 2.10.0
1 rack 3.0.0 GHSA-test-1234 9.8
1 base64 0.2.0
1 rack-session 2.1.2
1 logger 1.6.0
1 rack-protection 4.2.2
1 mustermann 3.1.1
1 sinatra 4.2.2
EOF
osv_copy "$SB/spec-old" 1
run_add gem sinatra
check "installed old rack: the pair is rack 3.0.0" "grep -q -F '    rack (3.0.0)' \"\$STUBS/lock.copy\""
check "installed old rack: not rack 3.2.9" "! grep -q -F '3.2.9' \"\$STUBS/lock.copy\""
check "installed old rack: a finding on it counts and stops" 1 "$ADD_RC"
check "installed old rack: the finding names rack@3.0.0" "has 'rack@3.0.0' \"\$ADD_OUT\""
check "installed old rack: nothing installed" 1 "$(stub_calls gem)"

# --- 5. header with no gem line, text before the header, binary, nothing --------
for t in "header-only:$HG_FIX/gem-explain-header-only.txt" "gem line before the header:$HG_FIX/gem-explain-gem-before-header.txt"; do
  gem_stub "${t#*:}" 0
  osv_copy "$SB/spec-sinatra"
  run_add gem sinatra
  check "${t%%:*}: exit 3" 3 "$ADD_RC"
  check "${t%%:*}: unreadable reason" "has \"the output of 'gem install --explain' could not be read\" \"\$ADD_OUT\""
  check "${t%%:*}: not clean" "! has 'checked and clean' \"\$ADD_OUT\""
  check "${t%%:*}: install not run" 1 "$(stub_calls gem)"
  check "${t%%:*}: scanner not run" "[ ! -e \"\$STUBS/osv-scanner.argv\" ]"
done
printf 'Gems to install:\n  rack-3.2.9\n\001\002\n' > "$SB/fx/ctrl.txt"
printf '\000\001\002\377\376 binary noise\n' > "$SB/fx/binary.txt"
printf 'Gems to install:\n   rack-3.2.9\n' > "$SB/fx/indent3.txt"
printf 'Gems to install:\n  rack-3.2.9 \n' > "$SB/fx/trailing-blank.txt"
printf 'Gems to install:\n  rack-3.2.9\r\n' > "$SB/fx/crlf.txt"
printf 'Gems to install:\n  ra(ck-3.2.9\n' > "$SB/fx/paren.txt"
printf 'ERROR:  something\n' > "$SB/fx/error-stdout.txt"
printf 'Gems to install:\n  rack-3.2.9\nERROR:  late\n' > "$SB/fx/late-error.txt"
for t in "binary noise:$SB/fx/binary.txt" "control character:$SB/fx/ctrl.txt" "three-blank indent:$SB/fx/indent3.txt" \
         "trailing blank:$SB/fx/trailing-blank.txt" "carriage return:$SB/fx/crlf.txt" "parenthesis in a name:$SB/fx/paren.txt" \
         "no header, an error text:$SB/fx/error-stdout.txt" "text after the list:$SB/fx/late-error.txt"; do
  gem_stub "${t#*:}" 0
  osv_copy "$SB/spec-sinatra"
  run_add gem rack
  check "unreadable (${t%%:*}): exit 3, not clean" "[ \"\$ADD_RC\" = 3 ] && ! has 'checked and clean' \"\$ADD_OUT\""
  check "unreadable (${t%%:*}): reason" "has \"could not be read\" \"\$ADD_OUT\""
  check "unreadable (${t%%:*}): install not run" 1 "$(stub_calls gem)"
done
gem_stub "" 0
osv_copy "$SB/spec-sinatra"
run_add gem rack
check "status checks: gem exits 0 and writes nothing → exit 3" 3 "$ADD_RC"
check "status checks: never a clean line" "! has 'checked and clean' \"\$ADD_OUT\""
check "status checks: reason" "has \"the output of 'gem install --explain' could not be read\" \"\$ADD_OUT\""

# --- 6. failures of the manager ------------------------------------------------
gem_stub "" 2 "$HG_FIX/gem-explain-error-two.txt"
run_add gem nope-nope
check "gem exits 2: exit 3" 3 "$ADD_RC"
check "gem exits 2: the first ERROR line is the reason" "has \"gem could not resolve the tree (exit 2): ERROR:  Could not find a valid gem 'nope-nope' (>= 0) in any repository\" \"\$ADD_OUT\""
check "gem exits 2: the second ERROR line is not" "! has 'Possible alternatives' \"\$ADD_OUT\""
check "gem exits 2: install not run" 1 "$(stub_calls gem)"
printf 'some noise\nlast words\n' > "$SB/fx/stderr-plain.txt"
gem_stub "" 3 "$SB/fx/stderr-plain.txt"
run_add gem rack
check "return codes: gem exits 3 → could not resolve the tree (exit 3)" "has 'gem could not resolve the tree (exit 3): last words' \"\$ADD_OUT\""
check "return codes: exit 3, not an internal reason" "[ \"\$ADD_RC\" = 3 ] && ! has 'internal' \"\$ADD_OUT\" && ! has 'nothing to check' \"\$ADD_OUT\""
gem_stub "" 1
run_add gem rack
check "gem exits 1 with no message: still exit 3, reason names the exit" "[ \"\$ADD_RC\" = 3 ] && has '(exit 1)' \"\$ADD_OUT\""

# time limit
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0 "" 47
HIVEGUARD_ADD_TIMEOUT=1 run_add gem sinatra
check "time limit: exit 3" 3 "$ADD_RC"
check "time limit: reason" "has 'resolving took longer than 1s' \"\$ADD_OUT\""
check "time limit: install not run (the check call may not even have started on a loaded machine)" "[ \"\$(stub_calls gem)\" -le 1 ]"
sleep 1
check "time limit: the stub's process is gone" "! pgrep -f 'sleep 47' >/dev/null 2>&1"

# gem is not installed: the resolver called directly with a PATH of system tools
# only (safe-add's own PATH would find the machine's real gem; none is run here)
check "manager missing: no gem at all on the PATH used" "[ -x \"\$SB/sysbin/bash\" ] && ! PATH=\"\$SB/sysbin\" \"\$SB/sysbin/bash\" -c 'command -v gem' >/dev/null 2>&1"
out="$(PATH="$SB/sysbin" HG_TIMEOUT=5 TMP="$SB/tmp" bash -c '
  . "$1/add-gate.sh"; . "$1/add-resolve-gem.sh"
  USER_ARGS=(rack); UNCHECKED_REASON=""
  hg_resolve_gem; echo "rc=$? reason=$UNCHECKED_REASON"' _ "$SB/bin" 2>&1)"
check "manager missing: return 1, 'gem is not installed'" "rc=1 reason=gem is not installed" "$out"

# --- 7. refusals of D§5.4 and the arguments -------------------------------------
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
osv_copy "$SB/spec-sinatra"
run_add gem foo.gem
check "foo.gem: exit 3" 3 "$ADD_RC"
check "foo.gem: reason" "has 'local .gem files are not covered' \"\$ADD_OUT\""
assert_not_run gem
run_add gem ./x/foo
check "./x/foo: exit 3, reason" "[ \"\$ADD_RC\" = 3 ] && has 'local .gem files are not covered' \"\$ADD_OUT\""
assert_not_run gem
run_add gem sinatra ./x/foo
check "a local path next to a gem: still not checked" 3 "$ADD_RC"
assert_not_run gem
run_add --allow-unchecked gem foo.gem
check "foo.gem with --allow-unchecked: the plain install runs" "[ \"\$ADD_RC\" = 0 ] && [ \"\$(cat \"\$STUBS/gem.argv\")\" = \"\$(printf 'install\nfoo.gem\n')\" ]"
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
run_add gem sinatra --no-explain
check "--no-explain would install during the check: refused" "[ \"\$ADD_RC\" = 3 ] && has \"'--no-explain' would install instead of checking\" \"\$ADD_OUT\""
assert_not_run gem
run_add gem -V
check "no gem named: usage, exit 2" "[ \"\$ADD_RC\" = 2 ] && has 'no gem named' \"\$ADD_ERR\""
assert_not_run gem

# hostile arguments: carried as one argv line, quoted not judged
touch "$SB/work/aXb" "$SB/work/a-b.txt"
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
osv_copy "$SB/spec-sinatra"
run_add gem sinatra 'a b*'
check "hostile (blank and *): one argv line each" "$(printf 'install\n--explain\nsinatra\na b*\n')" "$(cat "$STUBS/gem.argv.1")"
check "hostile: the label carries the word as typed" "has 'checking sinatra, a b* (gem)' \"\$ADD_OUT\""
check "hostile: the install carries it as one word" "$(printf 'install\nsinatra\na b*\n')" "$(cat "$STUBS/gem.argv.2")"
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
run_add gem sinatra ''
check "empty argument: carried as an empty argv line" "argv_eq \"\$STUBS/gem.argv.1\" 'install\n--explain\nsinatra\n\n'"
check "empty argument: no empty entry in the label" "has 'checking sinatra (gem)' \"\$ADD_OUT\""
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
run_add gem sinatra --
check "'--': carried" "$(printf 'install\n--explain\nsinatra\n--\n')" "$(cat "$STUBS/gem.argv.1")"
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
run_add gem sinatra "$(printf 'x\ny')"
check "newline in an argument: the label stays one line" "has 'checking sinatra, x?y (gem)' \"\$ADD_OUT\""
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
run_add gem sinatra --no-document --version '>= 2'
check "flags and a version pass through" "$(printf 'install\n--explain\nsinatra\n--no-document\n--version\n>= 2\n')" "$(cat "$STUBS/gem.argv.1")"
check "an option's value is not a gem name in the label" "has 'checking sinatra (gem)' \"\$ADD_OUT\""
rm -f "$SB/work/aXb" "$SB/work/a-b.txt"
assert_tree_unchanged "$SB/work" "$SB/work.before"

# --- 9. arguments and configuration the check cannot cover (Fable review C1, I1–I3) --
# refused <label> <reason> <args…>: exit 3 with the reason, gem never ran
refused() {
  local label="$1"
  WHY="$2"; shift 2
  gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
  osv_copy "$SB/spec-sinatra"
  run_add gem "$@"
  check "$label: exit 3 with the reason" "[ \"\$ADD_RC\" = 3 ] && has \"\$WHY\" \"\$ADD_OUT\""
  check "$label: gem never ran" "[ ! -e \"\$STUBS/gem.argv\" ]"
}
# allowed <label> <args…>: checked and clean, the arguments reached gem as typed
allowed() {
  local label="$1"; shift
  gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
  osv_copy "$SB/spec-sinatra"
  run_add gem "$@"
  EXPECT="$(printf 'install\n--explain\n'; printf '%s\n' "$@")"
  check "$label: checked and clean" "[ \"\$ADD_RC\" = 0 ] && has 'checked and clean' \"\$ADD_OUT\""
  check "$label: arguments reached gem as typed" "[ \"\$(cat \"\$STUBS/gem.argv.1\")\" = \"\$EXPECT\" ]"
}
# plan_ok <label> <args…>: the plan alone (a full run waits for the scanner,
# about 4 s each): status 0, the install command as typed, the label printed
plan_ok() {
  local label="$1"; shift
  PLAN="$(HG_CWD="$SB/work" bash -c '
    . "$1/add-gate.sh"; . "$1/add-resolve-gem.sh"; shift
    USER_ARGS=("$@"); UNCHECKED_REASON=""; INSTALL_ARGV=(); PKG_LABEL=""
    hg_plan_gem; echo "rc=$? argv=${INSTALL_ARGV[*]} label=$PKG_LABEL reason=$UNCHECKED_REASON"' _ "$SB/bin" "$@" 2>&1)"
  check "$label: the plan lets it through as typed" "[ \"\${PLAN%% label=*}\" = \"rc=0 argv=gem install $*\" ]"
}

# C1: --ignore-dependencies makes RubyGems 3.0 install before it reads --explain
IGN="'--ignore-dependencies' would make the check install the gem; not covered"
for w in --ignore-dependencies --ig --ignore-dep --IGNORE_DEPENDENCIES --Ign-D --i-d; do
  refused "C1 $w" "$IGN" sinatra "$w"
done
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
run_add --allow-unchecked gem sinatra --ignore-dependencies
check "C1 with --allow-unchecked: the plain install runs, once" "[ \"\$ADD_RC\" = 0 ] && [ \"\$(cat \"\$STUBS/gem.argv\")\" = \"\$(printf 'install\nsinatra\n--ignore-dependencies\n')\" ] && [ \"\$(stub_calls gem)\" = 1 ]"

# C1 from the configuration files RubyGems reads
RC="$HOME/.gemrc"
rcform="could not be read by the check; not covered"
printf 'install: --ignore-dependencies\n' > "$RC"
refused "~/.gemrc install:" "~/.gemrc sets default arguments for gem install ('--ignore-dependencies') that the check does not cover" sinatra
check "~/.gemrc: the hint" "has 'remove it from ~/.gemrc or pass it on the command line, then repeat' \"\$ADD_OUT\""
printf -- '---\n:sources:\n- https://rubygems.org/\n:verbose: true\ngem: --no-document\n' > "$RC"
allowed "~/.gemrc: the usual file" sinatra
printf '"install": "--no-document --user-install"\n  '"'"'gem'"'"' : -N # docs off\n:backtrace: false\n' > "$RC"
plan_ok "~/.gemrc: quoted keys and values, a comment" sinatra
printf 'gem: --no-document --source https://gems.example.org/\n' > "$RC"
refused "~/.gemrc gem: with a source" "~/.gemrc sets default arguments for gem install ('--source')" sinatra
printf ':install: --local\n' > "$RC"
refused "~/.gemrc :install: --local" "('--local')" sinatra
printf 'gem: "--ignore-dependencies"\n' > "$RC"
refused "~/.gemrc quoted value" "('--ignore-dependencies')" sinatra
printf 'gem: --document ri\n' > "$RC"
refused "~/.gemrc a separate value word" "('ri')" sinatra
for t in "a list:install:\n  - --ignore-dependencies\n" "a folded block:gem: >\n  --ignore-dependencies\n" \
         "a flow list:install: [--ignore-dependencies]\n" "a flow map:{\"install\": \"--ignore-dependencies\"}\n" \
         "an escaped key:\"inst\\\\x61ll\": --ignore-dependencies\n" "a byte-order mark:\357\273\277install: --ignore-dependencies\n" \
         "a continued value:gem: --no-document\n  --ignore-dependencies\n" "a merge key:base: &b\n  x: 1\n<<: *b\n" \
         "an anchored value:gem: *x\n"; do
  printf "${t#*:}" > "$RC"
  refused "~/.gemrc ${t%%:*}" "~/.gemrc $rcform" sinatra
done
printf ':sources:\n- https://gems.example.org/\n' > "$RC"
refused "~/.gemrc another source" "~/.gemrc names another gem source; not covered" sinatra
printf 'sources: [https://rubygems.org/]\n' > "$RC"
refused "~/.gemrc a flow source list" "~/.gemrc names another gem source; not covered" sinatra
printf ':sources:\n- https://rubygems.org\n- "https://gems.example.org/"\n' > "$RC"
refused "~/.gemrc a second source" "~/.gemrc names another gem source; not covered" sinatra
printf ':sources:\n- https://rubygems.org\n' > "$RC"
plan_ok "~/.gemrc rubygems.org without the slash" sinatra
printf 'gem: -N\n' > "$RC"; chmod 000 "$RC"
refused "~/.gemrc unreadable" "~/.gemrc $rcform" sinatra
chmod 600 "$RC"; rm -f "$RC"; mkdir "$RC"
refused "~/.gemrc a folder" "~/.gemrc $rcform" sinatra
rmdir "$RC"
# --norc, --config-file, GEMRC: the files RubyGems reads, no more and no fewer
printf 'install: --ignore-dependencies\n' > "$RC"
printf 'gem: --no-document\n' > "$HOME/good.gemrc"
printf 'gem: --clear-sources\n' > "$HOME/bad.gemrc"
plan_ok "--norc: ~/.gemrc is not read" sinatra --norc
allowed "--config-file replaces ~/.gemrc" sinatra --config-file "$HOME/good.gemrc"
plan_ok "--config-file= with a missing file: no user file at all" sinatra --config-file="$HOME/missing.gemrc"
rm -f "$RC"
refused "--config-file F: F is read" "~/bad.gemrc sets default arguments for gem install ('--clear-sources')" sinatra --config-file "$HOME/bad.gemrc"
refused "--config-file=F: F is read" "~/bad.gemrc sets default arguments" sinatra "--config-file=$HOME/bad.gemrc"
cp "$HOME/bad.gemrc" "$SB/work/rel.gemrc"
refused "--config-file relative to the current folder" "rel.gemrc sets default arguments" sinatra --config-file rel.gemrc
rm -f "$SB/work/rel.gemrc"
refused "--config-file shortened" "the option '--conf' is not known to the check" sinatra --conf "$HOME/good.gemrc"
refused "a line break naming --config-file" "names '--config-file' after a line break; not covered" sinatra "$(printf 'x\n--config-file=%s' "$HOME/bad.gemrc")"
GEMRC="$HOME/good.gemrc;$HOME/bad.gemrc" refused "GEMRC, ';' list" "~/bad.gemrc sets default arguments" sinatra
GEMRC=":$HOME/bad.gemrc" refused "GEMRC, ':' list" "~/bad.gemrc sets default arguments" sinatra
GEMRC="$HOME/bad.gemrc" plan_ok "GEMRC is not read under --norc" sinatra --norc
GEMRC="$HOME/good.gemrc" plan_ok "GEMRC with a good file" sinatra
rm -f "$HOME/good.gemrc" "$HOME/bad.gemrc"
# the system-wide file: the list is a constant of the resolver, replaced here
printf 'install: --ignore-dependencies\n' > "$SB/sysrc"
out="$(HG_CWD="$SB/work" GEMRC="" bash -c '
  . "$1/add-gate.sh"; . "$1/add-resolve-gem.sh"
  _HGR_GEM_SYSRC=("$2")
  USER_ARGS=(rack); UNCHECKED_REASON=""; UNCHECKED_HINT=""; INSTALL_ARGV=()
  hg_plan_gem; echo "rc=$? argv=${INSTALL_ARGV[*]} reason=$UNCHECKED_REASON"' _ "$SB/bin" "$SB/sysrc" 2>&1)"
check "system gemrc: refused by the plan, install command kept" "rc=1 argv=gem install rack reason=$SB/sysrc sets default arguments for gem install ('--ignore-dependencies') that the check does not cover" "$out"
check "system gemrc: the list names /etc/gemrc and the macOS system Ruby's" "grep -q '^_HGR_GEM_SYSRC=(.*/etc/gemrc.*/Library/Ruby/Site/gemrc' \"$RESOLVER\""

# I1: .gem files in the current folder outrank the registry unless --remote
touch "$SB/work/evil-1.0.gem"
refused "I1 a .gem file here" "this folder holds .gem files (evil-1.0.gem), which gem would use instead of the registry's; not covered" sinatra
check "I1 hint" "has 'run from another folder or add --remote' \"\$ADD_OUT\""
allowed "I1 with --remote" sinatra --remote
plan_ok "I1 with -r" sinatra -r
plan_ok "I1 with --rem in a cluster" -Nr sinatra
rm -f "$SB/work/evil-1.0.gem"
ln -s "$SB/nowhere" "$SB/work/link.GEM"
refused "I1 a dangling link, upper case" "this folder holds .gem files (link.GEM)" sinatra
rm -f "$SB/work/link.GEM"
LOCAL="lets gem take .gem files from this folder instead of the registry's; not covered"
for w in -l --local -b --both --Bo --lo -Nl; do refused "I1 $w" "$LOCAL" sinatra "$w"; done

# I2: the Gemfile form
GF="installing from a Gemfile (-g/--file) is not covered"
for w in -g -gGemfile --file --file=Gemfile --fi --FILE; do refused "I2 $w" "$GF" sinatra "$w"; done
RUBYGEMS_GEMDEPS=- refused "I2 RUBYGEMS_GEMDEPS" "RUBYGEMS_GEMDEPS is set" sinatra
RUBYGEMS_GEMDEPS= plan_ok "I2 RUBYGEMS_GEMDEPS empty" sinatra

# I3: sources on the command line; option values judged by their option
SRC="a gem source given on the command line is not covered: the check knows packages by their rubygems.org names"
refused "I3 --source URL" "$SRC" sinatra --source https://gems.example.org/
refused "I3 --source=URL" "$SRC" sinatra --source=https://gems.example.org/
refused "I3 -s URL" "$SRC" sinatra -s https://gems.example.org/
refused "I3 -sURL" "$SRC" sinatra -shttps://gems.example.org/
refused "I3 -Ns URL" "$SRC" sinatra -Ns https://gems.example.org/
refused "I3 --sou URL" "$SRC" sinatra --sou https://gems.example.org/
refused "I3 --clear-sources" "$SRC" sinatra --clear-sources
refused "I3 --clear" "$SRC" sinatra --clear
plan_ok "-p URL: a value with a slash is not a local file" sinatra -p http://proxy.example:3128
plan_ok "--http-proxy=URL" sinatra --http-proxy=http://proxy.example:3128
plan_ok "-i DIR" sinatra -i /tmp/gems
plan_ok "--install-dir DIR" sinatra --install-dir ./vendor/gems
plan_ok "--document TYPES" sinatra --document ri
plan_ok "-v and --platform" sinatra -v 2.0.0 --platform ruby
check "-v and --platform: values are not gem names" "[ \"\${PLAN#*label=}\" = \"sinatra reason=\" ]"
allowed "build arguments after --" sinatra -- --with-opt-dir=/opt/x ./x.gem
refused "unknown long option" "the option '--frobnicate' is not known to the check" sinatra --frobnicate
refused "unknown short option" "the option '-m' is not known to the check" sinatra -m
refused "unknown short option in a cluster" "the option '-x' is not known to the check" sinatra -Nx
refused "ambiguous --d" "the option '--d' is not known to the check" sinatra --d
refused "a value for a switch that takes none" "the option '--explain' is not known to the check" sinatra --explain=x
refused "a local path after an option value" "local .gem files are not covered" sinatra -v 1.0 ./x/foo

# --- second review round (N1, T1–T4, N4) ------------------------------------
# N1: libyaml ends a comment at a lone CR, NEL, LS or PS, so the byte rule
# reads every line, comments included. CRLF line ends are read as LF.
for t in "CR:\r" "NEL:\302\205" "LS:\342\200\250" "PS:\342\200\251"; do
  printf "# note${t#*:}install: --ignore-dependencies\n" > "$RC"
  refused "N1 a comment ended by ${t%%:*} hides install:" "~/.gemrc $rcform" sinatra
  printf "# note${t#*:}:sources: [https://gems.example.org/]\n" > "$RC"
  refused "N1 a comment ended by ${t%%:*} hides :sources:" "~/.gemrc $rcform" sinatra
done
printf 'gem: --no-document\r\n:sources:\r\n- https://rubygems.org/\r\n' > "$RC"
plan_ok "T3 CRLF line ends are read as LF" sinatra
printf 'gem: --no-document\r\ninstall: --ignore-dependencies\r\n' > "$RC"
refused "T3 CRLF with a bad switch" "~/.gemrc sets default arguments for gem install ('--ignore-dependencies')" sinatra
printf 'gem:\t--no-document\t--ignore-dependencies\n' > "$RC"
refused "T3 tabs between the words" "('--ignore-dependencies')" sinatra
printf '\tinstall: --ignore-dependencies\n' > "$RC"
refused "T3 a tab before the key" "('--ignore-dependencies')" sinatra
printf '":sources":\n- https://gems.example.org/\n' > "$RC"
refused "T3 a quoted :sources: key" "~/.gemrc names another gem source; not covered" sinatra
# T1: a document marker followed by content
printf -- '--- {install: --ig}\n' > "$RC"
refused "T1 '--- {install: --ig}'" "~/.gemrc $rcform" sinatra
printf -- '--- x\n' > "$RC"
refused "T1 '--- x'" "~/.gemrc $rcform" sinatra
rm -f "$RC"
# T2: an option with an optional value leaves a following option alone
refused "T2 -p --ig" "$IGN" sinatra -p --ig
refused "T2 --document --ig" "$IGN" sinatra --document --ig
refused "T2 --http-proxy --ig" "$IGN" sinatra --http-proxy --ig
refused "T2 -g --ig: the Gemfile is refused first" "$GF" sinatra -g --ig
# T4: shortened --no-explain
refused "T4 --no-ex" "'--no-explain' would install instead of checking" sinatra --no-ex
refused "T4 --n" "'--no-explain' would install instead of checking" sinatra --n
# N4: a lone '-' is a value for an optional-value option, as optparse takes it
plan_ok "N4 '-p -' takes '-' as the proxy" sinatra -p -
check "N4 '-p -': the label is the gem only" "[ \"\${PLAN#*label=}\" = \"sinatra reason=\" ]"
plan_ok "N4 '--document -' takes '-' as the types" sinatra --document -
check "N4 '--document -': the label is the gem only" "[ \"\${PLAN#*label=}\" = \"sinatra reason=\" ]"
plan_ok "N4 a lone '-' elsewhere is a gem name" sinatra -
check "N4 a lone '-' elsewhere: in the label" "[ \"\${PLAN#*label=}\" = \"sinatra, - reason=\" ]"
PLAN="$(HG_CWD="$SB/work" bash -c '
  . "$1/add-gate.sh"; . "$1/add-resolve-gem.sh"; shift
  USER_ARGS=("$@"); UNCHECKED_REASON=""; INSTALL_ARGV=(); PKG_LABEL=""
  hg_plan_gem; echo "rc=$? label=$PKG_LABEL"' _ "$SB/bin" --ig sinatra --frobnicate rack 2>&1)"
check "N4 the label keeps the gem names after refused options" "rc=1 label=sinatra, rack" "$PLAN"

# M1: the header is matched exactly
printf 'Gems to install:\n  rack-3.2.9\nGems to install:  evil-1.0\n' > "$SB/fx/m1-after.txt"
printf 'Gems to install: x\n  evil-1.0\nGems to install:\n  rack-3.2.9\n' > "$SB/fx/m1-first.txt"
for t in "a header with text after the list:$SB/fx/m1-after.txt" "a first line with text after the header:$SB/fx/m1-first.txt"; do
  gem_stub "${t#*:}" 0
  osv_copy "$SB/spec-sinatra"
  run_add gem rack
  check "M1 ${t%%:*}: unreadable, install not run" "[ \"\$ADD_RC\" = 3 ] && has 'could not be read' \"\$ADD_OUT\" && [ \"\$(stub_calls gem)\" = 1 ]"
done
# M2: the minimum is the number of distinct pairs written to the lockfile
printf 'Gems to install:\n  nokogiri-1.16.0-arm64-darwin\n  nokogiri-1.16.0\n' > "$SB/fx/m2-plat.txt"
printf '1 nokogiri 1.16.0\n' > "$SB/spec-m2-plat"
gem_stub "$SB/fx/m2-plat.txt" 0
osv_copy "$SB/spec-m2-plat"
run_add gem nokogiri
check "M2 two lines, one pair, one listed: clean" "[ \"\$ADD_RC\" = 0 ] && has 'checked and clean' \"\$ADD_OUT\""
printf 'Gems to install:\n  http-2-1.0.0\n' > "$SB/fx/m2-http.txt"
printf '1 http 2\n1 http-2 1.0.0\n' > "$SB/spec-m2-http"
gem_stub "$SB/fx/m2-http.txt" 0
osv_copy "$SB/spec-m2-http"
run_add gem http-2
check "M2 one line, two pairs, both listed: clean" "[ \"\$ADD_RC\" = 0 ] && has 'checked and clean' \"\$ADD_OUT\""
head -1 "$SB/spec-m2-http" > "$SB/spec-m2-http1"
gem_stub "$SB/fx/m2-http.txt" 0
osv_copy "$SB/spec-m2-http1"
run_add gem http-2
check "M2 one line, two pairs, one listed: not checked" 3 "$ADD_RC"
# M3: bytes outside ASCII under a UTF-8 locale — refused, no tool warning on stderr
printf 'Gems to install:\n  rack-3.2.9\377\n' > "$SB/fx/m3-bad.txt"
printf 'Gems to install:\n  r\320\260ck-3.2.9\n' > "$SB/fx/m3-cyr.txt"
for t in "an invalid byte:$SB/fx/m3-bad.txt" "a Cyrillic letter:$SB/fx/m3-cyr.txt"; do
  gem_stub "${t#*:}" 0
  osv_copy "$SB/spec-sinatra"
  LC_ALL=en_US.UTF-8 run_add gem rack
  check "M3 ${t%%:*}: unreadable" "[ \"\$ADD_RC\" = 3 ] && has 'could not be read' \"\$ADD_OUT\""
  # the raw file: run_add's colour strip itself fails on such bytes under UTF-8
  check "M3 ${t%%:*}: no tool warning on stderr" "! env LC_ALL=C grep -E -i -q 'awk|sort|grep|illegal|byte|conversion|towc' \"\$SB/add.err\""
done
assert_tree_unchanged "$SB/work" "$SB/work.before"

# --- 10. a gem folder the user cannot write to (macOS live run, open item 2) ----
# System Ruby keeps its gems under /Library/Ruby/Gems/2.6.0, which only root may
# write: the check passes, the install fails. A failed checked install then gets
# one hint line; the command is never changed (no flag added, no sudo).
rm -f "$HOME/.gemrc"
RO="$SB/ro-ruby/Gems/2.6.0"
RW="$SB/rw-ruby/Gems/2.6.0"
mkdir -p "$RO" "$RW"
chmod 555 "$RO" "$SB/ro-ruby/Gems" "$SB/ro-ruby"
HINT_START="the check passed; the install failed — Ruby's gem folder"
HINT_END="is not writable by you: repeat with --user-install, or use a Ruby of your own (rbenv, Homebrew)"
# ro_run <label> <hint|none> <gem folder> <install exit> <args…>
ro_run() {
  local label="$1" want="$2" dir="$3" irc="$4" shown
  shift 4
  gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
  gem_dir "$dir" "$irc"
  osv_copy "$SB/spec-sinatra"
  run_add gem "$@"
  if [ "$irc" = 0 ]; then check "$label: exit 0" 0 "$ADD_RC"; else check "$label: exit 4" 4 "$ADD_RC"; fi
  if [ "$want" = hint ]; then
    shown="$dir"
    case "$shown" in "$HOME"/*) shown="~/${shown#"$HOME"/}" ;; esac
    check "$label: the hint line" 1 "$(printf '%s\n' "$ADD_OUT" | grep -c -F -x -- "  $HINT_START ($shown) $HINT_END")"
  else
    check "$label: no hint" "! has 'is not writable by you' \"\$ADD_OUT\""
  fi
  EXPECT="$(printf 'install\n'; printf '%s\n' "$@")"
  check "$label: the install ran as typed (nothing added)" "[ \"\$(cat \"\$STUBS/gem.argv.2\")\" = \"\$EXPECT\" ]"
}
ro_run "unwritable gem folder, install fails" hint "$RO" 1 sinatra
check "… the failure line comes first" "[ \"\$(printf '%s\n' \"\$ADD_OUT\" | grep -n -F 'install failed (gem install sinatra exit 1)' | cut -d: -f1)\" -lt \"\$(printf '%s\n' \"\$ADD_OUT\" | grep -n -F 'is not writable by you' | cut -d: -f1)\" ]"
check "… the folder was asked of gem itself" "[ \"\$(cat \"\$STUBS/gem.envq\")\" = 'env gemdir' ]"
check "… no sudo anywhere" "! has 'sudo' \"\$ADD_OUT\""
ro_run "unwritable gem folder, install succeeds" none "$RO" 0 sinatra
ro_run "writable gem folder, install fails" none "$RW" 1 sinatra
ro_run "a gem folder not made yet, under an unwritable one" hint "$RO/sub" 1 sinatra
ro_run "--user-install" none "$RO" 1 sinatra --user-install
check "--user-install: gem env not asked" "[ ! -e \"\$STUBS/gem.envq\" ]"
ro_run "--user (an abbreviation of --user-install)" none "$RO" 1 sinatra --user
ro_run "--user-install, then --no-user-install" hint "$RO" 1 sinatra --user-install --no-user-install
ro_run "--install-dir=<folder>" none "$RO" 1 sinatra "--install-dir=$SB/gemhere"
ro_run "-i <folder>" none "$RO" 1 sinatra -i "$SB/gemhere"
ro_run "--norc (gem env would read another gemrc)" none "$RO" 1 sinatra --norc
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
printf '1\n' > "$STUBS/gem.installrc"
osv_copy "$SB/spec-sinatra"
run_add gem sinatra
check "gem env gives no folder, install fails: exit 4, no hint" "[ \"\$ADD_RC\" = 4 ] && ! has 'is not writable by you' \"\$ADD_OUT\""
printf 'install: --user-install\n' > "$HOME/.gemrc"
ro_run "~/.gemrc sets --user-install" none "$RO" 1 sinatra
rm -f "$HOME/.gemrc"
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
gem_dir "relative/gems" 1
osv_copy "$SB/spec-sinatra"
run_add gem sinatra
check "a relative folder from gem env is not judged: no hint" "[ \"\$ADD_RC\" = 4 ] && ! has 'is not writable by you' \"\$ADD_OUT\""
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
gem_dir "$RO" 1
run_add --allow-unchecked gem sinatra --ignore-dependencies
check "--allow-unchecked install fails: exit 4, no hint (the check did not pass)" "[ \"\$ADD_RC\" = 4 ] && ! has 'is not writable by you' \"\$ADD_OUT\""
chmod 755 "$SB/ro-ruby" "$SB/ro-ruby/Gems" "$RO"
assert_tree_unchanged "$SB/work" "$SB/work.before"

# --- 7c. hiveguard's list of compromised packages (design 16.6 c) ----------------------------------------
# Ecosystem rubygems: names in lower case, versions as written; the pairs of
# the Gemfile.lock the scanner reads. A hit stops the install (exit 1).
GCAT="$SB/gcat"; mkdir -p "$GCAT"; export HIVEGUARD_COMPROMISED="$GCAT"
gcat() {  # package version…
  local p="$1"; shift
  jq -n --arg p "$p" '{schema_version: "0.2.0", entries: [{id: "x", ecosystem: "rubygems", package: $p, versions: $ARGS.positional}]}' --args "$@" > "$GCAT/a.json"
}
G_NOTE="note: hiveguard compared the checked versions with its list of compromised packages (1 entry for RubyGems in $GCAT: 1 own file)"
gcat Rack 2.2.26
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
osv_copy "$SB/spec-sinatra"
run_add gem sinatra
check "7c catalogue hit (Rack, a dependency): exit 1" 1 "$ADD_RC"
check "7c the hit line" "has \"  ✖ rack@2.2.26 is on hiveguard's list of compromised packages ($GCAT/a.json)\" \"\$ADD_OUT\""
check "7c the note" "has \"\$G_NOTE\" \"\$ADD_OUT\""
check "7c the resolves-again note stays" "has 'gem resolves again at install; a release published since the check would not have been checked' \"\$ADD_OUT\""
check "7c gem ran once (no install)" 1 "$(stub_calls gem)"
gcat rack v2.2.26 2.2.25
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
osv_copy "$SB/spec-sinatra"
run_add gem sinatra
check "7c v2.2.26 is not 2.2.26 for gems: exit 0" 0 "$ADD_RC"
check "7c … the note" "has \"\$G_NOTE\" \"\$ADD_OUT\""
gcat sinatra '*'
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
osv_copy "$SB/spec-sinatra"
run_add --force gem sinatra
check "7c \"*\" with --force: installed, exit 0" 0 "$ADD_RC"
check "7c … the hit line" "has \"  ✖ sinatra@2.0.0 is on hiveguard's list\" \"\$ADD_OUT\""
export HIVEGUARD_COMPROMISED="$SB/nocat"
gem_stub "$HG_FIX/gem-explain-sinatra.txt" 0
osv_copy "$SB/spec-sinatra"
run_add gem sinatra
check "7c no catalogue: exit 0" 0 "$ADD_RC"
G_NOCAT="note: hiveguard's list of compromised packages was not consulted (there is no list folder at $SB/nocat yet: run \`hiveguard list update\`, or put your own files there)"
check "7c … the not-consulted note" "has \"\$G_NOCAT\" \"\$ADD_OUT\""
unset HIVEGUARD_COMPROMISED

# --- 8. the file itself: names and state (§2.2 rules 2, 3) -----------------------
sed 's/^[[:space:]]*#.*//' "$RESOLVER" > "$SB/resolver.nocomment"
bad_fn="$(grep -E '^[A-Za-z_][A-Za-z0-9_]*[[:space:]]*\(\)' "$SB/resolver.nocomment" | sed 's/[[:space:]]*().*//' \
  | grep -v -E '^(hg_plan_gem|hg_resolve_gem|_hgr_gem_[A-Za-z0-9_]*)$' || true)"
check "names: every function is hg_plan_gem, hg_resolve_gem or _hgr_gem_*" "" "$bad_fn"
check "names: both functions are defined" "grep -q '^hg_plan_gem()' \"$RESOLVER\" && grep -q '^hg_resolve_gem()' \"$RESOLVER\""
bad_cmd="$(grep -E '(^|[;&|(][[:space:]]*)(export|declare -x|exit|hg_exit|trap|umask|shopt|eval|cd|pushd|popd|ulimit|exec|unset|set [-+])([[:space:]]|$)' "$SB/resolver.nocomment" || true)"
check "state: no export, exit, trap, cd, eval, set, … as a command" "" "$bad_cmd"
bad_top="$(grep -E '^[^[:space:]}#]' "$SB/resolver.nocomment" | grep -v -E '^(_hgr_gem_[A-Za-z0-9_]*\(\)|hg_(plan|resolve)_gem\(\)|_HGR_GEM_[A-Z_]*=)' || true)"
check "names: nothing at the top level but functions and _HGR_GEM_ constants" "" "$bad_top"
bad_asg="$(grep -E '^[[:space:]]*(PATH|IFS|HOME|TMPDIR|LC_[A-Z]*|LANG|TMP|MGR|USER_ARGS|_HG_[A-Z_]*|_HGP_[A-Z_]*|HG_[A-Z_]*|GATE_[A-Z_]*|_V_[A-Z_]*|PROJ_[A-Z_]*|RED|GRN|YEL|DIM|BLD|NC)(\[[^]]*\])?\+?=' "$SB/resolver.nocomment" || true)"
check "names: no assignment to a name the main script owns" "" "$bad_asg"
check "rule 7: the manager call goes through run_bounded" "grep -q 'run_bounded \"\$HG_TIMEOUT\" \"\$out\" \"\$err\" gem install --explain \"\${USER_ARGS\[@\]}\"' \"$RESOLVER\""
check "rule 7: the gem folder query goes through run_bounded" "grep -q 'run_bounded \"\$HG_TIMEOUT\" \"\$out\" \"\$err\" gem env gemdir ' \"$RESOLVER\""
check "bash -n" "bash -n \"$RESOLVER\""

add_done
