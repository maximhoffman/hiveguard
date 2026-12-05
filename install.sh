#!/usr/bin/env bash
# hiveguard installer — symlinks the CLI tools into ~/bin, checks prerequisites,
# and (optionally) schedules the daily OSV scan via launchd.
#
#   ./install.sh              # interactive install
#   ./install.sh --no-agent   # skip the launchd daily-scan agent
#   ./install.sh --hour 9     # schedule the daily scan at 09:00 (default 10:00)
#   ./install.sh --strict     # enable strict mode (terminal guard) non-interactively
#   ./install.sh --no-strict  # leave strict mode off non-interactively (skip the prompt)
#   ./install.sh --wire-shell     # connect the shell guard to your shell profile, no prompt
#   ./install.sh --no-wire-shell  # leave your shell profile alone, no prompt
#
# The shell guard checks package installs typed in the terminal. It works only
# once your shell profile sources it. On a terminal the installer shows the
# file and the exact lines and asks before appending them (between
# "# >>> hiveguard shell guard >>>" and "# <<< hiveguard shell guard <<<").
# Without a terminal, and under `hiveguard update`, it writes nothing unless
# --wire-shell is given. Whenever the guard ends up not connected, the last
# thing printed is a warning with the lines to add.
set -euo pipefail

REPO="$(cd "$(dirname "$0")" && pwd)"
BIN="$HOME/bin"
HOUR=10; MIN=0; WANT_AGENT=1; WANT_STRICT=""; WANT_WIRE=""

while [ $# -gt 0 ]; do
  case "$1" in
    --no-agent) WANT_AGENT=0 ;;
    --hour) shift; HOUR="$1" ;;
    --min)  shift; MIN="$1" ;;
    --strict)    WANT_STRICT=1 ;;
    --no-strict) WANT_STRICT=0 ;;
    --wire-shell)    WANT_WIRE=1 ;;
    --no-wire-shell) WANT_WIRE=0 ;;
    -h|--help) grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown flag: $1" >&2; exit 2 ;;
  esac; shift
done

say()  { printf '\033[1m▸ %s\033[0m\n' "$1"; }
ok()   { printf '  \033[32m✓ %s\033[0m\n' "$1"; }
warn() { printf '  \033[33m! %s\033[0m\n' "$1"; }

# ── shell profile: where the guard is connected ─────────────────────────────
# The lines are the ones the README asks for; the PATH line only when ~/bin is
# not on PATH yet. The markers let a later run (and the user) find the block.
WIRE_BEGIN='# >>> hiveguard shell guard >>>'
WIRE_END='# <<< hiveguard shell guard <<<'
# shellcheck disable=SC2016  # written literally: the profile expands $HOME
WIRE_PATH_LINE='export PATH="$HOME/bin:$PATH"'
# shellcheck disable=SC2016
WIRE_GUARD_LINE='source "$HOME/bin/hiveguard-guard.sh"'
case ":$PATH:" in
  *":$HOME/bin:"*) WIRE_LINES="$WIRE_GUARD_LINE" ;;
  *) WIRE_LINES="$WIRE_PATH_LINE"$'\n'"$WIRE_GUARD_LINE" ;;
esac

# The profile is chosen by the login shell ($SHELL):
#   zsh  → $ZDOTDIR/.zshrc (~/.zshrc when ZDOTDIR is unset): every interactive
#          zsh reads it, login or not.
#   bash → the login file bash reads, because macOS terminals (Terminal,
#          iTerm2) open login shells, and a login bash reads only the first
#          of ~/.bash_profile, ~/.bash_login, ~/.profile — never ~/.bashrc by
#          itself. The first one that exists, else ~/.bash_profile (creating
#          ~/.bash_profile next to an existing ~/.profile would hide it).
#   other → nothing is written (the guard is zsh/bash only).
# WIRE_CHECK lists the files whose lines count as "connected" (newline-separated).
WIRE_SHELL="$(basename "${SHELL:-}")"
case "$WIRE_SHELL" in
  zsh)
    zd="${ZDOTDIR:-$HOME}"
    WIRE_FILE="$zd/.zshrc"
    WIRE_CHECK="$zd/.zshenv"$'\n'"$zd/.zprofile"$'\n'"$zd/.zshrc"$'\n'"$zd/.zlogin" ;;
  bash)
    WIRE_FILE="$HOME/.bash_profile"
    for f in "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile"; do
      if [ -e "$f" ] || [ -L "$f" ]; then WIRE_FILE="$f"; break; fi
    done
    WIRE_CHECK="$HOME/.bash_profile"$'\n'"$HOME/.bash_login"$'\n'"$HOME/.profile"$'\n'"$HOME/.bashrc" ;;
  *)
    WIRE_FILE=""; WIRE_CHECK="" ;;
esac

# The file that sources the guard (new or former file name) on a line that is
# not commented out; empty when none does.
wire_connected_in() {
  local f
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    if grep -Eq '^[[:space:]]*[^#[:space:]].*(hiveguard|bumblebee)-guard\.sh' "$f" 2>/dev/null; then
      printf '%s' "$f"; return 0
    fi
  done <<EOF
$WIRE_CHECK
EOF
  return 1
}

# Append the marked block to $WIRE_FILE (created if absent; a symlinked profile
# is written through the link). Existing bytes are never changed; a missing
# final newline is added first. Returns non-zero when the file cannot be written.
wire_append() {
  local f="$WIRE_FILE" lead=""
  if [ -e "$f" ]; then
    [ -w "$f" ] || return 1
    if [ -s "$f" ] && [ -n "$(tail -c1 "$f" 2>/dev/null)" ]; then lead=$'\n'; fi
  fi
  { printf '%s' "$lead"; printf '%s\n' "$WIRE_BEGIN" "$WIRE_LINES" "$WIRE_END"; } \
    >> "$f" 2>/dev/null || return 1
  grep -qxF "$WIRE_BEGIN" "$f" 2>/dev/null
}

# The last thing printed whenever the guard is not connected: $1 = why.
wire_loud_warning() {
  local bar='!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!'
  local l
  printf '\n\033[1;31m%s\n' "$bar"
  printf '!!  hiveguard: the shell guard is NOT connected.\n'
  printf '!!  Package installs typed in the terminal (npm, pnpm, yarn, bun, pip,\n'
  printf '!!  go, cargo) are NOT checked against the list of compromised packages.\n'
  printf '!!  %s\n' "$1"
  printf '!!\n'
  if [ -n "$WIRE_FILE" ]; then
    printf '!!  To connect it, add these lines to %s,\n' "$WIRE_FILE"
    printf '!!  then open a new terminal:\n'
  else
    printf '!!  The guard works in zsh and bash. In those shells, add these lines to\n'
    printf '!!  ~/.zshrc (zsh) or ~/.bash_profile (bash), then open a new terminal:\n'
  fi
  printf '!!\n'
  while IFS= read -r l; do printf '!!      %s\n' "$l"; done <<EOF
$WIRE_LINES
EOF
  if [ -n "$WIRE_FILE" ]; then
    printf '!!\n!!  Or let the installer add them:  %s/install.sh --wire-shell\n' "$REPO"
  fi
  printf '%s\033[0m\n' "$bar"
}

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
  *) warn "$BIN is NOT on your PATH — commands resolve only by full path until your shell profile has:"
     echo "     export PATH=\"\$HOME/bin:\$PATH\"    (the shell guard step below adds it with the guard)" ;;
esac

# ── 3. shell guard (install-time check) ─────────────────────────────────────
# hiveguard's own guard: npm, pnpm, yarn, bun, pip, go and cargo typed in the
# terminal are checked against hiveguard's list of compromised packages. The
# guard's former file name (bumblebee-guard.sh) stays as a link when it is
# already there, so an existing profile line that sources it keeps working.
# Connecting the guard (see "shell profile" above): a profile line that already
# sources it, under either name, is left as it is; otherwise the marked block
# is appended — after a "yes" on a terminal, or with --wire-shell. An update
# (`hiveguard update` sets HIVEGUARD_INSTALL_FROM_UPDATE=1) never asks: it only
# writes with --wire-shell, and otherwise ends with the warning. The user's own
# lines are never rewritten or reordered.
say "Shell guard (install-time check)"
GUARD="$BIN/hiveguard-guard.sh"
ln -sf "$REPO/bin/hiveguard-guard.sh" "$GUARD"; ok "guard → $GUARD"
if [ -L "$BIN/bumblebee-guard.sh" ]; then
  ln -sf "$REPO/bin/bumblebee-guard.sh" "$BIN/bumblebee-guard.sh"
  ok "the guard's former file name still works → $BIN/bumblebee-guard.sh"
fi
# WIRE_RESULT: connected | wrote | or the reason the guard is not connected
# (printed by the loud warning at the very end).
WIRE_RESULT=""
wire_in="$(wire_connected_in || true)"
if [ -n "$wire_in" ]; then
  WIRE_RESULT=connected
  if grep -Eq '^[[:space:]]*[^#[:space:]].*hiveguard-guard\.sh' "$wire_in" 2>/dev/null; then
    ok "already connected in $wire_in"
  else
    ok "already connected in $wire_in under the guard's former file name (it loads the new guard)"
    echo "     when convenient, replace that line with:  source \"$GUARD\""
  fi
elif [ -z "$WIRE_FILE" ]; then
  WIRE_RESULT="Your login shell is ${WIRE_SHELL:-unknown}; the installer connects only zsh and bash, so nothing was written."
elif grep -qxF "$WIRE_BEGIN" "$WIRE_FILE" 2>/dev/null; then
  WIRE_RESULT="$WIRE_FILE has hiveguard's block, but no line in it sources the guard; the installer does not add a second block."
else
  wire_answer=""
  if [ -n "$WANT_WIRE" ]; then
    wire_answer="$WANT_WIRE"
    [ "$WANT_WIRE" -eq 1 ] || WIRE_RESULT="You chose --no-wire-shell, so nothing was written."
  elif [ "${HIVEGUARD_INSTALL_FROM_UPDATE:-0}" = 1 ]; then
    wire_answer=0
    WIRE_RESULT="Updates never edit your shell profile; nothing was written."
  elif { [ -t 0 ] && [ -t 1 ]; } || [ "${HIVEGUARD_INSTALL_ASSUME_TTY:-0}" = 1 ]; then
    # HIVEGUARD_INSTALL_ASSUME_TTY=1 is a test seam: treat the run as being on
    # a terminal and read the answer from stdin. Do not set it yourself.
    echo "  The guard works only once your shell profile loads it. hiveguard can add"
    echo "  these lines to the end of $WIRE_FILE:"
    echo
    printf '%s\n' "$WIRE_BEGIN" "$WIRE_LINES" "$WIRE_END" | sed 's/^/      /'
    echo
    printf 'Connect the shell guard now? [Y/n] '
    read -r wire_reply || wire_reply=""
    case "$wire_reply" in
      ""|y|Y|yes|Yes|YES) wire_answer=1 ;;
      *) wire_answer=0; WIRE_RESULT="You answered no, so nothing was written." ;;
    esac
  else
    wire_answer=0
    WIRE_RESULT="This run was not on a terminal, so nothing was written (--wire-shell writes without asking)."
  fi
  if [ "$wire_answer" -eq 1 ]; then
    if wire_append; then
      WIRE_RESULT=wrote
      ok "shell guard connected: hiveguard's block added to the end of $WIRE_FILE"
    else
      WIRE_RESULT="$WIRE_FILE could not be written (check its permissions); nothing was changed."
      warn "$WIRE_FILE could not be written"
    fi
  fi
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

# ── 5. shell guard: the closing word ────────────────────────────────────────
# Last on purpose: a guard that is not connected must not get lost above.
case "$WIRE_RESULT" in
  connected) ;;
  wrote)
    echo
    say "This terminal is not guarded yet: open a new terminal, or run:  source \"$WIRE_FILE\"" ;;
  *) wire_loud_warning "$WIRE_RESULT" ;;
esac
