#!/usr/bin/env bash
# =============================================================================
# hiveguard-guard.sh — hiveguard's shell guard: package installs checked
# against hiveguard's list of compromised packages.
#
# Wraps npm / pnpm / yarn / bun / pip / pip3 / python -m pip / uv / uvx / go
# (and points
# cargo to cargo-audit).
# Enable: add this line to the end of ~/.zshrc, then open a new terminal:
#     source ~/bin/hiveguard-guard.sh
# (A line that sources the guard's former file name keeps working: that file
# now only loads this one.)
#
# What it checks, per manager (the list: `hiveguard list`):
#   npm, pnpm, yarn, bun  the packages named on the command, before anything is
#                         downloaded; then the install runs with
#                         --ignore-scripts, the project's lockfile is checked,
#                         and only a clean lockfile gets its install scripts
#                         (`<manager> rebuild`; bun runs none by itself).
#   pip                   the names on the command, then pip's own plan
#                         (--dry-run --report, pip 23 or later) before the
#                         real install. Computing that plan builds source
#                         distributions, which runs their build code BEFORE
#                         the plan is checked: for "nothing runs before the
#                         check", use `hiveguard add pip …`. A pip that
#                         cannot plan (older than 23): the names typed and
#                         those in -r files are checked, the dependencies
#                         are not, and one yellow "partly checked" line says
#                         so. The same for `pip3`, `pip3.N` and
#                         `python|python3|python3.N [options] -m pip`, each
#                         checked with the program typed (its own plan);
#                         versioned names only when on PATH at source time.
#                         Every other use of python runs as typed, silently.
#                         Not covered: pipx, `pip download|wheel`.
#   uv, uvx               only the packages NAMED, before uv runs: `uv add`,
#                         `uv pip install`, `uv tool install|run|upgrade`,
#                         `uvx`, `uv run --with`, `uv pip sync`, -r requirements.txt
#                         files. A listed one stops the command (exit 2);
#                         otherwise one yellow "partly checked" line: their
#                         dependencies were NOT checked (for the whole tree:
#                         `hiveguard add uv …`). git/URL/path requirements,
#                         pyproject.toml, pylock.toml and .py inputs are named
#                         as not checked.
#   uv sync, uv run       the project's whole uv.lock, before uv runs (owner
#                         decision, 7 Dec 2026): a listed package stops the
#                         command (exit 2). The lock is checked as it is on
#                         disk; what uv adds by updating it is not. With
#                         --frozen/--locked a clean `uv sync` says so in one
#                         green line and a clean `uv run` says nothing;
#                         without them one dim line (`uv run`: once per
#                         shell). Verdicts are kept per lock, so a repeat
#                         costs one stat. git/URL entries, an unsettled
#                         workspace (strict) or no uv.lock yet: one yellow
#                         line. Outside a project,
#                         and where uv installs nothing from the lock
#                         (--no-sync, --no-project), silent, with no process
#                         started first; so are other commands that name no
#                         package (uv lock, …). --script and inline-metadata
#                         scripts: one dim "not checked" line for the
#                         script's own dependencies.
#   uv add, uv remove     the same uv.lock check as `uv sync`, with the same
#                         lines, as they lock and then install the project
#                         from it (8 Dec 2026); `uv add` checks the packages
#                         it names first. Skipped silently with --no-sync,
#                         --frozen, --script, UV_NO_SYNC or UV_FROZEN set
#                         (--no-sync still updates uv.lock but installs
#                         nothing; the next uv sync / uv run is checked).
#   go                   `go get`, `go install`, `go mod tidy|download`: the
#                         modules named on the command before, go.mod after;
#                         every other go command is untouched.
# Flags before the subcommand (`npm --prefix x install …`, `npm -g i …`) and
# npm's aliases (it, cit, isntall, install-test, …) are read; a command whose
# shape hiveguard cannot read says "not checked" and runs as typed.
# A name listed with every version, or with the exact version asked for,
# stops the command. A name with only some versions listed and no exact
# version asked for gets a warning naming them. A check that cannot run says
# "not checked: <reason>" and the command runs as typed (yellow the first
# time in a shell, then one dim line for the same reason); a green line
# appears only after a check really ran against at least one entry, with what
# it was checked against.
#
# What it does NOT do: it knows only packages on the list. It is a "don't
# install the KNOWN-bad" filter, not a guarantee of clean. `hiveguard add`
# checks the whole resolved tree before an install, and inside it this guard
# steps aside: `hiveguard add` sets HIVEGUARD_GUARD_CONTEXT=add for its own
# non-interactive install. In an interactive shell that variable is ignored
# (a project's env tooling could export it), so it never silences the guard
# where you type.
#
# Bash and zsh. The checks run in bash (bin/compromised-list next to this
# file), so the shell only defines the wrappers below.
# =============================================================================

# --- where this file lives (symlinks followed) -------------------------------
HG_GUARD_SELF="${BASH_SOURCE[0]:-$0}"
case "$HG_GUARD_SELF" in /*) ;; *) HG_GUARD_SELF="$PWD/$HG_GUARD_SELF" ;; esac
_hg_guard_p="$HG_GUARD_SELF"; _hg_guard_n=0
while [ -L "$_hg_guard_p" ] && [ "$_hg_guard_n" -lt 10 ]; do
  _hg_guard_t="$(readlink "$_hg_guard_p")"
  case "$_hg_guard_t" in /*) _hg_guard_p="$_hg_guard_t" ;; *) _hg_guard_p="${_hg_guard_p%/*}/$_hg_guard_t" ;; esac
  _hg_guard_n=$((_hg_guard_n + 1))
done
HG_GUARD_DIR="${_hg_guard_p%/*}"
unset _hg_guard_p _hg_guard_n _hg_guard_t

# --- output (stderr; colour only on a terminal) ------------------------------
_hg_guard_say() {  # colour text
  if [ -t 2 ]; then printf '\033[%sm%s\033[0m\n' "$1" "$2" >&2; else printf '%s\n' "$2" >&2; fi
}
_hg_guard_info() { _hg_guard_say 36 "hiveguard: $1"; }
_hg_guard_dim()  { _hg_guard_say 2 "hiveguard: $1"; }
# HG_GUARD_SEEN: the "not checked" reasons this shell has shown, one per line.
# A repeat is one short dim line. Never reset by a helpers-only reload; lost
# with the shell's variables (a snapshot), which only makes it yellow again.
_hg_guard_seen() {  # <reason> → 0 when already shown in this shell
  case "
${HG_GUARD_SEEN-}
" in
    *"
$1
"*) return 0 ;;
  esac
  return 1
}
_hg_guard_nchk() {
  if _hg_guard_seen "$1"; then _hg_guard_dim "not checked (as before): ${1%%;*}"; return 0; fi
  _hg_guard_say 33 "⚠ hiveguard: not checked: $1"
  HG_GUARD_SEEN="${HG_GUARD_SEEN-}$1
"
}
_hg_guard_warn() { _hg_guard_say 33 "⚠ hiveguard: $1"; }

# _hg_guard_absent <program> — 0 (and the shell's own "command not found"
# words; the caller returns 127) when no executable of that name is on PATH
# beyond this guard's function: the guard then says nothing of its own.
_hg_guard_absent() {
  if [ -n "${ZSH_VERSION:-}" ]; then
    whence -p "$1" >/dev/null 2>&1 && return 1
    printf 'zsh: command not found: %s\n' "$1" >&2
  else
    type -P "$1" >/dev/null 2>&1 && return 1
    printf '%s: command not found\n' "$1" >&2
  fi
  return 0
}

# _hg_guard_list <subcommand> <args…> — hiveguard's list, in bash. It is
# told the reasons already shown and hands new ones back on fd 3.
_hg_guard_list() {
  local hg_new hg_rc
  if [ ! -x "$HG_GUARD_DIR/compromised-list" ]; then
    _hg_guard_nchk "hiveguard's list reader is missing ($HG_GUARD_DIR/compromised-list)"
    return 2
  fi
  { hg_new="$(HIVEGUARD_GUARD_SEEN="${HG_GUARD_SEEN-}" HIVEGUARD_GUARD_NOTES=3 "$HG_GUARD_DIR/compromised-list" "$@" 3>&1 1>&4 4>&-)"; hg_rc=$?; } 4>&1
  [ -z "$hg_new" ] || HG_GUARD_SEEN="${HG_GUARD_SEEN-}$hg_new
"
  return "$hg_rc"
}
# _hg_guard_list_held <subcommand> <args…> — _hg_guard_list, but what the
# reader says (its stderr) is kept in HG_GUARD_HELD for the caller to print
# later (in colour when stderr is a terminal). One capture, no file, plain
# marker lines: the notes (fd 3) as the reader writes them, then a line
# `:hg-held:`, the held text, and a last line `:hg-rc=N:`. An answer that
# does not parse (no marker, N not digits) fails closed: 97, with
# HG_GUARD_HELD holding whatever was said; the caller stops the command.
_hg_guard_list_held() {
  local hg_new hg_rc hg_all hg_col hg_t hg_r nl='
'
  HG_GUARD_HELD=""
  if [ ! -x "$HG_GUARD_DIR/compromised-list" ]; then
    _hg_guard_nchk "hiveguard's list reader is missing ($HG_GUARD_DIR/compromised-list)"
    return 2
  fi
  if [ -t 2 ]; then hg_col=1; else hg_col="${HIVEGUARD_COLOR-}"; fi
  { hg_all="$( { hg_t="$(HIVEGUARD_GUARD_SEEN="${HG_GUARD_SEEN-}" HIVEGUARD_GUARD_NOTES=3 HIVEGUARD_COLOR="$hg_col" "$HG_GUARD_DIR/compromised-list" "$@" 2>&1 3>&5 1>&4)"; hg_r=$?; printf '\n:hg-held:\n%s\n:hg-rc=%s:' "$hg_t" "$hg_r"; } 5>&1)"; } 4>&1
  hg_rc="${hg_all##*"$nl"}"
  hg_all="${hg_all%"$nl"*}"
  case "$hg_all" in
    *"${nl}:hg-held:${nl}"*)
      hg_new="${hg_all%%"${nl}:hg-held:${nl}"*}"
      HG_GUARD_HELD="${hg_all#*"${nl}:hg-held:${nl}"}" ;;
    *) HG_GUARD_HELD="$hg_all"; return 97 ;;
  esac
  case "$hg_rc" in
    :hg-rc=*:) hg_rc="${hg_rc#:hg-rc=}"; hg_rc="${hg_rc%:}" ;;
    *) return 97 ;;
  esac
  case "$hg_rc" in ''|*[!0-9]*) return 97 ;; esac
  # the notes: one per line; trailing newlines dropped, as $(…) does
  while :; do case "$hg_new" in *"$nl") hg_new="${hg_new%"$nl"}" ;; *) break ;; esac; done
  [ -z "$hg_new" ] || HG_GUARD_SEEN="${HG_GUARD_SEEN-}$hg_new
"
  return "$hg_rc"
}

# _hg_guard_is_install <manager> <word> — the word is an install command
# (npm's aliases included).
_hg_guard_is_install() {
  case "$1:$2" in
    npm:install|npm:i|npm:in|npm:ins|npm:inst|npm:insta|npm:instal|npm:isnt|npm:isnta|npm:isntal|npm:isntall|npm:add) return 0 ;;
    npm:ci|npm:clean-install|npm:ic|npm:install-clean|npm:isntall-clean|npm:it|npm:install-test) return 0 ;;
    npm:cit|npm:install-ci-test|npm:clean-install-test|npm:sit|npm:update|npm:up|npm:upgrade|npm:udpate) return 0 ;;
    pnpm:add|pnpm:install|pnpm:i|pnpm:update|pnpm:up|pnpm:upgrade) return 0 ;;
    yarn:add|yarn:install|yarn:up|yarn:upgrade) return 0 ;;
    bun:add|bun:a|bun:install|bun:i|bun:update) return 0 ;;
  esac
  return 1
}

# _hg_guard_maybe <manager> <args…> — 0 when the command may be an install
# and goes to the check (which answers 4 for "not an install"): an install
# word first, or a flag first (the check reads the flags before the
# subcommand); a bare `yarn` installs. `--version` / `--help` alone pass.
_hg_guard_maybe() {
  local mgr="$1"; shift
  [ "$mgr" = yarn ] && [ $# = 0 ] && return 0
  [ "$mgr" = yarn ] && [ "${1:-}" = global ] && return 0     # yarn 1: yarn global add
  case "${1:-}" in
    -v|-V|--version|-h|--help) [ $# = 1 ] && return 1; return 0 ;;
    -*) return 0 ;;
  esac
  _hg_guard_is_install "$mgr" "${1:-}"
}

# _hg_guard_real <path> — the path with symlinks followed and the folder
# resolved (cd -P); empty when it does not exist.
_hg_guard_real() {
  local p="$1" t n=0 dir
  case "$p" in /*) ;; *) return 1 ;; esac
  while [ -L "$p" ] && [ "$n" -lt 10 ]; do
    t="$(readlink "$p")"
    case "$t" in /*) p="$t" ;; *) p="${p%/*}/$t" ;; esac
    n=$((n + 1))
  done
  [ -f "$p" ] || return 1
  dir="$(cd -P "${p%/*}" 2>/dev/null && pwd -P)" || return 1
  printf '%s/%s\n' "$dir" "${p##*/}"
}

# _hg_guard_runs <want> <command line> — 0 when the program the command line
# runs is <want> (a resolved path): the program itself, or the script given to
# an interpreter (`bash /path/safe-add …`, `/usr/bin/env bash /path/…`). A
# path may hold spaces: each prefix that ends at a space is tried, from the
# first three words on.
_hg_guard_runs() {
  local want="$1" rest="$2" start=0 s acc w n r
  while [ "$start" -lt 3 ] && [ -n "$rest" ]; do
    s="$rest"; acc=""; n=0
    while [ -n "$s" ] && [ "$n" -lt 32 ]; do
      case "$s" in *" "*) w="${s%% *}"; s="${s#* }" ;; *) w="$s"; s="" ;; esac
      if [ -z "$acc" ]; then acc="$w"; else acc="$acc $w"; fi
      case "$acc" in
        /*) if [ -f "$acc" ]; then
              r="$(_hg_guard_real "$acc" 2>/dev/null)" && [ "$r" = "$want" ] && return 0
            fi ;;
        *) break ;;                       # not a path: try the next start
      esac
      n=$((n + 1))
    done
    case "$rest" in *" "*) rest="${rest#* }" ;; *) rest="" ;; esac
    case "$rest" in -*) break ;; esac     # an option: no script follows
    start=$((start + 1))
  done
  return 1
}

# _hg_guard_by_add — 0 when this shell, or a process at most 4 levels above
# it, runs hiveguard's own safe-add: the one next to this guard, both paths
# resolved (symlinks and folders), so a guard linked from ~/bin and safe-add
# run from the checkout match. The process tree comes from /proc (Linux) or
# `ps -o ppid=,command=` (macOS, busybox).
_hg_guard_by_add() {
  local want pid="$$" depth=0 line ppid cmd
  want="$(_hg_guard_real "$HG_GUARD_DIR/safe-add")" || return 1
  while [ "$depth" -le 4 ] && [ -n "$pid" ] && [ "$pid" -gt 1 ] 2>/dev/null; do
    if [ -r "/proc/$pid/cmdline" ]; then
      cmd="$(tr '\000' ' ' < "/proc/$pid/cmdline" 2>/dev/null)"
      ppid="$(sed -n 's/^PPid:[[:space:]]*//p' "/proc/$pid/status" 2>/dev/null)"
    else
      line="$(ps -o ppid=,command= -p "$pid" 2>/dev/null)" || return 1
      line="${line#"${line%%[! ]*}"}"
      ppid="${line%% *}"; cmd="${line#* }"
    fi
    _hg_guard_runs "$want" "${cmd% }" && return 0
    pid="$ppid"; depth=$((depth + 1))
  done
  return 1
}

# Inside `hiveguard add` the guard steps aside: add checked the whole resolved
# tree before this install and compares the installed one after it. add says
# so with HIVEGUARD_GUARD_CONTEXT=add, but the variable alone is not enough (a
# project's env tooling could export it): the shell must not be interactive,
# and hiveguard's own safe-add must have started it (_hg_guard_by_add).
_hg_guard_in_add() {
  [ "${HIVEGUARD_GUARD_CONTEXT:-}" = add ] || return 1
  case $- in
    *i*)
      _hg_guard_seen "context-add-interactive" || {
        _hg_guard_dim "HIVEGUARD_GUARD_CONTEXT=add is ignored in an interactive shell; the guard checks this command"
        HG_GUARD_SEEN="${HG_GUARD_SEEN-}context-add-interactive
"
      }
      return 1 ;;
  esac
  if ! _hg_guard_by_add; then
    _hg_guard_seen "context-add-not-add" || {
      _hg_guard_dim "HIVEGUARD_GUARD_CONTEXT=add is ignored: this shell was not started by hiveguard add; the guard checks this command"
      HG_GUARD_SEEN="${HG_GUARD_SEEN-}context-add-not-add
"
    }
    return 1
  fi
  _hg_guard_dim "the shell guard steps aside: hiveguard add checks this install itself"
  return 0
}

# _hg_guard_run_extra <np> <program words…> <n> <extra…> <args…> — the
# program (np words: `pip3`, or `python3 -I -m pip`) with its arguments and
# the n extra ones inserted before a `--` (a name after `--` would be a
# package name), or at the end.
_hg_guard_run_extra() {
  local np="$1" n a put=""
  shift
  local -a hg_prog hg_ex hg_out
  hg_prog=(); hg_ex=(); hg_out=()
  while [ "$np" -gt 0 ]; do hg_prog+=("$1"); shift; np=$((np - 1)); done
  n="$1"; shift
  while [ "$n" -gt 0 ]; do hg_ex+=("$1"); shift; n=$((n - 1)); done
  for a in "$@"; do
    if [ -z "$put" ] && [ "$a" = -- ]; then hg_out+=("${hg_ex[@]}"); put=1; fi
    hg_out+=("$a")
  done
  [ -n "$put" ] || hg_out+=("${hg_ex[@]}")
  command "${hg_prog[@]}" "${hg_out[@]}"
}

# --- npm, pnpm, yarn, bun ----------------------------------------------------
# Install scripts are held back until the lockfile is checked: --ignore-scripts
# (npm, pnpm, bun, yarn 1), or the setting enableScripts=false (yarn 2 and
# later, which refuse the flag on add). Then `npm|pnpm rebuild` (-g for a
# global install) or `yarn rebuild` (yarn 2+); yarn 1 has no rebuild, so it
# says how to run them; bun runs no dependency scripts by itself.
_hg_guard_node() {
  local mgr="$1" rc a g="" prev="" yv="" ykind=""
  shift
  _hg_guard_absent "$mgr" && return 127
  if ! _hg_guard_maybe "$mgr" "$@"; then command "$mgr" "$@"; return $?; fi
  if _hg_guard_in_add; then command "$mgr" "$@"; return $?; fi
  _hg_guard_list check-command "$mgr" "$@"; rc=$?
  case "$rc" in
    1) return 2 ;;
    2|4) command "$mgr" "$@"; return $? ;;
  esac
  [ "$mgr" = yarn ] && [ "${1:-}" = global ] && g=-g
  for a in "$@"; do
    [ "$a" = -- ] && break
    case "$a" in
      -g|--global|--location=global) g=-g ;;
      global) [ "$prev" = --location ] && g=-g ;;
      --*) ;;
      -*g*) g=-g ;;                      # bundled short flags: -gD, -Dg
    esac
    prev="$a"
  done
  if [ "$mgr" = yarn ]; then
    yv="$(command yarn --version 2>/dev/null)"; yv="${yv%%
*}"
    case "$yv" in
      1.*) ykind=1 ;;
      [2-9].*|[1-9][0-9].*) ykind=2 ;;
      *) _hg_guard_nchk "the yarn version could not be read ($(printf '%s' "$yv" | tr -d '[:cntrl:]' | cut -c1-40)); yarn installs as typed"
         command yarn "$@"; return $? ;;
    esac
  fi
  _hg_guard_info "$mgr: installing without running install scripts, then checking the lockfile against hiveguard's list..."
  if [ "$ykind" = 2 ]; then
    env YARN_ENABLE_SCRIPTS=false yarn "$@" || { rc=$?; _hg_guard_say 31 "$mgr: install failed (exit $rc)"; return "$rc"; }
  else
    _hg_guard_run_extra 1 "$mgr" 1 --ignore-scripts "$@" || { rc=$?; _hg_guard_say 31 "$mgr: install failed (exit $rc)"; return "$rc"; }
  fi
  if [ -n "$g" ]; then _hg_guard_list check-project "$mgr" --global; rc=$?
  else _hg_guard_list check-project "$mgr"; rc=$?
  fi
  case "$rc" in
    0)
      case "$mgr:$ykind" in
        npm:|pnpm:)
          _hg_guard_info "running the install scripts now ($mgr rebuild${g:+ $g})"
          if [ -n "$g" ]; then command "$mgr" rebuild "$g"; else command "$mgr" rebuild; fi ;;
        yarn:2) _hg_guard_info "running the install scripts now (yarn rebuild)"; command yarn rebuild ;;
        yarn:1) _hg_guard_warn "yarn 1 cannot run install scripts afterwards: they did NOT run; when you trust the packages: yarn install --force" ;;
        bun:*) : ;;  # bun runs no dependency scripts without trustedDependencies
      esac ;;
    1)
      {
        printf '%s\n' "Packages were DOWNLOADED, but their install scripts did NOT run."
        printf '\n%s\n' "Roll back the install:"
        printf '%s\n' "  git checkout -- package.json package-lock.json npm-shrinkwrap.json pnpm-lock.yaml yarn.lock bun.lock 2>/dev/null"
        printf '%s\n' "  rm -rf node_modules"
      } >&2
      return 2 ;;
    *)
      case "$mgr:$ykind" in
        bun:*) : ;;
        yarn:1) if [ -n "$g" ]; then _hg_guard_warn "the install scripts were NOT run (a global yarn install cannot be checked afterwards); when you trust the packages, install again: command yarn $*"
                else _hg_guard_warn "the install scripts were NOT run, as the installed packages were not checked; when you trust them: yarn install --force"; fi ;;
        *) _hg_guard_warn "the install scripts were NOT run, as the installed packages were not checked; when you trust them: $mgr rebuild${g:+ $g}" ;;
      esac ;;
  esac
  return 0
}

# --- pip: the plan before the install ----------------------------------------
# Computing the plan builds source distributions (their build code runs)
# before the plan is checked; `hiveguard add pip` checks before anything runs.
# _hg_guard_pip <np> <program words…> <pip args…> — the program is what the
# user typed (np words): `pip`, `pip3`, `pip3.12`, or `python3 -I -m pip`.
# The plan, the names check and the install all run with that same program.
_hg_guard_pip() {
  local np="$1" prog="$2" rc report
  shift
  local -a hg_pp
  hg_pp=()
  while [ "$np" -gt 0 ]; do hg_pp+=("$1"); shift; np=$((np - 1)); done
  _hg_guard_absent "$prog" && return 127
  case "${1:-}" in
    install) ;;
    -V|--version|-h|--help) [ $# = 1 ] && { command "${hg_pp[@]}" "$@"; return $?; } ;;
    -*) ;;    # flags before the subcommand (pip -v install …): the check reads them
    *) command "${hg_pp[@]}" "$@"; return $? ;;
  esac
  if _hg_guard_in_add; then command "${hg_pp[@]}" "$@"; return $?; fi
  _hg_guard_list check-command pip "$@"; rc=$?
  case "$rc" in
    1) return 2 ;;
    2|4) command "${hg_pp[@]}" "$@"; return $? ;;
  esac
  report="$(mktemp "${TMPDIR:-/tmp}/hiveguard-pip-plan.XXXXXX")" || {
    _hg_guard_list check-pip-names "no temporary file for pip's install plan" "" "$@"
    [ $? = 1 ] && return 2
    command "${hg_pp[@]}" "$@"; return $?
  }
  _hg_guard_info "computing pip's install plan (--dry-run) and checking it against hiveguard's list..."
  if ! _hg_guard_run_extra "${#hg_pp[@]}" "${hg_pp[@]}" 4 --dry-run --quiet --report "$report" "$@" >/dev/null 2>&1; then
    rm -f "$report"
    # No plan (pip older than 23): the names typed and in -r files are checked;
    # the line says the dependencies were not (owner decision, 5 Dec 2026).
    _hg_guard_list check-pip-names "pip could not compute an install plan (--dry-run --report needs pip 23 or later)" \
      "for a full check, upgrade pip: python -m pip install -U pip" "$@"
    [ $? = 1 ] && return 2
    command "${hg_pp[@]}" "$@"; return $?
  fi
  _hg_guard_list check-pip-plan "$report"; rc=$?
  rm -f "$report"
  [ "$rc" = 1 ] && return 2
  command "${hg_pp[@]}" "$@"
}

# --- python -m pip ------------------------------------------------------------
# hiveguard_guard_py_pip <args…> — 0 when the python arguments are
# `[options] -m pip …` (or pip.__main__); then HG_GUARD_PY_K is the number of
# arguments up to and including the module name, and HG_GUARD_PY_SUB the
# argument after it (pip's subcommand or first flag). The options are read the
# way CPython reads them: short flags may be bundled (-IB), -m/-W/-X take the
# rest of the word or the next argument (-mpip, -X dev), -c, a script, `-` or a
# long option end the reading. Anything not understood: 1 (runs as typed).
# Public (no `_`), so a shell snapshot keeps it: a plain python call never
# needs the helpers reloaded. No subprocess.
function hiveguard_guard_py_pip {
  local k=0 a s c mod="" want=""
  HG_GUARD_PY_K=0; HG_GUARD_PY_SUB=""
  for a in "$@"; do
    k=$((k + 1))
    if [ "$want" = arg ]; then want=""; continue; fi
    if [ "$want" = mod ]; then mod="$a"; break; fi
    case "$a" in
      --check-hash-based-pycs) want=arg; continue ;;
      -|--*|[!-]*|'') break ;;
    esac
    s="${a#-}"
    while [ -n "$s" ]; do
      c="${s%"${s#?}"}"; s="${s#?}"
      case "$c" in
        [bBdEiIOPqRsSuvx]) ;;
        m) if [ -n "$s" ]; then mod="$s"; else want=mod; fi; break ;;
        W|X) [ -n "$s" ] || want=arg; break ;;
        *) want=stop; break ;;            # -c, -h, -V, or a letter not known
      esac
    done
    [ "$want" = stop ] && break
    [ -n "$mod" ] && break
  done
  case "$mod" in pip|pip.__main__) ;; *) return 1 ;; esac
  HG_GUARD_PY_K="$k"
  shift "$k"
  HG_GUARD_PY_SUB="${1-}"
  return 0
}

# --- go: names before, go.mod after (go runs no install scripts; go.sum pins
# the downloads) ---------------------------------------------------------------
# Only the commands that change the module list: get, install, mod tidy,
# mod download (go build and the other mod subcommands are untouched).
# `go install pkg@version` builds outside the project: go.mod is not checked
# after it. Flags before the subcommand (`go -C dir get`, `go -x get`) are
# read by the check; an unreadable shape says "not checked".
_hg_guard_go() {
  local rc prc a sub="" sub2="" skip="" cdir=""
  _hg_guard_absent go && return 127
  for a in "$@"; do
    if [ -n "$skip" ]; then cdir="$a"; skip=""; continue; fi
    case "$a" in
      -C) skip=1 ;;
      -C=*) cdir="${a#-C=}" ;;
      -*) ;;
      *) if [ -z "$sub" ]; then sub="$a"; else sub2="$a"; break; fi ;;
    esac
  done
  case "$sub" in
    get|install) ;;
    mod) case "$sub2" in tidy|download) ;; *) command go "$@"; return $? ;; esac ;;
    *) command go "$@"; return $? ;;
  esac
  if _hg_guard_in_add; then command go "$@"; return $?; fi
  _hg_guard_list check-command go "$@"; rc=$?
  [ "$rc" = 1 ] && return 2
  [ "$rc" = 4 ] && { command go "$@"; return $?; }
  command go "$@"; rc=$?
  [ "$rc" = 0 ] || return "$rc"
  [ "$sub" = install ] && return 0
  if [ -n "$cdir" ]; then
    (cd "$cdir" 2>/dev/null || exit 2; _hg_guard_list check-project go); prc=$?
  else
    _hg_guard_list check-project go; prc=$?
  fi
  if [ "$prc" = 1 ]; then
    printf '%s\n' "Roll back:  git checkout -- go.mod go.sum" >&2
    return 2
  fi
  return 0
}

# --- uv, uvx: the packages named (owner decision, 5 Dec 2026) ----------------
# Only the packages NAMED on the command (and in its -r requirements files)
# are checked, before uv runs: a listed one stops it; otherwise one yellow
# "partly checked" line says their dependencies were NOT checked (uv resolves
# them itself; the guard never asks uv for a plan, as resolving can build
# source distributions). Commands that name no package (uv lock, uv run
# without --with, …) skip this check; `uv sync`, `uv run`, `uv add` and
# `uv remove` then get the uv.lock check below.
# _hg_guard_uv_wants <uv|uvx> <args…> — 0 when the command may name packages
# to install, and goes to the check (which answers 4 for "names none"). Only
# string tests: a pass-through starts no process before uv.
_hg_guard_uv_wants() {
  local prog="$1" a sub="" skip=""
  shift
  if [ "$prog" = uvx ]; then
    case "${1-}" in ''|-V|--version|-h|--help) [ $# -le 1 ] && return 1 ;; esac
    return 0
  fi
  # global options, then the subcommand word
  while [ $# -gt 0 ]; do
    a="$1"; shift
    if [ -n "$skip" ]; then skip=""; continue; fi
    case "$a" in
      --cache-dir|--color|--config-file|--directory|--project|--allow-insecure-host|--trusted-host|--python-preference) skip=1 ;;
      --*=*|--quiet|--verbose|--no-cache|--no-cache-dir|--no-config|--no-progress|--no-python-downloads|--offline|--managed-python|--no-managed-python|--system-certs) ;;
      -h|--help|-V|--version) return 1 ;;
      -*) case "${a#-}" in *[!qvn]*) return 0 ;; esac ;;   # -q, -qq, -n; another option: the check reads it
      *) sub="$a"; break ;;
    esac
  done
  case "$sub" in
    add) return 0 ;;
    tool|pip)
      # the second subcommand word, after options (a value option here is
      # unusual: its value is taken as the word, which only errs towards a
      # check for install/run/upgrade/sync)
      for a in "$@"; do
        case "$a" in
          -*) ;;
          *) case "$sub:$a" in tool:install|tool:run|tool:upgrade|pip:install|pip:sync) return 0 ;; esac
             return 1 ;;
        esac
      done ;;
    run)
      # --with/-w only among uv's own options: up to the command word or --.
      # An option not known to take no value may take the next word as its
      # value, so the word after it is not yet the command (errs towards a check).
      for a in "$@"; do
        if [ -n "$skip" ]; then skip=""; continue; fi
        case "$a" in
          --) return 1 ;;
          --with|--with=*|--with-requirements|--with-requirements=*|--with-editable|--with-editable=*) return 0 ;;
          --*=*) ;;
          --frozen|--locked|--no-sync|--isolated|--no-project|--active|--all-extras|--all-packages|--no-dev|--dev|--exact|--gui-script|--module|--script|--upgrade|--refresh|--no-cache|--no-cache-dir|--quiet|--verbose|--offline|--no-config|--no-progress|--compile-bytecode|--no-editable|--no-env-file|--no-default-groups|--only-dev|--all-groups|--no-build|--no-index|--no-sources|--reinstall|--no-python-downloads|--managed-python|--no-managed-python|--system-certs) ;;
          --*) skip=1 ;;
          -*w*) return 0 ;;
          -*) case "${a#-}" in *[!msUqvn]*) case "$a" in -*[CfiPp]?*) ;; *) skip=1 ;; esac ;; esac ;;   # -p3.12: value attached
          *) return 1 ;;
        esac
      done ;;
  esac
  return 1
}

# --- uv sync, uv run, uv add, uv remove: the project's uv.lock ----------------
# (owner decision, 7 Dec 2026; uv add / uv remove since 8 Dec 2026, as they
# lock and then sync the project's environment from uv.lock too)
# Before `uv sync`, `uv run`, `uv add` and `uv remove`, every package and
# version in the uv.lock that uv may install from is checked against the list
# (bin/compromised-list check-uv-lock): a listed one stops the command (exit
# 2, uv not run). `uv add` checks the packages it names first (above); a
# listed one stops it before the lock is read. Add and remove say what
# `uv sync` says.
# Skipped silently where uv does not install from the lock: `uv run --no-sync
# | --no-project | --script`, a .py script with a PEP 723 block, `uv sync
# --dry-run | --check | --script`, `uv add|remove --no-sync | --frozen |
# --script`, --help, UV_NO_SYNC / UV_NO_PROJECT set true for run, and
# UV_NO_SYNC / UV_FROZEN set true for add / remove. The folder uv starts in is taken as the system resolves it (symlinks
# followed), as uv does. Outside a project (no pyproject.toml from there up to
# /) nothing is looked at beyond those tests. The lock is checked as it is on
# disk: whether uv will update it first is not predicted (owner decision, 7 Dec
# 2026), so the green line is only for --frozen / --locked (UV_FROZEN /
# UV_LOCKED), where uv installs exactly the lock; without them a clean lock is
# one dim line. A clean strict `uv run` says nothing, an ordinary one its dim
# line once per shell; the verdict is kept per lock (path, size, time, inode
# of every file it rests on: the list's files and the checking code too) in
# HIVEGUARD_UV_LOCK_CACHE (~/.hiveguard/guard-uv-locks.tsv), so an unchanged
# project costs one `grep` and one `stat` per run. A listed verdict is never
# kept. The reader answers 10 for "listed"; any answer it does not give on
# purpose (a crash) is said as "not checked", and uv runs.
# _hg_guard_uv_true <value> — 0 when an environment value means "true".
_hg_guard_uv_true() {
  case "$1" in 1|[Tt]|[Tt][Rr][Uu][Ee]|[Yy][Ee][Ss]|[Yy]|[Oo][Nn]) return 0 ;; esac
  return 1
}
# _hg_guard_uv_phys <path> <base> — the path made absolute against <base> (a
# physical folder) and physical, as the system resolves it: `.`, `..` and
# repeated slashes folded one component at a time, and a symlink resolved
# where one is met (zsh: ${p:A}, no process; bash: one `cd -P` in a subshell,
# only for a path that holds a symlink). Sets HG_UVL_P.
_hg_guard_uv_phys() {
  local p="$1" out="" w r
  case "$p" in /*) ;; *) p="$2/$p" ;; esac
  p="$p/"
  while [ -n "$p" ]; do
    w="${p%%/*}"; p="${p#*/}"
    case "$w" in
      ''|.) ;;
      ..) out="${out%/*}" ;;
      *) out="$out/$w"
         if [ -L "$out" ]; then
           if [ -n "${ZSH_VERSION-}" ]; then r="${out:A}"; else r="$(cd -P -- "$out" 2>/dev/null && pwd -P)" || r=""; fi
           case "$r" in /*) out="${r%/}" ;; esac
         fi ;;
    esac
  done
  HG_UVL_P="${out:-/}"
}
# _hg_guard_uv_723 <line> — one line of a script through the PEP 723 block
# pattern (`# /// script`, one or more `#` / `# …` lines, `# ///`); state in
# HG_UVL_ST. 0 once a whole block has been seen.
_hg_guard_uv_723() {
  case "$HG_UVL_ST" in
    0) [ "$1" = '# /// script' ] && HG_UVL_ST=1 ;;
    *) case "$1" in
         '# ///') [ "$HG_UVL_ST" -gt 1 ] && return 0; HG_UVL_ST=2 ;;
         '#'|'# '*) HG_UVL_ST=$((HG_UVL_ST + 1)) ;;
         *) HG_UVL_ST=0 ;;
       esac ;;
  esac
  return 1
}
# _hg_guard_uv_inline <file> — 0 when <file> is a .py / .pyw file holding a
# PEP 723 block (then uv runs it in its own environment, not the project's).
# Only the first 64 KiB (zsh: one sysread) or 2000 lines (bash: the shell's
# buffered read) are looked at; anything else is not a block (the lock is
# checked).
_hg_guard_uv_inline() {
  local l n=0 buf=""
  case "$1" in *.py|*.pyw) ;; *) return 1 ;; esac
  [ -f "$1" ] && [ -r "$1" ] || return 1
  HG_UVL_ST=0
  if [ -n "${ZSH_VERSION-}" ]; then
    if zmodload -F zsh/system b:sysread 2>/dev/null; then
      sysread -s 65536 buf < "$1" 2>/dev/null
    else
      buf="$(command head -c 65536 -- "$1" 2>/dev/null)"
    fi
    # no block opener at all (the usual script): nothing to walk
    case "$buf" in '# /// script'$'\n'*|*$'\n''# /// script'$'\n'*) ;; *) return 1 ;; esac
    eval 'for l in "${(@ps:\n:)buf}"; do _hg_guard_uv_723 "$l" && return 0; done'
    return 1
  fi
  # bash reads a line a byte at a time: one grep first, the walk only for a
  # script that has an opener line
  command grep -q -x -m 1 -e '# /// script' -- "$1" 2>/dev/null || return 1
  while IFS= read -r l || [ -n "$l" ]; do
    _hg_guard_uv_723 "$l" && return 0
    n=$((n + 1)); [ "$n" -lt 2000 ] || return 1
  done < "$1"
  return 1
}
# _hg_guard_uv_long <option word> — a long option of uv (global, sync, run,
# add, remove): HG_UVL_SKIP=1 when it takes the next word as its value (uv
# 0.13's option tables for uv, uv run and uv sync, as the CLI reference lists
# them on 5 Dec 2026, those of uv add / uv remove as it lists them on 8 Dec
# 2026, and the global --python-preference; --directory and --project are
# read by the caller). An option missing here only makes the guard read
# its value as the command: an extra check or the dim line, never less.
_hg_guard_uv_long() {
  local n="${1%%=*}"
  HG_UVL_SKIP=""
  case "$1" in *=*) return 0 ;; esac
  case "$n" in
    --allow-insecure-host|--trusted-host|--cache-dir|--color|--config-file|--config-setting|--config-settings|--config-settings-package|--default-index|--env-file|--exclude-newer|--exclude-newer-package|--extra|--extra-index-url|--find-links|--fork-strategy|--group|--index|--index-strategy|--index-url|--keyring-provider|--link-mode|--no-binary-package|--no-build-isolation-package|--no-build-package|--no-editable-package|--no-extra|--no-group|--no-install-package|--no-sources-package|--only-group|--output-format|--package|--prerelease|--prerelease-package|--python|--python-platform|--python-preference|--refresh-package|--reinstall-package|--resolution|--upgrade-group|--upgrade-package|--with|--with-editable|--with-requirements|--optional|--rev|--tag|--branch|--bounds|--marker|--requirements|--requirement|--constraints|--constraint)
      HG_UVL_SKIP=1 ;;
  esac
  return 0
}
# _hg_guard_uv_short <letters> [sub-command] — a bundle of uv's short options
# (without the dash): no-value letters, then at most one that takes a value
# (the rest of the word, or the next word: HG_UVL_SKIP=1). 1 for -h / -V, 3
# for -s (run: a script). For `add`, -r (requirements), -c (constraints) and
# -m (marker) take a value too (in `uv run`, -m is --module and takes none).
_hg_guard_uv_short() {
  local s="$1" c
  HG_UVL_SKIP=""
  while [ -n "$s" ]; do
    c="${s%"${s#?}"}"; s="${s#?}"
    case "$c" in
      h|V) return 1 ;;
      s) return 3 ;;
      C|P|f|i|p|w) [ -n "$s" ] || HG_UVL_SKIP=1; return 0 ;;
      r|c|m) if [ "${2-}" = add ]; then [ -n "$s" ] || HG_UVL_SKIP=1; return 0; fi ;;
    esac
  done
  return 0
}
# _hg_guard_uv_lock_wants <uv arguments…> — 0 when the command is a `uv sync`,
# `uv run`, `uv add` or `uv remove` that installs from a project found on disk. Sets HG_UVL_SUB,
# HG_UVL_D0 (the first folder with a pyproject.toml, from where uv starts
# upward; physical), HG_UVL_FROZEN (1 with --frozen / --locked / UV_FROZEN /
# UV_LOCKED: strict) and HG_UVL_KEY (folder, sub-command, strict, list;
# TAB-separated). Only string and file tests: a
# pass-through starts no process (bash: one `cd -P` when the folder holds a
# symlink).
_hg_guard_uv_lock_wants() {
  local a sub="" dir="" proj="" skip="" frozen=0 cmd="" r s d base list
  HG_UVL_SUB=""; HG_UVL_D0=""; HG_UVL_FROZEN=0; HG_UVL_KEY=""; HG_UVL_SCRIPT=""
  # global options, then the subcommand word
  while [ $# -gt 0 ]; do
    a="$1"; shift
    case "$skip" in
      dir) dir="$a"; skip=""; continue ;;
      proj) proj="$a"; skip=""; continue ;;
      1) skip=""; continue ;;
    esac
    case "$a" in
      --directory) skip=dir ;;
      --directory=*) dir="${a#*=}" ;;
      --project) skip=proj ;;
      --project=*) proj="${a#*=}" ;;
      -h|--help|-V|--version) return 1 ;;
      --*) _hg_guard_uv_long "$a"; [ -z "$HG_UVL_SKIP" ] || skip=1 ;;
      -?*) _hg_guard_uv_short "${a#-}"; [ $? = 1 ] && return 1; [ -z "$HG_UVL_SKIP" ] || skip=1 ;;
      run|sync|add|remove) sub="$a"; break ;;
      init|version|lock|export|tree|format|check|audit|tool|python|pip|venv|build|publish|cache|self|auth|workspace|generate-shell-completion|help) return 1 ;;
      *) ;;      # the value of an option the guard does not know: read on
    esac
  done
  case "$sub" in sync|run|add|remove) ;; *) return 1 ;; esac
  # UV_NO_SYNC and UV_NO_PROJECT: both read by uv 0.13.13 (checked in a VM,
  # 7 Dec 2026); a value uv rejects (empty, 2) makes uv stop with an error.
  # uv add / uv remove read UV_NO_SYNC and UV_FROZEN (CLI reference; uv
  # 0.13.13 in a VM, 8 Dec 2026, docs/vm-checks.md section 3): with UV_FROZEN
  # (or --frozen) they neither lock nor sync; with UV_NO_SYNC (or --no-sync)
  # uv.lock IS updated but nothing is installed. Either way nothing reaches
  # the environment now, and the next uv sync / uv run is checked.
  case "$sub" in
    run)
      _hg_guard_uv_true "${UV_NO_SYNC-}" && return 1
      _hg_guard_uv_true "${UV_NO_PROJECT-}" && return 1 ;;
    add|remove)
      _hg_guard_uv_true "${UV_NO_SYNC-}" && return 1
      _hg_guard_uv_true "${UV_FROZEN-}" && return 1 ;;
  esac
  # uv's own options, up to the command word or `--` (run); for add and
  # remove the words that are not options are the packages: read on
  while [ $# -gt 0 ]; do
    a="$1"; shift
    case "$skip" in
      dir) dir="$a"; skip=""; continue ;;
      proj) proj="$a"; skip=""; continue ;;
      1) skip=""; continue ;;
    esac
    case "$sub:$a" in
      *:--) [ "$sub" = run ] && cmd="${1-}"; break ;;
      sync:--script|sync:--script=*|run:--script) HG_UVL_SCRIPT=1; return 1 ;;
      # add / remove: the script's metadata, not the project; --frozen and
      # --no-sync: no lock, no sync (uv installs nothing)
      add:--script|add:--script=*|remove:--script|remove:--script=*) return 1 ;;
      add:--frozen|add:--no-sync|remove:--frozen|remove:--no-sync) return 1 ;;
      *:-h|*:--help|sync:--dry-run|sync:--check|run:--no-sync|run:--no-project) return 1 ;;
      *:--frozen|*:--locked) frozen=1 ;;
      *:--directory) skip=dir ;;
      *:--directory=*) dir="${a#*=}" ;;
      *:--project) skip=proj ;;
      *:--project=*) proj="${a#*=}" ;;
      *:--*) _hg_guard_uv_long "$a"; [ -z "$HG_UVL_SKIP" ] || skip=1 ;;
      *:-?*) _hg_guard_uv_short "${a#-}" "$sub"; r=$?
             [ "$r" = 1 ] && return 1
             [ "$r" = 3 ] && [ "$sub" = run ] && { HG_UVL_SCRIPT=1; return 1; }
             [ -z "$HG_UVL_SKIP" ] || skip=1 ;;
      run:*) cmd="$a"; break ;;
    esac
  done
  [ -n "$skip" ] && [ "$skip" != 1 ] && return 1          # --directory with no value: uv's error
  _hg_guard_uv_true "${UV_FROZEN-}" && frozen=1
  _hg_guard_uv_true "${UV_LOCKED-}" && frozen=1
  [ -n "$proj" ] || proj="${UV_PROJECT-}"
  # UV_WORKING_DIRECTORY read as --directory
  [ -n "$dir" ] || dir="${UV_WORKING_DIRECTORY-}"
  # where uv starts, as the system resolves it: --directory (from here),
  # then --project (from there)
  if [ -n "${ZSH_VERSION-}" ]; then base="${PWD:A}"; else _hg_guard_uv_phys "$PWD" /; base="$HG_UVL_P"; fi
  if [ -n "$dir" ]; then _hg_guard_uv_phys "$dir" "$base"; d="$HG_UVL_P"; else d="$base"; fi
  if [ -n "$proj" ]; then _hg_guard_uv_phys "$proj" "$d"; s="$HG_UVL_P"; else s="$d"; fi
  # uv run <.py script with a PEP 723 block>: the script's own dependencies, not the project's
  if [ "$sub" = run ] && [ -n "$cmd" ]; then
    case "$cmd" in
      -|*://*) ;;
      *) case "$cmd" in /*) a="$cmd" ;; *) a="$d/$cmd" ;; esac
         _hg_guard_uv_inline "$a" && { HG_UVL_SCRIPT=1; return 1; } ;;
    esac
  fi
  while :; do
    if [ -f "$s/pyproject.toml" ]; then HG_UVL_D0="$s"; break; fi
    [ "$s" = / ] && return 1
    s="${s%/*}"; [ -n "$s" ] || s=/
  done
  list="${HIVEGUARD_COMPROMISED:-$HOME/.hiveguard/compromised}"
  case "$list" in /*) ;; *) list="$PWD/$list" ;; esac
  HG_UVL_SUB="$sub"; HG_UVL_FROZEN="$frozen"
  r=$'\t'
  # the sub-command is part of the key: the ordinary dim line names it
  HG_UVL_KEY="$HG_UVL_D0$r$sub$r$frozen$r$list"
  # its parts TAB-separated: a part that holds a TAB or a newline, no cache
  case "$HG_UVL_D0$list" in *$'\t'*|*$'\n'*|*$'\r'*) HG_UVL_KEY="" ;; esac
  return 0
}
# _hg_guard_uv_stat <files…> — HG_UVL_STAT: one line naming each file present
# with its inode, size and modification time (nanoseconds); the same commands
# as bin/compromised-list's _uvl_stat (BSD flags first on macOS and the BSDs,
# GNU flags first elsewhere; the other form when the first gives nothing, as
# with GNU coreutils first on a Mac's PATH).
_hg_guard_uv_stat() {
  case "${OSTYPE-}" in
    darwin*|*bsd*|dragonfly*)
      HG_UVL_STAT="$(command stat -L -n -f '%N:%i:%z:%Fm;' "$@" 2>/dev/null)"
      [ -n "$HG_UVL_STAT" ] || HG_UVL_STAT="$(command stat -L --printf '%n:%i:%s:%y;' "$@" 2>/dev/null)" ;;
    *)
      HG_UVL_STAT="$(command stat -L --printf '%n:%i:%s:%y;' "$@" 2>/dev/null)"
      [ -n "$HG_UVL_STAT" ] || HG_UVL_STAT="$(command stat -L -n -f '%N:%i:%z:%Fm;' "$@" 2>/dev/null)" ;;
  esac
}
# _hg_guard_uv_cached — 0 when the cache holds a verdict for HG_UVL_KEY whose
# files are unchanged (then said as it needs to be); 1 for a full check. The
# lines holding the key are found by one `grep -F` (a full cache is read by
# grep, not line by line by the shell); the record is the one that STARTS
# with it (the key of /a is also inside the key of /x/a). $1 = held: the
# line is kept in HG_GUARD_HELD instead of said.
_hg_guard_uv_cached() {
  local f="${HIVEGUARD_UV_LOCK_CACHE:-$HOME/.hiveguard/guard-uv-locks.tsv}" t=$'\t' n=$'\n' line rest sig code short p hold="${1-}"
  [ -n "$HG_UVL_KEY" ] && [ -f "$f" ] && [ -r "$f" ] || return 1
  line="$n$(command grep -F -e "$HG_UVL_KEY$t" -- "$f" 2>/dev/null)" || return 1
  case "$line" in *"$n$HG_UVL_KEY$t"*) ;; *) return 1 ;; esac
  rest="${line#*"$n$HG_UVL_KEY$t"}"; rest="${rest%%"$n"*}"
  case "$rest" in *"$t"*"$t"*"$t"?*) ;; *) return 1 ;; esac
  sig="${rest%%"$t"*}"; rest="${rest#*"$t"}"
  code="${rest%%"$t"*}"; rest="${rest#*"$t"}"
  short="${rest%%"$t"*}"; rest="${rest#*"$t"}"
  case "$code" in clean|info|none|partial|nolock) ;; *) return 1 ;; esac
  [ -n "$sig" ] || return 1
  set --
  if [ -n "${ZSH_VERSION-}" ]; then
    # zsh: one split at the TABs, empty fields dropped (eval: bash parses this file too)
    eval 'set -- ${(ps:\t:)rest}'
  else
    # bash: one split at the TABs (a loop of ${rest#…} is quadratic there);
    # no globbing, empty fields dropped
    p="$-"; set -f
    local IFS="$t"
    set -- $rest
    IFS=$' \t\n'
    case "$p" in *f*) ;; *) set +f ;; esac
  fi
  [ $# -gt 0 ] || return 1
  _hg_guard_uv_stat "$@"
  [ "$HG_UVL_STAT" = "$sig" ] || return 1
  case "$code" in
    info|partial|nolock)
      # said once per shell (info: the ordinary dim line; the rest: short)
      [ -n "$short" ] || return 1
      _hg_guard_seen "$short" && return 0
      if [ -n "$hold" ]; then
        # held (see _hg_guard_uv): the dim line kept for the caller
        if [ -t 2 ]; then HG_GUARD_HELD=$'\033[2m'"hiveguard: $short"$'\033[0m'; else HG_GUARD_HELD="hiveguard: $short"; fi
      else
        _hg_guard_dim "$short"
      fi
      HG_GUARD_SEEN="${HG_GUARD_SEEN-}$short
" ;;
  esac
  return 0
}
# _hg_guard_uv_lock — the uv.lock check, after _hg_guard_uv_lock_wants: from
# the cache for `uv run`, else by bin/compromised-list. 10 listed (stop).
_hg_guard_uv_lock() {
  # $1 = held: what it says is kept in HG_GUARD_HELD (cache hit included)
  HG_GUARD_HELD=""
  if [ "$HG_UVL_SUB" = run ] && [ -x "$HG_GUARD_DIR/compromised-list" ]; then
    _hg_guard_uv_cached "${1-}" && return 0
  fi
  if [ -n "${1-}" ]; then
    _hg_guard_list_held check-uv-lock "$HG_UVL_SUB" "$HG_UVL_D0" "$HG_UVL_FROZEN" "$HG_UVL_KEY" < /dev/null
  else
    _hg_guard_list check-uv-lock "$HG_UVL_SUB" "$HG_UVL_D0" "$HG_UVL_FROZEN" "$HG_UVL_KEY" < /dev/null
  fi
}

_hg_guard_uv() {
  local prog="$1" rc names="" lock="" held=""
  shift
  _hg_guard_absent "$prog" && return 127
  _hg_guard_uv_wants "$prog" "$@" && names=1
  HG_UVL_SCRIPT=""
  [ "$prog" = uv ] && _hg_guard_uv_lock_wants "$@" && lock=1
  if _hg_guard_in_add; then command "$prog" "$@"; return $?; fi
  # a script with its own dependencies (PEP 723, --script): they are not read
  [ -z "$HG_UVL_SCRIPT" ] || _hg_guard_dim "not checked: the script's own dependencies (uv installs them for the script; hiveguard does not read them)"
  [ -n "$names$lock" ] || { command "$prog" "$@"; return $?; }
  if [ -z "$lock" ]; then
    _hg_guard_list check-uv "$prog" "$@"; rc=$?
    case "$rc" in
      1) return 2 ;;
      129|130|143) return "$rc" ;;      # interrupted: uv does not run
    esac
    command "$prog" "$@"; return $?
  fi
  # Both checks (uv add, uv run --with): the names first, and a listed one
  # stops before the lock is read. What the names check says otherwise ("…
  # uv runs as typed") is held, and said only once the lock has not stopped
  # the command, just before the lock's own line (held too, a cache hit
  # included); a stop by the lock prints its block alone. An answer that
  # cannot be read in held mode (97) stops the command.
  if [ -n "$names" ]; then
    _hg_guard_list_held check-uv "$prog" "$@"; rc=$?
    held="$HG_GUARD_HELD"; HG_GUARD_HELD=""
    case "$rc" in
      1) [ -z "$held" ] || printf '%s\n' "$held" >&2; return 2 ;;
      129|130|143) return "$rc" ;;      # interrupted: uv does not run
      97) [ -z "$held" ] || printf '%s\n' "$held" >&2
          _hg_guard_warn "not checked: the answer of hiveguard's list reader could not be read; uv was not run (run it again, or check the whole tree first: hiveguard add uv …)"
          return 2 ;;
    esac
    _hg_guard_uv_lock held; rc=$?
  else
    _hg_guard_uv_lock; rc=$?
  fi
  case "$rc" in
    10|129|130|143|97) ;;
    *) [ -z "$held" ] || printf '%s\n' "$held" >&2 ;;
  esac
  if [ -n "$names" ]; then
    [ -z "$HG_GUARD_HELD" ] || printf '%s\n' "$HG_GUARD_HELD" >&2
    HG_GUARD_HELD=""
  fi
  case "$rc" in
    10) return 2 ;;
    0|2|3|4) ;;
    129|130|143) return "$rc" ;;      # interrupted (hangup, Ctrl-C, kill): uv does not run
    97) _hg_guard_warn "not checked: the answer of hiveguard's list reader could not be read; uv was not run (run it again, or check the whole tree first: hiveguard add uv …)"
        return 2 ;;
    *) _hg_guard_nchk "the uv.lock check failed (exit $rc, no verdict); running unchecked" ;;
  esac
  command "$prog" "$@"
}

# --- cargo: the list has no crates; RustSec does ------------------------------
_hg_guard_cargo() {
  local rc
  _hg_guard_absent cargo && return 127
  case "${1:-}" in
    add|install|update|build)
      if command -v cargo-audit >/dev/null 2>&1; then
        command cargo "$@"; rc=$?
        _hg_guard_info "cargo: checking against the RustSec database (cargo audit)..."
        command cargo audit
        return "$rc"
      fi
      _hg_guard_dim "for Rust, install an auditor: cargo install cargo-audit (hiveguard's list has no crates)" ;;
  esac
  command cargo "$@"
}

# Helpers-only reload (see hiveguard_guard_ensure below): stop before the
# public definitions, so a reload never replaces a wrapper that another guard
# (hiveguard strict mode) has put around them.
[ -n "${HG_GUARD_HELPERS_ONLY:-}" ] && return 0

# --- Shell snapshots (Claude Code) -------------------------------------------
# Claude Code does not source ~/.zshrc per command: it replays a snapshot of
# the shell's functions that drops every `_`-prefixed one and all variables.
# The public functions below survive; the `_hg_guard_*` helpers and HG_GUARD_*
# settings do not. So each public function first calls this loader, which
# re-sources this file (helpers only) by its absolute path, baked in at
# definition time. If the file is gone, it says so and the command runs
# unchecked instead of failing with 127.
eval "function hiveguard_guard_ensure {
  type _hg_guard_node >/dev/null 2>&1 && return 0
  HG_GUARD_HELPERS_ONLY=1
  . $(printf '%q' "$HG_GUARD_SELF") 2>/dev/null
  unset HG_GUARD_HELPERS_ONLY
  type _hg_guard_node >/dev/null 2>&1 && return 0
  echo \"hiveguard: not checked: the shell guard could not be loaded ($(printf '%q' "$HG_GUARD_SELF")); running unchecked\" >&2
  return 1
}"

# Every wrapper is defined as `function name { … }`: neither zsh nor bash
# alias-expands a name in that form, so a user's alias (`alias pip=pip3`,
# `alias npm=pnpm`) never breaks loading the guard or redefines another
# wrapper. Such an alias still expands first when typed: `pip` → `pip3` reaches
# the guarded pip3; an alias to a full path (`alias pip=/x/bin/pip`) is not
# guarded (the guard works by name).
function npm   { hiveguard_guard_ensure || { command npm  "$@"; return $?; }; _hg_guard_node npm  "$@"; }
function pnpm  { hiveguard_guard_ensure || { command pnpm "$@"; return $?; }; _hg_guard_node pnpm "$@"; }
function yarn  { hiveguard_guard_ensure || { command yarn "$@"; return $?; }; _hg_guard_node yarn "$@"; }
function bun   { hiveguard_guard_ensure || { command bun  "$@"; return $?; }; _hg_guard_node bun  "$@"; }
function pip   { hiveguard_guard_ensure || { command pip  "$@"; return $?; }; _hg_guard_pip 1 pip "$@"; }
function pip3  { hiveguard_guard_ensure || { command pip3 "$@"; return $?; }; _hg_guard_pip 1 pip3 "$@"; }
function go    { hiveguard_guard_ensure || { command go   "$@"; return $?; }; _hg_guard_go "$@"; }
function cargo { hiveguard_guard_ensure || { command cargo "$@"; return $?; }; _hg_guard_cargo "$@"; }
function uv    { hiveguard_guard_ensure || { command uv   "$@"; return $?; }; _hg_guard_uv uv "$@"; }
function uvx   { hiveguard_guard_ensure || { command uvx  "$@"; return $?; }; _hg_guard_uv uvx "$@"; }

# --- python, python3, python3.N, pip3.N (owner decision, 5 Dec 2026) ----------
# `python3 -m pip install …` is checked like `pip install …`. Every other use
# of python passes straight through: a plain run (a script, -c, -, no
# arguments) is one `case` before `command`; a run starting with other options
# is read in the shell (no subprocess) and runs as typed, silently.
# pip, pip3, python and python3 are always wrapped, present or not, as pip
# always was: a virtual environment activated later puts its own python and
# pip on PATH, and those must be guarded. So `command -v python` names a
# function even where no python is installed; calling it then gives the
# shell's "command not found" and 127. Versioned names (python3.12, pip3.12)
# are wrapped only when that program is on PATH when the guard is sourced.
# A python name the user has made their own function (not this guard's, not
# strict mode's bare wrapper) is left alone. A user alias is not a reason to
# skip: it expands first anyway (`python=python3` reaches the python3 wrapper).
_hg_guard_def_py() {
  local n="$1" body
  if typeset -f "$n" >/dev/null 2>&1; then
    body="$(typeset -f "$n")"
    case "$body" in
      *hiveguard_guard_py_pip*) ;;
      *_hiveguard_strict_gate*) typeset -f "_hiveguard_strict_orig_$n" >/dev/null 2>&1 && return 0 ;;
      *) return 0 ;;
    esac
  fi
  eval "function $n {
  if [ -n \"\${ZSH_VERSION:-}\" ]; then
    whence -p $n >/dev/null 2>&1 || { printf 'zsh: command not found: %s\n' $n >&2; return 127; }
  else
    type -P $n >/dev/null 2>&1 || { printf '%s: command not found\n' $n >&2; return 127; }
  fi
  case \"\${1-}\" in
    -c*|-|[!-]*|'') command $n \"\$@\"; return \$? ;;
  esac
  hiveguard_guard_py_pip \"\$@\" || { command $n \"\$@\"; return \$?; }
  if ! hiveguard_guard_ensure 2>/dev/null; then
    case \"\$HG_GUARD_PY_SUB\" in
      -V|--version|-h|--help) ;;
      install|-*) hiveguard_guard_ensure ;;
    esac
    command $n \"\$@\"; return \$?
  fi
  _hg_guard_pip \"\$((HG_GUARD_PY_K + 1))\" $n \"\$@\"
}"
}
_hg_guard_def_found() {
  local rest="${PATH-}:" d f n seen=" " hg_ng="" hg_fg=""
  case ":${SHELLOPTS-}:" in *:posix:*) return 0 ;; esac   # bash --posix: no dots in names
  if [ -n "${ZSH_VERSION:-}" ]; then
    setopt localoptions nullglob
  else
    shopt -q nullglob && hg_ng=1; shopt -q failglob && hg_fg=1
    shopt -s nullglob; shopt -u failglob
  fi
  while [ -n "$rest" ]; do
    d="${rest%%:*}"; rest="${rest#*:}"
    case "$d" in /*) ;; *) continue ;; esac
    for f in "$d"/python3.[0-9]* "$d"/pip3.[0-9]*; do
      n="${f##*/}"
      case "${n#*3.}" in ''|*[!0-9]*) continue ;; esac
      case "$seen" in *" $n "*) continue ;; esac
      [ -f "$f" ] && [ -x "$f" ] || continue
      seen="$seen$n "
      case "$n" in
        python*) _hg_guard_def_py "$n" ;;
        pip*) eval "function $n { hiveguard_guard_ensure || { command $n \"\$@\"; return \$?; }; _hg_guard_pip 1 $n \"\$@\"; }" ;;
      esac
    done
  done
  if [ -z "${ZSH_VERSION:-}" ]; then
    [ -n "$hg_ng" ] || shopt -u nullglob
    [ -z "$hg_fg" ] || shopt -s failglob
  fi
  return 0
}
_hg_guard_def_py python
_hg_guard_def_py python3
_hg_guard_def_found
unset -f _hg_guard_def_py _hg_guard_def_found

# --- update reminder (owner decision, 7 Dec 2026) ----------------------------
# hiveguard never updates itself. The daily scan writes the latest release it
# found to ~/.hiveguard/latest-release ("X.Y.Z <epoch>", bin/release-check);
# here a new interactive terminal only reads that file and prints ONE line
# while the installed version is older. No network and no process: `read`,
# `case` and shell arithmetic on digits already checked. Nothing in the files
# is ever evaluated or printed as found: only a valid X.Y.Z is shown.
# Nothing is printed when: the shell is not interactive or stderr is not a
# terminal; the line was already shown in this shell (the guard sourced
# twice); update_reminder=0|off|no|false in ~/.hiveguard/config, or
# HIVEGUARD_UPDATE_REMINDER=0 (one shell; when set, it wins over the file);
# a file is missing or malformed; the record is older than 30 days or from
# the future (zsh and bash 4.2+: the shell's own clock; bash 3.2 has none
# without a process, so there the lookup removes a record that old).
# The installed version: VERSION next to bin/ (Homebrew), else
# ~/.hiveguard/installed-version (written by the installer, `hiveguard
# update` and each lookup).
_hg_guard_rel() {  # <X.Y.Z> → 0 and HG_GUARD_R1..3 when a plain release number
  local r1 r2 r3 p
  case "$1" in ''|*[!0-9.]*) return 1 ;; esac
  r1="${1%%.*}"; p="${1#*.}"
  [ "$p" != "$1" ] || return 1
  r2="${p%%.*}"; r3="${p#*.}"
  [ "$r3" != "$p" ] || return 1
  for p in "$r1" "$r2" "$r3"; do
    case "$p" in ''|*.*|0?*|???????*) return 1 ;; esac
  done
  HG_GUARD_R1="$r1"; HG_GUARD_R2="$r2"; HG_GUARD_R3="$r3"
}
_hg_guard_update_note() {
  local st="${HOME:-}/.hiveguard" rec inst cfg l off="" v="" t="" x="" iv="" brew="" now="" a1 a2 a3
  case $- in *i*) ;; *) return 0 ;; esac
  [ -t 2 ] || return 0
  [ -z "${HG_GUARD_UPDATE_SHOWN:-}" ] || return 0
  off="${HIVEGUARD_UPDATE_REMINDER:-}"
  if [ -z "$off" ]; then
    cfg="${HIVEGUARD_CONFIG:-$st/config}"
    if [ -f "$cfg" ] && [ -r "$cfg" ]; then
      # the same reading as hg_list_config (bin/add-catalogue.sh): one CR at
      # the end of a line dropped, the last line wins, the value trimmed of
      # spaces and tabs on both sides
      while IFS= read -r l || [ -n "$l" ]; do
        l="${l%$'\r'}"
        case "$l" in update_reminder=*) off="${l#update_reminder=}" ;; esac
      done < "$cfg"
      off="${off#"${off%%[! 	]*}"}"; off="${off%"${off##*[! 	]}"}"
    fi
  fi
  case "$off" in 0|off|OFF|Off|no|NO|No|false|FALSE|False) return 0 ;; esac
  rec="${HIVEGUARD_LATEST_RELEASE:-$st/latest-release}"
  [ -f "$rec" ] && [ -r "$rec" ] || return 0
  read -r v t x < "$rec" || [ -n "$v" ] || return 0
  _hg_guard_rel "$v" || return 0
  a1="$HG_GUARD_R1"; a2="$HG_GUARD_R2"; a3="$HG_GUARD_R3"
  case "$t" in ''|*[!0-9]*|0*|?????????????*) return 0 ;; esac
  if [ -f "${HG_GUARD_DIR%/*}/VERSION" ] && [ -r "${HG_GUARD_DIR%/*}/VERSION" ]; then
    while IFS= read -r l || [ -n "$l" ]; do
      case "$l" in version=*) iv="${l#version=}"; iv="${iv#v}" ;; method=brew) brew=1 ;; esac
    done < "${HG_GUARD_DIR%/*}/VERSION"
  fi
  if [ -z "$brew" ]; then
    iv=""
    inst="${HIVEGUARD_INSTALLED_VERSION:-$st/installed-version}"
    [ -f "$inst" ] && [ -r "$inst" ] || return 0
    read -r iv x < "$inst" || [ -n "$iv" ] || return 0
  fi
  _hg_guard_rel "$iv" || return 0
  if [ "$a1" -lt "$HG_GUARD_R1" ]; then return 0
  elif [ "$a1" -eq "$HG_GUARD_R1" ]; then
    if [ "$a2" -lt "$HG_GUARD_R2" ]; then return 0
    elif [ "$a2" -eq "$HG_GUARD_R2" ] && [ "$a3" -le "$HG_GUARD_R3" ]; then return 0
    fi
  fi
  # the clock: zsh's datetime module, bash 5's EPOCHSECONDS, bash 4.2's printf
  if [ -n "${ZSH_VERSION:-}" ]; then
    zmodload -F zsh/datetime p:EPOCHSECONDS 2>/dev/null
    now="${EPOCHSECONDS:-}"
  elif [ -n "${EPOCHSECONDS:-}" ]; then
    now="$EPOCHSECONDS"
  else
    printf -v now '%(%s)T' -1 2>/dev/null || now=""
  fi
  case "$now" in
    ''|*[!0-9]*) ;;
    *) [ $((now - t)) -le 2592000 ] && [ $((t - now)) -le 86400 ] || return 0 ;;
  esac
  HG_GUARD_UPDATE_SHOWN=1
  if [ -n "$brew" ]; then l="brew upgrade hiveguard"; else l="hiveguard update"; fi
  _hg_guard_say 33 "hiveguard: version $a1.$a2.$a3 is out, you have $HG_GUARD_R1.$HG_GUARD_R2.$HG_GUARD_R3 — update: $l"
}
_hg_guard_update_note
unset -f _hg_guard_update_note _hg_guard_rel
unset HG_GUARD_R1 HG_GUARD_R2 HG_GUARD_R3
