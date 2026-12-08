# osv-offline.sh — sourced by osv-daily and deps-audit: when osv-scanner could
# not use OSV's online API (refused or unreachable), scan again against a local
# copy of the OSV database that hiveguard keeps in ~/.hiveguard/osv-db
# (override: HIVEGUARD_OSV_DB).
#
# What osv-scanner offers (2.7.0; checked 8 Dec 2026):
#   --offline-vulnerabilities     match against the local database only; other
#                                 features (e.g. Maven transitive resolution
#                                 through deps.dev) may still use the network.
#   --download-offline-databases  download / update the local database first;
#                                 only works together with an offline flag.
#   --offline                     sets --offline-vulnerabilities and
#                                 --no-resolve and turns off plugin network
#                                 access: nothing leaves the machine, nothing
#                                 is downloaded; it fails without a local copy.
#   OSV_SCANNER_LOCAL_DB_CACHE_DIRECTORY  where the copy lives (the hidden
#                                 --local-db-path flag); default os.UserCacheDir.
# The copy is one zip per ecosystem, <dir>/osv-scalibr/<Ecosystem>/all.zip,
# from https://osv-vulnerabilities.storage.googleapis.com/<Ecosystem>/all.zip;
# osv-scanner fetches only the ecosystems of the packages it scanned. Sizes on
# 8 Dec 2026 (HTTP Content-Length): npm 224 MB, PyPI 39 MB, Go 13 MB, Packagist
# 12 MB, Maven 11 MB, RubyGems 5 MB, crates.io 4 MB. Exit codes are the online
# ones (0 clean, 1 vulnerabilities found, 128 no package sources, 127 error).
# Sources:
#   https://google.github.io/osv-scanner/usage/offline-mode
#   https://github.com/google/osv-scanner/blob/main/docs/offline-mode.md
#   https://github.com/google/osv-scanner/blob/main/cmd/osv-scanner/internal/helper/flags.go
#     (offlineFlags = offline-vulnerabilities + no-resolve; local-db-path
#     reads OSV_SCANNER_LOCAL_DB_CACHE_DIRECTORY)
#   https://github.com/google/osv-scanner/blob/main/docs/supported_languages_and_lockfiles.md
#     (transitive resolution is disabled in offline mode)
#
# The order (hg_osv_fallback): a copy downloaded in the last 20 hours is used
# as is, fully offline; otherwise the copy is downloaded fresh; if that fails
# too, an older copy is used fully offline and its age is said. With no copy at
# all the scan fails as it did before. A result from the copy is never shown as
# an online one: every caller says "checked against a local copy of the OSV
# database from <date>".
#
# Sourced, never executed: no top-level side effects, bash 3.2, safe under
# `set -euo pipefail`.

HG_OSV_DB_FRESH_SECS=72000   # 20 h: a copy this young is not downloaded again

hg_osv_db_dir() { printf '%s\n' "${HIVEGUARD_OSV_DB:-$HOME/.hiveguard/osv-db}"; }

# hg_osv_unreachable <stderr-file> — 0 when the scanner failed because OSV's
# online API could not be used: the 403 refusal (osv-refusal.sh, when loaded)
# or a network error talking to it. A broken lockfile, a bad flag or any other
# error is not this, and gets no second run.
hg_osv_unreachable() {
  [ -f "${1:-}" ] || return 1
  if command -v hg_osv_refused >/dev/null 2>&1 && hg_osv_refused "$1"; then return 0; fi
  grep -q -i -E -e 'api\.osv\.dev|dial tcp|no such host|connection refused|connection reset|i/o timeout|deadline exceeded|network is unreachable|TLS handshake|Client\.Timeout|status="5[0-9][0-9]' "$1" 2>/dev/null
}

# _hg_osv_db_mtimes — the modification time (epoch) of every all.zip of the
# local copy, one per line; nothing when there is no copy.
_hg_osv_db_mtimes() {
  local dir
  dir="$(hg_osv_db_dir)"
  [ -d "$dir" ] || return 0
  find "$dir" -maxdepth 4 -type f -name all.zip -exec stat -f %m {} \; 2>/dev/null || :
}

# hg_osv_db_epoch [oldest|newest] — when the local copy was downloaded:
# oldest (default; the honest age of a copy used as is) or newest file.
# Empty when there is no copy.
hg_osv_db_epoch() {
  if [ "${1:-oldest}" = newest ]; then
    _hg_osv_db_mtimes | sort -n | tail -n 1
  else
    _hg_osv_db_mtimes | sort -n | head -n 1
  fi
}

# hg_osv_db_line <epoch> — "checked against a local copy of the OSV database
# from 2026-12-07" (+ ", 5 days old" from one day on).
hg_osv_db_line() {
  local day age
  day="$(date -r "$1" '+%Y-%m-%d' 2>/dev/null)" || day="an unknown date"
  age=$(( ($(date +%s) - $1) / 86400 ))
  if [ "$age" -ge 2 ]; then
    printf 'checked against a local copy of the OSV database from %s, %s days old\n' "$day" "$age"
  elif [ "$age" -eq 1 ]; then
    printf 'checked against a local copy of the OSV database from %s, 1 day old\n' "$day"
  else
    printf 'checked against a local copy of the OSV database from %s\n' "$day"
  fi
}

# _hg_osv_try <out> <n> <mode flags…> -- <scanner args…> — one scanner run;
# 0 when it answered (exit 0/1/128, and output for 0/1). Sets _HG_RC.
_hg_osv_try() {
  local out="$1" n="$2" err flags=()
  shift 2
  while [ "$1" != "--" ]; do flags+=("$1"); shift; done
  shift
  err="$(mktemp)" || return 1
  _HG_RC=0
  OSV_SCANNER_LOCAL_DB_CACHE_DIRECTORY="$(hg_osv_db_dir)" \
    osv-scanner "${@:1:$n}" "${flags[@]}" "${@:$((n + 1))}" > "$out" 2> "$err" || _HG_RC=$?
  _HG_ERRLINE="$(grep -v -E '^(Starting filesystem walk|Scanned |End status:)' "$err" | grep -v -E '^[[:space:]]*$' \
    | head -n 1 | LC_ALL=C tr -d '\000-\010\013-\037\177' | sed 's/ body=.*//' | cut -c1-200)" || _HG_ERRLINE=""
  rm -f "$err"
  case "$_HG_RC" in
    0|1) [ -s "$out" ] ;;
    128) return 0 ;;
    *) return 1 ;;
  esac
}

# hg_osv_fallback <out> <n> <scanner args…> — scan again against the local
# copy. <n> = how many leading args are the subcommand (`scan source` = 2,
# `scan` = 1): the offline flags go right after them. On success returns 0 and
# sets HG_OSV_FB_RC (the scanner's exit code), HG_OSV_DB_EPOCH (the copy's
# date) and HG_OSV_DB_STALE (1 when a fresh copy could not be downloaded);
# <out> holds the scanner's output. On failure returns 1, <out> is emptied and
# HG_OSV_DB_NOTE says why in one line. Never prints.
hg_osv_fallback() {
  local out="$1" n="$2" tmp epoch now
  shift 2
  HG_OSV_FB_RC=""; HG_OSV_DB_EPOCH=""; HG_OSV_DB_STALE=0; HG_OSV_DB_NOTE=""
  mkdir -p "$(hg_osv_db_dir)" 2>/dev/null || :
  tmp="$(mktemp)" || return 1
  now="$(date +%s)"
  epoch="$(hg_osv_db_epoch)"
  # 1. a copy from the last 20 hours: fully offline, nothing downloaded
  if [ -n "$epoch" ] && [ $((now - epoch)) -lt "$HG_OSV_DB_FRESH_SECS" ] \
     && _hg_osv_try "$tmp" "$n" --offline -- "$@"; then
    HG_OSV_FB_RC="$_HG_RC"; HG_OSV_DB_EPOCH="$epoch"
    mv -f "$tmp" "$out"; return 0
  fi
  # 2. download (or update) the copy, then match against it
  if _hg_osv_try "$tmp" "$n" --offline-vulnerabilities --download-offline-databases -- "$@"; then
    HG_OSV_FB_RC="$_HG_RC"
    HG_OSV_DB_EPOCH="$(hg_osv_db_epoch newest)"; [ -n "$HG_OSV_DB_EPOCH" ] || HG_OSV_DB_EPOCH="$now"
    mv -f "$tmp" "$out"; return 0
  fi
  local dl_err="$_HG_ERRLINE"
  # 3. the download failed: an older copy, fully offline, its age said
  epoch="$(hg_osv_db_epoch)"
  if [ -n "$epoch" ] && _hg_osv_try "$tmp" "$n" --offline -- "$@"; then
    HG_OSV_FB_RC="$_HG_RC"; HG_OSV_DB_EPOCH="$epoch"; HG_OSV_DB_STALE=1
    mv -f "$tmp" "$out"; return 0
  fi
  rm -f "$tmp"; : > "$out"
  if [ -n "$epoch" ]; then
    HG_OSV_DB_NOTE="The local copy of the OSV database could not be used either${_HG_ERRLINE:+ ($_HG_ERRLINE)}."
  else
    HG_OSV_DB_NOTE="A local copy of the OSV database could not be downloaded either${dl_err:+ ($dl_err)}, and none was saved before."
  fi
  return 1
}
