#!/usr/bin/env bash
# install.test.sh — fresh-install behaviour, in full isolation:
#   A. install.sh's prerequisites check: a missing REQUIRED tool stops the
#      installer before anything is linked (non-zero exit, "re-run" message);
#      a missing OPTIONAL tool is one plain line and the install goes on.
#   C. connecting the shell guard to the shell profile: the prompt, the flags,
#      the marked block, already-connected profiles, zsh/ZDOTDIR/bash/other
#      shells, and `hiveguard update` (from a copy, with a stub git).
#   E. the list of compromised packages downloaded at the end of the install
#      (a stub curl; success, already fresh, failures, the skip flag, a
#      hanging download cut off, the order with the not-connected warning,
#      and `hiveguard update`).
#   S. the daily-scan step: already scheduled (untouched), the question on a
#      terminal (Enter, n, typed folders, a bad folder, end of input), the
#      remembered "no" under `hiveguard update`, and no terminal.
#   K. `hiveguard configure` (configure mode): no ~/bin links, the guard line
#      names the guard where it is (a fake Homebrew prefix: the opt path), the
#      daily-scan and list steps still run, ~/.hiveguard/configured is written
#      (also by a normal install; a failure to write it does not fail); and
#      doctor's "hiveguard configure has not been run" line for Homebrew.
#   B. `hiveguard --version` from a source copy with no .git and no VERSION
#      file prints a plain line and exits 0 (no git error text).
#
# HOME is a throwaway folder and PATH is a hand-built folder of symlinks to the
# few system utilities the installer needs plus stubs, so the real ~/bin,
# ~/.zshrc, ~/.hiveguard and launchd are never touched and no real package
# manager can run. The installer runs with --no-agent --no-strict and stdin
# from /dev/null, except in S, which runs the daily-scan step with a stub
# launchctl first on PATH (no real launchctl is reachable). No network. bash 3.2 compatible.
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
unset HIVEGUARD_COMPROMISED HIVEGUARD_TOOL_PATH HIVEGUARD_INSTALL_SEARCH_DIRS \
  HIVEGUARD_INSTALL_ASSUME_TTY HIVEGUARD_INSTALL_FROM_UPDATE HIVEGUARD_INSTALL_CONFIGURE ZDOTDIR \
  CLAUDE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME COPILOT_HOME XDG_CONFIG_HOME
# The shell step picks the profile by the login shell; the A tests use zsh.
export SHELL=/bin/zsh

. "$(dirname "${BASH_SOURCE[0]}")/sandbox.sh" || exit 1
hg_sandbox hg-test; T="$HG_SANDBOX"; trap 'hg_sandbox_cleanup' EXIT

# system utilities only (macOS 15 ships /usr/bin/jq, so /usr/bin itself must
# NOT be on PATH, or "jq missing" could never be simulated)
mkdir -p "$T/sys"
for u in bash sh env dirname mkdir ln mv rm readlink grep sed id cat cp basename head tail awk git \
         mktemp wc tr date chmod shasum perl cut sort uniq find pgrep sleep ls touch; do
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

# ── C. connecting the shell guard to the shell profile ──────────────────────
# Every run gets its own HOME (kept between runs of the same name, so a second
# run sees the first one's profile). The prompt is reached without a terminal
# through HIVEGUARD_INSTALL_ASSUME_TTY=1 (a test seam: the installer then
# treats stdin/stdout as a terminal and reads the answer from stdin).
mkdir -p "$T/stubs.w"
for s in brew jq osv-scanner gh; do mk_stub "$T/stubs.w" "$s"; done
# The system name comes from HIVEGUARD_UNAME (a test seam for `uname -s`):
# Darwin unless a test sets UNAME.
run_w() {  # name shell input tty [flags…] → OUT, RC; env: EXTRA_PATH, ZD, UNAME, COMP
  local name="$1" sh="$2" input="$3" tty="$4"; shift 4
  export HOME="$T/w.$name"; mkdir -p "$HOME"
  OUT="$(if [ -n "${ZD:-}" ]; then export ZDOTDIR="$ZD"; fi
    if [ -n "${COMP:-}" ]; then export HIVEGUARD_COMPROMISED="$COMP"; fi
    printf '%s' "$input" | SHELL="$sh" HIVEGUARD_UNAME="${UNAME:-Darwin}" \
    PATH="${EXTRA_PATH:+$EXTRA_PATH:}$T/stubs.w:$T/sys" HIVEGUARD_COMPROMISED_DOWNLOAD=0 \
    HIVEGUARD_INSTALL_SEARCH_DIRS="$T/empty" HIVEGUARD_INSTALL_ASSUME_TTY="$tty" \
    "$HG/install.sh" --no-agent --no-strict ${1+"$@"} 2>&1)"; RC=$?
}
IS_ROOT=0; [ "$(id -u)" = 0 ] && IS_ROOT=1
check_file() {  # label expected file: exact bytes, trailing newlines included
  local c; c="$(cat "$3" 2>/dev/null; printf x)"; check "$1" "$2x" "$c"
}
count_begin() { grep -c '^# >>> hiveguard shell guard >>>$' "$1" 2>/dev/null || true; }
last_line() { printf '%s\n' "$OUT" | sed '/^[[:space:]]*$/d' | tail -n1; }
BLOCK=$'# >>> hiveguard shell guard >>>\nexport PATH="$HOME/bin:$PATH"\nsource "$HOME/bin/hiveguard-guard.sh"\n# <<< hiveguard shell guard <<<\n'
BLOCK_NOPATH=$'# >>> hiveguard shell guard >>>\nsource "$HOME/bin/hiveguard-guard.sh"\n# <<< hiveguard shell guard <<<\n'
BLOCK_PROFILE=$'# >>> hiveguard shell guard >>>\nexport PATH="$HOME/bin:$PATH"\n[ -n "${BASH_VERSION:-}" ] && . "$HOME/bin/hiveguard-guard.sh"\n# <<< hiveguard shell guard <<<\n'
LOUD="the shell guard is NOT connected"
BORDER='!!!!!!!!!!!!!!!!!!!!'

# C1. clean HOME, zsh, interactive, answer yes
run_w yes /bin/zsh $'y\n' 1
check "C1 exit 0" 0 "$RC"
has "C1 prompt names the file" "$HOME/.zshrc" "$OUT"
has "C1 prompt shows the guard line" 'source "$HOME/bin/hiveguard-guard.sh"' "$OUT"
has "C1 prompt shows the PATH line" 'export PATH="$HOME/bin:$PATH"' "$OUT"
has "C1 prompt asks [Y/n]" "Connect the shell guard now? [Y/n]" "$OUT"
check_file "C1 ~/.zshrc is exactly the block" "$BLOCK" "$HOME/.zshrc"
has "C1 says this terminal is not guarded yet" "This terminal is not guarded yet: open a new terminal" "$OUT"
hasnt "C1 no loud warning" "$LOUD" "$OUT"

# C1b. Enter alone means yes
run_w enter /bin/zsh $'\n' 1
check_file "C1b Enter (default) writes the block" "$BLOCK" "$HOME/.zshrc"

# C2. interactive, answer no
run_w no /bin/zsh $'n\n' 1
check "C2 exit 0" 0 "$RC"
[ -e "$HOME/.zshrc" ] && bad "C2 ~/.zshrc created although the answer was no" \
  || ok "C2 no ~/.zshrc written"
has "C2 loud warning" "$LOUD" "$OUT"
has "C2 says installs are not checked" "are NOT checked" "$OUT"
has "C2 names every guarded manager" "(npm, pnpm, yarn, bun, pip / pip3 / python -m pip, uv / uvx, go, cargo)" "$(printf '%s\n' "$OUT" | sed 's/^!!  //' | tr '\n' ' ' | sed 's/  */ /g')"
has "C2 warning gives the guard line" 'source "$HOME/bin/hiveguard-guard.sh"' "$OUT"
has "C2 warning names the file" "$HOME/.zshrc" "$OUT"
has "C2 warning is the last thing printed" "$BORDER" "$(last_line)"
after_done="${OUT##*Done.}"
has "C2 warning comes after the Done line" "$LOUD" "$after_done"

# C3. non-interactive, no flag
run_w nonint /bin/zsh '' 0
check "C3 exit 0" 0 "$RC"
[ -e "$HOME/.zshrc" ] && bad "C3 non-interactive run wrote ~/.zshrc" || ok "C3 nothing written"
hasnt "C3 no prompt" "[Y/n]" "$OUT"
has "C3 loud warning" "$LOUD" "$OUT"
has "C3 warning points at --wire-shell" "--wire-shell" "$OUT"
has "C3 warning is last" "$BORDER" "$(last_line)"

# C4. the flags
run_w flagyes /bin/zsh '' 0 --wire-shell
check_file "C4 --wire-shell writes non-interactively" "$BLOCK" "$HOME/.zshrc"
hasnt "C4 --wire-shell: no prompt" "[Y/n]" "$OUT"
hasnt "C4 --wire-shell: no loud warning" "$LOUD" "$OUT"
run_w flagno /bin/zsh $'y\n' 1 --no-wire-shell
[ -e "$HOME/.zshrc" ] && bad "C4 --no-wire-shell wrote ~/.zshrc" || ok "C4 --no-wire-shell writes nothing"
hasnt "C4 --no-wire-shell: no prompt even on a terminal" "[Y/n]" "$OUT"
has "C4 --no-wire-shell: loud warning" "$LOUD" "$OUT"
HOUT="$("$HG/install.sh" --help 2>&1)"
has "C4 --help documents --wire-shell" "--wire-shell" "$HOUT"
has "C4 --help documents --no-wire-shell" "--no-wire-shell" "$HOUT"

# C5. already connected under the new name (and by an indented line)
mkdir -p "$T/w.conn"; orig=$'alias ll=ls\n  source "$HOME/bin/hiveguard-guard.sh"\n'
printf '%s' "$orig" > "$T/w.conn/.zshrc"
run_w conn /bin/zsh $'y\n' 1 --wire-shell
check_file "C5 connected profile left unchanged" "$orig" "$HOME/.zshrc"
hasnt "C5 no prompt" "[Y/n]" "$OUT"
hasnt "C5 no loud warning" "$LOUD" "$OUT"
has "C5 says it is connected" "already connected" "$OUT"

# C6. connected under the former name
mkdir -p "$T/w.old"; orig=$'source ~/bin/bumblebee-guard.sh\n'
printf '%s' "$orig" > "$T/w.old/.zshrc"
run_w old /bin/zsh $'y\n' 1
check_file "C6 former-name profile left unchanged" "$orig" "$HOME/.zshrc"
hasnt "C6 no prompt" "[Y/n]" "$OUT"
hasnt "C6 no loud warning" "$LOUD" "$OUT"
# the link was absent in this fresh HOME: the installer must create it
[ -L "$HOME/bin/bumblebee-guard.sh" ] && [ -e "$HOME/bin/bumblebee-guard.sh" ] \
  && ok "C6 the former-name link is created when a profile line needs it" \
  || bad "C6 the former-name link is missing: every new terminal would fail to load the guard"
has "C6 says the link was re-created" "link re-created" "$OUT"

# C6b. former name, but a regular file the user put at ~/bin/bumblebee-guard.sh
mkdir -p "$T/w.oldfile/bin"; printf 'echo mine\n' > "$T/w.oldfile/bin/bumblebee-guard.sh"
printf 'source ~/bin/bumblebee-guard.sh\n' > "$T/w.oldfile/.zshrc"
run_w oldfile /bin/zsh '' 0
check_file "C6b the user's file is not overwritten" $'echo mine\n' "$HOME/bin/bumblebee-guard.sh"
[ -L "$HOME/bin/bumblebee-guard.sh" ] && bad "C6b replaced by a link" || ok "C6b still a regular file"
has "C6b loud warning" "$LOUD" "$OUT"
has "C6b names the reason" "did not put there" "$OUT"
has "C6b warning is last" "$BORDER" "$(last_line)"

# C6c. a line naming a guard file that does not exist
printf 'source /nowhere/hiveguard-guard.sh\n' > "$T/w.gone.zshrc"
mkdir -p "$T/w.gone"; mv "$T/w.gone.zshrc" "$T/w.gone/.zshrc"
run_w gone /bin/zsh $'y\n' 1
has "C6c a line naming a missing file is not connected" "$LOUD" "$OUT"
has "C6c says the file does not exist" "does not exist" "$OUT"
hasnt "C6c no prompt (the broken line must be fixed first)" "[Y/n]" "$OUT"

# C6d. an unresolvable path counts when the default guard file exists
printf 'source "$HIVE_DIR/hiveguard-guard.sh"\n' > "$T/w.unres.zshrc"
mkdir -p "$T/w.unres"; mv "$T/w.unres.zshrc" "$T/w.unres/.zshrc"
run_w unres /bin/zsh '' 0
hasnt "C6d unresolvable path + default guard present → connected" "$LOUD" "$OUT"

# C7. a commented-out line does not count
mkdir -p "$T/w.comm"; orig=$'export EDITOR=vi\n# source "$HOME/bin/hiveguard-guard.sh"\n   #source ~/bin/bumblebee-guard.sh\n'
printf '%s' "$orig" > "$T/w.comm/.zshrc"
run_w comm /bin/zsh '' 0 --wire-shell
check_file "C7 block appended after the untouched original" "$orig$BLOCK" "$HOME/.zshrc"

# C8. idempotence
run_w twice /bin/zsh '' 0 --wire-shell
run_w twice /bin/zsh '' 0 --wire-shell
check_file "C8 two runs leave one block" "$BLOCK" "$HOME/.zshrc"
hasnt "C8 second run: no loud warning" "$LOUD" "$OUT"

# C8b. our block present but its source line removed by the user: not re-appended
mkdir -p "$T/w.gutted"; orig=$'# >>> hiveguard shell guard >>>\n# <<< hiveguard shell guard <<<\n'
printf '%s' "$orig" > "$T/w.gutted/.zshrc"
run_w gutted /bin/zsh $'y\n' 1 --wire-shell
check_file "C8b a block already there is never appended twice" "$orig" "$HOME/.zshrc"
has "C8b and the guard is reported not connected" "$LOUD" "$OUT"

# C9. a profile without a trailing newline
mkdir -p "$T/w.nonl"; printf 'alias ll=ls' > "$T/w.nonl/.zshrc"
run_w nonl /bin/zsh '' 0 --wire-shell
check_file "C9 a newline is added first, then the block" "alias ll=ls"$'\n'"$BLOCK" "$HOME/.zshrc"

# C10. a symlinked profile (dotfiles repo): the link stays, its target grows
mkdir -p "$T/w.link" "$T/dotfiles"; printf 'alias ll=ls\n' > "$T/dotfiles/zshrc"
ln -s "$T/dotfiles/zshrc" "$T/w.link/.zshrc"
run_w link /bin/zsh '' 0 --wire-shell
[ -L "$HOME/.zshrc" ] && ok "C10 ~/.zshrc is still a symlink" || bad "C10 the symlink was replaced"
check_file "C10 the link's target got the block" "alias ll=ls"$'\n'"$BLOCK" "$T/dotfiles/zshrc"

# C11. an unwritable profile: fail soft, loud warning
if [ "$IS_ROOT" -eq 1 ]; then
  ok "C11 skipped (root can write a read-only file)"
else
  mkdir -p "$T/w.ro"; orig=$'alias ll=ls\n'; printf '%s' "$orig" > "$T/w.ro/.zshrc"
  chmod 444 "$T/w.ro/.zshrc"
  run_w ro /bin/zsh '' 0 --wire-shell
  check "C11 exit 0" 0 "$RC"
  check_file "C11 unwritable profile unchanged" "$orig" "$HOME/.zshrc"
  has "C11 says it could not be written" "could not be written" "$OUT"
  has "C11 loud warning" "$LOUD" "$OUT"
  has "C11 warning is last" "$BORDER" "$(last_line)"
  chmod 644 "$T/w.ro/.zshrc"
fi

# C11b. a directory where the profile should be
mkdir -p "$T/w.dir/.zshrc"
run_w dir /bin/zsh '' 0 --wire-shell
check "C11b exit 0" 0 "$RC"
[ -d "$HOME/.zshrc" ] && ok "C11b the directory is left alone" || bad "C11b the directory was replaced"
has "C11b says it could not be written" "could not be written" "$OUT"
has "C11b warning is last" "$BORDER" "$(last_line)"

# C11c. a dangling symlink (dotfiles repo not checked out yet): the target is
# created through the link, the link stays
mkdir -p "$T/w.dang" "$T/dang"; ln -s "$T/dang/zshrc" "$T/w.dang/.zshrc"
run_w dang /bin/zsh '' 0 --wire-shell
[ -L "$HOME/.zshrc" ] && ok "C11c the link stays a link" || bad "C11c the link was replaced"
check_file "C11c the target was created with the block" "$BLOCK" "$T/dang/zshrc"

# C12. ZDOTDIR is honoured
mkdir -p "$T/w.zd/zd"
ZD="$T/w.zd/zd" run_w zd /bin/zsh '' 0 --wire-shell
check_file "C12 block written to \$ZDOTDIR/.zshrc" "$BLOCK" "$T/w.zd/zd/.zshrc"
[ -e "$T/w.zd/.zshrc" ] && bad "C12 ~/.zshrc written despite ZDOTDIR" || ok "C12 ~/.zshrc untouched"
ZD="$T/w.zd/zd" run_w zd /bin/zsh $'y\n' 1
hasnt "C12 connected in \$ZDOTDIR/.zshrc is detected" "[Y/n]" "$OUT"

# C13. bash: ~/.bash_profile (Terminal opens login shells); an existing
# ~/.bash_login or ~/.profile is used when there is no ~/.bash_profile
run_w bash /bin/bash $'y\n' 1
check_file "C13 bash: block in ~/.bash_profile" "$BLOCK" "$HOME/.bash_profile"
[ -e "$HOME/.bashrc" ] && bad "C13 ~/.bashrc written" || ok "C13 ~/.bashrc untouched"
mkdir -p "$T/w.bprof"; printf 'export A=1\n' > "$T/w.bprof/.profile"
run_w bprof /usr/local/bin/bash '' 0 --wire-shell
check_file "C13 bash with only ~/.profile: bash-only guard line there" \
  $'export A=1\n'"$BLOCK_PROFILE" "$HOME/.profile"
[ -e "$HOME/.bash_profile" ] && bad "C13 ~/.bash_profile created next to ~/.profile" \
  || ok "C13 no ~/.bash_profile created (it would hide ~/.profile)"
run_w bprof /usr/local/bin/bash '' 0
has "C13 the ~/.profile form is detected as connected" "already connected" "$OUT"
hasnt "C13 ~/.profile form: no warning" "$LOUD" "$OUT"
# sh must be able to read the ~/.profile block without running the guard
if PATH="$T/sys" HOME="$T/w.bprof" sh -c '. "$HOME/.profile"; echo fine' 2>&1 | grep -qx fine; then
  ok "C13 sh reads ~/.profile without error"; else bad "C13 sh fails on ~/.profile"; fi
mkdir -p "$T/w.blogin"; printf 'export B=1\n' > "$T/w.blogin/.bash_login"
run_w blogin /bin/bash '' 0 --wire-shell
check_file "C13 bash with only ~/.bash_login: block there" $'export B=1\n'"$BLOCK" "$HOME/.bash_login"
# macOS: ~/.bashrc alone is not read by a login bash → not connected
mkdir -p "$T/w.brc"; orig=$'source "$HOME/bin/hiveguard-guard.sh"\n'; printf '%s' "$orig" > "$T/w.brc/.bashrc"
run_w brc /bin/bash '' 0
check_file "C13 macOS bash: ~/.bashrc left unchanged" "$orig" "$HOME/.bashrc"
has "C13 macOS bash: a line only in ~/.bashrc is not connected" "$LOUD" "$OUT"
has "C13 macOS bash: the warning names ~/.bash_profile" "$HOME/.bash_profile" "$OUT"
# …but it is when the login file loads ~/.bashrc
mkdir -p "$T/w.brc2"; printf '%s' "$orig" > "$T/w.brc2/.bashrc"
printf '[ -f ~/.bashrc ] && . ~/.bashrc\n' > "$T/w.brc2/.bash_profile"
run_w brc2 /bin/bash $'y\n' 1
hasnt "C13 macOS bash: ~/.bashrc loaded by ~/.bash_profile counts" "$LOUD" "$OUT"
check_file "C13 … and nothing is written" $'[ -f ~/.bashrc ] && . ~/.bashrc\n' "$HOME/.bash_profile"
# a commented mention of .bashrc does not count
mkdir -p "$T/w.brc3"; printf '%s' "$orig" > "$T/w.brc3/.bashrc"
printf '# . ~/.bashrc\n' > "$T/w.brc3/.bash_profile"
run_w brc3 /bin/bash '' 0
has "C13 macOS bash: a commented .bashrc mention does not count" "$LOUD" "$OUT"

# C13b. Linux bash: terminals start non-login shells → ~/.bashrc
UNAME=Linux run_w lin /bin/bash '' 0 --wire-shell
check_file "C13b Linux bash: block in ~/.bashrc" "$BLOCK" "$HOME/.bashrc"
[ -e "$HOME/.bash_profile" ] && bad "C13b Linux: ~/.bash_profile written" || ok "C13b Linux: ~/.bash_profile untouched"
mkdir -p "$T/w.lin2"; printf '%s' "$orig" > "$T/w.lin2/.bashrc"
UNAME=Linux run_w lin2 /bin/bash '' 0
hasnt "C13b Linux bash: ~/.bashrc counts as connected" "$LOUD" "$OUT"

# C14. another shell: nothing written, loud warning
run_w fish /opt/homebrew/bin/fish $'y\n' 1 --wire-shell
check "C14 exit 0" 0 "$RC"
wrote=""
for f in .zshrc .bash_profile .profile .bashrc .config/fish/config.fish; do
  [ -e "$HOME/$f" ] && wrote="$wrote $f"
done
check "C14 no profile written for fish" "" "$wrote"
hasnt "C14 no prompt" "[Y/n]" "$OUT"
has "C14 loud warning" "$LOUD" "$OUT"
has "C14 names the shell" "fish" "$OUT"
has "C14 warning is last" "$BORDER" "$(last_line)"

# C15. the PATH line follows the profile files, not the installer's PATH
mkdir -p "$T/w.onpath"; orig=$'export PATH=~/bin:$PATH\n'; printf '%s' "$orig" > "$T/w.onpath/.zshrc"
run_w onpath /bin/zsh '' 0 --wire-shell
check_file "C15 no PATH line when a profile line already adds ~/bin" "$orig$BLOCK_NOPATH" "$HOME/.zshrc"
EXTRA_PATH="$T/w.envpath/bin" run_w envpath /bin/zsh '' 0 --wire-shell
check_file "C15 PATH line kept when ~/bin is only on the installer's PATH" "$BLOCK" "$HOME/.zshrc"
mkdir -p "$T/w.compath"; orig=$'# export PATH="$HOME/bin:$PATH"\n'; printf '%s' "$orig" > "$T/w.compath/.zshrc"
run_w compath /bin/zsh '' 0 --wire-shell
check_file "C15 a commented PATH line does not count" "$orig$BLOCK" "$HOME/.zshrc"
mkdir -p "$T/w.binx"; orig=$'export PATH=$PATH:~/binx:$HOME/bin2\n'; printf '%s' "$orig" > "$T/w.binx/.zshrc"
run_w binx /bin/zsh '' 0 --wire-shell
check_file "C15 ~/binx and \$HOME/bin2 are not ~/bin" "$orig$BLOCK" "$HOME/.zshrc"
mkdir -p "$T/w.binsl"; orig=$'export PATH="$PATH:${HOME}/bin/"\n'; printf '%s' "$orig" > "$T/w.binsl/.zshrc"
run_w binsl /bin/zsh '' 0 --wire-shell
check_file "C15 \${HOME}/bin/ with a trailing slash counts" "$orig$BLOCK_NOPATH" "$HOME/.zshrc"
mkdir -p "$T/w.binend"; orig=$'path+=(~/bin)\n'; printf '%s' "$orig" > "$T/w.binend/.zshrc"
run_w binend /bin/zsh '' 0 --wire-shell
check_file "C15 zsh path+=(~/bin) counts" "$orig$BLOCK_NOPATH" "$HOME/.zshrc"

# C17. lines that mention the guard but do not load it
mkdir -p "$T/w.fake"
orig='echo "remember: source ~/bin/hiveguard-guard.sh"
export X=$HOME/bin/hiveguard-guard.sh
alias g='"'"'source ~/bin/hiveguard-guard.sh'"'"'
cat <<EOF > /dev/null
source ~/bin/hiveguard-guard.sh
EOF
'
printf '%s' "$orig" > "$T/w.fake/.zshrc"
run_w fake /bin/zsh '' 0 --wire-shell
check_file "C17 echo/export/alias/here-document lines do not count" "$orig$BLOCK" "$HOME/.zshrc"

# C17b. forms that do load it
for form in '. ~/bin/hiveguard-guard.sh' '[ -f ~/bin/hiveguard-guard.sh ] && source ~/bin/hiveguard-guard.sh' \
  '[[ -r "$HOME/bin/hiveguard-guard.sh" ]] && . "$HOME/bin/hiveguard-guard.sh"' \
  'if true; then source ${HOME}/bin/hiveguard-guard.sh; fi' "source '$T/w.form/bin/hiveguard-guard.sh'" \
  'case $- in *i*) source ~/bin/hiveguard-guard.sh ;; esac' \
  $'case $- in\n  *i*) . "$HOME/bin/hiveguard-guard.sh" ;;\nesac'; do
  rm -rf "$T/w.form"; mkdir -p "$T/w.form"; printf '%s\n' "$form" > "$T/w.form/.zshrc"
  run_w form /bin/zsh '' 0
  hasnt "C17b counts: $form" "$LOUD" "$OUT"
done

# C18. the answers
run_w eof /bin/zsh '' 1
[ -e "$HOME/.zshrc" ] && bad "C18 end of input wrote ~/.zshrc" || ok "C18 end of input means no"
has "C18 end of input: the reason" "end of input" "$OUT"
run_w ayes /bin/zsh $'yes\n' 1
check_file "C18 'yes' writes" "$BLOCK" "$HOME/.zshrc"
run_w aN /bin/zsh $'N\n' 1
[ -e "$HOME/.zshrc" ] && bad "C18 'N' wrote" || ok "C18 'N' means no"
run_w agarb /bin/zsh $'maybe\nwhat\ny\n' 1
[ -e "$HOME/.zshrc" ] && bad "C18 two unclear answers wrote" || ok "C18 two unclear answers mean no"
has "C18 asks once more" "Please answer y or n." "$OUT"
check "C18 asked exactly twice" 2 "$(printf '%s\n' "$OUT" | grep -o 'Connect the shell guard now' | wc -l | tr -d ' ')"
run_w agarb2 /bin/zsh $'maybe\ny\n' 1
check_file "C18 an unclear answer, then y, writes" "$BLOCK" "$HOME/.zshrc"

# C19. a CRLF profile: a guard line ending in a carriage return does not load
# (the shell reads the return as part of the file name); the block is appended
mkdir -p "$T/w.crlf"; orig=$'alias ll=ls\r\nsource ~/bin/hiveguard-guard.sh\r\n'
printf '%s' "$orig" > "$T/w.crlf/.zshrc"
run_w crlf /bin/zsh '' 0 --wire-shell
check_file "C19 CRLF profile: original bytes kept, block appended" "$orig$BLOCK" "$HOME/.zshrc"

# C20. a HOME with spaces
run_w "sp ace" /bin/zsh $'y\n' 1
check "C20 HOME with spaces: exit 0" 0 "$RC"
check_file "C20 HOME with spaces: block written" "$BLOCK" "$T/w.sp ace/.zshrc"
run_w "sp ace" /bin/zsh $'y\n' 1
hasnt "C20 HOME with spaces: detected as connected" "$LOUD" "$OUT"

# C21. a later step fails under set -e: the warning is still the last output,
# and the exit code is the failure's
mkdir -p "$T/w.late"; printf 'x' > "$T/w.late/afile"
COMP="$T/w.late/afile/sub" run_w late /bin/zsh '' 0
[ "$RC" -ne 0 ] && ok "C21 the failing step's exit code is kept (rc=$RC)" || bad "C21 exit 0 after a failed step"
has "C21 warning printed" "$LOUD" "$OUT"
has "C21 warning is last" "$BORDER" "$(last_line)"

# C16. hiveguard update: never asks, never writes, warns when not connected
mkdir -p "$T/upd" "$T/stubs.upd"; cp -R "$HG/bin" "$T/upd/bin"; cp "$HG/install.sh" "$T/upd/"
for s in brew jq osv-scanner gh git; do mk_stub "$T/stubs.upd" "$s"; done
run_upd() {  # name input tty [flags…]
  local name="$1" input="$2" tty="$3"; shift 3
  export HOME="$T/w.$name"; mkdir -p "$HOME"
  OUT="$(printf '%s' "$input" | SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin PATH="$T/stubs.upd:$T/sys" \
    HIVEGUARD_COMPROMISED_DOWNLOAD=0 HIVEGUARD_INSTALL_SEARCH_DIRS="$T/empty" \
    HIVEGUARD_INSTALL_ASSUME_TTY="$tty" \
    "$T/upd/bin/hiveguard" update --main --no-agent --no-strict ${1+"$@"} 2>&1)"; RC=$?
}
run_upd upd $'y\n' 1
check "C16 update exit 0" 0 "$RC"
hasnt "C16 update does not ask" "[Y/n]" "$OUT"
[ -e "$HOME/.zshrc" ] && bad "C16 update wrote ~/.zshrc" || ok "C16 update writes nothing"
has "C16 update warns loudly when not connected" "$LOUD" "$OUT"
has "C16 update still says Updated" "Updated." "$OUT"
has "C16 the warning comes after the Updated line" "$LOUD" "${OUT##*Updated.}"
has "C16 update: warning is last" "$BORDER" "$(last_line)"
run_upd upd '' 0 --wire-shell
check_file "C16 update --wire-shell connects" "$BLOCK" "$HOME/.zshrc"
run_upd upd $'y\n' 1
check_file "C16 later update leaves the block alone" "$BLOCK" "$HOME/.zshrc"
hasnt "C16 later update: no warning" "$LOUD" "$OUT"

# ── D. doctor uses the same rules and never writes the profile ──────────────
# A test launchd label and a launchctl stub that always fails, so no real
# agent is read or booted out.
mkdir -p "$T/stubs.doc"
for s in brew jq osv-scanner gh; do mk_stub "$T/stubs.doc" "$s"; done
printf '#!/bin/sh\nexit 1\n' > "$T/stubs.doc/launchctl"; chmod +x "$T/stubs.doc/launchctl"
run_doc() {  # name shell [doctor args…] → OUT, RC; env: ZD
  local name="$1" sh="$2"; shift 2
  export HOME="$T/d.$name"; mkdir -p "$HOME/bin"
  ln -sf "$HG/bin/hiveguard-guard.sh" "$HOME/bin/hiveguard-guard.sh"
  OUT="$(if [ -n "${ZD:-}" ]; then export ZDOTDIR="$ZD"; fi
    SHELL="$sh" HIVEGUARD_UNAME=Darwin HIVEGUARD_TEST_LABEL=com.hiveguard.test.wire \
    HIVEGUARD_COMPROMISED_DOWNLOAD=0 PATH="$T/stubs.doc:/usr/bin:/bin:/usr/sbin:/sbin" \
    "$HG/bin/hiveguard" doctor ${1+"$@"} 2>&1)"; RC=$?
}
guard_sec() { printf '%s\n' "$OUT" | sed -n '/Shell guard (shell profile)/,/compromised packages/p'; }
run_doc none /bin/zsh
G="$(guard_sec)"
has "D1 doctor: not connected is reported" "✖ guard not connected" "$G"
has "D1 doctor: names the file" "add these lines to $HOME/.zshrc" "$G"
has "D1 doctor: gives the guard line" 'source "$HOME/bin/hiveguard-guard.sh"' "$G"
has "D1 doctor: gives the PATH line" 'export PATH="$HOME/bin:$PATH"' "$G"
[ "$RC" -ne 0 ] && ok "D1 doctor exits non-zero" || bad "D1 doctor exit 0 although not connected"
mkdir -p "$T/d.comm"; printf '# source "$HOME/bin/hiveguard-guard.sh"\n' > "$T/d.comm/.zshrc"
run_doc comm /bin/zsh
has "D2 doctor: a commented-out line is not connected" "guard not connected" "$(guard_sec)"
mkdir -p "$T/d.conn"; printf 'source "$HOME/bin/hiveguard-guard.sh"\n' > "$T/d.conn/.zshrc"
run_doc conn /bin/zsh
has "D3 doctor: connected" "connected in $T/d.conn/.zshrc" "$(guard_sec)"
hasnt "D3 doctor: no not-connected line" "not connected" "$(guard_sec)"
mkdir -p "$T/d.zd/zd"; printf 'source "$HOME/bin/hiveguard-guard.sh"\n' > "$T/d.zd/zd/.zshrc"
ZD="$T/d.zd/zd" run_doc zd /bin/zsh
has "D4 doctor: honours ZDOTDIR" "connected in $T/d.zd/zd/.zshrc" "$(guard_sec)"
mkdir -p "$T/d.brc"; printf 'source "$HOME/bin/hiveguard-guard.sh"\n' > "$T/d.brc/.bashrc"
run_doc brc /bin/bash
has "D5 doctor: macOS bash with ~/.bashrc only is not connected" "guard not connected" "$(guard_sec)"
has "D5 doctor: names ~/.bash_profile" "$T/d.brc/.bash_profile" "$(guard_sec)"
mkdir -p "$T/d.gone"; printf 'source /nowhere/hiveguard-guard.sh\n' > "$T/d.gone/.zshrc"
run_doc gone /bin/zsh
has "D6 doctor: a missing file is reported" "does not exist" "$(guard_sec)"
run_doc fix /bin/zsh --fix
[ -e "$HOME/.zshrc" ] && bad "D7 doctor --fix wrote ~/.zshrc" || ok "D7 doctor --fix never writes the profile"
has "D7 doctor --fix still reports it" "guard not connected" "$(guard_sec)"

# ── E. the list of compromised packages is downloaded at the end ─────────────
# A stub curl serves fixture manifests (no network), as CURL_MODE says: ok
# (default), exit:<n>, bad (not the dataset's JSON), hang (sleeps 30 s). The
# real jq is linked in: the download path converts and counts with it.
JQ_REAL="$(command -v jq 2>/dev/null || true)"
if [ -z "$JQ_REAL" ]; then
  ok "E skipped (no jq on this machine)"
else
mkdir -p "$T/stubs.l" "$T/fx"
for s in brew osv-scanner gh git; do mk_stub "$T/stubs.l" "$s"; done
ln -s "$JQ_REAL" "$T/stubs.l/jq"
printf '{"evil-a": null, "evil-b": ["1.0.0"], "evil-c": ["2.0.0"]}\n' > "$T/fx/npm.json"
printf '{"EVILPY": null, "other": []}\n' > "$T/fx/pypi.json"
cat > "$T/stubs.l/curl" <<'EOF'
#!/bin/sh
out=""; url=""; prev=""
for a in "$@"; do
  [ "$prev" = -o ] && out="$a"
  case "$a" in https://*) url="$a" ;; esac
  prev="$a"
done
echo "$url" >> "$CURL_LOG"
case "${CURL_MODE:-ok}" in
  exit:*) echo "curl: (${CURL_MODE#exit:}) simulated" >&2; exit "${CURL_MODE#exit:}" ;;
  bad) printf 'this is not json' > "$out"; printf 200; exit 0 ;;
  hang) printf 'partial' > "$out"; echo "$$" >> "${CURL_PIDS:-/dev/null}"; exec sleep 30 ;;
esac
case "$url" in
  */samples/npm/manifest.json) cp "$FXDIR/npm.json" "$out" ;;
  */samples/pypi/manifest.json) cp "$FXDIR/pypi.json" "$out" ;;
  *) printf 404; exit 0 ;;
esac
printf 200
EOF
chmod +x "$T/stubs.l/curl"
export FXDIR="$T/fx" CURL_LOG="$T/curl.log"
: > "$CURL_LOG"
curl_calls() { wc -l < "$CURL_LOG" | tr -d ' '; }
run_l() {  # name [flags…] → OUT, RC; env: CURL_MODE, LTIMEOUT
  local name="$1"; shift
  export HOME="$T/l.$name"; mkdir -p "$HOME"
  OUT="$(if [ -n "${LTIMEOUT:-}" ]; then export HIVEGUARD_INSTALL_LIST_TIMEOUT="$LTIMEOUT"; fi
    SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin PATH="$T/stubs.l:$T/sys" \
    HIVEGUARD_INSTALL_SEARCH_DIRS="$T/empty" CURL_MODE="${CURL_MODE:-ok}" \
    "$HG/install.sh" --no-agent --no-strict ${1+"$@"} </dev/null 2>&1)"; RC=$?
}
LD() { printf '%s' "$HOME/.hiveguard/compromised/downloaded"; }
LLOUD="the list of compromised packages was NOT downloaded"
LBAR='========================================================================'
set_fetched() {  # <epoch> — both datasets' state says they were downloaded then
  local e
  for e in npm pypi; do
    sed -i.bak "s/^fetched=.*/fetched=$1/" "$(LD)/datadog-$e.state"; rm -f "$(LD)/datadog-$e.state.bak"
  done
}
alive() { kill -0 "$1" 2>/dev/null && echo yes || echo no; }
leftovers() { ls -A "$(LD)" 2>/dev/null | grep -e '^\.' -e '\.json$' || true; }

# E1. download succeeds: list present, one result line, no warning
n0="$(curl_calls)"
run_l ok --wire-shell
check "E1 exit 0" 0 "$RC"
check "E1 two manifests fetched" 2 "$(( $(curl_calls) - n0 ))"
[ -f "$(LD)/datadog-npm.json" ] && [ -f "$(LD)/datadog-pypi.json" ] \
  && ok "E1 both datasets on the list" || bad "E1 the datasets are missing"
has "E1 result line with entries per ecosystem" \
  "list of compromised packages downloaded: npm 3 entries, pypi 2 entries" "$OUT"
hasnt "E1 no list warning" "$LLOUD" "$OUT"
hasnt "E1 the old hint is gone" "(fill it: hiveguard list update)" "$OUT"
hasnt "E1 no wire warning" "$LOUD" "$OUT"

# E2. already fresh (the same 6-hour rule as the daily scan): no download
n0="$(curl_calls)"
run_l ok --wire-shell
check "E2 exit 0" 0 "$RC"
check "E2 nothing fetched again" 0 "$(( $(curl_calls) - n0 ))"
has "E2 says the copy is recent" "list of compromised packages kept: npm 3 entries, pypi 2 entries (downloaded less than 6 hours ago)" "$OUT"
hasnt "E2 no list warning" "$LLOUD" "$OUT"

# E3. no network: exit code unchanged, loud statement, nothing partial left
# (a profile that is already connected: nothing else is printed after it)
mkdir -p "$T/l.off"; printf 'source "$HOME/bin/hiveguard-guard.sh"\n' > "$T/l.off/.zshrc"
CURL_MODE=exit:7 run_l off
check "E3 exit 0" 0 "$RC"
has "E3 loud statement" "$LLOUD" "$OUT"
has "E3 says installs are not checked against the datasets" "NOT checked against the downloaded datasets" "$OUT"
has "E3 gives the reason" "could not be reached (offline?)" "$OUT"
has "E3 gives the command" "hiveguard list update" "$(printf '%s\n' "$OUT" | grep -A20 "$LLOUD")"
check "E3 nothing partial left" "" "$(leftovers)"
has "E3 the list warning comes after Done" "$LLOUD" "${OUT##*Done.}"
has "E3 nothing follows the warning: its closing bar is last" "$LBAR" "$(last_line)"
check "E3 … right after the command line" "==  To download it now:  hiveguard list update" \
  "$(printf '%s\n' "$OUT" | sed '/^[[:space:]]*$/d' | tail -n2 | head -n1)"

# E3b. data that is not the dataset's manifest: the list's own check rejects it
CURL_MODE=bad run_l bad --wire-shell
check "E3b exit 0" 0 "$RC"
has "E3b loud statement" "$LLOUD" "$OUT"
has "E3b the shape check's reason" "not the dataset's manifest" "$OUT"
check "E3b nothing partial left" "" "$(leftovers)"

# E3c. downloading switched off for this run: said, loudly
HIVEGUARD_COMPROMISED_DOWNLOAD=0 run_l swoff --wire-shell
check "E3c exit 0" 0 "$RC"
has "E3c switched off: loud statement" "$LLOUD" "$OUT"
has "E3c switched off: names the setting" "downloading is switched off" "$OUT"

# E4. both problems: list statement first, the not-connected warning last
CURL_MODE=exit:7 run_l both --no-wire-shell
check "E4 exit 0" 0 "$RC"
has "E4 list statement" "$LLOUD" "$OUT"
has "E4 wire warning after the list statement" "$LOUD" "${OUT##*"$LLOUD"}"
has "E4 wire warning is last" "$BORDER" "$(last_line)"

# E5. the skip flag
n0="$(curl_calls)"
run_l skip --wire-shell --no-list-update
check "E5 exit 0" 0 "$RC"
check "E5 nothing fetched" 0 "$(( $(curl_calls) - n0 ))"
has "E5 loud statement" "$LLOUD" "$OUT"
has "E5 names the flag" "--no-list-update" "$OUT"
HOUT="$("$HG/install.sh" --help 2>&1)"
has "E5 --help documents --no-list-update" "--no-list-update" "$HOUT"

# E6. a hanging download is cut off (a 2-second limit through the seam)
t0=$SECONDS
CURL_MODE=hang LTIMEOUT=2 run_l hang --wire-shell
el=$((SECONDS - t0))
check "E6 exit 0" 0 "$RC"
[ "$el" -lt 15 ] && ok "E6 cut off (${el}s)" || bad "E6 took ${el}s"
has "E6 loud statement" "$LLOUD" "$OUT"
has "E6 says it was stopped" "took longer than 2s" "$OUT"
check "E6 no lock and nothing partial left" "" "$(leftovers)"

# E7. hiveguard update downloads once (through the installer), then not again
run_lu() {  # name → OUT, RC
  export HOME="$T/l.$1"; mkdir -p "$HOME"
  OUT="$(SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin PATH="$T/stubs.l:$T/sys" \
    HIVEGUARD_INSTALL_SEARCH_DIRS="$T/empty" CURL_MODE="${CURL_MODE:-ok}" \
    "$T/upd/bin/hiveguard" update --main --no-agent --no-strict --wire-shell </dev/null 2>&1)"; RC=$?
}
n0="$(curl_calls)"
run_lu upd
check "E7 update exit 0" 0 "$RC"
check "E7 update fetched each manifest once" 2 "$(( $(curl_calls) - n0 ))"
has "E7 update shows the result" "list of compromised packages downloaded: npm 3 entries" "$OUT"
n0="$(curl_calls)"
run_lu upd
check "E7 a second update right after fetches nothing" 0 "$(( $(curl_calls) - n0 ))"
CURL_MODE=exit:7 run_lu updfail
check "E7 a failed download keeps the update's exit code" 0 "$RC"
has "E7 update failure: loud statement" "$LLOUD" "$OUT"
has "E7 update failure: after the Updated line" "$LLOUD" "${OUT##*Updated.}"

# E8. a previous good copy, then a failed or cut-off download: the copy's
# bytes stay, the one-line "not updated" path is taken, with its real age
run_l prev --wire-shell
cp "$(LD)/datadog-npm.json" "$T/prev-npm.json"; cp "$(LD)/datadog-pypi.json" "$T/prev-pypi.json"
old=$(( $(date +%s) - 3 * 86400 - 600 ))
set_fetched "$old"
CURL_MODE=exit:7 run_l prev --wire-shell
check "E8 failure with a copy: exit 0" 0 "$RC"
has "E8 failure with a copy: the not-updated line" "list of compromised packages not updated: npm: not updated:" "$OUT"
hasnt "E8 failure with a copy: no NOT-downloaded block" "$LLOUD" "$OUT"
has "E8 the copy's real age, per dataset" "npm 3 entries (downloaded 3 days ago), pypi 2 entries (downloaded 3 days ago) stay in use" "$OUT"
hasnt "E8 never 'today' for a 3-day-old copy" "today" "$(printf '%s\n' "$OUT" | grep 'stay in use' || true)"
cmp -s "$T/prev-npm.json" "$(LD)/datadog-npm.json" && cmp -s "$T/prev-pypi.json" "$(LD)/datadog-pypi.json" \
  && ok "E8 failure: the copy's bytes are unchanged" || bad "E8 failure: the copy changed"
CURL_MODE=hang LTIMEOUT=2 run_l prev --wire-shell
check "E8 cut off with a copy: exit 0" 0 "$RC"
has "E8 cut off with a copy: the not-updated line" "not updated: the download took longer than 2s and was stopped" "$OUT"
cmp -s "$T/prev-npm.json" "$(LD)/datadog-npm.json" && cmp -s "$T/prev-pypi.json" "$(LD)/datadog-pypi.json" \
  && ok "E8 cut off: the copy's bytes are unchanged" || bad "E8 cut off: the copy changed"
check "E8 cut off: nothing partial left" "" "$(ls -A "$(LD)" | grep '^\.' || true)"

# E9. one dataset old, the other just downloaded: each with its own age
run_l mixed --wire-shell
sed -i.bak "s/^fetched=.*/fetched=$old/" "$(LD)/datadog-pypi.state"; rm -f "$(LD)/datadog-pypi.state.bak"
run_l mixed --wire-shell --no-list-update
has "E9 --no-list-update: each dataset's age" "npm 3 entries (downloaded today), pypi 2 entries (downloaded 3 days ago)" "$OUT"

# E10. fail, then succeed in the same HOME: the second run really fetches
CURL_MODE=exit:7 run_l again --wire-shell
n0="$(curl_calls)"
run_l again --wire-shell
check "E10 the second run fetched both manifests" 2 "$(( $(curl_calls) - n0 ))"
has "E10 … and says so" "list of compromised packages downloaded: npm 3 entries, pypi 2 entries" "$OUT"

# E11. only one dataset missing: the block names only that one
run_l half --wire-shell
rm -f "$(LD)/datadog-pypi.json"
CURL_MODE=exit:7 run_l half --wire-shell
has "E11 the block's title names pypi" "$LLOUD (pypi)." "$OUT"
has "E11 the second line names only PyPI" "==  PyPI installs are NOT checked against the downloaded Datadog dataset" "$OUT"
hasnt "E11 it does not claim npm is unchecked" "malicious npm and PyPI" "$OUT"

# E12. no temporary folder: the step is skipped, said, exit code unchanged
mkdir -p "$T/ro"; chmod 555 "$T/ro"
if [ "$IS_ROOT" -eq 1 ]; then
  ok "E12 skipped (root can write a read-only folder)"
else
  TMPDIR="$T/ro" CURL_MODE=ok run_l notmp --wire-shell
  check "E12 exit 0" 0 "$RC"
  has "E12 loud statement" "$LLOUD" "$OUT"
  has "E12 the reason" "no temporary folder could be made" "$OUT"
fi
chmod 755 "$T/ro"

# E13. Ctrl-C (SIGINT) to the installer during the download: it stops the
# download's processes, keeps the previous copy, prints the warnings last,
# exits 130. Job control on: a background job of a script otherwise starts
# with SIGINT ignored, which no trap can undo (Ctrl-C in a terminal is not).
export CURL_PIDS="$T/curl.pids"
run_l int --no-wire-shell
cp "$(LD)/datadog-npm.json" "$T/int-npm.json"
set_fetched 1
: > "$CURL_PIDS"
t0=$SECONDS
set -m
( export SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin PATH="$T/stubs.l:$T/sys" \
    HIVEGUARD_INSTALL_SEARCH_DIRS="$T/empty" CURL_MODE=hang
  exec "$HG/install.sh" --no-agent --no-strict --no-wire-shell ) </dev/null > "$T/int.out" 2>&1 &
IPID=$!
set +m
n=0; while [ ! -s "$CURL_PIDS" ] && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
sleep 0.3
kill -INT "$IPID" 2>/dev/null
IRC=0; wait "$IPID" 2>/dev/null || IRC=$?
el=$((SECONDS - t0))
OUT="$(cat "$T/int.out")"
SPID="$(head -n1 "$CURL_PIDS")"
check "E13 exit 130" 130 "$IRC"
[ "$el" -lt 12 ] && ok "E13 ends within seconds (${el}s)" || bad "E13 took ${el}s"
check "E13 the stub curl (pid $SPID) is gone" no "$(alive "$SPID")"
check "E13 nothing partial left, no lock" "" "$(ls -A "$(LD)" | grep '^\.' || true)"
cmp -s "$T/int-npm.json" "$(LD)/datadog-npm.json" && ok "E13 the previous copy is untouched" || bad "E13 the previous copy changed"
has "E13 says it was stopped" "stopped (interrupted)" "$OUT"
has "E13 the not-connected warning still prints" "$LOUD" "$OUT"
has "E13 … and is last" "$BORDER" "$(last_line)"
hasnt "E13 no Done line" "Done. Try" "$OUT"
check "E13 the closing warning appears exactly once" 1 "$(printf '%s\n' "$OUT" | grep -c -F "$LOUD")"
[ -n "$SPID" ] && kill "$SPID" 2>/dev/null

# E14. a garbled fetched time never changes the exit code
for v in 08 0123456789 123456789012345678901234567890; do
  run_l garb --wire-shell
  set_fetched "$v"
  run_l garb --wire-shell --no-list-update
  check "E14 fetched=$v, --no-list-update: exit 0" 0 "$RC"
  has "E14 fetched=$v: at an unknown time" "npm 3 entries (downloaded at an unknown time)" "$OUT"
  n0="$(curl_calls)"
  run_l garb --wire-shell
  check "E14 fetched=$v: exit 0" 0 "$RC"
  check "E14 fetched=$v: --auto fetches again" 2 "$(( $(curl_calls) - n0 ))"
done
fi

# ── S. the daily-scan step (runs WITHOUT --no-agent) ────────────────────────
# launchctl bootout/bootstrap act on the per-user launchd domain, so a fake
# HOME would not stop a real call from replacing the owner's real agent. A stub
# launchctl that only records its arguments is first on PATH, and the system
# folder holds no launchctl (nor plutil), so no real one can be reached.
mkdir -p "$T/stubs.s"
for s in brew jq osv-scanner gh; do mk_stub "$T/stubs.s" "$s"; done
LCTL_LOG="$T/launchctl.log"
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s"\nexit 0\n' "$LCTL_LOG" > "$T/stubs.s/launchctl"
chmod +x "$T/stubs.s/launchctl"
check "S0 launchctl resolves to the stub" "$T/stubs.s/launchctl" \
  "$(PATH="$T/stubs.s:$T/stubs.upd:$T/sys" command -v launchctl)"
[ ! -e "$T/sys/launchctl" ] && [ ! -e "$T/stubs.upd/launchctl" ] \
  && ok "S0 no real launchctl on the test PATH" || bad "S0 a real launchctl is on the test PATH"
SQ="Scan your projects every day at"
OFFLINE="hiveguard schedule on <folder>"
SFLAGS="--no-strict --no-wire-shell --no-agent-rules --no-list-update"
run_s() {  # name input tty [flags…] → OUT, RC; HOME kept per name; launchctl log reset
  local name="$1" input="$2" tty="$3"; shift 3
  export HOME="$T/s.$name"; mkdir -p "$HOME"; : > "$LCTL_LOG"
  # shellcheck disable=SC2086
  OUT="$(printf '%s' "$input" | SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin PATH="$T/stubs.s:$T/sys" \
    HIVEGUARD_COMPROMISED_DOWNLOAD=0 HIVEGUARD_INSTALL_SEARCH_DIRS="$T/empty" \
    HIVEGUARD_INSTALL_ASSUME_TTY="$tty" "$HG/install.sh" $SFLAGS ${1+"$@"} 2>&1)"; RC=$?
}
run_s_upd() {  # name input tty → OUT, RC (hiveguard update from the copy, stub git)
  local name="$1" input="$2" tty="$3"
  export HOME="$T/s.$name"; mkdir -p "$HOME"; : > "$LCTL_LOG"
  # shellcheck disable=SC2086
  OUT="$(printf '%s' "$input" | SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin PATH="$T/stubs.s:$T/stubs.upd:$T/sys" \
    HIVEGUARD_COMPROMISED_DOWNLOAD=0 HIVEGUARD_INSTALL_SEARCH_DIRS="$T/empty" \
    HIVEGUARD_INSTALL_ASSUME_TTY="$tty" "$T/upd/bin/hiveguard" update --main $SFLAGS 2>&1)"; RC=$?
}
splist() { printf '%s' "$HOME/Library/LaunchAgents/com.hiveguard.osv-daily.plist"; }
lctl() { cat "$LCTL_LOG" 2>/dev/null; }

# S1. already scheduled: untouched, launchctl not called, no question
mkdir -p "$T/s.have/Library/LaunchAgents" "$T/s.have/Projects"
SP_OLD=$'<plist><dict><key>StartCalendarInterval</key>\n  <dict><key>Hour</key><integer>9</integer><key>Minute</key><integer>30</integer></dict>\n</dict></plist>\n'
printf '%s' "$SP_OLD" > "$T/s.have/Library/LaunchAgents/com.hiveguard.osv-daily.plist"
run_s have $'\n' 1
check "S1 exit 0" 0 "$RC"
check_file "S1 the existing plist is byte for byte unchanged" "$SP_OLD" "$(splist)"
check "S1 launchctl not called" "" "$(lctl)"
hasnt "S1 no question" "$SQ" "$OUT"
has "S1 says it is already scheduled, with its time" "already scheduled at 09:30" "$OUT"
has "S1 says how to change it" "hiveguard schedule" "$OUT"
hasnt "S1 no 'name at least one folder' error" "name at least one folder" "$OUT"
hasnt "S1 no kickstart hint" "test now" "$OUT"

# S2. terminal, ~/Projects exists, Enter → ~/Projects scheduled at 10:00
mkdir -p "$T/s.enter/Projects"
run_s enter $'\n' 1
check "S2 exit 0" 0 "$RC"
has "S2 asks" "$SQ 10:00? Folder: ~/Projects" "$OUT"
[ -f "$(splist)" ] && ok "S2 plist written" || bad "S2 no plist"
has "S2 plist scans ~/Projects" "<string>$HOME/Projects</string>" "$(cat "$(splist)" 2>/dev/null)"
has "S2 plist at 10:00" "<key>Hour</key><integer>10</integer><key>Minute</key><integer>0</integer>" "$(cat "$(splist)" 2>/dev/null)"
has "S2 the launchctl stub loaded it" "bootstrap gui/" "$(lctl)"
has "S2 ok line" "daily scan scheduled" "$OUT"
has "S2 kickstart hint after scheduling" "test now:" "$OUT"
[ -e "$HOME/.hiveguard/schedule-declined" ] && bad "S2 decline marker written" || ok "S2 no decline marker"

# S3. terminal, answer n → marker, nothing scheduled
mkdir -p "$T/s.no/Projects"
run_s no $'n\n' 1
check "S3 exit 0" 0 "$RC"
has "S3 asks" "$SQ" "$OUT"
[ -f "$HOME/.hiveguard/schedule-declined" ] && ok "S3 decline marker written" || bad "S3 no decline marker"
[ -e "$(splist)" ] && bad "S3 plist written" || ok "S3 no plist"
check "S3 launchctl not called" "" "$(lctl)"
has "S3 prints the command to turn it on" "$OFFLINE" "$OUT"
hasnt "S3 no kickstart hint" "test now" "$OUT"
run_s no $'NO\n' 1
[ -e "$(splist)" ] && bad "S3 'NO' scheduled" || ok "S3 'NO' (any case) is no"

# S4. update after a no: no question, nothing scheduled, the command printed
run_s_upd no $'\n' 1
check "S4 update exit 0" 0 "$RC"
hasnt "S4 update does not ask after a no" "$SQ" "$OUT"
[ -e "$(splist)" ] && bad "S4 update scheduled" || ok "S4 update: no plist"
check "S4 launchctl not called" "" "$(lctl)"
has "S4 prints the command to turn it on" "$OFFLINE" "$OUT"
has "S4 the installer did run" "Updated." "$OUT"

# S5. a fresh install after a no still asks; yes clears the marker
run_s no $'\n' 1
check "S5 exit 0" 0 "$RC"
has "S5 fresh install asks despite the marker" "$SQ" "$OUT"
[ -f "$(splist)" ] && ok "S5 scheduled" || bad "S5 not scheduled"
[ -e "$HOME/.hiveguard/schedule-declined" ] && bad "S5 marker kept" || ok "S5 marker removed"

# S6. no terminal → nothing scheduled, the command printed
mkdir -p "$T/s.nontty/Projects"
run_s nontty $'\n' 0
check "S6 exit 0" 0 "$RC"
hasnt "S6 no question" "$SQ" "$OUT"
[ -e "$(splist)" ] && bad "S6 plist written" || ok "S6 no plist"
check "S6 launchctl not called" "" "$(lctl)"
has "S6 prints the command to turn it on" "$OFFLINE" "$OUT"
[ -e "$HOME/.hiveguard/schedule-declined" ] && bad "S6 marker written" || ok "S6 no marker"

# S7. a typed folder that does not exist → nothing scheduled, no marker
mkdir -p "$T/s.bad/Projects"
run_s bad $'~/Projects /no/such/folder\n' 1
check "S7 exit 0" 0 "$RC"
has "S7 names the bad folder" "not a folder: /no/such/folder" "$OUT"
[ -e "$(splist)" ] && bad "S7 plist written" || ok "S7 no plist"
check "S7 launchctl not called" "" "$(lctl)"
[ -e "$HOME/.hiveguard/schedule-declined" ] && bad "S7 marker written" || ok "S7 no marker"
has "S7 prints the command to turn it on" "$OFFLINE" "$OUT"

# S8. typed folders (with ~) and --hour/--min
mkdir -p "$T/s.typed/a" "$T/s.typed/b"
run_s typed $'~/a ~/b\n' 1 --hour 9 --min 5
check "S8 exit 0" 0 "$RC"
has "S8 no ~/Projects: asks to type folders" "$SQ 09:05? Type the folders" "$OUT"
SPC="$(cat "$(splist)" 2>/dev/null)"
has "S8 plist scans ~/a" "<string>$HOME/a</string>" "$SPC"
has "S8 plist scans ~/b" "<string>$HOME/b</string>" "$SPC"
has "S8 plist at 09:05" "<key>Hour</key><integer>9</integer><key>Minute</key><integer>5</integer>" "$SPC"

# S9. no suggestion, Enter → skip (a skip is not a no: not remembered)
run_s skip $'\n' 1
check "S9 exit 0" 0 "$RC"
[ -e "$(splist)" ] && bad "S9 plist written" || ok "S9 no plist"
[ -e "$HOME/.hiveguard/schedule-declined" ] && bad "S9 marker written" || ok "S9 no marker"
has "S9 prints the command to turn it on" "$OFFLINE" "$OUT"

# S13. "y" / "YES" with ~/Projects → yes to the suggestion
for a in y YES; do
  mkdir -p "$T/s.y$a/Projects"
  run_s "y$a" "$a"$'\n' 1
  check "S13 '$a' exit 0" 0 "$RC"
  [ -f "$(splist)" ] && ok "S13 '$a' scheduled" || bad "S13 '$a' not scheduled"
  has "S13 '$a' plist scans ~/Projects" "<string>$HOME/Projects</string>" "$(cat "$(splist)" 2>/dev/null)"
  hasnt "S13 '$a' not taken as a folder" "not a folder" "$OUT"
done

# S14. "y" with nothing suggested → not a folder name, nothing scheduled or remembered
run_s ynosug $'y\n' 1
check "S14 exit 0" 0 "$RC"
has "S14 asks for folders instead" "type the folders to scan" "$OUT"
[ -e "$(splist)" ] && bad "S14 plist written" || ok "S14 no plist"
[ -e "$HOME/.hiveguard/schedule-declined" ] && bad "S14 marker written" || ok "S14 no marker"
check "S14 launchctl not called" "" "$(lctl)"

# S15. --hour 08 --min 09 are base 10, not invalid octal
mkdir -p "$T/s.oct/Projects"
run_s oct $'\n' 1 --hour 08 --min 09
check "S15 exit 0" 0 "$RC"
has "S15 asks at 08:09" "$SQ 08:09?" "$OUT"
has "S15 plist at 08:09" "<key>Hour</key><integer>8</integer><key>Minute</key><integer>9</integer>" "$(cat "$(splist)" 2>/dev/null)"
has "S15 scheduled" "daily scan scheduled" "$OUT"
hasnt "S15 no failure line" "could not be scheduled" "$OUT"

# S10. update with nothing scheduled and no earlier no: asks, Enter schedules
mkdir -p "$T/s.upd2/Projects"
run_s_upd upd2 $'\n' 1
check "S10 update exit 0" 0 "$RC"
has "S10 update asks" "$SQ" "$OUT"
[ -f "$(splist)" ] && ok "S10 update scheduled ~/Projects" || bad "S10 update did not schedule"
has "S10 the launchctl stub loaded it" "bootstrap gui/" "$(lctl)"

# S11. end of input → nothing scheduled, nothing remembered
mkdir -p "$T/s.eof/Projects"
run_s eof '' 1
check "S11 exit 0" 0 "$RC"
[ -e "$(splist)" ] && bad "S11 plist written" || ok "S11 no plist"
[ -e "$HOME/.hiveguard/schedule-declined" ] && bad "S11 marker written" || ok "S11 no marker"

# S12. --no-agent: the step is skipped as before
mkdir -p "$T/s.noagent/Projects"
run_s noagent $'\n' 1 --no-agent
hasnt "S12 --no-agent: no question" "$SQ" "$OUT"
[ -e "$(splist)" ] && bad "S12 plist written" || ok "S12 no plist"

# ── K. hiveguard configure (configure mode) ─────────────────────────────────
KLOUD="hiveguard configure has not been run"
nocolor() { printf '%s' "$1" | sed $'s/\033\\[[0-9;]*m//g'; }
# K0. --help: exit 0, prints usage, runs nothing
KOUT="$(HOME="$T/k.help" PATH="$T/sys" "$HG/bin/hiveguard" configure --help 2>&1)"; KRC=$?
check "K0 configure --help exits 0" 0 "$KRC"
has "K0 configure --help prints usage" "hiveguard configure [flags]" "$KOUT"
[ -e "$T/k.help" ] && bad "K0 --help made a HOME folder" || ok "K0 --help writes nothing"
has "K0 configure is in the help text" "hiveguard configure [flags]" "$(PATH="$T/sys" "$HG/bin/hiveguard" help 2>&1)"

run_k() {  # home cmd [flags…] → OUT, RC (no terminal)
  export HOME="$1"; local cmd="$2"; shift 2; mkdir -p "$HOME"
  OUT="$(SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin PATH="$T/stubs.w:$T/sys" HIVEGUARD_COMPROMISED_DOWNLOAD=0 \
    HIVEGUARD_INSTALL_SEARCH_DIRS="$T/empty" $cmd --no-agent --no-strict --no-agent-rules \
    ${1+"$@"} </dev/null 2>&1)"; RC=$?
}
# K1. a git checkout: nothing in ~/bin, the guard line names the checkout's
# file (no ~/bin link to source), no PATH line, the marker is written
run_k "$T/k.git" "$HG/bin/hiveguard configure" --wire-shell
K1OUT="$OUT"
check "K1 configure exit 0" 0 "$RC"
[ -e "$HOME/bin" ] && bad "K1 configure made ~/bin" || ok "K1 no ~/bin at all"
hasnt "K1 no linking step" "Linking hiveguard" "$OUT"
check_file "K1 the block sources the checkout's guard" \
  $'# >>> hiveguard shell guard >>>\nsource "'"$HG"$'/bin/hiveguard-guard.sh"\n# <<< hiveguard shell guard <<<\n' "$HOME/.zshrc"
has "K1 the list step ran" "List of compromised packages" "$OUT"
[ -f "$HOME/.hiveguard/configured" ] && ok "K1 marker written" || bad "K1 no marker"
has "K1 marker has a version" "version=" "$(cat "$HOME/.hiveguard/configured" 2>/dev/null)"
has "K1 marker says git" "method=git" "$(cat "$HOME/.hiveguard/configured" 2>/dev/null)"
ls -A "$HOME/.hiveguard" | grep -q '^\.configured\.' && bad "K1 a temp file was left" || ok "K1 no temp file left"

# K2. an earlier install's ~/bin link exists: the standard lines are used
mkdir -p "$T/k.link/bin"; ln -s "$HG/bin/hiveguard-guard.sh" "$T/k.link/bin/hiveguard-guard.sh"
run_k "$T/k.link" "$HG/bin/hiveguard configure" --wire-shell
check "K2 exit 0" 0 "$RC"
check_file "K2 the standard block (the ~/bin link)" "$BLOCK" "$HOME/.zshrc"
check "K2 ~/bin holds only the existing link" "hiveguard-guard.sh" "$(ls -A "$HOME/bin" | tr '\n' ' ' | sed 's/ $//')"

# K3. not connected without --wire-shell: the warning points at configure
run_k "$T/k.warn" "$HG/bin/hiveguard configure"
check "K3 exit 0" 0 "$RC"
has "K3 warning names configure --wire-shell" "hiveguard configure --wire-shell" "$OUT"
hasnt "K3 warning does not name install.sh" "install.sh --wire-shell" "$OUT"

# K4. a normal install writes the marker too (A2's HOME)
[ -f "$T/home.all/.hiveguard/configured" ] && ok "K4 a normal install writes the marker" \
  || bad "K4 a normal install wrote no marker"
# K5. the marker cannot be written (a folder in its place): still exit 0, one line
mkdir -p "$T/k.fail/.hiveguard/configured"
run_k "$T/k.fail" "$HG/install.sh" --wire-shell
check "K5 exit 0 although the marker could not be written" 0 "$RC"
has "K5 says so" "could not record the setup" "$OUT"
check "K5 the folder is left empty" "" "$(ls -A "$HOME/.hiveguard/configured")"
[ -L "$HOME/bin/hiveguard" ] && ok "K5 a normal install still links" || bad "K5 no link"

# K6. a fake Homebrew install: <prefix>/Cellar/hiveguard/9.9.9/libexec (the
# formula's layout) and <prefix>/opt/hiveguard → the keg. The daily-scan step
# runs on the S stub launchctl; the list step on E's stub curl when jq exists.
KP="$T/kprefix"; KL="$KP/Cellar/hiveguard/9.9.9/libexec"
mkdir -p "$KL" "$KP/opt"
cp -R "$HG/bin" "$HG/share" "$HG/launchd" "$HG/install.sh" "$KL/"
printf 'version=9.9.9\nmethod=brew\n' > "$KL/VERSION"
ln -s ../Cellar/hiveguard/9.9.9 "$KP/opt/hiveguard"
KGUARD="$KP/opt/hiveguard/libexec/bin/hiveguard-guard.sh"
if [ -n "$JQ_REAL" ]; then KPATH="$T/stubs.l:$T/stubs.s:$T/sys"; else KPATH="$T/stubs.s:$T/sys"; fi
run_kb() {  # input [flags…] → OUT, RC; HOME=$T/k.brew; launchctl log reset
  local input="$1"; shift
  export HOME="$T/k.brew"; mkdir -p "$HOME/Projects"; : > "$LCTL_LOG"
  OUT="$(printf '%s' "$input" | SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin PATH="$KPATH" CURL_MODE=ok \
    HIVEGUARD_INSTALL_SEARCH_DIRS="$T/empty" HIVEGUARD_INSTALL_ASSUME_TTY=1 \
    "$KL/bin/hiveguard" configure --no-strict --no-agent-rules ${1+"$@"} 2>&1)"; RC=$?
}
run_kb $'\n' --wire-shell
check "K6 brew configure exit 0" 0 "$RC"
[ -e "$HOME/bin" ] && bad "K6 configure made ~/bin" || ok "K6 no ~/bin at all"
check_file "K6 the block sources the stable opt path" \
  $'# >>> hiveguard shell guard >>>\nsource "'"$KGUARD"$'"\n# <<< hiveguard shell guard <<<\n' "$HOME/.zshrc"
hasnt "K6 never the versioned Cellar path in the profile" "Cellar" "$(cat "$HOME/.zshrc" 2>/dev/null)"
has "K6 asks about the daily scan" "$SQ 10:00? Folder: ~/Projects" "$OUT"
has "K6 the launchctl stub loaded it" "bootstrap gui/" "$(lctl)"
[ -f "$(splist)" ] && ok "K6 daily scan scheduled" || bad "K6 no plist"
if [ -n "$JQ_REAL" ]; then
  [ -f "$HOME/.hiveguard/compromised/downloaded/datadog-npm.json" ] \
    && ok "K6 the list was downloaded (stub curl)" || bad "K6 the list was not downloaded"
else
  has "K6 the list step ran" "List of compromised packages" "$OUT"
fi
has "K6 marker: version from VERSION" "version=9.9.9" "$(cat "$HOME/.hiveguard/configured" 2>/dev/null)"
has "K6 marker: method brew" "method=brew" "$(cat "$HOME/.hiveguard/configured" 2>/dev/null)"
# again: already connected and scheduled → left as they are, no question
run_kb ''
check "K6 second run exit 0" 0 "$RC"
has "K6 second run: guard already connected" "already connected in $HOME/.zshrc" "$OUT"
has "K6 second run: schedule left as it is" "already scheduled at 10:00, left as it is" "$OUT"
check "K6 second run: launchctl not called" "" "$(lctl)"
check "K6 second run: still one block" 1 "$(count_begin "$HOME/.zshrc")"

has "K6 closing line: hiveguard is on PATH under Homebrew" "Done. Try:  hiveguard add npm left-pad" "$OUT"
check "K1 closing line names the checkout's command (no ~/bin link)" 1 \
  "$(nocolor "$K1OUT" | grep -cF "Done. Try:  $HG/bin/hiveguard add npm left-pad --check-only")"

run_kk() {  # keg home [flags…] → OUT, RC (no terminal; no daily scan)
  local keg="$1"; export HOME="$2"; shift 2; mkdir -p "$HOME"
  OUT="$(SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin PATH="$T/stubs.w:$T/sys" HIVEGUARD_COMPROMISED_DOWNLOAD=0 \
    HIVEGUARD_INSTALL_SEARCH_DIRS="$T/empty" "$keg/bin/hiveguard" configure --no-agent --no-strict \
    --no-agent-rules ${1+"$@"} </dev/null 2>&1)"; RC=$?
}
mkkeg() {  # libexec folder: a copy of the toolkit marked as a Homebrew install
  mkdir -p "$1"; cp -R "$HG/bin" "$HG/share" "$HG/launchd" "$HG/install.sh" "$1/"
  printf 'version=1.0.0\nmethod=brew\n' > "$1/VERSION"
}
# K9. a Cellar keg with no opt link: the versioned path is never written
KP2="$T/kprefix2"; mkkeg "$KP2/Cellar/hiveguard/1.0.0/libexec"
run_kk "$KP2/Cellar/hiveguard/1.0.0/libexec" "$T/k.noopt" --wire-shell
check "K9 exit 0" 0 "$RC"
[ -e "$HOME/.zshrc" ] && bad "K9 the profile was written ($(cat "$HOME/.zshrc"))" || ok "K9 nothing written"
has "K9 says why" "does not exist, and the versioned one in" "$OUT"
has "K9 the line to add uses the opt path" "source \"$KP2/opt/hiveguard/libexec/bin/hiveguard-guard.sh\"" "$OUT"
hasnt "K9 no 'let hiveguard add them'" "hiveguard configure --wire-shell" "$OUT"
hasnt "K9 no Cellar path offered" "source \"$KP2/Cellar" "$OUT"
# K10. a Homebrew folder outside Cellar/opt: the line uses $(brew --prefix)
mkkeg "$T/kodd/libexec"
run_kk "$T/kodd/libexec" "$T/k.odd" --wire-shell
check "K10 exit 0" 0 "$RC"
[ -e "$HOME/.zshrc" ] && bad "K10 the profile was written" || ok "K10 nothing written"
has "K10 the line to add uses brew --prefix" 'source "$(brew --prefix)/opt/hiveguard/libexec/bin/hiveguard-guard.sh"' "$OUT"
has "K10 says why" "its stable path is unknown" "$OUT"
# K11. Homebrew, the profile sources a git install's ~/bin link: connected,
# with doctor's note to replace the line
mkdir -p "$T/k.oldbin/bin"; ln -s "$HG/bin/hiveguard-guard.sh" "$T/k.oldbin/bin/hiveguard-guard.sh"
printf 'source "$HOME/bin/hiveguard-guard.sh"\n' > "$T/k.oldbin/.zshrc"
run_kk "$KL" "$T/k.oldbin"
check "K11 exit 0" 0 "$RC"
has "K11 says connected through the old ~/bin path" "through the old ~/bin path" "$OUT"
has "K11 gives the replacement line" "replace that line with:  source \"$KGUARD\"" "$OUT"
check_file "K11 the profile is unchanged" $'source "$HOME/bin/hiveguard-guard.sh"\n' "$HOME/.zshrc"

# K7. doctor on the fake Homebrew install: no marker → ! line + remedy;
# marker → no line. A git checkout never shows it.
kdoc() {  # home [hiveguard] [doctor args…] → OUT, RC
  export HOME="$1"; local hv="${2:-$KL/bin/hiveguard}"; shift; [ $# -gt 0 ] && shift; mkdir -p "$HOME"
  OUT="$(SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin HIVEGUARD_TEST_LABEL=com.hiveguard.test.wire \
    HIVEGUARD_COMPROMISED_DOWNLOAD=0 PATH="$T/stubs.doc:/usr/bin:/bin:/usr/sbin:/sbin" \
    "$hv" doctor ${1+"$@"} 2>&1)"; RC=$?
}
kdoc "$T/k.doc1"
has "K7 brew, no marker: the ! line" "! $KLOUD — the list of compromised packages, the shell guard, AI agents' rules and the daily scan are not set up" "$(nocolor "$OUT")"
has "K7 brew, no marker: the remedy" "→ hiveguard configure" "$(nocolor "$OUT")"
has "K7 brew: the guard remedy names configure --wire-shell" "hiveguard configure --wire-shell" "$OUT"
kdoc "$T/k.doc1" "$KL/bin/hiveguard" --quiet
case "$OUT" in warn|fail) ok "K7 doctor --quiet is not ok ($OUT)" ;; *) bad "K7 doctor --quiet says [$OUT]" ;; esac
mkdir -p "$T/k.doc2/.hiveguard"; printf 'date=x\nversion=9.9.9\nmethod=brew\n' > "$T/k.doc2/.hiveguard/configured"
kdoc "$T/k.doc2"
hasnt "K7 brew, marker: no line" "$KLOUD" "$OUT"
kdoc "$T/k.doc3" "$HG/bin/hiveguard"
hasnt "K7 git, no marker: no line" "$KLOUD" "$OUT"

# K8. the formula ships install.sh and its notes start with configure
FRB="$(cat "$HG/packaging/hiveguard.rb")"
has "K8 formula installs install.sh" '"launchd", "install.sh"' "$FRB"
check "K8 caveats start with the configure step" "One step left — run:|hiveguard configure" \
  "$(printf '%s\n' "$FRB" | sed -n '/<<~EOS/{n;p;n;p;}' | sed 's/^ *//' | tr '\n' '|' | sed 's/|$//')"
has "K8 url placeholder untouched" 'url "__URL__"' "$FRB"
has "K8 sha256 placeholder untouched" 'sha256 "__SHA256__"' "$FRB"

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
