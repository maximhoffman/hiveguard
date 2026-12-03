# add-resolve-gem.sh — the gem resolver of `hiveguard add` (design D§5.4).
# Sourced by bin/safe-add; defines hg_plan_gem and hg_resolve_gem and nothing
# else of its own but helpers named _hgr_gem_* and constants named _HGR_GEM_*.
#
# `gem install --explain <args>` prints, per named gem, a `Gems to install:`
# header and the gems the install would use, one `  name-version` line each.
# Every reading of every line becomes a `name (version)` entry of a minimal
# Gemfile.lock that the scanner reads. Any line this file does not fully
# understand makes the run "could not be checked" — never a skipped line.

_HGR_GEM_LOCAL_TEXT="local .gem files are not covered"
_HGR_GEM_NOEXPLAIN_TEXT="'--no-explain' would install instead of checking"
_HGR_GEM_UNREADABLE_TEXT="the output of 'gem install --explain' could not be read"
_HGR_GEM_WHERE="checked: every gem this install would use — also the ones already installed, at the version that is installed."
_HGR_GEM_NOTE_AGAIN="gem resolves again at install; a release published since the check would not have been checked"
_HGR_GEM_IGN_TEXT="'--ignore-dependencies' would make the check install the gem; not covered"
_HGR_GEM_FILE_TEXT="installing from a Gemfile (-g/--file) is not covered"
_HGR_GEM_SOURCE_TEXT="a gem source given on the command line is not covered: the check knows packages by their rubygems.org names"
_HGR_GEM_DOMAIN_TEXT="lets gem take .gem files from this folder instead of the registry's; not covered"
_HGR_GEM_GEMDEPS_TEXT="RUBYGEMS_GEMDEPS is set, which makes gem read a Gemfile; not covered"
_HGR_GEM_NL_TEXT="an argument names '--config-file' after a line break; not covered"
_HGR_GEM_HERE_HINT="run from another folder or add --remote"
_HGR_GEM_RO_START="the check passed; the install failed — Ruby's gem folder"
_HGR_GEM_RO_END="is not writable by you: repeat with --user-install, or use a Ruby of your own (rbenv, Homebrew)"

# The system-wide gemrc is Etc.sysconfdir/gemrc (rubygems/config_file.rb), which
# depends on how Ruby was built: /etc on Linux, /Library/Ruby/Site for macOS's
# system Ruby (seen with RubyGems 3.0.3.1), <prefix>/etc for Homebrew's. Every
# one of them that exists is read.
_HGR_GEM_SYSRC=(/etc/gemrc /Library/Ruby/Site/gemrc /usr/local/etc/gemrc /opt/homebrew/etc/gemrc)

# Every long option `gem install` knows on RubyGems 3.0.3.1 (install_command.rb,
# install_update_options.rb, local_remote_options.rb, version_option.rb,
# security_option.rb, command.rb), as name:argument:verdict. Argument: N none,
# R required (the next word, whatever it is), P placed (the next word unless it
# is '-' followed by anything; a lone '-' is taken, as optparse takes it). Verdict: a allowed; rem allowed, and no local .gem file is
# used; cfg the user's config file; ign, dom, file, src, noexp refused.
_HGR_GEM_LONG=(
  platform:R:a version:R:a prerelease:N:a no-prerelease:N:a
  update-sources:N:a no-update-sources:N:a install-dir:R:a bindir:R:a
  document:P:a build-root:R:a vendor:N:a no-document:N:a
  env-shebang:N:a no-env-shebang:N:a force:N:a no-force:N:a
  wrappers:N:a no-wrappers:N:a trust-policy:R:a ignore-dependencies:N:ign
  format-executable:N:a no-format-executable:N:a user-install:N:a no-user-install:N:a
  development:N:a development-all:N:a conservative:N:a minimal-deps:N:a
  post-install-message:N:a no-post-install-message:N:a file:P:file without:R:a
  default:N:a explain:N:a no-explain:N:noexp lock:N:a no-lock:N:a
  suggestions:N:a no-suggestions:N:a local:N:dom remote:N:rem both:N:dom
  bulk-threshold:R:a clear-sources:N:src http-proxy:P:a no-http-proxy:N:a
  source:R:src help:N:a verbose:N:a no-verbose:N:a quiet:N:a silent:N:a
  config-file:R:cfg backtrace:N:a debug:N:a norc:N:a)

# The switches a gemrc may set as default arguments of `install:` / `gem:`; none
# of them changes which gems are installed or where they come from.
_HGR_GEM_RC_OK="--no-document --no-doc -N --no-ri --no-rdoc --document --user-install --no-user-install --env-shebang --verbose -V --quiet -q --backtrace --debug --no-update-sources --suggestions --no-suggestions --wrappers --no-wrappers --format-executable --no-format-executable --lock --no-lock --post-install-message --no-post-install-message"

# Reads one gemrc (YAML) as far as the check needs it and prints one line: ok;
# source (a source other than rubygems.org); args<TAB><switch> (a default
# argument outside the list above); form (a line whose meaning for these keys is
# not certain: a list or block value, a flow value, an anchor or alias, a quoted
# key with an escape, a byte outside printable ASCII). The keys install, gem and
# sources are judged at any indentation, with or without ':' and quotes.
_HGR_GEM_RC_AWK='
  function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
  function nocomment(s) { if (match(s, /(^|[ \t])#/)) s = substr(s, 1, RSTART - 1); return trim(s) }
  function unquote(s) {
  if (s ~ /^"[^"\\]*"$/ || s ~ /^\047[^\047]*\047$/) return substr(s, 2, length(s) - 2)
  return s
  }
  function out(s) { if (res == "") res = s }
  function close_block() { if (cur == "sources" && nsrc == 0) out("source"); cur = "" }
  BEGIN {
  n = split(okw, a, " "); for (i = 1; i <= n; i++) ok[a[i]] = 1
  res = ""; cur = ""
  }
  # CRLF is read as LF. Any other byte outside TAB and printable ASCII is
  # refused on every line, comments included: libyaml ends a comment at a
  # lone CR, NEL, LS or PS, so the rest of that line would be read as YAML.
  { sub(/\r$/, "") }
  /[^\t -~]/ { out("form"); next }
  /^[ \t]*(#|$)/ { next }
  /^(---|\.\.\.)([ \t]|$)/ { if (nocomment(substr($0, 4)) != "") out("form"); close_block(); next }
  {
  match($0, /^[ \t]*/); body = substr($0, RLENGTH + 1)
  if (body ~ /^-([ \t]|$)/) {
    if (cur == "install" || cur == "gem") out("form")
    if (cur == "sources") {
      v = unquote(nocomment(substr(body, 2))); nsrc++
      if (v != "https://rubygems.org/" && v != "https://rubygems.org") out("source")
    }
    next
  }
  if (match(body, /^:?([A-Za-z0-9_][A-Za-z0-9_-]*|"[^"\\]*"|\047[^\047]*\047)[ \t]*:([ \t]|$)/)) {
    k = substr(body, 1, RLENGTH); v = nocomment(substr(body, RLENGTH + 1))
    sub(/[ \t]*:[ \t]?$/, "", k); sub(/^:/, "", k); k = unquote(k); sub(/^:/, "", k)
    close_block()
    if (k == "install" || k == "gem") {
      cur = k
      if (v == "") next
      if (v ~ /^["\047]/) { u = unquote(v); if (u == v) { out("form"); next } v = u }
      else if (v ~ /^[][{}|>&*!%@`,?:<]/) { out("form"); next }
      n = split(v, w, /[ \t]+/)
      for (i = 1; i <= n; i++) if (w[i] != "" && !(w[i] in ok) && w[i] !~ /^--document=/) { out("args\t" w[i]); break }
    } else if (k == "sources") {
      cur = "sources"; nsrc = 0
      if (v != "") out("source")
    } else cur = "other"
    next
  }
  if (body ~ /^[][{}?!&*%@`"\047|><,:]/) { out("form"); next }
  if (cur == "install" || cur == "gem" || cur == "sources") out("form")
  }
  END { close_block(); if (res == "") res = "ok"; print res }'

# The reason for output that cannot be read; returns 1 so that callers write
# `step || { _hgr_gem_unreadable; return 1; }`.
_hgr_gem_unreadable() {
  UNCHECKED_REASON="$_HGR_GEM_UNREADABLE_TEXT"
  UNCHECKED_HINT=""
  return 1
}

# A word made fit for the one-line label: every control character becomes ?.
# Prints the word; the caller checks the status.
_hgr_gem_label_word() {
  printf '%s' "$1" | env LC_ALL=C tr '[:cntrl:]' '?'
}

# A path as the user knows it: the home folder as ~, control characters as ?.
_hgr_gem_show() {
  local p="$1"
  if [ -n "${HOME:-}" ]; then
    case "$p" in "$HOME"/*) p="~/${p#"$HOME"/}" ;; esac
  fi
  _hgr_gem_label_word "$p"
}

# Sets the caller's `why` (bash locals are seen by the functions they call) to
# the reason for an option the check refuses, unless an earlier one is set.
_hgr_gem_refuse() {  # <verdict> <option as typed>
  local o
  [ -z "$why" ] || return 0
  o="$(_hgr_gem_label_word "$2")" || o="?"
  case "$1" in
    ign) why="$_HGR_GEM_IGN_TEXT" ;;
    dom) why="the option '$o' $_HGR_GEM_DOMAIN_TEXT" ;;
    file) why="$_HGR_GEM_FILE_TEXT" ;;
    src) why="$_HGR_GEM_SOURCE_TEXT" ;;
    noexp) why="$_HGR_GEM_NOEXPLAIN_TEXT" ;;
    *) why="the option '$o' is not known to the check" ;;
  esac
  return 0
}

# A long option found the way OptionParser finds it (optparse.rb, Ruby 2.6):
# '_' read as '-', any case, every '-'-separated part may be shortened; an exact
# name wins, otherwise the shortest candidate must begin every other one. Sets
# the caller's `m_cls`, `m_ver` and `m_name`; returns 1 when the name is unknown or
# ambiguous. When any candidate is a refused option, that refusal is the answer.
_hgr_gem_long() {  # <name without -- and =value>
  local k pat e nm best="" bad=""
  case "$1" in ''|*[!abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-]*) return 1 ;; esac
  k="$(printf '%s' "$1" | env LC_ALL=C tr 'ABCDEFGHIJKLMNOPQRSTUVWXYZ_' 'abcdefghijklmnopqrstuvwxyz-')" || return 1
  [ -n "$k" ] || return 1
  pat="$(printf '%s' "$k" | env LC_ALL=C sed 's/[[:alnum:]][[:alnum:]]*/&[[:alnum:]_]*/g')" || return 1
  pat="^$pat"
  for e in "${_HGR_GEM_LONG[@]}"; do
    nm="${e%%:*}"
    if [ "$nm" = "$k" ]; then
      m_cls="${e#*:}"; m_cls="${m_cls%%:*}"; m_ver="${e##*:}"; m_name="$nm"
      return 0
    fi
  done
  for e in "${_HGR_GEM_LONG[@]}"; do
    nm="${e%%:*}"
    [[ $nm =~ $pat ]] || continue
    case "${e##*:}" in a|rem|cfg) ;; *) [ -n "$bad" ] || bad="${e##*:}" ;; esac
    if [ -z "$best" ] || [ "${#nm}" -lt "${#best}" ]; then
      best="$nm"; m_cls="${e#*:}"; m_cls="${m_cls%%:*}"; m_ver="${e##*:}"; m_name="$nm"
    fi
  done
  if [ -n "$bad" ]; then m_ver="$bad"; return 0; fi
  [ -n "$best" ] || return 1
  for e in "${_HGR_GEM_LONG[@]}"; do
    nm="${e%%:*}"
    [[ $nm =~ $pat ]] || continue
    case "$nm" in "$best"*) ;; *) return 1 ;; esac
  done
  return 0
}

# A short option (one character; case counts); sets `m_cls`, `m_ver`.
_hgr_gem_short() {
  case "$1" in
    v|i|n|P|B) m_cls=R; m_ver=a ;;
    u|N|E|f|w|h|V|q) m_cls=N; m_ver=a ;;
    p) m_cls=P; m_ver=a ;;
    r) m_cls=N; m_ver=rem ;;
    l|b) m_cls=N; m_ver=dom ;;
    g) m_cls=P; m_ver=file ;;
    s) m_cls=R; m_ver=src ;;
    *) return 1 ;;
  esac
  return 0
}

# One gemrc RubyGems would read. A missing one is skipped, as RubyGems skips it.
# Returns 1 with the reason set when the file is not covered.
_hgr_gem_rc_check() {  # <path>
  local f="$1" shown res w
  [ -e "$f" ] || return 0
  shown="$(_hgr_gem_show "$f")" || shown="?"
  UNCHECKED_HINT=""
  if [ ! -f "$f" ] || [ ! -r "$f" ]; then
    UNCHECKED_REASON="$shown could not be read by the check; not covered"
    return 1
  fi
  res="$(env LC_ALL=C awk -v okw="$_HGR_GEM_RC_OK" "$_HGR_GEM_RC_AWK" "$f" 2>/dev/null)" || res=""
  case "$res" in
    ok)
      # A gemrc that names --user-install anywhere may send the install to
      # the user's own folder: no hint about the system one then.
      if env LC_ALL=C grep -q -F -e '--user-install' "$f" 2>/dev/null; then _HGR_GEM_OWN_DIR=1; fi
      return 0 ;;
    source) UNCHECKED_REASON="$shown names another gem source; not covered" ;;
    "args	"*)
      w="${res#*	}"
      UNCHECKED_REASON="$shown sets default arguments for gem install ('$w') that the check does not cover"
      UNCHECKED_HINT="remove it from $shown or pass it on the command line, then repeat" ;;
    *) UNCHECKED_REASON="$shown could not be read by the check; not covered" ;;
  esac
  return 1
}

# Every gemrc RubyGems reads (config_file.rb): the system-wide one, the user's
# (~/.gemrc, or the --config-file value), and each file of $GEMRC split on ':'
# or ';'. Relative names are taken from the current folder, as gem runs there.
_hgr_gem_rc_all() {  # <user file> <1 when given by --config-file, else 0>
  local f rest part
  for f in "${_HGR_GEM_SYSRC[@]}"; do
    _hgr_gem_rc_check "$f" || return 1
  done
  if [ "$2" = 1 ]; then
    f="$1"
  elif [ -n "${HOME:-}" ]; then
    f="$HOME/.gemrc"
  else
    UNCHECKED_REASON="the home folder is not known, so ~/.gemrc could not be read by the check; not covered"
    UNCHECKED_HINT=""
    return 1
  fi
  if [ -n "$f" ]; then
    case "$f" in /*) ;; *) f="$HG_CWD/$f" ;; esac
    _hgr_gem_rc_check "$f" || return 1
  fi
  rest="${GEMRC:-}"
  while [ -n "$rest" ]; do
    case "$rest" in
      *[:\;]*) part="${rest%%[:;]*}"; rest="${rest#*[:;]}" ;;
      *) part="$rest"; rest="" ;;
    esac
    [ -n "$part" ] || continue
    case "$part" in /*) ;; *) part="$HG_CWD/$part" ;; esac
    _hgr_gem_rc_check "$part" || return 1
  done
  return 0
}

hg_plan_gem() {
  local n i a w label="" why="" hint="" remote=0 norc=0 cfg="" cfgset=0 need=0
  local m_cls m_ver m_name rest c nl found first user=0 dest=0
  # 1 when the install goes to a folder the user chose (--user-install,
  # --install-dir, -i, --build-root, a gemrc naming --user-install, or a gemrc
  # other than the one `gem env` reads): no hint about Ruby's own gem folder.
  _HGR_GEM_OWN_DIR=0
  nl="$(printf '\nx')" || nl=""
  nl="${nl%x}"
  n="${#USER_ARGS[@]}"

  # Pass 1 — the config file as Gem::ConfigFile picks it: before the first '--'
  # (gem_runner.rb hands what follows to extension builds), an exact '--norc',
  # '--config-file F' and '--config-file=F'. Its patterns match at the start
  # of any line of a word, so a word with a line break naming it is refused.
  i=0
  while [ "$i" -lt "$n" ]; do
    a="${USER_ARGS[$i]}"
    i=$((i + 1))
    [ "$a" = "--" ] && break
    if [ "$need" = 1 ]; then cfg="$a"; cfgset=1; need=0; continue; fi
    case "$a" in
      --config-file=*) cfg="${a#--config-file=}"; cfgset=1 ;;
      --config-file) need=1 ;;
      --norc) norc=1 ;;
    esac
    case "$a" in
      *"$nl"*) case "$a" in *--config-file*) [ -n "$why" ] || why="$_HGR_GEM_NL_TEXT" ;; esac ;;
    esac
  done
  case "$cfg" in *"$nl"*) [ -n "$why" ] || why="$_HGR_GEM_NL_TEXT" ;; esac

  # Pass 2 — the words as OptionParser reads them; the first problem wins.
  i=0
  while [ "$i" -lt "$n" ]; do
    a="${USER_ARGS[$i]}"
    i=$((i + 1))
    [ "$a" = "--" ] && break
    case "$a" in
      --*)
        m_cls=""; m_ver=""; m_name=""
        if ! _hgr_gem_long "${a#--}"; then
          case "$a" in
            *=*) _hgr_gem_long "$(w="${a#--}"; printf '%s' "${w%%=*}")" || { _hgr_gem_refuse unknown "${a%%=*}"; continue; } ;;
            *) _hgr_gem_refuse unknown "$a"; continue ;;
          esac
        fi
        case "$m_name" in
          user-install) user=1 ;;
          no-user-install) user=0 ;;
          install-dir|build-root) dest=1 ;;
        esac
        case "$m_ver" in
          a) ;;
          rem) remote=1 ;;
          cfg)
            # only this exact spelling names the file (config_file.rb)
            case "$a" in --config-file|--config-file=*) ;; *) _hgr_gem_refuse unknown "${a%%=*}" ;; esac ;;
          *) _hgr_gem_refuse "$m_ver" "${a%%=*}" ;;
        esac
        case "$a" in
          *=*) [ "$m_cls" != N ] || _hgr_gem_refuse unknown "${a%%=*}" ;;
          *)
            if [ "$i" -lt "$n" ] && [ "${USER_ARGS[$i]}" != "--" ]; then
              case "$m_cls" in
                R) i=$((i + 1)) ;;
                P) case "${USER_ARGS[$i]}" in -?*) ;; *) i=$((i + 1)) ;; esac ;;
              esac
            fi ;;
        esac
        ;;
      -?*)
        rest="${a#-}"
        while [ -n "$rest" ]; do
          c="${rest:0:1}"
          rest="${rest:1}"
          m_cls=""; m_ver=""
          _hgr_gem_short "$c" || { _hgr_gem_refuse unknown "-$c"; break; }
          [ "$c" != i ] || dest=1
          case "$m_ver" in
            a) ;;
            rem) remote=1 ;;
            *) _hgr_gem_refuse "$m_ver" "-$c" ;;
          esac
          if [ "$m_cls" = N ]; then
            case "$rest" in =*) _hgr_gem_refuse unknown "-$c"; break ;; esac
            continue
          fi
          # R and P: the rest of the word is the value, else the next word
          if [ -z "$rest" ] && [ "$i" -lt "$n" ] && [ "${USER_ARGS[$i]}" != "--" ]; then
            case "$m_cls" in
              R) i=$((i + 1)) ;;
              P) case "${USER_ARGS[$i]}" in -?*) ;; *) i=$((i + 1)) ;; esac ;;
            esac
          fi
          break
        done
        ;;
      *)
        [ -n "$a" ] || continue
        case "$a" in
          */*|*.gem) [ -n "$why" ] || why="$_HGR_GEM_LOCAL_TEXT" ;;
        esac
        w="$(_hgr_gem_label_word "$a")" || w="?"
        if [ -n "$label" ]; then label="$label, $w"; else label="$w"; fi
        ;;
    esac
  done

  if [ "$user" = 1 ] || [ "$dest" = 1 ] || [ "$norc" = 1 ] || [ "$cfgset" = 1 ]; then
    _HGR_GEM_OWN_DIR=1
  fi

  if [ -z "$label" ] && [ -z "$why" ]; then
    USAGE_MSG="no gem named"
    return 2
  fi
  INSTALL_ARGV=(gem install "${USER_ARGS[@]}")
  [ -z "$label" ] || PKG_LABEL="$label"
  if [ -n "$why" ]; then
    UNCHECKED_REASON="$why"
    UNCHECKED_HINT="$hint"
    return 1
  fi

  if [ -n "${RUBYGEMS_GEMDEPS:-}" ]; then
    UNCHECKED_REASON="$_HGR_GEM_GEMDEPS_TEXT"
    UNCHECKED_HINT="unset RUBYGEMS_GEMDEPS, then repeat"
    return 1
  fi
  if [ "$norc" = 0 ]; then
    _hgr_gem_rc_all "$cfg" "$cfgset" || return 1
  fi

  # Every *.gem in the current folder is a source for gem (source/local.rb) and
  # outranks the registry unless --remote; listed regardless of case.
  if [ "$remote" = 0 ]; then
    found="$(env LC_ALL=C find "$HG_CWD" -mindepth 1 -maxdepth 1 ! -name '.*' -iname '*.gem' 2>/dev/null)" || {
      UNCHECKED_REASON="this folder could not be listed; not covered"
      UNCHECKED_HINT=""
      return 1
    }
    if [ -n "$found" ]; then
      first="${found%%"$nl"*}"
      first="${first##*/}"
      w="$(_hgr_gem_label_word "$first")" || w="?"
      UNCHECKED_REASON="this folder holds .gem files ($w), which gem would use instead of the registry's; not covered"
      UNCHECKED_HINT="$_HGR_GEM_HERE_HINT"
      return 1
    fi
  fi
  return 0
}

# The hint for a failed install (macOS live run of 2026-12-03): macOS's system
# Ruby keeps its gems in /Library/Ruby/Gems/<version>, which only root may
# write, so the check passes and the install fails. When the folder `gem env
# gemdir` names (GEM_HOME and gemrc included) cannot be written by the user,
# and the user chose no folder of their own, INSTALL_FAIL_HINT says so;
# bin/safe-add prints it only when a checked install fails. The command itself
# is never changed. Advisory: any doubt leaves the hint unset.
_hgr_gem_fail_hint() {  # <working folder>
  local out="$1/gemdir.out" err="$1/gemdir.err" dir p shown n rc=0
  [ "${_HGR_GEM_OWN_DIR:-1}" = 0 ] || return 0
  run_bounded "$HG_TIMEOUT" "$out" "$err" gem env gemdir || rc=$?
  [ "$rc" -eq 0 ] || return 0
  n="$(env LC_ALL=C grep -c '' "$out" 2>/dev/null)" || return 0
  [ "$n" = 1 ] || return 0
  dir="$(cat "$out")" || return 0
  case "$dir" in /*) ;; *) return 0 ;; esac
  # The folder itself, or the nearest one above it that exists (gem makes the
  # missing ones).
  p="$dir"
  while [ ! -e "$p" ] && [ "$p" != / ]; do
    p="${p%/*}"; [ -n "$p" ] || p=/
  done
  [ -d "$p" ] || return 0
  [ ! -w "$p" ] || return 0
  shown="$(_hgr_gem_show "$dir")" || return 0
  INSTALL_FAIL_HINT="$_HGR_GEM_RO_START ($shown) $_HGR_GEM_RO_END"
  return 0
}

hg_resolve_gem() {
  local d out err rc msg first n tab name ver
  hg_need gem || return 1
  d="$TMP/gem"
  mkdir -p "$d" || { UNCHECKED_REASON="internal: the working folder for gem could not be made"; return 1; }
  out="$d/explain.out"
  err="$d/explain.err"

  rc=0
  run_bounded "$HG_TIMEOUT" "$out" "$err" gem install --explain "${USER_ARGS[@]}" || rc=$?
  if [ "$rc" -ne 0 ]; then
    msg="$(hg_first_line "$err" '^ERROR:')" || msg=""
    hg_resolve_failed gem "$rc" "$msg"
    return 1
  fi

  # --- reading the output (critical core C), piece by piece ------------------
  # Something was printed, and no control character is in it.
  [ -s "$out" ] || { _hgr_gem_unreadable; return 1; }
  rc=0
  env LC_ALL=C grep -q '[[:cntrl:]]' "$out" || rc=$?
  [ "$rc" -eq 1 ] || { _hgr_gem_unreadable; return 1; }
  # Nor any byte outside printable ASCII: every tool below reads bytes (C locale).
  rc=0
  env LC_ALL=C grep -q '[^ -~]' "$out" || rc=$?
  [ "$rc" -eq 1 ] || { _hgr_gem_unreadable; return 1; }
  # The first non-blank line is the header: a gem line before it would be
  # skipped by the transform, so it is refused here.
  first="$(env LC_ALL=C awk 'NF && !got { print; got = 1 }' "$out")" || { _hgr_gem_unreadable; return 1; }
  case "$first" in
    "Gems to install:") ;;
    *) _hgr_gem_unreadable; return 1 ;;
  esac

  # Every reading of every gem line, as name<TAB>version; a line without a
  # reading, or text that is not a gem line, becomes ?<TAB>text.
  env LC_ALL=C awk '
    $0 == "Gems to install:" { on = 1; next }
    on && /^  [^ ]/ {
      full = substr($0, 3); n = split(full, seg, "-"); found = 0
      for (i = 2; i <= n; i++) if (seg[i] ~ /^[0-9]/) {
        name = seg[1]; for (k = 2; k < i; k++) name = name "-" seg[k]
        print name "\t" seg[i]; found = 1
      }
      if (!found) print "?\t" full
      next
    }
    on && NF { print "?\t" $0 }
  ' "$out" > "$d/readings.tsv" || { _hgr_gem_unreadable; return 1; }
  # A header with no gem line at all is not "nothing to check" for gem (D§2.6).
  [ -s "$d/readings.tsv" ] || { _hgr_gem_unreadable; return 1; }
  tab="$(printf '\t')" || { _hgr_gem_unreadable; return 1; }
  rc=0
  env LC_ALL=C grep -q "^?${tab}" "$d/readings.tsv" || rc=$?
  [ "$rc" -eq 1 ] || { _hgr_gem_unreadable; return 1; }
  # A name or version outside the characters a gem uses would write a
  # lockfile line the scanner may read differently: refused.
  env LC_ALL=C awk -F'\t' '
    $1 !~ /^[A-Za-z0-9_][A-Za-z0-9_.-]*$/ { bad = 1 }
    $2 !~ /^[0-9][A-Za-z0-9_.+]*$/ { bad = 1 }
    NF != 2 { bad = 1 }
    END { exit bad ? 1 : 0 }
  ' "$d/readings.tsv" || { _hgr_gem_unreadable; return 1; }

  # De-duplicated pairs → the minimal Gemfile.lock.
  env LC_ALL=C sort -u "$d/readings.tsv" > "$d/readings.sorted" || { _hgr_gem_unreadable; return 1; }
  [ -s "$d/readings.sorted" ] || { _hgr_gem_unreadable; return 1; }
  env LC_ALL=C awk -F'\t' '
    BEGIN { print "GEM"; print "  remote: https://rubygems.org/"; print "  specs:" }
    { printf "    %s (%s)\n", $1, $2 }
  ' "$d/readings.sorted" > "$d/Gemfile.lock" || { _hgr_gem_unreadable; return 1; }
  [ -s "$d/Gemfile.lock" ] || { _hgr_gem_unreadable; return 1; }

  # The minimum: the number of distinct name/version pairs written to the
  # lockfile (Fable review M2), so the scanner must list every one of them.
  n="$(env LC_ALL=C wc -l < "$d/readings.sorted")" || { _hgr_gem_unreadable; return 1; }
  case "$n" in *[!0-9\ ]*|'') _hgr_gem_unreadable; return 1 ;; esac
  n=$((10#${n// /}))
  [ "$n" -ge 1 ] || { _hgr_gem_unreadable; return 1; }

  TREE_LOCKS=("$d/Gemfile.lock")
  TREE_MIN=("$n")
  TREE_BASE=("")
  TREE_BASE_SUM=("")
  # Every gem written to the lockfile must come back from the scanner.
  TREE_NAMES=()
  while IFS="$tab" read -r name ver; do
    case " ${TREE_NAMES[*]-} " in *" $name "*) ;; *) TREE_NAMES+=("$name") ;; esac
  done < "$d/readings.sorted"
  [ "${#TREE_NAMES[@]}" -ge 1 ] || { _hgr_gem_unreadable; return 1; }
  TREE_SKIP=()
  TREE_FOLD=exact
  TREE_WHERE="$_HGR_GEM_WHERE"
  TREE_NOTES=("$_HGR_GEM_NOTE_AGAIN")
  _hgr_gem_fail_hint "$d"
  return 0
}
