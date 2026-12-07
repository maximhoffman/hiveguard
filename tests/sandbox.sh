# sandbox.sh — the one way a test makes and removes its temp folder.
# Sourced by the tests (bash 3.2 and zsh); not a test itself (run.sh only runs
# *.test.sh / *.test.zsh).
#
#   hg_sandbox <prefix>    makes "${TMPDIR:-/tmp}/<prefix>.XXXXXX" and sets
#                          HG_SANDBOX (its physical path) and HG_SANDBOX_RAW (as
#                          mktemp printed it). <prefix> starts with "hg-". On
#                          any doubt it says why on stderr and EXITS 1, before
#                          the test creates or deletes anything.
#   hg_sandbox_cleanup     removes exactly the folder hg_sandbox made, after the
#                          same checks again; refuses (stderr, status 1)
#                          otherwise. For the caller's EXIT trap:
#                            hg_sandbox hg-name; T="$HG_SANDBOX"
#                            trap 'hg_sandbox_cleanup' EXIT
#
# Why (7 Dec 2026): `T="$(cd "$(mktemp -d …)" && pwd -P)"` with a failing
# mktemp is `cd ""`, which succeeds, so T was the current folder and the EXIT
# trap's rm -rf deleted a whole git worktree.

_HG_SB_REPO=""
_HG_SB_MADE=""
_HG_SB_PRE=""
_HG_SB_HOME0=""
_HG_SB_CWD0=""
if [ -n "${BASH_VERSION:-}" ]; then
  _hg_sb_self="${BASH_SOURCE[0]}"
else
  eval '_hg_sb_self="${(%):-%x}"'
fi
case "$_hg_sb_self" in */*) _hg_sb_self="${_hg_sb_self%/*}" ;; *) _hg_sb_self=. ;; esac
_HG_SB_REPO="$(cd -- "$_hg_sb_self/.." 2>/dev/null && pwd -P)" || _HG_SB_REPO=""
[ -n "$_HG_SB_REPO" ] && [ -f "$_HG_SB_REPO/tests/sandbox.sh" ] || _HG_SB_REPO=""
unset _hg_sb_self

_hg_sb_die() { printf 'sandbox: %s\n' "$1" >&2; exit 1; }

# _hg_sb_unsafe <path> <prefix> — prints the reason and returns 0 when <path>
# must not be used (or removed) as a sandbox; returns 1 when it may.
_hg_sb_unsafe() {
  local p="$1" pre="$2" o op
  [ -n "$p" ] || { echo "the path is empty"; return 0; }
  case "$p" in /*) ;; *) echo "not an absolute path: $p"; return 0 ;; esac
  [ "$p" != / ] || { echo "it is the root folder"; return 0; }
  [ -n "$pre" ] || { echo "no prefix is known"; return 0; }
  case "${p##*/}" in "$pre".?*) ;; *) echo "its name does not start with $pre.: $p"; return 0 ;; esac
  [ -n "$_HG_SB_REPO" ] || { echo "the repository root is unknown"; return 0; }
  for o in "${HOME:-}" "$_HG_SB_HOME0" "$_HG_SB_CWD0" "$_HG_SB_REPO"; do
    [ -n "$o" ] || continue
    [ "$p" != "$o" ] || { echo "it is HOME, the starting folder or the repository: $p"; return 0; }
    op="$(cd -- "$o" 2>/dev/null && pwd -P)" || op=""
    [ -z "$op" ] || [ "$p" != "$op" ] || { echo "it is HOME, the starting folder or the repository: $p"; return 0; }
  done
  return 1
}

hg_sandbox() {  # prefix
  local pre="${1:-}" base raw phys why
  case "$pre" in hg-?*) ;; *) _hg_sb_die "bad prefix '$pre' (must start with hg-)" ;; esac
  case "$pre" in */*) _hg_sb_die "bad prefix '$pre' (no slash)" ;; esac
  [ -n "$_HG_SB_REPO" ] || _hg_sb_die "the repository root could not be resolved"
  _HG_SB_HOME0="${HOME:-}"
  _HG_SB_CWD0="$(pwd -P)" || _hg_sb_die "the current folder could not be resolved"
  [ -n "$_HG_SB_CWD0" ] || _hg_sb_die "the current folder could not be resolved"
  base="${TMPDIR:-/tmp}"
  raw="$(mktemp -d "$base/$pre.XXXXXX")" || _hg_sb_die "mktemp failed under $base"
  [ -n "$raw" ] || _hg_sb_die "mktemp printed nothing"
  case "$raw" in /*) ;; *) _hg_sb_die "mktemp printed a relative path: $raw" ;; esac
  [ -d "$raw" ] && [ ! -L "$raw" ] || _hg_sb_die "mktemp's answer is not a folder: $raw"
  phys="$(cd -- "$raw" && pwd -P)" || _hg_sb_die "the physical path of $raw could not be resolved"
  [ -n "$phys" ] || _hg_sb_die "the physical path of $raw is empty"
  if why="$(_hg_sb_unsafe "$phys" "$pre")"; then _hg_sb_die "refusing $phys: $why"; fi
  _HG_SB_MADE="$phys"; _HG_SB_PRE="$pre"
  HG_SANDBOX="$phys"; HG_SANDBOX_RAW="$raw"
}

hg_sandbox_cleanup() {
  local p="$_HG_SB_MADE" why now
  [ -n "$p" ] || return 0                     # nothing was made
  if why="$(_hg_sb_unsafe "$p" "$_HG_SB_PRE")"; then
    printf 'sandbox: refusing to remove %s: %s\n' "$p" "$why" >&2; return 1
  fi
  if [ ! -e "$p" ] && [ ! -L "$p" ]; then _HG_SB_MADE=""; return 0; fi
  [ -d "$p" ] && [ ! -L "$p" ] || { printf 'sandbox: refusing to remove %s: no longer a folder\n' "$p" >&2; return 1; }
  now="$(cd -- "$p" && pwd -P)" || now=""
  [ "$now" = "$p" ] || { printf 'sandbox: refusing to remove %s: it now resolves to %s\n' "$p" "$now" >&2; return 1; }
  chmod -R u+w -- "$p" 2>/dev/null
  rm -rf -- "$p"
  _HG_SB_MADE=""
}
