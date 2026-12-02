# add-resolve-node.sh — the node resolver of `hiveguard add` (design D§5.1):
# npm and pnpm; yarn and bun get their branch from T12.
# Sourced by bin/safe-add; defines hg_plan_node and hg_resolve_node and
# nothing else of its own but helpers named _hgr_node_* and constants named
# _HGR_NODE_*.
#
# The manager resolves in a throwaway copy of the project (or, outside a
# project and for -g, in an empty project that holds only hiveguard's own
# package.json), never in the user's folder: hg_project_prepare / _empty →
# the manager → hg_project_settle (add-project.sh). The lockfile it writes
# there is what the scanner reads.
#
# Every shared helper below takes the manager as its first argument and holds
# no npm- or pnpm-only assumption: T12 calls them for yarn and bun.

# pnpm in a workspace installs into the copy (D9, probe N6). Until the macOS
# listing of D§5.1 is recorded empty, that stays "could not be checked";
# 1 = it becomes the note line.
_HGR_NODE_PNPM_WS_OPEN=0

_HGR_NODE_NAME_RE='^[A-Za-z0-9][A-Za-z0-9._~-]*$'
_HGR_NODE_RANGE_RE='^[A-Za-z0-9 .*^~<>=|_+-]+$'
# A version or range word (node-semver's grammar, kept strict: what it does
# not match is taken as a dist-tag and pinned, decision 6), a bare operator
# word, and the exact version a lockfile must give for a pin.
_HGR_NODE_VTOK_RE='^(<=|>=|<|>|=|~>|~|\^)?v?(x|X|\*|[0-9]+)(\.(x|X|\*|[0-9]+))?(\.(x|X|\*|[0-9]+))?(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$'
_HGR_NODE_OPTOK_RE='^(<=|>=|<|>|=|~>|~|\^|\|\||-)$'
_HGR_NODE_VER_RE='^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$'
_HGR_NODE_WS_NOTE="note: pnpm resolves a workspace only by installing it — the packages were downloaded into a temporary folder and deleted; no script was run"

# The one place a folder is changed: inside run_bounded's background job,
# never in hiveguard's shell.
_hgr_node_in() { cd "$1" || return 97; shift; exec "$@"; }

# The flag table of D§5.1 as data. Sets, as blank-padded word lists:
#   _HGR_NODE_B  flags without a value
#   _HGR_NODE_V  flags followed by a value word
#   _HGR_NODE_E  flags also written --flag=value
#   _HGR_NODE_G  flags that select the empty project and are not carried
_hgr_node_flags() {  # manager
  case "$1" in
    npm)
      _HGR_NODE_B=" -D --save-dev -E --save-exact -S --save -P --save-prod -O --save-optional --save-peer --no-save --legacy-peer-deps "
      _HGR_NODE_V=" --registry -w --workspace "
      _HGR_NODE_E=" --registry "
      _HGR_NODE_G=" -g --global " ;;
    pnpm)
      _HGR_NODE_B=" -D --save-dev -P --save-prod -O --save-optional --save-peer -E --save-exact -w --workspace-root "
      _HGR_NODE_V=" "
      _HGR_NODE_E=" "
      _HGR_NODE_G=" -g --global " ;;
    yarn)
      _HGR_NODE_B=" -D --dev -P --peer -O --optional -E --exact -T --tilde -W --ignore-workspace-root-check "
      _HGR_NODE_V=" "
      _HGR_NODE_E=" "
      _HGR_NODE_G=" " ;;
    bun)
      _HGR_NODE_B=" -d --dev --optional --peer -E --exact "
      _HGR_NODE_V=" --registry "
      _HGR_NODE_E=" --registry "
      _HGR_NODE_G=" -g --global " ;;
    *) return 1 ;;
  esac
  return 0
}

_hgr_node_listed() {  # word list
  case "$2" in *" $1 "*) return 0 ;; esac
  return 1
}

# The two refusals of rule 5 and D§5.1; both return 1. The word is shown with
# every control character as ?, so that the reason stays one line.
_hgr_node_not_understood() {  # manager word
  UNCHECKED_REASON="'${2//[[:cntrl:]]/?}' is not understood by the check ($1)"
  return 1
}
_hgr_node_not_registry() {  # word
  UNCHECKED_REASON="'${1//[[:cntrl:]]/?}' is not a registry package (git, URL, file and alias installs are not covered)"
  return 1
}

# A flag value: non-empty, no control character, not a flag itself.
_hgr_node_value_ok() {  # value
  [ -n "$1" ] || return 1
  case "$1" in -*|*[[:cntrl:]]*) return 1 ;; esac
  return 0
}

# A registry spec: name, name@range, @scope/name, @scope/name@range. Sets
# _HGR_NODE_SN to the name (with its scope) and _HGR_NODE_SR to the range
# part, empty when none was typed; 1 = not a registry spec.
_hgr_node_spec() {  # word
  local w="$1" scope="" rest name rng="" hasr=0
  _HGR_NODE_SN=""; _HGR_NODE_SR=""
  case "$w" in
    @*)
      rest="${w#@}"
      case "$rest" in */*) ;; *) return 1 ;; esac
      scope="${rest%%/*}"
      rest="${rest#*/}" ;;
    *) rest="$w" ;;
  esac
  case "$rest" in
    *@*) name="${rest%%@*}"; rng="${rest#*@}"; hasr=1 ;;
    *) name="$rest" ;;
  esac
  if [ -n "$scope" ] || [ "${w:0:1}" = @ ]; then
    [[ $scope =~ $_HGR_NODE_NAME_RE ]] || return 1
  fi
  [[ $name =~ $_HGR_NODE_NAME_RE ]] || return 1
  case "$name" in
    *.[tT][gG][zZ]|*.[tT][aA][rR]|*.[tT][aA][rR].[gG][zZ]) return 1 ;;
  esac
  if [ "$hasr" = 1 ]; then
    [[ $rng =~ $_HGR_NODE_RANGE_RE ]] || return 1
    # A local tarball written after the @ (foo@x.tgz) is a file spec too.
    case "$rng" in
      *.[tT][gG][zZ]|*.[tT][aA][rR]|*.[tT][aA][rR].[gG][zZ]) return 1 ;;
    esac
  fi
  if [ -n "$scope" ]; then _HGR_NODE_SN="@$scope/$name"; else _HGR_NODE_SN="$name"; fi
  _HGR_NODE_SR="$rng"
  return 0
}

# Reads USER_ARGS by the manager's table. Sets
#   _HGR_NODE_RES    the resolution's words: the user's, in order, minus -g
#   _HGR_NODE_SPECS  the package specs as typed
#   _HGR_NODE_NAMES  their names
#   _HGR_NODE_RNGS   their range parts, empty when none was typed
#   _HGR_NODE_SIDX   their index in USER_ARGS
#   _HGR_NODE_GLOBAL 1 = -g / --global was given
# 1 with UNCHECKED_REASON on the first word that is refused.
_hgr_node_args() {  # manager
  local mgr="$1" n i w key val
  _HGR_NODE_RES=(); _HGR_NODE_SPECS=(); _HGR_NODE_NAMES=(); _HGR_NODE_GLOBAL=0
  _HGR_NODE_RNGS=(); _HGR_NODE_SIDX=()
  _hgr_node_flags "$mgr" || { UNCHECKED_REASON="internal: no flag table for $mgr"; return 1; }
  n="${#USER_ARGS[@]}"
  i=0
  while [ "$i" -lt "$n" ]; do
    w="${USER_ARGS[$i]}"
    i=$((i + 1))
    case "$w" in
      ''|--|*[[:cntrl:]]*) _hgr_node_not_understood "$mgr" "$w"; return 1 ;;
    esac
    case "$w" in
      -*)
        if _hgr_node_listed "$w" "$_HGR_NODE_G"; then
          _HGR_NODE_GLOBAL=1
        elif _hgr_node_listed "$w" "$_HGR_NODE_B"; then
          _HGR_NODE_RES+=("$w")
        elif _hgr_node_listed "$w" "$_HGR_NODE_V"; then
          if [ "$i" -ge "$n" ]; then _hgr_node_not_understood "$mgr" "$w"; return 1; fi
          val="${USER_ARGS[$i]}"
          _hgr_node_value_ok "$val" || { _hgr_node_not_understood "$mgr" "$w"; return 1; }
          i=$((i + 1))
          _HGR_NODE_RES+=("$w" "$val")
        else
          case "$w" in
            --*=*) key="${w%%=*}"; val="${w#*=}" ;;
            *) _hgr_node_not_understood "$mgr" "$w"; return 1 ;;
          esac
          if _hgr_node_listed "$key" "$_HGR_NODE_E" && _hgr_node_value_ok "$val"; then
            _HGR_NODE_RES+=("$w")
          else
            _hgr_node_not_understood "$mgr" "$w"; return 1
          fi
        fi ;;
      *)
        _hgr_node_spec "$w" || { _hgr_node_not_registry "$w"; return 1; }
        _HGR_NODE_RES+=("$w")
        _HGR_NODE_SPECS+=("$w")
        _HGR_NODE_NAMES+=("$_HGR_NODE_SN")
        _HGR_NODE_RNGS+=("$_HGR_NODE_SR")
        _HGR_NODE_SIDX+=("$((i - 1))") ;;
    esac
  done
  return 0
}

# A list joined with ", " into _HGR_NODE_J.
_hgr_node_join() {  # words…
  _HGR_NODE_J=""
  while [ "$#" -gt 0 ]; do
    if [ -n "$_HGR_NODE_J" ]; then _HGR_NODE_J="$_HGR_NODE_J, $1"; else _HGR_NODE_J="$1"; fi
    shift
  done
  return 0
}

# A path with $HOME written as ~, into _HGR_NODE_T.
_hgr_node_tilde() {  # path
  local h="${HOME:-}"
  _HGR_NODE_T="$1"
  if [ -n "$h" ] && [ "$h" != / ]; then
    case "$1" in
      "$h") _HGR_NODE_T="~" ;;
      "$h"/*) _HGR_NODE_T="~${1#"$h"}" ;;
    esac
  fi
  return 0
}

# The pnpm hook-file stop of D§5.1: routes outside the project that name a
# hook file the install would run and the check (--ignore-pnpmfile) does not.
_hgr_node_hook_stop() {  # where
  UNCHECKED_REASON="your pnpm settings name a hook file ($1); the check does not run it and the install would"
  return 1
}
# The install-folder stop (decision 2): modulesDir / virtualStoreDir move
# what pnpm installs out of the copy, where the tripwire does not look.
_hgr_node_dir_stop() {  # where key
  UNCHECKED_REASON="$1 sets $2, which moves pnpm's installed packages where the check does not look; not covered"
  return 1
}
# One settings file: 0 clean, 10 names a hook file, 11 not readable by the
# check (strict files: a backslash anywhere, or a quoted key), 12 names an
# install folder (the key printed). Lines whose first non-blank character is
# # or ; are comments.
# (The program is kept one rule per single-quoted line.)
_HGR_NODE_RC_AWK='{ l = tolower($0) }'$'\n''strict == 1 && index($0, "\\") { r = 11; exit }'$'\n''l ~ /^[ \t]*[#;]/ { next }'$'\n''strict == 1 { k = $0; p = match(k, /[:=]/); if (p) { k = substr(k, 1, p - 1); if (index(k, "\"") || index(k, "\047")) { r = 11; exit } } }'$'\n''index(l, "pnpmfile") { r = 10; exit }'$'\n''!r2 && match(l, /modules[-_]?dir|virtual[-_]?store[-_]?dir/) { key = substr($0, RSTART, RLENGTH); r2 = 12 }'$'\n''END { if (r) exit r; if (r2) { print key; exit r2 } exit 0 }'
_hgr_node_scan_rc() {  # file strict(0|1)
  env LC_ALL=C awk -v strict="$2" "$_HGR_NODE_RC_AWK" "$1" 2>/dev/null
}
_hgr_node_pnpm_hooks() {  # dir (under $TMP)
  local d="$1" w rc f h="${HOME:-}" strict
  [ -n "$h" ] || { UNCHECKED_REASON="internal: the home folder is not known"; return 1; }
  # (a) the environment: only the names are written and matched.
  compgen -e > "$d/hgr.env" || { UNCHECKED_REASON="internal: the environment could not be read"; return 1; }
  w="$(grep -i -x -m 1 -E '(pnpm|npm)_config_(userconfig|globalconfig)' "$d/hgr.env")"
  rc=$?
  case "$rc" in
    0) UNCHECKED_REASON="$w points pnpm at another settings file; the check does not read it; not covered"
       UNCHECKED_HINT="to check, unset $w and repeat"
       return 1 ;;
    1) ;;
    *) UNCHECKED_REASON="internal: the environment could not be read"; return 1 ;;
  esac
  w="$(grep -i -x -m 1 -E '(pnpm|npm)_config_.*pnpmfile' "$d/hgr.env")"
  rc=$?
  case "$rc" in
    0) _hgr_node_hook_stop "$w"; return 1 ;;
    1) ;;
    *) UNCHECKED_REASON="internal: the environment could not be read"; return 1 ;;
  esac
  w="$(grep -i -x -m 1 -E '(pnpm|npm)_config_.*(modules|virtual_store)_dir' "$d/hgr.env")"
  rc=$?
  case "$rc" in
    0) _hgr_node_dir_stop "$w" "$w"; return 1 ;;
    1) ;;
    *) UNCHECKED_REASON="internal: the environment could not be read"; return 1 ;;
  esac
  # (b) pnpm's own user files (config.yaml and rc, both places), (c) ~/.npmrc.
  for f in "${XDG_CONFIG_HOME:-$h/.config}/pnpm/config.yaml" "$h/Library/Preferences/pnpm/config.yaml" \
           "${XDG_CONFIG_HOME:-$h/.config}/pnpm/rc" "$h/Library/Preferences/pnpm/rc" "$h/.npmrc"; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    _hgr_node_tilde "$f"
    case "$f" in */.npmrc) strict=0 ;; *) strict=1 ;; esac
    w="$(_hgr_node_scan_rc "$f" "$strict")"
    rc=$?
    case "$rc" in
      0) ;;
      10) _hgr_node_hook_stop "$_HGR_NODE_T"; return 1 ;;
      11) UNCHECKED_REASON="$_HGR_NODE_T could not be read by the check (a backslash or a quoted key); it could name a pnpm hook file that way; not covered"
          return 1 ;;
      12) _hgr_node_dir_stop "$_HGR_NODE_T" "$w"; return 1 ;;
      *) UNCHECKED_REASON="internal: $_HGR_NODE_T could not be read"; return 1 ;;
    esac
  done
  return 0
}
# (decision 2) The settings files copied into the copy (or the empty
# project): an install folder named there.
_hgr_node_pnpm_dirs() {  # dir (under $TMP)
  local d="$1" p f w rc
  local -a roots
  roots=()
  for p in "$d/proj" "$d/up"; do [ -d "$p" ] && roots+=("$p"); done
  [ "${#roots[@]}" -gt 0 ] || return 0
  find "${roots[@]}" \( -name .npmrc -o -name pnpm-workspace.yaml \) -print > "$d/hgr.sets" 2> "$d/hgr.setserr"
  rc=$?
  if [ "$rc" -ne 0 ] || [ -s "$d/hgr.setserr" ]; then
    UNCHECKED_REASON="internal: the copy could not be read before pnpm ran"; return 1
  fi
  while IFS= read -r f; do
    case "$f" in "$d/proj/"*) p="${f#"$d/proj/"}" ;; *) p="${f#"$d/"}" ;; esac
    w="$(_hgr_node_scan_rc "$f" 0)"
    rc=$?
    case "$rc" in
      0) ;;
      # add-project stops on this first; kept so that the scan never passes it.
      10) UNCHECKED_REASON="this project names a pnpm hook file in $p (pnpmfile); the check does not run project code"
          return 1 ;;
      12) _hgr_node_dir_stop "$p" "$w"; return 1 ;;
      *) UNCHECKED_REASON="internal: $p could not be read"; return 1 ;;
    esac
  done < "$d/hgr.sets"
  return 0
}

# Where the manager runs (D§5.1): -g → the empty project directly; otherwise
# the project copy, or the empty project when there is no project.
_hgr_node_mode() {  # manager global
  if [ "$2" = 1 ]; then
    hg_project_empty "$1" || return 1
    return 0
  fi
  hg_project_prepare "$1" || return 1
  if [ "${PROJ_MODE:-}" = none ]; then
    hg_project_empty "$1" || return 1
  fi
  return 0
}

# The node_modules tripwire, directly after the manager and before the settle.
_hgr_node_tripwire() {  # manager dir
  local mgr="$1" d="$2" rc
  find "$PROJ_COPY" -name node_modules -prune -print > "$d/hgr.nm" 2> "$d/hgr.nmerr"
  rc=$?
  if [ "$rc" -ne 0 ] || [ -s "$d/hgr.nmerr" ]; then
    UNCHECKED_REASON="internal: the copy could not be read after $mgr ran"; return 1
  fi
  [ -s "$d/hgr.nm" ] || return 0
  if [ "$mgr" = pnpm ] && [ "$_HGR_NODE_PNPM_WS_OPEN" = 1 ]; then
    TREE_NOTES+=("$_HGR_NODE_WS_NOTE")
    return 0
  fi
  UNCHECKED_REASON="internal: $mgr installed packages into the copy instead of only resolving"
  return 1
}

# The minimum count of D§5.1 into _HGR_NODE_MIN: the distinct packages the
# lockfile names, hiveguard's own empty project left out.
_hgr_node_min() {  # manager lockfile lockname
  local n rc
  _HGR_NODE_MIN=""
  case "$1" in
    npm)
      n="$(jq -r '[ (.packages // {}) | to_entries[] | select(.key != "")
                    | select((.value.link // false) != true)
                    | ((.value.name // (.key | split("node_modules/") | last)) + "@" + (.value.version // "")) ]
                  | map(select(startswith("hiveguard-resolve@") | not)) | unique | length' "$2" 2>/dev/null)"
      rc=$? ;;
    pnpm)
      n="$(env LC_ALL=C awk 'BEGIN{p=0;n=0} /^packages:/ {p=1; next} p && /^[^[:space:]#]/ {p=0} p && /^  [^ ].*:$/ {n++} END{print n}' "$2" 2>/dev/null)"
      rc=$? ;;
    *) UNCHECKED_REASON="internal: no lockfile rules for $1"; return 1 ;;
  esac
  if [ "$rc" -ne 0 ]; then hg_resolve_failed "$1" 0 "its lockfile $3 could not be read"; return 1; fi
  case "$n" in
    ''|*[!0-9]*) hg_resolve_failed "$1" 0 "its lockfile $3 could not be read"; return 1 ;;
  esac
  if [ "$((10#$n))" -lt 1 ]; then hg_resolve_failed "$1" 0 "its lockfile $3 lists no packages"; return 1; fi
  _HGR_NODE_MIN="$((10#$n))"
  return 0
}

# 0 = the text is a version or a range (kept as typed); 1 = a dist-tag or
# anything else (pinned). Split on blanks only; read never expands * .
_hgr_node_isrange() {  # text
  local IFS=' ' t nv=0
  local -a ws
  ws=()
  read -r -a ws <<< "$1"
  [ "${#ws[@]}" -gt 0 ] || return 1
  for t in "${ws[@]}"; do
    if [[ $t =~ $_HGR_NODE_VTOK_RE ]]; then nv=1
    elif [[ $t =~ $_HGR_NODE_OPTOK_RE ]]; then :
    else return 1
    fi
  done
  [ "$nv" = 1 ]
}

# The version the manager chose for a direct dependency, from the checked
# lockfile, into _HGR_NODE_RV; 1 = not known with certainty.
#   npm:  the folder node would load it from for the importer (the current
#         folder of the copy, relative to the lockfile's folder): importer/
#         node_modules/<name>, then each folder above, a registry entry only.
#   pnpm: importers.<importer>.*ependencies.<name>.version, every place it
#         is listed giving the same version, the peer suffix (…) left out.
_hgr_node_resolved() {  # manager lockfile name
  local mgr="$1" lock="$2" name="$3" ld imp v
  _HGR_NODE_RV=""
  ld="${PROJ_NEW_LOCK%/*}"
  if [ "${PROJ_COPY_CWD:-}" = "$ld" ]; then imp=""
  else
    case "${PROJ_COPY_CWD:-}" in "$ld"/*) imp="${PROJ_COPY_CWD#"$ld"/}" ;; *) return 1 ;; esac
  fi
  case "$mgr" in
    npm)
      # -w / --workspace name the importer by a name or a path: not followed.
      if _hgr_node_listed -w " ${_HGR_NODE_RES[*]-} " || _hgr_node_listed --workspace " ${_HGR_NODE_RES[*]-} "; then
        return 1
      fi
      v="$(jq -r --arg n "$name" --arg imp "$imp" '
            (.packages // null) as $P
            | if ($P | type) != "object" then empty else
                ($imp | if . == "" then [] else split("/") end) as $p
                | [ range($p | length; -1; -1) as $i
                    | (($p[:$i] | join("/")) | if . == "" then "" else . + "/" end) + "node_modules/" + $n
                    | select($P[.] != null) ] | .[0] as $k
                | if $k == null then empty else
                    $P[$k] | select((.link // false) != true) | select((.name // $n) == $n)
                    | (.version // empty) | strings
                  end
              end' "$lock" 2>/dev/null)" || return 1 ;;
    pnpm)
      if _hgr_node_listed -w " ${_HGR_NODE_RES[*]-} " || _hgr_node_listed --workspace-root " ${_HGR_NODE_RES[*]-} "; then
        imp="."
      fi
      [ -n "$imp" ] || imp="."
      v="$(env LC_ALL=C awk -v imp="$imp" -v n="$name" '
            function unq(s,  c) { c = substr(s, 1, 1)
              if ((c == "\047" || c == "\"") && length(s) >= 2 && substr(s, length(s), 1) == c) s = substr(s, 2, length(s) - 2)
              return s }
            /^[^ ]/ { top = $0; inimp = 0; insec = 0; dep = ""; next }
            top == "importers:" && /^  [^ ]/ { k = $0; sub(/^  /, "", k); sub(/:[ ]*$/, "", k); inimp = (unq(k) == imp); insec = 0; next }
            inimp && /^    [^ ]/ { s = $0; insec = (s ~ /ependencies:[ ]*$/); dep = ""; next }
            inimp && insec && /^      [^ ]/ { k = $0; sub(/^      /, "", k); sub(/:[ ]*$/, "", k); dep = unq(k); next }
            inimp && insec && dep == n && /^        version:/ { x = $0; sub(/^        version:[ ]*/, "", x); x = unq(x); sub(/\(.*$/, "", x); print x }
          ' "$lock" 2>/dev/null | sort -u)" || return 1 ;;
    *) return 1 ;;
  esac
  case "$v" in *$'\n'*) return 1 ;; esac
  [[ $v =~ $_HGR_NODE_VER_RE ]] || return 1
  _HGR_NODE_RV="$v"
  return 0
}

# Decision 6: a package named bare or with a dist-tag is installed as
# name@<the version that was checked>, so that a release published between
# the check and the install is never installed unchecked. INSTALL_ARGV is
# completed here; INSTALL_ARGV_UNCHECKED keeps the user's words.
_hgr_node_pin() {  # manager lockfile
  local mgr="$1" lock="$2" i j k a nm rg
  local -a argv notes
  case "$mgr" in
    npm) argv=(npm install) ;;
    pnpm) argv=(pnpm add) ;;
    *) UNCHECKED_REASON="internal: no install rules for $mgr"; return 1 ;;
  esac
  notes=()
  i=0
  while [ "$i" -lt "${#USER_ARGS[@]}" ]; do
    a="${USER_ARGS[$i]}"
    k=0
    for j in "${_HGR_NODE_SIDX[@]}"; do
      if [ "$j" = "$i" ]; then
        nm="${_HGR_NODE_NAMES[$k]}"; rg="${_HGR_NODE_RNGS[$k]}"
        if [ -z "$rg" ] || ! _hgr_node_isrange "$rg"; then
          if ! _hgr_node_resolved "$mgr" "$lock" "$nm"; then
            UNCHECKED_REASON="the version $mgr chose for $nm could not be read from $PROJ_LOCK_NAME with certainty; installing it as typed could pick a different one"
            return 1
          fi
          notes+=("checked $nm@${rg:-latest} = $_HGR_NODE_RV; installing exactly that")
          a="$nm@$_HGR_NODE_RV"
        fi
      fi
      k=$((k + 1))
    done
    argv+=("$a")
    i=$((i + 1))
  done
  INSTALL_ARGV=("${argv[@]}")
  TREE_NOTES+=(${notes[@]+"${notes[@]}"})
  return 0
}

# The where line of D§5.1 into TREE_WHERE.
_hgr_node_where() {  # manager global
  if [ "$2" = 1 ]; then
    TREE_WHERE="global install: resolved by $1 in an empty project"
  elif [ "${PROJ_MODE:-}" = project ]; then
    _hgr_node_tilde "${PROJ_ROOT:-}"
    TREE_WHERE="resolved by $1 in a throwaway copy of this project ($_HGR_NODE_T) — your project was not touched"
  else
    TREE_WHERE="no package.json in this folder or above: resolved by $1 in an empty project — the newest mutually compatible versions, as installing here would"
  fi
  return 0
}

hg_plan_node() {
  local mgr="${MGR:-}"
  case "$mgr" in
    # The resolve step completes INSTALL_ARGV with the pinned versions
    # (decision 6); --allow-unchecked keeps the user's words.
    npm) INSTALL_ARGV=(npm install "${USER_ARGS[@]}"); INSTALL_ARGV_UNCHECKED=(npm install "${USER_ARGS[@]}") ;;
    pnpm) INSTALL_ARGV=(pnpm add "${USER_ARGS[@]}"); INSTALL_ARGV_UNCHECKED=(pnpm add "${USER_ARGS[@]}") ;;
    # Until T12: a plain command for --allow-unchecked, and no check.
    yarn|bun)
      case "$mgr" in
        yarn) INSTALL_ARGV=(yarn add "${USER_ARGS[@]}") ;;
        bun) INSTALL_ARGV=(bun add "${USER_ARGS[@]}") ;;
      esac
      UNCHECKED_REASON="internal: no resolver for $mgr"
      return 1 ;;
    *) UNCHECKED_REASON="internal: no resolver for $mgr"; return 1 ;;
  esac
  _hgr_node_args "$mgr" || return 1
  if [ "${#_HGR_NODE_SPECS[@]}" -eq 0 ]; then
    USAGE_MSG="no package named"
    return 2
  fi
  _hgr_node_join "${_HGR_NODE_SPECS[@]}"
  PKG_LABEL="$_HGR_NODE_J"
  return 0
}

hg_resolve_node() {
  local mgr="${MGR:-}" d out err rc msg ere lock f
  TREE_LOCKS=(); TREE_MIN=(); TREE_BASE=(); TREE_BASE_SUM=(); TREE_NAMES=(); TREE_SKIP=()
  TREE_NOTES=(); TREE_FOLD=exact; TREE_WHERE=""
  local -a eres
  case "$mgr" in
    npm) eres=('npm error') ;;
    # Two passes: an ERR_PNPM_ line wherever it is, else the bracket form.
    pnpm) eres=('ERR_PNPM_' '^\[[A-Z]') ;;
    *) UNCHECKED_REASON="internal: no resolver for $mgr"; return 1 ;;
  esac
  _hgr_node_args "$mgr" || return 1
  if [ "${#_HGR_NODE_SPECS[@]}" -eq 0 ]; then UNCHECKED_REASON="internal: no package named"; return 1; fi
  hg_need "$mgr" || return 1
  d="$TMP/$mgr"
  mkdir -p "$d" || { UNCHECKED_REASON="internal: the working folder for $mgr could not be made"; return 1; }
  if [ "$mgr" = pnpm ]; then
    _hgr_node_pnpm_hooks "$d" || return 1
  fi
  _hgr_node_mode "$mgr" "$_HGR_NODE_GLOBAL" || return 1
  if [ "$mgr" = pnpm ]; then
    _hgr_node_pnpm_dirs "$d" || return 1
  fi
  if [ -z "${PROJ_COPY_CWD:-}" ] || [ ! -d "$PROJ_COPY_CWD" ]; then
    UNCHECKED_REASON="internal: no folder to resolve in"; return 1
  fi
  out="$d/hgr.out"
  err="$d/hgr.err"

  rc=0
  case "$mgr" in
    npm)
      run_bounded "$HG_TIMEOUT" "$out" "$err" _hgr_node_in "$PROJ_COPY_CWD" \
        npm install ${_HGR_NODE_RES[@]+"${_HGR_NODE_RES[@]}"} \
        --package-lock-only --ignore-scripts --no-audit --no-fund || rc=$? ;;
    pnpm)
      mkdir -p "$d/store" "$d/xdg/cache" "$d/xdg/state" || {
        UNCHECKED_REASON="internal: the working folder for $mgr could not be made"; return 1; }
      run_bounded "$HG_TIMEOUT" "$out" "$err" _hgr_node_in "$PROJ_COPY_CWD" \
        env "XDG_CACHE_HOME=$d/xdg/cache" "XDG_STATE_HOME=$d/xdg/state" \
        pnpm add ${_HGR_NODE_RES[@]+"${_HGR_NODE_RES[@]}"} \
        --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir "$d/store" || rc=$? ;;
  esac
  if [ "$rc" -ne 0 ]; then
    # hg_first_line falls back to the last line when nothing matches: a pass
    # takes a file only when the pattern is in it; the fallback comes last.
    msg=""
    for ere in "${eres[@]}"; do
      for f in "$err" "$out"; do
        [ -z "$msg" ] && [ -f "$f" ] && grep -E -q -e "$ere" "$f" 2>/dev/null && msg="$(hg_first_line "$f" "$ere")"
      done
    done
    [ -n "$msg" ] || msg="$(hg_first_line "$err" "${eres[0]}")"
    [ -n "$msg" ] || msg="$(hg_first_line "$out" "${eres[0]}")"
    hg_resolve_failed "$mgr" "$rc" "$msg"
    return 1
  fi

  _hgr_node_tripwire "$mgr" "$d" || return 1
  hg_project_settle "$mgr" || return 1

  # The lockfile and its baseline only from the settle step's variables.
  if [ -z "${PROJ_NEW_LOCK:-}" ] || [ -z "${PROJ_LOCK_NAME:-}" ]; then
    UNCHECKED_REASON="internal: the settle step named no lockfile"; return 1
  fi
  case "$mgr:$PROJ_LOCK_NAME" in
    npm:package-lock.json|pnpm:pnpm-lock.yaml) lock="$PROJ_NEW_LOCK" ;;
    npm:npm-shrinkwrap.json)
      # Never renamed in place (rule 7): a copy under its scanner name.
      lock="$d/scan/package-lock.json"
      if ! { mkdir -p "$d/scan" && cp "$PROJ_NEW_LOCK" "$lock" && cmp -s "$PROJ_NEW_LOCK" "$lock"; }; then
        UNCHECKED_REASON="internal: the lockfile could not be copied for the scanner"; return 1
      fi ;;
    *) UNCHECKED_REASON="internal: $mgr wrote an unexpected lockfile ($PROJ_LOCK_NAME)"; return 1 ;;
  esac
  _hgr_node_min "$mgr" "$lock" "$PROJ_LOCK_NAME" || return 1
  _hgr_node_pin "$mgr" "$lock" || return 1

  TREE_LOCKS=("$lock")
  TREE_MIN=("$_HGR_NODE_MIN")
  TREE_BASE=("${PROJ_BASE:-}")
  TREE_BASE_SUM=("${PROJ_BASE_SUM:-}")
  TREE_NAMES=("${_HGR_NODE_NAMES[@]}")
  TREE_SKIP=(hiveguard-resolve)
  _hgr_node_where "$mgr" "$_HGR_NODE_GLOBAL"
  if [ "${PROJ_MODE:-}" = project ] && [ -z "${PROJ_BASE:-}" ]; then
    TREE_NOLOCK="$PROJ_LOCK_NAME"
  fi
  if [ "${PROJ_NOCHANGE:-}" = 1 ]; then
    _hgr_node_join "${_HGR_NODE_NAMES[@]}"
    TREE_NOTES+=("this add changes nothing: $_HGR_NODE_J already in $PROJ_LOCK_NAME; checked as the lockfile has it")
  fi
  return 0
}
