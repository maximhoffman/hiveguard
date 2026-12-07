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
#                         command (exit 2). A clean `uv sync` says so in one
#                         green line, a clean `uv run` says nothing (its
#                         verdict is kept per lock, so a repeat costs one
#                         stat). A stale lock (a pyproject.toml newer, without
#                         --frozen/--locked), git/URL entries or no uv.lock
#                         yet: one yellow line. Outside a project, and where
#                         uv installs nothing from the lock (--no-sync,
#                         --no-project, --script, inline-metadata scripts),
#                         silent, with no process started first; so are
#                         other commands that name no package (uv lock, …).
#   go                    `go get`, `go install`, `go mod tidy|download`: the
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
# without --with, …) skip this check; `uv sync` and `uv run` then get the
# uv.lock check below.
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
      --cache-dir|--color|--config-file|--directory|--project|--allow-insecure-host|--trusted-host) skip=1 ;;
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

# --- uv sync, uv run: the project's uv.lock (owner decision, 7 Dec 2026) ------
# Before `uv sync` and `uv run`, every package and version in the project's
# uv.lock is checked against the list (bin/compromised-list check-uv-lock): a
# listed one stops the command (exit 2, uv not run). Skipped silently where
# uv does not install from the lock: `uv run --no-sync | --no-project |
# --script`, a script with inline metadata (`# /// script`), `uv sync
# --dry-run | --check | --script`, --help, and UV_NO_SYNC / UV_NO_PROJECT set
# true. Outside a project (no pyproject.toml from the folder uv starts in up
# to /) nothing is looked at beyond those tests: no process starts before uv.
# A clean `uv run` says nothing; its verdict is kept per lock (path, size,
# time, inode of every file it rests on, the list's files too) in
# HIVEGUARD_UV_LOCK_CACHE (~/.hiveguard/guard-uv-locks.tsv), so an unchanged
# project costs one `stat` per run. A listed verdict is never kept.
# _hg_guard_uv_true <value> — 0 when an environment value means "true".
_hg_guard_uv_true() {
  case "$1" in 1|[Tt][Rr][Uu][Ee]|[Yy][Ee][Ss]|[Yy]|[Oo][Nn]) return 0 ;; esac
  return 1
}
# _hg_guard_uv_abs <path> <base> — the path made absolute against <base>,
# with `.`, `..` and repeated slashes folded away (no process, no symlinks
# followed). Sets HG_UVL_P.
_hg_guard_uv_abs() {
  local p="$1" out="" w
  case "$p" in /*) ;; *) p="$2/$p" ;; esac
  p="$p/"
  while [ -n "$p" ]; do
    w="${p%%/*}"; p="${p#*/}"
    case "$w" in
      ''|.) ;;
      ..) out="${out%/*}" ;;
      *) out="$out/$w" ;;
    esac
  done
  HG_UVL_P="${out:-/}"
}
# _hg_guard_uv_inline <file> — 0 when the file holds a PEP 723 block
# (`# /// script`); read with the shell's own `read`, at most 2000 lines.
_hg_guard_uv_inline() {
  local l n=0
  [ -f "$1" ] && [ -r "$1" ] || return 1
  while IFS= read -r l || [ -n "$l" ]; do
    case "$l" in '# /// script'|'# /// script'$'\r') return 0 ;; esac
    n=$((n + 1)); [ "$n" -lt 2000 ] || return 1
  done < "$1"
  return 1
}
# _hg_guard_uv_lock_wants <uv arguments…> — 0 when the command is a `uv sync`
# or `uv run` that installs from a project found on disk. Sets HG_UVL_SUB,
# HG_UVL_D0 (the first folder with a pyproject.toml, from where uv starts
# upward), HG_UVL_FROZEN (1 with --frozen / --locked) and HG_UVL_KEY. Only
# string and file tests: a pass-through starts no process.
_hg_guard_uv_lock_wants() {
  local a sub="" dir="" proj="" skip="" frozen=0 cmd="" s c d list
  HG_UVL_SUB=""; HG_UVL_D0=""; HG_UVL_FROZEN=0; HG_UVL_KEY=""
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
      --cache-dir|--color|--config-file|--allow-insecure-host|--trusted-host) skip=1 ;;
      -h|--help|-V|--version) return 1 ;;
      --*) ;;
      -*) case "$a" in *[hV]*) return 1 ;; esac ;;
      run|sync) sub="$a"; break ;;
      init|add|remove|version|lock|export|tree|format|check|audit|tool|python|pip|venv|build|publish|cache|self|auth|workspace|generate-shell-completion|help) return 1 ;;
      *) ;;      # the value of an option the guard does not know: read on
    esac
  done
  case "$sub" in
    sync)
      while [ $# -gt 0 ]; do
        a="$1"; shift
        case "$skip" in
          dir) dir="$a"; skip=""; continue ;;
          proj) proj="$a"; skip=""; continue ;;
        esac
        case "$a" in
          --) break ;;
          -h|--help|--dry-run|--check|--script|--script=*) return 1 ;;
          --frozen|--locked) frozen=1 ;;
          --directory) skip=dir ;;
          --directory=*) dir="${a#*=}" ;;
          --project) skip=proj ;;
          --project=*) proj="${a#*=}" ;;
          --*) ;;
          -*) case "$a" in *h*) return 1 ;; esac ;;
        esac
      done ;;
    run)
      _hg_guard_uv_true "${UV_NO_SYNC-}" && return 1
      _hg_guard_uv_true "${UV_NO_PROJECT-}" && return 1
      # uv's own options, up to the command word or `--` (uv 0.13's option
      # table for run: the ones that take a value skip the next word; an
      # option in no table is taken as one without a value)
      while [ $# -gt 0 ]; do
        a="$1"; shift
        case "$skip" in
          dir) dir="$a"; skip=""; continue ;;
          proj) proj="$a"; skip=""; continue ;;
          1) skip=""; continue ;;
        esac
        case "$a" in
          --) cmd="${1-}"; break ;;
          -h|--help|--no-sync|--no-project|--no_workspace|--script) return 1 ;;
          --frozen|--locked) frozen=1 ;;
          --directory) skip=dir ;;
          --directory=*) dir="${a#*=}" ;;
          --project) skip=proj ;;
          --project=*) proj="${a#*=}" ;;
          --*=*) ;;
          --allow-insecure-host|--trusted-host|--cache-dir|--color|--config-file|--config-setting|--config-settings|--config-settings-package|--default-index|--env-file|--exclude-newer|--exclude-newer-package|--extra|--extra-index-url|--find-links|--fork-strategy|--group|--index|--index-strategy|--index-url|--keyring-provider|--link-mode|--no-binary-package|--no-build-isolation-package|--no-build-package|--no-editable-package|--no-extra|--no-group|--no-sources-package|--only-group|--package|--prerelease|--prerelease-package|--python|--python-platform|--refresh-package|--reinstall-package|--resolution|--upgrade-group|--upgrade-package|--with|--with-editable|--with-requirements) skip=1 ;;
          --*) ;;
          -*)
            # a bundle of short options: no-value letters, then at most one
            # that takes a value (the rest of the word, or the next word)
            s="${a#-}"
            while [ -n "$s" ]; do
              c="${s%"${s#?}"}"; s="${s#?}"
              case "$c" in
                h|s) return 1 ;;
                C|f|i|p|P|w) [ -n "$s" ] || skip=1; break ;;
              esac
            done ;;
          *) cmd="$a"; break ;;
        esac
      done ;;
    *) return 1 ;;
  esac
  [ -n "$skip" ] && [ "$skip" != 1 ] && return 1          # --directory with no value: uv's error
  _hg_guard_uv_true "${UV_FROZEN-}" && frozen=1
  _hg_guard_uv_true "${UV_LOCKED-}" && frozen=1
  [ -n "$proj" ] || proj="${UV_PROJECT-}"
  # where uv starts: --directory (from here), then --project (from there)
  _hg_guard_uv_abs "${dir:-.}" "$PWD"; d="$HG_UVL_P"
  if [ -n "$proj" ]; then _hg_guard_uv_abs "$proj" "$d"; s="$HG_UVL_P"; else s="$d"; fi
  # uv run <script with inline metadata>: the script's own dependencies, not the project's
  if [ "$sub" = run ] && [ -n "$cmd" ]; then
    case "$cmd" in
      -|*://*) ;;
      *) _hg_guard_uv_abs "$cmd" "$d"; _hg_guard_uv_inline "$HG_UVL_P" && return 1 ;;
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
  HG_UVL_KEY="$HG_UVL_D0|$frozen|$list"
  case "$HG_UVL_KEY" in *$'\t'*|*$'\n'*|*$'\r'*) HG_UVL_KEY="" ;; esac
  return 0
}
# _hg_guard_uv_stat <files…> — one line naming each file present with its
# inode, size and modification time (nanoseconds); the same command as
# bin/compromised-list's _uvl_stat.
_hg_guard_uv_stat() {
  case "${OSTYPE-}" in
    darwin*|*bsd*|dragonfly*) command stat -L -n -f '%N:%i:%z:%Fm;' "$@" 2>/dev/null ;;
    *) command stat -L --printf '%n:%i:%s:%y;' "$@" 2>/dev/null ;;
  esac
}
# _hg_guard_uv_cached — 0 when the cache holds a verdict for HG_UVL_KEY whose
# files are unchanged (then said as it needs to be); 1 for a full check.
_hg_guard_uv_cached() {
  local f="${HIVEGUARD_UV_LOCK_CACHE:-$HOME/.hiveguard/guard-uv-locks.tsv}" t=$'\t' l line="" rest sig code short p now
  [ -n "$HG_UVL_KEY" ] && [ -f "$f" ] && [ -r "$f" ] || return 1
  while IFS= read -r l || [ -n "$l" ]; do
    case "$l" in "$HG_UVL_KEY$t"*) line="$l" ;; esac
  done < "$f" 2>/dev/null
  [ -n "$line" ] || return 1
  rest="${line#"$HG_UVL_KEY$t"}"
  case "$rest" in *"$t"*"$t"*"$t"?*) ;; *) return 1 ;; esac
  sig="${rest%%"$t"*}"; rest="${rest#*"$t"}"
  code="${rest%%"$t"*}"; rest="${rest#*"$t"}"
  short="${rest%%"$t"*}"; rest="${rest#*"$t"}"
  case "$code" in clean|none|partial|nolock) ;; *) return 1 ;; esac
  [ -n "$sig" ] || return 1
  set --
  while [ -n "$rest" ]; do
    case "$rest" in
      *"$t"*) p="${rest%%"$t"*}"; rest="${rest#*"$t"}" ;;
      *) p="$rest"; rest="" ;;
    esac
    [ -z "$p" ] || set -- "$@" "$p"
  done
  [ $# -gt 0 ] || return 1
  now="$(_hg_guard_uv_stat "$@")"
  [ "$now" = "$sig" ] || return 1
  case "$code" in
    partial|nolock)
      [ -n "$short" ] || return 1
      _hg_guard_seen "$short" && return 0
      _hg_guard_dim "$short"
      HG_GUARD_SEEN="${HG_GUARD_SEEN-}$short
" ;;
  esac
  return 0
}
# _hg_guard_uv_lock — the uv.lock check, after _hg_guard_uv_lock_wants: from
# the cache for `uv run`, else by bin/compromised-list. 1 listed (stop).
_hg_guard_uv_lock() {
  if [ "$HG_UVL_SUB" = run ] && [ -x "$HG_GUARD_DIR/compromised-list" ]; then
    _hg_guard_uv_cached && return 0
  fi
  _hg_guard_list check-uv-lock "$HG_UVL_SUB" "$HG_UVL_D0" "$HG_UVL_FROZEN" "$HG_UVL_KEY" < /dev/null
}

_hg_guard_uv() {
  local prog="$1" rc names="" lock=""
  shift
  _hg_guard_absent "$prog" && return 127
  _hg_guard_uv_wants "$prog" "$@" && names=1
  [ "$prog" = uv ] && _hg_guard_uv_lock_wants "$@" && lock=1
  [ -n "$names$lock" ] || { command "$prog" "$@"; return $?; }
  if _hg_guard_in_add; then command "$prog" "$@"; return $?; fi
  if [ -n "$names" ]; then
    _hg_guard_list check-uv "$prog" "$@"; rc=$?
    [ "$rc" = 1 ] && return 2
  fi
  if [ -n "$lock" ]; then
    _hg_guard_uv_lock; rc=$?
    [ "$rc" = 1 ] && return 2
  fi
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
