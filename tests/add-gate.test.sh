#!/usr/bin/env bash
# add-gate.test.sh — bin/add-gate.sh: the gate (design D§3), the bounded run,
# the retries (D§2.5) and the resolver helpers (plan §2.3, task T1).
#
# Tests 1–28 are the acceptance table of plan T1, numbered as there; the
# extra tests (x1…) cover the helpers and edges found while building.
#
# Fully offline: osv-scanner is a stub on a PATH that holds only the stubs and
# links to system tools (no real scanner, no manager). Isolated HOME; nothing
# outside the sandbox is written.
#
# Usage: bash tests/add-gate.test.sh
set -uo pipefail          # deliberately not -e: a failed check must not abort

# shellcheck source=add-helpers.sh
. "$(cd "$(dirname "$0")" && pwd)/add-helpers.sh"
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }
add_sandbox
GATE="$SB/bin/add-gate.sh"
FIX="$HG_FIX"

RUN=0
new_run() {  # a fresh run folder and the default hand-over: one npm lock, minimum 3
  RUN=$((RUN + 1))
  TMP="$SB/run$RUN"
  mkdir -p "$TMP/npm/proj" "$TMP/npm/before"
  LOCK="$TMP/npm/proj/package-lock.json"
  printf '{"lockfileVersion":3,"run":%s}\n' "$RUN" > "$LOCK"
  TREE_LOCKS=("$LOCK"); TREE_MIN=(3); TREE_BASE=(""); TREE_BASE_SUM=("")
  TREE_NAMES=(); TREE_SKIP=(); TREE_FOLD=exact
  unset PROJ_COPY
  HG_TIMEOUT=30
  GPATH="$HG_TEST_PATH"
  stub_reset osv-scanner
  SPEC="$TMP/spec"; : > "$SPEC"
}
sha() { shasum -a 256 < "$1" | cut -c1-64; }
mk_base() {  # a valid baseline for lock 1
  BASE="$TMP/npm/before/package-lock.json"
  printf '{"lockfileVersion":3,"before":%s}\n' "$RUN" > "$BASE"
  TREE_BASE=("$BASE"); TREE_BASE_SUM=("$(sha "$BASE")")
}
spec() { printf '%s\n' "$@" > "$SPEC"; }

gate() {  # hg_gate_scan as safe-add will run it: sourced, set -euo pipefail
  rm -f "$SB"/g.*
  (
    set -euo pipefail
    PATH="$GPATH"; export PATH
    unset UNCHECKED_REASON
    # shellcheck disable=SC1090
    . "$GATE"
    rc=0; hg_gate_scan > "$SB/g.out" 2> "$SB/g.err" || rc=$?
    printf '%s' "$rc" > "$SB/g.rc"
    printf '%s' "${UNCHECKED_REASON:-}" > "$SB/g.reason"
    printf '%s' "${GATE_COUNT:-}" > "$SB/g.count"
    printf '%s' "${GATE_PREEXISTING:-}" > "$SB/g.pre"
    printf '%s' "${GATE_STDLIB-unset}" > "$SB/g.stdlib"
    if [ -n "${GATE_JSON:-}" ] && [ -f "$GATE_JSON" ]; then cp "$GATE_JSON" "$SB/g.json"; fi
  )
  G_RC="$(cat "$SB/g.rc" 2>/dev/null || echo none)"
  G_WHY="$(cat "$SB/g.reason" 2>/dev/null)"
  G_COUNT="$(cat "$SB/g.count" 2>/dev/null)"
  G_PRE="$(cat "$SB/g.pre" 2>/dev/null)"
  G_STD="$(cat "$SB/g.stdlib" 2>/dev/null)"
  G_ERR="$(cat "$SB/g.err" 2>/dev/null)"
  G_CALLS="$(stub_calls osv-scanner)"
  if [ -f "$SB/g.json" ]; then
    G_PKGS="$(jq -r '[.results[].packages[] | "\(.package.name)@\(.package.version)"] | sort | join(",")' "$SB/g.json")"
  else
    G_PKGS="(no filtered copy)"
  fi
}
INTERNAL="internal: resolver handed over an invalid tree"

# --- 1: exit 0, all listed, no findings ---------------------------------------
new_run; spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 0 "$SPEC"; gate
check "1 accepted" 0 "$G_RC"
check "1 count is the three packages" 3 "$G_COUNT"
check "1 filtered copy is empty" "" "$G_PKGS"
check "1 nothing pre-existing" 0 "$G_PRE"
check "1 one scanner call" 1 "$G_CALLS"

# --- 2: exit 1, one finding ---------------------------------------------------
new_run; spec "1 a 1.0.0" "1 b 2.0.0 GHSA-b-1 7.5" "1 c 3.0.0"; stub_osv 1 "$SPEC"; gate
check "2 accepted" 0 "$G_RC"
check "2 filtered copy holds exactly the finding" "b@2.0.0" "$G_PKGS"
check "2 count is the whole tree" 3 "$G_COUNT"

# --- 3: refused three times -------------------------------------------------
REFUSED_ERR="$SB/403.err"
cat > "$REFUSED_ERR" <<'EOF'
Starting filesystem walk for root: /
Scanned /x/package-lock.json file and found 4 packages
Error during extraction: (extracting as vulnmatch/osvdev) client error: status="403 Forbidden" body=<!DOCTYPE html><html lang=en><title>Error 403 (Forbidden)!!1</title>
<p>Your client does not have permission to get URL <code>/v1/querybatch</code> from this server.
EOF
# The address family probe that follows a recognised refusal (osv-refusal.sh):
# curl is a stub answering 403 over IPv4 and 200 over IPv6, never the network.
stub_curl_family() {
  stub_reset curl
  stub_script curl <<'EOF'
code=000
for a in "$@"; do case "$a" in -4) code=403 ;; -6) code=200 ;; esac; done
printf '%s' "$code"
EOF
}
REFUSED_WHY="OSV refused this network address (HTTP 403 from api.osv.dev). This usually comes from a VPN or proxy exit address: turn it off or exclude api.osv.dev, then run again. Over IPv6 OSV answers; over IPv4 it refuses. (3 attempts)"
new_run; TREE_MIN=(4); stub_curl_family; stub_osv 127 "$FIX/osv-failed-403.json" "$REFUSED_ERR"; gate
check "3 rejected" 1 "$G_RC"
check "3 reason says the address was refused, with the probe line" "$REFUSED_WHY" "$G_WHY"
check "3 no '<' in the reason" '! printf "%s" "$G_WHY" | grep -q "<"'
check "3 scanner called 3 times" 3 "$G_CALLS"
check "3 the probe ran once (two curl calls)" 2 "$(stub_calls curl)"
check "3 the probe sent only the fixed query" \
  '{"package":{"name":"lodash","ecosystem":"npm"},"version":"4.17.20"}' \
  "$(grep -A1 -x -e '--data' "$STUBS/curl.argv.1" | tail -n 1)"

# 3b: the same refusal with no curl on the PATH: still the plain reason.
new_run; TREE_MIN=(4); stub_reset curl; stub_osv 127 "$FIX/osv-failed-403.json" "$REFUSED_ERR"; gate
check "3b rejected" 1 "$G_RC"
check "3b reason without a probe" "OSV refused this network address (HTTP 403 from api.osv.dev). This usually comes from a VPN or proxy exit address: turn it off or exclude api.osv.dev, then run again. Which address family OSV answers was not tested: curl is not available. (3 attempts)" "$G_WHY"

# 3c: a 403 that is not Google's page for an OSV path keeps the old reason, no probe.
printf 'Error during extraction: client error: status="403 Forbidden" body={"code":7}\n' > "$SB/403plain.err"
new_run; TREE_MIN=(4); stub_curl_family; stub_osv 127 "$FIX/osv-failed-403.json" "$SB/403plain.err"; gate
check "3c reason" "the vulnerability service (OSV) refused the request: HTTP 403 Forbidden (3 attempts)" "$G_WHY"
check "3c no probe" 0 "$(stub_calls curl)"
check "3 retry lines 2 and 3 on stderr" 2 "$(printf '%s\n' "$G_ERR" | grep -c -E 'refused the request \(HTTP 403\) — retrying \((2|3) of 3\)…')"
check "3 the fixture was served with the real lock path" \
  "$LOCK" "$(jq -r '.results[0].source.path' "$TMP/gate/scan.3.out")"

# --- 4: refused once, then a good answer ------------------------------------
new_run; spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"
stub_curl_family; stub_osv_seq 127 "$FIX/osv-failed-403.json" "$REFUSED_ERR" 0 "$SPEC" ""; gate
check "4 accepted after a retry" 0 "$G_RC"
check "4 no probe after a good answer" 0 "$(stub_calls curl)"
check "4 two scanner calls" 2 "$G_CALLS"
check "4 exactly one retrying line" 1 "$(printf '%s\n' "$G_ERR" | grep -c 'retrying')"
check "4 it is (2 of 3)" 1 "$(printf '%s\n' "$G_ERR" | grep -c 'retrying (2 of 3)…')"

# --- 5: exit 127, not service-looking ---------------------------------------
printf 'open /x/package-lock.json: no such file\n' > "$SB/nsf.err"
new_run; spec "1 a 1.0.0"; stub_osv 127 "$SPEC" "$SB/nsf.err"; gate
check "5 rejected" 1 "$G_RC"
check "5 one call" 1 "$G_CALLS"
check "5 reason" "the scanner could not check the tree (exit 127): open /x/package-lock.json: no such file" "$G_WHY"

# --- 6: fewer packages than the minimum --------------------------------------
new_run; TREE_MIN=(5); spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 0 "$SPEC"; gate
check "6 rejected" 1 "$G_RC"
check "6 reason" "the scanner read fewer packages than were resolved (3 of 5)" "$G_WHY"
new_run; TREE_MIN=(3); spec "1 a 1.0.0" "1 a 1.0.0" "1 b 2.0.0"; stub_osv 0 "$SPEC"; gate
check "6 a package listed twice counts once" "the scanner read fewer packages than were resolved (2 of 3)" "$G_WHY"

# --- 7: packages listed under a different path -------------------------------
new_run; spec "/elsewhere/package-lock.json a 1.0.0" "/elsewhere/package-lock.json b 2.0.0" \
  "/elsewhere/package-lock.json c 3.0.0"; stub_osv 0 "$SPEC"; gate
check "7 rejected (rule 3)" "the scanner read fewer packages than were resolved (0 of 3)" "$G_WHY"

# --- 8: required names and folding ------------------------------------------
new_run; TREE_NAMES=(left-pad); spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 0 "$SPEC"; gate
check "8 required name absent → rejected" "the scanner did not see 'left-pad' in the resolved tree" "$G_WHY"
fold_case() {  # fold asked listed expected-rc
  new_run; TREE_FOLD="$1"; TREE_NAMES=("$2"); TREE_MIN=(2)
  spec "1 $3 1.0.0" "1 other 1.0.0"; stub_osv 0 "$SPEC"; gate
  check "8 fold $1: '$2' asked, '$3' listed → rc $4" "$4" "$G_RC"
}
fold_case pep503 Foo_Bar.baz foo-bar-baz 0
fold_case cargo  Foo_Bar.baz foo-bar-baz 1
fold_case lower  Foo_Bar.baz foo-bar-baz 1
fold_case exact  Foo_Bar.baz foo-bar-baz 1
fold_case lower  Foo foo 0
fold_case cargo  Foo_Bar foo-bar 0
fold_case exact  Foo foo 1
fold_case exact  foo foo 0

# --- 9: stdout empty / not JSON / JSON without results ------------------------
new_run; : > "$SB/empty.out"; stub_tool osv-scanner 0 "$SB/empty.out"; gate
check "9a empty stdout rejected" 1 "$G_RC"
check "9a reason" "the scanner could not check the tree (exit 0): the scanner printed nothing" "$G_WHY"
new_run; printf 'hello\n' > "$SB/nojson.out"; stub_tool osv-scanner 0 "$SB/nojson.out"; gate
check "9b not JSON rejected" "the scanner could not check the tree (exit 0): the scanner's output is not a scan result" "$G_WHY"
new_run; printf '{"experimental_config":{}}\n' > "$SB/nores.out"; stub_tool osv-scanner 0 "$SB/nores.out"; gate
check "9c no results array rejected" "the scanner could not check the tree (exit 0): the scanner's output is not a scan result" "$G_WHY"

# --- 10: exit code and content disagree --------------------------------------
new_run; spec "1 a 1.0.0" "1 b 2.0.0 GHSA-b-1 7.5" "1 c 3.0.0"; stub_osv 0 "$SPEC"; gate
check "10a exit 0 with a finding" "the scanner's exit code and its output disagree (exit 0, 1 packages with findings)" "$G_WHY"
new_run; spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 1 "$SPEC"; gate
check "10b exit 1 without one" "the scanner's exit code and its output disagree (exit 1, 0 packages with findings)" "$G_WHY"

# --- 11: extraction error line on stderr --------------------------------------
printf 'Scanned /x file and found 3 packages\nError during extraction: (extracting as javascript/packagelockjson) /x/package-lock.json: permission denied\nextraction failed on specified lockfile\n' > "$SB/extr.err"
new_run; spec "1 a 1.0.0" "1 b 2.0.0 GHSA-b-1 7.5" "1 c 3.0.0"; stub_osv 1 "$SPEC" "$SB/extr.err"; gate
check "11 rejected (rule 5)" 1 "$G_RC"
check "11 reason carries the error line" \
  "the scanner could not check the tree (exit 1): Error during extraction: (extracting as javascript/packagelockjson) /x/package-lock.json: permission denied" "$G_WHY"
check "11 not retried" 1 "$G_CALLS"

# --- 12: exit 128 -----------------------------------------------------------
printf 'Scanned /x file and found 0 packages\nNo package sources found, --help for usage information.\n' > "$SB/128.err"
new_run; spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 128 "$SPEC" "$SB/128.err"; gate
check "12 rejected" "the scanner could not check the tree (exit 128): No package sources found, --help for usage information." "$G_WHY"

# --- 13: the scan takes longer than HG_TIMEOUT -------------------------------
new_run; HG_TIMEOUT=2
stub_script osv-scanner <<EOF
sleep 30 &
echo \$! > '$SB/slow.child'
echo \$\$ > '$SB/slow.self'
wait
EOF
t0="$(date +%s)"; gate; t1="$(date +%s)"
check "13 rejected" "the scan took longer than 2s" "$G_WHY"
check "13 returned within 8s" "[ $((t1 - t0)) -le 8 ]"
check "13 stub process gone" '! kill -0 "$(cat "$SB/slow.self")" 2>/dev/null'
check "13 stub's child gone" '! kill -0 "$(cat "$SB/slow.child")" 2>/dev/null'
check "13 not retried" 1 "$G_CALLS"

# --- 14: baseline split --------------------------------------------------------
new_run; mk_base; TREE_MIN=(2)
spec "1 A 1.0.0 GHSA-a-1 7.5" "1 B 1.0.0 GHSA-b-1 5.0" "2 A 1.0.0 GHSA-a-1 7.5"
stub_osv 1 "$SPEC"; gate
check "14 accepted" 0 "$G_RC"
check "14 filtered copy holds B only" "B@1.0.0" "$G_PKGS"
check "14 one pre-existing" 1 "$G_PRE"
check "14 count is what this add brings" 1 "$G_COUNT"
check "14 baseline passed as the second -L" "$BASE" "$(tail -n 1 "$STUBS/osv-scanner.argv")"

# --- 15: same name, other version ---------------------------------------------
new_run; mk_base; TREE_MIN=(1)
spec "1 A 2.0.0 GHSA-a-2 7.5" "2 A 1.0.0"; stub_osv 1 "$SPEC"; gate
check "15 changed version counts" "A@2.0.0" "$G_PKGS"
check "15 nothing pre-existing" 0 "$G_PRE"

# --- 16: skipped names ---------------------------------------------------------
new_run; TREE_SKIP=(stdlib hiveguard-resolve); TREE_MIN=(1)
spec "1 stdlib 1.22.0 GO-2024-1 7.5" "1 hiveguard-resolve 0.0.0 GHSA-h-1 9.8" "1 real 1.0.0"
stub_osv 1 "$SPEC"; gate
check "16 accepted" 0 "$G_RC"
check "16 skipped names not in the filtered copy" "" "$G_PKGS"
check "16 GATE_STDLIB counts the stdlib advisory" 1 "$G_STD"
check "16 count leaves skipped names out" 1 "$G_COUNT"

# --- 17: invalid hand-over ------------------------------------------------------
new_run; TREE_MIN=(0); spec "1 a 1.0.0"; stub_osv 0 "$SPEC"; gate
check "17a minimum 0 → internal" "$INTERNAL" "$G_WHY"
check "17a scanner not called" 0 "$G_CALLS"
new_run; TREE_MIN=(x); stub_osv 0 "$SPEC"; gate
check "17b minimum not a number → internal" "$INTERNAL" "$G_WHY"
new_run; TREE_LOCKS=("$TMP/npm/proj/missing.json"); stub_osv 0 "$SPEC"; gate
check "17c missing lock → internal" "$INTERNAL" "$G_WHY"
new_run; : > "$LOCK"; stub_osv 0 "$SPEC"; gate
check "17d empty lock → internal" "$INTERNAL" "$G_WHY"
new_run; TREE_MIN=(3 3); stub_osv 0 "$SPEC"; gate
check "17e unequal array lengths → internal" "$INTERNAL" "$G_WHY"
check "17e scanner not called" 0 "$G_CALLS"
new_run; TREE_LOCKS=(); TREE_MIN=(); TREE_BASE=(); TREE_BASE_SUM=(); stub_osv 0 "$SPEC"; gate
check "17f no lock at all → internal" "$INTERNAL" "$G_WHY"
new_run; unset TREE_BASE_SUM; stub_osv 0 "$SPEC"; gate
check "17g TREE_BASE_SUM not set → internal" "$INTERNAL" "$G_WHY"
new_run; TREE_FOLD=upper; stub_osv 0 "$SPEC"; gate
check "17h unknown fold rule → internal" "$INTERNAL" "$G_WHY"
new_run; TREE_LOCKS=("$LOCK" "$LOCK"); TREE_MIN=(1 1); TREE_BASE=("" ""); TREE_BASE_SUM=("" ""); stub_osv 0 "$SPEC"; gate
check "17i the same lock twice → internal" "$INTERNAL" "$G_WHY"

# --- 18: tools missing -----------------------------------------------------------
new_run; gate
check "18a no scanner on the path" "osv-scanner is not installed (brew install osv-scanner)" "$G_WHY"
new_run; spec "1 a 1.0.0"; stub_osv 0 "$SPEC"; GPATH="$HG_TEST_PATH_NOJQ"; gate
check "18b jq hidden" "jq is not installed" "$G_WHY"
check "18b scanner not called" 0 "$G_CALLS"

# --- 19: run_bounded -------------------------------------------------------------
rb() { ( PATH="$HG_TEST_PATH"; . "$GATE"; run_bounded "$@" ) ; }
rc=0; rb 5 "$SB/rb.out" "$SB/rb.err" sh -c 'echo hi; echo oops >&2; exit 7' || rc=$?
check "19a exit code passed through" 7 "$rc"
check "19a stdout captured" hi "$(cat "$SB/rb.out")"
check "19a stderr captured" oops "$(cat "$SB/rb.err")"
rc=0; rb 5 "$SB/rb.out" "$SB/rb.err" true || rc=$?
check "19b exit 0 passed through" 0 "$rc"
rc=0; t0="$(date +%s)"
rb 1 "$SB/rb.out" "$SB/rb.err" sh -c "sleep 30 & echo \$! > '$SB/rb.child'; wait" 2> "$SB/rb.shell" || rc=$?
t1="$(date +%s)"
check "19c no shell job notice leaks to stderr" "" "$(cat "$SB/rb.shell")"
check "19c 124 on the limit" 124 "$rc"
check "19c returned within 6s" "[ $((t1 - t0)) -le 6 ]"
check "19c child of the child killed" '! kill -0 "$(cat "$SB/rb.child")" 2>/dev/null'
check "19c not before the limit" "[ $((t1 - t0)) -ge 1 ]"
# 19d: a command that ends at once costs no whole second. Ten calls took at
# least 10 s with the one-second poll; the bound is generous for a loaded box.
t0="$(date +%s)"; i=0; rc=0
while [ "$i" -lt 10 ]; do rb 4711 "$SB/rb.out" "$SB/rb.err" true || rc=$?; i=$((i + 1)); done
t1="$(date +%s)"
check "19d ten fast calls return in well under 10s" "[ $((t1 - t0)) -le 4 ]"
check "19d exit 0 passed through" 0 "$rc"
check "19d no timer left behind" '! pgrep -f "sleep 4711" >/dev/null 2>&1'
# 19e: a command that ends shortly before the limit keeps its own status.
rc=0; t0="$(date +%s)"
rb 4 "$SB/rb.out" "$SB/rb.err" sh -c 'sleep 1; echo late; exit 3' 2> "$SB/rb.shell" || rc=$?
t1="$(date +%s)"
check "19e exit 3 passed through" 3 "$rc"
check "19e stdout captured" late "$(cat "$SB/rb.out")"
check "19e returned before the limit" "[ $((t1 - t0)) -le 3 ]"
check "19e nothing on the shell's stderr" "" "$(cat "$SB/rb.shell")"
# 19f: the limit fires at its time, not earlier: 2 s, then 1 s grace before KILL.
rc=0; t0="$(date +%s)"
rb 2 "$SB/rb.out" "$SB/rb.err" sh -c "trap '' TERM; echo \$\$ > '$SB/rb.self'; sleep 30 & wait; sleep 30" \
  2> "$SB/rb.shell" || rc=$?
t1="$(date +%s)"
check "19f 124 on the limit" 124 "$rc"
check "19f not before the limit" "[ $((t1 - t0)) -ge 2 ]"
check "19f returned within 8s" "[ $((t1 - t0)) -le 8 ]"
check "19f a TERM-proof command is killed" '! kill -0 "$(cat "$SB/rb.self")" 2>/dev/null'
check "19f nothing on the shell's stderr" "" "$(cat "$SB/rb.shell")"
# 19g: the cancel is never lost. A cancel sent as a trapped signal was lost in
# about 5 of 100 fast calls, and that call then waited its whole limit (23 s
# here). 300 calls in one shell take well under 1 s; one lost cancel takes 23 s.
t0="$(date +%s)"
( PATH="$HG_TEST_PATH"; . "$GATE"; i=0; bad=0
  while [ "$i" -lt 300 ]; do
    r=0; run_bounded 23 "$SB/rb.out" "$SB/rb.err" true || r=$?
    [ "$r" = 0 ] || bad=$((bad + 1)); i=$((i + 1))
  done
  echo "$bad" > "$SB/rb.bad" ) 2> "$SB/rb.shell"
t1="$(date +%s)"
check "19g 300 fast calls end before one limit (23s)" "[ $((t1 - t0)) -lt 23 ]"
check "19g every call exit 0" 0 "$(cat "$SB/rb.bad")"
check "19g nothing on the shell's stderr" "" "$(cat "$SB/rb.shell")"
check "19g no timer left behind" '! pgrep -f "sleep 23" >/dev/null 2>&1'

# --- 20: a required name counts although unchanged ------------------------------
new_run; mk_base; TREE_MIN=(1); TREE_NAMES=(A)
spec "1 A 1.0.0 GHSA-a-1 7.5" "2 A 1.0.0 GHSA-a-1 7.5"; stub_osv 1 "$SPEC"; gate
check "20 accepted" 0 "$G_RC"
check "20 named package counted" "A@1.0.0" "$G_PKGS"
check "20 nothing pre-existing" 0 "$G_PRE"

# --- 21: invalid baselines, scanner not called ----------------------------------
new_run; spec "1 a 1.0.0"; stub_osv 0 "$SPEC"
TREE_BASE=("$LOCK"); TREE_BASE_SUM=("$(sha "$LOCK")"); gate
check "21a baseline = lock → internal" "$INTERNAL" "$G_WHY"
check "21a scanner not called" 0 "$G_CALLS"
new_run; stub_osv 0 "$SPEC"; mkdir -p "$TMP/npm/old"; printf 'x\n' > "$TMP/npm/old/package-lock.json"
TREE_BASE=("$TMP/npm/old/package-lock.json"); TREE_BASE_SUM=("$(sha "$TMP/npm/old/package-lock.json")"); gate
check "21b baseline outside a before/ folder → internal" "$INTERNAL" "$G_WHY"
check "21b scanner not called" 0 "$G_CALLS"
new_run; stub_osv 0 "$SPEC"; mk_base; TREE_BASE_SUM=("0000000000000000000000000000000000000000000000000000000000000000"); gate
check "21c checksum differs → internal" "$INTERNAL" "$G_WHY"
check "21c scanner not called" 0 "$G_CALLS"
new_run; stub_osv 0 "$SPEC"; mk_base; TREE_BASE_SUM=(""); gate
check "21d baseline without a checksum → internal" "$INTERNAL" "$G_WHY"
new_run; stub_osv 0 "$SPEC"; mkdir -p "$SB/outside/before"; printf 'x\n' > "$SB/outside/before/package-lock.json"
TREE_BASE=("$SB/outside/before/package-lock.json"); TREE_BASE_SUM=("$(sha "$SB/outside/before/package-lock.json")"); gate
check "21e baseline outside \$TMP → internal" "$INTERNAL" "$G_WHY"
new_run; stub_osv 0 "$SPEC"; mkdir -p "$TMP/npm/proj/before"; printf 'x\n' > "$TMP/npm/proj/before/package-lock.json"
TREE_BASE=("$TMP/npm/proj/before/package-lock.json"); TREE_BASE_SUM=("$(sha "$TMP/npm/proj/before/package-lock.json")"); gate
check "21f baseline inside the folder the resolver wrote to → internal" "$INTERNAL" "$G_WHY"
new_run; stub_osv 0 "$SPEC"; ln -s "$LOCK" "$TMP/npm/before/package-lock.json"
TREE_BASE=("$TMP/npm/before/package-lock.json"); TREE_BASE_SUM=("$(sha "$LOCK")"); gate
check "21g baseline that is a link to the lock → internal" "$INTERNAL" "$G_WHY"
check "21g scanner not called" 0 "$G_CALLS"

# --- 22: nothing listed for the baseline → no baseline ----------------------------
new_run; mk_base; TREE_MIN=(1); spec "1 A 1.0.0 GHSA-a-1 7.5"; stub_osv 1 "$SPEC"; gate
check "22 accepted" 0 "$G_RC"
check "22 the package counts" "A@1.0.0" "$G_PKGS"
check "22 nothing pre-existing" 0 "$G_PRE"

# --- 23: baseline listed only in part ---------------------------------------------
new_run; mk_base; TREE_MIN=(2)
spec "1 A 1.0.0 GHSA-a-1 7.5" "1 B 1.0.0 GHSA-b-1 7.5" "2 A 1.0.0 GHSA-a-1 7.5"
stub_osv 1 "$SPEC"; gate
check "23 accepted" 0 "$G_RC"
check "23 what the baseline listing misses counts as new" "B@1.0.0" "$G_PKGS"
check "23 the listed one is pre-existing" 1 "$G_PRE"

# --- 24: the Go flag -----------------------------------------------------------------
new_run; mkdir -p "$TMP/go/mod"; GOMOD="$TMP/go/mod/go.mod"; cp "$FIX/go-synthetic-clean.mod.txt" "$GOMOD"
TREE_LOCKS=("$GOMOD"); TREE_MIN=(1); spec "1 rsc.io/quote v1.5.2"; stub_osv 0 "$SPEC"; gate
check "24a accepted" 0 "$G_RC"
check "24a flag present as one word" 1 "$(grep -c -x -- '--no-call-analysis=go' "$STUBS/osv-scanner.argv")"
check "24a flag before the first -L" \
  "$(grep -n -x -- '--no-call-analysis=go' "$STUBS/osv-scanner.argv" | cut -d: -f1)" \
  "$(( $(grep -n -x -- '-L' "$STUBS/osv-scanner.argv" | head -n 1 | cut -d: -f1) - 1 ))"
check "24a command starts with the fixed words" "scan source --all-packages --format json" \
  "$(head -n 5 "$STUBS/osv-scanner.argv" | tr '\n' ' ' | sed 's/ $//')"
new_run; spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 0 "$SPEC"; gate
check "24b no flag with only a package-lock.json" 0 "$(grep -c -- 'no-call-analysis' "$STUBS/osv-scanner.argv")"
check "24b positive control: the argv file was written" 1 "$(grep -c -x -- "$LOCK" "$STUBS/osv-scanner.argv")"
new_run; mkdir -p "$TMP/go/mod"; GOMOD="$TMP/go/mod/go.mod"; cp "$FIX/go-synthetic-clean.mod.txt" "$GOMOD"
TREE_LOCKS=("$LOCK" "$GOMOD"); TREE_MIN=(1 1); TREE_BASE=("" ""); TREE_BASE_SUM=("" "")
spec "1 a 1.0.0" "2 rsc.io/quote v1.5.2"; stub_osv 0 "$SPEC"; gate
check "24c flag present when one of two locks is a go.mod" 1 "$(grep -c -x -- '--no-call-analysis=go' "$STUBS/osv-scanner.argv")"
check "24c accepted" 0 "$G_RC"

# --- 25: one unusable -L, stdout empty ------------------------------------------------
cat > "$SB/v5b.err" <<'EOF'
Starting filesystem walk for root: /
failed to resolve path: stat /x/does-not-exist/package-lock.json: no such file or directory
EOF
new_run; : > "$SB/empty.out"; stub_tool osv-scanner 127 "$SB/empty.out" "$SB/v5b.err"; gate
check "25 rejected" 1 "$G_RC"
check "25 one call" 1 "$G_CALLS"
check "25 reason carries the stderr line" \
  "the scanner could not check the tree (exit 127): failed to resolve path: stat /x/does-not-exist/package-lock.json: no such file or directory" "$G_WHY"

# --- 26: 127 with valid JSON and the govulncheck line ----------------------------------
cat > "$SB/v5d.err" <<'EOF'
Starting filesystem walk for root: /
Scanned /x/go.mod file and found 2 packages
Failed to run code analysis (govulncheck) on '/x/go.mod' because govulncheck: no packages matched the provided patterns
(the Go toolchain is required)
EOF
new_run; mkdir -p "$TMP/go/mod"; GOMOD="$TMP/go/mod/go.mod"; cp "$FIX/go-synthetic-clean.mod.txt" "$GOMOD"
TREE_LOCKS=("$GOMOD"); TREE_MIN=(1); spec "1 rsc.io/quote v1.5.2"; stub_osv 127 "$SPEC" "$SB/v5d.err"; gate
check "26 rejected (rule 1)" 1 "$G_RC"
check "26 reason names exit 127" "[[ \"\$G_WHY\" == 'the scanner could not check the tree (exit 127): '* ]]"
check "26 one call" 1 "$G_CALLS"

# --- 27: more packages than the minimum, a workspace member in the baseline -----------
new_run; mk_base; TREE_MIN=(2)
spec "1 member-a 1.0.0 GHSA-m-1 7.5" "1 A 1.0.0" "1 C 1.0.0 GHSA-c-1 5.0" \
     "2 member-a 1.0.0 GHSA-m-1 7.5" "2 A 1.0.0"
stub_osv 1 "$SPEC"; gate
check "27 accepted" 0 "$G_RC"
check "27 the member is not counted as new" "C@1.0.0" "$G_PKGS"
check "27 the member is pre-existing" 1 "$G_PRE"

# --- 28: GATE_STDLIB empty vs counted ---------------------------------------------------
new_run; TREE_SKIP=(stdlib); TREE_MIN=(1); spec "1 rsc.io/quote v1.5.2"; stub_osv 0 "$SPEC"; gate
check "28a accepted" 0 "$G_RC"
check "28a stdlib not listed → GATE_STDLIB empty" "" "$G_STD"
new_run; TREE_SKIP=(stdlib); TREE_MIN=(1)
spec "1 rsc.io/quote v1.5.2" "1 stdlib 1.22.0 GO-2024-1 7.5 GO-2024-2 5.0"; stub_osv 1 "$SPEC"; gate
check "28b two advisories → 2" 2 "$G_STD"
check "28b stdlib not in the filtered copy" "" "$G_PKGS"

# --- extra tests ---------------------------------------------------------------------
# x1: paths compared after `pwd -P` — lock handed over through a linked folder,
# the scanner prints the resolved path.
new_run; ln -s "$TMP/npm/proj" "$TMP/npm/linked"
TREE_LOCKS=("$TMP/npm/linked/package-lock.json"); TREE_MIN=(1)
spec "$LOCK a 1.0.0 GHSA-a-1 7.5"; stub_osv 1 "$SPEC"; gate
check "x1 linked lock folder matched after pwd -P" 0 "$G_RC"
check "x1 filtered copy keeps the finding" "a@1.0.0" "$G_PKGS"
# x1b: the other direction — the scanner prints the path through the link.
new_run; ln -s "$TMP/npm/proj" "$TMP/npm/linked"; TREE_MIN=(1)
spec "$TMP/npm/linked/package-lock.json a 1.0.0 GHSA-a-1 7.5"; stub_osv 1 "$SPEC"; gate
check "x1b scanner path resolved with pwd -P" 0 "$G_RC"
check "x1b filtered copy keeps the finding" "a@1.0.0" "$G_PKGS"

# x2: a source the scanner was not given, carrying a finding → rejected.
new_run; spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0" "/elsewhere/package-lock.json evil 1.0.0 MAL-1 10"
stub_osv 1 "$SPEC"; gate
check "x2 unknown source rejected" \
  "the scanner could not check the tree (exit 1): it listed a file it was not given (/elsewhere/package-lock.json)" "$G_WHY"

# x3: the same source.path twice (two extractors) is merged.
new_run; printf '{"results":[{"source":{"path":"@LOCK@"},"packages":[{"package":{"name":"a","version":"1","ecosystem":"npm"}},{"package":{"name":"b","version":"1","ecosystem":"npm"}}]},{"source":{"path":"@LOCK@"},"packages":[{"package":{"name":"b","version":"1","ecosystem":"npm"}},{"package":{"name":"c","version":"1","ecosystem":"npm"}}]}]}\n' > "$SB/dup.json"
stub_osv 0 "$SB/dup.json"; gate
check "x3 two entries for one path merged" 0 "$G_RC"
check "x3 count is distinct" 3 "$G_COUNT"

# x4: service-looking but not a refusal → retried, "could not be reached".
printf 'Error during extraction: (extracting as vulnmatch/osvdev) rpc error: dial tcp: lookup api.osv.dev: no such host\n' > "$SB/net.err"
new_run; spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 127 "$SPEC" "$SB/net.err"; gate
check "x4 retried three times" 3 "$G_CALLS"
check "x4 reason" "the vulnerability service (OSV) could not be reached: Error during extraction: (extracting as vulnmatch/osvdev) rpc error: dial tcp: lookup api.osv.dev: no such host" "$G_WHY"
check "x4 retry lines say could not be reached" 2 "$(printf '%s\n' "$G_ERR" | grep -c 'could not be reached — retrying')"

# x5: a progress line whose path holds "403" is not a refusal.
printf 'Scanned /x/r403/connection/package-lock.json file and found 3 packages\nsomething else broke\n' > "$SB/p403.err"
new_run; spec "1 a 1.0.0"; stub_osv 127 "$SPEC" "$SB/p403.err"; gate
check "x5 not retried" 1 "$G_CALLS"
check "x5 reason" "the scanner could not check the tree (exit 127): something else broke" "$G_WHY"

# x6: under `set -e`, a bare call on the accepted path runs to the end.
new_run; spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 0 "$SPEC"
out="$( set -euo pipefail; PATH="$HG_TEST_PATH"; . "$GATE"; hg_gate_scan 2>/dev/null; echo "reached $GATE_COUNT" )"
check "x6 errexit-safe on the accepted path" "reached 3" "$out"

# x7: sourcing has no side effects.
mkdir -p "$SB/empty-cwd"
out="$( cd "$SB/empty-cwd" && set -u && PATH="$HG_TEST_PATH" && . "$GATE" && echo sourced )"
check "x7 sourcing prints nothing" sourced "$out"
check "x7 sourcing writes nothing" "" "$(ls -A "$SB/empty-cwd")"

# x8: GATE_* are cleared by a failing run.
new_run; spec "1 a 1.0.0"; stub_osv 0 "$SPEC"; TREE_MIN=(3); gate
check "x8 rejected run leaves no filtered copy" "(no filtered copy)" "$G_PKGS"
check "x8 rejected run leaves no count" "" "$G_COUNT"

# x9: the helpers of §2.3.
hx() { ( PATH="$HG_TEST_PATH"; . "$GATE"; "$@" ); }
printf 'notice: a\nERROR: first <b>bold</b>\nERROR: second\n\nusage: x\n' > "$SB/lines.txt"
check "x9 hg_first_line: first match, cut at '<'" "ERROR: first" "$(hx hg_first_line "$SB/lines.txt" '^ERROR:')"
check "x9 hg_first_line: fallback skips the usage line" "ERROR: second" "$(hx hg_first_line "$SB/lines.txt" '^FATAL' '^usage:')"
check "x9 hg_first_line: fallback without skip is the last non-empty line" "usage: x" "$(hx hg_first_line "$SB/lines.txt" '^FATAL')"
check "x9 hg_last_line" "ERROR: second" "$(hx hg_last_line "$SB/lines.txt" '^ERROR:')"
printf '   %0300d   \n' 0 > "$SB/long.txt"
check "x9 hg_first_line trims and cuts at 200" 200 "$(hx hg_first_line "$SB/long.txt" '0' | tr -d '\n' | wc -c | tr -d ' ')"
rc=0; hx hg_first_line "$SB/no-such-file" 'x' >/dev/null || rc=$?
check "x9 hg_first_line on a missing file returns 0" 0 "$rc"
out="$( PATH="$HG_TEST_PATH"; . "$GATE"; HG_TIMEOUT=7; rc=0; hg_resolve_failed npm 124 "x" || rc=$?; echo "$rc|$UNCHECKED_REASON" )"
check "x9 hg_resolve_failed 124" "1|resolving took longer than 7s" "$out"
out="$( PATH="$HG_TEST_PATH"; . "$GATE"; rc=0; hg_resolve_failed npm 1 "  npm error 404 <html>" || rc=$?; echo "$rc|$UNCHECKED_REASON" )"
check "x9 hg_resolve_failed with message" "1|npm could not resolve the tree (exit 1): npm error 404" "$out"
printf 'abc\n' > "$SB/sum.txt"
check "x9 hg_sum equals shasum" "$(sha "$SB/sum.txt")" "$(hx hg_sum "$SB/sum.txt")"
rc=0; hx hg_sum "$SB/no-such-file" >/dev/null || rc=$?
check "x9 hg_sum of a missing file fails" 1 "$rc"
out="$( PATH="$HG_TEST_PATH"; . "$GATE"; rc=0; hg_need no-such-tool-hg || rc=$?; echo "$rc|$UNCHECKED_REASON" )"
check "x9 hg_need default text" "1|no-such-tool-hg is not installed" "$out"
out="$( PATH="$HG_TEST_PATH"; . "$GATE"; rc=0; hg_need no-such-tool-hg "custom text" || rc=$?; echo "$rc|$UNCHECKED_REASON" )"
check "x9 hg_need custom text" "1|custom text" "$out"
out="$( PATH="$HG_TEST_PATH"; . "$GATE"; rc=0; hg_need jq || rc=$?; echo "$rc" )"
check "x9 hg_need finds a tool on the path" 0 "$out"

# x10: the test helpers themselves.
stub_reset demo; stub_tool demo 3 "$SB/lines.txt"
rc=0; ( cd "$SB/work" && PATH="$HG_TEST_PATH" demo "two words" -x > "$SB/demo.out" ) || rc=$?
check "x10 stub_tool exit code" 3 "$rc"
check "x10 stub_tool argv one per line" "two words|-x" "$(paste -sd'|' "$STUBS/demo.argv")"
check "x10 stub_tool cwd" "$SB/work" "$(cat "$STUBS/demo.cwd")"
check "x10 stub_tool env recorded" "grep -q '^HOME=' \"\$STUBS/demo.env\""
check "x10 stub_tool stdout" "$(cat "$SB/lines.txt")" "$(cat "$SB/demo.out")"
assert_not_run never-installed-stub
mkdir -p "$SB/proj-snap/sub"; printf 'a\n' > "$SB/proj-snap/sub/f"
snapshot_tree "$SB/proj-snap" "$SB/snap.lst"
assert_tree_unchanged "$SB/proj-snap" "$SB/snap.lst"
printf 'b\n' > "$SB/proj-snap/sub/f"
_add_tree_listing "$SB/proj-snap" > "$SB/snap2.lst"
check "x10 a changed file changes the listing" '! cmp -s "$SB/snap.lst" "$SB/snap2.lst"'
run_add
check "x10 run_add: safe-add without a package is a usage error" 2 "$ADD_RC"

# --- fix wave after the T1 review ----------------------------------------------------
# x11: a filter file next to a lock must not filter the answer (review finding 1).
# The scanner reads osv-scanner.toml beside a -L file; the gate always passes
# --config with an empty file of its own, and a filter that loads anyway voids
# the answer (rule 5).
new_run; spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 0 "$SPEC"; gate
check "x11a accepted" 0 "$G_RC"
cfg_line="$(grep -n -x -- '--config' "$STUBS/osv-scanner.argv" | head -n 1 | cut -d: -f1)"
check "x11a argv carries --config" '[ -n "$cfg_line" ]'
CFG="$(sed -n "$(( ${cfg_line:-0} + 1 ))p" "$STUBS/osv-scanner.argv" 2>/dev/null)"
check "x11a the config is a file in the gate's own folder" '[[ "$CFG" == "$TMP/gate/"* ]]'
check "x11a the config file exists and is empty" '[ -f "$CFG" ] && [ ! -s "$CFG" ]'
check "x11a --config comes before the first -L" \
  "[ ${cfg_line:-99} -lt $(grep -n -x -- '-L' "$STUBS/osv-scanner.argv" | head -n 1 | cut -d: -f1) ]"
filter_case() {  # label stderr-line
  printf 'Starting filesystem walk for root: /\n%s\n' "$2" > "$SB/filter.err"
  new_run; spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 0 "$SPEC" "$SB/filter.err"; gate
  check "$1 rejected" 1 "$G_RC"
  check "$1 reason" "the scanner could not check the tree (exit 0): $2" "$G_WHY"
  check "$1 not retried" 1 "$G_CALLS"
}
filter_case "x11b filter loaded" "Loaded filter from: /x/proj/osv-scanner.toml"
filter_case "x11c package filtered out" "Package npm/left-pad/1.3.0 has been filtered out because: ignored by config"
filter_case "x11d vulnerabilities filtered" "Filtered 2 vulnerabilities from output"
# x11e: the scanner announcing the gate's own empty config is not a filter.
new_run; printf 'Loaded filter from: %s\n' "$TMP/gate/no-filters.toml" > "$SB/own.err"
spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 0 "$SPEC" "$SB/own.err"; gate
check "x11e the gate's own config line is accepted" 0 "$G_RC"
new_run; printf 'Loaded filter from: %s/osv-scanner.toml\n' "$TMP/npm/proj" > "$SB/own.err"
spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 0 "$SPEC" "$SB/own.err"; gate
check "x11f a config beside the lock is rejected" 1 "$G_RC"

# x12: TREE_NAMES and TREE_SKIP must be declared (review finding 2).
new_run; unset TREE_NAMES; spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 0 "$SPEC"; gate
check "x12a TREE_NAMES not set → internal" "$INTERNAL" "$G_WHY"
check "x12a scanner not called" 0 "$G_CALLS"
new_run; unset TREE_SKIP; spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 0 "$SPEC"; gate
check "x12b TREE_SKIP not set → internal" "$INTERNAL" "$G_WHY"
new_run; unset TREE_NAMES TREE_SKIP; declare -a TREE_NAMES TREE_SKIP
spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 0 "$SPEC"; gate
check "x12c declared and empty is fine" 0 "$G_RC"

# x13: service words inside a path are not a service error (review finding 3).
printf 'open /x/r403/connection/package-lock.json: permission denied\n' > "$SB/p403b.err"
new_run; spec "1 a 1.0.0"; stub_osv 127 "$SPEC" "$SB/p403b.err"; gate
check "x13a not a rule 5 line → not retried" 1 "$G_CALLS"
check "x13a reason" "the scanner could not check the tree (exit 127): open /x/r403/connection/package-lock.json: permission denied" "$G_WHY"
printf 'failed to resolve path: stat /x/x403y/connection/package-lock.json: no such file or directory\n' > "$SB/p403c.err"
new_run; : > "$SB/empty.out"; stub_tool osv-scanner 127 "$SB/empty.out" "$SB/p403c.err"; gate
check "x13b rule 5 line with 403 in a path → not retried" 1 "$G_CALLS"
check "x13b reason" "the scanner could not check the tree (exit 127): failed to resolve path: stat /x/x403y/connection/package-lock.json: no such file or directory" "$G_WHY"

printf 'warning: connection count 403 is above the limit\n' > "$SB/p403d.err"
new_run; spec "1 a 1.0.0"; stub_osv 127 "$SPEC" "$SB/p403d.err"; gate
check "x13c service words outside a rule 5 line → not retried" 1 "$G_CALLS"
check "x13c reason" "the scanner could not check the tree (exit 127): warning: connection count 403 is above the limit" "$G_WHY"

# x14: the floor does not count skipped names (review finding 4).
new_run; TREE_SKIP=(hiveguard-resolve); TREE_MIN=(2)
spec "1 hiveguard-resolve 0.0.0" "1 real 1.0.0"; stub_osv 0 "$SPEC"; gate
check "x14 a skipped name does not fill the floor" "the scanner read fewer packages than were resolved (1 of 2)" "$G_WHY"

# x15: the package key carries the ecosystem (review finding 5).
new_run; mk_base; TREE_MIN=(1)
printf '{"results":[{"source":{"path":"@LOCK@"},"packages":[{"package":{"name":"A","version":"1.0.0","ecosystem":"PyPI"},"vulnerabilities":[{"id":"PYSEC-1"}]}]},{"source":{"path":"@LOCK2@"},"packages":[{"package":{"name":"A","version":"1.0.0","ecosystem":"npm"},"vulnerabilities":[{"id":"GHSA-1"}]}]}]}\n' > "$SB/eco.json"
stub_osv 1 "$SB/eco.json"; gate
check "x15a same name@version, other ecosystem → new" "A@1.0.0" "$G_PKGS"
check "x15a nothing pre-existing" 0 "$G_PRE"
new_run; TREE_MIN=(2)
printf '{"results":[{"source":{"path":"@LOCK@"},"packages":[{"package":{"name":"A","version":"1.0.0","ecosystem":"PyPI"}},{"package":{"name":"A","version":"1.0.0","ecosystem":"npm"}}]}]}\n' > "$SB/eco2.json"
stub_osv 0 "$SB/eco2.json"; gate
check "x15b two ecosystems are two packages" 0 "$G_RC"
check "x15b count" 2 "$G_COUNT"

# x16: two locks, the scanner lists only the first → the second's floor stops it.
new_run; mkdir -p "$TMP/npm2/proj"; LOCK2="$TMP/npm2/proj/package-lock.json"; printf '{"two":1}\n' > "$LOCK2"
TREE_LOCKS=("$LOCK" "$LOCK2"); TREE_MIN=(1 2); TREE_BASE=("" ""); TREE_BASE_SUM=("" "")
spec "1 a 1.0.0"; stub_osv 0 "$SPEC"; gate
check "x16 second lock not listed → rejected" "the scanner read fewer packages than were resolved (0 of 2)" "$G_WHY"

# x17: the Go flag is added because a baseline is a go.mod.
new_run; cp "$FIX/go-synthetic-clean.mod.txt" "$TMP/npm/before/go.mod"
TREE_BASE=("$TMP/npm/before/go.mod"); TREE_BASE_SUM=("$(sha "$TMP/npm/before/go.mod")")
spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 0 "$SPEC"; gate
check "x17 accepted" 0 "$G_RC"
check "x17 flag present for a go.mod baseline" 1 "$(grep -c -x -- '--no-call-analysis=go' "$STUBS/osv-scanner.argv")"

# x18: lock and baseline paths with spaces and glob characters.
new_run; W="$TMP/sp ace [g]*?"; mkdir -p "$W/proj" "$W/before" "$TMP/sp ace gxy/proj"
LOCK="$W/proj/package-lock.json"; printf '{"sp":1}\n' > "$LOCK"
BASE="$W/before/package-lock.json"; printf '{"sp":0}\n' > "$BASE"
TREE_LOCKS=("$LOCK"); TREE_BASE=("$BASE"); TREE_BASE_SUM=("$(sha "$BASE")")
spec "1 a 1.0.0 GHSA-a-1 7.5" "1 b 2.0.0" "1 c 3.0.0" "2 b 2.0.0"; stub_osv 1 "$SPEC"; gate
check "x18 accepted" 0 "$G_RC"
check "x18 the finding counts" "a@1.0.0" "$G_PKGS"
check "x18 lock path passed verbatim" 1 "$(grep -c -x -F -- "$LOCK" "$STUBS/osv-scanner.argv")"
check "x18 baseline path passed verbatim" 1 "$(grep -c -x -F -- "$BASE" "$STUBS/osv-scanner.argv")"

# x19: a retry whose second answer fails a content rule ends "could not be checked".
new_run; spec "1 a 1.0.0" "1 b 2.0.0"
stub_osv_seq 127 "$FIX/osv-failed-403.json" "$REFUSED_ERR" 0 "$SPEC" ""; gate
check "x19 rejected" 1 "$G_RC"
check "x19 two calls" 2 "$G_CALLS"
check "x19 reason is the content rule" "the scanner read fewer packages than were resolved (2 of 3)" "$G_WHY"

# x20: a service error on the last of three attempts, with exit 0 and with exit 1.
new_run; spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"
stub_curl_family; stub_osv_seq 127 "$FIX/osv-failed-403.json" "$REFUSED_ERR" 0 "$SPEC" "$REFUSED_ERR"; gate
check "x20a exit 0 rejected" 1 "$G_RC"
check "x20a three calls" 3 "$G_CALLS"
check "x20a reason" "$REFUSED_WHY" "$G_WHY"
new_run; spec "1 a 1.0.0 GHSA-a-1 7.5" "1 b 2.0.0" "1 c 3.0.0"
stub_curl_family; stub_osv_seq 127 "$FIX/osv-failed-403.json" "$REFUSED_ERR" 1 "$SPEC" "$REFUSED_ERR"; gate
check "x20b exit 1 rejected" 1 "$G_RC"
check "x20b three calls" 3 "$G_CALLS"
check "x20b reason" "$REFUSED_WHY" "$G_WHY"

# x21 (final wave A2): a package the scanner lists as a git source (ecosystem
# GIT or empty, or a commit instead of a version) cannot be looked up by
# version: not covered, whatever the exit code.
git_case() {  # label package-json expected-name
  new_run; TREE_MIN=(2)
  printf '{"results":[{"source":{"path":"@LOCK@"},"packages":[{"package":{"name":"a","version":"1.0.0","ecosystem":"npm"}},%s]}]}\n' "$2" > "$SB/git.json"
  stub_osv 0 "$SB/git.json"; gate
  check "$1 rejected" 1 "$G_RC"
  check "$1 reason" "the scanner listed $3 as a git source, which it cannot look up by version; not covered" "$G_WHY"
}
git_case "x21a ecosystem GIT" '{"package":{"name":"github.com/x/evil","version":"","commit":"0123abc","ecosystem":"GIT"}}' "github.com/x/evil"
git_case "x21b ecosystem empty" '{"package":{"name":"evil","version":"1.0.0","ecosystem":""}}' "evil"
git_case "x21c ecosystem missing" '{"package":{"name":"evil","version":"1.0.0"}}' "evil"
git_case "x21d commit instead of a version" '{"package":{"name":"evil","commit":"0123abc","ecosystem":"npm"}}' "evil"
git_case "x21e lower-case git" '{"package":{"name":"evil","version":"","commit":"0123abc","ecosystem":"git"}}' "evil"
# Control: a commit beside a version in a real ecosystem is an ordinary package.
new_run; TREE_MIN=(2)
printf '{"results":[{"source":{"path":"@LOCK@"},"packages":[{"package":{"name":"a","version":"1.0.0","ecosystem":"npm"}},{"package":{"name":"b","version":"2.0.0","commit":"0123abc","ecosystem":"npm"}}]}]}\n' > "$SB/git.json"
stub_osv 0 "$SB/git.json"; gate
check "x21f commit beside a version accepted" 0 "$G_RC"
# An entry the hand-over skips (the gate's own empty project) is not looked at.
new_run; TREE_MIN=(1); TREE_SKIP=(hiveguard-resolve)
printf '{"results":[{"source":{"path":"@LOCK@"},"packages":[{"package":{"name":"a","version":"1.0.0","ecosystem":"npm"}},{"package":{"name":"hiveguard-resolve","version":"","ecosystem":""}}]}]}\n' > "$SB/git.json"
stub_osv 0 "$SB/git.json"; gate
check "x21g a skipped entry is not looked at" 0 "$G_RC"

# x22 (final wave A3): the scanner never resolves a requirements list itself.
new_run; spec "1 a 1.0.0" "1 b 2.0.0" "1 c 3.0.0"; stub_osv 0 "$SPEC"; gate
check "x22 accepted" 0 "$G_RC"
check "x22 --no-resolve passed as one word" 1 "$(grep -c -x -- '--no-resolve' "$STUBS/osv-scanner.argv")"
NR_AT="$(grep -n -x -- '--no-resolve' "$STUBS/osv-scanner.argv" | head -n 1 | cut -d: -f1)"
L_AT="$(grep -n -x -- '-L' "$STUBS/osv-scanner.argv" | head -n 1 | cut -d: -f1)"
check "x22 --no-resolve before the first -L" '[ "${NR_AT:-99}" -lt "${L_AT:-0}" ]'

add_done
