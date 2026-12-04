#!/usr/bin/env bash
# The shell guard's former file name, kept so that an existing line in
# ~/.zshrc that sources it keeps working. It only loads hiveguard-guard.sh
# from the folder this file really lives in. New setups source
# hiveguard-guard.sh directly (see README, "Shell guard").
_hg_guard_old="${BASH_SOURCE[0]:-$0}"
case "$_hg_guard_old" in /*) ;; *) _hg_guard_old="$PWD/$_hg_guard_old" ;; esac
_hg_guard_m=0
while [ -L "$_hg_guard_old" ] && [ "$_hg_guard_m" -lt 10 ]; do
  _hg_guard_l="$(readlink "$_hg_guard_old")"
  case "$_hg_guard_l" in /*) _hg_guard_old="$_hg_guard_l" ;; *) _hg_guard_old="${_hg_guard_old%/*}/$_hg_guard_l" ;; esac
  _hg_guard_m=$((_hg_guard_m + 1))
done
if [ -f "${_hg_guard_old%/*}/hiveguard-guard.sh" ]; then
  . "${_hg_guard_old%/*}/hiveguard-guard.sh"
else
  echo "hiveguard: not checked: the shell guard is not next to ${_hg_guard_old} (hiveguard-guard.sh); installs run unchecked" >&2
fi
unset _hg_guard_old _hg_guard_m _hg_guard_l
