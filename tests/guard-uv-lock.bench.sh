#!/usr/bin/env bash
# tests/guard-uv-lock.bench.sh — times of the shell guard's uv.lock check,
# in bash and zsh: the first `uv run` of a project (a full check), a repeat
# (from the cache), and `uv run` outside a project (the pass-through), each
# against plain `command uv`. A synthetic list of 50,000 npm and 1,800 PyPI
# entries (in downloaded/, as the Datadog dataset lies) and synthetic locks
# of 300 and 3,000 packages, each 8 folders deep with a real 2,000-line x.py;
# the repeat reads a cache of 200 records. Outside a project: 8 folders deep,
# plainly and through a symlink (bash forks one `cd -P` there).
# uv is a stub that exits at once; no network.
# Not a test (tests/run.sh does not pick it up).
#
# Usage: bash tests/guard-uv-lock.bench.sh [repeats]   (default 10)
set -uo pipefail
. "$(dirname "$0")/add-helpers.sh"
add_sandbox
command -v jq >/dev/null || { echo "jq not installed"; exit 1; }
ZSH="$(type -P zsh 2>/dev/null || true)"
N="${1:-10}"

LIST="$SB/list"; mkdir -p "$LIST/downloaded"
export HIVEGUARD_COMPROMISED="$LIST"
jq -n '{entries: [range(0; 50000) | {ecosystem: "npm", package: "npm-pkg-\(.)", versions: ["1.0.\(. % 7)"]}]}' > "$LIST/downloaded/datadog-npm.json"
jq -n '{entries: [range(0; 1800) | {ecosystem: "pypi", package: "py-pkg-\(.)", versions: (if . % 3 == 0 then ["*"] else ["0.\(.).1"] end)}]}' > "$LIST/downloaded/datadog-pypi.json"
printf 'fetched=%s\n' "$(date +%s)" > "$LIST/downloaded/datadog-pypi.state"
printf '{"entries":[{"ecosystem":"pypi","package":"own-bad","versions":["*"]}]}\n' > "$LIST/own.json"

stub_script uv <<'EOF'
exit 0
EOF
[ "$(PATH="$STUBS:$SB/sysbin" type -P uv)" = "$STUBS/uv" ] || { echo "uv is not the stub"; exit 1; }
TP="$STUBS:$SB/sysbin"
CACHE="$HOME/.hiveguard/guard-uv-locks.tsv"
GUARD="$SB/bin/hiveguard-guard.sh"

mkproj() {  # <dir> <packages>
  mkdir -p "$1"
  printf '[project]\nname = "proj"\nversion = "0.1.0"\n' > "$1/pyproject.toml"
  LC_ALL=C awk -v n="$2" 'BEGIN {
    printf "version = 1\nrevision = 3\nrequires-python = \">=3.12\"\n\n"
    printf "[[package]]\nname = \"proj\"\nversion = \"0.1.0\"\nsource = { virtual = \".\" }\n\n"
    for (i = 0; i < n; i++) {
      printf "[[package]]\nname = \"lib-%d\"\nversion = \"%d.%d.0\"\nsource = { registry = \"https://pypi.org/simple\" }\n", i, i % 9, i % 13
      printf "sdist = { url = \"https://files.example/lib-%d.tar.gz\", hash = \"sha256:00\" }\n", i
      printf "wheels = [\n    { url = \"https://files.example/lib-%d-py3-none-any.whl\", hash = \"sha256:00\" },\n]\n\n", i
    }
  }' > "$1/uv.lock"
  touch -t 202601010000 "$1/pyproject.toml"; touch -t 202601010001 "$1/uv.lock"
}
# 8 folders deep, as a real checkout often is; x.py a real 2000-line script
# without an inline block (the guard reads it before the lock)
D8="a/b/c/d/e/f/g/h"
mkproj "$SB/p300/$D8" 300
mkproj "$SB/p3000/$D8" 3000
mkdir -p "$SB/outside/$D8" "$SB/real/$D8"
ln -s "$SB/real" "$SB/linked"
for d in "$SB/p300/$D8" "$SB/p3000/$D8"; do
  LC_ALL=C awk 'BEGIN { print "#!/usr/bin/env python3"; print "import sys"; for (i = 0; i < 1999; i++) printf "def f%d(x):  # line %d\n    return x + %d\n", i, i, i }' | head -n 2000 > "$d/x.py"
done
# fill_cache — 199 other projects' verdicts, so the lookup reads a full cache
fill_cache() {
  mkdir -p "$HOME/.hiveguard"
  # the key as the guard writes it: folder, frozen, list, user config folder, config dirs (TAB-separated)
  LC_ALL=C awk -v sb="$SB" -v h="$HOME" 'BEGIN { for (i = 0; i < 199; i++) printf "%s/other-%d\t0\t%s/list\t%s/.config\t\t/x:1:2:3;\tclean\t\t%s/other-%d/uv.lock\n", sb, i, sb, h, sb, i }' > "$CACHE"
}

# ms <shell> <dir> <setup> <command> — mean milliseconds per run of <command>
# over N runs in one shell (after <setup>).
ms() {
  local sh="$1" dir="$2" setup="$3" cmd="$4"
  if [ "$sh" = zsh ]; then
    (cd "$dir" && PATH="$TP" "$ZSH" -f -c '
      zmodload zsh/datetime; source "$1"; eval "$2"
      t0=$EPOCHREALTIME; for i in {1..'"$N"'}; do eval "$3"; done; t1=$EPOCHREALTIME
      printf "%.1f\n" $(( (t1 - t0) * 1000.0 / '"$N"' ))' zsh "$GUARD" "$setup" "$cmd" 2>/dev/null)
  else
    (cd "$dir" && PATH="$TP" bash --norc --noprofile -c '
      . "$1"; eval "$2"
      TIMEFORMAT=%3R; { time { for ((i = 0; i < '"$N"'; i++)); do eval "$3"; done; } ; } 2>&1 >/dev/null | tail -1' bash "$GUARD" "$setup" "$cmd" 2>/dev/null) \
      | awk -v n="$N" '{ printf "%.1f\n", $1 * 1000 / n }'
  fi
}
printf '%-5s %-28s %10s %10s\n' shell case "guard ms" "plain ms"
for sh in bash zsh; do
  [ "$sh" = zsh ] && [ -z "$ZSH" ] && continue
  for p in p300 p3000; do
    first="$(ms "$sh" "$SB/$p/$D8" "rm -f '$CACHE'" "rm -f '$CACHE'; uv run x.py")"
    fill_cache
    cached="$(ms "$sh" "$SB/$p/$D8" "uv run x.py" "uv run x.py")"
    plain="$(ms "$sh" "$SB/$p/$D8" ":" "command uv run x.py")"
    printf '%-5s %-28s %10s %10s\n' "$sh" "$p: first run (full check)" "$first" "$plain"
    printf '%-5s %-28s %10s %10s\n' "$sh" "$p: repeat (from the cache)" "$cached" "$plain"
    sync1="$(ms "$sh" "$SB/$p/$D8" ":" "uv sync 2>/dev/null")"
    printf '%-5s %-28s %10s %10s\n' "$sh" "$p: uv sync (always full)" "$sync1" "$plain"
  done
  out="$(ms "$sh" "$SB/outside/$D8" ":" "uv run x.py")"
  plain="$(ms "$sh" "$SB/outside/$D8" ":" "command uv run x.py")"
  printf '%-5s %-28s %10s %10s\n' "$sh" "outside, 8 deep" "$out" "$plain"
  out="$(ms "$sh" "$SB/linked/$D8" ":" "uv run x.py")"
  printf '%-5s %-28s %10s %10s\n' "$sh" "outside, via a symlink" "$out" "$plain"
done
