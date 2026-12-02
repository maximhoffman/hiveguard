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
_HGR_NODE_RC_AWK='{ l = tolower($0) }'$'\n''strict == 1 && index($0, "\\") { r = 11; exit }'$'\n''l ~ /^[ \t]*[#;]/ { next }'$'\n''strict == 1 { k = $0; p = match(k, /[:=]/); if (p) { k = substr(k, 1, p - 1); if (index(k, "\"") || index(k, "\047")) { r = 11; exit } } }'$'\n''index(l, "pnpmfile") { r = 10; exit }'$'\n''!r2 { k = $0; p = match(k, /[:=]/); if (p) { k = substr(k, 1, p - 1); gsub(/^[ \t]+|[ \t]+$/, "", k); gsub(/["\047]/, "", k); if (tolower(k) ~ /^(modules[-_]?dir|virtual[-_]?store[-_]?dir)$/) { key = k; r2 = 12 } } }'$'\n''END { if (r) exit r; if (r2) { print key; exit r2 } exit 0 }'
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
  w="$(grep -i -x -m 1 -E '(pnpm|npm)_config_(.*[-_])?(modules|virtual[-_]store)[-_]dir' "$d/hgr.env")"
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
    # (G2) ~/.npmrc is read as strictly as pnpm's own files.
    strict=1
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
  # (B3) the copy's root from PROJ_COPY; fails closed.
  _hgr_node_copy_root "$d" || { UNCHECKED_REASON="internal: the copy could not be read before pnpm ran"; return 1; }
  find "$_HGR_NODE_CR" \( -name .npmrc -o -name pnpm-workspace.yaml \) -print > "$d/hgr.sets" 2> "$d/hgr.setserr"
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
  if [ "$mgr" = yarn ] && [ ! -s "$d/hgr.nm" ]; then
    # (A4) Plug'n'Play files that were not in the copy before the add.
    if ! _hgr_node_pnp_list "$d" "$d/hgr.pnp1" || [ ! -f "$d/hgr.pnp0" ]; then
      UNCHECKED_REASON="internal: the copy could not be read after $mgr ran"; return 1
    fi
    sort "$d/hgr.pnp0" > "$d/hgr.pnp0s" && sort "$d/hgr.pnp1" > "$d/hgr.pnp1s" \
      && comm -13 "$d/hgr.pnp0s" "$d/hgr.pnp1s" > "$d/hgr.nm" || {
      UNCHECKED_REASON="internal: the copy could not be read after $mgr ran"; return 1; }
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
    yarn)
      # The format must be the one of the generation that answered.
      case "${_HGR_NODE_YARN_GEN:-}" in
        1) env LC_ALL=C grep -q -x '# yarn lockfile v1' "$2" 2>/dev/null; rc=$? ;;
        berry) env LC_ALL=C grep -q -x '__metadata:' "$2" 2>/dev/null; rc=$? ;;
        *) UNCHECKED_REASON="internal: the Yarn generation is not known"; return 1 ;;
      esac
      case "$rc" in
        0) ;;
        1) hg_resolve_failed "$1" 0 "its lockfile $3 is not in the format of Yarn $_HGR_NODE_YARN_VER"; return 1 ;;
        *) hg_resolve_failed "$1" 0 "its lockfile $3 could not be read"; return 1 ;;
      esac
      if [ "$_HGR_NODE_YARN_GEN" = 1 ]; then
        # Entries with a version, aliases (a head with @npm:) left out.
        n="$(env LC_ALL=C awk '
              /^[^ \t#]/ { inb = 1; al = (index($0, "@npm:") > 0); next }
              /^[^ \t]/ { inb = 0; next }
              inb && /^  version / { if (!al) n++; inb = 0 }
              END { print n + 0 }' "$2" 2>/dev/null)"
      else
        # Distinct registry resolutions; workspaces and links left out.
        n="$(env LC_ALL=C awk '
              /^  resolution: / { r = $0; sub(/^  resolution: */, "", r); gsub(/"/, "", r); if (index(r, "@npm:")) seen[r] = 1 }
              END { for (k in seen) n++; print n + 0 }' "$2" 2>/dev/null)"
      fi
      rc=$? ;;
    bun)
      # The entries of "packages" (bun.lock is JSON with trailing commas).
      n="$(env LC_ALL=C awk '
            /^  "packages": \{/ { p = 1; seen = 1; next }
            p && /^  \}/ { p = 0; next }
            p && /^    "/ { n++ }
            END { if (!seen) exit 3; print n + 0 }' "$2" 2>/dev/null)"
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
  local mgr="$1" lock="$2" name="$3" ld imp v rg mn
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
    yarn)
      # The entry whose head holds the range the package folder's manifest
      # gives the name; exactly one such entry.
      _hgr_node_manifest_range "$name" || return 1
      rg="$_HGR_NODE_MR"
      if [ "${_HGR_NODE_YARN_GEN:-}" = 1 ]; then
        [[ $rg =~ $_HGR_NODE_RANGE_RE ]] || return 1
        v="$(env LC_ALL=C awk -v want="$name@$rg" "$_HGR_NODE_UNQ_AWK"'
              /^[^ \t#]/ { inb = 0; h = $0; sub(/:[ \t]*$/, "", h); c = split(h, ps, /, /)
                           for (i = 1; i <= c; i++) if (unq(ps[i]) == want) { inb = 1; hits++ }
                           next }
              /^[^ \t]/ { inb = 0; next }
              inb && /^  version / { x = $0; sub(/^  version /, "", x); hv = unq(x); inb = 0 }
              END { if (hits != 1 || hv == "") exit 3; print hv }' "$lock" 2>/dev/null)" || return 1
      elif [ "${_HGR_NODE_YARN_GEN:-}" = berry ]; then
        rg="${rg#npm:}"
        [[ $rg =~ $_HGR_NODE_RANGE_RE ]] || return 1
        v="$(env LC_ALL=C awk -v want="$name@npm:$rg" -v n="$name" "$_HGR_NODE_UNQ_AWK"'
              /^[^ \t#]/ { inb = 0; h = $0; sub(/:[ \t]*$/, "", h); h = unq(h); c = split(h, ps, /, /)
                           for (i = 1; i <= c; i++) if (unq(ps[i]) == want) { inb = 1; hits++ }
                           next }
              /^[^ \t]/ { inb = 0; next }
              inb && /^  version: / { x = $0; sub(/^  version: */, "", x); hv = unq(x) }
              inb && /^  resolution: / { x = $0; sub(/^  resolution: */, "", x); hr = unq(x) }
              END { if (hits != 1 || hv == "" || hr != n "@npm:" hv) exit 3; print hv }' "$lock" 2>/dev/null)" || return 1
      else
        return 1
      fi ;;
    bun)
      # packages["name"] = ["name@version", …]; in a workspace member a key
      # of the member's own ("member/name") means another version: not followed.
      mn=""
      if [ "${PROJ_PKG:-.}" != . ] && [ "$PROJ_COPY/$PROJ_PKG" != "$ld" ]; then
        _hgr_node_member_name || return 1
        mn="$_HGR_NODE_MN"
      fi
      v="$(env LC_ALL=C awk -v n="$name" -v m="$mn" '
            /^  "packages": \{/ { p = 1; next }
            p && /^  \}/ { p = 0; next }
            p && /^    "/ { x = $0
                            if (index(x, "\\")) { bad = 1; next }
                            if (x !~ /^    "[^"]+": \["[^"]*"/) { bad = 1; next }
                            sub(/^    "/, "", x); k = x; sub(/".*$/, "", k)
                            val = x; sub(/^[^"]*": \["/, "", val); sub(/".*$/, "", val)
                            if (k == n) { hits++; hv = val }
                            if (m != "" && k == m "/" n) own = 1 }
            END { if (bad || own || hits != 1) exit 3; print hv }' "$lock" 2>/dev/null)" || return 1
      case "$v" in "$name@"*) v="${v#"$name@"}" ;; *) return 1 ;; esac ;;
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
    yarn) argv=(yarn add) ;;
    bun) argv=(bun add) ;;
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
          if [ "$mgr" = yarn ]; then
            # (E) yarn saves the exact version typed to package.json.
            notes+=("checked $nm@${rg:-latest} = $_HGR_NODE_RV; installing exactly that; yarn saves exactly $_HGR_NODE_RV to package.json (not a range)")
          else
            notes+=("checked $nm@${rg:-latest} = $_HGR_NODE_RV; installing exactly that")
          fi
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

# ---- yarn and bun (T12) ------------------------------------------------------

# Environment settings the check leaves in place (exact names): the seven that
# every yarn call before the install gets anyway, display, and registry
# settings, which reach the check and the install alike. Any other YARN_* /
# BUN_* name (any case) is not followed.
_HGR_NODE_YARN_ENV_OK=" YARN_ENABLE_SCRIPTS YARN_ENABLE_IMMUTABLE_INSTALLS YARN_ENABLE_GLOBAL_CACHE YARN_CACHE_FOLDER YARN_ENABLE_MIRROR YARN_GLOBAL_FOLDER YARN_DISABLE_SELF_UPDATE_CHECK YARN_ENABLE_TELEMETRY YARN_ENABLE_PROGRESS_BARS YARN_ENABLE_COLORS YARN_ENABLE_HYPERLINKS YARN_NPM_REGISTRY_SERVER YARN_NPM_AUTH_TOKEN YARN_NPM_AUTH_IDENT YARN_NPM_ALWAYS_AUTH YARN_HTTP_PROXY YARN_HTTPS_PROXY YARN_HTTP_TIMEOUT YARN_NETWORK_CONCURRENCY "
_HGR_NODE_BUN_ENV_OK=" BUN_INSTALL BUN_INSTALL_BIN BUN_INSTALL_CACHE_DIR BUN_INSTALL_GLOBAL_DIR BUN_CONFIG_REGISTRY BUN_CONFIG_TOKEN BUN_CONFIG_MAX_HTTP_REQUESTS "

_hgr_node_env_stops() {  # manager dir (under $TMP)
  local mgr="$1" d="$2" n
  compgen -e > "$d/hgr.env" || { UNCHECKED_REASON="internal: the environment could not be read"; return 1; }
  while IFS= read -r n; do
    case "$mgr:$n" in
      yarn:[Yy][Aa][Rr][Nn]_*) _hgr_node_listed "$n" "$_HGR_NODE_YARN_ENV_OK" && continue ;;
      bun:[Bb][Uu][Nn]_*) _hgr_node_listed "$n" "$_HGR_NODE_BUN_ENV_OK" && continue ;;
      *) continue ;;
    esac
    UNCHECKED_REASON="$n is set in your environment and changes what $mgr reads or writes; the check does not follow it; not covered"
    UNCHECKED_HINT="to check, unset $n and repeat"
    return 1
  done < "$d/hgr.env"
  return 0
}

# One .yarnrc.yml (top-level keys only): 0 clean, 20 plugins, 21 yarnPath
# outside the project, 22 a key that moves reads or writes (printed), 23 a
# top-level line the check cannot read as a key, 24 a yarnPath that is not one
# plain line, 25 clean with a yarnPath (printed). (B1) The first content line's
# indent is the top level; deeper lines are values; a line left of it, or a
# tab in an indent, is not read.
_HGR_NODE_YML_AWK='function unq(s,  c) { c = substr(s, 1, 1); if ((c == "\"" || c == "\047") && length(s) >= 2 && substr(s, length(s), 1) == c) s = substr(s, 2, length(s) - 2); return s }'$'\n''NR == 1 && substr($0, 1, 3) == "\357\273\277" { r = 23; exit }'$'\n''/^[ \t]*#/ || /^[ \t]*$/ || /^(---|\.\.\.)[ \t]*$/ { next }'$'\n''/^ *\t/ { r = 23; exit }'$'\n''{ match($0, /^ */); i = RLENGTH; if (!hb) { hb = 1; base = i } }'$'\n''i > base { next }'$'\n''i < base { r = 23; exit }'$'\n''{ l = substr($0, i + 1); p = match(l, /:([ \t]|$)/); if (!p) { r = 23; exit } k = substr(l, 1, p - 1); if (index(k, "\\")) { r = 23; exit } k = unq(k); if (k !~ /^[A-Za-z][A-Za-z0-9]*$/) { r = 23; exit } v = substr(l, p + 1); sub(/[ \t]+#.*$/, "", v); gsub(/^[ \t]+|[ \t]+$/, "", v); v = unq(v) }'$'\n''k == "plugins" { r = 20; exit }'$'\n''k == "yarnPath" { if (yps) { r = 23; exit } yps = 1; if (v ~ /^[\/~$]/ || index(v, "..")) { r = 21; exit } if (v !~ /^[A-Za-z0-9._][A-Za-z0-9._\/@+-]*$/) { r = 24; exit } yp = v; next }'$'\n''k ~ /^(injectEnvironmentFiles|lockfileFilename|installStatePath|pnpDataPath|pnpUnpluggedFolder|virtualFolder|patchFolder)$/ { key = k; r = 22; exit }'$'\n''k ~ /^(packageExtensions|catalog|catalogs)$/ { key = k; r = 26; exit }'$'\n''END { if (r == 22 || r == 26) print key; if (r) exit r; if (yps) { print yp; exit 25 } exit 0 }'
# One .yarnrc (Yarn 1): 0 clean, 30 a command-line option (printed), 31
# yarn-path outside the project, 32 a key that moves reads or writes
# (printed), 33 a key the check cannot read, 34 a yarn-path that is not one
# plain word, 35 clean with a yarn-path (printed). (B2) An unquoted key ends
# at a blank, a colon or a comma, as in Yarn 1's own reader; a colon after
# the key is dropped; a comma after a key (several keys) is not read.
_HGR_NODE_YRC_AWK='function unq(s,  c) { c = substr(s, 1, 1); if ((c == "\"" || c == "\047") && length(s) >= 2 && substr(s, length(s), 1) == c) s = substr(s, 2, length(s) - 2); return s }'$'\n''NR == 1 && substr($0, 1, 3) == "\357\273\277" { r = 33; exit }'$'\n''/^[ \t]*#/ || /^[ \t]*$/ { next }'$'\n''{ l = $0; sub(/^[ \t]+/, "", l); if (substr(l, 1, 1) == "\"") { q = index(substr(l, 2), "\""); if (!q) { r = 33; exit } k = substr(l, 2, q - 1); rest = substr(l, q + 2) } else { m = match(l, /[:, \t]/); if (m) { k = substr(l, 1, m - 1); rest = substr(l, m) } else { k = l; rest = "" } } if (k == "" || index(k, "\\") || index(k, ",")) { r = 33; exit } sub(/^[ \t]+/, "", rest); if (substr(rest, 1, 1) == ",") { r = 33; exit } if (substr(rest, 1, 1) == ":") rest = substr(rest, 2); v = rest; gsub(/^[ \t]+|[ \t]+$/, "", v); v = unq(v); lk = tolower(k) }'$'\n''substr(k, 1, 2) == "--" { key = k; r = 30; exit }'$'\n''lk ~ /^yarn[-_]path$/ { if (yps) { r = 33; exit } yps = 1; if (v ~ /^[\/~$]/ || index(v, "..")) { r = 31; exit } if (v !~ /^[A-Za-z0-9._][A-Za-z0-9._\/@+-]*$/) { r = 34; exit } yp = v; next }'$'\n''lk ~ /^(modules[-_]folder|yarn[-_]offline[-_]mirror)$/ { key = k; r = 32; exit }'$'\n''END { if (r == 30 || r == 32) print key; if (r) exit r; if (yps) { print yp; exit 35 } exit 0 }'

_hgr_node_yarn_file() {  # file where
  local f="$1" p="$2" w rc k
  case "$f" in
    */.yarnrc.yml)
      k=yarnPath
      w="$(env LC_ALL=C awk "$_HGR_NODE_YML_AWK" "$f" 2>/dev/null)"; rc=$?
      case "$rc" in
        0) return 0 ;;
        20) UNCHECKED_REASON="$p loads Yarn plugins (plugins); the check does not run plugin code; not covered" ;;
        21) UNCHECKED_REASON="$p starts a Yarn release outside the project (yarnPath); not covered" ;;
        22) UNCHECKED_REASON="$p sets $w, which moves what Yarn reads or writes where the check does not look; not covered" ;;
        23) UNCHECKED_REASON="$p could not be read by the check (a key it cannot read); not covered" ;;
        24) UNCHECKED_REASON="$p names a Yarn release (yarnPath) in a form the check cannot read; not covered" ;;
        25) ;;
        26) UNCHECKED_REASON="$p sets $w, which changes what packages depend on; not covered" ;;
        *) UNCHECKED_REASON="internal: $p could not be read" ;;
      esac ;;
    *)
      k=yarn-path
      w="$(env LC_ALL=C awk "$_HGR_NODE_YRC_AWK" "$f" 2>/dev/null)"; rc=$?
      case "$rc" in
        0) return 0 ;;
        30) UNCHECKED_REASON="$p adds command-line options to Yarn ($w); the check does not follow them; not covered" ;;
        31) UNCHECKED_REASON="$p starts a Yarn release outside the project (yarn-path); not covered" ;;
        32) UNCHECKED_REASON="$p sets $w, which moves what Yarn reads or writes where the check does not look; not covered" ;;
        33) UNCHECKED_REASON="$p could not be read by the check (a key it cannot read); not covered" ;;
        34) UNCHECKED_REASON="$p names a Yarn release (yarn-path) in a form the check cannot read; not covered" ;;
        35) ;;
        *) UNCHECKED_REASON="internal: $p could not be read" ;;
      esac ;;
  esac
  case "$rc" in
    25|35)
      # (A3) The release it names: a regular file next to the settings file
      # (in the copy, or on disk for the home folder's own files).
      case "$w" in ''|*$'\n'*) UNCHECKED_REASON="internal: $p could not be read"; return 1 ;; esac
      if [ -f "${f%/*}/$w" ] && [ ! -L "${f%/*}/$w" ]; then return 0; fi
      UNCHECKED_REASON="$p starts a Yarn release ($k: $w) that the check cannot find as a regular file; not covered" ;;
  esac
  return 1
}

# The settings files copied into the copy (or above it), then the user's own.
# (B3) The root is taken from PROJ_COPY: $d/proj, or $d/up for a copy made
# from above the top; any other value, or a root that is not a folder, fails.
_hgr_node_copy_root() {  # dir → _HGR_NODE_CR
  _HGR_NODE_CR=""
  case "${PROJ_COPY:-}" in
    "$1/proj") _HGR_NODE_CR="$1/proj" ;;
    "$1/up/"*) _HGR_NODE_CR="$1/up" ;;
    *) return 1 ;;
  esac
  [ -d "$_HGR_NODE_CR" ] && [ ! -L "$_HGR_NODE_CR" ] && [ -d "$PROJ_COPY" ]
}
_hgr_node_sets_found() {  # dir name… → $d/hgr.sets
  local d="$1" p rc
  local -a expr
  shift
  expr=()
  : > "$d/hgr.sets" || return 1
  _hgr_node_copy_root "$d" || return 1
  for p in "$@"; do
    if [ "${#expr[@]}" -gt 0 ]; then expr+=(-o); fi
    expr+=(-name "$p")
  done
  find "$_HGR_NODE_CR" -path "*/.yarn/releases" -prune -o \( "${expr[@]}" \) -type f -print > "$d/hgr.sets" 2> "$d/hgr.setserr"
  rc=$?
  [ "$rc" -eq 0 ] && [ ! -s "$d/hgr.setserr" ]
}
_hgr_node_rel() {  # dir file → _HGR_NODE_T, the name shown
  case "$2" in "$1/proj/"*) _HGR_NODE_T="${2#"$1/proj/"}" ;; *) _HGR_NODE_T="${2#"$1/"}" ;; esac
  return 0
}

_hgr_node_yarn_sets() {  # dir (under $TMP)
  local d="$1" f h="${HOME:-}"
  [ -n "$h" ] || { UNCHECKED_REASON="internal: the home folder is not known"; return 1; }
  _hgr_node_sets_found "$d" .yarnrc.yml .yarnrc || {
    UNCHECKED_REASON="internal: the copy could not be read before yarn ran"; return 1; }
  while IFS= read -r f; do
    _hgr_node_rel "$d" "$f"
    _hgr_node_yarn_file "$f" "$_HGR_NODE_T" || return 1
  done < "$d/hgr.sets"
  for f in "$h/.yarnrc.yml" "$h/.yarnrc"; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    _hgr_node_tilde "$f"
    if [ ! -f "$f" ] || [ ! -r "$f" ]; then
      UNCHECKED_REASON="$_HGR_NODE_T could not be read by the check; not covered"; return 1
    fi
    _hgr_node_yarn_file "$f" "$_HGR_NODE_T" || return 1
  done
  return 0
}

_hgr_node_bun_preload() {  # file → 0 names preload, 1 not, 2 unreadable
  env LC_ALL=C grep -v -E '^[[:space:]]*#' "$1" 2>/dev/null \
    | env LC_ALL=C grep -q -E "(^|[[:space:].\"'])preload[\"']?[[:space:]]*="
  case "${PIPESTATUS[0]}:${PIPESTATUS[1]}" in
    [01]:0) return 0 ;;
    [01]:1) return 1 ;;
  esac
  return 2
}
_hgr_node_bun_sets() {  # dir (under $TMP)
  local d="$1" f h="${HOME:-}" rc
  local -a files
  [ -n "$h" ] || { UNCHECKED_REASON="internal: the home folder is not known"; return 1; }
  _hgr_node_sets_found "$d" bunfig.toml || {
    UNCHECKED_REASON="internal: the copy could not be read before bun ran"; return 1; }
  files=("$h/.bunfig.toml")
  [ -n "${XDG_CONFIG_HOME:-}" ] && files+=("$XDG_CONFIG_HOME/.bunfig.toml")
  while IFS= read -r f; do files+=("$f"); done < "$d/hgr.sets"
  for f in "${files[@]}"; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    case "$f" in "$d"/*) _hgr_node_rel "$d" "$f" ;; *) _hgr_node_tilde "$f" ;; esac
    if [ ! -f "$f" ] || [ ! -r "$f" ]; then
      UNCHECKED_REASON="$_HGR_NODE_T could not be read by the check; not covered"; return 1
    fi
    _hgr_node_bun_preload "$f"; rc=$?
    case "$rc" in
      0) UNCHECKED_REASON="$_HGR_NODE_T names code bun loads before it runs (preload); the check does not run it; not covered"
         return 1 ;;
      1) ;;
      *) UNCHECKED_REASON="internal: $_HGR_NODE_T could not be read"; return 1 ;;
    esac
  done
  return 0
}

# Yarn 4 loads .env.yarn from the project when it starts (injectEnvironmentFiles
# default). The real folders from the current one up to the copy top.
_hgr_node_yarn_envfile() {
  local p="${HG_CWD:-}" top="${PROJ_TOP:-}"
  [ "${PROJ_MODE:-}" = project ] && [ -n "$top" ] && [ -n "$p" ] || return 0
  while :; do
    if [ -e "$p/.env.yarn" ] || [ -L "$p/.env.yarn" ]; then
      UNCHECKED_REASON="Yarn reads .env.yarn in this project when it starts; the check never copies .env files; not covered"
      UNCHECKED_HINT="set those variables in your shell instead of in .env.yarn, then repeat"
      return 1
    fi
    [ "$p" = "$top" ] && return 0
    case "$p" in "$top"/*) p="${p%/*}" ;; *) return 0 ;; esac
  done
}

# One `yarn --version` in a folder, with the settings every yarn call before
# the install gets. 0 with _HGR_NODE_YV, the version; 1 with UNCHECKED_REASON
# holding only what was seen (the caller words the reason).
_hgr_node_yarn_ask() {  # dir folder tag
  local d="$1" w="$2" o="$1/hgr.v$3.out" e="$1/hgr.v$3.err" rc=0 n v shown
  _HGR_NODE_YV=""
  run_bounded "$HG_TIMEOUT" "$o" "$e" _hgr_node_in "$w" \
    env "${_HGR_NODE_YARN_ENV[@]}" yarn --version || rc=$?
  if [ "$rc" -eq 124 ]; then UNCHECKED_REASON="no answer within ${HG_TIMEOUT}s"; return 1; fi
  n="$(env LC_ALL=C grep -c . "$o" 2>/dev/null)" || n=0
  v="$(env LC_ALL=C tr -d '\r' < "$o" 2>/dev/null | env LC_ALL=C grep -m 1 .)" || v=""
  if [ "$rc" -eq 0 ] && [ "$n" = 1 ] && [[ $v =~ $_HGR_NODE_VER_RE ]] && [[ ${v%%.*} =~ ^[1-9][0-9]{0,3}$ ]]; then
    _HGR_NODE_YV="$v"; return 0
  fi
  shown=""
  [ -s "$o" ] && shown="$(hg_first_line "$o" '.')"
  [ -z "$shown" ] && [ -s "$e" ] && shown="$(hg_first_line "$e" '.')"
  UNCHECKED_REASON="${shown:-no output}"
  return 1
}

# Which Yarn answers in the copy, with the same settings the add gets, and
# then (A1) in the user's real folder: the same version string, or not
# covered. Called directly, never in $(…). Empties _HGR_NODE_YARN_GEN first;
# 0 with `1` or `berry` (and _HGR_NODE_YARN_VER), or 1 with UNCHECKED_REASON.
# Never a second call to yarn after an answer that is not covered.
_hgr_node_yarn_generation() {  # dir (under $TMP)
  local d="$1" v g here
  _HGR_NODE_YARN_GEN=""; _HGR_NODE_YARN_VER=""
  if ! _hgr_node_yarn_ask "$d" "$PROJ_COPY_CWD" c; then
    UNCHECKED_REASON="the Yarn version could not be read: $UNCHECKED_REASON"; return 1
  fi
  v="$_HGR_NODE_YV"
  case "${v%%.*}" in
    1) g=1 ;;
    2) UNCHECKED_REASON="Yarn $v is not covered: 'yarn add' of Yarn 2 cannot resolve without installing"; return 1 ;;
    3|4) g=berry ;;
    *) UNCHECKED_REASON="Yarn $v is not covered yet"; return 1 ;;
  esac
  # The real folder: Corepack (packageManager) or a yarnPath can pick another
  # Yarn there than in the copy; the install runs there. Nothing is written.
  if [ -z "${HG_CWD:-}" ] || [ ! -d "$HG_CWD" ]; then
    UNCHECKED_REASON="internal: the current folder is not known"; return 1
  fi
  if [ "${PROJ_MODE:-}" = project ]; then here="this project"; else here="this folder"; fi
  if ! _hgr_node_yarn_ask "$d" "$HG_CWD" r; then
    UNCHECKED_REASON="the Yarn version in $here could not be read: $UNCHECKED_REASON"; return 1
  fi
  if [ "$_HGR_NODE_YV" != "$v" ]; then
    UNCHECKED_REASON="another Yarn answers in the check's copy ($v) than in $here ($_HGR_NODE_YV); not covered"
    return 1
  fi
  _HGR_NODE_YARN_GEN="$g"; _HGR_NODE_YARN_VER="$v"
  return 0
}

# (A2) Before the add: every yarn.lock the copy started with must be in the
# format of the generation that answered (Yarn 3/4 would migrate a v1 file,
# Yarn 1 cannot read the newer one).
_hgr_node_yarn_lockgen() {  # dir (under $TMP)
  local d="$1" line rel rc
  [ -f "$d/pre.sums" ] || { UNCHECKED_REASON="internal: the lockfile record could not be read"; return 1; }
  while IFS= read -r line; do
    rel="${line:65}"
    [ "${rel##*/}" = yarn.lock ] || continue
    case "${_HGR_NODE_YARN_GEN:-}" in
      1) env LC_ALL=C grep -q -x '# yarn lockfile v1' "$d/pre/$rel" 2>/dev/null; rc=$? ;;
      berry) env LC_ALL=C grep -q -x '__metadata:' "$d/pre/$rel" 2>/dev/null; rc=$? ;;
      *) UNCHECKED_REASON="internal: the Yarn generation is not known"; return 1 ;;
    esac
    case "$rc" in
      0) ;;
      1) UNCHECKED_REASON="$rel is in the format of another Yarn generation than Yarn $_HGR_NODE_YARN_VER, which runs here; not covered"
         UNCHECKED_HINT="run 'yarn install' once, then repeat"
         return 1 ;;
      *) UNCHECKED_REASON="internal: $rel could not be read"; return 1 ;;
    esac
  done < "$d/pre.sums"
  return 0
}

# (B2) Yarn 1 also reads yarn-offline-mirror from npm's settings: the
# environment (npm_config_*), the copied .npmrc files and ~/.npmrc.
_hgr_node_yarn1_npmrc() {  # dir (under $TMP)
  local d="$1" w rc f h="${HOME:-}"
  local -a files
  [ -n "$h" ] || { UNCHECKED_REASON="internal: the home folder is not known"; return 1; }
  compgen -e > "$d/hgr.env" || { UNCHECKED_REASON="internal: the environment could not be read"; return 1; }
  w="$(grep -i -x -m 1 -E 'npm_config_yarn[-_]offline[-_]mirror' "$d/hgr.env")"
  rc=$?
  case "$rc" in
    0) UNCHECKED_REASON="$w is set in your environment and changes what yarn reads or writes; the check does not follow it; not covered"
       UNCHECKED_HINT="to check, unset $w and repeat"
       return 1 ;;
    1) ;;
    *) UNCHECKED_REASON="internal: the environment could not be read"; return 1 ;;
  esac
  _hgr_node_sets_found "$d" .npmrc || {
    UNCHECKED_REASON="internal: the copy could not be read before yarn ran"; return 1; }
  files=()
  while IFS= read -r f; do files+=("$f"); done < "$d/hgr.sets"
  files+=("$h/.npmrc")
  for f in "${files[@]}"; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    case "$f" in "$d"/*) _hgr_node_rel "$d" "$f" ;; *) _hgr_node_tilde "$f" ;; esac
    # (R2) a UTF-8 byte-order mark before the first key is not read
    env LC_ALL=C head -c 3 "$f" > "$d/hgr.bom" 2>/dev/null || {
      UNCHECKED_REASON="internal: $_HGR_NODE_T could not be read"; return 1; }
    if [ "$(env LC_ALL=C od -An -tx1 "$d/hgr.bom" | tr -d ' \n')" = efbbbf ]; then
      UNCHECKED_REASON="$_HGR_NODE_T could not be read by the check (a key it cannot read); not covered"; return 1
    fi
    env LC_ALL=C grep -q -i -E "^[[:space:]]*[\"']?yarn[-_]offline[-_]mirror[\"']?[[:space:]]*(=|\$)" "$f" 2>/dev/null
    rc=$?
    case "$rc" in
      0) UNCHECKED_REASON="$_HGR_NODE_T sets yarn-offline-mirror, which moves what Yarn reads or writes where the check does not look; not covered"
         return 1 ;;
      1) ;;
      *) UNCHECKED_REASON="internal: $_HGR_NODE_T could not be read"; return 1 ;;
    esac
  done
  return 0
}

# The resolution's argv from the generation only, into _HGR_NODE_YARGV;
# any other generation value is refused with an empty argv.
_hgr_node_yarn_line() {  # dir (the yarn working folder)
  local d="$1" w
  _HGR_NODE_YARGV=()
  case "${_HGR_NODE_YARN_GEN:-}" in
    1)
      _HGR_NODE_YARGV=(add ${_HGR_NODE_RES[@]+"${_HGR_NODE_RES[@]}"}
        --ignore-scripts --non-interactive --modules-folder "$d/modules" --cache-folder "$d/cache") ;;
    berry)
      for w in ${_HGR_NODE_RES[@]+"${_HGR_NODE_RES[@]}"}; do
        case "$w" in
          -W|--ignore-workspace-root-check)
            UNCHECKED_REASON="'$w' does not exist in Yarn $_HGR_NODE_YARN_VER"; return 1 ;;
        esac
      done
      _HGR_NODE_YARGV=(add ${_HGR_NODE_RES[@]+"${_HGR_NODE_RES[@]}"} --mode=update-lockfile) ;;
    *) UNCHECKED_REASON="internal: the Yarn generation is not known"; return 1 ;;
  esac
  return 0
}

# `yarn global add …` (USER_ARGS: global add …).
_hgr_node_yarn_global() {
  local z=0 o=1
  [ "${#USER_ARGS[@]}" -ge 2 ] && [ "${USER_ARGS[$z]}" = global ] && [ "${USER_ARGS[$o]}" = add ]
}

# The range the package folder's package.json gives a name (one distinct
# value over its dependency lists) into _HGR_NODE_MR; 1 = none or several.
_hgr_node_manifest_range() {  # name
  local m
  _HGR_NODE_MR=""
  if [ -n "${PROJ_PKG:-}" ] && [ "$PROJ_PKG" != . ]; then m="$PROJ_COPY/$PROJ_PKG/package.json"; else m="$PROJ_COPY/package.json"; fi
  [ -f "$m" ] || return 1
  _HGR_NODE_MR="$(jq -r --arg n "$1" '
      [ .dependencies, .devDependencies, .optionalDependencies, .peerDependencies ]
      | map(objects | .[$n] // empty | strings) | unique
      | if length == 1 then .[0] else empty end' "$m" 2>/dev/null)" || { _HGR_NODE_MR=""; return 1; }
  case "$_HGR_NODE_MR" in ''|*$'\n'*) _HGR_NODE_MR=""; return 1 ;; esac
  return 0
}
_hgr_node_member_name() {  # → _HGR_NODE_MN, the package folder's name
  _HGR_NODE_MN=""
  [ -n "${PROJ_PKG:-}" ] && [ "$PROJ_PKG" != . ] || return 1
  _HGR_NODE_MN="$(jq -r '.name // empty | strings' "$PROJ_COPY/$PROJ_PKG/package.json" 2>/dev/null)" || _HGR_NODE_MN=""
  case "$_HGR_NODE_MN" in ''|*$'\n'*|*[[:cntrl:]]*) _HGR_NODE_MN=""; return 1 ;; esac
  return 0
}

# (C) Packages fetched from a git repository (or exec: / portal:): yarn
# prepares them by running the repository's own build steps, and the scanner
# cannot read them. A manifest value that is one (any case; an alias
# npm:name@… is read after its @), by the last key of its place: the
# dependency kinds, resolutions, overrides and (R1) the catalogs bun and Yarn
# read from package.json. Prints "G<tab>name" for the first such value,
# "C<tab>name" for the first value taken from a catalog, "K" when the file
# holds a catalog. jq fails on anything that is not an object: a stop too.
_HGR_NODE_GIT_JQ='def spec: ascii_downcase | if startswith("npm:") then sub("^npm:(@[^/@]+/)?[^/@]+@"; "") else . end;'$'\n''def gitlike: spec | (test("^(git|git\\+[a-z0-9.+-]*|ssh|github|gitlab|bitbucket|gist|exec|portal):") or (startswith("patch:") and test("git|bitbucket|gist")) or test("^https?://([^/@]+@)?(www\\.)?(github\\.com|gitlab\\.com|bitbucket\\.org)([:/#?]|$)") or (sub("#.*$"; "") | test("^[a-z][a-z0-9+.-]*://.*\\.git/?$")) or test("^[a-z0-9._-]+@[a-z0-9.-]+:") or test("^[a-z0-9][a-z0-9._-]*/[a-z0-9._-]+(#.*)?$"));'$'\n''def strs(o): o | objects | . as $o | paths(type == "string") as $p | [($p[-1] | tostring), ($o | getpath($p))];'$'\n''def deps: [ ("dependencies", "devDependencies", "optionalDependencies", "peerDependencies", "resolutions", "overrides") as $s | strs(.[$s]) ];'$'\n''def cats: [ strs(.catalog), strs(.catalogs), strs(.workspaces | objects | .catalog), strs(.workspaces | objects | .catalogs) ];'$'\n''(deps + cats | map(select(.[1] | gitlike)) | .[0] // empty | "G\t" + .[0]),'$'\n''(deps | map(select(.[1] | ascii_downcase | startswith("catalog:"))) | .[0] // empty | "C\t" + .[0]),'$'\n''([ .catalog, .catalogs, (.workspaces | objects | (.catalog, .catalogs)) | objects ] | if length > 0 then "K" else empty end)'
# A lockfile line that names one (registry integrity text removed first);
# prints the entry's head (Yarn) or key (bun.lock): 10 found, 0 none.
_HGR_NODE_GIT_AWK='/^[^ \t#{}]/ { h = $0; sub(/:[ \t]*$/, "", h) }'$'\n''/^    "[^"]+": \[/ { h = $0; sub(/^    "/, "", h); sub(/".*$/, "", h) }'$'\n''{ l = $0; gsub(/sha(1|256|384|512)-[A-Za-z0-9+\/=]+/, "", l); l = tolower(l) }'$'\n''index(l, "git+") || index(l, "git://") || index(l, "github:") || index(l, "gitlab:") || index(l, "bitbucket:") || index(l, "gist:") || index(l, "exec:") || index(l, "portal:") || index(l, "codeload.github.com") || index(l, "github.com/") || index(l, "gitlab.com/") || index(l, "bitbucket.org/") || index(l, ".git#") || index(l, ".git\"") || index(l, "ssh://") || index(l, "#commit=") { if (/^[^ \t]/) { x = $0; sub(/:[ \t]*$/, "", x) } else x = h; if (x == "") { x = $0; sub(/^[ \t]+/, "", x) } gsub(/"/, "", x); print x; f = 1; exit }'$'\n''END { exit f ? 10 : 0 }'

_hgr_node_git_shown() {  # text → _HGR_NODE_T, one line, at most 80 characters
  _HGR_NODE_T="${1//[[:cntrl:]]/?}"
  [ "${#_HGR_NODE_T}" -le 80 ] || _HGR_NODE_T="${_HGR_NODE_T:0:80}…"
  return 0
}
_hgr_node_git_says() {  # manager
  case "$1" in
    yarn) _HGR_NODE_GW="yarn would run that repository's own build steps during the check; not covered" ;;
    *) _HGR_NODE_GW="$1 would fetch and unpack that repository during the check; not covered" ;;
  esac
  return 0
}
# Before the manager runs: the copied package.json files and the lockfiles
# the copy started with. (R1) A value taken from a catalog when no copied
# package.json holds a catalog: the check cannot see what it resolves to.
_hgr_node_git_before() {  # manager dir (under $TMP)
  local mgr="$1" d="$2" f w rc line rel cat="" cats=0
  _hgr_node_copy_root "$d" || { UNCHECKED_REASON="internal: the copy could not be read before $mgr ran"; return 1; }
  find "$_HGR_NODE_CR" -name node_modules -prune -o -name package.json -type f -print > "$d/hgr.mans" 2> "$d/hgr.manserr"
  rc=$?
  if [ "$rc" -ne 0 ] || [ -s "$d/hgr.manserr" ]; then
    UNCHECKED_REASON="internal: the copy could not be read before $mgr ran"; return 1
  fi
  _hgr_node_git_says "$mgr"
  while IFS= read -r f; do
    _hgr_node_rel "$d" "$f"; rel="$_HGR_NODE_T"
    jq -r "$_HGR_NODE_GIT_JQ" "$f" > "$d/hgr.gitjq" 2>/dev/null || { UNCHECKED_REASON="internal: $rel could not be read"; return 1; }
    while IFS= read -r line; do
      case "$line" in
        G$'\t'*)
          _hgr_node_git_shown "${line#G?}"
          UNCHECKED_REASON="$rel names a package fetched from a git repository ($_HGR_NODE_T); $_HGR_NODE_GW"
          return 1 ;;
        C$'\t'*) [ -n "$cat" ] || { _hgr_node_git_shown "${line#C?}"; cat="$rel takes a package from a catalog ($_HGR_NODE_T)"; } ;;
        K) cats=1 ;;
        *) UNCHECKED_REASON="internal: $rel could not be read"; return 1 ;;
      esac
    done < "$d/hgr.gitjq"
  done < "$d/hgr.mans"
  if [ -n "$cat" ] && [ "$cats" = 0 ]; then
    UNCHECKED_REASON="$cat that the check cannot read; not covered"; return 1
  fi
  for f in "$d/pre.sums" "$d/pre.conv"; do
    [ -f "$f" ] || { UNCHECKED_REASON="internal: the lockfile record could not be read"; return 1; }
  done
  while IFS= read -r line; do
    rel="${line:65}"
    w="$(env LC_ALL=C awk "$_HGR_NODE_GIT_AWK" "$d/pre/$rel" 2>/dev/null)"; rc=$?
    case "$rc" in
      0) ;;
      10) _hgr_node_git_shown "$w"
          UNCHECKED_REASON="$rel names a package fetched from a git repository ($_HGR_NODE_T); $_HGR_NODE_GW"
          return 1 ;;
      *) UNCHECKED_REASON="internal: $rel could not be read"; return 1 ;;
    esac
  done < <(cat "$d/pre.sums" "$d/pre.conv")
  return 0
}
# After the run: the lockfile the manager wrote (a git package in the tree
# is not covered by the scan either).
_hgr_node_git_after() {  # manager lockfile
  local w rc
  w="$(env LC_ALL=C awk "$_HGR_NODE_GIT_AWK" "$2" 2>/dev/null)"; rc=$?
  case "$rc" in
    0) return 0 ;;
    10) _hgr_node_git_shown "$w"
        UNCHECKED_REASON="the tree $1 resolved names a package fetched from a git repository ($_HGR_NODE_T); the check does not cover git packages; not covered" ;;
    *) UNCHECKED_REASON="internal: $PROJ_LOCK_NAME could not be read" ;;
  esac
  return 1
}

# (A4) Yarn's Plug'n'Play files, listed before and after the add: one that
# appears counts as installed packages, like node_modules.
_hgr_node_pnp_list() {  # dir out-file
  find "$PROJ_COPY" -name node_modules -prune -o \( -name .pnp.cjs -o -name .pnp.loader.mjs -o -name .pnp.js \) -print \
    -o -path '*/.yarn/unplugged' -prune -print > "$2" 2> "$1/hgr.pnperr" || return 1
  [ ! -s "$1/hgr.pnperr" ]
}

_HGR_NODE_UNQ_AWK='function unq(s,  c) { c = substr(s, 1, 1); if ((c == "\"" || c == "\047") && length(s) >= 2 && substr(s, length(s), 1) == c) s = substr(s, 2, length(s) - 2); return s }'

hg_plan_node() {
  local mgr="${MGR:-}"
  case "$mgr" in
    # The resolve step completes INSTALL_ARGV with the pinned versions
    # (decision 6); --allow-unchecked keeps the user's words.
    npm) INSTALL_ARGV=(npm install "${USER_ARGS[@]}"); INSTALL_ARGV_UNCHECKED=(npm install "${USER_ARGS[@]}") ;;
    pnpm) INSTALL_ARGV=(pnpm add "${USER_ARGS[@]}"); INSTALL_ARGV_UNCHECKED=(pnpm add "${USER_ARGS[@]}") ;;
    yarn)
      INSTALL_ARGV=(yarn add "${USER_ARGS[@]}"); INSTALL_ARGV_UNCHECKED=(yarn add "${USER_ARGS[@]}")
      if _hgr_node_yarn_global; then
        # The user's own command form for --allow-unchecked.
        INSTALL_ARGV=(yarn "${USER_ARGS[@]}"); INSTALL_ARGV_UNCHECKED=(yarn "${USER_ARGS[@]}")
        UNCHECKED_REASON="'yarn global add' is a different command form and is not covered"
        return 1
      fi ;;
    bun) INSTALL_ARGV=(bun add "${USER_ARGS[@]}"); INSTALL_ARGV_UNCHECKED=(bun add "${USER_ARGS[@]}") ;;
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
    # yarn: by generation, once the version is read.
    yarn) eres=() ;;
    bun) eres=('error:') ;;
    *) UNCHECKED_REASON="internal: no resolver for $mgr"; return 1 ;;
  esac
  _hgr_node_args "$mgr" || return 1
  if [ "${#_HGR_NODE_SPECS[@]}" -eq 0 ]; then UNCHECKED_REASON="internal: no package named"; return 1; fi
  hg_need "$mgr" || return 1
  d="$TMP/$mgr"
  mkdir -p "$d" || { UNCHECKED_REASON="internal: the working folder for $mgr could not be made"; return 1; }
  case "$mgr" in
    pnpm) _hgr_node_pnpm_hooks "$d" || return 1 ;;
    yarn|bun) _hgr_node_env_stops "$mgr" "$d" || return 1 ;;
  esac
  _hgr_node_mode "$mgr" "$_HGR_NODE_GLOBAL" || return 1
  case "$mgr" in
    pnpm) _hgr_node_pnpm_dirs "$d" || return 1 ;;
    yarn) _hgr_node_yarn_sets "$d" || return 1 ;;
    bun) _hgr_node_bun_sets "$d" || return 1 ;;
  esac
  case "$mgr" in
    yarn|bun) _hgr_node_git_before "$mgr" "$d" || return 1 ;;
  esac
  if [ -z "${PROJ_COPY_CWD:-}" ] || [ ! -d "$PROJ_COPY_CWD" ]; then
    UNCHECKED_REASON="internal: no folder to resolve in"; return 1
  fi
  out="$d/hgr.out"
  err="$d/hgr.err"
  if [ "$mgr" = yarn ]; then
    # One set of settings for every yarn call before the install (D§5.1);
    # Yarn 1 ignores them and gets its folders as switches.
    mkdir -p "$d/cache" "$d/global" "$d/modules" || {
      UNCHECKED_REASON="internal: the working folder for $mgr could not be made"; return 1; }
    # (D) The seven settings; Corepack's auto-pin off, so that no call
    # writes packageManager into a package.json (the real folder's included).
    _HGR_NODE_YARN_ENV=(YARN_ENABLE_SCRIPTS=false YARN_ENABLE_IMMUTABLE_INSTALLS=false
      YARN_ENABLE_GLOBAL_CACHE=false "YARN_CACHE_FOLDER=$d/cache" YARN_ENABLE_MIRROR=false
      "YARN_GLOBAL_FOLDER=$d/global" YARN_DISABLE_SELF_UPDATE_CHECK=true COREPACK_ENABLE_AUTO_PIN=0)
    _hgr_node_yarn_generation "$d" || return 1
    _hgr_node_yarn_lockgen "$d" || return 1
    if [ "$_HGR_NODE_YARN_GEN" = berry ]; then
      _hgr_node_yarn_envfile || return 1
      eres=('Usage Error|Internal Error|Unknown Syntax Error' 'YN([1-9][0-9]{3}|0[1-9][0-9]{2}|00[1-9][0-9]|000[1-9])')
    else
      _hgr_node_yarn1_npmrc "$d" || return 1
      eres=('^error ')
    fi
    _hgr_node_yarn_line "$d" || return 1
    _hgr_node_pnp_list "$d" "$d/hgr.pnp0" || {
      UNCHECKED_REASON="internal: the copy could not be read before yarn ran"; return 1; }
  fi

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
    yarn)
      run_bounded "$HG_TIMEOUT" "$out" "$err" _hgr_node_in "$PROJ_COPY_CWD" \
        env "${_HGR_NODE_YARN_ENV[@]}" yarn "${_HGR_NODE_YARGV[@]}" || rc=$? ;;
    bun)
      run_bounded "$HG_TIMEOUT" "$out" "$err" _hgr_node_in "$PROJ_COPY_CWD" \
        bun add ${_HGR_NODE_RES[@]+"${_HGR_NODE_RES[@]}"} --lockfile-only --ignore-scripts || rc=$? ;;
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
  # (A4) The newer line says itself that it only updated the lockfile.
  if [ "$mgr" = yarn ] && [ "$_HGR_NODE_YARN_GEN" = berry ]; then
    if ! cat "$out" "$err" 2>/dev/null | env LC_ALL=C grep -q -i -E 'YN0073.*skipped due to mode=update-lockfile'; then
      UNCHECKED_REASON="Yarn $_HGR_NODE_YARN_VER did not confirm that it only updated the lockfile (no YN0073 line); not covered"
      return 1
    fi
  fi

  _hgr_node_tripwire "$mgr" "$d" || return 1
  hg_project_settle "$mgr" || return 1

  # The lockfile and its baseline only from the settle step's variables.
  if [ -z "${PROJ_NEW_LOCK:-}" ] || [ -z "${PROJ_LOCK_NAME:-}" ]; then
    UNCHECKED_REASON="internal: the settle step named no lockfile"; return 1
  fi
  case "$mgr:$PROJ_LOCK_NAME" in
    npm:package-lock.json|pnpm:pnpm-lock.yaml|yarn:yarn.lock|bun:bun.lock) lock="$PROJ_NEW_LOCK" ;;
    npm:npm-shrinkwrap.json)
      # Never renamed in place (rule 7): a copy under its scanner name.
      lock="$d/scan/package-lock.json"
      if ! { mkdir -p "$d/scan" && cp "$PROJ_NEW_LOCK" "$lock" && cmp -s "$PROJ_NEW_LOCK" "$lock"; }; then
        UNCHECKED_REASON="internal: the lockfile could not be copied for the scanner"; return 1
      fi ;;
    *) UNCHECKED_REASON="internal: $mgr wrote an unexpected lockfile ($PROJ_LOCK_NAME)"; return 1 ;;
  esac
  case "$mgr" in
    yarn|bun) _hgr_node_git_after "$mgr" "$lock" || return 1 ;;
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
  # bun (P9): the lockfiles of other managers it started from.
  if [ "$mgr" = bun ] && [ -n "${PROJ_MIGRATED_FROM:-}" ]; then
    local -a migs
    read -r -a migs <<< "$PROJ_MIGRATED_FROM"
    _hgr_node_join "${migs[@]}"
    if [ "${#migs[@]}" -eq 1 ]; then
      TREE_NOTES+=("note: this project has no bun.lock: bun starts from $_HGR_NODE_J and writes a new bun.lock")
    else
      TREE_NOTES+=("note: this project has no bun.lock: bun starts from one of $_HGR_NODE_J and writes a new bun.lock")
    fi
  fi
  return 0
}
