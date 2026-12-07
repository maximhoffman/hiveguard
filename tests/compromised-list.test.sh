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
  slow) sleep 4 ;;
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
# a fresh state but the dataset file deleted: --auto fetches at once
mv "$D/datadog-npm.json" "$SB/npm-aside.json"
N0="$(stub_calls curl)"
hl update --auto --quiet
check "--auto, fresh state, file missing: fetched again" "0|$((N0 + 2))|yes" "$RC|$(stub_calls curl)|$([ -f "$D/datadog-npm.json" ] && echo yes)"
rm -f "$SB/npm-aside.json"
# a garbled fetched time (leading zero with 8/9, too long): not young, fetched
for v in 08 0123456789 123456789012345678901234567890; do
  sed -i.bak "s/^fetched=.*/fetched=$v/" "$D/datadog-npm.state"; rm -f "$D"/*.bak
  N0="$(stub_calls curl)"
  hl update --auto --quiet
  check "--auto, fetched=$v: no error, fetched again" "0|$((N0 + 2))" "$RC|$(stub_calls curl)"
done
sed -i.bak "s/^fetched=.*/fetched=08/" "$D/datadog-npm.state"; rm -f "$D"/*.bak
hl
check "status with fetched=08: unknown time, no error" '[ "$RC" = 0 ] && has "downloaded at an unknown time (?)"'
hl update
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

# --- one update at a time (a mkdir lock with a stale timeout) ---------------------
mkdir "$D/.update.lock"; date +%s > "$D/.update.lock/since"
N0="$(stub_calls curl)"; SUM="$(shasum "$D/datadog-npm.json")"
hl update
check "a running update: the second one says so and stops, rc 1" "1|$N0|$SUM" "$RC|$(stub_calls curl)|$(shasum "$D/datadog-npm.json")"
check "… the line" 'has "hiveguard list: another update is running (since today); nothing was changed"'
for e in npm pypi; do sed -i.bak "s/^fetched=.*/fetched=1/" "$D/datadog-$e.state"; done; rm -f "$D"/*.bak
hl update --auto --quiet
check "a running update: --auto --quiet steps back silently" "0||$N0" "$RC|$OUT|$(stub_calls curl)"
touch -t 202001010000 "$D/.update.lock"
hl update
check "a stale lock (older than 10 minutes) is taken over" "0|$((N0 + 2))" "$RC|$(stub_calls curl)"
check "… and removed afterwards" "no" "$([ -e "$D/.update.lock" ] && echo yes || echo no)"
check "… no moved-aside lock left" "" "$(cd "$D" && ls -a | grep '^\.update\.lock' || true)"
# Ctrl-C / kill during an update: the lock and the temp folder are released
for sig in TERM INT HUP; do
  for e in npm pypi; do sed -i.bak "s/^fetched=.*/fetched=1/" "$D/datadog-$e.state"; done; rm -f "$D"/*.bak
  TW="$SB/tmpw-$sig"; mkdir -p "$TW"
  # job control on: a background job of a script otherwise starts with SIGINT
  # ignored, which no trap can undo (Ctrl-C in a terminal is not ignored)
  set -m
  ( cd "$SB/work" && export CURL_MODE=slow TMPDIR="$TW" PATH="$HG_TEST_PATH"; exec "$SB/bin/compromised-list" update ) >/dev/null 2>&1 &
  BGP=$!
  set +m
  n=0; while [ ! -d "$D/.update.lock" ] && [ "$n" -lt 50 ]; do sleep 0.1; n=$((n + 1)); done
  sleep 0.3
  kill -"$sig" "$BGP" 2>/dev/null; wait "$BGP" 2>/dev/null; SRC=$?
  check "$sig during an update: it ends (not 0)" '[ "$SRC" != 0 ]'
  check "… the lock is released" "no" "$([ -e "$D/.update.lock" ] && echo yes || echo no)"
  check "… the temp folder is removed" "" "$(ls "$TW")"
  check "… no partial download left in downloaded/" "" "$(cd "$D" && ls -A | grep '^\.datadog-' || true)"
done
sleep 4   # the stubbed curl children finish

# --- the checks: shapes and versions (own list in a separate folder) -------------
L2="$SB/list2"; mkdir -p "$L2"
printf '{"entries":[{"ecosystem":"npm","package":"evil","versions":["1.2.3"]},{"ecosystem":"npm","package":"some","versions":["1.0.0"]}]}\n' > "$L2/a.json"
cl() { OUT="$(cd "${CLDIR:-$SB/work}" && HIVEGUARD_COMPROMISED="$L2" PATH="$HG_TEST_PATH" "$SB/bin/compromised-list" "$@" 2>&1)"; RC=$?; }
cl check-command npm install evil@v1.2.3
check "npm: a leading v is the same version (no false green)" "1" "$RC"
check "… the hit names the version npm reads" 'has "✖ evil@1.2.3 is on hiveguard'"'"'s list"'
cl check-command npm install evil@=1.2.3
check "npm: a leading = is the same version" "1" "$RC"
cl check-command go get example.com/x@v1.0.0
check "no entries for go: not checked, never green" "2|⚠ hiveguard: not checked: hiveguard's list has no entries for go" "$RC|$OUT"
cl check-command pip install foo==1.0
check "no entries for pypi: not checked" "2|⚠ hiveguard: not checked: hiveguard's list has no entries for pypi" "$RC|$OUT"
printf '{"entries":[{"ecosystem":"pypi","package":"evil-py","versions":["1.0.0"]}]}\n' > "$L2/p.json"
cl check-command pip install requests==2.0
check "pip on the command line: no green line (the plan gives the verdict)" "0|" "$RC|$OUT"
cl check-command pip install evil_py==1.0.0
check "pip: an exact listed version still stops" "1" "$RC"
rm -f "$L2/p.json"
HG_SEEN_TEST="hiveguard's list has no entries for go"
OUT="$(cd "$SB/work" && HIVEGUARD_GUARD_SEEN="$HG_SEEN_TEST" HIVEGUARD_COMPROMISED="$L2" PATH="$HG_TEST_PATH" "$SB/bin/compromised-list" check-command go get x@v1.0.0 2>&1)"; RC=$?
check "a reason already shown in this shell: one dim line" "2|hiveguard: not checked (as before): hiveguard's list has no entries for go" "$RC|$OUT"
OUT="$(cd "$SB/work" && HIVEGUARD_GUARD_NOTES=3 HIVEGUARD_COMPROMISED="$L2" PATH="$HG_TEST_PATH" "$SB/bin/compromised-list" check-command go get x@v1.0.0 3>&1 2>/dev/null)"
check "… a new reason is handed back to the guard on fd 3" "hiveguard's list has no entries for go" "$OUT"

# command shapes
cl check-command npm --prefix /x install evil@1.2.3
check "npm: a flag with a value before the command" "1" "$RC"
cl check-command npm -g i evil@1.2.3
check "npm: -g before the command" "1" "$RC"
for s in it cit isntall install-test install-ci-test clean-install ins; do
  cl check-command npm "$s" evil@1.2.3
  check "npm alias $s is an install" "1" "$RC"
done
cl check-command npm install --location global left-pad
check "--location global: global is not a package name" 'has "checked left-pad against" && ! has "global,"'
cl check-command npm --weird install evil@1.2.3
check "an unknown flag before the command: not checked, never silent" "2" "$RC"
check "… says why" 'has "⚠ hiveguard: not checked: hiveguard could not tell which npm command this is (--weird before it)"'
cl check-command npm --weird run build
check "an unknown flag, no install word: not an install" "4|" "$RC|$OUT"
cl check-command npm run build
check "not an install: rc 4, silent" "4|" "$RC|$OUT"
cl check-command go mod graph
check "go mod graph: not checked as an install" "4" "$RC"

# zero entries in check-project; the lockfile found from a subfolder
mkdir -p "$SB/ws/.git" "$SB/ws/packages/app"
printf '{"name":"ws","lockfileVersion":3,"packages":{"":{"name":"ws"},"node_modules/left-pad":{"version":"1.3.0"}}}\n' > "$SB/ws/package-lock.json"
CLDIR="$SB/ws/packages/app" cl check-project npm
check "check-project from a workspace member: the root's lockfile" "0" "$RC"
check "… says which file" 'has "✓ hiveguard: checked ../../package-lock.json (1 package) against its list of compromised packages: none listed"'
mkdir -p "$SB/ws2/.git" "$SB/ws2/sub"; printf '{}' > "$SB/package-lock.json"
CLDIR="$SB/ws2/sub" cl check-project npm
check "never above the .git root" 'has "⚠ hiveguard: not checked: there is no package-lock.json in $SB/ws2/sub or a folder above it (up to $SB/ws2)"'
rm -f "$SB/package-lock.json"
printf '{"entries":[{"ecosystem":"pypi","package":"p","versions":["*"]}]}\n' > "$L2/a.json"
CLDIR="$SB/ws" cl check-project npm
check "check-project with no npm entries: not checked" "2|⚠ hiveguard: not checked: hiveguard's list has no entries for npm" "$RC|$OUT"

# The walk up stops at the project: the nearest package.json, unless an
# ancestor declares workspaces (package.json "workspaces", pnpm-workspace.yaml)
printf '{}' > "$L2/x.json"
printf '{"entries":[{"ecosystem":"npm","package":"evil","versions":["1.2.3"]}]}\n' > "$L2/a.json"
mkdir -p "$SB/u/proj/sub"
printf '{"name":"u","lockfileVersion":3,"packages":{"":{"name":"u"},"node_modules/evil":{"version":"1.2.3"}}}\n' > "$SB/u/package-lock.json"
printf '{"name":"proj"}\n' > "$SB/u/proj/package.json"
CLDIR="$SB/u/proj/sub" cl check-project npm
check "an unrelated lockfile above the project is never read" "2" "$RC"
check "… says where it stopped" 'has "⚠ hiveguard: not checked: there is no package-lock.json in $SB/u/proj (the folder of the nearest package.json; hiveguard does not look above it)"'
mkdir -p "$SB/w/packages/a"
printf '{"name":"w","workspaces":["packages/*"]}\n' > "$SB/w/package.json"
printf '{"name":"a"}\n' > "$SB/w/packages/a/package.json"
printf '{"name":"w","lockfileVersion":3,"packages":{"":{"name":"w"},"node_modules/left-pad":{"version":"1.3.0"}}}\n' > "$SB/w/package-lock.json"
CLDIR="$SB/w/packages/a" cl check-project npm
check "a workspace member: the workspace root's lockfile" "0" "$RC"
check "… named" 'has "✓ hiveguard: checked ../../package-lock.json (1 package)"'
mkdir -p "$SB/pw/packages/a"
printf 'packages:\n  - packages/*\n' > "$SB/pw/pnpm-workspace.yaml"
printf '{"name":"a"}\n' > "$SB/pw/packages/a/package.json"
CLDIR="$SB/pw/packages/a" cl check-project pnpm
check "a pnpm workspace root without a lockfile: not checked, named" 'has "⚠ hiveguard: not checked: there is no pnpm lockfile in the workspace root $SB/pw"'
# own entries with control characters: cleaned, never a hit on everything
printf '{"entries":[{"ecosystem":"npm","package":"\\u0001","versions":["\\u0001"]},{"ecosystem":"npm","package":"\\u0001","versions":["*"]}]}\n' > "$L2/a.json"
cl check-command npm install left-pad@1.3.0
check "an own entry made of a control character: no false hit" "0" "$RC"
CLDIR="$SB/w" cl check-project npm
check "… nor in the lockfile check" "0" "$RC"
check "… and never a ? hit" '! has "✖ ?"'
printf '{"entries":[{"ecosystem":"npm","package":"evil","versions":["1.2.3"]}]}\n' > "$L2/a.json"
# more shapes: yarn global add, bundled short flags, go flags first
cl check-command yarn global add evil@1.2.3
check "yarn global add <listed>: stops" "1" "$RC"
cl check-command npm -gD i evil@1.2.3
check "npm -gD i <listed>: bundled flags are read" "1" "$RC"
cl check-command npm i -Dg evil@1.2.3
check "npm i -Dg <listed>: stops" "1" "$RC"
cl check-command npm -Zq i evil@1.2.3
check "an unknown bundle before the command: not checked" "2" "$RC"
cl check-command npm i -- evil@1.2.3
check "npm i -- <listed>: a name after -- is read" "1" "$RC"
printf '{"entries":[{"ecosystem":"go","package":"example.com/evil","versions":["v1.2.3"]}]}\n' > "$L2/g.json"
cl check-command go -x get example.com/evil@v1.2.3
check "go -x get <listed>: a flag before the subcommand is read" "1" "$RC"
rm -f "$L2/g.json"

# --- verify: the real reader on the real folder, file by file ----------------------
hl verify
check "verify: every file read by the real reader" "0" "$RC"
check "… one line per file" 'has "ok  downloaded/datadog-npm.json: 3 entries for npm" && has "ok  mine.json: 1 entry for npm, 1 entry for pypi"'
cp "$D/datadog-npm.json" "$SB/dd.keep"
printf '{"entries":[{"ecosystem":"npm","package":1,"versions":["1"]}]}' > "$D/datadog-npm.json"
hl verify
check "verify: a downloaded file the reader refuses fails" "1" "$RC"
check "… names it" 'has "✖ downloaded/datadog-npm.json: the reader could not read it (not valid JSON, or not in the list'"'"'s form)"'
# doctor (read-only, never --fix; a test label, so no real launchd job is read)
hd() { OUT="$(cd "$SB/work" && HIVEGUARD_TEST_LABEL=com.hiveguard.test.cl PATH="$HG_TEST_PATH:/usr/bin:/bin:/usr/sbin:/sbin" "$SB/bin/hiveguard" doctor 2>&1)"; RC=$?; }
hd
check "doctor: a downloaded file the real reader refuses is a failure" 'has "downloaded/datadog-npm.json: the reader could not read it" && [ "$RC" != 0 ]'
check "… the canary still runs" 'has "canary: the reader found exactly the one planted entry"'
printf '{"entries":[]}' > "$D/datadog-npm.json"
hl verify
check "verify: a dataset with no entries fails" 'has "✖ downloaded/datadog-npm.json: no entries for npm"'
cp "$SB/dd.keep" "$D/datadog-npm.json"
cp "$SB/dd.keep" "$D/datadog-npm-old.json"
hl verify
check "verify: a downloaded file of an unknown name fails" "1" "$RC"
check "… names it" 'has "✖ downloaded/datadog-npm-old.json: not read: unknown dataset name"'
hd
check "doctor: the same line" 'has "downloaded/datadog-npm-old.json: not read: unknown dataset name"'
rm -f "$D/datadog-npm-old.json"
hd
check "doctor: every file read by the real reader, one line each" 'has "read by the reader: downloaded/datadog-npm.json: 3 entries for npm" && has "read by the reader: mine.json: 1 entry for npm, 1 entry for pypi"'

# doctor: a dataset never downloaded is a problem while downloading is on (a
# green verdict would claim a protection that is not there); switched off by
# the user it is only a note
mkdir -p "$SB/dd.away"
for f in "$D"/datadog-*; do [ -e "$f" ] && mv "$f" "$SB/dd.away/"; done
hd
N_ON="$(printf '%s\n' "$OUT" | grep -c '^  ✖' || true)"
check "doctor: never downloaded, downloading on → a problem" 'has "✖ Datadog dataset, npm: never downloaded — npm installs are NOT compared with it" && has "✖ Datadog dataset, pypi: never downloaded" && [ "$RC" = 1 ]'
check "… with the command" 'has "hiveguard list update"'
check "… the verdict line says problems" 'has "Problems found." && ! has "looks healthy"'
printf 'compromised_download=0\n' > "$HIVEGUARD_CONFIG"
hd
N_OFF="$(printf '%s\n' "$OUT" | grep -c '^  ✖' || true)"
check "doctor: exactly the two datasets' ✖ lines go away when downloading is off" '[ "$((N_ON - N_OFF))" = 2 ]'
check "doctor: downloading switched off → a note, not a problem" 'has "note: Datadog dataset, npm: not used — you switched downloading off" && ! has "never downloaded"'
rm -f "$HIVEGUARD_CONFIG"
for f in "$SB/dd.away"/*; do [ -e "$f" ] && mv "$f" "$D/"; done

check "no network tool but the stub was reached" '[ "$(stub_calls curl)" -gt 0 ]'
check "nothing written outside the sandbox home" '[ ! -e "$SB/home/bin" ]'

add_done
