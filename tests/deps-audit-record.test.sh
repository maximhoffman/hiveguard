#!/usr/bin/env bash
# deps-audit-record.test.sh — `hiveguard scan` (bin/deps-audit) remembers the
# last manual check in manual-scan.json (HIVEGUARD_MANUAL_SCAN), which
# `hiveguard status` shows.
#
# Covers: the recorded fields for rc 0 / 1 / 128 / a failing rc, --global, no
# record when the scanner was never reached, the atomic write (temp file in the
# same folder + mv, nothing left behind), and that a failing write changes
# neither the output nor the exit code.
#
# Fully offline: osv-scanner and npm are stubs first on PATH; --no-refresh so
# the list of compromised packages and the release lookup never run. Isolated
# HOME; the real ~/.hiveguard is never touched.
# bash 3.2 compatible (no associative arrays, no empty-array expansion under -u).
set -uo pipefail          # deliberately not -e: a failed check must not abort

HG="$(cd "$(dirname "$0")/.." && pwd)"
DA="$HG/bin/deps-audit"

FAILS=0
ok()   { printf 'ok   %s\n' "$1"; }
bad()  { printf 'FAIL %s\n' "$1"; FAILS=$((FAILS + 1)); }
check() {  # label expected actual
  if [ "$2" = "$3" ]; then ok "$1"; else bad "$1
       expected: [$2]
       got:      [$3]"; fi
}
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }

. "$(dirname "${BASH_SOURCE[0]}")/sandbox.sh" || exit 1
hg_sandbox hg-test; T="$HG_SANDBOX"
trap 'chmod -R u+w "$T" 2>/dev/null; hg_sandbox_cleanup' EXIT
export HOME="$T/home"; mkdir -p "$HOME/.hiveguard" "$T/stubs" "$T/proj/app" "$T/npmg" "$HOME/.local/share/uv/tools"
export HIVEGUARD_COMPROMISED_DOWNLOAD=0
export HIVEGUARD_MANUAL_SCAN="$T/state/manual-scan.json"     # folder created by deps-audit
export T_LOG_OSV="$T/osv.log"

# osv-scanner stub: a table on stdout, STUB_OSV_ERR on stderr, exit STUB_OSV_RC
cat > "$T/stubs/osv-scanner" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$T_LOG_OSV"
echo "| OSV URL | PACKAGE | VERSION |"
[ -n "${STUB_OSV_ERR:-}" ] && printf '%s\n' "$STUB_OSV_ERR" >&2
exit "${STUB_OSV_RC:-0}"
EOF
printf '#!/bin/sh\necho "%s"\n' "$T/npmg" > "$T/stubs/npm"
chmod +x "$T"/stubs/*
export PATH="$T/stubs:$PATH"

M="$HIVEGUARD_MANUAL_SCAN"
da() { "$DA" --no-refresh "$@"; }
field() { jq -c "$1" "$M"; }

# --- rc 0: nothing found --------------------------------------------------------
out="$(STUB_OSV_RC=0 da "$T/proj/app" 2>&1)"; rc=$?
check "rc 0: exit 0" 0 "$rc"
check "the stub scanner ran" 1 "$(grep -c "scan --recursive $T/proj/app" "$T_LOG_OSV")"
check "rc 0: file written (folder created)" true "$([ -f "$M" ] && echo true || echo false)"
check "rc 0: fields" "[1,\"project\",\"$T/proj/app\",true,0,{\"folders\":1,\"with_findings\":0,\"no_sources\":0}]" \
  "$(field '[.schema, .scope, .target, .ok, .rc, .counts]')"
check "rc 0: folders list" "[{\"path\":\"$T/proj/app\",\"rc\":0,\"local_copy_epoch\":null}]" "$(field '.folders')"
check "stamp format" true "$(field '.stamp | test("^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$")')"
NOW="$(date +%s)"
check "epochs: ints, started <= finished, recent" true \
  "$(jq --argjson n "$NOW" '(.started_epoch|type)=="number" and .started_epoch <= .finished_epoch and ($n - .finished_epoch) < 60' "$M")"
check "rc 0: output unchanged (done line)" 1 "$(printf '%s\n' "$out" | grep -c '^✅ done')"

# --- rc 1: vulnerabilities found (an answer, not an error) ----------------------
ino0="$(ls -i "$M" | awk '{print $1}')"
STUB_OSV_RC=1 da "$T/proj/app" >/dev/null 2>&1; rc=$?
check "rc 1: exit 0" 0 "$rc"
check "rc 1: ok, rc 1, one folder with findings" "[true,1,{\"folders\":1,\"with_findings\":1,\"no_sources\":0}]" \
  "$(field '[.ok, .rc, .counts]')"
check "atomic: replaced by a move (new inode)" true "$([ "$(ls -i "$M" | awk '{print $1}')" != "$ino0" ] && echo true || echo false)"
check "atomic: no temp file left behind" "manual-scan.json" "$(ls -A "$T/state" | paste -sd' ' -)"

# --- rc 128: no package sources --------------------------------------------------
STUB_OSV_RC=128 da "$T/proj/app" >/dev/null 2>&1
check "rc 128: ok, counted as no sources" "[true,128,{\"folders\":1,\"with_findings\":0,\"no_sources\":1}]" \
  "$(field '[.ok, .rc, .counts]')"

# --- a failing rc -----------------------------------------------------------------
out="$(STUB_OSV_RC=2 STUB_OSV_ERR="boom: network down" da "$T/proj/app" 2>&1)"; rc=$?
check "failing rc: exit 1" 1 "$rc"
check "failing rc: not ok, rc 2, counts null" "[false,2,null]" "$(field '[.ok, .rc, .counts]')"
check "failing rc: the failure is still said" 1 "$(printf '%s\n' "$out" | grep -c 'osv-scanner failed (exit 2): boom: network down')"

# --- a relative target is recorded as an absolute path ----------------------------
(cd "$T/proj" && STUB_OSV_RC=0 "$DA" --no-refresh app >/dev/null 2>&1)
check "relative target → absolute path" "\"$T/proj/app\"" "$(field '.target')"

# --- --global: npm -g and uv tools ---------------------------------------------------
STUB_OSV_RC=0 da --global >/dev/null 2>&1; rc=$?
check "global: exit 0" 0 "$rc"
check "global: scope, label, two folders" "[\"global\",\"global installs\",true,0,2]" \
  "$(field '[.scope, .target, .ok, .rc, .counts.folders]')"
check "global: folder paths" "$T/npmg|$HOME/.local/share/uv/tools" "$(jq -r '[.folders[].path]|join("|")' "$M")"

# --- the scanner never reached → the previous record stays ------------------------
cp "$M" "$T/prev.json"
da "$T/no-such-dir" >/dev/null 2>&1; rc=$?
check "missing folder: exit 1" 1 "$rc"
check "missing folder: record unchanged" "$(cat "$T/prev.json")" "$(cat "$M")"
out="$(PATH="/usr/bin:/bin" "$DA" --no-refresh "$T/proj/app" 2>&1)"; rc=$?
check "no osv-scanner: exit 1 with its message" "1 osv-scanner not found (brew install osv-scanner)" "$rc $out"
check "no osv-scanner: record unchanged" "$(cat "$T/prev.json")" "$(cat "$M")"
rm -f "$M"
mv "$HOME/.local/share/uv/tools" "$T/uv.bak"; mv "$T/npmg" "$T/npmg.bak"
STUB_OSV_RC=0 da --global >/dev/null 2>&1
check "global with no folders: nothing recorded" false "$([ -e "$M" ] && echo true || echo false)"
mv "$T/uv.bak" "$HOME/.local/share/uv/tools"; mv "$T/npmg.bak" "$T/npmg"

# --- a failing write changes neither output nor exit code ---------------------------
for r in 0 1 2; do
  ref="$(HIVEGUARD_MANUAL_SCAN="$T/ref/manual-scan.json" STUB_OSV_RC=$r da "$T/proj/app" 2>&1)"; ref_rc=$?
  mkdir -p "$T/ro"; chmod 555 "$T/ro"
  got="$(HIVEGUARD_MANUAL_SCAN="$T/ro/manual-scan.json" STUB_OSV_RC=$r da "$T/proj/app" 2>&1)"; got_rc=$?
  check "unwritable folder (rc $r): same exit code" "$ref_rc" "$got_rc"
  check "unwritable folder (rc $r): same output" "$ref" "$got"
  check "unwritable folder (rc $r): nothing written" "" "$(ls -A "$T/ro")"
  chmod 755 "$T/ro"
  : > "$T/afile"
  got="$(HIVEGUARD_MANUAL_SCAN="$T/afile/manual-scan.json" STUB_OSV_RC=$r da "$T/proj/app" 2>&1)"; got_rc=$?
  check "parent is a file (rc $r): same exit code + output" "$ref_rc $ref" "$got_rc $got"
done

# --- the default path is under HOME, and status reads it -----------------------------
( unset HIVEGUARD_MANUAL_SCAN; STUB_OSV_RC=1 "$DA" --no-refresh "$T/proj/app" >/dev/null 2>&1 )
check "default path: ~/.hiveguard/manual-scan.json" "\"$T/proj/app\"" "$(jq -c '.target' "$HOME/.hiveguard/manual-scan.json")"
export HIVEGUARD_TOOL_PATH="$T/stubs" HIVEGUARD_SCHED_PLIST="$T/none.plist" HIVEGUARD_RUN="$T/none.json"
printf '#!/bin/sh\nexit 1\n' > "$T/stubs/launchctl"; chmod +x "$T/stubs/launchctl"
check "status shows the recorded check" 1 \
  "$(HIVEGUARD_MANUAL_SCAN="$HOME/.hiveguard/manual-scan.json" "$HG/bin/hiveguard" status | grep -c "^Last manual check (hiveguard scan): $T/proj/app — .* — 1 folder(s) with problems$")"

if [ "$FAILS" -gt 0 ]; then echo "$FAILS check(s) failed"; exit 1; fi
echo "all deps-audit record checks passed"
