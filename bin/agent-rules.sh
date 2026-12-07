# shellcheck shell=bash
# agent-rules.sh — hiveguard's rules for AI coding agents: which agents are on
# this machine, where each keeps its GLOBAL instructions, and adding,
# refreshing or removing hiveguard's marked block there. Sourced (not run) by
# install.sh, bin/agents (`hiveguard agents`) and doctor, so all three give
# the same answer. bash 3.2 compatible, safe under `set -euo pipefail`.
#
# The rules text is share/agent-rules.md (one source); @GUARD@ and
# @HIVEGUARD@ in it become the guard file and the hiveguard command of this
# install. The rules are a request to the agent, not an enforcement: the
# shell guard is the protection.
#
# Agents (only paths their official docs give, fetched 7 Dec 2026). An agent
# counts as present only when its folder exists; that folder is never created.
#   block at the end of one file:
#     Claude Code  $CLAUDE_CONFIG_DIR or ~/.claude → CLAUDE.md
#     Codex        $CODEX_HOME or ~/.codex → AGENTS.md, or AGENTS.override.md
#                  when that exists and is not empty (Codex then reads it)
#     Gemini CLI   ($GEMINI_CLI_HOME or ~)/.gemini → GEMINI.md
#     Copilot CLI  $COPILOT_HOME or ~/.copilot → copilot-instructions.md
#     Amp          ~/.config/amp/AGENTS.md
#     OpenCode     ~/.config/opencode/AGENTS.md, but only when that file
#                  exists (or OPENCODE_DISABLE_CLAUDE_CODE_PROMPT=1): without
#                  it OpenCode reads ~/.claude/CLAUDE.md, and creating it would
#                  switch that off, so hiveguard writes none
#     Zed          ~/.config/zed/AGENTS.md
#     Junie        ~/.junie/AGENTS.md
#     Goose        ~/.config/goose/.goosehints (plain text: `#` marker lines)
#   a file of hiveguard's own in a rules folder (no other file touched):
#     Kiro         ~/.kiro/steering/hiveguard.md
#     Roo Code     ~/.roo/rules/hiveguard.md
#     Cline        ~/Documents/Cline/Rules/hiveguard.md when that folder
#                  exists, else ~/.cline/rules/hiveguard.md
#   paste-only (their docs give no stable file; the text is shown instead):
#     Cursor (~/.cursor), Windsurf (~/.windsurf, ~/.codeium/windsurf),
#     Aider (~/.aider.conf.yml), Continue (~/.continue)
#
# The block: a start line carrying the text's version, the text, an end line.
# Markdown: <!-- >>> hiveguard agent rules v3 >>> --> … <!-- <<< hiveguard
# agent rules <<< -->. A start line ending in "(line break added above)"
# records that the file lacked a final newline and one was added, so remove
# gives back the exact original bytes. Only the bytes between (and including)
# the two marker lines are ever rewritten.
#
# Which block counts: marker lines at the start of a line, outside fenced
# code blocks (``` or ~~~, indented or not), so an example the user quotes is
# never taken for the real block. Exactly one block may exist; two or more,
# a start line without its end line, or a file ending inside an open fence:
# nothing is touched, and the run says so.
#
# Versions: a block of an OLDER version is refreshed (in every mode, the
# installer's update included). A NEWER one is never touched. The same
# version with a different text (edited by hand, or written by another
# hiveguard install on this machine with other paths) is left alone, except
# by `hiveguard agents add` on a terminal after a yes to its own question, so
# two installs never flip each other's block.
#
# Where hiveguard writes: a regular file the user owns (a link is followed;
# a link to nothing is refused), under $HOME. A file outside $HOME (an
# agent's variable, or a link, leads there) is written only after an
# explicit yes on a terminal to a question that says so (default no).
# A rewrite is atomic: a temporary copy next to the real file (the link's
# target), same permissions, its size checked, then moved over the file; on
# any failure the file is unchanged and the copy's path is printed. Adding a
# block to the end is one append of a prepared copy; if it stops part way,
# the run names the exact lines to delete.
#
# HIVEGUARD_AGENTS_TEST_FAULT (mv | short | short-append) is a test seam that
# makes one step fail on purpose. Do not set it yourself.

HG_AGENTS_VERSION=3
HG_AGENTS_REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HG_AGENTS_REASSURE="None of your existing rules are deleted or changed: hiveguard's rules are added at the end, between two marker lines, and you can remove them by deleting that block (or with: hiveguard agents remove)."
HG_AGENTS_HONEST="These rules are a request to the agent, not an enforcement: the shell guard is the protection."
HG_AGENTS_IDS="claude codex gemini copilot amp opencode zed junie goose kiro roo cline cursor windsurf aider continue"
HG_AGENTS_TAB="$(printf '\t')"
HG_AGENTS_ERR=""

_hga_tty() { [ -t 1 ]; }
_hga_say()  { if _hga_tty; then printf '\033[1m▸ %s\033[0m\n' "$1"; else printf '▸ %s\n' "$1"; fi; }
_hga_ok()   { if _hga_tty; then printf '  \033[32m✓ %s\033[0m\n' "$1"; else printf '  ✓ %s\n' "$1"; fi; }
_hga_warn() { if _hga_tty; then printf '  \033[33m! %s\033[0m\n' "$1"; else printf '  ! %s\n' "$1"; fi; }
_hga_line() { printf '  %s\n' "$1"; }

# The reassurance for an agent that gets a file of hiveguard's own.
_hga_reassure_own() {
  printf "None of your existing rules are deleted or changed: hiveguard's rules go into a new file of their own, %s; delete that file (or run: hiveguard agents remove) to remove them." "$1"
}

# The test seam acts only when HOME resolves into a temp area (as the test
# suite's sandbox does); set by accident anywhere else, it is ignored.
_hga_fault() {
  [ -n "${HIVEGUARD_AGENTS_TEST_FAULT:-}" ] && [ "$HIVEGUARD_AGENTS_TEST_FAULT" = "$1" ] || return 1
  local hp
  hp="$(cd -P "${HOME:-/nonexistent}" 2>/dev/null && pwd -P)" || return 1
  case "$hp" in /tmp/?*|/private/tmp/?*|/var/folders/?*|/private/var/folders/?*) return 0 ;; esac
  return 1
}
_hga_size() { wc -c < "$1" 2>/dev/null | tr -d ' '; }
# GNU first: GNU `stat -f` means the file system and would print nonsense.
_hga_mode() { stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1" 2>/dev/null; }

# Is HOME usable? Non-empty, absolute, not "/", an existing folder. Every
# path hiveguard writes is built from it (or from an absolute agent variable),
# so an unset or empty HOME must never turn "$HOME/.claude" into "/.claude".
hg_agents_home_ok() {
  case "${HOME:-}" in
    /) return 1 ;;
    /*) [ -d "$HOME" ] ;;
    *) return 1 ;;
  esac
}

# May $1 be written? Only with a usable HOME, and only an absolute path.
hg_agents_safe_target() {
  hg_agents_home_ok || return 1
  case "$1" in
    /*) return 0 ;;
    *) return 1 ;;
  esac
}

# The file path $1 really names: links followed (at most 20), the folder
# resolved. A path that does not exist yet: its folder (or that folder's
# parent, for a rules folder still to be made) resolved. Non-zero for a link
# to nothing or a loop.
_hga_resolve() {
  local p="$1" t n=0 d
  while [ -L "$p" ]; do
    [ "$n" -lt 20 ] || return 1
    t="$(readlink "$p")" || return 1
    case "$t" in /*) p="$t" ;; *) p="$(dirname "$p")/$t" ;; esac
    n=$((n + 1))
  done
  [ "$n" -gt 0 ] && [ ! -e "$p" ] && return 1
  if d="$(cd -P "$(dirname "$p")" 2>/dev/null && pwd -P)"; then
    printf '%s/%s\n' "$d" "$(basename "$p")"
  else
    d="$(cd -P "$(dirname "$(dirname "$p")")" 2>/dev/null && pwd -P)" || return 1
    printf '%s/%s/%s\n' "$d" "$(basename "$(dirname "$p")")" "$(basename "$p")"
  fi
}

# Is path $1 (resolved or as listed) inside HOME? Both HOME as set and HOME
# with its links resolved count.
_hga_in_home() {
  local h="${HOME%/}" hp
  hp="$(cd -P "$h" 2>/dev/null && pwd -P)" || hp="$h"
  case "$1" in "$h"/*|"$hp"/*) return 0 ;; esac
  return 1
}

# Does target $1 lie outside HOME, as listed or once its links are followed?
_hga_outside() {
  local r
  _hga_in_home "$1" || return 0
  r="$(_hga_resolve "$1")" || return 1
  _hga_in_home "$r" && return 1
  return 0
}

# An agent's folder from its variable ($1, may be empty) or the default ($2).
# A relative value is not used (prints nothing).
_hga_dir() {
  case "$1" in
    "") printf '%s' "$2" ;;
    /*) printf '%s' "${1%/}" ;;
    *) ;;
  esac
}

# Can $1 stand inside "…" in a shell command as it is? Not with ", $, `, \
# or a line break: the agent's shell would read them.
_hga_plain_path() {
  case "$1" in *'"'*|*'$'*|*'`'*|*'\'*) return 1 ;; esac
  case "$1" in *"
"*) return 1 ;; esac
  return 0
}

# Paths written into the text: the guard file and the hiveguard command of
# this install. Homebrew: the stable opt path (not the versioned Cellar one).
# A source install: ~/bin when the installer's links are there (written as
# the literal $HOME/bin/…), else the checkout's own files. Sets
# HG_AGENTS_PATHS_OK=0 when a real path holds a character a shell reads.
hg_agents_paths() {
  local r="$HG_AGENTS_REPO" prefix=""
  HG_AGENTS_PATHS_OK=1
  if [ -f "$r/VERSION" ] && grep -q '^method=brew$' "$r/VERSION" 2>/dev/null; then
    case "$r" in
      */Cellar/hiveguard/*/libexec) prefix="${r%%/Cellar/hiveguard/*}" ;;
      */opt/hiveguard/libexec) prefix="${r%/opt/hiveguard/libexec}" ;;
    esac
  fi
  if [ -n "$prefix" ]; then
    HG_AGENTS_GUARD="$prefix/opt/hiveguard/libexec/bin/hiveguard-guard.sh"
    HG_AGENTS_CMD="$prefix/bin/hiveguard"
  else
    # shellcheck disable=SC2016  # written literally: the agent's shell expands $HOME
    if hg_agents_home_ok && [ -e "$HOME/bin/hiveguard-guard.sh" ]; then HG_AGENTS_GUARD='$HOME/bin/hiveguard-guard.sh'
    else HG_AGENTS_GUARD="$r/bin/hiveguard-guard.sh"; fi
    # shellcheck disable=SC2016
    if hg_agents_home_ok && [ -e "$HOME/bin/hiveguard" ]; then HG_AGENTS_CMD='$HOME/bin/hiveguard'
    else HG_AGENTS_CMD="$r/bin/hiveguard"; fi
  fi
  # shellcheck disable=SC2016
  case "$HG_AGENTS_GUARD" in '$HOME/bin/hiveguard-guard.sh') ;; *) _hga_plain_path "$HG_AGENTS_GUARD" || HG_AGENTS_PATHS_OK=0 ;; esac
  # shellcheck disable=SC2016
  case "$HG_AGENTS_CMD" in '$HOME/bin/hiveguard') ;; *) _hga_plain_path "$HG_AGENTS_CMD" || HG_AGENTS_PATHS_OK=0 ;; esac
  return 0
}

# The line shown when the paths cannot go into the text.
hg_agents_unsafe_line() {
  printf "hiveguard's folder (%s) contains a character that a shell reads specially (\", \$, \`, \\\\ or a line break), so hiveguard writes its rules into no agent's file: paste the text yourself (hiveguard agents text) and put in the path of hiveguard-guard.sh by hand." "$HG_AGENTS_REPO"
}

# The rules text, placeholders filled in (literal replacement through
# ENVIRON: awk -v would read backslashes). With paths a shell would read
# specially, placeholders stand in their place.
hg_agents_text() {
  local g c
  hg_agents_paths
  g="$HG_AGENTS_GUARD"; c="$HG_AGENTS_CMD"
  if [ "$HG_AGENTS_PATHS_OK" != 1 ]; then g="<path of hiveguard-guard.sh>"; c="<path of the hiveguard command>"; fi
  HGA_G="$g" HGA_C="$c" awk '
    function rep(s, from, to,   out, i) {
      out = ""
      while ((i = index(s, from)) > 0) { out = out substr(s, 1, i - 1) to; s = substr(s, i + length(from)) }
      return out s
    }
    { print rep(rep($0, "@GUARD@", ENVIRON["HGA_G"]), "@HIVEGUARD@", ENVIRON["HGA_C"]) }' "$HG_AGENTS_REPO/share/agent-rules.md"
}

# Marker lines. $1 = md | plain, $2 = 1 when a line break was added before.
_hga_begin() {
  local tail=""
  [ "${2:-0}" = 1 ] && tail=" (line break added above)"
  if [ "$1" = plain ]; then printf '# >>> hiveguard agent rules v%s >>>%s\n' "$HG_AGENTS_VERSION" "$tail"
  else printf '<!-- >>> hiveguard agent rules v%s >>>%s -->\n' "$HG_AGENTS_VERSION" "$tail"; fi
}
_hga_end() {
  if [ "$1" = plain ]; then printf '# <<< hiveguard agent rules <<<\n'
  else printf '<!-- <<< hiveguard agent rules <<< -->\n'; fi
}
# The whole block: $1 = style, $2 = line break added (0|1).
hg_agents_block() { _hga_begin "$1" "${2:-0}"; hg_agents_text; _hga_end "$1"; }

# Where is hiveguard's block in file $1? Prints one of
#   none                 no block
#   fence                no block, and the file ends inside an open code fence
#   half <start> <last>  a start line without its end line (lines start–last)
#   dup <count>          more than one block
#   <start> <end> <lf> <version>
# Markers inside fenced code blocks do not count; a CRLF line counts.
_hga_find() {
  LC_ALL=C awk '
    # a start line: no version, or v and 1 to 6 digits (a longer number is
    # not hiveguard'\''s line: it stays the user'\''s text)
    function isb(t,   r) {
      if (substr(t, 1, 30) == "<!-- >>> hiveguard agent rules") r = substr(t, 31)
      else if (substr(t, 1, 27) == "# >>> hiveguard agent rules") r = substr(t, 28)
      else return 0
      if (r ~ /^ >>>/) return 1
      if (r !~ /^ v[0-9]+ >>>/) return 0
      return (index(r, " >>>") - 3) <= 6
    }
    function ise(t) { return t == "<!-- <<< hiveguard agent rules <<< -->" || t == "# <<< hiveguard agent rules <<<" }
    function run(u, c,   k) { k = 0; while (substr(u, k + 1, 1) == c) k++; return k }
    function begin(t) {
      open = 1; ob = NR; olf = (index(t, "(line break added above)") > 0) ? 1 : 0; ov = 0
      if (match(t, / v[0-9]+ /)) ov = substr(t, RSTART + 2, RLENGTH - 3) + 0
    }
    {
      t = $0; sub(/\r$/, "", t)
      if (open) {
        if (ise(t)) { n++; B = ob; E = NR; LF = olf; V = ov; open = 0 }
        else if (isb(t)) { if (!hb) { hb = ob; hl = NR - 1 }; begin(t) }
        next
      }
      u = t; sub(/^[ \t]+/, "", u)
      if (fc != "") {
        if (substr(u, 1, 1) == fc && run(u, fc) >= fl && substr(u, run(u, fc) + 1) ~ /^[ \t]*$/) fc = ""
        next
      }
      if (substr(u, 1, 3) == "```" || substr(u, 1, 3) == "~~~") { fc = substr(u, 1, 1); fl = run(u, fc); next }
      if (isb(t)) begin(t)
    }
    END {
      if (open && !hb) { hb = ob; hl = NR }
      if (hb) print "half " hb " " hl
      else if (n > 1) print "dup " n
      else if (n == 1) print B " " E " " LF " " V
      else if (fc != "") print "fence"
      else print "none"
    }' "$1" 2>/dev/null || echo none
}

# The present agents, one per line, tab-separated:
#   id  name  kind  target  style  note
# kind: file (block at the end) | own (hiveguard's own file) | paste |
# via (OpenCode reading Claude Code's file; target = that file). "-" = empty.
hg_agents_list() {
  hg_agents_home_ok || return 0
  local h="$HOME" d f
  d="$(_hga_dir "${CLAUDE_CONFIG_DIR:-}" "$h/.claude")"
  [ -n "$d" ] && [ -d "$d" ] && _hga_row claude "Claude Code" file "$d/CLAUDE.md"
  d="$(_hga_dir "${CODEX_HOME:-}" "$h/.codex")"
  if [ -n "$d" ] && [ -d "$d" ]; then
    if [ -s "$d/AGENTS.override.md" ]; then
      _hga_row codex Codex file "$d/AGENTS.override.md" md "Codex reads AGENTS.override.md instead of AGENTS.md while it is not empty, so the rules go there."
    else _hga_row codex Codex file "$d/AGENTS.md"; fi
  fi
  d="$(_hga_dir "${GEMINI_CLI_HOME:-}" "$h")"
  [ -n "$d" ] && [ -d "$d/.gemini" ] && _hga_row gemini "Gemini CLI" file "$d/.gemini/GEMINI.md"
  d="$(_hga_dir "${COPILOT_HOME:-}" "$h/.copilot")"
  [ -n "$d" ] && [ -d "$d" ] && _hga_row copilot "Copilot CLI" file "$d/copilot-instructions.md"
  [ -d "$h/.config/amp" ] && _hga_row amp Amp file "$h/.config/amp/AGENTS.md"
  if [ -d "$h/.config/opencode" ]; then
    f="$h/.config/opencode/AGENTS.md"
    if [ -e "$f" ] || [ -L "$f" ] || [ "${OPENCODE_DISABLE_CLAUDE_CODE_PROMPT:-}" = 1 ]; then _hga_row opencode OpenCode file "$f"
    else _hga_row opencode OpenCode via "$h/.claude/CLAUDE.md" md "$f"; fi
  fi
  [ -d "$h/.config/zed" ] && _hga_row zed Zed file "$h/.config/zed/AGENTS.md"
  [ -d "$h/.junie" ] && _hga_row junie Junie file "$h/.junie/AGENTS.md"
  [ -d "$h/.config/goose" ] && _hga_row goose Goose file "$h/.config/goose/.goosehints" plain
  [ -d "$h/.kiro" ] && _hga_row kiro Kiro own "$h/.kiro/steering/hiveguard.md"
  [ -d "$h/.roo" ] && _hga_row roo "Roo Code" own "$h/.roo/rules/hiveguard.md"
  if [ -d "$h/Documents/Cline/Rules" ]; then _hga_row cline Cline own "$h/Documents/Cline/Rules/hiveguard.md"
  elif [ -d "$h/.cline" ]; then _hga_row cline Cline own "$h/.cline/rules/hiveguard.md"; fi
  [ -d "$h/.cursor" ] && _hga_row cursor Cursor paste -
  if [ -d "$h/.windsurf" ] || [ -d "$h/.codeium/windsurf" ]; then _hga_row windsurf Windsurf paste -; fi
  [ -f "$h/.aider.conf.yml" ] && _hga_row aider Aider paste -
  [ -d "$h/.continue" ] && _hga_row continue Continue paste -
  return 0
}

_hga_row() { printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "${5:-md}" "${6:--}"; }

# Other files an agent may hold an older block in (for remove): Codex's
# other instructions file, Cline's other rules folder.
hg_agents_alt() {
  case "$1" in
    codex)
      case "$2" in
        */AGENTS.override.md) printf '%s\n' "${2%/*}/AGENTS.md" ;;
        *) printf '%s\n' "${2%/*}/AGENTS.override.md" ;;
      esac ;;
    cline)
      if [ "$2" = "$HOME/Documents/Cline/Rules/hiveguard.md" ]; then printf '%s\n' "$HOME/.cline/rules/hiveguard.md"
      else printf '%s\n' "$HOME/Documents/Cline/Rules/hiveguard.md"; fi ;;
  esac
  return 0
}

# State of target $1 (style $2, kind $3):
#   absent | missing (no block) | current | older | newer | edited (same
#   version, other text) | half | dup | fence (ends in an open code fence) |
#   foreign (an own file that is not hiveguard's) | notfile | dangling (a
#   link to nothing) | notmine (another user's file)
hg_agents_state() {
  local f="$1" style="$2" kind="$3" pos b e lf v
  if [ -L "$f" ] && [ ! -e "$f" ]; then echo dangling; return 0; fi
  [ -e "$f" ] || { echo absent; return 0; }
  [ -f "$f" ] || { echo notfile; return 0; }
  [ -O "$f" ] || { echo notmine; return 0; }
  pos="$(_hga_find "$f")"
  case "$pos" in
    none|fence)
      if [ "$kind" = own ] && [ -s "$f" ]; then echo foreign
      elif [ "$pos" = fence ]; then echo fence
      else echo missing; fi
      return 0 ;;
    half*) echo half; return 0 ;;
    dup*) echo dup; return 0 ;;
  esac
  # shellcheck disable=SC2086  # four numbers
  set -- $pos; b="$1"; e="$2"; lf="$3"; v="$4"
  if [ "$v" -gt "$HG_AGENTS_VERSION" ]; then echo newer
  elif [ "$v" -lt "$HG_AGENTS_VERSION" ]; then echo older
  elif [ "$(LC_ALL=C awk -v b="$b" -v e="$e" 'NR >= b && NR <= e' "$f"; printf x)" = "$(hg_agents_block "$style" "$lf"; printf x)" ]; then echo current
  else echo edited; fi
}

# The version number of the block in $1 (for messages).
_hga_version() { local pos; pos="$(_hga_find "$1")"; set -- $pos; printf '%s' "${4:-?}"; }
# "lines a–b" of a half block in $1.
_hga_half_lines() { local pos; pos="$(_hga_find "$1")"; set -- $pos; printf 'lines %s–%s' "${2:-?}" "${3:-?}"; }

# _hga_commit TMP REAL EXPECTED — move the prepared copy TMP over the real
# file REAL (both in one folder) after checking its size and giving it REAL's
# permissions. On failure REAL is unchanged; HG_AGENTS_ERR says why and
# names TMP, which is kept.
_hga_commit() {
  local tmp="$1" real="$2" want="$3" got m
  _hga_fault short && : > "$tmp"
  got="$(_hga_size "$tmp")"
  if [ "$got" != "$want" ]; then
    HG_AGENTS_ERR="the prepared copy has ${got:-?} bytes where $want were expected; hiveguard's prepared copy is left at $tmp"; return 1
  fi
  if [ -e "$real" ]; then
    m="$(_hga_mode "$real")"
    if [ -z "$m" ] || ! chmod "$m" "$tmp" 2>/dev/null; then
      HG_AGENTS_ERR="its permissions could not be copied; hiveguard's prepared copy is left at $tmp"; return 1
    fi
  else
    chmod 644 "$tmp" 2>/dev/null || { HG_AGENTS_ERR="the new file's permissions could not be set; hiveguard's prepared copy is left at $tmp"; return 1; }
  fi
  if _hga_fault mv || ! mv -f "$tmp" "$real" 2>/dev/null; then
    HG_AGENTS_ERR="the prepared copy could not be moved into place; hiveguard's prepared copy is left at $tmp"; return 1
  fi
  return 0
}

# The first $2 - 1 lines of file $1, byte for byte (nothing for $2 = 1:
# `head -n 0` is refused by some heads).
_hga_lines_before() {
  [ "$2" -gt 1 ] || return 0
  LC_ALL=C head -n "$(($2 - 1))" "$1"
}

# A temporary file next to REAL (prints its path).
_hga_tmp_beside() { mktemp "$(dirname "$1")/.hiveguard-agents.XXXXXX" 2>/dev/null; }

# _hga_rewrite REAL STYLE B E LF MODE — the file REAL with lines B–E (the
# block) replaced: MODE new → the current block; MODE cut → nothing (and a
# line break hiveguard added taken back). Atomic; see _hga_commit.
# The parts are cut with byte-exact tools (head -n, tail -n +N, head -c under
# LC_ALL=C: NUL bytes and invalid UTF-8 pass unchanged), and the expected size
# is worked out separately: the original size minus the block's bytes (from
# tail), plus the new block's bytes.
_hga_rewrite() {
  local real="$1" style="$2" b="$3" e="$4" lf="$5" how="$6" tmp from after bs ns want total
  tmp="$(_hga_tmp_beside "$real")" || { HG_AGENTS_ERR="no temporary copy could be made in $(dirname "$real")"; return 1; }
  total="$(_hga_size "$real")"
  from="$(LC_ALL=C tail -n +"$b" "$real" | wc -c | tr -d ' ')"
  after="$(LC_ALL=C tail -n +"$((e + 1))" "$real" | wc -c | tr -d ' ')"
  bs=$((from - after))
  if [ "$how" = new ]; then
    ns="$(hg_agents_block "$style" "$lf" | wc -c | tr -d ' ')"
    want=$((total - bs + ns))
    { _hga_lines_before "$real" "$b" && hg_agents_block "$style" "$lf" && LC_ALL=C tail -n +"$((e + 1))" "$real"; } > "$tmp" 2>/dev/null \
      || { HG_AGENTS_ERR="the copy could not be prepared; hiveguard's prepared copy is left at $tmp"; return 1; }
  else
    if [ "$lf" = 1 ] && [ "$after" = 0 ] && [ "$b" -gt 1 ]; then
      want=$((total - bs - 1))   # and the line break hiveguard added
      _hga_lines_before "$real" "$b" | LC_ALL=C head -c "$want" > "$tmp" 2>/dev/null \
        || { HG_AGENTS_ERR="the copy could not be prepared; hiveguard's prepared copy is left at $tmp"; return 1; }
    else
      want=$((total - bs))
      { _hga_lines_before "$real" "$b" && LC_ALL=C tail -n +"$((e + 1))" "$real"; } > "$tmp" 2>/dev/null \
        || { HG_AGENTS_ERR="the copy could not be prepared; hiveguard's prepared copy is left at $tmp"; return 1; }
    fi
  fi
  # the file must not have changed while the copy was made
  [ "$(_hga_size "$real")" = "$total" ] || { HG_AGENTS_ERR="the file changed while hiveguard read it; hiveguard's prepared copy is left at $tmp"; return 1; }
  _hga_commit "$tmp" "$real" "$want"
}

# Add (or rewrite) the block. $1 target, $2 style, $3 kind, $4 state
# (absent | missing | older | edited). Sets HG_AGENTS_DID: added | created |
# refreshed. Non-zero when it could not (HG_AGENTS_ERR says why; the file is
# unchanged unless an append stopped part way, which HG_AGENTS_ERR names).
hg_agents_write() {
  local f="$1" style="$2" kind="$3" st="$4" real dir lead=0 tmp pos b e lf os ts ns start last
  HG_AGENTS_ERR=""
  hg_agents_safe_target "$f" || { HG_AGENTS_ERR="the path is not usable"; return 1; }
  real="$(_hga_resolve "$f")" || { HG_AGENTS_ERR="it is a link to a file that does not exist"; return 1; }
  dir="$(dirname "$real")"
  case "$st" in
    absent)
      if [ ! -d "$dir" ]; then
        # only a rules folder inside an agent folder that exists
        [ "$kind" = own ] && [ -d "$(dirname "$dir")" ] || { HG_AGENTS_ERR="its folder does not exist"; return 1; }
        mkdir "$dir" 2>/dev/null || { HG_AGENTS_ERR="the folder $dir could not be made"; return 1; }
      fi
      tmp="$(_hga_tmp_beside "$real")" || { HG_AGENTS_ERR="no file can be made in $dir"; return 1; }
      hg_agents_block "$style" 0 > "$tmp" 2>/dev/null || { HG_AGENTS_ERR="the copy could not be prepared; hiveguard's prepared copy is left at $tmp"; return 1; }
      _hga_commit "$tmp" "$real" "$(hg_agents_block "$style" 0 | wc -c | tr -d ' ')" || return 1
      HG_AGENTS_DID=created ;;
    missing)
      [ -w "$real" ] || { HG_AGENTS_ERR="it is not writable"; return 1; }
      # no final line break (a last byte that is NUL counts too: count lines,
      # do not compare the byte as a string)
      if [ -s "$real" ] && [ "$(tail -c1 "$real" 2>/dev/null | wc -l | tr -d ' ')" = 0 ]; then lead=1; fi
      tmp="$(mktemp "${TMPDIR:-/tmp}/hiveguard-agents.XXXXXX" 2>/dev/null)" || { HG_AGENTS_ERR="no temporary file could be made"; return 1; }
      { if [ "$lead" = 1 ]; then printf '\n'; fi; hg_agents_block "$style" "$lead"; } > "$tmp" 2>/dev/null \
        || { rm -f "$tmp"; HG_AGENTS_ERR="the block could not be prepared; nothing was changed"; return 1; }
      os="$(_hga_size "$real")"; ts="$(_hga_size "$tmp")"
      start=$(( $(wc -l < "$real" | tr -d ' ') + 1 + lead ))
      # one append of the prepared block (a single write for a text this size)
      if _hga_fault short-append; then head -c "$((ts / 2))" "$tmp" >> "$real" 2>/dev/null
      else cat "$tmp" >> "$real" 2>/dev/null; fi
      rm -f "$tmp"
      ns="$(_hga_size "$real")"
      if [ "$ns" != "$((os + ts))" ]; then
        if [ "$ns" = "$os" ]; then HG_AGENTS_ERR="nothing could be appended; nothing was changed"; return 1; fi
        last="$(awk 'END { print NR }' "$real")"
        HG_AGENTS_ERR="writing stopped part way: lines ${start}–${last} of $f are an incomplete copy of hiveguard's rules; delete them to undo"
        [ "$lead" = 1 ] && HG_AGENTS_ERR="$HG_AGENTS_ERR (and the line break hiveguard added at the end of line $((start - 1)))"
        return 1
      fi
      HG_AGENTS_DID=added ;;
    older|edited)
      [ -w "$real" ] || { HG_AGENTS_ERR="it is not writable"; return 1; }
      pos="$(_hga_find "$real")"
      # shellcheck disable=SC2086
      set -- $pos; b="${1:-}"; e="${2:-}"; lf="${3:-}"
      case "$b:$e:$lf" in
        *[!0-9:]*|:*|*::*|*:) HG_AGENTS_ERR="the file changed meanwhile; nothing was written"; return 1 ;;
      esac
      _hga_rewrite "$real" "$style" "$b" "$e" "$lf" new || return 1
      HG_AGENTS_DID=refreshed ;;
    *) HG_AGENTS_ERR="its state is $st"; return 1 ;;
  esac
  [ "$(hg_agents_state "$f" "$style" "$kind")" = current ] || { HG_AGENTS_ERR="the written block could not be read back"; return 1; }
}

# Remove the block from $1 (kind $2): the bytes before and after it are kept;
# a line break hiveguard added is taken back; hiveguard's own file, empty
# after that, is deleted. Atomic; non-zero when it could not (HG_AGENTS_ERR).
hg_agents_unwrite() {
  local f="$1" kind="$2" real pos b e lf
  HG_AGENTS_ERR=""
  hg_agents_safe_target "$f" || { HG_AGENTS_ERR="the path is not usable"; return 1; }
  real="$(_hga_resolve "$f")" || { HG_AGENTS_ERR="it is a link to a file that does not exist"; return 1; }
  [ -w "$real" ] || { HG_AGENTS_ERR="it is not writable"; return 1; }
  pos="$(_hga_find "$real")"
  # shellcheck disable=SC2086
  set -- $pos; b="$1"; e="${2:-}"; lf="${3:-0}"
  case "$b" in ''|*[!0-9]*) HG_AGENTS_ERR="no single complete block was found"; return 1 ;; esac
  if [ "$kind" = own ] && [ "$b" = 1 ] && [ "$(tail -n +"$((e + 1))" "$real" | wc -c | tr -d ' ')" = 0 ]; then
    rm -f "$f" 2>/dev/null || { HG_AGENTS_ERR="the file could not be deleted"; return 1; }
    return 0
  fi
  _hga_rewrite "$real" md "$b" "$e" "$lf" cut
}

# One status line per present agent (for `hiveguard agents` and doctor):
# prints "<level>\t<text>", level = have | lack | paste | warn.
hg_agents_report() {
  local id name kind target style note st
  while IFS="$HG_AGENTS_TAB" read -r id name kind target style note; do
    [ -n "$id" ] || continue
    case "$kind" in
      paste) printf 'paste\t%s: hiveguard cannot add rules to it by itself; paste the text into its own rules settings (hiveguard agents text prints it)\n' "$name"; continue ;;
      via)
        if [ "$(hg_agents_state "$target" md file)" = current ]; then printf 'have\t%s: rules added (through %s: OpenCode reads it while it has no AGENTS.md of its own)\n' "$name" "$target"
        else printf 'lack\t%s: no hiveguard rules yet (%s)\n' "$name" "$(_hga_via_advice "$target" "$note")"; fi
        continue ;;
    esac
    st="$(hg_agents_state "$target" "$style" "$kind")"
    case "$st" in
      current)  printf 'have\t%s: rules added (%s)\n' "$name" "$target" ;;
      newer)    printf 'have\t%s: rules from a newer hiveguard (v%s) in %s; left alone\n' "$name" "$(_hga_version "$target")" "$target" ;;
      edited)   printf 'have\t%s: rules added (%s); their text differs from this hiveguard'\''s text (edited by hand, or written by another hiveguard install); hiveguard agents add on a terminal rewrites it after asking\n' "$name" "$target" ;;
      older)    printf 'lack\t%s: hiveguard rules in %s are outdated (v%s; hiveguard agents add refreshes them)\n' "$name" "$target" "$(_hga_version "$target")" ;;
      half)     printf 'warn\t%s: %s has hiveguard'\''s start line but no end line (%s); it is left alone (fix it by hand)\n' "$name" "$target" "$(_hga_half_lines "$target")" ;;
      dup)      printf 'warn\t%s: %s has more than one hiveguard block; it is left alone (keep one, delete the others)\n' "$name" "$target" ;;
      fence)    printf 'warn\t%s: %s ends inside a code block that is never closed (``` or ~~~); it is left alone\n' "$name" "$target" ;;
      foreign)  printf 'warn\t%s: %s exists and is not hiveguard'\''s; it is left alone\n' "$name" "$target" ;;
      notfile)  printf 'warn\t%s: %s is not a file; it is left alone\n' "$name" "$target" ;;
      dangling) printf 'warn\t%s: %s is a link to a file that does not exist; it is left alone\n' "$name" "$target" ;;
      notmine)  printf 'warn\t%s: %s belongs to another user; it is left alone\n' "$name" "$target" ;;
      *)        printf 'lack\t%s: no hiveguard rules yet (%s)\n' "$name" "$target" ;;
    esac
  done <<EOF
$(hg_agents_list)
EOF
}

# What to do for OpenCode when the file it falls back to lacks the rules.
# $1 = Claude Code's file, $2 = OpenCode's own AGENTS.md.
_hga_via_advice() {
  if [ -d "$(dirname "$1")" ]; then
    printf 'OpenCode reads %s while %s does not exist; add them there: hiveguard agents add claude' "$1" "$2"
  else
    printf 'OpenCode would read %s while %s does not exist, and there is none; to give OpenCode the rules, create %s (an empty file is enough), then run: hiveguard agents add opencode' "$1" "$2" "$2"
  fi
}

# Ask on the terminal (stdin). $1 = the question, $2 = the answer Enter gives
# (y | n). y/yes → yes; n/no → no; anything else is asked once more, then
# no. End of input → no, and sets HG_AGENTS_EOF=1.
_hga_ask() {
  local reply tries=0 dflt="${2:-y}"
  while [ "$tries" -lt 2 ]; do
    printf '%s' "$1"
    if ! IFS= read -r reply; then
      echo; HG_AGENTS_EOF=1; HG_AGENTS_WHY="no answer was read (end of input)"; return 1
    fi
    reply="${reply%$'\r'}"
    case "$reply" in
      "") [ "$dflt" = y ] && return 0; HG_AGENTS_WHY="no answer given; the default is no"; return 1 ;;
      y|Y|yes|Yes|YES) return 0 ;;
      n|N|no|No|NO) HG_AGENTS_WHY="you answered no"; return 1 ;;
    esac
    tries=$((tries + 1))
    [ "$tries" -lt 2 ] && echo "  Please answer y or n."
  done
  HG_AGENTS_WHY="the answer was neither yes nor no"
  return 1
}

# The text, indented, for showing.
_hga_show_text() { hg_agents_text | sed 's/^/      /'; }

# hg_agents_run MODE CALLER [ids…] — add the rules to the present agents.
#   MODE  ask (a terminal: one question per agent) | yes (no question) |
#         update (never adds; refreshes older blocks only) |
#         hint (no terminal: nothing added, one line saying how)
#   CALLER install | command
# An older block is refreshed in every mode (only between its markers); a
# block edited by hand is rewritten only by the command on a terminal, after
# a yes; a target outside HOME only after a yes on a terminal.
# Prints what it did; returns 1 when a write failed, else 0.
hg_agents_run() {
  local mode="$1" caller="$2"; shift 2
  local want=" ${*:-} " rows="" n=0 i id name kind target style note st
  local failed=0 shown=0 lacking="" pastes="" q dflt out
  HG_AGENTS_EOF=0
  # collect (a heredoc loop's stdin is not the terminal: answers come from it)
  local -a R_ID R_NAME R_KIND R_TARGET R_STYLE R_NOTE
  while IFS="$HG_AGENTS_TAB" read -r id name kind target style note; do
    [ -n "$id" ] || continue
    if [ "$want" != "  " ]; then case "$want" in *" $id "*) ;; *) continue ;; esac; fi
    R_ID[n]="$id"; R_NAME[n]="$name"; R_KIND[n]="$kind"; R_TARGET[n]="$target"
    R_STYLE[n]="$style"; R_NOTE[n]="$note"; n=$((n + 1))
  done <<EOF
$(hg_agents_list)
EOF
  [ "$n" -gt 0 ] || return 0

  hg_agents_paths
  if [ "$HG_AGENTS_PATHS_OK" != 1 ]; then
    _hga_warn "$(hg_agents_unsafe_line)"
    [ "$caller" = command ] && { echo; _hga_show_text; echo; }
    return 0
  fi

  if [ "$mode" = ask ]; then
    rows=""
    i=0; while [ "$i" -lt "$n" ]; do rows="$rows${rows:+, }${R_NAME[i]}"; i=$((i + 1)); done
    _hga_line "AI coding agents found: $rows."
    _hga_line "They run package installs in their own shell, which often does not load your"
    _hga_line "shell profile, so the shell guard may not be there. hiveguard can add a short"
    _hga_line "set of rules to each agent's global instructions, asking it to keep"
    _hga_line "hiveguard's checks on."
    _hga_line "$HG_AGENTS_HONEST"
    _hga_line "The text:"
    echo; _hga_show_text; echo
    shown=1
  fi

  i=0
  while [ "$i" -lt "$n" ]; do
    id="${R_ID[i]}"; name="${R_NAME[i]}"; kind="${R_KIND[i]}"; target="${R_TARGET[i]}"
    style="${R_STYLE[i]}"; note="${R_NOTE[i]}"; i=$((i + 1))
    case "$kind" in
      paste) pastes="$pastes${pastes:+, }$name"; continue ;;
      via)
        if [ "$(hg_agents_state "$target" md file)" = current ]; then
          _hga_ok "$name: it reads $target while it has no AGENTS.md of its own, so the rules reach it through that file (hiveguard creates no $note: OpenCode would then stop reading $target)"
        else
          _hga_line "$name: hiveguard creates no $note (OpenCode would then stop reading $target). $(_hga_via_advice "$target" "$note")."
          lacking="$lacking${lacking:+, }$name"
        fi
        continue ;;
    esac
    st="$(hg_agents_state "$target" "$style" "$kind")"
    out=0; _hga_outside "$target" && out=1
    case "$st" in
      current) _hga_ok "$name: hiveguard's rules are already there ($target)"; continue ;;
      newer) _hga_line "$name: $target has rules from a newer hiveguard (v$(_hga_version "$target"); this one writes v$HG_AGENTS_VERSION); they are left alone"; continue ;;
      half) _hga_warn "$name: $target has hiveguard's start line but no end line ($(_hga_half_lines "$target")); it is left alone (fix it by hand)"; continue ;;
      dup) _hga_warn "$name: $target has more than one hiveguard block; nothing is changed (keep one, delete the others)"; continue ;;
      fence) _hga_warn "$name: $target ends inside a code block that is never closed (\`\`\` or ~~~); a block added there would not count, so nothing is changed"; continue ;;
      foreign) _hga_warn "$name: $target exists and is not hiveguard's; it is left alone"; continue ;;
      dangling) _hga_warn "$name: $target is a link to a file that does not exist; it is left alone"; continue ;;
      notmine) _hga_warn "$name: $target belongs to another user; it is left alone"; continue ;;
      notfile) _hga_warn "$name: $target could not be written (it is not a file); nothing was changed"; failed=1; continue ;;
    esac
    # what may be written without a question, and what needs one
    q=""; dflt=y
    case "$st" in
      older)
        if [ "$out" = 1 ]; then q="Refresh hiveguard's block in $target, outside your home folder? [y/N] "; dflt=n; fi ;;
      edited)
        if [ "$mode:$caller" != ask:command ]; then
          _hga_line "$name: hiveguard's block in $target differs from this hiveguard's text (edited by hand, or written by another hiveguard install on this machine); it is left alone (hiveguard agents add rewrites it)"
          continue
        fi
        q="Rewrite hiveguard's block in $target with this hiveguard's text? [y/N] "; dflt=n ;;
      *)  # absent or missing: adding
        case "$mode" in update|hint) lacking="$lacking${lacking:+, }$name"; continue ;; esac
        if [ "$out" = 1 ]; then q="Add hiveguard's rules to $target, outside your home folder? [y/N] "; dflt=n
        elif [ "$mode" = ask ]; then q="Add hiveguard's rules to $target? [Y/n] "; fi ;;
    esac
    if [ -n "$q" ]; then
      if [ "$mode" != ask ] || [ "$HG_AGENTS_EOF" = 1 ]; then
        if [ "$out" = 1 ]; then
          _hga_line "$name: $target is outside your home folder; hiveguard writes there only after you confirm it on a terminal: hiveguard agents add $id"
        else _hga_line "$name: nothing was written (no answer could be read)"; fi
        [ "$st" = edited ] || lacking="$lacking${lacking:+, }$name"; continue
      fi
      echo
      _hga_line "$name: $target"
      [ "$note" != - ] && _hga_line "$note"
      if [ "$out" = 1 ]; then _hga_line "Note: $target is outside your home folder ($HOME); the agent's own variable, or a link, leads there."; fi
      if [ "$st" = edited ]; then
        _hga_line "The block there differs from this hiveguard's text: it was edited by hand, or written by another hiveguard install on this machine. Only the lines between its two marker lines would be replaced."
      elif [ "$kind" = own ]; then _hga_line "$(_hga_reassure_own "$target")"
      else _hga_line "$HG_AGENTS_REASSURE"; fi
      if ! _hga_ask "$q" "$dflt"; then
        _hga_line "$name: nothing was written ($HG_AGENTS_WHY)."
        [ "$st" = edited ] || lacking="$lacking${lacking:+, }$name"; continue
      fi
    fi
    if hg_agents_write "$target" "$style" "$kind" "$st"; then
      case "$HG_AGENTS_DID" in
        refreshed) _hga_ok "$name: hiveguard's rules refreshed in $target (only between its two marker lines)" ;;
        *) if [ "$kind" = own ]; then _hga_ok "$name: hiveguard's rules written to a file of its own, $target"
           else _hga_ok "$name: hiveguard's rules added to the end of $target"; fi ;;
      esac
    else
      _hga_warn "$name: $target could not be written ($HG_AGENTS_ERR)"
      failed=1; lacking="$lacking${lacking:+, }$name"
    fi
  done

  if [ -n "$pastes" ]; then
    _hga_line "$pastes: hiveguard does not write rules for this kind of app (its docs give no stable file for them). Paste the text into the app's own rules settings; hiveguard agents text prints it."
    if [ "$shown" = 0 ] && [ "$caller" = command ]; then echo; _hga_show_text; echo; fi
  fi
  if [ -n "$lacking" ]; then
    case "$mode:$caller" in
      update:*) _hga_line "Without hiveguard's rules: $lacking. Updates never add them; to add them: hiveguard agents add" ;;
      hint:install) _hga_line "Without hiveguard's rules: $lacking. Nothing was asked or written (no terminal); to add them: hiveguard agents add (or re-run the installer with --agent-rules)" ;;
      hint:command) _hga_line "Without hiveguard's rules: $lacking. There is no terminal, so nothing was asked or written; add --yes writes without asking: hiveguard agents add --yes" ;;
      *) _hga_line "Without hiveguard's rules: $lacking. To add them later: hiveguard agents add" ;;
    esac
  fi
  [ "$failed" -eq 0 ]
}

# The installer's step. $1 = 1 (--agent-rules), 0 (--no-agent-rules) or ""
# (ask on a terminal). Under `hiveguard update` it never asks and never adds.
# Never fails the install (a failed write is reported and the install goes on).
hg_agents_install() {
  local want="${1:-}" mode
  [ "$want" = 0 ] && return 0
  hg_agents_home_ok || return 0
  [ -n "$(hg_agents_list)" ] || return 0
  if [ "${HIVEGUARD_INSTALL_FROM_UPDATE:-0}" = 1 ]; then mode=update
  elif [ "$want" = 1 ]; then mode=yes
  elif { [ -t 0 ] && [ -t 1 ]; } || [ "${HIVEGUARD_INSTALL_ASSUME_TTY:-0}" = 1 ]; then mode=ask
  else mode=hint; fi
  _hga_say "AI coding agents (hiveguard's rules for them)"
  hg_agents_run "$mode" install || true
  return 0
}

# For doctor: one line per present agent, "ok\t<text>" or "note\t<text>".
hg_agents_doctor_lines() {
  local lvl msg
  while IFS="$HG_AGENTS_TAB" read -r lvl msg; do
    case "$lvl" in
      have) printf 'ok\t%s\n' "$msg" ;;
      lack) printf 'note\t%s\n' "$(printf '%s' "$msg" | sed 's/: no hiveguard rules yet/ has no hiveguard rules yet/')" ;;
      paste|warn) printf 'note\t%s\n' "$msg" ;;
    esac
  done <<EOF
$(hg_agents_report)
EOF
}
