#!/usr/bin/env bash
# osv-offline.test.sh — the fallback to a local copy of the OSV database when
# OSV's online API refuses this address or cannot be reached.
#
# Covers:
#   - bin/osv-offline.sh: which failures are "unreachable", the copy's date
#     line, the order fresh copy → download → older copy → fail
#   - osv-daily: a scan answered by the copy is a successful scan that says so
#     (done line, log, run file, state, report), and fails as before when no
#     copy can be had
#   - deps-audit (`hiveguard scan`): the same for one folder, and the record of
#     the last manual check
#   - hiveguard status: the line names the copy
#
# Fully offline: osv-scanner and curl are stubs; the stub decides by its flags
# (online / --offline / --download-offline-databases) and "downloads" by
# creating an all.zip under OSV_SCANNER_LOCAL_DB_CACHE_DIRECTORY. Isolated HOME;
# the real ~/.hiveguard and the launchd label are never touched.
#
# Usage: bash tests/osv-offline.test.sh
set -uo pipefail          # deliberately not -e: a failed check must not abort

HG="$(cd "$(dirname "$0")/.." && pwd)"
FIXERR="$HG/tests/fixtures/osv-refused-403.err"
FAILED=0
COUNT=0
check() {  # desc expected actual
  COUNT=$((COUNT + 1))
  if [ "$2" = "$3" ]; then
    printf 'ok   %s\n' "$1"
  else
    printf 'FAIL %s (expected: %s | got: %s)\n' "$1" "$2" "$3"
    FAILED=1
  fi
}
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }

. "$(dirname "${BASH_SOURCE[0]}")/sandbox.sh" || exit 1
hg_sandbox hg-test; T="$HG_SANDBOX"; trap 'hg_sandbox_cleanup' EXIT
export HOME="$T/home"; mkdir -p "$HOME/.hiveguard" "$T/stubs" "$T/proj/app/.git"
export HIVEGUARD_COMPROMISED_DOWNLOAD=0
export HIVEGUARD_CONFIG="$HOME/.hiveguard/config"           HIVEGUARD_MARKERS="$HOME/.hiveguard/osv-markers.tsv"
export HIVEGUARD_PAUSES="$HOME/.hiveguard/strict-pauses.tsv" HIVEGUARD_COVERAGE="$HOME/.hiveguard/osv-coverage.tsv"
export HIVEGUARD_STRICT_ATTEMPTS="$HOME/.hiveguard/strict-attempts.tsv"
export HIVEGUARD_STATE="$HOME/.hiveguard/osv-last-scan.json" HIVEGUARD_ACKS="$HOME/.hiveguard/osv-acks.json"
export HIVEGUARD_RUN="$HOME/.hiveguard/osv-run.json"         HIVEGUARD_SCAN_PID="$HOME/.hiveguard/osv-daily.pid"
export HIVEGUARD_REPORT_OPENED="$HOME/.hiveguard/osv-report-opened" HIVEGUARD_APP_PID="$HOME/.hiveguard/menubar.pid"
export HIVEGUARD_MANUAL_SCAN="$HOME/.hiveguard/manual-scan.json"
export HIVEGUARD_SCHED_PLIST="$T/sched.plist"
export HIVEGUARD_TOOL_PATH="$T/stubs"
export HIVEGUARD_BIN="$HG/bin/hiveguard"
export HIVEGUARD_OSV_DB="$T/osvdb"
printf 'mark_finder=0\n' > "$HIVEGUARD_CONFIG"
: > "$T/proj/app/package-lock.json"
LOG="$HOME/.hiveguard/osv-daily.log"
REPORT="$HOME/.hiveguard/osv-projects.html"
CALLS="$T/calls.log"

# osv-scanner: one line per call in $CALLS: "<mode> <dbdir> | <all args>".
#   online:   STUB_ONLINE = network | refused | other | ok
#   download: STUB_DL = ok (writes <dbdir>/osv-scalibr/npm/all.zip) | fail
#   offline:  STUB_OFF = ok | fail; ok needs an all.zip in <dbdir>
# A successful answer prints JSON (osv-daily) or the "TABLE-<mode>" marker
# (deps-audit, no --format) and exits STUB_RC (default 0).
cat > "$T/stubs/osv-scanner" <<EOF
#!/bin/sh
mode=online
for a in "\$@"; do
  case "\$a" in
    --download-offline-databases) mode=download ;;
    --offline) [ "\$mode" = online ] && mode=offline ;;
  esac
done
echo "\$mode \${OSV_SCANNER_LOCAL_DB_CACHE_DIRECTORY:-unset} | \$*" >> '$CALLS'
answer() {
  case " \$* " in *" --format json "*) echo '{"results":[]}' ;; *) echo "TABLE-\$mode" ;; esac
  exit "\${STUB_RC:-0}"
}
case "\$mode" in
  online)
    case "\${STUB_ONLINE:-ok}" in
      network) echo 'Post "https://api.osv.dev/v1/querybatch": dial tcp: lookup api.osv.dev: no such host' >&2; exit 127 ;;
      refused) cat '$FIXERR' >&2; exit 127 ;;
      other)   echo "something else broke" >&2; exit 127 ;;
      *)       answer "\$@" ;;
    esac ;;
  download)
    if [ "\${STUB_DL:-ok}" = ok ]; then
      mkdir -p "\$OSV_SCANNER_LOCAL_DB_CACHE_DIRECTORY/osv-scalibr/npm"
      echo zip > "\$OSV_SCANNER_LOCAL_DB_CACHE_DIRECTORY/osv-scalibr/npm/all.zip"
      answer "\$@"
    fi
    echo 'Get "https://osv-vulnerabilities.storage.googleapis.com/npm/all.zip": dial tcp: lookup osv-vulnerabilities.storage.googleapis.com: no such host' >&2
    exit 127 ;;
  offline)
    if [ "\${STUB_OFF:-ok}" = ok ] && [ -f "\$OSV_SCANNER_LOCAL_DB_CACHE_DIRECTORY/osv-scalibr/npm/all.zip" ]; then
      answer "\$@"
    fi
    echo "no local database for ecosystem npm" >&2; exit 127 ;;
esac
EOF
# curl: the address family probe after a refusal; IPv4 refused, IPv6 answers
cat > "$T/stubs/curl" <<'EOF'
#!/bin/sh
for a in "$@"; do case "$a" in -4) printf 403; exit 0 ;; -6) printf 200; exit 0 ;; esac; done
printf 000; exit 7
EOF
for s in terminal-notifier osascript open launchctl; do printf '#!/bin/sh\nexit 0\n' > "$T/stubs/$s"; done
chmod +x "$T"/stubs/*

modes() { if [ -f "$CALLS" ]; then cut -d' ' -f1 "$CALLS" | paste -sd' ' -; fi; }
reset_calls() { rm -f "$CALLS"; }
age_db() {  # <days> — make the copy that many days old
  touch -t "$(date -r $(( $(date +%s) - $1 * 86400 )) '+%Y%m%d%H%M.%S')" "$HIVEGUARD_OSV_DB/osv-scalibr/npm/all.zip"
}
zip_epoch() { stat -f %m "$HIVEGUARD_OSV_DB/osv-scalibr/npm/all.zip"; }
today="$(date '+%Y-%m-%d')"
daily() { "$HG/bin/osv-daily" "$T/proj" </dev/null 2>/dev/null; }
scan() { (cd "$T/proj" && PATH="$T/stubs:$PATH" "$HG/bin/deps-audit" --no-refresh 2>&1 </dev/null); }

# --- A. the helper ----------------------------------------------------------
H() { PATH="$T/stubs:/usr/bin:/bin" bash -c ". '$HG/bin/osv-refusal.sh'; . '$HG/bin/osv-offline.sh'; $1"; }
printf 'Post "https://api.osv.dev/v1/querybatch": dial tcp: lookup api.osv.dev: no such host\n' > "$T/net.err"
printf 'Scanned x\nfailed to parse package-lock.json: unexpected EOF\n' > "$T/parse.err"
printf 'Post "https://api.osv.dev/v1/querybatch": context deadline exceeded (Client.Timeout exceeded)\n' > "$T/timeout.err"
check "A1 the 403 refusal is unreachable" yes "$(H "hg_osv_unreachable '$FIXERR' && echo yes || echo no")"
check "A2 a DNS failure is unreachable" yes "$(H "hg_osv_unreachable '$T/net.err' && echo yes || echo no")"
check "A3 a timeout is unreachable" yes "$(H "hg_osv_unreachable '$T/timeout.err' && echo yes || echo no")"
check "A4 a broken lockfile is not" no "$(H "hg_osv_unreachable '$T/parse.err' && echo yes || echo no")"
check "A5 a missing file is not" no "$(H "hg_osv_unreachable '$T/none.err' && echo yes || echo no")"
now="$(date +%s)"
check "A6 date line, today" "checked against a local copy of the OSV database from $today" "$(H "hg_osv_db_line $now")"
e3=$((now - 3 * 86400))
check "A7 date line, 3 days old" "checked against a local copy of the OSV database from $(date -r $e3 '+%Y-%m-%d'), 3 days old" \
  "$(H "hg_osv_db_line $e3")"
check "A8 default folder" "$HOME/.hiveguard/osv-db" "$(HIVEGUARD_OSV_DB='' H 'hg_osv_db_dir')"
check "A9 no copy: no date" "" "$(H 'hg_osv_db_epoch')"
check "A10 bash -n" ok "$(bash -n "$HG/bin/osv-offline.sh" && echo ok)"

# --- B. osv-daily -----------------------------------------------------------
# B1: no copy yet, the API unreachable → the copy is downloaded and used
reset_calls
out="$(STUB_ONLINE=network daily)"; rc=$?
check "B1 exit 0" 0 "$rc"
check "B1 calls: online, then download" "online download" "$(modes)"
check "B1 the copy lives in HIVEGUARD_OSV_DB" 1 "$(grep -c "^download $HIVEGUARD_OSV_DB |" "$CALLS")"
check "B1 offline flags right after 'scan source'" 1 \
  "$(grep -c '| scan source --offline-vulnerabilities --download-offline-databases --recursive --format json' "$CALLS")"
check "B1 run file: ok, from the copy" "true local_copy $(zip_epoch)" \
  "$(jq -r '.ok, .vuln_db.source, .vuln_db.local_copy_epoch' "$HIVEGUARD_RUN" | paste -sd' ' -)"
check "B1 state: from the copy, fresh" "local_copy false" \
  "$(jq -r '.vuln_db.source, .vuln_db.fresh_copy_failed' "$HIVEGUARD_STATE" | paste -sd' ' -)"
check "B1 done line names the copy" \
  "⚠ checked against a local copy of the OSV database from $today, not against OSV's online service: advisories published after that are not covered." \
  "$(printf '%s\n' "$out" | tail -n 1)"
check "B1 log names the copy" 1 "$(tail -n 1 "$LOG" | grep -c " db=local:$today → ")"
check "B1 report names the copy" 1 "$(grep -c "against <b>a local copy of the OSV database from $today</b>" "$REPORT")"
check "B1 coverage written (a real scan)" 1 "$(grep -c "$T/proj" "$HIVEGUARD_COVERAGE" 2>/dev/null || echo 0)"
cp "$REPORT" "$T/b1.html"
"$HG/bin/osv-daily" --render >/dev/null 2>&1 </dev/null
check "B1 --render keeps the copy's line" 1 "$(grep -c "against <b>a local copy of the OSV database from $today</b>" "$REPORT")"
check "B1 --render reproduces the report" same "$(cmp -s "$T/b1.html" "$REPORT" && echo same || echo differ)"

# B2: a copy from the last 20 hours → used fully offline, nothing downloaded
reset_calls
out="$(STUB_ONLINE=network daily)"
check "B2 calls: online, then offline only" "online offline" "$(modes)"
check "B2 --offline right after 'scan source'" 1 "$(grep -c '| scan source --offline --recursive --format json' "$CALLS")"
check "B2 run file: ok, from the copy" "true local_copy" "$(jq -r '.ok, .vuln_db.source' "$HIVEGUARD_RUN" | paste -sd' ' -)"

# B3: an older copy → downloaded again
age_db 3; reset_calls
STUB_ONLINE=network daily >/dev/null
check "B3 old copy: online, then download" "online download" "$(modes)"
check "B3 the copy is today's again" "$today" "$(date -r "$(jq -r '.vuln_db.local_copy_epoch' "$HIVEGUARD_RUN")" '+%Y-%m-%d')"

# B4: an older copy and the download fails → the older copy, its age said
age_db 3; e_old="$(zip_epoch)"; reset_calls
out="$(STUB_ONLINE=network STUB_DL=fail daily)"; rc=$?
check "B4 exit 0" 0 "$rc"
check "B4 calls: online, download, offline" "online download offline" "$(modes)"
check "B4 run file: the older copy" "true local_copy $e_old" \
  "$(jq -r '.ok, .vuln_db.source, .vuln_db.local_copy_epoch' "$HIVEGUARD_RUN" | paste -sd' ' -)"
check "B4 state: a fresh copy failed" true "$(jq -r '.vuln_db.fresh_copy_failed' "$HIVEGUARD_STATE")"
check "B4 done line: date, age, no fresh copy" \
  "⚠ checked against a local copy of the OSV database from $(date -r "$e_old" '+%Y-%m-%d'), 3 days old (a fresh copy could not be downloaded), not against OSV's online service: advisories published after that are not covered." \
  "$(printf '%s\n' "$out" | tail -n 1)"
check "B4 report: a fresh copy could not be downloaded" 1 "$(grep -c 'a fresh copy could not be downloaded' "$REPORT")"
check "B4 status names the copy and its age" 1 \
  "$("$HG/bin/hiveguard" status 2>/dev/null | head -n 1 | grep -c "— checked against a local copy of the OSV database from $(date -r "$e_old" '+%Y-%m-%d'), 3 days old$")"
check "B4 status: protection fine for a 3-day-old copy" 0 \
  "$("$HG/bin/hiveguard" status 2>/dev/null | grep -c 'local copy of the OSV database 3 days old')"

# B5: the copy is there but cannot be used and cannot be downloaded → fails as before
reset_calls; cp "$HIVEGUARD_STATE" "$T/state.bak"
out="$(STUB_ONLINE=network STUB_DL=fail STUB_OFF=fail daily)"; rc=$?
check "B5 exit 0" 0 "$rc"
check "B5 run file: failed, no database" "false 127 null" "$(jq -r '.ok, .rc, .vuln_db' "$HIVEGUARD_RUN" | paste -sd' ' -)"
check "B5 state kept" same "$(cmp -s "$T/state.bak" "$HIVEGUARD_STATE" && echo same || echo differ)"
check "B5 printed: the online error, then why the copy did not help" \
  "✖ scan failed (rc=127, osv-scanner's code for a general error) — previous report and state kept
  Post \"https://api.osv.dev/v1/querybatch\": dial tcp: lookup api.osv.dev: no such host
  The local copy of the OSV database could not be used either (no local database for ecosystem npm)." "$out"
check "B5 run file error: online error first" 'Post "https://api.osv.dev/v1/querybatch": dial tcp: lookup api.osv.dev: no such host' \
  "$(jq -r '.error' "$HIVEGUARD_RUN" | head -n 1)"

# B6: no copy at all and the download fails → fails as before, says none was saved
rm -rf "$HIVEGUARD_OSV_DB"; reset_calls
out="$(STUB_ONLINE=network STUB_DL=fail daily)"
check "B6 calls: online, download" "online download" "$(modes)"
check "B6 run file: failed" "false null" "$(jq -r '.ok, .vuln_db' "$HIVEGUARD_RUN" | paste -sd' ' -)"
check "B6 printed: none was saved" 1 "$(printf '%s\n' "$out" | grep -c '^  A local copy of the OSV database could not be downloaded either (Get .*no such host), and none was saved before\.$')"

# B7: another failure (not the API) → no second run
reset_calls
STUB_ONLINE=other daily >/dev/null
check "B7 another failure: online only" "online" "$(modes)"

# B8: the 403 refusal → the copy is used too
reset_calls
out="$(STUB_ONLINE=refused daily)"
check "B8 refusal: online, then download" "online download" "$(modes)"
check "B8 refusal: run file ok from the copy" "true local_copy" "$(jq -r '.ok, .vuln_db.source' "$HIVEGUARD_RUN" | paste -sd' ' -)"
check "B8 refusal: no HTML printed" 0 "$(printf '%s\n' "$out" | grep -c -E '<|\{margin')"

# B9: the online service answers → no copy involved, online everywhere
reset_calls
out="$(daily)"
check "B9 online: one call" "online" "$(modes)"
check "B9 online: run file and state say online" "online online" \
  "$(jq -r '.vuln_db.source' "$HIVEGUARD_RUN" "$HIVEGUARD_STATE" | paste -sd' ' -)"
check "B9 online: no copy line" 0 "$(printf '%s\n' "$out" | grep -c 'local copy')"
check "B9 online: report says the OSV database" 1 "$(grep -c 'against the OSV database\.' "$REPORT")"
check "B9 online: log has no db=" 0 "$(tail -n 1 "$LOG" | grep -c ' db=')"

# --- C. deps-audit (hiveguard scan) -----------------------------------------
rm -rf "$HIVEGUARD_OSV_DB"; reset_calls; rm -f "$HIVEGUARD_MANUAL_SCAN"
out="$(STUB_ONLINE=network scan)"; rc=$?
check "C1 exit 0" 0 "$rc"
check "C1 calls: online, download" "online download" "$(modes)"
check "C1 offline flags right after 'scan'" 1 "$(grep -c '| scan --offline-vulnerabilities --download-offline-databases --recursive ' "$CALLS")"
check "C1 the copy's table is shown" 1 "$(printf '%s\n' "$out" | grep -c -x 'TABLE-download')"
check "C1 says why" 1 "$(printf '%s\n' "$out" | grep -c -x "  OSV's online service could not be reached; checking against a local copy of the OSV database instead…")"
check "C1 per-folder line" 1 "$(printf '%s\n' "$out" | grep -c -x "  ⚠ checked against a local copy of the OSV database from $today, not against the online service.")"
check "C1 closing line" "⚠ checked against a local copy of the OSV database from $today, not against OSV's online service: advisories published after that are not covered." \
  "$(printf '%s\n' "$out" | tail -n 1)"
check "C1 record: ok, from the copy" "true 0 local_copy $(zip_epoch) $(zip_epoch)" \
  "$(jq -r '.ok, .rc, .vuln_db.source, .vuln_db.local_copy_epoch, .folders[0].local_copy_epoch' "$HIVEGUARD_MANUAL_SCAN" | paste -sd' ' -)"
check "C1 status names the copy" 1 \
  "$("$HG/bin/hiveguard" status 2>/dev/null | grep '^Last manual check' | grep -c "— checked against a local copy of the OSV database from $today$")"

reset_calls
out="$(STUB_ONLINE=network STUB_RC=1 scan)"; rc=$?
check "C2 fresh copy, findings: exit 0, rc 1 kept" "0 1" "$rc $(jq -r '.rc' "$HIVEGUARD_MANUAL_SCAN")"
check "C2 fresh copy: --offline right after 'scan'" 1 "$(grep -c '| scan --offline --recursive ' "$CALLS")"

age_db 5; reset_calls
out="$(STUB_ONLINE=network STUB_DL=fail scan)"; rc=$?
check "C3 old copy, download fails: exit 0" 0 "$rc"
check "C3 the age is said" 1 "$(printf '%s\n' "$out" | grep -c ', 5 days old (a fresh copy could not be downloaded), not against the online service\.$')"

rm -rf "$HIVEGUARD_OSV_DB"; reset_calls
out="$(STUB_ONLINE=refused STUB_DL=fail scan)"; rc=$?
check "C4 refused, nothing works: exit 1" 1 "$rc"
check "C4 refusal said" 1 "$(printf '%s\n' "$out" | grep -c -F '  OSV refused this network address (HTTP 403 from api.osv.dev).')"
check "C4 why the copy did not help" 1 "$(printf '%s\n' "$out" | grep -c '^  A local copy of the OSV database could not be downloaded either')"
check "C4 not checked" 1 "$(printf '%s\n' "$out" | grep -c -x -F '✖ not checked: osv-scanner could not finish (see above).')"
check "C4 no HTML" 0 "$(printf '%s\n' "$out" | grep -c -E '<|\{margin')"
check "C4 record: failed" "false" "$(jq -r '.ok' "$HIVEGUARD_MANUAL_SCAN")"

reset_calls
out="$(scan)"; rc=$?
check "C5 online: exit 0, one call" "0 online" "$rc $(modes)"
check "C5 online: no copy line" 0 "$(printf '%s\n' "$out" | grep -c 'local copy')"
check "C5 online: record says online" '{"source":"online","local_copy_epoch":null}' "$(jq -c '.vuln_db' "$HIVEGUARD_MANUAL_SCAN")"

reset_calls
out="$(STUB_ONLINE=other scan)"; rc=$?
check "C6 another failure: exit 1, no second run" "1 online" "$rc $(modes)"

echo
if [ "$FAILED" = 0 ]; then echo "all osv-offline checks passed ($COUNT)"; else echo "osv-offline: FAILURES above"; exit 1; fi
