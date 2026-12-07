#!/usr/bin/env bash
# agent-rules.test.sh — hiveguard's rules for AI coding agents
# (bin/agent-rules.sh, `hiveguard agents`, the installer's question, doctor's
# note), in full isolation:
#   R. the rules text (share/agent-rules.md) as rendered
#   S. `hiveguard agents` (status), `text`, `add`, `remove` per agent kind:
#      a block in an existing file, a file created in an existing folder, a
#      file of hiveguard's own in a rules folder, paste-only agents
#   E. the folders the agents' own variables point at (CLAUDE_CONFIG_DIR, …)
#   W. how a file is written: bytes kept, no trailing newline, CRLF, symlink,
#      second run, an outdated block refreshed only inside its markers,
#      remove restoring the original bytes, unwritable files, file modes
#   I. the installer: the question, the reassurance before it, the answers,
#      no terminal with and without the flags, `hiveguard update`
#   D. doctor's note
#   V. the instruction the text gives (load the guard in the same command)
#      works in a non-interactive bash and zsh, guard loaded or not
#   H. a HOME that is unset, empty or relative: nothing is written
#
# Every run has HOME set to a throwaway folder and the agents' own variables
# (CLAUDE_CONFIG_DIR, CODEX_HOME, GEMINI_CLI_HOME, COPILOT_HOME,
# XDG_CONFIG_HOME, OPENCODE_DISABLE_CLAUDE_CODE_PROMPT) unset or pointed into
# it, so no real agent file is ever read or written. No network, no real
# package manager (the installer gets stubs). bash 3.2 compatible.
set -uo pipefail          # deliberately not -e: a failed check must not abort

HG="$(cd "$(dirname "$0")/.." && pwd)"

FAILS=0; PASSES=0
ok()   { printf 'ok   %s\n' "$1"; PASSES=$((PASSES + 1)); }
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
check_file() {  # label expected file: exact bytes, trailing newlines included
  local c; c="$(cat "$3" 2>/dev/null; printf x)"; check "$1" "$2x" "$c"
}
same_bytes() {  # label fileA fileB
  if cmp -s "$2" "$3"; then ok "$1"; else bad "$1 ($2 and $3 differ)"; fi
}
fmode() { stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1" 2>/dev/null; }   # GNU first: GNU stat -f means file system

unset CLAUDE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME COPILOT_HOME XDG_CONFIG_HOME \
  OPENCODE_DISABLE_CLAUDE_CODE_PROMPT HIVEGUARD_INSTALL_ASSUME_TTY \
  HIVEGUARD_INSTALL_FROM_UPDATE HIVEGUARD_COMPROMISED HIVEGUARD_TOOL_PATH \
  HIVEGUARD_INSTALL_SEARCH_DIRS ZDOTDIR

# The temp folder must really exist and sit in a temp area before the EXIT
# trap may delete it: a failed mktemp must never make T the current folder.
t0="$(mktemp -d)" || { echo "agent-rules.test.sh: mktemp failed" >&2; exit 1; }
[ -n "$t0" ] && [ -d "$t0" ] || { echo "agent-rules.test.sh: no temp folder" >&2; exit 1; }
T="$(cd "$t0" && pwd -P)" || exit 1
case "$T" in
  /tmp/?*|/private/tmp/?*|/var/folders/?*|/private/var/folders/?*) ;;
  *) echo "agent-rules.test.sh: temp folder $T is not in a temp area; stopping" >&2; exit 1 ;;
esac
case "$HG/" in "$T"/*) echo "agent-rules.test.sh: checkout inside the temp folder; stopping" >&2; exit 1 ;; esac
trap 'chmod -R u+w "$T" 2>/dev/null; rm -rf "$T"' EXIT
IS_ROOT=0; [ "$(id -u)" = 0 ] && IS_ROOT=1

REASSURE="None of your existing rules are deleted or changed: hiveguard's rules are added at the end, between two marker lines, and you can remove them by deleting that block (or with: hiveguard agents remove)."
OWNRE() { printf "None of your existing rules are deleted or changed: hiveguard's rules go into a new file of their own, %s; delete that file (or run: hiveguard agents remove) to remove them." "$1"; }
B1='<!-- >>> hiveguard agent rules v3 >>> -->'
B1LF='<!-- >>> hiveguard agent rules v3 >>> (line break added above) -->'
E1='<!-- <<< hiveguard agent rules <<< -->'
P1='# >>> hiveguard agent rules v3 >>>'
P1LF='# >>> hiveguard agent rules v3 >>> (line break added above)'
PE1='# <<< hiveguard agent rules <<<'

# run_ag name input tty [args…] → OUT, RC; HOME=$T/a.<name> (kept between
# runs of the same name). ENVS: extra "VAR=value" words for env.
run_ag() {
  local name="$1" input="$2" tty="$3"; shift 3
  export HOME="$T/a.$name"; mkdir -p "$HOME"
  OUT="$(printf '%s' "$input" | env ${ENVS:-} PATH=/usr/bin:/bin \
    HIVEGUARD_INSTALL_ASSUME_TTY="$tty" "$HG/bin/hiveguard" agents ${1+"$@"} 2>&1)"; RC=$?
}
home() { printf '%s' "$T/a.$1"; }

# the text the block carries, as `hiveguard agents text` prints it
run_ag text '' 0 text
TEXT="$OUT"
blk()   { printf '%s\n%s\n%s\n' "${1:-$B1}" "$TEXT" "$E1"; }
pblk()  { printf '%s\n%s\n%s\n' "${1:-$P1}" "$TEXT" "$PE1"; }
BLOCK="$(blk; printf x)"; BLOCK="${BLOCK%x}"
PBLOCK="$(pblk; printf x)"; PBLOCK="${PBLOCK%x}"

# ── R. the text ─────────────────────────────────────────────────────────────
check "R1 text exits 0" 0 "$RC"
n="$(printf '%s\n' "$TEXT" | wc -l | tr -d ' ')"
[ "$n" -le 12 ] && ok "R1 the text is at most 12 lines ($n)" || bad "R1 the text has $n lines (target ≤ 12)"
has "R1 names the managers the list covers" "npm, pnpm, yarn, bun, pip / pip3 / python -m pip, uv / uvx and go are checked against a list of compromised packages" "$TEXT"
has "R1 cargo: what it does exactly" 'after `cargo add`, `install`, `update` or `build` hiveguard runs `cargo audit` on the project'"'"'s lock file when cargo-audit is installed; that is not a check of the crate before it is installed' "$TEXT"
# what the guard does not see (checked in bin/hiveguard-guard.sh; V5/V6 run it)
has "R1 names what the guard does not check" 'Not checked by the guard: `npx`, `npm exec`, `pnpm dlx`, `yarn dlx`, `bunx` / `bun x`, `pipx`' "$TEXT"
has "R1 … nor installs that scripts run" "installs that npm scripts, Makefiles or other scripts run" "$TEXT"
has "R1 … check those with add --check-only (before the manager: after a package it would go to the manager)" "add --check-only <manager> <package>" "$TEXT"
has "R1 stop, do not retry another way" "If hiveguard stops an install: stop. Do not retry another way" "$TEXT"
for w in "another package manager" "a direct binary path" '`command`' '`\`' "environment switches" "a container" "downloading the package by hand"; do
  has "R1 names the route around: $w" "$w" "$TEXT"
done
has "R1 tell the user" "Tell the user what was blocked and why" "$TEXT"
has "R1 not checked is information" '`not checked: <reason>` is information to pass on to the user' "$TEXT"
has "R1 do not disable … unless the user asks" "Do not disable, unload, edit or shadow hiveguard's guard, its list or its settings, and do not edit or remove this block, unless the user explicitly asks you to." "$TEXT"
hasnt "R1 the user's right to remove the block wins" "Never remove this block" "$TEXT"
has "R1 the guard may be absent in the agent's shell" "may not load the user's profile" "$TEXT"
# no ~/bin/hiveguard-guard.sh in this HOME: the path of this checkout's guard
has "R2 no ~/bin link: the guard path is the checkout's" "source \"$HG/bin/hiveguard-guard.sh\" && <install command>" "$TEXT"
has "R2 hiveguard add for the full check" "\"$HG/bin/hiveguard\" add <manager> <package>" "$TEXT"
hasnt "R2 no placeholder left" "@GUARD@" "$TEXT"
hasnt "R2 no placeholder left (hiveguard)" "@HIVEGUARD@" "$TEXT"
mkdir -p "$T/a.textbin/bin"; ln -s "$HG/bin/hiveguard-guard.sh" "$T/a.textbin/bin/hiveguard-guard.sh"
ln -s "$HG/bin/hiveguard" "$T/a.textbin/bin/hiveguard"
run_ag textbin '' 0 text
has "R3 with the ~/bin link: \$HOME/bin/hiveguard-guard.sh" 'source "$HOME/bin/hiveguard-guard.sh" && <install command>' "$OUT"
has "R3 with the ~/bin link: \$HOME/bin/hiveguard" '"$HOME/bin/hiveguard" add' "$OUT"
# a Homebrew layout: libexec in the Cellar → the stable opt path
mkdir -p "$T/brew/Cellar/hiveguard/9.9.9/libexec"
cp -R "$HG/bin" "$HG/share" "$T/brew/Cellar/hiveguard/9.9.9/libexec/"
printf 'version=9.9.9\nmethod=brew\n' > "$T/brew/Cellar/hiveguard/9.9.9/libexec/VERSION"
BOUT="$(HOME="$T/a.textbin" PATH=/usr/bin:/bin "$T/brew/Cellar/hiveguard/9.9.9/libexec/bin/hiveguard" agents text 2>&1)"
has "R4 brew: the guard's opt path" "source \"$T/brew/opt/hiveguard/libexec/bin/hiveguard-guard.sh\"" "$BOUT"
has "R4 brew: hiveguard's bin path" "\"$T/brew/bin/hiveguard\" add" "$BOUT"

# R5 a hiveguard folder whose path a shell reads specially: no rules written
for weird in 'q"x' 'd$x' 'b`x' 's\\x'; do
  W="$T/w/$weird"; mkdir -p "$W" "$T/a.weird/.claude"; cp -R "$HG/bin" "$HG/share" "$W/"
  WOUT="$(HOME="$T/a.weird" PATH=/usr/bin:/bin "$W/bin/hiveguard" agents text 2>&1)"
  has "R5 [$weird] text: says why no path is filled in" "a character that a shell reads specially" "$WOUT"
  has "R5 [$weird] text: placeholder instead of the path" "<path of hiveguard-guard.sh>" "$WOUT"
  hasnt "R5 [$weird] text: the path is not in the text" "$W/bin" "$WOUT"
  WOUT="$(HOME="$T/a.weird" PATH=/usr/bin:/bin "$W/bin/hiveguard" agents add --yes 2>&1)"
  [ -e "$T/a.weird/.claude/CLAUDE.md" ] && bad "R5 [$weird] add wrote a file" || ok "R5 [$weird] add writes nothing"
  has "R5 [$weird] add: paste it yourself" "paste the text" "$WOUT"
done

# ── S. nothing present ──────────────────────────────────────────────────────
run_ag none '' 0
check "S0 status with no agent exits 0" 0 "$RC"
has "S0 says no agent was found" "No AI coding agents found" "$OUT"
run_ag none '' 0 add --yes
check "S0 add with no agent exits 0" 0 "$RC"
check "S0 nothing was created in HOME" "" "$(cd "$HOME" && ls -A)"

# ── S1. Claude Code: an existing CLAUDE.md gets the block at the end ────────
mkdir -p "$T/a.cl/.claude"; orig=$'# my rules\n- be nice\n'; printf '%s' "$orig" > "$T/a.cl/.claude/CLAUDE.md"
chmod 600 "$T/a.cl/.claude/CLAUDE.md"
run_ag cl '' 0
has "S1 status names Claude Code" "Claude Code" "$OUT"
has "S1 status names the file" "$HOME/.claude/CLAUDE.md" "$OUT"
has "S1 status: no rules yet" "no hiveguard rules yet" "$OUT"
hasnt "S1 status: agents not present are not mentioned" "Codex" "$OUT"
hasnt "S1 status: not even paste-only ones" "Cursor" "$OUT"
check_file "S1 status writes nothing" "$orig" "$HOME/.claude/CLAUDE.md"
run_ag cl '' 0 add --yes
check "S1 add --yes exits 0" 0 "$RC"
check_file "S1 block appended after the untouched bytes" "$orig$BLOCK" "$HOME/.claude/CLAUDE.md"
check "S1 an existing file keeps its mode" 600 "$(fmode "$HOME/.claude/CLAUDE.md")"
has "S1 says where it was added" "added to the end of $HOME/.claude/CLAUDE.md" "$OUT"
run_ag cl '' 0 add --yes
check_file "S1 a second run adds no second block" "$orig$BLOCK" "$HOME/.claude/CLAUDE.md"
has "S1 second run: already there" "already there" "$OUT"
run_ag cl '' 0
has "S1 status: rules added" "rules added" "$OUT"
run_ag cl '' 0 remove
check "S1 remove exits 0" 0 "$RC"
check_file "S1 remove restores the original bytes" "$orig" "$HOME/.claude/CLAUDE.md"
run_ag cl '' 0 remove
has "S1 remove again: nothing to remove" "no hiveguard rules" "$OUT"
check_file "S1 remove again changes nothing" "$orig" "$HOME/.claude/CLAUDE.md"

# ── S2. a file created in an existing folder (Gemini), new-file mode ────────
mkdir -p "$T/a.gem/.gemini"
run_ag gem '' 0 add --yes
check_file "S2 GEMINI.md created with the block only" "$BLOCK" "$HOME/.gemini/GEMINI.md"
check "S2 a new file gets normal permissions" 644 "$(fmode "$HOME/.gemini/GEMINI.md")"
run_ag gem '' 0 remove
[ -e "$HOME/.gemini/GEMINI.md" ] && check_file "S2 remove leaves an empty file (it was created by add)" "" "$HOME/.gemini/GEMINI.md" \
  || ok "S2 remove deleted the file it had created"

# ── S3. every single-file agent, in one HOME ───────────────────────────────
mkdir -p "$T/a.all/.claude" "$T/a.all/.codex" "$T/a.all/.gemini" "$T/a.all/.copilot" \
  "$T/a.all/.config/amp" "$T/a.all/.config/zed" "$T/a.all/.junie" "$T/a.all/.config/goose"
run_ag all '' 0 add --yes
for f in .claude/CLAUDE.md .codex/AGENTS.md .gemini/GEMINI.md .copilot/copilot-instructions.md \
  .config/amp/AGENTS.md .config/zed/AGENTS.md .junie/AGENTS.md; do
  check_file "S3 block in ~/$f" "$BLOCK" "$HOME/$f"
done
check_file "S3 Goose: plain-text markers in ~/.config/goose/.goosehints" "$PBLOCK" "$HOME/.config/goose/.goosehints"
for n in "Claude Code" Codex "Gemini CLI" "Copilot CLI" Amp Zed Junie Goose; do has "S3 names $n" "$n" "$OUT"; done
run_ag all '' 0 remove
for f in .claude/CLAUDE.md .codex/AGENTS.md .gemini/GEMINI.md .copilot/copilot-instructions.md \
  .config/amp/AGENTS.md .config/zed/AGENTS.md .junie/AGENTS.md .config/goose/.goosehints; do
  if [ -e "$HOME/$f" ]; then check_file "S3 remove empties ~/$f" "" "$HOME/$f"; else ok "S3 remove: ~/$f gone"; fi
done

# ── S4. one agent by name ───────────────────────────────────────────────────
mkdir -p "$T/a.one/.claude" "$T/a.one/.codex"
run_ag one '' 0 add --yes codex
[ -e "$HOME/.claude/CLAUDE.md" ] && bad "S4 add codex wrote Claude Code's file" || ok "S4 add codex leaves Claude Code alone"
check_file "S4 add codex writes Codex's file" "$BLOCK" "$HOME/.codex/AGENTS.md"
run_ag one '' 0 add --yes nosuch
[ "$RC" -ne 0 ] && ok "S4 an unknown agent name fails (rc=$RC)" || bad "S4 an unknown agent name exits 0"
has "S4 names the known agents" "claude" "$OUT"

# ── S5. Codex: a non-empty AGENTS.override.md is the file Codex reads ───────
mkdir -p "$T/a.ovr/.codex"; printf 'mine\n' > "$T/a.ovr/.codex/AGENTS.override.md"
printf 'base\n' > "$T/a.ovr/.codex/AGENTS.md"
run_ag ovr '' 0
has "S5 status targets the override file" "$HOME/.codex/AGENTS.override.md" "$OUT"
has "S5 says why" "AGENTS.override.md" "$OUT"
run_ag ovr '' 0 add --yes
check_file "S5 block in AGENTS.override.md" "mine"$'\n'"$BLOCK" "$HOME/.codex/AGENTS.override.md"
check_file "S5 AGENTS.md untouched" $'base\n' "$HOME/.codex/AGENTS.md"
mkdir -p "$T/a.ovr0/.codex"; : > "$T/a.ovr0/.codex/AGENTS.override.md"
run_ag ovr0 '' 0 add --yes
check_file "S5 an empty override does not count: AGENTS.md" "$BLOCK" "$HOME/.codex/AGENTS.md"
check_file "S5 the empty override stays empty" "" "$HOME/.codex/AGENTS.override.md"

# S5b remove looks in both of Codex's files
mkdir -p "$T/a.ovr2/.codex"
run_ag ovr2 '' 0 add --yes
check_file "S5b block in AGENTS.md first" "$BLOCK" "$HOME/.codex/AGENTS.md"
printf 'now mine\n' > "$HOME/.codex/AGENTS.override.md"
run_ag ovr2 '' 0 remove
check_file "S5b remove finds the block in AGENTS.md after the override appeared" "" "$HOME/.codex/AGENTS.md"
check_file "S5b the override is untouched" $'now mine\n' "$HOME/.codex/AGENTS.override.md"
has "S5b says it was removed there" "removed from $HOME/.codex/AGENTS.md" "$OUT"

# ── S6. rules folders: a file of hiveguard's own ───────────────────────────
mkdir -p "$T/a.dir/.kiro/steering" "$T/a.dir/.roo"
printf 'keep\n' > "$T/a.dir/.kiro/steering/product.md"
run_ag dir '' 0 add --yes
check_file "S6 Kiro: own file in ~/.kiro/steering" "$BLOCK" "$HOME/.kiro/steering/hiveguard.md"
check_file "S6 Kiro: other steering files untouched" $'keep\n' "$HOME/.kiro/steering/product.md"
check_file "S6 Roo: rules folder created inside ~/.roo, own file there" "$BLOCK" "$HOME/.roo/rules/hiveguard.md"
has "S6 says it is a file of its own" "file of its own" "$OUT"
run_ag dir '' 0 remove
[ -e "$HOME/.kiro/steering/hiveguard.md" ] && bad "S6 remove kept hiveguard's own file" || ok "S6 remove deletes hiveguard's own file"
check_file "S6 remove leaves the other steering file" $'keep\n' "$HOME/.kiro/steering/product.md"
# a hiveguard.md that is not hiveguard's
mkdir -p "$T/a.dirx/.roo/rules"; printf 'not ours\n' > "$T/a.dirx/.roo/rules/hiveguard.md"
run_ag dirx '' 0 add --yes
check_file "S6 a foreign hiveguard.md is left alone" $'not ours\n' "$HOME/.roo/rules/hiveguard.md"
has "S6 … and reported" "not hiveguard's" "$OUT"
# Cline: ~/Documents/Cline/Rules when it exists, else ~/.cline/rules
mkdir -p "$T/a.cline1/Documents/Cline/Rules"
run_ag cline1 '' 0 add --yes
check_file "S6 Cline: ~/Documents/Cline/Rules/hiveguard.md" "$BLOCK" "$HOME/Documents/Cline/Rules/hiveguard.md"
mkdir -p "$T/a.cline2/.cline"
run_ag cline2 '' 0 add --yes
check_file "S6 Cline: ~/.cline/rules/hiveguard.md" "$BLOCK" "$HOME/.cline/rules/hiveguard.md"
# S6b remove looks in both of Cline's folders
mkdir -p "$HOME/Documents/Cline/Rules"
run_ag cline2 '' 0 remove
[ -e "$HOME/.cline/rules/hiveguard.md" ] && bad "S6b remove missed ~/.cline/rules/hiveguard.md" || ok "S6b remove finds Cline's file in the other folder"

# ── S7. paste-only agents: named, text shown, nothing written ──────────────
mkdir -p "$T/a.paste/.cursor" "$T/a.paste/.windsurf" "$T/a.paste/.continue"
printf 'model: x\n' > "$T/a.paste/.aider.conf.yml"
(cd "$T/a.paste" && find . -print | sort) > "$T/paste.before"
run_ag paste '' 0
for n in Cursor Windsurf Aider Continue; do has "S7 status names $n" "$n" "$OUT"; done
has "S7 status: paste it yourself" "paste" "$OUT"
run_ag paste '' 0 add --yes
(cd "$T/a.paste" && find . -print | sort) > "$T/paste.after"
same_bytes "S7 add writes nothing for paste-only agents" "$T/paste.before" "$T/paste.after"
has "S7 add prints the text to paste" "If hiveguard stops an install" "$OUT"
check_file "S7 Aider's config untouched" $'model: x\n' "$HOME/.aider.conf.yml"
mkdir -p "$T/a.paste2/.codeium/windsurf"
run_ag paste2 '' 0
has "S7 ~/.codeium/windsurf counts as Windsurf" "Windsurf" "$OUT"

# ── S8. OpenCode: without its own AGENTS.md it reads ~/.claude/CLAUDE.md ────
mkdir -p "$T/a.oc/.config/opencode" "$T/a.oc/.claude"
run_ag oc '' 0 add --yes
[ -e "$HOME/.config/opencode/AGENTS.md" ] && bad "S8 OpenCode AGENTS.md created (would switch off its CLAUDE.md fallback)" \
  || ok "S8 no OpenCode AGENTS.md is created"
has "S8 explains the fallback" "OpenCode: it reads $HOME/.claude/CLAUDE.md while it has no AGENTS.md of its own" "$OUT"
check_file "S8 the rules reach it through Claude Code's file" "$BLOCK" "$HOME/.claude/CLAUDE.md"
run_ag oc '' 0
has "S8 status: through Claude Code's file" "through $HOME/.claude/CLAUDE.md" "$OUT"
mkdir -p "$T/a.oc2/.config/opencode"; printf 'oc\n' > "$T/a.oc2/.config/opencode/AGENTS.md"
run_ag oc2 '' 0 add --yes
check_file "S8 OpenCode's own AGENTS.md gets the block" "oc"$'\n'"$BLOCK" "$HOME/.config/opencode/AGENTS.md"
mkdir -p "$T/a.oc3/.config/opencode"
ENVS="OPENCODE_DISABLE_CLAUDE_CODE_PROMPT=1" run_ag oc3 '' 0 add --yes
check_file "S8 fallback switched off by its variable: AGENTS.md created" "$BLOCK" "$HOME/.config/opencode/AGENTS.md"
mkdir -p "$T/a.oc4/.config/opencode"
run_ag oc4 '' 0
has "S8 no Claude Code either: says to create OpenCode's own file" "create $HOME/.config/opencode/AGENTS.md" "$OUT"
has "S8 … then add opencode" "hiveguard agents add opencode" "$OUT"
hasnt "S8 … not the useless 'add claude'" "hiveguard agents add claude" "$OUT"
run_ag oc4 '' 0 add --yes
has "S8 add: the same advice" "create $HOME/.config/opencode/AGENTS.md" "$OUT"
[ -e "$HOME/.config/opencode/AGENTS.md" ] && bad "S8 no Claude Code: AGENTS.md still not created" || ok "S8 no Claude Code: nothing created"
[ -e "$HOME/.claude" ] && bad "S8 ~/.claude created" || ok "S8 ~/.claude is never created"

# ── E. the agents' own variables ────────────────────────────────────────────
mkdir -p "$T/a.env/cc" "$T/a.env/cx" "$T/a.env/gh/.gemini" "$T/a.env/cp" "$T/a.env/.claude"
ENVS="CLAUDE_CONFIG_DIR=$T/a.env/cc CODEX_HOME=$T/a.env/cx GEMINI_CLI_HOME=$T/a.env/gh COPILOT_HOME=$T/a.env/cp" \
  run_ag env '' 0 add --yes
check_file "E1 CLAUDE_CONFIG_DIR" "$BLOCK" "$T/a.env/cc/CLAUDE.md"
[ -e "$T/a.env/.claude/CLAUDE.md" ] && bad "E1 ~/.claude written despite CLAUDE_CONFIG_DIR" || ok "E1 ~/.claude untouched"
check_file "E1 CODEX_HOME" "$BLOCK" "$T/a.env/cx/AGENTS.md"
check_file "E1 GEMINI_CLI_HOME (the folder holding .gemini)" "$BLOCK" "$T/a.env/gh/.gemini/GEMINI.md"
check_file "E1 COPILOT_HOME" "$BLOCK" "$T/a.env/cp/copilot-instructions.md"
ENVS="CODEX_HOME=$T/a.env/missing" run_ag env2 '' 0 add --yes
[ -e "$T/a.env/missing" ] && bad "E2 a CODEX_HOME that does not exist was created" || ok "E2 a folder that does not exist is never created"
ENVS="CLAUDE_CONFIG_DIR=relative/dir" run_ag env3 '' 0
hasnt "E3 a relative CLAUDE_CONFIG_DIR is not used" "relative/dir/CLAUDE.md" "$OUT"
[ -e "$HG/relative" ] && bad "E3 a relative folder was created" || ok "E3 nothing created for a relative variable"
mkdir -p "$T/a.env4/.claude"
ENVS="CLAUDE_CONFIG_DIR=" run_ag env4 '' 0 add --yes
check_file "E4 an empty CLAUDE_CONFIG_DIR means the default" "$BLOCK" "$HOME/.claude/CLAUDE.md"

# ── W. how files are written ────────────────────────────────────────────────
# W1 no trailing newline: one is added first, and remove takes it back
mkdir -p "$T/a.nonl/.claude"; printf 'last line' > "$T/a.nonl/.claude/CLAUDE.md"
cp "$T/a.nonl/.claude/CLAUDE.md" "$T/nonl.orig"
run_ag nonl '' 0 add --yes
c="$(cat "$HOME/.claude/CLAUDE.md"; printf x)"
check "W1 a line break, then the block (its start line says so)" "last line"$'\n'"$(blk "$B1LF")"$'\n'"x" "$c"
run_ag nonl '' 0 remove
same_bytes "W1 remove restores the file without a trailing newline" "$T/nonl.orig" "$HOME/.claude/CLAUDE.md"
# W2 CRLF
mkdir -p "$T/a.crlf/.claude"; printf 'a\r\nb\r\n' > "$T/a.crlf/.claude/CLAUDE.md"
cp "$T/a.crlf/.claude/CLAUDE.md" "$T/crlf.orig"
run_ag crlf '' 0 add --yes
check_file "W2 CRLF: bytes kept, block appended" $'a\r\nb\r\n'"$BLOCK" "$HOME/.claude/CLAUDE.md"
run_ag crlf '' 0 add --yes
check_file "W2 CRLF: second run, one block" $'a\r\nb\r\n'"$BLOCK" "$HOME/.claude/CLAUDE.md"
run_ag crlf '' 0 remove
same_bytes "W2 CRLF: remove restores the bytes" "$T/crlf.orig" "$HOME/.claude/CLAUDE.md"
# W3 a symlinked file is written through, the link stays
mkdir -p "$T/a.link/.claude" "$T/a.link/dots"; printf 'dot\n' > "$T/a.link/dots/CLAUDE.md"
ln -s "../dots/CLAUDE.md" "$T/a.link/.claude/CLAUDE.md"
run_ag link '' 0 add --yes
[ -L "$HOME/.claude/CLAUDE.md" ] && ok "W3 the link stays a link" || bad "W3 the link was replaced"
check_file "W3 the link's target got the block" $'dot\n'"$BLOCK" "$T/a.link/dots/CLAUDE.md"
run_ag link '' 0 remove
[ -L "$HOME/.claude/CLAUDE.md" ] && ok "W3 remove keeps the link" || bad "W3 remove replaced the link"
check_file "W3 remove restores the target" $'dot\n' "$T/a.link/dots/CLAUDE.md"
# W4 an outdated block is refreshed inside its markers only
mkdir -p "$T/a.old/.claude"
old=$'top\n<!-- >>> hiveguard agent rules v0 >>> -->\nold text\n<!-- <<< hiveguard agent rules <<< -->\nbottom line, no newline'
printf '%s' "$old" > "$T/a.old/.claude/CLAUDE.md"; chmod 640 "$T/a.old/.claude/CLAUDE.md"
run_ag old '' 0
has "W4 status: outdated" "outdated" "$OUT"
run_ag old '' 0 add --yes
c="$(cat "$HOME/.claude/CLAUDE.md"; printf x)"
check "W4 refreshed between the markers, bytes around kept" $'top\n'"$(blk)"$'\nbottom line, no newlinex' "$c"
check "W4 the mode is kept" 640 "$(fmode "$HOME/.claude/CLAUDE.md")"
has "W4 says it was refreshed" "refreshed" "$OUT"
# W5 a start line without an end line: left alone
mkdir -p "$T/a.half/.claude"; half=$'x\n<!-- >>> hiveguard agent rules v2 >>> -->\nhalf\n'
printf '%s' "$half" > "$T/a.half/.claude/CLAUDE.md"
run_ag half '' 0 add --yes
check_file "W5 a block without its end line is not touched" "$half" "$HOME/.claude/CLAUDE.md"
has "W5 … and reported" "no end line" "$OUT"
has "W5 … with the exact lines" "lines 2–3" "$OUT"
run_ag half '' 0 remove
check_file "W5 remove leaves it too" "$half" "$HOME/.claude/CLAUDE.md"
# W6 unwritable file / folder
if [ "$IS_ROOT" -eq 1 ]; then ok "W6 skipped (root can write read-only files)"; else
  mkdir -p "$T/a.ro/.claude" "$T/a.ro/.codex"; printf 'ro\n' > "$T/a.ro/.claude/CLAUDE.md"
  chmod 444 "$T/a.ro/.claude/CLAUDE.md"; chmod 555 "$T/a.ro/.codex"
  run_ag ro '' 0 add --yes
  check_file "W6 an unwritable file is unchanged" $'ro\n' "$HOME/.claude/CLAUDE.md"
  has "W6 says it could not be written" "could not be written" "$OUT"
  [ -e "$HOME/.codex/AGENTS.md" ] && bad "W6 file created in a read-only folder" || ok "W6 read-only folder: nothing created"
  [ "$RC" -ne 0 ] && ok "W6 add exits non-zero when a write failed (rc=$RC)" || bad "W6 add exit 0 after a failed write"
  chmod 755 "$T/a.ro/.codex"; chmod 644 "$T/a.ro/.claude/CLAUDE.md"
fi
mkdir -p "$T/a.isdir/.claude/CLAUDE.md"
run_ag isdir '' 0 add --yes
[ -d "$HOME/.claude/CLAUDE.md" ] && ok "W6 a folder named CLAUDE.md is left alone" || bad "W6 the folder was replaced"
has "W6 … and reported" "could not be written" "$OUT"

# ── X. versions, code fences, atomic rewrites, where hiveguard may write ────
# X1 a block from a NEWER hiveguard is never touched, in any mode
newer=$'top\n<!-- >>> hiveguard agent rules v9 >>> -->\nfuture text\n<!-- <<< hiveguard agent rules <<< -->\n'
mkdir -p "$T/a.newer/.claude"; printf '%s' "$newer" > "$T/a.newer/.claude/CLAUDE.md"
run_ag newer '' 0 add --yes
check_file "X1 add --yes leaves a newer block alone" "$newer" "$HOME/.claude/CLAUDE.md"
has "X1 … and says so" "newer hiveguard (v9" "$OUT"
run_ag newer $'y\n' 1 add
check_file "X1 add on a terminal leaves it alone too" "$newer" "$HOME/.claude/CLAUDE.md"
# X2 same version, text edited by hand: left alone except by an explicit add
mkdir -p "$T/a.edit/.claude"
{ printf 'top\n'; blk | awk '{ print } /^## hiveguard: package installs on this machine$/ { print "MY OWN NOTE" }'; } > "$T/a.edit/.claude/CLAUDE.md"
cp "$T/a.edit/.claude/CLAUDE.md" "$T/edit.orig"
run_ag edit '' 0
has "X2 status: differs from this hiveguard's text" "differs from this hiveguard's text" "$OUT"
run_ag edit $'n\n' 1 add
same_bytes "X2 add on a terminal, answer no: untouched" "$T/edit.orig" "$HOME/.claude/CLAUDE.md"
has "X2 … the question asks to rewrite, default no" "Rewrite hiveguard's block in $HOME/.claude/CLAUDE.md with this hiveguard's text? [y/N]" "$OUT"
run_ag edit $'\n' 1 add
same_bytes "X2 Enter (default no): untouched" "$T/edit.orig" "$HOME/.claude/CLAUDE.md"
run_ag edit '' 0 add --yes
same_bytes "X2 add --yes (no question): untouched" "$T/edit.orig" "$HOME/.claude/CLAUDE.md"
run_ag edit $'y\n' 1 add
check_file "X2 answer yes: rewritten" $'top\n'"$BLOCK" "$HOME/.claude/CLAUDE.md"
# X3 an older block is refreshed; the version number decides, not the text
mkdir -p "$T/a.v1/.claude"
v1=$'<!-- >>> hiveguard agent rules v1 >>> -->\nold\n<!-- <<< hiveguard agent rules <<< -->\n'
printf '%s' "$v1" > "$T/a.v1/.claude/CLAUDE.md"
run_ag v1 '' 0 add --yes
check_file "X3 a v1 block is refreshed to v3" "$BLOCK" "$HOME/.claude/CLAUDE.md"
# X4 markers inside code fences are the user's own text
for fence in '```' '~~~' '  ```' '````'; do
  mkdir -p "$T/a.fence/.claude"
  printf '# notes\n%s\n%s\nexample\n%s\n%s\nafter\n' "$fence" "$B1" "$E1" "$fence" > "$T/a.fence/.claude/CLAUDE.md"
  cp "$T/a.fence/.claude/CLAUDE.md" "$T/fence.orig"
  run_ag fence '' 0 add --yes
  c="$(cat "$HOME/.claude/CLAUDE.md"; printf x)"
  check "X4 [$fence] the example in the fence is kept, the block goes at the end" "$(cat "$T/fence.orig"; printf '%s' "$BLOCK"; printf x)" "$c"
  run_ag fence '' 0 remove
  same_bytes "X4 [$fence] remove takes only the real block" "$T/fence.orig" "$HOME/.claude/CLAUDE.md"
  rm -rf "$T/a.fence"
done
# X5 two real blocks: nothing is touched
mkdir -p "$T/a.dup/.claude"; { blk; printf 'mid\n'; blk; } > "$T/a.dup/.claude/CLAUDE.md"
cp "$T/a.dup/.claude/CLAUDE.md" "$T/dup.orig"
run_ag dup '' 0 add --yes
same_bytes "X5 two blocks: add touches nothing" "$T/dup.orig" "$HOME/.claude/CLAUDE.md"
has "X5 … and says so" "more than one hiveguard block" "$OUT"
run_ag dup '' 0 remove
same_bytes "X5 two blocks: remove touches nothing" "$T/dup.orig" "$HOME/.claude/CLAUDE.md"
# X6 a file ending inside an open fence: a block there would not count
mkdir -p "$T/a.open/.claude"; printf 'x\n```\ncode\n' > "$T/a.open/.claude/CLAUDE.md"
run_ag open '' 0 add --yes
check_file "X6 open fence at the end: untouched" $'x\n```\ncode\n' "$HOME/.claude/CLAUDE.md"
has "X6 … and says so" "code block that is never closed" "$OUT"
# X7 atomic rewrite: a failure leaves the original byte for byte, the temp named
mkdir -p "$T/a.atom/.claude" "$T/a.atom/dots"
printf 'top\n%s\nold\n%s\ntail' "$B1" "$E1" | sed 's/ v[0-9][0-9]* / v1 /' > "$T/a.atom/dots/CLAUDE.md"
chmod 640 "$T/a.atom/dots/CLAUDE.md"; ln -s ../dots/CLAUDE.md "$T/a.atom/.claude/CLAUDE.md"
cp "$T/a.atom/dots/CLAUDE.md" "$T/atom.orig"
for fault in mv short; do
  ENVS="HIVEGUARD_AGENTS_TEST_FAULT=$fault" run_ag atom '' 0 add --yes
  same_bytes "X7 [$fault] refresh failed: original byte for byte" "$T/atom.orig" "$T/a.atom/dots/CLAUDE.md"
  has "X7 [$fault] names the prepared copy, next to the real file" "$T/a.atom/dots/.hiveguard-agents." "$OUT"
  [ "$RC" -ne 0 ] && ok "X7 [$fault] exit non-zero" || bad "X7 [$fault] exit 0"
  rm -f "$T"/a.atom/dots/.hiveguard-agents.*
done
run_ag atom '' 0 add --yes
[ -L "$T/a.atom/.claude/CLAUDE.md" ] && ok "X7 refresh keeps the link" || bad "X7 refresh replaced the link"
check_file "X7 refresh: target updated" $'top\n'"$BLOCK"'tail' "$T/a.atom/dots/CLAUDE.md"
check "X7 refresh: mode kept" 640 "$(fmode "$T/a.atom/dots/CLAUDE.md")"
cp "$T/a.atom/dots/CLAUDE.md" "$T/atom.new"
ENVS="HIVEGUARD_AGENTS_TEST_FAULT=mv" run_ag atom '' 0 remove
same_bytes "X7 remove failed: original byte for byte" "$T/atom.new" "$T/a.atom/dots/CLAUDE.md"
has "X7 remove: names the prepared copy" "$T/a.atom/dots/.hiveguard-agents." "$OUT"
rm -f "$T"/a.atom/dots/.hiveguard-agents.*
if [ "$IS_ROOT" -eq 0 ]; then
  mkdir -p "$T/a.rodir/.claude"; printf '%s' "$v1" > "$T/a.rodir/.claude/CLAUDE.md"; chmod 555 "$T/a.rodir/.claude"
  run_ag rodir '' 0 add --yes
  check_file "X7 no temp file possible: original untouched" "$v1" "$HOME/.claude/CLAUDE.md"
  has "X7 … and reported" "could not be written" "$OUT"
  chmod 755 "$T/a.rodir/.claude"
else ok "X7 read-only folder skipped (root)"; fi
# X8 a short append is reported with the exact lines to delete
mkdir -p "$T/a.short/.claude"; printf 'a\nb\n' > "$T/a.short/.claude/CLAUDE.md"
ENVS="HIVEGUARD_AGENTS_TEST_FAULT=short-append" run_ag short '' 0 add --yes
last="$(awk 'END { print NR }' "$HOME/.claude/CLAUDE.md")"
has "X8 a part-written block: the exact lines" "lines 3–$last of $HOME/.claude/CLAUDE.md" "$OUT"
[ "$RC" -ne 0 ] && ok "X8 exit non-zero" || bad "X8 exit 0"
# X9 a link to nowhere is refused, nothing is created through it
mkdir -p "$T/a.dang/.claude"; ln -s ../dots/none.md "$T/a.dang/.claude/CLAUDE.md"
run_ag dang '' 0 add --yes
[ -e "$T/a.dang/dots/none.md" ] && bad "X9 created through a dangling link" || ok "X9 nothing created through a dangling link"
has "X9 … and says so" "link to a file that does not exist" "$OUT"
# X10 a file of another user is refused (a link to /etc/hosts: never written)
if [ -f /etc/hosts ] && [ ! -O /etc/hosts ]; then
  mkdir -p "$T/a.other/.claude"; ln -s /etc/hosts "$T/a.other/.claude/CLAUDE.md"
  run_ag other '' 0 add --yes
  has "X10 a file of another user is left alone" "belongs to another user" "$OUT"
else ok "X10 skipped (no /etc/hosts of another user)"; fi
# X11 an agent folder outside HOME: only after an explicit yes on a terminal
mkdir -p "$T/out/cc" "$T/a.out"
ENVS="CLAUDE_CONFIG_DIR=$T/out/cc" run_ag out '' 0 add --yes
[ -e "$T/out/cc/CLAUDE.md" ] && bad "X11 --yes wrote outside HOME" || ok "X11 --yes writes nothing outside HOME"
has "X11 … and says so" "outside your home folder" "$OUT"
ENVS="CLAUDE_CONFIG_DIR=$T/out/cc" run_ag out $'\n' 1 add
[ -e "$T/out/cc/CLAUDE.md" ] && bad "X11 Enter wrote outside HOME" || ok "X11 Enter (default no) writes nothing outside HOME"
has "X11 the question says it is outside, default no" "Add hiveguard's rules to $T/out/cc/CLAUDE.md, outside your home folder? [y/N]" "$OUT"
ENVS="CLAUDE_CONFIG_DIR=$T/out/cc" run_ag out $'y\n' 1 add
check_file "X11 explicit yes: written" "$BLOCK" "$T/out/cc/CLAUDE.md"

# X12 the user's bytes are kept exactly: invalid UTF-8, a NUL byte, CR-only
# line ends, with and without a final newline; add+remove, refresh+remove
V1BLOCK="${BLOCK/agent rules v3 >>>/agent rules v1 >>>}"
printf '\377after\000\rtail\r' > "$T/bytes.after"
for k in 1 2; do
  hb="$T/a.bytes$k"; mkdir -p "$hb/.claude"
  if [ "$k" = 1 ]; then printf 'caf\303 \377\376 x\000y\rline2\rend' > "$T/bytes$k.orig"
  else printf '\376\000\r\r\303(\n' > "$T/bytes$k.orig"; fi
  cp "$T/bytes$k.orig" "$hb/.claude/CLAUDE.md"
  run_ag "bytes$k" '' 0 add --yes
  check "X12 [$k] add exits 0" 0 "$RC"
  osz="$(wc -c < "$T/bytes$k.orig" | tr -d ' ')"
  head -c "$osz" "$hb/.claude/CLAUDE.md" > "$T/bytes$k.pre"
  same_bytes "X12 [$k] add: the original bytes stay in front" "$T/bytes$k.orig" "$T/bytes$k.pre"
  run_ag "bytes$k" '' 0 remove
  same_bytes "X12 [$k] add then remove: byte for byte" "$T/bytes$k.orig" "$hb/.claude/CLAUDE.md"
  { cat "$T/bytes$k.orig"; printf '\n'; printf '%s' "$V1BLOCK"; cat "$T/bytes.after"; } > "$hb/.claude/CLAUDE.md"
  { cat "$T/bytes$k.orig"; printf '\n'; printf '%s' "$BLOCK"; cat "$T/bytes.after"; } > "$T/bytes$k.want"
  { cat "$T/bytes$k.orig"; printf '\n'; cat "$T/bytes.after"; } > "$T/bytes$k.cut"
  run_ag "bytes$k" '' 0 add --yes
  same_bytes "X12 [$k] refresh: everything outside the block byte for byte" "$T/bytes$k.want" "$hb/.claude/CLAUDE.md"
  run_ag "bytes$k" '' 0 remove
  same_bytes "X12 [$k] refresh then remove: byte for byte" "$T/bytes$k.cut" "$hb/.claude/CLAUDE.md"
done

# X13 the test seam acts only with a HOME in a temp area
mkdir -p "$T/a.seam"
for fv in mv short short-append; do
  check "X13 [$fv] acts with a HOME in a temp area" on "$(HOME="$T/a.seam" HIVEGUARD_AGENTS_TEST_FAULT="$fv" bash -c '. "$1/bin/agent-rules.sh"; _hga_fault "$2" && echo on || echo off' _ "$HG" "$fv")"
  check "X13 [$fv] ignored with a HOME outside temp (/usr)" off "$(HOME=/usr HIVEGUARD_AGENTS_TEST_FAULT="$fv" bash -c '. "$1/bin/agent-rules.sh"; _hga_fault "$2" && echo on || echo off' _ "$HG" "$fv")"
  check "X13 [$fv] ignored with a HOME that does not exist" off "$(HOME=/Users/hg-no-such-user HIVEGUARD_AGENTS_TEST_FAULT="$fv" bash -c '. "$1/bin/agent-rules.sh"; _hga_fault "$2" && echo on || echo off' _ "$HG" "$fv")"
done

# X14 a version number of more than 6 digits is not hiveguard's start line
mkdir -p "$T/a.long/.claude"
printf '<!-- >>> hiveguard agent rules v12345678901234567890 >>> -->\nmine\n%s\n' "$E1" > "$T/a.long/.claude/CLAUDE.md"
cp "$T/a.long/.claude/CLAUDE.md" "$T/long.orig"
LERR="$(HOME="$T/a.long" PATH=/usr/bin:/bin "$HG/bin/hiveguard" agents status 2>&1 >/dev/null)"
check "X14 status: no error output" "" "$LERR"
LERR="$(HOME="$T/a.long" HIVEGUARD_INSTALL_FROM_UPDATE=1 bash -c '. "$1/bin/agent-rules.sh"; hg_agents_install ""' _ "$HG" 2>&1 >/dev/null)"
check "X14 update: no error output" "" "$LERR"
same_bytes "X14 update: nothing changed" "$T/long.orig" "$T/a.long/.claude/CLAUDE.md"

# X15 the block gone between the state check and the write: nothing written
mkdir -p "$T/a.gone/.claude"; printf 'mine\n' > "$T/a.gone/.claude/CLAUDE.md"
GOUT="$(HOME="$T/a.gone" bash -c 'set -u; . "$1/bin/agent-rules.sh"; hg_agents_write "$HOME/.claude/CLAUDE.md" md file older; echo "rc=$? $HG_AGENTS_ERR"' _ "$HG" 2>&1)"
has "X15 says the file changed meanwhile" "rc=1 the file changed meanwhile; nothing was written" "$GOUT"
hasnt "X15 no unbound variable" "unbound" "$GOUT"
check_file "X15 file untouched" $'mine\n' "$T/a.gone/.claude/CLAUDE.md"

# ── A. `hiveguard agents add` on a terminal ────────────────────────────────
mkdir -p "$T/a.ask/.claude" "$T/a.ask/.codex"
run_ag ask $'y\nn\n' 1 add
has "A1 lists the agents found" "Claude Code" "$OUT"
has "A1 shows the text once" "If hiveguard stops an install" "$OUT"
check "A1 the text is shown once" 1 "$(printf '%s\n' "$OUT" | grep -c 'If hiveguard stops an install')"
has "A1 says the rules are a request, not an enforcement" "a request to the agent, not an enforcement" "$OUT"
has "A1 says the shell guard is the protection" "the shell guard is the protection" "$OUT"
has "A1 the question names the file" "Add hiveguard's rules to $HOME/.claude/CLAUDE.md? [Y/n]" "$OUT"
check "A1 the reassurance comes before every question" 2 "$(printf '%s\n' "$OUT" | grep -cF "$REASSURE")"
pre="${OUT%%Add hiveguard\'s rules to $HOME/.claude/CLAUDE.md*}"
has "A1 reassurance before the first question" "$REASSURE" "$pre"
mid="${OUT#*Add hiveguard\'s rules to $HOME/.claude/CLAUDE.md}"; mid="${mid%%Add hiveguard\'s rules to $HOME/.codex/AGENTS.md*}"
has "A1 reassurance again before the second question" "$REASSURE" "$mid"
check_file "A1 yes → Claude Code written" "$BLOCK" "$HOME/.claude/CLAUDE.md"
[ -e "$HOME/.codex/AGENTS.md" ] && bad "A1 no → Codex written" || ok "A1 no → Codex not written"
run_ag ask '' 1 add
has "A1 second run: Claude Code already there, not asked" "already there" "$OUT"
hasnt "A1 second run: no question for Claude Code" "Add hiveguard's rules to $HOME/.claude/CLAUDE.md?" "$OUT"
mkdir -p "$T/a.eof/.claude"
run_ag eof '' 1 add
[ -e "$HOME/.claude/CLAUDE.md" ] && bad "A2 end of input wrote" || ok "A2 end of input → nothing written"
has "A2 says why" "end of input" "$OUT"
mkdir -p "$T/a.garb/.claude"
run_ag garb $'maybe\nwhat\ny\n' 1 add
[ -e "$HOME/.claude/CLAUDE.md" ] && bad "A3 two unclear answers wrote" || ok "A3 two unclear answers → nothing written"
has "A3 asks once more" "Please answer y or n." "$OUT"
mkdir -p "$T/a.garb2/.claude"
run_ag garb2 $'maybe\nyes\n' 1 add
check_file "A3 unclear, then yes → written" "$BLOCK" "$HOME/.claude/CLAUDE.md"
mkdir -p "$T/a.enter/.claude"
run_ag enter $'\n' 1 add
check_file "A4 Enter means yes" "$BLOCK" "$HOME/.claude/CLAUDE.md"
mkdir -p "$T/a.noty/.claude"
run_ag noty $'y\n' 0 add
[ -e "$HOME/.claude/CLAUDE.md" ] && bad "A5 no terminal, no --yes wrote" || ok "A5 no terminal, no --yes → nothing written"
has "A5 points at --yes" "--yes" "$OUT"
hasnt "A5 no question" "[Y/n]" "$OUT"
# A6 own-file agents get their own reassurance, with the path
mkdir -p "$T/a.ownq/.kiro" "$T/a.ownq/.claude"
run_ag ownq $'n\nn\n' 1 add
has "A6 Kiro: the own-file reassurance" "$(OWNRE "$HOME/.kiro/steering/hiveguard.md")" "$OUT"
check "A6 the block reassurance only for the block agent" 1 "$(printf '%s\n' "$OUT" | grep -cF "$REASSURE")"

# ── I. the installer ────────────────────────────────────────────────────────
mkdir -p "$T/sys" "$T/stubs" "$T/empty"
for u in bash sh env dirname mkdir ln mv rm readlink grep sed id cat cp basename head tail awk git \
  wc mktemp chmod tr cmp ls find sort stat; do
  for d in /bin /usr/bin; do
    if [ -x "$d/$u" ]; then ln -s "$d/$u" "$T/sys/$u"; break; fi
  done
done
for s in brew jq osv-scanner gh; do printf '#!/bin/sh\nexit 0\n' > "$T/stubs/$s"; chmod +x "$T/stubs/$s"; done
run_in() {  # name input tty [flags…] → OUT, RC
  local name="$1" input="$2" tty="$3"; shift 3
  export HOME="$T/i.$name"; mkdir -p "$HOME"
  OUT="$(printf '%s' "$input" | env ${ENVS:-} SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin \
    PATH="$T/stubs:$T/sys" HIVEGUARD_COMPROMISED_DOWNLOAD=0 HIVEGUARD_INSTALL_SEARCH_DIRS="$T/empty" \
    HIVEGUARD_INSTALL_ASSUME_TTY="$tty" "$HG/install.sh" --no-agent --no-strict --no-wire-shell ${1+"$@"} 2>&1)"; RC=$?
}
ib() { printf '%s\n' "$(blk)" | sed 's|'"$HG"'/bin/hiveguard-guard.sh|$HOME/bin/hiveguard-guard.sh|; s|"'"$HG"'/bin/hiveguard"|"$HOME/bin/hiveguard"|'; }
IBLOCK="$(ib; printf x)"; IBLOCK="${IBLOCK%x}"
run_in none $'y\n' 1
check "I0 no agent: exit 0" 0 "$RC"
hasnt "I0 no agent: no agent section" "AI coding agents" "$OUT"
hasnt "I0 no agent: no question" "Add hiveguard's rules" "$OUT"
mkdir -p "$T/i.yes/.claude"; printf 'mine\n' > "$T/i.yes/.claude/CLAUDE.md"
run_in yes $'y\n' 1
check "I1 exit 0" 0 "$RC"
has "I1 the question" "Add hiveguard's rules to $HOME/.claude/CLAUDE.md? [Y/n]" "$OUT"
pre="${OUT%%Add hiveguard\'s rules to*}"
has "I1 reassurance before the question" "$REASSURE" "$pre"
has "I1 honest: a request, not an enforcement" "a request to the agent, not an enforcement" "$pre"
check_file "I1 yes → block (guard path via ~/bin)" $'mine\n'"$IBLOCK" "$HOME/.claude/CLAUDE.md"
mkdir -p "$T/i.no/.claude"
run_in no $'n\n' 1
[ -e "$HOME/.claude/CLAUDE.md" ] && bad "I2 no → written" || ok "I2 no → nothing written"
has "I2 one calm line with the command" "hiveguard agents add" "$OUT"
sec="${OUT#*AI coding agents}"; sec="${sec%%Strict mode*}"
hasnt "I2 no red warning about agents" "!!" "$sec"
mkdir -p "$T/i.eof/.claude"
run_in eof '' 1
[ -e "$HOME/.claude/CLAUDE.md" ] && bad "I3 end of input → written" || ok "I3 end of input → nothing written"
mkdir -p "$T/i.garb/.claude"
run_in garb $'what\nhuh\n' 1
[ -e "$HOME/.claude/CLAUDE.md" ] && bad "I4 garbage twice → written" || ok "I4 garbage twice → nothing written"
mkdir -p "$T/i.noty/.claude"
run_in noty '' 0
[ -e "$HOME/.claude/CLAUDE.md" ] && bad "I5 no terminal, no flag → written" || ok "I5 no terminal, no flag → nothing written"
hasnt "I5 no question" "Add hiveguard's rules" "$OUT"
has "I5 calm line with the command" "hiveguard agents add" "$OUT"
has "I5 … and the flag" "--agent-rules" "$OUT"
mkdir -p "$T/i.flag/.claude"
run_in flag '' 0 --agent-rules
check_file "I6 --agent-rules writes without asking" "$IBLOCK" "$HOME/.claude/CLAUDE.md"
hasnt "I6 --agent-rules: no question" "[Y/n]" "$OUT"
mkdir -p "$T/i.noflag/.claude"
run_in noflag $'y\n' 1 --no-agent-rules
[ -e "$HOME/.claude/CLAUDE.md" ] && bad "I7 --no-agent-rules wrote" || ok "I7 --no-agent-rules writes nothing"
hasnt "I7 --no-agent-rules never asks" "Add hiveguard's rules" "$OUT"
HOUT="$("$HG/install.sh" --help 2>&1)"
has "I8 --help documents --agent-rules" "--agent-rules" "$HOUT"
has "I8 --help documents --no-agent-rules" "--no-agent-rules" "$HOUT"
mkdir -p "$T/i.paste/.cursor"
run_in paste $'y\n' 1
has "I9 a paste-only agent is named" "Cursor" "$OUT"
hasnt "I9 … and not asked about" "Add hiveguard's rules" "$OUT"
has "I9 … with how to paste the text" "hiveguard agents text" "$OUT"
# the shell question comes first and keeps its own answer
mkdir -p "$T/i.both/.claude"
ENVS="" run_in both $'y\ny\n' 1 --wire-shell
check_file "I10 shell guard flag + agent yes" "$IBLOCK" "$HOME/.claude/CLAUDE.md"

# ── U. hiveguard update: never asks, never adds; refreshes its own block ─────
mkdir -p "$T/upd" "$T/stubs.upd"; cp -R "$HG/bin" "$HG/share" "$T/upd/"; cp "$HG/install.sh" "$T/upd/"
for s in brew jq osv-scanner gh git; do printf '#!/bin/sh\nexit 0\n' > "$T/stubs.upd/$s"; chmod +x "$T/stubs.upd/$s"; done
run_upd() {  # name input tty [flags…]
  local name="$1" input="$2" tty="$3"; shift 3
  export HOME="$T/u.$name"; mkdir -p "$HOME"
  OUT="$(printf '%s' "$input" | SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin PATH="$T/stubs.upd:$T/sys" \
    HIVEGUARD_COMPROMISED_DOWNLOAD=0 HIVEGUARD_INSTALL_SEARCH_DIRS="$T/empty" \
    HIVEGUARD_INSTALL_ASSUME_TTY="$tty" \
    "$T/upd/bin/hiveguard" update --no-agent --no-strict --no-wire-shell ${1+"$@"} 2>&1)"; RC=$?
}
mkdir -p "$T/u.new/.claude"
run_upd new $'y\n' 1
check "U1 update exit 0" 0 "$RC"
[ -e "$HOME/.claude/CLAUDE.md" ] && bad "U1 update added a block" || ok "U1 update adds no block"
hasnt "U1 update does not ask" "Add hiveguard's rules" "$OUT"
has "U1 update: calm line with the command" "hiveguard agents add" "$OUT"
run_upd new '' 0 --agent-rules
[ -e "$HOME/.claude/CLAUDE.md" ] && bad "U2 update --agent-rules added a block" || ok "U2 update never adds, even with --agent-rules"
mkdir -p "$T/u.old/.claude"
printf '%s' "$old" > "$T/u.old/.claude/CLAUDE.md"
run_upd old '' 0
c="$(cat "$HOME/.claude/CLAUDE.md"; printf x)"
UB="$(printf '%s\n' "$(blk)" | sed 's|'"$HG"'/bin/hiveguard-guard.sh|$HOME/bin/hiveguard-guard.sh|; s|"'"$HG"'/bin/hiveguard"|"$HOME/bin/hiveguard"|')"
check "U3 update refreshes an outdated block inside its markers" $'top\n'"$UB"$'\nbottom line, no newlinex' "$c"
has "U3 update says so" "refreshed" "$OUT"
run_upd old '' 0 --no-agent-rules
check "U4 --no-agent-rules under update touches nothing" "$c" "$(cat "$HOME/.claude/CLAUDE.md"; printf x)"
mkdir -p "$T/u.newer/.claude"; printf '%s' "$newer" > "$T/u.newer/.claude/CLAUDE.md"
run_upd newer '' 0
check_file "U5 update leaves a newer block alone" "$newer" "$HOME/.claude/CLAUDE.md"
mkdir -p "$T/u.edit/.claude"; cp "$T/edit.orig" "$T/u.edit/.claude/CLAUDE.md"
run_upd edit '' 0
same_bytes "U6 update leaves an edited block alone" "$T/edit.orig" "$HOME/.claude/CLAUDE.md"
has "U6 … with one line saying so" "left alone (hiveguard agents add rewrites it)" "$OUT"
# U7 two installs on one machine (a Homebrew one and a clone) do not flip each
# other's block: same version, different paths in the text
mkdir -p "$T/u.flip/.claude"; export HOME="$T/u.flip"
PATH=/usr/bin:/bin "$HG/bin/hiveguard" agents add --yes >/dev/null 2>&1
cp "$HOME/.claude/CLAUDE.md" "$T/flip.orig"
FOUT="$(HIVEGUARD_INSTALL_FROM_UPDATE=1 PATH=/usr/bin:/bin bash -c '. "$1/bin/agent-rules.sh"; hg_agents_install ""' x "$T/brew/Cellar/hiveguard/9.9.9/libexec" 2>&1)"
same_bytes "U7 the Homebrew install's update leaves the clone's block alone" "$T/flip.orig" "$HOME/.claude/CLAUDE.md"
has "U7 … and says so" "left alone" "$FOUT"
FOUT="$(HIVEGUARD_INSTALL_FROM_UPDATE=1 PATH=/usr/bin:/bin bash -c '. "$1/bin/agent-rules.sh"; hg_agents_install ""' x "$HG" 2>&1)"
same_bytes "U7 … and the clone's own update keeps it too" "$T/flip.orig" "$HOME/.claude/CLAUDE.md"

# ── D. doctor's note ────────────────────────────────────────────────────────
mkdir -p "$T/stubs.doc"
for s in brew jq osv-scanner gh; do printf '#!/bin/sh\nexit 0\n' > "$T/stubs.doc/$s"; chmod +x "$T/stubs.doc/$s"; done
printf '#!/bin/sh\nexit 1\n' > "$T/stubs.doc/launchctl"; chmod +x "$T/stubs.doc/launchctl"
run_doc() {  # name [args…]
  local name="$1"; shift
  export HOME="$T/d.$name"; mkdir -p "$HOME/bin"
  ln -sf "$HG/bin/hiveguard-guard.sh" "$HOME/bin/hiveguard-guard.sh"
  ln -sf "$HG/bin/hiveguard" "$HOME/bin/hiveguard"
  printf 'source "$HOME/bin/hiveguard-guard.sh"\n' > "$HOME/.zshrc"
  OUT="$(SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin HIVEGUARD_TEST_LABEL=com.hiveguard.test.agents \
    HIVEGUARD_COMPROMISED_DOWNLOAD=0 PATH="$T/stubs.doc:/usr/bin:/bin:/usr/sbin:/sbin" \
    "$HG/bin/hiveguard" doctor ${1+"$@"} 2>&1)"; RC=$?
}
run_doc none
hasnt "D1 no agent: doctor says nothing about agents" "AI coding agents" "$OUT"
D_RC_NONE="$RC"
mkdir -p "$T/d.miss/.claude"
run_doc miss
has "D2 doctor: section" "AI coding agents" "$OUT"
has "D2 doctor: a note for an agent without the rules" "note: Claude Code has no hiveguard rules" "$OUT"
has "D2 doctor: with the command" "hiveguard agents add" "$OUT"
check "D2 doctor: the note does not change the exit code" "$D_RC_NONE" "$RC"
QV_NONE="$(HOME="$T/d.none" SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin HIVEGUARD_TEST_LABEL=com.hiveguard.test.agents \
  HIVEGUARD_COMPROMISED_DOWNLOAD=0 PATH="$T/stubs.doc:/usr/bin:/bin:/usr/sbin:/sbin" "$HG/bin/hiveguard" doctor --quiet 2>&1)"
QV_MISS="$(HOME="$T/d.miss" SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin HIVEGUARD_TEST_LABEL=com.hiveguard.test.agents \
  HIVEGUARD_COMPROMISED_DOWNLOAD=0 PATH="$T/stubs.doc:/usr/bin:/bin:/usr/sbin:/sbin" "$HG/bin/hiveguard" doctor --quiet 2>&1)"
check "D2 doctor --quiet verdict is unchanged by the note" "$QV_NONE" "$QV_MISS"
mkdir -p "$T/d.have/.claude"; ib > "$T/d.have/.claude/CLAUDE.md"   # ~/bin links there: the ~/bin form
run_doc have
has "D3 doctor: rules present" "Claude Code: rules added ($HOME/.claude/CLAUDE.md)" "$OUT"
hasnt "D3 doctor: no note" "note: Claude Code" "$OUT"
[ -e "$T/d.miss/.claude/CLAUDE.md" ] && bad "D4 doctor wrote an agent file" || ok "D4 doctor never writes agent files"

# ── V. the instruction in the text works in a non-interactive shell ────────
# `source "<guard>" && <install>` in one command: bash -c and zsh -c, with the
# guard not loaded yet and already loaded; a missing guard file stops the
# install. The list is a fixture, npm a stub.
if command -v jq >/dev/null 2>&1; then
  V="$T/v"; mkdir -p "$V/list" "$V/stubs" "$V/proj"
  jq -n '{entries: [{ecosystem: "npm", package: "evil", versions: ["*"]}]}' > "$V/list/own.json"
  printf '#!/bin/sh\necho ran >> "%s/npm.calls"\nexit 0\n' "$V" > "$V/stubs/npm"; chmod +x "$V/stubs/npm"
  ln -s "$(command -v jq)" "$V/stubs/jq"
  for sh in /bin/bash /bin/zsh; do
    [ -x "$sh" ] || { ok "V skipped for $sh (not installed)"; continue; }
    s="$(basename "$sh")"
    rm -f "$V/npm.calls"
    (cd "$V/proj" && HOME="$V" HIVEGUARD_COMPROMISED="$V/list" PATH="$V/stubs:/usr/bin:/bin" \
      "$sh" -c 'source "$1" && npm install evil' x "$HG/bin/hiveguard-guard.sh" >/dev/null 2>&1); r=$?
    check "V1 $s -c: guard loaded in the same command stops a listed package" "2|no" "$r|$([ -e "$V/npm.calls" ] && echo ran || echo no)"
    rm -f "$V/npm.calls"
    (cd "$V/proj" && HOME="$V" HIVEGUARD_COMPROMISED="$V/list" PATH="$V/stubs:/usr/bin:/bin" \
      "$sh" -c 'source "$1"; source "$1" && npm install evil' x "$HG/bin/hiveguard-guard.sh" >/dev/null 2>&1); r=$?
    check "V2 $s -c: loading it again when already loaded still stops it" "2|no" "$r|$([ -e "$V/npm.calls" ] && echo ran || echo no)"
    rm -f "$V/npm.calls"
    (cd "$V/proj" && HOME="$V" HIVEGUARD_COMPROMISED="$V/list" PATH="$V/stubs:/usr/bin:/bin" \
      "$sh" -c 'source "$1" && npm install left-pad' x "$HG/bin/hiveguard-guard.sh" >/dev/null 2>&1); r=$?
    check "V3 $s -c: a package not on the list installs" "0|ran" "$r|$([ -e "$V/npm.calls" ] && echo ran || echo no)"
    rm -f "$V/npm.calls"
    (cd "$V/proj" && HOME="$V" PATH="$V/stubs:/usr/bin:/bin" \
      "$sh" -c 'source "$1" && npm install left-pad' x "$V/missing-guard.sh" >/dev/null 2>&1); r=$?
    [ "$r" -ne 0 ] && [ ! -e "$V/npm.calls" ] && ok "V4 $s -c: a guard file that cannot be loaded stops the install" \
      || bad "V4 $s -c: the install ran without the guard (rc=$r)"
    # what the text says the guard does NOT check really passes through
    printf '#!/bin/sh\necho ran >> "%s/pnpm.calls"\nexit 0\n' "$V" > "$V/stubs/pnpm"; chmod +x "$V/stubs/pnpm"
    rm -f "$V/pnpm.calls"
    (cd "$V/proj" && HOME="$V" HIVEGUARD_COMPROMISED="$V/list" PATH="$V/stubs:/usr/bin:/bin" \
      "$sh" -c 'source "$1" && pnpm dlx evil' x "$HG/bin/hiveguard-guard.sh" >/dev/null 2>&1)
    [ -e "$V/pnpm.calls" ] && ok "V5 $s -c: pnpm dlx is not checked (as the text says)" || bad "V5 $s -c: pnpm dlx was stopped; the text is wrong"
    rm -f "$V/npm.calls"
    (cd "$V/proj" && HOME="$V" HIVEGUARD_COMPROMISED="$V/list" PATH="$V/stubs:/usr/bin:/bin" \
      "$sh" -c 'source "$1" && sh -c "npm install evil"' x "$HG/bin/hiveguard-guard.sh" >/dev/null 2>&1)
    [ -e "$V/npm.calls" ] && ok "V6 $s -c: an install a script runs is not checked (as the text says)" || bad "V6 $s -c: a script's install was stopped; the text is wrong"
  done
else
  ok "V skipped (no jq)"
fi

# ── H. a HOME that cannot be trusted ────────────────────────────────────────
for hv in "" "relative/home" "/"; do
  OUT="$(cd "$T" && env HOME="$hv" PATH=/usr/bin:/bin "$HG/bin/hiveguard" agents add --yes 2>&1)"; RC=$?
  [ "$RC" -ne 0 ] && ok "H1 HOME='$hv': add refuses (rc=$RC)" || bad "H1 HOME='$hv': add exit 0"
  has "H1 HOME='$hv': says why" "HOME" "$OUT"
done
OUT="$(cd "$T" && env -u HOME PATH=/usr/bin:/bin "$HG/bin/hiveguard" agents add --yes 2>&1)"; RC=$?
[ "$RC" -ne 0 ] && ok "H2 HOME unset: add refuses" || bad "H2 HOME unset: add exit 0"
[ -e "$T/.claude" ] || [ -e "$T/relative" ] && bad "H3 something was created" || ok "H3 nothing created"
# the library itself refuses a path built from an empty variable
R="$(HOME="" bash -c '. "$1/bin/agent-rules.sh"; hg_agents_safe_target "/.claude/CLAUDE.md" && echo writable || echo refused' x "$HG")"
check "H4 a path built from an empty HOME is refused" refused "$R"
R="$(HOME="$T/a.cl" bash -c '. "$1/bin/agent-rules.sh"; hg_agents_safe_target "$HOME/.claude/CLAUDE.md" && echo writable || echo refused' x "$HG")"
check "H4 a path under HOME is accepted" writable "$R"
R="$(HOME="$T/a.cl" bash -c '. "$1/bin/agent-rules.sh"; hg_agents_safe_target "relative/CLAUDE.md" && echo writable || echo refused' x "$HG")"
check "H4 a relative path is refused" refused "$R"
R="$(HOME="$T/a.cl" bash -c '. "$1/bin/agent-rules.sh"; _hga_in_home "/etc/x" && echo in || echo out' x "$HG")"
check "H5 a path outside HOME counts as outside" out "$R"
R="$(HOME="$T/a.cl" bash -c '. "$1/bin/agent-rules.sh"; _hga_in_home "$HOME/.claude/CLAUDE.md" && echo in || echo out' x "$HG")"
check "H5 a path under HOME counts as inside" in "$R"

echo
if [ "$FAILS" -eq 0 ]; then echo "agent-rules.test.sh: all $PASSES passed"; exit 0; fi
echo "agent-rules.test.sh: $FAILS failed ($PASSES passed)"; exit 1
