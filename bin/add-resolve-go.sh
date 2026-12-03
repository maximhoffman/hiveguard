# add-resolve-go.sh — the go resolver of `hiveguard add` (design D§5.6,
# plan T7). Sourced by safe-add; defines hg_plan_go, hg_resolve_go and
# helpers named _hgr_go_*; nothing runs at load time. bash 3.2.
#
# Three modes, decided in hg_resolve_go (the plan stays pure):
#   A  every target carries a version: per target, in $TMP/go/<i>/, an empty
#      module, `go get <target>`, then `go list -deps` of the target; the
#      lock is that go.mod.
#   B  no version, inside a project (go env GOMOD names a go.mod): the
#      project's go.mod and go.sum are copied to $TMP/go/proj/, `go list
#      -mod=readonly -deps` runs there, and its output is transferred into a
#      synthetic go.mod in $TMP/go/list/ (critical core C: every module that
#      provides a compiled package is in it, under its replacement when the
#      project replaces it; a package of the project itself or of a local
#      folder is never handed over as checked).
#   C  no version, outside a project: mode A with <target>@latest, and the
#      install gets @latest too.
# Every go call goes through run_bounded. Every call except the first `go
# env` carries GOMODCACHE/GOFLAGS/GOTOOLCHAIN/GOWORK as `env` words; none of
# them is ever set in hiveguard's shell, so none reaches the install.

_HGR_GO_MOD='hiveguard.invalid/resolve'
# The go list template of D§5.6, byte for byte.
_HGR_GO_TPL='{{.ImportPath}} {{with .Module}}{{.Path}} {{.Version}} main={{.Main}}{{with .Replace}} replace={{.Path}} {{.Version}}{{end}}{{end}}'
# Character sets, spelt out so that no locale can widen a range.
_HGR_GO_AN='0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'
_HGR_GO_D='0123456789'
_HGR_GO_RE_ELEM="^[${_HGR_GO_AN}._~+-]+\$"
_HGR_GO_RE_VER="^[${_HGR_GO_AN}][${_HGR_GO_AN}._+-]*\$"
_HGR_GO_RE_TAGS="^[${_HGR_GO_AN}_.,]+\$"
_HGR_GO_RE_GOVER="^go[${_HGR_GO_D}]+[.][${_HGR_GO_D}]+([.][${_HGR_GO_D}]+)?((rc|beta)[${_HGR_GO_D}]+)?\$"
_HGR_GO_RE_CTRL='[[:cntrl:]]'
# A module version as go get resolves it (no query left in it).
_HGR_GO_RE_SEMVER="^v[${_HGR_GO_D}]+[.][${_HGR_GO_D}]+[.][${_HGR_GO_D}]+(-[${_HGR_GO_AN}.-]+)?([+]incompatible)?\$"
# A word shown back as the package label of a refused request.
_HGR_GO_RE_LBL="^[${_HGR_GO_AN}._~+/@-]+\$"
# A Go version that can be compared: 1.22, 1.22.3, 1.23rc1, 1.23beta2 (go prefix stripped).
_HGR_GO_RE_CMP="^([${_HGR_GO_D}]{1,9})[.]([${_HGR_GO_D}]{1,9})(([.]([${_HGR_GO_D}]{1,9}))|((rc|beta)([${_HGR_GO_D}]{1,9})))?\$"
_HGR_GO_RE_NOTREQ='^(cannot find module providing package|no required module provides package) ([^ :;]+)'
_HGR_GO_RE_REPLDIR='^(go: )?([^ @]+)@[^ ]+: replacement directory .* does not exist'

# _hgr_go_in <dir> <command…> — runs the command in <dir> (only ever inside
# run_bounded's background job, never in hiveguard's shell).
_hgr_go_in() { cd "$1" || return 97; shift; exec "$@"; }

# _hgr_go_run <dir> <out> <err> <go args…> — go in <dir> with the four
# variables of the check, bounded.
_hgr_go_run() {
  local d="$1" o="$2" e="$3"
  shift 3
  run_bounded "$HG_TIMEOUT" "$o" "$e" _hgr_go_in "$d" \
    env "GOMODCACHE=$TMP/go/modcache" GOFLAGS=-modcacherw GOTOOLCHAIN=local GOWORK=off go "$@"
}

# _hgr_go_msg <file> — the first non-empty line that is not a download notice.
# When that line only opens an import chain ("go: m@v imports", "… requires"),
# the cause is on the chain's last line: both, joined into one line.
_hgr_go_msg() {
  awk '
    { sub(/\r$/, "") }
    /^[ \t]*$/ { next }
    /^go: (downloading|finding|extracting) / { next }
    { if (!done) { first = $0; done = 1 } else { last = $0 } }
    END {
      if (!done) exit 0
      if (first ~ / (imports|requires)$/ && last != "") {
        sub(/^[ \t]+/, "", last); print first " … " last
      } else print first
    }
  ' "$1" 2>/dev/null
  return 0
}

# _hgr_go_tilde <path> — the path with $HOME shown as ~.
_hgr_go_tilde() {
  case "$1" in
    "$HOME"/*) printf '~/%s\n' "${1#"$HOME"/}" ;;
    *) printf '%s\n' "$1" ;;
  esac
  return 0
}

# _hgr_go_label — PKG_LABEL for a refused request (contract §2.2), only when
# every package word is readable; flags and their values are left out.
_hgr_go_label() {
  local n="${#USER_ARGS[@]}" i=0 w lbl=""
  while [ "$i" -lt "$n" ]; do
    w="${USER_ARGS[$i]}"
    case "$w" in
      -ldflags|-gcflags|-tags) i=$((i + 2)); continue ;;
      -*) i=$((i + 1)); continue ;;
    esac
    [[ "$w" =~ $_HGR_GO_RE_LBL ]] || return 0
    lbl="${lbl:+$lbl, }$w"
    i=$((i + 1))
  done
  [ -z "$lbl" ] || PKG_LABEL="$lbl"
  return 0
}

# _hgr_go_nu <word> — the "not understood" reason; returns 1.
_hgr_go_nu() {
  UNCHECKED_REASON="'$1' is not understood by the check (go)"
  _hgr_go_label
  return 1
}

# _hgr_go_nr <word> — the "not a registry package" reason; returns 1.
_hgr_go_nr() {
  UNCHECKED_REASON="'$1' is not a registry package (git, URL, file and alias installs are not covered)"
  _hgr_go_label
  return 1
}

# _hgr_go_vkey <version> — sets _HGR_GO_K to "major minor kind n" (kind: 0 a
# language version like 1.22, 1 beta, 2 rc, 3 a release 1.22.n); 1 when the
# version cannot be compared.
_hgr_go_vkey() {
  local v="${1#go}"
  _HGR_GO_K=""
  [[ "$v" =~ $_HGR_GO_RE_CMP ]] || return 1
  if [ -n "${BASH_REMATCH[5]}" ]; then
    _HGR_GO_K="$((10#${BASH_REMATCH[1]})) $((10#${BASH_REMATCH[2]})) 3 $((10#${BASH_REMATCH[5]}))"
  elif [ "${BASH_REMATCH[7]}" = beta ]; then
    _HGR_GO_K="$((10#${BASH_REMATCH[1]})) $((10#${BASH_REMATCH[2]})) 1 $((10#${BASH_REMATCH[8]}))"
  elif [ "${BASH_REMATCH[7]}" = rc ]; then
    _HGR_GO_K="$((10#${BASH_REMATCH[1]})) $((10#${BASH_REMATCH[2]})) 2 $((10#${BASH_REMATCH[8]}))"
  else
    _HGR_GO_K="$((10#${BASH_REMATCH[1]})) $((10#${BASH_REMATCH[2]})) 0 0"
  fi
  return 0
}

# _hgr_go_newer <asked> <local> — 0 when <asked> is a newer Go than <local>,
# 1 when it is not, 2 when the two cannot be compared.
_hgr_go_newer() {
  local a b x y
  _hgr_go_vkey "$1" || return 2
  a="$_HGR_GO_K"
  _hgr_go_vkey "$2" || return 2
  b="$_HGR_GO_K"
  while [ -n "$a" ]; do
    x="${a%% *}"; y="${b%% *}"
    [ "$x" -gt "$y" ] && return 0
    [ "$x" -lt "$y" ] && return 1
    case "$a" in *" "*) a="${a#* }"; b="${b#* }" ;; *) a="" ;; esac
  done
  return 1
}

# _hgr_go_toolchain <who> <kind> <asked> <local go1.x> — UNCHECKED_REASON and
# the hint when the install would switch to another Go; 0 when it would not.
_hgr_go_toolchain() {
  local rc=0
  [ -n "$3" ] || return 0
  _hgr_go_newer "$3" "$4" || rc=$?
  case "$rc" in
    1) return 0 ;;
    0) UNCHECKED_REASON="$1 asks for Go ${3#go} ($2 line); the local Go is ${4#go}; the install would switch toolchains, which the check does not cover"
       UNCHECKED_HINT="update Go, then repeat"
       return 1 ;;
    *) UNCHECKED_REASON="the Go version $1 asks for ($2 line: $3) could not be compared with the local Go (${4#go})"
       return 1 ;;
  esac
}

# _hgr_go_esc <module path or version> — the module cache's spelling
# (an upper-case letter becomes ! and the lower-case letter).
_hgr_go_esc() {
  printf '%s' "$1" | LC_ALL=C sed 's/[ABCDEFGHIJKLMNOPQRSTUVWXYZ]/!&/g' \
    | LC_ALL=C tr 'ABCDEFGHIJKLMNOPQRSTUVWXYZ' 'abcdefghijklmnopqrstuvwxyz'
}

# _hgr_go_path_ok <import path> — a module import path go install can fetch:
# elements of safe characters, a dot in the first, no empty, "." or ".."
# element, no "..." pattern.
_hgr_go_path_ok() {
  local rest="$1" el first=1
  [ -n "$rest" ] || return 1
  case "$rest" in */|*//*|*...*) return 1 ;; esac
  while :; do
    el="${rest%%/*}"
    [[ "$el" =~ $_HGR_GO_RE_ELEM ]] || return 1
    case "$el" in .|..) return 1 ;; esac
    if [ "$first" = 1 ]; then
      case "$el" in *.*) ;; *) return 1 ;; esac
      case "$el" in .*|-*) return 1 ;; esac
      first=0
    fi
    [ "$rest" = "$el" ] && break
    rest="${rest#*/}"
  done
  return 0
}

hg_plan_go() {
  local n="${#USER_ARGS[@]}" i=0 w v p nver=0 nunv=0 label="" intarget=0
  _HGR_GO_TARGETS=(); _HGR_GO_TIDX=(); _HGR_GO_TAGS=""; _HGR_GO_HASTAGS=0
  _HGR_GO_VERSIONED=0; _HGR_GO_LOCAL=0
  INSTALL_ARGV=(go install ${USER_ARGS[@]+"${USER_ARGS[@]}"})

  # A control character is never printed back.
  while [ "$i" -lt "$n" ]; do
    if [[ "${USER_ARGS[$i]}" =~ $_HGR_GO_RE_CTRL ]]; then
      UNCHECKED_REASON="an argument with a control character is not understood by the check (go)"
      return 1
    fi
    i=$((i + 1))
  done

  i=0
  while [ "$i" -lt "$n" ]; do
    w="${USER_ARGS[$i]}"
    if [ "$intarget" = 0 ]; then
      case "$w" in
        -v|-x|-trimpath)
          i=$((i + 1)); continue ;;
        -ldflags|-gcflags|-tags)
          [ $((i + 1)) -lt "$n" ] || { _hgr_go_nu "$w"; return 1; }
          v="${USER_ARGS[$((i + 1))]}"
          if [ "$w" = -tags ]; then
            [[ "$v" =~ $_HGR_GO_RE_TAGS ]] || { _hgr_go_nu "$v"; return 1; }
            _HGR_GO_TAGS="$v"; _HGR_GO_HASTAGS=1
          fi
          i=$((i + 2)); continue ;;
        -ldflags=*|-gcflags=*)
          i=$((i + 1)); continue ;;
        -tags=*)
          v="${w#-tags=}"
          [[ "$v" =~ $_HGR_GO_RE_TAGS ]] || { _hgr_go_nu "$w"; return 1; }
          _HGR_GO_TAGS="$v"; _HGR_GO_HASTAGS=1
          i=$((i + 1)); continue ;;
        -*)
          _hgr_go_nu "$w"; return 1 ;;
      esac
    fi
    case "$w" in -*|'') _hgr_go_nu "$w"; return 1 ;; esac
    intarget=1
    case "$w" in
      *@*)
        p="${w%%@*}"; v="${w#*@}"
        case "$p" in /*|.*) _hgr_go_nr "$w"; return 1 ;; esac
        case "$v" in *@*|none) _hgr_go_nu "$w"; return 1 ;; esac
        [[ "$v" =~ $_HGR_GO_RE_VER ]] || { _hgr_go_nu "$w"; return 1; }
        _hgr_go_path_ok "$p" || { _hgr_go_nu "$w"; return 1; }
        nver=$((nver + 1)) ;;
      /*)
        _hgr_go_nr "$w"; return 1 ;;
      .*)
        # A package of the folder (./cmd/x, .): decided by the mode.
        case "$w" in *[!${_HGR_GO_AN}._/~+-]*|*...*) _hgr_go_nu "$w"; return 1 ;; esac
        _HGR_GO_LOCAL=1
        nunv=$((nunv + 1)) ;;
      *)
        _hgr_go_path_ok "$w" || { _hgr_go_nu "$w"; return 1; }
        nunv=$((nunv + 1)) ;;
    esac
    _HGR_GO_TARGETS+=("$w"); _HGR_GO_TIDX+=("$i")
    label="${label:+$label, }$w"
    i=$((i + 1))
  done

  if [ "${#_HGR_GO_TARGETS[@]}" -eq 0 ]; then
    USAGE_MSG="no package given"
    return 2
  fi
  if [ "$nver" -gt 0 ] && [ "$nunv" -gt 0 ]; then
    USAGE_MSG="go: name a version on every package or on none of them"
    return 2
  fi
  [ "$nver" -gt 0 ] && _HGR_GO_VERSIONED=1
  PKG_LABEL="$label"
  return 0
}

# _hgr_go_parse <list output> <out> — the transfer of `go list` output
# (template _HGR_GO_TPL). Writes "P <module> <version>" per distinct module
# (under its replacement), "I <import path> <module>" per package and "R
# <module>" per replaced module to <out>; prints the outcome: "ok", "own
# <import path>" (a package of the main module), "local <module>" (a replace
# by a local folder) or "bad" (a line it cannot read). Standard-library lines
# (no module, no dot in the first path element) are dropped; a module path
# without a dot in its first element is refused, so is a replace that makes
# two modules into one.
_hgr_go_parse() {
  awk -v an="$_HGR_GO_AN" -v out="$2" '
    BEGIN {
      FS = "[ ]"; bad = 0; own = ""; loc = ""; n = 0
      rpath = "^[" an "._~+/-]+$"; rver = "^v[" an ".+-]+$"
    }
    function dotfirst(x,   e) { split(x, e, "/"); return index(e[1], ".") > 0 }
    {
      if (NF == 2 && $2 == "") {
        if ($1 !~ rpath || dotfirst($1)) bad = 1
        next
      }
      if (NF != 4 && NF != 6) { bad = 1; next }
      imp = $1; mod = $2; ver = $3; mn = $4
      if (imp !~ rpath || mod !~ rpath) { bad = 1; next }
      if (mn == "main=true") { if (own == "") own = imp; next }
      if (mn != "main=false") { bad = 1; next }
      if (!dotfirst(mod)) { bad = 1; next }
      omod = mod
      if (NF == 6) {
        if (substr($5, 1, 8) != "replace=") { bad = 1; next }
        rp = substr($5, 9)
        if (rp == "") { bad = 1; next }
        if ($6 == "") { if (loc == "") loc = mod; next }
        print "R " mod > out
        mod = rp; ver = $6
        if (mod !~ rpath || !dotfirst(mod)) { bad = 1; next }
      }
      if (ver !~ rver) { bad = 1; next }
      if ((mod in from) && from[mod] != omod) { bad = 1; next }
      from[mod] = omod
      if ((mod in seen) && seen[mod] != ver) { bad = 1; next }
      if (!(mod in seen)) { seen[mod] = ver; print "P " mod " " ver > out }
      print "I " imp " " mod > out
      n++
    }
    END {
      close(out)
      if (bad || NR == 0) print "bad"
      else if (own != "") print "own " own
      else if (loc != "") print "local " loc
      else if (n == 0) print "bad"
      else print "ok"
    }
  ' "$1" 2>/dev/null
  return 0
}

# _hgr_go_reqs <go.mod> <out> — the require entries of a go.mod written by
# `go get` in the empty module ("<module> <version>" per line); 1 when the
# file holds anything else than module, go, toolchain and require lines.
_hgr_go_reqs() {
  local r
  r="$(awk -v mod="$_HGR_GO_MOD" -v out="$2" -v an="$_HGR_GO_AN" '
    BEGIN { bad = 0; inb = 0; sawmod = 0; rp = "^[" an "._~+/-]+$"; rv = "^v[" an ".+-]+$" }
    {
      sub(/\r$/, ""); line = $0
      sub(/[ \t]*\/\/ indirect$/, "", line)
      sub(/^[ \t]+/, "", line); sub(/[ \t]+$/, "", line)
      if (inb) {
        if (line == ")") { inb = 0; next }
        if (line == "") next
        k = split(line, a, /[ \t]+/)
        if (k != 2 || a[1] !~ rp || a[2] !~ rv) { bad = 1; next }
        print a[1] " " a[2] > out; next
      }
      if (line == "") next
      k = split(line, a, /[ \t]+/)
      if (a[1] == "module") { if (k != 2 || a[2] != mod) bad = 1; sawmod = 1; next }
      if (a[1] == "go" || a[1] == "toolchain") {
        # A trailing // comment is not part of the value.
        sub(/[ \t]*\/\/.*$/, "", line)
        if (split(line, a, /[ \t]+/) != 2) bad = 1
        next
      }
      if (a[1] == "require") {
        if (k == 2 && a[2] == "(") { inb = 1; next }
        if (k != 3 || a[2] !~ rp || a[3] !~ rv) { bad = 1; next }
        print a[2] " " a[3] > out; next
      }
      bad = 1
    }
    END { close(out); if (bad || inb || !sawmod) print "bad"; else print "ok" }
  ' "$1" 2>/dev/null)" || r=bad
  : >> "$2" || return 1
  [ "$r" = ok ] || return 1
  return 0
}

# _hgr_go_list <dir> <out> <err> <targets…> — go list of the targets in <dir>.
_hgr_go_list() {
  local d="$1" o="$2" e="$3"
  shift 3
  if [ "$_HGR_GO_HASTAGS" = 1 ]; then
    _hgr_go_run "$d" "$o" "$e" list -mod=readonly -deps -tags "$_HGR_GO_TAGS" -f "$_HGR_GO_TPL" "$@"
  else
    _hgr_go_run "$d" "$o" "$e" list -mod=readonly -deps -f "$_HGR_GO_TPL" "$@"
  fi
}

# _hgr_go_outcome <status line> — UNCHECKED_REASON for a parser outcome
# other than ok; 1 always.
_hgr_go_outcome() {
  case "$1" in
    "own "*) UNCHECKED_REASON="${1#own } is part of this project, not a package to add — use: hiveguard scan" ;;
    "local "*) UNCHECKED_REASON="the project replaces ${1#local } with a local folder" ;;
    *) UNCHECKED_REASON="the output of go list could not be read" ;;
  esac
  return 1
}

# _hgr_go_name <parsed file> <import path> — prints the module providing it.
_hgr_go_name() {
  awk -v p="$2" '$1 == "I" && $2 == p && !done { print $3; done = 1 }' "$1" 2>/dev/null
  return 0
}

# _hgr_go_flags_ok <GOFLAGS> — 0 when every word leaves the build unchanged.
_hgr_go_flags_ok() {
  local rest="${1//$'\t'/ }" f
  while :; do
    rest="${rest#"${rest%%[! ]*}"}"
    [ -n "$rest" ] || break
    f="${rest%% *}"
    rest="${rest#"$f"}"
    case "$f" in
      -modcacherw|-trimpath|-v|-x|-mod=readonly|-mod=mod) ;;
      *) return 1 ;;
    esac
  done
  return 0
}

# _hgr_go_modeb <root> <go line> — mode B. Sets _HGR_GO_LOCKS/_MINS/_NAMES.
_hgr_go_modeb() {
  local root="$1" gol="$2" base="$TMP/go" cp_d="$TMP/go/proj" f rc msg mp t st
  local s_mod="" s_sum="" c_mod="" c_sum="" have_sum=0 x lst pairs nm
  local -a names
  _HGR_GO_LOCKS=(); _HGR_GO_MINS=(); _HGR_GO_NAMES=()

  for t in "${_HGR_GO_TARGETS[@]}"; do
    case "$t" in
      .*) UNCHECKED_REASON="$t is part of this project, not a package to add — use: hiveguard scan"; return 1 ;;
    esac
  done

  # go install builds from vendor/ when it is there; the check reads the
  # registry, so that is not the same tree.
  if [ -e "$root/vendor" ] || [ -L "$root/vendor" ]; then
    UNCHECKED_REASON="the project builds from its vendor folder; the check reads the registry, not that folder; not covered"
    return 1
  fi

  # The copy: go.mod and go.sum only.
  [ -f "$root/go.mod" ] && [ ! -L "$root/go.mod" ] || {
    UNCHECKED_REASON="this project's go.mod ($(_hgr_go_tilde "$root/go.mod")) could not be read"; return 1; }
  s_mod="$(hg_sum "$root/go.mod")" || {
    UNCHECKED_REASON="this project's go.mod ($(_hgr_go_tilde "$root/go.mod")) could not be read"; return 1; }
  if [ -e "$root/go.sum" ] || [ -L "$root/go.sum" ]; then
    [ -f "$root/go.sum" ] && [ ! -L "$root/go.sum" ] || {
      UNCHECKED_REASON="this project's go.sum ($(_hgr_go_tilde "$root/go.sum")) could not be read"; return 1; }
    s_sum="$(hg_sum "$root/go.sum")" || {
      UNCHECKED_REASON="this project's go.sum ($(_hgr_go_tilde "$root/go.sum")) could not be read"; return 1; }
    have_sum=1
  fi
  mkdir "$cp_d" || { UNCHECKED_REASON="internal: the throwaway copy of the project could not be made"; return 1; }
  cp "$root/go.mod" "$cp_d/go.mod" || { UNCHECKED_REASON="internal: the throwaway copy of the project could not be made"; return 1; }
  [ "$have_sum" = 0 ] || cp "$root/go.sum" "$cp_d/go.sum" || {
    UNCHECKED_REASON="internal: the throwaway copy of the project could not be made"; return 1; }
  c_mod="$(hg_sum "$cp_d/go.mod")" || c_mod=""
  [ "$c_mod" = "$s_mod" ] || { UNCHECKED_REASON="internal: the throwaway copy of the project could not be made"; return 1; }
  if [ "$have_sum" = 1 ]; then
    c_sum="$(hg_sum "$cp_d/go.sum")" || c_sum=""
    [ "$c_sum" = "$s_sum" ] || { UNCHECKED_REASON="internal: the throwaway copy of the project could not be made"; return 1; }
  fi

  # The project's own module path, before go list (G1: an empty path is
  # unreadable).
  rc=0; _hgr_go_run "$cp_d" "$base/modjson.out" "$base/modjson.err" mod edit -json || rc=$?
  if [ "$rc" != 0 ]; then
    msg="$(_hgr_go_msg "$base/modjson.err")"
    hg_resolve_failed go "$rc" "$msg"; return 1
  fi
  mp="$(jq -r '.Module.Path // empty | strings' "$base/modjson.out" 2>/dev/null)" || mp=""
  case "$mp" in
    ''|*[[:space:]]*) UNCHECKED_REASON="the module path in this project's go.mod could not be read"; return 1 ;;
  esac
  for t in "${_HGR_GO_TARGETS[@]}"; do
    case "$t" in
      "$mp"|"$mp"/*)
        UNCHECKED_REASON="$t is part of this project, not a package to add — use: hiveguard scan"; return 1 ;;
    esac
  done
  # The go and toolchain lines: a newer Go makes the install switch toolchains.
  x="$(jq -r 'if (.Go // "" | type) == "string" then (.Go // "") else "?" end' "$base/modjson.out" 2>/dev/null)" || x="?"
  _hgr_go_toolchain "this project" go "$x" "go$gol" || return 1
  x="$(jq -r 'if (.Toolchain // "" | type) == "string" then (.Toolchain // "") else "?" end' "$base/modjson.out" 2>/dev/null)" || x="?"
  _hgr_go_toolchain "this project" toolchain "$x" "go$gol" || return 1

  rc=0; _hgr_go_list "$cp_d" "$base/list.out" "$base/list.err" "${_HGR_GO_TARGETS[@]}" || rc=$?

  # Nothing changed: the project, and the copy.
  x="$(hg_sum "$root/go.mod")" || x=""
  [ "$x" = "$s_mod" ] || {
    UNCHECKED_REASON="internal: $(_hgr_go_tilde "$root/go.mod") in your project changed during the check"; return 1; }
  if [ "$have_sum" = 1 ]; then
    x="$(hg_sum "$root/go.sum")" || x=""
    [ "$x" = "$s_sum" ] || {
      UNCHECKED_REASON="internal: $(_hgr_go_tilde "$root/go.sum") in your project changed during the check"; return 1; }
  elif [ -e "$root/go.sum" ] || [ -L "$root/go.sum" ]; then
    UNCHECKED_REASON="internal: $(_hgr_go_tilde "$root/go.sum") appeared in your project during the check"; return 1
  fi
  x="$(hg_sum "$cp_d/go.mod")" || x=""
  [ "$x" = "$s_mod" ] || { UNCHECKED_REASON="internal: go changed go.mod in the throwaway copy during the check"; return 1; }
  if [ "$have_sum" = 1 ]; then
    x="$(hg_sum "$cp_d/go.sum")" || x=""
    [ "$x" = "$s_sum" ] || { UNCHECKED_REASON="internal: go changed go.sum in the throwaway copy during the check"; return 1; }
  fi
  lst="$(ls -A "$cp_d")" || lst="?"
  if [ "$have_sum" = 1 ]; then x="$(printf 'go.mod\ngo.sum')"; else x="go.mod"; fi
  [ "$lst" = "$x" ] || {
    if [ "$have_sum" = 0 ] && [ -e "$cp_d/go.sum" ]; then
      UNCHECKED_REASON="internal: go changed go.sum in the throwaway copy during the check"
    else
      UNCHECKED_REASON="internal: go wrote files into the throwaway copy during the check"
    fi
    return 1; }

  if [ "$rc" != 0 ]; then
    msg="$(_hgr_go_msg "$base/list.err")"
    if [ "$rc" != 124 ] && [[ "$msg" =~ $_HGR_GO_RE_REPLDIR ]]; then
      UNCHECKED_REASON="the project replaces ${BASH_REMATCH[2]} with a local folder"; return 1
    fi
    if [ "$rc" != 124 ] && [[ "$msg" =~ $_HGR_GO_RE_NOTREQ ]]; then
      t="${BASH_REMATCH[2]}"
      hg_resolve_failed go "$rc" "$msg"
      UNCHECKED_HINT="this project's go.mod does not require a module that provides $t — go install would fail the same way; name a version ($t@latest) to install it on its own"
      return 1
    fi
    hg_resolve_failed go "$rc" "$msg"; return 1
  fi

  st="$(_hgr_go_parse "$base/list.out" "$base/list.parsed")"
  [ "$st" = ok ] || { _hgr_go_outcome "$st"; return 1; }

  names=()
  for t in "${_HGR_GO_TARGETS[@]}"; do
    nm="$(_hgr_go_name "$base/list.parsed" "$t")"
    [ -n "$nm" ] || { UNCHECKED_REASON="internal: go list did not list $t"; return 1; }
    names+=("$nm")
  done

  mkdir "$base/list" || { UNCHECKED_REASON="internal: the checked go.mod could not be written"; return 1; }
  pairs="$(awk '$1 == "P" { print $2 " " $3 }' "$base/list.parsed" | LC_ALL=C sort -u)" || pairs=""
  [ -n "$pairs" ] || { UNCHECKED_REASON="the output of go list could not be read"; return 1; }
  {
    printf 'module %s\n\ngo %s\n\nrequire (\n' "$_HGR_GO_MOD" "$gol"
    printf '%s\n' "$pairs" | awk '{ print "\t" $0 }'
    printf ')\n'
  } > "$base/list/go.mod" || { UNCHECKED_REASON="internal: the checked go.mod could not be written"; return 1; }

  _HGR_GO_LOCKS=("$base/list/go.mod")
  _HGR_GO_MINS=("$(printf '%s\n' "$pairs" | awk 'END { print NR }')")
  _HGR_GO_NAMES=("${names[@]}")
  return 0
}

# _hgr_go_modea <latest 0|1> <local go1.x> — modes A and C. Sets
# _HGR_GO_LOCKS/_MINS/_NAMES and _HGR_GO_RVERS (the version go get chose).
_hgr_go_modea() {
  local latest="$1" gv="$2" base="$TMP/go" i=0 d t p spec rc msg st nm m k rv f g
  local -a locks mins names rvs
  _HGR_GO_LOCKS=(); _HGR_GO_MINS=(); _HGR_GO_NAMES=(); _HGR_GO_RVERS=()
  while [ "$i" -lt "${#_HGR_GO_TARGETS[@]}" ]; do
    t="${_HGR_GO_TARGETS[$i]}"
    p="${t%%@*}"
    if [ "$latest" = 1 ]; then spec="$t@latest"; else spec="$t"; fi
    d="$base/$((i + 1))"
    mkdir "$d" || { UNCHECKED_REASON="internal: the empty module for $p could not be made"; return 1; }

    rc=0; _hgr_go_run "$d" "$d.init.out" "$d.init.err" mod init "$_HGR_GO_MOD" || rc=$?
    [ "$rc" = 0 ] || { msg="$(_hgr_go_msg "$d.init.err")"; hg_resolve_failed go "$rc" "$msg"; return 1; }

    rc=0; _hgr_go_run "$d" "$d.get.out" "$d.get.err" get "$spec" || rc=$?
    [ "$rc" = 0 ] || { msg="$(_hgr_go_msg "$d.get.err")"; hg_resolve_failed go "$rc" "$msg"; return 1; }
    [ -f "$d/go.mod" ] && [ ! -L "$d/go.mod" ] && [ -s "$d/go.mod" ] || {
      UNCHECKED_REASON="the go.mod written by go get could not be read"; return 1; }
    _hgr_go_reqs "$d/go.mod" "$d.reqs" || {
      UNCHECKED_REASON="the go.mod written by go get could not be read"; return 1; }

    rc=0; _hgr_go_list "$d" "$d.list.out" "$d.list.err" "$p" || rc=$?
    [ "$rc" = 0 ] || { msg="$(_hgr_go_msg "$d.list.err")"; hg_resolve_failed go "$rc" "$msg"; return 1; }
    st="$(_hgr_go_parse "$d.list.out" "$d.parsed")"
    case "$st" in
      ok) ;;
      "own "*) UNCHECKED_REASON="internal: go list built ${st#own } from the empty module"; return 1 ;;
      "local "*) UNCHECKED_REASON="internal: go list reported a replace of ${st#local } in the empty module"; return 1 ;;
      *) _hgr_go_outcome "$st"; return 1 ;;
    esac
    if grep -q '^R ' "$d.parsed"; then
      UNCHECKED_REASON="internal: go list reported a replaced module in the empty module"; return 1
    fi
    # Every module go list builds must be in the go.mod the scanner reads.
    m="$(awk '$1 == "P" { print $2 " " $3 }' "$d.parsed" | while IFS= read -r k; do
           grep -q -x -F -e "$k" "$d.reqs" || { printf '%s\n' "$k"; break; }
         done)" || m="?"
    if [ -n "$m" ]; then
      UNCHECKED_REASON="internal: go list built ${m% *}@${m#* }, which the resolved go.mod does not list"; return 1
    fi
    nm="$(_hgr_go_name "$d.parsed" "$p")"
    [ -n "$nm" ] || { UNCHECKED_REASON="internal: go list did not list $p"; return 1; }
    k="$(awk '$1 == "P"' "$d.parsed" | awk 'END { print NR }')" || k=0
    [ "$k" -ge 1 ] 2>/dev/null || { UNCHECKED_REASON="the output of go list could not be read"; return 1; }

    # The version go get chose: what the install will name (no query left).
    rv="$(awk -v m="$nm" '$1 == "P" && $2 == m { print $3 }' "$d.parsed" 2>/dev/null)" || rv=""
    [[ "$rv" =~ $_HGR_GO_RE_SEMVER ]] || {
      UNCHECKED_REASON="the version go get chose for $p could not be read"; return 1; }

    # The target module's own go.mod: its go and toolchain lines decide
    # whether go install switches to another Go.
    f="$base/modcache/cache/download/$(_hgr_go_esc "$nm")/@v/$(_hgr_go_esc "$rv").mod"
    [ -f "$f" ] && [ ! -L "$f" ] || {
      UNCHECKED_REASON="the go.mod of $nm@$rv could not be read from the check's download"; return 1; }
    # A trailing // comment is not part of the value ("go 1.22.0 // => ...").
    g="$(awk '
      { sub(/\r$/, ""); sub(/\/\/.*$/, ""); $0 = $0 }
      $1 == "go" { ng++; if (NF == 2) gv = $2; else gv = "?" }
      $1 == "toolchain" { nt++; if (NF == 2) tv = $2; else tv = "?" }
      END { if (ng > 1) gv = "?"; if (nt > 1) tv = "?"; print gv "|" tv }
    ' "$f" 2>/dev/null)" || g="?|?"
    case "$g" in *"|"*) ;; *) g="?|?" ;; esac
    _hgr_go_toolchain "$nm@$rv" go "${g%%|*}" "$gv" || return 1
    _hgr_go_toolchain "$nm@$rv" toolchain "${g#*|}" "$gv" || return 1

    locks+=("$d/go.mod"); mins+=("$k"); names+=("$nm"); rvs+=("$rv")
    i=$((i + 1))
  done
  _HGR_GO_LOCKS=("${locks[@]}"); _HGR_GO_MINS=("${mins[@]}"); _HGR_GO_NAMES=("${names[@]}")
  _HGR_GO_RVERS=("${rvs[@]}")
  return 0
}

hg_resolve_go() {
  local base o e rc msg gomod="" gowork="" goflags="" lines ver="" gol="" mode where
  local i t j a joined="" n k q r
  local -a argv bases notes
  hg_need go || return 1
  base="$TMP/go"
  mkdir "$base" || { UNCHECKED_REASON="internal: the temp folder for go could not be made"; return 1; }

  # 1. go env, in the user's own environment (no variable of the check;
  # GOTOOLCHAIN=local only, so that no other toolchain is fetched or run).
  # For versioned targets the folder does not matter (go install pkg@version
  # ignores the project), so it runs in the temp folder.
  o="$base/env.out"; e="$base/env.err"; rc=0
  if [ "$_HGR_GO_VERSIONED" = 1 ]; then
    run_bounded "$HG_TIMEOUT" "$o" "$e" _hgr_go_in "$base" env GOTOOLCHAIN=local go env GOMOD GOWORK GOFLAGS || rc=$?
  else
    run_bounded "$HG_TIMEOUT" "$o" "$e" _hgr_go_in "$_HG_CWD" env GOTOOLCHAIN=local go env GOMOD GOWORK GOFLAGS || rc=$?
  fi
  [ "$rc" = 0 ] || { msg="$(_hgr_go_msg "$e")"; hg_resolve_failed go "$rc" "$msg"; return 1; }
  lines="$(awk 'END { print NR }' "$o" 2>/dev/null)" || lines=0
  [ "$lines" = 3 ] || { UNCHECKED_REASON="the output of go env could not be read"; return 1; }
  gomod="$(sed -n 1p "$o")" || gomod="?"
  gowork="$(sed -n 2p "$o")" || gowork="?"
  goflags="$(sed -n 3p "$o")" || goflags="?"

  # 2. The user's GOFLAGS reach go install but not the check (it sets its own).
  _hgr_go_flags_ok "$goflags" || {
    UNCHECKED_REASON="your GOFLAGS setting ($goflags) changes what go install builds; the check does not cover it"
    return 1; }

  # 3. The mode.
  if [ "$_HGR_GO_VERSIONED" = 1 ]; then
    mode=A
  else
    case "$gowork" in
      ''|off) ;;
      *) UNCHECKED_REASON="Go workspaces (go.work) are not covered"; return 1 ;;
    esac
    case "$gomod" in
      ''|/dev/null) mode=C ;;
      /*/go.mod)
        [ -f "$gomod" ] && [ ! -L "$gomod" ] || {
          UNCHECKED_REASON="the go.mod go reported ($(_hgr_go_tilde "$gomod")) could not be read"; return 1; }
        mode=B ;;
      *) UNCHECKED_REASON="the go.mod go reported ($(_hgr_go_tilde "$gomod")) could not be read"; return 1 ;;
    esac
    if [ "$mode" = C ] && [ "$_HGR_GO_LOCAL" = 1 ]; then
      for t in "${_HGR_GO_TARGETS[@]}"; do
        # Outside a module go install refuses a package of the folder: there
        # is no install command, not even an unchecked one.
        case "$t" in .*) INSTALL_ARGV=(); INSTALL_ARGV_UNCHECKED=(); _hgr_go_nr "$t"; return 1 ;; esac
      done
    fi
    # Outside a module go install refuses a package without a version; the
    # check reads it as @latest, and so does the unchecked install.
    if [ "$mode" = C ]; then
      INSTALL_ARGV_UNCHECKED=(go install)
      i=0
      while [ "$i" -lt "${#USER_ARGS[@]}" ]; do
        a="${USER_ARGS[$i]}"
        for j in "${_HGR_GO_TIDX[@]}"; do
          [ "$j" = "$i" ] && a="$a@latest"
        done
        INSTALL_ARGV_UNCHECKED+=("$a")
        i=$((i + 1))
      done
    fi
  fi

  # 4. The local Go version.
  rc=0; _hgr_go_run "$base" "$base/version.out" "$base/version.err" version || rc=$?
  [ "$rc" = 0 ] || { msg="$(_hgr_go_msg "$base/version.err")"; hg_resolve_failed go "$rc" "$msg"; return 1; }
  ver="$(awk 'NR == 1 { print $3 }' "$base/version.out" 2>/dev/null)" || ver=""
  if [[ "$ver" =~ $_HGR_GO_RE_GOVER ]]; then
    gol="${ver#go}"
  else
    # Needed in every mode: the go line of the synthetic go.mod (B) and the
    # toolchain comparison (all modes). Never invented.
    msg="$(sed -n 1p "$base/version.out" 2>/dev/null)" || msg=""
    msg="${msg//[[:cntrl:]]/}"
    UNCHECKED_REASON="the local Go version could not be read (go version printed: ${msg:0:120})"
    return 1
  fi

  # 5. The tree.
  case "$mode" in
    B)
      _hgr_go_modeb "$(dirname "$gomod")" "$gol" || return 1
      where="resolved with this project's go.mod, in a throwaway copy — the tool is built with your project's versions" ;;
    C)
      _hgr_go_modea 1 "$ver" || return 1
      for t in "${_HGR_GO_TARGETS[@]}"; do joined="${joined:+$joined, }$t@latest"; done
      where="no version given and no go.mod in this folder: checked $joined in an empty module — that is what will be installed" ;;
    *)
      _hgr_go_modea 0 "$ver" || return 1
      where="resolved in an empty module at the version you named" ;;
  esac

  # 6. Modes A and C install exactly the version that was checked: a query
  # (@latest, @upgrade, a branch, @v1, none at all in mode C) would be
  # resolved a second time by go install. --allow-unchecked keeps what was
  # typed (mode C: with @latest, set above).
  notes=()
  if [ "$mode" != B ]; then
    [ "$mode" = C ] || INSTALL_ARGV_UNCHECKED=(go install "${USER_ARGS[@]}")
    argv=(go install)
    i=0
    while [ "$i" -lt "${#USER_ARGS[@]}" ]; do
      a="${USER_ARGS[$i]}"
      k=0
      for j in "${_HGR_GO_TIDX[@]}"; do
        if [ "$j" = "$i" ]; then
          t="${a%%@*}"; q="latest"
          case "$a" in *@*) q="${a#*@}" ;; esac
          r="${_HGR_GO_RVERS[$k]}"
          [ "$q" = "$r" ] || notes+=("checked $t@$q = $r; installing exactly that")
          a="$t@$r"
        fi
        k=$((k + 1))
      done
      argv+=("$a")
      i=$((i + 1))
    done
    INSTALL_ARGV=("${argv[@]}")
  fi

  bases=()
  n=0
  while [ "$n" -lt "${#_HGR_GO_LOCKS[@]}" ]; do bases+=(""); n=$((n + 1)); done
  TREE_LOCKS=("${_HGR_GO_LOCKS[@]}")
  TREE_MIN=("${_HGR_GO_MINS[@]}")
  TREE_BASE=("${bases[@]}")
  TREE_BASE_SUM=("${bases[@]}")
  TREE_NAMES=("${_HGR_GO_NAMES[@]}")
  TREE_SKIP=(stdlib)
  TREE_FOLD=exact
  TREE_WHERE="$where"
  TREE_GO_VERSION="$ver"
  [ "${#notes[@]}" -eq 0 ] || TREE_NOTES=("${notes[@]}")
  return 0
}
