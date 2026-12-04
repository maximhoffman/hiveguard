# add-resolve-pip.sh — the pip resolver of `hiveguard add` (design D§5.2, plan T5).
# Sourced by bin/safe-add; defines hg_plan_pip and hg_resolve_pip and nothing
# else of its own but helpers named _hgr_pip_* and constants named _HGR_PIP_*.
#
# The plan picks the Python the install will use and reads every argument
# (and every requirement or constraint file they name) before pip runs: only
# names of prebuilt packages pass (critical core E). A local path, archive,
# URL, VCS reference, editable install or source build is refused, and so is
# any argument form this file does not know — never passed through.
#
# The resolution asks pip for a dry run restricted to prebuilt packages
# (`--only-binary=:all: --dry-run --report`) after the pip configuration has
# been checked for settings that would add packages the reader never saw. The
# report's install list becomes a requirements.txt the scanner reads.

_HGR_PIP_LOCAL="is a local path, archive or URL: pip runs its build code before anything can be checked"
_HGR_PIP_BUILD="makes pip build packages from source, which runs their code before it can be checked"
_HGR_PIP_NU="is not understood by the check (pip)"
_HGR_PIP_NOFILE="names a file the check could not read"
_HGR_PIP_URLFILE="is a URL: the check reads only local requirement files"
_HGR_PIP_ENVVAR="uses an environment variable; the check cannot tell what pip will read"
_HGR_PIP_MANY="more than 20 requirement and constraint files in one run; not covered"
_HGR_PIP_MAXFILES=20
_HGR_PIP_BYTES="has bytes or an encoding line the check cannot read the way pip does; not covered"
# The guard's catalogue (design 16.6 c): consulted, or not and why.
_HGR_PIP_GUARD_CAT="note: bumblebee guard does not cover 'python -m pip'; hiveguard compared the checked versions with its catalogue instead"
_HGR_PIP_GUARD_NOCAT="note: bumblebee guard does not cover 'python -m pip', and its catalogue was not consulted"
_HGR_PIP_GUARD_TAIL="; this install is checked by hiveguard only"
_HGR_PIP_GUARD_UNCH="note: bumblebee guard does not cover 'python -m pip'; an unchecked install is checked by nothing"
# PEP 508, the subset the reader accepts: a name, extras, version clauses, a
# marker. Nothing in it can name a path or a URL.
_HGR_PIP_NAME_RE='[A-Za-z0-9]([A-Za-z0-9._-]*[A-Za-z0-9])?'
_HGR_PIP_SPEC_RE='(===|==|!=|<=|>=|~=|<|>) *[A-Za-z0-9.*+!_-]+'
_HGR_PIP_REQ_RE="^ *${_HGR_PIP_NAME_RE}( *\\[ *${_HGR_PIP_NAME_RE}( *, *${_HGR_PIP_NAME_RE})* *\\])?( *${_HGR_PIP_SPEC_RE}( *, *${_HGR_PIP_SPEC_RE})*)?( *; *[A-Za-z0-9 ._'\"<>=!~()-]+)? *\$"
_HGR_PIP_VER_RE='^[A-Za-z0-9.+!_-]+$'
# The configuration keys that may be set (from PIP_* or `pip config list`):
# they change where pip looks, how it talks or where it installs, never which
# packages beyond the reader's view (probe Y4). Any other key → not checked.
# config-file only names the file pip reads; that file's keys are in the same
# listing and are checked one by one.
_HGR_PIP_CFG_OK=" index-url extra-index-url trusted-host timeout default-timeout retries cache-dir no-cache-dir proxy cert client-cert disable-pip-version-check no-input quiet verbose pre prefer-binary only-binary upgrade upgrade-strategy user target prefix break-system-packages require-virtualenv keyring-provider no-color progress-bar no-python-version-warning config-file "
_HGR_PIP_DEFAULT_HOST="files.pythonhosted.org"
_HGR_PIP_CRED_RE='([A-Za-z][A-Za-z0-9+.-]*://)[^/?#[:space:]]*@'
_HGR_PIP_SHOWMAX=120
_HGR_PIP_EMPTY_NOTE="note: pip runs from an empty folder, so no file in this folder can load in place of pip's own code; relative paths in the command were made absolute"
_HGR_PIP_RELTAIL="pip runs from an empty folder, where a relative path would name another place; not covered"
# `pip --version`: "pip <major>.<minor>[.<patch>…] from …". The check needs
# 22.2 (--dry-run, --report); it never upgrades pip itself.
_HGR_PIP_PIPVER_RE='^pip (([0-9]+)\.([0-9]+)[0-9A-Za-z.+-]*) '
_HGR_PIP_OLD_HINT="upgrade pip in that environment, then repeat: "
_HGR_PIP_PIPVER=""

# _hgr_pip_show <text> — the text a reason may echo (N4): every
# `scheme://user[:pass]@` becomes `scheme://***@` (up to the last @ before
# the host ends, as a URL parser reads it), then at most 120 characters.
# Sets _HGR_PIP_SHOWN; no subshell.
_hgr_pip_show() {
  local s="$1" out="" m
  while [[ $s =~ $_HGR_PIP_CRED_RE ]]; do
    m="${BASH_REMATCH[0]}"
    out="$out${s%%"$m"*}${BASH_REMATCH[1]}***@"
    s="${s#*"$m"}"
  done
  s="$out$s"
  [ "${#s}" -gt "$_HGR_PIP_SHOWMAX" ] && s="${s:0:$_HGR_PIP_SHOWMAX}…"
  _HGR_PIP_SHOWN="$s"
}

# _hgr_pip_no <text> <tail> — UNCHECKED_REASON "'<text, shown>' <tail>".
_hgr_pip_no() {
  _hgr_pip_show "$1"
  UNCHECKED_REASON="'$_HGR_PIP_SHOWN' $2"
}

# Run state of one plan + resolve (reset by hg_plan_pip).
_HGR_PIP_PY=""
_HGR_PIP_NFILES=0
_HGR_PIP_NREQ=0
_HGR_PIP_HASHES=0      # the reader saw --hash or --require-hashes
_HGR_PIP_PLACE=""      # --user, --target or --prefix, when one is given
_HGR_PIP_SAFE=()       # (-P) on Python 3.11+: the current folder off sys.path
_HGR_PIP_ARGS=()       # USER_ARGS with every relative path made absolute (reader)
_HGR_PIP_CWD=""        # the empty folder every pip call of the check runs in
_HGR_PIP_CATNOTE=""    # the note on the guard's catalogue (16.6 c)

# --- helpers --------------------------------------------------------------------

# _hgr_pip_in <dir> <cmd…> — runs the command in <dir>. Called only in a
# subshell: by run_bounded (a background subshell) or inside $(…). The cd and
# the exec never touch the main shell.
_hgr_pip_in() { cd "$1" || return 97; shift; exec "$@"; }

# _hgr_pip_is_local <text> [<dir>] — 0 when pip would read <text> as a local
# path, an archive or a URL: a slash or backslash, a leading . or ~, a scheme,
# an @ (PEP 508 direct reference), an archive suffix, or a file or folder of
# that name in the current folder (or in <dir>, the requirement file's folder),
# with or without its extras and marker.
_hgr_pip_is_local() {
  local w="$1" dir="${2:-}" b c p
  case "$w" in
    */*|*\\*|.*|~*|*://*|[fF][iI][lL][eE]:*|*@*) return 0 ;;
  esac
  b="${w%%;*}"
  b="${b%"${b##*[! ]}"}"; b="${b#"${b%%[! ]*}"}"
  for c in "$w" "$b" "${b%%\[*}"; do
    c="${c%"${c##*[! ]}"}"
    [ -n "$c" ] || continue
    case "$c" in
      *.[wW][hH][lL]|*.[zZ][iI][pP]|*.[eE][gG][gG]|*.[tT][aA][rR]|*.[tT][gG][zZ]|*.[tT][bB][zZ]|\
      *.[tT][xX][zZ]|*.[tT][lL][zZ]|*.[tT][aA][rR].[gG][zZ]|*.[tT][aA][rR].[bB][zZ]2|\
      *.[tT][aA][rR].[xX][zZ]|*.[tT][aA][rR].[lL][zZ]|*.[tT][aA][rR].[lL][zZ][mM][aA]) return 0 ;;
    esac
    for p in "$HG_CWD" "$dir"; do
      [ -n "$p" ] || continue
      if [ -e "$p/$c" ] || [ -L "$p/$c" ]; then return 0; fi
    done
  done
  return 1
}

# _hgr_pip_bytes_ok <abs-path> — 0 when pip would split and decode the file
# the way the reader does (lines at LF, an optional CR before it, UTF-8).
# pip decodes by BOM, by a PEP 263 coding line in the first two lines, or by
# the locale, then splits with str.splitlines(), which also ends a line at a
# lone CR, FF, VT, 0x1c-0x1e, U+0085, U+2028 and U+2029. Refused: NUL, a CR
# not followed by LF, any other control byte but TAB and LF, DEL, any byte
# 0x85 (NEL in a latin-1 locale, so also inside a valid UTF-8 character),
# U+2028/U+2029, a UTF-8 BOM (UTF-16/32 BOMs are NUL or invalid UTF-8),
# invalid UTF-8 (overlong forms, surrogates and cut sequences included), and
# a line with '#' and coding[:=] among the first two. Bytes are read with od,
# so a NUL that bash's read would drop is seen.
_hgr_pip_bytes_ok() {
  local f="$1"
  local -a st
  od -An -v -tu1 "$f" 2>/dev/null | awk '
    { for (i = 1; i <= NF; i++) {
        b = $i + 0; n++
        if (n <= 3) first[n] = b
        if (b == 133) bad = 1
        if (cr) { if (b != 10) bad = 1; cr = 0 }
        if (need > 0) {
          if (b < lo || b > hi) bad = 1
          lo = 128; hi = 191; need--; seq = seq " " b
          if (need == 0 && (seq == " 226 128 168" || seq == " 226 128 169")) bad = 1
        } else if (b < 128) {
          if (b == 13) cr = 1
          else if ((b < 32 && b != 9 && b != 10) || b == 127) bad = 1
        } else {
          seq = " " b; lo = 128; hi = 191
          if (b >= 194 && b <= 223) need = 1
          else if (b == 224) { need = 2; lo = 160 }
          else if ((b >= 225 && b <= 236) || b == 238 || b == 239) need = 2
          else if (b == 237) { need = 2; hi = 159 }
          else if (b == 240) { need = 3; lo = 144 }
          else if (b >= 241 && b <= 243) need = 3
          else if (b == 244) { need = 3; hi = 143 }
          else bad = 1
        }
        if (bad) exit 1
      } }
    END {
      if (cr || need > 0) bad = 1
      if (first[1] == 239 && first[2] == 187 && first[3] == 191) bad = 1
      exit(bad)
    }'
  st=("${PIPESTATUS[@]}")
  [ "${st[0]}" = 0 ] && [ "${st[1]}" = 0 ] || return 1
  if head -n 2 "$f" 2>/dev/null | grep -q -E '#.*coding[:=]'; then return 1; fi
  return 0
}

# _hgr_pip_is_url <value> — 0 when every blank-separated word of <value> is an
# http:// or https:// URL (an index; anything else is a local source).
_hgr_pip_is_url() {
  local w v="${1//$'\n'/ }" n=0
  local -a ws=()
  read -r -a ws <<< "$v" || :
  for w in ${ws[@]+"${ws[@]}"}; do
    case "$w" in
      [hH][tT][tT][pP]://?*|[hH][tT][tT][pP][sS]://?*) n=$((n + 1)) ;;
      *) return 1 ;;
    esac
  done
  [ "$n" -gt 0 ]
}

# _hgr_pip_is_req <text> — 0 when <text> is a requirement of the accepted form.
_hgr_pip_is_req() {
  local re="$_HGR_PIP_REQ_RE"
  [[ $1 =~ $re ]] && return 0
  return 1
}

# _hgr_pip_opt <word> <next> <has-next> <cli|file> — classifies one option.
# Sets _HGR_PIP_KIND (ok, local, build, nu, req, con), _HGR_PIP_EAT (words
# used: 1 or 2), _HGR_PIP_SHOW (the words as given, for a reason),
# _HGR_PIP_FILE (the file named by -r/-c), _HGR_PIP_VAL (the option's value,
# from the next word, after = or after the letter) and _HGR_PIP_ISPATH (1 when
# that value is a path pip reads against its current folder: -r, -c, -t,
# --target, --prefix; pip expands a leading ~ for none of them). Pure;
# always returns 0.
_hgr_pip_opt() {
  local w="$1" nx="$2" hn="$3" ctx="$4" v="" form=""
  _HGR_PIP_KIND=nu; _HGR_PIP_EAT=1; _HGR_PIP_SHOW="$w"; _HGR_PIP_FILE=""
  _HGR_PIP_VAL=""; _HGR_PIP_ISPATH=0
  case "$w" in
    -e|--editable)
      _HGR_PIP_KIND=local
      if [ "$hn" = 1 ]; then _HGR_PIP_EAT=2; _HGR_PIP_SHOW="$w $nx"; fi
      return 0 ;;
    -e?*|--editable=*) _HGR_PIP_KIND=local; return 0 ;;
    --no-binary|--no-binary=*|--use-pep517|--no-use-pep517) _HGR_PIP_KIND=build; return 0 ;;
    -r|--requirement) form=req-sep ;;
    -c|--constraint) form=con-sep ;;
    --requirement=*) form=req-in; v="${w#*=}" ;;
    --constraint=*) form=con-in; v="${w#*=}" ;;
    -r?*) form=req-in; v="${w#-r}" ;;
    -c?*) form=con-in; v="${w#-c}" ;;
    --pre|--prefer-binary) _HGR_PIP_KIND=ok; return 0 ;;
    -U|--upgrade|--user|--no-deps|--force-reinstall|-I|--ignore-installed|\
    --break-system-packages|--no-cache-dir|-q|-v)
      [ "$ctx" = cli ] && _HGR_PIP_KIND=ok
      return 0 ;;
    --require-hashes)
      [ "$ctx" = file ] && _HGR_PIP_KIND=ok
      return 0 ;;
    -i|--index-url|--extra-index-url|--trusted-host|--only-binary) form=val-sep ;;
    --index-url=*|--extra-index-url=*|--trusted-host=*|--only-binary=*) form=val-in; v="${w#*=}" ;;
    --upgrade-strategy|-t|--target|--prefix)
      [ "$ctx" = cli ] || return 0
      form=val-sep ;;
    --upgrade-strategy=*|--target=*|--prefix=*)
      [ "$ctx" = cli ] || return 0
      form=val-in; v="${w#*=}" ;;
    *) return 0 ;;
  esac
  case "$form" in
    *-sep)
      [ "$hn" = 1 ] || return 0
      _HGR_PIP_EAT=2; _HGR_PIP_SHOW="$w $nx"; v="$nx" ;;
  esac
  case "$v" in
    ''|*[[:cntrl:]]*) _HGR_PIP_SHOW="${_HGR_PIP_SHOW//[[:cntrl:]]/?}"; return 0 ;;
  esac
  _HGR_PIP_VAL="$v"
  case "$form" in
    req-*) _HGR_PIP_KIND=req; _HGR_PIP_FILE="$v"; _HGR_PIP_ISPATH=1 ;;
    con-*) _HGR_PIP_KIND=con; _HGR_PIP_FILE="$v"; _HGR_PIP_ISPATH=1 ;;
    *)
      # Only ':all:' keeps the "prebuilt only" rule intact.
      case "$w" in
        --only-binary|--only-binary=*) [ "$v" = ":all:" ] || return 0 ;;
        # An index that is not an http(s) URL is a local source (M2).
        -i|--index-url|--index-url=*|--extra-index-url|--extra-index-url=*)
          _hgr_pip_is_url "$v" || { _HGR_PIP_KIND=local; return 0; } ;;
      esac
      case "$w" in
        -t|--target|--target=*|--prefix|--prefix=*) _HGR_PIP_ISPATH=1 ;;
      esac
      _HGR_PIP_KIND=ok ;;
  esac
  return 0
}

# _hgr_pip_keep <word> <next> — appends to _HGR_PIP_ARGS the words of the
# option _hgr_pip_opt has just classified: as given, or, when its value is a
# path pip reads against its current folder and that path is relative, with
# the path made absolute against the user's folder (pip runs from an empty
# folder). The form is kept: `-r x`, `-rx`, `--requirement=x`. A relative
# path is joined, not normalised: `$HG_CWD/../x` names the same file as
# `../x` from $HG_CWD, symlinks included. A requirement or constraint file
# named inside such a file stays as written: pip reads it against the folder
# of the file that names it (as _hgr_pip_file does), which an absolute outer
# path keeps.
_hgr_pip_keep() {
  local w="$1" nx="$2" v="$_HGR_PIP_VAL" a
  if [ "$_HGR_PIP_ISPATH" != 1 ]; then
    _HGR_PIP_ARGS+=("$w")
    [ "$_HGR_PIP_EAT" = 2 ] && _HGR_PIP_ARGS+=("$nx")
    return 0
  fi
  case "$v" in /*) a="$v" ;; *) a="$HG_CWD/$v" ;; esac
  if [ "$_HGR_PIP_EAT" = 2 ]; then
    _HGR_PIP_ARGS+=("$w" "$a")
  else
    _HGR_PIP_ARGS+=("${w%"$v"}$a")
  fi
  return 0
}

# _hgr_pip_open <req|con> <named> <base-dir> <display-dir> <where> — a file
# named by -r/-c: refuses a URL, a missing or unreadable file and the 21st
# file; otherwise reads it. <where> is the text before the reason tail
# ("'-r x'" or "'-r x' in reqs.txt"). 0, or 1 with UNCHECKED_REASON.
_hgr_pip_open() {
  local mode="$1" f="$2" base="$3" ddir="$4" where="$5" abs disp
  case "$f" in
    *://*|[fF][iI][lL][eE]:*|[hH][tT][tT][pP]:*|[hH][tT][tT][pP][sS]:*)
      UNCHECKED_REASON="$where $_HGR_PIP_URLFILE"; return 1 ;;
  esac
  case "$f" in
    /*) abs="$f"; disp="$f" ;;
    *) abs="$base/$f"; disp="$ddir$f" ;;
  esac
  _HGR_PIP_NFILES=$((_HGR_PIP_NFILES + 1))
  if [ "$_HGR_PIP_NFILES" -gt "$_HGR_PIP_MAXFILES" ]; then
    UNCHECKED_REASON="$_HGR_PIP_MANY"; return 1
  fi
  if [ ! -f "$abs" ] || [ ! -r "$abs" ]; then
    UNCHECKED_REASON="$where $_HGR_PIP_NOFILE"; return 1
  fi
  # Before any line logic (C1, C2): bytes pip would read differently.
  if ! _hgr_pip_bytes_ok "$abs"; then
    UNCHECKED_REASON="'$disp' $_HGR_PIP_BYTES"; return 1
  fi
  _hgr_pip_file "$mode" "$abs" "$disp" || return 1
  return 0
}

# _hgr_pip_file <req|con> <abs-path> <display> — reads one requirement or
# constraint file the way pip does: continuation lines (a trailing backslash)
# joined first, then comments removed (a # at the start or after a space).
# Every line is classified with the same table as the command line; nested
# -r/-c files are followed relative to this file's folder. In a constraint
# file nothing counts as a requirement. 0, or 1 with UNCHECKED_REASON.
_hgr_pip_file() {
  local mode="$1" abs="$2" disp="$3" dir ddir raw pend="" inpend=0 line t rest req i n nmode kind eat
  local -a logical=()
  local -a toks
  dir="${abs%/*}"; [ -n "$dir" ] || dir="/"
  case "$disp" in */*) ddir="${disp%/*}/" ;; *) ddir="" ;; esac
  while IFS= read -r raw || [ -n "$raw" ]; do
    raw="${raw%$'\r'}"
    raw="${raw//$'\t'/ }"
    t="${raw#"${raw%%[! ]*}"}"
    if [ "${raw%\\}" = "$raw" ] || [ "${t#\#}" != "$t" ]; then
      [ "${t#\#}" != "$t" ] && raw=" $raw"
      if [ "$inpend" = 1 ]; then
        logical+=("$pend$raw"); pend=""; inpend=0
      else
        logical+=("$raw")
      fi
    else
      while [ "${raw#\\}" != "$raw" ]; do raw="${raw#\\}"; done
      while [ "${raw%\\}" != "$raw" ]; do raw="${raw%\\}"; done
      pend="$pend$raw"; inpend=1
    fi
  done < "$abs"
  [ "$inpend" = 1 ] && logical+=("$pend")

  for line in ${logical[@]+"${logical[@]}"}; do
    case "$line" in
      "#"*) line="" ;;
      *) line="${line%%[[:space:]]#*}" ;;
    esac
    line="${line#"${line%%[! ]*}"}"; line="${line%"${line##*[! ]}"}"
    [ -n "$line" ] || continue
    case "$line" in
      *[[:cntrl:]]*) _hgr_pip_no "${line//[[:cntrl:]]/?}" "in $disp $_HGR_PIP_NU"; return 1 ;;
      *'${'*) _hgr_pip_no "$line" "in $disp $_HGR_PIP_ENVVAR"; return 1 ;;
    esac
    toks=(); rest="$line"
    while [ -n "$rest" ]; do
      rest="${rest#"${rest%%[! ]*}"}"
      [ -n "$rest" ] || break
      t="${rest%% *}"; toks+=("$t"); rest="${rest#"$t"}"
    done
    n="${#toks[@]}"; i=0; req=""
    while [ "$i" -lt "$n" ]; do
      case "${toks[$i]}" in -*) break ;; esac
      req="$req${req:+ }${toks[$i]}"; i=$((i + 1))
    done
    if [ -n "$req" ]; then
      if _hgr_pip_is_local "$req" "$dir"; then
        _hgr_pip_no "$line" "in $disp $_HGR_PIP_LOCAL"; return 1
      fi
      if ! _hgr_pip_is_req "$req"; then
        _hgr_pip_no "$line" "in $disp $_HGR_PIP_NU"; return 1
      fi
      # After a requirement only --hash may follow (it only narrows).
      while [ "$i" -lt "$n" ]; do
        case "${toks[$i]}" in
          --hash=?*) _HGR_PIP_HASHES=1; i=$((i + 1)) ;;
          *) _hgr_pip_no "$line" "in $disp $_HGR_PIP_NU"; return 1 ;;
        esac
      done
      [ "$mode" = req ] && _HGR_PIP_NREQ=$((_HGR_PIP_NREQ + 1))
      continue
    fi
    # An option line. Quotes would be read by pip's shell-style splitting.
    case "$line" in
      *\'*|*\"*|*\\*) _hgr_pip_no "$line" "in $disp $_HGR_PIP_NU"; return 1 ;;
    esac
    while [ "$i" -lt "$n" ]; do
      if [ $((i + 1)) -lt "$n" ]; then
        _hgr_pip_opt "${toks[$i]}" "${toks[$((i + 1))]}" 1 file
      else
        _hgr_pip_opt "${toks[$i]}" "" 0 file
      fi
      # Kept before a nested file is read: reading it classifies its own options.
      kind="$_HGR_PIP_KIND"; eat="$_HGR_PIP_EAT"
      case "$kind" in
        ok) [ "${toks[$i]}" = --require-hashes ] && _HGR_PIP_HASHES=1 ;;
        local) _hgr_pip_no "$line" "in $disp $_HGR_PIP_LOCAL"; return 1 ;;
        build) _hgr_pip_no "$line" "in $disp $_HGR_PIP_BUILD"; return 1 ;;
        req|con)
          # pip's rule: -r names a requirement file even inside a -c file (L1).
          nmode="$kind"
          _hgr_pip_show "$line"
          _hgr_pip_open "$nmode" "$_HGR_PIP_FILE" "$dir" "$ddir" "'$_HGR_PIP_SHOWN' in $disp" || return 1 ;;
        *) _hgr_pip_no "$line" "in $disp $_HGR_PIP_NU"; return 1 ;;
      esac
      i=$((i + eat))
    done
  done
  return 0
}

# _hgr_pip_read_args — the argument reader (critical core E). Pure: reads
# files, starts nothing. 0 with PKG_LABEL; 1 with UNCHECKED_REASON; 2 with
# USAGE_MSG when nothing to install is named.
_hgr_pip_read_args() {
  local n i w nx hn kind eat show label="" before
  n="${#USER_ARGS[@]}"
  i=0
  _HGR_PIP_ARGS=()
  while [ "$i" -lt "$n" ]; do
    w="${USER_ARGS[$i]}"
    if [ $((i + 1)) -lt "$n" ]; then nx="${USER_ARGS[$((i + 1))]}"; hn=1; else nx=""; hn=0; fi
    case "$w" in
      ''|--|*[[:cntrl:]]*)
        _hgr_pip_no "${w//[[:cntrl:]]/?}" "$_HGR_PIP_NU"; return 1 ;;
      -*)
        _hgr_pip_opt "$w" "$nx" "$hn" cli
        # Kept before a file is read: reading it classifies its own options.
        kind="$_HGR_PIP_KIND"; eat="$_HGR_PIP_EAT"; show="$_HGR_PIP_SHOW"
        case "$kind" in ok|req|con) _hgr_pip_keep "$w" "$nx" ;; esac
        case "$kind" in
          ok)
            # Where the install goes, for the where line (L4).
            if [ -z "$_HGR_PIP_PLACE" ]; then
              case "$w" in
                --user) _HGR_PIP_PLACE=--user ;;
                -t|--target|--target=*) _HGR_PIP_PLACE=--target ;;
                --prefix|--prefix=*) _HGR_PIP_PLACE=--prefix ;;
              esac
            fi ;;
          local) _hgr_pip_no "${show//[[:cntrl:]]/?}" "$_HGR_PIP_LOCAL"; return 1 ;;
          build) _hgr_pip_no "$show" "$_HGR_PIP_BUILD"; return 1 ;;
          req|con)
            before="$_HGR_PIP_NREQ"
            _hgr_pip_show "$show"
            _hgr_pip_open "$kind" "$_HGR_PIP_FILE" "$HG_CWD" "" "'$_HGR_PIP_SHOWN'" || return 1
            # A -c file names packages only through a -r inside it (L1).
            if [ "$kind" = req ] || [ "$_HGR_PIP_NREQ" -gt "$before" ]; then
              label="$label${label:+, }$show"
            fi ;;
          *) _hgr_pip_no "$show" "$_HGR_PIP_NU"; return 1 ;;
        esac
        i=$((i + eat)) ;;
      *)
        if _hgr_pip_is_local "$w"; then
          _hgr_pip_no "$w" "$_HGR_PIP_LOCAL"; return 1
        fi
        if ! _hgr_pip_is_req "$w"; then
          _hgr_pip_no "$w" "$_HGR_PIP_NU"; return 1
        fi
        _HGR_PIP_NREQ=$((_HGR_PIP_NREQ + 1))
        label="$label${label:+, }$w"
        _HGR_PIP_ARGS+=("$w")
        i=$((i + 1)) ;;
    esac
  done
  if [ "$_HGR_PIP_NREQ" -lt 1 ] || [ -z "$label" ]; then
    USAGE_MSG="no package given: name at least one package, or a requirement file that lists one"
    return 2
  fi
  PKG_LABEL="$label"
  return 0
}

# _hgr_pip_safe <dir> <run-dir> — the version question and the flags for this
# Python in _HGR_PIP_SAFE; pip will run from <run-dir>. 0; 1 with
# UNCHECKED_REASON when this Python or, below 3.11, <run-dir> is not covered
# (then no install command at all, not even an unchecked one); 4 with
# UNCHECKED_REASON when the question itself failed or timed out.
# <run-dir> is the check's empty folder (16.2 b) on every path where the
# reader has made the paths absolute; only the unchecked install after a
# refused argument (_hgr_pip_plan_unch) still runs from the user's folder,
# and only there is the folder looked at.
_hgr_pip_safe() {
  local d="$1" here="$2" py="$_HGR_PIP_PY" rc=0 line extra maj min pyv v name bad
  _HGR_PIP_SAFE=()
  # Which Python (H1). `python -m pip` puts the current folder first on
  # sys.path, so a pip.py or pip/ there would run at the first pip call.
  # `-c` puts '' on sys.path too, but this code imports only sys, which is
  # built in and already loaded: nothing is read from the folder.
  run_bounded "$HG_TIMEOUT" "$d/pyver.out" "$d/pyver.err" \
    _hgr_pip_in "$here" "$py" -c 'import sys; print("%d %d" % sys.version_info[:2])' || rc=$?
  if [ "$rc" = 124 ]; then hg_resolve_failed pip "$rc" ""; return 4; fi
  line=""; extra=""
  if [ "$rc" = 0 ]; then
    { IFS= read -r line; IFS= read -r extra; } < "$d/pyver.out" || :
  fi
  if [ "$rc" != 0 ] || [ -n "$extra" ] || ! [[ $line =~ ^([0-9]+)\ ([0-9]+)$ ]]; then
    UNCHECKED_REASON="$py did not say which Python version it is (exit $rc)"
    return 4
  fi
  maj="$((10#${BASH_REMATCH[1]}))"; min="$((10#${BASH_REMATCH[2]}))"; pyv="$maj.$min"
  # N1: UTF-8 mode (3.7+) in the check and the install, so both decode a
  # requirement file alike: pip falls back to the locale encoding, which
  # UTF-8 mode fixes to utf-8.
  if [ "$maj" -lt 3 ] || { [ "$maj" = 3 ] && [ "$min" -lt 7 ]; }; then
    UNCHECKED_REASON="Python $pyv is older than the check supports; not covered"
    return 1
  fi
  if [ "$maj" -gt 3 ] || [ "$min" -ge 11 ]; then
    # 3.11+: -P keeps the folder off sys.path, in the check and the install
    # (kept beside the empty folder as a second protection).
    _HGR_PIP_SAFE=(-P -X utf8)
  elif [ "$here" != "$HG_CWD" ]; then
    # Older, from the empty folder: nothing there can be imported.
    _HGR_PIP_SAFE=(-X utf8)
  else
    _HGR_PIP_SAFE=(-X utf8)
    # Older: no -P. Anything Python would import as pip (pip/, pip.py,
    # pip.pyc, an extension module pip.*.so) stops the check — and the
    # install, which would run it just the same.
    for v in "$HG_CWD/pip" "$HG_CWD"/pip.*; do
      if [ -e "$v" ] || [ -L "$v" ]; then
        UNCHECKED_REASON="this folder holds a file named pip that Python would run instead of pip; not covered"
        UNCHECKED_HINT="run hiveguard add from another folder"
        return 1
      fi
    done
    # N3: any other importable top-level entry could stand in for a module
    # pip imports (json.py, a package with __init__.py, an extension module).
    # A folder without __init__.py is a namespace portion: a real module found
    # later on the path wins over it, so it does not count.
    for v in "$HG_CWD"/* "$HG_CWD"/.*; do
      name="${v##*/}"
      case "$name" in .|..) continue ;; esac
      bad=0
      case "$name" in
        *.py|*.pyc|*.so|*.pyd) if [ -e "$v" ] || [ -L "$v" ]; then bad=1; fi ;;
      esac
      if [ "$bad" = 0 ] && [ -d "$v" ] && { [ -e "$v/__init__.py" ] || [ -L "$v/__init__.py" ]; }; then bad=1; fi
      if [ "$bad" = 1 ]; then
        _hgr_pip_show "$name"
        UNCHECKED_REASON="Python $pyv puts this folder first on its module path and the folder holds importable files ($_HGR_PIP_SHOWN); the check cannot rule out that one of them runs instead of pip's own code; not covered"
        UNCHECKED_HINT="run it from another folder, or use Python 3.11 or newer"
        return 1
      fi
    done
  fi
  return 0
}

hg_plan_pip() {
  local py="" rc=0
  _HGR_PIP_PY=""; _HGR_PIP_NFILES=0; _HGR_PIP_NREQ=0; _HGR_PIP_HASHES=0; _HGR_PIP_PLACE=""; _HGR_PIP_SAFE=()
  _HGR_PIP_ARGS=(); _HGR_PIP_CWD=""; INSTALL_CWD=""
  # The Python is always an absolute path (a relative VIRTUAL_ENV or PATH
  # entry is joined to the user's folder here), so the empty folder pip runs
  # from does not change which Python runs.
  if [ -n "${VIRTUAL_ENV:-}" ]; then
    case "$VIRTUAL_ENV" in
      *[[:cntrl:]]*) UNCHECKED_REASON="VIRTUAL_ENV is set to a path the check cannot use"; return 1 ;;
    esac
    py="$VIRTUAL_ENV/bin/python"
    case "$py" in /*) ;; *) py="$HG_CWD/$py" ;; esac
    if [ ! -f "$py" ] || [ ! -x "$py" ]; then
      UNCHECKED_REASON="VIRTUAL_ENV points at $VIRTUAL_ENV, which has no python"
      return 1
    fi
  else
    py="$(PATH="$HG_USER_PATH"; type -P python3)" || py=""
    if [ -z "$py" ]; then py="$(PATH="$HG_USER_PATH"; type -P python)" || py=""; fi
    if [ -z "$py" ]; then
      UNCHECKED_REASON="python3 is not installed"
      return 1
    fi
    case "$py" in /*) ;; *) py="$HG_CWD/$py" ;; esac
    case "$py" in
      *[[:cntrl:]]*) UNCHECKED_REASON="python3 is installed at a path the check cannot use"; return 1 ;;
    esac
  fi
  _HGR_PIP_PY="$py"
  INSTALL_ARGV=("$py" -m pip install "${USER_ARGS[@]}" --only-binary=:all:)
  INSTALL_ARGV_UNCHECKED=("$py" -m pip install "${USER_ARGS[@]}")
  # The guard note also stands before an unchecked install (the resolution,
  # when it runs, replaces it with its own notes).
  TREE_NOTES=("$_HGR_PIP_GUARD_UNCH")
  _hgr_pip_read_args || rc=$?
  case "$rc" in
    0) # From here on every command carries the rewritten paths.
       INSTALL_ARGV=("$py" -m pip install "${_HGR_PIP_ARGS[@]}" --only-binary=:all:)
       INSTALL_ARGV_UNCHECKED=("$py" -m pip install "${_HGR_PIP_ARGS[@]}")
       TREE_NOTES=("$_HGR_PIP_EMPTY_NOTE" "$_HGR_PIP_GUARD_UNCH")
       return 0 ;;
    2) return 2 ;;
  esac
  [ -n "$UNCHECKED_REASON" ] || UNCHECKED_REASON="internal: the pip argument reader failed"
  _hgr_pip_plan_unch
  return 1
}

# _hgr_pip_plan_unch — the plan refused and the unchecked install may run
# (--allow-unchecked): the plan's one Python call, the version question, so
# that the unchecked command carries the same flags (-P, -X utf8) as on every
# other path. A Python or a folder that is not covered leaves no install
# command; a question that fails or times out leaves the plain command. The
# plan's own reason and hint stay. The reader did not understand every
# argument here, so it could not make their paths absolute: this install
# runs from the user's folder with the words as typed (INSTALL_CWD stays
# empty), and below Python 3.11 that folder is looked at as before 16.2.
_hgr_pip_plan_unch() {
  local reason="$UNCHECKED_REASON" hint="$UNCHECKED_HINT" rc=0
  { [ "${_HG_ALLOW:-0}" = 1 ] && [ "${_HG_CHECK_ONLY:-0}" != 1 ]; } || return 0
  { [ -n "${TMP:-}" ] && mkdir "$TMP/pip-plan" 2>/dev/null; } || return 0
  _hgr_pip_safe "$TMP/pip-plan" "$HG_CWD" || rc=$?
  UNCHECKED_REASON="$reason"; UNCHECKED_HINT="$hint"
  case "$rc" in
    0) INSTALL_ARGV=("$_HGR_PIP_PY" "${_HGR_PIP_SAFE[@]}" -m pip install "${USER_ARGS[@]}" --only-binary=:all:)
       INSTALL_ARGV_UNCHECKED=("$_HGR_PIP_PY" "${_HGR_PIP_SAFE[@]}" -m pip install "${USER_ARGS[@]}") ;;
    1) INSTALL_ARGV=(); INSTALL_ARGV_UNCHECKED=() ;;
  esac
  return 0
}

# --- the resolution ---------------------------------------------------------------

# _hgr_pip_cfg_one <key> <value> <source> — one configuration setting against
# the allowlist (M1), the index rule (M2) and the place rule (L4). <source>
# is the text in parentheses of a reason. 0, or 1 with UNCHECKED_REASON.
_hgr_pip_cfg_one() {
  local k="$1" val="$2" src="$3" lv bad
  case "$_HGR_PIP_CFG_OK" in
    *" $k "*) ;;
    *) UNCHECKED_REASON="your pip configuration sets '$k' ($src), which the check cannot follow"; return 1 ;;
  esac
  # Paths pip reads against its current folder (16.2 b: the empty folder).
  # cache-dir, cert and client-cert are pip "path" options: pip expands a
  # leading ~ or ~/ itself. target, prefix and config-file are taken as
  # written (a ~ there is a folder named ~). Anything else is refused, never
  # rewritten: the same value reaches the install through the environment or
  # the file it came from.
  bad=0
  case "$k" in
    cache-dir|cert|client-cert) case "$val" in /*|"~"|"~/"*) ;; *) bad=1 ;; esac ;;
    target|prefix|config-file) case "$val" in /*) ;; *) bad=1 ;; esac ;;
  esac
  if [ "$bad" = 1 ]; then
    _hgr_pip_show "${val//[[:cntrl:]]/?}"
    UNCHECKED_REASON="your pip configuration sets '$k' ($src) to '$_HGR_PIP_SHOWN', which is not an absolute path; $_HGR_PIP_RELTAIL"
    UNCHECKED_HINT="give it as an absolute path"
    return 1
  fi
  case "$k" in
    only-binary)
      [ "$val" = ":all:" ] || {
        UNCHECKED_REASON="your pip configuration sets '$k' ($src), which the check cannot follow"; return 1; } ;;
    index-url|extra-index-url)
      _hgr_pip_is_url "$val" || {
        UNCHECKED_REASON="your pip configuration sets '$k' ($src) to a source that is not an http or https URL; a local source is not covered"
        return 1; } ;;
    user)
      lv="$(printf '%s' "$val" | tr 'A-Z' 'a-z')" || lv=""
      case "$lv" in
        ''|0|false|no|off) ;;
        *) [ -n "$_HGR_PIP_PLACE" ] || _HGR_PIP_PLACE=--user ;;
      esac ;;
    target|prefix) [ -n "$_HGR_PIP_PLACE" ] || _HGR_PIP_PLACE="--$k" ;;
  esac
  return 0
}

# _hgr_pip_config <dir> — the configuration check (probe Y4): the PIP_*
# variables, then `pip config list`. 0, or 1 with UNCHECKED_REASON.
_hgr_pip_config() {
  local d="$1" v k val line sec src rc=0 msg re='^([^.=]+)\.([A-Za-z0-9_-]+)=(.*)$'
  for v in $(compgen -e); do
    case "$v" in PIP_?*) ;; *) continue ;; esac
    k="$(printf '%s' "${v#PIP_}" | tr 'A-Z_' 'a-z-')" || { UNCHECKED_REASON="internal: the pip configuration check failed"; return 1; }
    _hgr_pip_cfg_one "$k" "${!v}" "environment variable $v" || return 1
  done
  run_bounded "$HG_TIMEOUT" "$d/config.out" "$d/config.err" \
    _hgr_pip_in "$_HGR_PIP_CWD" "$_HGR_PIP_PY" ${_HGR_PIP_SAFE[@]+"${_HGR_PIP_SAFE[@]}"} -m pip config list || rc=$?
  if [ "$rc" = 124 ]; then hg_resolve_failed pip "$rc" ""; return 1; fi
  if [ "$rc" != 0 ]; then
    msg="$(hg_first_line "$d/config.err" '^ERROR:')"
    UNCHECKED_REASON="your pip configuration could not be read (pip config list, exit $rc)${msg:+: $msg}"
    return 1
  fi
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    [ -n "$line" ] || continue
    if ! [[ $line =~ $re ]]; then
      UNCHECKED_REASON="your pip configuration could not be read: '$(_hg_clean_line "$(_hgr_pip_show "${line//[[:cntrl:]]/?}"; printf "%s" "$_HGR_PIP_SHOWN")")'"
      return 1
    fi
    sec="${BASH_REMATCH[1]}"; val="${BASH_REMATCH[3]}"
    k="$(printf '%s' "${BASH_REMATCH[2]}" | tr 'A-Z_' 'a-z-')" || { UNCHECKED_REASON="internal: the pip configuration check failed"; return 1; }
    # pip prints the value as a Python repr: quoted, a newline as \n.
    case "$val" in
      \'*\'|\"*\") val="${val:1:${#val}-2}" ;;
    esac
    val="${val//\\n/$'\n'}"
    if [ "$sec" = ":env:" ]; then
      v="$(printf '%s' "$k" | tr 'a-z-' 'A-Z_')" || v="$k"
      src="environment variable PIP_$v"
    else
      src="$(_hg_clean_line "${sec//[[:cntrl:]]/?}") section of a pip configuration file"
    fi
    _hgr_pip_cfg_one "$k" "$val" "$src" || return 1
  done < "$d/config.out"
  return 0
}

# _hgr_pip_pyenv — the Python variables that name folders: from the empty
# folder a relative entry would name another place than in the user's folder
# (and an empty PYTHONPATH entry is the current folder itself). Read by
# Python, not by pip, so the check cannot rewrite them; such a value stops
# the check. An empty variable is ignored by Python and passes. 0, or 1 with
# UNCHECKED_REASON.
_hgr_pip_pyenv() {
  local v val e p
  local -a parts=()
  for v in PYTHONPATH PYTHONHOME PYTHONUSERBASE PYTHONPYCACHEPREFIX; do
    [ -n "${!v+x}" ] || continue
    val="${!v}"
    [ -n "$val" ] || continue
    e=""
    # PYTHONPATH is a list; PYTHONHOME may be prefix:exec_prefix. Every part
    # must be absolute.
    case "$val" in
      *[[:cntrl:]]*) e="$val" ;;
      :*|*:|*::*) e="(an empty entry)" ;;
      *)
        IFS=: read -r -a parts <<< "$val" || :
        for p in ${parts[@]+"${parts[@]}"}; do
          case "$p" in /*) ;; *) e="$p"; break ;; esac
        done ;;
    esac
    [ -n "$e" ] || continue
    _hgr_pip_show "${e//[[:cntrl:]]/?}"
    UNCHECKED_REASON="$v holds a relative path ('$_HGR_PIP_SHOWN'); $_HGR_PIP_RELTAIL"
    UNCHECKED_HINT="make it absolute, or unset it for this command"
    return 1
  done
  return 0
}

# The Python entries of one catalogue file: "E" per entry, then "V<TAB>name
# in PyPI's normal form<TAB>version" per listed version. Exactly one JSON
# value per file; `.entries`, when present, a list; a Python entry with a
# string package and a list of string versions. Anything else is an error:
# the file could not be read. Entries of other ecosystems are not looked at.
_HGR_PIP_CAT_JQ='[inputs] | if length != 1 then error("not one value") else .[0] end
  | if ((.entries // []) | type) != "array" then error("entries") else . end
  | (.entries // [])[]
  | select(type == "object")
  | select(((.ecosystem | strings | ascii_downcase) // "") == "pypi")
  | if (.package | type) != "string" or ((.versions // []) | type) != "array"
       or ([(.versions // [])[] | type] - ["string"] | length) > 0
    then error("entry") else . end
  | "E",
    ((.package | ascii_downcase | gsub("[-_.]+"; "-") | gsub("[\\t\\n\\r]"; " ")) as $n
     | (.versions // [])[] | "V\t\($n)\t\(gsub("[\\t\\n\\r]"; " "))")'

# _hgr_pip_catalogue <dir> — the checked versions against the bumblebee
# guard's catalogue of known-compromised packages (design 16.6 c). The guard
# wraps the name pip and never sees `python -m pip`, so hiveguard reads the
# catalogue itself: the folder BB_CATALOG names (empty or unset: the guard's
# default, ~/bumblebee-src/threat_intel), every *.json in it, the entries of
# ecosystem pypi. Names are compared in PyPI's normal form on both sides
# (lowercase, every run of - _ . one -), versions as written (the guard
# compares them so too). Reads <dir>/requirements.txt. Sets GUARD_HITS — one
# "name@version<TAB>file" per pair of the tree that a file lists, with the
# first such file; safe-add treats each as a malicious finding — and
# _HGR_PIP_CATNOTE. A catalogue that cannot be read never stops the run and
# never counts as consulted; a hit from a file that could be read still
# counts. Always returns 0.
_hgr_pip_catalogue() {
  local d="$1" c="${BB_CATALOG:-}" f n=0 k v bad="" shown w seen=" "
  local -a files=()
  GUARD_HITS=()
  [ -n "$c" ] || c="$HOME/bumblebee-src/threat_intel"
  case "$c" in /*) ;; *) c="$HG_CWD/$c" ;; esac
  shown="${c//[[:cntrl:]]/?}"
  if [ ! -d "$c" ]; then
    _HGR_PIP_CATNOTE="$_HGR_PIP_GUARD_NOCAT (there is no catalogue folder at $shown)$_HGR_PIP_GUARD_TAIL"
    return 0
  fi
  if [ ! -r "$c" ] || [ ! -x "$c" ]; then
    _HGR_PIP_CATNOTE="$_HGR_PIP_GUARD_NOCAT (the catalogue folder $shown could not be read)$_HGR_PIP_GUARD_TAIL"
    return 0
  fi
  for f in "$c"/*.json; do
    if [ -e "$f" ] || [ -L "$f" ]; then files+=("$f"); fi
  done
  if [ "${#files[@]}" -eq 0 ]; then
    _HGR_PIP_CATNOTE="$_HGR_PIP_GUARD_NOCAT ($shown holds no catalogue files, *.json)$_HGR_PIP_GUARD_TAIL"
    return 0
  fi
  # The tree: name in the normal form, version, name as pip reported it.
  if ! awk '{ i = index($0, "=="); m = substr($0, 1, i - 1); k = tolower(m)
              gsub(/[-_.]+/, "-", k); print k "\t" substr($0, i + 2) "\t" m }' \
         "$d/requirements.txt" > "$d/cat-tree.tsv" 2>/dev/null; then
    _HGR_PIP_CATNOTE="$_HGR_PIP_GUARD_NOCAT (internal: the checked versions could not be listed)$_HGR_PIP_GUARD_TAIL"
    return 0
  fi
  for f in "${files[@]}"; do
    if ! jq -n -r "$_HGR_PIP_CAT_JQ" "$f" > "$d/cat-one.txt" 2>/dev/null \
       || ! awk -F'\t' 'NR == FNR { t[$1 SUBSEP $2] = $3 "@" $2; next }
                        $1 == "E" { e++; next }
                        $1 == "V" && (($2 SUBSEP $3) in t) { print "H\t" t[$2 SUBSEP $3] }
                        END { print "N\t" (e + 0) }' "$d/cat-tree.tsv" "$d/cat-one.txt" > "$d/cat-hits.txt" 2>/dev/null; then
      [ -n "$bad" ] || bad="${f//[[:cntrl:]]/?}"
      continue
    fi
    while IFS=$'\t' read -r k v; do
      case "$k" in
        N) case "$v" in ''|*[!0-9]*) ;; *) n=$((n + v)) ;; esac ;;
        H) case "$seen" in *" $v "*) continue ;; esac
           seen="$seen$v "
           GUARD_HITS+=("$v"$'\t'"${f//[[:cntrl:]]/?}") ;;
      esac
    done < "$d/cat-hits.txt"
  done
  if [ -n "$bad" ]; then
    _HGR_PIP_CATNOTE="$_HGR_PIP_GUARD_NOCAT ($bad could not be read: not valid JSON, or not in the catalogue's form)$_HGR_PIP_GUARD_TAIL"
    return 0
  fi
  w=entries; [ "$n" = 1 ] && w=entry
  _HGR_PIP_CATNOTE="$_HGR_PIP_GUARD_CAT ($n $w for Python in $shown)"
  return 0
}

hg_resolve_pip() {
  local d="$TMP/pip" py="$_HGR_PIP_PY" rc=0 msg root prefix isvenv extra n bad name where real v line place hosts
  local -a notes=() pins=() names=()
  # Fail closed: until the version question has set the flags (-P, -X utf8)
  # there is no install command, not even an unchecked one.
  INSTALL_ARGV=(); INSTALL_ARGV_UNCHECKED=(); INSTALL_CWD=""
  [ -n "$py" ] || { UNCHECKED_REASON="internal: no Python was chosen"; return 1; }
  hg_need jq || return 1
  mkdir "$d" || { UNCHECKED_REASON="internal: the temporary folder could not be made"; return 1; }

  # 0. The empty folder (16.2 b). Every Python call of the check and the
  # install run from it, with the reader's rewritten arguments: Python puts
  # the current folder on sys.path ahead of pip's own modules (below 3.11
  # with no way to turn that off), and an empty folder inside the run's
  # private temp folder holds nothing to import. safe-add removes the rest of
  # the temp folder before the install, checks that this one is still empty,
  # and removes it with the temp folder at the end.
  _hgr_pip_pyenv || return 1
  _HGR_PIP_CWD="$TMP/pip-cwd"
  mkdir "$_HGR_PIP_CWD" || { _HGR_PIP_CWD=""; UNCHECKED_REASON="internal: the temporary folder could not be made"; return 1; }

  # Which Python, and its flags.
  _hgr_pip_safe "$d" "$_HGR_PIP_CWD" || return 1
  INSTALL_ARGV=("$py" "${_HGR_PIP_SAFE[@]}" -m pip install "${_HGR_PIP_ARGS[@]}" --only-binary=:all:)
  INSTALL_ARGV_UNCHECKED=("$py" "${_HGR_PIP_SAFE[@]}" -m pip install "${_HGR_PIP_ARGS[@]}")
  INSTALL_CWD="$_HGR_PIP_CWD"

  # 1. pip itself.
  rc=0
  run_bounded "$HG_TIMEOUT" "$d/version.out" "$d/version.err" \
    _hgr_pip_in "$_HGR_PIP_CWD" "$py" ${_HGR_PIP_SAFE[@]+"${_HGR_PIP_SAFE[@]}"} -m pip --version || rc=$?
  if [ "$rc" = 124 ]; then hg_resolve_failed pip "$rc" ""; return 1; fi
  if [ "$rc" != 0 ]; then
    UNCHECKED_REASON="$py has no pip"
    root="${py%/*}"; root="${root%/*}"
    if [ -f "$root/pyvenv.cfg" ] && grep -q -E '^[[:space:]]*uv[[:space:]]*=' "$root/pyvenv.cfg" 2>/dev/null; then
      UNCHECKED_HINT="this environment is managed by uv — use: hiveguard add uv add <package>"
    fi
    return 1
  fi
  # --dry-run and --report came with pip 22.2 (macOS system Python 3.9 venvs
  # bundle 21.2.4). An unreadable version line is left to the dry run's error.
  _HGR_PIP_PIPVER=""
  IFS= read -r line < "$d/version.out" || :
  if [[ "$line" =~ $_HGR_PIP_PIPVER_RE ]]; then
    _HGR_PIP_PIPVER="${BASH_REMATCH[1]}"
    if [ "${BASH_REMATCH[2]}" -lt 22 ] || { [ "${BASH_REMATCH[2]}" -eq 22 ] && [ "${BASH_REMATCH[3]}" -lt 2 ]; }; then
      UNCHECKED_REASON="the check needs pip 22.2 or newer; $py has pip $_HGR_PIP_PIPVER"
      UNCHECKED_HINT="$_HGR_PIP_OLD_HINT$py -m pip install --upgrade pip"
      return 1
    fi
  fi

  # 2. Where the install goes.
  run_bounded "$HG_TIMEOUT" "$d/prefix.out" "$d/prefix.err" \
    _hgr_pip_in "$_HGR_PIP_CWD" "$py" ${_HGR_PIP_SAFE[@]+"${_HGR_PIP_SAFE[@]}"} -c 'import sys; print(sys.prefix); print(sys.prefix != sys.base_prefix)' || rc=$?
  if [ "$rc" = 124 ]; then hg_resolve_failed pip "$rc" ""; return 1; fi
  prefix=""; isvenv=""; extra=""
  if [ "$rc" = 0 ]; then
    { IFS= read -r prefix; IFS= read -r isvenv; IFS= read -r extra; } < "$d/prefix.out" || :
  fi
  case "$prefix" in /*) ;; *) prefix="" ;; esac
  case "$prefix" in *[[:cntrl:]]*) prefix="" ;; esac
  case "$isvenv" in
    True) where="virtual environment" ;;
    False) where="not a virtual environment" ;;
    *) prefix="" ;;
  esac
  if [ "$rc" != 0 ] || [ -z "$prefix" ] || [ -n "$extra" ]; then
    UNCHECKED_REASON="$py did not say where it installs (exit $rc)"
    return 1
  fi

  # 3. The configuration, before anything resolves.
  _hgr_pip_config "$d" || return 1

  # 4. The dry run: prebuilt packages only.
  rc=0
  run_bounded "$HG_TIMEOUT" "$d/dry.out" "$d/dry.err" \
    _hgr_pip_in "$_HGR_PIP_CWD" "$py" ${_HGR_PIP_SAFE[@]+"${_HGR_PIP_SAFE[@]}"} -m pip install "${_HGR_PIP_ARGS[@]}" \
    --only-binary=:all: --dry-run --quiet --report "$d/report.json" || rc=$?
  if [ "$rc" != 0 ]; then
    cat "$d/dry.out" "$d/dry.err" > "$d/dry.all" 2>/dev/null || :
    msg="$(hg_last_line "$d/dry.all" '^ERROR:')"
    [ -n "$msg" ] || msg="$(hg_first_line "$d/dry.all" '^ERROR:' '^\[notice\]')"
    if [ "$rc" = 1 ] && grep -q -E 'No matching distribution found|Could not find a version that satisfies' "$d/dry.all" 2>/dev/null; then
      UNCHECKED_REASON="pip could not resolve the tree from prebuilt packages only (exit 1): $msg"
      UNCHECKED_HINT="a package that exists only as source cannot be checked without running its build code — or the name is misspelt"
      return 1
    fi
    if [ -z "$_HGR_PIP_PIPVER" ]; then
      line="$(grep -o -E 'no such option: --(dry-run|report)' "$d/dry.all" 2>/dev/null | head -n 1)" || line=""
      if [ -n "$line" ]; then
        UNCHECKED_REASON="the check needs pip 22.2 or newer; the pip of $py has no ${line#no such option: } (exit $rc)"
        UNCHECKED_HINT="$_HGR_PIP_OLD_HINT$py -m pip install --upgrade pip"
        return 1
      fi
    fi
    hg_resolve_failed pip "$rc" "$msg"
    return 1
  fi

  # 5. The report.
  if [ ! -s "$d/report.json" ]; then
    UNCHECKED_REASON="pip reported success but wrote no report; there is no tree to check"
    return 1
  fi
  if ! jq -e '(.install | type == "array")
      and all(.install[]; (.metadata.name | type == "string") and (.metadata.version | type == "string"))' \
      "$d/report.json" > /dev/null 2>&1; then
    UNCHECKED_REASON="pip's report could not be read"
    return 1
  fi
  bad="$(jq -r '[.install[] | select(.is_direct != false) | .metadata.name] | .[0] // ""' "$d/report.json")" \
    || { UNCHECKED_REASON="pip's report could not be read"; return 1; }
  if [ -n "$bad" ]; then
    UNCHECKED_REASON="internal: pip reported '$(_hg_clean_line "${bad//[[:cntrl:]]/?}")' as a direct URL or file install — its build code may already have run"
    return 1
  fi
  n="$(jq -r '.install | length' "$d/report.json")" || { UNCHECKED_REASON="pip's report could not be read"; return 1; }
  case "$n" in ''|*[!0-9]*) UNCHECKED_REASON="pip's report could not be read"; return 1 ;; esac
  # With --user/--target/--prefix the install does not go to sys.prefix (L4).
  place="$prefix"
  [ -z "$_HGR_PIP_PLACE" ] || place="the place pip chooses for $_HGR_PIP_PLACE"
  if [ "$n" -eq 0 ]; then
    NOTHING_TEXT="everything named is already satisfied in $place (pip)"
    return 3
  fi
  jq -r '.install[] | .metadata | "\(.name)==\(.version)"' "$d/report.json" > "$d/requirements.txt" \
    || { UNCHECKED_REASON="pip's report could not be read"; return 1; }
  # Every line a plain name==version, and exactly one per install entry.
  bad=0; v=0
  while IFS= read -r name || [ -n "$name" ]; do
    v=$((v + 1))
    [[ ${name%%==*} =~ ^${_HGR_PIP_NAME_RE}$ ]] || bad=1
    [[ ${name#*==} =~ $_HGR_PIP_VER_RE ]] || bad=1
    pins+=("$name"); names+=("${name%%==*}")
  done < "$d/requirements.txt"
  if [ "$bad" != 0 ] || [ "$v" != "$n" ]; then
    UNCHECKED_REASON="pip's report could not be read"
    return 1
  fi
  # Every entry from a prebuilt wheel over http(s) (L3).
  bad="$(jq -r '[.install[] | select((.download_info.url | type) != "string"
          or ((.download_info.url | test("^https?://[^/?#]+/[^?#]*\\.whl$"; "i")) | not)) | .metadata.name]
        | .[0] // ""' "$d/report.json")" \
    || { UNCHECKED_REASON="pip's report could not be read"; return 1; }
  if [ -n "$bad" ]; then
    UNCHECKED_REASON="pip's report names a package that would not come from a prebuilt wheel ($(_hg_clean_line "${bad//[[:cntrl:]]/?}")); not covered"
    return 1
  fi
  # Packages from another host than PyPI's files (M2).
  hosts="$(jq -r --arg def "$_HGR_PIP_DEFAULT_HOST" '[.install[].download_info.url
      | sub("^[A-Za-z][A-Za-z0-9+.-]*://"; "") | sub("[/?#].*$"; "") | sub("^.*@"; "")
      | sub(":[0-9]*$"; "") | ascii_downcase] | unique | map(select(. != $def)) | join(", ")' "$d/report.json")" \
    || { UNCHECKED_REASON="pip's report could not be read"; return 1; }

  # The checked install gets exactly the checked versions (H3): the pins go
  # as extra words after the user's (no file: nothing names the temp folder).
  # In hash-checking mode every requirement is pinned and hashed already, and
  # a pin without a hash would make pip refuse the install.
  if [ "$_HGR_PIP_HASHES" = 1 ]; then
    notes+=("note: hash-checking mode: the install keeps your pinned hashes; no versions are added")
  else
    INSTALL_ARGV+=("${pins[@]}")
    notes+=("note: installing exactly the checked versions")
  fi

  # Notes: an inactive virtual environment here, a project manager's lockfile.
  real="$(_hgr_pip_in "$prefix" pwd -P 2>/dev/null)" || real="$prefix"
  for v in .venv venv; do
    [ -f "$HG_CWD/$v/pyvenv.cfg" ] || continue
    root="$(_hgr_pip_in "$HG_CWD/$v" pwd -P 2>/dev/null)" || root="$HG_CWD/$v"
    [ "$root" = "$real" ] && continue
    notes+=("note: this folder has a virtual environment ($v) that is not active — the install goes to $place")
  done
  for v in uv:uv.lock poetry:poetry.lock pipenv:Pipfile.lock; do
    [ -f "$HG_CWD/${v#*:}" ] || continue
    notes+=("note: this project is managed by ${v%%:*}; pip installs into the environment without updating ${v#*:}")
  done
  [ -z "$hosts" ] || notes+=("note: some packages come from $(_hg_clean_line "${hosts//[[:cntrl:]]/?}"); advisories are looked up by name on PyPI")
  notes+=("$_HGR_PIP_EMPTY_NOTE")
  # The bumblebee guard wraps the name pip, not `python -m pip` (H2): its
  # catalogue is compared here instead (16.6 c).
  _hgr_pip_catalogue "$d"
  notes+=("$_HGR_PIP_CATNOTE")

  TREE_LOCKS=("$d/requirements.txt")
  TREE_MIN=("$n")
  TREE_BASE=("")
  TREE_BASE_SUM=("")
  TREE_NAMES=("${names[@]}")
  TREE_SKIP=()
  TREE_FOLD=pep503
  if [ -n "$_HGR_PIP_PLACE" ]; then
    TREE_WHERE="this is what the install would add or upgrade in $place; already installed packages were not checked"
  else
    TREE_WHERE="this is what the install would add or upgrade in $prefix ($where); already installed packages were not checked"
  fi
  TREE_NOTES=(${notes[@]+"${notes[@]}"})
  return 0
}
