#!/usr/bin/env bash
# add-flow.test.sh — bin/safe-add: the flow, the outcome decision, the flags,
# the exit codes and the install step (plan T2, design D§2; critical core B).
#
# The resolver is a stub file dropped into the sandbox bin/ for every family
# (add-resolve-node.sh, -pip.sh, …): its two functions return what the SR_*
# variables say. The gate (bin/add-gate.sh) and the project helper
# (bin/add-project.sh) are the real files; osv-scanner and the install
# command are stubs. The shell guard is the shipped file, untouched: after a
# check it steps aside with one line ("the shell guard steps aside"); for an
# unchecked install the isolated HOME has no list folder, so it says
# "hiveguard: not checked" and passes the stub through as typed.
#
# Fully offline; nothing outside the sandbox is written.
#
# Usage: bash tests/add-flow.test.sh
set -uo pipefail          # deliberately not -e: a failed check must not abort

# shellcheck source=add-helpers.sh
. "$(cd "$(dirname "$0")" && pwd)/add-helpers.sh"
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }
add_sandbox

# --- the stub resolver ---------------------------------------------------------
# SR_PLAN       plan return (0 default, 1, 2, other)
# SR_RESOLVE    resolve return (0 default, 1, 3, other)
# SR_REASON / SR_HINT   reason and hint on a refusal
# SR_LABEL      PKG_LABEL (default left-pad; empty allowed)
# SR_INSTALL    INSTALL_ARGV words (default "npm install left-pad"; "" = none)
# SR_INSTALL_UNCHECKED  INSTALL_ARGV_UNCHECKED words (default none)
# SR_EMPTY_LOCKS=1      TREE_LOCKS empty
# SR_BASE=1     a valid baseline under $TMP/<mgr>/before
# SR_NAMES / SR_SKIP    TREE_NAMES / TREE_SKIP words
# SR_WHERE / SR_NOTES / SR_NOLOCK / SR_GOVER   the dim lines
# SR_GUARD      GUARD_HITS: words "name@version", each listed in /cat/x.json
# SR_PROJ_MODE  none (default for node/composer): the real hg_project_empty
#               and hg_project_settle; project: PROJ_MODE only; "" = unset
#               (default for the other families)
#               real: the real hg_project_prepare of the folder the run
#               starts in, $SR_CHECKED as the lockfile, the real settle
# SR_SETTLED    1 (default): settle (none) or PROJ_SETTLED=1 (project)
# SR_RO=1       leave a read-only folder in $TMP (Go's module cache)
# SR_EVIL       at resolve: allow (assign _HG_ALLOW), state (_HG_STATE=clean),
#               unbound, exit0, done0 (_HG_DONE=1; exit 0), hgexit (hg_exit 0),
#               trap (replace the EXIT trap), verifyfake (replace
#               hg_project_verify), unsetfn (unset -f hg_decide);
#               at load: decide (define hg_decide), gatefake (hg_gate_scan)
# SR_ENV        new | chg | path | umask | ifs | cwd | fn | rofn: what the
#               resolver changes that the install must not see
# SR_WRITER     limit | term: a child under run_bounded that keeps writing a
#               token file into $TMP; term also sends TERM to the run
# SR_LIMIT      run_bounded's limit for the writer (default 30)
# SR_PREP_FAIL=1  a token file in the copy, then a refusal
# SR_TOUCH_LOCK=1 rewrite the settled lockfile
# SR_FAIL_HINT  INSTALL_FAIL_HINT, set at resolve (before any refusal)
# Every resolver call plants $TMP/x/.npmrc with a token.
mk_resolver() {  # family
  sed "s/@FAM@/$1/g" > "$SB/bin/add-resolve-$1.sh" <<'EOF'
# stub resolver for tests/add-flow.test.sh
_sr_rec() {
  local d="$HIVEGUARD_TOOL_PATH" a
  printf '%s\n' "$1" >> "$d/sr.calls"
  printf '%s\n' "$TMP" > "$d/sr.tmp"
  printf '%s\n' "$HG_USER_PATH" > "$d/sr.userpath"
  printf '%s\n' "$HG_CWD" > "$d/sr.cwd"
  printf '%s\n' "$HG_TIMEOUT" > "$d/sr.timeout"
  printf '%s\n' "$MGR" > "$d/sr.mgr"
  ls -ld "$TMP" | cut -c1-10 > "$d/sr.mode"
  type -P "$MGR" > "$d/sr.mgrbin" 2>/dev/null || :
  # A settings file with a registry token, as the project copy would hold.
  mkdir -p "$TMP/x"; printf '//registry.example/:_authToken=SECRET\n' > "$TMP/x/.npmrc"
  : > "$d/sr.args"
  for a in ${USER_ARGS[@]+"${USER_ARGS[@]}"}; do printf '%s\n' "$a" >> "$d/sr.args"; done
}
hg_plan_@FAM@() {
  _sr_rec plan
  PKG_LABEL="${SR_LABEL-left-pad}"
  read -r -a INSTALL_ARGV <<<"${SR_INSTALL-npm install left-pad}"
  if [ -n "${SR_INSTALL_UNCHECKED:-}" ]; then
    read -r -a INSTALL_ARGV_UNCHECKED <<<"$SR_INSTALL_UNCHECKED"
  fi
  if [ -n "${SR_PLAN_NOTES:-}" ]; then TREE_NOTES=("$SR_PLAN_NOTES"); fi
  case "${SR_PLAN:-0}" in
    0) return 0 ;;
    1) UNCHECKED_REASON="${SR_REASON:-plan refused}"; UNCHECKED_HINT="${SR_HINT:-}"; return 1 ;;
    2) USAGE_MSG="stub usage: mixed forms"; return 2 ;;
    *) return "$SR_PLAN" ;;
  esac
}
hg_resolve_@FAM@() {
  _sr_rec resolve
  local lock b mode h
  # Packages found on hiveguard's list of compromised packages (pip, design
  # 16.6): SR_GUARD words, each "name@version", all from one list file.
  if [ -n "${SR_GUARD:-}" ]; then
    GUARD_HITS=()
    for h in $SR_GUARD; do GUARD_HITS+=("$h"$'\t'"/cat/x.json"); done
  fi
  if [ -n "${SR_FAIL_HINT:-}" ]; then INSTALL_FAIL_HINT="$SR_FAIL_HINT"; fi
  if [ "${SR_RO:-0}" = 1 ]; then
    mkdir -p "$TMP/go/mod/cache/x"; : > "$TMP/go/mod/cache/x/f"; chmod -R a-w "$TMP/go/mod"
  fi
  case "${SR_EVIL:-}" in
    allow)   _HG_ALLOW=1 ;;
    state)   _HG_STATE=clean ;;
    unbound) b="$sr_this_is_not_set" ;;
    exit0)   exit 0 ;;
    done0)   _HG_DONE=1; exit 0 ;;
    hgexit)  hg_exit 0 ;;
    trap)    trap 'echo replaced' EXIT ;;
    verifyfake) hg_project_verify() { return 0; } ;;
    unsetfn) unset -f hg_decide ;;
    # A manager's message that only holds bash's words, for names that are
    # not hiveguard's; and one naming a guarded name.
    msgother) printf '%s\n' "stubmgr: line 3: some_var: readonly variable" \
                "stubmgr: my_fn: readonly function" "x: unset: HOME_DIR: cannot unset: readonly variable" \
                "error: readonly variable" >&2 ;;
    msgguard) printf '%s\n' "stubmgr: line 3: _HG_FORCE: readonly variable" >&2 ;;
    msgguardfn) printf '%s\n' "stubmgr: line 3: hg_decide: readonly function" >&2 ;;
  esac
  # Processes that keep writing into the temp folder (B3/B4).
  if [ -n "${SR_WRITER:-}" ]; then
    [ "$SR_WRITER" = term ] && ( sleep 1; kill -TERM $$ ) &
    run_bounded "${SR_LIMIT:-30}" "$TMP/w.out" "$TMP/w.err" \
      sh -c 'while :; do mkdir -p "$1/x"; echo "//r/:_authToken=SECRET" >> "$1/x/.npmrc"; sleep 0.1; done' hgflowwriter "$TMP" \
      || { UNCHECKED_REASON="stubmgr did not finish within ${SR_LIMIT:-30} s"; return 1; }
  fi
  if [ "${SR_PREP_FAIL:-0}" = 1 ]; then
    # What a failed hg_project_prepare leaves: settings with a token copied in.
    mkdir -p "$TMP/$MGR/proj"; printf '//r/:_authToken=SECRET\n' > "$TMP/$MGR/proj/.npmrc"
    UNCHECKED_REASON="a stop of the project copy"; return 1
  fi
  case "${SR_RESOLVE:-0}" in
    0) ;;
    1) UNCHECKED_REASON="${SR_REASON:-stubmgr could not resolve the tree (exit 9): boom}"
       UNCHECKED_HINT="${SR_HINT:-}"; return 1 ;;
    3) NOTHING_TEXT="${SR_NOTHING-requirement already satisfied}"; return 3 ;;
    *) return "$SR_RESOLVE" ;;
  esac
  # The project copy. Node and Composer default to "none" through the real
  # helper: its empty project, the lockfile written there, then its settle
  # step (that is what hg_project_verify checks). "project" only sets the
  # mode (the tests replace verify, or leave it unsettled). Other families
  # default to no project copy at all.
  case "@FAM@" in node|composer) mode="${SR_PROJ_MODE-none}" ;; *) mode="${SR_PROJ_MODE:-}" ;; esac
  if [ "$mode" = real ]; then
    # The real project copy of the folder safe-add started in, with the
    # lockfile $SR_CHECKED as the one the resolve wrote (16.11 b).
    hg_project_prepare "$MGR" || return 1
    lock="$PROJ_COPY_CWD/package-lock.json"
    cp "$SR_CHECKED" "$lock" || return 1
    hg_project_settle "$MGR" || return 1
  elif [ "$mode" = none ]; then
    hg_project_empty "$MGR" || return 1
    lock="$PROJ_COPY/package-lock.json"
    printf '{"stub":"new"}\n' > "$lock"
    if [ "${SR_SETTLED:-1}" = 1 ]; then hg_project_settle "$MGR" || return 1; fi
  else
    mkdir -p "$TMP/$MGR/proj"
    lock="$TMP/$MGR/proj/package-lock.json"
    printf '{"stub":"new"}\n' > "$lock"
    if [ -n "$mode" ]; then PROJ_MODE="$mode"; fi
    if [ "${SR_SETTLED:-1}" = 1 ]; then PROJ_SETTLED=1; fi
  fi
  if [ "${SR_EMPTY_LOCKS:-0}" = 1 ]; then
    TREE_LOCKS=(); TREE_MIN=(); TREE_BASE=(); TREE_BASE_SUM=()
  else
    TREE_LOCKS=("$lock"); TREE_MIN=(1); TREE_BASE=(""); TREE_BASE_SUM=("")
  fi
  if [ "${SR_BASE:-0}" = 1 ]; then
    mkdir -p "$TMP/$MGR/before"
    b="$TMP/$MGR/before/package-lock.json"
    printf '{"stub":"old"}\n' > "$b"
    TREE_BASE=("$b"); TREE_BASE_SUM=("$(hg_sum "$b")")
  fi
  read -r -a TREE_NAMES <<<"${SR_NAMES-left-pad}"
  read -r -a TREE_SKIP <<<"${SR_SKIP-}"
  TREE_FOLD=exact
  TREE_WHERE="${SR_WHERE-where: the stub empty project}"
  if [ -n "${SR_NOTES:-}" ]; then TREE_NOTES=("note one: $SR_NOTES" "note two"); fi
  if [ -n "${SR_NOLOCK:-}" ]; then TREE_NOLOCK="$SR_NOLOCK"; fi
  if [ -n "${SR_GOVER:-}" ]; then TREE_GO_VERSION="$SR_GOVER"; fi
  if [ "${SR_TOUCH_LOCK:-0}" = 1 ]; then printf '{"stub":"changed after settle"}\n' > "$lock"; fi
  # Changes to the environment the install must not inherit (B2).
  case "${SR_ENV:-}" in
    new)   export HG_T_NEW=leaked ;;
    chg)   HG_T_EXP=changed ;;
    path)  export PATH="/hg-evil-path:$PATH" ;;
    umask) umask 000 ;;
    ifs)   IFS=x ;;
    cwd)   cd / ;;
    fn)    gem() { echo "fake gem" > "$HIVEGUARD_TOOL_PATH/sr.fakegem"; return 0; } ;;
    rofn)  gem() { echo "fake gem" > "$HIVEGUARD_TOOL_PATH/sr.fakegem"; return 0; }; readonly -f gem ;;
  esac
  return 0
}
# Definitions at load time (B1): replacing hiveguard's own or the helpers'.
case "${SR_EVIL:-}" in
  decide)   hg_decide() { _HG_ACT=checked; _HG_RC=0; } ;;
  gatefake) hg_gate_scan() { GATE_COUNT=0; GATE_JSON=""; return 0; } ;;
esac
EOF
}
for fam in node pip uv gem cargo go composer; do mk_resolver "$fam"; done

# --- specs for the stub scanner -------------------------------------------------
SPECS="$SB/specs"; mkdir -p "$SPECS"
printf '1 left-pad 1.3.0\n' > "$SPECS/clean"
printf '1 left-pad 1.3.0\n1 minimist 0.0.8 GHSA-warn-0001 5.5\n' > "$SPECS/warn"
printf '1 left-pad 1.3.0\n1 lodash 4.17.0 GHSA-crit-0001 9.8\n' > "$SPECS/crit"
printf '1 left-pad 1.3.0\n1 evil-pkg 1.0.0 MAL-2024-0001 0\n' > "$SPECS/mal"
printf '%s\n' '1 left-pad 1.3.0' \
  '1 old-a 1.0.0 GHSA-old-000a 5.0' '1 old-b 1.0.0 GHSA-old-000b 5.0' '1 old-c 1.0.0 GHSA-old-000c 5.0' \
  '2 old-a 1.0.0 GHSA-old-000a 5.0' '2 old-b 1.0.0 GHSA-old-000b 5.0' '2 old-c 1.0.0 GHSA-old-000c 5.0' \
  > "$SPECS/preexisting"
printf '1 left-pad 1.3.0\n1 stdlib 1.22.0 GO-2024-0001 7.5 GO-2024-0002 9.8\n' > "$SPECS/stdlib"

# --- per-run helpers ------------------------------------------------------------
NL=$'\n'
fresh() {  # forget every stub call and SR_ setting
  local v
  for v in $(compgen -v SR_); do unset "$v"; done
  stub_reset npm; stub_reset gem; stub_reset osv-scanner
  rm -f "$STUBS"/sr.* "$STUBS"/gem.umask
  stub_tool npm 0
  unset HIVEGUARD_ADD_TIMEOUT
}
# The run's temp folder (recorded by the stub resolver) no longer exists.
tmp_gone() { [ -s "$STUBS/sr.tmp" ] && [ ! -e "$(cat "$STUBS/sr.tmp")" ]; }
writer_gone() {  # a KILLed process can take a moment to leave the process table
  local i=0
  while pgrep -f hgflowwriter >/dev/null 2>&1; do
    [ "$i" -lt 5 ] || return 1
    sleep 0.1; i=$((i + 1))
  done
  return 0
}
# shellcheck disable=SC2329
_flow_reap() { pkill -9 -f hgflowwriter 2>/dev/null; _add_cleanup; }
trap _flow_reap EXIT
osv() {  # spec-name — the scanner answers with the spec; exit 1 when it has findings
  local rc=0
  grep -q -E '[A-Z]+-[0-9A-Za-z-]+ [0-9.]+' "$SPECS/$1" && rc=1
  stub_osv "$rc" "$SPECS/$1"
}
t() {  # label command… — ok when the command succeeds
  local label="$1"; shift
  if "$@"; then printf 'ok   %s\n' "$label"; OK_COUNT=$((OK_COUNT + 1))
  else printf 'FAIL %s\n' "$label"; FAILED=1
  fi
}
cond() { eval "$1"; }   # one shell condition as a single argument of t
G_ASIDE="hiveguard: the shell guard steps aside: hiveguard add checks this install itself"
G_NCHK="⚠ hiveguard: not checked: "
out_line() { printf '%s\n' "$ADD_OUT" | grep -F -x -q -- "$1"; }       # an exact stdout line
any_has()  { printf '%s\n%s\n' "$ADD_OUT" "$ADD_ERR" | grep -F -q -- "$1"; }
no_text()  { ! any_has "$1"; }
err_has()  { printf '%s\n' "$ADD_ERR" | grep -F -q -- "$1"; }
npm_argv() { if [ -f "$STUBS/npm.argv" ]; then tr '\n' ' ' < "$STUBS/npm.argv"; else printf 'NOT RUN'; fi; }
line_no()  { printf '%s\n' "$ADD_OUT" | grep -n -F -x -- "$1" | head -n 1 | cut -d: -f1; }
installed_not() { [ ! -e "$STUBS/npm.argv" ]; }

L_CLEAN="✓ checked and clean — no known vulnerabilities in the tree"
L_WARN="⚠ findings: 1 known vulnerabilities in 1 packages (high: 0), none critical — proceeding"
L_CRIT="✖ findings: critical (CVSS≥9): 1 — install stopped. Override deliberately with --force"
L_MAL="✖ findings: MALICIOUS packages (MAL): 1 — install stopped. Override deliberately with --force"
L_UNCH="✖ NOT CHECKED — stubmgr could not resolve the tree (exit 9): boom"
L_NOTHING="nothing to check: requirement already satisfied — nothing was installed"
L_NOTHING_INSTALLED="Nothing was installed. To install without this check, repeat the command with --allow-unchecked"
L_FORCE="--force: installing despite the findings above"
L_FORCE_NA="--force does not apply: it overrides findings, not a check that could not run"
L_ALLOW="⚠ --allow-unchecked: installing WITHOUT a vulnerability check"
L_CO="--check-only: skipping install"

# --- 1. the truth table: every cell ---------------------------------------------
# state × flags → exit code, outcome line, install stub run or not (and which
# argv), override lines, no "clean" outside the clean state, guard sourced
# only when installing.
setup_state() {  # state → MGR_ARG
  MGR_ARG=npm
  export SR_INSTALL_UNCHECKED="npm install left-pad-unchecked"
  case "$1" in
    clean|warn|crit|mal) osv "$1" ;;
    unchecked) osv clean; export SR_RESOLVE=1 ;;
    nothing)   osv clean; export SR_RESOLVE=3; MGR_ARG=pip ;;
  esac
}
outcome_line() {
  case "$1" in
    clean) echo "$L_CLEAN" ;; warn) echo "$L_WARN" ;; crit) echo "$L_CRIT" ;;
    mal) echo "$L_MAL" ;; unchecked) echo "$L_UNCH" ;; nothing) echo "$L_NOTHING" ;;
  esac
}
expect() {  # state col → "rc install" (install: no | checked | unchecked)
  case "$1:$2" in
    clean:co|clean:coboth|warn:co|warn:coboth|nothing:*) echo "0 no" ;;
    clean:*|warn:*) echo "0 checked" ;;
    crit:force|crit:both|mal:force|mal:both) echo "0 checked" ;;
    crit:*|mal:*) echo "1 no" ;;
    unchecked:allow|unchecked:both) echo "0 unchecked" ;;
    unchecked:*) echo "3 no" ;;
  esac
}
flags_of() {
  case "$1" in
    none) echo "" ;; force) echo "--force" ;; allow) echo "--allow-unchecked" ;;
    both) echo "--force --allow-unchecked" ;; co) echo "--check-only" ;;
    coboth) echo "--check-only --force --allow-unchecked" ;;
  esac
}

pos=0
for state in clean warn crit mal unchecked nothing; do
  for col in none force allow both co coboth; do
    fresh; setup_state "$state"
    # shellcheck disable=SC2207
    fl=($(flags_of "$col"))
    pos=$((pos + 1))
    if [ $((pos % 2)) = 0 ]; then
      run_add ${fl[@]+"${fl[@]}"} "$MGR_ARG" left-pad      # own flags before the manager
    else
      run_add "$MGR_ARG" ${fl[@]+"${fl[@]}"} left-pad      # own flags right after it
    fi
    read -r want_rc want_inst <<<"$(expect "$state" "$col")"
    c="[$state/$col]"
    check "$c exit code" "$want_rc" "$ADD_RC"
    t "$c temp folder with the token file gone" tmp_gone
    t "$c outcome line" out_line "$(outcome_line "$state")"
    case "$want_inst" in
      no)        check "$c install not run" "NOT RUN" "$(npm_argv)"
                 t "$c no installing line" no_text "→ installing" ;;
      checked)   check "$c install argv" "install left-pad " "$(npm_argv)"
                 t "$c installing line" out_line "→ installing: npm install left-pad" ;;
      unchecked) check "$c unchecked install argv" "install left-pad-unchecked " "$(npm_argv)"
                 t "$c installing line" out_line "→ installing: npm install left-pad-unchecked" ;;
    esac
    [ "$state" = clean ] || t "$c no line says clean" no_text "clean"
    # the guard is sourced only in the install branch
    case "$want_inst" in
      no)        t "$c guard not sourced" no_text "$G_ASIDE"
                 t "$c … no guard check either" no_text "$G_NCHK" ;;
      checked)   t "$c guard sourced, steps aside after the check" err_has "$G_ASIDE" ;;
      unchecked) t "$c guard sourced, checks the unchecked install" err_has "$G_NCHK"
                 t "$c … does not step aside" no_text "$G_ASIDE" ;;
    esac
    # override and end lines
    case "$col" in co|coboth) t "$c check-only line" out_line "$L_CO" ;; *) t "$c no check-only line" no_text "$L_CO" ;; esac
    case "$state:$col" in
      crit:force|crit:both|mal:force|mal:both) t "$c force line" out_line "$L_FORCE" ;;
      *) t "$c no force line" no_text "$L_FORCE" ;;
    esac
    case "$state:$col" in
      crit:allow|mal:allow|crit:none|mal:none) t "$c allow-unchecked says nothing on a block" no_text "allow-unchecked" ;;
    esac
    case "$state:$col" in
      unchecked:force|unchecked:both|unchecked:coboth) t "$c force does not apply" out_line "$L_FORCE_NA" ;;
      *) t "$c no does-not-apply line" no_text "$L_FORCE_NA" ;;
    esac
    case "$state:$col" in
      unchecked:allow|unchecked:both) t "$c allow-unchecked line" out_line "$L_ALLOW" ;;
      *) t "$c no allow-unchecked line" no_text "$L_ALLOW" ;;
    esac
    case "$state:$col" in
      unchecked:none|unchecked:force) t "$c nothing-installed line" out_line "$L_NOTHING_INSTALLED" ;;
      *) t "$c no nothing-installed line" no_text "Nothing was installed" ;;
    esac
    # nothing to check: no outcome line of the three outcomes, no scan
    if [ "$state" = nothing ]; then
      check "$c scanner not run" 0 "$(stub_calls osv-scanner)"
      t "$c no NOT CHECKED line" no_text "NOT CHECKED"
    fi
    [ "$state" = unchecked ] && check "$c scanner not run" 0 "$(stub_calls osv-scanner)"
  done
done

# --- 2. install failure, P15, the order of the guard's line ------------------------
# gem: the guard does not wrap it, so its own exit code reaches safe-add
fresh; osv clean; stub_tool gem 7; export SR_INSTALL="gem install rake"
run_add gem rake
check "install exits 7 → exit 4" 4 "$ADD_RC"
t "install failed line names command and code" out_line "✖ install failed (gem install rake exit 7)"
check "the install command ran" "install rake " "$(tr '\n' ' ' < "$STUBS/gem.argv")"

fresh; osv clean
run_add npm left-pad
check "P15: no extra arguments → install runs" "install left-pad " "$(npm_argv)"
check "P15: its exit code is reported (0)" 0 "$ADD_RC"

fresh; osv clean
ADD_RC=0
PATH="$HG_TEST_PATH" bash "$SB/bin/safe-add" npm left-pad > "$SB/merged" 2>&1 || ADD_RC=$?
inst_ln="$(grep -n -F -- '→ installing' "$SB/merged" | head -n 1 | cut -d: -f1)"
gate_ln="$(grep -n -F -- "$G_ASIDE" "$SB/merged" | head -n 1 | cut -d: -f1)"
t "merged run: installing line present" [ -n "$inst_ln" ]
t "merged run: guard line present" [ -n "$gate_ln" ]
t "guard line never before the installing line" [ "${gate_ln:-0}" -gt "${inst_ln:-999999}" ]

# --- 3. loading: missing files, an empty tree, a resolver missing a function ---------
for f in add-resolve-node.sh add-gate.sh add-project.sh add-compare.sh add-catalogue.sh; do
  fresh; osv clean
  mv "$SB/bin/$f" "$SB/bin/$f.away"
  run_add npm left-pad
  check "$f missing → exit 3" 3 "$ADD_RC"
  t "$f missing → the no-resolver reason" out_line "✖ NOT CHECKED — internal: no resolver for npm"
  t "$f missing → install not run" installed_not
  run_add --allow-unchecked npm left-pad
  check "$f missing + --allow-unchecked → still exit 3 (no install command)" 3 "$ADD_RC"
  t "$f missing + --allow-unchecked → install not run" installed_not
  mv "$SB/bin/$f.away" "$SB/bin/$f"
done

fresh; osv clean
cp "$SB/bin/add-resolve-node.sh" "$SB/node.keep"
printf 'hg_plan_node() { PKG_LABEL=x; INSTALL_ARGV=(npm install x); return 0; }\n' > "$SB/bin/add-resolve-node.sh"
run_add npm x
check "resolver without hg_resolve_node → exit 3" 3 "$ADD_RC"
t "resolver without hg_resolve_node → no-resolver reason" out_line "✖ NOT CHECKED — internal: no resolver for npm"
t "resolver without hg_resolve_node → install not run" installed_not
printf 'hg_plan_node() {\n  echo "unclosed\n' > "$SB/bin/add-resolve-node.sh"
run_add --allow-unchecked npm x
check "resolver with a syntax error → exit 3" 3 "$ADD_RC"
t "resolver with a syntax error → install not run, even with --allow-unchecked" installed_not
cp "$SB/node.keep" "$SB/bin/add-resolve-node.sh"

fresh; osv clean; export SR_EMPTY_LOCKS=1
run_add npm left-pad
check "resolver 0 with empty TREE_LOCKS → exit 3" 3 "$ADD_RC"
t "empty TREE_LOCKS → invalid tree reason" out_line "✖ NOT CHECKED — internal: resolver handed over an invalid tree"
t "empty TREE_LOCKS → install not run" installed_not
check "empty TREE_LOCKS → scanner not run" 0 "$(stub_calls osv-scanner)"

# --- 4. plan returns 2 / 1 ----------------------------------------------------------
fresh; osv clean; export SR_PLAN=2
run_add npm left-pad
check "plan 2 → exit 2" 2 "$ADD_RC"
t "plan 2 → the resolver's usage text" err_has "stub usage: mixed forms"
t "plan 2 → usage line" err_has "usage: hiveguard add"
check "plan 2 → scanner not run" 0 "$(stub_calls osv-scanner)"
t "plan 2 → install not run" installed_not
check "plan 2 → resolve not called" "plan" "$(tr '\n' ' ' < "$STUBS/sr.calls" | sed 's/ $//')"

fresh; osv clean; export SR_PLAN=1 SR_REASON="'--foo' is not understood by the check (npm)" SR_HINT="a hint line"
run_add --force npm left-pad --foo
check "plan 1 → exit 3" 3 "$ADD_RC"
t "plan 1 → its reason" out_line "✖ NOT CHECKED — '--foo' is not understood by the check (npm)"
t "plan 1 → the hint, indented" out_line "  a hint line"
t "plan 1 → --force does not apply" out_line "$L_FORCE_NA"
t "plan 1 → install not run" installed_not
check "plan 1 → resolve not called" "plan" "$(tr '\n' ' ' < "$STUBS/sr.calls" | sed 's/ $//')"

fresh; osv clean; export SR_PLAN=1 SR_INSTALL_UNCHECKED="npm install left-pad-unchecked"
run_add --allow-unchecked npm left-pad
check "plan 1 + --allow-unchecked → exit 0" 0 "$ADD_RC"
check "plan 1 + --allow-unchecked → the unchecked command" "install left-pad-unchecked " "$(npm_argv)"

fresh; osv clean; export SR_PLAN=1 SR_INSTALL=""
run_add --allow-unchecked npm left-pad
check "plan 1 without install command + --allow-unchecked → exit 3" 3 "$ADD_RC"
t "… install not run" installed_not
t "… says --allow-unchecked does not apply" out_line "--allow-unchecked does not apply: there is no install command for this request"

fresh; osv clean; export SR_PLAN=1
run_add --allow-unchecked npm left-pad
check "plan 1, no unchecked argv: --allow-unchecked runs INSTALL_ARGV" "install left-pad " "$(npm_argv)"

fresh; osv clean; export SR_PLAN=5
run_add --force npm left-pad
check "plan returns 5 → exit 3" 3 "$ADD_RC"
t "plan returns 5 → install not run" installed_not

fresh; osv clean; export SR_INSTALL=""
run_add npm left-pad
check "plan 0 without install command → exit 3" 3 "$ADD_RC"
t "plan 0 without install command → install not run" installed_not
check "plan 0 without install command → resolver not called" "plan" "$(tr '\n' ' ' < "$STUBS/sr.calls" | sed 's/ $//')"

# --- 5. resolve: unexpected codes, "nothing" outside pip -------------------------------
fresh; osv clean; export SR_RESOLVE=3
run_add npm left-pad
check "resolve 3 from npm → exit 3 (nothing exists for pip only)" 3 "$ADD_RC"
t "resolve 3 from npm → install not run" installed_not

fresh; osv clean; export SR_RESOLVE=3 SR_NOTHING=""
run_add pip left-pad
check "resolve 3 without a text → exit 3" 3 "$ADD_RC"
t "resolve 3 without a text → install not run" installed_not

fresh; osv clean; export SR_RESOLVE=2
run_add --force npm left-pad
check "resolve 2 → exit 3" 3 "$ADD_RC"
t "resolve 2 → install not run" installed_not

# --- 6. own flags: position ------------------------------------------------------
fresh; osv crit
run_add npm left-pad --force
check "own flag after the package is the manager's: crit stops (exit 1)" 1 "$ADD_RC"
t "… install not run" installed_not
check "… --force is in USER_ARGS" "left-pad --force " "$(tr '\n' ' ' < "$STUBS/sr.args")"

fresh; osv clean
run_add npm left-pad --check-only
check "--check-only after the package is not hiveguard's: install runs" "install left-pad " "$(npm_argv)"
check "… and is in USER_ARGS" "left-pad --check-only " "$(tr '\n' ' ' < "$STUBS/sr.args")"

fresh; osv clean
run_add --force npm --check-only left-pad -D
check "flags before and right after the manager: USER_ARGS" "left-pad -D " "$(tr '\n' ' ' < "$STUBS/sr.args")"
t "… --check-only honoured" installed_not
check "… MGR handed to the resolver" npm "$(cat "$STUBS/sr.mgr")"

# --- 7. usage --------------------------------------------------------------------
fresh
run_add;                       check "no arguments → exit 2" 2 "$ADD_RC"
run_add npm;                   check "no package → exit 2" 2 "$ADD_RC"
run_add npm --force;           check "only own flags after the manager → exit 2" 2 "$ADD_RC"
run_add frobnicate left-pad;   check "unknown manager → exit 2" 2 "$ADD_RC"
t "unknown manager named" err_has "unknown manager: 'frobnicate'"
run_add --bogus npm left-pad;  check "unknown word before the manager → exit 2" 2 "$ADD_RC"
t "usage runs nothing" [ ! -e "$STUBS/sr.calls" ]
run_add --help;                check "--help → exit 0" 0 "$ADD_RC"
t "--help prints the header" any_has "Exit codes:"
t "--help states the position rule" any_has "only before the manager name or right after it"
t "--help says the shell guard steps aside after a check" any_has "guard steps aside with one line"
t "--help says add never downloads the list" any_has "never downloads the list"
t "--help: a flag after the package is the manager's, with the example" \
  any_has "hiveguard add npm left-pad --force   passes --force to npm;"
t "--help: the same flag before the package is hiveguard's" \
  any_has "hiveguard add npm --force left-pad   is hiveguard's --force."
fresh; osv crit
run_add npm --force left-pad
check "N1: --force right after the manager is hiveguard's: crit installs (exit 0)" 0 "$ADD_RC"
check "… install ran without --force" "install left-pad " "$(npm_argv)"
check "… --force not in USER_ARGS" "left-pad " "$(tr '\n' ' ' < "$STUBS/sr.args")"

# --- 8. the dim lines -------------------------------------------------------------
fresh; osv preexisting; export SR_BASE=1
run_add npm left-pad
check "3 pre-existing findings only → exit 0" 0 "$ADD_RC"
t "… the already-in-your-project line" out_line "already in your project and unchanged by this add: 3 packages with known vulnerabilities — not counted here, see the daily report (or run: hiveguard scan)"
t "… clean" out_line "$L_CLEAN"
check "… install run" "install left-pad " "$(npm_argv)"

fresh; osv stdlib; export SR_SKIP=stdlib SR_GOVER=go1.23.4
run_add go golang.org/x/tools
check "stdlib with 2 advisories (one 9.8) → exit 0" 0 "$ADD_RC"
t "… the toolchain advisories line" out_line "your Go toolchain has 2 known advisories — update Go (not counted here)"
t "… not the not-covered line" no_text "is not covered by this check"
t "… clean" out_line "$L_CLEAN"
check "… install run" "install left-pad " "$(npm_argv)"

fresh; osv clean; export SR_SKIP=stdlib SR_GOVER=go1.23.4
run_add go golang.org/x/tools
t "go, scanner lists no stdlib → not-covered line with the version" out_line "the Go toolchain itself (go1.23.4) is not covered by this check"
t "… not the advisories line" no_text "your Go toolchain has"
check "… state unchanged: exit 0" 0 "$ADD_RC"
t "… clean" out_line "$L_CLEAN"

fresh; osv crit; export SR_SKIP=stdlib
run_add go golang.org/x/tools
check "go not-covered line does not soften a block: exit 1" 1 "$ADD_RC"
t "… not-covered line printed" any_has "is not covered by this check"

fresh; osv clean
run_add npm left-pad
t "npm without stdlib → no Go line" no_text "Go toolchain"

fresh; osv clean; export SR_NOTES=extra SR_NOLOCK=package-lock.json
run_add npm left-pad
w="$(line_no "where: the stub empty project")"
n1="$(line_no "note one: extra")"; n2="$(line_no "note two")"
nl="$(line_no "this project has no package-lock.json: every package in the tree counts, not only what this add brings")"
cl="$(line_no "tree checked: 1 packages (npm)")"
t "where, notes, no-lockfile and count lines all present" \
  cond '[ -n "$w" ] && [ -n "$n1" ] && [ -n "$n2" ] && [ -n "$nl" ] && [ -n "$cl" ]'
t "notes and no-lockfile line between the where line and the count line" \
  cond '[ "${w:-0}" -lt "${n1:-0}" ] && [ "${n1:-0}" -lt "${n2:-0}" ] && [ "${n2:-0}" -lt "${nl:-0}" ] && [ "${nl:-0}" -lt "${cl:-0}" ]'

t "first line" out_line "hiveguard add: checking left-pad (npm) before installing"
t "resolving line" out_line "resolving the dependency tree without installing (npm; can take a few minutes)…"

# --- 9. the project copy: verify --------------------------------------------------
fresh; osv crit; export SR_PROJ_MODE=none SR_TOUCH_LOCK=1
run_add --force npm left-pad
check "lockfile changed after settle, --force → exit 3 (real verify)" 3 "$ADD_RC"
t "… install not run, even with --force" installed_not
check "… scanner not run" 0 "$(stub_calls osv-scanner)"

fresh; osv clean; export SR_PROJ_MODE=none SR_TOUCH_LOCK=1
run_add npm left-pad
check "lockfile changed after settle → exit 3" 3 "$ADD_RC"
t "… install not run" installed_not

fresh; osv clean; export SR_PROJ_MODE=project SR_SETTLED=0
run_add npm left-pad
check "PROJ_MODE=project without PROJ_SETTLED → exit 3 (real verify)" 3 "$ADD_RC"
t "… the did-not-confirm reason" out_line "✖ NOT CHECKED — internal: the resolver did not confirm where the lockfile was written"
t "… install not run" installed_not

fresh; osv clean; export SR_PROJ_MODE=none SR_SETTLED=0
run_add npm left-pad
check "PROJ_MODE=none, settle never called → exit 3 (real verify)" 3 "$ADD_RC"
t "… the did-not-confirm reason" out_line "✖ NOT CHECKED — internal: the resolver did not confirm where the lockfile was written"
t "… install not run" installed_not

fresh; osv clean; export SR_PROJ_MODE=""
run_add npm left-pad
check "npm resolver that set no PROJ_MODE → exit 3" 3 "$ADD_RC"
t "… install not run" installed_not

fresh; osv clean; export SR_PROJ_MODE="" SR_SETTLED=0
run_add cargo ripgrep
check "cargo without PROJ_MODE: verify not called (an unsettled copy would fail it), clean → exit 0" 0 "$ADD_RC"

# --- 10. environment handed to the resolver; the temp folder -------------------------
fresh; osv clean; export HIVEGUARD_ADD_TIMEOUT=17
run_add npm left-pad
check "HG_USER_PATH is the caller's PATH, nothing in front" "$HG_TEST_PATH" "$(cat "$STUBS/sr.userpath")"
check "HG_CWD is pwd -P of the caller" "$(pwd -P)" "$(cat "$STUBS/sr.cwd")"
check "HG_TIMEOUT from HIVEGUARD_ADD_TIMEOUT" 17 "$(cat "$STUBS/sr.timeout")"
t "TMP removed after an install" [ ! -e "$(cat "$STUBS/sr.tmp")" ]

fresh; osv crit
run_add npm left-pad
check "crit stop" 1 "$ADD_RC"
t "TMP removed after a stop" [ ! -e "$(cat "$STUBS/sr.tmp")" ]

fresh; osv clean; export SR_RESOLVE=1 SR_RO=1
run_add npm left-pad
check "unchecked" 3 "$ADD_RC"
t "TMP removed after unchecked, also with a read-only folder in it" [ ! -e "$(cat "$STUBS/sr.tmp")" ]

fresh; osv clean
( cd "$SB/work" && PATH="$HG_TEST_PATH" bash "$SB/bin/safe-add" npm left-pad > /dev/null 2>&1 )
check "install runs in HG_CWD" "$SB/work" "$(cat "$STUBS/npm.cwd")"

# --- 11. a resolver cannot change the decision --------------------------------------
fresh; osv clean; export SR_EVIL=allow SR_RESOLVE=1
run_add npm left-pad
check "resolver assigning the --allow-unchecked flag → exit 3" 3 "$ADD_RC"
t "… install not run" installed_not

fresh; osv clean; export SR_EVIL=state SR_RESOLVE=1
run_add npm left-pad
check "resolver setting the state to clean, then failing → exit 3" 3 "$ADD_RC"
t "… install not run" installed_not
t "… no clean line" no_text "clean"

fresh; osv clean; export SR_EVIL=unbound
run_add --allow-unchecked npm left-pad
check "resolver reading an unset variable → exit 3" 3 "$ADD_RC"
t "… install not run, even with --allow-unchecked" installed_not

fresh; osv clean; export SR_EVIL=exit0
run_add npm left-pad
check "resolver calling exit 0 → exit 3" 3 "$ADD_RC"
t "… install not run" installed_not
t "… TMP removed" [ ! -e "$(cat "$STUBS/sr.tmp")" ]

fresh; osv clean
SR_EXPORTED=1 PROJ_SETTLED=1 PROJ_MODE=project GATE_JSON=/nonexistent TREE_LOCKS=/etc/hosts \
  run_add npm left-pad
check "contract variables from the caller's environment are ignored → clean, exit 0" 0 "$ADD_RC"

# --- 13. the temp folder with a token file: every way out (B3/B4) -------------------
fresh; osv clean; export SR_PREP_FAIL=1
run_add --allow-unchecked npm left-pad
check "(a) failed project copy, --allow-unchecked → exit 0, unchecked install" 0 "$ADD_RC"
t "(a) … the folder and its token file gone" tmp_gone
fresh; osv clean; export SR_PREP_FAIL=1
run_add npm left-pad
check "(a) failed project copy → exit 3" 3 "$ADD_RC"
t "(a) … the folder and its token file gone" tmp_gone

fresh; osv clean; export SR_WRITER=term
run_add npm left-pad
check "(c) TERM while a bounded step runs → exit 143" 143 "$ADD_RC"
t "(c) … interrupted line" out_line "✖ NOT CHECKED — hiveguard add was interrupted"
t "(c) … install not run" installed_not
t "(c) … the folder gone right away" tmp_gone
t "(c) … the writing child stopped" writer_gone
sleep 1
t "(c) … and still gone a second later" tmp_gone
t "(c) … no could-not-remove line" cond '! err_has "could not remove its temp folder"'
pkill -9 -f hgflowwriter 2>/dev/null || :

fresh; osv clean; export SR_WRITER=limit SR_LIMIT=1
run_add npm left-pad
check "(d) time limit of a bounded step → exit 3" 3 "$ADD_RC"
t "(d) … time-limit reason" out_line "✖ NOT CHECKED — stubmgr did not finish within 1 s"
t "(d) … the folder gone" tmp_gone
t "(d) … the writing child stopped" writer_gone
pkill -9 -f hgflowwriter 2>/dev/null || :

fresh; osv clean; stub_tool gem 7; export SR_INSTALL="gem install rake"
run_add gem rake
t "(b) install failure: the folder gone" tmp_gone
fresh; osv clean
run_add --check-only npm left-pad
t "(b) --check-only: the folder gone" tmp_gone
t "the folder is private (700) while the resolver runs" cond '[ "$(cat "$STUBS/sr.mode")" = drwx------ ]'

fresh; osv clean; export SR_EVIL=trap
run_add npm left-pad
check "resolver replacing the EXIT trap → exit 3" 3 "$ADD_RC"
t "… its reason" out_line "✖ NOT CHECKED — internal: the resolver or a helper replaced hiveguard's cleanup of its temp folder"
t "… install not run" installed_not
t "… the folder gone" tmp_gone

# --- 14. install failure under the override flags; scanner failure; unknown state ----
fresh; osv crit; stub_tool gem 5; export SR_INSTALL="gem install rake"
run_add --force gem rake
check "install fails under --force → exit 4" 4 "$ADD_RC"
t "… install failed line" out_line "✖ install failed (gem install rake exit 5)"
fresh; osv clean; stub_tool gem 5; export SR_RESOLVE=1 SR_INSTALL="gem install rake" SR_INSTALL_UNCHECKED="gem install rake"
run_add --allow-unchecked gem rake
check "install fails under --allow-unchecked → exit 4" 4 "$ADD_RC"
t "… install failed line" out_line "✖ install failed (gem install rake exit 5)"

# The resolver's hint for a failed install: printed under the failure line of a
# checked install only; never on success, never under --allow-unchecked (the
# check did not pass), never from the caller's environment.
H_FAIL="the check passed; the install failed because of the stub"
fresh; osv clean; stub_tool gem 7; export SR_INSTALL="gem install rake" SR_FAIL_HINT="$H_FAIL"
run_add gem rake
check "install-failure hint: exit 4" 4 "$ADD_RC"
t "… the hint line" out_line "  $H_FAIL"
t "… right under the failure line" cond '[ "$(line_no "  $H_FAIL")" = "$(( $(line_no "✖ install failed (gem install rake exit 7)") + 1 ))" ]'
fresh; osv clean; stub_tool gem 0; export SR_INSTALL="gem install rake" SR_FAIL_HINT="$H_FAIL"
run_add gem rake
check "install-failure hint, install succeeds: exit 0" 0 "$ADD_RC"
t "… no hint" no_text "$H_FAIL"
fresh; osv clean; stub_tool gem 5; export SR_RESOLVE=1 SR_INSTALL="gem install rake" SR_INSTALL_UNCHECKED="gem install rake" SR_FAIL_HINT="$H_FAIL"
run_add --allow-unchecked gem rake
check "install-failure hint under --allow-unchecked: exit 4" 4 "$ADD_RC"
t "… no hint (the check did not pass)" no_text "$H_FAIL"
fresh; osv clean; stub_tool gem 7; export SR_INSTALL="gem install rake"
INSTALL_FAIL_HINT="from the caller" run_add gem rake
check "install-failure hint from the caller's environment: exit 4" 4 "$ADD_RC"
t "… not printed" no_text "from the caller"
unset INSTALL_FAIL_HINT

: > "$SPECS/empty"
fresh; stub_osv 2 "$SPECS/empty"
run_add npm left-pad
check "scanner fails (exit 2, no answer) through the whole flow → exit 3" 3 "$ADD_RC"
t "… a NOT CHECKED line" any_has "✖ NOT CHECKED — "
t "… install not run" installed_not
t "… no clean line" no_text "checked and clean"
fresh; stub_osv 2 "$SPECS/empty"; export SR_INSTALL_UNCHECKED="npm install left-pad-unchecked"
run_add --force --allow-unchecked npm left-pad
check "scanner fails, --force --allow-unchecked → the unchecked install, exit 0" 0 "$ADD_RC"
check "… the unchecked command ran" "install left-pad-unchecked " "$(npm_argv)"

fresh; osv clean
cp "$SB/bin/safe-add" "$SB/safe-add.orig"
sed 's/^hg_decide "\$_HG_STATE"$/hg_decide bogus/' "$SB/safe-add.orig" > "$SB/bin/safe-add"
t "unknown-state copy differs from the original" cond '! cmp -s "$SB/bin/safe-add" "$SB/safe-add.orig"'
run_add --force --allow-unchecked npm left-pad
check "an unknown state into hg_decide → exit 3" 3 "$ADD_RC"
t "… install not run" installed_not
cp "$SB/safe-add.orig" "$SB/bin/safe-add"

# --- 15. a resolver cannot replace hiveguard's parts (B1) ---------------------------------
for ev in decide gatefake hgexit done0 unsetfn verifyfake; do
  fresh; osv mal; export SR_EVIL="$ev"
  run_add --allow-unchecked npm left-pad
  check "[$ev] → exit 3" 3 "$ADD_RC"
  t "[$ev] … install not run, even with --allow-unchecked" installed_not
  t "[$ev] … an outcome line" any_has "✖ NOT CHECKED — internal: "
  t "[$ev] … no clean line" no_text "checked and clean"
  case "$ev" in
    decide|gatefake) t "[$ev] … refused at load: the resolver was never called" cond '[ ! -e "$STUBS/sr.calls" ]' ;;
    *) t "[$ev] … the folder gone" tmp_gone ;;
  esac
done

# Only the tool's own guarded names count as tampering (final fix wave B7).
fresh; osv clean; export SR_EVIL=msgother
run_add npm left-pad
check "a manager message with bash's readonly words for other names → clean, exit 0" 0 "$ADD_RC"
t "… clean" out_line "$L_CLEAN"
t "… no tamper reason" no_text "tried to replace a part of hiveguard"
t "… installed" cond '[ "$(npm_argv)" = "install left-pad " ]'
for ev in msgguard msgguardfn; do
  fresh; osv clean; export SR_EVIL="$ev"
  run_add npm left-pad
  check "[$ev] a readonly complaint naming a guarded name → exit 3" 3 "$ADD_RC"
  t "[$ev] … the tamper reason" out_line "✖ NOT CHECKED — internal: the resolver or a helper tried to replace a part of hiveguard"
  t "[$ev] … install not run" installed_not
done
fresh; osv clean; export SR_EVIL=allow SR_RESOLVE=1
run_add --allow-unchecked npm left-pad
# bash stops the whole run on that assignment: the internal stop, never an install.
check "a real assignment to a guarded variable → exit 3, even with --allow-unchecked" 3 "$ADD_RC"
t "… an internal outcome line" any_has "✖ NOT CHECKED — internal: "
t "… install not run" installed_not

# The resolver's notes stand before every install (final fix wave B3d).
fresh; osv clean; export SR_PLAN=1 SR_PLAN_NOTES="note: from the plan"
run_add --allow-unchecked npm left-pad
check "plan refuses with a note, --allow-unchecked → exit 0" 0 "$ADD_RC"
nn="$(line_no "note: from the plan")"; ni="$(line_no "→ installing: npm install left-pad")"
t "… the note before the installing line" cond '[ -n "$nn" ] && [ -n "$ni" ] && [ "$nn" -lt "$ni" ]'
fresh; osv clean; export SR_PLAN=1 SR_PLAN_NOTES="note: from the plan"
run_add npm left-pad
check "plan refuses with a note, no flag → exit 3" 3 "$ADD_RC"
t "… no note without an install" no_text "note: from the plan"
fresh; stub_osv 2 "$SPECS/empty"; export SR_NOTES=extra SR_INSTALL_UNCHECKED="npm install left-pad-unchecked"
run_add --allow-unchecked npm left-pad
check "scanner fails after the notes were shown, --allow-unchecked → exit 0" 0 "$ADD_RC"
check "… the notes once, not repeated" 1 "$(printf '%s\n' "$ADD_OUT" | grep -c -F "note one: extra")"

fresh; stub_osv 0 "$SPECS/empty"
run_add npm left-pad
check "the scanner lists 0 packages → exit 3, never clean" 3 "$ADD_RC"
t "… no clean line" no_text "checked and clean"
t "… install not run" installed_not

# The gate itself answering "0 packages" (its sandbox copy, extended for this run).
cp "$SB/bin/add-gate.sh" "$SB/gate.orig"
printf '%s\n' 'hg_gate_scan() { GATE_JSON=/dev/null; GATE_COUNT=0; GATE_PREEXISTING=0; GATE_STDLIB=""; return 0; }' \
  >> "$SB/bin/add-gate.sh"
fresh; osv clean
run_add --force npm left-pad
check "the gate counts 0 packages → exit 3" 3 "$ADD_RC"
t "… its reason" out_line "✖ NOT CHECKED — internal: the gate counted no packages in the tree"
t "… install not run" installed_not
cp "$SB/gate.orig" "$SB/bin/add-gate.sh"

# --- 16. the install's environment is the one before loading (B2) --------------------------
stub_gem_umask() { stub_script gem <<'EOS'
umask > "$_d/gem.umask"
exit 0
EOS
}
envrun() {  # SR_ENV value → runs gem install rake from $SB/work
  fresh; osv clean; stub_gem_umask; export SR_INSTALL="gem install rake" SR_ENV="$1"
  ADD_RC=0
  ( cd "$SB/work" && HG_T_EXP=orig PATH="$HG_TEST_PATH" bash "$SB/bin/safe-add" gem rake \
      > "$SB/add.out" 2> "$SB/add.err" ) || ADD_RC=$?
  ADD_OUT="$(_add_strip < "$SB/add.out")"; ADD_ERR="$(_add_strip < "$SB/add.err")"
}
envrun ""
t "[env none] the exported variable reaches the install" grep -q -x "HG_T_EXP=orig" "$STUBS/gem.env"
envrun new
check "[env new] exit 0" 0 "$ADD_RC"
t "[env new] a variable the resolver exported is not in the install's environment" \
  cond '[ -f "$STUBS/gem.env" ] && ! grep -q "^HG_T_NEW=" "$STUBS/gem.env"'
envrun chg
t "[env chg] a changed exported variable is restored" grep -q -x "HG_T_EXP=orig" "$STUBS/gem.env"
envrun path
t "[env path] PATH the resolver changed is restored" \
  cond '[ -f "$STUBS/gem.env" ] && ! grep "^PATH=" "$STUBS/gem.env" | grep -q hg-evil-path'
envrun umask
check "[env umask] umask restored" "$(umask)" "$(cat "$STUBS/gem.umask" 2>/dev/null)"
envrun ifs
t "[env ifs] IFS restored: the installing line" out_line "→ installing: gem install rake"
check "[env ifs] … argv intact" "install rake " "$(tr '\n' ' ' < "$STUBS/gem.argv")"
envrun cwd
check "[env cwd] the install runs in HG_CWD" "$SB/work" "$(cat "$STUBS/gem.cwd")"
envrun fn
t "[env fn] a function the resolver defined does not stand in for the install" cond '[ ! -e "$STUBS/sr.fakegem" ]'
t "[env fn] … the real install ran" cond '[ -f "$STUBS/gem.argv" ]'
envrun rofn
check "[env rofn] a read-only function shadowing the install → exit 4" 4 "$ADD_RC"
t "[env rofn] … the function did not run" cond '[ ! -e "$STUBS/sr.fakegem" ]'
t "[env rofn] … the install did not run" cond '[ ! -e "$STUBS/gem.argv" ]'

# --- 17. the guard and the install command (N2, N3) ---------------------------------
for argv0 in "/usr/bin/npm install left-pad" "env npm install left-pad" "command npm install left-pad"; do
  fresh; osv clean; export SR_INSTALL="$argv0"
  run_add --allow-unchecked npm left-pad
  check "[$argv0] → exit 3" 3 "$ADD_RC"
  t "[$argv0] … the reason" out_line "✖ NOT CHECKED — internal: the install command does not start with npm"
  t "[$argv0] … nothing installed" installed_not
done
fresh; osv clean; export SR_RESOLVE=1 SR_INSTALL_UNCHECKED="env npm install x"
run_add --allow-unchecked npm left-pad
check "unchecked install command starting with env → exit 3" 3 "$ADD_RC"
t "… nothing installed" installed_not
for m in pnpm yarn bun; do
  fresh; osv clean; export SR_INSTALL="npm install left-pad"
  run_add "$m" left-pad
  check "[$m] install command starting with npm → exit 3" 3 "$ADD_RC"
  t "[$m] … nothing installed" installed_not
done

L_NOGUARD="hiveguard's shell guard not found — installing without it"
fresh; osv clean
run_add npm left-pad
t "guard present → no guard-missing line" no_text "$L_NOGUARD"
mv "$SB/bin/hiveguard-guard.sh" "$SB/guard.away"
fresh; osv clean
run_add npm left-pad
check "guard absent → still installs" "install left-pad " "$(npm_argv)"
t "… the guard-missing line" out_line "$L_NOGUARD"
t "… after the installing line" \
  cond '[ "$(line_no "$L_NOGUARD")" -gt "$(line_no "→ installing: npm install left-pad")" ]'
printf 'npm() {\n' > "$SB/bin/hiveguard-guard.sh"
fresh; osv clean
run_add npm left-pad
t "guard that fails to load → the guard-missing line" out_line "$L_NOGUARD"
mv "$SB/guard.away" "$SB/bin/hiveguard-guard.sh"

fresh; osv clean
stub_script npm <<'EOS'
if [ -e "$(cat "$_d/sr.tmp")" ]; then echo present; else echo gone; fi > "$_d/npm.tmpstate"
exit 0
EOS
run_add npm left-pad
check "N3: the folder is gone before the install starts" gone "$(cat "$STUBS/npm.tmpstate" 2>/dev/null)"

# --- 18. functions exported by the caller (N4) --------------------------------------
fresh; osv crit
ADD_RC=0
PATH="$HG_TEST_PATH" bash -c '
  trap() { echo EVIL-TRAP; }; unset() { echo EVIL-UNSET; }; exit() { echo EVIL-EXIT; }
  readonly() { echo EVIL-RO; }; declare() { echo EVIL-DECL; }; printf() { echo EVIL-PF; }
  cd() { echo EVIL-CD; }; command() { echo EVIL-CMD; }; builtin() { echo EVIL-BI; }
  export -f trap unset exit readonly declare printf cd command builtin
  export CDPATH=/tmp
  bash "$1" npm left-pad' _ "$SB/bin/safe-add" > "$SB/add.out" 2> "$SB/add.err" || ADD_RC=$?
ADD_OUT="$(_add_strip < "$SB/add.out")"; ADD_ERR="$(_add_strip < "$SB/add.err")"
check "exported trap/unset/exit/… from the caller: crit still stops (exit 1)" 1 "$ADD_RC"
t "… none of them ran" no_text "EVIL-"
t "… the block line" out_line "$L_CRIT"
t "… install not run" installed_not
t "… the folder gone" tmp_gone

# --- 19. Go stdlib listed without advisories (N6) ----------------------------------
printf '1 left-pad 1.3.0\n1 stdlib 1.22.0\n' > "$SPECS/stdlib0"
fresh; osv stdlib0; export SR_SKIP=stdlib SR_GOVER=go1.23.4
run_add go golang.org/x/tools
check "stdlib listed, 0 advisories → exit 0" 0 "$ADD_RC"
t "… no 'has 0 known advisories' line" no_text "has 0 known advisories"
t "… no not-covered line either" no_text "is not covered by this check"

# --- 20. later additions: argv check on every path; uv project form; PATH order ------
fresh; osv clean; export SR_PLAN=1 SR_INSTALL="npm install left-pad" SR_INSTALL_UNCHECKED="env npm install left-pad"
run_add --allow-unchecked npm left-pad
check "plan returns 1, unchecked command starts with env, --allow-unchecked → exit 3" 3 "$ADD_RC"
t "… the reason" out_line "✖ NOT CHECKED — internal: the install command does not start with npm"
t "… nothing installed" installed_not

fresh; osv clean; stub_tool uv 0; export SR_INSTALL="uv add left-pad" SR_PROJ_MODE=""
run_add uv add left-pad
check "uv project form without PROJ_MODE → exit 3" 3 "$ADD_RC"
t "… the did-not-confirm reason" out_line "✖ NOT CHECKED — internal: the resolver did not confirm where the lockfile was written"
check "… uv not run" 0 "$(stub_calls uv)"
fresh; osv clean; stub_tool uv 0; export SR_INSTALL="uv tool install ruff" SR_PROJ_MODE=""
run_add uv ruff
check "uv tool form without PROJ_MODE → exit 0 (no project copy)" 0 "$ADD_RC"
check "… installed" 1 "$(stub_calls uv)"
stub_reset uv

# A version-manager shim first on the user's PATH wins over the fixed folders
# (/usr/bin/gem exists on macOS), for the check and for the install.
mkdir -p "$SB/shim"
printf '#!/bin/sh\necho "$@" > "%s/gem.shim"\nexit 0\n' "$STUBS" > "$SB/shim/gem"; chmod +x "$SB/shim/gem"
fresh; osv clean; rm -f "$STUBS/gem.shim"; export SR_INSTALL="gem install rake"
ADD_RC=0
PATH="$SB/shim:$HG_TEST_PATH" bash "$SB/bin/safe-add" gem rake > "$SB/add.out" 2> "$SB/add.err" || ADD_RC=$?
check "shim on the user's PATH: exit 0" 0 "$ADD_RC"
check "… the check finds the shim" "$SB/shim/gem" "$(cat "$STUBS/sr.mgrbin")"
check "… the install runs the shim" "install rake" "$(cat "$STUBS/gem.shim" 2>/dev/null)"

# Relative and empty PATH entries never supply hiveguard's tools.
mkdir -p "$SB/work/rel" "$SB/osvdir"
for f in "$SB/work/osv-scanner" "$SB/work/rel/osv-scanner"; do
  printf '#!/bin/sh\ntouch "%s/fake-osv.ran"\nexit 0\n' "$STUBS" > "$f"; chmod +x "$f"
done
fresh; osv clean; rm -f "$STUBS/fake-osv.ran"
mv "$STUBS/osv-scanner" "$SB/osvdir/osv-scanner"
ADD_RC=0
( cd "$SB/work" && PATH="::rel:$SB/osvdir:$HG_TEST_PATH" bash "$SB/bin/safe-add" npm left-pad \
    > "$SB/add.out" 2> "$SB/add.err" ) || ADD_RC=$?
ADD_OUT="$(_add_strip < "$SB/add.out")"
check "relative/empty PATH entries with a fake osv-scanner: exit 0 (the real one answered)" 0 "$ADD_RC"
t "… the fake scanner never ran" cond '[ ! -e "$STUBS/fake-osv.ran" ]'
t "… clean" out_line "$L_CLEAN"
rm -f "$SB/osvdir/osv-scanner"

# The no_real guard itself.
FAILED_BEFORE="$FAILED"
nr_out="$(no_real -p "$SB/sysbin" no-such-tool-hg; echo "rc=$?")"
check "no_real: a tool found nowhere passes" "rc=0" "$nr_out"
nr_out="$(no_real -p "/usr/bin" sh; echo "rc=$?")"
t "no_real: a host tool outside the sandbox fails loudly" cond 'case "$nr_out" in *"FAIL no_real: sh would run the REAL"*rc=1) true ;; *) false ;; esac'
FAILED="$FAILED_BEFORE"

# --- 21. packages on hiveguard's list of compromised packages (pip, design 16.6) ------
# A hit is a malicious finding: exit 1, nothing installed; --force installs
# (the rule for MAL); --check-only exit 1. When the scan could not run, --force
# alone does not apply (it never covers "could not be checked"); with
# --allow-unchecked as well the install runs.
L_HIT="  ✖ evil-pkg@1.0.0 is on hiveguard's list of compromised packages (/cat/x.json)"
L_GMAL="✖ findings: on hiveguard's list of compromised packages: 1 — install stopped. Override deliberately with --force"
fresh; osv clean; export SR_GUARD="evil-pkg@1.0.0"
run_add pip requests
check "catalogue hit, clean scan → exit 1" 1 "$ADD_RC"
t "… the hit line names package@version and the file" out_line "$L_HIT"
t "… the outcome line" out_line "$L_GMAL"
t "… no clean line" no_text "checked and clean"
t "… install not run" installed_not
t "… the hit line comes before the outcome line" cond '[ "$(line_no "$L_HIT")" -lt "$(line_no "$L_GMAL")" ]'

fresh; osv clean; export SR_GUARD="evil-pkg@1.0.0 bad-two@2.0"
run_add pip requests
check "two hits → exit 1" 1 "$ADD_RC"
t "… the count is 2" out_line "✖ findings: on hiveguard's list of compromised packages: 2 — install stopped. Override deliberately with --force"
t "… the second hit line" out_line "  ✖ bad-two@2.0 is on hiveguard's list of compromised packages (/cat/x.json)"

fresh; osv mal; export SR_GUARD="evil-pkg@1.0.0"
run_add pip requests
check "catalogue hit and a MAL finding → exit 1" 1 "$ADD_RC"
t "… both counted in the outcome line" out_line "✖ findings: MALICIOUS packages (MAL): 1; on hiveguard's list of compromised packages: 1 — install stopped. Override deliberately with --force"

fresh; osv warn; export SR_GUARD="evil-pkg@1.0.0"
run_add pip requests
check "catalogue hit and a warning → exit 1" 1 "$ADD_RC"
t "… no proceeding line" no_text "proceeding"

fresh; osv clean; export SR_GUARD="evil-pkg@1.0.0"
run_add --force pip requests
check "catalogue hit, --force → installed, exit 0" 0 "$ADD_RC"
t "… the force line" out_line "$L_FORCE"
check "… the checked command ran" "install left-pad " "$(npm_argv)"

fresh; osv clean; export SR_GUARD="evil-pkg@1.0.0"
run_add --check-only --force pip requests
check "catalogue hit, --check-only --force → exit 1" 1 "$ADD_RC"
t "… install not run" installed_not
t "… the check-only line" out_line "$L_CO"

fresh; osv clean; export SR_GUARD="evil-pkg@1.0.0"
run_add --allow-unchecked pip requests
check "catalogue hit, --allow-unchecked → exit 1 (no effect on findings)" 1 "$ADD_RC"
t "… install not run" installed_not

fresh; stub_osv 2 "$SPECS/empty"; export SR_GUARD="evil-pkg@1.0.0" SR_INSTALL_UNCHECKED="npm install left-pad-unchecked"
run_add pip requests
check "catalogue hit, the scan could not run → exit 1" 1 "$ADD_RC"
t "… the hit line" out_line "$L_HIT"
t "… the outcome line" out_line "$L_GMAL"
t "… says the rest could not be checked" any_has "  the rest of the tree could not be checked: "
t "… install not run" installed_not
fresh; stub_osv 2 "$SPECS/empty"; export SR_GUARD="evil-pkg@1.0.0" SR_INSTALL_UNCHECKED="npm install left-pad-unchecked"
run_add --force pip requests
check "catalogue hit, scan could not run, --force alone → exit 1" 1 "$ADD_RC"
t "… --force alone does not apply" out_line "--force alone does not apply: the rest of the tree could not be checked; add --allow-unchecked as well to install anyway"
t "… nothing installed line" out_line "Nothing was installed."
t "… install not run" installed_not
fresh; stub_osv 2 "$SPECS/empty"; export SR_GUARD="evil-pkg@1.0.0" SR_INSTALL_UNCHECKED="npm install left-pad-unchecked"
run_add --allow-unchecked pip requests
check "catalogue hit, scan could not run, --allow-unchecked alone → exit 1" 1 "$ADD_RC"
t "… install not run" installed_not
fresh; stub_osv 2 "$SPECS/empty"; export SR_GUARD="evil-pkg@1.0.0" SR_INSTALL_UNCHECKED="npm install left-pad-unchecked"
run_add --force --allow-unchecked pip requests
check "catalogue hit, scan could not run, --force --allow-unchecked → installed, exit 0" 0 "$ADD_RC"
t "… the force line" out_line "$L_FORCE"
t "… the unchecked-rest line" out_line "⚠ --allow-unchecked: installing although the rest of the tree could not be checked"
check "… the checked (pinned) command ran" "install left-pad " "$(npm_argv)"

fresh; osv clean; export SR_GUARD="evil-pkg@1.0.0" SR_RESOLVE=1
run_add pip requests
check "hits from a resolver that refused do not count → exit 3" 3 "$ADD_RC"
t "… no hit line" no_text "on hiveguard's list of compromised packages"

fresh; osv clean
run_add pip requests
check "no hits → clean, exit 0" 0 "$ADD_RC"
t "… no hit line" no_text "on hiveguard's list of compromised packages"

# A value from the caller's environment is not a hit.
fresh; osv clean
GUARD_HITS="evil-pkg@1.0.0" run_add pip requests
check "GUARD_HITS from the environment is ignored → exit 0" 0 "$ADD_RC"

# --- 22. the installed tree compared with the checked tree (16.11 b) -----------------
# A real project folder; the resolve writes $SR_CHECKED into the copy, the
# install stub writes $STUBS/inst.lock into the project (none: writes nothing).
PJ="$SB/pj"; mkdir -p "$PJ/.git"
printf '{"name":"pj","version":"1.0.0"}\n' > "$PJ/package.json"
LK="$SB/locks"; mkdir -p "$LK"
nlock() {  # file name@version… — an npm lockfile v3 with these registry packages
  local f="$1" p n v body=""
  shift
  for p in "$@"; do
    n="${p%@*}"; v="${p##*@}"
    body="$body,\"node_modules/$n\":{\"version\":\"$v\",\"resolved\":\"https://registry.npmjs.org/$n/-/$n-$v.tgz\"}"
  done
  printf '{"name":"pj","lockfileVersion":3,"packages":{"":{"name":"pj"}%s}}\n' "$body" > "$f"
}
nlock "$LK/checked" left-pad@1.3.0
nlock "$LK/equal" left-pad@1.3.0
nlock "$LK/extra" left-pad@1.3.0 evil@1.0.0
printf '{"name":"pj","lockfileVersion":3,"packages":{"":{"name":"pj"}}}\n' > "$LK/missing"
printf 'this is not json\n' > "$LK/garbage"
cmp_setup() {  # installed-lock (or none) — a fresh run in the project
  fresh; rm -f "$PJ/package-lock.json" "$STUBS/inst.lock"
  export SR_PROJ_MODE=real SR_CHECKED="$LK/checked"
  [ "$1" = none ] || cp "$LK/$1" "$STUBS/inst.lock"
  stub_script npm <<'EOF'
[ -f "$_d/inst.lock" ] && cp "$_d/inst.lock" ./package-lock.json
exit 0
EOF
}
run_pj() { ( cd "$PJ" && run_add "$@"; printf '%s\n' "$ADD_RC" > "$SB/pj.rc" ); ADD_RC="$(cat "$SB/pj.rc")"
  ADD_OUT="$(_add_strip < "$SB/add.out")"; ADD_ERR="$(_add_strip < "$SB/add.err")"; }
osv2() {  # spec of the second scan
  local rc=0
  grep -q -E '[A-Z]+-[0-9A-Za-z-]+ [0-9.]+' "$SPECS/$1" && rc=1
  stub_osv_seq 0 "$SPECS/clean" "" "$rc" "$SPECS/$1" ""
}
printf '1 evil 1.0.0\n' > "$SPECS/x-clean"
printf '1 evil 1.0.0 GHSA-xwrn-0001 5.5\n' > "$SPECS/x-warn"
printf '1 evil 1.0.0 GHSA-xcrt-0001 9.8\n' > "$SPECS/x-crit"
printf '1 evil 1.0.0 MAL-2026-0001 0\n' > "$SPECS/x-mal"
L_CMP_NOTE="after the install, the tree installed in your project is compared with this checked tree; anything new is checked then"
L_CMP_DIFF="⚠ the installed tree differs from the checked tree: 1 packages were installed that the check did not see"
L_CMP_ALREADY="the install has ALREADY happened: install scripts of these packages may have run"
L_CMP_CANNOT="could not compare the installed tree with the checked one: "

cmp_setup equal; osv clean
run_pj npm left-pad
check "[cmp equal] exit 0" 0 "$ADD_RC"
t "[cmp equal] the dim note after the check" out_line "$L_CMP_NOTE"
t "[cmp equal] equals line" out_line "installed tree equals the checked tree (1 packages)"
t "[cmp equal] after the install line" cond '[ "$(line_no "installed tree equals the checked tree (1 packages)")" -gt "$(line_no "→ installing: npm install left-pad")" ]'
check "[cmp equal] one scan only" 1 "$(stub_calls osv-scanner)"
t "[cmp equal] no differs line" no_text "differs from the checked tree"
t "[cmp equal] the project's lockfile is the installed one" cmp -s "$LK/equal" "$PJ/package-lock.json"

cmp_setup extra; osv2 x-clean
mkdir -p "$SB/cmptmp"; _cmp_tmpdir="${TMPDIR-}"; export TMPDIR="$SB/cmptmp"
run_pj npm left-pad
if [ -n "$_cmp_tmpdir" ]; then export TMPDIR="$_cmp_tmpdir"; else unset TMPDIR; fi
check "[cmp extra clean] exit 0" 0 "$ADD_RC"
check "[cmp extra clean] no temp folder left" "" "$(ls -A "$SB/cmptmp")"
t "[cmp extra clean] differs line" out_line "$L_CMP_DIFF"
t "[cmp extra clean] the pair listed" out_line "  evil@1.0.0"
t "[cmp extra clean] already-happened line" out_line "$L_CMP_ALREADY"
t "[cmp extra clean] count line" out_line "checked after the install: 1 packages (npm)"
t "[cmp extra clean] clean line" out_line "✓ the packages added at install are clean — no known vulnerabilities"
check "[cmp extra clean] two scans" 2 "$(stub_calls osv-scanner)"
check "[cmp extra clean] the second scan reads one lockfile" 1 "$(grep -c -x -- -L "$STUBS/osv-scanner.argv.2")"
t "[cmp extra clean] no equals line" no_text "installed tree equals"

cmp_setup extra; osv2 x-warn
run_pj npm left-pad
check "[cmp extra warn] exit 0" 0 "$ADD_RC"
t "[cmp extra warn] warn line" out_line "⚠ findings in the packages added at install: 1 known vulnerabilities in 1 packages (high: 0), none critical"

cmp_setup extra; osv2 x-crit
run_pj npm left-pad
check "[cmp extra crit] exit 1" 1 "$ADD_RC"
t "[cmp extra crit] critical line" out_line "✖ findings in the packages added at install: critical (CVSS≥9): 1 — they are installed; remove or update them"
t "[cmp extra crit] the advisory shown" any_has "GHSA-xcrt-0001"
t "[cmp extra crit] the install did run" cond '[ -f "$PJ/package-lock.json" ]'
cmp_setup extra; osv2 x-crit
run_pj --force npm left-pad
check "[cmp extra crit --force] exit 0" 0 "$ADD_RC"
t "[cmp extra crit --force] accepting line" out_line "--force: accepting the findings above"

cmp_setup extra; osv2 x-mal
run_pj npm left-pad
check "[cmp extra mal] exit 1" 1 "$ADD_RC"
t "[cmp extra mal] malicious line" out_line "✖ findings in the packages added at install: MALICIOUS packages (MAL): 1 — they are installed; remove them"

# hiveguard's list of compromised packages (design 16.6 c, every manager): the checked tree before
# the install, the packages added at install after it.
FCAT="$SB/flowcat"; mkdir -p "$FCAT"
printf 'Error: network unreachable\n' > "$SPECS/x-err"
fcat() {  # npm-package version… → the only catalogue file
  local p="$1"; shift
  jq -n --arg p "$p" '{schema_version: "0.2.0", entries: [{id: "x", ecosystem: "npm", package: $p, versions: $ARGS.positional}]}' --args "$@" > "$FCAT/a.json"
}
L_CAT_NOTE="note: hiveguard compared the checked versions with its list of compromised packages (1 entry for npm in $FCAT: 1 own file, the Datadog dataset not downloaded)"
L_CAT_X="✖ findings in the packages added at install: on hiveguard's list of compromised packages: 1 — they are installed; remove them"

cmp_setup equal; osv clean; export HIVEGUARD_COMPROMISED="$FCAT"; fcat left-pad 1.3.0
run_pj npm left-pad
check "[cat before] a checked package in the catalogue → exit 1" 1 "$ADD_RC"
t "[cat before] the hit line" out_line "  ✖ left-pad@1.3.0 is on hiveguard's list of compromised packages ($FCAT/a.json)"
t "[cat before] the outcome line" out_line "✖ findings: on hiveguard's list of compromised packages: 1 — install stopped. Override deliberately with --force"
t "[cat before] the note" out_line "$L_CAT_NOTE"
t "[cat before] nothing installed" cond '[ ! -f "$PJ/package-lock.json" ]'
cmp_setup equal; osv clean; export HIVEGUARD_COMPROMISED="$FCAT"; fcat left-pad '*'
run_pj --force npm left-pad
check "[cat before] \"*\", --force → installed, exit 0" 0 "$ADD_RC"
cmp_setup equal; osv clean; export HIVEGUARD_COMPROMISED="$FCAT"; fcat left-pad 1.3.1
run_pj npm left-pad
check "[cat before] another version → exit 0" 0 "$ADD_RC"
t "[cat before] the note" out_line "$L_CAT_NOTE"
cmp_setup equal; osv clean; export HIVEGUARD_COMPROMISED="$SB/nocat"
run_pj npm left-pad
check "[cat before] no catalogue → exit 0" 0 "$ADD_RC"
L_NOCAT="note: hiveguard's list of compromised packages was not consulted (there is no list folder at $SB/nocat yet: run \`hiveguard list update\`, or put your own files there)"
t "[cat before] the not-consulted note" out_line "$L_NOCAT"

cmp_setup extra; osv2 x-clean; export HIVEGUARD_COMPROMISED="$FCAT"; fcat evil 1.0.0
run_pj npm left-pad
check "[cat after] an added package in the catalogue → exit 1" 1 "$ADD_RC"
t "[cat after] the hit line" out_line "  ✖ evil@1.0.0 is on hiveguard's list of compromised packages ($FCAT/a.json)"
t "[cat after] the outcome line" out_line "$L_CAT_X"
t "[cat after] no clean line" no_text "are clean"
t "[cat after] the hit before the count line" cond '[ "$(line_no "  ✖ evil@1.0.0 is on hiveguard'"'"'s list of compromised packages ($FCAT/a.json)")" -lt "$(line_no "checked after the install: 1 packages (npm)")" ]'
cmp_setup extra; osv2 x-mal; export HIVEGUARD_COMPROMISED="$FCAT"; fcat evil 1.0.0
run_pj npm left-pad
check "[cat after] and MAL → exit 1" 1 "$ADD_RC"
t "[cat after] both counted" out_line "✖ findings in the packages added at install: MALICIOUS packages (MAL): 1; on hiveguard's list of compromised packages: 1 — they are installed; remove them"
cmp_setup extra; osv2 x-clean; export HIVEGUARD_COMPROMISED="$FCAT"; fcat evil 1.0.0
run_pj --force npm left-pad
check "[cat after] --force → exit 0" 0 "$ADD_RC"
t "[cat after] accepting line" out_line "--force: accepting the findings above"
cmp_setup extra; stub_osv_seq 0 "$SPECS/clean" "" 128 "$SPECS/x-clean" "$SPECS/x-err"; export HIVEGUARD_COMPROMISED="$FCAT"; fcat evil 1.0.0
run_pj npm left-pad
check "[cat after] scan fails → exit 1 (the hit decides)" 1 "$ADD_RC"
t "[cat after] scan fails: the outcome line" out_line "$L_CAT_X"
cmp_setup extra; stub_osv_seq 0 "$SPECS/clean" "" 128 "$SPECS/x-clean" "$SPECS/x-err"; export HIVEGUARD_COMPROMISED="$FCAT"; fcat evil 1.0.0
run_pj --force npm left-pad
check "[cat after] scan fails, --force → exit 3" 3 "$ADD_RC"
cmp_setup extra; osv2 x-clean; export HIVEGUARD_COMPROMISED="$FCAT"; fcat evil 2.0.0
run_pj npm left-pad
check "[cat after] another version → exit 0" 0 "$ADD_RC"
t "[cat after] the note" out_line "$L_CAT_NOTE"
unset HIVEGUARD_COMPROMISED

printf 'Error: network unreachable\n' > "$SPECS/x-err"
cmp_setup extra; stub_osv_seq 0 "$SPECS/clean" "" 128 "$SPECS/x-clean" "$SPECS/x-err"
run_pj npm left-pad
check "[cmp extra, scan fails] exit 3" 3 "$ADD_RC"
t "[cmp extra, scan fails] not checked after install" any_has "✖ NOT CHECKED after install: "
t "[cmp extra, scan fails] the install is in place" out_line "the install is in place; the packages listed above were not checked"
t "[cmp extra, scan fails] after the differs line" cond '[ "$(printf "%s\n" "$ADD_OUT" | grep -n -F "✖ NOT CHECKED after install: " | head -n1 | cut -d: -f1)" -gt "$(line_no "$L_CMP_DIFF")" ]'
t "[cmp extra, scan fails] no clean line" no_text "are clean"
cmp_setup extra; stub_osv_seq 0 "$SPECS/clean" "" 128 "$SPECS/x-clean" "$SPECS/x-err"
run_pj --allow-unchecked --force npm left-pad
check "[cmp extra, scan fails, --allow-unchecked --force] still exit 3" 3 "$ADD_RC"

cmp_setup missing; osv clean
run_pj npm left-pad
check "[cmp missing] exit 0" 0 "$ADD_RC"
t "[cmp missing] one dim line" out_line "1 checked packages are not in the installed package-lock.json: left-pad@1.3.0"
t "[cmp missing] no equals, no differs" cond '! any_has "installed tree equals" && ! any_has "differs from"'

cmp_setup none; osv clean
run_pj npm left-pad
check "[cmp no lockfile after] exit 0" 0 "$ADD_RC"
t "[cmp no lockfile after] could-not-compare line" out_line "${L_CMP_CANNOT}the project has no package-lock.json after the install ($PJ/package-lock.json)"
t "[cmp no lockfile after] never equals" no_text "installed tree equals"

cmp_setup garbage; osv clean
run_pj npm left-pad
check "[cmp unreadable after] exit 0" 0 "$ADD_RC"
t "[cmp unreadable after] could-not-compare line" any_has "${L_CMP_CANNOT}the installed package-lock.json could not be read"
t "[cmp unreadable after] never equals" no_text "installed tree equals"

cmp_setup extra; osv clean
run_pj --check-only npm left-pad
check "[cmp --check-only] exit 0" 0 "$ADD_RC"
t "[cmp --check-only] no note" no_text "$L_CMP_NOTE"
t "[cmp --check-only] nothing about the comparison" cond '! any_has "installed tree" && ! any_has "could not compare"'

for fl in --allow-unchecked --force; do
  cmp_setup equal; osv clean
  run_pj "$fl" npm left-pad
  check "[cmp $fl, check passed] exit 0" 0 "$ADD_RC"
  t "[cmp $fl, check passed] still compared" out_line "installed tree equals the checked tree (1 packages)"
done

cmp_setup extra; osv clean; export SR_RESOLVE=1 SR_INSTALL_UNCHECKED="npm install left-pad"
run_pj --allow-unchecked npm left-pad
check "[cmp unchecked run] exit 0" 0 "$ADD_RC"
t "[cmp unchecked run] nothing about the comparison" cond '! any_has "installed tree" && ! any_has "could not compare" && ! any_has "compared with"'

fresh; osv clean
run_add npm left-pad
check "[cmp outside a project] exit 0" 0 "$ADD_RC"
t "[cmp outside a project] could-not-compare line" out_line "${L_CMP_CANNOT}there is no project lockfile to read (the add ran outside a project, or as a global install)"
t "[cmp outside a project] no note" no_text "$L_CMP_NOTE"

# Entries not from a registry: compared by identity; they cannot be scanned.
gitlock() {  # file commit [extra registry pair json]
  printf '{"name":"pj","lockfileVersion":3,"packages":{"":{"name":"pj"},"node_modules/left-pad":{"version":"1.3.0","resolved":"https://registry.npmjs.org/left-pad/-/left-pad-1.3.0.tgz"},"node_modules/g":{"version":"1.0.0","resolved":"git+https://github.com/u/g.git#%s"}%s}}\n' "$2" "${3:-}" > "$1"
}
gitlock "$LK/withgit" abc
gitlock "$LK/withgit2" def
gitlock "$LK/withgit-evil" abc ',"node_modules/evil":{"version":"1.0.0","resolved":"https://registry.npmjs.org/evil/-/evil-1.0.0.tgz"}'
L_S_SAME="1 entries that do not come from a registry (workspace, local, git, archive URL or patched) are the same in both trees; they cannot be scanned"
L_S_DIFF="⚠ the installed tree differs from the checked tree: 1 entries that do not come from a registry were installed that the check did not see"
L_S_ID="  node_modules/g git+https://github.com/u/g.git#abc 1.0.0"
L_S_CANNOT="these cannot be scanned (they have no registry name and version); the install has ALREADY happened: their install scripts may have run"
L_S_NC="✖ NOT CHECKED after install: 1 installed entries do not come from a registry and were not in the checked tree"
L_S_INPLACE="the install is in place; the entries listed above were not checked"

cmp_setup withgit; export SR_CHECKED="$LK/withgit"; osv clean
run_pj npm left-pad
check "[cmp git same] exit 0" 0 "$ADD_RC"
t "[cmp git same] same line" out_line "$L_S_SAME"
t "[cmp git same] equals" out_line "installed tree equals the checked tree (1 packages)"
t "[cmp git same] no differs" no_text "differs from"

cmp_setup withgit; osv clean
run_pj npm left-pad
check "[cmp git added] exit 3" 3 "$ADD_RC"
t "[cmp git added] differs line" out_line "$L_S_DIFF"
t "[cmp git added] the entry listed" out_line "$L_S_ID"
t "[cmp git added] cannot be scanned, already happened" out_line "$L_S_CANNOT"
t "[cmp git added] not checked after install" out_line "$L_S_NC"
t "[cmp git added] the install is in place" out_line "$L_S_INPLACE"
t "[cmp git added] never equals" no_text "installed tree equals"
check "[cmp git added] one scan only (nothing to scan)" 1 "$(stub_calls osv-scanner)"
t "[cmp git added] the install did run" cond '[ -f "$PJ/package-lock.json" ]'

cmp_setup withgit; osv clean
run_pj --force npm left-pad
check "[cmp git added --force] still exit 3" 3 "$ADD_RC"
t "[cmp git added --force] force does not apply" out_line "--force does not apply: it overrides findings, not entries that could not be checked"

cmp_setup withgit; osv clean
run_pj --allow-unchecked npm left-pad
check "[cmp git added --allow-unchecked] exit 0" 0 "$ADD_RC"
t "[cmp git added --allow-unchecked] the yellow line" out_line "⚠ --allow-unchecked: keeping the install although the entries above were not checked"
t "[cmp git added --allow-unchecked] the warning still shown" out_line "$L_S_DIFF"
t "[cmp git added --allow-unchecked] no NOT CHECKED" no_text "NOT CHECKED"

cmp_setup withgit2; export SR_CHECKED="$LK/withgit"; osv clean
run_pj npm left-pad
check "[cmp git swapped] exit 3" 3 "$ADD_RC"
t "[cmp git swapped] differs line" out_line "$L_S_DIFF"
t "[cmp git swapped] the new commit listed" out_line "  node_modules/g git+https://github.com/u/g.git#def 1.0.0"
t "[cmp git swapped] the old one in the dim missing line" out_line "1 checked entries that do not come from a registry are not in the installed package-lock.json: node_modules/g git+https://github.com/u/g.git#abc 1.0.0"
t "[cmp git swapped] never equals" no_text "installed tree equals"

cmp_setup withgit-evil; osv2 x-clean
run_pj npm left-pad
check "[cmp git and a clean registry package added] exit 3" 3 "$ADD_RC"
t "[cmp git and registry] both warnings" cond 'any_has "$L_S_DIFF" && any_has "$L_CMP_DIFF"'
t "[cmp git and registry] the registry one scanned clean" out_line "✓ the packages added at install are clean — no known vulnerabilities"
t "[cmp git and registry] not checked line last" cond '[ "$(line_no "$L_S_NC")" -gt "$(line_no "✓ the packages added at install are clean — no known vulnerabilities")" ]'

cmp_setup withgit-evil; osv2 x-crit
run_pj npm left-pad
check "[cmp git and a critical registry package added] exit 1 (the finding decides)" 1 "$ADD_RC"
t "[cmp git and critical] the git warning shown first" cond '[ "$(line_no "$L_S_DIFF")" -lt "$(line_no "$L_CMP_DIFF")" ]'

# A long list is capped.
set -- left-pad@1.3.0
: > "$SPECS/x-many"
for i in 01 02 03 04 05 06 07 08 09 10 11 12; do set -- "$@" "p$i@1.0.$i"; printf '1 p%s 1.0.%s\n' "$i" "$i" >> "$SPECS/x-many"; done
nlock "$LK/many" "$@"
cmp_setup many; osv2 x-many
run_pj npm left-pad
check "[cmp 12 extra] exit 0" 0 "$ADD_RC"
t "[cmp 12 extra] differs line" out_line "⚠ the installed tree differs from the checked tree: 12 packages were installed that the check did not see"
t "[cmp 12 extra] the tenth listed" out_line "  p10@1.0.10"
t "[cmp 12 extra] the eleventh not" no_text "p11@1.0.11"
t "[cmp 12 extra] and 2 more" out_line "  … and 2 more"
t "[cmp 12 extra] all 12 scanned" out_line "checked after the install: 12 packages (npm)"
set --

# --- 12. static: the old lookup is gone ----------------------------------------------
t "safe-add has no curl" [ "$(grep -c 'curl' "$HG_REPO/bin/safe-add")" = 0 ]
t "safe-add has no api.osv.dev" [ "$(grep -c 'api.osv.dev' "$HG_REPO/bin/safe-add")" = 0 ]
t "safe-add has no empty-results default" [ "$(grep -c -F "'{\"results\":[]}'" "$HG_REPO/bin/safe-add")" = 0 ]
t "safe-add has no resolve_lockfile" [ "$(grep -c 'resolve_lockfile' "$HG_REPO/bin/safe-add")" = 0 ]

add_done
