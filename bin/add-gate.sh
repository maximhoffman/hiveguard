# add-gate.sh — sourced by safe-add: the bounded run, the small helpers the
# resolvers share, and the gate that decides whether the scanner's answer
# covers the whole resolved tree (design D§3, critical core A).
#
# Sourced, never executed: no top-level side effects, safe under
# `set -euo pipefail`, bash 3.2 (no associative arrays, empty arrays guarded).
# Nothing here prints an outcome line; the only output is the "retrying" line
# of hg_gate_scan, on stderr (D§2.4, D§2.5).

# OSV refusing this network address: hg_osv_refused, hg_osv_refused_msg and
# hg_osv_probe (functions only). Loaded with this file, so safe-add records
# and locks them with the other helpers; a missing file fails the load.
# shellcheck source=osv-refusal.sh
. "$(dirname "${BASH_SOURCE[0]}")/osv-refusal.sh" || return 1

# --- patterns ----------------------------------------------------------------
# Rule 5 of D§3: an extraction or query error line (_HG_QERR_ERE), or a line
# saying a filter file was applied (_HG_FILT_ERE). The scanner reads an
# osv-scanner.toml lying beside any -L file; its ignore entries would turn a
# finding into a clean answer, so a filter that loads despite --config voids it.
_HG_QERR_ERE='Error during|failed to query|failed to resolve path|extraction failed|client error|rpc error'
_HG_FILT_ERE='Loaded filter from|filtered out|Filtered [0-9]+ '
_HG_ERR_ERE="$_HG_QERR_ERE|$_HG_FILT_ERE"
# D§2.5: a service-looking error — the only failures that are retried. Applied
# only to the query error lines above, with path-like words removed first.
_HG_SVC_ERE='(^|[^0-9])(403|429|50[0-9])([^0-9]|$)|Forbidden|rpc error|connection|dial tcp|no such host|i/o timeout'
# The scanner's own progress lines (probe V5a). They carry file paths, so they
# are left out before any pattern above is applied.
_HG_NOISE_ERE='^(Starting filesystem walk|Scanned |End status:)'

# --- bounded run (plan §2.3) ---------------------------------------------------
# The first plan's helper, with one change: the process tree is listed BEFORE
# the parent is signalled. In the verbatim order (kill the parent, then
# `pkill -P` its children) a child is re-parented the moment its parent dies,
# `pkill -P` no longer finds it, and it outlives the limit (test 19c).
# No polling and no signal for the cancel. The command runs under a runner
# that writes the command's pid, waits for it and writes its exit status, all
# on a pipe; the watchdog reads that pipe with `read -t <limit>` (a builtin:
# no timer process). A command that ends in 10 ms returns in about 10 ms: its
# status line ends the watchdog's read at once. When the limit (whole seconds,
# never fewer) passes first, the watchdog stops the tree: TERM, 1 s, KILL,
# then 124. The pid is safe to signal: the runner has not reaped it while its
# status line is missing. An earlier version cancelled the watchdog with a
# trapped signal, which was lost in about 5 of 100 fast calls (the call then
# waited its whole limit). Nothing is printed and no file is written besides
# <out> and <err>.
# Known limit, kept: a process that detaches before the limit survives.
_hg_tree_pids() {  # pid — the pid and all its descendants, parents first
  local p c
  printf '%s\n' "$1"
  for c in $(pgrep -P "$1" 2>/dev/null); do _hg_tree_pids "$c"; done
}

run_bounded() {
  local secs="$1" out="$2" err="$3"; shift 3
  # The runner's own "Terminated" job notice goes to its stderr, /dev/null:
  # it is not the tool's output and must not reach the user's terminal.
  # `wait` (not a foreground pipeline) keeps the caller's INT/TERM traps
  # running at once.
  {
    "$@" > "$out" 2> "$err" &
    _hg_p=$!
    echo "$_hg_p"
    _hg_s=0; wait "$_hg_p" || _hg_s=$?
    echo "$_hg_s"
  } 2>/dev/null | _hg_bounded_watch "$secs" > /dev/null 2>&1 &
  wait "$!"
}

# _hg_bounded_watch <secs> — the watchdog; stdin is the runner's pipe: the
# command's pid, then its exit status. Returns that status, or 124 after
# stopping the tree when the status has not come within <secs>. bash 3.2's
# `read -t` returns 1 both on timeout and on end of file, so the elapsed time
# tells them apart: a pipe closed early without a status (the runner was
# killed from outside) gives 1 and signals nothing.
_hg_bounded_watch() {
  local secs="$1" pid="" s="" t0 pids p reaped=0
  read -r pid || return 1
  case "$pid" in ''|*[!0-9]*) return 1 ;; esac
  t0=$SECONDS
  if read -t "$secs" -r s; then
    case "$s" in ''|*[!0-9]*) return 1 ;; esac
    return "$s"
  fi
  [ $((SECONDS - t0)) -ge "$secs" ] || return 1
  pids="$(_hg_tree_pids "$pid")"
  # shellcheck disable=SC2086
  kill -TERM $pids || :
  # The grace second. A status line in it means the runner has reaped the
  # command: its pid may then be reused, so it is left out of the KILL, and
  # the rest of the tree still gets its full second.
  if read -t 1 -r s; then
    reaped=1; sleep 1
  fi
  [ "$reaped" = 0 ] || pids="$(printf '%s\n' $pids | grep -vx "$pid" || :)"
  # shellcheck disable=SC2086
  kill -KILL $pids $(for p in $pids; do pgrep -P "$p"; done) || :
  while read -r s; do :; done   # until the runner has ended
  return 124
}

# --- small helpers -------------------------------------------------------------

# hg_need <tool> [<text>] — 1 with UNCHECKED_REASON when <tool> is not on PATH.
hg_need() {
  if type -P "$1" >/dev/null 2>&1; then return 0; fi
  UNCHECKED_REASON="${2:-$1 is not installed}"
  return 1
}

# One line made fit for a reason: CR removed, cut at the first '<' (an HTML
# error page), trimmed, at most 200 characters.
_hg_clean_line() {
  local s="$1"
  s="${s//$'\r'/}"
  s="${s%%<*}"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  [ "${#s}" -gt 200 ] && s="${s:0:200}"
  printf '%s\n' "$s"
}

# hg_first_line <file> <ere> [<skip-ere>] — the first line matching <ere>;
# when none does, the last non-empty line that does not match <skip-ere>.
# Prints the cleaned line (possibly empty); always returns 0 so that a caller
# under `set -e` cannot be stopped by an empty answer.
hg_first_line() {
  local f="$1" ere="$2" skip="${3:-}" line=""
  [ -f "$f" ] || { printf '\n'; return 0; }
  line="$(grep -E -m 1 -e "$ere" "$f" 2>/dev/null)" || line=""
  if [ -z "$line" ]; then
    if [ -n "$skip" ]; then
      line="$(grep -v -E -e "$skip" "$f" 2>/dev/null | grep -v -E '^[[:space:]]*$' | tail -n 1)" || line=""
    else
      line="$(grep -v -E '^[[:space:]]*$' "$f" 2>/dev/null | tail -n 1)" || line=""
    fi
  fi
  _hg_clean_line "$line"
}

# hg_last_line <file> <ere> — the last line matching <ere>, cleaned (pip).
hg_last_line() {
  local f="$1" ere="$2" line=""
  [ -f "$f" ] || { printf '\n'; return 0; }
  line="$(grep -E -e "$ere" "$f" 2>/dev/null | tail -n 1)" || line=""
  _hg_clean_line "$line"
}

# hg_resolve_failed <manager> <exit> <message> — the standard resolver reason.
# Returns 1, so that `hg_resolve_failed …; return` and `|| return` both fail closed.
hg_resolve_failed() {
  local mgr="$1" code="$2" msg="${3:-}"
  if [ "$code" = 124 ]; then
    UNCHECKED_REASON="resolving took longer than ${HG_TIMEOUT:-300}s"
  else
    msg="$(_hg_clean_line "$msg")"
    UNCHECKED_REASON="$mgr could not resolve the tree (exit $code)${msg:+: $msg}"
  fi
  return 1
}

# hg_sum <file> — the file's SHA-256; 1 when it cannot be computed.
hg_sum() {
  local s
  [ -f "$1" ] || return 1
  s="$(shasum -a 256 < "$1")" || return 1
  s="${s%% *}"
  [ "${#s}" -eq 64 ] || return 1
  printf '%s\n' "$s"
}

# --- the gate ----------------------------------------------------------------

# _hg_norm <absolute path> — the path with its folder resolved by `pwd -P`.
_hg_norm() {
  local d b
  d="$(dirname "$1")"; b="$(basename "$1")"
  d="$(cd "$d" 2>/dev/null && pwd -P)" || return 1
  [ -n "$d" ] || return 1
  if [ "$d" = / ]; then printf '/%s\n' "$b"; else printf '%s/%s\n' "$d" "$b"; fi
}

_hg_declared() { declare -p "$1" >/dev/null 2>&1; }

# Step 2 of the plan: the resolver's hand-over is sane. Sets _HG_LOCKN and
# _HG_BASEN (normalised paths, parallel to TREE_LOCKS) and _HG_TMPN.
_hg_gate_validate() {
  local n i j l b ln bn m s ld
  [ -n "${TMP:-}" ] && [ -d "$TMP" ] || return 1
  _HG_TMPN="$(cd "$TMP" && pwd -P)" || return 1
  # TREE_NAMES and TREE_SKIP too: a misspelt name in a resolver would otherwise
  # read as "no required name" and switch off "a named package always counts".
  _hg_declared TREE_LOCKS && _hg_declared TREE_MIN && _hg_declared TREE_BASE \
    && _hg_declared TREE_BASE_SUM && _hg_declared TREE_NAMES \
    && _hg_declared TREE_SKIP || return 1
  n="${#TREE_LOCKS[@]}"
  [ "$n" -ge 1 ] || return 1
  [ "${#TREE_MIN[@]}" -eq "$n" ] && [ "${#TREE_BASE[@]}" -eq "$n" ] \
    && [ "${#TREE_BASE_SUM[@]}" -eq "$n" ] || return 1
  case "${TREE_FOLD:-}" in exact|lower|cargo|pep503) ;; *) return 1 ;; esac
  _HG_LOCKN=(); _HG_BASEN=()
  i=0
  while [ "$i" -lt "$n" ]; do
    l="${TREE_LOCKS[$i]}"; m="${TREE_MIN[$i]}"
    case "$l" in /*) ;; *) return 1 ;; esac
    [ -f "$l" ] && [ -s "$l" ] || return 1
    case "$m" in ''|*[!0-9]*) return 1 ;; esac
    [ "$((10#$m))" -ge 1 ] || return 1
    ln="$(_hg_norm "$l")" || return 1
    j=0
    while [ "$j" -lt "$i" ]; do
      [ "$ln" = "${_HG_LOCKN[$j]}" ] && return 1
      [ "$l" -ef "${TREE_LOCKS[$j]}" ] && return 1
      j=$((j + 1))
    done
    _HG_LOCKN+=("$ln")
    i=$((i + 1))
  done
  i=0
  while [ "$i" -lt "$n" ]; do
    b="${TREE_BASE[$i]}"
    if [ -z "$b" ]; then _HG_BASEN+=(""); i=$((i + 1)); continue; fi
    case "$b" in /*) ;; *) return 1 ;; esac
    [ -f "$b" ] && [ ! -L "$b" ] || return 1
    bn="$(_hg_norm "$b")" || return 1
    case "$bn" in "$_HG_TMPN"/before/*|"$_HG_TMPN"/*/before/*) ;; *) return 1 ;; esac
    j=0
    while [ "$j" -lt "$n" ]; do
      [ "$bn" = "${_HG_LOCKN[$j]}" ] && return 1
      [ "$b" -ef "${TREE_LOCKS[$j]}" ] && return 1
      ld="$(dirname "${_HG_LOCKN[$j]}")"
      case "$bn" in "$ld"/*) return 1 ;; esac
      j=$((j + 1))
    done
    if [ -n "${PROJ_COPY:-}" ] && [ -d "$PROJ_COPY" ]; then
      ld="$(cd "$PROJ_COPY" && pwd -P)" || return 1
      case "$bn" in "$ld"/*) return 1 ;; esac
    fi
    [ -n "${TREE_BASE_SUM[$i]}" ] || return 1
    s="$(hg_sum "$b")" || return 1
    [ "$s" = "${TREE_BASE_SUM[$i]}" ] || return 1
    _HG_BASEN+=("$bn")
    i=$((i + 1))
  done
  return 0
}

# The retry pauses (D§2.5): HIVEGUARD_ADD_RETRY_PAUSES, default "5 15";
# anything that is not a list of whole seconds falls back to the default.
_hg_gate_pauses() {
  local p="${HIVEGUARD_ADD_RETRY_PAUSES-5 15}" w
  for w in $p; do
    case "$w" in ''|*[!0-9]*) printf '5 15\n'; return 0 ;; esac
  done
  printf '%s\n' "$p"
}

# _hg_gate_svc <stderr-clean> — prints the service class: 403, 429, 5xx code,
# "net" for any other service-looking line, or nothing.
# Only query error lines (rule 5) are looked at, and path-like words in them
# are removed first, so that "stat /a/x403y/connection/…" is not a refusal.
_hg_gate_svc() {
  local f="$1" s="$_HG_G/err.svc" code
  { grep -E -e "$_HG_QERR_ERE" "$f" 2>/dev/null || :; } \
    | sed -E 's#[^[:space:]"]*/[^[:space:]"]*##g' > "$s" || : > "$s"
  grep -q -E -e "$_HG_SVC_ERE" "$s" 2>/dev/null || return 0
  if grep -q -E -e '(^|[^0-9])403([^0-9]|$)|Forbidden' "$s"; then printf '403\n'; return 0; fi
  code="$(grep -o -E -e '(^|[^0-9])(429|50[0-9])([^0-9]|$)' "$s" | head -n 1 | tr -dc '0-9')" || code=""
  if [ -n "$code" ]; then printf '%s\n' "$code"; else printf 'net\n'; fi
}

# The jq program of rules 3, 4, 6 and the split (D§3). Input: the scanner's
# JSON. Output: one summary object.
_HG_GATE_JQ='
def fold($f):
  if $f == "exact" then .
  elif $f == "lower" then ascii_downcase
  elif $f == "cargo" then ascii_downcase | gsub("_"; "-")
  else ascii_downcase | gsub("[-_.]+"; "-") end;
def hasfind: (((.vulnerabilities // []) | length) > 0) or (((.groups // []) | length) > 0);
def key: [(.package.ecosystem // "" | tostring), .package.name, (.package.version // "" | tostring)] | tojson;
($pm[0]) as $pm | ($locks[0]) as $locks | ($skip[0]) as $skip
| ($names[0]) as $names | ($names | map(fold($fold))) as $req
| [ .results[] | { path: ($pm[.source.path] // .source.path), packages: (.packages // []) } ] as $res
| ($res | group_by(.path) | map({ key: .[0].path, value: [ .[].packages[] ] }) | from_entries) as $by
| ($locks | map(.path)) as $lp
| ($locks | map(select(.base != "") | .base)) as $bp
| [ $res[] | .path | select(. as $p | (($lp | any(. == $p)) or ($bp | any(. == $p))) | not) ] as $unknown
| [ $locks[] | . as $L
    | ($by[$L.path] // []) as $new
    | (if $L.base == "" then [] else ($by[$L.base] // []) end) as $basepk
    | ($basepk | map(key) | unique) as $bk
    | [ $new[] | select(.package.name as $n | ($skip | any(. == $n)) | not) ] as $real
    | { orig: $L.orig, min: $L.min,
        listed: ($real | map(key) | unique | length),
        new: $new,
        counted: [ $real[] | select( ($bk | length) == 0
                                     or (key as $k | ($bk | any(. == $k)) | not)
                                     or ((.package.name | fold($fold)) as $f | ($req | any(. == $f))) ) ],
        kept:    [ $real[] | select( ($bk | length) > 0
                                     and (key as $k | ($bk | any(. == $k)))
                                     and ((.package.name | fold($fold)) as $f | ($req | any(. == $f)) | not) ) ] } ] as $per
| ([ $per[].new[] | .package.name | fold($fold) ] | unique) as $seen
| ([ $per[].counted[] | key ] | unique) as $ck
| ([ $per[].new[] | select(.package.name == "stdlib") ]) as $sl
| { short: [ $per[] | select(.listed < .min) | { listed, min } ],
    missing: [ $names[] | select(fold($fold) as $f | ($seen | any(. == $f)) | not) ],
    unknown: ($unknown | unique),
    findings: ([ $res[] | .path as $p | .packages[] | select(hasfind) | [$p, key] ] | unique | length),
    count: ($ck | length),
    gitsrc: ([ $per[].counted[] | .package
               | select(((.ecosystem // "") | tostring | ascii_upcase) as $e | $e == "" or $e == "GIT"
                        or (((.commit // "") | tostring) != "" and ((.version // "") | tostring) == ""))
               | .name ] | .[0]),
    preexisting: (([ $per[].kept[] | select(hasfind) | key ] | unique) - $ck | length),
    stdlib: (if ($skip | any(. == "stdlib")) and ($sl | length) > 0
             then ([ $sl[] | ((.vulnerabilities // [])[] | .id), ((.groups // [])[] | (.ids // [])[]) ] | unique | length)
             else null end),
    filtered: { results: [ $per[] | { source: { path: .orig, type: "lockfile" },
                                      packages: [ .counted[] | select(hasfind) ] }
                           | select((.packages | length) > 0) ] } }
'

# _hg_gate_eval <rc> <out> <err> — judges one scanner run. Sets _HG_KIND
# ("ok", "call" for rules 1/2/5 and the time limit, "content" for 3/4/6),
# _HG_SVC (service class, call failures only) and _HG_WHY (the reason).
_hg_gate_eval() {
  local rc="$1" out="$2" err="$3" g="$_HG_G" msg p q
  _HG_KIND=ok; _HG_SVC=""; _HG_WHY=""
  # Left out as well: the scanner announcing the gate's own empty --config, and
  # only that exact line — any other filter file is caught by rule 5.
  grep -v -E -e "$_HG_NOISE_ERE" "$err" 2>/dev/null \
    | grep -v -x -F -e "Loaded filter from: $_HG_CFG" > "$g/err.clean" 2>/dev/null || :
  [ -f "$g/err.clean" ] || : > "$g/err.clean"
  msg="$(hg_first_line "$g/err.clean" "$_HG_ERR_ERE|$_HG_SVC_ERE")"
  if [ "$rc" = 124 ]; then
    _HG_KIND=call; _HG_WHY="the scan took longer than ${HG_TIMEOUT:-300}s"; return 0
  fi
  if [ "$rc" != 0 ] && [ "$rc" != 1 ]; then
    _HG_KIND=call
  elif grep -q -E -e "$_HG_ERR_ERE" "$g/err.clean" 2>/dev/null; then
    _HG_KIND=call
  elif [ ! -s "$out" ]; then
    _HG_KIND=call
    [ -n "$msg" ] || msg="the scanner printed nothing"
  elif ! jq -e 'type == "object" and (.results | type == "array")
               and all(.results[]; type == "object" and (.source.path | type == "string")
                                   and ((.packages // []) | type == "array")
                                   and all((.packages // [])[]; (.package.name | type == "string")))' \
         "$out" >/dev/null 2>&1; then
    _HG_KIND=call
    [ -n "$msg" ] || msg="the scanner's output is not a scan result"
  fi
  if [ "$_HG_KIND" = call ]; then
    _HG_SVC="$(_hg_gate_svc "$g/err.clean")"
    _HG_WHY="the scanner could not check the tree (exit $rc)${msg:+: $msg}"
    return 0
  fi

  # Path map: every source.path the scanner printed → its `pwd -P` form.
  : > "$g/pmap.jsonl"
  while IFS= read -r -d '' p; do
    q="$(_hg_norm "$p" 2>/dev/null)" || q="$p"
    case "$p" in /*) ;; *) q="$p" ;; esac
    jq -cn --arg r "$p" --arg n "$q" '{($r): $n}' >> "$g/pmap.jsonl" || return 1
  done < <(jq -j '[.results[].source.path] | unique | .[] | ., "\u0000"' "$out")
  jq -s 'add // {}' "$g/pmap.jsonl" > "$g/pmap.json" || return 1

  if ! jq --slurpfile pm "$g/pmap.json" --slurpfile locks "$g/locks.json" \
          --slurpfile names "$g/names.json" --slurpfile skip "$g/skip.json" \
          --arg fold "$TREE_FOLD" "$_HG_GATE_JQ" "$out" > "$g/summary.json" 2> "$g/jq.err"; then
    _HG_KIND=call; _HG_WHY="the scanner could not check the tree (exit $rc): its output could not be read"
    return 0
  fi

  local short missing unknown findings
  short="$(jq -r '.short[0] // empty | "\(.listed) of \(.min)"' "$g/summary.json")" || return 1
  if [ -n "$short" ]; then
    _HG_KIND=content; _HG_WHY="the scanner read fewer packages than were resolved ($short)"; return 0
  fi
  missing="$(jq -r '.missing[0] // empty' "$g/summary.json")" || return 1
  if [ -n "$missing" ]; then
    _HG_KIND=content; _HG_WHY="the scanner did not see '$missing' in the resolved tree"; return 0
  fi
  unknown="$(jq -r '.unknown[0] // empty' "$g/summary.json")" || return 1
  if [ -n "$unknown" ]; then
    _HG_KIND=content
    _HG_WHY="the scanner could not check the tree (exit $rc): it listed a file it was not given ($(_hg_clean_line "$unknown"))"
    return 0
  fi
  # (A2) A package the scanner lists as a git source (ecosystem GIT or none, or
  # a commit instead of a version) has no version to look advisories up by.
  local gitsrc
  gitsrc="$(jq -r '.gitsrc // empty' "$g/summary.json")" || return 1
  if [ -n "$gitsrc" ]; then
    _HG_KIND=content
    _HG_WHY="the scanner listed $(_hg_clean_line "$gitsrc") as a git source, which it cannot look up by version; not covered"
    return 0
  fi
  findings="$(jq -r '.findings' "$g/summary.json")" || return 1
  if { [ "$rc" = 0 ] && [ "$findings" != 0 ]; } || { [ "$rc" = 1 ] && [ "$findings" = 0 ]; }; then
    _HG_KIND=content
    _HG_WHY="the scanner's exit code and its output disagree (exit $rc, $findings packages with findings)"
    return 0
  fi
  return 0
}

# hg_gate_scan — reads TREE_*; 0 with GATE_JSON, GATE_COUNT, GATE_PREEXISTING,
# GATE_STDLIB; 1 with UNCHECKED_REASON.
hg_gate_scan() {
  GATE_JSON=""; GATE_COUNT=""; GATE_PREEXISTING=""; GATE_STDLIB=""
  hg_need jq || return 1
  hg_need osv-scanner "osv-scanner is not installed (brew install osv-scanner)" || return 1
  if ! _hg_gate_validate; then
    UNCHECKED_REASON="internal: resolver handed over an invalid tree"; return 1
  fi
  _HG_G="$_HG_TMPN/gate"
  rm -rf "$_HG_G" && mkdir -p "$_HG_G" || {
    UNCHECKED_REASON="internal: the gate could not create its folder"; return 1; }
  local g="$_HG_G" n="${#TREE_LOCKS[@]}" i j go=0 b dup
  local -a argv bases

  # The resolver's hand-over as JSON (jq quotes every path).
  : > "$g/locks.jsonl"
  i=0
  while [ "$i" -lt "$n" ]; do
    jq -cn --arg orig "${TREE_LOCKS[$i]}" --arg path "${_HG_LOCKN[$i]}" \
          --arg base "${_HG_BASEN[$i]}" --argjson min "$((10#${TREE_MIN[$i]}))" \
          '{orig: $orig, path: $path, base: $base, min: $min}' >> "$g/locks.jsonl" \
      || { UNCHECKED_REASON="internal: resolver handed over an invalid tree"; return 1; }
    i=$((i + 1))
  done
  jq -s '.' "$g/locks.jsonl" > "$g/locks.json" \
    && jq -n '$ARGS.positional' --args ${TREE_NAMES[@]+"${TREE_NAMES[@]}"} > "$g/names.json" \
    && jq -n '$ARGS.positional' --args ${TREE_SKIP[@]+"${TREE_SKIP[@]}"} > "$g/skip.json" \
    || { UNCHECKED_REASON="internal: resolver handed over an invalid tree"; return 1; }

  # Step 3: the command line. The Go flag exactly when a file handed to the
  # scanner is named go.mod (D§3, probe V5d); one word with its value.
  bases=()
  i=0
  while [ "$i" -lt "$n" ]; do
    [ "$(basename "${TREE_LOCKS[$i]}")" = go.mod ] && go=1
    b="${TREE_BASE[$i]}"
    if [ -n "$b" ]; then
      [ "$(basename "$b")" = go.mod ] && go=1
      dup=0; j=0
      while [ "$j" -lt "${#bases[@]}" ]; do
        [ "$(_hg_norm "${bases[$j]}")" = "${_HG_BASEN[$i]}" ] && dup=1
        j=$((j + 1))
      done
      [ "$dup" = 0 ] && bases+=("$b")
    fi
    i=$((i + 1))
  done
  # --config with an empty file of the gate's own: without it the scanner
  # applies any osv-scanner.toml lying beside a -L file (ignored advisories,
  # ignored packages) and a filtered answer would read as clean.
  _HG_CFG="$g/no-filters.toml"
  # --no-resolve (A3): a requirements list is scanned as written; the scanner's
  # own resolution asks api.deps.dev and can add packages pip will not install.
  argv=(scan source --all-packages --format json --config "$_HG_CFG" --no-resolve)
  [ "$go" = 1 ] && argv+=(--no-call-analysis=go)
  i=0
  while [ "$i" -lt "$n" ]; do argv+=(-L "${TREE_LOCKS[$i]}"); i=$((i + 1)); done
  for b in ${bases[@]+"${bases[@]}"}; do argv+=(-L "$b"); done

  # The attempt loop (D§2.5): only a call-level failure with a service-looking
  # stderr is repeated; the time limit and everything else are final.
  local -a pauses
  pauses=($(_hg_gate_pauses))
  local total=$(( ${#pauses[@]} + 1 )) k=1 rc out err
  while :; do
    out="$g/scan.$k.out"; err="$g/scan.$k.err"
    rc=0
    : > "$_HG_CFG" || { UNCHECKED_REASON="internal: the gate could not create its folder"; return 1; }
    run_bounded "${HG_TIMEOUT:-300}" "$out" "$err" osv-scanner "${argv[@]}" || rc=$?
    _hg_gate_eval "$rc" "$out" "$err" || {
      UNCHECKED_REASON="internal: the gate could not read the scanner's answer"; return 1; }
    if [ "$_HG_KIND" = call ] && [ -n "$_HG_SVC" ] && [ "$rc" != 124 ] && [ "$k" -lt "$total" ]; then
      k=$((k + 1))
      case "$_HG_SVC" in
        net) printf 'the vulnerability service (OSV) could not be reached — retrying (%s of %s)…\n' "$k" "$total" >&2 ;;
        *)   printf 'the vulnerability service refused the request (HTTP %s) — retrying (%s of %s)…\n' "$_HG_SVC" "$k" "$total" >&2 ;;
      esac
      sleep "${pauses[$((k - 2))]}"
      continue
    fi
    break
  done

  if [ "$_HG_KIND" != ok ]; then
    if [ "$_HG_KIND" = call ] && [ -n "$_HG_SVC" ] && [ "$rc" != 124 ]; then
      local line
      line="$(hg_first_line "$g/err.clean" "$_HG_ERR_ERE|$_HG_SVC_ERE")"
      case "$_HG_SVC" in
        403)
          # OSV refusing this network address (Google's 403 page for an OSV
          # path, osv-refusal.sh): said plainly, with one address family probe.
          # Still "could not be checked": the outcome and exit stay the same.
          if hg_osv_refused "$err"; then
            UNCHECKED_REASON="$(hg_osv_refused_msg) $(hg_osv_probe) ($k attempts)"
          else
            UNCHECKED_REASON="the vulnerability service (OSV) refused the request: HTTP 403 Forbidden ($k attempts)"
          fi ;;
        net) UNCHECKED_REASON="the vulnerability service (OSV) could not be reached${line:+: $line}" ;;
        *)   UNCHECKED_REASON="the vulnerability service (OSV) refused the request: HTTP $_HG_SVC ($k attempts)" ;;
      esac
    else
      UNCHECKED_REASON="$_HG_WHY"
    fi
    return 1
  fi

  # Step 5: the filtered copy and the counts.
  if ! jq '.filtered' "$g/summary.json" > "$g/filtered.json"; then
    UNCHECKED_REASON="internal: the gate could not write the filtered copy"; return 1
  fi
  local count pre std
  count="$(jq -r '.count' "$g/summary.json")" \
    && pre="$(jq -r '.preexisting' "$g/summary.json")" \
    && std="$(jq -r '.stdlib // empty' "$g/summary.json")" \
    || { UNCHECKED_REASON="internal: the gate could not read the scanner's answer"; return 1; }
  GATE_JSON="$g/filtered.json"; GATE_COUNT="$count"; GATE_PREEXISTING="$pre"; GATE_STDLIB="$std"
  return 0
}
