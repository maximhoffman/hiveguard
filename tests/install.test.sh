#!/usr/bin/env bash
# install.test.sh — fresh-install behaviour, in full isolation:
#   A. install.sh's prerequisites check: a missing REQUIRED tool stops the
#      installer before anything is linked (non-zero exit, "re-run" message);
#      a missing OPTIONAL tool is one plain line and the install goes on.
#   B. `hiveguard --version` from a source copy with no .git and no VERSION
#      file prints a plain line and exits 0 (no git error text).
#
# HOME is a throwaway folder and PATH is a hand-built folder of symlinks to the
# few system utilities the installer needs plus stubs, so the real ~/bin,
# ~/.zshrc, ~/.hiveguard and launchd are never touched and no real package
# manager can run. The installer always runs with --no-agent --no-strict and
# stdin from /dev/null. No network. bash 3.2 compatible.
set -uo pipefail          # deliberately not -e: a failed check must not abort

HG="$(cd "$(dirname "$0")/.." && pwd)"

FAILS=0
ok()   { printf 'ok   %s\n' "$1"; }
bad()  { printf 'FAIL %s\n' "$1"; FAILS=$((FAILS + 1)); }
check() {  # label expected actual
  if [ "$2" = "$3" ]; then ok "$1"; else bad "$1
       expected: [$2]
       got:      [$3]"; fi
}
has()  {  # label needle haystack
  case "$3" in *"$2"*) ok "$1" ;; *) bad "$1
       missing: [$2]
       in:      [$3]" ;; esac
}
hasnt() {  # label needle haystack
  case "$3" in *"$2"*) bad "$1
       unexpected: [$2]
       in:         [$3]" ;; *) ok "$1" ;; esac
}

# The installer reads these; a caller's values must never leak in (one could
# make it create a real folder, or find the real Homebrew tools).
unset HIVEGUARD_COMPROMISED HIVEGUARD_TOOL_PATH HIVEGUARD_INSTALL_SEARCH_DIRS

T="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$T"' EXIT

# system utilities only (macOS 15 ships /usr/bin/jq, so /usr/bin itself must
# NOT be on PATH, or "jq missing" could never be simulated)
mkdir -p "$T/sys"
for u in bash sh env dirname mkdir ln mv rm readlink grep sed id cat cp basename head awk git; do
  for d in /bin /usr/bin; do
    if [ -x "$d/$u" ]; then ln -s "$d/$u" "$T/sys/$u"; break; fi
  done
done

# stubs: present tools are no-op scripts that must never be asked to install
mk_stub() { printf '#!/bin/sh\nexit 0\n' > "$1/$2"; chmod +x "$1/$2"; }

# The installer also looks in the Homebrew folders the other scripts add
# (/opt/homebrew/bin …). Those hold the real jq/osv-scanner on a dev machine,
# so every run points that search at an empty folder
# (HIVEGUARD_INSTALL_SEARCH_DIRS) unless a test gives its own;
# HIVEGUARD_TOOL_PATH stays unset unless a test gives one.
mkdir -p "$T/empty"
run_install() {  # stubdir [tool_path] [search_dirs] → sets OUT, RC; fresh HOME
  export HOME="$T/home.$1"; mkdir -p "$HOME"
  OUT="$(if [ -n "${2:-}" ]; then export HIVEGUARD_TOOL_PATH="$2"; fi
    PATH="$T/stubs.$1:$T/sys" HIVEGUARD_COMPROMISED_DOWNLOAD=0 \
    HIVEGUARD_INSTALL_SEARCH_DIRS="${3:-$T/empty}" \
    "$HG/install.sh" --no-agent --no-strict </dev/null 2>&1)"; RC=$?
}

# ── A1. only the optional gh missing ─────────────────────────────────────────
mkdir -p "$T/stubs.optgh"
for s in brew jq osv-scanner; do mk_stub "$T/stubs.optgh" "$s"; done
run_install optgh
check "A1 exit 0 when only gh (optional) is missing" 0 "$RC"
hasnt "A1 no 'Resolve the above' when nothing required is missing" "Resolve the above" "$OUT"
hasnt "A1 no 're-run' request when nothing required is missing" "re-run" "$OUT"
hasnt "A1 no 'Required:' line" "Required:" "$OUT"
line="$(printf '%s\n' "$OUT" | grep 'gh' | grep -i 'optional' || true)"
has "A1 one plain line names gh as optional" "optional" "$line"
has "A1 that line gives the install command" "brew install gh" "$line"
has "A1 that line says what gh is used for" "hiveguard brew" "$line"
check "A1 the optional line is a single line" 1 "$(printf '%s\n' "$OUT" | grep -c 'brew install gh')"
[ -L "$HOME/bin/hiveguard" ] && ok "A1 hiveguard linked" || bad "A1 hiveguard not linked"

# ── A2. everything present ───────────────────────────────────────────────────
mkdir -p "$T/stubs.all"
for s in brew jq osv-scanner gh; do mk_stub "$T/stubs.all" "$s"; done
run_install all
check "A2 exit 0 with every tool present" 0 "$RC"
hasnt "A2 no 'missing' at all" "missing" "$OUT"
hasnt "A2 no optional note" "optional" "$OUT"
[ -L "$HOME/bin/hiveguard" ] && ok "A2 hiveguard linked" || bad "A2 hiveguard not linked"

# ── A3. a required tool (jq) missing ─────────────────────────────────────────
mkdir -p "$T/stubs.nojq"
for s in brew osv-scanner gh; do mk_stub "$T/stubs.nojq" "$s"; done
run_install nojq
[ "$RC" -ne 0 ] && ok "A3 non-zero exit when jq (required) is missing (rc=$RC)" \
  || bad "A3 exit 0 although jq (required) is missing"
has "A3 names jq as missing" "jq missing" "$OUT"
has "A3 asks to re-run the installer by its full path" "re-run $HG/install.sh" "$OUT"
has "A3 says nothing was linked" "nothing was linked" "$OUT"
hasnt "A3 does not claim nothing changed (update has already pulled)" "or changed" "$OUT"
has "A3 gives the install command" "brew install jq" "$OUT"
hasnt "A3 does not reach the linking step" "Linking hiveguard" "$OUT"
[ -e "$HOME/bin/hiveguard" ] && bad "A3 hiveguard was linked anyway" \
  || ok "A3 nothing linked into ~/bin"

# ── A4. required and optional both missing ───────────────────────────────────
mkdir -p "$T/stubs.noosv"
for s in brew jq; do mk_stub "$T/stubs.noosv" "$s"; done
run_install noosv
[ "$RC" -ne 0 ] && ok "A4 non-zero exit when osv-scanner is missing" \
  || bad "A4 exit 0 although osv-scanner is missing"
has "A4 install command for osv-scanner" "brew install osv-scanner" "$OUT"
hasnt "A4 jq is not listed as missing" "jq missing" "$OUT"
has "A4 optional gh still mentioned" "brew install gh" "$OUT"

# ── A5. tools only in a folder given via HIVEGUARD_TOOL_PATH ─────────────────
mkdir -p "$T/stubs.tp" "$T/tp"
for s in brew gh; do mk_stub "$T/stubs.tp" "$s"; done
for s in jq osv-scanner; do mk_stub "$T/tp" "$s"; done
run_install tp "$T/tp"
check "A5 jq/osv-scanner found via HIVEGUARD_TOOL_PATH: exit 0" 0 "$RC"
hasnt "A5 nothing reported missing" "missing" "$OUT"
[ -L "$HOME/bin/hiveguard" ] && ok "A5 hiveguard linked" || bad "A5 hiveguard not linked"

# ── A6. tools only in the Homebrew folders (not on the caller's PATH) ────────
mkdir -p "$T/stubs.hb" "$T/hb1" "$T/hb2"
mk_stub "$T/hb1" jq
for s in osv-scanner brew gh; do mk_stub "$T/hb2" "$s"; done
run_install hb "" "$T/hb1:$T/hb2"
check "A6 tools in the Homebrew folders are found: exit 0" 0 "$RC"
hasnt "A6 nothing reported missing" "missing" "$OUT"
[ -L "$HOME/bin/hiveguard" ] && ok "A6 hiveguard linked" || bad "A6 hiveguard not linked"

# ── A7. Homebrew itself missing (jq, osv-scanner present) ────────────────────
mkdir -p "$T/stubs.nobrew"
for s in jq osv-scanner; do mk_stub "$T/stubs.nobrew" "$s"; done
run_install nobrew
check "A7 exit 0 with brew and gh missing (both optional)" 0 "$RC"
bl="$(printf '%s\n' "$OUT" | grep 'brew not installed' || true)"
has "A7 brew line says what hiveguard uses it for" "changelogs" "$bl"
hasnt "A7 brew line drops the vague wording" "brew install commands" "$bl"
gl="$(printf '%s\n' "$OUT" | grep 'gh not installed' || true)"
has "A7 gh hint says Homebrew is needed first" "install Homebrew first" "$gl"

# ── A8. jq missing and Homebrew missing ──────────────────────────────────────
mkdir -p "$T/stubs.nobrewjq"
mk_stub "$T/stubs.nobrewjq" osv-scanner
run_install nobrewjq
[ "$RC" -ne 0 ] && ok "A8 non-zero exit" || bad "A8 exit 0 although jq is missing"
has "A8 jq hint says Homebrew is needed first" \
  "install Homebrew first (https://brew.sh), then: brew install jq" "$OUT"

# ── B. hiveguard --version without git and without VERSION ───────────────────
mkdir -p "$T/src"; cp -R "$HG/bin" "$T/src/bin"
VOUT="$(PATH="$T/sys" "$T/src/bin/hiveguard" --version 2>&1)"; VRC=$?
check "B1 --version exits 0 with no VERSION and no .git" 0 "$VRC"
check "B1 --version prints a plain line" \
  "hiveguard (version unknown: no VERSION file and no git checkout)" "$VOUT"
hasnt "B1 no git error text" "fatal" "$VOUT"

# status --json keeps its contract (docs/status-json.md): version "" when unknown
if command -v jq >/dev/null 2>&1; then
  mkdir -p "$T/st/home/.hiveguard" "$T/st/stubs"
  printf '#!/bin/sh\nexit 1\n' > "$T/st/stubs/launchctl"; chmod +x "$T/st/stubs/launchctl"
  SV="$(HOME="$T/st/home" HIVEGUARD_TOOL_PATH="$T/st/stubs" \
    HIVEGUARD_SCHED_PLIST="$T/st/none.plist" HIVEGUARD_CONFIG="$T/st/home/.hiveguard/config" \
    HIVEGUARD_COMPROMISED_DOWNLOAD=0 \
    "$T/src/bin/hiveguard" status --json 2>/dev/null)"
  check "B1 status --json ran" 1 "$(printf '%s' "$SV" | jq -r '.schema' 2>/dev/null)"
  check "B1 status --json gives version \"\" when unknown" "" \
    "$(printf '%s' "$SV" | jq -r '.hiveguard.version' 2>/dev/null)"
else
  ok "B1 status check skipped (no jq)"
fi

printf 'version=9.9.9\nmethod=brew\n' > "$T/src/VERSION"
VOUT="$(PATH="$T/sys" "$T/src/bin/hiveguard" --version 2>&1)"; VRC=$?
check "B2 VERSION install exits 0" 0 "$VRC"
check "B2 VERSION install keeps its output" "9.9.9 (brew)" "$VOUT"

if command -v git >/dev/null 2>&1 && git -C "$HG" rev-parse --git-dir >/dev/null 2>&1; then
  want="$(git -C "$HG" describe --tags --always --dirty 2>/dev/null)"
  VOUT="$("$HG/bin/hiveguard" --version 2>&1)"; VRC=$?
  check "B3 git checkout exits 0" 0 "$VRC"
  check "B3 git checkout keeps git describe output" "$want" "$VOUT"
else
  ok "B3 skipped (not run from a git checkout)"
fi

echo
if [ "$FAILS" -eq 0 ]; then echo "install.test.sh: all passed"; exit 0; fi
echo "install.test.sh: $FAILS failed"; exit 1
