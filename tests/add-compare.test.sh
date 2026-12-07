#!/usr/bin/env bash
# tests/add-compare.test.sh — bin/add-compare.sh: the lockfile readers, the set
# comparison and the hand-over of the extra pairs to the gate (design 16.11 b;
# critical core: the names and versions each reader yields, and the
# comparison). The functions are sourced from the sandbox copy and run on
# small lockfiles written here; no manager, no scanner, no network.
#
# Usage: bash tests/add-compare.test.sh
set -uo pipefail
. "$(dirname "$0")/add-helpers.sh"
add_sandbox
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }

# The helpers run in this shell, as safe-add runs them (hg_need, hg_first_line).
# shellcheck disable=SC1091
. "$SB/bin/add-gate.sh"
# shellcheck disable=SC1091
. "$SB/bin/add-compare.sh"

FX="$SB/fx"; mkdir -p "$FX/out"
O="$FX/out/list"
# rd <file> <lockfile name> — read in this shell; R is "ok" or "no: <why>"
rd() {
  if hg_cmp_read "$1" "$2" "$O"; then R=ok; else R="no: $HG_CMP_WHY"; fi
}
pairs() { tr '\t' '@' < "$O" | tr '\n' ' ' | sed 's/ $//'; }
# the identities of the entries left out, sorted, joined with |
skips() { tr '\n' '|' < "$O.skip" | sed 's/|$//'; }
w() { cat > "$FX/$1"; }

# --- npm --------------------------------------------------------------------
w npm.json <<'EOF'
{"name":"app","version":"1.0.0","lockfileVersion":3,"packages":{
 "":{"name":"app","version":"1.0.0"},
 "node_modules/lodash":{"version":"4.17.21","resolved":"https://registry.npmjs.org/lodash/-/lodash-4.17.21.tgz"},
 "node_modules/a/node_modules/lodash":{"version":"4.17.4","resolved":"https://registry.npmjs.org/lodash/-/lodash-4.17.4.tgz"},
 "node_modules/b/node_modules/lodash":{"version":"4.17.4","resolved":"https://registry.npmjs.org/lodash/-/lodash-4.17.4.tgz"},
 "node_modules/a":{"version":"1.0.0","resolved":"https://registry.npmjs.org/a/-/a-1.0.0.tgz"},
 "node_modules/b":{"version":"2.0.0","resolved":"https://registry.npmjs.org/b/-/b-2.0.0.tgz"},
 "node_modules/@Scope/Pkg":{"version":"1.2.3","resolved":"https://registry.npmjs.org/@Scope/Pkg/-/Pkg-1.2.3.tgz"},
 "node_modules/x":{"name":"real-x","version":"3.0.0","resolved":"https://registry.npmjs.org/real-x/-/real-x-3.0.0.tgz"},
 "node_modules/member":{"resolved":"packages/member","link":true},
 "packages/member":{"name":"member","version":"0.1.0"},
 "node_modules/gitdep":{"version":"1.0.0","resolved":"git+ssh://git@github.com/u/gitdep.git#abc"},
 "node_modules/tarball":{"version":"file:../t.tgz"},
 "node_modules/noresolved":{"version":"5.0.0"}}}
EOF
rd "$FX/npm.json" package-lock.json; check "npm: read" ok "$R"
check "npm: pairs (nested same name at two versions kept once each; alias under its real name; case kept)" \
  "@Scope/Pkg@1.2.3 a@1.0.0 b@2.0.0 lodash@4.17.21 lodash@4.17.4 noresolved@5.0.0 real-x@3.0.0" "$(pairs)"
check "npm: workspace folder, git and file entries left out and counted (link entry not counted twice)" 3 "$HG_CMP_SKIP"
check "npm: count" 7 "$HG_CMP_COUNT"
check "npm: identities of the entries left out (key, resolved, version)" \
  "node_modules/gitdep git+ssh://git@github.com/u/gitdep.git#abc 1.0.0|node_modules/tarball file:../t.tgz|packages/member 0.1.0" "$(skips)"
rd "$FX/npm.json" npm-shrinkwrap.json; check "npm-shrinkwrap.json: same reader" ok "$R"
printf '{"lockfileVersion":1,"dependencies":{"a":{"version":"1.0.0"}}}\n' > "$FX/npm1.json"
rd "$FX/npm1.json" package-lock.json; check "npm: lockfile version 1 is not read" \
  "no: package-lock.json could not be read: jq: error (at $FX/npm1.json:1): it has no packages section (lockfile version 1 is not read)" "$R"
printf 'not json\n' > "$FX/bad.json"
rd "$FX/bad.json" package-lock.json; check "npm: not JSON → not read" "no" "${R%%:*}"

# --- pnpm --------------------------------------------------------------------
w pnpm9.yaml <<'EOF'
lockfileVersion: '9.0'

importers:

  .:
    dependencies:
      left-pad:
        specifier: ^1.3.0
        version: 1.3.0(react@18.2.0)

packages:

  '@types/node@20.1.0':
    resolution: {integrity: sha512-AAAA}

  left-pad@1.3.0:
    resolution: {integrity: sha512-BBBB}

  left-pad@1.2.0:
    resolution: {integrity: sha512-CCCC}

  local@file:../local:
    resolution: {directory: ../local, type: directory}

  gitdep@https://codeload.github.com/u/gitdep/tar.gz/abc:
    resolution: {tarball: https://codeload.github.com/u/gitdep/tar.gz/abc}

snapshots:

  '@types/node@20.1.0': {}

  left-pad@1.3.0(react@18.2.0): {}

  left-pad@1.3.0(react@17.0.0): {}
EOF
rd "$FX/pnpm9.yaml" pnpm-lock.yaml; check "pnpm 9: read" ok "$R"
check "pnpm 9: pairs (snapshots with peer suffixes not counted twice)" \
  "@types/node@20.1.0 left-pad@1.2.0 left-pad@1.3.0" "$(pairs)"
check "pnpm 9: file: and git keys left out and counted" 2 "$HG_CMP_SKIP"
check "pnpm 9: identities are the full keys" \
  "gitdep@https://codeload.github.com/u/gitdep/tar.gz/abc|local@file:../local" "$(skips)"
w pnpm6.yaml <<'EOF'
lockfileVersion: '6.0'

packages:

  /left-pad@1.3.0(react@18.0.0):
    resolution: {integrity: sha512-BBBB}
    dev: false

  /@babel/core@7.0.0:
    resolution: {integrity: sha512-DDDD}
EOF
rd "$FX/pnpm6.yaml" pnpm-lock.yaml; check "pnpm 6: read" ok "$R"
check "pnpm 6: leading / and peer suffix dropped" "@babel/core@7.0.0 left-pad@1.3.0" "$(pairs)"
printf "lockfileVersion: 5.4\n\npackages:\n\n  /left-pad/1.3.0:\n    resolution: {integrity: x}\n" > "$FX/pnpm5.yaml"
rd "$FX/pnpm5.yaml" pnpm-lock.yaml
check "pnpm 5: not read" "no: pnpm-lock.yaml could not be read: pnpm lockfile version 5.4 is not read" "$R"
printf "lockfileVersion: '9.0'\n\nimporters:\n\n  .: {}\n" > "$FX/pnpm-empty.yaml"
rd "$FX/pnpm-empty.yaml" pnpm-lock.yaml
check "pnpm: no packages section → not read" "no: pnpm-lock.yaml could not be read: it has no packages section" "$R"

# --- Yarn 1 ------------------------------------------------------------------
w y1.lock <<'EOF'
# THIS IS AN AUTOGENERATED FILE. DO NOT EDIT THIS FILE DIRECTLY.
# yarn lockfile v1


"@babel/core@^7.0.0", "@babel/core@^7.1.0":
  version "7.1.0"
  resolved "https://registry.yarnpkg.com/@babel/core/-/core-7.1.0.tgz#abc"
  integrity sha512-x

left-pad@^1.3.0:
  version "1.3.0"
  resolved "https://registry.yarnpkg.com/left-pad/-/left-pad-1.3.0.tgz#def"

left-pad@^1.2.0:
  version "1.2.0"
  resolved "https://registry.yarnpkg.com/left-pad/-/left-pad-1.2.0.tgz#ghi"

"x@npm:ms@^2.0.0":
  version "2.0.0"
  resolved "https://registry.yarnpkg.com/ms/-/ms-2.0.0.tgz#jkl"

"gitdep@https://github.com/u/gitdep.git":
  version "1.0.0"
  resolved "https://codeload.github.com/u/gitdep/tar.gz/abc"

"local@file:./local":
  version "0.1.0"
EOF
rd "$FX/y1.lock" yarn.lock; check "yarn 1: read" ok "$R"
check "yarn 1: pairs (an npm: alias under its real name; two versions of one name)" \
  "@babel/core@7.1.0 left-pad@1.2.0 left-pad@1.3.0 ms@2.0.0" "$(pairs)"
check "yarn 1: git and file: entries left out and counted" 2 "$HG_CMP_SKIP"
check "yarn 1: identities (first spec, resolved, version)" \
  "gitdep@https://github.com/u/gitdep.git https://codeload.github.com/u/gitdep/tar.gz/abc 1.0.0|local@file:./local 0.1.0" "$(skips)"

# --- Yarn Berry --------------------------------------------------------------
w yb.lock <<'EOF'
# This file is generated by running "yarn install" inside your project.

__metadata:
  version: 8
  cacheKey: 10c0

"app@workspace:.":
  version: 0.0.0-use.local
  resolution: "app@workspace:."

"member@workspace:packages/member":
  version: 0.0.0-use.local
  resolution: "member@workspace:packages/member"

"@scope/pkg@npm:^1.0.0":
  version: 1.0.1
  resolution: "@scope/pkg@npm:1.0.1"

"x@npm:left-pad@1.3.0":
  version: 1.3.0
  resolution: "left-pad@npm:1.3.0"

"left-pad@npm:^1.3.0":
  version: 1.3.0
  resolution: "left-pad@npm:1.3.0"

"left-pad@npm:1.2.0":
  version: 1.2.0
  resolution: "left-pad@npm:1.2.0"

"resolve@patch:resolve@npm%3A^1.22.0#~builtin<compat/resolve>":
  version: 1.22.8
  resolution: "resolve@patch:resolve@npm%3A1.22.8#~builtin<compat/resolve>::version=1.22.8&hash=c3c19d"

"gitdep@https://github.com/u/gitdep.git":
  version: 1.0.0
  resolution: "gitdep@https://github.com/u/gitdep.git#commit=abc"
EOF
rd "$FX/yb.lock" yarn.lock; check "yarn berry: read" ok "$R"
check "yarn berry: npm: resolutions (alias under its real name, scoped, two versions)" \
  "@scope/pkg@1.0.1 left-pad@1.2.0 left-pad@1.3.0" "$(pairs)"
check "yarn berry: the project itself not counted; member, patch and git counted" 3 "$HG_CMP_SKIP"
check "yarn berry: identities are the resolutions" \
  "gitdep@https://github.com/u/gitdep.git#commit=abc|member@workspace:packages/member|resolve@patch:resolve@npm%3A1.22.8#~builtin<compat/resolve>::version=1.22.8&hash=c3c19d" "$(skips)"
printf 'something else\n' > "$FX/ynone.lock"
rd "$FX/ynone.lock" yarn.lock; check "yarn: neither generation → not read" \
   "no: yarn.lock could not be read: it is neither a Yarn 1 nor a Yarn Berry lockfile" "$R"

# --- bun ---------------------------------------------------------------------
w bun.lock <<'EOF'
{
  "lockfileVersion": 1,
  "workspaces": {
    "": {
      "name": "app",
    },
  },
  "packages": {
    "left-pad": ["left-pad@1.3.0", "", {}, "sha512-x"],

    "a/left-pad": ["left-pad@1.2.0", "", {}, "sha512-y"],

    "x": ["ms@2.0.0", "", {}, "sha512-z"],

    "@scope/pkg": ["@scope/pkg@1.0.1", "", {}, "sha512-w"],

    "member": ["member@workspace:packages/member"],

    "local": ["local@file:local", { "hasInstallScript": true }],

    "gitdep": ["gitdep@github:u/gitdep#abc", {}, "u-gitdep-abc"],
  }
}
EOF
rd "$FX/bun.lock" bun.lock; check "bun: read" ok "$R"
check "bun: pairs (nested key, alias under its real name, scoped)" \
  "@scope/pkg@1.0.1 left-pad@1.2.0 left-pad@1.3.0 ms@2.0.0" "$(pairs)"
check "bun: workspace, file and github entries left out and counted" 3 "$HG_CMP_SKIP"
check "bun: identities are the first array words" \
  "gitdep@github:u/gitdep#abc|local@file:local|member@workspace:packages/member" "$(skips)"
printf '{\n  "packages": {\n    "a": [\n      "a@1.0.0"\n    ],\n  }\n}\n' > "$FX/bun-multi.lock"
rd "$FX/bun-multi.lock" bun.lock; check "bun: an entry over several lines → not read" \
  "no: bun.lock could not be read: an entry of its packages section is not in the expected form" "$R"

# --- uv ----------------------------------------------------------------------
w uv.lock <<'EOF'
version = 1
requires-python = ">=3.9"
resolution-markers = [
    "python_full_version >= '3.10'",
    "python_full_version < '3.10'",
]

[[package]]
name = "app"
version = "0.1.0"
source = { editable = "." }
dependencies = [
    { name = "requests" },
]

[package.metadata]
requires-dist = [{ name = "requests" }]

[[package]]
name = "member"
version = "0.1.0"
source = { editable = "packages/member" }

[[package]]
name = "Zope.Interface"
version = "6.0"
source = { registry = "https://pypi.org/simple" }

[[package]]
name = "typing_extensions"
version = "4.12.2"
source = { registry = "https://pypi.org/simple" }

[[package]]
name = "urllib3"
version = "1.26.20"
source = { registry = "https://pypi.org/simple" }
resolution-markers = [
    "python_full_version < '3.10'",
]

[[package]]
name = "urllib3"
version = "2.2.3"
source = { registry = "https://pypi.org/simple" }
resolution-markers = [
    "python_full_version >= '3.10'",
]

[[package]]
name = "gitdep"
version = "1.0.0"
source = { git = "https://github.com/u/gitdep?rev=abc#abc" }

[[package]]
name = "localreg"
version = "1.0.0"
source = { registry = "packages/wheels" }
EOF
rd "$FX/uv.lock" uv.lock; check "uv: read" ok "$R"
check "uv: pairs (pep503 names; a forked lock keeps both versions)" \
  "typing-extensions@4.12.2 urllib3@1.26.20 urllib3@2.2.3 zope-interface@6.0" "$(pairs)"
check "uv: the project itself not counted; member, git and local registry counted" 3 "$HG_CMP_SKIP"
check "uv: identities (name, source kind, source value)" \
  "gitdep git https://github.com/u/gitdep?rev=abc#abc|localreg registry packages/wheels|member editable packages/member" "$(skips)"
cp "$O" "$FX/uv.a"
sed -e 's/^name = "Zope.Interface"/name = "zope_interface"/' -e 's/^name = "typing_extensions"/name = "Typing-Extensions"/' \
  "$FX/uv.lock" > "$FX/uv2.lock"
rd "$FX/uv2.lock" uv.lock > /dev/null
check "uv: case and separator spellings fold to the same pairs" "$(cat "$FX/uv.a")" "$(cat "$O")"
printf '[[package]]\nname = "x"\nsource = { registry = "https://pypi.org/simple" }\n' > "$FX/uv-nov.lock"
printf 'not a lockfile\n' > "$FX/uv-not.lock"
rd "$FX/uv-not.lock" uv.lock
check "uv: not a lockfile (a line that is not a key) → not read" "no: uv.lock could not be read: a line that is not a key uv writes" "$R"
printf 'revision = 3\n' > "$FX/uv-not.lock"
rd "$FX/uv-not.lock" uv.lock
check "uv: no lockfile version line → not read" "no: uv.lock could not be read: it has no lockfile version line" "$R"
rd "$FX/uv-nov.lock" uv.lock; check "uv: a registry package without a version → not read" \
   "no: uv.lock could not be read: a registry package has no version" "$R"

# --- composer ----------------------------------------------------------------
w composer.json <<'EOF'
{"packages":[
  {"name":"Monolog/Monolog","version":"2.9.1","dist":{"type":"zip","url":"https://api.github.com/x"}},
  {"name":"psr/log","version":"1.1.4","dist":{"type":"zip","url":"https://api.github.com/y"}},
  {"name":"acme/pack","version":"1.0.0","type":"metapackage"},
  {"name":"acme/local","version":"1.0.0","dist":{"type":"path","url":"../local"}},
  {"name":"acme/branch","version":"dev-main","dist":{"type":"zip","url":"https://api.github.com/z"}}],
 "packages-dev":[
  {"name":"phpunit/phpunit","version":"9.6.0","dist":{"type":"zip","url":"https://api.github.com/p"}},
  {"name":"psr/log","version":"1.1.4","dist":{"type":"zip","url":"https://api.github.com/y"}}]}
EOF
rd "$FX/composer.json" composer.lock; check "composer: read" ok "$R"
check "composer: packages and packages-dev, names in lower case, metapackage left out" \
  "monolog/monolog@2.9.1 phpunit/phpunit@9.6.0 psr/log@1.1.4" "$(pairs)"
check "composer: path and dev- entries left out and counted" 2 "$HG_CMP_SKIP"
check "composer: identities (name in lower case, version, archive or source type, reference)" \
  "acme/branch dev-main zip|acme/local 1.0.0 path" "$(skips)"
printf '{"packages":[{"name":"Acme/Git","version":"dev-main","source":{"type":"git","reference":"abc"}}]}\n' > "$FX/cgit.json"
rd "$FX/cgit.json" composer.lock
check "composer: a source-only entry keeps its type and reference" "acme/git dev-main git abc" "$(skips)"

printf '{"not":"a lock"}\n' > "$FX/cnot.json"
rd "$FX/cnot.json" composer.lock
check "composer: no packages list → not read" \
  "no: composer.lock could not be read: jq: error (at $FX/cnot.json:1): it has no packages list" "$R"

# --- refusals ----------------------------------------------------------------
printf '{"packages":{"node_modules/$(touch x)":{"version":"1.0.0"}}}\n' > "$FX/evil.json"
rd "$FX/evil.json" package-lock.json; check "a name with characters outside the safe set → not read" \
   "no: package-lock.json holds an entry this comparison cannot read" "$R"
printf '{"packages":{"node_modules/a":{"version":"1.0.0 ; rm"}}}\n' > "$FX/evil2.json"
rd "$FX/evil2.json" package-lock.json; check "a version with a blank → not read" \
   "no: package-lock.json holds an entry this comparison cannot read" "$R"
printf '{"packages":{"node_modules/a\\nP\\tb":{"version":"1.0.0"}}}\n' > "$FX/evil3.json"
rd "$FX/evil3.json" package-lock.json; check "a name with a line break → not read" \
   "no: package-lock.json holds an entry this comparison cannot read" "$R"
rd "$FX/npm.json" Gemfile.lock; check "a file name no reader covers" "no: Gemfile.lock is not a lockfile this comparison reads" "$R"
rd "$FX/nothere.json" package-lock.json; check "a missing file" "no: there is no package-lock.json" "$R"
mkdir -p "$FX/adir"
rd "$FX/adir" package-lock.json; check "a folder" "no: package-lock.json is not a regular file" "$R"
: > "$FX/empty.json"
rd "$FX/empty.json" package-lock.json; check "an empty file" "no: package-lock.json is empty" "$R"
# An identity is only compared and printed: control characters become ?, and
# it is cut at 200 characters.
jq -n --arg r "git+https://e.example/a.git#$(printf 'x%.0s' $(seq 1 300))" \
  '{lockfileVersion:3,packages:{"":{},"node_modules/a":{version:"1.0.0",resolved:"git+https://e.example/\u001b[31mred\u0007"},"node_modules/b":{version:"1.0.0",resolved:$r}}}' > "$FX/ctl.json"
rd "$FX/ctl.json" package-lock.json; check "control characters in a left-out entry: still read" ok "$R"
check "control characters become ?" "node_modules/a git+https://e.example/?[31mred? 1.0.0" "$(sed -n 1p "$O.skip")"
check "a long identity is cut at 200 characters, with ..." 203 "$(sed -n 2p "$O.skip" | awk '{ print length($0) }')"
check "the cut identity ends with ..." "..." "$(sed -n 2p "$O.skip" | awk '{ print substr($0, length($0) - 2) }')"
if mkfifo "$FX/fifo" 2>/dev/null; then
  rd "$FX/fifo" package-lock.json
  check "a FIFO is not read (would block)" "no: package-lock.json is not a regular file" "$R"
fi

# --- the comparison ----------------------------------------------------------
D="$FX/diff"; mkdir -p "$D"
lst() { printf '%s\n' "$@" | sed 's/@\([^@]*\)$/\t\1/' | LC_ALL=C sort -u > "$D/$L"; }
cmpd() { hg_cmp_diff "$D/c" "$D/i" "$D/e" "$D/m"; }
L=c lst a@1.0.0 b@2.0.0; L=i lst b@2.0.0 a@1.0.0
cmpd; check "equal sets → no extra, no missing" "0 0" "$HG_CMP_NEXTRA $HG_CMP_NMISSING"
L=i lst a@1.0.0 b@2.0.0 c@3.0.0 @s/d@1.0.0
cmpd; check "extra pairs found" "2 0" "$HG_CMP_NEXTRA $HG_CMP_NMISSING"
check "extra pairs listed" "@s/d	1.0.0 c	3.0.0" "$(tr '\n' ' ' < "$D/e" | sed 's/ $//')"
L=i lst a@1.0.0
cmpd; check "missing pairs found" "0 1" "$HG_CMP_NEXTRA $HG_CMP_NMISSING"
check "missing pair listed" "b	2.0.0" "$(cat "$D/m")"
L=c lst lodash@4.17.21; L=i lst lodash@4.17.21 lodash@4.17.4
cmpd; check "the same name at a second version is an extra pair" "1 0" "$HG_CMP_NEXTRA $HG_CMP_NMISSING"
check "the extra version" "lodash	4.17.4" "$(cat "$D/e")"
L=c lst a@1.0.0; L=i lst a@1.0.1
cmpd; check "a changed version: one extra, one missing" "1 1" "$HG_CMP_NEXTRA $HG_CMP_NMISSING"
: > "$D/i"; L=c lst a@1.0.0
cmpd; check "an empty installed list: all missing" "0 1" "$HG_CMP_NEXTRA $HG_CMP_NMISSING"
# Both sides through the reader: Yarn Berry before, an npm: alias after.
printf '__metadata:\n  version: 8\n\n"left-pad@npm:^1.3.0":\n  version: 1.3.0\n  resolution: "left-pad@npm:1.3.0"\n' > "$FX/yc.lock"
printf '__metadata:\n  version: 8\n\n"x@npm:left-pad@1.3.0":\n  version: 1.3.0\n  resolution: "left-pad@npm:1.3.0"\n\n"ms@npm:2.0.0":\n  version: 2.0.0\n  resolution: "ms@npm:2.0.0"\n' > "$FX/yi.lock"
hg_cmp_read "$FX/yc.lock" yarn.lock "$D/c"; hg_cmp_read "$FX/yi.lock" yarn.lock "$D/i"
cmpd; check "berry alias of the same package is not new; ms is" "1 0 ms	2.0.0" "$HG_CMP_NEXTRA $HG_CMP_NMISSING $(cat "$D/e")"
# pnpm 6 before (peer suffix), pnpm 9 after: the same tree.
hg_cmp_read "$FX/pnpm6.yaml" pnpm-lock.yaml "$D/c"
printf "lockfileVersion: '9.0'\n\npackages:\n\n  left-pad@1.3.0:\n    resolution: {integrity: x}\n\n  '@babel/core@7.0.0':\n    resolution: {integrity: y}\n" > "$FX/pnpm9b.yaml"
hg_cmp_read "$FX/pnpm9b.yaml" pnpm-lock.yaml "$D/i"
cmpd; check "pnpm: a peer suffix does not make a version new" "0 0" "$HG_CMP_NEXTRA $HG_CMP_NMISSING"
# Composer: a name in another case is the same package.
printf '{"packages":[{"name":"monolog/monolog","version":"2.9.1","dist":{"type":"zip"}}]}\n' > "$FX/cc.lock"
printf '{"packages":[],"packages-dev":[{"name":"MonoLog/monolog","version":"2.9.1","dist":{"type":"zip"}}]}\n' > "$FX/ci.lock"
hg_cmp_read "$FX/cc.lock" composer.lock "$D/c"; hg_cmp_read "$FX/ci.lock" composer.lock "$D/i"
cmpd; check "composer: case and packages-dev do not make a package new" "0 0" "$HG_CMP_NEXTRA $HG_CMP_NMISSING"
# The left-out entries compare as sets of identities too.
sdiff() { hg_cmp_diff "$D/c.skip" "$D/i.skip" "$D/se" "$D/sm"; }
printf '{"lockfileVersion":3,"packages":{"":{},"node_modules/a":{"version":"1.0.0","resolved":"https://registry.npmjs.org/a/-/a-1.0.0.tgz"},"node_modules/g":{"version":"1.0.0","resolved":"git+https://e.example/g.git#aaa"}}}\n' > "$FX/sc.json"
printf '{"lockfileVersion":3,"packages":{"":{},"node_modules/a":{"version":"1.0.0","resolved":"https://registry.npmjs.org/a/-/a-1.0.0.tgz"},"node_modules/g":{"version":"1.0.0","resolved":"git+https://e.example/g.git#bbb"}}}\n' > "$FX/si.json"
hg_cmp_read "$FX/sc.json" package-lock.json "$D/c"; hg_cmp_read "$FX/sc.json" package-lock.json "$D/i"
sdiff; check "the same left-out entries on both sides: no difference" "0 0" "$HG_CMP_NEXTRA $HG_CMP_NMISSING"
hg_cmp_read "$FX/si.json" package-lock.json "$D/i"
sdiff; check "a swapped git commit (same count): one new, one missing" "1 1" "$HG_CMP_NEXTRA $HG_CMP_NMISSING"
check "the new identity" "node_modules/g git+https://e.example/g.git#bbb 1.0.0" "$(cat "$D/se")"
cmpd; check "the registry pairs of that swap are equal" "0 0" "$HG_CMP_NEXTRA $HG_CMP_NMISSING"
# Per reader: base (no left-out entry), one added, the same one on both sides,
# and a swap (the same count, another identity).
sd() {  # label lockfile-name checked installed expected("sx sm px pm")
  hg_cmp_read "$FX/$3" "$2" "$D/c" && hg_cmp_read "$FX/$4" "$2" "$D/i" || { check "$1: read" ok "no: $HG_CMP_WHY"; return; }
  sdiff; local s="$HG_CMP_NEXTRA $HG_CMP_NMISSING"
  cmpd; check "$1" "$5" "$s $HG_CMP_NEXTRA $HG_CMP_NMISSING"
}
pn() { printf "lockfileVersion: '9.0'\n\npackages:\n\n  left-pad@1.3.0:\n    resolution: {integrity: x}\n%s" "${2:-}" > "$FX/$1"; }
pn p-base; pn p-add "$(printf '\n  x@file:../x:\n    resolution: {directory: ../x, type: directory}\n')"
pn p-swap "$(printf '\n  x@file:../y:\n    resolution: {directory: ../y, type: directory}\n')"
sd "pnpm: a file: entry added → one new, registry equal" pnpm-lock.yaml p-base p-add "1 0 0 0"
sd "pnpm: the same file: entry on both sides" pnpm-lock.yaml p-add p-add "0 0 0 0"
sd "pnpm: a swapped file: entry" pnpm-lock.yaml p-add p-swap "1 1 0 0"
y1() { printf '# yarn lockfile v1\n\n\nleft-pad@^1.3.0:\n  version "1.3.0"\n  resolved "https://registry.yarnpkg.com/left-pad/-/left-pad-1.3.0.tgz#a"\n%s' "${2:-}" > "$FX/$1"; }
y1 y-base; y1 y-add "$(printf '\n"g@https://e.example/g.git":\n  version "1.0.0"\n  resolved "https://codeload.e.example/g/tar.gz/aaa"\n')"
y1 y-swap "$(printf '\n"g@https://e.example/g.git":\n  version "1.0.0"\n  resolved "https://codeload.e.example/g/tar.gz/bbb"\n')"
sd "yarn 1: a git entry added" yarn.lock y-base y-add "1 0 0 0"
sd "yarn 1: the same git entry on both sides" yarn.lock y-add y-add "0 0 0 0"
sd "yarn 1: the git entry at another commit" yarn.lock y-add y-swap "1 1 0 0"
yb() { printf '__metadata:\n  version: 8\n\n"left-pad@npm:^1.3.0":\n  version: 1.3.0\n  resolution: "left-pad@npm:1.3.0"\n%s' "${2:-}" > "$FX/$1"; }
yb b-base; yb b-add "$(printf '\n"g@https://e.example/g.git":\n  version: 1.0.0\n  resolution: "g@https://e.example/g.git#commit=aaa"\n')"
yb b-swap "$(printf '\n"g@https://e.example/g.git":\n  version: 1.0.0\n  resolution: "g@https://e.example/g.git#commit=bbb"\n')"
sd "yarn berry: a git entry added" yarn.lock b-base b-add "1 0 0 0"
sd "yarn berry: the same git entry on both sides" yarn.lock b-add b-add "0 0 0 0"
sd "yarn berry: the git entry at another commit" yarn.lock b-add b-swap "1 1 0 0"
bn() { printf '{\n  "lockfileVersion": 1,\n  "packages": {\n    "left-pad": ["left-pad@1.3.0", "", {}, "sha512-x"],\n%s  }\n}\n' "${2:-}" > "$FX/$1"; }
bn n-base; bn n-add '    "g": ["g@github:u/g#aaa", {}, "u-g-aaa"],
'
bn n-swap '    "g": ["g@github:u/g#bbb", {}, "u-g-bbb"],
'
sd "bun: a github entry added" bun.lock n-base n-add "1 0 0 0"
sd "bun: the same github entry on both sides" bun.lock n-add n-add "0 0 0 0"
sd "bun: the github entry at another commit" bun.lock n-add n-swap "1 1 0 0"
uvl() { printf 'version = 1\n\n[[package]]\nname = "idna"\nversion = "3.10"\nsource = { registry = "https://pypi.org/simple" }\n%s' "${2:-}" > "$FX/$1"; }
uvl u-base; uvl u-add "$(printf '\n[[package]]\nname = "g"\nversion = "1.0.0"\nsource = { url = "https://e.example/g-1.0.0.tar.gz" }\n')"
uvl u-swap "$(printf '\n[[package]]\nname = "g"\nversion = "1.0.0"\nsource = { url = "https://e.example/other/g-1.0.0.tar.gz" }\n')"
sd "uv: an archive URL entry added" uv.lock u-base u-add "1 0 0 0"
sd "uv: the same URL entry on both sides" uv.lock u-add u-add "0 0 0 0"
sd "uv: the URL entry from another address" uv.lock u-add u-swap "1 1 0 0"
cz() { printf '{"packages":[{"name":"psr/log","version":"3.0.2","dist":{"type":"zip"}}%s]}\n' "${2:-}" > "$FX/$1"; }
cz c-base; cz c-add ',{"name":"acme/local","version":"1.0.0","dist":{"type":"path","url":"../a","reference":"r1"}}'
cz c-swap ',{"name":"acme/local","version":"1.0.0","dist":{"type":"path","url":"../a","reference":"r2"}}'
sd "composer: a path entry added" composer.lock c-base c-add "1 0 0 0"
sd "composer: the same path entry on both sides" composer.lock c-add c-add "0 0 0 0"
sd "composer: the path entry at another reference" composer.lock c-add c-swap "1 1 0 0"
nl3() { printf '{"lockfileVersion":3,"packages":{"":{},"node_modules/a":{"version":"1.0.0","resolved":"https://registry.npmjs.org/a/-/a-1.0.0.tgz"}%s}}\n' "${2:-}" > "$FX/$1"; }
nl3 m-base; nl3 m-add ',"node_modules/t":{"version":"1.0.0","resolved":"https://e.example/t-1.0.0.tgz"}'
sd "npm: a tarball URL that is not a registry archive (no /-/name-version.tgz) is an entry, not a pair" \
  package-lock.json m-base m-add "1 0 0 0"
nl3 m-swap ',"node_modules/t":{"version":"1.0.0","resolved":"https://e.example/other/t-1.0.0.tgz"}'
sd "npm: the same tarball URL on both sides" package-lock.json m-add m-add "0 0 0 0"
sd "npm: the tarball from another address" package-lock.json m-add m-swap "1 1 0 0"
nl3 m-reg ',"node_modules/t":{"version":"1.0.0","resolved":"https://r.corp.example/api/npm/t/-/t-1.0.0.tgz"}'
sd "npm: a registry archive on another host is a pair" package-lock.json m-base m-reg "0 0 1 0"
nl3 m-file ',"node_modules/t":{"version":"file:../t.tgz"}'
sd "npm: a file: archive added" package-lock.json m-base m-file "1 0 0 0"

# --- the hand-over of the extra pairs ------------------------------------------
TMP="$FX/tmp"; mkdir -p "$TMP"
printf 'lodash\t4.17.21\nlodash\t4.17.4\n@s/d\t1.0.0\n' > "$D/x"
hg_cmp_tree package-lock.json "$D/x" "$TMP/scan"; rc=$?
check "node: hand-over made" 0 "$rc"
check "node: a name at two versions goes into two files" 2 "${#TREE_LOCKS[@]}"
check "node: counts per file" "2 1" "${TREE_MIN[*]}"
check "node: names" "@s/d lodash" "${TREE_NAMES[*]}"
check "node: fold and skip" "exact hiveguard-compare" "$TREE_FOLD ${TREE_SKIP[*]}"
check "node: an npm lockfile the scanner reads" \
  '["node_modules/@s/d","node_modules/lodash"] 1.0.0 4.17.21' \
  "$(jq -c '[.packages | keys[] | select(. != "")]' "${TREE_LOCKS[0]}") $(jq -r '.packages["node_modules/@s/d"].version' "${TREE_LOCKS[0]}") $(jq -r '.packages["node_modules/lodash"].version' "${TREE_LOCKS[0]}")"
check "node: the second version in the second file" 4.17.4 "$(jq -r '.packages["node_modules/lodash"].version' "${TREE_LOCKS[1]}")"
check "node: no baseline, one entry per file" "2 ||" "${#TREE_BASE[@]} ${TREE_BASE[0]}|${TREE_BASE[1]}|${TREE_BASE_SUM[0]}${TREE_BASE_SUM[1]}"
_hg_gate_validate; check "node: the gate accepts the hand-over" 0 "$?"
printf 'urllib3\t1.26.20\nurllib3\t2.2.3\nzope-interface\t6.0\n' > "$D/x"
hg_cmp_tree uv.lock "$D/x" "$TMP/scan"
check "uv: a requirements list per version" "urllib3==1.26.20 zope-interface==6.0|urllib3==2.2.3" \
  "$(tr '\n' ' ' < "${TREE_LOCKS[0]}" | sed 's/ $//')|$(cat "${TREE_LOCKS[1]}")"
check "uv: file names and fold" "requirements.txt pep503" "$(basename "${TREE_LOCKS[0]}") $TREE_FOLD"
printf 'monolog/monolog\t2.9.1\n' > "$D/x"
hg_cmp_tree composer.lock "$D/x" "$TMP/scan"
check "composer: a composer.lock" '{"packages":[{"name":"monolog/monolog","version":"2.9.1"}],"packages-dev":[]}' \
  "$(jq -c . "${TREE_LOCKS[0]}")"
check "composer: fold" lower "$TREE_FOLD"
check "an unknown lockfile name: no hand-over" 1 "$(hg_cmp_tree Gemfile.lock "$D/x" "$TMP/scan"; echo $?)"

add_done
