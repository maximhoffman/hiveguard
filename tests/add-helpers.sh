# add-helpers.sh — shared helpers for the `hiveguard add` tests (plan §2.4).
# Sourced by tests/add-*.test.sh; not a test itself (run.sh only runs
# *.test.sh). bash 3.2, safe under `set -u`.
#
# What a test gets:
#   add_sandbox                 temp dir $SB with a copy of bin/ (the shell
#                               guard as shipped), HOME=$SB/home (so the list of
#                               compromised packages is $SB/home/.hiveguard/
#                               compromised, absent until a test writes it),
#                               HIVEGUARD_TOOL_PATH=$STUBS, cleanup trap.
#                               HG_TEST_PATH = "$STUBS:$SB/sysbin": stubs plus
#                               links to the system tools a run needs (jq from
#                               the real PATH) and nothing else, so no real
#                               scanner or manager can be reached.
#                               HG_TEST_PATH_NOJQ: the same without jq.
#   stub_tool <name> <exit> [<stdout-file>] [<stderr-file>]
#   stub_script <name>          body from stdin (sh); $HG_STUB_CALL = call number
#   stub_osv <exit> <spec-file> [<stderr-file>]
#   stub_osv_seq <exit> <spec> <stderr|""> <exit> <spec> <stderr|"">
#                               first call served by the first triple, every
#                               later call by the second
#   run_add <args…>             runs the sandbox safe-add → ADD_RC, ADD_OUT, ADD_ERR
#   check <label> <expected> <actual>   or   check <label> '<shell condition>'
#   assert_not_run <stub>
#   snapshot_tree <dir> <listing-file>; assert_tree_unchanged <dir> <listing-file>
#   stub_calls <name>           how many times the stub ran
#   add_done                    prints the summary line, returns the status
#
# Every stub records, per call: argv one argument per line to
# $STUBS/<name>.argv (and .argv.<n>), cwd to <name>.cwd, environment to
# <name>.env, and appends the call number to <name>.calls.
#
# stub_osv spec, one package per line (blank lines and # comments ignored):
#   <index of -L, 1-based, or an absolute path> <name> <version> [<advisory id> <cvss>]…
# A spec file whose first character is `{` is a JSON fixture instead: it is
# printed with every string "@LOCK@" replaced by the first -L path and
# "@LOCK2@" by the second. Without a stderr file the stub prints the three
# progress lines the real scanner prints (probe V5a).

HG_REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HG_FIX="$HG_REPO/tests/fixtures/add-tree"
FAILED=0
OK_COUNT=0
_ADD_REAL_PATH="$PATH"
_ADD_JQ="$(type -P jq 2>/dev/null || true)"
_ADD_TOOLS="jq shasum cat sleep rm mkdir mktemp sed grep head tail tr cut basename dirname awk wc sort uniq env pkill pgrep ps chmod cp mv ln ls find touch date readlink od cmp diff sh bash"
# The folders safe-add appends to PATH after the caller's (bin/safe-add, the
# `export PATH=` line); no_real looks there. add_seal_fallback replaces them in
# the sandbox copy and here.
_ADD_FALLBACK="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

check() {  # label expected actual  |  label 'condition'
  local label="$1"
  if [ "$#" -ge 3 ]; then
    if [ "$2" = "$3" ]; then
      printf 'ok   %s\n' "$label"; OK_COUNT=$((OK_COUNT + 1))
    else
      printf 'FAIL %s (expected: %s | got: %s)\n' "$label" "$2" "$3"; FAILED=1
    fi
  else
    if eval "$2"; then
      printf 'ok   %s\n' "$label"; OK_COUNT=$((OK_COUNT + 1))
    else
      printf 'FAIL %s (condition false: %s)\n' "$label" "$2"; FAILED=1
    fi
  fi
}

add_done() {
  printf '%s ok, failed=%s\n' "$OK_COUNT" "$FAILED"
  return "$FAILED"
}

_add_sq() {  # single-quote a string for sh
  printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

# sb_is_ours <path> — 0 only for the sandbox made by add_sandbox (or a path
# inside it): a physical path under the temp folder, named hg-add-test.*.
# Everything that deletes in a test goes through this check first.
sb_is_ours() {
  [ -n "${1:-}" ] && [ -n "${_ADD_SB_ROOT:-}" ] && [ -n "${SB:-}" ] || return 1
  case "$1" in *'/../'*|*'/..'|*'/./'*) return 1 ;; esac
  case "$SB" in "$_ADD_SB_ROOT"/hg-add-test.?*) ;; *) return 1 ;; esac
  case "$SB" in */*/*) ;; *) return 1 ;; esac
  [ "$1" = "$SB" ] && return 0
  case "$1" in "$SB"/?*) return 0 ;; esac
  return 1
}
# sb_rm <path…> — rm -rf, refused (and the test stopped) outside the sandbox
sb_rm() {
  local p
  for p in "$@"; do
    sb_is_ours "$p" || { echo "sb_rm: refusing to delete '$p' (not inside the test sandbox)" >&2; exit 1; }
    rm -rf "$p"
  done
}

_add_cleanup() {
  sb_is_ours "${SB:-}" && [ -d "$SB" ] && [ "$(cd "$SB" 2>/dev/null && pwd -P)" = "$SB" ] && rm -rf "$SB"
}

add_sandbox() {
  local t p root
  # Fail hard rather than fall back to the current folder: a failed mktemp
  # inside `cd "$(mktemp …)"` is `cd ""`, which stays where it is, and the
  # cleanup would then delete the current folder.
  root="${TMPDIR:-/tmp}"
  [ -d "$root" ] || { echo "add_sandbox: the temp folder '$root' does not exist" >&2; exit 1; }
  root="$(cd "$root" && pwd -P)" && [ -n "$root" ] && [ "$root" != / ] \
    || { echo "add_sandbox: cannot resolve the temp folder" >&2; exit 1; }
  t="$(mktemp -d "$root/hg-add-test.XXXXXX")" && [ -n "$t" ] && [ -d "$t" ] \
    || { echo "add_sandbox: mktemp failed" >&2; exit 1; }
  SB="$(cd "$t" && pwd -P)" && [ -n "$SB" ] || { echo "add_sandbox: cannot enter '$t'" >&2; exit 1; }
  _ADD_SB_ROOT="$root"
  sb_is_ours "$SB" || { echo "add_sandbox: '$SB' is not under '$root'; refusing" >&2; exit 1; }
  trap '_add_cleanup' EXIT
  mkdir -p "$SB/home/.hiveguard" "$SB/stubs" "$SB/sysbin" "$SB/sysbin-nojq" "$SB/work"
  cp -R "$HG_REPO/bin" "$SB/bin"
  STUBS="$SB/stubs"
  export HOME="$SB/home"
  export HIVEGUARD_TOOL_PATH="$STUBS"
  export HIVEGUARD_ADD_RETRY_PAUSES="0 0"
  export HIVEGUARD_STATE="$HOME/.hiveguard/osv-last-scan.json"
  export HIVEGUARD_ACKS="$HOME/.hiveguard/osv-acks.json"
  export HIVEGUARD_CONFIG="$HOME/.hiveguard/config"
  unset BB_CATALOG HIVEGUARD_COMPROMISED HIVEGUARD_COMPROMISED_DOWNLOAD HIVEGUARD_GUARD_CONTEXT
  for t in $_ADD_TOOLS; do
    p="$(PATH="$_ADD_REAL_PATH" type -P "$t" 2>/dev/null)" || continue
    [ -n "$p" ] || continue
    ln -s "$p" "$SB/sysbin/$t"
    [ "$t" = jq ] || ln -s "$p" "$SB/sysbin-nojq/$t"
  done
  HG_TEST_PATH="$STUBS:$SB/sysbin"
  HG_TEST_PATH_NOJQ="$STUBS:$SB/sysbin-nojq"
}

# The recording preamble of every stub (sh).
_stub_preamble() {  # name
  local d n
  d="$(_add_sq "$STUBS")"; n="$(_add_sq "$1")"
  cat <<EOF
#!/bin/sh
_d=$d; _n=$n
HG_STUB_CALL=\$(( \$(cat "\$_d/\$_n.calls" 2>/dev/null | wc -l) + 1 ))
echo "\$HG_STUB_CALL" >> "\$_d/\$_n.calls"
: > "\$_d/\$_n.argv"
for _a in "\$@"; do printf '%s\n' "\$_a" >> "\$_d/\$_n.argv"; done
cp "\$_d/\$_n.argv" "\$_d/\$_n.argv.\$HG_STUB_CALL"
pwd > "\$_d/\$_n.cwd"
env > "\$_d/\$_n.env"
EOF
}

_stub_install() {  # name body
  { _stub_preamble "$1"; printf '%s\n' "$2"; } > "$STUBS/$1"
  chmod +x "$STUBS/$1"
}

stub_reset() {  # name — forget earlier calls
  rm -f "$STUBS/$1" "$STUBS/$1".argv "$STUBS/$1".argv.* "$STUBS/$1".cwd "$STUBS/$1".env "$STUBS/$1".calls
}

stub_calls() {
  if [ -f "$STUBS/$1.calls" ]; then wc -l < "$STUBS/$1.calls" | tr -d ' '; else echo 0; fi
}

# add_seal_fallback [tool…] — for a suite that removes a manager's stub on
# purpose (the manager "is not installed"): the sandbox copy of safe-add gets
# $SB/sysbin in place of whatever folders its PATH line appends after the
# caller's PATH, so a real manager in /opt/homebrew/bin, /usr/local/bin,
# /usr/bin or any other folder is out of reach of every run. The named extra
# tools are linked into $SB/sysbin from the host (never a manager). Exits the
# suite when the copy cannot be sealed.
_ADD_PATH_LINE_HEAD='export PATH="${HIVEGUARD_TOOL_PATH:+$HIVEGUARD_TOOL_PATH:}${_HG_ABS_USER_PATH:+$_HG_ABS_USER_PATH:}'
add_seal_fallback() {
  local f="$SB/bin/safe-add" t p rc=0
  awk -v head="$_ADD_PATH_LINE_HEAD" -v new="$SB/sysbin" '
    index($0, head) == 1 && substr($0, length($0)) == "\"" { print head new "\""; n++; next }
    index($0, "export PATH=\"${HIVEGUARD_TOOL_PATH") > 0 { bad = 1 }
    { print }
    END { if (n != 1 || bad) exit 3 }
  ' "$f" > "$f.sealed" || rc=$?
  if [ "$rc" != 0 ] || ! chmod 755 "$f.sealed" || ! mv "$f.sealed" "$f"; then
    echo "FAIL add_seal_fallback: the PATH line of the sandbox safe-add could not be sealed"; exit 1
  fi
  if ! grep -q -x -F -e "$_ADD_PATH_LINE_HEAD$SB/sysbin\"" "$f"; then
    echo "FAIL add_seal_fallback: the sandbox safe-add still reaches folders outside the sandbox"; exit 1
  fi
  for t in "$@"; do
    p="$(PATH="$_ADD_REAL_PATH" type -P "$t" 2>/dev/null)" || continue
    [ -n "$p" ] && [ ! -e "$SB/sysbin/$t" ] && ln -s "$p" "$SB/sysbin/$t"
  done
  _ADD_FALLBACK="$SB/sysbin"
}

# no_real [-p PATH] tool… — guard before a run: fails the case loudly (FAIL
# line, FAILED=1, return 1) when a named tool would resolve OUTSIDE the
# sandbox on the PATH safe-add will use: HIVEGUARD_TOOL_PATH, then the absolute
# entries of the given PATH (default HG_TEST_PATH), then safe-add's fallback
# folders (/opt/homebrew/bin …), where the host's real managers live. A tool
# found nowhere passes. Use: `no_real go || continue` before a run whose stub
# for go was removed on purpose.
no_real() {
  local p="${HG_TEST_PATH:-}" t r e use=""
  if [ "${1:-}" = -p ]; then p="$2"; shift 2; fi
  local -a parts=()
  IFS=: read -r -a parts <<<"$p" || :
  for e in ${parts[@]+"${parts[@]}"}; do case "$e" in /*) use="$use${use:+:}$e" ;; esac; done
  use="${HIVEGUARD_TOOL_PATH:+$HIVEGUARD_TOOL_PATH:}${use:+$use:}$_ADD_FALLBACK"
  for t in "$@"; do
    r="$(PATH="$use" command -v "$t" 2>/dev/null)" || r=""
    case "$r" in
      ''|"$SB"/*) ;;
      *) printf 'FAIL no_real: %s would run the REAL %s on the host (outside the sandbox)\n' "$t" "$r"
         FAILED=1; return 1 ;;
    esac
  done
  return 0
}

stub_tool() {  # name exit [stdout-file] [stderr-file]
  local body=""
  [ -n "${3:-}" ] && body="cat $(_add_sq "$3")"
  [ -n "${4:-}" ] && body="$body
cat $(_add_sq "$4") >&2"
  body="$body
exit $2"
  _stub_install "$1" "$body"
}

stub_script() {  # name ; body on stdin
  _stub_install "$1" "$(cat)"
}

# The body that serves one scanner answer (sh); expects _L1.._Ln collected.
_osv_serve() {  # exit spec stderr
  local jq spec err
  jq="$(_add_sq "$_ADD_JQ")"; spec="$(_add_sq "$2")"; err="${3:-}"
  cat <<EOF
_spec=$spec
if [ "\$(head -c 1 "\$_spec")" = "{" ]; then
  $jq --arg l1 "\$(sed -n 1p "\$_d/osv.L")" --arg l2 "\$(sed -n 2p "\$_d/osv.L")" \\
    'walk(if . == "@LOCK@" then \$l1 elif . == "@LOCK2@" then \$l2 else . end)' "\$_spec"
else
  $jq -n --rawfile L "\$_d/osv.L" --rawfile spec "\$_spec" '
    (\$L | split("\n") | map(select(length > 0))) as \$L
    | { results: (
        [ \$spec | split("\n")[] | select(test("^\\\\s*(#|\$)") | not)
          | [ splits("\\\\s+") ] | map(select(length > 0)) ]
        | map( .[0] as \$ix
               | { path: (if (\$ix | startswith("/")) then \$ix else \$L[(\$ix | tonumber) - 1] end),
                   pkg: ({ package: { name: .[1], version: .[2], ecosystem: "npm" } }
                         + (.[3:] as \$a
                            | if (\$a | length) == 0 then {} else
                              { vulnerabilities: [ range(0; \$a | length; 2) as \$j | { id: \$a[\$j] } ],
                                groups: [ range(0; \$a | length; 2) as \$j
                                          | { ids: [ \$a[\$j] ], max_severity: \$a[\$j + 1] } ] } end)) } )
        | group_by(.path)
        | map({ source: { path: .[0].path, type: "lockfile" }, packages: map(.pkg) }) ) }'
fi
EOF
  if [ -n "$err" ]; then
    printf 'cat %s >&2\n' "$(_add_sq "$err")"
  else
    cat <<'EOF'
echo "Starting filesystem walk for root: /" >&2
echo "Scanned $(sed -n 1p "$_d/osv.L") file and found 3 packages" >&2
echo "End status: 0 dirs visited, 1 inodes visited, 1 Extract calls, 1ms elapsed, 1ms wall time" >&2
EOF
  fi
  printf 'exit %s\n' "$1"
}

_osv_collect() {
  cat <<'EOF'
: > "$_d/osv.L"
_prev=""
for _a in "$@"; do
  [ "$_prev" = "-L" ] && printf '%s\n' "$_a" >> "$_d/osv.L"
  _prev="$_a"
done
EOF
}

stub_osv() {  # exit spec-file [stderr-file]
  _stub_install osv-scanner "$(_osv_collect; _osv_serve "$1" "$2" "${3:-}")"
}

stub_osv_seq() {  # exit1 spec1 err1 exit2 spec2 err2
  _stub_install osv-scanner "$(_osv_collect
    echo 'if [ "$HG_STUB_CALL" = 1 ]; then'
    _osv_serve "$1" "$2" "${3:-}"
    echo 'fi'
    _osv_serve "$4" "$5" "${6:-}")"
}

_add_strip() { sed $'s/\033\\[[0-9;]*m//g'; }

run_add() {
  ADD_RC=0
  PATH="$HG_TEST_PATH" bash "$SB/bin/safe-add" "$@" > "$SB/add.out" 2> "$SB/add.err" || ADD_RC=$?
  ADD_OUT="$(_add_strip < "$SB/add.out")"
  ADD_ERR="$(_add_strip < "$SB/add.err")"
}

assert_not_run() {  # stub
  check "$1 was not run" "[ ! -e \"\$STUBS/$1.argv\" ]"
}

_add_tree_listing() {  # dir
  ( cd "$1" && find . -print | LC_ALL=C sort | while IFS= read -r p; do
      if [ -L "$p" ]; then printf 'l %s -> %s\n' "$p" "$(readlink "$p")"
      elif [ -d "$p" ]; then printf 'd %s\n' "$p"
      else printf 'f %s %s\n' "$p" "$(shasum -a 256 < "$p" | cut -c1-64)"; fi
    done )
}

snapshot_tree() {  # dir listing-file
  _add_tree_listing "$1" > "$2"
}

assert_tree_unchanged() {  # dir listing-file
  _add_tree_listing "$1" > "$SB/tree.now"
  if cmp -s "$2" "$SB/tree.now"; then
    printf 'ok   %s unchanged\n' "$1"; OK_COUNT=$((OK_COUNT + 1))
  else
    printf 'FAIL %s changed:\n' "$1"; diff "$2" "$SB/tree.now" | sed 's/^/     /'; FAILED=1
  fi
}
