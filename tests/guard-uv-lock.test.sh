#!/usr/bin/env bash
# tests/guard-uv-lock.test.sh — the shell guard's uv.lock check (owner
# decision, 7 Dec 2026): before `uv sync` and `uv run`, the project's uv.lock
# is checked against hiveguard's list of compromised packages. uv and uvx are
# stubs on a PATH with no real manager; the list is a fixture folder in the
# sandbox; no network. Bash and zsh.
#
# Usage: bash tests/guard-uv-lock.test.sh
set -uo pipefail
. "$(dirname "$0")/add-helpers.sh"
add_sandbox
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }
ZSH="$(type -P zsh 2>/dev/null || true)"

LIST="$SB/list"; mkdir -p "$LIST"
export HIVEGUARD_COMPROMISED="$LIST"
CACHE="$HOME/.hiveguard/guard-uv-locks.tsv"
unset HIVEGUARD_UV_LOCK_CACHE UV_PROJECT UV_NO_SYNC UV_FROZEN UV_LOCKED

entry() { jq -cn --arg e "$1" --arg p "$2" '{ecosystem: $e, package: $p, versions: $ARGS.positional}' --args "${@:3}"; }
own() { local f="$1"; shift; jq -n '{entries: $ARGS.positional | map(fromjson)}' --args "$@" > "$LIST/$f"; }
own a.json "$(entry PyPI bad-all '*')" "$(entry PyPI evil-py 1.0)" "$(entry pypi some_py 2.0 3.0)" "$(entry npm left-pad 9.9.9)"

# uv, uvx: print their arguments one per bracket, then stdin when UVSTDIN is
# set, and exit with UVEXIT.
for m in uv uvx; do
  stub_script "$m" <<'EOF'
for a in "$@"; do printf '[%s]' "$a"; done; echo
[ -n "${UVSTDIN:-}" ] && cat
exit "${UVEXIT:-0}"
EOF
done
# stat: the real one, each call counted (the guard's only process on a cached run)
REALSTAT="$(PATH="$SB/sysbin" type -P stat)"
[ -n "$REALSTAT" ] || { echo "FAIL no stat in the sandbox"; exit 1; }
mkdir -p "$SB/statbin"
printf '#!/bin/sh\necho x >> "%s/stat.calls"\nexec "%s" "$@"\n' "$SB" "$REALSTAT" > "$SB/statbin/stat"
chmod +x "$SB/statbin/stat"
TP="$STUBS:$SB/statbin:$SB/sysbin"
for m in uv uvx; do
  [ "$(PATH="$TP" type -P "$m")" = "$STUBS/$m" ] || { echo "FAIL $m does not resolve to its stub on the test PATH"; exit 1; }
done
[ -z "$(PATH="$SB/sysbin" type -P uv)" ] && [ -z "$(PATH="$SB/sysbin" type -P uvx)" ] || { echo "FAIL a real uv in the sandbox's system folder"; exit 1; }
echo "test PATH: uv=$(PATH="$TP" command -v uv) uvx=$(PATH="$TP" command -v uvx)"

# The guard from a copy of bin/ whose list reader is a wrapper that counts its calls.
cp -R "$SB/bin" "$SB/binw"
mv "$SB/binw/compromised-list" "$SB/binw/compromised-list.real"
printf '#!/bin/sh\necho x >> "%s/reader.calls"\nexec bash "%s/binw/compromised-list.real" "$@"\n' "$SB" "$SB" > "$SB/binw/compromised-list"
chmod +x "$SB/binw/compromised-list"
GUARD="$SB/binw/hiveguard-guard.sh"

# uvlock <file> <entry…> — a uv.lock: the project itself (virtual), then per
# entry name@version (registry), name@git, name@url or name@member (a
# workspace member under packages/<name>).
uvlock() {
  local f="$1" a n v
  shift
  {
    printf 'version = 1\nrevision = 3\nrequires-python = ">=3.12"\n\n'
    printf '[[package]]\nname = "proj"\nversion = "0.1.0"\nsource = { virtual = "." }\ndependencies = [\n    { name = "six" },\n]\n\n'
    for a in "$@"; do
      n="${a%@*}"; v="${a##*@}"
      case "$v" in
        git) printf '[[package]]\nname = "%s"\nversion = "1.0"\nsource = { git = "https://example.com/%s.git?rev=main#abc" }\n\n' "$n" "$n" ;;
        url) printf '[[package]]\nname = "%s"\nversion = "1.0"\nsource = { url = "https://example.com/%s-1.0.tar.gz" }\n\n' "$n" "$n" ;;
        member) printf '[[package]]\nname = "%s"\nversion = "0.1.0"\nsource = { editable = "packages/%s" }\n\n' "$n" "$n" ;;
        *) printf '[[package]]\nname = "%s"\nversion = "%s"\nsource = { registry = "https://pypi.org/simple" }\nsdist = { url = "https://files.example/%s.tar.gz", hash = "sha256:00" }\n\n[package.optional-dependencies]\nx = [\n    { name = "six" },\n]\n\n' "$n" "$v" "$n" ;;
      esac
    done
  } > "$f"
}
# mkproj <dir> <entry…> — a uv project (pyproject.toml older than uv.lock).
mkproj() {
  local d="$1"
  shift
  rm -rf "$d"; mkdir -p "$d/sub"
  printf '[project]\nname = "proj"\nversion = "0.1.0"\n' > "$d/pyproject.toml"
  uvlock "$d/uv.lock" "$@"
  touch -t 202601010000 "$d/pyproject.toml"; touch -t 202601010001 "$d/uv.lock"
}

reset_all() { rm -f "$STUBS"/uv.calls "$STUBS"/uvx.calls "$STUBS"/uv.argv* "$SB/reader.calls" "$SB/stat.calls"; }
calls() { if [ -f "$1" ]; then wc -l < "$1" | tr -d ' '; else echo 0; fi; }
# gl <shell> <dir> <script> — the script in a fresh shell that sourced the
# guard, in <dir> → RC, OUT (stdout+stderr), UV (uv calls), RD (reader
# calls), ST (stat calls).
gl() {
  local sh="$1" dir="$2" body="$3"
  reset_all
  if [ "$sh" = zsh ]; then
    OUT="$(cd "$dir" && PATH="$TP" "$ZSH" -f -c 'source "$1"; eval "$2"' zsh "$GUARD" "$body" 2>&1)"; RC=$?
  else
    OUT="$(cd "$dir" && PATH="$TP" bash --norc --noprofile -c '. "$1"; eval "$2"' bash "$GUARD" "$body" 2>&1)"; RC=$?
  fi
  UV="$(calls "$STUBS/uv.calls")"; RD="$(calls "$SB/reader.calls")"; ST="$(calls "$SB/stat.calls")"
}
has() { case "$OUT" in *"$1"*) return 0 ;; *) return 1 ;; esac; }
lines() { printf '%s\n' "$OUT" | grep -c -F -- "$1"; }

P="$SB/proj"; W="$SB/ws"; OUTSIDE="$SB/outside"; mkdir -p "$OUTSIDE"
for sh in bash zsh; do
  [ "$sh" = zsh ] && [ -z "$ZSH" ] && { echo "skip zsh (not installed)"; continue; }
  rm -f "$CACHE"

  # --- a listed package in uv.lock: stopped before uv runs ----------------------
  mkproj "$P" six@1.16.0 bad-all@0.3.0
  for c in "uv sync" "uv run x.py" "uv run -- x.py" "uv run python -c pass" "uv -q sync --all-extras" \
           "uv run --isolated x.py" "uv run --frozen x.py" "uv sync --locked" "uv run -p 3.12 x.py" \
           "uv run --env-file .env x.py" "uv run --active x.py" "uv run" "uv --some-new-option value run x.py" \
           "uv -qq --color never run --python=3.12 -w six x.py"; do
    gl $sh "$P" "$c"
    check "$sh: $c, listed in uv.lock: stopped, uv not run" "2|0" "$RC|$UV"
  done
  gl $sh "$P" "uv run x.py"
  check "$sh: uv run: the block names the command and the lock file" \
    'has "⛔ hiveguard: COMPROMISED PACKAGE" && has "uv run stopped before anything was installed: found in uv.lock" && has "  ✖ bad-all@0.3.0 is on hiveguard'"'"'s list of compromised packages ($LIST/a.json)" && has "Nothing was installed."'
  check "$sh: … one line per locked package (the version as locked)" "1" "$(lines "✖")"
  printf '%s\n' "$OUT" > "$SB/out-block-run-$sh.txt"
  gl $sh "$P" "uv sync"
  check "$sh: uv sync: the block" 'has "uv sync stopped before anything was installed: found in uv.lock"'
  printf '%s\n' "$OUT" > "$SB/out-block-sync-$sh.txt"
  gl $sh "$P/sub" "uv run x.py"
  check "$sh: from a subdirectory of the project: stopped" "2|0" "$RC|$UV"
  check "$sh: … the lock is named by its path" "has \"found in $P/uv.lock\""
  for c in "uv --directory $P run x.py" "uv run --directory $P x.py" "uv --project $P sync" "uv sync --project $P" \
           "uv --directory=$P sync" "uv run --project=$P x.py" "uv --directory ../proj run x.py" \
           "uv --directory $SB --project proj sync" "uv --directory $P/sub/.. run x.py"; do
    gl $sh "$OUTSIDE" "$c"
    check "$sh: from outside, $c: stopped" "2|0" "$RC|$UV"
  done
  UV_PROJECT="$P" gl $sh "$OUTSIDE" "uv run x.py"
  check "$sh: UV_PROJECT names the project: stopped" "2|0" "$RC|$UV"

  # a workspace member: the lock is the workspace root's
  rm -rf "$W"; mkdir -p "$W/packages/m/src"
  printf '[project]\nname = "root"\nversion = "0.1.0"\n\n[tool.uv.workspace]\nmembers = ["packages/*"]\n' > "$W/pyproject.toml"
  printf '[project]\nname = "m"\nversion = "0.1.0"\n' > "$W/packages/m/pyproject.toml"
  uvlock "$W/uv.lock" m@member evil-py@1.0.0
  touch -t 202601010000 "$W/pyproject.toml" "$W/packages/m/pyproject.toml"; touch -t 202601010001 "$W/uv.lock"
  gl $sh "$W/packages/m/src" "uv run x.py"
  check "$sh: in a workspace member: the root's uv.lock, a listed version (1.0 listed, 1.0.0 locked): stopped" "2|0" "$RC|$UV"
  check "$sh: … named, with the version as locked" 'has "✖ evil-py@1.0.0 is on" && has "found in $W/uv.lock" && [ "$(lines "✖")" = 1 ]'

  # a listed version against a clean version of the same package
  mkproj "$P" evil-py@1.1.0 some-py@2.5
  gl $sh "$P" "uv run x.py"
  check "$sh: evil-py 1.1.0 (only 1.0 listed), some-py 2.5: runs, silent" "0|1|[run][x.py]" "$RC|$UV|$OUT"
  mkproj "$P" Evil_Py@1.0
  gl $sh "$P" "uv sync"
  check "$sh: Evil_Py 1.0 (PEP 503 name): stopped" "2|0" "$RC|$UV"

  # --- clean lock -----------------------------------------------------------------
  rm -f "$CACHE"
  mkproj "$P" six@1.16.0 rich@13.0.0
  gl $sh "$P" "uv run x.py"
  check "$sh: clean lock, uv run: nothing said, uv runs once" "0|1|[run][x.py]" "$RC|$UV|$OUT"
  gl $sh "$P" "uv sync"
  check "$sh: clean lock, uv sync: runs" "0|1" "$RC|$UV"
  check "$sh: … one green line" 'has "✓ hiveguard: checked uv.lock (2 packages) against its list of compromised packages: none listed (3 entries for pypi: 1 own file, the Datadog dataset not downloaded)" && [ "$(lines "hiveguard")" = 1 ]'
  printf '%s\n' "$OUT" > "$SB/out-green-$sh.txt"
  gl $sh "$P" "uv sync; uv sync"
  check "$sh: uv sync twice: the check ran twice (never served from the cache)" "2|2|2" "$UV|$RD|$(lines "✓ hiveguard: checked uv.lock")"

  # --- stale lock, no lock ----------------------------------------------------------
  rm -f "$CACHE"
  touch -t 202601010002 "$P/pyproject.toml"
  gl $sh "$P" "uv run x.py"
  check "$sh: pyproject.toml newer than uv.lock: runs" "0|1" "$RC|$UV"
  check "$sh: … the partly-checked line" 'has "⚠ hiveguard: partly checked: uv.lock (2 packages) was checked against its list of compromised packages, none listed (3 entries for pypi: 1 own file, the Datadog dataset not downloaded); pyproject.toml is newer than uv.lock: uv may re-resolve the lock before it installs, and what that adds was NOT checked (to check it first: uv lock, then uv sync); uv runs as typed"'
  printf '%s\n' "$OUT" > "$SB/out-stale-$sh.txt"
  for c in "uv run --frozen x.py" "uv run --locked x.py" "uv sync --frozen"; do
    gl $sh "$P" "$c"
    check "$sh: stale, $c: no caveat" '[ "$RC" = 0 ] && ! has "partly"'
  done
  UV_FROZEN=1 gl $sh "$P" "uv run x.py"
  check "$sh: stale, UV_FROZEN=1: no caveat, silent" "0|1|[run][x.py]" "$RC|$UV|$OUT"
  # a workspace member's pyproject.toml newer than the lock
  mkproj "$W" six@1.0.0 m@member
  printf '[tool.uv.workspace]\nmembers = ["packages/*"]\n' >> "$W/pyproject.toml"
  mkdir -p "$W/packages/m"; printf '[project]\nname = "m"\n' > "$W/packages/m/pyproject.toml"
  touch -t 202601010000 "$W/pyproject.toml"; touch -t 202601010001 "$W/uv.lock"; touch -t 202601010002 "$W/packages/m/pyproject.toml"
  gl $sh "$W" "uv run x.py"
  check "$sh: a member's pyproject.toml newer than the lock: the caveat" 'has "pyproject.toml is newer than uv.lock"'
  rm -f "$P/uv.lock"
  gl $sh "$P" "uv run x.py"
  check "$sh: no uv.lock: runs" "0|1" "$RC|$UV"
  check "$sh: … the not-checked line" 'has "⚠ hiveguard: not checked: there is no uv.lock in $P yet (uv creates it, then installs what it resolves); to check first: uv lock, then uv sync; uv runs as typed"'
  printf '%s\n' "$OUT" > "$SB/out-nolock-$sh.txt"

  # --- when uv does not install from the lock: silent ------------------------------
  mkproj "$P" bad-all@0.3.0
  printf '# /// script\n# dependencies = ["requests"]\n# ///\nprint(1)\n' > "$P/inline.py"
  printf 'print(1)\n' > "$P/plain.py"
  for c in "uv run --no-sync x.py" "uv run --no-project x.py" "uv run --script x.py" "uv run -s x.py" \
           "uv run inline.py" "uv sync --help" "uv sync -h" "uv run --help" "uv sync --dry-run" \
           "uv sync --check" "uv sync --script inline.py" "uv --version" "uv lock" "uv run -p3.12 -s x.py" \
           "uv run --python 3.12 --no-project x.py" "UV_NO_SYNC=1 uv run x.py" "UV_NO_PROJECT=true uv run x.py" "uv -h" \
           "uv --directory $P/sub run ../inline.py" "uv run --no_workspace x.py"; do
    gl $sh "$P" "$c"
    check "$sh: $c (listed lock): runs, no lock check" "0|0" "$RC|$RD"
  done
  gl $sh "$P" "uv run --with six inline.py"
  check "$sh: uv run --with six inline.py (listed lock): only the names are checked, uv runs" '[ "$RC" = 0 ] && [ "$UV" = 1 ] && ! has "uv.lock"'
  gl $sh "$P" "uvx ruff"
  check "$sh: uvx ruff (listed lock): only the name is checked, uvx runs" '[ "$RC" = 0 ] && [ "$(calls "$STUBS/uvx.calls")" = 1 ] && ! has "uv.lock"'
  UV_NO_SYNC=0 gl $sh "$P" "uv run x.py"
  check "$sh: UV_NO_SYNC=0: checked" "2|0" "$RC|$UV"
  gl $sh "$P" "uv run plain.py"
  check "$sh: a script without inline metadata: the project's lock is checked" "2|0" "$RC|$UV"
  gl $sh "$P" "uv run x.py --no-project"
  check "$sh: an option after the command is the command's: still checked" "2|0" "$RC|$UV"

  # --- outside a project: silent, no process started ---------------------------------
  for c in "uv run x.py" "uv sync" "uv run --frozen x.py" "uv --directory $OUTSIDE run x.py" "uv --version"; do
    gl $sh "$OUTSIDE" "$c"
    check "$sh: outside a project, $c: untouched, no process before uv" "0|1|0|0" "$RC|$UV|$RD|$ST"
  done
  gl $sh "$P" "uv --version"
  check "$sh: uv --version in a project: no process before uv" "0|1|0|0" "$RC|$UV|$RD|$ST"
  # a pyproject.toml that is not a uv project (tool settings only): silent
  rm -rf "$SB/tools"; mkdir -p "$SB/tools"; printf '[tool.ruff]\nline-length = 100\n' > "$SB/tools/pyproject.toml"
  gl $sh "$SB/tools" "uv run x.py"
  check "$sh: pyproject.toml without [project]: silent" "0|1|[run][x.py]" "$RC|$UV|$OUT"

  # --- the cache --------------------------------------------------------------------
  rm -f "$CACHE"
  mkproj "$P" six@1.16.0
  gl $sh "$P" "uv run x.py"
  check "$sh: first run: the reader runs" "0|1" "$RC|$RD"
  check "$sh: … the verdict is kept" '[ -s "$CACHE" ]'
  gl $sh "$P" "uv run x.py"
  check "$sh: unchanged project: cached, no reader, one stat, silent" "0|1|0|1|[run][x.py]" "$RC|$UV|$RD|$ST|$OUT"
  gl $sh "$P/sub" "uv run x.py"
  check "$sh: … from a subdirectory too" "0|0" "$RC|$RD"
  uvlock "$P/uv.lock" six@1.16.0 bad-all@1.0; touch -t 202601010001 "$P/uv.lock"
  gl $sh "$P" "uv run x.py"
  check "$sh: the lock changed (same mtime, other size): checked again, stopped" "2|1|0" "$RC|$RD|$UV"
  gl $sh "$P" "uv run x.py"
  check "$sh: a listed verdict is never cached: checked again" "2|1" "$RC|$RD"
  mkproj "$P" six@1.16.0
  gl $sh "$P" "uv run x.py; uv run x.py"
  check "$sh: clean again: checked once, then cached" "1|2" "$RD|$UV"
  own a.json "$(entry PyPI bad-all '*')" "$(entry PyPI six 1.16.0)"
  gl $sh "$P" "uv run x.py"
  check "$sh: the list changed: checked again, stopped" "2|1" "$RC|$RD"
  own a.json "$(entry PyPI bad-all '*')" "$(entry PyPI evil-py 1.0)" "$(entry pypi some_py 2.0 3.0)" "$(entry npm left-pad 9.9.9)"
  gl $sh "$P" "uv run x.py"
  check "$sh: the list restored: checked again, runs" "0|1" "$RC|$RD"
  printf '{"entries":[]}\n' > "$LIST/b.json"
  gl $sh "$P" "uv run x.py"
  check "$sh: a list file added: checked again" "1" "$RD"
  rm -f "$LIST/b.json"
  gl $sh "$P" "uv run --frozen x.py"
  check "$sh: --frozen is its own cache entry: checked" "1" "$RD"
  # repeat suppression: a partly-checked lock (a git entry)
  rm -f "$CACHE"
  mkproj "$P" six@1.16.0 gitpkg@git
  gl $sh "$P" "uv run x.py; uv run x.py; uv run x.py"
  check "$sh: partly checked (git entry), three runs in one shell: checked once, uv runs thrice" "0|1|3" "$RC|$RD|$UV"
  check "$sh: … the yellow line once, nothing after it" '[ "$(lines "⚠ hiveguard: partly checked")" = 1 ] && [ "$(lines "hiveguard")" = 1 ] && has "checked by name and version only, what they hold was NOT checked: gitpkg (git https://example.com/gitpkg.git?rev=main#abc)"'
  printf '%s\n' "$OUT" > "$SB/out-git-$sh.txt"
  gl $sh "$P" "uv run x.py; uv run x.py"
  check "$sh: … a new shell: from the cache, one dim line, then nothing" "0|0|2|1" "$RC|$RD|$UV|$(lines "hiveguard")"
  check "$sh: … the dim line" 'has "hiveguard: partly checked (as before): uv.lock in $P (git, URL or file entries)" && ! has "⚠"'
  gl $sh "$P" "uv sync"
  check "$sh: uv sync of the same lock: the full yellow line again" '[ "$RD" = 1 ] && has "⚠ hiveguard: partly checked: uv.lock (1 package)"'
  # an unwritable cache: a full check each time, the line once per shell
  mkproj "$P" six@1.16.0 gitpkg@git
  HIVEGUARD_UV_LOCK_CACHE="$SB/no-such-dir/x/cache.tsv" gl $sh "$P" "uv run x.py; uv run x.py"
  mkdir -p "$SB/ro"; chmod 0500 "$SB/ro"
  check "$sh: a cache that cannot be written: checked each time, uv runs" "0|2|2" "$RC|$RD|$UV"
  check "$sh: … yellow once, then the dim line" '[ "$(lines "⚠ hiveguard: partly checked")" = 1 ] && [ "$(lines "hiveguard: partly checked (as before)")" = 1 ]'
  HIVEGUARD_UV_LOCK_CACHE="$SB/ro/cache.tsv" gl $sh "$P" "uv run x.py; uv run x.py"
  check "$sh: a read-only cache folder: checked each time, uv runs" "0|2|2" "$RC|$RD|$UV"
  printf 'garbage\tline\n\t\t\n' > "$SB/junk.tsv"
  HIVEGUARD_UV_LOCK_CACHE="$SB/junk.tsv" gl $sh "$P" "uv run x.py"
  check "$sh: a cache with junk lines: a full check, runs" "0|1|1" "$RC|$RD|$UV"
  chmod 0700 "$SB/ro"

  # --- arguments, stdin, exit code untouched -------------------------------------------
  mkproj "$P" six@1.16.0
  reset_all
  if [ "$sh" = zsh ]; then
    want="$(cd "$P" && printf 'in 1\nin 2\n' | UVEXIT=7 UVSTDIN=1 PATH="$TP" "$ZSH" -f -c 'uv run x.py "a b" "" "*"; echo "rc=$?"' 2>&1)"
    got="$(cd "$P" && printf 'in 1\nin 2\n' | UVEXIT=7 UVSTDIN=1 PATH="$TP" "$ZSH" -f -c 'source "$1"; uv run x.py "a b" "" "*"; echo "rc=$?"' zsh "$GUARD" 2>&1)"
  else
    want="$(cd "$P" && printf 'in 1\nin 2\n' | UVEXIT=7 UVSTDIN=1 PATH="$TP" bash --norc --noprofile -c 'uv run x.py "a b" "" "*"; echo "rc=$?"' 2>&1)"
    got="$(cd "$P" && printf 'in 1\nin 2\n' | UVEXIT=7 UVSTDIN=1 PATH="$TP" bash --norc --noprofile -c '. "$1"; uv run x.py "a b" "" "*"; echo "rc=$?"' bash "$GUARD" 2>&1)"
  fi
  check "$sh: clean lock: arguments, stdin and exit code untouched" "$want" "$got"
  check "$sh: … (the stub saw them)" "[run][x.py][a b][][*]|in 1|in 2|rc=7" "$(printf '%s\n' "$got" | tr '\n' '|' | sed 's/|$//')"

  # --- --with and the lock: both checks -------------------------------------------------
  mkproj "$P" bad-all@0.3.0
  gl $sh "$P" "uv run --with six x.py"
  check "$sh: --with <clean> and a listed lock entry: stopped" "2|0" "$RC|$UV"
  check "$sh: … the names line, then one block" 'has "only the packages named (six) were checked" && [ "$(lines "COMPROMISED PACKAGE")" = 1 ] && has "uv run stopped before anything was installed: found in uv.lock"'
  gl $sh "$P" "uv run --with evil-py==1.0 x.py"
  check "$sh: --with <listed> and a listed lock entry: one block" "2|0|1" "$RC|$UV|$(lines "COMPROMISED PACKAGE")"

  # --- the reader or the list missing: said, uv runs --------------------------------------
  mkdir -p "$SB/lonely"; cp "$SB/bin/hiveguard-guard.sh" "$SB/lonely/"
  G0="$GUARD"; GUARD="$SB/lonely/hiveguard-guard.sh"
  gl $sh "$P" "uv sync"
  check "$sh: reader missing, uv sync: runs, says not checked" "0|1" "$RC|$UV"
  check "$sh: … the line" 'has "not checked: hiveguard'"'"'s list reader is missing"'
  GUARD="$G0"
  gl $sh "$P" "uv run x.py"   # (a block is never cached; make one clean entry)
  mkproj "$P" six@1.16.0; gl $sh "$P" "uv run x.py"
  GUARD="$SB/lonely/hiveguard-guard.sh"
  gl $sh "$P" "uv run x.py"
  check "$sh: reader missing, a cached project: still says not checked" '[ "$RC" = 0 ] && [ "$UV" = 1 ] && has "list reader is missing"'
  GUARD="$G0"
  HIVEGUARD_COMPROMISED="$SB/no-list" gl $sh "$P" "uv run x.py"
  check "$sh: the list missing: runs, says not checked" '[ "$RC" = 0 ] && [ "$UV" = 1 ] && has "not checked: there is no list folder"'
  printf 'not a lock\n' > "$P/uv.lock"
  gl $sh "$P" "uv sync"
  check "$sh: an unreadable uv.lock: runs, says not checked" '[ "$RC" = 0 ] && [ "$UV" = 1 ] && has "not checked: uv.lock in $P could not be read"'

  # --- the reader: other TOML forms of the same lock (review MUST 1) -----------------
  rm -f "$CACHE"
  hdr='version = 1\nrevision = 3\n\n[[package]]\nname = "proj"\nversion = "0.1.0"\nsource = { virtual = "." }\n\n'
  bad='name = "bad-all"\nversion = "0.3.0"\nsource = { registry = "https://pypi.org/simple" }\n'
  for form in '  [[package]]' '[[package]] # c' '[[package]]  ' '[[ package ]]' '\t[[ package]]\t# x'; do
    mkproj "$P"; printf "$hdr$form\n$bad" > "$P/uv.lock"; touch -t 202601010001 "$P/uv.lock"
    gl $sh "$P" "uv sync --frozen"
    check "$sh: header '$form': the entry is read, stopped" "2|0" "$RC|$UV"
  done
  mkproj "$P"; printf "$hdr[[package]]\n  name = \"bad-all\"\n  version = \"0.3.0\"\n  source = { registry = \"https://pypi.org/simple\" }  \n" > "$P/uv.lock"
  gl $sh "$P" "uv sync --frozen"
  check "$sh: indented keys in a package entry: read, stopped" "2|0" "$RC|$UV"
  inl='{ name = "bad-all", version = "0.3.0", source = { registry = "https://pypi.org/simple" } }'
  printf 'version = 1\nrevision = 3\npackage = [ { name = "proj", version = "0.1.0", source = { virtual = "." } }, %s ]\n' "$inl" > "$P/uv.lock"
  gl $sh "$P" "uv sync --frozen"
  check "$sh: an inline package = [ … ] on one line: read, stopped" "2|0" "$RC|$UV"
  printf 'version = 1\nrevision = 3\npackage = [\n  { name = "six", version = "1.16.0", source = { registry = "https://pypi.org/simple" }, wheels = [{ url = "https://x/y.whl", hash = "sha256:00" }] },\n  %s,  # a comment ] with a bracket\n]\n' "$inl" > "$P/uv.lock"
  gl $sh "$P" "uv sync --frozen"
  check "$sh: an inline package = [ … ] over several lines: read, stopped" "2|0" "$RC|$UV"
  printf 'version = 1\nrevision = 3\npackage = [\n  { name = "six", version = "1.16.0", source = { registry = "https://pypi.org/simple" } },\n]\n' > "$P/uv.lock"
  gl $sh "$P" "uv sync --frozen"
  check "$sh: a clean inline lock: the green line counts its package" '[ "$RC" = 0 ] && has "✓ hiveguard: checked uv.lock (1 package)"'
  for form in '[["package"]]' '[package]' '[[Package]]' '[[packages]]' '[[package."x"]]'; do
    printf "$hdr$form\n$bad" > "$P/uv.lock"
    gl $sh "$P" "uv sync --frozen"
    check "$sh: header '$form': not recognised, said loudly (could not be read), uv runs" \
      '[ "$RC" = 0 ] && [ "$UV" = 1 ] && has "not checked: uv.lock in $P could not be read" && ! has "✓"'
  done
  for top in 'package.name = "bad-all"' 'package = [ "bad-all" ]' '"package" = []' 'package = [ { name = "bad-all", version = 3 } ]'; do
    printf 'version = 1\nrevision = 3\n%s\n' "$top" > "$P/uv.lock"
    gl $sh "$P" "uv sync --frozen"
    check "$sh: top-level '$top': said loudly (could not be read), uv runs" \
      '[ "$RC" = 0 ] && [ "$UV" = 1 ] && has "could not be read" && ! has "✓"'
  done

  # --- every lock entry by name and version (review SHOULD 1) --------------------------
  rm -f "$CACHE"
  for src in 'path = "vendor/bad_all-0.3.0-py3-none-any.whl"' 'directory = "vendor/bad-all"' \
             'git = "https://example.com/bad-all.git?rev=v1#abc"' 'url = "https://example.com/bad-all-0.3.0.tar.gz"' \
             'editable = "packages/bad-all"' 'registry = "../wheels"'; do
    mkproj "$P"; mkdir -p "$P/vendor/bad-all" "$P/packages/bad-all"
    printf '[project]\nname = "bad-all"\nversion = "0.3.0"\n' > "$P/vendor/bad-all/pyproject.toml"
    cp "$P/vendor/bad-all/pyproject.toml" "$P/packages/bad-all/pyproject.toml"
    touch -t 202601010000 "$P/vendor/bad-all/pyproject.toml" "$P/packages/bad-all/pyproject.toml"
    printf "${hdr}[[package]]\nname = \"bad-all\"\nversion = \"0.3.0\"\nsource = { %s }\n" "$src" > "$P/uv.lock"; touch -t 202601010001 "$P/uv.lock"
    gl $sh "$P" "uv run x.py"
    check "$sh: a { $src } entry named bad-all 0.3.0: checked by name, stopped" "2|0" "$RC|$UV"
  done
  mkproj "$P"; printf "${hdr}[[package]]\nname = \"six\"\nversion = \"1.16.0\"\nsource = { path = \"vendor/six-1.16.0-py3-none-any.whl\" }\n" > "$P/uv.lock"; touch -t 202601010001 "$P/uv.lock"
  gl $sh "$P" "uv sync"
  check "$sh: a clean wheel file entry: partly checked, by name only" \
    '[ "$RC" = 0 ] && [ "$UV" = 1 ] && has "checked by name and version only, what they hold was NOT checked: six (path vendor/six-1.16.0-py3-none-any.whl)" && ! has "✓"'
  mkdir -p "$P/vendor/nov"; printf '[project]\nname = "nov"\n' > "$P/vendor/nov/pyproject.toml"; touch -t 202601010000 "$P/vendor/nov/pyproject.toml"
  printf "${hdr}[[package]]\nname = \"nov\"\nsource = { directory = \"vendor/nov\" }\n" > "$P/uv.lock"; touch -t 202601010001 "$P/uv.lock"
  gl $sh "$P" "uv sync"
  check "$sh: an entry without a version: not checkable by name, said" \
    '[ "$RC" = 0 ] && has "not checkable by name, NOT checked: nov (directory vendor/nov)" && ! has "✓"'

  # --- workspaces: the lock(s) uv may use (review MUST 2, SHOULD 4, 5) ------------------
  rm -f "$CACHE"
  rm -rf "$W"; mkdir -p "$W/packages/m" "$W/packages/x" "$W/tools/t"
  printf '[project]\nname = "root"\nversion = "0.1.0"\n\n[tool.uv.workspace]\nmembers = [\n  "packages/*",  # all\n]\nexclude = ["packages/x"]\n' > "$W/pyproject.toml"
  printf '[project]\nname = "m"\nversion = "0.1.0"\n' > "$W/packages/m/pyproject.toml"
  printf '[project]\nname = "x"\nversion = "0.1.0"\n' > "$W/packages/x/pyproject.toml"
  printf '[project]\nname = "t"\nversion = "0.1.0"\n' > "$W/tools/t/pyproject.toml"
  wstime() { touch -t 202601010000 "$W/pyproject.toml" "$W"/packages/*/pyproject.toml "$W/tools/t/pyproject.toml"; touch -t 202601010001 "$W"/uv.lock "$W"/packages/*/uv.lock 2>/dev/null; true; }
  uvlock "$W/uv.lock" m@member bad-all@0.3.0; uvlock "$W/packages/m/uv.lock" six@1.16.0; wstime
  gl $sh "$W/packages/m" "uv run x.py"
  check "$sh: a member with its own stray uv.lock: the root's lock is checked too, stopped" "2|0" "$RC|$UV"
  check "$sh: … named by its path" 'has "found in $W/uv.lock"'
  uvlock "$W/uv.lock" m@member six@1.16.0; uvlock "$W/packages/m/uv.lock" bad-all@0.3.0; wstime
  gl $sh "$W/packages/m" "uv run x.py"
  check "$sh: … the listed entry only in the member's own lock: stopped as well (both locks)" "2|0" "$RC|$UV"
  uvlock "$W/packages/m/uv.lock" six@1.16.0; wstime
  gl $sh "$W/packages/m" "uv sync"
  check "$sh: both locks clean: one green line naming both" '[ "$RC" = 0 ] && has "✓ hiveguard: checked uv.lock and $W/uv.lock"'
  rm -f "$W/packages/m/uv.lock"
  gl $sh "$W/packages/x" "uv run x.py"
  check "$sh: an excluded project without a lock: no uv.lock yet (not the root's verdict)" \
    '[ "$RC" = 0 ] && [ "$UV" = 1 ] && has "not checked: there is no uv.lock in $W/packages/x yet"'
  gl $sh "$W/tools/t" "uv run x.py"
  check "$sh: a nested project no member glob matches: no uv.lock yet" \
    '[ "$RC" = 0 ] && has "not checked: there is no uv.lock in $W/tools/t yet"'
  printf '[project]\nname = "root"\nversion = "0.1.0"\n\n[tool.uv.workspace]\nmembers = ["packages/**"]\n' > "$W/pyproject.toml"; wstime
  gl $sh "$W/packages/m" "uv run x.py"
  check "$sh: members the guard cannot expand (**): the root's lock checked, partly" \
    '[ "$RC" = 0 ] && [ "$UV" = 1 ] && has "partly checked" && has "workspace" && ! has "✓"'
  uvlock "$W/uv.lock" m@member bad-all@0.3.0; wstime
  gl $sh "$W/packages/m" "uv run x.py"
  check "$sh: … and a listed entry there: stopped" "2|0" "$RC|$UV"
  # a new member that the lock does not list yet
  printf '[project]\nname = "root"\nversion = "0.1.0"\n\n[tool.uv.workspace]\nmembers = ["packages/*"]\nexclude = ["packages/x"]\n' > "$W/pyproject.toml"
  uvlock "$W/uv.lock" m@member six@1.16.0; wstime; rm -f "$CACHE"
  gl $sh "$W" "uv run x.py; uv run x.py"
  check "$sh: workspace, clean: checked once, then cached, silent" "0|1|2" "$RC|$RD|$UV"
  check "$sh: … silent" '! has "hiveguard"'
  mkdir -p "$W/packages/n"; printf '[project]\nname = "n"\nversion = "0.1.0"\n' > "$W/packages/n/pyproject.toml"; wstime
  gl $sh "$W" "uv run x.py"
  check "$sh: a new member folder: checked again (not the cached verdict)" "0|1" "$RC|$RD"
  check "$sh: … the member uv.lock does not list yet is said" 'has "partly checked" && has "$W/packages/n" && has "uv may re-resolve"'
  gl $sh "$W" "uv run --frozen x.py"
  check "$sh: … with --frozen: no caveat" '[ "$RC" = 0 ] && ! has "partly"'
  rm -rf "$W/packages/n"

  # --- options that let uv re-resolve the lock (review MUST 3) ---------------------------
  mkproj "$P" six@1.16.0
  for c in "uv sync --upgrade" "uv sync -U" "uv sync -P six" "uv sync -qP six" "uv sync --upgrade-package six" "uv sync --upgrade-package=six" \
           "uv sync --upgrade-group dev" "uv run --upgrade x.py" "uv run -U x.py" "uv run -P six x.py" "uv run --resolution lowest x.py" \
           "uv sync --prerelease allow" "uv sync --exclude-newer 2026-01-01" "uv sync --exclude-newer-package six=2026-01-01" \
           "uv sync --index https://x.example" "uv sync --default-index https://x.example" "uv sync -i https://x.example" \
           "uv run --index-url=https://x.example x.py" "uv sync --extra-index-url https://x.example" "uv sync -f ./w" \
           "uv run --find-links ./w x.py" "uv sync --fork-strategy fewest" "uv sync --no-sources" "uv run --no-index x.py" \
           "uv sync --index-strategy unsafe-best-match" "UV_RESOLUTION=lowest uv sync" "UV_PRERELEASE=allow uv run x.py" \
           "UV_EXCLUDE_NEWER=2026-01-01 uv sync" "UV_INDEX=https://x.example uv run x.py" "UV_DEFAULT_INDEX=https://x.example uv sync" \
           "UV_INDEX_URL=https://x.example uv sync" "UV_EXTRA_INDEX_URL=https://x.example uv sync" "UV_FIND_LINKS=./w uv sync" \
           "UV_INDEX_STRATEGY=unsafe-best-match uv sync" "UV_UPGRADE=1 uv sync" "UV_UPGRADE_PACKAGE=six uv run x.py" "UV_NO_SOURCES=1 uv sync"; do
    rm -f "$CACHE"
    gl $sh "$P" "$c"
    check "$sh: $c: partly checked (uv may re-resolve), uv runs, nothing cached" \
      '[ "$RC" = 0 ] && [ "$UV" = 1 ] && [ "$RD" = 1 ] && has "partly checked" && has "uv may re-resolve" && ! has "✓" && [ ! -s "$CACHE" ]'
  done
  gl $sh "$P" "uv run x.py"
  gl $sh "$P" "uv run --upgrade x.py"
  check "$sh: a cached clean verdict is not used for uv run --upgrade" '[ "$RD" = 1 ] && has "uv may re-resolve"'
  gl $sh "$P" "uv sync --frozen --upgrade"
  check "$sh: --frozen with --upgrade: the lock is used as is: green" '[ "$RC" = 0 ] && has "✓" && ! has "partly"'
  mkproj "$P" bad-all@0.3.0
  gl $sh "$P" "uv sync --upgrade"
  check "$sh: --upgrade and a listed lock entry: stopped" "2|0" "$RC|$UV"

  # --- the physical folder, as uv sees it (review MUST 4) --------------------------------
  mkproj "$P" bad-all@0.3.0
  rm -rf "$SB/lnk" "$SB/B"; ln -s "$P/sub" "$SB/lnk"
  mkproj "$SB/B" six@1.16.0; ln -s "$P/sub" "$SB/B/la"
  gl $sh "$SB/lnk" "uv run x.py"
  check "$sh: the shell in a symlink into a project: its lock is checked, stopped" "2|0" "$RC|$UV"
  for c in "uv --directory $SB/lnk run x.py" "uv --project $SB/lnk sync" "uv --directory $SB/B/la/.. run x.py" "uv --directory $SB --project lnk sync"; do
    gl $sh "$OUTSIDE" "$c"
    check "$sh: $c (a symlink into the listed project): stopped" "2|0" "$RC|$UV"
  done
  gl $sh "$SB/B/la" "uv run x.py"
  check "$sh: a link into project P inside project B: P's lock is checked (uv's choice)" "2|0" "$RC|$UV"
  gl $sh "$SB/B" "uv run x.py"
  check "$sh: … B itself: clean" "0|1" "$RC|$UV"

  # --- the checking code is part of the cached verdict (review MUST 5) -------------------
  rm -f "$CACHE"
  mkproj "$P" six@1.16.0
  gl $sh "$P" "uv run x.py; uv run x.py"
  check "$sh: clean: checked once" "1" "$RD"
  for f in add-compare.sh add-catalogue.sh compromised-list hiveguard-guard.sh; do
    printf '\n' >> "$SB/binw/$f"
    gl $sh "$P" "uv run x.py"
    check "$sh: $f changed (an upgrade): the cached verdict expires, checked again" "0|1" "$RC|$RD"
  done

  # --- a crash of the reader never looks like a block (review SHOULD 6) -------------------
  rm -rf "$SB/binc"; cp -R "$SB/bin" "$SB/binc"
  printf '#!/bin/sh\necho "boom" >&2\nexit 1\n' > "$SB/binc/compromised-list"; chmod +x "$SB/binc/compromised-list"
  G0="$GUARD"; GUARD="$SB/binc/hiveguard-guard.sh"
  gl $sh "$P" "uv sync"
  check "$sh: the reader fails (exit 1, no verdict): uv runs, said not checked" \
    '[ "$RC" = 0 ] && [ "$UV" = 1 ] && has "not checked" && has "running unchecked"'
  GUARD="$G0"
  mkproj "$P" bad-all@0.3.0
  (cd "$P" && PATH="$TP" bash "$SB/bin/compromised-list" check-uv-lock sync "$P" 0 "" >/dev/null 2>&1); rc=$?
  check "$sh: check-uv-lock: a listed entry is its own exit code (10)" "10" "$rc"

  # --- a full cache: one lookup, not a read of every line (review SHOULD 3) ---------------
  rm -f "$CACHE"; mkproj "$P" six@1.16.0
  gl $sh "$P" "uv run x.py"
  { i=0; while [ "$i" -lt 199 ]; do printf '/k%d|0|x\t/k:1:2:3;\tclean\t\t/k%d\n' "$i" "$i"; i=$((i + 1)); done; cat "$CACHE"; } > "$CACHE.n" && mv "$CACHE.n" "$CACHE"
  gl $sh "$P" "uv run x.py"
  check "$sh: 200 records, the project's last: cached, no reader, one stat" "0|0|1" "$RC|$RD|$ST"

  # --- GNU stat first on PATH on macOS (review SHOULD 7) ----------------------------------
  case "${OSTYPE:-$(uname -s)}" in
    darwin*|Darwin*)
      mkdir -p "$SB/gnustat"
      printf '#!/bin/sh\necho x >> "%s/stat.calls"\ncase " $* " in *" -n "*) echo "stat: invalid option" >&2; exit 1 ;; esac\n[ "$1" = -L ] && [ "$2" = --printf ] && shift 3\nexec "%s" -L -n -f "%%N:%%i:%%z:%%Fm;" "$@"\n' "$SB" "$REALSTAT" > "$SB/gnustat/stat"
      chmod +x "$SB/gnustat/stat"
      TP0="$TP"; TP="$STUBS:$SB/gnustat:$SB/sysbin"
      rm -f "$CACHE"; gl $sh "$P" "uv run x.py"; gl $sh "$P" "uv run x.py"
      check "$sh: a GNU stat first on PATH: the cache still works" "0|0" "$RC|$RD"
      TP="$TP0" ;;
  esac

  # --- global options whose value is a subcommand word (review SHOULD 8) -------------------
  mkproj "$P" bad-all@0.3.0
  for c in "uv --python python sync" "uv -p python run x.py" "uv --python-platform tree sync" "uv -qp python sync"; do
    gl $sh "$P" "$c"
    check "$sh: $c: checked, stopped" "2|0" "$RC|$UV"
  done

  # --- project tables in other TOML forms (review SHOULD 9) ---------------------------------
  for pp in '[ project ]\nname = "proj"\n' 'project = { name = "proj", version = "0.1.0" }\n' '[dependency-groups]\ndev = ["six"]\n' '[ "project" ]  # c\nname = "proj"\n'; do
    mkproj "$P" bad-all@0.3.0; printf "$pp" > "$P/pyproject.toml"; touch -t 202601010000 "$P/pyproject.toml"
    gl $sh "$P" "uv run x.py"
    check "$sh: pyproject.toml '$pp': a project, stopped" "2|0" "$RC|$UV"
  done

  # --- inline script metadata: only a real PEP 723 block in a .py file (review SHOULD 2) ----
  mkproj "$P" bad-all@0.3.0
  printf '#!/bin/sh\n# /// script\n# dependencies = []\n# ///\necho hi\n' > "$P/tool"; chmod +x "$P/tool"
  printf '"""\n# /// script\n"""\nprint(1)\n' > "$P/open.py"
  printf '# /// script\n\n# dependencies = []\n# ///\n' > "$P/gap.py"
  printf '# /// script\n# dependencies = []\n# ///\n' > "$P/win.pyw"
  for c in "uv run ./tool" "uv run tool" "uv run open.py" "uv run gap.py"; do
    gl $sh "$P" "$c"
    check "$sh: $c (no PEP 723 block uv would use): the lock is checked, stopped" "2|0" "$RC|$UV"
  done
  for c in "uv run win.pyw"; do
    gl $sh "$P" "$c"
    check "$sh: $c (a PEP 723 block): no lock check" "0|0" "$RC|$RD"
  done
done

# --- inside hiveguard add: stand aside ----------------------------------------------------
rm -rf "$SB/bin5"; cp -R "$SB/bin" "$SB/bin5"
cat > "$SB/bin5/safe-add" <<'EOF'
#!/usr/bin/env bash
. "$(dirname "$0")/hiveguard-guard.sh"
export HIVEGUARD_GUARD_CONTEXT=add
"$@"
EOF
chmod +x "$SB/bin5/safe-add"
mkproj "$P" bad-all@0.3.0
for c in "uv sync" "uv run x.py"; do
  reset_all
  # shellcheck disable=SC2086
  OUT="$(cd "$P" && PATH="$TP" bash "$SB/bin5/safe-add" $c 2>&1)"; RC=$?
  check "hiveguard add's own safe-add: $c steps aside, uv runs once" \
    "0|hiveguard: the shell guard steps aside: hiveguard add checks this install itself|1" \
    "$RC|$(printf '%s\n' "$OUT" | grep -v '^\[')|$(calls "$STUBS/uv.calls")"
done

# the exact lines, for the report
for f in block-run block-sync green stale nolock git; do
  [ -f "$SB/out-$f-bash.txt" ] && { echo "--- $f"; grep -v '^\[' "$SB/out-$f-bash.txt"; }
done
add_done
