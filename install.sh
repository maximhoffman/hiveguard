#!/usr/bin/env bash
# hiveguard installer — symlinks the CLI tools into ~/bin, checks prerequisites,
# and (optionally) schedules the daily OSV scan via launchd.
#
#   ./install.sh              # interactive install
#   ./install.sh --no-agent   # skip the launchd daily-scan agent
#   ./install.sh --hour 9     # schedule the daily scan at 09:00 (default 10:00)
#   ./install.sh --strict     # enable strict mode (terminal guard) non-interactively
#   ./install.sh --no-strict  # leave strict mode off non-interactively (skip the prompt)
set -euo pipefail

REPO="$(cd "$(dirname "$0")" && pwd)"
BIN="$HOME/bin"
HOUR=10; MIN=0; WANT_AGENT=1; WANT_STRICT=""

while [ $# -gt 0 ]; do
  case "$1" in
    --no-agent) WANT_AGENT=0 ;;
    --hour) shift; HOUR="$1" ;;
    --min)  shift; MIN="$1" ;;
    --strict)    WANT_STRICT=1 ;;
    --no-strict) WANT_STRICT=0 ;;
    -h|--help) grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown flag: $1" >&2; exit 2 ;;
  esac; shift
done

say()  { printf '\033[1m▸ %s\033[0m\n' "$1"; }
ok()   { printf '  \033[32m✓ %s\033[0m\n' "$1"; }
warn() { printf '  \033[33m! %s\033[0m\n' "$1"; }

# ── 1. prerequisites ────────────────────────────────────────────────────────
say "Checking prerequisites"
# Required tools: hiveguard cannot scan without them, so a missing one stops the
# installer here, before anything is linked (non-zero exit). Optional tools only
# add features: a missing one is a single line and the install carries on.
# (Kept as plain strings, not arrays: bash 3.2 + set -u trips on empty arrays.)
#
# Tools are looked up the way the scripts that use them look them up
# (osv-daily, status, safe-add): HIVEGUARD_TOOL_PATH, then the caller's PATH,
# then the Homebrew and system folders, which those scripts add themselves —
# so a Mac whose shell profile lacks `brew shellenv` (or a non-login caller of
# `hiveguard update`) is not stopped for a tool the scan would find.
# HIVEGUARD_INSTALL_SEARCH_DIRS replaces those fixed folders (tests point it at
# an empty folder so the real Homebrew tools stay out of sight).
TOOL_SEARCH="${HIVEGUARD_TOOL_PATH:+$HIVEGUARD_TOOL_PATH:}$PATH:${HIVEGUARD_INSTALL_SEARCH_DIRS:-/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin}"
have() { ( PATH="$TOOL_SEARCH"; command -v "$1" ) >/dev/null 2>&1; }
# brew first: the hints for the other tools depend on whether it is there.
if have brew; then
  BREW=1; ok brew
else
  BREW=0
  warn "brew not installed (optional: hiveguard brew uses it to list changelogs of outdated Homebrew formulae, and it is the easy way to install the tools below). To add it: see https://brew.sh"
fi
fix() {  # package → the install hint
  if [ "$BREW" -eq 1 ]; then echo "brew install $1"
  else echo "install Homebrew first (https://brew.sh), then: brew install $1"; fi
}
REQ_FIX=""
need() {  # tool
  if have "$1"; then ok "$1"
  else warn "$1 missing (required)"; REQ_FIX="$REQ_FIX     $(fix "$1")"$'\n'; fi
}
want() {  # tool, what it is used for
  if have "$1"; then ok "$1"
  else warn "$1 not installed (optional: $2). To add it: $(fix "$1")"; fi
}
need jq
need osv-scanner
want gh "hiveguard brew uses it for release notes"

if [ -n "$REQ_FIX" ]; then
  echo; warn "A required tool is missing; nothing was linked. Install it, then re-run $REPO/install.sh:"
  printf '%s' "$REQ_FIX"
  exit 1
fi

# ── 2. symlink the CLI into ~/bin ───────────────────────────────────────────
# hiveguard is the single entry point; add/scan/daily/brew are subcommands, so
# only hiveguard (plus the short alias hvg) goes on PATH.
say "Linking hiveguard into $BIN"
mkdir -p "$BIN" "$HOME/.hiveguard"

target="$BIN/hiveguard"
if [ -e "$target" ] && [ ! -L "$target" ]; then
  mv "$target" "$target.pre-hiveguard.bak"; warn "backed up existing hiveguard → hiveguard.pre-hiveguard.bak"
fi
ln -sf "$REPO/bin/hiveguard" "$target"; ok "hiveguard → $REPO/bin/hiveguard"

for a in hvg; do
  target="$BIN/$a"
  if [ -e "$target" ] && [ ! -L "$target" ]; then
    warn "$a already exists in $BIN and isn't ours — left as-is (use full 'hiveguard')"; continue
  fi
  ln -sf "$REPO/bin/hiveguard" "$target"; ok "$a → hiveguard (alias)"
done

# Clean up standalone command links from older installs — these are now
# subcommands. Only remove OUR symlinks (into a hiveguard repo), never real files.
for old in safe-add deps-audit osv-daily brew-changelog; do
  target="$BIN/$old"
  [ -L "$target" ] || continue
  case "$(readlink "$target")" in
    "$REPO/bin/$old"|*/hiveguard/bin/"$old")
      rm -f "$target"; ok "removed obsolete standalone link: $old (now: hiveguard <action>)" ;;
  esac
done

# The 'hg' alias is retired (it collides with Mercurial's hg). It was a link
# straight to bin/hiveguard (not bin/hg), so it needs its own check.
target="$BIN/hg"
if [ -L "$target" ]; then
  case "$(readlink "$target")" in
    "$REPO/bin/hiveguard"|*/hiveguard/bin/hiveguard)
      rm -f "$target"; ok "obsolete alias removed: hg" ;;
  esac
fi
case ":$PATH:" in
  *":$BIN:"*) ok "$BIN is on PATH" ;;
  *) warn "$BIN is NOT on your PATH — commands resolve only by full path until you add:"
     echo "     export PATH=\"\$HOME/bin:\$PATH\"    # in ~/.zshrc, then open a new terminal" ;;
esac

# ── 3. shell guard (install-time check) ─────────────────────────────────────
# hiveguard's own guard: npm, pnpm, yarn, bun, pip, go and cargo typed in the
# terminal are checked against hiveguard's list of compromised packages. The
# guard's former file name (bumblebee-guard.sh) stays as a link when it is
# already there, so an existing ~/.zshrc line keeps working; this script never
# edits ~/.zshrc.
say "Shell guard (install-time check)"
GUARD="$BIN/hiveguard-guard.sh"
ln -sf "$REPO/bin/hiveguard-guard.sh" "$GUARD"; ok "guard → $GUARD"
if [ -L "$BIN/bumblebee-guard.sh" ]; then
  ln -sf "$REPO/bin/bumblebee-guard.sh" "$BIN/bumblebee-guard.sh"
  ok "the guard's former file name still works → $BIN/bumblebee-guard.sh"
fi
if grep -q 'hiveguard-guard\.sh' "$HOME/.zshrc" 2>/dev/null; then
  ok "already sourced in ~/.zshrc"
elif grep -q 'bumblebee-guard\.sh' "$HOME/.zshrc" 2>/dev/null; then
  ok "sourced in ~/.zshrc under the guard's former file name (it loads the new guard)"
  echo "     when convenient, replace that line with:  source \"$GUARD\""
else
  warn "Not sourced in ~/.zshrc. Add this line to check installs typed in the terminal:"
  echo "     source \"$GUARD\""
fi
mkdir -p "${HIVEGUARD_COMPROMISED:-$HOME/.hiveguard/compromised}"
ok "list of compromised packages: ${HIVEGUARD_COMPROMISED:-$HOME/.hiveguard/compromised} (fill it: hiveguard list update)"

# ── 3b. strict mode (terminal guard) ────────────────────────────────────────
# Off by default. A flag decides non-interactively; otherwise ask, but only
# when stdin is a terminal — a non-interactive run with no flag stays off.
say "Strict mode (terminal guard for red-flagged projects)"
if [ -n "$WANT_STRICT" ]; then
  strict_answer="$WANT_STRICT"
elif [ -t 0 ]; then
  printf 'Enable strict mode? A project the daily scan flags red refuses to run/build until you fix or pause it. Terminal-level only — it can'\''t stop an IDE Run button, a double-click, or a running process. [y/N] '
  read -r strict_reply || strict_reply=""
  case "$strict_reply" in
    y|Y) strict_answer=1 ;;
    *)   strict_answer=0 ;;
  esac
else
  strict_answer=0
fi

if [ "$strict_answer" -eq 1 ]; then
  "$REPO/bin/hiveguard" strict on
else
  ok "strict mode left off (enable any time: hiveguard strict on)"
fi

# ── 4. daily launchd agent ──────────────────────────────────────────────────
# Scheduling lives in the `hiveguard schedule` command now (it also lets the
# user pick the time and folders, and adds boot/wake catch-up). Delegate to it
# with the home-folder default; the plist template is kept as documentation.
if [ "$WANT_AGENT" -eq 1 ]; then
  say "Scheduling daily OSV scan at $(printf '%02d:%02d' "$HOUR" "$MIN")"
  "$REPO/bin/hiveguard" schedule on --hour "$HOUR" --min "$MIN" \
    && ok "launchd agent scheduled (change it with: hiveguard schedule)"
  UID_="$(id -u)"
  echo "     test now:  launchctl kickstart -k gui/$UID_/com.hiveguard.osv-daily"
else
  say "Skipping launchd agent (--no-agent)"
fi

echo; say "Done. Try:  hiveguard add npm left-pad --check-only   (or: hvg brew)"
