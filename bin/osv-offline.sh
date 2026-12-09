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
# Checked with osv-scanner 2.7.1 on a clean macOS VM (8 Dec 2026): an
# ecosystem missing from the copy, a damaged zip and a failed download all end
# the run with exit 127 and a line on stderr (HG_OSV_DB_ERR_RE below); the
# whole run fails, it does not skip that ecosystem.
#
# The order (hg_osv_fallback): a copy of every ecosystem this scan needs,
# downloaded in the last 20 hours, is used as is, fully offline; otherwise the
# copy is downloaded fresh; if that fails too, an older copy is used fully
# offline and its age is said. With no copy at all the scan fails as it did
# before. A result from the copy is never shown as an online one: every caller
# says "checked against a local copy of the OSV database from <date>", the date
# of the oldest file of the copy the scan used. One scan at a time works on the
# copy (a lock folder, see _hg_osv_lock).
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

# What osv-scanner 2.7.1 prints on stderr when the local copy could not be
# used (all with exit 127, see above): "could not load db for PyPI ecosystem:
# unable to fetch OSV database: no offline version of the OSV database is
# available" (ecosystem missing), "could not read OSV database archive: zip:
# not a valid zip file" (damaged), "could not retrieve OSV database archive:
# Get …" (download failed). A run that says any of this is never taken as an
# answer, whatever its exit code: a scan that left an ecosystem out must not
# read as "no known issues".
HG_OSV_DB_ERR_RE='local database|could not load db|offline version of the OSV database|could not read OSV database archive|zip:'

# _hg_osv_eco_of <file name> — the ecosystem of a lockfile or manifest, spelt
# as osv-scanner names its folder in the copy (<dir>/osv-scalibr/<Ecosystem>).
# Names from docs/supported_languages_and_lockfiles.md; anything else: nothing.
_hg_osv_eco_of() {
  case "$1" in
    package-lock.json|npm-shrinkwrap.json|yarn.lock|pnpm-lock.yaml|bun.lock) echo npm ;;
    requirements*.txt|poetry.lock|Pipfile.lock|pdm.lock|uv.lock|pylock.toml) echo PyPI ;;
    go.mod) echo Go ;;
    Cargo.lock) echo crates.io ;;
    Gemfile.lock|gems.locked) echo RubyGems ;;
    composer.lock) echo Packagist ;;
    pom.xml|gradle.lockfile|buildscript-gradle.lockfile) echo Maven ;;
    pubspec.lock) echo Pub ;;
    mix.lock) echo Hex ;;
    packages.lock.json) echo NuGet ;;
    renv.lock) echo CRAN ;;
    conan.lock) echo ConanCenter ;;
  esac
}

# hg_osv_needed_ecos <scanner args…> — the ecosystems this scan needs from the
# copy, one per line, sorted. Every existing folder among the args is walked
# for the names above; folders named in HG_OSV_PRUNE (space separated) are
# skipped, as the scan skips them. Empty when nothing is recognised: the
# callers then count every file of the copy. A miss here is safe: the scanner
# fails on an ecosystem missing from the copy (HG_OSV_DB_ERR_RE), and a date
# taken from fewer files can only be later than the oldest of all of them.
hg_osv_needed_ecos() {
  local a skip=0 p pr=()
  for p in ${HG_OSV_PRUNE:-.git node_modules .venv venv .cache .Trash Library}; do
    if [ "${#pr[@]}" -gt 0 ]; then pr+=(-o); fi
    pr+=(-name "$p")
  done
  for a in "$@"; do
    if [ "$skip" = 1 ]; then skip=0; continue; fi
    case "$a" in
      --format|--experimental-exclude|--config|--output|--lockfile|-L) skip=1; continue ;;
      -*) continue ;;
    esac
    if [ -d "$a" ]; then
      find "$a" \( -type d \( "${pr[@]}" \) -prune \) -o -type f -print 2>/dev/null || :
    elif [ -f "$a" ]; then
      printf '%s\n' "$a"
    fi
  done | while IFS= read -r p; do _hg_osv_eco_of "${p##*/}"; done | sort -u
}

# _hg_osv_db_mtimes — the modification time (epoch) of each all.zip of the
# copy this scan uses, one per line: the ecosystems in _HG_OSV_ECOS (set by
# hg_osv_fallback), or every one when that is empty. Nothing without a copy.
_hg_osv_db_mtimes() {
  local dir e
  dir="$(hg_osv_db_dir)"
  [ -d "$dir" ] || return 0
  if [ -n "${_HG_OSV_ECOS:-}" ]; then
    while IFS= read -r e; do
      if [ -n "$e" ] && [ -f "$dir/osv-scalibr/$e/all.zip" ]; then
        stat -f %m "$dir/osv-scalibr/$e/all.zip" 2>/dev/null || :
      fi
    done <<< "$_HG_OSV_ECOS"
    return 0
  fi
  find "$dir" -maxdepth 4 -type f -name all.zip -exec stat -f %m {} \; 2>/dev/null || :
}

# _hg_osv_db_complete — 0 when the copy holds every ecosystem this scan needs
# (none known: when it holds any file at all).
_hg_osv_db_complete() {
  local dir e
  dir="$(hg_osv_db_dir)"
  if [ -z "${_HG_OSV_ECOS:-}" ]; then
    [ -n "$(_hg_osv_db_mtimes)" ]; return
  fi
  while IFS= read -r e; do
    if [ -n "$e" ] && [ ! -f "$dir/osv-scalibr/$e/all.zip" ]; then return 1; fi
  done <<< "$_HG_OSV_ECOS"
  return 0
}

# hg_osv_db_epoch [oldest|newest] — when the part of the copy this scan uses
# was downloaded: oldest (default; the honest age of what was used) or newest
# file. Empty when there is no copy.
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
# 0 when it answered (exit 0/1/128, and output for 0/1) and said nothing about
# the copy failing (HG_OSV_DB_ERR_RE, checked first, whatever the exit code).
# Sets _HG_RC and _HG_ERRLINE (the copy's error line when there is one, else
# the first line of stderr).
_hg_osv_try() {
  local out="$1" n="$2" err flags=() dberr=0 pick
  shift 2
  while [ "$1" != "--" ]; do flags+=("$1"); shift; done
  shift
  err="$(mktemp)" || return 1
  _HG_RC=0
  OSV_SCANNER_LOCAL_DB_CACHE_DIRECTORY="$(hg_osv_db_dir)" \
    osv-scanner "${@:1:$n}" "${flags[@]}" "${@:$((n + 1))}" > "$out" 2> "$err" || _HG_RC=$?
  pick='^'
  if grep -v -E '^(Starting filesystem walk|Scanned )' "$err" 2>/dev/null | grep -q -E -e "$HG_OSV_DB_ERR_RE"; then
    dberr=1; pick="$HG_OSV_DB_ERR_RE"
  fi
  _HG_ERRLINE="$(grep -v -E '^(Starting filesystem walk|Scanned |End status:)' "$err" | grep -v -E '^[[:space:]]*$' \
    | grep -E -e "$pick" | head -n 1 | LC_ALL=C tr -d '\000-\010\013-\037\177' \
    | sed -e 's/ body=.*//' -e 's/^Error during extraction: ([^)]*) //' | cut -c1-200)" \
    || _HG_ERRLINE=""
  rm -f "$err"
  [ "$dberr" = 0 ] || return 1
  case "$_HG_RC" in
    0|1) [ -s "$out" ] ;;
    128) return 0 ;;
    *) return 1 ;;
  esac
}

# The copy is shared by every hiveguard scan (the daily one, `hiveguard scan`
# in several terminals): one at a time downloads into it or reads it. The lock
# is a folder, <dir>/.lock (mkdir is atomic), holding the owner's pid. A lock
# whose owner is gone, one with no pid after 30 s, or one older than
# HIVEGUARD_OSV_DB_LOCK_STALE seconds (default 7200: far past any real
# download) is taken over. A scan waits at most HIVEGUARD_OSV_DB_LOCK_WAIT
# seconds (default 600), then uses the copy as it is without downloading; if
# that does not work the folder is "not checked", never a guess.
_hg_osv_lock() {
  local lock="$1/.lock" ticks=0 max pid age
  max=$(( ${HIVEGUARD_OSV_DB_LOCK_WAIT:-600} * 5 ))
  while ! mkdir "$lock" 2>/dev/null; do
    [ -d "$1" ] || return 1
    pid="$(cat "$lock/pid" 2>/dev/null)" || pid=""
    age=$(( $(date +%s) - $(stat -f %m "$lock" 2>/dev/null || date +%s) ))
    if { [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; } \
       || [ "$age" -gt "${HIVEGUARD_OSV_DB_LOCK_STALE:-7200}" ] \
       || { [ -z "$pid" ] && [ "$age" -gt 30 ]; }; then
      # moved aside first: two scans taking over at once cannot remove the
      # lock the other one has just made
      if mv "$lock" "$lock.stale.$$" 2>/dev/null; then rm -rf "$lock.stale.$$"; fi
      continue
    fi
    [ "$ticks" -lt "$max" ] || return 1
    sleep 0.2
    ticks=$((ticks + 1))
  done
  echo "$$" > "$lock/pid"
}
_hg_osv_unlock() {
  if [ "$(cat "$1/.lock/pid" 2>/dev/null)" = "$$" ]; then rm -rf "$1/.lock"; fi
  return 0
}

# hg_osv_fallback <out> <n> <scanner args…> — scan again against the local
# copy. <n> = how many leading args are the subcommand (`scan source` = 2,
# `scan` = 1): the offline flags go right after them. On success returns 0 and
# sets HG_OSV_FB_RC (the scanner's exit code), HG_OSV_DB_EPOCH (the date of
# the oldest file of the copy this scan used) and HG_OSV_DB_STALE (1 when a
# fresh copy could not be downloaded); <out> holds the scanner's output. On
# failure returns 1, <out> is emptied and HG_OSV_DB_NOTE says why in one line.
# Never prints.
hg_osv_fallback() {
  local out="$1" n="$2" dir rc=0
  shift 2
  HG_OSV_FB_RC=""; HG_OSV_DB_EPOCH=""; HG_OSV_DB_STALE=0; HG_OSV_DB_NOTE=""
  dir="$(hg_osv_db_dir)"
  mkdir -p "$dir" 2>/dev/null || :
  _HG_OSV_ECOS="$(hg_osv_needed_ecos "${@:$((n + 1))}")" || _HG_OSV_ECOS=""
  if _hg_osv_lock "$dir"; then
    _hg_osv_fallback_steps "$out" "$n" 1 "$@" || rc=$?
    _hg_osv_unlock "$dir"
  else
    _hg_osv_fallback_steps "$out" "$n" 0 "$@" || rc=$?
  fi
  return "$rc"
}

# _hg_osv_fallback_steps <out> <n> <locked 1|0> <scanner args…> — the three
# steps; without the lock only the copy as it is (no download).
_hg_osv_fallback_steps() {
  local out="$1" n="$2" locked="$3" tmp epoch now dl_err="" e zdir
  shift 3
  _HG_ERRLINE=""
  tmp="$(mktemp)" || return 1
  now="$(date +%s)"
  zdir="$(hg_osv_db_dir)/osv-scalibr"
  epoch="$(hg_osv_db_epoch)"
  # 1. every ecosystem this scan needs, from the last 20 hours: fully
  #    offline, nothing downloaded
  if [ "$locked" = 1 ] && [ -n "$epoch" ] && _hg_osv_db_complete \
     && [ $((now - epoch)) -lt "$HG_OSV_DB_FRESH_SECS" ] \
     && _hg_osv_try "$tmp" "$n" --offline -- "$@"; then
    HG_OSV_FB_RC="$_HG_RC"; HG_OSV_DB_EPOCH="$epoch"
    mv -f "$tmp" "$out"; return 0
  fi
  # 2. download (or update) the copy, then match against it. osv-scanner
  #    downloads a zip only when it differs from the one on disk, and fails
  #    the run when it cannot (HG_OSV_DB_ERR_RE): after a good run every
  #    needed zip is current, so each is stamped with now and the date said is
  #    the oldest of them.
  if [ "$locked" = 1 ]; then
    if _hg_osv_try "$tmp" "$n" --offline-vulnerabilities --download-offline-databases -- "$@"; then
      HG_OSV_FB_RC="$_HG_RC"
      if [ -n "${_HG_OSV_ECOS:-}" ]; then
        while IFS= read -r e; do
          if [ -f "$zdir/$e/all.zip" ]; then touch "$zdir/$e/all.zip" 2>/dev/null || :; fi
        done <<< "$_HG_OSV_ECOS"
      fi
      HG_OSV_DB_EPOCH="$(hg_osv_db_epoch)"; [ -n "$HG_OSV_DB_EPOCH" ] || HG_OSV_DB_EPOCH="$now"
      mv -f "$tmp" "$out"; return 0
    fi
    dl_err="$_HG_ERRLINE"
  fi
  # 3. no download (it failed, or another scan held the copy too long): the
  #    copy as it is, fully offline, its age said
  epoch="$(hg_osv_db_epoch)"
  if [ -n "$epoch" ] && _hg_osv_try "$tmp" "$n" --offline -- "$@"; then
    HG_OSV_FB_RC="$_HG_RC"; HG_OSV_DB_EPOCH="$epoch"
    if [ "$locked" = 1 ] || [ $((now - epoch)) -ge "$HG_OSV_DB_FRESH_SECS" ]; then HG_OSV_DB_STALE=1; fi
    mv -f "$tmp" "$out"; return 0
  fi
  rm -f "$tmp"; : > "$out"
  if [ "$locked" = 0 ]; then
    HG_OSV_DB_NOTE="Another hiveguard scan was updating the local copy of the OSV database and did not finish in time${_HG_ERRLINE:+; the copy as it is could not be used ($_HG_ERRLINE)}."
  elif [ -n "$epoch" ]; then
    HG_OSV_DB_NOTE="The local copy of the OSV database could not be used either${_HG_ERRLINE:+ ($_HG_ERRLINE)}."
  else
    HG_OSV_DB_NOTE="A local copy of the OSV database could not be downloaded either${dl_err:+ ($dl_err)}, and none was saved before."
  fi
  return 1
}
