#!/usr/bin/env bash
# add-pip.test.sh — bin/add-resolve-pip.sh: `hiveguard add pip` (plan T5,
# design D§5.2; the argument reader is critical core E).
#
# The Python is a stub (sh) that branches on its argv: `-m pip --version`,
# `-c …` (the prefix question), `-m pip config list`, the dry run (writes the
# report fixture to the path after --report) and the install (records only).
# What it answers is steered by files $STUBS/ctl.*. The scanner is stub_osv.
# Fully offline; nothing outside the sandbox is written.
#
# Usage: bash tests/add-pip.test.sh
set -uo pipefail          # deliberately not -e: a failed check must not abort

# shellcheck source=add-helpers.sh
. "$(cd "$(dirname "$0")" && pwd)/add-helpers.sh"
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }
add_sandbox
for _v in $(compgen -e); do
  case "$_v" in PIP_*|PYTHONPATH|PYTHONHOME|PYTHONUSERBASE|PYTHONPYCACHEPREFIX|VIRTUAL_ENV|HIVEGUARD_ADD_TIMEOUT|BB_CATALOG|HIVEGUARD_COMPROMISED) unset "$_v" ;; esac
done
W="$SB/work"
cd "$W" || exit 1
RES="$SB/bin/add-resolve-pip.sh"
PY="$STUBS/python3"

# --- the Python stub -------------------------------------------------------------
# A leading -P (safe path) is dropped before the branching; the argv files
# keep it.
# ctl.pyver        the answer to the version question (default "3 13")
# ctl.pyver.rc     exit of the version question (default 0)
# ctl.version.rc   exit of `-m pip --version` (default 0)
# ctl.pipver       its answer (default "pip 26.2.2 from … (python 3.13)")
# ctl.prefix       the two lines of the -c answer (default /pfx/venv, True)
# ctl.prefix.rc    exit of the -c call (default 0)
# ctl.config       stdout of `-m pip config list`; ctl.config.rc its exit
# ctl.report       path of the report fixture the dry run writes (absent: none)
# ctl.dry.rc / ctl.dry.err / ctl.sleep   the dry run's exit, stderr, delay
# Recorded by the stub: ctl.cwds (the folder of every call, one per line);
# at the install ctl.tmp.list (what the run folder holds) and ctl.cwd.list
# (what the install's folder holds).
py_body() {
  cat <<'EOF'
pwd >> "$_d/ctl.cwds"
while :; do
  case "$1" in -P) shift ;; -X) shift 2 ;; *) break ;; esac
done
if [ "$1" = "-c" ]; then
  case "$2" in
    *version_info*)
      if [ -f "$_d/ctl.pyver" ]; then cat "$_d/ctl.pyver"; else echo "3 13"; fi
      exit "$(cat "$_d/ctl.pyver.rc" 2>/dev/null || echo 0)" ;;
  esac
fi
if [ "$1 $2 $3" = "-m pip --version" ]; then
  rc=$(cat "$_d/ctl.version.rc" 2>/dev/null || echo 0)
  if [ "$rc" = 0 ] && [ -f "$_d/ctl.pipver" ]; then cat "$_d/ctl.pipver"
  elif [ "$rc" = 0 ]; then echo "pip 26.2.2 from /x/site-packages/pip (python 3.13)"
  else echo "$0: No module named pip" >&2; fi
  exit "$rc"
fi
if [ "$1 $2 $3 $4" = "-m pip config list" ]; then
  [ -f "$_d/ctl.config" ] && cat "$_d/ctl.config"
  exit "$(cat "$_d/ctl.config.rc" 2>/dev/null || echo 0)"
fi
if [ "$1" = "-c" ]; then
  if [ -f "$_d/ctl.prefix" ]; then cat "$_d/ctl.prefix"; else printf '/pfx/venv\nTrue\n'; fi
  exit "$(cat "$_d/ctl.prefix.rc" 2>/dev/null || echo 0)"
fi
dry=0; rep=""; prev=""
for a in "$@"; do
  [ "$a" = "--dry-run" ] && dry=1
  [ "$prev" = "--report" ] && rep="$a"
  prev="$a"
done
if [ "$dry" = 1 ]; then
  dirname "$(dirname "$rep")" > "$_d/ctl.tmpdir"
  if [ -f "$_d/ctl.sleep" ]; then echo $$ > "$_d/ctl.pid"; sleep "$(cat "$_d/ctl.sleep")"; echo done > "$_d/ctl.slept"; fi
  [ -f "$_d/ctl.dry.err" ] && cat "$_d/ctl.dry.err" >&2
  [ -f "$_d/ctl.report" ] && cp "$(cat "$_d/ctl.report")" "$rep"
  exit "$(cat "$_d/ctl.dry.rc" 2>/dev/null || echo 0)"
fi
t=$(cat "$_d/ctl.tmpdir" 2>/dev/null)
if [ -n "$t" ] && [ -d "$t" ]; then echo yes; else echo no; fi > "$_d/ctl.tmp.at.install"
# What the run folder and the install's own folder hold at the install.
[ -n "$t" ] && ls -A "$t" > "$_d/ctl.tmp.list" 2>/dev/null
ls -A . > "$_d/ctl.cwd.list" 2>/dev/null
exit 0
EOF
}

OSV_SPEC="$SB/osv.spec"
osv_tree() {  # [n] — the first n packages of the requests report (default 5)
  printf '1 requests 2.34.2\n1 charset-normalizer 3.5.3\n1 idna 3.20\n1 urllib3 2.8.0\n1 certifi 2026.11.20\n' \
    | head -n "${1:-5}" > "$OSV_SPEC"
  stub_osv 0 "$OSV_SPEC"
}

fresh() {
  local n
  for n in python3 python venvpy userpy osv-scanner; do stub_reset "$n"; done
  rm -f "$STUBS"/ctl.*
  rm -rf "$SB/venv" "$SB/userbin" "$SB/novenv"
  unset VIRTUAL_ENV HIVEGUARD_ADD_TIMEOUT PIP_CONSTRAINT PIP_find_links PIP_INDEX_URL \
    PIP_EXTRA_INDEX_URL PIP_ONLY_BINARY PIP_PYTHON PIP_TARGET PIP_DISABLE_PIP_VERSION_CHECK \
    PIP_REQUIREMENT PIP_REQUIRE_HASHES PIP_CACHE_DIR PIP_CONFIG_FILE PIP_CERT PIP_CLIENT_CERT \
    PIP_PREFIX PYTHONPATH PYTHONHOME PYTHONUSERBASE PYTHONPYCACHEPREFIX BB_CATALOG HIVEGUARD_COMPROMISED
  py_body | stub_script python3
  printf '%s\n' "$HG_FIX/pip-report-requests.json" > "$STUBS/ctl.report"
  osv_tree
}
# The reader cases stop before the dry run: `-m pip --version` fails, so a
# request the reader passed ends after one Python call with "has no pip".
fresh_reader() { fresh; echo 1 > "$STUBS/ctl.version.rc"; }

run_add_path() {  # PATH-for-the-run args… (run_add with another caller PATH)
  local p="$1"; shift
  ADD_RC=0
  PATH="$p" bash "$SB/bin/safe-add" "$@" > "$SB/add.out" 2> "$SB/add.err" || ADD_RC=$?
  ADD_OUT="$(_add_strip < "$SB/add.out")"
  ADD_ERR="$(_add_strip < "$SB/add.err")"
}

in_dir() {  # dir args… — run_add from another folder; ADD_OUT/ADD_RC kept
  local dir="$1"; shift
  ( cd "$dir" && run_add "$@"; printf '%s' "$ADD_OUT" > "$SB/in.out"; echo "$ADD_RC" > "$SB/in.rc" )
  ADD_OUT="$(cat "$SB/in.out")"; ADD_RC="$(cat "$SB/in.rc")"
}

has() { case "$1" in *"$2"*) echo yes ;; *) echo no ;; esac; }
cfg_refused() {  # label listing-line expected-reason
  fresh; printf '%s\n' "$2" > "$STUBS/ctl.config"
  run_add pip requests
  t_rc "[config] $1" 3
  t_reason "[config] $1" "$3"
  check "[config] $1: no dry run" no "$(dry_ran python3)"
}
env_refused() {  # label VAR value expected-reason
  fresh; export "$2=$3"
  run_add pip requests
  t_rc "[env] $1" 3
  t_reason "[env] $1" "$4"
  check "[env] $1: no dry run" no "$(dry_ran python3)"
  unset "$2"
}
t_out() { check "$1" yes "$(has "$ADD_OUT" "$2")"; }
t_no() { check "$1" no "$(has "$ADD_OUT" "$2")"; }
t_rc() { check "$1 → exit $2" "$2" "$ADD_RC"; }
t_reason() { check "$1: reason" yes "$(has "$ADD_OUT" "✖ NOT CHECKED — $2")"; }
t_line() { check "$1" yes "$(printf '%s\n' "$ADD_OUT" | grep -q -x -F -e "$2" && echo yes || echo no)"; }
ran() { [ -e "$STUBS/$1.argv" ] && echo yes || echo no; }
dry_ran() {  # stub — did any call carry --dry-run?
  if grep -q -x -e '--dry-run' "$STUBS/$1".argv.* 2>/dev/null; then echo yes; else echo no; fi
}
last_argv() { tr '\n' ' ' < "$STUBS/$1.argv"; }
dry_argv() {  # stub — argv of the dry-run call, one line
  local f
  for f in "$STUBS/$1".argv.*; do
    grep -q -x -e '--dry-run' "$f" && { tr '\n' ' ' < "$f"; return 0; }
  done
  echo none
}

pip_calls() {  # stub — calls that ran `-m pip`; of them with -P; with -X utf8: "n p u"
  local f n=0 p=0 u=0 head
  for f in "$STUBS/$1".argv.*; do
    [ -f "$f" ] || continue
    # The words before `-m pip`, if the call has it right after its flags.
    head="$(awk 'NR > 1 && prev == "-m" && $0 == "pip" { print h; found = 1; exit }
                 { if (NR > 1) h = h " " prev; prev = $0 } END { if (!found) print "NONE" }' "$f")"
    [ "$head" = NONE ] && continue
    n=$((n + 1))
    case " $head " in *" -P "*) p=$((p + 1)) ;; esac
    case " $head " in *" -X utf8 "*) u=$((u + 1)) ;; esac
  done
  echo "$n $p $u"
}
prefix_head() {  # stub — the words before -c in the prefix question
  local f
  for f in "$STUBS/$1".argv.*; do
    grep -q -F 'sys.prefix' "$f" && awk '$0 == "-c" { print h; exit } { h = h (NR > 1 ? " " : "") $0 }' "$f"
  done
  return 0
}
installed() {  # stub — yes when some call carried `install` without --dry-run
  local f
  for f in "$STUBS/$1".argv.*; do
    [ -f "$f" ] || continue
    grep -q -x install "$f" || continue
    grep -q -x -e '--dry-run' "$f" || { echo yes; return 0; }
  done
  echo no
}
# The pins of pip-report-requests.json, in report order.
PINS="requests==2.34.2 charset-normalizer==3.5.3 idna==3.20 urllib3==2.8.0 certifi==2026.11.20"
NOTE_PINS="note: installing exactly the checked versions"
# HOME is the sandbox's and HIVEGUARD_COMPROMISED is unset: no list folder (16.6).
NOTE_GUARD="note: hiveguard's shell guard does not see this install (pip runs by the interpreter's full path), and its list of compromised packages was not consulted (there is no list folder at $HOME/.hiveguard/compromised yet: run \`hiveguard list update\`, or put your own files there); this install is checked by hiveguard only"
NOTE_EMPTY="note: pip runs from an empty folder, so no file in this folder can load in place of pip's own code; relative paths in the command were made absolute"
RELTAIL="pip runs from an empty folder, where a relative path would name another place; not covered"
BYTES_TAIL="has bytes or an encoding line the check cannot read the way pip does; not covered"

LOCAL_TAIL="is a local path, archive or URL: pip runs its build code before anything can be checked"
BUILD_TAIL="makes pip build packages from source, which runs their code before it can be checked"
NU_TAIL="is not understood by the check (pip)"

# Files the reader reads, and the matches for the `*` case — all made before
# the snapshot of the current folder.
mkdir -p "$W/mylib" "$W/sub" "$W/chain"
: > "$W/a"; : > "$W/ab"
printf '# comment\nrequests==2.31.0  # trailing comment\n\nidna \\\n  >=3\n-r sub/more.txt\ncertifi --hash=sha256:abcdef0123\n--index-url https://host.example/simple\n--prefer-binary\n' > "$W/reqs.txt"
printf 'urllib3<3\n-c cons.txt\n' > "$W/sub/more.txt"
printf 'idna<4\n' > "$W/sub/cons.txt"
printf 'requests\n./local\n' > "$W/bad-local.txt"
printf -- '-e .\n' > "$W/bad-e.txt"
printf 'https://host.example/p.whl\n' > "$W/bad-url.txt"
printf 'name @ file:///tmp/x\n' > "$W/bad-direct.txt"
printf -- '--no-binary :all:\n' > "$W/bad-nobin.txt"
printf '${HOME}/x\n' > "$W/bad-env.txt"
printf -- '-r nope.txt\n' > "$W/bad-nested.txt"
printf -- '--only-binary :none:\n' > "$W/bad-onlybin.txt"
printf -- '-f ./wheels\n' > "$W/bad-findlinks.txt"
printf 'requests --config-settings=k=v\n' > "$W/bad-reqopt.txt"
printf '# nothing here\n\n' > "$W/empty-reqs.txt"
i=1
while [ "$i" -le 21 ]; do
  printf -- '-r n%s.txt\n' "$((i + 1))" > "$W/chain/n$i.txt"; i=$((i + 1))
done
printf 'requests\n' > "$W/chain/n22.txt"
# C1/C2: files pip splits or decodes differently from a line-by-line read.
mkdir -p "$W/bytes"
printf 'requests # x\r-e ../evil\n' > "$W/bytes/cr.txt"
printf '# coding: utf-7\nrequests #+AAo--e ../evil\n' > "$W/bytes/utf7.txt"
printf 'requests\n# -*- coding=latin-1 -*-\n' > "$W/bytes/coding2.txt"
printf 'requests # x\f-e ../evil\n' > "$W/bytes/ff.txt"
printf 'requests # x\v-e ../evil\n' > "$W/bytes/vt.txt"
printf 'requests # x\034-e ../evil\n' > "$W/bytes/fs.txt"
printf 'requests # x\035-e ../evil\n' > "$W/bytes/gs.txt"
printf 'requests # x\036-e ../evil\n' > "$W/bytes/rs.txt"
printf 'requests # x\177\n' > "$W/bytes/del.txt"
printf 'requests # x\000-e ../evil\n' > "$W/bytes/nul.txt"
printf '\357\273\277requests\n' > "$W/bytes/bom8.txt"
printf '\377\376r\000e\000\n\000' > "$W/bytes/bom16.txt"
printf '\000\000\376\377' > "$W/bytes/bom32.txt"
printf 'requests # x\302\205-e ../evil\n' > "$W/bytes/nel.txt"
printf 'requests # x\342\200\250-e ../evil\n' > "$W/bytes/ls.txt"
printf 'requests # x\342\200\251-e ../evil\n' > "$W/bytes/ps.txt"
printf 'requests # \377\n' > "$W/bytes/badutf8.txt"
printf 'requests # \300\257\n' > "$W/bytes/overlong.txt"
printf 'requests # \342\200\n' > "$W/bytes/cut.txt"
printf 'requests\r' > "$W/bytes/cr-eof.txt"
printf -- '-r cr.txt\n' > "$W/bytes/nested.txt"
printf 'requests\r\nidna\r\n' > "$W/bytes/crlf.txt"
printf '# caf\303\251 \342\200\246\nrequests\n' > "$W/bytes/utf8-comment.txt"
printf 'requests\nidna\n# coding: utf-7\n' > "$W/bytes/coding3.txt"
# L1, L2, M2, H3 inputs.
printf -- '-r sub/r1.txt\n' > "$W/con-r.txt"
printf 'requests\n' > "$W/sub/r1.txt"
printf -- '--index-url file:///w\nrequests\n' > "$W/bad-index.txt"
printf 'requests==2.34.2 --hash=sha256:abcdef0123\n' > "$W/hash.txt"
printf -- '--require-hashes\nrequests==2.34.2\n' > "$W/rhash.txt"
# N4: credentials and a long line in a refused line.
printf -- '--index-url https://u:p@h/simple --find-links x\n' > "$W/cred.txt"
printf -- '--index-url https://u:p@h/simple --extra-index-url HTTPS://a@b:c@h2:8080/s?q=x@y --find-links x\n' > "$W/cred2.txt"
printf -- '--bogus-%s\n' "$(printf 'x%.0s' $(seq 1 150))" > "$W/long.txt"
printf -- '-c %s\n' "$SB/fifodir/r.txt" > "$W/fifo-ref.txt"
printf -- '-r https://u:p@h/r.txt\n' > "$W/cred-r.txt"
snapshot_tree "$W" "$SB/work.listing"

want() {  # section — ADD_PIP_SECTIONS="3 4" runs only those (mutation runs)
  case " ${ADD_PIP_SECTIONS:-1 2 3 4 5 6 7 8} " in *" $1 "*) return 0 ;; esac
  return 1
}

# ===================================================================================
# 1. A clean tree
# ===================================================================================
if want 1; then
fresh
run_add pip requests
t_rc "clean tree" 0
t_out "first line names the package" "hiveguard add: checking requests (pip) before installing"
t_line "where line (virtual environment)" "this is what the install would add or upgrade in /pfx/venv (virtual environment); already installed packages were not checked"
t_line "count line" "tree checked: 5 packages (pip)"
t_out "clean outcome" "✓ checked and clean"
t_line "install line: the chosen Python, -P, the switch, the pins" "→ installing: $PY -P -X utf8 -m pip install requests --only-binary=:all: $PINS"
check "check argv: -P, user args, then the four switches and the report path" \
  "-P -X utf8 -m pip install requests --only-binary=:all: --dry-run --quiet --report $(cat "$STUBS/ctl.tmpdir")/pip/report.json " \
  "$(dry_argv python3)"
check "install argv (last call): the pins in report order" "-P -X utf8 -m pip install requests --only-binary=:all: $PINS " "$(last_argv python3)"
t_line "note: the pinned install" "$NOTE_PINS"
t_line "note: the guard does not see python -m pip" "$NOTE_GUARD"
t_no "no host note for the default index" "some packages come from"
check "Python 3.13: every pip call carries -P (version, pip, config, dry run, install)" "4 4 4" "$(pip_calls python3)"
check "the version question is the first call" yes "$(grep -q version_info "$STUBS/python3.argv.1" && echo yes || echo no)"
check "configuration was read before the dry run" yes \
  "$(grep -l -x config "$STUBS"/python3.argv.* >/dev/null 2>&1 && echo yes || echo no)"
cfgn="$(grep -l -x config "$STUBS"/python3.argv.* | sed 's/.*argv\.//' | head -n 1)"
dryn="$(grep -l -x -e '--dry-run' "$STUBS"/python3.argv.* | sed 's/.*argv\.//' | head -n 1)"
check "… and the config call comes before the dry run" yes "$([ "${cfgn:-99}" -lt "${dryn:-0}" ] && echo yes || echo no)"
# The scanner got the requirements.txt the report was turned into.
L1="$(sed -n 1p "$STUBS/osv.L" 2>/dev/null)"
check "scanner reads a requirements.txt" "requirements.txt" "$(basename "$L1")"
check "scanner got one file only (no baseline)" 1 "$(grep -c . "$STUBS/osv.L")"
# Install environment (plan §6, rules 2 and 8).
T="$(cat "$STUBS/ctl.tmpdir")"
check "temp folder came from the run" yes "$(has "$T" hiveguard-add.)"
# 16.2 b: the install runs in the check's empty folder; the rest of the run
# folder (report, config listing) is gone by then; all of it after the run.
check "install: the run folder holds only the empty folder" "pip-cwd" "$(cat "$STUBS/ctl.tmp.list")"
check "install: the empty folder is still empty" "" "$(cat "$STUBS/ctl.cwd.list")"
check "install: no variable but PWD points into the temp folder" no \
  "$(grep -v -E '^(OLD)?PWD=' "$STUBS/python3.env" | grep -q -F -e "$T" && echo yes || echo no)"
check "install: PATH has no temp folder" no "$(grep '^PATH=' "$STUBS/python3.env" | grep -q -F -e "$T" && echo yes || echo no)"
check "install: no argv word under the temp folder" no "$(grep -q -F -e "$T" "$STUBS/python3.argv" && echo yes || echo no)"
check "install: cwd is the empty folder inside the run folder" "$T/pip-cwd" "$(cat "$STUBS/python3.cwd")"
check "every Python call ran in the empty folder" "$T/pip-cwd" "$(sort -u "$STUBS/ctl.cwds")"
check "after the run: the run folder is gone" no "$([ -e "$T" ] && echo yes || echo no)"
t_line "note: the empty folder" "$NOTE_EMPTY"
assert_tree_unchanged "$W" "$SB/work.listing"

# Several packages → all in the argv and the label.
fresh
run_add pip requests 'idna>=3'
t_rc "several packages" 0
t_out "label lists both" "checking requests, idna>=3 (pip)"
check "dry run carries both" yes "$(has "$(dry_argv python3)" "install requests idna>=3 --only-binary=:all:")"
t_line "install carries both" "→ installing: $PY -P -X utf8 -m pip install requests idna>=3 --only-binary=:all: $PINS"

# A requirement with blanks and a `*` (files a and ab lie in the current
# folder) reaches pip as one word, in the check and in the install.
fresh
run_add pip 'requests == 2.*'
t_rc "spaced requirement" 0
dryf="$(grep -l -x -e '--dry-run' "$STUBS"/python3.argv.* | head -n 1)"
check "spaced requirement: one word in the check" yes "$(grep -q -x -F 'requests == 2.*' "$dryf" && echo yes || echo no)"
check "spaced requirement: one word in the install" yes "$(grep -q -x -F 'requests == 2.*' "$STUBS/python3.argv" && echo yes || echo no)"

# The minimum count from the report: the scanner listing 4 of 5 → unchecked.
fresh; osv_tree 4
run_add pip requests
t_rc "scanner lists fewer than the report" 3
t_reason "minimum = install entries" "the scanner read fewer packages than were resolved (4 of 5)"

# A finding → the usual findings outcome (exit 0 below the stop line).
fresh
printf '1 requests 2.34.2\n1 charset-normalizer 3.5.3\n1 idna 3.20 GHSA-test-0001 7.5\n1 urllib3 2.8.0\n1 certifi 2026.11.20\n' > "$OSV_SPEC"
stub_osv 1 "$OSV_SPEC"
run_add pip requests
t_rc "finding below the stop line" 0
t_out "findings line" "⚠ findings: 1 known vulnerabilities in 1 packages"

# Not a virtual environment.
fresh; printf '/opt/homebrew/opt/python/Frameworks/3.15\nFalse\n' > "$STUBS/ctl.prefix"
run_add pip --check-only requests
t_line "where line (not a virtual environment)" "this is what the install would add or upgrade in /opt/homebrew/opt/python/Frameworks/3.15 (not a virtual environment); already installed packages were not checked"
# An answer to the prefix question that is not two lines → unchecked.
fresh; printf '/pfx\nmaybe\n' > "$STUBS/ctl.prefix"
run_add pip requests
t_rc "prefix answer unreadable" 3
check "… dry run not started" no "$(dry_ran python3)"
fresh; echo 1 > "$STUBS/ctl.prefix.rc"
run_add pip requests
t_rc "prefix question fails" 3

# Notes: an inactive .venv and a uv.lock in the current folder (another folder).
mkdir -p "$SB/proj/.venv"; : > "$SB/proj/.venv/pyvenv.cfg"; : > "$SB/proj/uv.lock"; : > "$SB/proj/poetry.lock"
fresh
( cd "$SB/proj" && run_add pip --check-only requests; printf '%s' "$ADD_OUT" > "$SB/proj.out" )
ADD_OUT="$(cat "$SB/proj.out")"
t_line "note: inactive .venv" "note: this folder has a virtual environment (.venv) that is not active — the install goes to /pfx/venv"
t_line "note: uv.lock" "note: this project is managed by uv; pip installs into the environment without updating uv.lock"
t_line "note: poetry.lock" "note: this project is managed by poetry; pip installs into the environment without updating poetry.lock"
# The .venv that IS the target gives no note.
fresh; printf '%s\nTrue\n' "$SB/proj/.venv" > "$STUBS/ctl.prefix"
( cd "$SB/proj" && run_add pip --check-only requests; printf '%s' "$ADD_OUT" > "$SB/proj.out" )
ADD_OUT="$(cat "$SB/proj.out")"
t_no "no note for the active .venv" "note: this folder has a virtual environment"

fi

# ===================================================================================
# 2. Which Python (P16)
# ===================================================================================
if want 2; then
# VIRTUAL_ENV set → $VIRTUAL_ENV/bin/python, for the check and the install.
fresh
mkdir -p "$SB/venv/bin"; py_body | stub_script venvpy; mv "$STUBS/venvpy" "$SB/venv/bin/python"
export VIRTUAL_ENV="$SB/venv"
run_add pip requests
t_rc "VIRTUAL_ENV" 0
check "VIRTUAL_ENV: its python ran the dry run" yes "$(dry_ran venvpy)"
check "VIRTUAL_ENV: python3 on PATH and tool path not called" no "$(ran python3)"
t_line "VIRTUAL_ENV: install with its python" "→ installing: $SB/venv/bin/python -P -X utf8 -m pip install requests --only-binary=:all: $PINS"
check "VIRTUAL_ENV: install ran there" "-P -X utf8 -m pip install requests --only-binary=:all: $PINS " "$(last_argv venvpy)"
# VIRTUAL_ENV without a python.
fresh; mkdir -p "$SB/novenv"; export VIRTUAL_ENV="$SB/novenv"
run_add pip --allow-unchecked requests
t_rc "VIRTUAL_ENV without python, --allow-unchecked" 3
t_reason "VIRTUAL_ENV without python" "VIRTUAL_ENV points at $SB/novenv, which has no python"
t_out "… no install command" "--allow-unchecked does not apply: there is no install command for this request"
check "… python3 not called" no "$(ran python3)"
# No VIRTUAL_ENV: the first python3 on the caller's PATH, not the tool path's.
fresh
mkdir -p "$SB/userbin"; py_body | stub_script userpy; mv "$STUBS/userpy" "$SB/userbin/python3"
run_add_path "$SB/userbin:$SB/sysbin" pip requests
t_rc "caller's python3" 0
check "caller's python3 ran the dry run" yes "$(dry_ran userpy)"
check "tool-path python3 not called" no "$(ran python3)"
t_line "install with the caller's python3" "→ installing: $SB/userbin/python3 -P -X utf8 -m pip install requests --only-binary=:all: $PINS"
# The pip resolver picks the Python from the caller's PATH (HG_USER_PATH), not
# from safe-add's tool PATH with its fallbacks, so no_real (which checks the
# tool PATH) would always flag the host's /usr/bin/python3 here. This guard
# checks the lookup pip uses: nothing outside the sandbox.
no_real_user_py() {
  local t r
  for t in python3 python; do
    r="$(PATH="$HG_TEST_PATH" type -P "$t" 2>/dev/null)" || r=""
    case "$r" in ''|"$SB"/*) ;; *) check "no real $t on the caller's PATH" "" "$r"; return 1 ;; esac
  done
  return 0
}
# No python3, but python.
fresh; stub_reset python3; py_body | stub_script python
no_real_user_py
no_real python
run_add pip requests
t_rc "python when there is no python3" 0
check "python ran the dry run" yes "$(dry_ran python)"
t_line "install with python" "→ installing: $STUBS/python -P -X utf8 -m pip install requests --only-binary=:all: $PINS"
# Neither.
fresh; stub_reset python3
no_real_user_py
run_add pip --allow-unchecked requests
t_rc "no Python at all" 3
t_reason "no Python at all" "python3 is not installed"
t_out "… no install command" "--allow-unchecked does not apply: there is no install command for this request"
# No pip; the uv hint when pyvenv.cfg has a uv line.
fresh; echo 1 > "$STUBS/ctl.version.rc"
run_add pip requests
t_rc "no pip" 3
t_reason "no pip" "$STUBS/python3 has no pip"
t_no "no uv hint without pyvenv.cfg" "managed by uv"
fresh
mkdir -p "$SB/venv/bin"; py_body | stub_script venvpy; mv "$STUBS/venvpy" "$SB/venv/bin/python"
printf 'home = /x/bin\nimplementation = CPython\nuv = 0.13.6\nversion_info = 3.13\n' > "$SB/venv/pyvenv.cfg"
echo 1 > "$STUBS/ctl.version.rc"; export VIRTUAL_ENV="$SB/venv"
run_add pip requests
t_reason "uv environment" "$SB/venv/bin/python has no pip"
t_line "uv hint" "  this environment is managed by uv — use: hiveguard add uv add <package>"
check "uv environment: no dry run" no "$(dry_ran venvpy)"

# H1: `python -m pip` puts the current folder first on sys.path. Python 3.11+
# → -P on every pip call and on both install commands; older → stop when the
# folder holds something Python would import as pip.
PIPHINT="  run hiveguard add from another folder"
PIPREASON="this folder holds a file named pip that Python would run instead of pip; not covered"
fresh; echo "3 10" > "$STUBS/ctl.pyver"
run_add pip requests
t_rc "Python 3.10, clean folder" 0
check "Python 3.10: no -P on any pip call" "4 0 4" "$(pip_calls python3)"
t_line "Python 3.10: install without -P, with -X utf8" "→ installing: $PY -X utf8 -m pip install requests --only-binary=:all: $PINS"
check "Python 3.10: dry run carries -X utf8, not -P" "-X utf8 -m pip install requests" "$(dry_argv python3 | cut -d" " -f1-6)"
fresh; echo "3 11" > "$STUBS/ctl.pyver"
run_add pip requests
check "Python 3.11: every pip call carries -P" "4 4 4" "$(pip_calls python3)"
# 16.2 b: the check and the install run from an empty folder inside the run
# folder, so a planted pip no longer stops the check on any Python.
for planted in pip.py pip pip.pyc pip.cpython-310-darwin.so; do
  rm -rf "$SB/pipdir"; mkdir -p "$SB/pipdir"
  case "$planted" in pip) mkdir "$SB/pipdir/pip"; : > "$SB/pipdir/pip/__init__.py" ;; *) : > "$SB/pipdir/$planted" ;; esac
  fresh; echo "3 10" > "$STUBS/ctl.pyver"
  in_dir "$SB/pipdir" pip requests
  t_rc "Python 3.10 + $planted in the folder: checked from the empty folder" 0
  t_no "Python 3.10 + $planted: no stop" "$PIPREASON"
  check "Python 3.10 + $planted: every pip call with -X utf8, none with -P" "4 0 4" "$(pip_calls python3)"
  check "Python 3.10 + $planted: no Python call ran in the folder" "pip-cwd" "$(sort -u "$STUBS/ctl.cwds" | sed 's|.*/||')"
  check "Python 3.10 + $planted: the install ran" yes "$(installed python3)"
done
# The unchecked install after a refused argument still runs from the user's
# folder with the words as typed: there the planted pip still stops it.
rm -rf "$SB/pipdir"; mkdir -p "$SB/pipdir"; : > "$SB/pipdir/pip.py"
fresh; echo "3 10" > "$STUBS/ctl.pyver"
in_dir "$SB/pipdir" pip --allow-unchecked ./mylib
t_rc "Python 3.10 + pip.py, refused argument, --allow-unchecked" 3
t_reason "Python 3.10 + pip.py, refused argument" "'./mylib' $LOCAL_TAIL"
t_out "… no install command" "--allow-unchecked does not apply"
check "… only the version question ran" "0 0 0" "$(pip_calls python3)"
rm -rf "$SB/pipdir"; mkdir -p "$SB/pipdir"; : > "$SB/pipdir/pip.py"
fresh
in_dir "$SB/pipdir" pip requests
t_rc "Python 3.13 + pip.py in the folder (-P covers it)" 0
check "Python 3.13 + pip.py: every pip call carries -P" "4 4 4" "$(pip_calls python3)"
rm -rf "$SB/pipdir"
for ans in "three thirteen" "3" "3 13 x" ""; do
  fresh; printf '%s\n' "$ans" > "$STUBS/ctl.pyver"
  run_add pip --allow-unchecked requests
  t_rc "version answer '$ans' unreadable" 3
  t_out "version answer '$ans': no install command (fail closed)" "--allow-unchecked does not apply"
  t_out "version answer '$ans': not checked" "✖ NOT CHECKED — $PY did not say which Python version it is"
  check "version answer '$ans': pip never started for the check" no "$(dry_ran python3)"
done
fresh; echo 1 > "$STUBS/ctl.pyver.rc"
run_add pip requests
t_rc "version question fails" 3
t_reason "version question fails" "$PY did not say which Python version it is (exit 1)"
check "version question fails: pip never started" "0 0 0" "$(pip_calls python3)"
# N1: -X utf8 needs Python 3.7; older → not checked.
fresh; echo "3 6" > "$STUBS/ctl.pyver"
run_add pip requests
t_rc "Python 3.6" 3
t_reason "Python 3.6" "Python 3.6 is older than the check supports; not covered"
check "Python 3.6: pip never started" "0 0 0" "$(pip_calls python3)"
fresh; echo "3 7" > "$STUBS/ctl.pyver"
run_add pip requests
t_rc "Python 3.7" 0
check "Python 3.7: -X utf8 on every pip call, no -P" "4 0 4" "$(pip_calls python3)"
check "the prefix question carries the flags too" "-X utf8" "$(prefix_head python3)"
# N3 / 16.2 b: below 3.11 an importable top-level entry no longer stops the
# check: no Python call runs in that folder.
IMPHINT="  run it from another folder, or use Python 3.11 or newer"
for planted in json.py .hidden.py typing.pyc x.so y.pyd emailpkg; do
  rm -rf "$SB/impdir"; mkdir -p "$SB/impdir/plain-dir"; : > "$SB/impdir/README.md"
  case "$planted" in emailpkg) mkdir "$SB/impdir/$planted"; : > "$SB/impdir/$planted/__init__.py" ;; *) : > "$SB/impdir/$planted" ;; esac
  fresh; echo "3 10" > "$STUBS/ctl.pyver"
  in_dir "$SB/impdir" pip requests
  t_rc "Python 3.10 + $planted: checked from the empty folder" 0
  t_no "Python 3.10 + $planted: no stop" "puts this folder first on its module path"
  check "Python 3.10 + $planted: no Python call ran in the folder" "pip-cwd" "$(sort -u "$STUBS/ctl.cwds" | sed 's|.*/||')"
  check "Python 3.10 + $planted: the install ran" yes "$(installed python3)"
done
# The refused-argument path below 3.11 keeps the folder rule.
fresh; echo "3 10" > "$STUBS/ctl.pyver"
in_dir "$SB/impdir" pip --allow-unchecked ./mylib
t_rc "Python 3.10 + emailpkg, refused argument, --allow-unchecked" 3
t_out "… no install command" "--allow-unchecked does not apply"
rm -rf "$SB/impdir"; mkdir -p "$SB/impdir/plain-dir"; : > "$SB/impdir/README.md"; : > "$SB/impdir/setup.cfg"
fresh; echo "3 10" > "$STUBS/ctl.pyver"
in_dir "$SB/impdir" pip requests
t_rc "Python 3.10, folder without importable files" 0
: > "$SB/impdir/json.py"
fresh; echo "3 11" > "$STUBS/ctl.pyver"
in_dir "$SB/impdir" pip requests
t_rc "Python 3.11 + json.py (-P covers it)" 0
rm -rf "$SB/impdir"
# A stop before the version question leaves no install command (fail closed).
# safe-add always finds a jq in its fixed folders, so the stops are driven
# on the resolver itself.
pre_probe() {  # what — prints rc, the two install-command lengths, the reason
  ( set +e
    . "$SB/bin/add-resolve-pip.sh"
    TMP="$SB/preprobe"; rm -rf "$TMP"; mkdir -p "$TMP"
    hg_need() { UNCHECKED_REASON="$1 is not installed"; [ "$1" != jq ]; }
    INSTALL_ARGV=(py -m pip install x); INSTALL_ARGV_UNCHECKED=(py -m pip install x)
    USER_ARGS=(x); _HGR_PIP_PY=/x/python3; UNCHECKED_REASON=""
    case "$1" in
      nopy) _HGR_PIP_PY="" ;;
      nojq) ;;
      nomkdir) hg_need() { return 0; }; : > "$TMP/pip" ;;
    esac
    hg_resolve_pip; echo "rc=$? ${#INSTALL_ARGV[@]} ${#INSTALL_ARGV_UNCHECKED[@]} $UNCHECKED_REASON" )
}
check "stop: no Python chosen → no install command" "rc=1 0 0 internal: no Python was chosen" "$(pre_probe nopy)"
check "stop: no jq → no install command" "rc=1 0 0 jq is not installed" "$(pre_probe nojq)"
check "stop: temp folder → no install command" "rc=1 0 0 internal: the temporary folder could not be made" "$(pre_probe nomkdir 2>/dev/null)"
rm -rf "$SB/preprobe"

fi

# ===================================================================================
# 3. The argument reader (critical core E) — refused before any Python call
# ===================================================================================
if want 3; then
refused() {  # label expected-reason args…
  local label="$1" want="$2"; shift 2
  fresh
  run_add pip "$@"
  t_rc "[refused] $label" 3
  t_reason "[refused] $label" "$want"
  check "[refused] $label: python not started" no "$(ran python3)"
}
for w in ./mylib mylib/ ../x /abs/path '~/x' . pkg.whl pkg-1.0.tar.gz pkg.zip PKG.WHL pkg.tgz pkg.egg \
         https://host/p.whl file:///x git+https://host/repo 'name @ https://host/p.whl' 'name@https://host/p.whl' \
         'x\y' mylib 'mylib[extra]'; do
  refused "$w" "'$w' $LOCAL_TAIL" "$w"
done
refused "three words name @ url" "'@' $LOCAL_TAIL" name @ https://host/p.whl
refused "second word" "'./mylib' $LOCAL_TAIL" requests ./mylib
refused "-e ./x" "'-e ./x' $LOCAL_TAIL" -e ./x
refused "-e./x" "'-e./x' $LOCAL_TAIL" -e./x
refused "--editable=./x" "'--editable=./x' $LOCAL_TAIL" --editable=./x
refused "--editable ./x" "'--editable ./x' $LOCAL_TAIL" requests --editable ./x
refused "-e last" "'-e' $LOCAL_TAIL" requests -e
refused "--no-binary x" "'--no-binary' $BUILD_TAIL" requests --no-binary x
refused "--no-binary=:all:" "'--no-binary=:all:' $BUILD_TAIL" requests --no-binary=:all:
refused "--use-pep517" "'--use-pep517' $BUILD_TAIL" requests --use-pep517
refused "--no-use-pep517" "'--no-use-pep517' $BUILD_TAIL" requests --no-use-pep517
for f in --find-links -f --config-settings --dry-run --report --foo --no-index --root --python --group -C -qU --upg --quiet; do
  refused "$f" "'$f' $NU_TAIL" requests "$f" value
done
refused "--find-links=./w" "'--find-links=./w' $NU_TAIL" requests --find-links=./w
refused "-- " "'--' $NU_TAIL" requests -- x
refused "empty argument" "'' $NU_TAIL" requests ''
refused "blank and *" "'a *' $NU_TAIL" 'a *'
refused "newline" "'req?x' $NU_TAIL" $'req\nx'
refused "tab" "'req?x' $NU_TAIL" $'req\tx'
refused "value flag without value" "'--target' $NU_TAIL" requests --target
refused "value flag with empty value" "'--index-url ' $NU_TAIL" requests --index-url ''
refused "spec not a requirement" "'requests>>2' $NU_TAIL" 'requests>>2'
refused "marker with a colon" "'idna; os_name == \"a:b\"' $NU_TAIL" 'idna; os_name == "a:b"'
# Requirement and constraint files.
refused "file: ./local" "'./local' in bad-local.txt $LOCAL_TAIL" -r bad-local.txt
refused "file: -e ." "'-e .' in bad-e.txt $LOCAL_TAIL" -r bad-e.txt
refused "file: URL" "'https://host.example/p.whl' in bad-url.txt $LOCAL_TAIL" -r bad-url.txt
refused "file: name @ file:" "'name @ file:///tmp/x' in bad-direct.txt $LOCAL_TAIL" -r bad-direct.txt
refused "file: --no-binary" "'--no-binary :all:' in bad-nobin.txt $BUILD_TAIL" -r bad-nobin.txt
refused "file: \${HOME}" "'\${HOME}/x' in bad-env.txt uses an environment variable; the check cannot tell what pip will read" -r bad-env.txt
refused "file: nested -r missing" "'-r nope.txt' in bad-nested.txt names a file the check could not read" -r bad-nested.txt
refused "file: --only-binary :none:" "'--only-binary :none:' in bad-onlybin.txt $NU_TAIL" -r bad-onlybin.txt
refused "file: -f" "'-f ./wheels' in bad-findlinks.txt $NU_TAIL" -r bad-findlinks.txt
refused "file: per-requirement option" "'requests --config-settings=k=v' in bad-reqopt.txt $NU_TAIL" -r bad-reqopt.txt
refused "-c file: ./local" "'./local' in bad-local.txt $LOCAL_TAIL" requests -c bad-local.txt
refused "-r missing" "'-r missing.txt' names a file the check could not read" -r missing.txt
refused "-r a folder" "'-r sub' names a file the check could not read" -r sub
refused "-r URL" "'-r https://host/reqs.txt' is a URL: the check reads only local requirement files" -r https://host/reqs.txt
refused "21 nested files" "more than 20 requirement and constraint files in one run; not covered" -r chain/n1.txt
# Joined forms are read as files, not passed unread.
refused "-rFILE" "'./local' in bad-local.txt $LOCAL_TAIL" -rbad-local.txt
refused "--requirement=FILE" "'./local' in bad-local.txt $LOCAL_TAIL" --requirement=bad-local.txt
refused "--requirement FILE" "'./local' in bad-local.txt $LOCAL_TAIL" --requirement bad-local.txt
refused "-cFILE" "'./local' in bad-local.txt $LOCAL_TAIL" requests -cbad-local.txt
refused "--constraint=FILE" "'./local' in bad-local.txt $LOCAL_TAIL" requests --constraint=bad-local.txt
# C1/C2: bytes and encoding lines — refused before any line is read, the
# Python never started (so never with install).
for f in cr utf7 coding2 ff vt fs gs rs del nul bom8 bom16 bom32 nel ls ps badutf8 overlong cut cr-eof; do
  refused "bytes: $f" "'bytes/$f.txt' $BYTES_TAIL" -r "bytes/$f.txt"
done
refused "bytes: as a -c file" "'bytes/nul.txt' $BYTES_TAIL" requests -c bytes/nul.txt
refused "bytes: nested file" "'bytes/cr.txt' $BYTES_TAIL" -r bytes/nested.txt
# L2: -r/-c targets that pip fetches.
refused "-r HTTP:" "'-r HTTP://host/r.txt' is a URL: the check reads only local requirement files" -r HTTP://host/r.txt
refused "-r http:x" "'-r http:x' is a URL: the check reads only local requirement files" -r http:x
refused "-c Https:x" "'-c Https:x' is a URL: the check reads only local requirement files" requests -c Https:x
refused "-r FILE:x" "'-r FILE:x' is a URL: the check reads only local requirement files" -r FILE:x
# M2: an index that is not an http(s) URL is a local source.
refused "-i file:" "'-i file:///w' $LOCAL_TAIL" requests -i file:///w
refused "--index-url path" "'--index-url /srv/simple' $LOCAL_TAIL" requests --index-url /srv/simple
refused "--extra-index-url=./dir" "'--extra-index-url=./dir' $LOCAL_TAIL" requests --extra-index-url=./dir
refused "-i ftp:" "'-i ftp://host/simple' $LOCAL_TAIL" requests -i ftp://host/simple
refused "file: --index-url file:" "'--index-url file:///w' in bad-index.txt $LOCAL_TAIL" -r bad-index.txt
# A refusal with --allow-unchecked: the version question, then the install
# with the same flags as every other path (final fix wave B5).
fresh
run_add pip --allow-unchecked ./mylib
t_rc "refused + --allow-unchecked" 0
t_line "unchecked install carries -P -X utf8" "→ installing: $PY -P -X utf8 -m pip install ./mylib"
check "… two Python calls: the version question and the install" "2" "$(stub_calls python3)"
check "… and it has no --only-binary" "-P -X utf8 -m pip install ./mylib " "$(last_argv python3)"
t_line "… the guard note before the install" "note: hiveguard's shell guard does not see this install (pip runs by the interpreter's full path); an unchecked install is checked by nothing"
fresh; echo "3 10" > "$STUBS/ctl.pyver"
run_add pip --allow-unchecked ./mylib
t_rc "refused + --allow-unchecked, Python 3.10" 0
t_line "… -X utf8 only" "→ installing: $PY -X utf8 -m pip install ./mylib"
t_reason "… the plan's own reason stays" "'./mylib' $LOCAL_TAIL"
fresh; echo 1 > "$STUBS/ctl.pyver.rc"
run_add pip --allow-unchecked ./mylib
t_rc "refused + --allow-unchecked, the version question fails" 0
t_line "… the plain command, as before" "→ installing: $PY -m pip install ./mylib"
t_reason "… the plan's own reason stays" "'./mylib' $LOCAL_TAIL"
fresh; echo "3 6" > "$STUBS/ctl.pyver"
run_add pip --allow-unchecked ./mylib
t_rc "refused + --allow-unchecked, Python 3.6" 3
t_out "… no install command" "--allow-unchecked does not apply: there is no install command for this request"
check "… only the version question ran" "1" "$(stub_calls python3)"
mkdir -p "$SB/pipplan"; : > "$SB/pipplan/json.py"
fresh; echo "3 10" > "$STUBS/ctl.pyver"
in_dir "$SB/pipplan" pip --allow-unchecked ./mylib
t_rc "refused + --allow-unchecked, Python 3.10 + json.py in the folder" 3
t_out "… no install command" "--allow-unchecked does not apply: there is no install command for this request"
rm -rf "$SB/pipplan"
fresh
run_add pip --check-only --allow-unchecked ./mylib
t_rc "refused + --check-only --allow-unchecked" 3
check "… python not started" no "$(ran python3)"
# Nothing to install named → usage.
fresh; run_add pip -U
t_rc "only a flag" 2
fresh; run_add pip -r empty-reqs.txt
t_rc "a requirement file without requirements" 2

# Passed by the reader: the run goes on to the Python (which then has no pip).
passed() {  # label args…
  local label="$1"; shift
  fresh_reader
  run_add pip "$@"
  t_out "[passed] $label" "hiveguard add: checking"
  t_reason "[passed] $label: reached the Python" "$STUBS/python3 has no pip"
}
for w in requests requests==2.31.0 'requests>=2,<3' 'requests[socks]' 'Foo_Bar.baz~=1.0' \
         "idna; python_version < '4'" 'requests == 2.*' 'pkg===1.0+local'; do
  passed "$w" "$w"
done
for f in -U --upgrade --user --pre --no-deps --force-reinstall -I --ignore-installed \
         --break-system-packages --no-cache-dir --prefer-binary -q -v; do
  passed "$f" requests "$f"
done
passed "--upgrade-strategy eager" requests --upgrade-strategy eager
passed "--upgrade-strategy=eager" requests --upgrade-strategy=eager
passed "-t ./vendor" requests -t ./vendor
passed "--target ./vendor" requests --target ./vendor
passed "--target=./vendor" requests --target=./vendor
passed "--prefix /p" requests --prefix /p
passed "--prefix=/p" requests --prefix=/p
passed "-i URL" requests -i https://host.example/simple
passed "--index-url URL" requests --index-url https://host.example/simple
passed "--index-url=URL" requests --index-url=https://host.example/simple
passed "--extra-index-url URL" requests --extra-index-url https://host.example/simple
passed "--extra-index-url=URL" requests --extra-index-url=https://host.example/simple
passed "--trusted-host" requests --trusted-host host.example
passed "--trusted-host=" requests --trusted-host=host.example
passed "--only-binary :all:" requests --only-binary :all:
passed "--only-binary=:all:" requests --only-binary=:all:
passed "-r with comments, continuation, nested -r and -c" -r reqs.txt
t_out "[passed] -r: label" "checking -r reqs.txt (pip)"
passed "-c beside a package" requests -c sub/cons.txt
passed "20 nested files" -r chain/n3.txt
passed "-i HTTPS URL" requests -i HTTPS://host.example/simple
passed "-i http URL" requests -i http://host.example/simple
for f in crlf utf8-comment coding3; do
  passed "bytes: $f" -r "bytes/$f.txt"
done
# L1: -r inside a -c file is a requirement file.
passed "-r inside a -c file" -c con-r.txt
t_out "[passed] -r inside a -c file: label" "checking -c con-r.txt (pip)"
# H3: hash mode → the install keeps the user's words, no pins.
for f in hash rhash; do
  fresh
  run_add pip -r "$f.txt"
  t_rc "hash mode ($f.txt)" 0
  # 16.2 b: the file is named by its absolute path (pip runs from the empty folder).
  t_line "hash mode ($f.txt): install without pins" "→ installing: $PY -P -X utf8 -m pip install -r $W/$f.txt --only-binary=:all:"
  check "hash mode ($f.txt): install argv without pins" "-P -X utf8 -m pip install -r $W/$f.txt --only-binary=:all: " "$(last_argv python3)"
  t_out "hash mode ($f.txt): note" "note: hash-checking mode: the install keeps your pinned hashes; no versions are added"
  t_no "hash mode ($f.txt): no pins note" "$NOTE_PINS"
done
# The unchecked install keeps the user's words: no pins.
fresh; echo 1 > "$STUBS/ctl.dry.rc"; rm -f "$STUBS/ctl.report"
run_add pip --allow-unchecked requests
t_rc "dry run fails, --allow-unchecked" 0
check "unchecked install: user's words, -P, no pins" "-P -X utf8 -m pip install requests " "$(last_argv python3)"
# N4: an echoed line or value never shows index credentials; at most 120 characters.
refused "file: credentials hidden" "'--index-url https://***@h/simple --find-links x' in cred.txt $NU_TAIL" -r cred.txt
t_no "file: no credentials in the output" "u:p@"
refused "file: two URLs, last @ of the host" \
  "'--index-url https://***@h/simple --extra-index-url HTTPS://***@h2:8080/s?q=x@y --find-links x' in cred2.txt $NU_TAIL" -r cred2.txt
t_no "file: no credentials (two URLs)" "b:c@"
refused "file: a long line is cut" "'--bogus-$(printf 'x%.0s' $(seq 1 112))…' in long.txt $NU_TAIL" -r long.txt
refused "cli: credentials hidden" "'-i ftp://***@h/s' $LOCAL_TAIL" requests -i ftp://u:p@h/s
t_no "cli: no credentials in the output" "u:p@"
refused "cli: the orchestrator's case" "'--find-links' $NU_TAIL" requests --index-url https://u:p@h/simple --find-links x
t_no "cli: no credentials (orchestrator's case)" "u:p@"
refused "cli: a long word is cut" "'--bogus-$(printf 'x%.0s' $(seq 1 112))…' $NU_TAIL" requests "--bogus-$(printf 'x%.0s' $(seq 1 150))"
URLTAIL="is a URL: the check reads only local requirement files"
refused "file: nested URL, credentials hidden" "'-r https://***@h/r.txt' in cred-r.txt $URLTAIL" -r cred-r.txt
t_no "file: nested URL, no credentials" "u:p@"
refused "cli: -r URL, credentials hidden" "'-r https://***@h/r.txt' $URLTAIL" -r https://u:p@h/r.txt
t_no "cli: -r URL, no credentials" "u:p@"
# A requirement file that is a symlink to a regular file is followed, as pip
# follows it: the target's bytes and lines are checked; the reason names the link.
rm -rf "$SB/linkdir"; mkdir -p "$SB/linkdir"
printf 'requests\n' > "$SB/linkdir/good.txt"; printf -- '-e .\n' > "$SB/linkdir/bad.txt"
ln -s good.txt "$SB/linkdir/l-good.txt"; ln -s bad.txt "$SB/linkdir/l-bad.txt"
ln -s missing.txt "$SB/linkdir/l-dangling.txt"
fresh
run_add pip -r "$SB/linkdir/l-good.txt"
t_rc "symlink to a good file" 0
refused "symlink to a refused file" "'-e .' in $SB/linkdir/l-bad.txt $LOCAL_TAIL" -r "$SB/linkdir/l-bad.txt"
refused "dangling symlink" "'-r $SB/linkdir/l-dangling.txt' names a file the check could not read" -r "$SB/linkdir/l-dangling.txt"
# A FIFO is refused without being opened (an open would block).
rm -rf "$SB/fifodir"; mkdir -p "$SB/fifodir"; mkfifo "$SB/fifodir/r.txt"
refused "FIFO" "'-r $SB/fifodir/r.txt' names a file the check could not read" -r "$SB/fifodir/r.txt"
refused "FIFO named in a file" "'-c $SB/fifodir/r.txt' in fifo-ref.txt names a file the check could not read" -r fifo-ref.txt
rm -rf "$SB/fifodir" "$SB/linkdir"

fi

# ===================================================================================
# 4. The configuration check (probe Y4) — before the dry run
# ===================================================================================
if want 4; then
for k in constraint requirement find-links no-binary editable no-index use-pep517 config-settings; do
  fresh
  grep -E "^install\.$k=|^global\.$k=" "$HG_FIX/pip-config-y4-file.txt" > "$STUBS/ctl.config"
  sec="$(sed 's/\..*//' "$STUBS/ctl.config")"
  run_add pip requests
  t_rc "config file sets $k" 3
  t_reason "config file sets $k" "your pip configuration sets '$k' ($sec section of a pip configuration file), which the check cannot follow"
  check "config file sets $k: no dry run" no "$(dry_ran python3)"
done
fresh; grep -E '^:env:\.constraint=' "$HG_FIX/pip-config-y4-env.txt" > "$STUBS/ctl.config"
run_add pip requests
t_reason "config listing from the environment" "your pip configuration sets 'constraint' (environment variable PIP_CONSTRAINT), which the check cannot follow"
fresh; cp "$HG_FIX/pip-config-y4-file.txt" "$STUBS/ctl.config"
run_add pip requests
t_rc "the whole Y4 listing" 3
fresh; cp "$HG_FIX/pip-config-index.txt" "$STUBS/ctl.config"
run_add pip requests
t_rc "index-url setting passes" 0
fresh; echo 'no equals sign here' > "$STUBS/ctl.config"
run_add pip requests
t_rc "unreadable config listing" 3
check "unreadable config listing: no dry run" no "$(dry_ran python3)"
fresh; echo 2 > "$STUBS/ctl.config.rc"
run_add pip requests
t_rc "config list fails" 3
check "config list fails: no dry run" no "$(dry_ran python3)"
# PIP_* variables, read by hiveguard itself.
fresh; export PIP_CONSTRAINT=/x/c.txt
run_add pip requests
t_rc "PIP_CONSTRAINT" 3
t_reason "PIP_CONSTRAINT" "your pip configuration sets 'constraint' (environment variable PIP_CONSTRAINT), which the check cannot follow"
check "PIP_CONSTRAINT: no dry run" no "$(dry_ran python3)"
fresh; export PIP_find_links=/x
run_add pip requests
t_reason "PIP_find_links (any case after PIP_)" "your pip configuration sets 'find-links' (environment variable PIP_find_links), which the check cannot follow"
fresh; export PIP_INDEX_URL=https://host.example/simple
run_add pip requests
t_rc "PIP_INDEX_URL passes" 0
# M1: an allowlist — keys outside it are refused by name.
CFGTAIL="which the check cannot follow"
for k in isolated python src no-deps root exists-action; do
  cfg_refused "$k" "global.$k='x'" "your pip configuration sets '$k' (global section of a pip configuration file), $CFGTAIL"
done
cfg_refused "only-binary not :all:" "install.only-binary=':none:'" "your pip configuration sets 'only-binary' (install section of a pip configuration file), $CFGTAIL"
cfg_refused "index-url file:" "global.index-url='file:///srv/w'" \
  "your pip configuration sets 'index-url' (global section of a pip configuration file) to a source that is not an http or https URL; a local source is not covered"
cfg_refused "extra-index-url, second value a path" "global.extra-index-url='https://a.example/simple\\n/srv/w'" \
  "your pip configuration sets 'extra-index-url' (global section of a pip configuration file) to a source that is not an http or https URL; a local source is not covered"
fresh; printf '%s\n' "global.extra-index-url='https://a.example/simple\\nhttps://b.example/simple'" "install.timeout='30'" "global.Cache_Dir='/c'" > "$STUBS/ctl.config"
run_add pip requests
t_rc "[config] two https extra indexes, timeout, cache-dir pass" 0
env_refused "PIP_PYTHON" PIP_PYTHON /x/py "your pip configuration sets 'python' (environment variable PIP_PYTHON), $CFGTAIL"
env_refused "PIP_REQUIREMENT" PIP_REQUIREMENT /x/r.txt "your pip configuration sets 'requirement' (environment variable PIP_REQUIREMENT), $CFGTAIL"
env_refused "PIP_CONSTRAINT" PIP_CONSTRAINT /x/c.txt "your pip configuration sets 'constraint' (environment variable PIP_CONSTRAINT), $CFGTAIL"
env_refused "PIP_REQUIRE_HASHES" PIP_REQUIRE_HASHES 1 "your pip configuration sets 'require-hashes' (environment variable PIP_REQUIRE_HASHES), $CFGTAIL"
env_refused "PIP_ONLY_BINARY=:none:" PIP_ONLY_BINARY :none: "your pip configuration sets 'only-binary' (environment variable PIP_ONLY_BINARY), $CFGTAIL"
env_refused "PIP_INDEX_URL a path" PIP_INDEX_URL /srv/simple \
  "your pip configuration sets 'index-url' (environment variable PIP_INDEX_URL) to a source that is not an http or https URL; a local source is not covered"
env_refused "PIP_EXTRA_INDEX_URL, one file:" PIP_EXTRA_INDEX_URL "https://a.example/simple file:///w" \
  "your pip configuration sets 'extra-index-url' (environment variable PIP_EXTRA_INDEX_URL) to a source that is not an http or https URL; a local source is not covered"
fresh; export PIP_ONLY_BINARY=:all: PIP_DISABLE_PIP_VERSION_CHECK=1
run_add pip requests
t_rc "[env] PIP_ONLY_BINARY=:all: and PIP_DISABLE_PIP_VERSION_CHECK pass" 0
unset PIP_ONLY_BINARY PIP_DISABLE_PIP_VERSION_CHECK
# L4: where the install goes, from the configuration.
PLACE_WHERE="this is what the install would add or upgrade in the place pip chooses for"
fresh; echo "install.user='true'" > "$STUBS/ctl.config"
run_add pip --check-only requests
t_line "[config] user=true: where line" "$PLACE_WHERE --user; already installed packages were not checked"
fresh; echo "install.user='false'" > "$STUBS/ctl.config"
run_add pip --check-only requests
t_line "[config] user=false: the prefix" "this is what the install would add or upgrade in /pfx/venv (virtual environment); already installed packages were not checked"
fresh; export PIP_TARGET=/t
run_add pip --check-only requests
t_line "[env] PIP_TARGET: where line" "$PLACE_WHERE --target; already installed packages were not checked"
unset PIP_TARGET

fi

# ===================================================================================
# 5. What the dry run answers
# ===================================================================================
if want 5; then
# pip fails: the last ERROR line, not the notice; the source-only hint.
fresh; echo 1 > "$STUBS/ctl.dry.rc"; rm -f "$STUBS/ctl.report"
printf 'ERROR: Could not find a version that satisfies the requirement docopt (from versions: none)\nERROR: No matching distribution found for docopt\n\n[notice] A new release of pip is available: 26.2.2 -> 26.3\n[notice] To update, run: pip install --upgrade pip\n' > "$STUBS/ctl.dry.err"
run_add pip docopt
t_rc "pip exits 1" 3
t_reason "pip exits 1" "pip could not resolve the tree from prebuilt packages only (exit 1): ERROR: No matching distribution found for docopt"
t_line "source-only hint" "  a package that exists only as source cannot be checked without running its build code — or the name is misspelt"
check "pip exits 1: install not run" 5 "$(stub_calls python3)"
check "pip exits 1: no install call" no "$(installed python3)"
# Another failure: no ERROR line → the last line that is not a notice.
fresh; echo 2 > "$STUBS/ctl.dry.rc"; rm -f "$STUBS/ctl.report"
printf 'no such option: --report\n[notice] A new release of pip is available\n' > "$STUBS/ctl.dry.err"
run_add pip requests
t_reason "pip exits 2" "pip could not resolve the tree (exit 2): no such option: --report"
t_no "pip exits 2, pip 26.2.2 said: no upgrade hint" "-m pip install --upgrade pip"
# pip older than 22.2 has no --dry-run and no --report (macOS system Python
# 3.9 venvs bundle pip 21.2.4): read from `pip --version` before anything runs.
UPG_HINT="  upgrade pip in that environment, then repeat: $PY -m pip install --upgrade pip"
for pv in "21.2.4:pip 21.2.4 from /Library/Developer/CommandLineTools/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/site-packages/pip (python 3.9)" \
          "22.1.2:pip 22.1.2 from /x/site-packages/pip (python 3.10)" \
          "9.0.1:pip 9.0.1 from /x/site-packages/pip (python 3.6)"; do
  fresh; printf '%s\n' "${pv#*:}" > "$STUBS/ctl.pipver"
  run_add pip requests
  t_rc "old pip ${pv%%:*}" 3
  t_reason "old pip ${pv%%:*}" "the check needs pip 22.2 or newer; $PY has pip ${pv%%:*}"
  t_line "old pip ${pv%%:*}: upgrade hint" "$UPG_HINT"
  check "old pip ${pv%%:*}: no dry run" no "$(dry_ran python3)"
  check "old pip ${pv%%:*}: no install call" no "$(installed python3)"
  check "old pip ${pv%%:*}: pip never upgraded" no "$(grep -q -e '--upgrade' "$STUBS"/python3.argv.* 2>/dev/null && echo yes || echo no)"
done
for pv in "pip 22.2 from /x/site-packages/pip (python 3.10)" "pip 23.0.1 from /x/site-packages/pip (python 3.11)" "pip 100.0 from /x (python 3.13)"; do
  fresh; printf '%s\n' "$pv" > "$STUBS/ctl.pipver"
  run_add pip requests
  t_rc "new enough: $pv" 0
  t_no "new enough: $pv: no upgrade hint" "upgrade pip"
done
# The version line unreadable: the dry run's own error decides.
fresh; printf 'pip from somewhere\n' > "$STUBS/ctl.pipver"
echo 2 > "$STUBS/ctl.dry.rc"; rm -f "$STUBS/ctl.report"
printf '\nUsage:   \n  python -m pip install [options] <requirement specifier> ...\n\nno such option: --dry-run\n' > "$STUBS/ctl.dry.err"
run_add pip requests
t_rc "unread version, no such option: --dry-run" 3
t_reason "unread version, no such option: --dry-run" "the check needs pip 22.2 or newer; the pip of $PY has no --dry-run (exit 2)"
t_line "unread version, no such option: --dry-run: upgrade hint" "$UPG_HINT"
check "unread version, no such option: --dry-run: no install call" no "$(installed python3)"
fresh; printf 'pip from somewhere\n' > "$STUBS/ctl.pipver"
echo 2 > "$STUBS/ctl.dry.rc"; rm -f "$STUBS/ctl.report"
printf 'no such option: --report\n' > "$STUBS/ctl.dry.err"
run_add pip requests
t_reason "unread version, no such option: --report" "the check needs pip 22.2 or newer; the pip of $PY has no --report (exit 2)"
t_line "unread version, no such option: --report: upgrade hint" "$UPG_HINT"
# Return codes: exit 3 is a failure, not "nothing to check".
fresh; echo 3 > "$STUBS/ctl.dry.rc"; rm -f "$STUBS/ctl.report"
run_add pip requests
t_rc "pip exits 3" 3
t_reason "pip exits 3" "pip could not resolve the tree (exit 3)"
t_no "pip exits 3: not nothing-to-check" "nothing to check"
# Exit 0 and no report.
fresh; rm -f "$STUBS/ctl.report"
run_add pip requests
t_rc "no report" 3
t_reason "no report" "pip reported success but wrote no report; there is no tree to check"
check "no report: scanner not run" no "$(ran osv-scanner)"
# Exit 0 and a report that is noise.
fresh; printf 'garbage\001\002\377\376 not json\n' > "$SB/noise.bin"; echo "$SB/noise.bin" > "$STUBS/ctl.report"
run_add pip requests
t_rc "unreadable report" 3
t_reason "unreadable report" "pip's report could not be read"
check "unreadable report: scanner not run" no "$(ran osv-scanner)"
# A report without an install list is unreadable, not "nothing".
fresh; echo '{"version":"1","pip_version":"26.2.2"}' > "$SB/noinstall.json"; echo "$SB/noinstall.json" > "$STUBS/ctl.report"
run_add pip requests
t_rc "report without install list" 3
t_no "report without install list: not nothing-to-check" "nothing to check"
# A version that is not a string, and a name that is not a plain name.
fresh; echo '{"version":"1","install":[{"metadata":{"name":"requests","version":2},"is_direct":false}]}' > "$SB/numver.json"
echo "$SB/numver.json" > "$STUBS/ctl.report"
run_add pip requests
t_rc "version not a string" 3
t_reason "version not a string" "pip's report could not be read"
fresh; echo '{"version":"1","install":[{"metadata":{"name":"requests evil","version":"2.0"},"is_direct":false}]}' > "$SB/badname.json"
echo "$SB/badname.json" > "$STUBS/ctl.report"
run_add pip requests
t_rc "name not a plain name" 3
t_reason "name not a plain name" "pip's report could not be read"
check "name not a plain name: scanner not run" no "$(ran osv-scanner)"
# is_direct → internal reason.
fresh; echo "$HG_FIX/pip-report-direct.json" > "$STUBS/ctl.report"
run_add pip requests
t_rc "is_direct" 3
t_reason "is_direct" "internal: pip reported 'auditprobe-localpkg' as a direct URL or file install — its build code may already have run"
check "is_direct: scanner not run" no "$(ran osv-scanner)"
# Empty install list → nothing to check, no outcome line, and no install (B1):
# the install would resolve again, and a later release would be unchecked.
for fl in "" --force --allow-unchecked "--force --allow-unchecked"; do
  fresh; echo "$HG_FIX/pip-report-empty.json" > "$STUBS/ctl.report"
  # shellcheck disable=SC2086
  run_add pip $fl requests
  c="empty install list${fl:+ $fl}"
  t_rc "$c" 0
  t_line "$c: nothing to check" "nothing to check: everything named is already satisfied in /pfx/venv (pip) — nothing was installed"
  t_no "$c: no clean line" "checked and clean"
  check "$c: scanner not run" no "$(ran osv-scanner)"
  t_no "$c: no installing line" "→ installing"
  check "$c: no install" no "$(installed python3)"
done
# L3: every report entry must come from a wheel URL.
REQJ="$HG_FIX/pip-report-requests.json"
for c in 'sdist|.install[1].download_info.url = "https://files.pythonhosted.org/p/charset_normalizer-3.5.3.tar.gz"' \
         'no url|.install[1].download_info.url = null' \
         'no download_info|del(.install[1].download_info)' \
         'file url|.install[1].download_info.url = "file:///w/charset_normalizer-3.5.3-py3-none-any.whl"' \
         'whl then query|.install[1].download_info.url = "https://h.example/c-3.5.3-py3-none-any.whl?x=1"'; do
  fresh; jq "${c#*|}" "$REQJ" > "$SB/l3.json"; echo "$SB/l3.json" > "$STUBS/ctl.report"
  run_add pip requests
  t_rc "report: ${c%%|*}" 3
  t_reason "report: ${c%%|*}" "pip's report names a package that would not come from a prebuilt wheel (charset-normalizer); not covered"
  check "report: ${c%%|*}: scanner not run" no "$(ran osv-scanner)"
  check "report: ${c%%|*}: no install" no "$(installed python3)"
done
# M2: a package from another host → the note, host named once.
fresh
jq '.install[1].download_info.url = "https://pkgs.example.com:8443/simple/c/charset_normalizer-3.5.3-py3-none-any.whl"
    | .install[3].download_info.url = "https://user@PKGS.example.com/u/urllib3-2.8.0-py3-none-any.whl"' "$REQJ" > "$SB/host.json"
echo "$SB/host.json" > "$STUBS/ctl.report"
run_add pip requests
t_rc "another host" 0
t_line "another host: the note" "note: some packages come from pkgs.example.com; advisories are looked up by name on PyPI"
# L4: --user / --target / --prefix name the place pip chooses, also for nothing-to-check.
for f in --user "--target ./vendor" "--prefix=/p" "-t ./vendor"; do
  fresh
  # shellcheck disable=SC2086
  run_add pip --check-only requests $f
  fl="${f%% *}"; fl="${fl%%=*}"; [ "$fl" = -t ] && fl=--target
  t_line "where line for $f" "this is what the install would add or upgrade in the place pip chooses for $fl; already installed packages were not checked"
  t_no "where line for $f: no prefix" "/pfx/venv"
done
fresh; echo "$HG_FIX/pip-report-empty.json" > "$STUBS/ctl.report"
run_add pip requests --target ./vendor
t_line "nothing to check with --target" "nothing to check: everything named is already satisfied in the place pip chooses for --target (pip) — nothing was installed"
check "nothing to check with --target: no install" no "$(installed python3)"
# Every package of the report must come back from the scanner (B2): the
# right count with one name swapped is not enough.
fresh; printf '1 requests 2.34.2\n1 charset-normalizer 3.5.3\n1 idna 3.20\n1 urllib3 2.8.0\n1 not-certifi 2026.11.20\n' > "$OSV_SPEC"
run_add pip requests
t_rc "scanner missed certifi, count still 5" 3
t_out "… the missing name" "did not see 'certifi'"
check "… no install" no "$(installed python3)"
fresh; printf '1 requests 2.34.2\n1 charset_normalizer 3.5.3\n1 IDNA 3.20\n1 urllib3 2.8.0\n1 certifi 2026.11.20\n' > "$OSV_SPEC"
run_add pip requests
t_rc "scanner spells names differently (PEP 503 fold)" 0
# The time limit.
fresh; echo 40 > "$STUBS/ctl.sleep"; export HIVEGUARD_ADD_TIMEOUT=10
run_add pip requests
t_rc "time limit" 3
t_reason "time limit" "resolving took longer than 10s"
check "time limit: the dry run was the call stopped" yes "$([ -f "$STUBS/ctl.pid" ] && echo yes || echo no)"
check "time limit: the dry run did not run to its end" no "$([ -f "$STUBS/ctl.slept" ] && echo yes || echo no)"
check "time limit: the stub is gone" no "$(kill -0 "$(cat "$STUBS/ctl.pid" 2>/dev/null || echo 999999)" 2>/dev/null && echo yes || echo no)"
unset HIVEGUARD_ADD_TIMEOUT

fi

# ===================================================================================
# 6. Names and state (rules 2, 3): a static check of the resolver's text
# ===================================================================================
if want 6; then
code="$SB/res.code"
grep -v -E '^[[:space:]]*#' "$RES" > "$code"
bad_fns="$(sed -n -E 's/^[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*\(\)[[:space:]]*\{.*/\1/p' "$code" \
  | grep -v -E '^(hg_plan_pip|hg_resolve_pip|_hgr_pip_[A-Za-z0-9_]+)$')"
check "only hg_plan_pip, hg_resolve_pip and _hgr_pip_* are defined" "" "$bad_fns"
check "hg_plan_pip and hg_resolve_pip are defined" 2 \
  "$(grep -c -E '^(hg_plan_pip|hg_resolve_pip)\(\) \{' "$code")"
bad_cmds="$(grep -n -E '(^[[:space:]]*|[;&|][[:space:]]*|(^|[[:space:]])(then|do|else)[[:space:]]+|\{[[:space:]]+)(export|declare[[:space:]]+-[a-z]*x|exit|hg_exit|trap|umask|shopt|eval|exec|set[[:space:]]+[-+]|unset|pushd|ulimit)([[:space:]]|;|$)' "$code" \
  | grep -v -E '_hgr_pip_in\(\) \{ cd "\$1" \|\| return 97; shift; exec "\$@"; \}')"
check "no export, exit, trap, umask, shopt, eval, set, unset, exec outside _hgr_pip_in" "" "$bad_cmds"
bad_cd="$(grep -n -E '(^|[;&|({[:space:]])cd[[:space:]]' "$code" | grep -v '_hgr_pip_in() {')"
check "no cd outside _hgr_pip_in" "" "$bad_cd"
bad_asg="$(grep -n -E '(^|[[:space:];&|(])(PATH|IFS|HOME|TMPDIR|TMP|MGR|USER_ARGS|LANG|LC_[A-Z]+|_HG_[A-Za-z0-9_]*|_HGP_[A-Za-z0-9_]*|HG_[A-Za-z0-9_]*|GATE_[A-Za-z0-9_]*|PROJ_[A-Za-z0-9_]*|_V_[A-Za-z0-9_]*)(\[[^]]*\])?\+?=' "$code" \
  | grep -v -E '\$\(PATH="\$HG_USER_PATH"; type -P python3?\)' \
  | grep -v -E 'IFS=[^ ]* read ')"
check "no assignment to PATH, IFS, TMP, MGR, USER_ARGS, _HG_*, HG_*, GATE_*, PROJ_*" "" "$bad_asg"
check "no unquoted or starred USER_ARGS" "" \
  "$(grep -n -E '\$\{USER_ARGS\[\*\]\}|[^"]\$\{USER_ARGS\[@\]\}|\$USER_ARGS' "$code" | grep -v -E '"\$\{USER_ARGS\[@\]\}"')"
check "no return \"\$rc\"" "" "$(grep -n -E 'return "?\$rc' "$code")"

fi

# ===================================================================================
# 7. Design 16.2 (b): the check and the install run from an empty folder
# ===================================================================================
if want 7; then
# argv of a call as one word per line, from the first word after `install`
# up to (not including) --only-binary=:all:.
user_part() {  # argv-file
  awk 'f && $0 == "--only-binary=:all:" { exit } f { print } $0 == "install" { f = 1 }' "$1"
}
dry_file() {  # stub — the argv file of the dry run
  grep -l -x -e '--dry-run' "$STUBS/$1".argv.* 2>/dev/null | head -n 1
}
run_folder() { cat "$STUBS/ctl.tmpdir" 2>/dev/null; }

# The owner's case: Python 3.9, a project folder with app.py and json.py.
P39="$SB/p39"; rm -rf "$P39"; mkdir -p "$P39"
printf 'print(1)\n' > "$P39/app.py"; printf 'raise SystemExit(9)\n' > "$P39/json.py"
snapshot_tree "$P39" "$SB/p39.listing"
fresh; echo "3 9" > "$STUBS/ctl.pyver"
in_dir "$P39" pip requests
T="$(run_folder)"
t_rc "Python 3.9 + app.py and json.py: checked" 0
t_out "… clean outcome" "✓ checked and clean"
t_no "… no folder stop" "puts this folder first on its module path"
check "… every Python call (version, pip, prefix, config, dry run, install) ran in the empty folder" \
  "6 $T/pip-cwd" "$(wc -l < "$STUBS/ctl.cwds" | tr -d ' ') $(sort -u "$STUBS/ctl.cwds")"
check "… the empty folder is inside the run folder" yes "$(has "$T" hiveguard-add.)"
check "… -X utf8 on every pip call, no -P below 3.11" "4 0 4" "$(pip_calls python3)"
t_line "… install line" "→ installing: $PY -X utf8 -m pip install requests --only-binary=:all: $PINS"
t_line "… the note, once" "$NOTE_EMPTY"
check "… the note is printed once" 1 "$(printf '%s\n' "$ADD_OUT" | grep -c -x -F -e "$NOTE_EMPTY")"
check "… the install ran in the same folder" "$T/pip-cwd" "$(cat "$STUBS/python3.cwd")"
check "… nothing left after the run" no "$([ -e "$T" ] && echo yes || echo no)"
assert_tree_unchanged "$P39" "$SB/p39.listing"
# --check-only: the same, no install, nothing left.
fresh; echo "3 9" > "$STUBS/ctl.pyver"
in_dir "$P39" pip --check-only requests
T="$(run_folder)"
t_rc "Python 3.9 + json.py, --check-only" 0
check "… no install" no "$(installed python3)"
check "… nothing left after the run" no "$([ -e "$T" ] && echo yes || echo no)"
# Unchecked after the resolution stopped (the dry run fails): the install
# still runs from the empty folder with the rewritten words.
fresh; echo "3 9" > "$STUBS/ctl.pyver"; echo 1 > "$STUBS/ctl.dry.rc"; rm -f "$STUBS/ctl.report"
in_dir "$P39" pip --allow-unchecked requests
T="$(run_folder)"
t_rc "Python 3.9 + json.py, dry run fails, --allow-unchecked" 0
check "… the unchecked install ran in the empty folder" "$T/pip-cwd" "$(cat "$STUBS/python3.cwd")"
check "… with the user's words, no pins" "-X utf8 -m pip install requests " "$(last_argv python3)"
t_line "… the note before the unchecked install" "$NOTE_EMPTY"
check "… nothing left after the run" no "$([ -e "$T" ] && echo yes || echo no)"
rm -rf "$P39"

# Relative paths in the arguments are made absolute against the user's
# folder, in every form; the check and the install get the same words.
R="$SB/relproj"; rm -rf "$R"; mkdir -p "$R/sub" "$R/inner/~"
printf 'requests\n-r sub/n.txt\n' > "$R/r.txt"
printf 'idna\n' > "$R/sub/n.txt"
printf 'idna<4\n' > "$R/c.txt"
printf 'certifi\n' > "$R/sp ace.txt"
printf 'urllib3\n' > "$R/inner/-dash.txt"
printf 'requests\n' > "$R/inner/~/q.txt"
snapshot_tree "$R" "$SB/relproj.listing"
rel_case() {  # label folder expected-user-words (one per line) args…
  local label="$1" dir="$2" want="$3" df
  shift 3
  fresh
  in_dir "$dir" pip "$@"
  df="$(dry_file python3)"
  t_rc "[relative] $label" 0
  check "[relative] $label: the check's words" "$want" "$(user_part "$df")"
  check "[relative] $label: the install's words are the check's" "$want" "$(user_part "$STUBS/python3.argv")"
  check "[relative] $label: the install ran in the check's folder" "$(run_folder)/pip-cwd" "$(cat "$STUBS/python3.cwd")"
}
rel_case "-r, -c, -t, --requirement=, glued -r with a space" "$R" \
  "$(printf '%s\n' -r "$R/r.txt" -c "$R/c.txt" -t "$R/vendor" "--requirement=$R/sub/n.txt" "-r$R/sp ace.txt" requests)" \
  -r r.txt -c c.txt -t vendor --requirement=sub/n.txt '-rsp ace.txt' requests
t_line "[relative] the install line shows the rewritten words" \
  "→ installing: $PY -P -X utf8 -m pip install -r $R/r.txt -c $R/c.txt -t $R/vendor --requirement=$R/sub/n.txt -r$R/sp ace.txt requests --only-binary=:all: $PINS"
t_out "[relative] the label keeps the words as typed" "checking -r r.txt, --requirement=sub/n.txt, -rsp ace.txt, requests (pip)"
rel_case "../, --prefix, --target=, --constraint=, ./" "$R/inner" \
  "$(printf '%s\n' -r "$R/inner/../r.txt" --prefix "$R/inner/../pfx" "--target=$R/inner/./t" "--constraint=$R/inner/../c.txt")" \
  -r ../r.txt --prefix ../pfx --target=./t --constraint=../c.txt
rel_case "a leading ~ that the shell left: pip reads it as a folder named ~" "$R/inner" \
  "$(printf '%s\n' "-r$R/inner/~/q.txt" "--target=$R/inner/~/t" "--prefix=$R/inner/~x")" \
  '-r~/q.txt' '--target=~/t' '--prefix=~x'
rel_case "a value that looks like an option" "$R/inner" \
  "$(printf '%s\n' -r "$R/inner/-dash.txt" --target "$R/inner/--user")" \
  -r -dash.txt --target --user
rel_case "absolute paths and values that are not paths stay as typed" "$R" \
  "$(printf '%s\n' -r "$R/r.txt" --target /abs/t "--prefix=/abs/p" -i https://host.example/simple --upgrade-strategy eager --trusted-host=h.example -U requests)" \
  -r "$R/r.txt" --target /abs/t --prefix=/abs/p -i https://host.example/simple --upgrade-strategy eager --trusted-host=h.example -U requests
assert_tree_unchanged "$R" "$SB/relproj.listing"

# The interpreter named by a relative path is made absolute first.
fresh
mkdir -p "$SB/venv/bin"; py_body | stub_script venvpy; mv "$STUBS/venvpy" "$SB/venv/bin/python"
export VIRTUAL_ENV=venv
in_dir "$SB" pip requests
t_rc "relative VIRTUAL_ENV" 0
t_line "… the install names the absolute python" "→ installing: $SB/venv/bin/python -P -X utf8 -m pip install requests --only-binary=:all: $PINS"
check "… its python ran in the empty folder" "pip-cwd" "$(sort -u "$STUBS/ctl.cwds" | sed 's|.*/||')"
unset VIRTUAL_ENV
fresh
mkdir -p "$SB/userbin"; py_body | stub_script userpy; mv "$STUBS/userpy" "$SB/userbin/python3"
( cd "$SB" && run_add_path "userbin:$SB/sysbin" pip requests; printf '%s' "$ADD_OUT" > "$SB/in.out"; echo "$ADD_RC" > "$SB/in.rc" )
ADD_OUT="$(cat "$SB/in.out")"; ADD_RC="$(cat "$SB/in.rc")"
t_rc "python3 from a relative PATH entry" 0
t_line "… the install names the absolute python" "→ installing: $SB/userbin/python3 -P -X utf8 -m pip install requests --only-binary=:all: $PINS"

# pip settings that are paths pip reads against its current folder: an
# absolute value passes, a relative one stops (never rewritten).
for c in "PIP_TARGET|vendor|target" "PIP_PREFIX|../p|prefix" "PIP_CACHE_DIR|cache|cache-dir" \
         "PIP_CERT|./ca.pem|cert" "PIP_CLIENT_CERT|c.pem|client-cert" "PIP_CONFIG_FILE|pip.conf|config-file" \
         "PIP_TARGET|~/t|target" "PIP_CONFIG_FILE|~/pip.conf|config-file"; do
  IFS='|' read -r var val key <<< "$c"
  env_refused "$var=$val" "$var" "$val" \
    "your pip configuration sets '$key' (environment variable $var) to '$val', which is not an absolute path; $RELTAIL"
  t_line "[env] $var=$val: hint" "  give it as an absolute path"
done
for c in "PIP_TARGET|/abs/t" "PIP_CACHE_DIR|~/.cache/pip" "PIP_CACHE_DIR|~" "PIP_CERT|/etc/ca.pem" "PIP_CONFIG_FILE|/etc/pip.conf"; do
  IFS='|' read -r var val <<< "$c"
  fresh; export "$var=$val"
  run_add pip --check-only requests
  t_rc "[env] $var=$val passes" 0
  unset "$var"
done
cfg_refused "target relative (file)" "global.target='vendor'" \
  "your pip configuration sets 'target' (global section of a pip configuration file) to 'vendor', which is not an absolute path; $RELTAIL"
cfg_refused "cache-dir relative (file)" "install.cache-dir='c'" \
  "your pip configuration sets 'cache-dir' (install section of a pip configuration file) to 'c', which is not an absolute path; $RELTAIL"
fresh; printf '%s\n' "global.cache-dir='~/.cache/pip'" "install.prefix='/opt/p'" > "$STUBS/ctl.config"
run_add pip --check-only requests
t_rc "[config] cache-dir ~/… and an absolute prefix pass" 0

# Python's own folder variables: a relative part stops the check before any
# Python call, and leaves no install command.
py_env_refused() {  # label VAR value shown
  fresh; export "$2=$3"
  run_add pip --allow-unchecked requests
  t_rc "[python env] $1" 3
  t_reason "[python env] $1" "$2 holds a relative path ('$4'); $RELTAIL"
  t_line "[python env] $1: hint" "  make it absolute, or unset it for this command"
  check "[python env] $1: no Python started" no "$(ran python3)"
  t_out "[python env] $1: no install command" "--allow-unchecked does not apply"
  unset "$2"
}
py_env_refused "PYTHONPATH=src" PYTHONPATH src src
py_env_refused "PYTHONPATH=/a:lib" PYTHONPATH /a:lib lib
py_env_refused "PYTHONPATH=." PYTHONPATH . .
py_env_refused "PYTHONPATH=/a::/b" PYTHONPATH /a::/b "(an empty entry)"
py_env_refused "PYTHONPATH=/a:" PYTHONPATH /a: "(an empty entry)"
py_env_refused "PYTHONPATH=:/a" PYTHONPATH :/a "(an empty entry)"
py_env_refused "PYTHONPATH=~/lib" PYTHONPATH '~/lib' '~/lib'
py_env_refused "PYTHONHOME=py" PYTHONHOME py py
py_env_refused "PYTHONUSERBASE=ub" PYTHONUSERBASE ub ub
py_env_refused "PYTHONPYCACHEPREFIX=pc" PYTHONPYCACHEPREFIX pc pc
for c in "PYTHONPATH|/abs/a:/abs/b" "PYTHONPATH|" "PYTHONHOME|/usr" "PYTHONUSERBASE|/u"; do
  IFS='|' read -r var val <<< "$c"
  fresh; export "$var=$val"
  run_add pip --check-only requests
  t_rc "[python env] $var='$val' passes" 0
  unset "$var"
done

# The install step refuses a folder it was not given by the check: driven on
# safe-add's own helper.
cwd_probe() {  # case — prints the helper's answer and what is left
  ( set +e
    t="$SB/cwdprobe"; rm -rf "$t"; mkdir -p "$t/pip-cwd" "$t/pip"; : > "$t/pip/report.json"; : > "$t/.npmrc"
    eval "$(sed -n '/^_hg_install_cwd() {/,/^}/p' "$SB/bin/safe-add")"
    TMP="$t"; _HG_RUN_TMP="$t"; INSTALL_CWD="$t/pip-cwd"
    case "$1" in
      ok) ;;
      notempty) : > "$t/pip-cwd/json.py" ;;
      outside) INSTALL_CWD="$SB/work" ;;
      nested) mkdir -p "$t/pip-cwd/x"; INSTALL_CWD="$t/pip-cwd/x" ;;
      dotdot) INSTALL_CWD="$t/.." ;;
      link) rmdir "$t/pip-cwd"; ln -s "$SB/work" "$t/pip-cwd" ;;
      othertmp) _HG_RUN_TMP="$SB/elsewhere" ;;
    esac
    if _hg_install_cwd; then r=0; else r=1; fi
    echo "$r $(ls -A "$t" | tr '\n' ' ')" )
}
check "install folder: ok → the rest of the run folder removed" "0 pip-cwd " "$(cwd_probe ok)"
check "install folder: not empty → refused" 1 "$(cwd_probe notempty | cut -d' ' -f1)"
check "install folder: outside the run folder → refused, nothing removed" "1 .npmrc pip pip-cwd " "$(cwd_probe outside)"
check "install folder: nested → refused" 1 "$(cwd_probe nested | cut -d' ' -f1)"
check "install folder: .. → refused" 1 "$(cwd_probe dotdot | cut -d' ' -f1)"
check "install folder: a symlink → refused" 1 "$(cwd_probe link | cut -d' ' -f1)"
check "install folder: not the run's temp folder → refused" 1 "$(cwd_probe othertmp | cut -d' ' -f1)"
rm -rf "$SB/cwdprobe"

fi

# ===================================================================================
# 8. Design 16.6 (c): the checked versions against hiveguard's list
# ===================================================================================
# The shell guard wraps the name pip and never sees `python -m pip`; hiveguard
# reads its list of compromised packages itself ($HIVEGUARD_COMPROMISED,
# default ~/.hiveguard/compromised; *.json with .entries[] {ecosystem,
# package, versions[]}). A fixture list in the sandbox only.
if want 8; then
CAT="$SB/cat"
NOTE_CAT="note: hiveguard's shell guard does not see this install (pip runs by the interpreter's full path); hiveguard compared the checked versions with its list of compromised packages instead"
NOTE_NOCAT="note: hiveguard's shell guard does not see this install (pip runs by the interpreter's full path), and its list of compromised packages was not consulted"
SRC1="1 own file, the Datadog dataset not downloaded"
NOTE_TAIL="; this install is checked by hiveguard only"
L_GMAL1="✖ findings: on hiveguard's list of compromised packages: 1 — install stopped. Override deliberately with --force"
hit_line() { printf "  ✖ %s is on hiveguard's list of compromised packages (%s)" "$1" "$2"; }
fresh_cat() { fresh; rm -rf "$CAT"; mkdir -p "$CAT"; export HIVEGUARD_COMPROMISED="$CAT"; }
entry() {  # ecosystem package version… → one entry (JSON)
  local e="$1" p="$2"; shift 2
  jq -cn --arg e "$e" --arg p "$p" '{ecosystem: $e, package: $p, versions: $ARGS.positional}' --args "$@"
}
cat_file() {  # file entry… → $CAT/<file>, the catalogue's form
  local f="$1"; shift
  jq -n '{schema_version: 1, _comment: "fixture", entries: $ARGS.positional | map(fromjson)}' --args "$@" > "$CAT/$f"
}
gmal_installed() { installed python3; }

# A hit on the package named.
fresh_cat
cat_file a.json "$(entry npm left-pad 1.3.0)" "$(entry pypi requests 2.34.2)"
run_add pip requests
t_rc "[catalogue] the package named is listed" 1
t_line "… the hit line: package@version and the file" "$(hit_line requests@2.34.2 "$CAT/a.json")"
t_line "… the outcome line" "$L_GMAL1"
t_line "… the note says the catalogue was compared (1 entry for Python)" "$NOTE_CAT (1 entry for Python in $CAT: $SRC1)"
t_no "… the old note is gone" "was not consulted"
t_no "… no clean line" "checked and clean"
check "… nothing installed" no "$(gmal_installed)"
check "… the scan still ran" 1 "$(stub_calls osv-scanner)"

# A hit on a package the tree brings (transitive); entries counted over files.
fresh_cat
cat_file a.json "$(entry pypi idna 3.19)"
cat_file b.json "$(entry pypi urllib3 2.7.0 2.8.0)"
run_add pip requests
t_rc "[catalogue] a transitive package is listed" 1
t_line "… the hit line names it and its file" "$(hit_line urllib3@2.8.0 "$CAT/b.json")"
t_line "… 2 entries for Python" "$NOTE_CAT (2 entries for Python in $CAT: 2 own files, the Datadog dataset not downloaded)"
check "… nothing installed" no "$(gmal_installed)"

# Name spellings: PyPI's normal form on both sides (lowercase, runs of -_. as one -).
for spell in Charset_Normalizer charset.normalizer CHARSET-_.normalizer charset__Normalizer; do
  fresh_cat
  cat_file a.json "$(entry pypi "$spell" 3.5.3)"
  run_add pip requests
  t_rc "[catalogue] spelling '$spell' matches charset-normalizer" 1
  t_line "… the hit line uses the tree's name" "$(hit_line charset-normalizer@3.5.3 "$CAT/a.json")"
done
# … and on the tree's side.
fresh_cat
jq '.install[1].metadata.name = "Charset.Normalizer"' "$HG_FIX/pip-report-requests.json" > "$SB/report-spell.json"
printf '%s\n' "$SB/report-spell.json" > "$STUBS/ctl.report"
cat_file a.json "$(entry pypi charset-normalizer 3.5.3)"
run_add pip requests
t_rc "[catalogue] the tree spells Charset.Normalizer, the catalogue charset-normalizer" 1
t_line "… the hit line" "$(hit_line Charset.Normalizer@3.5.3 "$CAT/a.json")"
# Part of a name is not the name.
fresh_cat
cat_file a.json "$(entry pypi charset 3.5.3)" "$(entry pypi normalizer 3.5.3)" "$(entry pypi requests-x 2.34.2)"
run_add pip requests
t_rc "[catalogue] a part of a name is no hit" 0

# A listed name with other versions only: no hit.
fresh_cat
cat_file a.json "$(entry pypi requests 2.34.1 2.34.20 2.34)"
run_add pip requests
t_rc "[catalogue] version not listed" 0
t_no "… no hit line" "is on hiveguard's list"
t_line "… the compared note" "$NOTE_CAT (1 entry for Python in $CAT: $SRC1)"
check "… installed" yes "$(gmal_installed)"
t_out "… clean" "✓ checked and clean"

# The same name and version in another ecosystem: no hit.
fresh_cat
cat_file a.json "$(entry npm requests 2.34.2)" "$(entry rubygems idna 3.20)" "$(entry go certifi 2026.11.20)"
run_add pip requests
t_rc "[catalogue] same name in other ecosystems" 0
t_line "… no pypi entries: not consulted, never \"compared\" with zero" "$NOTE_NOCAT (hiveguard's list has no entries for pypi)$NOTE_TAIL"
check "… installed" yes "$(gmal_installed)"

# The same pair in two files: one hit, the first file.
fresh_cat
cat_file a.json "$(entry pypi idna 3.20)"
cat_file b.json "$(entry pypi idna 3.20)"
run_add pip requests
t_rc "[catalogue] the same pair in two files" 1
t_line "… counted once" "$L_GMAL1"
t_line "… named with the first file" "$(hit_line idna@3.20 "$CAT/a.json")"

# The list folder is absent: the run goes on, the note says why.
fresh_cat; export HIVEGUARD_COMPROMISED="$SB/nope"
run_add pip requests
t_rc "[catalogue] folder absent" 0
t_line "… the note says it was not consulted, and why" "$NOTE_NOCAT (there is no list folder at $SB/nope yet: run \`hiveguard list update\`, or put your own files there)$NOTE_TAIL"
t_no "… no compared note" "compared the checked versions"
check "… installed" yes "$(gmal_installed)"

# Default place, when HIVEGUARD_COMPROMISED is unset.
fresh_cat; unset HIVEGUARD_COMPROMISED
mkdir -p "$HOME/.hiveguard/compromised"
jq -n --argjson e "$(entry pypi certifi 2026.11.20)" '{entries: [$e]}' > "$HOME/.hiveguard/compromised/x.json"
run_add pip requests
t_rc "[catalogue] HIVEGUARD_COMPROMISED unset: ~/.hiveguard/compromised" 1
t_line "… the hit line" "$(hit_line certifi@2026.11.20 "$HOME/.hiveguard/compromised/x.json")"
t_line "… the Datadog dataset is named as not downloaded" "note: the Datadog dataset for pypi has not been downloaded yet: run \`hiveguard list update\`"
# An empty HIVEGUARD_COMPROMISED reads as unset, as in the guard.
fresh_cat; export HIVEGUARD_COMPROMISED=""
run_add pip requests
t_rc "[catalogue] HIVEGUARD_COMPROMISED empty: the default place" 1
# BB_CATALOG is no longer read: said once, the list is used.
fresh_cat; unset HIVEGUARD_COMPROMISED; export BB_CATALOG="$CAT"
cat_file a.json "$(entry pypi requests 2.34.2)"
run_add pip requests
t_rc "[catalogue] BB_CATALOG set: not read (the default place still hits)" 1
t_line "… said once" "note: BB_CATALOG is set but no longer read; hiveguard's list of compromised packages is in $HOME/.hiveguard/compromised (HIVEGUARD_COMPROMISED moves it)"
t_no "… its folder is not read" "requests@2.34.2 is on"
unset BB_CATALOG
rm -rf "$HOME/.hiveguard/compromised"

# A file that is not valid JSON: said, not skipped; the catalogue does not count
# as consulted; the run goes on.
fresh_cat
cat_file a.json "$(entry pypi requests 2.0.0)"
printf '{"entries": [\n' > "$CAT/broken.json"
run_add pip requests
t_rc "[catalogue] a broken file, no hit elsewhere" 0
t_line "… the note names the file" "$NOTE_NOCAT ($CAT/broken.json could not be read: not valid JSON, or not in the list's form)$NOTE_TAIL"
t_no "… no compared note" "compared the checked versions"
check "… installed" yes "$(gmal_installed)"
# A hit in a readable file still stops the run.
fresh_cat
cat_file a.json "$(entry pypi requests 2.34.2)"
printf 'not json\n' > "$CAT/b.json"
run_add pip requests
t_rc "[catalogue] a broken file and a hit in another" 1
t_line "… the hit line" "$(hit_line requests@2.34.2 "$CAT/a.json")"
t_line "… the note names the broken file" "$NOTE_NOCAT ($CAT/b.json could not be read: not valid JSON, or not in the list's form)$NOTE_TAIL"
# A Python entry not in the catalogue's form.
fresh_cat
printf '{"entries":[{"ecosystem":"pypi","package":5,"versions":["1"]}]}\n' > "$CAT/a.json"
run_add pip requests
t_rc "[catalogue] a Python entry of the wrong form" 0
t_out "… the note names the file" "$CAT/a.json could not be read"
fresh_cat
printf '{"entries":{"ecosystem":"pypi"}}\n' > "$CAT/a.json"
run_add pip requests
t_out "[catalogue] entries not a list → the file could not be read" "$CAT/a.json could not be read"
# An unreadable file and an unreadable folder.
fresh_cat
cat_file a.json "$(entry pypi requests 2.34.2)"; chmod 000 "$CAT/a.json"
run_add pip requests
t_out "[catalogue] an unreadable file → could not be read" "$CAT/a.json could not be read"
chmod 644 "$CAT/a.json"
fresh_cat; chmod 000 "$CAT"
run_add pip requests
t_rc "[catalogue] an unreadable folder" 0
t_line "… the note" "$NOTE_NOCAT (the list folder $CAT could not be read)$NOTE_TAIL"
chmod 755 "$CAT"
# A folder without catalogue files (the catalogue's README is not one).
fresh_cat; printf '# readme\n' > "$CAT/README.md"
run_add pip requests
t_rc "[catalogue] no *.json in the folder" 0
t_line "… the note" "$NOTE_NOCAT (the list in $CAT is empty: run \`hiveguard list update\`, or put your own files there)$NOTE_TAIL"

# --check-only and --force follow the rule for malicious findings.
fresh_cat
cat_file a.json "$(entry pypi idna 3.20)"
run_add --check-only pip requests
t_rc "[catalogue] hit under --check-only" 1
t_line "… the hit line" "$(hit_line idna@3.20 "$CAT/a.json")"
t_line "… check-only line" "--check-only: skipping install"
check "… nothing installed" no "$(gmal_installed)"
fresh_cat
cat_file a.json "$(entry pypi idna 3.20)"
run_add --force pip requests
t_rc "[catalogue] hit under --force: installed" 0
t_line "… the force line" "--force: installing despite the findings above"
t_line "… the pinned install" "→ installing: $PY -P -X utf8 -m pip install requests --only-binary=:all: $PINS"
check "… installed" yes "$(gmal_installed)"

# The unchecked path (a refused argument, --allow-unchecked) compares nothing:
# its note is unchanged.
fresh_cat
cat_file a.json "$(entry pypi requests 2.34.2)"
run_add --allow-unchecked pip ./local
t_line "[catalogue] unchecked install: the old note" "note: hiveguard's shell guard does not see this install (pip runs by the interpreter's full path); an unchecked install is checked by nothing"
t_no "… no compared note" "compared the checked versions"

# A catalogue version "*" (schema 0.2.0: any version) hits every version of
# the name (fix of 2026-12-04: it used to be compared as the version "*").
fresh_cat
cat_file a.json "$(entry pypi Charset_Normalizer '*')"
run_add pip requests
t_rc "[catalogue] version \"*\" hits any version" 1
t_line "… the hit line" "$(hit_line charset-normalizer@3.5.3 "$CAT/a.json")"
t_line "… 1 entry for Python" "$NOTE_CAT (1 entry for Python in $CAT: $SRC1)"
check "… nothing installed" no "$(gmal_installed)"
# "*" of another name: no hit.
fresh_cat
cat_file a.json "$(entry pypi charset '*')"
run_add pip requests
t_rc "[catalogue] \"*\" of another name: no hit" 0
unset HIVEGUARD_COMPROMISED
fi

add_done
