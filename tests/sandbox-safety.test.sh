#!/usr/bin/env bash
# sandbox-safety.test.sh — tests/sandbox.sh refuses a temp folder it cannot
# trust, before anything is created or deleted.
#
# Regression (7 Dec 2026): `T="$(cd "$(mktemp -d)" && pwd -P)"` with a failing
# mktemp gave T = the current folder, and the EXIT trap's rm -rf deleted it.
#
# Every case runs a child bash that sources sandbox.sh, sets the cleanup trap
# FIRST (harsher than the tests do), calls hg_sandbox, and would then write into
# the sandbox. The child runs in a case folder inside this suite's own sandbox
# (made by a checked hg_sandbox under the default temp location), never in the
# repository; a canary file in that case folder must survive.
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
chmod +x "$W"/stub-*/mktemp
: > "$W/a-file"

# The child: the trap first, then hg_sandbox, then what a test would do next.
CHILD='. "$1/sandbox.sh" || exit 1
trap "hg_sandbox_cleanup" EXIT
hg_sandbox hg-probe
: > "$HG_SANDBOX/created-by-child"
echo REACHED'
# The same under zsh, set up the way strict-hook.test.zsh is.
ZCHILD='emulate -L zsh
setopt no_unset
. "$1/sandbox.sh" || exit 1
trap "hg_sandbox_cleanup" EXIT INT TERM
hg_sandbox hg-probe
: > "$HG_SANDBOX/created-by-child"
echo REACHED'
SH=bash; SHCHILD="$CHILD"   # run_case runs: $SH -c "$SHCHILD"

N=0
# run_case <label> <env assignment…> — runs the child in a fresh case folder.
run_case() {
  local label="$1"; shift
  N=$((N + 1)); C="$W/case-$N"
  mkdir -p "$C" && : > "$C/canary" || { echo "FAIL could not set up $C"; exit 1; }
  cd "$C" || exit 1
  printf '# case %s: %s — pwd: %s\n' "$N" "$label" "$(pwd)"
  BEFORE="$(ls -A "$C")"
  if [ "$SH" = zsh ]; then
    OUT="$(env "$@" zsh -f -c "$SHCHILD" child "$TESTS" 2>"$W/case-$N.err")"; RC=$?
  else
    OUT="$(env "$@" bash -c "$SHCHILD" child "$TESTS" 2>"$W/case-$N.err")"; RC=$?
  fi
  ERR="$(cat "$W/case-$N.err")"
  AFTER="$(ls -A "$C" 2>/dev/null)"
  cd "$W" || exit 1
  check "$label: exits non-zero" '[ "$RC" -ne 0 ]'
  check "$label: stops before the test body" '[ "$OUT" != REACHED ]'
  check "$label: says why on stderr" 'case "$ERR" in *"sandbox: "*) true ;; *) false ;; esac'
  check "$label: the current folder still exists" '[ -d "$C" ]'
  check "$label: the canary still exists" '[ -f "$C/canary" ]'
  check "$label: nothing created or removed in the current folder" '[ "$AFTER" = "$BEFORE" ]'
}

run_case "mktemp fails"               PATH="$W/stub-fail:$PATH"
run_case "mktemp prints nothing"      PATH="$W/stub-empty:$PATH"
run_case "TMPDIR is a missing folder" TMPDIR="$W/missing"
check "TMPDIR missing: the missing folder was not created" '[ ! -e "$W/missing" ]'
run_case "TMPDIR is a file"           TMPDIR="$W/a-file"
check "TMPDIR a file: the file is unchanged" '[ -f "$W/a-file" ] && [ ! -s "$W/a-file" ]'
run_case "mktemp prints a relative path" PATH="$W/stub-dot:$PATH"
run_case "mktemp prints the current folder" PATH="$W/stub-cwd:$PATH"

# --- the cleanup re-checks: a recorded path it must refuse --------------------
# Both targets are case folders inside $W, so a broken check deletes only them.
N=$((N + 1)); C="$W/hg-probe.cwd$N"; mkdir -p "$C" && : > "$C/canary" || exit 1
cd "$C" || exit 1
printf '# case %s: cleanup refuses the starting folder — pwd: %s\n' "$N" "$(pwd)"
ERR="$(bash -c '. "$1/sandbox.sh" || exit 1
_HG_SB_CWD0="$(pwd -P)"; _HG_SB_MADE="$_HG_SB_CWD0"; _HG_SB_PRE=hg-probe
hg_sandbox_cleanup' child "$TESTS" 2>&1)"; RC=$?
cd "$W" || exit 1
check "cleanup of the starting folder: refused" '[ "$RC" -ne 0 ] && [ -f "$C/canary" ]'
check "cleanup of the starting folder: says why" 'case "$ERR" in *"refusing to remove"*) true ;; *) false ;; esac'

N=$((N + 1)); C="$W/case-$N"; mkdir -p "$C/other" && : > "$C/other/canary" || exit 1
cd "$C" || exit 1
printf '# case %s: cleanup refuses a name without the prefix — pwd: %s\n' "$N" "$(pwd)"
ERR="$(bash -c '. "$1/sandbox.sh" || exit 1
_HG_SB_CWD0="$(pwd -P)"; _HG_SB_MADE="$_HG_SB_CWD0/other"; _HG_SB_PRE=hg-probe
hg_sandbox_cleanup' child "$TESTS" 2>&1)"; RC=$?
cd "$W" || exit 1
check "cleanup of an unprefixed folder: refused" '[ "$RC" -ne 0 ] && [ -f "$C/other/canary" ]'

# --- the good path: made under a given TMPDIR, removed by the trap ------------
# good_run <shell> — a normal run: the body runs, the EXIT trap removes the
# sandbox, stderr stays empty (no "sandbox:" refusal at exit).
good_run() {
  local sh="$1"
  N=$((N + 1)); C="$W/case-$N"; mkdir -p "$C" "$W/tmpok-$sh" && : > "$C/canary" || exit 1
  cd "$C" || exit 1
  printf '# case %s: %s, a working mktemp — pwd: %s\n' "$N" "$sh" "$(pwd)"
  if [ "$sh" = zsh ]; then
    OUT="$(env TMPDIR="$W/tmpok-$sh" zsh -f -c "$ZCHILD" child "$TESTS" 2>"$W/case-$N.err")"; RC=$?
  else
    OUT="$(env TMPDIR="$W/tmpok-$sh" bash -c "$CHILD" child "$TESTS" 2>"$W/case-$N.err")"; RC=$?
  fi
  ERR="$(cat "$W/case-$N.err")"
  cd "$W" || exit 1
  check "$sh working mktemp: the body runs" '[ "$RC" -eq 0 ] && [ "$OUT" = REACHED ]'
  check "$sh working mktemp: the sandbox is gone after exit" '[ -z "$(ls -A "$W/tmpok-$sh")" ]'
  check "$sh working mktemp: stderr is empty" '[ -z "$ERR" ]'
  check "$sh working mktemp: the current folder is untouched" '[ -f "$C/canary" ] && [ "$(ls -A "$C")" = canary ]'
}
good_run bash

# --- zsh: strict-hook.test.zsh's setup, normal run and the canary cases -------
if command -v zsh >/dev/null 2>&1; then
  good_run zsh
  SH=zsh; SHCHILD="$ZCHILD"
  run_case "zsh: mktemp fails"               PATH="$W/stub-fail:$PATH"
  run_case "zsh: mktemp prints nothing"      PATH="$W/stub-empty:$PATH"
  run_case "zsh: TMPDIR is a missing folder" TMPDIR="$W/missing"
  check "zsh: TMPDIR missing: the missing folder was not created" '[ ! -e "$W/missing" ]'
  run_case "zsh: TMPDIR is a file"           TMPDIR="$W/a-file"
  run_case "zsh: mktemp prints the current folder" PATH="$W/stub-cwd:$PATH"
  SH=bash; SHCHILD="$CHILD"
else
  echo "skip zsh cases: zsh is not installed"
fi

printf '%s ok, failed=%s\n' "$OK" "$FAILED"
exit "$FAILED"
