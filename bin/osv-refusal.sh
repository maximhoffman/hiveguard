# osv-refusal.sh — sourced by osv-daily, deps-audit and add-gate.sh: telling
# that OSV refused this machine's network address, and a cheap check of which
# address family OSV answers.
#
# What it looks like (measured 5 Dec 2026): behind some VPN exit addresses,
# api.osv.dev answers POST /v1/query and /v1/querybatch over IPv4 with HTTP 403
# and Google's HTML error page, while the same request over IPv6 gets 200.
# osv-scanner then prints `client error: status="403 Forbidden" body=<!DOCTYPE
# html>…` followed by the whole page, and exits 127: that is osv-scanner's own
# code for a general error (verified on 2.7.0: a bad --format also gives 127),
# not the shell's "command not found".
#
# osv-scanner has no supported way to pick the address family for its API
# calls (no flag or environment variable in 2.7.0; Go's resolver has no
# "prefer IPv6" setting), so nothing here retries; the user is told plainly.
#
# Sourced, never executed: no top-level side effects, bash 3.2, safe under
# `set -euo pipefail`.

# hg_osv_refused <stderr-file> — 0 when the scanner's stderr carries Google's
# 403 page for an OSV API path (/v1/…). A 403 anywhere else (a path, a count,
# another service) is not this refusal.
hg_osv_refused() {
  [ -f "${1:-}" ] || return 1
  grep -q -E -e 'does not have permission to get URL (<code>)?/v1/' "$1" 2>/dev/null || return 1
  grep -q -E -e 'status="403|<b>403\.</b>|Error 403' "$1" 2>/dev/null
}

hg_osv_refused_msg() {
  printf '%s\n' "OSV refused this network address (HTTP 403 from api.osv.dev). This usually comes from a VPN or proxy exit address: turn it off or exclude api.osv.dev, then run again."
}

# _hg_osv_probe_one <-4|-6> — the HTTP code of one fixed, harmless query
# (lodash 4.17.20, never any project data); 000 when OSV cannot be reached.
# -q must be curl's very first argument or ~/.curlrc (a proxy, --resolve,
# --connect-to) is still read and the probe takes another path than the scan.
_hg_osv_probe_one() {
  local code
  code="$(curl -q "$1" -s -o /dev/null -w '%{http_code}' --connect-timeout 5 --max-time 5 \
    -H 'Content-Type: application/json' \
    --data '{"package":{"name":"lodash","ecosystem":"npm"},"version":"4.17.20"}' \
    https://api.osv.dev/v1/query 2>/dev/null)" || :
  case "$code" in [0-9][0-9][0-9]) printf '%s\n' "$code" ;; *) printf '000\n' ;; esac
}

_hg_osv_state() {  # http code → what OSV does over that family
  case "$1" in
    200) printf 'answers' ;;
    403) printf 'refuses' ;;
    000) printf 'cannot be reached' ;;
    *)   printf 'returns HTTP %s' "$1" ;;
  esac
}

# hg_osv_probe — one line: which address family OSV answers. Two requests of
# about 5 s at most each. Run only after hg_osv_refused said yes.
hg_osv_probe() {
  if ! command -v curl >/dev/null 2>&1; then
    printf '%s\n' "Which address family OSV answers was not tested: curl is not available."
    return 0
  fi
  local v4 v6 s4 s6
  v4="$(_hg_osv_probe_one -4)"; v6="$(_hg_osv_probe_one -6)"
  if [ "$v4" = 200 ] && [ "$v6" = 200 ]; then
    printf '%s\n' "Over IPv4 and IPv6 OSV answers now; the refusal may have been temporary."
    return 0
  fi
  s4="$(_hg_osv_state "$v4")"; s6="$(_hg_osv_state "$v6")"
  if [ "$v6" = 200 ]; then
    printf 'Over IPv6 OSV %s; over IPv4 it %s.\n' "$s6" "$s4"
  else
    printf 'Over IPv4 OSV %s; over IPv6 it %s.\n' "$s4" "$s6"
  fi
}
