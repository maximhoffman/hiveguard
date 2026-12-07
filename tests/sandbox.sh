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

# Sourcing twice must not forget a sandbox that is already recorded.
_HG_SB_REPO=""
_HG_SB_MADE="${_HG_SB_MADE:-}"
_HG_SB_PRE="${_HG_SB_PRE:-}"
_HG_SB_HOME0="${_HG_SB_HOME0:-}"
_HG_SB_CWD0="${_HG_SB_CWD0:-}"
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

# _hg_sb_reason <path> <prefix> — sets _HG_SB_WHY to the reason <path> must
# not be used (or removed) as a sandbox, or to "" when it may. Called directly,
# never inside $(…): zsh 5.9 in an EXIT trap reports status 0 for a command
# substitution whose last command failed, so a status read through $(…)
# cannot be trusted there.
_hg_sb_reason() {
  local p="$1" pre="$2" o op
  _HG_SB_WHY=""
  [ -n "$p" ] || { _HG_SB_WHY="the path is empty"; return; }
  case "$p" in /*) ;; *) _HG_SB_WHY="not an absolute path: $p"; return ;; esac
  [ "$p" != / ] || { _HG_SB_WHY="it is the root folder"; return; }
  [ -n "$pre" ] || { _HG_SB_WHY="no prefix is known"; return; }
  case "${p##*/}" in "$pre".?*) ;; *) _HG_SB_WHY="its name does not start with $pre.: $p"; return ;; esac
  [ -n "$_HG_SB_REPO" ] || { _HG_SB_WHY="the repository root is unknown"; return; }
  [ -n "$_HG_SB_CWD0" ] || { _HG_SB_WHY="the starting folder is unknown"; return; }
  # Neither equal to nor an ancestor of the original HOME, the starting folder
  # or the repository (as written and physically). The current HOME only by
  # equality: the tests point HOME inside their own sandbox.
  [ "$p" != "${HOME:-}" ] || { _HG_SB_WHY="it is HOME: $p"; return; }
  op="$(cd -- "${HOME:-/nonexistent-hg-home}" 2>/dev/null && pwd -P)"   # empty when cd fails
  [ -z "$op" ] || [ "$p" != "$op" ] || { _HG_SB_WHY="it is HOME: $p"; return; }
  for o in "$_HG_SB_HOME0" "$_HG_SB_CWD0" "$_HG_SB_REPO"; do
    [ -n "$o" ] || continue
    case "$o/" in "$p"/*) _HG_SB_WHY="it is (or contains) the original HOME, the starting folder or the repository: $p"; return ;; esac
    op="$(cd -- "$o" 2>/dev/null && pwd -P)"   # empty when cd fails
    [ -n "$op" ] || continue
    case "$op/" in "$p"/*) _HG_SB_WHY="it is (or contains) the original HOME, the starting folder or the repository: $p"; return ;; esac
  done
  _HG_SB_OK=1
}

# _hg_sb_unsafe <path> <prefix> — 0 = unsafe, always with a non-empty
# _HG_SB_WHY; 1 = may be used. A check that ends with neither a reason nor its
# all-clear is unsafe too ("internal error"): never delete on doubt.
_hg_sb_unsafe() {
  _HG_SB_WHY=""; _HG_SB_OK=""
  _hg_sb_reason "$1" "$2"
  [ -z "$_HG_SB_WHY" ] || return 0
  [ "$_HG_SB_OK" != 1 ] || return 1
  _HG_SB_WHY="internal error: the safety check ended without a verdict"
  return 0
}

hg_sandbox() {  # prefix
  local pre="${1:-}" base raw phys why
  case "$pre" in hg-?*) ;; *) _hg_sb_die "bad prefix '$pre' (must start with hg-)" ;; esac
  case "$pre" in */*) _hg_sb_die "bad prefix '$pre' (no slash)" ;; esac
  [ -n "$_HG_SB_REPO" ] || _hg_sb_die "the repository root could not be resolved"
  [ -z "$_HG_SB_MADE" ] || _hg_sb_die "a sandbox is already recorded ($_HG_SB_MADE); one per test script"
  _HG_SB_HOME0="${HOME:-}"
  _HG_SB_CWD0="$(pwd -P)" || _hg_sb_die "the current folder could not be resolved"
  [ -n "$_HG_SB_CWD0" ] || _hg_sb_die "the current folder could not be resolved"
  base="${TMPDIR:-/tmp}"
  # A relative base would make mktemp create the folder inside the current one.
  case "$base" in /*) ;; *) _hg_sb_die "TMPDIR is not absolute: $base" ;; esac
  raw="$(mktemp -d "$base/$pre.XXXXXX")" || _hg_sb_die "mktemp failed under $base"
  [ -n "$raw" ] || _hg_sb_die "mktemp printed nothing"
  case "$raw" in /*) ;; *) _hg_sb_die "mktemp printed a relative path: $raw" ;; esac
  [ -d "$raw" ] && [ ! -L "$raw" ] || _hg_sb_die "mktemp's answer is not a folder: $raw"
  phys="$(cd -- "$raw" && pwd -P)" || _hg_sb_die "the physical path of $raw could not be resolved"
  [ -n "$phys" ] || _hg_sb_die "the physical path of $raw is empty"
  if _hg_sb_unsafe "$phys" "$pre"; then _hg_sb_die "refusing $phys: $_HG_SB_WHY"; fi
  _HG_SB_MADE="$phys"; _HG_SB_PRE="$pre"
  # The unresolved spelling, tidied textually only: repeated slashes (macOS's
  # TMPDIR ends in /) collapsed, no trailing slash.
  while :; do case "$raw" in *//*) raw="${raw%%//*}/${raw#*//}" ;; *) break ;; esac; done
  case "$raw" in /) ;; */) raw="${raw%/}" ;; esac
  HG_SANDBOX="$phys"; HG_SANDBOX_RAW="$raw"
}

hg_sandbox_cleanup() {
  local p="$_HG_SB_MADE" now
  [ -n "$p" ] || return 0                     # nothing was made
  if _hg_sb_unsafe "$p" "$_HG_SB_PRE"; then
    printf 'sandbox: refusing to remove %s: %s\n' "$p" "$_HG_SB_WHY" >&2; return 1
  fi
  if [ ! -e "$p" ] && [ ! -L "$p" ]; then _HG_SB_MADE=""; return 0; fi
  [ -d "$p" ] && [ ! -L "$p" ] || { printf 'sandbox: refusing to remove %s: no longer a folder\n' "$p" >&2; return 1; }
  now="$(cd -- "$p" && pwd -P)" || now=""
  [ "$now" = "$p" ] || { printf 'sandbox: refusing to remove %s: it now resolves to %s\n' "$p" "$now" >&2; return 1; }
  chmod -R u+w -- "$p" 2>/dev/null
  rm -rf -- "$p"
  _HG_SB_MADE=""
}
