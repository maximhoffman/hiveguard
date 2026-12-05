#!/usr/bin/env bash
# install.test.sh — fresh-install behaviour, in full isolation:
#   A. install.sh's prerequisites check: a missing REQUIRED tool stops the
#      installer before anything is linked (non-zero exit, "re-run" message);
#      a missing OPTIONAL tool is one plain line and the install goes on.
#   C. connecting the shell guard to the shell profile: the prompt, the flags,
#      the marked block, already-connected profiles, zsh/ZDOTDIR/bash/other
#      shells, and `hiveguard update` (from a copy, with a stub git).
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
unset HIVEGUARD_COMPROMISED HIVEGUARD_TOOL_PATH HIVEGUARD_INSTALL_SEARCH_DIRS \
  HIVEGUARD_INSTALL_ASSUME_TTY HIVEGUARD_INSTALL_FROM_UPDATE ZDOTDIR
# The shell step picks the profile by the login shell; the A tests use zsh.
export SHELL=/bin/zsh

T="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$T"' EXIT

# system utilities only (macOS 15 ships /usr/bin/jq, so /usr/bin itself must
# NOT be on PATH, or "jq missing" could never be simulated)
mkdir -p "$T/sys"
for u in bash sh env dirname mkdir ln mv rm readlink grep sed id cat cp basename head tail awk git; do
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
run_w() {  # name shell input tty [flags…] → OUT, RC; env: EXTRA_PATH, ZD
  local name="$1" sh="$2" input="$3" tty="$4"; shift 4
  export HOME="$T/w.$name"; mkdir -p "$HOME"
  OUT="$(if [ -n "${ZD:-}" ]; then export ZDOTDIR="$ZD"; fi
    printf '%s' "$input" | SHELL="$sh" \
    PATH="${EXTRA_PATH:+$EXTRA_PATH:}$T/stubs.w:$T/sys" HIVEGUARD_COMPROMISED_DOWNLOAD=0 \
    HIVEGUARD_INSTALL_SEARCH_DIRS="$T/empty" HIVEGUARD_INSTALL_ASSUME_TTY="$tty" \
    "$HG/install.sh" --no-agent --no-strict ${1+"$@"} 2>&1)"; RC=$?
}
check_file() {  # label expected file: exact bytes, trailing newlines included
  local c; c="$(cat "$3" 2>/dev/null; printf x)"; check "$1" "$2x" "$c"
}
count_begin() { grep -c '^# >>> hiveguard shell guard >>>$' "$1" 2>/dev/null || true; }
last_line() { printf '%s\n' "$OUT" | sed '/^[[:space:]]*$/d' | tail -n1; }
BLOCK=$'# >>> hiveguard shell guard >>>\nexport PATH="$HOME/bin:$PATH"\nsource "$HOME/bin/hiveguard-guard.sh"\n# <<< hiveguard shell guard <<<\n'
BLOCK_NOPATH=$'# >>> hiveguard shell guard >>>\nsource "$HOME/bin/hiveguard-guard.sh"\n# <<< hiveguard shell guard <<<\n'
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
mkdir -p "$T/w.ro"; orig=$'alias ll=ls\n'; printf '%s' "$orig" > "$T/w.ro/.zshrc"
chmod 444 "$T/w.ro/.zshrc"
run_w ro /bin/zsh '' 0 --wire-shell
check "C11 exit 0" 0 "$RC"
check_file "C11 unwritable profile unchanged" "$orig" "$HOME/.zshrc"
has "C11 says it could not be written" "could not be written" "$OUT"
has "C11 loud warning" "$LOUD" "$OUT"
has "C11 warning is last" "$BORDER" "$(last_line)"
chmod 644 "$T/w.ro/.zshrc"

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
check_file "C13 bash with only ~/.profile: block there" $'export A=1\n'"$BLOCK" "$HOME/.profile"
[ -e "$HOME/.bash_profile" ] && bad "C13 ~/.bash_profile created next to ~/.profile" \
  || ok "C13 no ~/.bash_profile created (it would hide ~/.profile)"
mkdir -p "$T/w.brc"; orig=$'source "$HOME/bin/hiveguard-guard.sh"\n'; printf '%s' "$orig" > "$T/w.brc/.bashrc"
run_w brc /bin/bash $'y\n' 1
check_file "C13 bash connected via ~/.bashrc: left unchanged" "$orig" "$HOME/.bashrc"
[ -e "$HOME/.bash_profile" ] && bad "C13 ~/.bash_profile written although connected" \
  || ok "C13 nothing written when ~/.bashrc already sources the guard"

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

# C15. ~/bin already on PATH: the block has only the guard line
EXTRA_PATH="$T/w.onpath/bin" run_w onpath /bin/zsh '' 0 --wire-shell
check_file "C15 no PATH line when ~/bin is on PATH" "$BLOCK_NOPATH" "$HOME/.zshrc"

# C16. hiveguard update: never asks, never writes, warns when not connected
mkdir -p "$T/upd" "$T/stubs.upd"; cp -R "$HG/bin" "$T/upd/bin"; cp "$HG/install.sh" "$T/upd/"
for s in brew jq osv-scanner gh git; do mk_stub "$T/stubs.upd" "$s"; done
run_upd() {  # name input tty [flags…]
  local name="$1" input="$2" tty="$3"; shift 3
  export HOME="$T/w.$name"; mkdir -p "$HOME"
  OUT="$(printf '%s' "$input" | SHELL=/bin/zsh PATH="$T/stubs.upd:$T/sys" \
    HIVEGUARD_COMPROMISED_DOWNLOAD=0 HIVEGUARD_INSTALL_SEARCH_DIRS="$T/empty" \
    HIVEGUARD_INSTALL_ASSUME_TTY="$tty" \
    "$T/upd/bin/hiveguard" update --no-agent --no-strict ${1+"$@"} 2>&1)"; RC=$?
}
run_upd upd $'y\n' 1
check "C16 update exit 0" 0 "$RC"
hasnt "C16 update does not ask" "[Y/n]" "$OUT"
[ -e "$HOME/.zshrc" ] && bad "C16 update wrote ~/.zshrc" || ok "C16 update writes nothing"
has "C16 update warns loudly when not connected" "$LOUD" "$OUT"
run_upd upd '' 0 --wire-shell
check_file "C16 update --wire-shell connects" "$BLOCK" "$HOME/.zshrc"
run_upd upd $'y\n' 1
check_file "C16 later update leaves the block alone" "$BLOCK" "$HOME/.zshrc"
hasnt "C16 later update: no warning" "$LOUD" "$OUT"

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
