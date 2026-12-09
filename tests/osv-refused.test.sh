#!/usr/bin/env bash
# osv-refused.test.sh — OSV refusing the network address (HTTP 403 from
# api.osv.dev, Google's HTML error page on the scanner's stderr).
#
# Covers:
#   - bin/osv-refusal.sh: recognising the refusal, the plain message, and the
#     address family probe (one fixed lodash query over -4 and over -6)
#   - osv-daily: the FAILED log line, osv-run.json's error and the printed
#     lines say the refusal plainly, never the HTML; the probe runs only after
#     a recognised refusal
#   - deps-audit (`hiveguard scan`): a refusal is reported and the run ends
#     with exit 1 instead of "done"
#
# Fully offline: osv-scanner and curl are stubs on HIVEGUARD_TOOL_PATH / PATH;
# the stderr fixture is the shape the real scanner printed on 2 to 5 Dec 2026.
# Isolated HOME; the real ~/.hiveguard and the launchd label are never touched.
#
# Usage: bash tests/osv-refused.test.sh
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
export HIVEGUARD_SCHED_PLIST="$T/sched.plist"
export HIVEGUARD_TOOL_PATH="$T/stubs"
export HIVEGUARD_BIN="$HG/bin/hiveguard"
printf 'mark_finder=0\n' > "$HIVEGUARD_CONFIG"
: > "$T/proj/app/package-lock.json"
LOG="$HOME/.hiveguard/osv-daily.log"
# Near misses of the refusal, built from the real page: the same 403 page for
# a path outside the OSV API, and Google's 429 page for an OSV API path.
NONV1ERR="$T/nonv1-403.err"; V1429ERR="$T/v1-429.err"
sed 's#<code>/v1/querybatch</code>#<code>/static/robot.png</code>#' "$FIXERR" > "$NONV1ERR"
sed -e 's#status="403 Forbidden"#status="429 Too Many Requests"#' -e 's#Error 403 (Forbidden)#Error 429 (Too Many Requests)#' \
  -e 's#<b>403\.</b>#<b>429.</b>#' "$FIXERR" > "$V1429ERR"

# osv-scanner: STUB_MODE=refused (the 403 page, exit 127), ok (empty result,
# exit 0) or other (a plain failure, exit 127).
cat > "$T/stubs/osv-scanner" <<EOF
#!/bin/sh
case "\${STUB_MODE:-ok}" in
  refused) cat '$FIXERR' >&2; exit 127 ;;
  other)   echo "Scanned x and found 1 packages" >&2; echo "something else broke" >&2; exit 127 ;;
  nonv1)   cat '$NONV1ERR' >&2; exit 127 ;;
  ctrl)    printf 'bad \033[31mred\033[0m del\177 end\n' >&2; exit 127 ;;
  nosrc)   echo "No package sources found" >&2; exit 128 ;;
  *)       echo '{"results":[]}'; exit 0 ;;
esac
EOF
# curl: answers STUB_V4 / STUB_V6 (an HTTP code; 000 = not reached) and logs
# every call's arguments, one call per block ending in "--".
cat > "$T/stubs/curl" <<EOF
#!/bin/sh
for a in "\$@"; do printf '%s\n' "\$a" >> '$T/curl.log'; done
echo -- >> '$T/curl.log'
code=000
for a in "\$@"; do
  case "\$a" in -4) code="\${STUB_V4:-200}" ;; -6) code="\${STUB_V6:-200}" ;; esac
done
printf '%s' "\$code"
[ "\$code" = 000 ] && exit 7
exit 0
EOF
for s in terminal-notifier osascript open launchctl; do printf '#!/bin/sh\nexit 0\n' > "$T/stubs/$s"; done
chmod +x "$T"/stubs/*
curl_calls() { if [ -f "$T/curl.log" ]; then grep -c -x -e -- "$T/curl.log"; else echo 0; fi; }

MSG="OSV refused this network address (HTTP 403 from api.osv.dev). This usually comes from a VPN or proxy exit address: turn it off or exclude api.osv.dev, then run again."
QUERY='{"package":{"name":"lodash","ecosystem":"npm"},"version":"4.17.20"}'

# --- A. the helper ----------------------------------------------------------
H() {  # run a snippet with the helper sourced, PATH = stubs + system
  PATH="$T/stubs:/usr/bin:/bin" bash -c ". '$HG/bin/osv-refusal.sh'; $1"
}
check "A1 the real stderr is a refusal" yes "$(H "hg_osv_refused '$FIXERR' && echo yes || echo no")"
# Google's page for a path outside the OSV API (/v1/): a 403, but not OSV's.
check "A2 a 403 page for a non-/v1/ path is not a refusal" no "$(H "hg_osv_refused '$NONV1ERR' && echo yes || echo no")"
# Google's page for an OSV API path, but a rate limit (429), not a 403.
check "A3 a 429 page for a /v1/ path is not a refusal" no "$(H "hg_osv_refused '$V1429ERR' && echo yes || echo no")"
check "A4 a missing file is not a refusal" no "$(H "hg_osv_refused '$T/none.err' && echo yes || echo no")"
# The last five lines only (what osv-run.json kept before this fix).
tail -n 5 "$FIXERR" > "$T/tail.err"
check "A5 the HTML tail alone is a refusal" yes "$(H "hg_osv_refused '$T/tail.err' && echo yes || echo no")"
check "A6 the message" "$MSG" "$(H hg_osv_refused_msg)"

rm -f "$T/curl.log"
check "A7 probe: IPv6 answers, IPv4 refuses" "Over IPv6 OSV answers; over IPv4 it refuses." \
  "$(STUB_V4=403 STUB_V6=200 H hg_osv_probe)"
check "A8 probe: two curl calls" 2 "$(curl_calls)"
check "A9 probe: first call is -4, second -6" "-4 -6" \
  "$(grep -x -E -e '-4|-6' "$T/curl.log" | paste -sd' ' -)"
check "A10 probe: the fixed query is the only data sent" "$QUERY $QUERY" \
  "$(grep -A1 -x -e '--data' "$T/curl.log" | grep -v -x -e '--data' -e '--' | paste -sd' ' -)"
# curl reads ~/.curlrc unless -q is its very first argument; the address
# family flag comes right after it, exactly one per call. Prints
# "<calls> <calls breaking that>".
check "A10b probe: -q first, then exactly one of -4/-6" "2 0" \
  "$(awk '$0 == "--" { n++; if (!(first == "-q" && (second == "-4" || second == "-6") && fam == 1)) bad++; i = 0; fam = 0; first = ""; second = ""; next }
          { i++; if (i == 1) first = $0; if (i == 2) second = $0; if ($0 == "-4" || $0 == "-6") fam++ }
          END { printf "%d %d", n, bad }' "$T/curl.log")"
check "A11 probe: the OSV query URL" 2 "$(grep -c -x 'https://api.osv.dev/v1/query' "$T/curl.log")"
check "A12 probe: a 5 s limit per call" 2 "$(grep -A1 -x -e '--max-time' "$T/curl.log" | grep -c -x 5)"
check "A13 probe: IPv4 answers, IPv6 refuses" "Over IPv4 OSV answers; over IPv6 it refuses." \
  "$(STUB_V4=200 STUB_V6=403 H hg_osv_probe)"
check "A14 probe: both answer" "Over IPv4 and IPv6 OSV answers now; the refusal may have been temporary." \
  "$(STUB_V4=200 STUB_V6=200 H hg_osv_probe)"
check "A15 probe: IPv4 refuses, IPv6 not reached" "Over IPv4 OSV refuses; over IPv6 it cannot be reached." \
  "$(STUB_V4=403 STUB_V6=000 H hg_osv_probe)"
check "A16 probe: other codes" "Over IPv4 OSV returns HTTP 503; over IPv6 it returns HTTP 500." \
  "$(STUB_V4=503 STUB_V6=500 H hg_osv_probe)"
check "A17 probe without curl" "Which address family OSV answers was not tested: curl is not available." \
  "$(PATH="/nonexistent" "$BASH" -c ". '$HG/bin/osv-refusal.sh'; hg_osv_probe")"
check "A18 bash -n" ok "$(bash -n "$HG/bin/osv-refusal.sh" && echo ok)"

# --- B. osv-daily ----------------------------------------------------------
rm -f "$T/curl.log" "$LOG" "$HIVEGUARD_RUN"
out="$(STUB_MODE=refused STUB_V4=403 STUB_V6=200 "$HG/bin/osv-daily" "$T/proj" 2>/dev/null </dev/null)"; rc=$?
check "B1 refused scan exits 0 (launchd sees no crash)" 0 "$rc"
check "B2 log line" "FAILED rc=127 ($MSG Over IPv6 OSV answers; over IPv4 it refuses.)" \
  "$(tail -n1 "$LOG" | sed -e 's/^\[[^]]*\] //' -e 's/ A local copy of the OSV database could not be downloaded either.*, and none was saved before\.)$/)/')"
check "B2b log line: why the local copy did not help" 1 "$(tail -n1 "$LOG" | grep -c 'A local copy of the OSV database could not be downloaded either')"
check "B3 no HTML in the log" 0 "$(grep -c -E '<|\{margin' "$LOG")"
check "B4 run file: ok rc" "false 127" "$(jq -r '.ok, .rc' "$HIVEGUARD_RUN" | paste -sd' ' -)"
check "B5 run file: error is the message and the probe line" \
  "$MSG|Over IPv6 OSV answers; over IPv4 it refuses." "$(jq -r '.error' "$HIVEGUARD_RUN" | head -n 2 | paste -sd'|' -)"
check "B5b run file: the last error line says the local copy did not help" 1 \
  "$(jq -r '.error' "$HIVEGUARD_RUN" | sed -n 3p | grep -c '^A local copy of the OSV database could not be downloaded either')"
check "B6 printed lines" "✖ scan failed (rc=127, osv-scanner's code for a general error) — previous report and state kept
  $MSG
  Over IPv6 OSV answers; over IPv4 it refuses." "$(printf '%s\n' "$out" | head -n 3)"
# the local copy of the OSV database was tried too (osv-offline.sh): none saved, download refused
check "B6b printed lines: why the local copy did not help" 1 \
  "$(printf '%s\n' "$out" | sed -n 4p | grep -c '^  A local copy of the OSV database could not be downloaded either.*, and none was saved before\.$')"
check "B7 the probe ran once (two calls)" 2 "$(curl_calls)"
check "B8 status shows the message" "Last scan: $(jq -r .stamp "$HIVEGUARD_RUN") — FAILED (rc=127) — $MSG" \
  "$(PATH="$T/stubs:$PATH" "$HG/bin/hiveguard" status 2>/dev/null | head -n1)"

rm -f "$T/curl.log"
STUB_MODE=other "$HG/bin/osv-daily" "$T/proj" >/dev/null 2>&1 </dev/null
check "B9 another failure: no probe" 0 "$(curl_calls)"
check "B10 another failure: its own line" "FAILED rc=127 (something else broke)" \
  "$(tail -n1 "$LOG" | sed 's/^\[[^]]*\] //')"
STUB_MODE=ok "$HG/bin/osv-daily" "$T/proj" >/dev/null 2>&1 </dev/null
check "B11 healthy scan: no probe" 0 "$(curl_calls)"
check "B12 healthy scan: run ok" true "$(jq -r '.ok' "$HIVEGUARD_RUN")"

# --- B'. osv-daily in a terminal (the progress branch) ----------------------
# script(1) gives osv-daily a pseudo-terminal on stdout and stderr, which is
# what turns the progress line and its "Last output" lines on. The terminal
# merges both streams into one capture. --rescan: the healthy scan above left
# today's report, which would otherwise make osv-daily ask before scanning.
tty_run() {  # STUB_MODE → everything osv-daily printed to the terminal
  STUB_MODE="$1" STUB_V4=403 STUB_V6=200 script -q /dev/null "$HG/bin/osv-daily" --rescan "$T/proj" </dev/null 2>&1 | tr -d '\r'
}
if command -v script >/dev/null 2>&1; then
  out="$(tty_run nonv1)"
  check "B13 tty, 403 page for a non-/v1/ path: the scanner's last lines are shown" 1 \
    "$(printf '%s\n' "$out" | grep -c -F '⚠ osv-scanner exited with code 127 — previous report and state kept. Last output:')"
  check "B14 tty, 403 page for a non-/v1/ path: not called a refusal" 0 "$(printf '%s\n' "$out" | grep -c -F "$MSG")"
  out="$(tty_run refused)"
  check "B15 tty, refusal: the HTML lines are not shown" 0 "$(printf '%s\n' "$out" | grep -c -F 'Last output:')"
  check "B16 tty, refusal: the message is shown" 1 "$(printf '%s\n' "$out" | grep -c -x -F "  $MSG")"
else
  echo "skip B13-B16: script(1) not available, no way to give osv-daily a terminal"
fi

# --- C. deps-audit (hiveguard scan) -----------------------------------------
rm -f "$T/curl.log"
out="$(cd "$T/proj" && STUB_MODE=refused STUB_V4=403 STUB_V6=200 PATH="$T/stubs:$PATH" \
  "$HG/bin/deps-audit" --no-refresh 2>&1 </dev/null)"; rc=$?
check "C1 refused: exit 1" 1 "$rc"
check "C2 refused: the message" 1 "$(printf '%s\n' "$out" | grep -c -x -F "  $MSG")"
check "C3 refused: the probe line" 1 "$(printf '%s\n' "$out" | grep -c -x -F '  Over IPv6 OSV answers; over IPv4 it refuses.')"
check "C4 refused: no HTML" 0 "$(printf '%s\n' "$out" | grep -c -E '<|\{margin')"
check "C5 refused: no 'done' line" 0 "$(printf '%s\n' "$out" | grep -c 'done\.')"
check "C6 refused: the closing line" 1 \
  "$(printf '%s\n' "$out" | grep -c -x -F '✖ not checked: osv-scanner could not finish (see above).')"
rm -f "$T/curl.log"
out="$(cd "$T/proj" && STUB_MODE=other PATH="$T/stubs:$PATH" "$HG/bin/deps-audit" --no-refresh 2>&1 </dev/null)"; rc=$?
check "C7 other failure: exit 1" 1 "$rc"
check "C8 other failure: the scanner's line, the code" 1 \
  "$(printf '%s\n' "$out" | grep -c -x -F "  ✖ osv-scanner failed (exit 127, its code for a general error): something else broke")"
check "C9 other failure: no probe" 0 "$(curl_calls)"
out="$(cd "$T/proj" && STUB_MODE=ok PATH="$T/stubs:$PATH" "$HG/bin/deps-audit" --no-refresh 2>&1 </dev/null)"; rc=$?
check "C10 healthy: exit 0" 0 "$rc"
check "C11 healthy: done line" 1 "$(printf '%s\n' "$out" | grep -c '^✅ done\.')"
check "C12 healthy: no probe" 0 "$(curl_calls)"
out="$(cd "$T/proj" && STUB_MODE=nosrc PATH="$T/stubs:$PATH" "$HG/bin/deps-audit" --no-refresh 2>&1 </dev/null)"; rc=$?
check "C13 exit 128 (no package sources) is an answer: exit 0" 0 "$rc"
check "C14 exit 128: done line" 1 "$(printf '%s\n' "$out" | grep -c '^✅ done\.')"
out="$(cd "$T/proj" && STUB_MODE=ctrl PATH="$T/stubs:$PATH" "$HG/bin/deps-audit" --no-refresh 2>&1 </dev/null)"; rc=$?
check "C15 control bytes: exit 1" 1 "$rc"
check "C16 control bytes: no ESC or DEL reaches the output" 0 "$(printf '%s' "$out" | LC_ALL=C tr -dc '\033\177' | wc -c | tr -d ' ')"
check "C17 control bytes: the rest of the line is kept" 1 \
  "$(printf '%s\n' "$out" | grep -c -x -F '  ✖ osv-scanner failed (exit 127, its code for a general error): bad [31mred[0m del end')"
# A leftover copy of deps-audit with no helper beside it (a retired ~/bin
# symlink resolves its folder to ~/bin): a failure is still reported.
mkdir -p "$T/bare"; cp "$HG/bin/deps-audit" "$T/bare/deps-audit"
out="$(cd "$T/proj" && STUB_MODE=other PATH="$T/stubs:$PATH" "$T/bare/deps-audit" --no-refresh 2>&1 </dev/null)"; rc=$?
check "C18 no helper, scanner fails: exit 1" 1 "$rc"
check "C19 no helper, scanner fails: the generic line" 1 \
  "$(printf '%s\n' "$out" | grep -c -x -F "  ✖ osv-scanner failed (exit 127, its code for a general error): something else broke")"
check "C20 no helper, scanner fails: no 'done' line" 0 "$(printf '%s\n' "$out" | grep -c 'done\.')"
out="$(cd "$T/proj" && STUB_MODE=ok PATH="$T/stubs:$PATH" "$T/bare/deps-audit" --no-refresh 2>&1 </dev/null)"; rc=$?
check "C21 no helper, healthy: exit 0 and done" "0 1" "$rc $(printf '%s\n' "$out" | grep -c '^✅ done\.')"

if [ "$FAILED" = 0 ]; then echo "all osv-refused checks passed ($COUNT)"; else echo "osv-refused: FAILURES above"; fi
exit "$FAILED"
