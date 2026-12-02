# add-project.sh — project detection and the throwaway project copy for
# `hiveguard add` (design D§4.1, critical core D; plan §2.5, task T11 and its
# fix brief).
#
# Sourced by bin/safe-add. Defines functions only: no top-level side effects,
# prints nothing, `set -u` safe, bash 3.2 (no associative arrays).
#
# The helper does not decide which folder is "the project": it copies the
# manager's files from every folder of the copy area, records the lockfiles,
# and after the manager ran, hg_project_settle names the one lockfile that
# changed. Everything the copy cannot reproduce is a stop before the copy.
#
# Public functions (plan §2.5):
#   hg_project_prepare <manager>  — the walk, the stops, the copy, the record.
#   hg_project_empty <manager>    — hiveguard's own empty project ("outside").
#   hg_project_settle <manager>   — after the manager's success: which lockfile
#                                   did it write, and what was it before.
#   hg_project_verify             — after resolution: settled, and the real
#                                   project unchanged?
#
# Reads: HG_CWD (pwd -P of the user's folder), TMP (the run's temp folder),
#        HOME, HIVEGUARD_ADD_MAX_MANIFESTS (default 2000).
# Sets:  PROJ_MODE PROJ_TOP PROJ_COPY PROJ_COPY_CWD PROJ_PKG PROJ_CANDS
#        (prepare / empty); PROJ_NEW_LOCK PROJ_LOCK_NAME PROJ_ROOT PROJ_BASE
#        PROJ_BASE_SUM PROJ_MIGRATED_FROM PROJ_SETTLED (settle); on a refusal UNCHECKED_REASON and
#        UNCHECKED_HINT. PROJ_SUMS is internal: the checksum record of the real
#        files that hg_project_verify compares against.
#
# Nothing here ever starts a manager or writes outside $TMP.

# hg_sum — the gate (bin/add-gate.sh) defines it; same one-line body here for
# when the gate file is not loaded (tests of this file alone).
if ! declare -F hg_sum >/dev/null 2>&1; then
  hg_sum() { local s; s="$(shasum -a 256 < "$1")" || return 1; printf '%s\n' "${s%% *}"; }
fi

# ---------------------------------------------------------------------------
# THE TABLE (D§4.1, "What is copied"). One place, one case.
#   _HGP_MAN      the manifest
#   _HGP_SET      settings files, copied from every folder of the copy area
#   _HGP_WS       the workspace file (copied from every folder), or empty
#   _HGP_WATCH    the lockfiles the settle step watches
#   _HGP_ABOVESET settings names read by the manager from folders above the
#                 copy top: copied above the copy (stop 2 after P8; yarn, uv)
#                 and a stop above hiveguard's temp folder (stop 4)
#   _HGP_NONESET  settings names that stop the run when there is no project
#                 (stop 3): every settings name except .python-version
#   _HGP_LIFT     1 = stop 1 passes over a manifest above that declares no
#                 workspace, and lockfiles beside it (npm, pnpm, bun; P8)
#   _HGP_DECL     how a folder declares a workspace: json-workspaces, ws-file,
#                 toml-workspace, none
#   _HGP_STOPS    files that stop the run when present anywhere (project code)
#   _HGP_EXTRA    further names copied by a rule of their own (npm: yarn.lock)
#   _HGP_SPECIAL  content stops: yarn-plugins, pnpm-hook, uv-meta,
#                 composer-repos, or empty
#   _HGP_FOLDER   nearest = the nearest folder above with the manifest;
#                 current = the current folder only (and no "above" stop)
#   _HGP_RELEASES 1 = also copy .yarn/releases/* next to each Yarn settings file
#   _HGP_NM13     stop 13 (installed packages, no lockfile): the lockfile the
#                 reason names, or empty = the manager is not under it (P9, S2)
#   _HGP_NM13H    its hint
#   _HGP_PMGR     1 = a "packageManager" entry above is not passed over unless
#                 the project chain has one too (pnpm, stops 1 and 4; P9, S4)
#   _HGP_ENV      1 = stop 14, .env files that change resolution (bun; P9, S5)
# ---------------------------------------------------------------------------
_hgp_table() {
  _HGP_MAN=package.json; _HGP_SET=""; _HGP_WS=""; _HGP_WATCH=""; _HGP_ABOVESET=""
  _HGP_NONESET=""; _HGP_LIFT=0
  _HGP_DECL=none; _HGP_STOPS=""; _HGP_EXTRA=""; _HGP_SPECIAL=""; _HGP_FOLDER=nearest
  _HGP_RELEASES=0; _HGP_NM13=""; _HGP_NM13H=""; _HGP_PMGR=0; _HGP_ENV=0
  case "$1" in
    npm)
      _HGP_SET=".npmrc"; _HGP_DECL=json-workspaces; _HGP_LIFT=1
      # npm-shrinkwrap.json: npm uses it and ignores package-lock.json when
      # both exist; the baseline is whichever file npm rewrote.
      _HGP_WATCH="npm-shrinkwrap.json package-lock.json"; _HGP_EXTRA=yarn.lock
      _HGP_NM13=package-lock.json
      _HGP_NM13H="write the lockfile first (npm install --package-lock-only --ignore-scripts), then repeat" ;;
    pnpm)
      _HGP_SET=".npmrc"; _HGP_WS=pnpm-workspace.yaml; _HGP_LIFT=1
      _HGP_WATCH=pnpm-lock.yaml; _HGP_DECL=ws-file
      _HGP_STOPS=".pnpmfile.cjs .pnpmfile.mjs"; _HGP_SPECIAL=pnpm-hook
      # stop 13 for pnpm from memory, until probe S6 (D§9.4)
      _HGP_NM13=pnpm-lock.yaml; _HGP_NM13H="create pnpm-lock.yaml first, then repeat"
      _HGP_PMGR=1 ;;
    yarn)
      _HGP_SET=".npmrc .yarnrc .yarnrc.yml"; _HGP_ABOVESET="$_HGP_SET"
      _HGP_WATCH=yarn.lock; _HGP_DECL=json-workspaces; _HGP_SPECIAL=yarn-plugins
      _HGP_RELEASES=1 ;;
    bun)
      # _HGP_EXTRA: other managers' lockfiles, copied only from a folder with
      # neither bun.lock nor bun.lockb — bun converts them (P9, S1).
      _HGP_SET=".npmrc bunfig.toml"; _HGP_LIFT=1; _HGP_ENV=1
      _HGP_EXTRA="package-lock.json pnpm-lock.yaml yarn.lock"
      _HGP_WATCH="bun.lock bun.lockb"; _HGP_DECL=json-workspaces; _HGP_SPECIAL=bun-save ;;
    uv)
      _HGP_MAN=pyproject.toml; _HGP_SET="uv.toml .python-version"; _HGP_ABOVESET=uv.toml
      _HGP_NONESET=uv.toml
      _HGP_WATCH=uv.lock; _HGP_DECL=toml-workspace; _HGP_SPECIAL=uv-meta ;;
    composer)
      _HGP_MAN=composer.json; _HGP_WATCH=composer.lock; _HGP_SPECIAL=composer-repos
      _HGP_FOLDER=current ;;
    *) return 1 ;;
  esac
  [ "$1" = uv ] || _HGP_NONESET="$_HGP_SET"
  # Names that mark a project top and stop the run above it (stops 1, 3, 4).
  _HGP_MARKERS="$_HGP_MAN $_HGP_WATCH $_HGP_WS"
  return 0
}

# User-level settings files: read by the manager from anywhere, in the copy as
# well, so not "above" when they lie directly in $HOME (D§4.1 stop 2).
_HGP_USERSET=".npmrc .yarnrc .yarnrc.yml"
# Names that must not appear in the real project during the check (verify).
_HGP_APPEAR="npm-shrinkwrap.json package-lock.json pnpm-lock.yaml yarn.lock bun.lock bun.lockb uv.lock composer.lock node_modules .venv vendor"

# --- small helpers ----------------------------------------------------------
_hgp_stop() { UNCHECKED_REASON="$1"; UNCHECKED_HINT="${2:-}"; return 1; }
_hgp_parent() { _HGP_P="${1%/*}"; [ -n "$_HGP_P" ] || _HGP_P=/; }
_hgp_join() { if [ "$1" = / ]; then _HGP_J="/$2"; else _HGP_J="$1/$2"; fi; }
_hgp_has() { [ -e "$1" ] || [ -L "$1" ]; }          # a symlink counts as present
_hgp_firstline() { local l=""; [ -f "$1" ] && IFS= read -r l < "$1"; printf '%s' "${l:0:200}"; }
_hgp_dirof() { case "$1" in */*) _HGP_D="${1%/*}" ;; *) _HGP_D=. ;; esac; }
_hgp_in() { case " $2 " in *" $1 "*) return 0 ;; esac; return 1; }   # word in list
_hgp_linkstop() { _hgp_stop "the project could not be copied: $1 is a symbolic link or lies behind one"; }
_hgp_home() {
  _HGP_HOME=""
  if [ -n "${HOME:-}" ] && [ -d "$HOME" ]; then _HGP_HOME="$(cd "$HOME" && pwd -P)" || _HGP_HOME=""; fi
}
_hgp_tmpok() { [ -n "${TMP:-}" ] && [ -d "$TMP" ]; }

_hgp_reset() {
  PROJ_MODE=""; PROJ_TOP=""; PROJ_COPY=""; PROJ_COPY_CWD=""; PROJ_PKG=""; PROJ_CANDS=""
  PROJ_ROOT=""; PROJ_NEW_LOCK=""; PROJ_LOCK_NAME=""; PROJ_BASE=""; PROJ_BASE_SUM=""
  PROJ_SETTLED=""; PROJ_NOCHANGE=""; PROJ_MIGRATED_FROM=""; PROJ_SUMS=""; _HGP_READY=""; _HGP_LOCK_SUM=""
  _HGP_PMCHAIN=0; _HGP_PMHIT=""
}

# A path for a reason, with $HOME written as ~ (stop 13).
_hgp_tilde() {
  _HGP_T="$1"
  if [ -n "${_HGP_HOME:-}" ] && [ "$_HGP_HOME" != / ]; then
    case "$1" in "$_HGP_HOME") _HGP_T="~" ;; "$_HGP_HOME"/*) _HGP_T="~${1#"$_HGP_HOME"}" ;; esac
  fi
}

# Stop 13 (P9, S2): real folder $1 holds installed packages where the manager
# creates its lockfile.
_hgp_stop13() {
  _hgp_join "$1" node_modules; _hgp_tilde "$_HGP_J"
  _hgp_stop "this project has installed packages ($_HGP_T) and no $_HGP_NM13; $2 would start from the installed versions, which the check does not copy" "$_HGP_NM13H"
}

# Stop 14 (P9, S5; bun): the .env files of the folders $3… (absolute). $1 =
# the copy top (relative names in the reason) or empty (no project: the bare
# name), $2 = the names the project's bunfig.toml / .npmrc refer to as $NAME
# or ${NAME}. Only names leave a .env file: each line is read by grep inside
# a pipeline that cuts the matched name, never into a variable or a file.
# Only a name BEING DEFINED counts ([export] NAME =, at the start of the
# line); nothing right of the first "=" is matched or printed (re-review F1).
_hgp_env() {
  local top="$1" refs="$2" d e p rf n rc v
  local def='^[[:space:]]*(export[[:space:]]+)?'
  shift 2
  for d in "$@"; do
    for e in .env .env.local .env.development .env.production .env.test \
             .env.development.local .env.production.local .env.test.local; do
      _hgp_join "$d" "$e"; p="$_HGP_J"
      _hgp_has "$p" || continue
      if [ -n "$top" ]; then rf="${p#"$top"/}"; else rf="$e"; fi
      # A regular, readable file before any read: a FIFO or device would
      # block or never end (re-review F3).
      if [ ! -f "$p" ] || [ ! -r "$p" ]; then
        _hgp_stop "$rf could not be read; the check cannot tell whether bun takes settings from it"; return 1
      fi
      # A NUL byte makes grep treat the file as binary (re-review F2).
      LC_ALL=C tr -d '\000' < "$p" 2>/dev/null | cmp -s - "$p" 2>/dev/null; rc=$?
      if [ "$rc" != 0 ]; then
        _hgp_stop "$rf could not be read; the check cannot tell whether bun takes settings from it"; return 1
      fi
      # Every line must be blank, a comment, or [export] NAME = with an
      # unquoted value or a quoted value closed on the same line; and no line
      # ends in a backslash. Otherwise (a line without "=", a quoted value
      # over several lines, a continuation) the later lines cannot be told
      # from definitions: stop, naming only the file.
      LC_ALL=C grep -Evq \
        -e '^[[:space:]]*$' -e '^[[:space:]]*#' \
        -e "$def"'[A-Za-z_][A-Za-z0-9_.-]*[[:space:]]*=[[:space:]]*$' \
        -e "$def"'[A-Za-z_][A-Za-z0-9_.-]*[[:space:]]*=[[:space:]]*[^"'"'"'`[:space:]].*$' \
        -e "$def"'[A-Za-z_][A-Za-z0-9_.-]*[[:space:]]*=[[:space:]]*"([^"\\]|\\.)*"[[:space:]]*(#.*)?$' \
        -e "$def"'[A-Za-z_][A-Za-z0-9_.-]*[[:space:]]*=[[:space:]]*'"'"'[^'"'"']*'"'"'[[:space:]]*(#.*)?$' \
        -e "$def"'[A-Za-z_][A-Za-z0-9_.-]*[[:space:]]*=[[:space:]]*`[^`]*`[[:space:]]*(#.*)?$' \
        "$p" 2>/dev/null; rc=$?
      if [ "$rc" = 1 ]; then
        LC_ALL=C grep -q '\\[[:space:]]*$' "$p" 2>/dev/null; rc=$?
      fi
      if [ "$rc" = 0 ]; then
        _hgp_stop "$rf has a line the check cannot read as a setting; the check cannot tell whether bun takes settings from it"; return 1
      elif [ "$rc" != 1 ]; then
        _hgp_stop "$rf could not be read; the check cannot tell whether bun takes settings from it"; return 1
      fi
      # (a) BUN_CONFIG_… / NPM_CONFIG_… defined, any case.
      n="$(LC_ALL=C grep -E "$def"'([Bb][Uu][Nn]|[Nn][Pp][Mm])_[Cc][Oo][Nn][Ff][Ii][Gg]_[A-Za-z0-9_]*[[:space:]]*=' "$p" 2>/dev/null \
           | sed -E 's/^[[:space:]]*(export[[:space:]]+)?//; s/[[:space:]]*=.*$//' | sed -n '1p')"
      case "$n" in
        *[!A-Za-z0-9_]*) _hgp_stop "$rf could not be read; the check cannot tell whether bun takes settings from it"; return 1 ;;
      esac
      # (a2, final wave A9) the folder bun keeps its cache in.
      if [ -z "$n" ]; then
        n="$(LC_ALL=C grep -E "$def"'BUN_INSTALL(_CACHE_DIR)?[[:space:]]*=' "$p" 2>/dev/null \
             | sed -E 's/^[[:space:]]*(export[[:space:]]+)?//; s/[[:space:]]*=.*$//' | sed -n '1p')"
        case "$n" in
          ''|BUN_INSTALL|BUN_INSTALL_CACHE_DIR) ;;
          *) _hgp_stop "$rf could not be read; the check cannot tell whether bun takes settings from it"; return 1 ;;
        esac
        if [ -n "$n" ]; then
          _hgp_stop "$rf sets $n, which moves what bun reads or writes where the check does not look; not covered"
          return 1
        fi
      fi
      # (b) a name the copied settings files use, defined here.
      if [ -z "$n" ]; then
        for v in $refs; do
          LC_ALL=C grep -Eq "$def$v[[:space:]]*=" "$p" 2>/dev/null; rc=$?
          if [ "$rc" = 0 ]; then n="$v"; break; fi
          if [ "$rc" != 1 ]; then
            _hgp_stop "$rf could not be read; the check cannot tell whether bun takes settings from it"; return 1
          fi
        done
      fi
      if [ -n "$n" ]; then
        _hgp_stop "bun would read $n from $rf when it resolves; the check never copies .env files" \
          "set $n in your shell instead of in $rf, then repeat"
        return 1
      fi
    done
  done
  return 0
}

# The walk (D§4.1): from the current folder up to the boundary — the first
# folder that holds .git; without one, the last folder below $HOME (below /
# outside $HOME). $HOME itself is never part of the walk. Sets _HGP_CHAIN
# (current folder first).
_hgp_walk() {
  local d="$1" inhome=0
  _HGP_CHAIN=()
  if [ -n "$_HGP_HOME" ] && [ "$_HGP_HOME" != / ]; then
    [ "$d" = "$_HGP_HOME" ] && return 0
    case "$d" in "$_HGP_HOME"/*) inhome=1 ;; esac
  fi
  while :; do
    _HGP_CHAIN+=("$d")
    if _hgp_has "$d/.git"; then return 0; fi
    [ "$d" = / ] && return 0
    _hgp_parent "$d"
    if [ "$inhome" = 1 ] && [ "$_HGP_P" = "$_HGP_HOME" ]; then return 0; fi
    if [ "$inhome" = 0 ] && [ "$_HGP_P" = / ]; then return 0; fi
    d="$_HGP_P"
  done
}

# _hgp_scan_up <folder> <kind> [<extra names>] — from <folder> up to /: a
# manifest, lockfile or workspace file of this manager, or one of its
# settings names (user-level names excepted in $HOME), stops the run.
#   kind project: stops 1 and 2 (above the copy top)
#   kind none:    stop 3 (no project: the current folder and above)
#   kind tmp:     stop 4 (above hiveguard's temporary folder)
_hgp_scan_up() {
  local d="$1" kind="$2" n set names
  [ -n "$d" ] || return 0
  case "$kind" in
    project) names="$_HGP_MARKERS" ;;               # settings above: copied (yarn, uv) or not read
    none)    names="$_HGP_MARKERS $_HGP_NONESET" ;;
    *)       names="$_HGP_MARKERS $_HGP_ABOVESET" ;;
  esac
  while :; do
    for n in $names; do
      set=0; _hgp_in "$n" "$_HGP_MARKERS" || set=1
      if [ "$set" = 1 ] && [ "$d" = "$_HGP_HOME" ] && _hgp_in "$n" "$_HGP_USERSET"; then continue; fi
      _hgp_join "$d" "$n"
      _hgp_has "$_HGP_J" || continue
      _HGP_PMHIT=""
      if [ "$kind" != none ] && _hgp_passover "$d" "$n"; then continue; fi
      case "$kind" in
        project)
          if [ -n "$_HGP_PMHIT" ]; then
            _hgp_stop "a package.json above the project ($_HGP_PMHIT) names the package manager for this folder (\"packageManager\"); the check's copy would not see it; not covered" \
              "put a \"packageManager\" entry into this project's package.json, then repeat"
          else
            _hgp_stop "a $n above the project ($_HGP_J) may change what gets installed; not covered"
          fi ;;
        none)
          if [ "$set" = 0 ]; then
            _hgp_stop "a $n above this folder ($_HGP_J) may change what gets installed; not covered"
          else
            _hgp_stop "a $n in $d may change what gets installed, and there is no project here to copy it with; not covered"
          fi ;;
        *) _hgp_stop "a $n above hiveguard's temporary folder ($_HGP_J) would change what the check resolves; not covered" \
             "remove that file, or point TMPDIR at another folder" ;;
      esac
      return 1
    done
    [ "$d" = / ] && return 0
    _hgp_parent "$d"; d="$_HGP_P"
  done
}

# Stop 1 passed over (P8; npm, pnpm, bun): in folder $1, the file named $2 is
# the manifest, or a watched lockfile beside it, and that manifest is a
# regular file that declares no workspace ("workspaces" absent; pnpm: no
# pnpm-workspace.yaml in the folder). 0 = pass over; anything unclear = 1.
_hgp_passover() {
  local d="$1" n="$2" m w rc
  [ "$_HGP_LIFT" = 1 ] || return 1
  [ "$n" = "$_HGP_MAN" ] || _hgp_in "$n" "$_HGP_WATCH" || return 1
  if [ "$d" = / ]; then m="/$_HGP_MAN"; w="/$_HGP_WS"; else m="$d/$_HGP_MAN"; w="$d/$_HGP_WS"; fi
  if [ ! -L "$m" ] && [ -f "$m" ]; then :; else return 1; fi
  if [ -n "$_HGP_WS" ] && _hgp_has "$w"; then return 1; fi
  # (re-review M1) A backslash-u escape anywhere may spell the key: every
  # JSON reader sees "workspaces" where the text test does not. Never passed over.
  grep -q '[\]u' "$m" 2>/dev/null; rc=$?
  [ "$rc" -eq 1 ] || return 1
  grep -qF '"workspaces"' "$m" 2>/dev/null; rc=$?
  [ "$rc" -eq 1 ] || return 1
  # (P9, S4) pnpm: corepack takes the pnpm version from the nearest manifest
  # with a "packageManager" entry, workspace or not. Passed over only when a
  # package.json of the project chain (current folder to copy top) has one.
  if [ "$_HGP_PMGR" = 1 ]; then
    grep -qF '"packageManager"' "$m" 2>/dev/null; rc=$?
    [ "$rc" -le 1 ] || return 1
    if [ "$rc" -eq 0 ] && [ "${_HGP_PMCHAIN:-0}" != 1 ]; then _HGP_PMHIT="$m"; return 1; fi
  fi
  return 0
}

# Stop 4 for the parent of $TMP and every folder above it.
_hgp_check_tmp() {
  local t
  t="$(cd "$TMP" 2>/dev/null && pwd -P)" && [ -n "$t" ] || { _hgp_stop "internal: no temp folder for the project copy"; return 1; }
  _hgp_parent "$t"
  _hgp_scan_up "$_HGP_P" tmp
}

# npm stop 7: chain entries [0, $1) holding node_modules and no package.json.
_hgp_check_nm() {
  local i=0
  while [ "$i" -lt "$1" ]; do
    if _hgp_has "${_HGP_CHAIN[$i]}/node_modules" && ! _hgp_has "${_HGP_CHAIN[$i]}/package.json"; then
      _hgp_stop "a node_modules folder without a package.json (${_HGP_CHAIN[$i]}/node_modules) may make npm install there instead of in this project; not covered"
      return 1
    fi
    i=$((i + 1))
  done
}

# npm stop 7 without a project (re-review M2; probe R1 d): every folder from
# $1 up to /, the walk's boundary and $HOME included — npm looks that far up
# for a folder to install into.
_hgp_check_nm_up() {
  local d="$1" nm
  while :; do
    _hgp_join "$d" node_modules; nm="$_HGP_J"
    _hgp_join "$d" package.json
    if _hgp_has "$nm" && ! _hgp_has "$_HGP_J"; then
      _hgp_stop "a node_modules folder without a package.json ($nm) may make npm install there instead of in this project; not covered"
      return 1
    fi
    [ "$d" = / ] && return 0
    _hgp_parent "$d"; d="$_HGP_P"
  done
}

# Copy one real file (relative to the copy top) into the copy, regular files
# only; records it for the checksum listing.
_hgp_copy() {
  local rel="$1" src dst
  _hgp_join "$PROJ_TOP" "$rel"; src="$_HGP_J"; dst="$PROJ_COPY/$rel"
  if [ -L "$src" ]; then _hgp_linkstop "$rel"; return 1; fi
  if [ ! -f "$src" ]; then _hgp_stop "the project could not be copied: $rel is not a regular file"; return 1; fi
  case "$rel" in */*) mkdir -p "${dst%/*}" 2> "$_HGP_DIR/err" || {
    _hgp_stop "the project could not be copied: $(_hgp_firstline "$_HGP_DIR/err")"; return 1; } ;; esac
  cp "$src" "$dst" 2> "$_HGP_DIR/err" || {
    _hgp_stop "the project could not be copied: $(_hgp_firstline "$_HGP_DIR/err")"; return 1; }
  _HGP_FILES+=("$rel")
}

# yarn: the project's own Yarn next to a copied settings file in folder $1
# (relative, "." for the top). A link anywhere on that path stops the run.
_hgp_copy_releases() {
  local dir="$1" pre="" f n
  [ "$dir" = . ] || pre="$dir/"
  _hgp_join "$PROJ_TOP" "${pre}.yarn"
  if [ -L "$_HGP_J" ]; then _hgp_linkstop "${pre}.yarn"; return 1; fi
  [ -d "$_HGP_J" ] || return 0
  if [ -L "$_HGP_J/releases" ]; then _hgp_linkstop "${pre}.yarn/releases"; return 1; fi
  [ -d "$_HGP_J/releases" ] || return 0
  for f in "$_HGP_J"/releases/* "$_HGP_J"/releases/.[!.]*; do
    _hgp_has "$f" || continue
    n="${f##*/}"
    _hgp_copy "${pre}.yarn/releases/$n" || return 1   # stops on a link itself
  done
}

# A settings file of a folder above the copy top (absolute path $1, $2
# folders above the top) to the folder $2 levels above $PROJ_COPY. Yarn:
# plugins stop (stop 6) and the project's own Yarn next to it.
_hgp_copy_up() {
  local src="$1" j="$2" dst="$PROJ_COPY" i=0 sdir n f rc
  while [ "$i" -lt "$j" ]; do dst="${dst%/*}"; i=$((i + 1)); done
  n="${src##*/}"
  cp "$src" "$dst/$n" 2> "$_HGP_DIR/err" || {
    _hgp_stop "the project could not be copied: $(_hgp_firstline "$_HGP_DIR/err")"; return 1; }
  _HGP_UPFILES+=("$src")
  if [ "$n" = .yarnrc.yml ] && [ "$_HGP_SPECIAL" = yarn-plugins ]; then
    grep -q -E "(^|[^[:alnum:]_-])[\"']?plugins[\"']?[[:space:]]*:" "$dst/$n"; rc=$?
    [ "$rc" -eq 0 ] && { _hgp_stop "this project changes resolution with $src (plugins); the check does not run project code"; return 1; }
    [ "$rc" -eq 1 ] || { _hgp_stop "the project could not be copied: $src could not be read"; return 1; }
  fi
  [ "$_HGP_RELEASES" = 1 ] || return 0
  case "$n" in .yarnrc|.yarnrc.yml) ;; *) return 0 ;; esac
  sdir="${src%/*}"                                  # "" for /
  case "$_HGP_UPREL" in *"<$sdir>"*) return 0 ;; esac
  _HGP_UPREL="$_HGP_UPREL<$sdir>"
  if [ -L "$sdir/.yarn" ]; then _hgp_linkstop "$sdir/.yarn"; return 1; fi
  [ -d "$sdir/.yarn" ] || return 0
  if [ -L "$sdir/.yarn/releases" ]; then _hgp_linkstop "$sdir/.yarn/releases"; return 1; fi
  [ -d "$sdir/.yarn/releases" ] || return 0
  for f in "$sdir"/.yarn/releases/* "$sdir"/.yarn/releases/.[!.]*; do
    _hgp_has "$f" || continue
    if [ -L "$f" ]; then _hgp_linkstop "$f"; return 1; fi
    if [ ! -f "$f" ]; then _hgp_stop "the project could not be copied: $f is not a regular file"; return 1; fi
    mkdir -p "$dst/.yarn/releases" && cp "$f" "$dst/.yarn/releases/${f##*/}" 2> "$_HGP_DIR/err" || {
      _hgp_stop "the project could not be copied: $(_hgp_firstline "$_HGP_DIR/err")"; return 1; }
    _HGP_UPFILES+=("$f")
  done
}

# _hgp_grep <file-rel> <grep args…> — runs grep -q on the copied file;
# 0 found, 1 not found, else a stop "could not be read".
_hgp_grep() {
  local rel="$1" rc; shift
  grep -q "$@" "$PROJ_COPY/$rel"; rc=$?
  [ "$rc" -le 1 ] && return "$rc"
  _hgp_stop "the project could not be copied: $rel could not be read"; return 2
}

# Content stops on every copied file (D§4.1 stops 6, 9, 10).
_hgp_content() {
  local rel b rc out act hint="the check does not run build code. To look at the project as it is: hiveguard scan"
  case "$_HGP_SPECIAL" in
    composer-repos)
      command -v jq >/dev/null 2>&1 || { _hgp_stop "jq is not installed"; return 1; }
      out="$(jq -r '.repositories // empty
          | (if type == "array" or type == "object" then .[] else empty end)
          | select(type == "object")
          | select(((.type // "") | tostring | ascii_downcase) as $t | $t == "path" or $t == "artifact")
          | ((.url // "(no url)") | tostring)' "$PROJ_COPY/composer.json" 2> "$_HGP_DIR/jq.err")"
      rc=$?
      if [ "$rc" -ne 0 ]; then
        _hgp_stop "the project could not be copied: composer.json could not be read ($(_hgp_firstline "$_HGP_DIR/jq.err"))"
        return 1
      fi
      if [ -n "$out" ]; then
        _hgp_stop "this project takes packages from a local folder (${out%%$'\n'*}); the check copies only composer.json and composer.lock"
        return 1
      fi
      if [ -f "$PROJ_COPY/composer.lock" ]; then
        jq '((.packages // []) + (."packages-dev" // [])) | length' "$PROJ_COPY/composer.lock" > /dev/null 2> "$_HGP_DIR/jq.err" || {
          _hgp_stop "the project could not be copied: composer.lock could not be read ($(_hgp_firstline "$_HGP_DIR/jq.err"))"
          return 1; }
      fi
      # Stop 12: config.lock switched off.
      jq -e '.config.lock == false or .config.lock == "false"' "$PROJ_COPY/composer.json" > /dev/null 2> "$_HGP_DIR/jq.err"
      rc=$?
      if [ "$rc" -eq 0 ]; then
        _hgp_stop "this project tells Composer not to write a lockfile (config.lock in composer.json); the check has no tree to read"
        return 1
      fi
      [ "$rc" -eq 1 ] || { _hgp_stop "the project could not be copied: composer.json could not be read ($(_hgp_firstline "$_HGP_DIR/jq.err"))"; return 1; }
      return 0 ;;
  esac
  for rel in "${_HGP_FILES[@]+"${_HGP_FILES[@]}"}"; do
    b="${rel##*/}"
    case "$_HGP_SPECIAL:$b" in
      yarn-plugins:.yarnrc.yml)
        _hgp_grep "$rel" -E "(^|[^[:alnum:]_-])[\"']?plugins[\"']?[[:space:]]*:"; rc=$?
        [ "$rc" -eq 0 ] && { _hgp_stop "this project changes resolution with $rel (plugins); the check does not run project code"; return 1; }
        [ "$rc" -eq 1 ] || return 1 ;;
      pnpm-hook:.npmrc|pnpm-hook:pnpm-workspace.yaml|pnpm-hook:package.json)
        # Lines whose first non-blank character is # or ; are comments
        # (.npmrc, pnpm-workspace.yaml; package.json has none). The word
        # test also matches a quoted key ("pnpmfile": / 'pnpmfile':).
        if [ "$b" = package.json ]; then
          act="$PROJ_COPY/$rel"
        else
          act="$_HGP_DIR/active"
          grep -Ev '^[[:space:]]*[#;]' "$PROJ_COPY/$rel" > "$act"; rc=$?
          [ "$rc" -le 1 ] || { _hgp_stop "the project could not be copied: $rel could not be read"; return 1; }
        fi
        if [ "$b" != package.json ]; then
          grep -Eiq 'pnpmfile' "$act"; rc=$?
          [ "$rc" -le 1 ] || { _hgp_stop "the project could not be copied: $rel could not be read"; return 1; }
          [ "$rc" -eq 0 ] && { _hgp_stop "this project names a pnpm hook file in $rel (pnpmfile); the check does not run project code"; return 1; }
        fi
        # (re-review M3c; kept after probe P9, S3) configuration
        # dependencies can load a hook file without the word pnpmfile —
        # the same class as the hook-file stop.
        if [ "$b" != .npmrc ]; then
          grep -Eiq 'configDependencies' "$act"; rc=$?
          [ "$rc" -le 1 ] || { _hgp_stop "the project could not be copied: $rel could not be read"; return 1; }
          [ "$rc" -eq 0 ] && { _hgp_stop "this project loads configuration dependencies in $rel (configDependencies); the check does not run project code"; return 1; }
        fi
        # (re-review L3) A key written with an escape (YAML: backslash x, u,
        # U in a double-quoted key; JSON: backslash u) hides both words.
        case "$b" in
          pnpm-workspace.yaml) grep -q '[\][xuU]' "$act"; rc=$? ;;
          package.json)        grep -q '[\]u' "$act"; rc=$? ;;
          *)                   rc=1 ;;
        esac
        [ "$rc" -le 1 ] || { _hgp_stop "the project could not be copied: $rel could not be read"; return 1; }
        if [ "$rc" -eq 0 ]; then
          _hgp_stop "$rel writes text with escaped characters; the check cannot rule out that it names a pnpm hook file or configDependencies that way"
          return 1
        fi ;;
      uv-meta:pyproject.toml)
        _hgp_join "$PROJ_TOP" "$rel"
        _hgp_grep "$rel" -E "dynamic[\"']?[[:space:]]*="; rc=$?
        [ "$rc" -eq 0 ] && { _hgp_stop "this project computes its own metadata at build time ('dynamic' in $_HGP_J); uv would have to run the project's build to resolve it" "$hint"; return 1; }
        [ "$rc" -eq 1 ] || return 1
        _hgp_grep "$rel" -E '\\[uUx]'; rc=$?
        [ "$rc" -eq 0 ] && { _hgp_stop "$_HGP_J writes text with escaped characters; the check cannot rule out that it declares 'dynamic' that way" "$hint"; return 1; }
        [ "$rc" -eq 1 ] || return 1 ;;
        # (P8, R5 d: the stop for a file without a project table is lifted;
        # uv's --no-build refuses such a project itself.)
      bun-save:bunfig.toml)
        # Stop 12: save = false on a line that is not a comment.
        grep -Ev '^[[:space:]]*#' "$PROJ_COPY/$rel" > "$_HGP_DIR/active"; rc=$?
        [ "$rc" -le 1 ] || { _hgp_stop "the project could not be copied: $rel could not be read"; return 1; }
        # (re-review L3) the key may be quoted: "save" = false, 'save' = false.
        if grep -Eq "(^|[^A-Za-z0-9_])[\"']?save[\"']?[[:space:]]*=[[:space:]]*false" "$_HGP_DIR/active"; then
          _hgp_stop "this project tells bun not to write a lockfile (save = false in $rel); the check has no tree to read"
          return 1
        fi ;;
    esac
  done
  return 0
}

# Does chain folder $1 (absolute) declare a workspace? Reads the copy.
_hgp_declares() {
  local rel="${1#"$PROJ_TOP"}" pre rc
  rel="${rel#/}"; pre=""; [ -n "$rel" ] && pre="$rel/"
  case "$_HGP_DECL" in
    json-workspaces) [ -f "$PROJ_COPY/${pre}package.json" ] || return 1
      _hgp_grep "${pre}package.json" -F '"workspaces"'; rc=$?; [ "$rc" -le 1 ] || return 2
      [ "$rc" -eq 0 ] && return 0
      # (re-review M1) a backslash-u escape anywhere may spell the key: errs
      # toward "declares".
      _hgp_grep "${pre}package.json" '[\]u'; rc=$?; [ "$rc" -le 1 ] || return 2; return "$rc" ;;
    ws-file) [ -f "$PROJ_COPY/${pre}pnpm-workspace.yaml" ] ;;
    toml-workspace) [ -f "$PROJ_COPY/${pre}pyproject.toml" ] || return 1
      _hgp_grep "${pre}pyproject.toml" workspace; rc=$?; [ "$rc" -le 1 ] || return 2; return "$rc" ;;
    *) return 1 ;;
  esac
}

# ---------------------------------------------------------------------------
# hg_project_prepare <manager>
# ---------------------------------------------------------------------------
hg_project_prepare() {
  local mgr="${1:-}" cwd i j k n f rel b rc pkg_i=-1 top_i=-1 max names=() prune=() hits=() mans=0 rdirs="" d s p r
  local ups=() upj=() cr cs cpath conv=() refs out
  _hgp_reset
  _hgp_table "$mgr" || { _hgp_stop "internal: no project rules for '$mgr'"; return 1; }
  _hgp_tmpok || { _hgp_stop "internal: no temp folder for the project copy"; return 1; }
  [ -n "${HG_CWD:-}" ] && cwd="$(cd "$HG_CWD" 2>/dev/null && pwd -P)" && [ -n "$cwd" ] || {
    _hgp_stop "internal: the current folder could not be read"; return 1; }
  max="${HIVEGUARD_ADD_MAX_MANIFESTS:-2000}"
  case "$max" in ''|*[!0-9]*) max=2000 ;; esac
  _hgp_home
  _HGP_DIR="$TMP/$mgr"

  if [ "$_HGP_FOLDER" = current ]; then
    # Composer (H3): the current folder is tested directly, $HOME included.
    if ! _hgp_has "$cwd/$_HGP_MAN"; then
      _hgp_check_tmp || return 1
      PROJ_MODE=none; return 0
    fi
    _HGP_CHAIN=("$cwd"); pkg_i=0; top_i=0
  else
    # The walk and the package folder.
    _hgp_walk "$cwd"
    n=${#_HGP_CHAIN[@]}
    i=0
    while [ "$i" -lt "$n" ]; do
      if _hgp_has "${_HGP_CHAIN[$i]}/$_HGP_MAN"; then pkg_i=$i; break; fi
      i=$((i + 1))
    done

    # Outside a project (stop 3, npm stop 7, stop 14, stop 4).
    if [ "$pkg_i" -lt 0 ]; then
      _hgp_scan_up "$cwd" none || return 1
      if [ "$mgr" = npm ]; then _hgp_check_nm_up "$cwd" || return 1; fi
      if [ "$_HGP_ENV" = 1 ]; then _hgp_env "" "" "$cwd" || return 1; fi
      _hgp_check_tmp || return 1
      PROJ_MODE=none
      return 0
    fi

    # The copy top: the highest folder from the package folder to the
    # boundary holding the manifest, a watched lockfile or the workspace file.
    top_i=$pkg_i; i=$pkg_i
    while [ "$i" -lt "$n" ]; do
      for f in $_HGP_MARKERS; do
        if _hgp_has "${_HGP_CHAIN[$i]}/$f"; then top_i=$i; break; fi
      done
      i=$((i + 1))
    done
    [ "${_HGP_CHAIN[$top_i]}" != / ] || { _hgp_stop "the project could not be copied: / is not copied"; return 1; }
    # pnpm (P9, S4): does a package.json of the chain, current folder to copy
    # top, carry its own "packageManager" entry? Unreadable = no (errs toward
    # the stop).
    if [ "$_HGP_PMGR" = 1 ]; then
      i=0
      while [ "$i" -le "$top_i" ]; do
        _hgp_join "${_HGP_CHAIN[$i]}" package.json
        if [ ! -L "$_HGP_J" ] && [ -f "$_HGP_J" ] && grep -qF '"packageManager"' "$_HGP_J" 2>/dev/null; then
          _HGP_PMCHAIN=1; break
        fi
        i=$((i + 1))
      done
    fi

    # Stop 1 above the top; npm stop 7 below the package folder.
    _hgp_parent "${_HGP_CHAIN[$top_i]}"
    _hgp_scan_up "$_HGP_P" project || return 1
    if [ "$mgr" = npm ]; then _hgp_check_nm "$pkg_i" || return 1; fi
  fi
  PROJ_TOP="${_HGP_CHAIN[$top_i]}"
  rel="${_HGP_CHAIN[$pkg_i]#"$PROJ_TOP"}"; rel="${rel#/}"; PROJ_PKG="${rel:-.}"
  # Stop 4: above hiveguard's temporary folder.
  _hgp_check_tmp || return 1

  # Stop 2 after P8 (yarn, uv): the settings files of the folders above the
  # top, found now and copied above the copy. k = levels of the highest one.
  ups=(); upj=(); k=0
  if [ "$_HGP_FOLDER" = nearest ] && [ -n "$_HGP_ABOVESET" ]; then
    d="$PROJ_TOP"; j=0
    while [ "$d" != / ]; do
      _hgp_parent "$d"; d="$_HGP_P"; j=$((j + 1))
      for f in $_HGP_ABOVESET; do
        if [ "$d" = "$_HGP_HOME" ] && _hgp_in "$f" "$_HGP_USERSET"; then continue; fi
        _hgp_join "$d" "$f"
        _hgp_has "$_HGP_J" || continue
        if [ -L "$_HGP_J" ]; then _hgp_stop "the project could not be copied: $_HGP_J is a symbolic link"; return 1; fi
        if [ ! -f "$_HGP_J" ]; then _hgp_stop "the project could not be copied: $_HGP_J is not a regular file"; return 1; fi
        ups+=("$_HGP_J"); upj+=("$j"); k=$j
      done
    done
  fi

  # The copy folder: $TMP/<manager>/proj, or with files above it
  # $TMP/<manager>/up/ + (k-1) x u/ + proj.
  for p in "$_HGP_DIR/proj" "$_HGP_DIR/up"; do
    if _hgp_has "$p"; then _hgp_stop "internal: $p exists before the copy"; return 1; fi
  done
  if [ "$k" -gt 0 ]; then
    PROJ_COPY="$_HGP_DIR/up"; i=1
    while [ "$i" -lt "$k" ]; do PROJ_COPY="$PROJ_COPY/u"; i=$((i + 1)); done
    PROJ_COPY="$PROJ_COPY/proj"
  else
    PROJ_COPY="$_HGP_DIR/proj"
  fi
  mkdir -p "$PROJ_COPY" || { _hgp_stop "internal: the copy folder could not be made"; return 1; }
  _HGP_FILES=(); _HGP_UPFILES=(); _HGP_UPREL=""
  i=0
  while [ "$i" -lt "${#ups[@]}" ]; do
    _hgp_copy_up "${ups[$i]}" "${upj[$i]}" || return 1
    i=$((i + 1))
  done

  if [ "$_HGP_FOLDER" = current ]; then
    _hgp_copy "$_HGP_MAN" || return 1
    for f in $_HGP_WATCH; do
      if _hgp_has "$PROJ_TOP/$f"; then _hgp_copy "$f" || return 1; fi
    done
  else
    # One search of the copy area, without -type f, so that links and odd
    # file types are seen. Not entering node_modules, .git, .venv.
    prune=( \( -name node_modules -o -name .git -o -name .venv \) -prune )
    names=( \( -name "$_HGP_MAN" )
    for f in $_HGP_SET $_HGP_WS $_HGP_WATCH $_HGP_STOPS $_HGP_EXTRA; do names+=( -o -name "$f" ); done
    names+=( \) )
    find "$PROJ_TOP" "${prune[@]}" -o "${names[@]}" -print0 > "$_HGP_DIR/hits" 2> "$_HGP_DIR/find.err"
    rc=$?
    if [ "$rc" -ne 0 ] || [ -s "$_HGP_DIR/find.err" ]; then
      _hgp_stop "the project could not be copied: $(_hgp_firstline "$_HGP_DIR/find.err")"; return 1
    fi
    while IFS= read -r -d '' f; do hits+=("$f"); done < "$_HGP_DIR/hits"
    for f in "${hits[@]+"${hits[@]}"}"; do
      [ "${f##*/}" = "$_HGP_MAN" ] && mans=$((mans + 1))
    done
    if [ "$mans" -gt "$max" ]; then
      _hgp_stop "the project has more than $max $_HGP_MAN files; not covered"; return 1
    fi
    # Per hit: a link (stop 5), not a regular file, a stop file (stop 6).
    for f in "${hits[@]+"${hits[@]}"}"; do
      rel="${f#"$PROJ_TOP"/}"; b="${f##*/}"
      case "$rel" in *$'\n'*|*$'\t'*)
        _hgp_stop "the project could not be copied: a file name below $PROJ_TOP holds a line break or a tab"; return 1 ;; esac
      if [ -L "$f" ]; then _hgp_linkstop "$rel"; return 1; fi
      if [ ! -f "$f" ]; then _hgp_stop "the project could not be copied: $rel is not a regular file"; return 1; fi
      if _hgp_in "$b" "$_HGP_STOPS"; then
        _hgp_stop "this project changes resolution with $rel; the check does not run project code"; return 1
      fi
    done
    # Stop 5, second pass: from every symbolic link to a folder, the same
    # search following links. Anything found lies behind a link. (BSD find -L
    # over the whole area passes a link loop by silently, so each linked
    # folder is searched from the link itself.)
    find "$PROJ_TOP" "${prune[@]}" -o -type l -print0 > "$_HGP_DIR/links" 2> "$_HGP_DIR/find.err"
    rc=$?
    if [ "$rc" -ne 0 ] || [ -s "$_HGP_DIR/find.err" ]; then
      _hgp_stop "the project could not be copied: $(_hgp_firstline "$_HGP_DIR/find.err")"; return 1
    fi
    while IFS= read -r -d '' f; do
      [ -d "$f" ] || continue
      rel="${f#"$PROJ_TOP"/}"
      find -L "$f" "${prune[@]}" -o "${names[@]}" -print -quit > "$_HGP_DIR/behind" 2> "$_HGP_DIR/find.err"
      rc=$?
      if [ "$rc" -ne 0 ] || [ -s "$_HGP_DIR/find.err" ]; then _hgp_linkstop "$rel"; return 1; fi
      if [ -s "$_HGP_DIR/behind" ]; then
        r="$(_hgp_firstline "$_HGP_DIR/behind")"; _hgp_linkstop "${r#"$PROJ_TOP"/}"; return 1
      fi
    done < "$_HGP_DIR/links"
    # Stop 14 (bun): .env files from the current folder up to the copy top,
    # against BUN_CONFIG_/NPM_CONFIG_ and the names the project's bunfig.toml
    # and .npmrc use. Before anything of the project is copied; the hits are
    # checked regular files by now. No .env name is on any copy list.
    if [ "$_HGP_ENV" = 1 ]; then
      refs=""
      for f in "${hits[@]+"${hits[@]}"}"; do
        case "${f##*/}" in bunfig.toml|.npmrc) ;; *) continue ;; esac
        out="$(grep -Eo '[$][{]?[A-Za-z_][A-Za-z0-9_]*' "$f")"; rc=$?
        [ "$rc" -le 1 ] || { _hgp_stop "the project could not be copied: ${f#"$PROJ_TOP"/} could not be read"; return 1; }
        for r in $out; do
          r="${r#\$}"; r="${r#\{}"
          _hgp_in "$r" "$refs" || refs="$refs $r"
        done
      done
      _hgp_env "$PROJ_TOP" "$refs" "${_HGP_CHAIN[@]:0:$((top_i + 1))}" || return 1
    fi
    # The copy, relative paths kept.
    for f in "${hits[@]+"${hits[@]}"}"; do
      rel="${f#"$PROJ_TOP"/}"; b="${f##*/}"
      if _hgp_in "$b" "$_HGP_EXTRA"; then
        if [ "$mgr" = bun ]; then
          # bun (P9, S1): converted only where the folder has no bun lockfile.
          _hgp_has "${f%/*}/bun.lock" && continue
          _hgp_has "${f%/*}/bun.lockb" && continue
          if [ "$b" = pnpm-lock.yaml ] && _hgp_has "${f%/*}/pnpm-workspace.yaml"; then
            _hgp_dirof "$rel"; r="pnpm-workspace.yaml"; [ "$_HGP_D" = . ] || r="$_HGP_D/$r"
            _hgp_stop "a pnpm workspace ($r) without a bun.lock: bun would convert it, and the check does not copy that file; not covered"
            return 1
          fi
          conv+=("$rel")
        else
          # npm: yarn.lock is a version hint only where no npm lockfile is.
          _hgp_has "${f%/*}/npm-shrinkwrap.json" && continue
          _hgp_has "${f%/*}/package-lock.json" && continue
        fi
      fi
      _hgp_copy "$rel" || return 1
      if [ "$_HGP_RELEASES" = 1 ]; then
        case "$b" in .yarnrc|.yarnrc.yml)
          _hgp_dirof "$rel"
          case "$rdirs" in *"<$_HGP_D>"*) ;; *)
            rdirs="$rdirs<$_HGP_D>"; _hgp_copy_releases "$_HGP_D" || return 1 ;; esac ;;
        esac
      fi
    done
    # The package folder's manifest must be in the copy (it is not when the
    # current folder lies inside a pruned folder such as node_modules).
    rel=""; [ "$PROJ_PKG" = . ] || rel="$PROJ_PKG/"
    if [ ! -f "$PROJ_COPY/$rel$_HGP_MAN" ]; then
      _hgp_stop "the project could not be copied: $rel$_HGP_MAN lies in a folder the check does not copy"
      return 1
    fi
    # (re-review L4) The current folder inside a folder the search does not
    # enter, below the package folder (p/node_modules/.bin): the test above
    # does not see it, and making the working folder would create
    # node_modules (or .venv) in the copy.
    cr="${cwd#"$PROJ_TOP"}"; cr="${cr#/}"; cpath=""
    while [ -n "$cr" ]; do
      cs="${cr%%/*}"; cpath="${cpath:+$cpath/}$cs"
      case "$cs" in node_modules|.git|.venv)
        _hgp_stop "the project could not be copied: the current folder lies in $cpath, which the check does not copy"
        return 1 ;;
      esac
      case "$cr" in */*) cr="${cr#*/}" ;; *) cr="" ;; esac
    done
  fi

  # Content stops, read from the copied files before any manager starts.
  _hgp_content || return 1

  # Candidates: the package folder, and every folder above it up to the top
  # that declares a workspace.
  PROJ_CANDS="$PROJ_PKG"
  i=$((pkg_i + 1))
  while [ "$i" -le "$top_i" ]; do
    _hgp_declares "${_HGP_CHAIN[$i]}"; rc=$?
    [ "$rc" -le 1 ] || return 1
    if [ "$rc" -eq 0 ]; then
      rel="${_HGP_CHAIN[$i]#"$PROJ_TOP"}"; rel="${rel#/}"
      PROJ_CANDS="$PROJ_CANDS"$'\n'"${rel:-.}"
    fi
    i=$((i + 1))
  done
  # bun stop 8: bun.lockb without bun.lock in a candidate folder.
  if [ "$mgr" = bun ]; then
    while IFS= read -r d; do
      p=""; [ "$d" = . ] || p="$d/"
      if [ -f "$PROJ_COPY/${p}bun.lockb" ] && [ ! -f "$PROJ_COPY/${p}bun.lock" ]; then
        _hgp_stop "this project's lockfile is the binary bun.lockb, which the scanner cannot read; not covered"
        return 1
      fi
    done <<EOF
$PROJ_CANDS
EOF
  fi
  # Stop 13 before the run (P9, S2): the package folder is the only
  # candidate, holds node_modules and none of the watched lockfiles — the
  # manager creates its lockfile there from the installed packages. Every
  # other layout is decided in the settle step, where the lockfile appears.
  if [ -n "$_HGP_NM13" ] && [ "$PROJ_CANDS" = "$PROJ_PKG" ]; then
    if [ "$PROJ_PKG" = . ]; then r="$PROJ_TOP"; else r="$PROJ_TOP/$PROJ_PKG"; fi
    if _hgp_has "$r/node_modules"; then
      s=0
      for f in $_HGP_WATCH; do _hgp_has "$r/$f" && s=1; done
      if [ "$s" = 0 ]; then _hgp_stop13 "$r" "$mgr"; return 1; fi
    fi
  fi

  # The record: every watched lockfile in the copy, its checksum, and a
  # second copy under $TMP/<manager>/pre/ — outside the manager's folder.
  : > "$_HGP_DIR/pre.sums" || { _hgp_stop "internal: the lockfile record could not be made"; return 1; }
  for rel in "${_HGP_FILES[@]+"${_HGP_FILES[@]}"}"; do
    _hgp_in "${rel##*/}" "$_HGP_WATCH" || continue
    _hgp_dirof "$rel"
    mkdir -p "$_HGP_DIR/pre/$_HGP_D" && cp "$PROJ_COPY/$rel" "$_HGP_DIR/pre/$rel" 2> "$_HGP_DIR/err" || {
      _hgp_stop "the project could not be copied: $(_hgp_firstline "$_HGP_DIR/err")"; return 1; }
    s="$(hg_sum "$PROJ_COPY/$rel")" || s=""
    p="$(hg_sum "$_HGP_DIR/pre/$rel")" || p=""
    r="$(hg_sum "$PROJ_TOP/$rel")" || r=""
    if [ -z "$s" ] || [ "$p" != "$s" ] || [ "$r" != "$s" ]; then
      _hgp_stop "internal: $rel in your project changed during the check"; return 1
    fi
    printf '%s %s\n' "$s" "$rel" >> "$_HGP_DIR/pre.sums"
  done
  # bun (P9, S1): the copied lockfiles of other managers, saved the same way
  # in a list of their own — never part of the settle comparison.
  : > "$_HGP_DIR/pre.conv" || { _hgp_stop "internal: the lockfile record could not be made"; return 1; }
  for rel in "${conv[@]+"${conv[@]}"}"; do
    _hgp_dirof "$rel"
    mkdir -p "$_HGP_DIR/pre/$_HGP_D" && cp "$PROJ_COPY/$rel" "$_HGP_DIR/pre/$rel" 2> "$_HGP_DIR/err" || {
      _hgp_stop "the project could not be copied: $(_hgp_firstline "$_HGP_DIR/err")"; return 1; }
    s="$(hg_sum "$PROJ_COPY/$rel")" || s=""
    p="$(hg_sum "$_HGP_DIR/pre/$rel")" || p=""
    r="$(hg_sum "$PROJ_TOP/$rel")" || r=""
    if [ -z "$s" ] || [ "$p" != "$s" ] || [ "$r" != "$s" ]; then
      _hgp_stop "internal: $rel in your project changed during the check"; return 1
    fi
    printf '%s %s\n' "$s" "$rel" >> "$_HGP_DIR/pre.conv"
  done
  # The package folder's manifest, for the settle step's "changed nothing" test.
  p=""; [ "$PROJ_PKG" = . ] || p="$PROJ_PKG/"
  mkdir -p "$_HGP_DIR/pre/$PROJ_PKG" && cp "$PROJ_COPY/$p$_HGP_MAN" "$_HGP_DIR/pre/$p$_HGP_MAN" 2> "$_HGP_DIR/err" || {
    _hgp_stop "the project could not be copied: $(_hgp_firstline "$_HGP_DIR/err")"; return 1; }

  # The checksum record of every real file that was copied, and what was
  # absent from the candidate folders and the current folder.
  PROJ_SUMS="$_HGP_DIR/real.sums"
  : > "$_HGP_DIR/real.list"
  # (files copied from above the top are listed by their absolute path)
  for rel in "${_HGP_FILES[@]+"${_HGP_FILES[@]}"}" "${_HGP_UPFILES[@]+"${_HGP_UPFILES[@]}"}"; do
    printf '%s\0' "$rel" >> "$_HGP_DIR/real.list"; done
  : > "$_HGP_DIR/real.absent"
  rel="${cwd#"$PROJ_TOP"}"; rel="${rel#/}"
  while IFS= read -r d; do
    p=""; [ "$d" = . ] || p="$d/"
    for f in $_HGP_APPEAR; do
      _hgp_has "$PROJ_TOP/$p$f" || printf '%s\n' "$p$f" >> "$_HGP_DIR/real.absent"
    done
  done <<EOF
$PROJ_CANDS
${rel:-.}
EOF
  (cd "$PROJ_TOP" && shasum -a 256 -- "${_HGP_FILES[@]}" "${_HGP_UPFILES[@]+"${_HGP_UPFILES[@]}"}") > "$PROJ_SUMS" 2> "$_HGP_DIR/err" || {
    PROJ_SUMS=""; _hgp_stop "the project could not be copied: $(_hgp_firstline "$_HGP_DIR/err")"; return 1; }
  printf '%s\n' "$PROJ_TOP" > "$_HGP_DIR/real.root"

  # The working folder: the copy's counterpart of the current folder,
  # created empty when no copied file lives there.
  if [ -n "$rel" ]; then PROJ_COPY_CWD="$PROJ_COPY/$rel"; else PROJ_COPY_CWD="$PROJ_COPY"; fi
  mkdir -p "$PROJ_COPY_CWD" || { _hgp_stop "internal: the working folder of the copy could not be made"; return 1; }

  PROJ_MODE=project
  _HGP_READY="$mgr"
  return 0
}

# ---------------------------------------------------------------------------
# hg_project_empty <manager> — "outside a project" (and node's -g): an empty
# throwaway project. Node managers get only hiveguard's own package.json
# (D§5.1); Composer an empty folder (D§5.7); uv has no such mode (D§5.3).
# ---------------------------------------------------------------------------
hg_project_empty() {
  local mgr="${1:-}"
  _hgp_reset
  _hgp_table "$mgr" || { _hgp_stop "internal: no project rules for '$mgr'"; return 1; }
  [ "$mgr" = uv ] && { _hgp_stop "internal: uv has no empty-project mode"; return 1; }
  _hgp_tmpok || { _hgp_stop "internal: no temp folder for the project copy"; return 1; }
  _hgp_home
  _hgp_check_tmp || return 1
  _HGP_DIR="$TMP/$mgr"
  PROJ_COPY="$_HGP_DIR/proj"
  if _hgp_has "$PROJ_COPY"; then _hgp_stop "internal: $PROJ_COPY exists before the copy"; return 1; fi
  mkdir -p "$PROJ_COPY" || { _hgp_stop "internal: the empty project could not be made"; return 1; }
  case "$mgr" in
    npm|pnpm|yarn|bun)
      printf '%s\n' '{"name":"hiveguard-resolve","private":true}' > "$PROJ_COPY/package.json" || {
        _hgp_stop "internal: the empty project could not be made"; return 1; } ;;
  esac
  : > "$_HGP_DIR/pre.sums" && : > "$_HGP_DIR/pre.conv" || { _hgp_stop "internal: the empty project could not be made"; return 1; }
  PROJ_COPY_CWD="$PROJ_COPY"
  PROJ_CANDS=.
  PROJ_MODE=none
  _HGP_READY="$mgr"
  return 0
}

# ---------------------------------------------------------------------------
# hg_project_settle <manager> — directly after the manager reported success,
# before anything in the copy is read: which lockfile did it write? (D§4.1,
# the settle table.)
# ---------------------------------------------------------------------------
hg_project_settle() {
  local mgr="${1:-}" f rel line sum lsum old changed=() watch=() bname n rc d keep=1 pkg p same=1 nochange=""
  local isnew=1 c mig="" migs=0 migrel=""
  PROJ_NOCHANGE=""; PROJ_MIGRATED_FROM=""
  _hgp_tmpok || { _hgp_stop "internal: no temp folder for the project copy"; return 1; }
  if [ "${PROJ_SETTLED:-}" = 1 ]; then _hgp_stop "internal: the lockfile was already settled"; return 1; fi
  if [ -z "${_HGP_READY:-}" ] || [ "$_HGP_READY" != "$mgr" ] || [ -z "${PROJ_COPY:-}" ] \
     || [ ! -d "$PROJ_COPY" ] || [ ! -f "${_HGP_DIR:-/nonexistent}/pre.sums" ]; then
    _hgp_stop "internal: settle without a project copy for '$mgr'"; return 1
  fi
  _hgp_table "$mgr" || { _hgp_stop "internal: no project rules for '$mgr'"; return 1; }

  # A recorded lockfile that is gone.
  while IFS= read -r line; do
    rel="${line:65}"
    if ! _hgp_has "$PROJ_COPY/$rel"; then
      _hgp_stop "internal: a lockfile disappeared from the copy ($rel)"; return 1
    fi
  done < "$_HGP_DIR/pre.sums"

  # The watched names now in the copy, not entering node_modules.
  for n in $_HGP_WATCH; do
    if [ "${#watch[@]}" -eq 0 ]; then watch=( \( -name "$n" ); else watch+=( -o -name "$n" ); fi
  done
  watch+=( \) )
  find "$PROJ_COPY" -name node_modules -prune -o "${watch[@]}" -print0 > "$_HGP_DIR/after" 2> "$_HGP_DIR/find.err"
  rc=$?
  if [ "$rc" -ne 0 ] || [ -s "$_HGP_DIR/find.err" ]; then
    _hgp_stop "internal: the copy could not be read ($(_hgp_firstline "$_HGP_DIR/find.err"))"; return 1
  fi
  while IFS= read -r -d '' f; do
    rel="${f#"$PROJ_COPY"/}"
    if [ -L "$f" ] || [ ! -f "$f" ]; then _hgp_stop "internal: $rel in the copy is not a regular file"; return 1; fi
    sum="$(hg_sum "$f")" && [ -n "$sum" ] || { _hgp_stop "internal: $rel in the copy could not be read"; return 1; }
    old=""
    while IFS= read -r line; do
      if [ "${line:65}" = "$rel" ]; then old="${line:0:64}"; break; fi
    done < "$_HGP_DIR/pre.sums"
    [ "$sum" = "$old" ] || changed+=("$rel")
  done < "$_HGP_DIR/after"

  if [ "${#changed[@]}" -eq 0 ]; then
    # No lockfile changed (P8, R7): did the manifest of the package folder?
    pkg="${PROJ_PKG:-.}"; p=""; [ "$pkg" = . ] || p="$pkg/"
    # (no project: hiveguard's own empty folder; no manifest test, the
    # refusal below applies)
    if [ "$PROJ_MODE" = project ]; then
      _hgp_samefile "$PROJ_COPY/$p$_HGP_MAN" "$_HGP_DIR/pre/$p$_HGP_MAN" || same=0
    fi
    if [ "$same" = 0 ]; then
      _hgp_stop "$mgr changed $_HGP_MAN and wrote no lockfile; the check cannot tell what this add would install" \
        "a setting may be telling $mgr not to write a lockfile"
      return 1
    fi
    # Unchanged: accepted only when the package folder is the only candidate
    # and exactly one watched lockfile was recorded in it.
    n=0; rel=""
    if [ "$PROJ_MODE" = project ] && [ "$PROJ_CANDS" = "$pkg" ]; then
      while IFS= read -r line; do
        _hgp_dirof "${line:65}"
        if [ "$_HGP_D" = "$pkg" ]; then n=$((n + 1)); rel="${line:65}"; fi
      done < "$_HGP_DIR/pre.sums"
    fi
    if [ "$n" != 1 ]; then
      # The hint speaks of "the project": not given without one (re-review;
      # D§4.1 settle table, plan test 54).
      if [ "$PROJ_MODE" = project ]; then
        _hgp_stop "$mgr reported success but did not change a lockfile; there is no tree from this add to check" \
          "if everything you named is already in the project there is nothing to add. To look at the project as it is: hiveguard scan"
      else
        _hgp_stop "$mgr reported success but did not change a lockfile; there is no tree from this add to check"
      fi
      return 1
    fi
    nochange=1
    changed=("$rel")
  fi
  if [ "${#changed[@]}" -gt 1 ]; then
    n="${changed[0]}"; f=1
    while [ "$f" -lt "${#changed[@]}" ]; do n="$n, ${changed[$f]}"; f=$((f + 1)); done
    _hgp_stop "$mgr changed more than one lockfile ($n); the check cannot tell which tree gets installed"
    return 1
  fi
  rel="${changed[0]}"; bname="${rel##*/}"
  if [ "$bname" = bun.lockb ]; then
    _hgp_stop "this project's lockfile is the binary bun.lockb, which the scanner cannot read; not covered"
    return 1
  fi
  _hgp_dirof "$rel"; d="$_HGP_D"
  case $'\n'"$PROJ_CANDS"$'\n' in
    *$'\n'"$d"$'\n'*) ;;
    *) _hgp_stop "$mgr wrote its lockfile to $rel, not where this folder's project keeps it; the check cannot tell which project the package goes into"
       return 1 ;;
  esac

  # Is the lockfile new (no pre-run record)?
  while IFS= read -r line; do
    if [ "${line:65}" = "$rel" ]; then isnew=0; break; fi
  done < "$_HGP_DIR/pre.sums"

  # Stop 13 in the settle step (P9, S2; project mode): a new lockfile, and
  # installed packages in its real folder or a candidate folder below it.
  if [ "$PROJ_MODE" = project ] && [ -n "$_HGP_NM13" ] && [ "$isnew" = 1 ] && [ -z "$nochange" ]; then
    _hgp_home
    while IFS= read -r c; do
      [ -n "$c" ] || continue
      if [ "$d" = . ] || [ "$c" = "$d" ]; then :; else case "$c" in "$d"/*) ;; *) continue ;; esac; fi
      if [ "$c" = . ]; then p="$PROJ_TOP"; else p="$PROJ_TOP/$c"; fi
      if _hgp_has "$p/node_modules"; then _hgp_stop13 "$p" "$mgr"; return 1; fi
    done <<EOF
$d
$PROJ_CANDS
EOF
  fi

  # bun (P9, S1): a new bun.lock in a folder whose other-manager lockfiles
  # were copied. Their names; exactly one → its pre-run copy is the baseline.
  if [ "$mgr" = bun ] && [ "$bname" = bun.lock ] && [ "$isnew" = 1 ] && [ -z "$nochange" ]; then
    if [ ! -f "$_HGP_DIR/pre.conv" ]; then _hgp_stop "internal: the lockfile record could not be read"; return 1; fi
    while IFS= read -r line; do
      _hgp_dirof "${line:65}"
      [ "$_HGP_D" = "$d" ] || continue
      migrel="${line:65}"; old="${line:0:64}"
      mig="${mig:+$mig }${migrel##*/}"; migs=$((migs + 1))
    done < "$_HGP_DIR/pre.conv"
  fi

  # (re-review L2) The settled lockfile's checksum: hg_project_verify refuses
  # when it changes afterwards (a settle called before the manager ran).
  if [ -L "$PROJ_COPY/$rel" ] || [ ! -f "$PROJ_COPY/$rel" ]; then
    _hgp_stop "internal: $rel in the copy is not a regular file"; return 1
  fi
  lsum="$(hg_sum "$PROJ_COPY/$rel")" && [ -n "$lsum" ] || {
    _hgp_stop "internal: $rel in the copy could not be read"; return 1; }
  PROJ_NEW_LOCK="$PROJ_COPY/$rel"
  PROJ_LOCK_NAME="$bname"
  PROJ_ROOT=""
  if [ "$PROJ_MODE" = project ]; then
    if [ "$d" = . ]; then PROJ_ROOT="$PROJ_TOP"; else PROJ_ROOT="$PROJ_TOP/$d"; fi
  fi
  PROJ_BASE=""; PROJ_BASE_SUM=""
  if [ -f "$_HGP_DIR/pre/$rel" ]; then
    old=""
    while IFS= read -r line; do
      if [ "${line:65}" = "$rel" ]; then old="${line:0:64}"; break; fi
    done < "$_HGP_DIR/pre.sums"
    if [ "$mgr" = composer ]; then
      command -v jq >/dev/null 2>&1 || { _hgp_stop "jq is not installed"; return 1; }
      n="$(jq '((.packages // []) + (."packages-dev" // [])) | length' "$_HGP_DIR/pre/$rel" 2> "$_HGP_DIR/jq.err")" || {
        _hgp_stop "internal: the saved lockfile could not be read ($(_hgp_firstline "$_HGP_DIR/jq.err"))"; return 1; }
      case "$n" in ''|*[!0-9]*|0) keep=0 ;; esac
    fi
    if [ "$keep" = 1 ]; then
      [ "$bname" = npm-shrinkwrap.json ] && bname=package-lock.json
      mkdir -p "$_HGP_DIR/before" && cp "$_HGP_DIR/pre/$rel" "$_HGP_DIR/before/$bname" 2> "$_HGP_DIR/err" || {
        _hgp_stop "internal: the saved lockfile could not be copied ($(_hgp_firstline "$_HGP_DIR/err"))"; return 1; }
      sum="$(hg_sum "$_HGP_DIR/before/$bname")" || sum=""
      if [ -z "$old" ] || [ "$sum" != "$old" ]; then
        _hgp_stop "internal: the saved lockfile does not match its record"; return 1
      fi
      PROJ_BASE="$_HGP_DIR/before/$bname"
      PROJ_BASE_SUM="$sum"
    fi
  elif [ "$migs" = 1 ]; then
    # The single converted lockfile, from its pre-run copy, under its own name.
    f="${migrel##*/}"
    mkdir -p "$_HGP_DIR/before" && cp "$_HGP_DIR/pre/$migrel" "$_HGP_DIR/before/$f" 2> "$_HGP_DIR/err" || {
      _hgp_stop "internal: the saved lockfile could not be copied ($(_hgp_firstline "$_HGP_DIR/err"))"; return 1; }
    sum="$(hg_sum "$_HGP_DIR/before/$f")" || sum=""
    if [ -z "$old" ] || [ "$sum" != "$old" ]; then
      _hgp_stop "internal: the saved lockfile does not match its record"; return 1
    fi
    PROJ_BASE="$_HGP_DIR/before/$f"
    PROJ_BASE_SUM="$sum"
  fi
  _HGP_LOCK_SUM="$lsum"
  PROJ_MIGRATED_FROM="$mig"
  PROJ_NOCHANGE="$nochange"
  PROJ_SETTLED=1
  return 0
}

# Is the manifest $1 (in the copy) the same as $2 (its pre-run copy)? Byte for
# byte, or after removing the white space and every comma directly before ]
# or } OUTSIDE strings (re-review L1: "1.0.0 - 2.0.0" is not "1.0.0-2.0.0").
# A missing or odd file on either side, or a failed read = changed (1).
_hgp_samefile() {
  if [ -L "$1" ] || [ ! -f "$1" ] || [ -L "$2" ] || [ ! -f "$2" ]; then return 1; fi
  cmp -s "$1" "$2" && return 0
  _hgp_norm "$1" > "$_HGP_DIR/same.a" || return 1
  _hgp_norm "$2" > "$_HGP_DIR/same.b" || return 1
  cmp -s "$_HGP_DIR/same.a" "$_HGP_DIR/same.b"
}

# _hgp_norm <file> — the manifest (JSON or TOML) without white space and
# trailing commas outside strings. Strings are kept byte for byte: "…" with
# backslash escapes, '…' (TOML literal), """…""" and '''…''' (multi-line,
# newlines kept). A TOML comment (# outside a string) is kept to the end of
# its line. Anything the lexer gets wrong keeps more text, i.e. errs toward
# "changed".
_hgp_norm() {
  LC_ALL=C awk -v q="'" '
    BEGIN { st = 0; pend = 0; dq = "\""; bs = "\\"; tdq = dq dq dq; tsq = q q q }
    {
      n = length($0); i = 1
      while (i <= n) {
        c = substr($0, i, 1)
        if (st == 0) {                                   # outside strings
          if (c == " " || c == "\t" || c == "\r" || c == "\f" || c == "\v") { i++; continue }
          if (c == "]" || c == "}") { pend = 0; printf "%s", c; i++; continue }
          if (pend) { printf ","; pend = 0 }
          if (c == ",") { pend = 1; i++; continue }
          if (c == "#") { printf "%s", substr($0, i); st = 5; break }
          if (substr($0, i, 3) == tdq) { st = 3; printf "%s", tdq; i += 3; continue }
          if (substr($0, i, 3) == tsq) { st = 4; printf "%s", tsq; i += 3; continue }
          if (c == dq) st = 1; else if (c == q) st = 2
          printf "%s", c; i++; continue
        }
        if (st == 1 || st == 3) {                        # "…" and """…"""
          if (c == bs) { printf "%s", substr($0, i, 2); i += 2; continue }
          if (st == 1 && c == dq) { st = 0; printf "%s", c; i++; continue }
          if (st == 3 && substr($0, i, 3) == tdq) { st = 0; printf "%s", tdq; i += 3; continue }
          printf "%s", c; i++; continue
        }
        if (st == 4 && substr($0, i, 3) == tsq) { st = 0; printf "%s", tsq; i += 3; continue }
        if (st == 2 && c == q) st = 0                    # '…' and '''…'''
        printf "%s", c; i++
      }
      if (st == 5) { st = 0; printf "\n" } else if (st != 0) printf "\n"
    }
    END { if (pend) printf "," }' "$1"
}

# ---------------------------------------------------------------------------
# hg_project_verify — called by safe-add after every successful resolve of a
# resolver that set PROJ_MODE: the settle step ran; in project mode the real
# project's copied files still have the checksums taken by prepare, and no
# lockfile or installed-packages folder appeared in it.
# ---------------------------------------------------------------------------
hg_project_verify() {
  local dir root files=() before=() f i rc s
  if [ "${PROJ_SETTLED:-}" != 1 ] || [ -z "${_HGP_LOCK_SUM:-}" ] || [ -z "${PROJ_NEW_LOCK:-}" ]; then
    _hgp_stop "internal: the resolver did not confirm where the lockfile was written"; return 1
  fi
  # (re-review L2) The lockfile the settle step named is still what it saw.
  s=""
  if [ ! -L "$PROJ_NEW_LOCK" ] && [ -f "$PROJ_NEW_LOCK" ]; then s="$(hg_sum "$PROJ_NEW_LOCK")" || s=""; fi
  if [ "$s" != "$_HGP_LOCK_SUM" ]; then
    _hgp_stop "internal: ${PROJ_NEW_LOCK#"${PROJ_COPY:-}"/} in the copy changed after it was settled"; return 1
  fi
  [ "${PROJ_MODE:-}" = none ] && return 0
  if [ "${PROJ_MODE:-}" != project ] || [ -z "${PROJ_SUMS:-}" ] || [ ! -f "$PROJ_SUMS" ]; then
    _hgp_stop "internal: the project's checksums were not recorded"; return 1
  fi
  dir="${PROJ_SUMS%/*}"
  root="$(_hgp_firstline "$dir/real.root")"
  [ -n "$root" ] && [ -f "$dir/real.list" ] && [ -f "$dir/real.absent" ] || {
    _hgp_stop "internal: the project's checksums were not recorded"; return 1; }
  while IFS= read -r -d '' f; do files+=("$f"); done < "$dir/real.list"
  [ "${#files[@]}" -gt 0 ] || { _hgp_stop "internal: the project's checksums were not recorded"; return 1; }
  (cd "$root" && shasum -a 256 -- "${files[@]}") > "$dir/real.after" 2> "$dir/verify.err"
  rc=$?
  if [ "$rc" -ne 0 ] || ! cmp -s "$PROJ_SUMS" "$dir/real.after"; then
    while IFS= read -r f; do before+=("$f"); done < "$PROJ_SUMS"
    i=0
    while [ "$i" -lt "${#files[@]}" ]; do
      case "${files[$i]}" in /*) f="${files[$i]}" ;; *) f="$root/${files[$i]}" ;; esac
      if [ -L "$f" ] || [ ! -f "$f" ]; then break; fi
      f="$(cd "$root" && shasum -a 256 -- "${files[$i]}" 2>/dev/null)" || break
      [ "$f" = "${before[$i]:-}" ] || break
      i=$((i + 1))
    done
    [ "$i" -lt "${#files[@]}" ] || i=0
    _hgp_stop "internal: ${files[$i]} in your project changed during the check"; return 1
  fi
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    if _hgp_has "$root/$f"; then _hgp_stop "internal: $f appeared in your project during the check"; return 1; fi
  done < "$dir/real.absent"
  return 0
}
