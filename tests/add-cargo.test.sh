#!/usr/bin/env bash
# add-cargo.test.sh — bin/add-resolve-cargo.sh: `hiveguard add cargo` (plan T6,
# design D§5.5). The three states of the published lockfile are critical
# core C: only "member present, extracted non-empty" and "archive listed,
# no such member" may reach the gate; everything else is "could not be
# checked".
#
# cargo, curl and tar are stub scripts steered by CS_* variables; the scanner
# is stub_osv. No real manager, no network; nothing outside the sandbox is
# written. The bumblebee guard is the shipped file, untouched.
#
# Usage: bash tests/add-cargo.test.sh
set -uo pipefail          # deliberately not -e: a failed check must not abort

# shellcheck source=add-helpers.sh
. "$(cd "$(dirname "$0")" && pwd)/add-helpers.sh"
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }
add_sandbox

RES="$HG_REPO/bin/add-resolve-cargo.sh"
WORK="$SB/work"
cd "$WORK" || exit 1
export CS_FIX="$HG_FIX"
REG_SRC='registry+https://github.com/rust-lang/crates.io-index'
# The stub archive's SHA-256: the cargo stub writes it as every checksum, so the
# downloaded archive is "the one cargo would install" unless a case says not.
CS_SUM="$(printf 'not really a gzip archive\n' | shasum -a 256 | cut -c1-64)"
export CS_SUM

# --- stubs ---------------------------------------------------------------------
# CS_CARGO  ok | fail | exit3 | nothing | noise | sleep | other | othersrc | two
#           | nosum | pathdep | gitdep | badhdr | unkhdr | build
# CS_CURL   ok | fail | empty | noout | sleep | other
# CS_LIST   full | nolock | notoml | empty | fail | sleep | upper | dslash
#           | dotslash | dotmid | twice | bothcase | itoanolock (itoa without a lock)
# CS_X      ok | empty | fail | rootonly | pubpath | pubgit | badhdr | sleep
mk_stubs() {
  stub_script cargo <<'EOF'
case "$1" in
  generate-lockfile)
    mp=""; prev=""
    for a in "$@"; do [ "$prev" = --manifest-path ] && mp="$a"; prev="$a"; done
    d="$(dirname "$mp")"; cp "$_d/cargo.env" "$_d/cargo.env.res"
    if grep -q '^itoa ' "$mp"; then f="$CS_FIX/cargo-itoa.lock.toml"; else f="$CS_FIX/cargo-time.lock.toml"; fi
    case "${CS_CARGO:-ok}" in
      fail)
        echo "    Updating crates.io index" >&2
        echo "error: no matching package named \`nope\` found" >&2
        echo "location searched: crates.io index" >&2
        echo "required by package \`hiveguard-resolve v0.0.0 ($d)\`" >&2
        exit 101 ;;
      exit3) echo "error: something went wrong" >&2; exit 3 ;;
      nothing) exit 0 ;;
      noise) printf '\001\002\377\376binary\000noise' > "$d/Cargo.lock"; exit 0 ;;
      sleep) echo "$$" > "$_d/cargo.pid"; exec sleep 30 ;;
      other) f="$CS_FIX/cargo-itoa.lock.toml" ;;
      two) f="$CS_FIX/cargo-time-two.lock.toml" ;;
      othersrc)
        sed 's#^source = "registry+https://github.com/rust-lang/crates.io-index"#source = "registry+https://mirror.example/index"#' \
          "$f" > "$d/Cargo.lock"; exit 0 ;;
      nosum) grep -v '^checksum = ' "$f" > "$d/Cargo.lock"; exit 0 ;;
      file) cp "$CS_CFILE" "$d/Cargo.lock"; exit 0 ;;
    esac
    sed "s/^checksum = \".*\"/checksum = \"$CS_SUM\"/" "$f" > "$d/Cargo.lock"
    case "${CS_CARGO:-ok}" in
      pathdep) printf '\n[[package]]\nname = "local-dep"\nversion = "0.1.0"\n' >> "$d/Cargo.lock" ;;
      gitdep) printf '\n[[package]]\nname = "git-dep"\nversion = "0.1.0"\nsource = "git+https://example.com/x#abc"\n' >> "$d/Cargo.lock" ;;
      badhdr) sed 's/^\[\[package\]\]$/[[ package ]]/' "$d/Cargo.lock" > "$d/l.tmp" && mv "$d/l.tmp" "$d/Cargo.lock" ;;
      unkhdr) printf '\n[foo]\nname = "x"\n' >> "$d/Cargo.lock" ;;
      build) sed 's/^version = "0.1.45"$/version = "0.1.45+b1"/' "$d/Cargo.lock" > "$d/l.tmp" && mv "$d/l.tmp" "$d/Cargo.lock" ;;
    esac
    exit 0 ;;
  install)
    t="$(sed -n 's#^\(.*/hiveguard-add\.[^/]*\)/.*#\1#p' "$_d/cargo.argv.1" | head -n 1)"
    if [ -n "$t" ] && [ -d "$t" ]; then echo present; else echo "gone:$t"; fi > "$_d/cargo.tmpstate"
    exit 0 ;;
esac
echo "stub cargo: unexpected call" >&2
exit 64
EOF
  stub_script curl <<'EOF'
o=""; prev=""
for a in "$@"; do [ "$prev" = -o ] && o="$a"; prev="$a"; done
case "${CS_CURL:-ok}" in
  ok) printf 'not really a gzip archive\n' > "$o"; exit 0 ;;
  fail) echo "curl: (22) The requested URL returned error: 404" >&2; exit 22 ;;
  empty) : > "$o"; exit 0 ;;
  noout) exit 0 ;;
  sleep) echo "$$" > "$_d/curl.pid"; exec sleep 30 ;;
  other) printf 'another archive\n' > "$o"; exit 0 ;;
esac
exit 64
EOF
  stub_script tar <<'EOF'
arc="$2"; c="$(basename "$arc" .crate)"
case "$1" in
  -tzf)
    case "${CS_LIST:-full}" in
      full) printf '%s\n' "$c/.cargo_vcs_info.json" "$c/Cargo.toml" "$c/Cargo.toml.orig" "$c/Cargo.lock" "$c/src/lib.rs" ;;
      nolock) printf '%s\n' "$c/Cargo.toml" "$c/Cargo.toml.orig" "$c/src/lib.rs" ;;
      notoml) printf '%s\n' "$c/src/lib.rs" "$c/Cargo.lock" ;;
      empty) printf '\n' ;;
      fail) echo "tar: Error opening archive: Unrecognized archive format" >&2; exit 1 ;;
      sleep) echo "$$" > "$_d/tar.pid"; exec sleep 30 ;;
      upper) printf '%s\n' "$c/Cargo.toml" "$c/CARGO.LOCK" ;;
      dslash) printf '%s\n' "$c/Cargo.toml" "$c//Cargo.lock" ;;
      dotslash) printf '%s\n' "$c/Cargo.toml" "./$c/Cargo.lock" ;;
      dotmid) printf '%s\n' "$c/Cargo.toml" "$c/./Cargo.lock" ;;
      twice) printf '%s\n' "$c/Cargo.toml" "$c/Cargo.lock" "$c/Cargo.lock" ;;
      bothcase) printf '%s\n' "$c/Cargo.toml" "$c/Cargo.lock" "$c/cargo.lock" ;;
      itoanolock) case "$c" in
                    itoa-*) printf '%s\n' "$c/Cargo.toml" "$c/src/lib.rs" ;;
                    *) printf '%s\n' "$c/Cargo.toml" "$c/Cargo.lock" "$c/src/lib.rs" ;;
                  esac ;;
      nonascii) printf '%s\n' "$c/Cargo.toml" "$c/src/lib.rs"; printf '%s/Cargo.loc\342\204\252\n' "$c" ;;
      deepascii) printf '%s\n' "$c/Cargo.toml" "$c/Cargo.lock"; printf '%s/src/caf\303\251.rs\n' "$c" ;;
    esac
    exit 0 ;;
  -xzOf)
    case "${CS_X:-ok}" in
      ok) case "$c" in
            time-*) cat "$CS_FIX/cargo-time-published.lock.toml" ;;
            itoa-*) cat "$CS_FIX/cargo-itoa-published.lock.toml" ;;
          esac ;;
      rootonly) cat "$CS_FIX/cargo-time-rootonly.lock.toml" ;;
      empty) : ;;
      fail) echo "tar: $3: Not found in archive" >&2; echo "tar: Error exit delayed from previous errors." >&2; exit 1 ;;
      pubpath) cat "$CS_FIX/cargo-time-published.lock.toml"; printf '\n[[package]]\nname = "evil"\nversion = "1.0.0"\n' ;;
      pubgit) cat "$CS_FIX/cargo-time-published.lock.toml"; printf '\n[[package]]\nname = "evil"\nversion = "1.0.0"\nsource = "git+https://example.com/e#1"\n' ;;
      badhdr) sed 's/^\[\[package\]\]$/[[ package ]]/' "$CS_FIX/cargo-time-published.lock.toml" ;;
      sleep) echo "$$" > "$_d/tar.pid"; exec sleep 30 ;;
      file) cat "$CS_XFILE" ;;
    esac
    exit 0 ;;
esac
exit 64
EOF
}
reset_all() {
  stub_reset cargo; stub_reset curl; stub_reset tar; stub_reset osv-scanner
  unset CS_CARGO CS_CURL CS_LIST CS_X CS_CFILE CS_XFILE HIVEGUARD_ADD_TIMEOUT
  export CS_FIX
  mk_stubs
}

# --- scanner specs -------------------------------------------------------------
# The fresh time tree (cargo-time.lock.toml): 6 registry packages + the root.
spec_time_fresh() {  # index
  printf '%s\n' "$1 hiveguard-resolve 0.0.0" "$1 libc 0.2.191" "$1 time 0.1.45" \
    "$1 wasi 0.10.0+wasi-snapshot-preview1" "$1 winapi 0.3.9" \
    "$1 winapi-i686-pc-windows-gnu 0.4.0" "$1 winapi-x86_64-pc-windows-gnu 0.4.0"
}
# The published time tree (cargo-time-published.lock.toml): 5 registry + the crate.
spec_time_pub() {  # index
  printf '%s\n' "$1 time 0.1.45" "$1 libc 0.2.150" "$1 wasi 0.10.0+wasi-snapshot-preview1" \
    "$1 winapi 0.3.9" "$1 winapi-i686-pc-windows-gnu 0.4.0" "$1 winapi-x86_64-pc-windows-gnu 0.4.0"
}
spec_itoa_fresh() { printf '%s\n' "$1 hiveguard-resolve 0.0.0" "$1 itoa 1.0.11"; }
spec_itoa_pub() { printf '%s\n' "$1 itoa 1.0.11" "$1 no-panic 0.1.30"; }

osv_args() { cat "$STUBS/osv-scanner.argv" 2>/dev/null; }
osv_locks() { sed -n '/^-L$/{n;p;}' "$STUBS/osv-scanner.argv" 2>/dev/null; }
has_line() { printf '%s\n' "$1" | grep -q -x -F -e "$2"; }
has_text() { printf '%s\n' "$1" | grep -q -F -e "$2"; }
reason_is() {  # label expected-reason
  check "$1: exit 3" 3 "$ADD_RC"
  check "$1: reason" "✖ NOT CHECKED — $2" "$(printf '%s\n' "$ADD_OUT" | grep '^✖ NOT CHECKED' | head -n 1)"
  check "$1: no outcome other than NOT CHECKED" "! printf '%s\n' \"\$ADD_OUT\" | grep -q -E '^(✓|⚠|→ installing)'"
  no_install "$1"
}
reason_either() {  # label reason-a reason-b — awk may refuse binary noise itself (locale)
  local got
  got="$(printf '%s\n' "$ADD_OUT" | grep '^✖ NOT CHECKED' | head -n 1)"
  check "$1: exit 3" 3 "$ADD_RC"
  check "$1: reason ($got)" "[ \"\$got\" = \"✖ NOT CHECKED — $2\" ] || [ \"\$got\" = \"✖ NOT CHECKED — $3\" ]"
  no_install "$1"
}
no_install() {  # label
  check "$1: cargo install not run" "! grep -q -x -s install \"\$STUBS\"/cargo.argv.*"
}

WHERE='checked per crate: a fresh resolution and the lockfile the crate was published with; the install uses the published lockfile (--locked)'
WHERE_UNLOCKED='checked per crate: a fresh resolution, and the lockfile the crate was published with where there is one; the install runs without --locked and resolves again, as the fresh resolution did'

# ===============================================================================
echo "# 1. clean tree, both lockfiles (state row 1)"
reset_all
mkdir -p "$WORK/sub"; printf 'x\n' > "$WORK/sub/file"
snapshot_tree "$WORK" "$SB/work.before"
{ spec_time_fresh 1; spec_time_pub 2; } > "$SB/spec.both"
stub_osv 0 "$SB/spec.both"
run_add cargo time
check "clean: exit 0" 0 "$ADD_RC"
check "clean: first line" "has_line \"\$ADD_OUT\" 'hiveguard add: checking time (cargo) before installing'"
check "clean: where line" "has_line \"\$ADD_OUT\" \"\$WHERE\""
check "clean: count line with two numbers" "has_line \"\$ADD_OUT\" 'tree checked: 6 packages freshly resolved + 6 from published lockfiles (cargo)'"
check "clean: outcome" "has_line \"\$ADD_OUT\" '✓ checked and clean — no known vulnerabilities in the tree'"
check "clean: install line (exactly the checked version)" "has_line \"\$ADD_OUT\" '→ installing: cargo install time@0.1.45 --locked'"
check "clean: note on the pinned version" "has_line \"\$ADD_OUT\" 'checked time latest = 0.1.45; installing exactly that'"
check "clean: install argv pins the checked version, --locked" "install
time@0.1.45
--locked" "$(cat "$STUBS/cargo.argv.2" 2>/dev/null)"
check "clean: the resolution ran with incompatible rust versions allowed (env form)" "grep -q -x 'CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow' \"\$STUBS/cargo.env.res\""
T="$(sed -n 's#^\(.*/hiveguard-add\.[^/]*\)/.*#\1#p' "$STUBS/cargo.argv.1" | head -n 1)"
check "clean: resolution argv (generate-lockfile, --manifest-path in the temp folder)" "generate-lockfile
--manifest-path
$T/cargo/1/Cargo.toml" "$(cat "$STUBS/cargo.argv.1" 2>/dev/null)"
check "clean: temp folder found" "[ -n \"\$T\" ]"
check "clean: cargo resolution ran in the user's folder (config is read from there, as for the install)" "$WORK" "$(sed -n 1p "$STUBS/cargo.cwd")"
check "clean: curl argv" "-q
-fsSL
--proto
=https
-o
$T/cargo/1/download/time-0.1.45.crate
https://static.crates.io/crates/time/time-0.1.45.crate" "$(cat "$STUBS/curl.argv.1" 2>/dev/null)"
check "clean: tar listing argv" "-tzf
$T/cargo/1/download/time-0.1.45.crate" "$(cat "$STUBS/tar.argv.1" 2>/dev/null)"
check "clean: tar extraction argv (one member, printed)" "-xzOf
$T/cargo/1/download/time-0.1.45.crate
time-0.1.45/Cargo.lock" "$(cat "$STUBS/tar.argv.2" 2>/dev/null)"
check "clean: scanner got the fresh and the published lockfile, both named Cargo.lock" "$T/cargo/1/Cargo.lock
$T/cargo/1/published/Cargo.lock" "$(osv_locks)"
check "clean: temp folder gone when the install ran" "[ \"\$(cat \"\$STUBS/cargo.tmpstate\")\" = \"gone:\$T\" ]"
check "install env: cwd is the user's folder" "$WORK" "$(cat "$STUBS/cargo.cwd")"
check "install env: PATH has no temp folder" "! grep '^PATH=' \"\$STUBS/cargo.env\" | grep -q -F -e \"\$T\""
check "install env: no variable points into the temp folder" "! grep -q -F -e \"\$T\" \"\$STUBS/cargo.env\""
check "install env: no CARGO_ variable set by the check" "! grep -q '^CARGO_' \"\$STUBS/cargo.env\""
check "install argv: no word in the temp folder" "! grep -q -F -e \"\$T\" \"\$STUBS/cargo.argv.2\""
assert_tree_unchanged "$WORK" "$SB/work.before"

echo "# 2. manifest written by the check"
reset_all
stub_osv 0 "$SB/spec.both"
# Keep the temp folder's manifest: copy it out from inside the cargo stub.
stub_script cargo <<'EOF'
case "$1" in
  generate-lockfile)
    mp="$3"; cp "$mp" "$_d/manifest.$HG_STUB_CALL"
    sed "s/^checksum = \".*\"/checksum = \"$CS_SUM\"/" "$CS_FIX/cargo-time.lock.toml" > "$(dirname "$mp")/Cargo.lock"; exit 0 ;;
esac
exit 0
EOF
run_add --check-only cargo time@0.1.45 -F 'serde, std' --features alloc --no-default-features
check "manifest: exit 0" 0 "$ADD_RC"
check "manifest: text" '[package]
name = "hiveguard-resolve"
version = "0.0.0"
edition = "2021"
publish = false

[workspace]

[dependencies]
time = { version = "=0.1.45", default-features = false, features = ["serde", "std", "alloc"] }' "$(cat "$STUBS/manifest.1" 2>/dev/null)"
run_add --check-only cargo time
check "manifest: no version → *" "[ \"\$(grep '^time = ' \"\$STUBS/manifest.2\")\" = 'time = { version = \"*\", default-features = true, features = [] }' ]"
run_add --check-only cargo time --version '~0.1'
check "manifest: --version ~0.1 kept as written" "grep -q -F 'time = { version = \"~0.1\",' \"\$STUBS/manifest.3\""
run_add --check-only cargo time --vers 0.1.45
check "manifest: --vers bare version → =X" "grep -q -F 'time = { version = \"=0.1.45\",' \"\$STUBS/manifest.4\""
run_add --check-only cargo 'time@>=0.1,<0.2'
check "manifest: a range without blanks kept as written" "grep -q -F 'time = { version = \">=0.1,<0.2\",' \"\$STUBS/manifest.5\""
run_add --check-only cargo time@1.2.3-beta.1
check "manifest: full version with pre-release → =X" "grep -q -F 'time = { version = \"=1.2.3-beta.1\",' \"\$STUBS/manifest.6\""
run_add --check-only cargo 'time@0.*'
check "manifest: a text with * is a requirement" "grep -q -F 'time = { version = \"0.*\",' \"\$STUBS/manifest.7\""
reset_all
stub_osv 0 "$SB/spec.both"
run_add cargo time -F 'serde, std'
check "a word with a blank: exit 0" 0 "$ADD_RC"
check "a word with a blank reaches the install as one word" "install
time@0.1.45
-F
serde, std
--locked" "$(cat "$STUBS/cargo.argv.2" 2>/dev/null)"

echo "# 3. the published version comes from the fresh Cargo.lock, never from the user's text"
reset_all
stub_osv 0 "$SB/spec.both"
run_add --check-only cargo 'time@~0.1'
check "published version: exit 0" 0 "$ADD_RC"
check "published version: URL uses 0.1.45 from the lock" "grep -q -x -F 'https://static.crates.io/crates/time/time-0.1.45.crate' \"\$STUBS/curl.argv.1\""
check "published version: note names the typed requirement" "has_line \"\$ADD_OUT\" 'checked time ~0.1 = 0.1.45; installing exactly that'"
reset_all
stub_osv 0 "$SB/spec.both"
run_add cargo time --locked --version '~0.1' -q
check "--version pair: exit 0" 0 "$ADD_RC"
check "--version pair: rewritten to the resolved version" "install
time@0.1.45
--locked
-q" "$(cat "$STUBS/cargo.argv.2" 2>/dev/null)"
check "--version pair: note" "has_line \"\$ADD_OUT\" 'checked time ~0.1 = 0.1.45; installing exactly that'"
reset_all
stub_osv 0 "$SB/spec.both"
run_add cargo time@=0.1.45
check "time@=X: installed as time@X" "install
time@0.1.45
--locked" "$(cat "$STUBS/cargo.argv.2" 2>/dev/null)"
reset_all
export CS_CARGO=build
stub_osv 0 "$SB/spec.both"
run_add --check-only cargo time
T="$(sed -n 's#^\(.*/hiveguard-add\.[^/]*\)/.*#\1#p' "$STUBS/cargo.argv.1" | head -n 1)"
check "build metadata: + is %2B in the URL, kept in the file name" "-q
-fsSL
--proto
=https
-o
$T/cargo/1/download/time-0.1.45+b1.crate
https://static.crates.io/crates/time/time-0.1.45%2Bb1.crate" "$(cat "$STUBS/curl.argv.1" 2>/dev/null)"
reset_all
stub_osv 0 "$SB/spec.both"
CS_CARGO=two; export CS_CARGO
{ printf '%s\n' "1 hiveguard-resolve 0.0.0" "1 time 0.1.45" "1 time 0.3.36"; spec_time_pub 2; } > "$SB/spec.two"
stub_osv 0 "$SB/spec.two"
run_add --check-only cargo time
check "two versions in the lock: the root's entry decides (0.1.45)" "grep -q -x -F 'https://static.crates.io/crates/time/time-0.1.45.crate' \"\$STUBS/curl.argv.1\""
check "two versions in the lock: exit 0" 0 "$ADD_RC"

echo "# 4. state row 2: archive listed, no Cargo.lock in it → the fresh tree only, checked"
reset_all
CS_LIST=nolock; export CS_LIST
spec_time_fresh 1 > "$SB/spec.fresh"
stub_osv 0 "$SB/spec.fresh"
run_add cargo time
check "no member: exit 0" 0 "$ADD_RC"
check "no member: one lockfile to the scanner" "1" "$(osv_locks | wc -l | tr -d ' ')"
check "no member: extraction not run" "[ \"\$(stub_calls tar)\" = 1 ]"
check "no member: count line" "has_line \"\$ADD_OUT\" 'tree checked: 6 packages freshly resolved + 0 from published lockfiles (cargo)'"
check "no member: installed" "grep -q -x install \"\$STUBS/cargo.argv.2\""

echo "# 5. published lockfile that holds only the crate itself → still handed over (floor 1)"
reset_all
CS_X=rootonly; export CS_X
{ spec_time_fresh 1; printf '%s\n' "2 time 0.1.45"; } > "$SB/spec.rootonly"
stub_osv 0 "$SB/spec.rootonly"
run_add --check-only cargo time
check "root only: exit 0" 0 "$ADD_RC"
check "root only: two lockfiles to the scanner" "2" "$(osv_locks | wc -l | tr -d ' ')"
check "root only: count line" "has_line \"\$ADD_OUT\" 'tree checked: 6 packages freshly resolved + 1 from published lockfiles (cargo)'"
reset_all
CS_X=rootonly; export CS_X
stub_osv 0 "$SB/spec.fresh"
run_add cargo time
reason_is "root only, crate not listed in it" "the scanner read fewer packages than were resolved (0 of 1)"

echo "# 6. state row 3: everything else is not checked, scanner not called"
P="the lockfile 'time' was published with could not be read"
state_case() {  # label var value expected-tail
  reset_all
  export "$2=$3"
  stub_osv 0 "$SB/spec.both"
  run_add cargo time
  reason_is "$1" "$P: $4"
  no_install "$1"
  check "$1: scanner not called" "[ ! -e \"\$STUBS/osv-scanner.argv\" ]"
}
state_case "curl fails" CS_CURL fail "curl: (22) The requested URL returned error: 404"
state_case "curl writes an empty file" CS_CURL empty "the download was empty"
state_case "curl writes no file" CS_CURL noout "the download was empty"
state_case "tar listing fails" CS_LIST fail "tar: Error opening archive: Unrecognized archive format"
state_case "tar listing empty" CS_LIST empty "the archive listing was empty"
state_case "listing without the crate's Cargo.toml" CS_LIST notoml "the archive does not hold time-0.1.45/Cargo.toml"
state_case "extraction fails" CS_X fail "tar: time-0.1.45/Cargo.lock: Not found in archive"
state_case "extraction empty" CS_X empty "the extracted lockfile was empty"
U="the archive holds its lockfile in a form the check does not trust"
state_case "member in upper case" CS_LIST upper "$U (listed as 'time-0.1.45/CARGO.LOCK')"
state_case "member with a doubled slash" CS_LIST dslash "$U (listed as 'time-0.1.45//Cargo.lock')"
state_case "member with a leading ./" CS_LIST dotslash "$U (listed as './time-0.1.45/Cargo.lock')"
state_case "member with /./" CS_LIST dotmid "$U (listed as 'time-0.1.45/./Cargo.lock')"
state_case "member listed twice" CS_LIST twice "$U (listed 2 times)"
state_case "member and a case variant" CS_LIST bothcase "$U (listed 2 times)"
state_case "archive checksum differs from the lock" CS_CURL other "the downloaded archive is not the one cargo would install"
state_case "lock has no checksum for the crate" CS_CARGO nosum "the downloaded archive is not the one cargo would install"
state_case "published lock holds a path package" CS_X pubpath "it holds a package that does not come from crates.io (evil)"
state_case "published lock holds a git package" CS_X pubgit "it holds a package that does not come from crates.io (evil)"
state_case "published lock with [[ package ]]" CS_X badhdr "it could not be parsed"
reset_all
export HIVEGUARD_ADD_TIMEOUT=10 CS_X=sleep
stub_osv 0 "$SB/spec.both"
run_add cargo time
reason_is "extraction time limit" "$P: reading the lockfile from the archive took longer than 10s"
reset_all
export HIVEGUARD_ADD_TIMEOUT=10 CS_CURL=sleep
stub_osv 0 "$SB/spec.both"
run_add cargo time
reason_is "curl time limit" "$P: the download took longer than 10s"
check "curl time limit: stub process gone" "! kill -0 \"\$(cat \"\$STUBS/curl.pid\" 2>/dev/null || echo 999999)\" 2>/dev/null"
reset_all
export HIVEGUARD_ADD_TIMEOUT=10 CS_LIST=sleep
stub_osv 0 "$SB/spec.both"
run_add cargo time
reason_is "tar listing time limit" "$P: listing the archive took longer than 10s"
reset_all
# A published lockfile that does not list the crate at its version is not this crate's.
stub_script tar <<'EOF'
case "$1" in
  -tzf) c="$(basename "$2" .crate)"; printf '%s\n' "$c/Cargo.toml" "$c/Cargo.lock" ;;
  -xzOf) cat "$CS_FIX/cargo-itoa-published.lock.toml" ;;
esac
exit 0
EOF
stub_osv 0 "$SB/spec.both"
run_add cargo time
reason_is "published lockfile of another crate" "$P: it does not list time 0.1.45"
reset_all
stub_script tar <<'EOF'
case "$1" in
  -tzf) c="$(basename "$2" .crate)"; printf '%s\n' "$c/Cargo.toml" "$c/Cargo.lock" ;;
  -xzOf) printf '\001\002\377binary noise\n' ;;
esac
exit 0
EOF
stub_osv 0 "$SB/spec.both"
run_add cargo time
reason_either "published lockfile is noise" "$P: it does not list time 0.1.45" "$P: it could not be parsed"

echo "# 7. both trees are scanned; the worse outcome wins"
reset_all
{ spec_time_fresh 1; printf '%s\n' "2 time 0.1.45" "2 libc 0.2.150 GHSA-crit-only-published 9.8" \
    "2 wasi 0.10.0+wasi-snapshot-preview1" "2 winapi 0.3.9" "2 winapi-i686-pc-windows-gnu 0.4.0" \
    "2 winapi-x86_64-pc-windows-gnu 0.4.0"; } > "$SB/spec.pubcrit"
stub_osv 1 "$SB/spec.pubcrit"
run_add cargo time
check "finding only in the published tree: exit 1" 1 "$ADD_RC"
check "finding only in the published tree: row" "has_text \"\$ADD_OUT\" 'libc@0.2.150'"
no_install "published finding"

echo "# 8. the minimum count from the fixture (6) and the skipped root"
reset_all
{ printf '%s\n' "1 hiveguard-resolve 0.0.0" "1 libc 0.2.191" "1 time 0.1.45" "1 wasi 0.10.0+wasi-snapshot-preview1" \
    "1 winapi 0.3.9" "1 winapi-i686-pc-windows-gnu 0.4.0"; spec_time_pub 2; } > "$SB/spec.short"
stub_osv 0 "$SB/spec.short"
run_add cargo time
reason_is "fresh tree listed short (root not counted)" "the scanner read fewer packages than were resolved (5 of 6)"
reset_all
{ spec_time_fresh 1; printf '%s\n' "2 time 0.1.45" "2 libc 0.2.150" "2 wasi 0.10.0+wasi-snapshot-preview1" "2 winapi 0.3.9"; } > "$SB/spec.pshort"
stub_osv 0 "$SB/spec.pshort"
run_add cargo time
reason_is "published tree listed short" "the scanner read fewer packages than were resolved (4 of 6)"
reset_all
# Every registry package of the published tree listed, but not the crate itself:
# the floor counts source-less blocks too (the scanner lists them).
{ spec_time_fresh 1; printf '%s\n' "2 libc 0.2.150" "2 wasi 0.10.0+wasi-snapshot-preview1" "2 winapi 0.3.9" \
    "2 winapi-i686-pc-windows-gnu 0.4.0" "2 winapi-x86_64-pc-windows-gnu 0.4.0"; } > "$SB/spec.pnoself"
stub_osv 0 "$SB/spec.pnoself"
run_add cargo time
reason_is "published tree listed without the crate itself" "the scanner read fewer packages than were resolved (5 of 6)"
reset_all
{ printf '%s\n' "1 hiveguard-resolve 0.0.0" "1 libc 0.2.191" "1 wasi 0.10.0+wasi-snapshot-preview1" \
    "1 winapi 0.3.9" "1 winapi-i686-pc-windows-gnu 0.4.0" "1 winapi-x86_64-pc-windows-gnu 0.4.0" "1 extra 1.0.0"
  printf '%s\n' "2 extra 1.0.0" "2 libc 0.2.150" "2 wasi 0.10.0+wasi-snapshot-preview1" "2 winapi 0.3.9" \
    "2 winapi-i686-pc-windows-gnu 0.4.0" "2 winapi-x86_64-pc-windows-gnu 0.4.0"; } > "$SB/spec.noname"
stub_osv 0 "$SB/spec.noname"
run_add cargo time
reason_is "named crate not listed" "the scanner did not see 'time' in the resolved tree"

echo "# 9. two crates → two folders, four lockfiles"
reset_all
{ spec_time_fresh 1; spec_time_pub 2; spec_itoa_fresh 3; spec_itoa_pub 4; } > "$SB/spec.four"
stub_osv 0 "$SB/spec.four"
run_add cargo time itoa
check "two crates: exit 0" 0 "$ADD_RC"
check "two crates: label" "has_line \"\$ADD_OUT\" 'hiveguard add: checking time, itoa (cargo) before installing'"
T="$(sed -n 's#^\(.*/hiveguard-add\.[^/]*\)/.*#\1#p' "$STUBS/cargo.argv.1" | head -n 1)"
check "two crates: second resolution in folder 2" "[ \"\$(sed -n 3p \"\$STUBS/cargo.argv.2\")\" = \"\$T/cargo/2/Cargo.toml\" ]"
check "two crates: four locks" "$T/cargo/1/Cargo.lock
$T/cargo/1/published/Cargo.lock
$T/cargo/2/Cargo.lock
$T/cargo/2/published/Cargo.lock" "$(osv_locks)"
check "two crates: count line" "has_line \"\$ADD_OUT\" 'tree checked: 7 packages freshly resolved + 8 from published lockfiles (cargo)'"
check "two crates: install argv" "install
time@0.1.45
itoa@1.0.11
--locked" "$(cat "$STUBS/cargo.argv.3" 2>/dev/null)"

echo "# 10. flags carried into the install, unread by the resolution"
reset_all
stub_osv 0 "$SB/spec.both"
run_add cargo time --locked --bin tm --bins --profile release --debug -j 4 --root /opt/x -q -v
check "flags: exit 0" 0 "$ADD_RC"
check "flags: install argv" "install
time@0.1.45
--locked
--bin
tm
--bins
--profile
release
--debug
-j
4
--root
/opt/x
-q
-v" "$(cat "$STUBS/cargo.argv.2" 2>/dev/null)"
check "flags: resolution argv unchanged" "3" "$(wc -l < "$STUBS/cargo.argv.1" | tr -d ' ')"

echo "# 11. refused before anything runs"
refused() {  # label expected-reason args…
  local label="$1" why="$2"; shift 2
  reset_all
  stub_osv 0 "$SB/spec.both"
  run_add cargo "$@"
  reason_is "$label" "$why"
  assert_not_run cargo
  assert_not_run curl
}
refused "unknown flag" "'--foo' is not understood by the check (cargo)" time --foo
refused "--force (not on the list)" "'--force' is not understood by the check (cargo)" time --force
refused "--all-features" "'--all-features' is not covered; name the features with --features" time --all-features
refused "--git" "'--git' installs are not covered (the crate does not come from crates.io)" --git https://example.com/r.git time
refused "--git=URL" "'--git' installs are not covered (the crate does not come from crates.io)" time --git=https://example.com/r.git
refused "--path" "'--path' installs are not covered (the crate does not come from crates.io)" --path ./x
refused "--registry" "'--registry' installs are not covered (the crate does not come from crates.io)" time --registry corp
refused "--index" "'--index' installs are not covered (the crate does not come from crates.io)" time --index sparse+https://x/
refused "--version with two crates" "'--version' with more than one crate is not covered (cargo)" time itoa --version 1.0.0
refused "--version with crate@version" "'--version' together with 'time@0.1.45' is not understood by the check (cargo)" time@0.1.45 --version 0.1.45
refused "--version twice" "'--version' is not understood by the check (cargo)" time --version 1.0.0 --version 1.0.1
refused "--version without a value" "'--version' is not understood by the check (cargo)" time --version
refused "--bin without a value" "'--bin' is not understood by the check (cargo)" time --bin
refused "--bin followed by a flag" "'--bin' is not understood by the check (cargo)" time --bin --locked
refused "crate name with a quote" "'ti\"me' is not understood by the check (cargo)" 'ti"me'
refused "crate name with a quote (single)" "'ti'me' is not understood by the check (cargo)" "ti'me"
refused "version requirement with a quote" "'time@1\"' is not understood by the check (cargo)" 'time@1"'
refused "empty version after @" "'time@' is not understood by the check (cargo)" 'time@'
refused "partial bare version (cargo install refuses it, the manifest would read it as ^)" "'time@0.1' is not understood by the check (cargo)" time@0.1
refused "partial bare --version" "'0.1' is not understood by the check (cargo)" time --version 0.1
refused "feature with a quote" "'a\"b' is not understood by the check (cargo)" time --features 'a"b'
refused "feature list that is only separators" "', ' is not understood by the check (cargo)" time -F ', '
refused "--example" "'--example' builds with the crate's development dependencies, which the check does not resolve; not covered" time --example ex
refused "--examples" "'--examples' builds with the crate's development dependencies, which the check does not resolve; not covered" time --examples
refused "requirement with a blank inside" "'time@>=0.1, <0.2' is not understood by the check (cargo)" 'time@>=0.1, <0.2'
refused "--version with a leading blank" "' 0.1.45' is not understood by the check (cargo)" time --version ' 0.1.45'
refused "--version with a trailing blank" "'0.1.45 ' is not understood by the check (cargo)" time --version '0.1.45 '
refused "a word that is not a version" "'time@latest' is not understood by the check (cargo)" time@latest
refused "--features=x form" "'--features=a' is not understood by the check (cargo)" time --features=a

echo "# 12. hostile arguments (rule 5)"
reset_all
: > "$WORK/a b"; : > "$WORK/abc"
snapshot_tree "$WORK" "$SB/work.hostile"
stub_osv 0 "$SB/spec.both"
run_add cargo 'a *'
reason_is "blank and *" "'a *' is not understood by the check (cargo)"
assert_not_run cargo
assert_tree_unchanged "$WORK" "$SB/work.hostile"
refused "empty argument" "'' is not understood by the check (cargo)" time ''
refused "--" "'--' is not understood by the check (cargo)" time -- itoa
refused "newline in an argument" "an argument with a control character is not understood by the check (cargo)" "$(printf 'ti\nme')"
refused "tab in a feature" "an argument with a control character is not understood by the check (cargo)" time -F "$(printf 'a\tb')"
check "newline: no line broken in the output" "! has_line \"\$ADD_OUT\" 'me'"

echo "# 13. no crate → usage"
reset_all
run_add cargo --locked
check "no crate: exit 2" 2 "$ADD_RC"
check "no crate: message" "has_line \"\$ADD_ERR\" 'no crate given'"
assert_not_run cargo

echo "# 14. cargo fails, exits 0 without a lockfile, writes noise, exits 3, time limit"
reset_all
export CS_CARGO=fail
stub_osv 0 "$SB/spec.both"
run_add cargo nope
reason_is "cargo exits 101" "cargo could not resolve the tree (exit 101): error: no matching package named \`nope\` found"
assert_not_run curl
no_install "cargo exits 101"
reset_all
export CS_CARGO=nothing
stub_osv 0 "$SB/spec.both"
run_add cargo time
reason_is "cargo exits 0, writes nothing" "cargo could not resolve the tree (exit 0): it wrote no Cargo.lock"
check "cargo writes nothing: never a clean line" "! has_text \"\$ADD_OUT\" 'checked and clean'"
reset_all
export CS_CARGO=noise
stub_osv 0 "$SB/spec.both"
run_add cargo time
reason_either "cargo writes noise" "cargo could not resolve the tree (exit 0): 'time' is not in the Cargo.lock it wrote" "cargo could not resolve the tree (exit 0): the Cargo.lock it wrote could not be read"
reset_all
export CS_CARGO=other
stub_osv 0 "$SB/spec.both"
run_add cargo time
reason_is "lock without the crate" "cargo could not resolve the tree (exit 0): 'time' is not in the Cargo.lock it wrote"
reset_all
export CS_CARGO=othersrc
stub_osv 0 "$SB/spec.both"
run_add cargo time
reason_is "tree from another source" "'libc' in the resolved tree does not come from crates.io (registry+https://mirror.example/index); not covered"
assert_not_run curl
resolved_case() {  # label mode expected-reason
  reset_all
  export CS_CARGO="$2"
  stub_osv 0 "$SB/spec.both"
  run_add cargo time
  reason_is "$1" "$3"
  assert_not_run curl
}
resolved_case "path package in the resolved tree" pathdep "'local-dep' in the resolved tree does not come from crates.io (a local path); not covered"
resolved_case "git package in the resolved tree" gitdep "'git-dep' in the resolved tree does not come from crates.io (git+https://example.com/x#abc); not covered"
resolved_case "fresh lock with [[ package ]]" badhdr "cargo could not resolve the tree (exit 0): the Cargo.lock it wrote could not be parsed"
resolved_case "fresh lock with an unknown table" unkhdr "cargo could not resolve the tree (exit 0): the Cargo.lock it wrote could not be parsed"
for v in corp ''; do
  reset_all
  export CARGO_REGISTRY_DEFAULT="$v"
  stub_osv 0 "$SB/spec.both"
  run_add cargo time
  unset CARGO_REGISTRY_DEFAULT
  reason_is "CARGO_REGISTRY_DEFAULT='$v'" "CARGO_REGISTRY_DEFAULT is set; the install would use another registry than the check; not covered"
  check "CARGO_REGISTRY_DEFAULT='$v': hint" "has_line \"\$ADD_OUT\" '  unset CARGO_REGISTRY_DEFAULT, then repeat'"
  assert_not_run cargo
done

# Cargo configuration that the install reads and that moves it off crates.io
# (final fix wave B8): the home files, CARGO_HOME, and .cargo folders from the
# current folder upward. Stopped before any cargo call.
CONF_STOP="sets another default registry (or replaces crates.io); the check would look at crates.io while the install uses the other; not covered"
CONF_UNREAD="could not be read, and cargo reads its registry settings from it; not covered"
CW="$SB/cw"; mkdir -p "$CW/a/b"
conf_case() {  # label file content expect(stop|unread|pass) [folder]
  reset_all
  mkdir -p "$(dirname "$2")"; printf '%s\n' "$3" > "$2"
  stub_osv 0 "$SB/spec.both"
  cd "${5:-$WORK}" || exit 1
  run_add cargo time
  cd "$WORK" || exit 1
  case "$4" in
    stop)   reason_is "$1" "$2 $CONF_STOP"; assert_not_run cargo ;;
    unread) reason_is "$1" "$2 $CONF_UNREAD"; assert_not_run cargo ;;
    pass)   check "$1: exit 0" 0 "$ADD_RC"
            check "$1: installed" "grep -q -x -s install \"\$STUBS\"/cargo.argv.*" ;;
  esac
  rm -f "$2"
}
H="$HOME/.cargo"
conf_case "home config.toml [registry] default" "$H/config.toml" "$(printf '[registry]\ndefault = "corp"')" stop
conf_case "home config.toml dotted registry.default" "$H/config.toml" "$(printf '# a comment\nregistry.default = "corp"\n\n[net]\nretry = 3\n\n[registries.corp]\nindex = "sparse+https://corp.example/"')" stop
conf_case "home legacy config, crates-io replaced" "$H/config" "$(printf '[source.crates-io]\nreplace-with = "mirror"\n\n[source.mirror]\nregistry = "sparse+https://m.example/"')" stop
conf_case "home config, quoted table name" "$H/config.toml" "$(printf '[source."crates-io"]\n  replace-with = "vendored"')" stop
conf_case "home config, inline [source] table" "$H/config.toml" "$(printf '[source]\ncrates-io = { replace-with = "m" }')" stop
export CARGO_HOME="$SB/cargohome"
conf_case "CARGO_HOME config.toml" "$CARGO_HOME/config.toml" "$(printf 'registry = { default = "corp" }')" stop
conf_case "CARGO_HOME set: ~/.cargo is not read" "$H/config.toml" "$(printf '[registry]\ndefault = "corp"')" pass
unset CARGO_HOME
conf_case "parent folder .cargo/config.toml" "$CW/.cargo/config.toml" "$(printf "[source.crates-io]\nreplace-with = 'vendored-sources'")" stop "$CW/a/b"
conf_case "current folder .cargo/config (legacy)" "$CW/a/b/.cargo/config" "$(printf '[registry]\ndefault = "corp"')" stop "$CW/a/b"
conf_case "a .cargo folder below the current one is not read" "$CW/a/b/.cargo/config.toml" "$(printf '[registry]\ndefault = "corp"')" pass "$CW/a"
conf_case "unrelated configuration passes" "$H/config.toml" "$(printf '[build]\njobs = 4\nrustflags = [\n  "-C", "target-cpu=native",\n]\n\n[net]\nretry = 3\ngit-fetch-with-cli = true\n\n[registries.corp]\nindex = "sparse+https://corp.example/"\n\n[registry]\nglobal-credential-providers = ["cargo:token"]\n\n[source.mirror]\nregistry = "sparse+https://m.example/"\n\n[alias]\nb = "build"')" pass
conf_case "registry setting in a form not read" "$H/config.toml" "$(printf '[registry]\ndefault = [\n"corp"]')" stop
conf_case "a broken registry header" "$H/config.toml" "$(printf '[registry\ndefault = "corp"')" unread
conf_case "multi-line inline table naming the source" "$CW/.cargo/config.toml" "$(printf 'source = {\n  crates-io = { replace-with = "m" } }')" unread "$CW/a/b"
reset_all
mkdir -p "$H"; printf '[build]\njobs = 1\n' > "$H/config.toml"; chmod 000 "$H/config.toml"
stub_osv 0 "$SB/spec.both"
run_add cargo time
chmod 600 "$H/config.toml"; rm -f "$H/config.toml"
reason_is "unreadable home config" "$H/config.toml $CONF_UNREAD"
assert_not_run cargo

reset_all
export CS_CARGO=exit3
stub_osv 0 "$SB/spec.both"
run_add cargo time
reason_is "cargo exits 3" "cargo could not resolve the tree (exit 3): error: something went wrong"
reset_all
export HIVEGUARD_ADD_TIMEOUT=1 CS_CARGO=sleep
stub_osv 0 "$SB/spec.both"
run_add cargo time
reason_is "cargo time limit" "resolving took longer than 1s"
check "cargo time limit: stub process gone" "! kill -0 \"\$(cat \"\$STUBS/cargo.pid\" 2>/dev/null || echo 999999)\" 2>/dev/null"

echo "# 14b. strict lock grammar (round 2): arrays, sources, headers, CRLF"
PUBF="$CS_FIX/cargo-time-published.lock.toml"
FRESHF="$SB/fresh-base.lock"
sed "s/^checksum = \".*\"/checksum = \"$CS_SUM\"/" "$CS_FIX/cargo-time.lock.toml" > "$FRESHF"
GITBLK='\n[[package]]\nname = "evil"\nversion = "1.0.0"\nsource = "git+https://example.com/e#1"\n'
# lock_variants <base> <prefix> — writes the variant files <prefix>.<name>.
lock_variants() {
  sed 's/^]$/] # c/' "$1" > "$2.cmt"; printf "$GITBLK" >> "$2.cmt"
  sed 's/^]$/] /' "$1" > "$2.blank"
  sed "s/^]\$/]$(printf '\r')/" "$1" > "$2.cr"
  { cat "$1"; printf '\n[[package]]\nname = "zz"\nversion = "1.0.0"\ndependencies = [\n "libc",\n'; } > "$2.eof"
  sed 's/^ "libc",$/ libc,/' "$1" > "$2.unq"
  sed 's/^dependencies = \[$/dependencies = [ /' "$1" > "$2.open"
  sed 's/^\[\[package\]\]$/  [[package]]/' "$1" > "$2.lead"
  sed "s/\$/$(printf '\r')/" "$1" > "$2.crlf"
  sed 's#^source = "registry+https://github.com/rust-lang/crates.io-index"$#source = "registry+https://github.com/rust-lang/crates.io-index-evil"#' "$1" > "$2.evil"
  sed 's#^source = "registry+https://github.com/rust-lang/crates.io-index"$#source = "git+registry+https://github.com/rust-lang/crates.io-index"#' "$1" > "$2.contains"
  sed 's#^source = "registry+https://github.com/rust-lang/crates.io-index"$#source = "sparse+https://index.crates.io/"#' "$1" > "$2.sparse"
  { cat "$1"; printf '\n[metadata]\n"checksum libc 0.2.150 (registry+x)" = "abc"\n'; } > "$2.meta"
  { cat "$1"; printf '\n[[patch.unused]]\nname = "unused-x"\nversion = "9.9.9"\n'; } > "$2.patch"
}
lock_variants "$PUBF" "$SB/pub"
lock_variants "$FRESHF" "$SB/fr"
pub_file_case() {  # label variant expected-tail
  reset_all
  export CS_X=file CS_XFILE="$SB/pub.$2"
  stub_osv 0 "$SB/spec.both"
  run_add cargo time
  reason_is "published $1" "$P: $3"
  check "published $1: scanner not called" "[ ! -e \"\$STUBS/osv-scanner.argv\" ]"
}
fresh_file_case() {  # label variant expected-reason
  reset_all
  export CS_CARGO=file CS_CFILE="$SB/fr.$2"
  stub_osv 0 "$SB/spec.both"
  run_add cargo time
  reason_is "fresh $1" "$3"
  assert_not_run curl
}
NP="it could not be parsed"
FNP="cargo could not resolve the tree (exit 0): the Cargo.lock it wrote could not be parsed"
for v in cmt blank cr eof unq open lead crlf; do
  pub_file_case "lock variant $v" "$v" "$NP"
  fresh_file_case "lock variant $v" "$v" "$FNP"
done
for v in evil contains sparse; do
  pub_file_case "source variant $v" "$v" "it holds a package that does not come from crates.io (libc)"
done
fresh_file_case "source variant evil" evil "'libc' in the resolved tree does not come from crates.io (registry+https://github.com/rust-lang/crates.io-index-evil); not covered"
fresh_file_case "source variant contains" contains "'libc' in the resolved tree does not come from crates.io (git+registry+https://github.com/rust-lang/crates.io-index); not covered"
fresh_file_case "source variant sparse" sparse "'libc' in the resolved tree does not come from crates.io (sparse+https://index.crates.io/); not covered"
for v in meta patch; do
  reset_all
  export CS_X=file CS_XFILE="$SB/pub.$v"
  stub_osv 0 "$SB/spec.both"
  run_add --check-only cargo time
  check "published lock with $v table: exit 0" 0 "$ADD_RC"
  check "published lock with $v table: two lockfiles to the scanner" "2" "$(osv_locks | wc -l | tr -d ' ')"
  reset_all
  export CS_CARGO=file CS_CFILE="$SB/fr.$v"
  stub_osv 0 "$SB/spec.both"
  run_add --check-only cargo time
  check "fresh lock with $v table: exit 0" 0 "$ADD_RC"
done
# The crate's own name and version twice (the second with a git source).
{ cat "$PUBF"; printf '\n[[package]]\nname = "time"\nversion = "0.1.45"\nsource = "git+https://example.com/t#1"\n'; } > "$SB/pub.self2"
pub_file_case "crate listed twice" self2 "$NP"
# A file name with a non-ASCII byte in the crate's top folder (U+212A KELVIN
# SIGN folds to k on a case-insensitive volume); deeper down it is harmless.
state_case "non-ASCII name in the top folder" CS_LIST nonascii "the archive holds a file name the check does not trust"
reset_all
export CS_LIST=deepascii
stub_osv 0 "$SB/spec.both"
run_add --check-only cargo time
check "non-ASCII name below src/: exit 0" 0 "$ADD_RC"
# --version before the crate word.
reset_all
stub_osv 0 "$SB/spec.both"
run_add cargo --version 0.1.45 time
check "--version before the crate: exit 0" 0 "$ADD_RC"
check "--version before the crate: pinned" "install
time@0.1.45
--locked" "$(cat "$STUBS/cargo.argv.2" 2>/dev/null)"

echo "# 15. cargo missing"
# safe-add puts /opt/homebrew/bin and /usr/local/bin on PATH itself: where a
# real cargo lies there the case cannot be made without running it.
real=""
for d in /opt/homebrew/bin /usr/local/bin /usr/bin /bin /usr/sbin /sbin; do [ -x "$d/cargo" ] && real="$d/cargo"; done
if [ -n "$real" ]; then
  echo "skip cargo missing: a real cargo is at $real (on safe-add's own PATH) — reported, not run"
else
  reset_all
  stub_reset cargo
  # The shared guard as well: it also looks at HIVEGUARD_TOOL_PATH and the
  # test PATH, and fails the case loudly rather than run a real cargo.
  if no_real cargo; then
    stub_osv 0 "$SB/spec.both"
    run_add cargo time
    reason_is "cargo missing" "cargo is not installed"
    assert_not_run curl
  fi
fi

echo "# 16. allow-unchecked has a command"
reset_all
run_add --allow-unchecked cargo time --all-features
check "allow-unchecked: exit 0" 0 "$ADD_RC"
check "allow-unchecked: installed as typed" "install
time
--all-features" "$(cat "$STUBS/cargo.argv.1" 2>/dev/null)"

echo "# 18. --locked follows the published lockfile"
LK1='installing with --locked: exactly the dependency versions published with time 0.1.45, which were checked'
LK2='installing with --locked: exactly the dependency versions published with itoa 1.0.11, which were checked'
RR='cargo resolves dependencies again at install; a release published since the check, or an older version cargo prefers for this crate, would not have been checked'
RRI='itoa published no lockfile, so the install runs without --locked: cargo resolves dependencies again at install; a release published since the check, or an older version cargo prefers for these crates, would not have been checked'
spec_time_fresh 1 > "$SB/spec.fresh18"
nlocked() { grep -c -x -e '--locked' "$1" 2>/dev/null || true; }
# State 1, one crate.
reset_all
stub_osv 0 "$SB/spec.both"
run_add cargo time
check "locked s1: exit 0" 0 "$ADD_RC"
check "locked s1: argv" "install
time@0.1.45
--locked" "$(cat "$STUBS/cargo.argv.2" 2>/dev/null)"
check "locked s1: note" "has_line \"\$ADD_OUT\" \"\$LK1\""
check "locked s1: no re-resolve note" "! has_text \"\$ADD_OUT\" 'resolves dependencies again'"
# State 2, one crate.
reset_all
export CS_LIST=nolock
stub_osv 0 "$SB/spec.fresh18"
run_add cargo time
check "locked s2: exit 0" 0 "$ADD_RC"
check "locked s2: argv without --locked" "install
time@0.1.45" "$(cat "$STUBS/cargo.argv.2" 2>/dev/null)"
check "locked s2: re-resolve note" "has_line \"\$ADD_OUT\" \"\$RR\""
check "locked s2: no locked note" "! has_text \"\$ADD_OUT\" 'installing with --locked'"
check "locked s2: where line for an install without --locked" "has_line \"\$ADD_OUT\" \"\$WHERE_UNLOCKED\""
check "locked s2: not the --locked where line" "! has_text \"\$ADD_OUT\" \"\$WHERE\""
# User-typed --locked, state 1: one flag, in place.
reset_all
stub_osv 0 "$SB/spec.both"
run_add cargo time --locked -q
check "typed --locked s1: exit 0" 0 "$ADD_RC"
check "typed --locked s1: argv, one --locked in place" "install
time@0.1.45
--locked
-q" "$(cat "$STUBS/cargo.argv.2" 2>/dev/null)"
check "typed --locked s1: one --locked" 1 "$(nlocked "$STUBS/cargo.argv.2")"
check "typed --locked s1: note" "has_line \"\$ADD_OUT\" \"\$LK1\""
# User-typed --locked, state 2: argv as typed, note still printed.
reset_all
export CS_LIST=nolock
stub_osv 0 "$SB/spec.fresh18"
run_add cargo --locked time
check "typed --locked s2: exit 0" 0 "$ADD_RC"
check "typed --locked s2: argv as typed (pinned)" "install
--locked
time@0.1.45" "$(cat "$STUBS/cargo.argv.2" 2>/dev/null)"
check "typed --locked s2: re-resolve note" "has_line \"\$ADD_OUT\" \"\$RR\""
check "typed --locked s2: no locked note" "! has_text \"\$ADD_OUT\" 'installing with --locked'"
# Two crates, both with a published lockfile.
reset_all
stub_osv 0 "$SB/spec.four"
run_add cargo time itoa
check "two locked: exit 0" 0 "$ADD_RC"
check "two locked: argv" "install
time@0.1.45
itoa@1.0.11
--locked" "$(cat "$STUBS/cargo.argv.3" 2>/dev/null)"
check "two locked: note for time" "has_line \"\$ADD_OUT\" \"\$LK1\""
check "two locked: note for itoa" "has_line \"\$ADD_OUT\" \"\$LK2\""
check "two locked: no re-resolve note" "! has_text \"\$ADD_OUT\" 'resolves dependencies again'"
# Two crates, itoa without a published lockfile: the whole command is state 2.
reset_all
export CS_LIST=itoanolock
{ spec_time_fresh 1; spec_time_pub 2; spec_itoa_fresh 3; } > "$SB/spec.three"
stub_osv 0 "$SB/spec.three"
run_add cargo time itoa
check "one unlocked: exit 0" 0 "$ADD_RC"
check "one unlocked: three lockfiles to the scanner" 3 "$(osv_locks | wc -l | tr -d ' ')"
check "one unlocked: argv without --locked" "install
time@0.1.45
itoa@1.0.11" "$(cat "$STUBS/cargo.argv.3" 2>/dev/null)"
check "one unlocked: note names itoa" "has_line \"\$ADD_OUT\" \"\$RRI\""
check "one unlocked: no locked note" "! has_text \"\$ADD_OUT\" 'installing with --locked'"
# --allow-unchecked keeps the typed words: no --locked, no pin.
reset_all
export CS_CURL=fail
run_add --allow-unchecked cargo time --locked -q
check "unchecked after a failed published read: exit 0" 0 "$ADD_RC"
check "unchecked: installed as typed" "install
time
--locked
-q" "$(cat "$STUBS/cargo.argv.2" 2>/dev/null)"
reset_all
export CS_CURL=fail
run_add --allow-unchecked cargo time
check "unchecked, nothing typed: no --locked added" "install
time" "$(cat "$STUBS/cargo.argv.2" 2>/dev/null)"

echo "# 17. names and state (static, rules 2 and 3)"
check "resolver file exists" "[ -f \"\$RES\" ]"
if [ -f "$RES" ]; then
  code="$(grep -v -E '^[[:space:]]*#' "$RES")"
  bad_fn="$(printf '%s\n' "$code" | sed -n -E 's/^[[:space:]]*(function[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*\(\).*/\2/p' \
    | grep -v -E '^(hg_plan_cargo|hg_resolve_cargo|_hgr_cargo_[A-Za-z0-9_]*)$')"
  check "only hg_plan_cargo, hg_resolve_cargo and _hgr_cargo_* defined" "" "$bad_fn"
  check "defines both functions" "printf '%s\n' \"\$code\" | grep -q '^hg_plan_cargo()' && printf '%s\n' \"\$code\" | grep -q '^hg_resolve_cargo()'"
  bad_cmd="$(printf '%s\n' "$code" | grep -n -E '(^|[;&|{]|then|do|else)[[:space:]]*(export|declare[[:space:]]+-x|exit|hg_exit|trap|umask|shopt|eval|set[[:space:]]+[-+]|cd|pushd|popd|ulimit|exec)([[:space:]]|$)')"
  check "no export/exit/trap/umask/shopt/eval/set/cd/exec as a command" "" "$bad_cmd"
  bad_asg="$(printf '%s\n' "$code" | sed -E 's/IFS=[^[:space:]]*[[:space:]]+read//g; s/local IFS//g' \
    | grep -n -E '(^|[;&|[:space:](])(local[[:space:]]+)?(PATH|IFS|TMP|MGR|USER_ARGS|HOME|TMPDIR|LANG|LC_[A-Z_]*|_HG_[A-Za-z0-9_]*|_HGP_[A-Za-z0-9_]*|HG_[A-Za-z0-9_]*|GATE_[A-Za-z0-9_]*|PROJ_[A-Za-z0-9_]*)\+?=')"
  check "no assignment to PATH, IFS, TMP, MGR, USER_ARGS, HG_*, GATE_*, PROJ_*" "" "$bad_asg"
  bad_top="$(awk '/^[[:space:]]*#/ || /^[[:space:]]*$/ { next }
                  /^[A-Za-z_][A-Za-z0-9_]*\(\)/ { infn = 1 }
                  !infn && !/^_HGR_CARGO_[A-Z0-9_]*=/ { print NR": "$0 }
                  infn && /^}/ { infn = 0 }' "$RES")"
  check "top level: only functions and _HGR_CARGO_ constants" "" "$bad_top"
  check "no PROJ_ use at all (no project copy for cargo)" "! printf '%s\n' \"\$code\" | grep -q 'PROJ_'"
  joined="$(printf '%s\n' "$code" | awk '/\\$/ { sub(/\\$/, ""); printf "%s", $0; next } { print }')"
  check "every manager, curl and tar call goes through run_bounded" \
    "! printf '%s\n' \"\$joined\" | grep -E '(^|[;&|{]|then|do|else|\\$\\()[[:space:]]*(cargo|curl|tar)[[:space:]]' | grep -v 'run_bounded' | grep -q ."
fi

add_done
