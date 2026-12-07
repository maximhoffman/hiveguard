#!/usr/bin/env bash
# report-origin.test.sh — where a vulnerable package comes from, and the
# local-source note (plan docs/superpowers/plans/2026-11-29-report-dependency-origin-plan.md,
# design docs/superpowers/specs/2026-11-29-report-dependency-origin-design.md §4).
#
# Covers:
#   A  uv simple: the saved origins (self / transitive / direct), the badge,
#      the second line and the local note of an editable root
#   B  uv workspace: rooted chains, "direct wins", a folder source, a member
#   C  npm workspace: a direct dependency of a member, "+1 more" routes, the
#      route tooltip, a dev dependency of the root (separate stub run: two
#      versions of one name in one scan merge by name), no note anywhere
#   D  no effect: lockfile present vs emptied → same findings, counts, run
#      file and rows; without origins the report carries no origin markup
#   E  render parity and old / hand-edited state
#   F  mutes: an acked local row keeps badge and note; the ack store has no
#      origin; an ack written before the scan still mutes; a git source
#   G  hostile names and broken lockfiles
#   H  a python without tomllib (uv rows carry no origin; skipped if n/a)
#   I  merged versions of one name (no origin) and a (name, version) listed
#      twice in uv.lock with two sources (no source label)
#   J  a root sharing name and version with a non-root (no "self" claim), and
#      secrets in lockfile URLs (query strings, an "@" in the password)
#   K  three versions / three duplicate entries, an npm file: folder end to
#      end, a partial mute with two notes, CSS only for the parts shown
#
# Fully offline: osv-scanner is a stub on HIVEGUARD_TOOL_PATH that replays a JSON
# fixture. Runs under an isolated HOME with every HIVEGUARD_* override set, so the
# real ~/.hiveguard and the launchd label com.hiveguard.osv-daily are never touched.
#
# Usage: bash tests/report-origin.test.sh
set -uo pipefail          # deliberately not -e: a failed check must not abort

HG="$(cd "$(dirname "$0")/.." && pwd)"
FAILED=0
check() {  # desc expected actual
  if [ "$2" = "$3" ]; then
    printf 'ok   %s\n' "$1"
  else
    printf 'FAIL %s (expected: %s | got: %s)\n' "$1" "$2" "$3"
    FAILED=1
  fi
}

command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }

# --- isolated scaffold (same as report-advisories.test.sh) ---------------------
. "$(dirname "${BASH_SOURCE[0]}")/sandbox.sh" || exit 1
hg_sandbox hg-test; T="$HG_SANDBOX"; trap 'hg_sandbox_cleanup' EXIT
export HOME="$T/home"; mkdir -p "$HOME/.hiveguard" "$T/stubs"
# hiveguard never downloads its list of compromised packages in a test.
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
REPORT="$HOME/.hiveguard/osv-projects.html"
FIX="$HG/tests/fixtures/origin"

cat > "$T/stubs/osv-scanner" <<'EOF'
#!/bin/sh
# STUB_JSON=file to emit, STUB_RC=exit (default 1)
echo "Scanned $PWD/x and found 2 packages" >&2
cat "$STUB_JSON"; exit "${STUB_RC:-1}"
EOF
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "$T_LOG_NOTIFY"\n' > "$T/stubs/terminal-notifier"
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "$T_LOG_OSASCRIPT"; exit "${STUB_OSASCRIPT_RC:-0}"\n' > "$T/stubs/osascript"
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "$T_LOG_OPEN"\n' > "$T/stubs/open"
printf '#!/bin/sh\nexit "${STUB_LAUNCHCTL_RC:-0}"\n' > "$T/stubs/launchctl"
chmod +x "$T"/stubs/*
export T_LOG_NOTIFY="$T/notify.log" T_LOG_OSASCRIPT="$T/osascript.log" T_LOG_OPEN="$T/open.log"

cat > "$HIVEGUARD_SCHED_PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>Label</key><string>com.hiveguard.osv-daily</string>
  <key>ProgramArguments</key>
  <array>
    <string>$HG/bin/hiveguard</string>
    <string>daily</string>
    <string>$T/proj</string>
    <string>--if-due</string>
  </array>
  <key>StartCalendarInterval</key>
  <dict><key>Hour</key><integer>10</integer><key>Minute</key><integer>0</integer></dict>
</dict></plist>
EOF

h12pkg() { printf '%s\0%s' "$1" "$2" | shasum | cut -c1-12; }
scan() { STUB_JSON="$1" "$HG/bin/osv-daily" "$T/proj" >/dev/null 2>&1 </dev/null; }
render() { "$HG/bin/osv-daily" --render >/dev/null 2>&1 </dev/null; }
reset_scan(){ rm -f "$HIVEGUARD_STATE" "$HIVEGUARD_RUN" "$HIVEGUARD_MARKERS" "$HIVEGUARD_COVERAGE" "$HIVEGUARD_ACKS" "$HIVEGUARD_PAUSES" "$HIVEGUARD_REPORT_OPENED" "$REPORT"; }
fresh() { rm -f "$HIVEGUARD_APP_PID"; printf 'mark_finder=0\n' > "$HIVEGUARD_CONFIG"; reset_scan; scan "$1"; }
count() { grep -o -- "$1" "${2:-$REPORT}" | wc -l | tr -d ' '; }         # rows are on one line: never grep -c
countF() { grep -oF -- "$1" "${2:-$REPORT}" | wc -l | tr -d ' '; }
cnt_in() { printf '%s\n' "$1" | grep -oF -- "$2" | wc -l | tr -d ' '; }    # count a fixed string inside a string
# one <tr> per line; newlines inside a row (a multi-route title) become spaces first
rows()   { tr '\n' ' ' < "${1:-$REPORT}" | sed 's#</tr>#</tr>\
#g'; }
row_of()  { rows | grep -F "<tr id=\"f-$1\">" | head -n1; }                  # the package row
note_of() { rows | grep -F "id=\"o-f-$1\"" | head -n1; }                     # the origin note row
state_pkg() {  # pkg jq-expr → value from the state's render.packages
  jq -r --arg n "$1" ".render.packages[] | select(.pkg==\$n) | $2" "$HIVEGUARD_STATE"
}
origin_of() { state_pkg "$1" '.origin' | jq -S -c . 2>/dev/null; }
has_origin() { state_pkg "$1" 'has("origin")'; }
markup() {   # counts of every origin marker in a report: class="org" srcbadge orgnote .org{
  printf '%s %s %s %s' "$(countF 'class="org"' "${1:-$REPORT}")" "$(countF 'srcbadge' "${1:-$REPORT}")" \
    "$(countF 'orgnote' "${1:-$REPORT}")" "$(countF '.org{' "${1:-$REPORT}")"
}
# the report split at the Acknowledged section (the page may be one long line)
active_part() { local a; a="$(tr '\n' ' ' < "$REPORT")"; printf '%s' "${a%%class=\"ackwrap\"*}"; }
acked_part()  { local a; a="$(tr '\n' ' ' < "$REPORT")"; case "$a" in *'class="ackwrap"'*) printf '%s' "${a#*class=\"ackwrap\"}" ;; esac; }
rowids() { grep -o '<tr id="f-[^"]*"' "${1:-$REPORT}" | paste -sd, -; }
nostamp() { sed -E 's/[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}/STAMP/g' "$1"; }
runfile() { jq -S 'del(.started_epoch, .finished_epoch, .stamp)' "$HIVEGUARD_RUN"; }

# synthetic osv-scanner output
pk() {  # name version eco id → one package object, one advisory, group severity 5.0
  jq -n -c --arg n "$1" --arg v "$2" --arg e "$3" --arg i "$4" \
    '{package:{name:$n,version:$v,ecosystem:$e},vulnerabilities:[{id:$i,summary:("s "+$i),affected:[]}],groups:[{ids:[$i],max_severity:"5.0"}]}'
}
wrap() { printf '{"results":[{"source":{"path":"%s","type":"lockfile"},"packages":[%s]}]}\n' "$1" "$2"; }

# --- projects ------------------------------------------------------------------
mkproj() { mkdir -p "$T/proj/$1/.git"; : > "$T/proj/$1/$2"; }             # dir, lockfile name
mkproj atb uv.lock;    cp "$FIX/uv-simple.lock.toml"    "$T/proj/atb/uv.lock"
mkproj ws uv.lock;     cp "$FIX/uv-workspace.lock.toml" "$T/proj/ws/uv.lock"
mkproj nws package-lock.json; cp "$FIX/npm-workspace.lock.json" "$T/proj/nws/package-lock.json"
ATB="$T/proj/atb/uv.lock"; WS="$T/proj/ws/uv.lock"; NWS="$T/proj/nws/package-lock.json"

wrap "$ATB" "$(pk srp 0.1.0 PyPI GHSA-A000-0001),$(pk urllib3 1.26.4 PyPI GHSA-A000-0002),$(pk pyyaml 5.3 PyPI GHSA-A000-0003)" > "$T/a.json"
jq -e . "$T/a.json" >/dev/null || echo "FAIL A fixture is not valid JSON"
HS="$(h12pkg "$ATB" srp)"; HU="$(h12pkg "$ATB" urllib3)"; HY="$(h12pkg "$ATB" pyyaml)"

# --- A. uv simple --------------------------------------------------------------
fresh "$T/a.json"; RC_A=$?
check "A: scan wrote a state and a report" "yes yes" "$([ -s "$HIVEGUARD_STATE" ] && echo yes) $([ -s "$REPORT" ] && echo yes)"
check "A: state origin srp (self, editable .)" '{"how":"self","source":"editable","where":"."}' "$(origin_of srp)"
check "A: state origin urllib3 (via boto3 → botocore)" '{"chains":[["boto3","botocore"]],"how":"transitive"}' "$(origin_of urllib3)"
check "A: state origin pyyaml (direct)" '{"how":"direct"}' "$(origin_of pyyaml)"
R="$(row_of "$HS")"
check "A: srp row: the name stays the first child of td.pk" "1" "$(cnt_in "$R" '<td class="pk">srp<span class="eco">')"
check "A: srp row has the local badge" "1" "$(cnt_in "$R" 'srcbadge">local')"
check "A: srp row line: this project's own package" "1" "$(cnt_in "$R" '<span class="org">this project&#x27;s own package</span>')"
check "A: exactly one note row, id o-f-<h12> of srp" "1 1" "$(countF '<tr class="orgnote"') $(countF "<tr class=\"orgnote\" id=\"o-f-$HS\"><td colspan=\"6\">")"
N="$(note_of "$HS")"
check "A: srp note: false alarm + not from PyPI + editable, ." "1 1 1" \
  "$(cnt_in "$N" 'most likely a false alarm') $(cnt_in "$N" 'not from PyPI') $(cnt_in "$N" '(editable, <code>.</code>)')"
check "A: the note sits directly after the srp row" "yes" \
  "$(rows | grep -A1 -F "<tr id=\"f-$HS\">" | sed -n 2p | grep -qF "id=\"o-f-$HS\"" && echo yes)"
R="$(row_of "$HU")"
check "A: urllib3 row: via boto3 → botocore, tooltip with the full route" "1 1" \
  "$(cnt_in "$R" '>via boto3 → botocore</span>') $(cnt_in "$R" 'title="boto3 → botocore → urllib3"')"
check "A: urllib3 has no badge and no note" "0 0" "$(cnt_in "$R" 'srcbadge') $(countF "id=\"o-f-$HU\"")"
check "A: pyyaml row: direct dependency" "1" "$(cnt_in "$(row_of "$HY")" '<span class="org">direct dependency</span>')"
check "A: origin CSS emitted once" "1 1" "$(countF '.org{') $(countF '.srcbadge{')"

# --- B. uv workspace -----------------------------------------------------------
wrap "$WS" "$(pk jinja2 2.10 PyPI GHSA-B000-0001),$(pk urllib3 1.26.4 PyPI GHSA-B000-0002),$(pk jmespath 0.10.0 PyPI GHSA-B000-0003),$(pk libb 0.2.0 PyPI GHSA-B000-0004)" > "$T/b.json"
fresh "$T/b.json"
check "B: state origin jinja2 (folder vendor/jinja2, direct of srp)" \
  '{"chains":[["srp"]],"how":"direct","rooted":true,"source":"directory","where":"vendor/jinja2"}' "$(origin_of jinja2)"
check "B: state origin urllib3 (direct of libb wins over srp → boto3 → botocore)" \
  '{"chains":[["libb"]],"how":"direct","rooted":true}' "$(origin_of urllib3)"
check "B: state origin libb (self, editable packages/libb)" '{"how":"self","source":"editable","where":"packages/libb"}' "$(origin_of libb)"
HJ="$(h12pkg "$WS" jinja2)"
check "B: jinja2 line + local badge" "1 1" \
  "$(cnt_in "$(row_of "$HJ")" '<span class="org">direct dependency of srp</span>') $(cnt_in "$(row_of "$HJ")" 'srcbadge">local')"
N="$(note_of "$HJ")"
check "B: jinja2 local note names the folder vendor/jinja2" "1 1 1" \
  "$(cnt_in "$N" '<b>Local package.</b>') $(cnt_in "$N" '(folder, <code>vendor/jinja2</code>)') $(cnt_in "$N" 'most likely a false alarm')"
check "B: urllib3: direct dependency of libb" "1" "$(cnt_in "$(row_of "$(h12pkg "$WS" urllib3)")" '<span class="org">direct dependency of libb</span>')"
check "B: jmespath: via srp → boto3" "1" "$(cnt_in "$(row_of "$(h12pkg "$WS" jmespath)")" '>via srp → boto3</span>')"
check "B: libb: workspace member of this project" "1" "$(cnt_in "$(row_of "$(h12pkg "$WS" libb)")" '<span class="org">workspace member of this project</span>')"

# --- C. npm workspace ----------------------------------------------------------
wrap "$NWS" "$(pk qs 6.5.1 npm GHSA-C000-0001),$(pk ms 2.0.0 npm GHSA-C000-0002),$(pk minimist 0.0.8 npm GHSA-C000-0003)" > "$T/c.json"
fresh "$T/c.json"
check "C: state origin qs (direct of @fixture/tools)" '{"chains":[["@fixture/tools"]],"how":"direct","rooted":true}' "$(origin_of qs)"
check "C: state origin ms 2.0.0 (two routes)" \
  '{"chains":[["origin-fixture-app","express","debug"],["origin-fixture-app","localdep","debug"]],"how":"transitive","rooted":true}' "$(origin_of ms)"
check "C: qs: direct dependency of @fixture/tools" "1" "$(cnt_in "$(row_of "$(h12pkg "$NWS" qs)")" '<span class="org">direct dependency of @fixture/tools</span>')"
R="$(row_of "$(h12pkg "$NWS" ms)")"
check "C: ms 2.0.0: via origin-fixture-app → express → debug +1 more" "1" "$(cnt_in "$R" '>via origin-fixture-app → express → debug +1 more</span>')"
check "C: ms 2.0.0 tooltip lists both routes" "1 1" \
  "$(cnt_in "$R" 'origin-fixture-app → express → debug → ms') $(cnt_in "$R" 'origin-fixture-app → localdep → debug → ms')"
check "C: minimist: direct dependency of @fixture/tools" "1" "$(cnt_in "$(row_of "$(h12pkg "$NWS" minimist)")" '<span class="org">direct dependency of @fixture/tools</span>')"
check "C: registry packages: no badge, no note" "0 0" "$(countF 'srcbadge">') $(countF 'orgnote')"
wrap "$NWS" "$(pk ms 0.7.0 npm GHSA-C000-0004)" > "$T/c2.json"
fresh "$T/c2.json"
check "C: ms 0.7.0 (dev of the root): direct dependency of origin-fixture-app" "1" \
  "$(cnt_in "$(row_of "$(h12pkg "$NWS" ms)")" '<span class="org">direct dependency of origin-fixture-app</span>')"
check "C: ms 0.7.0: no note" "0" "$(countF 'orgnote')"

# --- D. no effect --------------------------------------------------------------
fresh "$T/a.json"
jq -S -c '{findings, counts}' "$HIVEGUARD_STATE" > "$T/d.with"; runfile > "$T/d.run.with"; ROWS_WITH="$(rowids)"
cp "$ATB" "$T/atb.lock"; : > "$ATB"
fresh "$T/a.json"; RC_D=$?
check "D: scan rc unchanged by the lockfile" "$RC_A" "$RC_D"
jq -S -c '{findings, counts}' "$HIVEGUARD_STATE" > "$T/d.without"; runfile > "$T/d.run.without"
cmp -s "$T/d.with" "$T/d.without"; check "D: findings and counts identical" "0" "$?"
cmp -s "$T/d.run.with" "$T/d.run.without"; check "D: osv-run.json identical (minus timestamps)" "0" "$?"
check "D: the same rows in the same order" "$ROWS_WITH" "$(rowids)"
check "D: rows present (3)" "3" "$(count '<tr id="f-')"
check "D: emptied lockfile → no origin key in the state" "false false false" "$(has_origin srp) $(has_origin urllib3) $(has_origin pyyaml)"
check "D: emptied lockfile → no origin markup (org srcbadge orgnote .org{)" "0 0 0 0" "$(markup)"
cp "$REPORT" "$T/d1.html"
fresh "$T/a.json"
if cmp -s "$T/d1.html" "$REPORT"; then D2=0
else nostamp "$T/d1.html" > "$T/d1.n"; nostamp "$REPORT" > "$T/d2.n"; cmp -s "$T/d1.n" "$T/d2.n"; D2=$?; fi
check "D: a second such run is byte-identical (stamp normalised if the minute turned)" "0" "$D2"
cp "$T/atb.lock" "$ATB"

# --- E. render parity and old state --------------------------------------------
fresh "$T/a.json"
cp "$REPORT" "$T/e.scan.html"; cp "$HIVEGUARD_STATE" "$T/e.state"
render; check "E: render rc" "0" "$?"
cmp -s "$T/e.scan.html" "$REPORT"; check "E: --render byte-identical to the scan's report" "0" "$?"
check "E: the rendered report shows the origins" "yes" "$([ "$(countF 'srcbadge">local')" -ge 1 ] && echo yes)"
jq 'del(.render.packages[].origin)' "$T/e.state" > "$HIVEGUARD_STATE"
render; check "E: state without origin keys → render rc 0" "0" "$?"
check "E: ... no origin markup" "0 0 0 0" "$(markup)"
check "E: ... the same rows in the same order" "$ROWS_WITH" "$(rowids)"
nostamp "$REPORT" > "$T/e.n"; nostamp "$T/d1.html" > "$T/d1.n"
cmp -s "$T/d1.n" "$T/e.n"; check "E: ... equals the report of an origin-less scan (stamp normalised)" "0" "$?"
jq '(.render.packages[] | select(.pkg=="srp") | .origin) = "x"
  | (.render.packages[] | select(.pkg=="urllib3") | .origin) = {"how":"transitive","chains":"x","source":"nope"}' \
  "$T/e.state" > "$HIVEGUARD_STATE"
render; check "E: wrong-typed origins → render rc 0" "0" "$?"
check "E: ... srp loses its label and note, urllib3 shows a bare 'transitive dependency'" "0 0 1" \
  "$(cnt_in "$(row_of "$HS")" 'class="org"') $(countF 'orgnote') $(cnt_in "$(row_of "$HU")" '<span class="org">transitive dependency</span>')"
check "E: ... the unknown source kind gives no badge" "0" "$(countF 'srcbadge')"
cp "$T/e.state" "$HIVEGUARD_STATE"; render
cmp -s "$T/e.scan.html" "$REPORT"; check "E: restored state → the scan's report again" "0" "$?"

# --- F. mutes ------------------------------------------------------------------
fresh "$T/a.json"
"$HG/bin/hiveguard" ack "$ATB" srp >/dev/null 2>&1 </dev/null; check "F: ack rc" "0" "$?"
ACKED="$(acked_part)"; ACTIVE="$(active_part)"
check "F: srp row moved to Acknowledged" "0 1" "$(cnt_in "$ACTIVE" "<tr id=\"f-$HS\">") $(cnt_in "$ACKED" "<tr id=\"f-$HS\">")"
check "F: the acked srp row keeps the badge, the line and the note" "1 1 1" \
  "$(cnt_in "$(row_of "$HS")" 'srcbadge">local') $(cnt_in "$(row_of "$HS")" 'this project&#x27;s own package') $(cnt_in "$ACKED" "<tr class=\"orgnote\" id=\"o-f-$HS\">")"
check "F: the ack store holds no origin" "0" "$(grep -c origin "$HIVEGUARD_ACKS")"
check "F: the ack store names srp" "yes" "$(jq -r --arg s "$ATB" '.packages[$s] | has("srp")' "$HIVEGUARD_ACKS" 2>/dev/null | sed 's/true/yes/')"
reset_scan
printf '{"schema":2,"projects":{},"packages":{"%s":{"srp":{"ids":["GHSA-A000-0001"],"since":"x"}}}}\n' "$ATB" > "$HIVEGUARD_ACKS"
scan "$T/a.json"
ACKED="$(acked_part)"
check "F: an ack written before the scan still mutes srp" "1" "$(cnt_in "$ACKED" "<tr id=\"f-$HS\">")"
check "F: ... and the muted row has its note" "1" "$(cnt_in "$ACKED" "id=\"o-f-$HS\"")"
mkproj gitp uv.lock; GITP="$T/proj/gitp/uv.lock"
cat > "$GITP" <<'EOF'
version = 1
requires-python = ">=3.11"

[[package]]
name = "gapp"
version = "0.1.0"
source = { editable = "." }
dependencies = [
    { name = "gp" },
]

[[package]]
name = "gp"
version = "1.0.0"
source = { git = "https://user:s3cretTok@github.com/example/gp.git?rev=abc#abc123" }
EOF
wrap "$GITP" "$(pk gp 1.0.0 PyPI GHSA-F000-0001)" > "$T/f.json"
fresh "$T/f.json"
HG1="$(h12pkg "$GITP" gp)"
check "F: git source: state origin, credentials and query stripped, ref kept" \
  '{"how":"direct","source":"git","where":"https://github.com/example/gp.git#abc123"}' "$(origin_of gp)"
check "F: git source: badge git, Not from the registry, no false alarm" "1 1 0" \
  "$(cnt_in "$(row_of "$HG1")" 'srcbadge ext">git') $(cnt_in "$(note_of "$HG1")" 'Not from the registry') $(countF 'false alarm')"
check "F: git source: the line says direct dependency" "1" "$(cnt_in "$(row_of "$HG1")" '<span class="org">direct dependency</span>')"
check "F: the credential is in neither the state nor the report" "0 0" "$(grep -c s3cretTok "$HIVEGUARD_STATE") $(countF s3cretTok)"
rm -rf "$T/proj/gitp"

# --- G. hostile and broken input -----------------------------------------------
mkproj hostile uv.lock; HOST="$T/proj/hostile/uv.lock"
cat > "$HOST" <<'EOF'
version = 1

[[package]]
name = "a<b>&\"c"
version = "1.0.0"
source = { editable = "." }
EOF
wrap "$HOST" "$(pk 'a<b>&"c' 1.0.0 PyPI GHSA-G000-0001)" > "$T/g.json"
jq -e . "$T/g.json" >/dev/null || echo "FAIL G fixture is not valid JSON"
fresh "$T/g.json"
check "G: hostile name: origin saved (self)" '{"how":"self","source":"editable","where":"."}' "$(origin_of 'a<b>&"c')"
check "G: the raw name never appears in the report" "0 0" "$(countF '<b>&"c') $(countF 'a<b>')"
check "G: the escaped name is in the cell and in the note" "1 1" \
  "$(countF '<td class="pk">a&lt;b&gt;&amp;&quot;c<span class="eco">') $(cnt_in "$(note_of "$(h12pkg "$HOST" 'a<b>&"c')")" '<code>a&lt;b&gt;&amp;&quot;c</code>')"
rm -rf "$T/proj/hostile"

broken() {  # desc dir lockname setup-fn pkgline
  local d="$1" lk="$2" mk="$3"
  local src="$T/proj/$d/$lk"
  mkproj "$d" "$lk"; wrap "$src" "$(pk qs 6.5.1 npm GHSA-G000-0002)" > "$T/g-$d.json"
  fresh "$T/g-$d.json"; local rc_base=$?                         # baseline: empty lockfile
  rm -f "$src"; "$mk" "$src"
  fresh "$T/g-$d.json"; local rc=$?
  check "G: $d: scan rc as with an empty lockfile" "$rc_base" "$rc"
  check "G: $d: the finding is still reported" "1" "$(count '<tr id="f-')"
  check "G: $d: no origin in the state, no origin markup" "false 0 0 0 0" "$(has_origin qs) $(markup)"
  rm -rf "$T/proj/$d"
}
mk_badtoml() { printf '[[package]\nname = "qs\nversion = \n' > "$1"; }
mk_dir()     { mkdir -p "$1"; }
mk_npm1()    { printf '{"name":"x","lockfileVersion":1,"requires":true,"dependencies":{"qs":{"version":"6.5.1"}}}\n' > "$1"; }
broken badtoml uv.lock mk_badtoml
broken dirlock uv.lock mk_dir
broken npm1 package-lock.json mk_npm1

# --- H. python without tomllib ---------------------------------------------------
if [ -x /usr/bin/python3 ] && ! /usr/bin/python3 -c 'import tomllib' >/dev/null 2>&1; then
  mkdir -p "$T/py-old"; ln -s /usr/bin/python3 "$T/py-old/python3"
  HIVEGUARD_TOOL_PATH="$T/py-old:$T/stubs" PATH="$T/py-old:$PATH" fresh "$T/a.json"; RC_H=$?
  check "H: old python ($(/usr/bin/python3 -V 2>&1)): scan rc as with tomllib" "$RC_A" "$RC_H"
  check "H: ... the findings are reported" "3" "$(count '<tr id="f-')"
  check "H: ... uv rows carry no origin" "false false false" "$(has_origin srp) $(has_origin urllib3) $(has_origin pyyaml)"
  check "H: ... no origin markup" "0 0 0 0" "$(markup)"
else
  echo "skip H: /usr/bin/python3 is missing or has tomllib — nothing to test"
fi

# --- I. merged versions and duplicate lockfile entries ---------------------------
# A record merged from two versions of one name shows only the first version, so
# it carries no origin at all (its source, parent and route would describe one
# copy). A (name, version) listed twice in uv.lock with two sources → no source.
mkproj mv uv.lock; MV="$T/proj/mv/uv.lock"
uvlock() {  # file, then "version|source" per foo entry; app depends on every one
  local f="$1" deps="" body="" e; shift
  for e in "$@"; do
    deps="$deps{ name = \"foo\", version = \"${e%%|*}\" }, "
    body="$body[[package]]
name = \"foo\"
version = \"${e%%|*}\"
source = { ${e#*|} }

"
  done
  printf 'version = 1\n\n[[package]]\nname = "app"\nversion = "0.1.0"\nsource = { virtual = "." }\ndependencies = [ %s]\n\n%s' "$deps" "$body" > "$f"
}
wrap "$MV" "$(pk foo 0.1.0 PyPI GHSA-I000-0001),$(pk foo 2.0 PyPI GHSA-I000-0002)" > "$T/i.json"
jq -e . "$T/i.json" >/dev/null || echo "FAIL I fixture is not valid JSON"
uvlock "$MV" '0.1.0|editable = "vendor/foo"' '2.0|registry = "https://pypi.org/simple"'
fresh "$T/i.json"; RC_I=$?
check "I: two versions (editable + registry) merge into one record with both advisories" "0.1.0 GHSA-I000-0001,GHSA-I000-0002" \
  "$(state_pkg foo '.version') $(state_pkg foo '.ids | join(",")')"
check "I: ... and the merged record has no origin key" "false" "$(has_origin foo)"
check "I: ... no local badge, no false-alarm note" "0 0" "$(countF 'srcbadge') $(countF 'false alarm')"
jq -S -c '{findings, counts}' "$HIVEGUARD_STATE" > "$T/i.with"; runfile > "$T/i.run.with"
: > "$MV"
fresh "$T/i.json"; RC_I0=$?
jq -S -c '{findings, counts}' "$HIVEGUARD_STATE" > "$T/i.without"; runfile > "$T/i.run.without"
check "I: ... scan rc as with an emptied lockfile" "$RC_I0" "$RC_I"
cmp -s "$T/i.with" "$T/i.without"; check "I: ... findings and counts as with an emptied lockfile" "0" "$?"
cmp -s "$T/i.run.with" "$T/i.run.without"; check "I: ... osv-run.json as with an emptied lockfile" "0" "$?"
uvlock "$MV" '0.1.0|registry = "https://pypi.org/simple"' '2.0|registry = "https://pypi.org/simple"'
fresh "$T/i.json"
check "I: two registry versions merged → no origin key either" "false" "$(has_origin foo)"
uvlock "$MV" '2.0|editable = "vendor/foo"'
printf '{"results":[{"source":{"path":"%s","type":"lockfile"},"packages":[%s]},{"source":{"path":"%s","type":"lockfile"},"packages":[%s]}]}\n' \
  "$MV" "$(pk foo 2.0 PyPI GHSA-I000-0002)" "$MV" "$(pk foo 2.0 PyPI GHSA-I000-0002)" > "$T/i2.json"
fresh "$T/i2.json"
check "I: one version emitted twice (same path) → origin kept" '{"how":"direct","source":"editable","where":"vendor/foo"}' "$(origin_of foo)"
check "I: ... and counted once" "1" "$(count '<tr id="f-')"
wrap "$MV" "$(pk foo 1.0 PyPI GHSA-I000-0003)" > "$T/i3.json"
uvlock "$MV" '1.0|path = "wheels/foo-1.0-py3-none-any.whl"' '1.0|registry = "https://pypi.org/simple"'
fresh "$T/i3.json"
check "I: foo 1.0 twice in uv.lock, local wheel first → no source" '{"how":"direct"}' "$(origin_of foo)"
uvlock "$MV" '1.0|registry = "https://pypi.org/simple"' '1.0|path = "wheels/foo-1.0-py3-none-any.whl"'
fresh "$T/i3.json"
check "I: ... registry first → no source" '{"how":"direct"}' "$(origin_of foo)"
check "I: ... no local badge, no false-alarm note" "0 0" "$(countF 'srcbadge') $(countF 'false alarm')"
uvlock "$MV" '1.0|path = "wheels/foo-1.0-py3-none-any.whl"' '1.0|path = "wheels/foo-1.0-py3-none-any.whl"'
fresh "$T/i3.json"
check "I: foo 1.0 twice, both the same local wheel → label kept" \
  '{"how":"direct","source":"path","where":"wheels/foo-1.0-py3-none-any.whl"}' "$(origin_of foo)"
rm -rf "$T/proj/mv"

# --- J. root collisions and secrets in lockfile URLs ------------------------------
# "self" only when EVERY instance of the name and version is a root; a root plus a
# registry copy of the same name and version is ambiguous → no claim on how.
mkproj rc package-lock.json; RC="$T/proj/rc/package-lock.json"
cat > "$RC" <<'EOF'
{"name":"ms","version":"2.1.2","lockfileVersion":3,"packages":{
 "":{"name":"ms","version":"2.1.2","dependencies":{"debug":"^4"}},
 "node_modules/debug":{"version":"4.3.4","resolved":"https://registry.npmjs.org/debug/-/debug-4.3.4.tgz","dependencies":{"ms":"2.1.2"}},
 "node_modules/ms":{"version":"2.1.2","resolved":"https://registry.npmjs.org/ms/-/ms-2.1.2.tgz"}}}
EOF
wrap "$RC" "$(pk ms 2.1.2 npm GHSA-J000-0001)" > "$T/j1.json"
fresh "$T/j1.json"
check "J: npm root named like a registry dep (same version) → no origin key" "false" "$(has_origin ms)"
check "J: ... the row does not say this project's own package" "0 0" \
  "$(countF 'own package') $(cnt_in "$(row_of "$(h12pkg "$RC" ms)")" 'class="org"')"
cat > "$RC" <<'EOF'
{"name":"ms","version":"2.1.2","lockfileVersion":3,"packages":{
 "":{"name":"ms","version":"2.1.2","dependencies":{"debug":"^4"}},
 "node_modules/debug":{"version":"4.3.4","resolved":"https://registry.npmjs.org/debug/-/debug-4.3.4.tgz"}}}
EOF
fresh "$T/j1.json"
check "J: the same root alone (genuine root) → self" '{"how":"self","source":"virtual","where":"."}' "$(origin_of ms)"
check "J: ... this project's own package" "1" "$(cnt_in "$(row_of "$(h12pkg "$RC" ms)")" "this project&#x27;s own package")"
cat > "$RC" <<'EOF'
{"name":"mono","version":"1.0.0","lockfileVersion":3,"packages":{
 "":{"name":"mono","version":"1.0.0","workspaces":["packages/*"]},
 "packages/utils":{"name":"utils","version":"1.0.0","dependencies":{"x":"1"}},
 "node_modules/utils":{"resolved":"packages/utils","link":true},
 "node_modules/x":{"version":"1.0.0","resolved":"https://registry.npmjs.org/x/-/x-1.0.0.tgz","dependencies":{"utils":"1.0.0"}},
 "node_modules/x/node_modules/utils":{"version":"1.0.0","resolved":"https://registry.npmjs.org/utils/-/utils-1.0.0.tgz"}}}
EOF
wrap "$RC" "$(pk utils 1.0.0 npm GHSA-J000-0002)" > "$T/j2.json"
fresh "$T/j2.json"
check "J: workspace member plus a nested registry copy → no origin key" "false" "$(has_origin utils)"
check "J: ... no line, no badge, no note" "0 0 0" "$(countF 'class="org"') $(countF 'srcbadge">') $(countF 'orgnote"')"
rm -rf "$T/proj/rc"

mkproj sec uv.lock; SEC="$T/proj/sec/uv.lock"
cat > "$SEC" <<'EOF'
version = 1

[[package]]
name = "sapp"
version = "0.1.0"
source = { virtual = "." }
dependencies = [ { name = "priv" }, { name = "pw" } ]

[[package]]
name = "priv"
version = "1.0"
source = { url = "https://dl.example.com/priv-1.0-py3-none-any.whl?token=SECRETQ1" }

[[package]]
name = "pw"
version = "2.0"
source = { url = "https://user:p@ssW0rd@dl.example.com/pw-2.0.tar.gz" }
EOF
wrap "$SEC" "$(pk priv 1.0 PyPI GHSA-J000-0003),$(pk pw 2.0 PyPI GHSA-J000-0004)" > "$T/j3.json"
fresh "$T/j3.json"
check "J: uv url with a query token → query dropped" \
  '{"how":"direct","source":"url","where":"https://dl.example.com/priv-1.0-py3-none-any.whl"}' "$(origin_of priv)"
check "J: uv url with an @ in the password → userinfo dropped up to the last @" \
  '{"how":"direct","source":"url","where":"https://dl.example.com/pw-2.0.tar.gz"}' "$(origin_of pw)"
check "J: ... the secrets are in neither the state nor the report" "0 0 0 0" \
  "$(grep -c SECRETQ1 "$HIVEGUARD_STATE") $(countF SECRETQ1) $(grep -c 'ssW0rd' "$HIVEGUARD_STATE") $(countF 'ssW0rd')"
rm -rf "$T/proj/sec"
mkproj ngit package-lock.json; NGIT="$T/proj/ngit/package-lock.json"
cat > "$NGIT" <<'EOF'
{"name":"napp","version":"1.0.0","lockfileVersion":3,"packages":{
 "":{"name":"napp","version":"1.0.0","dependencies":{"gx":"github:o/gx"}},
 "node_modules/gx":{"version":"3.0.0","resolved":"git+https://bot:t@k3nX@github.com/o/gx.git?auth=Q9SECRET#0123abcd"}}}
EOF
wrap "$NGIT" "$(pk gx 3.0.0 npm GHSA-J000-0005)" > "$T/j4.json"
fresh "$T/j4.json"
check "J: npm git resolved → userinfo and query dropped, the ref kept" \
  '{"how":"direct","source":"git","where":"git+https://github.com/o/gx.git#0123abcd"}' "$(origin_of gx)"
check "J: ... the secrets are in neither the state nor the report" "0 0 0 0" \
  "$(grep -c Q9SECRET "$HIVEGUARD_STATE") $(countF Q9SECRET) $(grep -c 'k3nX' "$HIVEGUARD_STATE") $(countF 'k3nX')"
check "J: ... the ref is shown in the note" "1" "$(cnt_in "$(note_of "$(h12pkg "$NGIT" gx)")" '<code>git+https://github.com/o/gx.git#0123abcd</code>')"
rm -rf "$T/proj/ngit"

# --- K. more versions, an npm file: folder, a partial mute, CSS per part -----------
mkproj k3 uv.lock; K3="$T/proj/k3/uv.lock"
uvlock "$K3" '1.0|registry = "https://pypi.org/simple"' '2.0|editable = "vendor/foo"' '3.0|registry = "https://pypi.org/simple"'
wrap "$K3" "$(pk foo 1.0 PyPI GHSA-K000-0001),$(pk foo 2.0 PyPI GHSA-K000-0002),$(pk foo 3.0 PyPI GHSA-K000-0003)" > "$T/k1.json"
fresh "$T/k1.json"
check "K: three versions of one package → no origin key, no badge" "false 0" "$(has_origin foo) $(countF 'srcbadge')"
uvlock "$K3" '1.0|path = "wheels/foo-1.0-py3-none-any.whl"' '1.0|registry = "https://pypi.org/simple"' '1.0|path = "wheels/foo-1.0-py3-none-any.whl"'
wrap "$K3" "$(pk foo 1.0 PyPI GHSA-K000-0001)" > "$T/k2.json"
fresh "$T/k2.json"
check "K: three duplicate uv.lock entries (local, registry, local) → no source" '{"how":"direct"}' "$(origin_of foo)"
check "K: ... no local badge, no note" "0 0" "$(countF 'srcbadge') $(countF 'orgnote')"
rm -rf "$T/proj/k3"

mkproj nfile package-lock.json; NFILE="$T/proj/nfile/package-lock.json"
cat > "$NFILE" <<'EOF'
{"name":"fapp","version":"1.0.0","lockfileVersion":3,"packages":{
 "":{"name":"fapp","version":"1.0.0","dependencies":{"localpkg":"file:vendor/localpkg"}},
 "vendor/localpkg":{"name":"localpkg","version":"1.2.3"},
 "node_modules/localpkg":{"resolved":"vendor/localpkg","link":true}}}
EOF
wrap "$NFILE" "$(pk localpkg 1.2.3 npm GHSA-K000-0004)" > "$T/k3.json"
fresh "$T/k3.json"
HF="$(h12pkg "$NFILE" localpkg)"
check "K: npm file: folder → origin directory, direct" '{"how":"direct","source":"directory","where":"vendor/localpkg"}' "$(origin_of localpkg)"
check "K: ... local badge and direct dependency on the row" "1 1" \
  "$(cnt_in "$(row_of "$HF")" 'srcbadge">local') $(cnt_in "$(row_of "$HF")" '<span class="org">direct dependency</span>')"
N="$(note_of "$HF")"
check "K: ... the local note: folder vendor/localpkg, not from the npm registry" "1 1 1" \
  "$(cnt_in "$N" '<b>Local package.</b>') $(cnt_in "$N" '(folder, <code>vendor/localpkg</code>)') $(cnt_in "$N" 'not from the npm registry')"
rm -rf "$T/proj/nfile"

# a partially muted package: the acked advisory sits in Acknowledged, the new one
# pierces the mute in the active section; both rows carry a note with its own id
reset_scan
wrap "$ATB" "$(pk srp 0.1.0 PyPI GHSA-A000-0001),$(pk srp 0.1.0 PyPI GHSA-A000-0009)" > "$T/k4.json"
printf '{"schema":2,"projects":{},"packages":{"%s":{"srp":{"ids":["GHSA-A000-0001"],"since":"x"}}}}\n' "$ATB" > "$HIVEGUARD_ACKS"
scan "$T/k4.json"
ACKED="$(acked_part)"; ACTIVE="$(active_part)"
check "K: partial mute: the active row and its note (plain id)" "1 1" \
  "$(cnt_in "$ACTIVE" "<tr id=\"f-$HS\">") $(cnt_in "$ACTIVE" "<tr class=\"orgnote\" id=\"o-f-$HS\">")"
check "K: ... the acked twin and its note (suffix -k)" "1 1" \
  "$(cnt_in "$ACKED" "<tr id=\"f-$HS-k\">") $(cnt_in "$ACKED" "<tr class=\"orgnote\" id=\"o-f-$HS-k\">")"
check "K: ... two notes in all, ids distinct" "2 2" \
  "$(countF '<tr class="orgnote"') $(grep -o 'id="o-f-[^"]*"' "$REPORT" | sort -u | wc -l | tr -d ' ')"

# lines only (registry packages): the line CSS, no badge or note CSS
wrap "$NWS" "$(pk qs 6.5.1 npm GHSA-C000-0001)" > "$T/k5.json"
fresh "$T/k5.json"
check "K: a report with lines only: the line CSS, no badge or note CSS" "1 0 0 0" \
  "$(countF '.org{') $(countF '.srcbadge{') $(countF 'tr.orgnote') $(countF 'srcbadge')"

check "no .tmp left" "0" "$(ls "$HOME/.hiveguard" | grep -c '\.tmp$')"
exit "$FAILED"
