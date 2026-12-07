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
# Markdown: <!-- >>> hiveguard agent rules v1 >>> --> … <!-- <<< hiveguard
# agent rules <<< -->. A start line ending in "(line break added above)"
# records that the file lacked a final newline and one was added, so remove
# gives back the exact original bytes. Only the bytes between (and including)
# the two marker lines are ever rewritten.

HG_AGENTS_VERSION=1
HG_AGENTS_REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HG_AGENTS_REASSURE="None of your existing rules are deleted or changed: hiveguard's rules are added at the end, between two marker lines, and you can remove them by deleting that block (or with: hiveguard agents remove)."
HG_AGENTS_HONEST="These rules are a request to the agent, not an enforcement: the shell guard is the protection."
HG_AGENTS_IDS="claude codex gemini copilot amp opencode zed junie goose kiro roo cline cursor windsurf aider continue"
HG_AGENTS_TAB="$(printf '\t')"

_hga_tty() { [ -t 1 ]; }
_hga_say()  { if _hga_tty; then printf '\033[1m▸ %s\033[0m\n' "$1"; else printf '▸ %s\n' "$1"; fi; }
_hga_ok()   { if _hga_tty; then printf '  \033[32m✓ %s\033[0m\n' "$1"; else printf '  ✓ %s\n' "$1"; fi; }
_hga_warn() { if _hga_tty; then printf '  \033[33m! %s\033[0m\n' "$1"; else printf '  ! %s\n' "$1"; fi; }
_hga_line() { printf '  %s\n' "$1"; }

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

# An agent's folder from its variable ($1, may be empty) or the default ($2).
# A relative value is not used (prints nothing).
_hga_dir() {
  case "$1" in
    "") printf '%s' "$2" ;;
    /*) printf '%s' "${1%/}" ;;
    *) ;;
  esac
}

# Paths written into the text: the guard file and the hiveguard command of
# this install. Homebrew: the stable opt path (not the versioned Cellar one).
# A source install: ~/bin when the installer's links are there, else the
# checkout's own files.
hg_agents_paths() {
  local r="$HG_AGENTS_REPO" prefix=""
  if [ -f "$r/VERSION" ] && grep -q '^method=brew$' "$r/VERSION" 2>/dev/null; then
    case "$r" in
      */Cellar/hiveguard/*/libexec) prefix="${r%%/Cellar/hiveguard/*}" ;;
      */opt/hiveguard/libexec) prefix="${r%/opt/hiveguard/libexec}" ;;
    esac
  fi
  if [ -n "$prefix" ]; then
    HG_AGENTS_GUARD="$prefix/opt/hiveguard/libexec/bin/hiveguard-guard.sh"
    HG_AGENTS_CMD="$prefix/bin/hiveguard"
    return 0
  fi
  # shellcheck disable=SC2016  # written literally: the agent's shell expands $HOME
  if hg_agents_home_ok && [ -e "$HOME/bin/hiveguard-guard.sh" ]; then HG_AGENTS_GUARD='$HOME/bin/hiveguard-guard.sh'
  else HG_AGENTS_GUARD="$r/bin/hiveguard-guard.sh"; fi
  # shellcheck disable=SC2016
  if hg_agents_home_ok && [ -e "$HOME/bin/hiveguard" ]; then HG_AGENTS_CMD='$HOME/bin/hiveguard'
  else HG_AGENTS_CMD="$r/bin/hiveguard"; fi
}

# The rules text, placeholders filled in (literal replacement, no regex).
hg_agents_text() {
  hg_agents_paths
  awk -v g="$HG_AGENTS_GUARD" -v c="$HG_AGENTS_CMD" '
    function rep(s, from, to,   out, i) {
      out = ""
      while ((i = index(s, from)) > 0) { out = out substr(s, 1, i - 1) to; s = substr(s, i + length(from)) }
      return out s
    }
    { print rep(rep($0, "@GUARD@", g), "@HIVEGUARD@", c) }' "$HG_AGENTS_REPO/share/agent-rules.md"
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

# Where is hiveguard's block in file $1? Prints "none", "half <start>", or
# "<start> <end> <lf>" (line numbers; lf = 1 when the start line says a line
# break was added). Any version counts; a CRLF line counts too.
_hga_find() {
  awk '
    { t = $0; sub(/\r$/, "", t) }
    b == 0 && (t ~ /^<!-- >>> hiveguard agent rules( v[0-9]+)? >>>/ || t ~ /^# >>> hiveguard agent rules( v[0-9]+)? >>>/) {
      b = NR; lf = (index(t, "(line break added above)") > 0) ? 1 : 0; next
    }
    b > 0 && (t == "<!-- <<< hiveguard agent rules <<< -->" || t == "# <<< hiveguard agent rules <<<") { e = NR; exit }
    END { if (b == 0) print "none"; else if (e == 0) print "half " b; else print b " " e " " lf }' "$1" 2>/dev/null || echo none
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

# State of target $1 (style $2, kind $3):
#   absent | missing (no block) | current | outdated | half | foreign
#   (an own file that is not hiveguard's) | notfile (a folder or other)
hg_agents_state() {
  local f="$1" style="$2" kind="$3" pos b e lf
  if [ -L "$f" ] && [ ! -e "$f" ]; then echo absent; return 0; fi
  [ -e "$f" ] || { echo absent; return 0; }
  [ -f "$f" ] || { echo notfile; return 0; }
  pos="$(_hga_find "$f")"
  case "$pos" in
    none) if [ "$kind" = own ] && [ -s "$f" ]; then echo foreign; else echo missing; fi; return 0 ;;
    half*) echo half; return 0 ;;
  esac
  set -- $pos; b="$1"; e="$2"; lf="$3"
  if [ "$(awk -v b="$b" -v e="$e" 'NR >= b && NR <= e' "$f"; printf x)" = "$(hg_agents_block "$style" "$lf"; printf x)" ]; then
    echo current
  else
    echo outdated
  fi
}

# Write the bytes of file $1 (a temp file) into $2 through any symlink, so the
# link, the inode and the mode stay. Non-zero when it cannot.
_hga_put() { cat "$1" > "$2" 2>/dev/null; }

# Add (or refresh) the block. $1 target, $2 style, $3 kind, $4 state.
# Sets HG_AGENTS_DID: added | created | refreshed. Non-zero when the file
# could not be written (nothing changed).
hg_agents_write() {
  local f="$1" style="$2" kind="$3" st="$4" dir lead=0 tmp pos b e lf rc
  hg_agents_safe_target "$f" || return 1
  dir="$(dirname "$f")"
  case "$st" in
    absent)
      if [ ! -d "$dir" ]; then
        # only a rules folder inside an agent folder that exists
        [ "$kind" = own ] && [ -d "$(dirname "$dir")" ] || return 1
        mkdir "$dir" 2>/dev/null || return 1
      fi
      if [ -L "$f" ]; then
        # a dangling link (dotfiles not checked out): create through it
        hg_agents_block "$style" 0 > "$f" 2>/dev/null || return 1
      else
        [ -w "$dir" ] || return 1
        ( umask 022; hg_agents_block "$style" 0 > "$f" ) 2>/dev/null || return 1
      fi
      HG_AGENTS_DID=created ;;
    missing)
      [ -w "$f" ] || return 1
      if [ -s "$f" ] && [ -n "$(tail -c1 "$f" 2>/dev/null)" ]; then lead=1; fi
      { [ "$lead" = 1 ] && printf '\n'; hg_agents_block "$style" "$lead"; } >> "$f" 2>/dev/null || return 1
      HG_AGENTS_DID=added ;;
    outdated)
      [ -w "$f" ] || return 1
      pos="$(_hga_find "$f")"; set -- $pos; b="$1"; e="$2"; lf="$3"
      tmp="$(mktemp "${TMPDIR:-/tmp}/hiveguard-agents.XXXXXX")" || return 1
      { awk -v b="$b" 'NR < b' "$f"; hg_agents_block "$style" "$lf"; tail -n +"$((e + 1))" "$f"; } > "$tmp" 2>/dev/null \
        && _hga_put "$tmp" "$f"; rc=$?
      rm -f "$tmp"; [ "$rc" -eq 0 ] || return 1
      HG_AGENTS_DID=refreshed ;;
    *) return 1 ;;
  esac
  [ "$(_hga_find "$f")" != none ]
}

# Remove the block from $1 (kind $2): the bytes before and after it are kept;
# a line break hiveguard added is taken back; hiveguard's own file, empty
# after that, is deleted. Non-zero when it could not be written.
hg_agents_unwrite() {
  local f="$1" kind="$2" pos b e lf tmp head size rc
  hg_agents_safe_target "$f" || return 1
  [ -w "$f" ] || return 1
  pos="$(_hga_find "$f")"; set -- $pos; b="$1"; e="$2"; lf="$3"
  tmp="$(mktemp "${TMPDIR:-/tmp}/hiveguard-agents.XXXXXX")" || return 1
  head="$tmp.h"
  awk -v b="$b" 'NR < b' "$f" > "$head" 2>/dev/null || { rm -f "$tmp" "$head"; return 1; }
  tail -n +"$((e + 1))" "$f" > "$tmp.t" 2>/dev/null || { rm -f "$tmp" "$head" "$tmp.t"; return 1; }
  if [ "$lf" = 1 ] && [ ! -s "$tmp.t" ]; then
    size="$(wc -c < "$head" | tr -d ' ')"
    if [ "$size" -gt 0 ]; then head -c "$((size - 1))" "$head" > "$tmp"; else : > "$tmp"; fi
  else
    cat "$head" > "$tmp"
  fi
  cat "$tmp.t" >> "$tmp"
  if [ "$kind" = own ] && [ ! -s "$tmp" ]; then rm -f "$f"; rc=$?
  else _hga_put "$tmp" "$f"; rc=$?; fi
  rm -f "$tmp" "$head" "$tmp.t"
  return "$rc"
}

# One status line per present agent (for `hiveguard agents` and doctor):
# prints "<level>\t<text>", level = have | lack | paste | warn.
hg_agents_report() {
  local id name kind target style note st cst
  while IFS="$HG_AGENTS_TAB" read -r id name kind target style note; do
    [ -n "$id" ] || continue
    case "$kind" in
      paste) printf 'paste\t%s: hiveguard cannot add rules to it by itself; paste the text into its own rules settings (hiveguard agents text prints it)\n' "$name"; continue ;;
      via)
        cst="$(hg_agents_state "$target" md file)"
        if [ "$cst" = current ]; then printf 'have\t%s: rules added (through %s: OpenCode reads it while it has no AGENTS.md of its own)\n' "$name" "$target"
        else printf 'lack\t%s: no hiveguard rules yet (OpenCode reads %s while %s does not exist; add them there: hiveguard agents add claude)\n' "$name" "$target" "$note"; fi
        continue ;;
    esac
    st="$(hg_agents_state "$target" "$style" "$kind")"
    case "$st" in
      current)  printf 'have\t%s: rules added (%s)\n' "$name" "$target" ;;
      outdated) printf 'lack\t%s: hiveguard rules in %s are outdated (hiveguard agents add refreshes them)\n' "$name" "$target" ;;
      half)     printf 'warn\t%s: %s has hiveguard'\''s start line but no end line; it is left alone (fix it by hand)\n' "$name" "$target" ;;
      foreign)  printf 'warn\t%s: %s exists and is not hiveguard'\''s; it is left alone\n' "$name" "$target" ;;
      notfile)  printf 'warn\t%s: %s is not a file; it is left alone\n' "$name" "$target" ;;
      *)        printf 'lack\t%s: no hiveguard rules yet (%s)\n' "$name" "$target" ;;
    esac
  done <<EOF
$(hg_agents_list)
EOF
}

# Ask on the terminal (stdin). y/yes/Enter → yes; n/no → no; anything else is
# asked once more, then no. End of input → no, and sets HG_AGENTS_EOF=1.
_hga_ask() {
  local reply tries=0
  while [ "$tries" -lt 2 ]; do
    printf "Add hiveguard's rules to %s? [Y/n] " "$1"
    if ! IFS= read -r reply; then
      echo; HG_AGENTS_EOF=1; HG_AGENTS_WHY="no answer was read (end of input)"; return 1
    fi
    reply="${reply%$'\r'}"
    case "$reply" in
      ""|y|Y|yes|Yes|YES) return 0 ;;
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
#         update (never adds; refreshes outdated blocks only) |
#         hint (no terminal: nothing added, one line saying how)
#   CALLER install | command (only the wording of the closing line differs)
# An outdated block is refreshed in every mode (only between its markers).
# Prints what it did; returns 1 when a write failed, else 0.
hg_agents_run() {
  local mode="$1" caller="$2"; shift 2
  local want=" ${*:-} " rows="" n=0 i id name kind target style note st
  local failed=0 shown=0 lacking="" pastes=""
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
        # after Claude Code (listed first): does the file OpenCode reads have the rules?
        if [ "$(hg_agents_state "$target" md file)" = current ]; then
          _hga_ok "$name: it reads $target while it has no AGENTS.md of its own, so the rules reach it through that file (hiveguard creates no $note: OpenCode would then stop reading $target)"
        else
          _hga_line "$name: it reads $target while it has no AGENTS.md of its own, and hiveguard creates no $note (OpenCode would then stop reading $target). Add the rules to $target (hiveguard agents add claude) and they reach OpenCode too."
          lacking="$lacking${lacking:+, }$name"
        fi
        continue ;;
    esac
    st="$(hg_agents_state "$target" "$style" "$kind")"
    case "$st" in
      current) _hga_ok "$name: hiveguard's rules are already there ($target)"; continue ;;
      half) _hga_warn "$name: $target has hiveguard's start line but no end line; it is left alone (fix it by hand)"; continue ;;
      foreign) _hga_warn "$name: $target exists and is not hiveguard's; it is left alone"; continue ;;
      notfile) _hga_warn "$name: $target could not be written (it is not a file); nothing was changed"; failed=1; continue ;;
      outdated)
        if hg_agents_write "$target" "$style" "$kind" outdated; then
          _hga_ok "$name: hiveguard's rules refreshed in $target (only between its two marker lines)"
        else
          _hga_warn "$name: $target could not be written (check that it is a writable file); nothing was changed"; failed=1
        fi
        continue ;;
    esac
    # absent or missing: adding a block
    case "$mode" in
      update|hint) lacking="$lacking${lacking:+, }$name"; continue ;;
      ask)
        if [ "$HG_AGENTS_EOF" = 1 ]; then lacking="$lacking${lacking:+, }$name"; continue; fi
        echo
        _hga_line "$name: $target"
        [ "$note" != - ] && _hga_line "$note"
        [ "$kind" = own ] && _hga_line "For $name the rules go into a file of their own, $target; no other file there is touched."
        _hga_line "$HG_AGENTS_REASSURE"
        if ! _hga_ask "$target"; then
          _hga_line "$name: nothing was written ($HG_AGENTS_WHY)."
          lacking="$lacking${lacking:+, }$name"; continue
        fi ;;
    esac
    if hg_agents_write "$target" "$style" "$kind" "$st"; then
      if [ "$kind" = own ]; then _hga_ok "$name: hiveguard's rules written to a file of its own, $target"
      else _hga_ok "$name: hiveguard's rules added to the end of $target"; fi
    else
      _hga_warn "$name: $target could not be written (check that it is a writable file); nothing was changed"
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
