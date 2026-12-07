#!/usr/bin/env bash
# sandbox-safety.test.sh — tests/sandbox.sh refuses a temp folder it cannot
# trust, before anything is created or deleted, and removes the one it made.
#
# Regression (7 Dec 2026): `T="$(cd "$(mktemp -d)" && pwd -P)"` with a failing
# mktemp gave T = the current folder, and the EXIT trap's rm -rf deleted it.
#
# Every case runs a child shell (bash, and zsh when installed) that sources
# sandbox.sh, sets the cleanup trap FIRST (harsher than the tests do), calls
# hg_sandbox, and would then write into the sandbox. The zsh child takes its
# trap lines verbatim from strict-hook.test.zsh. The child runs in a case
# folder inside this suite's own sandbox (made by a checked hg_sandbox under
# the default temp location), never in the repository; a canary file in that
# case folder must survive and the folder's full listing must not change.
set -uo pipefail          # deliberately not -e: a failed check must not abort

TESTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)" || exit 1
[ -n "$TESTS" ] && [ -f "$TESTS/sandbox.sh" ] || { echo "FAIL tests/sandbox.sh not found"; exit 1; }
. "$TESTS/sandbox.sh" || exit 1
hg_sandbox hg-sandbox-safety; W="$HG_SANDBOX"; trap 'hg_sandbox_cleanup' EXIT
case "$W" in "$TESTS"|"$TESTS"/*) echo "FAIL the suite's sandbox is inside the repository: $W"; exit 1 ;; esac

FAILED=0; OK=0
check() {  # label 'condition'
  if eval "$2"; then printf 'ok   %s\n' "$1"; OK=$((OK + 1))
  else printf 'FAIL %s (condition false: %s)\n' "$1" "$2"; FAILED=1; fi
}

mkdir -p "$W/stub-fail" "$W/stub-empty" "$W/stub-dot" "$W/stub-cwd"
printf '#!/bin/sh\nexit 1\n'                > "$W/stub-fail/mktemp"
printf '#!/bin/sh\nexit 0\n'                > "$W/stub-empty/mktemp"
printf '#!/bin/sh\necho .\n'                > "$W/stub-dot/mktemp"
printf '#!/bin/sh\npwd -P\n'                > "$W/stub-cwd/mktemp"
: > "$W/a-file"

# The children's preambles. bash: the cleanup trap plus signal traps that exit.
# zsh: strict-hook.test.zsh's own setup and its trap lines, copied verbatim.
BPRE='. "$1/sandbox.sh" || exit 1
trap "hg_sandbox_cleanup" EXIT
trap "exit 130" INT
trap "exit 143" TERM
'
ZTRAPS="$(grep '^trap ' "$TESTS/strict-hook.test.zsh")"
check "strict-hook.test.zsh has trap lines to copy" '[ -n "$ZTRAPS" ]'
ZPRE="emulate -L zsh
setopt no_unset
. \"\$1/sandbox.sh\" || exit 1
$ZTRAPS
"
MAKE='hg_sandbox hg-probe
: > "$HG_SANDBOX/created-by-child"
echo REACHED'
pre() { if [ "$1" = zsh ]; then printf '%s' "$ZPRE"; else printf '%s' "$BPRE"; fi; }

# run_sh <shell> <body> [<env assignment>…] — in the current folder; sets OUT,
# RC, ERR (stderr).
run_sh() {
  local sh="$1" body="$2"; shift 2
  if [ "$sh" = zsh ]; then
    OUT="$(env "$@" zsh -f -c "$body" child "$TESTS" 2>"$W/child.err")"; RC=$?
  else
    OUT="$(env "$@" bash -c "$body" child "$TESTS" 2>"$W/child.err")"; RC=$?
  fi
  ERR="$(cat "$W/child.err")"
}

N=0
# canary_case <shell> <label> [<env assignment>…] — the child must stop before
# its body and leave the case folder exactly as it was. The case folder is
# $W/case-<n>, or $CASE_DIR when set (reset after use); it holds a canary
# file and an empty rel/ folder (a relative TMPDIR target).
canary_case() {
  local sh="$1" label="$2"; shift 2
  N=$((N + 1)); C="${CASE_DIR:-$W/case-$N}"; CASE_DIR=""
  mkdir -p "$C/rel" && : > "$C/canary" || { echo "FAIL could not set up $C"; exit 1; }
  cd "$C" || exit 1
  printf '# case %s: %s: %s — pwd: %s\n' "$N" "$sh" "$label" "$(pwd)"
  BEFORE="$(find "$C" | LC_ALL=C sort)"
  run_sh "$sh" "$(pre "$sh");$MAKE" "$@"
  AFTER="$(find "$C" 2>/dev/null | LC_ALL=C sort)"
  cd "$W" || exit 1
  check "$sh: $label: exits non-zero" '[ "$RC" -ne 0 ]'
  check "$sh: $label: stops before the test body" '[ "$OUT" != REACHED ]'
  check "$sh: $label: says why on stderr" 'case "$ERR" in *"sandbox: "?*) true ;; *) false ;; esac'
  check "$sh: $label: the current folder and its canary still exist" '[ -d "$C" ] && [ -f "$C/canary" ]'
  check "$sh: $label: nothing created or removed under the current folder" '[ "$AFTER" = "$BEFORE" ]'
}

# refusal_case <shell> <label> <dir> <recorded path> — a cleanup run from the
# child's EXIT trap with a recorded path it must refuse; <dir> is the child's
# starting folder.
refusal_case() {
  local sh="$1" label="$2" d="$3" rec="$4"
  N=$((N + 1)); mkdir -p "$rec" && : > "$rec/canary" || exit 1
  cd "$d" || exit 1
  printf '# case %s: %s: %s — pwd: %s\n' "$N" "$sh" "$label" "$(pwd)"
  run_sh "$sh" "$(pre "$sh");"'_HG_SB_CWD0="$(pwd -P)"; _HG_SB_MADE="$HG_REC"; _HG_SB_PRE=hg-probe
exit 0' HG_REC="$rec"
  cd "$W" || exit 1
  check "$sh: $label: the folder still exists" '[ -d "$rec" ] && [ -f "$rec/canary" ]'
  check "$sh: $label: refused with a reason" 'case "$ERR" in *"refusing to remove $rec: "?*) true ;; *) false ;; esac'
}

# good_run <shell> — a normal run: the body runs, the EXIT trap removes the
# sandbox, stderr stays empty (no "sandbox:" refusal at exit).
good_run() {
  local sh="$1"
  N=$((N + 1)); C="$W/case-$N"; mkdir -p "$C" "$W/tmpok-$sh" && : > "$C/canary" || exit 1
  cd "$C" || exit 1
  printf '# case %s: %s: a working mktemp — pwd: %s\n' "$N" "$sh" "$(pwd)"
  run_sh "$sh" "$(pre "$sh");$MAKE" TMPDIR="$W/tmpok-$sh"
  cd "$W" || exit 1
  check "$sh: working mktemp: the body runs" '[ "$RC" -eq 0 ] && [ "$OUT" = REACHED ]'
  check "$sh: working mktemp: the sandbox is gone after exit" '[ -z "$(ls -A "$W/tmpok-$sh")" ]'
  check "$sh: working mktemp: stderr is empty" '[ -z "$ERR" ]'
  check "$sh: working mktemp: the current folder is untouched" '[ -f "$C/canary" ] && [ "$(ls -A "$C")" = canary ]'
}

suite() {  # shell
  local sh="$1"
  good_run "$sh"
  canary_case "$sh" "mktemp fails"                     PATH="$W/stub-fail:$PATH"
  canary_case "$sh" "mktemp prints nothing"            PATH="$W/stub-empty:$PATH"
  canary_case "$sh" "TMPDIR is a missing folder"       TMPDIR="$W/missing"
  check "$sh: TMPDIR missing: the missing folder was not created" '[ ! -e "$W/missing" ]'
  canary_case "$sh" "TMPDIR is a file"                 TMPDIR="$W/a-file"
  check "$sh: TMPDIR a file: the file is unchanged" '[ -f "$W/a-file" ] && [ ! -s "$W/a-file" ]'
  canary_case "$sh" "TMPDIR is relative (rel)"         TMPDIR=rel
  canary_case "$sh" "TMPDIR is relative (.)"           TMPDIR=.
  canary_case "$sh" "mktemp prints a relative path"    PATH="$W/stub-dot:$PATH"
  canary_case "$sh" "mktemp prints the current folder" PATH="$W/stub-cwd:$PATH"
  # mktemp prints an existing, correctly named ANCESTOR of the current folder.
  mkdir -p "$W/stub-anc-$sh" "$W/hg-probe.fake1$sh/inner"
  printf '#!/bin/sh\necho %s\n' "$W/hg-probe.fake1$sh" > "$W/stub-anc-$sh/mktemp"
  chmod +x "$W/stub-anc-$sh/mktemp"
  CASE_DIR="$W/hg-probe.fake1$sh/inner"
  canary_case "$sh" "mktemp prints an ancestor of the current folder" PATH="$W/stub-anc-$sh:$PATH"
  check "$sh: ancestor: the ancestor is untouched" \
    '[ -d "$W/hg-probe.fake1$sh/inner" ] && [ ! -e "$W/hg-probe.fake1$sh/created-by-child" ]'

  # The cleanup re-checks, run from the EXIT trap. Targets are inside $W.
  C="$W/hg-probe.cwd$sh"; mkdir -p "$C"
  refusal_case "$sh" "cleanup refuses the starting folder" "$C" "$C"
  C="$W/case-ren$sh"; mkdir -p "$C"
  refusal_case "$sh" "cleanup refuses a name without the prefix" "$C" "$C/other"

  # A second hg_sandbox while one is recorded dies; re-sourcing keeps the record.
  N=$((N + 1)); C="$W/case-$N"; mkdir -p "$C" "$W/tmp2-$sh" && cd "$C" || exit 1
  printf '# case %s: %s: a second hg_sandbox — pwd: %s\n' "$N" "$sh" "$(pwd)"
  run_sh "$sh" "$(pre "$sh");"'hg_sandbox hg-probe
. "$1/sandbox.sh" || exit 1
hg_sandbox hg-probe
echo REACHED' TMPDIR="$W/tmp2-$sh"
  cd "$W" || exit 1
  check "$sh: second hg_sandbox: dies" '[ "$RC" -ne 0 ] && [ "$OUT" != REACHED ]'
  check "$sh: second hg_sandbox: says why" 'case "$ERR" in *"already recorded"*) true ;; *) false ;; esac'
  check "$sh: second hg_sandbox: the first one is still removed at exit" '[ -z "$(ls -A "$W/tmp2-$sh")" ]'

  # INT: the script stops (exit 130) instead of going on to recreate "$T/…".
  N=$((N + 1)); C="$W/case-$N"; mkdir -p "$C" "$W/tmp3-$sh" && cd "$C" || exit 1
  printf '# case %s: %s: INT during the run — pwd: %s\n' "$N" "$sh" "$(pwd)"
  run_sh "$sh" "$(pre "$sh");"'hg_sandbox hg-probe
kill -INT $$
mkdir -p "$HG_SANDBOX/recreated"
echo CONTINUED' TMPDIR="$W/tmp3-$sh"
  cd "$W" || exit 1
  check "$sh: INT: the script stops with 130" '[ "$RC" -eq 130 ] && [ "$OUT" != CONTINUED ]'
  check "$sh: INT: the sandbox is gone" '[ -z "$(ls -A "$W/tmp3-$sh")" ]'

  # HG_SANDBOX_RAW: unresolved, but no doubled or trailing slash.
  N=$((N + 1)); C="$W/case-$N"; mkdir -p "$C" "$W/tmp4-$sh" && cd "$C" || exit 1
  printf '# case %s: %s: TMPDIR with trailing slashes — pwd: %s\n' "$N" "$sh" "$(pwd)"
  run_sh "$sh" "$(pre "$sh");"'hg_sandbox hg-probe
printf "%s\n" "$HG_SANDBOX_RAW"' TMPDIR="$W/tmp4-$sh//"
  cd "$W" || exit 1
  check "$sh: RAW: tidied" 'case "$OUT" in *//*|*/) false ;; "$W/tmp4-$sh/hg-probe."?*) true ;; *) false ;; esac'
}

chmod +x "$W"/stub-*/mktemp
suite bash
if command -v zsh >/dev/null 2>&1; then
  suite zsh
else
  echo "SKIP zsh cases: zsh is not installed"
fi

printf '%s ok, failed=%s\n' "$OK" "$FAILED"
exit "$FAILED"
