#!/usr/bin/env bash
# tests/compromised-list.test.sh — `hiveguard list` (bin/compromised-list):
# downloading the Datadog dataset (a stubbed curl serving fixture manifests),
# its safety rules, the state it keeps, the opt-out, `status`, the canary,
# and the daily scan / `hiveguard scan` hooks. No network.
#
# Usage: bash tests/compromised-list.test.sh
set -uo pipefail
. "$(dirname "$0")/add-helpers.sh"
add_sandbox
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }

L="$HOME/.hiveguard/compromised"; D="$L/downloaded"
FX="$SB/fx"; mkdir -p "$FX"
# npm: a scoped name with every version (null), two versions, a control
# character in a name; pypi: an upper-case name with every version, an empty list.
printf '{"@scope/all": null, "two": ["1.0.0", "2.0.0"], "c\\u0007x": ["1"]}\n' > "$FX/npm.json"
printf '{"EZBEAMER": null, "empty-list": []}\n' > "$FX/pypi.json"

# curl stub: serves $FX/<eco>.json for .../samples/<eco>/manifest.json, as
# CURL_MODE says: ok (default), exit:<n>, http:<code>, file:<path>.
stub_script curl <<'EOF'
out=""; url=""; prev=""
for a in "$@"; do
  [ "$prev" = -o ] && out="$a"
  case "$a" in https://*) url="$a" ;; esac
  prev="$a"
done
case "${CURL_MODE:-ok}" in
  exit:*) echo "curl: (${CURL_MODE#exit:}) simulated" >&2; exit "${CURL_MODE#exit:}" ;;
  http:*) printf 'Moved' > "$out"; printf '%s' "${CURL_MODE#http:}"; exit 0 ;;
  file:*) cp "${CURL_MODE#file:}" "$out"; printf 200; exit 0 ;;
esac
case "$url" in
  https://raw.githubusercontent.com/DataDog/malicious-software-packages-dataset/main/samples/npm/manifest.json) cp "$FXDIR/npm.json" "$out" ;;
  https://raw.githubusercontent.com/DataDog/malicious-software-packages-dataset/main/samples/pypi/manifest.json) cp "$FXDIR/pypi.json" "$out" ;;
  *) printf 404; exit 0 ;;
esac
printf 200
EOF
export FXDIR="$FX"

# hl <args…> — `hiveguard list` through the dispatcher → RC, OUT (stdout+stderr)
hl() { OUT="$(cd "$SB/work" && PATH="$HG_TEST_PATH" "$SB/bin/hiveguard" list "$@" 2>&1)"; RC=$?; }
has() { case "$OUT" in *"$1"*) return 0 ;; *) return 1 ;; esac; }
st() { awk -v k="$2" 'index($0, k "=") == 1 { v = substr($0, length(k) + 2) } END { print v }' "$D/datadog-$1.state"; }

# --- before anything was downloaded ------------------------------------------------
hl
check "status with no folder: says how to fill it" 'has "the folder does not exist yet: run \`hiveguard list update\`, or put your own files there" && has "npm   not downloaded"'
check "status: rc 0" 0 "$RC"

# --- update ------------------------------------------------------------------------
hl update
check "update: rc 0" 0 "$RC"
check "update: npm line" 'has "  ✓ npm: 3 entries (new content)"'
check "update: pypi line" 'has "  ✓ pypi: 2 entries (new content)"'
check "update: the two files and the NOTICE" "yes|yes|yes" "$([ -f "$D/datadog-npm.json" ] && echo yes)|$([ -f "$D/datadog-pypi.json" ] && echo yes)|$([ -f "$D/NOTICE-datadog.txt" ] && echo yes)"
check "the NOTICE carries Datadog's attribution" 'grep -q "Copyright 2023-Present Datadog, Inc." "$D/NOTICE-datadog.txt" && grep -q "Apache License 2.0" "$D/NOTICE-datadog.txt"'
check "converted to the list's form; null → every version" '["*"]' "$(jq -c '.entries[] | select(.package == "@scope/all") | .versions' "$D/datadog-npm.json")"
check "an empty version list → every version" '["*"]' "$(jq -c '.entries[] | select(.package == "empty-list") | .versions' "$D/datadog-pypi.json")"
check "control characters in names become ?" '"c?x"' "$(jq -c '.entries[] | select(.package | startswith("c")) | .package' "$D/datadog-npm.json")"
check "each entry carries its ecosystem" "npm" "$(jq -r '[.entries[].ecosystem] | unique | join(",")' "$D/datadog-npm.json")"
check "state: fetched, changed, entries, sha, no error" "yes|yes|3|64|" \
  "$([ -n "$(st npm fetched)" ] && echo yes)|$([ "$(st npm changed)" = "$(st npm fetched)" ] && echo yes)|$(st npm entries)|$(st npm sha | awk '{ print length }')|$(st npm error)"
check "no temp files left" "" "$(ls -A "$D" | grep '^\.' || true)"

# the curl call: fixed host and path, HTTPS only, no redirects, limits, generic UA
A="$(tr '\n' ' ' < "$STUBS/curl.argv.1")"
check "curl: HTTPS only, also on redirects" 'case "$A" in *"--proto =https --proto-redir =https"*) true ;; *) false ;; esac'
check "curl: no redirects followed" 'case "$A" in *"--max-redirs 0"*) case "$A" in *" -L "*|*"--location"*) false ;; *) true ;; esac ;; *) false ;; esac'
check "curl: timeouts and a size cap" 'case "$A" in *"--connect-timeout 15 --max-time 120 --max-filesize 33554432"*) true ;; *) false ;; esac'
check "curl: a generic User-Agent, no personal data" 'case "$A" in *"-A hiveguard-list-update "*) true ;; *) false ;; esac'
check "curl: ignores ~/.curlrc (-q first)" "-q" "$(head -n1 "$STUBS/curl.argv.1")"
check "curl: the fixed URL" "https://raw.githubusercontent.com/DataDog/malicious-software-packages-dataset/main/samples/npm/manifest.json" "$(tail -n1 "$STUBS/curl.argv.1")"

# the reader sees it
OUT="$(cd "$SB/work" && PATH="$HG_TEST_PATH" "$SB/bin/compromised-list" check-command npm install @scope/all 2>&1)"; RC=$?
check "the downloaded dataset is read: scoped name, every version" "1" "$RC"
check "… labelled as the Datadog dataset" 'has "  ✖ @scope/all: every version is on hiveguard'"'"'s list of compromised packages (the Datadog dataset)"'
OUT="$(cd "$SB/work" && PATH="$HG_TEST_PATH" "$SB/bin/compromised-list" check-command pip install ezbeamer 2>&1)"; RC=$?
check "pypi: names compared in normal form" "1" "$RC"

# --- a second update: same content ------------------------------------------------
sed -i.bak 's/^changed=.*/changed=1000/' "$D/datadog-npm.state"
hl update
check "unchanged upstream: said so, with when it last changed" 'has "  ✓ npm: 3 entries (same content as before; it last changed $(( ($(date +%s) - 1000) / 86400 )) days ago)"'
check "… the change time is kept" "1000" "$(st npm changed)"
sed -i.bak "s/^changed=.*/changed=$(( $(date +%s) - 29 * 86400 ))/" "$D/datadog-npm.state"; rm -f "$D"/*.bak
hl
check "status tells an old upstream from an old copy" 'has "npm   3 entries, downloaded today (" && has "content last changed 29 days ago"'
check "… no stale warning for a fresh copy" '! has "older than 7 days"'

# --- failures keep the previous copy ---------------------------------------------
SUM="$(shasum "$D/datadog-npm.json")"
CURL_MODE=exit:7 hl update
check "offline: rc 1, named, the previous copy stays" "1" "$RC"
check "… the line" 'has "npm: not updated: raw.githubusercontent.com could not be reached (offline?); the previous copy stays in use"'
check "… the copy is untouched" "$SUM" "$(shasum "$D/datadog-npm.json")"
check "… the error is recorded" "raw.githubusercontent.com could not be reached (offline?)" "$(st npm error)"
hl
check "status shows the failed attempt" 'has "last attempt (today) failed: raw.githubusercontent.com could not be reached (offline?)"'
CURL_MODE=exit:28 hl update
check "timeout: named" 'has "not updated: the download took longer than 120s"'
CURL_MODE=exit:63 hl update
check "size cap: named" 'has "not updated: the file is larger than 32 MiB"'
CURL_MODE=http:301 hl update
check "a redirect is not followed" 'has "not updated: the server answered HTTP 301 (a redirect; hiveguard does not follow redirects)"'
CURL_MODE=http:500 hl update
check "an HTTP error: named" 'has "not updated: the server answered HTTP 500"'
printf '<html>nope</html>' > "$FX/bad"
CURL_MODE="file:$FX/bad" hl update
check "not JSON: refused" 'has "not updated: the file is not the dataset'"'"'s manifest (JSON of the expected shape)"'
printf '{"a": "1.0"}' > "$FX/bad"
CURL_MODE="file:$FX/bad" hl update
check "the wrong shape (a string, not a list): refused" 'has "npm: not updated: the file is not the dataset'"'"'s manifest"'
printf '{"a": [1]}' > "$FX/bad"
CURL_MODE="file:$FX/bad" hl update
check "a version that is not a string: refused" 'has "npm: not updated: the file is not the dataset'"'"'s manifest"'
printf '[]' > "$FX/bad"
CURL_MODE="file:$FX/bad" hl update
check "an array: refused" 'has "npm: not updated: the file is not the dataset'"'"'s manifest"'
check "… still the previous copy, no temp files" "$SUM|" "$(shasum "$D/datadog-npm.json")|$(ls -A "$D" | grep '^\.' || true)"
printf '{"only": null}' > "$FX/bad"
CURL_MODE="file:$FX/bad" hl update
check "fewer than half the entries before: refused" 'has "npm: not updated: the new file has 1 entries, fewer than half of the 3 before; the previous copy is kept"'
check "… still the previous copy" "$SUM" "$(shasum "$D/datadog-npm.json")"
hl update
check "a good download clears the error" "|3" "$(st npm error)|$(st npm entries)"

# --- --auto: at most every 6 hours; quiet ------------------------------------------
N0="$(stub_calls curl)"
hl update --auto --quiet
check "--auto within 6 hours: nothing downloaded, nothing said" "0||$N0" "$RC|$OUT|$(stub_calls curl)"
for e in npm pypi; do sed -i.bak "s/^fetched=.*/fetched=$(( $(date +%s) - 7 * 3600 ))/" "$D/datadog-$e.state"; done; rm -f "$D"/*.bak
hl update --auto --quiet
check "--auto after 6 hours: downloads, quietly" "0|" "$RC|$OUT"
check "… both fetched again" "$(date +%Y-%m-%d)" "$(date -r "$(st pypi fetched)" +%Y-%m-%d)"
for e in npm pypi; do sed -i.bak "s/^fetched=.*/fetched=1/" "$D/datadog-$e.state"; done; rm -f "$D"/*.bak
CURL_MODE=exit:6 hl update --auto --quiet
check "--auto --quiet failure: one line, rc 1" "1|hiveguard list: the Datadog dataset could not be fully updated (hiveguard list status)" "$RC|$OUT"

# --- stale copy -------------------------------------------------------------------
for e in npm pypi; do sed -i.bak "s/^fetched=.*/fetched=$(( $(date +%s) - 9 * 86400 ))/" "$D/datadog-$e.state"; done; rm -f "$D"/*.bak
hl
check "status: a copy older than 7 days is flagged" 'has "downloaded 9 days ago" && has "this copy is older than 7 days: run \`hiveguard list update\`"'

# --- the opt-out ------------------------------------------------------------------
printf '# mine\ncompromised_download=0\n' > "$HIVEGUARD_CONFIG"
N0="$(stub_calls curl)"
hl update
check "switched off: an explicit update refuses, rc 1" "1|$N0" "$RC|$(stub_calls curl)"
check "… says where" 'has "downloading is switched off (compromised_download in $HIVEGUARD_CONFIG); nothing was downloaded."'
hl update --auto
check "switched off: --auto says it and succeeds" "0|$N0" "$RC|$(stub_calls curl)"
hl update --auto --quiet
check "switched off: --auto --quiet says nothing" "0|" "$RC|$OUT"
hl
check "status: downloading off" 'has "downloading: off (compromised_download in $HIVEGUARD_CONFIG)"'
printf 'compromised_download=$(touch %s/pwned)\n' "$SB" > "$HIVEGUARD_CONFIG"
hl update --auto --quiet
check "the config is read as data" "no" "$([ -e "$SB/pwned" ] && echo yes || echo no)"
rm -f "$HIVEGUARD_CONFIG"

# --- own files in status; BB_CATALOG ------------------------------------------------
printf '{"entries":[{"ecosystem":"npm","package":"x","versions":["1"]},{"ecosystem":"PyPI","package":"y","versions":["*"]}]}\n' > "$L/mine.json"
BB_CATALOG=/old hl
check "status: own files and their entries" 'has "your own files (*.json in that folder): 1" && has "entries: npm 1, pypi 1"'
check "status: BB_CATALOG named as no longer read" 'has "BB_CATALOG is set but no longer read"'

# --- canary ------------------------------------------------------------------------
hl canary
check "canary: exactly one hit" "0|canary: one hit, as expected" "$RC|$OUT"
OUT="$(PATH="$HG_TEST_PATH_NOJQ" "$SB/bin/compromised-list" canary 2>&1)"; RC=$?
check "canary without jq: fails, says why" "1|canary: jq is not installed" "$RC|$OUT"

# --- the daily scan and `hiveguard scan` download (stubs for the scanner) --------------
stub_tool osv-scanner 0
for e in npm pypi; do sed -i.bak "s/^fetched=.*/fetched=1/" "$D/datadog-$e.state"; done; rm -f "$D"/*.bak
N0="$(stub_calls curl)"
OUT="$(cd "$SB/work" && PATH="$HG_TEST_PATH" "$SB/bin/hiveguard" scan "$SB/work" 2>&1)"; RC=$?
check "hiveguard scan: downloads the dataset first" "0|$((N0 + 2))" "$RC|$(stub_calls curl)"
check "… and says so" 'has "  ✓ npm: 3 entries"'
for e in npm pypi; do sed -i.bak "s/^fetched=.*/fetched=1/" "$D/datadog-$e.state"; done; rm -f "$D"/*.bak
N0="$(stub_calls curl)"
OUT="$(cd "$SB/work" && PATH="$HG_TEST_PATH" "$SB/bin/hiveguard" scan --no-refresh "$SB/work" 2>&1)"; RC=$?
check "hiveguard scan --no-refresh: no download" "0|$N0" "$RC|$(stub_calls curl)"
CURL_MODE=exit:7 OUT="$(cd "$SB/work" && PATH="$HG_TEST_PATH" CURL_MODE=exit:7 "$SB/bin/hiveguard" scan "$SB/work" 2>&1)"; RC=$?
check "hiveguard scan offline: not fatal" "0" "$RC"

check "no network tool but the stub was reached" '[ "$(stub_calls curl)" -gt 0 ]'
check "nothing written outside the sandbox home" '[ ! -e "$SB/home/bin" ]'

add_done
