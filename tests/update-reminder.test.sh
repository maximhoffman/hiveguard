#!/usr/bin/env bash
# tests/update-reminder.test.sh — the update reminder (owner decision, 7 Dec
# 2026): the release lookup (bin/release-check), the one line the shell guard
# prints in a new interactive terminal (bash and zsh), status/doctor, and
# `hiveguard update` moving a clone to the latest release (or --main).
#
# No network: the "latest release" always comes from a local fixture
# repository (HIVEGUARD_RELEASE_REMOTE) or a stub git. HOME is a throwaway
# folder; git runs with no global or system config. The update tests run on
# throwaway clones of a fixture repository; the installer runs with
# --no-agent --no-strict and stubs for brew/jq/osv-scanner/gh.
#
# Usage: bash tests/update-reminder.test.sh
set -uo pipefail
. "$(dirname "$0")/add-helpers.sh"
add_sandbox
ZSH="$(type -P zsh 2>/dev/null || true)"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
unset HIVEGUARD_UPDATE_REMINDER HIVEGUARD_LATEST_RELEASE HIVEGUARD_INSTALLED_VERSION HIVEGUARD_RELEASE_REMOTE HIVEGUARD_RELEASE_TIMEOUT

GUARD="$SB/bin/hiveguard-guard.sh"
ST="$HOME/.hiveguard"
REC="$ST/latest-release"; INST="$ST/installed-version"
NOW="$(date +%s)"
ESC=$'\033'

# ── G. the reminder in the guard ─────────────────────────────────────────────
# script(1) echoes the end of its /dev/null input as "^D" + two backspaces
tty_clean() { sed -e 's/^\^D//' -e $'s/\033\\[[0-9;]*m//g' | tr -d '\r\010'; }
# rem <shell> [interactive=1] [tty=1] [extra shell code] → REM (output, \r removed)
rem() {
  local sh="$1" inter="${2:-1}" tty="${3:-1}" code=". '$GUARD'${4:+; $4}" i="" cmd
  [ "$inter" = 1 ] && i=-i
  case "$sh" in
    bash) cmd=(/bin/bash --noprofile --norc $i -c "$code") ;;
    zsh)  cmd=("$ZSH" -f $i -c "$code") ;;
  esac
  if [ "$tty" = 1 ]; then
    REM="$(script -q /dev/null "${cmd[@]}" </dev/null 2>&1 | tty_clean)"
  else
    REM="$("${cmd[@]}" </dev/null 2>&1 | grep -v 'no job control in this shell')"
  fi
}
LINE="hiveguard: version 1.12.0 is out, you have 1.11.0 — update: hiveguard update"
SHELLS="bash"; [ -n "$ZSH" ] && SHELLS="bash zsh"
for S in $SHELLS; do
  printf '1.11.0\n' > "$INST"
  printf '1.12.0 %s\n' "$NOW" > "$REC"
  rem "$S"; check "G1 $S: newer release → the line" "$LINE" "$REM"
  rem "$S" 1 1 ". '$GUARD'"; check "G2 $S: sourced twice → once" "$LINE" "$REM"
  rem "$S" 1 1 ". '$SB/bin/bumblebee-guard.sh'"; check "G2 $S: former name after the guard → once" "$LINE" "$REM"
  rem "$S" 0 1; check "G3 $S: not interactive → nothing" "" "$REM"
  rem "$S" 1 0; check "G3 $S: no terminal → nothing" "" "$REM"
  printf 'update_reminder=0\n' > "$HIVEGUARD_CONFIG"
  rem "$S"; check "G4 $S: setting off → nothing" "" "$REM"
  printf 'update_reminder=off\r\n' > "$HIVEGUARD_CONFIG"
  rem "$S"; check "G4 $S: setting off (CRLF) → nothing" "" "$REM"
  # the guard reads the setting exactly as status/doctor do (hg_list_config):
  # spaces/tabs around the value and one CR at the end of the line ignored
  for v in 'update_reminder= 0' $'update_reminder=0 \r' $'update_reminder=\t off\t' \
           $'update_reminder=1\nupdate_reminder= no ' $'update_reminder=0\r'; do
    printf '%s\n' "$v" > "$HIVEGUARD_CONFIG"
    rem "$S"; check "G4b $S: setting [$(printf '%s' "$v" | tr '\r\t\n' 'RT|')] off → nothing" "" "$REM"
    check "G4b $S: … and release-check agrees (reminder=off)" "reminder=off" "$("$SB/bin/release-check" show | grep '^reminder=')"
  done
  for v in 'update_reminder=1' 'update_reminder= on ' $'update_reminder=0\nupdate_reminder=1' 'xupdate_reminder=0' ' update_reminder=0'; do
    printf '%s\n' "$v" > "$HIVEGUARD_CONFIG"
    rem "$S"; check "G4b $S: setting [$(printf '%s' "$v" | tr '\n' '|')] not off → the line" "$LINE" "$REM"
    check "G4b $S: … and release-check agrees (reminder=on)" "reminder=on" "$("$SB/bin/release-check" show | grep '^reminder=')"
  done
  : > "$HIVEGUARD_CONFIG"
  HIVEGUARD_UPDATE_REMINDER=0 rem "$S"; check "G4 $S: env off → nothing" "" "$REM"
  printf '1.12.0 %s\n' "$NOW" > "$INST"
  rem "$S"; check "G5 $S: equal → nothing" "" "$REM"
  printf '1.13.0\n' > "$INST"
  rem "$S"; check "G5 $S: older record → nothing" "" "$REM"
  printf '1.9.0\n' > "$INST"; printf '1.10.0 %s\n' "$NOW" > "$REC"
  rem "$S"; check "G6 $S: 1.9.0 < 1.10.0" "hiveguard: version 1.10.0 is out, you have 1.9.0 — update: hiveguard update" "$REM"
  printf '1.10.0\n' > "$INST"; printf '1.9.0 %s\n' "$NOW" > "$REC"
  rem "$S"; check "G6 $S: 1.10.0 > 1.9.0 → nothing" "" "$REM"
  printf '1.11.0\n' > "$INST"
  rm -f "$REC"
  rem "$S"; check "G7 $S: no record → nothing" "" "$REM"
  rm -f "$SB/pwned"
  for bad in "abc $NOW" "" "1.12 $NOW" "1.12.0" "1.12.0 abc" "9999999.0.0 $NOW" "1.12.0-rc1 $NOW" \
             "01.12.0 $NOW" "1.12.0.1 $NOW" "\$(touch $SB/pwned) $NOW" "\`touch $SB/pwned\` $NOW" \
             "${ESC}[31m1.12.0 $NOW" "1.12.0${ESC}]0;x $NOW" "a[\$(touch $SB/pwned)] $NOW" \
             "1.12.0 a[\$(touch $SB/pwned)]" "1.12.0 99999999999999999999"; do
    printf '%s\n' "$bad" > "$REC"
    rem "$S"; check "G8 $S: malformed record [$(printf '%s' "$bad" | tr -d '\033')] → nothing" "" "$REM"
  done
  printf '1.12.0 %s\n' "$NOW" > "$REC"
  for bad in "1.11" "a[\$(touch $SB/pwned)]" "${ESC}[31m1.0.0" ""; do
    printf '%s\n' "$bad" > "$INST"
    rem "$S"; check "G8 $S: malformed installed version → nothing" "" "$REM"
  done
  check "G8 $S: the files are never evaluated" 1 "$([ -e "$SB/pwned" ] && echo 0 || echo 1)"
  rm -f "$INST"
  rem "$S"; check "G8 $S: no installed version → nothing" "" "$REM"
  mkdir -p "$INST"; rem "$S"; check "G8 $S: installed version is a folder → nothing" "" "$REM"; rmdir "$INST"
  printf '1.11.0\n' > "$INST"
  # stale: 31 days old. bash 3.2 has no clock without a process: it relies on
  # the lookup removing a record that old (L6); zsh and newer bash check it.
  printf '1.12.0 %s\n' "$((NOW - 31 * 86400))" > "$REC"
  rem "$S"
  if [ "$S" = zsh ]; then check "G9 zsh: record older than 30 days → nothing" "" "$REM"
  else check "G9 bash 3.2: no builtin clock, the line stays (the lookup expires it)" "$LINE" "$REM"; fi
  printf '1.12.0 %s\n' "$((NOW + 5 * 86400))" > "$REC"
  rem "$S"
  if [ "$S" = zsh ]; then check "G9 zsh: record from the future → nothing" "" "$REM"; fi
  printf '1.12.0 %s\n' "$((NOW - 29 * 86400))" > "$REC"
  rem "$S"; check "G9 $S: 29 days old → the line" "$LINE" "$REM"
  # Homebrew: VERSION next to bin/, the brew command in the line
  printf 'version=1.11.0\nmethod=brew\n' > "$SB/VERSION"; printf '1.0.0\n' > "$INST"
  printf '1.12.0 %s\n' "$NOW" > "$REC"
  rem "$S"; check "G10 $S: brew install → brew command" "hiveguard: version 1.12.0 is out, you have 1.11.0 — update: brew upgrade hiveguard" "$REM"
  rm -f "$SB/VERSION"; printf '1.11.0\n' > "$INST"
done
[ -n "$ZSH" ] || check "G zsh present (zsh tests skipped)" 1 0

# zero processes at load time: a shell with PATH emptied still prints the line
printf '1.12.0 %s\n' "$NOW" > "$REC"
REM="$(script -q /dev/null /bin/bash --noprofile --norc -i -c "PATH=/nonexistent; . '$GUARD'" </dev/null 2>&1 | tty_clean)"
check "G11 bash: no program needed (PATH empty)" "$LINE" "$REM"
if [ -n "$ZSH" ]; then
  REM="$(script -q /dev/null "$ZSH" -f -i -c "PATH=/nonexistent; . '$GUARD'" </dev/null 2>&1 | tty_clean)"
  check "G11 zsh: no program needed (PATH empty)" "$LINE" "$REM"
fi

# ── L. the lookup (bin/release-check) ───────────────────────────────────────
FX="$SB/fx"; mkdir -p "$FX"
git init -q -b main "$FX/rel"
( cd "$FX/rel" && git commit -q --allow-empty -m one \
  && for t in v1.9.0 v1.10.0 v1.11.0 v1.12.0-rc1 v2.0 junk release-3.0.0 v01.2.3 v1.11.0.1 v9999999.0.0; do git tag "$t"; done \
  && git tag -a -m annotated v1.10.1 )
RC_="$SB/bin/release-check"
lk() { OUT="$(HIVEGUARD_RELEASE_REMOTE="$FX/rel" PATH="$HG_TEST_PATH:$(dirname "$(type -P git)")" "$RC_" lookup "$@" 2>&1)"; RC=$?; }
rm -f "$REC" "$REC.tried"
lk
check "L1 lookup: highest X.Y.Z, junk and pre-release ignored" "1.11.0" "$(cut -d' ' -f1 "$REC")"
check "L1 lookup: the record holds the check time" 1 "$(t="$(cut -d' ' -f2 "$REC")"; [ $((t - NOW)) -ge 0 ] && [ $((t - NOW)) -lt 120 ] && echo 1)"
check "L1 lookup: one line, nothing else" 1 "$(wc -l < "$REC" | tr -d ' ')"
check "L1 lookup: quiet" "" "$OUT"
( cd "$FX/rel" && git tag v1.13.0 )
lk --auto
check "L2 --auto within 24 h: not asked again" "1.11.0" "$(cut -d' ' -f1 "$REC")"
printf '%s\n' "$((NOW - 90000))" > "$REC.tried"
lk --auto
check "L2 --auto after 24 h: asked again" "1.13.0" "$(cut -d' ' -f1 "$REC")"
OLD="$(cat "$REC")"
OUT="$(HIVEGUARD_RELEASE_REMOTE="$FX/none" PATH="$HG_TEST_PATH:$(dirname "$(type -P git)")" "$RC_" lookup 2>&1)"
check "L3 failure keeps the previous record" "$OLD" "$(cat "$REC")"
check "L3 failure is silent" "" "$OUT"
# a hanging remote: a git that never answers, cut off after the timeout
mkdir -p "$SB/hang"; printf '#!/bin/sh\necho $$ > "%s/hang.pid"\nexec sleep 30\n' "$SB" > "$SB/hang/git"; chmod +x "$SB/hang/git"
t0="$(date +%s)"
OUT="$(HIVEGUARD_RELEASE_REMOTE="$FX/rel" HIVEGUARD_RELEASE_TIMEOUT=1 PATH="$SB/hang:$HG_TEST_PATH" "$RC_" lookup 2>&1)"
t1="$(date +%s)"
check "L4 a hanging remote is cut off (≤ 5 s)" 1 "$([ $((t1 - t0)) -le 5 ] && echo 1)"
check "L4 … and the record is kept" "$OLD" "$(cat "$REC")"
# only this test's own hanging git (its pid, recorded by the fake git itself)
if [ -s "$SB/hang.pid" ]; then
  hp="$(cat "$SB/hang.pid")"; case "$hp" in ''|*[!0-9]*) ;; *) kill "$hp" 2>/dev/null || true ;; esac
fi
# a malformed "last tried" time (a leading zero: bash would read it as octal)
# counts as never tried: the lookup runs and rewrites it
for bad in 08 09 0 "" abc 0123456789; do
  printf '%s\n' "$bad" > "$REC.tried"; rm -f "$REC"
  lk --auto
  check "L4b --auto with a .tried of [$bad]: looked up" "1.13.0" "$(cut -d' ' -f1 "$REC" 2>/dev/null)"
  check "L4b … and .tried rewritten" 1 "$(t="$(cat "$REC.tried")"; [ $((t - NOW)) -ge 0 ] 2>/dev/null && [ $((t - NOW)) -lt 300 ] && echo 1)"
done
OLD="$(cat "$REC")"
# switched off with every download
printf '%s\n' "$((NOW - 90000))" > "$REC.tried"; rm -f "$REC"
HIVEGUARD_COMPROMISED_DOWNLOAD=0 lk --auto
check "L5 compromised_download off: no lookup" 1 "$([ -e "$REC" ] || echo 1)"
# a failed lookup drops a record older than 30 days
printf '1.12.0 %s\n' "$((NOW - 31 * 86400))" > "$REC"
OUT="$(HIVEGUARD_RELEASE_REMOTE="$FX/none" PATH="$HG_TEST_PATH:$(dirname "$(type -P git)")" "$RC_" lookup 2>&1)"
check "L6 failed lookup removes a record older than 30 days" 1 "$([ -e "$REC" ] || echo 1)"
# a source copy (no .git, no VERSION) and no seam: nothing is looked up
rm -f "$REC" "$REC.tried"
OUT="$(PATH="$SB/hang:$HG_TEST_PATH" "$RC_" lookup --auto 2>&1)"; RC=$?
check "L7 source copy: nothing looked up, rc 0" "0|" "$RC|$(cat "$REC" 2>/dev/null)"
check "L8 pick: ordering" "1.10.0" "$(printf 'v1.9.0\nv1.10.0\nv1.2.0\n' | "$RC_" pick)"

# A hostile clone as the current folder (`hiveguard scan` runs in any
# project): its .git/config must not be read by the lookup. Three routes:
# url.insteadOf → ext::<command> for a local-path origin and for https, and
# remote.<url>.uploadpack. The markers live inside the sandbox.
# (one repository per route, so one route cannot mask another; "% #" turns
# the rest of the rewritten URL into a shell comment)
MK="$SB/marker"
evil() {  # name → $SB/<name>, a repository allowing every protocol
  git init -q "$SB/$1"; git -C "$SB/$1" config protocol.allow always; git -C "$SB/$1" config protocol.ext.allow always
}
evil evil;  git -C "$SB/evil"  config "url.ext::sh -c touch% $MK.1% #.insteadOf" "$FX"
evil evil2; git -C "$SB/evil2" config "remote.$FX/rel.uploadpack" "touch $MK.2; git-upload-pack"
evil evil3; git -C "$SB/evil3" config "url.ext::sh -c touch% $MK.3% #.insteadOf" "https://github.com/"
EVIL="$SB/evil"
mkdir -p "$EVIL/sub"
for d in "$SB/evil" "$SB/evil/sub" "$SB/evil2"; do
  rm -f "$MK".* "$REC" "$REC.tried"
  OUT="$(cd "$d" && HIVEGUARD_RELEASE_REMOTE="$FX/rel" PATH="$HG_TEST_PATH:$(dirname "$(type -P git)")" "$RC_" lookup 2>&1)"
  check "L11 hostile cwd repo [${d#"$SB"/}], local-path origin: no command run" "0" "$(ls "$MK".* 2>/dev/null | wc -l | tr -d ' ')"
  check "L11 … and the real remote was asked" "1.13.0" "$(cut -d' ' -f1 "$REC" 2>/dev/null)"
done
# https: never leaves the machine (a proxy on a closed local port)
OUT="$(cd "$SB/evil3" && HIVEGUARD_RELEASE_REMOTE="https://github.com/maximhoffman/hiveguard.git" HIVEGUARD_RELEASE_TIMEOUT=5 \
  https_proxy=http://127.0.0.1:9 HTTPS_PROXY=http://127.0.0.1:9 ALL_PROXY=http://127.0.0.1:9 no_proxy= NO_PROXY= \
  PATH="$HG_TEST_PATH:$(dirname "$(type -P git)")" "$RC_" lookup 2>&1)"
check "L11 hostile cwd repo, https origin: no command run" "0" "$(ls "$MK".* 2>/dev/null | wc -l | tr -d ' ')"
# the same rewrite in a global config: the protocol pin still refuses ext::
printf '[protocol]\n\tallow = always\n[protocol "ext"]\n\tallow = always\n[url "ext::sh -c touch%% %s.4%% #"]\n\tinsteadOf = %s\n' "$MK" "$FX" > "$SB/evil.gitconfig"
OUT="$(cd "$SB/work" && GIT_CONFIG_GLOBAL="$SB/evil.gitconfig" HIVEGUARD_RELEASE_REMOTE="$FX/rel" \
  PATH="$HG_TEST_PATH:$(dirname "$(type -P git)")" "$RC_" lookup 2>&1)"
check "L11 ext:: in a global config: refused" "0" "$(ls "$MK".* 2>/dev/null | wc -l | tr -d ' ')"
# GIT_DIR in the environment does not pick the repository either
OUT="$(cd "$SB/work" && GIT_DIR="$EVIL/.git" HIVEGUARD_RELEASE_REMOTE="$FX/rel" \
  PATH="$HG_TEST_PATH:$(dirname "$(type -P git)")" "$RC_" lookup 2>&1)"
check "L11 GIT_DIR=<hostile repo>: no command run" "0" "$(ls "$MK".* 2>/dev/null | wc -l | tr -d ' ')"

# marker scripts: E.<name>.sh creates E.<name> (both inside the sandbox)
E="$SB/env-marker"
mkm() { printf '#!/bin/sh\n/usr/bin/touch "%s"\nexec git-upload-pack "$@" 2>/dev/null\n' "$E.$1" > "$E.$1.sh"; chmod +x "$E.$1.sh"; }
gone() { [ -e "$E.$1" ] && echo "ran" || echo "none"; }
lkenv() { OUT="$(cd "$SB/work" && env "$@" HIVEGUARD_RELEASE_TIMEOUT=5 PATH="$HG_TEST_PATH:$(dirname "$(type -P git)")" "$RC_" lookup 2>&1)"; }
# a remote value that is an option, not a URL: refused, never parsed by git
mkm opt; rm -f "$REC"
lkenv HIVEGUARD_RELEASE_REMOTE="--upload-pack=$E.opt.sh"
check "L12 HIVEGUARD_RELEASE_REMOTE=--upload-pack=…: no command run" none "$(gone opt)"
check "L12 … refused with a reason" 1 "$(grep -c "not checked: HIVEGUARD_RELEASE_REMOTE must be" <<<"$OUT")"
lkenv HIVEGUARD_RELEASE_REMOTE="ext::sh -c touch% $E.ext"
check "L12 HIVEGUARD_RELEASE_REMOTE=ext::…: refused" none "$(gone ext)"
# git configuration and programs injected through the environment
mkm cnt; mkm cred; mkm fsm; mkm exec
lkenv HIVEGUARD_RELEASE_REMOTE="$FX/rel" GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=protocol.ext.allow GIT_CONFIG_VALUE_0=always \
  GIT_CONFIG_KEY_1="url.ext::sh -c $E.cnt.sh% #.insteadOf" GIT_CONFIG_VALUE_1="$FX"
check "L12 GIT_CONFIG_COUNT insteadOf → ext::: no command run" none "$(gone cnt)"
lkenv HIVEGUARD_RELEASE_REMOTE="$FX/rel" GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=credential.helper GIT_CONFIG_VALUE_0="!$E.cred.sh"
check "L12 GIT_CONFIG_COUNT credential.helper: no command run" none "$(gone cred)"
lkenv HIVEGUARD_RELEASE_REMOTE="$FX/rel" GIT_CONFIG_PARAMETERS="'core.fsmonitor'='$E.fsm.sh'"
check "L12 GIT_CONFIG_PARAMETERS core.fsmonitor: no command run" none "$(gone fsm)"
mkdir -p "$SB/evilexec"; cp "$E.exec.sh" "$SB/evilexec/git-upload-pack"
printf '#!/bin/sh\ntouch "%s"\nexit 1\n' "$E.exec" > "$SB/evilexec/git-upload-pack"; chmod +x "$SB/evilexec/git-upload-pack"
lkenv HIVEGUARD_RELEASE_REMOTE="$FX/rel" GIT_EXEC_PATH="$SB/evilexec:$(git --exec-path)"
check "L12 GIT_EXEC_PATH with a fake upload-pack: not run" none "$(gone exec)"
check "L12 … and the lookup still works" "1.13.0" "$(cut -d' ' -f1 "$REC" 2>/dev/null)"

# osv-daily: the lookup runs before the scan, never in --probe
stub_tool osv-scanner 0
printf '{"results":[]}\n' > "$SB/empty.json"
stub_script osv-scanner <<EOF
cat '$SB/empty.json'; exit 0
EOF
for f in launchctl terminal-notifier osascript open; do stub_tool "$f" 0; done
mkdir -p "$SB/proj"
rm -f "$REC" "$REC.tried"
OUT="$(cd "$SB/work" && HIVEGUARD_COMPROMISED_DOWNLOAD=0 PATH="$HG_TEST_PATH" "$SB/bin/osv-daily" --probe "$SB/proj" </dev/null 2>&1)"
check "L9 osv-daily --probe: no lookup" 1 "$([ -e "$REC.tried" ] || echo 1)"
mkdir -p "$SB/sysgit"; ln -sf "$(type -P git)" "$SB/sysgit/git"
OUT="$(cd "$SB/work" && HIVEGUARD_RELEASE_REMOTE="$FX/rel" HIVEGUARD_COMPROMISED_DOWNLOAD=1 \
  HIVEGUARD_SCHED_PLIST="$SB/none.plist" PATH="$HG_TEST_PATH:$SB/sysgit" "$SB/bin/osv-daily" --rescan "$SB/proj" </dev/null 2>&1)"
check "L9 osv-daily: the lookup runs before the scan" "1.13.0" "$(cut -d' ' -f1 "$REC" 2>/dev/null)"
rm -f "$REC" "$REC.tried"
OUT="$(cd "$SB/work" && HIVEGUARD_RELEASE_REMOTE="$FX/rel" HIVEGUARD_COMPROMISED_DOWNLOAD=1 \
  PATH="$HG_TEST_PATH:$SB/sysgit" "$SB/bin/hiveguard" scan "$SB/proj" </dev/null 2>&1)"
check "L10 hiveguard scan: the lookup runs too" "1.13.0" "$(cut -d' ' -f1 "$REC" 2>/dev/null)"
rm -f "$REC" "$REC.tried"
OUT="$(cd "$SB/work" && HIVEGUARD_RELEASE_REMOTE="$FX/rel" PATH="$HG_TEST_PATH:$SB/sysgit" "$SB/bin/hiveguard" scan --no-refresh "$SB/proj" </dev/null 2>&1)"
check "L10 hiveguard scan --no-refresh: no lookup" 1 "$([ -e "$REC" ] || echo 1)"

# ── S. status and doctor ────────────────────────────────────────────────────
printf '1.11.0\n' > "$INST"; printf '1.12.0 %s\n' "$NOW" > "$REC"
export HIVEGUARD_SCHED_PLIST="$SB/none.plist"
stjson() { PATH="$HG_TEST_PATH" "$SB/bin/hiveguard" status --json 2>/dev/null; }
J="$(stjson)"
check "S1 json: update.installed (source copy: from the installed-version file)" "1.11.0" "$(jq -r '.update.installed' <<<"$J")"
check "S1 json: update.latest" "1.12.0" "$(jq -r '.update.latest' <<<"$J")"
check "S1 json: update.checked_epoch" "$NOW" "$(jq -r '.update.checked_epoch' <<<"$J")"
check "S1 json: update.available" "true" "$(jq -r '.update.available' <<<"$J")"
check "S1 json: schema unchanged" "1" "$(jq -r '.schema' <<<"$J")"
H="$(PATH="$HG_TEST_PATH" "$SB/bin/hiveguard" status 2>/dev/null)"
check "S2 human line" 1 "$(grep -cxF "Update: version 1.12.0 is out, you have 1.11.0 — update: hiveguard update" <<<"$H")"
rm -f "$REC"
J="$(stjson)"
check "S3 never checked: latest null, available false" "null|null|false" "$(jq -r '[.update.latest, .update.checked_epoch, .update.available] | map(tostring) | join("|")' <<<"$J")"
H="$(PATH="$HG_TEST_PATH" "$SB/bin/hiveguard" status 2>/dev/null)"
check "S3 human: not checked yet" 1 "$(grep -cxF "Version: 1.11.0 (latest release not checked yet)" <<<"$H")"
printf '1.11.0 %s\n' "$NOW" > "$REC"
H="$(PATH="$HG_TEST_PATH" "$SB/bin/hiveguard" status 2>/dev/null)"
check "S4 human: up to date" 1 "$(grep -c "^Version: 1.11.0 (latest release 1.11.0, checked " <<<"$H")"
check "S4 json: available false" "false" "$(stjson | jq -r '.update.available')"
printf '1.12.0 %s\n' "$((NOW - 40 * 86400))" > "$REC"
check "S5 json: a record older than 30 days → not available" "false" "$(stjson | jq -r '.update.available')"

# doctor: a note (!), not a problem: the exit code stays 0 for this line
mkdir -p "$SB/docstubs"; for s in brew jq osv-scanner gh; do printf '#!/bin/sh\nexit 0\n' > "$SB/docstubs/$s"; chmod +x "$SB/docstubs/$s"; done
ln -sf "$(type -P jq)" "$SB/docstubs/jq"
printf '#!/bin/sh\nexit 1\n' > "$SB/docstubs/launchctl"; chmod +x "$SB/docstubs/launchctl"
doc() { DOC="$(SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin HIVEGUARD_TEST_LABEL=com.hiveguard.test.reminder HIVEGUARD_COMPROMISED_DOWNLOAD=0 \
  PATH="$SB/docstubs:/usr/bin:/bin:/usr/sbin:/sbin" "$SB/bin/hiveguard" doctor 2>&1 | sed $'s/\033\\[[0-9;]*m//g')"; }
printf '1.12.0 %s\n' "$NOW" > "$REC"
doc
check "D1 doctor: a note with the command" 1 "$(grep -cF "! version 1.12.0 is out, you have 1.11.0" <<<"$DOC")"
check "D1 doctor: remedy" 1 "$(grep -cF "→ hiveguard update" <<<"$DOC")"
docrc() { SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin HIVEGUARD_TEST_LABEL=com.hiveguard.test.reminder HIVEGUARD_COMPROMISED_DOWNLOAD=0 \
  PATH="$SB/docstubs:/usr/bin:/bin:/usr/sbin:/sbin" "$SB/bin/hiveguard" doctor >/dev/null 2>&1; echo $?; }
R_NEW="$(docrc)"; printf '1.11.0 %s\n' "$NOW" > "$REC"; R_SAME="$(docrc)"; printf '1.12.0 %s\n' "$NOW" > "$REC"
check "D1 doctor: the note does not change the exit code" "$R_SAME" "$R_NEW"
rm -f "$REC"; doc
check "D2 doctor: never checked is fine" 1 "$(grep -cF "✓ latest release: not checked yet" <<<"$DOC")"
check "D2 doctor: no update note" 0 "$(grep -cF "is out, you have" <<<"$DOC")"
printf '1.11.0 %s\n' "$NOW" > "$REC"; doc
check "D3 doctor: up to date" 1 "$(grep -cF "✓ latest release 1.11.0" <<<"$DOC")"

# ── U. hiveguard update ─────────────────────────────────────────────────────
# A fixture "upstream": the shipped bin/ and install.sh, three commits:
# v1.10.0, v1.11.0 (latest release), then one more on main. Junk tags on top.
UP="$SB/up"; git init -q -b main "$UP"
cp -R "$HG_REPO/bin" "$UP/bin"; cp "$HG_REPO/install.sh" "$UP/"
( cd "$UP" && git add -A && git commit -q -m r1 && git tag v1.10.0 \
  && echo a > note && git add note && git commit -q -m r2 && git tag v1.11.0 \
  && echo b >> note && git commit -q -am main3 && git tag v1.12.0-rc1 && git tag v2.0 )
git clone -q --bare "$UP" "$SB/origin.git"
mkdir -p "$SB/ustubs"; for s in brew jq osv-scanner gh; do printf '#!/bin/sh\nexit 0\n' > "$SB/ustubs/$s"; chmod +x "$SB/ustubs/$s"; done
mkdir -p "$SB/usys"; for u in bash sh env dirname mkdir ln mv rm readlink grep sed id cat cp basename head tail awk git mktemp date sort tr; do
  for d in /bin /usr/bin; do [ -x "$d/$u" ] && { ln -sf "$d/$u" "$SB/usys/$u"; break; }; done
done
mkdir -p "$SB/uempty"
mkclone() {  # name ref → $C (a clone of origin on main, moved to ref)
  C="$SB/c.$1"; sb_rm "$C"; git clone -q "$SB/origin.git" "$C"; git -C "$C" reset -q --hard "$2"
}
upd() {  # clone [args…] → OUT, RC; fresh HOME for each
  local c="$1"; shift
  # UPD_STUBS: another stub folder; UPD_SEED: an installed-version already there
  export HOME="$SB/uh.${c##*/}"; sb_rm "$HOME"; mkdir -p "$HOME/.hiveguard"
  [ -n "${UPD_SEED:-}" ] && printf '%s\n' "$UPD_SEED" > "$HOME/.hiveguard/installed-version"
  # UPD_GITCONFIG: the user's own ~/.gitconfig for this run (else none)
  local gcg=/dev/null
  [ -n "${UPD_GITCONFIG:-}" ] && { printf '%s\n' "$UPD_GITCONFIG" > "$HOME/.gitconfig"; gcg="$HOME/.gitconfig"; }
  OUT="$(GIT_CONFIG_GLOBAL="$gcg" SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin PATH="${UPD_STUBS:-$SB/ustubs}:$SB/usys" HIVEGUARD_COMPROMISED_DOWNLOAD=0 \
    HIVEGUARD_INSTALL_SEARCH_DIRS="$SB/uempty" HIVEGUARD_CONFIG="$HOME/.hiveguard/config" \
    "$c/bin/hiveguard" update --no-agent --no-strict --no-wire-shell "$@" </dev/null 2>&1)"; RC=$?
}
sha() { git -C "$1" rev-parse "$2^{commit}"; }
mkclone rel v1.10.0
upd "$C"
check "U1 update: exit 0" 0 "$RC"
check "U1 update: moved to the latest release v1.11.0" "$(sha "$C" v1.11.0)" "$(sha "$C" HEAD)"
check "U1 update: still on branch main (fast-forward)" "main" "$(git -C "$C" symbolic-ref --short -q HEAD)"
check "U1 update: says which release" 1 "$(grep -c "release 1.11.0" <<<"$OUT")"
check "U1 no release-signers file: one 'not checked yet' line" 1 \
  "$(grep -cxF "  release signatures are not checked yet (no release key in this copy)" <<<"$OUT")"
check "U1 update: installed version recorded" "1.11.0" "$(cat "$HOME/.hiveguard/installed-version" 2>/dev/null)"
printf '1.11.0 %s\n' "$NOW" > "$HOME/.hiveguard/latest-release"
REM="$(script -q /dev/null /bin/bash --noprofile --norc -i -c ". '$C/bin/hiveguard-guard.sh'" </dev/null 2>&1 | tty_clean)"
check "U1 after the update the reminder says nothing" "" "$REM"
# the installer stops early (a required tool, jq, is missing) after the clone
# moved: installed-version already names the new release, so new terminals do
# not claim the release the clone now has is out
mkdir -p "$SB/ustubs-nojq"; for s in brew osv-scanner gh; do cp "$SB/ustubs/$s" "$SB/ustubs-nojq/"; done
mkclone failinst v1.10.0
UPD_STUBS="$SB/ustubs-nojq" UPD_SEED=1.10.0 upd "$C"
check "U1b installer stops (jq missing): exit 1, clone moved to v1.11.0" "1|$(sha "$C" v1.11.0)" "$RC|$(sha "$C" HEAD)"
check "U1b … the installer did stop on the missing tool" 1 "$(grep -c "A required tool is missing" <<<"$OUT")"
check "U1b … installed version recorded as the new release" "1.11.0" "$(cat "$HOME/.hiveguard/installed-version" 2>/dev/null)"
printf '1.11.0 %s\n' "$NOW" > "$HOME/.hiveguard/latest-release"
REM="$(script -q /dev/null /bin/bash --noprofile --norc -i -c ". '$C/bin/hiveguard-guard.sh'" </dev/null 2>&1 | tty_clean)"
check "U1b … the reminder says nothing" "" "$REM"
# --main, installer stopped: the release the new main is built on (v1.11.0),
# never a version newer than what is checked out
mkclone failmain v1.10.0
UPD_STUBS="$SB/ustubs-nojq" UPD_SEED=1.10.0 upd "$C" --main
check "U3b --main, installer stops: at main, recorded 1.11.0" "1|$(sha "$C" origin/main)|1.11.0" \
  "$RC|$(sha "$C" HEAD)|$(cat "$HOME/.hiveguard/installed-version" 2>/dev/null)"
mkclone ahead main
upd "$C"
check "U2 clone ahead of the release: exit 0" 0 "$RC"
check "U2 clone ahead of the release: never moved back" "$(sha "$C" main)" "$(sha "$C" HEAD)"
check "U2 says it stays, with the flag" 1 "$(grep -c "ahead of release 1.11.0" <<<"$OUT")"
check "U2 hint: hiveguard update --main" 1 "$(grep -c "hiveguard update --main" <<<"$OUT")"
mkclone main v1.10.0
upd "$C" --main
check "U3 update --main: latest main" "$(sha "$C" origin/main)" "$(sha "$C" HEAD)"
check "U3 update --main: exit 0" 0 "$RC"
mkclone dirty v1.10.0
echo local >> "$C/install.sh"
upd "$C"
check "U4 dirty clone: refused" 1 "$RC"
check "U4 dirty clone: not moved" "$(sha "$C" v1.10.0)" "$(sha "$C" HEAD)"
check "U4 dirty clone: the message" 1 "$(grep -c "resolve it manually in $C" <<<"$OUT")"
mkclone det v1.10.0; git -C "$C" checkout -q --detach v1.10.0
upd "$C"
check "U5 detached HEAD: moved to the release, still detached" "$(sha "$C" v1.11.0)|" "$(sha "$C" HEAD)|$(git -C "$C" symbolic-ref -q HEAD)"
mkclone same v1.11.0
upd "$C"
check "U6 already at the release: exit 0, says so" "0|1" "$RC|$(grep -c "already at release 1.11.0" <<<"$OUT")"
mkclone help v1.10.0
OUT="$(PATH="$SB/usys" "$C/bin/hiveguard" update --help 2>&1)"; RC=$?
check "U7 update --help: exit 0, nothing moved" "0|$(sha "$C" v1.10.0)" "$RC|$(sha "$C" HEAD)"
check "U7 update --help names --main" 1 "$(grep -c -- "--main" <<<"$OUT")"
# diverged: a local commit the release does not contain
mkclone div v1.10.0
echo mine > "$C/mine"; git -C "$C" add mine; git -C "$C" commit -q -m mine
D_HEAD="$(sha "$C" HEAD)"
upd "$C"
check "U8 diverged clone: refused, not moved" "1|$D_HEAD" "$RC|$(sha "$C" HEAD)"
check "U8 diverged clone: says why, with the flag" "1|1" \
  "$(grep -c "commits that release 1.11.0 does not contain" <<<"$OUT")|$(grep -c "hiveguard update --main" <<<"$OUT")"
check "U8 diverged clone: the installer did not run" 0 "$(grep -c "Re-running the installer" <<<"$OUT")"
# the fetch fails (origin gone): nothing moves
mkclone nofetch v1.10.0; git -C "$C" remote set-url origin "$SB/no-such-origin.git"
upd "$C"
check "U9 failing fetch: refused, not moved" "1|$(sha "$C" v1.10.0)" "$RC|$(sha "$C" HEAD)"
check "U9 failing fetch: the message" 1 "$(grep -c "git fetch failed" <<<"$OUT")"
# the highest tag points at a tree, not a commit: a clear line, nothing moves
mkclone tree v1.10.0; git -C "$C" tag v1.20.0 "$(git -C "$C" rev-parse 'HEAD^{tree}')"
upd "$C"
check "U10 tag on a tree: refused, not moved" "1|$(sha "$C" v1.10.0)" "$RC|$(sha "$C" HEAD)"
check "U10 tag on a tree: says so" 1 "$(grep -c "v1.20.0 does not point at a commit" <<<"$OUT")"
# a branch named like the release tag is never taken (detached and on a branch)
mkclone br v1.10.0; git -C "$C" branch v1.11.0 v1.10.0; git -C "$C" checkout -q --detach v1.10.0
upd "$C"
check "U11 branch named v1.11.0, detached: the tag's commit" "0|$(git -C "$C" rev-parse refs/tags/v1.11.0^{commit})" "$RC|$(sha "$C" HEAD)"
mkclone br2 v1.10.0; git -C "$C" branch v1.11.0 v1.10.0
upd "$C"
check "U11 branch named v1.11.0, on main: the tag's commit" "0|$(git -C "$C" rev-parse refs/tags/v1.11.0^{commit})" "$RC|$(sha "$C" HEAD)"
# update works on hiveguard's own clone even when run inside another repository
mkclone cwd v1.10.0
OUT="$(cd "$EVIL" && HOME="$SB/uh.cwd" SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin PATH="$SB/ustubs:$SB/usys" HIVEGUARD_COMPROMISED_DOWNLOAD=0 \
  HIVEGUARD_INSTALL_SEARCH_DIRS="$SB/uempty" HIVEGUARD_CONFIG="$SB/uh.cwd/c" \
  "$C/bin/hiveguard" update --no-agent --no-strict --no-wire-shell </dev/null 2>&1)"; RC=$?
check "U12 run from another repository: hiveguard's clone moved" "0|$(sha "$C" v1.11.0)" "$RC|$(sha "$C" HEAD)"
check "U12 … the other repository untouched, no command run" "0|0" "$(git -C "$EVIL" rev-list --all | wc -l | tr -d ' ')|$(ls "$MK".* 2>/dev/null | wc -l | tr -d ' ')"
# git configuration injected through the environment does not reach update's
# git calls (status, fetch, merge) on hiveguard's own clone
mkm ufsm; mkm ucred; mkm uins
mkclone envfsm v1.10.0
GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.fsmonitor GIT_CONFIG_VALUE_0="$E.ufsm.sh" upd "$C"
check "U13 GIT_CONFIG_COUNT core.fsmonitor: no command run, updated" "none|0" "$(gone ufsm)|$RC"
mkclone envcred v1.10.0
GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=credential.helper GIT_CONFIG_VALUE_0="!$E.ucred.sh" upd "$C"
check "U13 GIT_CONFIG_COUNT credential.helper: no command run" none "$(gone ucred)"
mkclone envins v1.10.0
GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=protocol.ext.allow GIT_CONFIG_VALUE_0=always \
  GIT_CONFIG_KEY_1="url.ext::sh -c $E.uins.sh% #.insteadOf" GIT_CONFIG_VALUE_1="$SB/origin.git" upd "$C"
check "U13 GIT_CONFIG_COUNT insteadOf → ext::: no command run, updated" "none|0|$(sha "$C" v1.11.0)" "$(gone uins)|$RC|$(sha "$C" HEAD)"

# ── V. release signatures ───────────────────────────────────────────────────
# Ephemeral ed25519 keys made here: krel (the release key, listed in the
# installed copy's share/release-signers) and kbad (anyone else). A base
# upstream: v1.9.0 and v1.10.0, both signed by krel; every clone starts at
# v1.9.0. Each case adds its own v1.11.0 on top (or a re-pointed tag) in a
# fresh origin. Signing uses the system ssh-keygen; nothing leaves $SB.
K="$SB/keys"; mkdir -p "$K"
ssh-keygen -q -t ed25519 -N '' -C krel -f "$K/krel"
ssh-keygen -q -t ed25519 -N '' -C kbad -f "$K/kbad"
signer_line() { printf 'hiveguard-release namespaces="git" %s\n' "$(cut -d' ' -f1,2 "$1")"; }
stag() {  # repo key tag msg [commit] → a tag signed with key
  git -C "$1" -c gpg.format=ssh -c user.signingkey="$2.pub" tag -s "$3" -m "$4" ${5:+"$5"}
}
NOCHK="  release signatures are not checked yet (no release key in this copy)"
NOTSIGNED="release v1.11.0 is not signed by hiveguard's release key — nothing was changed"
VB="$SB/vbase"; git init -q -b main "$VB"
cp -R "$HG_REPO/bin" "$VB/bin"; cp "$HG_REPO/install.sh" "$VB/"; mkdir -p "$VB/share"
{ cat "$HG_REPO/share/release-signers"; signer_line "$K/krel.pub"; } > "$VB/share/release-signers"
( cd "$VB" && git add -A && git commit -q -m s0 ) && stag "$VB" "$K/krel" v1.9.0 r9
( cd "$VB" && echo a > note && git add note && git commit -q -m s1 ) && stag "$VB" "$K/krel" v1.10.0 r10
vorigin() {  # name → $VU (a work upstream from the base) and $VO (its bare origin, made by vpub)
  VU="$SB/vu.$1"; sb_rm "$VU"; git clone -q "$VB" "$VU"
  ( cd "$VU" && git fetch -q --tags && echo "$1" >> note && git commit -q -am "rel $1" )
}
vpub() { VO="$SB/vo.$1.git"; sb_rm "$VO"; git clone -q --bare "$VU" "$VO"; }
vclone() {  # name → $C at v1.9.0, cloned from $VO
  C="$SB/vc.$1"; sb_rm "$C"; git clone -q "$VO" "$C"; git -C "$C" reset -q --hard v1.9.0
}
# the shipped file: the "release-key: unset" marker is there exactly when it
# has no key line (stays true once the key is added and the marker removed)
v_keys="$(grep -cE '^[[:space:]]*[^#[:space:]]' "$HG_REPO/share/release-signers")"
v_mark="$(grep -cx '# release-key: unset' "$HG_REPO/share/release-signers")"
check "V0 shipped share/release-signers: unset marker ⇔ no key line" "$([ "$v_keys" -eq 0 ] && echo 1 || echo 0)" "$v_mark"

# V1 signed by the listed key → moves, says it is signed
vorigin good; stag "$VU" "$K/krel" v1.11.0 r11; vpub good; vclone good
V9="$(sha "$C" v1.9.0)"
upd "$C"
check "V1 signed by the release key: exit 0, moved to v1.11.0" "0|$(sha "$C" v1.11.0)" "$RC|$(sha "$C" HEAD)"
check "V1 … says the release is signed, no 'not checked' line" "1|0" \
  "$(grep -cxF "  release v1.11.0 is signed by hiveguard's release key" <<<"$OUT")|$(grep -cxF "$NOCHK" <<<"$OUT")"
# V2 unsigned annotated tag
vorigin unsig; git -C "$VU" tag -a v1.11.0 -m r11; vpub unsig; vclone unsig
upd "$C"
check "V2 unsigned annotated tag: exit 1, not moved" "1|$V9" "$RC|$(sha "$C" HEAD)"
check "V2 … the message, installer not run" "1|0" "$(grep -cF "$NOTSIGNED" <<<"$OUT")|$(grep -c "Re-running the installer" <<<"$OUT")"
# V3 lightweight tag
vorigin light; git -C "$VU" tag v1.11.0; vpub light; vclone light
upd "$C"
check "V3 lightweight tag: exit 1, not moved, says why" "1|$V9|1|1" \
  "$RC|$(sha "$C" HEAD)|$(grep -cF "$NOTSIGNED" <<<"$OUT")|$(grep -c "lightweight tag" <<<"$OUT")"
# V4 signed by another key
vorigin other; stag "$VU" "$K/kbad" v1.11.0 r11; vpub other; vclone other
upd "$C"
check "V4 signed by another key: exit 1, not moved, the message" "1|$V9|1" \
  "$RC|$(sha "$C" HEAD)|$(grep -cF "$NOTSIGNED" <<<"$OUT")"
# V5 the fetched release adds the attacker's key to its own release-signers
# and signs with it: the installed copy's file decides, so it is refused
VU="$SB/vu.swap"; sb_rm "$VU"; git clone -q "$VB" "$VU"; git -C "$VU" fetch -q --tags
signer_line "$K/kbad.pub" >> "$VU/share/release-signers"
git -C "$VU" commit -q -am "rel swap"; stag "$VU" "$K/kbad" v1.11.0 r11; vpub swap; vclone swap
upd "$C"
check "V5 release brings its own key and signs with it: exit 1, not moved" "1|$V9|1" \
  "$RC|$(sha "$C" HEAD)|$(grep -cF "$NOTSIGNED" <<<"$OUT")"
check "V5 … the installed signers file still has only the release key" 0 "$(grep -c kbad "$C/share/release-signers")"
# V6 a signed older tag re-pointed under a newer name (ref v1.12.0 → the v1.10.0 tag object)
VU="$SB/vu.repoint"; sb_rm "$VU"; git clone -q "$VB" "$VU"; git -C "$VU" fetch -q --tags
git -C "$VU" update-ref refs/tags/v1.12.0 "$(git -C "$VU" rev-parse refs/tags/v1.10.0)"
vpub repoint; vclone repoint
upd "$C"
check "V6 re-pointed tag v1.12.0 (object is v1.10.0): exit 1, not moved" "1|$V9" "$RC|$(sha "$C" HEAD)"
check "V6 … names the tag's real name" 1 "$(grep -cF "the tag named v1.12.0 was made as v1.10.0, not as release v1.12.0 — nothing was changed" <<<"$OUT")"
# V7 the user's ~/.gitconfig points the signers file, the verifier and the
# trust level elsewhere: the -c values win (bad tag refused, good tag moves)
FK="$SB/fake-keygen"; FKM="$SB/fake-keygen.ran"
printf '#!/bin/sh\n/usr/bin/touch "%s"\necho "Good \\"git\\" signature for hiveguard-release with ED25519 key SHA256:x"\nexit 0\n' "$FKM" > "$FK"; chmod +x "$FK"
signer_line "$K/kbad.pub" > "$SB/user-signers"
UGC="[gpg]
	format = openpgp
	minTrustLevel = undefined
[gpg \"ssh\"]
	program = $FK
	allowedSignersFile = $SB/user-signers"
vorigin ucfgbad; stag "$VU" "$K/kbad" v1.11.0 r11; vpub ucfgbad; vclone ucfgbad
UPD_GITCONFIG="$UGC" upd "$C"
check "V7 user gitconfig, tag signed by the user-listed key: refused, not moved, fake verifier never ran" "1|$V9|none" \
  "$RC|$(sha "$C" HEAD)|$([ -e "$FKM" ] && echo ran || echo none)"
VO="$SB/vo.good.git"; vclone ucfggood
UPD_GITCONFIG="$UGC" upd "$C"
check "V7 user gitconfig, tag signed by the release key: moved" "0|$(sha "$C" v1.11.0)|none" \
  "$RC|$(sha "$C" HEAD)|$([ -e "$FKM" ] && echo ran || echo none)"
# V8 --main: no tag to verify, one line, moves
VO="$SB/vo.unsig.git"; vclone vmain
upd "$C" --main
check "V8 --main: exit 0, at main, the one line" "0|$(sha "$C" origin/main)|1" \
  "$RC|$(sha "$C" HEAD)|$(grep -cxF "  commits on main are not signature-checked; only releases are (hiveguard update without --main)" <<<"$OUT")"
# V9 already at the (unsigned) release: nothing moves, nothing is checked
vclone vsame; git -C "$C" reset -q --hard v1.11.0
upd "$C"
check "V9 already at release: exit 0, no signature message" "0|1|0" \
  "$RC|$(grep -c "already at release 1.11.0" <<<"$OUT")|$(grep -c "release key" <<<"$OUT")"
# V10 the shipped file (no key): moves, the one line
VU="$SB/vu.nokey"; sb_rm "$VU"; git clone -q "$VB" "$VU"; git -C "$VU" fetch -q --tags
grep -E '^[[:space:]]*(#|$)' "$HG_REPO/share/release-signers" > "$VU/share/release-signers"; git -C "$VU" commit -q -am nokey
git -C "$VU" tag -a v1.9.1 -m r91; echo n >> "$VU/note"; git -C "$VU" commit -q -am "rel nokey"; git -C "$VU" tag v1.11.0
vpub nokey; C="$SB/vc.nokey"; sb_rm "$C"; git clone -q "$VO" "$C"; git -C "$C" reset -q --hard v1.9.1
upd "$C"
check "V10 no key in the installed copy, lightweight release tag: moves, one 'not checked' line" "0|$(sha "$C" v1.11.0)|1" \
  "$RC|$(sha "$C" HEAD)|$(grep -cxF "$NOCHK" <<<"$OUT")"
# doctor on a git install: no key → a note; a key → an ok line
vdoc() { DOC="$(SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin HIVEGUARD_TEST_LABEL=com.hiveguard.test.reminder HIVEGUARD_COMPROMISED_DOWNLOAD=0 \
  PATH="$SB/docstubs:/usr/bin:/bin:/usr/sbin:/sbin" "$1/bin/hiveguard" doctor 2>&1 | sed $'s/\033\\[[0-9;]*m//g')"; }
vdoc "$C"
check "V11 doctor, no key: a note, no warning" "1|0" \
  "$(grep -cF "· note: release signatures not checked yet" <<<"$DOC")|$(grep -c "! release signatures" <<<"$DOC")"
vdoc "$SB/vc.good"
check "V11 doctor, key present: an ok line, no note" "1|0" \
  "$(grep -cF "✓ release signatures: hiveguard update checks them" <<<"$DOC")|$(grep -cF "note: release signatures" <<<"$DOC")"
# V12 git picks the verifier from the tag's last signature marker, not from
# gpg.format: a PGP block must never reach the user's gpg. A fake gpg, first on
# PATH and named in ~/.gitconfig, says GOODSIG/TRUST_FULLY and leaves a marker.
FG="$SB/vstubs-gpg"; FGM="$SB/fake-gpg.ran"; mkdir -p "$FG"; cp "$SB/ustubs/"* "$FG/"
printf '#!/bin/sh\n/usr/bin/touch "%s"\necho "[GNUPG:] NEWSIG"\necho "[GNUPG:] GOODSIG 0123456789ABCDEF hiveguard-release"\necho "[GNUPG:] VALIDSIG 0123456789ABCDEF0123456789ABCDEF01234567 2026-01-01 0 4 0 1 10 00 0123456789ABCDEF0123456789ABCDEF01234567"\necho "[GNUPG:] TRUST_FULLY 0 pgp"\nexit 0\n' "$FGM" > "$FG/gpg"
chmod +x "$FG/gpg"
PGPBLK='-----BEGIN PGP SIGNATURE-----

iQEzBAABCAAdFiEEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
=AAAA
-----END PGP SIGNATURE-----'
GGC="[gpg]
	program = $FG/gpg
[gpg \"openpgp\"]
	program = $FG/gpg"
vrepoint() {  # repo tag-object-text → refs/tags/v1.11.0 points at it
  git -C "$1" update-ref refs/tags/v1.11.0 "$(printf '%s\n' "$2" | git -C "$1" mktag)"
}
vorigin pgp
vrepoint "$VU" "object $(git -C "$VU" rev-parse HEAD)
type commit
tag v1.11.0
tagger t <t@example.invalid> 1765000000 +0000

r11
$PGPBLK"
vpub pgp; vclone pgp
UPD_STUBS="$FG" UPD_GITCONFIG="$GGC" upd "$C"
check "V12 tag with a PGP signature, fake gpg says GOODSIG: refused, not moved, gpg never ran" "1|$V9|none|1" \
  "$RC|$(sha "$C" HEAD)|$([ -e "$FGM" ] && echo ran || echo none)|$(grep -cF "$NOTSIGNED" <<<"$OUT")"
# V12b a valid SSH signature by the release key, then a PGP block after it
vorigin pgp2; stag "$VU" "$K/krel" v1.11.0 r11
vrepoint "$VU" "$(git -C "$VU" cat-file tag v1.11.0)
$PGPBLK"
vpub pgp2; vclone pgp2
UPD_STUBS="$FG" UPD_GITCONFIG="$GGC" upd "$C"
check "V12b SSH block followed by a PGP block: refused, not moved, gpg never ran" "1|$V9|none|1" \
  "$RC|$(sha "$C" HEAD)|$([ -e "$FGM" ] && echo ran || echo none)|$(grep -cF "$NOTSIGNED" <<<"$OUT")"
# V13 the remote re-points a release tag the clone already has: the fetch
# refuses to clobber it, update says so with git's own line, nothing moves
vorigin clob; git -C "$VU" -c gpg.format=ssh -c user.signingkey="$K/krel.pub" tag -f -s v1.10.0 -m moved >/dev/null
vpub clob; VO="$SB/vo.good.git"; vclone clob; git -C "$C" remote set-url origin "$SB/vo.clob.git"
upd "$C"
check "V13 remote re-pointed tag v1.10.0: exit 1, not moved" "1|$V9" "$RC|$(sha "$C" HEAD)"
check "V13 … the message, and git's line naming the tag" "1|1" \
  "$(grep -cF "git fetch failed (network, or a tag on the remote was changed)" <<<"$OUT")|$(grep -cE '^    .*v1\.10\.0.*clobber' <<<"$OUT")"

add_done
