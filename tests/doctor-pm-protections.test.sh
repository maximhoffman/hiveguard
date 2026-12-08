#!/usr/bin/env bash
# doctor-pm-protections.test.sh — doctor's section "Package managers' own
# protections" (bin/pm-protections.sh), in full isolation:
#   A. every protection on            B. every protection off
#   C. versions too old for a setting D. no package manager installed
#   E. answers that cannot be read (failing tool, garbage, unreadable file,
#      a tool that hangs past the time limit)
#   F. doctor: the section, notes not warnings, verdict and exit code
#      unchanged, --quiet does not run the tools
#   G. how the tools were run: only --version / config get, from /, with
#      corepack downloads off; no file written
#
# npm, pnpm, yarn, bun and uv are stubs in a throwaway folder; HOME is a
# throwaway folder per case. No real package manager runs, no network.
# bash 3.2 compatible.
set -uo pipefail          # deliberately not -e: a failed check must not abort

HG="$(cd "$(dirname "$0")/.." && pwd)"

FAILS=0; PASSES=0
ok()   { printf 'ok   %s\n' "$1"; PASSES=$((PASSES + 1)); }
bad()  { printf 'FAIL %s\n' "$1"; FAILS=$((FAILS + 1)); }
check() {  # label expected actual
  if [ "$2" = "$3" ]; then ok "$1"; else bad "$1
       expected: [$2]
       got:      [$3]"; fi
}
has()  {  # label needle haystack
  case "$3" in *"$2"*) ok "$1" ;; *) bad "$1
       missing: [$2]
       in:      [$3]" ;; esac
}
hasnt() {  # label needle haystack
  case "$3" in *"$2"*) bad "$1
       unexpected: [$2]
       in:         [$3]" ;; *) ok "$1" ;; esac
}

unset XDG_CONFIG_HOME UV_EXCLUDE_NEWER HIVEGUARD_COMPROMISED HIVEGUARD_TOOL_PATH \
  PNPM_CONFIG_HOME COREPACK_ENABLE_NETWORK

. "$(dirname "${BASH_SOURCE[0]}")/sandbox.sh" || exit 1
hg_sandbox hg-test; T="$HG_SANDBOX"; trap 'hg_sandbox_cleanup' EXIT
case "$T" in
  /tmp/?*|/private/tmp/?*|/var/folders/?*|/private/var/folders/?*) ;;
  *) echo "doctor-pm-protections.test.sh: temp folder $T is not in a temp area; stopping" >&2; exit 1 ;;
esac
IS_ROOT=0; [ "$(id -u)" = 0 ] && IS_ROOT=1
BASEPATH="/usr/bin:/bin:/usr/sbin:/sbin"
for t in npm pnpm yarn bun uv; do
  if PATH="$BASEPATH" command -v "$t" >/dev/null 2>&1; then
    echo "doctor-pm-protections.test.sh: a real $t is in $BASEPATH; stopping" >&2; exit 1
  fi
done

# stub <dir> <tool> <version|FAIL|GARBAGE|HANG> — a stub that answers
# --version and `config get <keys…>` from the variables STUB_<TOOL>_<KEY>
# (pnpm: "undefined" when unset), and logs each call with its folder and
# COREPACK_ENABLE_NETWORK to $HOME/calls.log.
stub() {
  local d="$1" t="$2" v="$3"
  mkdir -p "$d"
  {
    printf '#!/bin/sh\n'
    printf 'echo "%s|$(pwd)|${COREPACK_ENABLE_NETWORK:-}|$*" >> "$HOME/calls.log"\n' "$t"
    case "$v" in
      FAIL)    printf 'exit 1\n' ;;
      HANG)    printf 'sleep 20\n' ;;
      GARBAGE) printf 'echo "something went wrong"\nexit 0\n' ;;
      *)
        printf 'case "$1" in --version) echo "%s"; exit 0 ;; esac\n' "$v"
        cat <<'EOS'
[ "$1" = config ] && [ "$2" = get ] || exit 3
shift 2
for k in "$@"; do
  vn="STUB_$(echo "$k" | tr 'a-z-' 'A-Z_')"
  eval "val=\${$vn-}"
  case "$0" in
    */npm) [ -n "$val" ] || val=null; [ "$#" -gt 1 ] && echo "$k=$val" || echo "$val" ;;
    *)     [ -n "$val" ] || val=undefined; echo "$val" ;;
  esac
done
EOS
        ;;
    esac
  } > "$d/$t"
  chmod +x "$d/$t"
}

# lines <name> <stubdir> [VAR=value…] → OUT: hg_pm_doctor_lines in HOME=$T/h.<name>
lines() {
  local name="$1" sd="$2"; shift 2
  export HOME="$T/h.$name"; mkdir -p "$HOME"
  OUT="$(env "$@" HIVEGUARD_PM_TIMEOUT=1 PATH="$sd:$BASEPATH" \
    bash -c 'set -euo pipefail; . "$1/bin/pm-protections.sh"; hg_pm_doctor_lines' x "$HG" 2>&1)"
  RC=$?
}

# ── A. every protection on ──────────────────────────────────────────────────
S="$T/s.on"
stub "$S" npm 12.1.0; stub "$S" pnpm 11.2.0; stub "$S" yarn 4.15.0; stub "$S" bun 1.3.5; stub "$S" uv "uv 0.10.0 (Homebrew)"
mkdir -p "$T/h.on/.config/uv"
printf '[install]\nminimumReleaseAge = 259200  # 3 days\n' > "$T/h.on/.bunfig.toml"
printf 'exclude-newer = "7 days"\n\n[pip]\nexclude-newer = "1 day"\n' > "$T/h.on/.config/uv/uv.toml"
lines on "$S" STUB_IGNORE_SCRIPTS=false STUB_MIN_RELEASE_AGE=2 STUB_DANGEROUSLY_ALLOW_ALL_SCRIPTS=false
check "A0 status 0" 0 "$RC"
has "A1 npm 12: scripts only when approved" "ok	npm 12.1.0: dependencies' install scripts run only for packages you approve" "$OUT"
has "A2 npm: release age" "ok	npm 12.1.0: new versions wait 2 day(s) before they install (min-release-age)" "$OUT"
has "A3 pnpm 11: builds" "ok	pnpm 11.2.0: dependencies' build scripts run only for packages you allow" "$OUT"
has "A4 pnpm 11: default age" "ok	pnpm 11.2.0: waits 1 day before new versions by default (soft: an exact fresh version still installs; set minimum-release-age to make it strict)" "$OUT"
has "A5 yarn 4.15: scripts off by default" "ok	yarn 4.15.0: dependencies' build scripts are off unless a project allows them" "$OUT"
has "A6 yarn 4.15: default gate" "ok	yarn 4.15.0: new versions wait before they install (Yarn's default npmMinimalAgeGate)" "$OUT"
has "A7 bun: scripts" "ok	bun 1.3.5: dependencies' install scripts run only for trusted packages" "$OUT"
has "A8 bun: age from [install], comment stripped" "ok	bun 1.3.5: new versions wait 259200 seconds before they install" "$OUT"
has "A9 uv: top-level exclude-newer, not the [pip] one" "ok	uv 0.10.0: new versions wait 7 days before they install (exclude-newer)" "$OUT"
hasnt "A10 no notes" "note	" "$OUT"
hasnt "A11 no remedies" "remedy	" "$OUT"

lines on "$S" STUB_IGNORE_SCRIPTS=true STUB_MIN_RELEASE_AGE=1 STUB_DANGEROUSLY_ALLOW_ALL_SCRIPTS=true STUB_MINIMUMRELEASEAGE=4320
has "A12 npm: ignore-scripts wins" "ok	npm 12.1.0: dependencies' install scripts are off (ignore-scripts)" "$OUT"
has "A13 pnpm: an explicit age" "ok	pnpm 11.2.0: new versions wait 4320 minutes before they install (minimumReleaseAge)" "$OUT"

printf 'exclude-newer = "2026-11-01T00:00:00Z"\n' > "$T/h.on/.config/uv/uv.toml"
lines on "$S"
has "A14 uv: a fixed date" "ok	uv 0.10.0: only versions uploaded before 2026-11-01T00:00:00Z install (exclude-newer, a fixed date" "$OUT"
lines on "$S" UV_EXCLUDE_NEWER="3 days"
has "A15 uv: the environment variable" "ok	uv 0.10.0: new versions wait 3 days before they install (UV_EXCLUDE_NEWER)" "$OUT"

# ── B. every protection off ─────────────────────────────────────────────────
S="$T/s.off"
stub "$S" npm 11.20.0; stub "$S" pnpm 10.20.0; stub "$S" yarn 4.12.0; stub "$S" bun 1.3.1; stub "$S" uv 0.9.17
mkdir -p "$T/h.off/.config/uv"
printf 'enableScripts: true\nnpmMinimalAgeGate: "0"\n' > "$T/h.off/.yarnrc.yml"
printf '[pip]\nexclude-newer = "1 day"\n' > "$T/h.off/.config/uv/uv.toml"
lines off "$S" STUB_IGNORE_SCRIPTS=false STUB_DANGEROUSLY_ALLOW_ALL_BUILDS=true
check "B0 status 0" 0 "$RC"
has "B1 npm 11: scripts run" "note	npm 11.20.0: dependencies' install scripts run on every install (npm 12 asks before running them)" "$OUT"
has "B2 … with the command" "remedy	npm config set ignore-scripts true" "$OUT"
has "B3 npm: no release age" "note	npm 11.20.0: new versions install the moment they are published (min-release-age is not set)" "$OUT"
has "B4 … command and the urgent-fix exception" "remedy	npm config set min-release-age 1   (an urgent security fix can skip the wait: min-release-age-exclude, newer npm)" "$OUT"
has "B5 pnpm: all builds allowed" "note	pnpm 10.20.0: dangerouslyAllowAllBuilds is on" "$OUT"
has "B6 … command" "remedy	pnpm config delete --global dangerouslyAllowAllBuilds" "$OUT"
has "B7 pnpm 10: no age (kebab key asked too)" "note	pnpm 10.20.0: new versions install the moment they are published (minimumReleaseAge is not set)" "$OUT"
has "B8 … command and exception" "remedy	pnpm config set --global minimum-release-age 1440   (1 day; an urgent security fix can skip the wait: minimumReleaseAgeExclude)" "$OUT"
has "B9 yarn: enableScripts true" "note	yarn 4.12.0: enableScripts: true in ~/.yarnrc.yml" "$OUT"
has "B10 … command" "remedy	yarn config set -H enableScripts false" "$OUT"
has "B11 yarn: gate 0" "note	yarn 4.12.0: new versions install the moment they are published (npmMinimalAgeGate is 0 (off))" "$OUT"
has "B12 … command and exception" "remedy	yarn config set -H npmMinimalAgeGate 1d   (an urgent security fix can skip the wait: npmPreapprovedPackages)" "$OUT"
has "B13 bun: no age" "note	bun 1.3.1: new versions install the moment they are published (minimumReleaseAge is not set)" "$OUT"
has "B14 … with the exception" "minimumReleaseAgeExcludes" "$OUT"
has "B15 uv: [pip] value is not the top-level one" "note	uv 0.9.17: new versions install the moment they are uploaded (exclude-newer is not set)" "$OUT"
has "B16 … with the exception" "exclude-newer-package = { <package> = false }" "$OUT"

S="$T/s.off2"
stub "$S" npm 12.0.0; stub "$S" pnpm 11.0.0; stub "$S" yarn 4.14.0
mkdir -p "$T/h.off2"; printf 'enableScripts: false # mine\n' > "$T/h.off2/.yarnrc.yml"
lines off2 "$S" STUB_IGNORE_SCRIPTS=false STUB_DANGEROUSLY_ALLOW_ALL_SCRIPTS=true STUB_MINIMUMRELEASEAGE=0
has "B17 npm 12: the escape hatch is on" "note	npm 12.0.0: dangerously-allow-all-scripts is on" "$OUT"
has "B18 … command" "remedy	npm config delete dangerously-allow-all-scripts" "$OUT"
has "B19 pnpm 11: age set to 0" "note	pnpm 11.0.0: new versions install the moment they are published (minimumReleaseAge is 0 (off))" "$OUT"
has "B20 … back to the default" "remedy	pnpm config delete --global minimumReleaseAge" "$OUT"
has "B21 yarn: enableScripts false, comment stripped" "ok	yarn 4.14.0: dependencies' build scripts are off (enableScripts: false)" "$OUT"
has "B22 yarn 4.14: no default gate yet" "note	yarn 4.14.0: new versions install the moment they are published (npmMinimalAgeGate is not set)" "$OUT"

# ── C. versions too old for a setting ───────────────────────────────────────
S="$T/s.old"
stub "$S" npm 10.9.2; stub "$S" pnpm 9.15.0; stub "$S" yarn 1.22.22; stub "$S" bun 1.2.20; stub "$S" uv 0.5.0
lines old "$S" STUB_IGNORE_SCRIPTS=false
has "C1 npm < 11.10" "note	npm 10.9.2: new versions install the moment they are published; a minimum release age needs npm ≥ 11.10" "$OUT"
has "C2 pnpm < 10: builds run" "note	pnpm 9.15.0: dependencies' build scripts run on every install (pnpm 10 blocks them by default)" "$OUT"
has "C3 pnpm < 10.16" "a minimum release age needs pnpm ≥ 10.16" "$OUT"
has "C4 yarn 1: scripts run" "note	yarn 1.22.22 (the global yarn here is 1.x): dependencies' install scripts run on every install" "$OUT"
has "C5 … command" "remedy	yarn config set ignore-scripts true" "$OUT"
has "C6 yarn 1: no age" "a minimum release age needs Yarn ≥ 4.10" "$OUT"
has "C7 bun < 1.3" "note	bun 1.2.20: new versions install the moment they are published; a minimum release age needs Bun ≥ 1.3" "$OUT"
has "C8 uv: the hint names the version needed" "needs uv ≥ 0.9.17" "$OUT"
mkdir -p "$T/h.old"; printf 'ignore-scripts true\n' > "$T/h.old/.yarnrc"
lines old "$S"
has "C9 yarn 1: ignore-scripts in ~/.yarnrc" "ok	yarn 1.22.22 (the global yarn here is 1.x): dependencies' install scripts are off (ignore-scripts)" "$OUT"
check "C10 pnpm < 10: self-update shown once" 1 "$(printf '%s\n' "$OUT" | grep -c 'pnpm self-update')"
PROJ="projects may pin a newer Yarn; its settings (enableScripts, npmMinimalAgeGate) live in ~/.yarnrc.yml or the project's .yarnrc.yml"
hasnt "C11 yarn 1, no ~/.yarnrc.yml, no corepack: no pinning note" "$PROJ" "$OUT"
printf 'enableScripts: false\n' > "$T/h.old/.yarnrc.yml"
lines old "$S"
has "C12 yarn 1 with ~/.yarnrc.yml: the pinning note" "note	yarn: $PROJ" "$OUT"
rm -f "$T/h.old/.yarnrc.yml"
S2="$T/s.cp"; stub "$T/cp/lib/node_modules/corepack/shims" yarn 1.22.19
mkdir -p "$S2"; ln -s "$T/cp/lib/node_modules/corepack/shims/yarn" "$S2/yarn"
lines old "$S2"
has "C13 yarn through a corepack shim: the pinning note" "note	yarn: $PROJ" "$OUT"

# ── C2. how values are read and shown ───────────────────────────────────────
S="$T/s.val"
stub "$S" npm 11.20.0; stub "$S" yarn 4.12.0; stub "$S" bun 1.3.5; stub "$S" uv 0.10.0
mkdir -p "$T/h.val/.config/uv"
printf '# npmMinimalAgeGate: 0\nnpmMinimalAgeGate: 1440\n' > "$T/h.val/.yarnrc.yml"
printf '#minimumReleaseAge = 1\n[install.scopes]\nminimumReleaseAge = 7\n[install]  # x\n# minimumReleaseAge = 2\nminimumReleaseAge = 600\n' > "$T/h.val/.bunfig.toml"
lines val "$S" STUB_IGNORE_SCRIPTS=false STUB_MIN_RELEASE_AGE=0
has "V1 npm min-release-age 0 is off, not unset" "(min-release-age is 0 (off))" "$OUT"
has "V2 yarn: a bare number is minutes; the commented line is skipped" "ok	yarn 4.12.0: new versions wait 1440 minutes before they install (npmMinimalAgeGate)" "$OUT"
has "V3 bun: [install] with a trailing comment; commented lines and [install.scopes] skipped; bare number is seconds" "ok	bun 1.3.5: new versions wait 600 seconds before they install (minimumReleaseAge)" "$OUT"
ESC="$(printf '\033')"
printf 'npmMinimalAgeGate: "3d%s[31m"\n' "$ESC" > "$T/h.val/.yarnrc.yml"
printf '[install]\nminimumReleaseAge = "2d%s[0m"\n' "$ESC" > "$T/h.val/.bunfig.toml"
lines val "$S" STUB_IGNORE_SCRIPTS=false "STUB_MIN_RELEASE_AGE=4${ESC}[2J" "UV_EXCLUDE_NEWER=1 week${ESC}]0;x"
case "$OUT" in *"$ESC"*) bad "V4 a control character reached the output" ;; *) ok "V4 no control character in the output" ;; esac
has "V5 npm value without its ESC" "wait 4[2J day(s)" "$OUT"
has "V6 yarn value without its ESC" "wait 3d[31m before" "$OUT"
has "V7 bun value without its ESC" "wait 2d[0m before" "$OUT"
has "V8 uv env value without its ESC" "wait 1 week]0;x before" "$OUT"

# ── D. nothing installed ────────────────────────────────────────────────────
mkdir -p "$T/s.none"
lines none "$T/s.none"
check "D1 no package manager: no line at all" "" "$OUT"
check "D2 … status 0" 0 "$RC"

# ── E. answers that cannot be read ──────────────────────────────────────────
S="$T/s.bad"
stub "$S" npm FAIL; stub "$S" pnpm GARBAGE; stub "$S" yarn 4.15.0; stub "$S" bun HANG; stub "$S" uv 0.10.0
mkdir -p "$T/h.bad/.config/uv"; printf 'exclude-newer = "1 day"\n' > "$T/h.bad/.config/uv/uv.toml"
printf 'enableScripts: false\n' > "$T/h.bad/.yarnrc.yml"
if [ "$IS_ROOT" = 0 ]; then chmod 000 "$T/h.bad/.config/uv/uv.toml" "$T/h.bad/.yarnrc.yml"; fi
t0=$SECONDS
lines bad "$S"
el=$((SECONDS - t0))
check "E0 status 0" 0 "$RC"
has "E1 npm fails" "note	could not read npm settings" "$OUT"
has "E2 pnpm answers garbage" "note	could not read pnpm settings" "$OUT"
has "E3 bun hangs: stopped at the limit" "note	could not read bun settings" "$OUT"
[ "$el" -le 6 ] && ok "E4 the hang costs about the limit, not 20 s (${el}s)" || bad "E4 the hang took ${el}s"
if [ "$IS_ROOT" = 0 ]; then
  has "E5 unreadable uv.toml" "note	could not read uv settings" "$OUT"
  has "E6 unreadable .yarnrc.yml" "note	could not read yarn settings" "$OUT"
  chmod 600 "$T/h.bad/.config/uv/uv.toml" "$T/h.bad/.yarnrc.yml"
fi
check "E7 one line per unreadable tool, nothing else for it" 0 "$(printf '%s\n' "$OUT" | grep -c 'npm [0-9]')"
S2="$T/s.bad2"; stub "$S2" npm 11.20.0
cat > "$S2/npm" <<'EOS'
#!/bin/sh
case "$1" in --version) echo 11.20.0 ;; *) exit 1 ;; esac
EOS
lines bad2 "$S2"
check "E8 npm: version read, config get fails → only the could-not-read line" "note	could not read npm settings" "$OUT"

# ── F. doctor ───────────────────────────────────────────────────────────────
mkdir -p "$T/stubs.doc"
for s in brew jq osv-scanner gh; do printf '#!/bin/sh\nexit 0\n' > "$T/stubs.doc/$s"; chmod +x "$T/stubs.doc/$s"; done
printf '#!/bin/sh\nexit 1\n' > "$T/stubs.doc/launchctl"; chmod +x "$T/stubs.doc/launchctl"
run_doc() {  # name stubdir [args…] → OUT, RC
  local name="$1" sd="$2"; shift 2
  export HOME="$T/d.$name"; mkdir -p "$HOME/bin"
  ln -sf "$HG/bin/hiveguard-guard.sh" "$HOME/bin/hiveguard-guard.sh"
  ln -sf "$HG/bin/hiveguard" "$HOME/bin/hiveguard"
  printf 'source "$HOME/bin/hiveguard-guard.sh"\n' > "$HOME/.zshrc"
  OUT="$(SHELL=/bin/zsh HIVEGUARD_UNAME=Darwin HIVEGUARD_TEST_LABEL=com.hiveguard.test.pm \
    HIVEGUARD_COMPROMISED_DOWNLOAD=0 HIVEGUARD_PM_TIMEOUT=1 STUB_IGNORE_SCRIPTS=false \
    PATH="$sd:$T/stubs.doc:$BASEPATH" "$HG/bin/hiveguard" doctor ${1+"$@"} 2>&1)"; RC=$?
}
run_doc none "$T/s.none"
hasnt "F1 no package manager: no section" "Package managers' own protections" "$OUT"
RC_NONE="$RC"; N_WARN_NONE="$(printf '%s\n' "$OUT" | grep -c '^  ! ')"
run_doc none "$T/s.none" --quiet; Q_NONE="$OUT"

run_doc off "$T/s.off"
has "F2 the section" "Package managers' own protections" "$OUT"
has "F3 an off item is a note" "· note: npm 11.20.0: new versions install the moment they are published" "$OUT"
has "F4 with its command" "→ npm config set min-release-age 1" "$OUT"
has "F5 an on item is a ✓" "✓ pnpm 10.20.0: dependencies' build scripts run only for packages you allow" "$OUT"
check "F6 the notes do not change the exit code" "$RC_NONE" "$RC"
check "F7 … nor add a warning line" "$N_WARN_NONE" "$(printf '%s\n' "$OUT" | grep -c '^  ! ')"
[ -n "${HG_TEST_SHOW:-}" ] && printf %s\\n "$OUT" | sed -n "/own protections/,\$p"
rm -f "$T/d.off/calls.log"
run_doc off "$T/s.off" --quiet
check "F8 --quiet verdict (the help health line) unchanged by the notes" "$Q_NONE" "$OUT"
[ -e "$T/d.off/calls.log" ] && bad "F9 --quiet ran a package manager" || ok "F9 --quiet runs no package manager"

# ── G. how the tools were run ───────────────────────────────────────────────
run_doc g "$T/s.off"
LOG="$(cat "$T/d.g/calls.log" 2>/dev/null)"
check "G1 every call is --version or config get" "" \
  "$(printf '%s\n' "$LOG" | awk -F'|' '$4 != "--version" && $4 !~ /^config get /' )"
check "G2 every call ran from /" "" "$(printf '%s\n' "$LOG" | awk -F'|' '$2 != "/"')"
check "G3 every call had corepack downloads off" "" "$(printf '%s\n' "$LOG" | awk -F'|' '$3 != "0"')"
has "G4 the calls were made" "npm|/|0|config get ignore-scripts min-release-age dangerously-allow-all-scripts" "$LOG"
check "G5 doctor wrote no config file" "calls.log" "$(cd "$T/d.g" && ls -A | grep -v -e '^bin$' -e '^\.zshrc$' -e '^\.hiveguard$' -e '^Library$' | tr '\n' ' ' | sed 's/ $//')"

echo
echo "doctor-pm-protections: $PASSES passed, $FAILS failed"
[ "$FAILS" -eq 0 ]
