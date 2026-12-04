#!/usr/bin/env bash
# =============================================================================
# hiveguard-guard.sh — hiveguard's shell guard: package installs checked
# against hiveguard's list of compromised packages.
#
# Wraps npm / pnpm / yarn / bun / pip / go (and points cargo to cargo-audit).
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
#                         real install.
#   go                    the modules named on the command before, go.mod after.
# A name listed with every version, or with the exact version asked for,
# stops the command. A name with only some versions listed and no exact
# version asked for gets a warning naming them. A check that cannot run says
# "not checked: <reason>" and the command runs as typed; a green line appears
# only after a check really ran, with what it was checked against.
#
# What it does NOT do: it knows only packages on the list. It is a "don't
# install the KNOWN-bad" filter, not a guarantee of clean. `hiveguard add`
# checks the whole resolved tree before an install, and inside it this guard
# steps aside.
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
_hg_guard_nchk() { _hg_guard_say 33 "⚠ hiveguard: not checked: $1"; }
_hg_guard_warn() { _hg_guard_say 33 "⚠ hiveguard: $1"; }

# _hg_guard_list <subcommand> <args…> — hiveguard's list, in bash.
_hg_guard_list() {
  if [ ! -x "$HG_GUARD_DIR/compromised-list" ]; then
    _hg_guard_nchk "hiveguard's list reader is missing ($HG_GUARD_DIR/compromised-list)"
    return 2
  fi
  "$HG_GUARD_DIR/compromised-list" "$@"
}

_hg_guard_is_install() {
  case "$1" in install|i|in|add|ci|update|up) return 0 ;; *) return 1 ;; esac
}

# Inside `hiveguard add` (HIVEGUARD_GUARD_CONTEXT=add) the guard steps aside:
# add checked the whole resolved tree before this install and compares the
# installed one after it.
_hg_guard_in_add() {
  [ "${HIVEGUARD_GUARD_CONTEXT:-}" = add ] || return 1
  _hg_guard_dim "the shell guard steps aside: hiveguard add checks this install itself"
  return 0
}

# --- npm, pnpm, yarn, bun ----------------------------------------------------
_hg_guard_node() {
  local mgr="$1" rc a g=""
  shift
  # Not an install command (run/test/ls/…): untouched.
  if ! _hg_guard_is_install "${1:-}"; then command "$mgr" "$@"; return $?; fi
  if _hg_guard_in_add; then command "$mgr" "$@"; return $?; fi
  _hg_guard_list check-command "$mgr" "$@"; rc=$?
  case "$rc" in
    1) return 2 ;;
    2) command "$mgr" "$@"; return $? ;;
  esac
  for a in "$@"; do case "$a" in -g|--global) g=--global ;; esac; done
  _hg_guard_info "$mgr: installing without running install scripts, then checking the lockfile against hiveguard's list..."
  command "$mgr" "$@" --ignore-scripts || { rc=$?; _hg_guard_say 31 "$mgr: install failed (exit $rc)"; return "$rc"; }
  _hg_guard_list check-project "$mgr" $g; rc=$?
  case "$rc" in
    0)
      case "$mgr" in
        npm|pnpm|yarn) _hg_guard_info "running the install scripts now ($mgr rebuild)"; command "$mgr" rebuild ;;
        bun) : ;;  # bun runs no dependency scripts without trustedDependencies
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
      case "$mgr" in
        bun) : ;;
        *) _hg_guard_warn "the install scripts were NOT run, as the installed packages were not checked; when you trust them: $mgr rebuild" ;;
      esac ;;
  esac
  return 0
}

# --- pip: the plan before the install ----------------------------------------
_hg_guard_pip() {
  local mgr="$1" rc report
  shift
  if [ "${1:-}" != install ]; then command "$mgr" "$@"; return $?; fi
  if _hg_guard_in_add; then command "$mgr" "$@"; return $?; fi
  _hg_guard_list check-command pip "$@"; rc=$?
  case "$rc" in
    1) return 2 ;;
    2) command "$mgr" "$@"; return $? ;;
  esac
  report="$(mktemp "${TMPDIR:-/tmp}/hiveguard-pip-plan.XXXXXX")" || {
    _hg_guard_nchk "no temporary file for pip's install plan; $mgr installs as typed"
    command "$mgr" "$@"; return $?
  }
  _hg_guard_info "computing pip's install plan (--dry-run) and checking it against hiveguard's list..."
  if ! command "$mgr" "$@" --dry-run --quiet --report "$report" >/dev/null 2>&1; then
    rm -f "$report"
    _hg_guard_nchk "pip could not compute an install plan (--dry-run --report needs pip 23 or later); $mgr installs as typed"
    command "$mgr" "$@"; return $?
  fi
  _hg_guard_list check-pip-plan "$report"; rc=$?
  rm -f "$report"
  [ "$rc" = 1 ] && return 2
  command "$mgr" "$@"
}

# --- go: names before, go.mod after (go runs no install scripts; go.sum pins
# the downloads) ---------------------------------------------------------------
_hg_guard_go() {
  local rc prc
  case "${1:-}" in get|install|mod|build) ;; *) command go "$@"; return $? ;; esac
  if _hg_guard_in_add; then command go "$@"; return $?; fi
  _hg_guard_list check-command go "$@"; rc=$?
  [ "$rc" = 1 ] && return 2
  command go "$@"; rc=$?
  [ "$rc" = 0 ] || return "$rc"
  _hg_guard_list check-project go; prc=$?
  if [ "$prc" = 1 ]; then
    printf '%s\n' "Roll back:  git checkout -- go.mod go.sum" >&2
    return 2
  fi
  return 0
}

# --- cargo: the list has no crates; RustSec does ------------------------------
_hg_guard_cargo() {
  local rc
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
eval "hiveguard_guard_ensure() {
  type _hg_guard_node >/dev/null 2>&1 && return 0
  HG_GUARD_HELPERS_ONLY=1
  . $(printf '%q' "$HG_GUARD_SELF") 2>/dev/null
  unset HG_GUARD_HELPERS_ONLY
  type _hg_guard_node >/dev/null 2>&1 && return 0
  echo \"hiveguard: not checked: the shell guard could not be loaded ($(printf '%q' "$HG_GUARD_SELF")); running unchecked\" >&2
  return 1
}"

npm()   { hiveguard_guard_ensure || { command npm  "$@"; return $?; }; _hg_guard_node npm  "$@"; }
pnpm()  { hiveguard_guard_ensure || { command pnpm "$@"; return $?; }; _hg_guard_node pnpm "$@"; }
yarn()  { hiveguard_guard_ensure || { command yarn "$@"; return $?; }; _hg_guard_node yarn "$@"; }
bun()   { hiveguard_guard_ensure || { command bun  "$@"; return $?; }; _hg_guard_node bun  "$@"; }
pip()   { hiveguard_guard_ensure || { command pip  "$@"; return $?; }; _hg_guard_pip pip "$@"; }
go()    { hiveguard_guard_ensure || { command go   "$@"; return $?; }; _hg_guard_go "$@"; }
cargo() { hiveguard_guard_ensure || { command cargo "$@"; return $?; }; _hg_guard_cargo "$@"; }
