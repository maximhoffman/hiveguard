# pm-protections.sh — sourced by doctor: which of the package managers'
# OWN supply-chain protections are on, read-only (hg_pm_doctor_lines).
#
# Sourced, never executed: no top-level side effects, safe under
# `set -euo pipefail`, bash 3.2. Information only: nothing here changes a
# setting; doctor shows the lines as ✓ or notes, never as warnings, so the
# health verdict (doctor --quiet) never depends on them.
#
# How settings are read, without network and without changes:
#   - a version with `<tool> --version`, and npm / pnpm settings with their own
#     `config get`, run from / with stdin from /dev/null, corepack downloads
#     and update notifiers off, and a time limit (HIVEGUARD_PM_TIMEOUT
#     seconds, default 5; the tests shorten it);
#   - Yarn, Bun and uv settings from their user-wide config file only.
# A tool that is not on PATH is skipped; a tool whose answer cannot be read
# gets one line "could not read <tool> settings". Only user-wide settings are
# read: a project's own config can differ.
#
# Sources (checked 8 Dec 2026, Context7 + the tools' release notes):
#   npm  — config definitions in npm/cli (workspaces/config/lib/definitions):
#          ignore-scripts; min-release-age (days, npm >= 11.10.0) with
#          min-release-age-exclude; npm 12 (8 Jul 2026) runs dependency install
#          scripts only when approved (allowScripts / npm approve-scripts),
#          dangerously-allow-all-scripts turns that off.
#   pnpm — pnpm.io docs/settings + blog/releases: pnpm 10 blocks dependency
#          build scripts by default (dangerouslyAllowAllBuilds undoes it);
#          minimumReleaseAge (minutes) since 10.16, with
#          minimumReleaseAgeExclude; pnpm 11 defaults it to 1440 (1 day),
#          a soft default (an exact fresh version still installs) until the
#          value is set explicitly.
#   yarn — yarnpkg/berry docs/features/security: npmMinimalAgeGate since 4.10
#          (on by default since 4.15; the default duration has changed
#          between versions, so none is stated; a bare number is minutes)
#          with npmPreapprovedPackages; enableScripts defaults to false since
#          4.14. Yarn 1 (classic): ignore-scripts. From / the global yarn
#          answers; a project can pin a newer Yarn through corepack.
#          Checked on a VM (8 Dec 2026): npm 11.21.3, pnpm 12.26.0, yarn
#          1.22.22 and 4.19.0, bun 1.4.5, uv 0.13.13.
#   bun  — bun.com docs/runtime/bunfig + pm/lifecycle: lifecycle scripts run
#          only for trustedDependencies (or Bun's built-in list);
#          install.minimumReleaseAge (seconds) since Bun 1.3, with
#          install.minimumReleaseAgeExcludes. Global file ~/.bunfig.toml or
#          $XDG_CONFIG_HOME/.bunfig.toml.
#   uv   — docs.astral.sh/uv reference/settings: exclude-newer accepts a
#          relative duration ("1 day") since uv 0.9.17, with
#          exclude-newer-package; user file $XDG_CONFIG_HOME/uv/uv.toml
#          (default ~/.config/uv/uv.toml); env UV_EXCLUDE_NEWER.
#   pip  — skipped: pip has no setting comparable to these that is worth a
#          user-wide default here.

# run_bounded (the bounded run with a watchdog) lives in add-gate.sh.
# shellcheck source=add-gate.sh
. "$(dirname "${BASH_SOURCE[0]}")/add-gate.sh" || return 1

HG_PM_TAB="$(printf '\t')"

# _hg_pm_ver_ge <a> <b> — 0 when version a >= b (numeric, three parts).
_hg_pm_ver_ge() {
  local a="$1" b="$2" i=0 x y
  local -a A B
  IFS=. read -r -a A <<<"$a"
  IFS=. read -r -a B <<<"$b"
  while [ "$i" -lt 3 ]; do
    x="${A[$i]:-0}"; y="${B[$i]:-0}"
    x="${x%%[!0-9]*}"; y="${y%%[!0-9]*}"
    [ -n "$x" ] || x=0; [ -n "$y" ] || y=0
    [ "$x" -gt "$y" ] && return 0
    [ "$x" -lt "$y" ] && return 1
    i=$((i + 1))
  done
  return 0
}

# _hg_pm_exec <tool> [args…] — run in the bounded runner's background
# subshell: from /, no stdin, no corepack download, no update notifier.
_hg_pm_exec() {
  cd / || exit 1
  exec env COREPACK_ENABLE_NETWORK=0 COREPACK_ENABLE_DOWNLOAD_PROMPT=0 \
    COREPACK_ENABLE_AUTO_PIN=0 NPM_CONFIG_UPDATE_NOTIFIER=false \
    npm_config_update_notifier=false NO_UPDATE_NOTIFIER=1 "$@" </dev/null
}

# _hg_pm_run <tool> [args…] — HG_PM_OUT = its stdout; the tool's status, or
# 124 when the time limit passed.
_hg_pm_run() {
  local rc=0
  : > "$_HG_PM_TMP/out"; : > "$_HG_PM_TMP/err"
  run_bounded "${HIVEGUARD_PM_TIMEOUT:-5}" "$_HG_PM_TMP/out" "$_HG_PM_TMP/err" _hg_pm_exec "$@" || rc=$?
  HG_PM_OUT="$(cat "$_HG_PM_TMP/out" 2>/dev/null || true)"
  HG_PM_OUT="${HG_PM_OUT//$'\r'/}"
  return "$rc"
}

# _hg_pm_version <tool> — HG_PM_VER = the first x.y[.z] in `<tool> --version`;
# 1 when it could not be read.
_hg_pm_version() {
  HG_PM_VER=""
  _hg_pm_run "$1" --version || return 1
  HG_PM_VER="$(printf '%s\n' "$HG_PM_OUT" | sed -n 's/^[^0-9]*\([0-9][0-9]*\.[0-9][0-9]*\(\.[0-9][0-9]*\)\{0,1\}\).*/\1/p' | head -n 1)"
  [ -n "$HG_PM_VER" ]
}

# _hg_pm_clean <value> — control characters (ESC included) removed, trimmed,
# a trailing " # comment" and one pair of surrounding quotes removed. Every
# config or environment value goes through it before it is printed.
_hg_pm_clean() {
  local s
  s="$(printf '%s' "$1" | tr -d '\000-\037\177')"
  s="${s%%[[:space:]]#*}"
  s="${s#"${s%%[![:space:]]*}"}"; s="${s%"${s##*[![:space:]]}"}"
  case "$s" in \"*\") s="${s#\"}"; s="${s%\"}" ;; \'*\') s="${s#\'}"; s="${s%\'}" ;; esac
  printf '%s' "$s"
}

# _hg_pm_file_ok <file> — 0 when it exists and can be read (or is absent: 0
# with nothing to read); 1 when it exists but cannot be read.
_hg_pm_file_ok() { [ ! -e "$1" ] || [ -r "$1" ]; }

# _hg_pm_yaml <file> <key> — the value of a top-level "key: value" line.
_hg_pm_yaml() {
  [ -f "$1" ] || return 0
  _hg_pm_clean "$(awk -v k="$2" '
    index($0, k ":") == 1 { v = substr($0, length(k) + 2); print v; exit }' "$1" 2>/dev/null || true)"
}

# _hg_pm_toml <file> <section> <key> — the value of key in [section], or of a
# dotted "section.key" at the top; section "" = the top level (before any
# [table]).
_hg_pm_toml() {
  [ -f "$1" ] || return 0
  _hg_pm_clean "$(awk -v s="$2" -v k="$3" '
    function val(line) { sub(/^[^=]*=[[:space:]]*/, "", line); return line }
    /^[[:space:]]*\[/ { t = $0; sub(/#.*/, "", t); gsub(/[[:space:]\[\]]/, "", t); cur = t; next }
    {
      line = $0; sub(/^[[:space:]]+/, "", line)
      key = line; sub(/[[:space:]]*=.*/, "", key)
      if (index(line, "=") == 0) next
      if (cur == s && key == k) { print val(line); exit }
      if (s != "" && cur == "" && key == s "." k) { print val(line); exit }
    }' "$1" 2>/dev/null || true)"
}

_hg_pm_ok()     { printf 'ok%s%s\n' "$HG_PM_TAB" "$1"; }
_hg_pm_note()   { printf 'note%s%s\n' "$HG_PM_TAB" "$1"; }
_hg_pm_remedy() { printf 'remedy%s%s\n' "$HG_PM_TAB" "$1"; }
_hg_pm_unread() { _hg_pm_note "could not read $1 settings"; }

# _hg_pm_on <value> — 0 when an age value means "on" (set, not 0/false/null).
_hg_pm_on() {
  case "$1" in ''|0|0[!0-9.]*|false|null|undefined) return 1 ;; esac
  case "$1" in 0s|0m|0d|0h|'0 '*) return 1 ;; esac
  return 0
}

# _hg_pm_off_desc <value> — "not set" for an empty/null value, else
# "<value> (off)", for the note of a setting that is off.
_hg_pm_off_desc() {
  case "$1" in ''|null|undefined) printf 'not set' ;; *) printf '%s (off)' "$1" ;; esac
}

# _hg_pm_unit <value> <unit> — a bare number gets its unit ("1440 minutes");
# a value with its own unit ("3d", "1 week") is left as it is.
_hg_pm_unit() {
  case "$1" in ''|*[!0-9]*) printf '%s' "$1" ;; *) printf '%s %s' "$1" "$2" ;; esac
}

# _hg_pm_corepack_shim <tool> — 0 when <tool> on PATH resolves (through its
# symlinks) into a corepack folder.
_hg_pm_corepack_shim() {
  local p t hops=0
  p="$(type -P "$1" 2>/dev/null)" || return 1
  while [ -L "$p" ] && [ "$hops" -lt 10 ]; do
    t="$(readlink "$p" 2>/dev/null)" || break
    case "$t" in /*) p="$t" ;; *) p="$(dirname "$p")/$t" ;; esac
    hops=$((hops + 1))
  done
  case "$p" in *corepack*) return 0 ;; esac
  return 1
}

# npm: config get prints key=value lines when asked for several keys.
_hg_pm_npm() {
  local v ign="" age="" danger="" k val
  _hg_pm_version npm || { _hg_pm_unread npm; return 0; }
  v="$HG_PM_VER"
  _hg_pm_run npm config get ignore-scripts min-release-age dangerously-allow-all-scripts \
    || { _hg_pm_unread npm; return 0; }
  while IFS='=' read -r k val; do
    val="$(_hg_pm_clean "$val")"
    case "$k" in
      ignore-scripts) ign="$val" ;;
      min-release-age) age="$val" ;;
      dangerously-allow-all-scripts) danger="$val" ;;
    esac
  done <<EOF
$HG_PM_OUT
EOF
  [ -n "$ign" ] || { _hg_pm_unread npm; return 0; }
  if [ "$ign" = true ]; then
    _hg_pm_ok "npm $v: dependencies' install scripts are off (ignore-scripts)"
  elif _hg_pm_ver_ge "$v" 12.0.0 && [ "$danger" != true ]; then
    _hg_pm_ok "npm $v: dependencies' install scripts run only for packages you approve (npm approve-scripts)"
  elif _hg_pm_ver_ge "$v" 12.0.0; then
    _hg_pm_note "npm $v: dangerously-allow-all-scripts is on, so every dependency's install scripts run"
    _hg_pm_remedy "npm config delete dangerously-allow-all-scripts"
  else
    _hg_pm_note "npm $v: dependencies' install scripts run on every install (npm 12 asks before running them)"
    _hg_pm_remedy "npm config set ignore-scripts true   (or update to npm 12; a package that builds on install then needs: npm rebuild <package>)"
  fi
  if ! _hg_pm_ver_ge "$v" 11.10.0; then
    _hg_pm_note "npm $v: new versions install the moment they are published; a minimum release age needs npm ≥ 11.10"
    _hg_pm_remedy "npm install -g npm@latest"
  elif _hg_pm_on "$age"; then
    _hg_pm_ok "npm $v: new versions wait $age day(s) before they install (min-release-age)"
  else
    _hg_pm_note "npm $v: new versions install the moment they are published (min-release-age is $(_hg_pm_off_desc "$age"))"
    _hg_pm_remedy "npm config set min-release-age 1   (an urgent security fix can skip the wait: min-release-age-exclude, newer npm)"
  fi
}

# _hg_pm_pnpm_get <key-camel> <key-kebab> — HG_PM_OUT = the value; "" when
# unset (pnpm prints "undefined"); 1 when pnpm did not answer.
_hg_pm_pnpm_get() {
  local val
  _hg_pm_run pnpm config get "$1" || return 1
  val="$(printf '%s\n' "$HG_PM_OUT" | head -n 1)"
  if [ "$val" = undefined ] || [ -z "$val" ]; then
    _hg_pm_run pnpm config get "$2" || return 1
    val="$(printf '%s\n' "$HG_PM_OUT" | head -n 1)"
  fi
  [ "$val" != undefined ] || val=""
  HG_PM_OUT="$(_hg_pm_clean "$val")"
}

_hg_pm_pnpm() {
  local v danger age
  _hg_pm_version pnpm || { _hg_pm_unread pnpm; return 0; }
  v="$HG_PM_VER"
  if ! _hg_pm_ver_ge "$v" 10.0.0; then
    _hg_pm_note "pnpm $v: dependencies' build scripts run on every install (pnpm 10 blocks them by default)"
    _hg_pm_remedy "pnpm self-update   (or update pnpm the way you installed it)"
  else
    _hg_pm_pnpm_get dangerouslyAllowAllBuilds dangerously-allow-all-builds || { _hg_pm_unread pnpm; return 0; }
    danger="$HG_PM_OUT"
    if [ "$danger" = true ]; then
      _hg_pm_note "pnpm $v: dangerouslyAllowAllBuilds is on, so every dependency's build scripts run"
      _hg_pm_remedy "pnpm config delete --global dangerouslyAllowAllBuilds"
    else
      _hg_pm_ok "pnpm $v: dependencies' build scripts run only for packages you allow"
    fi
  fi
  if ! _hg_pm_ver_ge "$v" 10.16.0; then
    _hg_pm_note "pnpm $v: new versions install the moment they are published; a minimum release age needs pnpm ≥ 10.16"
    # pnpm < 10 has had this command already (build scripts above)
    _hg_pm_ver_ge "$v" 10.0.0 && _hg_pm_remedy "pnpm self-update   (or update pnpm the way you installed it)"
    return 0
  fi
  _hg_pm_pnpm_get minimumReleaseAge minimum-release-age || { _hg_pm_unread pnpm; return 0; }
  age="$HG_PM_OUT"
  if [ -z "$age" ] && _hg_pm_ver_ge "$v" 11.0.0; then
    # Seen on pnpm 12.26.0: without an explicit value the 1-day default is
    # soft (an exact fresh version still installs when no older one fits).
    _hg_pm_ok "pnpm $v: waits 1 day before new versions by default (soft: an exact fresh version still installs; set minimum-release-age to make it strict)"
  elif _hg_pm_on "$age"; then
    _hg_pm_ok "pnpm $v: new versions wait $age minutes before they install (minimumReleaseAge)"
  else
    _hg_pm_note "pnpm $v: new versions install the moment they are published (minimumReleaseAge is $(_hg_pm_off_desc "$age"))"
    if _hg_pm_ver_ge "$v" 11.0.0; then
      _hg_pm_remedy "pnpm config delete --global minimumReleaseAge   (back to the 1-day default; an urgent security fix can skip the wait: minimumReleaseAgeExclude)"
    else
      _hg_pm_remedy "pnpm config set --global minimum-release-age 1440   (1 day; an urgent security fix can skip the wait: minimumReleaseAgeExclude)"
    fi
  fi
}

_hg_pm_yarn() {
  local v rc_yml="$HOME/.yarnrc.yml" scripts gate
  _hg_pm_version yarn || { _hg_pm_unread yarn; return 0; }
  v="$HG_PM_VER"
  if ! _hg_pm_ver_ge "$v" 2.0.0; then   # Yarn 1 (classic)
    _hg_pm_file_ok "$HOME/.yarnrc" && _hg_pm_file_ok "$HOME/.npmrc" || { _hg_pm_unread yarn; return 0; }
    if grep -Eq '^[[:space:]]*ignore-scripts[[:space:]]+"?true"?' "$HOME/.yarnrc" 2>/dev/null \
       || grep -Eq '^[[:space:]]*ignore-scripts[[:space:]]*=[[:space:]]*true' "$HOME/.npmrc" 2>/dev/null; then
      _hg_pm_ok "yarn $v (the global yarn here is 1.x): dependencies' install scripts are off (ignore-scripts)"
    else
      _hg_pm_note "yarn $v (the global yarn here is 1.x): dependencies' install scripts run on every install"
      _hg_pm_remedy "yarn config set ignore-scripts true"
    fi
    _hg_pm_note "yarn $v (the global yarn here is 1.x): new versions install the moment they are published; a minimum release age needs Yarn ≥ 4.10"
    _hg_pm_remedy "per project: yarn set version stable"
    # From / the global yarn answers; a project can pin Yarn 4 (corepack).
    if [ -e "$rc_yml" ] || _hg_pm_corepack_shim yarn; then
      _hg_pm_note "yarn: projects may pin a newer Yarn; its settings (enableScripts, npmMinimalAgeGate) live in ~/.yarnrc.yml or the project's .yarnrc.yml"
    fi
    return 0
  fi
  _hg_pm_file_ok "$rc_yml" || { _hg_pm_unread yarn; return 0; }
  scripts="$(_hg_pm_yaml "$rc_yml" enableScripts)"
  gate="$(_hg_pm_yaml "$rc_yml" npmMinimalAgeGate)"
  if [ "$scripts" = false ]; then
    _hg_pm_ok "yarn $v: dependencies' build scripts are off (enableScripts: false)"
  elif [ -z "$scripts" ] && _hg_pm_ver_ge "$v" 4.14.0; then
    _hg_pm_ok "yarn $v: dependencies' build scripts are off unless a project allows them (Yarn's default)"
  else
    if [ "$scripts" = true ]; then
      _hg_pm_note "yarn $v: enableScripts: true in ~/.yarnrc.yml lets every dependency's build scripts run"
    else
      _hg_pm_note "yarn $v: dependencies' build scripts run on every install (Yarn 4.14 turns them off by default)"
    fi
    _hg_pm_remedy "yarn config set -H enableScripts false"
  fi
  if ! _hg_pm_ver_ge "$v" 4.10.0; then
    _hg_pm_note "yarn $v: new versions install the moment they are published; a minimum release age needs Yarn ≥ 4.10"
    _hg_pm_remedy "per project: yarn set version stable"
  elif [ -z "$gate" ] && _hg_pm_ver_ge "$v" 4.15.0; then
    # no duration stated: the default has changed between Yarn versions
    _hg_pm_ok "yarn $v: new versions wait before they install (Yarn's default npmMinimalAgeGate)"
  elif _hg_pm_on "$gate"; then
    _hg_pm_ok "yarn $v: new versions wait $(_hg_pm_unit "$gate" minutes) before they install (npmMinimalAgeGate)"
  else
    _hg_pm_note "yarn $v: new versions install the moment they are published (npmMinimalAgeGate is $(_hg_pm_off_desc "$gate"))"
    _hg_pm_remedy "yarn config set -H npmMinimalAgeGate 1d   (an urgent security fix can skip the wait: npmPreapprovedPackages)"
  fi
}

_hg_pm_bun() {
  local v f="" age
  _hg_pm_version bun || { _hg_pm_unread bun; return 0; }
  v="$HG_PM_VER"
  if [ -n "${XDG_CONFIG_HOME:-}" ] && [ -e "$XDG_CONFIG_HOME/.bunfig.toml" ]; then
    f="$XDG_CONFIG_HOME/.bunfig.toml"
  else
    f="$HOME/.bunfig.toml"
  fi
  _hg_pm_file_ok "$f" || { _hg_pm_unread bun; return 0; }
  _hg_pm_ok "bun $v: dependencies' install scripts run only for trusted packages (trustedDependencies, or Bun's built-in list)"
  if ! _hg_pm_ver_ge "$v" 1.3.0; then
    _hg_pm_note "bun $v: new versions install the moment they are published; a minimum release age needs Bun ≥ 1.3"
    _hg_pm_remedy "bun upgrade"
    return 0
  fi
  age="$(_hg_pm_toml "$f" install minimumReleaseAge)"
  if _hg_pm_on "$age"; then
    _hg_pm_ok "bun $v: new versions wait $(_hg_pm_unit "$age" seconds) before they install (minimumReleaseAge)"
  else
    _hg_pm_note "bun $v: new versions install the moment they are published (minimumReleaseAge is $(_hg_pm_off_desc "$age"))"
    _hg_pm_remedy "add to ~/.bunfig.toml:  [install]  minimumReleaseAge = 86400   (1 day; an urgent security fix can skip the wait: minimumReleaseAgeExcludes)"
  fi
}

_hg_pm_uv() {
  local v f age src
  _hg_pm_version uv || { _hg_pm_unread uv; return 0; }
  v="$HG_PM_VER"
  f="${XDG_CONFIG_HOME:-$HOME/.config}/uv/uv.toml"
  _hg_pm_file_ok "$f" || { _hg_pm_unread uv; return 0; }
  if [ -n "${UV_EXCLUDE_NEWER:-}" ]; then
    age="$(_hg_pm_clean "$UV_EXCLUDE_NEWER")"; src="UV_EXCLUDE_NEWER"
  else
    age="$(_hg_pm_toml "$f" "" exclude-newer)"; src="exclude-newer"
  fi
  case "$age" in
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*)
      _hg_pm_ok "uv $v: only versions uploaded before $age install ($src, a fixed date: move it forward now and then)" ;;
    *)
      if _hg_pm_on "$age"; then
        _hg_pm_ok "uv $v: new versions wait $age before they install ($src)"
      else
        _hg_pm_note "uv $v: new versions install the moment they are uploaded (exclude-newer is $(_hg_pm_off_desc "$age"))"
        _hg_pm_remedy "add at the top of ~/.config/uv/uv.toml:  exclude-newer = \"1 day\"   (needs uv ≥ 0.9.17; an urgent security fix can skip the wait: exclude-newer-package = { <package> = false })"
      fi ;;
  esac
}

# hg_pm_doctor_lines — one line per finding: "ok|note|remedy<TAB>text", for
# each package manager on PATH (npm, pnpm, yarn, bun, uv). Never fails.
hg_pm_doctor_lines() {
  local t
  _HG_PM_TMP="$(mktemp -d "${TMPDIR:-/tmp}/hg-pm.XXXXXX" 2>/dev/null)" || return 0
  [ -d "$_HG_PM_TMP" ] || return 0
  for t in npm pnpm yarn bun uv; do
    type -P "$t" >/dev/null 2>&1 || continue
    "_hg_pm_$t" || _hg_pm_unread "$t"
  done
  rm -rf "$_HG_PM_TMP"
  return 0
}
