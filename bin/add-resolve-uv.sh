# add-resolve-uv.sh — the uv resolver of `hiveguard add` (design D§5.3, D§4.1).
# Sourced by bin/safe-add; defines hg_plan_uv and hg_resolve_uv and nothing
# else of its own but helpers named _hgr_uv_* and constants named _HGR_UV_*.
#
# Two forms, told apart by the first word after `uv`:
#   tool form     `hiveguard add uv <spec> [--with <spec>]…` — `uv tool install`.
#                 The specs go, one per line, on the standard input of
#                 `uv pip compile - … --no-build`; the compiled requirements
#                 file is the list. No project, no baseline, no PROJ_*.
#   project form  `hiveguard add uv add <spec…> [flags]` — `uv add` in a
#                 throwaway copy of the project (bin/add-project.sh): prepare,
#                 `uv add … --no-sync --no-build`, settle. The uv.lock the
#                 settle step names is the list, its saved copy the baseline.
# Every word the user typed is checked against an allowlist before uv starts;
# anything not understood is "could not be checked", never passed through.
# Review fixes (2026-12-02): a uv.lock block from git / url / path / directory
# / a local registry stops the check, naming the package; the compile runs
# without VIRTUAL_ENV, CONDA_PREFIX, UV_SYSTEM_PYTHON and is stopped by a
# user or system uv.toml with a [pip] table (the install does not read it);
# --index takes https only, without credentials; both check calls run with
# UV_PYTHON_DOWNLOADS=never. The tool form notes that uv resolves again at
# install; the project form installs with the checked tree as constraints
# (D§16.1 (b), 2026-12-03: _hgr_uv_hold).
# Round 2: uv.lock headers are known byte for byte only; the tool form stops
# when the temporary folder, or any folder above it, holds uv.toml, a
# pyproject.toml with [tool.uv] or .python-version(s) (the same files in or
# above the user's folder no longer stop it: final fix wave); a backslash in a
# settings file's key or table name stops it as unreadable. A --with value
# with commas is taken as several requirements when every piece is one.

_HGR_UV_WHERE_TOOL="uv tool install ignores the project in this folder: resolved by uv for a new tool environment with the default Python"
_HGR_UV_UNREAD_TOOL="the output of 'uv pip compile' could not be read"
_HGR_UV_UNREAD_LOCK="the uv.lock written by 'uv add' could not be read"
_HGR_UV_NOPROJ="no pyproject.toml in this folder or above: 'uv add' needs a project"
_HGR_UV_NOPROJ_HINT="to install a tool: hiveguard add uv <package>"
_HGR_UV_BUILD_HINT="uv had to run this project's build to resolve it; the check copies only the manifest"
_HGR_UV_NOTUND="is not understood by the check (uv)"
_HGR_UV_NOTREG="is not a registry package (git, URL, file and alias installs are not covered)"
_HGR_UV_NOTE_AGAIN="uv resolves again at install; a release published since the check would not have been checked"
# uv records the tool form's --no-build in the tool's receipt and applies it to
# every later `uv tool upgrade` (probe of 2026-12-04); kept on the install by
# the owner's decision, said once. %s is the folded name of the tool.
_HGR_UV_NOTE_NOBUILD="uv remembers the no-build setting for this tool: a later 'uv tool upgrade' takes only releases that ship a ready-made wheel; to lift it, run 'uv tool install %s --reinstall' yourself"
_HGR_UV_NOTE_HELD="uv installs with the checked versions as constraints: the install is held to the checked tree; pyproject.toml keeps what you typed"
_HGR_UV_NOTE_UVC="your UV_CONSTRAINT files are passed on to the install as well, so they still apply"
_HGR_UV_NOTE_HELD_FORK="uv installs with the checked versions as constraints, each with the Python or platform range uv.lock gives it: the install is held to the checked tree; pyproject.toml keeps what you typed"
_HGR_UV_NOTHELD="the install is not held to the checked versions: uv.lock holds more than one version of"
_HGR_UV_NOTHELD_WHY=", and the range of each could not be read"
_HGR_UV_IDX_REASON="'--index' with a local folder or credentials is not covered"
_HGR_UV_CONF_UNREAD="could not be read; uv reads its settings from it; not covered"
_HGR_UV_UP_NAMES="uv.toml pyproject.toml .python-version .python-versions"
_HGR_UV_UP_R="can change what 'uv tool install' picks, and the check does not read it; not covered"
_HGR_UV_UP_U="could not be read, and it can change what 'uv tool install' picks; not covered"
_HGR_UV_UP_TMPHINT="remove that file, or point TMPDIR at another folder"
_HGR_UV_CONF_PIP="has a [pip] section, which changes the check but not the install; not covered"
# The system-wide settings files `uv pip compile` reads (colon-separated);
# XDG_CONFIG_DIRS entries are added at run time.
_HGR_UV_SYSCONF="/etc/uv/uv.toml:/etc/xdg/uv/uv.toml"
# A [pip] table in any TOML spelling: [pip], [ "pip" ], [pip.x], pip.key =, pip = { }.
_HGR_UV_RE_PIP="^[[:space:]]*(\\[+[[:space:]]*[\"']?pip[\"']?[[:space:]]*[].]|[\"']?pip[\"']?[[:space:]]*[.=])"
# The spec grammar (D§5.3): name, optional [extra,…], optional version
# clauses joined by commas, each starting with an operator. No blank, no
# quote, no path or URL character can pass it.
_HGR_UV_RE_NAME='[A-Za-z0-9]([A-Za-z0-9._-]*[A-Za-z0-9])?'
_HGR_UV_RE_OP='(===|==|!=|<=|>=|~=|<|>)[A-Za-z0-9.*+!_-]+'

# Runs a command in folder $1. Only ever started in a child (run_bounded's
# background job, or a command substitution): the exec replaces that child.
_hgr_uv_in() { cd "$1" || return 97; shift; exec "$@"; }

# _hgr_uv_spec <word> — 0 when the word is a registry spec of the grammar.
_hgr_uv_spec() {
  local re
  re="^${_HGR_UV_RE_NAME}(\\[${_HGR_UV_RE_NAME}(,${_HGR_UV_RE_NAME})*\\])?(${_HGR_UV_RE_OP}(,${_HGR_UV_RE_OP})*)?\$"
  [[ "$1" =~ $re ]] && return 0
  return 1
}

# _hgr_uv_badspec <word> — sets the reason for a word that is not a spec:
# "not a registry package" for anything that looks like a path, URL or alias,
# "not understood" otherwise. Returns 1.
_hgr_uv_badspec() {
  case "$1" in
    */*|*@*|*://*|.*|\~*|*:*) UNCHECKED_REASON="'$1' $_HGR_UV_NOTREG" ;;
    *) UNCHECKED_REASON="'$1' $_HGR_UV_NOTUND" ;;
  esac
  UNCHECKED_HINT=""
  return 1
}

# _hgr_uv_index_ok <value> — 0 for `https://host[:port]/…` or `name=https://…`
# with no credentials (no @ before the host), no blank, no control character.
# A local folder, file:, http: or anything else is refused (fail closed).
_hgr_uv_index_ok() {
  local v="$1" u host nm re_nm='^[A-Za-z0-9._-]+$' re_host='^[A-Za-z0-9.-]+(:[0-9]+)?$'
  case "$v" in *[[:space:]]*|*[[:cntrl:]]*) return 1 ;; esac
  case "$v" in
    https://*) u="$v" ;;
    *=https://*)
      nm="${v%%=*}"
      [[ "$nm" =~ $re_nm ]] || return 1
      u="${v#*=}" ;;
    *) return 1 ;;
  esac
  host="${u#https://}"; host="${host%%/*}"
  [[ "$host" =~ $re_host ]] || return 1
  return 0
}

# _hgr_uv_fold <name> — the pep503 form (lower case, runs of - _ . as one -).
_hgr_uv_fold() {
  printf '%s\n' "$1" | LC_ALL=C tr 'A-Z' 'a-z' | sed -E 's/[-_.]+/-/g'
}

# _hgr_uv_parse — reads USER_ARGS (pure; no manager call). Sets
#   _HGR_UV_FORM   tool | project | other (first word pip or tool)
#   _HGR_UV_SPECS  the package words (tool form: the spec, then --with values)
#   _HGR_UV_FLAGS  project form: the understood flags, as typed
#   _HGR_UV_NAMES  the required names, pep503
#   _HGR_UV_LABEL  the specs, comma-separated
# 0 = understood; 1 = refused (UNCHECKED_REASON); 2 = no package (USAGE_MSG).
_hgr_uv_parse() {
  local n i a v nm f start=0 w p
  _HGR_UV_SPECS=(); _HGR_UV_FLAGS=(); _HGR_UV_NAMES=(); _HGR_UV_LABEL=""
  n="${#USER_ARGS[@]}"
  _HGR_UV_FORM=tool
  case "${USER_ARGS[0]-}" in
    add) _HGR_UV_FORM=project; start=1 ;;
    pip|tool)
      _HGR_UV_FORM=other
      UNCHECKED_REASON="'uv ${USER_ARGS[0]}' is not covered — a tool: hiveguard add uv <package>; a project dependency: hiveguard add uv add <package>"
      # A tool literally named so is reachable through a version spec.
      UNCHECKED_HINT="a tool named '${USER_ARGS[0]}': hiveguard add uv '${USER_ARGS[0]}>=0'"
      return 1 ;;
  esac
  # Words no form understands, before anything else reads them (rule 5).
  i=0
  while [ "$i" -lt "$n" ]; do
    a="${USER_ARGS[$i]}"
    case "$a" in
      *[[:cntrl:]]*)
        UNCHECKED_REASON="an argument with a control character $_HGR_UV_NOTUND"; UNCHECKED_HINT=""; return 1 ;;
      ''|--) UNCHECKED_REASON="'$a' $_HGR_UV_NOTUND"; UNCHECKED_HINT=""; return 1 ;;
    esac
    i=$((i + 1))
  done
  i="$start"
  while [ "$i" -lt "$n" ]; do
    a="${USER_ARGS[$i]}"
    i=$((i + 1))
    v=""; f=""
    if [ "$_HGR_UV_FORM" = tool ]; then
      case "$a" in
        --with) f=with ;;
        --with=*) f=with; v="${a#--with=}"; [ -n "$v" ] || { UNCHECKED_REASON="'$a' $_HGR_UV_NOTUND"; return 1; } ;;
        -*) UNCHECKED_REASON="'$a' $_HGR_UV_NOTUND"; UNCHECKED_HINT=""; return 1 ;;
      esac
      if [ -n "$f" ]; then
        if [ -z "$v" ]; then
          [ "$i" -lt "$n" ] || { UNCHECKED_REASON="'$a' $_HGR_UV_NOTUND"; UNCHECKED_HINT=""; return 1; }
          v="${USER_ARGS[$i]}"; i=$((i + 1))
        fi
        # uv splits a --with value at commas. Taken only when every piece is
        # a whole requirement by itself (a,b); anything else (a comma inside
        # a version range or extras, an empty piece) is refused, not guessed.
        case "$v" in
          *,*)
            case "$v" in ,*|*,|*,,*) UNCHECKED_REASON="'$v' $_HGR_UV_NOTUND"; UNCHECKED_HINT=""; return 1 ;; esac
            w="$v"
            while :; do
              p="${w%%,*}"
              _hgr_uv_spec "$p" || { UNCHECKED_REASON="'$v' $_HGR_UV_NOTUND"; UNCHECKED_HINT=""; return 1; }
              _HGR_UV_SPECS+=("$p")
              case "$w" in *,*) w="${w#*,}" ;; *) break ;; esac
            done
            continue ;;
        esac
        _hgr_uv_spec "$v" || { _hgr_uv_badspec "$v"; return 1; }
        _HGR_UV_SPECS+=("$v")
        continue
      fi
      _hgr_uv_spec "$a" || { _hgr_uv_badspec "$a"; return 1; }
      if [ -n "$_HGR_UV_LABEL" ]; then
        UNCHECKED_REASON="'$a' $_HGR_UV_NOTUND: uv tool install takes one package"; UNCHECKED_HINT=""
        return 1
      fi
      _HGR_UV_LABEL="$a"
      _HGR_UV_SPECS=("$a" ${_HGR_UV_SPECS[@]+"${_HGR_UV_SPECS[@]}"})
      continue
    fi
    # The project form.
    case "$a" in
      --dev) _HGR_UV_FLAGS+=("$a"); continue ;;
      --group|--optional|--package|--index)
        [ "$i" -lt "$n" ] || { UNCHECKED_REASON="'$a' $_HGR_UV_NOTUND"; UNCHECKED_HINT=""; return 1; }
        v="${USER_ARGS[$i]}"; i=$((i + 1))
        case "$v" in -*) UNCHECKED_REASON="'$a' $_HGR_UV_NOTUND"; UNCHECKED_HINT=""; return 1 ;; esac
        if [ "$a" = --index ] && ! _hgr_uv_index_ok "$v"; then
          UNCHECKED_REASON="$_HGR_UV_IDX_REASON"; UNCHECKED_HINT=""; return 1
        fi
        _HGR_UV_FLAGS+=("$a" "$v"); continue ;;
      --index=*)
        _hgr_uv_index_ok "${a#--index=}" || { UNCHECKED_REASON="$_HGR_UV_IDX_REASON"; UNCHECKED_HINT=""; return 1; }
        _HGR_UV_FLAGS+=("$a"); continue ;;
      --group=?*|--optional=?*|--package=?*)
        _HGR_UV_FLAGS+=("$a"); continue ;;
      -*) UNCHECKED_REASON="'$a' $_HGR_UV_NOTUND"; UNCHECKED_HINT=""; return 1 ;;
    esac
    _hgr_uv_spec "$a" || { _hgr_uv_badspec "$a"; return 1; }
    _HGR_UV_SPECS+=("$a")
    if [ -n "$_HGR_UV_LABEL" ]; then _HGR_UV_LABEL="$_HGR_UV_LABEL, $a"; else _HGR_UV_LABEL="$a"; fi
  done
  if [ -z "$_HGR_UV_LABEL" ]; then
    USAGE_MSG="no package given"
    [ "$_HGR_UV_FORM" != project ] || USAGE_MSG="no package given (a tool named 'add': hiveguard add uv 'add>=0')"
    return 2
  fi
  # The tool form's label names the --with packages too.
  if [ "$_HGR_UV_FORM" = tool ]; then
    _HGR_UV_LABEL="${_HGR_UV_SPECS[0]}"
    i=1
    while [ "$i" -lt "${#_HGR_UV_SPECS[@]}" ]; do
      _HGR_UV_LABEL="$_HGR_UV_LABEL, ${_HGR_UV_SPECS[$i]}"; i=$((i + 1))
    done
  fi
  # Required names: the name part of every spec, folded.
  for a in "${_HGR_UV_SPECS[@]}"; do
    nm="${a%%[!A-Za-z0-9._-]*}"
    v="$(_hgr_uv_fold "$nm")" || { UNCHECKED_REASON="internal: a package name could not be read"; return 1; }
    [ -n "$v" ] || { UNCHECKED_REASON="internal: a package name could not be read"; return 1; }
    _HGR_UV_NAMES+=("$v")
  done
  return 0
}

hg_plan_uv() {
  local rc=0
  _hgr_uv_parse || rc=$?
  [ "$rc" != 2 ] || return 2
  case "$_HGR_UV_FORM" in
    project)
      INSTALL_ARGV=(uv "${USER_ARGS[@]}" --no-build)
      INSTALL_ARGV_UNCHECKED=(uv "${USER_ARGS[@]}") ;;
    tool)
      INSTALL_ARGV=(uv tool install "${USER_ARGS[@]}" --no-build)
      INSTALL_ARGV_UNCHECKED=(uv tool install "${USER_ARGS[@]}") ;;
    *) return 1 ;;      # pip / tool: no install command (--allow-unchecked does not apply)
  esac
  [ "$rc" = 0 ] || return 1
  PKG_LABEL="$_HGR_UV_LABEL"
  return 0
}

# _hgr_uv_failed <rc> <stderr file> [project] — the reason for a non-zero exit:
# the first `error:` line, else the first `  ×` or `Because` line, else the
# last non-empty line; a `hint:` line (or, in the project form, the build
# hint) as the hint. Returns 1.
_hgr_uv_failed() {
  local rc="$1" err="$2" msg hint="" g=1
  grep -q -E '^error:' "$err" 2>/dev/null && g=0
  if [ "$g" = 0 ]; then
    msg="$(hg_first_line "$err" '^error:')" || msg=""
  else
    msg="$(hg_first_line "$err" '^  ×|^Because')" || msg=""
  fi
  if grep -q -E '^hint:' "$err" 2>/dev/null; then
    hint="$(hg_first_line "$err" '^hint:')" || hint=""
  fi
  if [ "${3:-}" = project ] && grep -q -F -e 'The build backend returned an error' -e 'Failed to build' "$err" 2>/dev/null; then
    hint="$_HGR_UV_BUILD_HINT"
  fi
  hg_resolve_failed uv "$rc" "$msg"
  [ "$rc" = 124 ] || UNCHECKED_HINT="$hint"
  return 1
}

# _hgr_uv_nul <file> — 0 when the file holds no NUL byte.
_hgr_uv_nul() {
  local a b
  a="$(wc -c < "$1")" || return 1
  b="$(LC_ALL=C tr -d '\000' < "$1" | wc -c)" || return 1
  [ "$((10#${a// /}))" = "$((10#${b// /}))" ]
}

# _hgr_uv_count_req <file> — prints the number of `name==version` lines; 1
# when any line that is not blank or a comment is something else.
_hgr_uv_count_req() {
  [ -f "$1" ] && [ ! -L "$1" ] && [ -s "$1" ] || return 1
  _hgr_uv_nul "$1" || return 1
  LC_ALL=C awk '
    /^[ \t]*$/ { next }
    /^[ \t]*#/ { next }
    /^[A-Za-z0-9]([A-Za-z0-9._-]*[A-Za-z0-9])?(\[[A-Za-z0-9._,-]+\])?==[A-Za-z0-9.+!_-]+$/ { n++; next }
    { bad = 1 }
    END { if (bad || n < 1) exit 1; print n }
  ' "$1"
}

# _hgr_uv_count_lock <file> — reads every [[package]] block of a uv.lock.
# Prints the number of blocks from an http(s) registry, or `NONREG name|kind`
# for the first block that comes from elsewhere: git, url, path, directory, a
# registry that is a local folder (kind "local registry"), any other kind, and
# an editable or virtual block that is neither the project itself (".") nor a
# member listed in [manifest]. 1 when a block has no name or no / several /
# an unreadable source line, when a name is not a plain package name, or when
# there is no registry block.
_hgr_uv_count_lock() {
  [ -f "$1" ] && [ ! -L "$1" ] && [ -s "$1" ] || return 1
  _hgr_uv_nul "$1" || return 1
  LC_ALL=C awk '
    function fold(s) { s = tolower(s); gsub(/[-_.]+/, "-", s); return s }
    function nonreg(n, k) { if (first == "") first = n "|" k }
    function close_block() {
      if (!inb) return
      inb = 0
      if (src != 1 || name == "") { bad = 1; return }
      if (kind == "registry") {
        if (val ~ /^https?:\/\/[^\/]/) { reg++; return }
        nonreg(name, "local registry"); return
      }
      if ((kind == "editable" || kind == "virtual") && (val == "." || (fold(name) in mem))) return
      nonreg(name, kind)
    }
    # A header is known only byte for byte: a line starting (after blanks)
    # with [ in any other spelling (indented, spaced, quoted, a trailing
    # comment) makes the lock unreadable (review U1, fail closed).
    /^[ \t]*\[/ {
      if ($0 == "[manifest]") { close_block(); inman = 1; inmem = 0 }
      else if ($0 == "[[package]]") { close_block(); inman = 0; inmem = 0; inb = 1; src = 0; name = ""; kind = ""; val = ""; blocks++ }
      else if ($0 ~ /^\[package(\.[a-z][a-z0-9-]*)+\]$/ || $0 ~ /^\[\[package(\.[a-z][a-z0-9-]*)+\]\]$/) { }
      else if ($0 ~ /^\[[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*)*\]$/ || $0 ~ /^\[\[[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*)*\]\]$/) { close_block(); inman = 0; inmem = 0 }
      else bad = 1
      next
    }
    inman && /^members[ \t]*=/ { inmem = 1 }
    inmem {
      line = $0
      while (match(line, /"[^"]*"/)) { mem[fold(substr(line, RSTART + 1, RLENGTH - 2))] = 1; line = substr(line, RSTART + RLENGTH) }
      if ($0 ~ /\]/) inmem = 0
      next
    }
    inb && /^name[ \t]*=/ {
      if ($0 ~ /^name = "[A-Za-z0-9._-]+"[ \t]*$/) { name = $0; sub(/^name = "/, "", name); sub(/"[ \t]*$/, "", name) }
      else bad = 1
      next
    }
    inb && /^source[ \t]*=/ {
      src++
      if ($0 ~ /^source = \{ [a-z][a-z-]* = "[^"]*" \}[ \t]*$/) {
        kind = $0; sub(/^source = \{ /, "", kind); sub(/ = ".*$/, "", kind)
        val = $0; sub(/^source = \{ [a-z][a-z-]* = "/, "", val); sub(/" \}[ \t]*$/, "", val)
      } else bad = 1
      next
    }
    END {
      close_block()
      if (bad) exit 1
      if (first != "") print "NONREG " first
      else if (blocks < 1 || reg < 1) exit 1
      else print reg
    }
  ' "$1"
}

# _hgr_uv_pins <uv.lock> <out> — writes `name==version` (pep503 name) for every
# registry block of the lock to <out>, in lock order, one line per name: the
# constraints file of D§16.1 (b). The project itself and workspace members
# (editable / virtual) are not written; any other kind was already stopped by
# _hgr_uv_count_lock. No extra is written: a constraint pins a version only,
# and installs nothing by itself. Prints nothing when every name has one
# version. A forked lock (a wide requires-python, or a split by platform)
# holds several versions of a name, each block with its `resolution-markers`:
# then every block of such a name is written as `name==version ; <marker>`
# (several markers joined as `(m1) or (m2)`), the rest stay plain, in block
# order, and `FORKED` is printed (owner decision 2026-12-03; uv 0.9.30 and 0.13.12 were seen
# to hold each range to its pin). Fail closed — prints `MULTI name` and writes
# nothing when a block of a forked name has no marker, the same version twice,
# its markers in any form other than one `    "<marker>",` per line, or a
# marker outside letters, digits, blank and _ . ' ( ) < > = ! ~ - (no quote,
# backslash, # ; $ or backtick), empty, or with a `--` or ` -` (nothing from
# the lock can add a line or an option to the file). 1 when a registry block
# has no version, several, one in another spelling, or there is none.
_hgr_uv_pins() {
  LC_ALL=C awk -v out="$2" -v q='\047' '
    function fold(s) { s = tolower(s); gsub(/[-_.]+/, "-", s); return s }
    function close_block(  n) {
      if (!inb) return
      if (inrm) rmbad = 1
      inb = 0; inrm = 0
      if (kind != "registry") return
      if (nver != 1 || ver == "" || name == "") { bad = 1; return }
      n = fold(name)
      if ((n SUBSEP ver) in ent) dup[n] = 1
      ent[n SUBSEP ver] = 1
      ne++; en[ne] = n; ev[ne] = ver; em[ne] = (rmbad || nrm < 1) ? "" : rm
      if (n in seen) { if (seen[n] != ver) { if (!(n in multi)) mord[++nm] = n; multi[n] = 1 }; return }
      seen[n] = ver; order[++cnt] = n
    }
    function okm(s) { return s ~ ("^[A-Za-z0-9 _.()<>=!~" q "-]+$") && s !~ /--/ && s !~ / -/ && s !~ /^-/ }
    /^[ \t]*\[/ {
      if ($0 == "[[package]]") { close_block(); inb = 1; sb = 0; name = ""; kind = ""; ver = ""; nver = 0; inrm = 0; rm = ""; nrm = 0; rmbad = 0; hadrm = 0 }
      else if ($0 ~ /^\[package(\.[a-z][a-z0-9-]*)+\]$/ || $0 ~ /^\[\[package(\.[a-z][a-z0-9-]*)+\]\]$/) { sb = 1; inrm = 0 }
      else close_block()
      next
    }
    inrm {
      if ($0 == "]") { inrm = 0; if (nrm > 1) rm = rm ")"; next }
      if ($0 ~ /^    "[^"]*",$/) {
        m = $0; sub(/^    "/, "", m); sub(/",$/, "", m)
        if (!okm(m)) rmbad = 1
        else if (nrm++ == 0) rm = m
        else { if (nrm == 2) rm = "(" rm; rm = rm ") or (" m }
      } else rmbad = 1
      next
    }
    inb && !sb && /^resolution-markers[ \t]*=/ { if ($0 == "resolution-markers = [" && !hadrm) inrm = 1; else rmbad = 1; hadrm = 1; next }
    inb && !sb && /^name = "/ { name = $0; sub(/^name = "/, "", name); sub(/"[ \t]*$/, "", name); next }
    inb && !sb && /^source = \{ / { kind = $0; sub(/^source = \{ /, "", kind); sub(/ = ".*$/, "", kind); next }
    inb && !sb && /^version[ \t]*=/ {
      nver++
      if ($0 ~ /^version = "[A-Za-z0-9.+!_-]+"$/) { ver = $0; sub(/^version = "/, "", ver); sub(/"$/, "", ver) }
      else bad = 1
      next
    }
    function forked(  i, j) {
      for (j = 1; j <= nm; j++) if (dup[mord[j]]) { print "MULTI " mord[j]; return }
      for (i = 1; i <= ne; i++) if ((en[i] in multi) && em[i] == "") { print "MULTI " en[i]; return }
      for (i = 1; i <= ne; i++) {
        if (en[i] in multi) print en[i] "==" ev[i] " ; " em[i] > out
        else if (!(en[i] in done)) { done[en[i]] = 1; print en[i] "==" seen[en[i]] > out }
      }
      print "FORKED"
    }
    END {
      close_block()
      if (bad || cnt < 1) exit 1
      if (nm < 1) for (i = 1; i <= cnt; i++) print order[i] "==" seen[order[i]] > out
      else forked()
    }
  ' "$1"
}

# _hgr_uv_hold — D§16.1 (b), owner decision 2026-12-03: the project form's
# install gets the checked tree as a constraints file in the run's temp folder
# (safe-add keeps that folder while an install command names a path inside it).
# uv takes the user's UV_CONSTRAINT only when no --constraints flag is given,
# so its files are handed on as flags as well, split at blanks as uv splits
# them: both apply. Sets INSTALL_ARGV and the note (the per-range note for a
# forked lock); when _hgr_uv_pins cannot pass on the range of a name with two
# versions, keeps the plain install and the re-resolution note.
_hgr_uv_hold() {
  local f="$TMP/uv/constraints.txt" r rest e held nuc=0
  local -a uc
  uc=()
  r="$(_hgr_uv_pins "$PROJ_NEW_LOCK" "$f")" || { rm -f "$f"; UNCHECKED_REASON="$_HGR_UV_UNREAD_LOCK"; UNCHECKED_HINT=""; return 1; }
  case "$r" in
    "MULTI "*)
      rm -f "$f"
      TREE_NOTES+=("$_HGR_UV_NOTHELD '${r#MULTI }'$_HGR_UV_NOTHELD_WHY" "$_HGR_UV_NOTE_AGAIN")
      return 0 ;;
    '') held="$_HGR_UV_NOTE_HELD" ;;
    FORKED) held="$_HGR_UV_NOTE_HELD_FORK" ;;
    *) rm -f "$f"; UNCHECKED_REASON="$_HGR_UV_UNREAD_LOCK"; UNCHECKED_HINT=""; return 1 ;;
  esac
  [ -f "$f" ] && [ -s "$f" ] || { UNCHECKED_REASON="$_HGR_UV_UNREAD_LOCK"; UNCHECKED_HINT=""; return 1; }
  rest="${UV_CONSTRAINT:-}"
  while [ -n "$rest" ]; do
    e="${rest%% *}"
    if [ "$e" = "$rest" ]; then rest=""; else rest="${rest#* }"; fi
    [ -n "$e" ] || continue
    uc+=(--constraints "$e"); nuc=$((nuc + 1))
  done
  INSTALL_ARGV=(uv "${USER_ARGS[@]}" --no-build ${uc[@]+"${uc[@]}"} --constraints "$f")
  TREE_NOTES+=("$held")
  [ "$nuc" = 0 ] || TREE_NOTES+=("$_HGR_UV_NOTE_UVC")
  return 0
}

# _hgr_uv_conf_one <file> [optional] — 1 with the reason when a uv settings
# file has a [pip] table (the compile reads it, `uv tool install` does not) or
# cannot be read; a missing optional file is fine.
_hgr_uv_conf_one() {
  local f="$1" shown rc=0
  shown="$(_hgr_uv_tilde "$f")" || shown="$f"
  if [ ! -e "$f" ] && [ ! -L "$f" ]; then
    [ "${2:-}" = optional ] && return 0
    UNCHECKED_REASON="$shown $_HGR_UV_CONF_UNREAD"; UNCHECKED_HINT=""; return 1
  fi
  if [ ! -f "$f" ] || [ ! -r "$f" ]; then
    UNCHECKED_REASON="$shown $_HGR_UV_CONF_UNREAD"; UNCHECKED_HINT=""; return 1
  fi
  # A backslash before the first = (an escaped key or table name) is a
  # spelling the pattern below cannot see through (review U3).
  LC_ALL=C grep -q -E '^[^=]*\\' "$f" 2>/dev/null || rc=$?
  [ "$rc" = 1 ] || { UNCHECKED_REASON="$shown $_HGR_UV_CONF_UNREAD"; UNCHECKED_HINT=""; return 1; }
  rc=0
  LC_ALL=C grep -q -E "$_HGR_UV_RE_PIP" "$f" 2>/dev/null || rc=$?
  case "$rc" in
    0) UNCHECKED_REASON="$shown $_HGR_UV_CONF_PIP"; UNCHECKED_HINT=""; return 1 ;;
    1) return 0 ;;
    *) UNCHECKED_REASON="$shown $_HGR_UV_CONF_UNREAD"; UNCHECKED_HINT=""; return 1 ;;
  esac
}

# _hgr_uv_pyproj <file> — prints `uv` when a pyproject.toml holds a [tool.uv…]
# table, a top-level tool.uv / tool = key or a uv key under [tool]; `odd` when
# a table header is in a spelling this reader does not know byte for byte;
# nothing when neither.
_hgr_uv_pyproj() {
  LC_ALL=C awk -v q="'" '
    BEGIN { re_top = "^[ \t]*[\"" q "]?tool[\"" q "]?[ \t]*[.=]"; re_uv = "^[ \t]*[\"" q "]?uv[\"" q "]?[ \t]*[.=]" }
    /^[ \t]*\[/ {
      h = $0
      if (h ~ /^\[[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)*\]$/) h = substr(h, 2, length(h) - 2)
      else if (h ~ /^\[\[[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)*\]\]$/) h = substr(h, 3, length(h) - 4)
      else { odd = 1; next }
      tbl = h; hdr = 1
      if (h == "tool.uv" || index(h, "tool.uv.") == 1) uv = 1
      next
    }
    !hdr && $0 ~ re_top { uv = 1 }
    tbl == "tool" && $0 ~ re_uv { uv = 1 }
    END { if (uv) print "uv"; else if (odd) print "odd" }
  ' "$1"
}

# _hgr_uv_walk <dir> <hint> — 1 with the reason when <dir> or a folder above
# it holds a file `uv tool install` may read (review U2).
_hgr_uv_walk() {
  local d="$1" h="$2" n f shown r
  while :; do
    for n in $_HGR_UV_UP_NAMES; do
      f="${d%/}/$n"
      [ -e "$f" ] || [ -L "$f" ] || continue
      shown="$(_hgr_uv_tilde "$f")" || shown="$f"
      if [ "$n" = pyproject.toml ]; then
        if [ -f "$f" ] && [ -r "$f" ] && r="$(_hgr_uv_pyproj "$f")"; then
          case "$r" in
            '') continue ;;
            uv) UNCHECKED_REASON="$shown $_HGR_UV_UP_R" ;;
            *) UNCHECKED_REASON="$shown $_HGR_UV_UP_U" ;;
          esac
        else
          UNCHECKED_REASON="$shown $_HGR_UV_UP_U"
        fi
      else
        UNCHECKED_REASON="$shown $_HGR_UV_UP_R"
      fi
      UNCHECKED_HINT="$h"
      return 1
    done
    [ "$d" = / ] && return 0
    d="${d%/*}"
    [ -n "$d" ] || d=/
  done
}

# _hgr_uv_up — the tool form's check runs in an empty temporary folder: uv.toml,
# a pyproject.toml with [tool.uv] or a .python-version(s) from the temporary
# folder up stops the check. The same files in or above the user's folder do
# not (owner decision, final fix wave: no longer a stop).
_hgr_uv_up() {
  _hgr_uv_walk "$TMP" "$_HGR_UV_UP_TMPHINT" || return 1
  return 0
}

# _hgr_uv_conf — the tool form's stop for settings only the compile reads:
# UV_CONFIG_FILE (must be readable), the user file, every XDG_CONFIG_DIRS
# entry and the system files.
_hgr_uv_conf() {
  local f rest e
  if [ -n "${UV_CONFIG_FILE:-}" ]; then _hgr_uv_conf_one "$UV_CONFIG_FILE" || return 1; fi
  if [ -n "${XDG_CONFIG_HOME:-}" ]; then f="$XDG_CONFIG_HOME/uv/uv.toml"; else f="${HOME:-}/.config/uv/uv.toml"; fi
  _hgr_uv_conf_one "$f" optional || return 1
  rest="${XDG_CONFIG_DIRS:-}"
  while [ -n "$rest" ]; do
    e="${rest%%:*}"
    if [ "$e" = "$rest" ]; then rest=""; else rest="${rest#*:}"; fi
    [ -z "$e" ] || _hgr_uv_conf_one "$e/uv/uv.toml" optional || return 1
  done
  rest="$_HGR_UV_SYSCONF"
  while [ -n "$rest" ]; do
    e="${rest%%:*}"
    if [ "$e" = "$rest" ]; then rest=""; else rest="${rest#*:}"; fi
    [ -z "$e" ] || _hgr_uv_conf_one "$e" optional || return 1
  done
  return 0
}

# _hgr_uv_tilde <path> — the path with the home folder written as ~.
_hgr_uv_tilde() {
  local p="$1" h=""
  if [ -n "${HOME:-}" ] && [ "$HOME" != / ]; then
    h="$(_hgr_uv_in "$HOME" pwd -P 2>/dev/null)" || h="$HOME"
    case "$p" in
      "$h") p="~" ;;
      "$h"/*) p="~${p#"$h"}" ;;
      "$HOME") p="~" ;;
      "$HOME"/*) p="~${p#"$HOME"}" ;;
    esac
  fi
  printf '%s\n' "$p"
}

# The tool form: uv pip compile, the specs on standard input.
_hgr_uv_tool() {
  local d="$TMP/uv" rc=0 n
  mkdir -p "$d/cwd" || { UNCHECKED_REASON="internal: the working folder for uv could not be made"; return 1; }
  printf '%s\n' "${_HGR_UV_SPECS[@]}" > "$d/in.txt" \
    || { UNCHECKED_REASON="internal: the working folder for uv could not be written"; return 1; }
  # run_bounded gives its command an empty standard input; the sh -c start
  # hands uv the spec file instead (plan T13 (1)). The folder is an empty one:
  # a tool ignores the project in the user's folder (D§5.3).
  # The compile alone reads VIRTUAL_ENV, CONDA_PREFIX and UV_SYSTEM_PYTHON
  # (`uv tool install` ignores them): it runs without them, and never
  # downloads a Python (review R2, R4).
  _hgr_uv_conf || return 1
  _hgr_uv_up || return 1
  run_bounded "$HG_TIMEOUT" "$d/compile.out" "$d/compile.err" \
    _hgr_uv_in "$d/cwd" env -u VIRTUAL_ENV -u CONDA_PREFIX -u UV_SYSTEM_PYTHON UV_PYTHON_DOWNLOADS=never \
    sh -c 'f="$1"; shift; exec "$@" < "$f"' sh "$d/in.txt" \
    uv pip compile - -o "$d/requirements.txt" --quiet --no-build || rc=$?
  if [ "$rc" -ne 0 ]; then
    _hgr_uv_failed "$rc" "$d/compile.err"
    return 1
  fi
  n="$(_hgr_uv_count_req "$d/requirements.txt")" || { UNCHECKED_REASON="$_HGR_UV_UNREAD_TOOL"; UNCHECKED_HINT=""; return 1; }
  case "$n" in ''|*[!0-9]*) UNCHECKED_REASON="$_HGR_UV_UNREAD_TOOL"; UNCHECKED_HINT=""; return 1 ;; esac
  TREE_LOCKS=("$d/requirements.txt")
  TREE_MIN=("$n")
  TREE_BASE=("")
  TREE_BASE_SUM=("")
  TREE_NAMES=("${_HGR_UV_NAMES[@]}")
  TREE_SKIP=()
  TREE_FOLD=pep503
  TREE_WHERE="$_HGR_UV_WHERE_TOOL"
  # The name is the folded one: grammar-checked and pep503, safe to print.
  TREE_NOTES=("$_HGR_UV_NOTE_AGAIN" "$(printf "$_HGR_UV_NOTE_NOBUILD" "${_HGR_UV_NAMES[0]}")")
  return 0
}

# _hgr_uv_add_argv — the one resolution argv of the project form. Built in
# one assignment that ends in --no-sync --no-build, whatever the flags (R5 d).
_hgr_uv_add_argv() {
  _HGR_UV_ARGV=(uv add "${_HGR_UV_SPECS[@]}" ${_HGR_UV_FLAGS[@]+"${_HGR_UV_FLAGS[@]}"} --no-sync --no-build)
}

# The project form: prepare, uv add in the copy, settle.
_hgr_uv_project() {
  local d="$TMP/uv" rc=0 n root names a
  hg_project_prepare uv || return 1
  if [ "${PROJ_MODE:-}" = none ]; then
    UNCHECKED_REASON="$_HGR_UV_NOPROJ"; UNCHECKED_HINT="$_HGR_UV_NOPROJ_HINT"
    return 1
  fi
  [ "${PROJ_MODE:-}" = project ] && [ -n "${PROJ_COPY_CWD:-}" ] && [ -d "$PROJ_COPY_CWD" ] \
    || { UNCHECKED_REASON="internal: the project copy for uv is missing"; UNCHECKED_HINT=""; return 1; }
  _hgr_uv_add_argv
  run_bounded "$HG_TIMEOUT" "$d/add.out" "$d/add.err" \
    _hgr_uv_in "$PROJ_COPY_CWD" env UV_PROJECT_ENVIRONMENT="$d/env" UV_PYTHON_DOWNLOADS=never "${_HGR_UV_ARGV[@]}" || rc=$?
  if [ "$rc" -ne 0 ]; then
    _hgr_uv_failed "$rc" "$d/add.err" project
    return 1
  fi
  hg_project_settle uv || return 1
  n="$(_hgr_uv_count_lock "$PROJ_NEW_LOCK")" || { UNCHECKED_REASON="$_HGR_UV_UNREAD_LOCK"; UNCHECKED_HINT=""; return 1; }
  case "$n" in
    "NONREG "*"|"*)
      a="${n#NONREG }"
      UNCHECKED_REASON="'${a%%|*}' in uv.lock does not come from a registry (${a#*|}); the scanner checks registry names only; not covered"
      UNCHECKED_HINT=""
      return 1 ;;
    ''|*[!0-9]*) UNCHECKED_REASON="$_HGR_UV_UNREAD_LOCK"; UNCHECKED_HINT=""; return 1 ;;
  esac
  root="$(_hgr_uv_tilde "$PROJ_ROOT")" || root="$PROJ_ROOT"
  TREE_LOCKS=("$PROJ_NEW_LOCK")
  TREE_MIN=("$n")
  TREE_BASE=("$PROJ_BASE")
  TREE_BASE_SUM=("$PROJ_BASE_SUM")
  TREE_NAMES=("${_HGR_UV_NAMES[@]}")
  TREE_SKIP=()
  TREE_FOLD=pep503
  TREE_WHERE="resolved by uv in a throwaway copy of this project ($root) — your project was not touched"
  [ -n "$PROJ_BASE" ] || TREE_NOLOCK=uv.lock
  TREE_NOTES=()
  if [ "${PROJ_NOCHANGE:-}" = 1 ]; then
    names=""
    for a in "${_HGR_UV_NAMES[@]}"; do names="${names:+$names, }$a"; done
    TREE_NOTES=("this add changes nothing: $names already in $PROJ_LOCK_NAME; checked as the lockfile has it")
  fi
  _hgr_uv_hold || return 1
  return 0
}

hg_resolve_uv() {
  local rc=0
  _hgr_uv_parse || rc=$?
  if [ "$rc" != 0 ]; then
    [ -n "${UNCHECKED_REASON:-}" ] || UNCHECKED_REASON="internal: the uv arguments could not be read"
    return 1
  fi
  hg_need uv || return 1
  if [ "$_HGR_UV_FORM" = project ]; then
    _hgr_uv_project || return 1
    return 0
  fi
  _hgr_uv_tool || return 1
  return 0
}
