# shellcheck shell=bash
# shell-wire.sh — is the shell guard connected to the user's shell profile,
# and which file and lines would connect it. Sourced (not run) by install.sh,
# doctor and status, so all three give the same answer. Reads only; the one
# write (appending the block) lives in install.sh. bash 3.2 compatible.
#
# Inputs: HOME, SHELL, ZDOTDIR, and HIVEGUARD_UNAME (a test seam standing in
# for `uname -s`; do not set it yourself).
#
# Rules:
# - The profile follows the login shell ($SHELL):
#   zsh  → $ZDOTDIR/.zshrc (~/.zshrc when ZDOTDIR is unset); counted:
#          .zshenv, .zprofile, .zshrc, .zlogin in that folder.
#   bash on macOS → terminals open login shells, and a login bash reads only
#          the first of ~/.bash_profile, ~/.bash_login, ~/.profile. That file
#          is the target (~/.bash_profile when none exists) and is counted;
#          ~/.bashrc is counted only when that login file mentions .bashrc on
#          a line that is not commented out.
#   bash elsewhere (Linux) → terminals start non-login shells, which read
#          ~/.bashrc: it is the target and the only file counted.
#   other → nothing is written or counted.
# - A line counts when, not commented out and not inside a here-document, a
#   `source` or `.` command (at the start, or after `&&`, `||`, `;`, `then`,
#   `do`, `else`, `{`, or a case pattern's `)`) names a file called hiveguard-guard.sh or
#   bumblebee-guard.sh. A line ending in a carriage return (CRLF file) does
#   not count: the shell would read the return as part of the file name.
# - Connected = such a line names a file that exists. `~`, `$HOME` and
#   `${HOME}` are expanded; any other path that cannot be resolved here counts
#   only when the default guard file exists. ~/bin/bumblebee-guard.sh counts
#   only as hiveguard's link, not as a regular file someone put there.

HG_WIRE_BEGIN='# >>> hiveguard shell guard >>>'
HG_WIRE_END='# <<< hiveguard shell guard <<<'

# hg_wire_setup: sets HG_WIRE_SHELL, HG_WIRE_OS, HG_WIRE_FILE (the file to
# write; "" for another shell), HG_WIRE_CHECK (counted files, one per line),
# HG_WIRE_LINES (the lines between the markers).
hg_wire_setup() {
  local zd f login=""
  HG_WIRE_SHELL="$(basename "${SHELL:-}")"
  HG_WIRE_OS="${HIVEGUARD_UNAME:-$(uname -s 2>/dev/null || echo unknown)}"
  HG_WIRE_FILE=""; HG_WIRE_CHECK=""
  case "$HG_WIRE_SHELL" in
    zsh)
      zd="${ZDOTDIR:-$HOME}"
      HG_WIRE_FILE="$zd/.zshrc"
      HG_WIRE_CHECK="$zd/.zshenv"$'\n'"$zd/.zprofile"$'\n'"$zd/.zshrc"$'\n'"$zd/.zlogin" ;;
    bash)
      if [ "$HG_WIRE_OS" = Darwin ]; then
        for f in "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile"; do
          if [ -e "$f" ] || [ -L "$f" ]; then login="$f"; break; fi
        done
        HG_WIRE_FILE="${login:-$HOME/.bash_profile}"
        HG_WIRE_CHECK="$HG_WIRE_FILE"
        if [ -n "$login" ] && hg_wire_mentions_bashrc "$login"; then
          HG_WIRE_CHECK="$HG_WIRE_CHECK"$'\n'"$HOME/.bashrc"
        fi
      else
        HG_WIRE_FILE="$HOME/.bashrc"
        HG_WIRE_CHECK="$HOME/.bashrc"
      fi ;;
  esac
  hg_wire_lines
}

# Does file $1 mention .bashrc on a line that is not commented out?
hg_wire_mentions_bashrc() {
  awk '{ sub(/\r$/, ""); t = $0; sub(/^[ \t]+/, "", t)
         if (t !~ /^#/ && index(t, ".bashrc") > 0) { f = 1; exit } }
       END { exit f ? 0 : 1 }' "$1" 2>/dev/null
}

# The block's lines. The PATH line is added unless a counted file already puts
# ~/bin on PATH (an uncommented PATH= or zsh path=( line naming ~/bin,
# $HOME/bin, ${HOME}/bin or the expanded folder). In ~/.profile, which sh and
# dash read too, the guard line runs only under bash (the guard is not POSIX).
hg_wire_lines() {
  local guard path_line f has_path=0
  # shellcheck disable=SC2016  # written literally: the profile expands $HOME
  path_line='export PATH="$HOME/bin:$PATH"'
  # shellcheck disable=SC2016
  guard='source "$HOME/bin/hiveguard-guard.sh"'
  case "$HG_WIRE_FILE" in
    */.profile)
      # shellcheck disable=SC2016
      guard='[ -n "${BASH_VERSION:-}" ] && . "$HOME/bin/hiveguard-guard.sh"' ;;
  esac
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    if awk -v home="$HOME/bin" '
        # Is p a whole path element of t: followed by an optional "/", then
        # end of line, ":", a quote, ")" or whitespace (so ~/binx is not ~/bin)?
        function elem(t, p,   i, c) {
          while ((i = index(t, p)) > 0) {
            t = substr(t, i + length(p))
            c = substr(t, 1, 1); if (c == "/") c = substr(t, 2, 1)
            if (c == "" || c ~ /[:"\047) \t]/) return 1
          }
          return 0
        }
        { sub(/\r$/, ""); t = $0; sub(/^[ \t]+/, "", t)
          if (t ~ /^#/) next
          if (t !~ /PATH=/ && t !~ /path=\(/ && t !~ /path\+=\(/) next
          if (elem(t, "$HOME/bin") || elem(t, "${HOME}/bin") || elem(t, "~/bin") \
              || elem(t, home)) { f = 1; exit } }
        END { exit f ? 0 : 1 }' "$f" 2>/dev/null; then
      has_path=1; break
    fi
  done <<EOF
$HG_WIRE_CHECK
EOF
  if [ "$has_path" -eq 1 ]; then HG_WIRE_LINES="$guard"
  else HG_WIRE_LINES="$path_line"$'\n'"$guard"; fi
}

# The guard paths sourced by file $1, one per line, as written (quotes
# removed, nothing expanded). See the rules above.
hg_wire_sources() {
  awk '
    function grab(rest,   q, p, i) {
      q = substr(rest, 1, 1)
      if (q == "\"" || q == "\047") {
        rest = substr(rest, 2); i = index(rest, q)
        if (i == 0) return ""
        return substr(rest, 1, i - 1)
      }
      if (match(rest, /^[^ \t;&|)]+/)) return substr(rest, 1, RLENGTH)
      return ""
    }
    function want(rest,   p) {
      p = grab(rest)
      if (p ~ /^(hiveguard|bumblebee)-guard\.sh$/ || p ~ /\/(hiveguard|bumblebee)-guard\.sh$/) print p
    }
    hd != "" {
      t = $0; if (hds) sub(/^\t+/, "", t)
      if (t == hd) hd = ""
      next
    }
    {
      line = $0
      crlf = (line ~ /\r$/)
      t = line; sub(/^[ \t]+/, "", t)
      if (t ~ /^#/) next
      if (!crlf) {
        if (match(t, /^(source|\.)[ \t]+/)) want(substr(t, RLENGTH + 1))
        s = " " t
        # `)` ends a case pattern (`*i*) source …`); `$(source …)` is not
        # matched, as `source` there follows `(`, not `)`.
        while (match(s, /(&&|\|\||;|[ \t]then|[ \t]do|[ \t]else|[{)])[ \t]*(source|\.)[ \t]+/)) {
          s = substr(s, RSTART + RLENGTH)
          want(s)
        }
      }
      if (index(t, "<<<") == 0 && match(t, /<<-?[ \t]*["\047]?[A-Za-z_][A-Za-z0-9_]*/)) {
        d = substr(t, RSTART, RLENGTH)
        hds = (d ~ /^<<-/)
        sub(/^<<-?[ \t]*["\047]?/, "", d)
        hd = d
      }
    }' "$1" 2>/dev/null
}

# Expand a sourced path: ~, $HOME, ${HOME}. Prints nothing when the result is
# not an absolute path free of other expansions.
hg_wire_resolve() {
  local p="$1"
  case "$p" in
    "~/"*) p="$HOME/${p#\~/}" ;;
    '$HOME/'*) p="$HOME/${p#\$HOME/}" ;;
    '${HOME}/'*) p="$HOME/${p#\$\{HOME\}/}" ;;
  esac
  case "$p" in
    /*) ;;
    *) return 0 ;;
  esac
  case "$p" in
    *'$'*|*'`'*|*'*'*|*'?'*|*'['*) return 0 ;;
  esac
  printf '%s' "$p"
}

# hg_wire_status DEFAULT_GUARD_FILE: sets
#   HG_WIRE_STATE  connected | missing | foreign | none | unsupported
#   HG_WIRE_IN     the counted file with the (first relevant) line
#   HG_WIRE_PATH   the path as written on that line
#   HG_WIRE_REAL   the path expanded ("" when it could not be)
# missing: the line names a file that does not exist; foreign:
# ~/bin/bumblebee-guard.sh is a regular file, not hiveguard's link.
hg_wire_status() {
  local def="$1" f p r first_state="" first_in="" first_path="" first_real=""
  HG_WIRE_STATE=none; HG_WIRE_IN=""; HG_WIRE_PATH=""; HG_WIRE_REAL=""
  if [ -z "$HG_WIRE_FILE" ]; then HG_WIRE_STATE=unsupported; return 0; fi
  while IFS= read -r f; do
    [ -n "$f" ] && [ -f "$f" ] || continue
    while IFS= read -r p; do
      [ -n "$p" ] || continue
      r="$(hg_wire_resolve "$p")"
      local st
      if [ -z "$r" ]; then
        if [ -e "$def" ]; then st=connected; else st=missing; fi
      elif [ "$r" = "$HOME/bin/bumblebee-guard.sh" ] && [ -f "$r" ] && [ ! -L "$r" ]; then
        st=foreign
      elif [ -e "$r" ]; then
        st=connected
      else
        st=missing
      fi
      if [ "$st" = connected ]; then
        HG_WIRE_STATE=connected; HG_WIRE_IN="$f"; HG_WIRE_PATH="$p"; HG_WIRE_REAL="$r"
        return 0
      fi
      if [ -z "$first_state" ]; then
        first_state="$st"; first_in="$f"; first_path="$p"; first_real="$r"
      fi
    done <<EOP
$(hg_wire_sources "$f")
EOP
  done <<EOF
$HG_WIRE_CHECK
EOF
  if [ -n "$first_state" ]; then
    HG_WIRE_STATE="$first_state"; HG_WIRE_IN="$first_in"
    HG_WIRE_PATH="$first_path"; HG_WIRE_REAL="$first_real"
  fi
}

# Every former-name path the counted files source, expanded, one per line
# (install.sh re-creates the ~/bin link for these).
hg_wire_old_paths() {
  local f p r
  while IFS= read -r f; do
    [ -n "$f" ] && [ -f "$f" ] || continue
    while IFS= read -r p; do
      case "$p" in *bumblebee-guard.sh) ;; *) continue ;; esac
      r="$(hg_wire_resolve "$p")"
      [ -n "$r" ] && printf '%s\n' "$r"
    done <<EOP
$(hg_wire_sources "$f")
EOP
  done <<EOF
$HG_WIRE_CHECK
EOF
}
