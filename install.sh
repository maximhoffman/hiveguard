#!/usr/bin/env bash
# hiveguard installer — symlinks the CLI tools into ~/bin, checks prerequisites,
# and offers to schedule the daily OSV scan via launchd.
#
#   ./install.sh              # interactive install
#   ./install.sh --no-agent   # skip the daily-scan step (no question, nothing scheduled)
#   ./install.sh --hour 9     # if you say yes to the daily scan, run it at 09:00 (default 10:00)
#   ./install.sh --strict     # enable strict mode (terminal guard) non-interactively
#   ./install.sh --no-strict  # leave strict mode off non-interactively (skip the prompt)
#   ./install.sh --wire-shell     # connect the shell guard to your shell profile, no prompt
#   ./install.sh --no-wire-shell  # leave your shell profile alone, no prompt
#   ./install.sh --agent-rules     # add hiveguard's rules to the AI coding agents found, no prompt
#   ./install.sh --no-agent-rules  # leave the AI coding agents' files alone, no prompt
#   ./install.sh --no-list-update # do not download the list of compromised packages
#
# At the end the installer downloads hiveguard's list of compromised packages
# (the same download as `hiveguard list update`: the Datadog dataset for npm
# and PyPI, a public file; nothing about you is sent). A copy downloaded less
# than 6 hours ago is kept, as the daily scan does. No question is asked, also
# without a terminal. When it cannot be downloaded the install still succeeds,
# and a warning near the end says so, with the command to run.
#
# The shell guard checks package installs typed in the terminal. It works only
# once your shell profile sources it. On a terminal the installer shows the
# file and the exact lines and asks before appending them (between
# "# >>> hiveguard shell guard >>>" and "# <<< hiveguard shell guard <<<").
# Without a terminal, and under `hiveguard update`, it writes nothing unless
# --wire-shell is given. Whenever the guard ends up not connected, the last
# thing printed is a warning with the lines to add.
#
# The daily scan needs the folders to scan, so it is never scheduled silently.
# A daily scan that is already scheduled is left exactly as it is. Otherwise,
# on a terminal, the installer asks once (suggesting ~/Projects when it exists;
# Enter = yes, n = no, or type other folders). A "no" is remembered, and
# `hiveguard update` then does not ask again; a fresh install always asks.
# Without a terminal nothing is scheduled; the command to do it is printed.
#
# `hiveguard configure` runs this script with HIVEGUARD_INSTALL_CONFIGURE=1
# (configure mode): the same steps, questions and flags, without the file
# part. Nothing is linked into ~/bin and no old link is removed (Homebrew, or
# an earlier install, put the files in place); the shell guard line sources
# the guard where it is (a Homebrew install: the stable opt path, not the
# versioned Cellar one). Every successful run, in both modes, records the date
# and version in ~/.hiveguard/configured (doctor reads it for a Homebrew
# install); a failure to write it never fails the run.
# HIVEGUARD_INSTALL_CONFIGURE is internal: the dispatcher sets it for
# `hiveguard configure` (and to 0 for `hiveguard update`). Do not set it
# yourself; run `hiveguard configure` instead.
set -euo pipefail

REPO="$(cd "$(dirname "$0")" && pwd)"
BIN="$HOME/bin"
CONFIGURE=0; [ "${HIVEGUARD_INSTALL_CONFIGURE:-0}" = 1 ] && CONFIGURE=1
INSTALL_METHOD=git
if [ -f "$REPO/VERSION" ] && grep -q '^method=brew$' "$REPO/VERSION" 2>/dev/null; then
  INSTALL_METHOD=brew
fi
# How to run these steps again, for the messages.
if [ "$CONFIGURE" -eq 1 ]; then RERUN="hiveguard configure"; else RERUN="$REPO/install.sh"; fi
HOUR=10; MIN=0; WANT_AGENT=1; WANT_STRICT=""; WANT_WIRE=""; WANT_AGENT_RULES=""; WANT_LIST=1

while [ $# -gt 0 ]; do
  case "$1" in
    --no-agent) WANT_AGENT=0 ;;
    --hour) shift; HOUR="$1" ;;
    --min)  shift; MIN="$1" ;;
    --strict)    WANT_STRICT=1 ;;
    --no-strict) WANT_STRICT=0 ;;
    --wire-shell)    WANT_WIRE=1 ;;
    --no-wire-shell) WANT_WIRE=0 ;;
    --agent-rules)    WANT_AGENT_RULES=1 ;;
    --no-agent-rules) WANT_AGENT_RULES=0 ;;
    --no-list-update) WANT_LIST=0 ;;
    -h|--help) grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown flag: $1" >&2; exit 2 ;;
  esac; shift
done

say()  { printf '\033[1m▸ %s\033[0m\n' "$1"; }
ok()   { printf '  \033[32m✓ %s\033[0m\n' "$1"; }
warn() { printf '  \033[33m! %s\033[0m\n' "$1"; }

# ── shell profile: is the guard connected, and where would it go ────────────
# The rules (which file per shell and system, what counts as connected, which
# lines) live in bin/shell-wire.sh, shared with doctor and status.
# shellcheck source=bin/shell-wire.sh
. "$REPO/bin/shell-wire.sh"
hg_wire_setup

# The guard file the profile line sources. A normal install: hiveguard's link
# in ~/bin (made at step 3). Configure mode links nothing, so it names the
# guard where it is: a Homebrew install's stable opt path (derived from this
# script's Cellar or opt path, the same rule as bin/agent-rules.sh), else the
# ~/bin link when an earlier install made it, else the checkout's own file.
# A Homebrew install never writes its versioned Cellar path (it disappears
# after `brew upgrade` and cleanup): when the opt path cannot be derived or
# its guard file is not there, nothing is written (WIRE_NOWRITE = why) and
# the line to add by hand uses the opt path (or `$(brew --prefix)/opt/…`).
# Sets GUARD (the file to check), WIRE_NOWRITE and, for a real path other
# than the ~/bin link, HG_WIRE_LINES (no PATH line: nothing is in ~/bin).
WIRE_NOWRITE=""
configure_guard() {
  local prefix="" line_path
  if [ "$INSTALL_METHOD" = brew ]; then
    case "$REPO" in
      */Cellar/hiveguard/*/libexec) prefix="${REPO%%/Cellar/hiveguard/*}" ;;
      */opt/hiveguard/libexec) prefix="${REPO%/opt/hiveguard/libexec}" ;;
    esac
    if [ -n "$prefix" ] && [ -e "$prefix/opt/hiveguard/libexec/bin/hiveguard-guard.sh" ]; then
      GUARD="$prefix/opt/hiveguard/libexec/bin/hiveguard-guard.sh"
    else
      GUARD="$REPO/bin/hiveguard-guard.sh"   # only for the status check
      if [ -n "$prefix" ]; then
        line_path="$prefix/opt/hiveguard/libexec/bin/hiveguard-guard.sh"
        WIRE_NOWRITE="Homebrew's stable path to the guard ($line_path) does not exist, and the versioned one in $REPO disappears after brew upgrade, so nothing was written."
      else
        # shellcheck disable=SC2016  # written literally: the profile runs brew --prefix
        line_path='$(brew --prefix)/opt/hiveguard/libexec/bin/hiveguard-guard.sh'
        WIRE_NOWRITE="hiveguard's Homebrew folder ($REPO) is not under a Cellar or opt folder, so its stable path is unknown and nothing was written."
      fi
      case "$HG_WIRE_FILE" in
        */.profile) HG_WIRE_LINES="[ -n \"\${BASH_VERSION:-}\" ] && . \"$line_path\"" ;;
        *) HG_WIRE_LINES="source \"$line_path\"" ;;
      esac
      return 0
    fi
  elif [ -e "$BIN/hiveguard-guard.sh" ]; then
    GUARD="$BIN/hiveguard-guard.sh"; return 0      # the standard lines
  else
    GUARD="$REPO/bin/hiveguard-guard.sh"
  fi
  case "$HG_WIRE_FILE" in
    */.profile) HG_WIRE_LINES="[ -n \"\${BASH_VERSION:-}\" ] && . \"$GUARD\"" ;;
    *) HG_WIRE_LINES="source \"$GUARD\"" ;;
  esac
  case "$GUARD" in
    *'"'*|*'$'*|*'`'*|*'\'*|*$'\n'*)
      WIRE_NOWRITE="hiveguard's folder ($GUARD) contains a character that a shell reads specially (\", \$, \`, \\ or a line break), so nothing was written; add a line that sources it yourself." ;;
  esac
}
GUARD="$BIN/hiveguard-guard.sh"
[ "$CONFIGURE" -eq 1 ] && configure_guard
# The list's folder and state readers (hg_list_dir, hg_list_state,
# hg_list_age) and the bounded run (run_bounded) for the download step.
# shellcheck source=bin/add-catalogue.sh
. "$REPO/bin/add-catalogue.sh"
# shellcheck source=bin/add-gate.sh
. "$REPO/bin/add-gate.sh"

# Append the marked block to $HG_WIRE_FILE (created if absent; a symlinked
# profile is written through the link). Existing bytes are never changed; a
# missing final newline is added first. Non-zero when it cannot be written.
wire_append() {
  local f="$HG_WIRE_FILE" lead=""
  [ -d "$f" ] && return 1
  if [ -e "$f" ]; then
    [ -w "$f" ] || return 1
    if [ -s "$f" ] && [ -n "$(tail -c1 "$f" 2>/dev/null)" ]; then lead=$'\n'; fi
  fi
  { printf '%s' "$lead"; printf '%s\n' "$HG_WIRE_BEGIN" "$HG_WIRE_LINES" "$HG_WIRE_END"; } \
    >> "$f" 2>/dev/null || return 1
  grep -qxF "$HG_WIRE_BEGIN" "$f" 2>/dev/null
}

# The warning printed last whenever the guard is not connected: $1 = why.
wire_loud_warning() {
  local bar='!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!'
  local l
  printf '\n\033[1;31m%s\n' "$bar"
  printf '!!  hiveguard: the shell guard is NOT connected.\n'
  printf '!!  Package installs typed in the terminal (npm, pnpm, yarn, bun,\n'
  printf '!!  pip / pip3 / python -m pip, uv / uvx, go, cargo) are NOT checked\n'
  printf '!!  against the list of compromised packages.\n'
  printf '!!  %s\n' "$1"
  printf '!!\n'
  if [ -n "$HG_WIRE_FILE" ]; then
    printf '!!  To connect it, add these lines to %s,\n' "$HG_WIRE_FILE"
    printf '!!  then open a new terminal:\n'
  else
    printf '!!  The guard works in zsh and bash. In those shells, add these lines to\n'
    printf '!!  ~/.zshrc (zsh) or ~/.bash_profile (bash on macOS; ~/.bashrc on Linux),\n'
    printf '!!  then open a new terminal:\n'
  fi
  printf '!!\n'
  while IFS= read -r l; do printf '!!      %s\n' "$l"; done <<EOF
$HG_WIRE_LINES
EOF
  if [ "${HG_WIRE_STATE:-}" = none ] && [ -z "$WIRE_NOWRITE" ]; then
    if [ "$CONFIGURE" -eq 1 ]; then
      printf '!!\n!!  Or let hiveguard add them:  hiveguard configure --wire-shell\n'
    else
      printf '!!\n!!  Or let the installer add them:  %s/install.sh --wire-shell\n' "$REPO"
    fi
  fi
  printf '%s\033[0m\n' "$bar"
}

# The statement printed near the end when the list of compromised packages is
# not there: LIST_RESULT = the reason lines, LIST_MISSING = the ecosystems
# without a downloaded copy.
list_loud_warning() {
  local bar='========================================================================'
  local l
  printf '\n\033[1;31m%s\n' "$bar"
  printf '==  hiveguard: the list of compromised packages was NOT downloaded'
  case "$LIST_MISSING" in
    *,*|"")
      printf '.\n'
      printf '==  Package installs are NOT checked against the downloaded datasets\n'
      printf '==  (the Datadog dataset of malicious npm and PyPI packages) until it is.\n' ;;
    *)
      printf ' (%s).\n' "$LIST_MISSING"
      case "$LIST_MISSING" in pypi) l=PyPI ;; *) l="$LIST_MISSING" ;; esac
      printf '==  %s installs are NOT checked against the downloaded Datadog dataset\n' "$l"
      printf '==  of malicious %s packages until it is.\n' "$l" ;;
  esac
  while IFS= read -r l; do [ -n "$l" ] && printf '==  Why: %s\n' "$l"; done <<EOF
$LIST_RESULT
EOF
  printf '==\n==  To download it now:  hiveguard list update\n'
  printf '%s\033[0m\n' "$bar"
}

# The closing word, run from the EXIT trap so it stays the last output even
# when a later step fails under set -e; the exit code is kept. Under
# `hiveguard update` the "Updated" line is printed here too (on success), so
# that the warnings come after it: first the list's, then the guard's (last).
WIRE_RESULT=""; LIST_RESULT=""; LIST_MISSING=""
wire_final() {
  local rc=$?
  trap - EXIT
  if [ "$rc" -eq 0 ] && [ "${HIVEGUARD_INSTALL_FROM_UPDATE:-0}" = 1 ]; then
    echo "✅ Updated. A new report appears on the next scan (or run: hiveguard daily)"
  fi
  [ -z "$LIST_RESULT" ] || list_loud_warning
  case "$WIRE_RESULT" in
    ""|connected) ;;
    wrote)
      echo
      say "This terminal is not guarded yet: open a new terminal, or run:  source \"$HG_WIRE_FILE\"" ;;
    *) wire_loud_warning "$WIRE_RESULT" ;;
  esac
  exit "$rc"
}
trap wire_final EXIT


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
  if [ "$CONFIGURE" -eq 1 ]; then
    echo; warn "A required tool is missing; nothing was set up. Install it, then re-run: $RERUN"
  else
    echo; warn "A required tool is missing; nothing was linked. Install it, then re-run $RERUN:"
  fi
  printf '%s' "$REQ_FIX"
  exit 1
fi

# ── 2. symlink the CLI into ~/bin ───────────────────────────────────────────
# hiveguard is the single entry point; add/scan/daily/brew are subcommands, so
# only hiveguard (plus the short alias hvg) goes on PATH.
# Configure mode (hiveguard configure) skips this step: no link is made or
# removed. Both modes make ~/.hiveguard and record the installed release.
mkdir -p "$HOME/.hiveguard"
# The installed release, for the shell guard's update reminder (it reads a
# file instead of running git in every new terminal). No network.
"$REPO/bin/release-check" record-installed </dev/null >/dev/null 2>&1 || true

link_into_bin() {
say "Linking hiveguard into $BIN"
mkdir -p "$BIN"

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
}
[ "$CONFIGURE" -eq 1 ] || link_into_bin

# ── 3. shell guard (install-time check) ─────────────────────────────────────
# hiveguard's own guard: npm, pnpm, yarn, bun, pip / pip3 / python -m pip,
# uv / uvx, go and cargo typed in the terminal are checked against hiveguard's list of
# compromised packages. The guard's former file name (bumblebee-guard.sh) is
# kept as a link in ~/bin: refreshed when there, and created when a profile
# line sources it but the link is gone (a regular file there is left alone).
# Connecting (rules in bin/shell-wire.sh): a profile line that sources an
# existing guard file is left as it is; otherwise the marked block is appended
# after a "yes" on a terminal, or with --wire-shell. An update (`hiveguard
# update` sets HIVEGUARD_INSTALL_FROM_UPDATE=1) never asks: it writes only
# with --wire-shell. The user's own lines are never rewritten or reordered.
say "Shell guard (install-time check)"
OLD_LINK="$BIN/bumblebee-guard.sh"
if [ "$CONFIGURE" -eq 1 ]; then
  ok "guard: $GUARD"
else
  ln -sf "$REPO/bin/hiveguard-guard.sh" "$GUARD"; ok "guard → $GUARD"
fi
if [ "$CONFIGURE" -eq 1 ]; then
  :   # configure mode makes no link (also not the former name's)
elif [ -L "$OLD_LINK" ]; then
  ln -sf "$REPO/bin/bumblebee-guard.sh" "$OLD_LINK"
  ok "the guard's former file name still works → $OLD_LINK"
elif [ ! -e "$OLD_LINK" ] && case $'\n'"$(hg_wire_old_paths)"$'\n' in *$'\n'"$OLD_LINK"$'\n'*) true ;; *) false ;; esac; then
  ln -s "$REPO/bin/bumblebee-guard.sh" "$OLD_LINK"
  ok "your profile sources the guard's former file name: link re-created → $OLD_LINK"
fi

# WIRE_RESULT: connected | wrote | or the reason the guard is not connected
# (the warning printed last by wire_final).
hg_wire_status "$GUARD"
case "$HG_WIRE_STATE" in
  connected)
    WIRE_RESULT=connected
    if [ "$CONFIGURE" -eq 1 ] && [ "$INSTALL_METHOD" = brew ] \
       && case "$HG_WIRE_REAL" in "$BIN"/*) true ;; *) false ;; esac; then
      # the same note as doctor: a git install's ~/bin link, under Homebrew
      ok "already connected in $HG_WIRE_IN, through the old ~/bin path of a git install"
      echo "     when convenient, replace that line with:  $HG_WIRE_LINES"
    else
    case "$HG_WIRE_PATH" in
      *bumblebee-guard.sh)
        ok "already connected in $HG_WIRE_IN under the guard's former file name (it loads the new guard)"
        if [ "$CONFIGURE" -eq 1 ] && [ "$INSTALL_METHOD" = brew ]; then
          echo "     when convenient, replace that line with:  $HG_WIRE_LINES"
        else
          echo "     when convenient, replace that line with:  source \"$GUARD\""
        fi ;;
      *) ok "already connected in $HG_WIRE_IN" ;;
    esac
    fi ;;
  missing)
    WIRE_RESULT="$HG_WIRE_IN sources $HG_WIRE_PATH, which does not exist: every new terminal reports it and nothing is checked. Fix or remove that line." ;;
  foreign)
    WIRE_RESULT="$HG_WIRE_IN sources $HG_WIRE_PATH, but that is a file hiveguard did not put there (not its link), so it was left alone. Point that line at the guard below." ;;
  unsupported)
    WIRE_RESULT="Your login shell is ${HG_WIRE_SHELL:-unknown}; the installer connects only zsh and bash, so nothing was written." ;;
esac

# Ask on the terminal. y/yes/Enter → yes; n/no → no; anything else is asked
# once more, then no. End of input (Ctrl-D, closed stdin) is no.
wire_ask() {
  local reply tries=0
  while [ "$tries" -lt 2 ]; do
    printf 'Connect the shell guard now? [Y/n] '
    if ! IFS= read -r reply; then
      echo; WIRE_RESULT="No answer was read (end of input), so nothing was written."; return 1
    fi
    reply="${reply%$'\r'}"
    case "$reply" in
      ""|y|Y|yes|Yes|YES) return 0 ;;
      n|N|no|No|NO) WIRE_RESULT="You answered no, so nothing was written."; return 1 ;;
    esac
    tries=$((tries + 1))
    [ "$tries" -lt 2 ] && echo "  Please answer y or n."
  done
  WIRE_RESULT="The answer was neither yes nor no, so nothing was written."
  return 1
}

if [ "$HG_WIRE_STATE" = none ]; then
  wire_answer=0
  if grep -qxF "$HG_WIRE_BEGIN" "$HG_WIRE_FILE" 2>/dev/null; then
    WIRE_RESULT="$HG_WIRE_FILE has hiveguard's block, but no line in it sources the guard; the installer does not add a second block."
  elif [ -n "$WIRE_NOWRITE" ]; then
    WIRE_RESULT="$WIRE_NOWRITE"
  elif [ -n "$WANT_WIRE" ]; then
    wire_answer="$WANT_WIRE"
    [ "$WANT_WIRE" -eq 1 ] || WIRE_RESULT="You chose --no-wire-shell, so nothing was written."
  elif [ "${HIVEGUARD_INSTALL_FROM_UPDATE:-0}" = 1 ]; then
    WIRE_RESULT="Updates never edit your shell profile; nothing was written."
  elif { [ -t 0 ] && [ -t 1 ]; } || [ "${HIVEGUARD_INSTALL_ASSUME_TTY:-0}" = 1 ]; then
    # HIVEGUARD_INSTALL_ASSUME_TTY=1 is a test seam: treat the run as being on
    # a terminal and read the answer from stdin. Do not set it yourself.
    echo "  The guard works only once your shell profile loads it. hiveguard can add"
    echo "  these lines to the end of $HG_WIRE_FILE:"
    echo
    printf '%s\n' "$HG_WIRE_BEGIN" "$HG_WIRE_LINES" "$HG_WIRE_END" | sed 's/^/      /'
    echo
    if wire_ask; then wire_answer=1; fi
  elif [ -t 0 ]; then
    WIRE_RESULT="The installer's output is not a terminal, so nothing was asked or written (--wire-shell writes without asking)."
  else
    WIRE_RESULT="The installer's input is not a terminal, so nothing was asked or written (--wire-shell writes without asking)."
  fi
  if [ "$wire_answer" -eq 1 ]; then
    if wire_append; then
      WIRE_RESULT=wrote
      ok "shell guard connected: hiveguard's block added to the end of $HG_WIRE_FILE"
    else
      WIRE_RESULT="$HG_WIRE_FILE could not be written (check that it is a writable file); nothing was changed."
      warn "$HG_WIRE_FILE could not be written"
    fi
  fi
fi
mkdir -p "${HIVEGUARD_COMPROMISED:-$HOME/.hiveguard/compromised}"
ok "list of compromised packages: ${HIVEGUARD_COMPROMISED:-$HOME/.hiveguard/compromised} (downloaded at the end of the install)"

# ── 3a. AI coding agents: hiveguard's rules (logic in bin/agent-rules.sh) ───
# shellcheck source=bin/agent-rules.sh
. "$REPO/bin/agent-rules.sh"
hg_agents_install "$WANT_AGENT_RULES" || true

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
# Scheduling lives in the `hiveguard schedule` command (time, folders, boot/wake
# catch-up); it needs at least one folder, so the installer asks for them:
# - already scheduled: left exactly as it is (no launchctl call), one line;
# - on a terminal: asks once (suggesting ~/Projects when it exists); "n" is
#   remembered in ~/.hiveguard/schedule-declined, and `hiveguard update` then
#   does not ask again (a fresh install always asks);
# - without a terminal: never schedules, prints the command to turn it on.
# Never fails the install.
SCHED_PLIST="$HOME/Library/LaunchAgents/com.hiveguard.osv-daily.plist"
SCHED_DECLINED="$HOME/.hiveguard/schedule-declined"

sched_off_hint() {
  echo "     the daily scan is off; turn it on any time:  hiveguard schedule on <folder>"
}

# sched_ask — the question; schedules on a valid answer. Enter with a
# suggestion = yes; n/no = no (remembered); typed folders = those folders
# (a leading ~ is expanded; one that is not an existing folder schedules
# nothing). End of input = no answer: nothing scheduled, nothing remembered.
sched_ask() {
  local suggest="" reply f d bad="" dirs=()
  [ -d "$HOME/Projects" ] && suggest="$HOME/Projects"
  if [ -n "$suggest" ]; then
    printf '%s' "Scan your projects every day at $SCHED_AT? Folder: ~/Projects — Enter = yes, n = no, or type other folders (separated by spaces): "
  else
    printf '%s' "Scan your projects every day at $SCHED_AT? Type the folders to scan (separated by spaces), Enter = skip: "
  fi
  if ! IFS= read -r reply; then
    echo; warn "no answer was read (end of input), so nothing was scheduled"
    sched_off_hint; return 0
  fi
  reply="${reply%$'\r'}"
  case "$reply" in
    [nN]|[nN][oO]) reply=n ;;
    [yY]|[yY][eE][sS])
      # "yes" means the suggestion; with none there is nothing to say yes to
      if [ -n "$suggest" ]; then reply=""; else
        warn "type the folders to scan, not \"$reply\" — nothing was scheduled"
        sched_off_hint; return 0
      fi ;;
  esac
  if [ "$reply" = n ]; then
    mkdir -p "$HOME/.hiveguard" 2>/dev/null && date '+%Y-%m-%d' > "$SCHED_DECLINED" 2>/dev/null || true
    ok "daily scan not scheduled (hiveguard update will not ask again)"
    sched_off_hint; return 0
  fi
  if [ -z "${reply//[[:space:]]/}" ] && [ -z "$suggest" ]; then
    # a skip is not a "no": nothing is remembered, so the next update asks again
    ok "daily scan not scheduled"
    sched_off_hint; return 0
  fi
  if [ -z "${reply//[[:space:]]/}" ]; then
    dirs=("$suggest")
  else
    set -f
    for f in $reply; do
      case "$f" in
        "~") f="$HOME" ;;
        "~/"*) f="$HOME/${f#\~/}" ;;
      esac
      if [ -d "$f" ] && d="$(cd "$f" 2>/dev/null && pwd)"; then
        dirs+=("$d")
      else
        bad="${bad:+$bad, }$f"
      fi
    done
    set +f
    if [ -n "$bad" ]; then
      warn "not a folder: $bad — nothing was scheduled"
      sched_off_hint; return 0
    fi
  fi
  if "$REPO/bin/hiveguard" schedule on --hour "$HOUR" --min "$MIN" "${dirs[@]+"${dirs[@]}"}"; then
    rm -f "$SCHED_DECLINED" 2>/dev/null || true
    ok "daily scan scheduled (change it with: hiveguard schedule)"
    echo "     test now:  launchctl kickstart -k gui/$(id -u)/com.hiveguard.osv-daily"
  else
    warn "the daily scan could not be scheduled (see above)"
    sched_off_hint
  fi
}

if [ "$WANT_AGENT" -eq 0 ]; then
  say "Skipping launchd agent (--no-agent)"
else
  # 08/09 are not valid octal for printf %02d: normalise digit-only values to base 10
  case "$HOUR" in ''|*[!0-9]*) ;; *) HOUR=$((10#$HOUR)) ;; esac
  case "$MIN"  in ''|*[!0-9]*) ;; *) MIN=$((10#$MIN)) ;; esac
  SCHED_AT="$(printf '%02d:%02d' "$HOUR" "$MIN" 2>/dev/null)" || SCHED_AT="$HOUR:$MIN"
  say "Daily OSV scan"
  if [ -f "$SCHED_PLIST" ]; then
    sched_h="$(sed -n 's/.*<key>Hour<\/key><integer>\([0-9]*\)<\/integer>.*/\1/p' "$SCHED_PLIST" 2>/dev/null | head -n1)" || sched_h=""
    sched_m="$(sed -n 's/.*<key>Minute<\/key><integer>\([0-9]*\)<\/integer>.*/\1/p' "$SCHED_PLIST" 2>/dev/null | head -n1)" || sched_m=""
    if [ -n "$sched_h" ] && [ -n "$sched_m" ]; then
      ok "already scheduled at $(printf '%02d:%02d' "$((10#$sched_h))" "$((10#$sched_m))"), left as it is (change it with: hiveguard schedule)"
    else
      ok "already scheduled, left as it is (change it with: hiveguard schedule)"
    fi
  elif [ "${HIVEGUARD_INSTALL_FROM_UPDATE:-0}" = 1 ] && [ -f "$SCHED_DECLINED" ]; then
    sched_off_hint
  elif { [ -t 0 ] && [ -t 1 ]; } || [ "${HIVEGUARD_INSTALL_ASSUME_TTY:-0}" = 1 ]; then
    # HIVEGUARD_INSTALL_ASSUME_TTY=1: the test seam described at the shell step.
    sched_ask
  else
    sched_off_hint
  fi
fi

# ── 5. hiveguard's list of compromised packages ─────────────────────────────
# The same download as `hiveguard list update`, through the same code
# (bin/compromised-list: fixed HTTPS URLs, size cap, shape check, the
# fewer-than-half rule), with --auto: a copy downloaded less than 6 hours ago
# is kept, and a switched-off download (compromised_download=0) is respected.
# Its own limits are curl's (15 s to connect, 120 s per file); the whole call
# is also bounded (HIVEGUARD_INSTALL_LIST_TIMEOUT seconds, default 300), and a
# call that is cut off leaves no partial file. A failure never changes the
# installer's exit code: the statement is printed by wire_final, before the
# not-connected warning. Ctrl-C (or TERM) during the download stops its
# processes (a child started with & in a script ignores SIGINT, so it would
# not stop by itself), keeps the previous copy, and ends the installer with
# 130 (143) after the usual closing warnings.
#
# list_counts <downloaded folder> — sets counts ("npm N entries, pypi M
# entries"), counts_aged (each with "(downloaded <age>)", from its own state)
# and LIST_MISSING (the ecosystems with no downloaded copy).
list_counts() {
  local eco s="" a="" n age
  LIST_MISSING=""
  for eco in npm pypi; do
    if [ -f "$1/datadog-$eco.json" ]; then
      n="$(hg_list_state "$1/datadog-$eco.state" entries)"
      age="$(hg_list_age "$(hg_list_state "$1/datadog-$eco.state" fetched)")"
      s="${s:+$s, }$eco ${n:-?} entries"
      a="${a:+$a, }$eco ${n:-?} entries (downloaded $age)"
    else
      LIST_MISSING="${LIST_MISSING:+$LIST_MISSING, }$eco"
    fi
  done
  counts="$s"; counts_aged="$a"
}
list_fetched() { printf '%s|%s' "$(hg_list_state "$1/datadog-npm.state" fetched)" "$(hg_list_state "$1/datadog-pypi.state" fetched)"; }

# list_not_updated <reason> — the outcome when the download did not complete:
# the loud block (printed last by wire_final) while a dataset is missing,
# otherwise one line naming the copies that stay in use.
list_not_updated() {
  list_counts "$LDL"
  if [ -n "$LIST_MISSING" ]; then
    LIST_RESULT="$1"
    warn "list of compromised packages NOT downloaded (the reason is at the end of this output)"
  else
    warn "list of compromised packages not updated: $(printf '%s' "$1" | tr '\n' ' ')"
    echo "     $counts_aged stay in use; try again: hiveguard list update"
  fi
}

# list_interrupted <exit code> — the INT/TERM trap around the download: stop
# every process the installer started (only the download runs at that point),
# TERM first so the list script removes its temp files and lock, KILL what is
# left after 3 s; then exit through wire_final.
list_interrupted() {
  local p pids live n=0
  trap - INT TERM
  pids="$(_hg_tree_pids $$ | grep -vx "$$" || true)"
  # shellcheck disable=SC2086
  [ -z "$pids" ] || kill -TERM $pids 2>/dev/null || :
  while :; do
    live=""
    for p in $pids; do kill -0 "$p" 2>/dev/null && live="$live $p"; done
    [ -n "$live" ] && [ "$n" -lt 30 ] || break
    sleep 0.1; n=$((n + 1))
  done
  # a new snapshot: a process started after the first one (a curl the list
  # script was just launching) is not in $pids
  live="$(_hg_tree_pids $$ | grep -vx "$$" || true)"
  # shellcheck disable=SC2086
  [ -z "$live" ] || kill -KILL $live 2>/dev/null || :
  [ -z "${ltmp:-}" ] || rm -rf "$ltmp"
  echo
  list_not_updated "the download was stopped (interrupted)"
  exit "$1"
}

say "List of compromised packages"
LDL="$(hg_list_dir)/downloaded"
if [ "$WANT_LIST" -eq 0 ]; then
  list_counts "$LDL"
  if [ -z "$LIST_MISSING" ]; then
    ok "left as it is (--no-list-update): $counts_aged"
  else
    LIST_RESULT="You chose --no-list-update, so nothing was downloaded."
    warn "not downloaded (--no-list-update)"
  fi
else
  LIST_TIMEOUT="${HIVEGUARD_INSTALL_LIST_TIMEOUT:-300}"   # a test seam; whole seconds
  case "$LIST_TIMEOUT" in ''|*[!0-9]*|0) LIST_TIMEOUT=300 ;; esac
  before="$(list_fetched "$LDL")"
  ltmp="$(mktemp -d "${TMPDIR:-/tmp}/hiveguard-install.XXXXXX" 2>/dev/null)" || ltmp=""
  if [ -z "$ltmp" ] || [ ! -d "$ltmp" ]; then
    ltmp=""
    list_not_updated "no temporary folder could be made in ${TMPDIR:-/tmp}, so the download was not started"
  else
    lrc=0
    # install.sh sets no INT/TERM trap of its own elsewhere, so the default
    # is what comes back afterwards
    trap 'list_interrupted 130' INT
    trap 'list_interrupted 143' TERM
    run_bounded "$LIST_TIMEOUT" "$ltmp/out" "$ltmp/err" "$REPO/bin/compromised-list" update --auto || lrc=$?
    trap - INT TERM
    if [ "$lrc" = 124 ]; then
      reasons="the download took longer than ${LIST_TIMEOUT}s and was stopped"
    else
      reasons="$(grep -v -e '^hiveguard list: downloading the Datadog dataset' "$ltmp/err" 2>/dev/null \
        | sed -e $'s/\033\\[[0-9;]*m//g' -e 's/^[[:space:]]*//' -e '/^✓ /d' -e 's/^✖ //' || true)"
    fi
    rm -rf "$ltmp"; ltmp=""
    list_counts "$LDL"
    if [ -n "$LIST_MISSING" ] || [ "$lrc" != 0 ] || [ -n "$reasons" ]; then
      list_not_updated "${reasons:-the download did not complete (exit $lrc)}"
    elif [ "$before" = "$(list_fetched "$LDL")" ]; then
      # --auto said nothing and fetched nothing: every copy is under 6 hours old
      ok "list of compromised packages kept: $counts (downloaded less than 6 hours ago)"
    else
      ok "list of compromised packages downloaded: $counts (the Datadog dataset)"
    fi
  fi
fi

# ── 6. record that the setup ran ────────────────────────────────────────────
# ~/.hiveguard/configured: the date and version of the last successful run
# (install or configure). doctor reads it for a Homebrew install, where the
# install itself runs none of these steps. Written atomically (a temp file in
# the same folder, then mv); a failure is one line and never fails the run.
installed_version() {
  local v=""
  if [ "$INSTALL_METHOD" = brew ]; then
    v="$(sed -n 's/^version=//p' "$REPO/VERSION" 2>/dev/null | head -n1)" || v=""
  elif [ -e "$REPO/.git" ]; then
    v="$(git -C "$REPO" describe --tags --always --dirty 2>/dev/null)" || v=""
  fi
  printf '%s' "${v:-unknown}"
}
write_configured() {
  local d="$HOME/.hiveguard" m tmp
  m="$d/configured"
  [ -d "$m" ] && return 1          # mv would put the file inside it
  mkdir -p "$d" 2>/dev/null || return 1
  tmp="$(mktemp "$d/.configured.XXXXXX" 2>/dev/null)" || return 1
  if printf 'date=%s\nversion=%s\nmethod=%s\n' "$(date '+%Y-%m-%d %H:%M')" \
       "$(installed_version)" "$INSTALL_METHOD" > "$tmp" 2>/dev/null \
     && mv -f "$tmp" "$m" 2>/dev/null; then
    return 0
  fi
  rm -f "$tmp" 2>/dev/null || true
  return 1
}
if ! write_configured; then
  warn "could not record the setup in $HOME/.hiveguard/configured; hiveguard doctor may keep suggesting: hiveguard configure"
fi

# A git checkout configured without the ~/bin links has no `hiveguard` on PATH
# from this install: the closing hint names the checkout's own command.
if [ "$CONFIGURE" -eq 1 ] && [ "$INSTALL_METHOD" = git ] && [ ! -e "$BIN/hiveguard" ]; then
  echo; say "Done. Try:  $REPO/bin/hiveguard add npm left-pad --check-only"
else
  echo; say "Done. Try:  hiveguard add npm left-pad --check-only   (or: hvg brew)"
fi
