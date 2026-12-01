# Wave 0b, probes P7 — Docker follow-ups (N6, G2, C1, N7)

Run 2026-12-01 on macOS with Docker Desktop, image `node:22` (Node 22, Debian, arm64, root,
`$HOME=/root`) for N6. Everything ran inside `docker run --rm` containers that mounted one
scratch folder (`/work`); nothing was installed on the host and nothing was changed in the
repository except this document and two fixture files. `$TMP` below is the design's temp
folder, here `/tmp/hg` inside the container.

## N6 — pnpm in a workspace: what is written outside `$TMP`

### The answer, plainly

**With the design's command line as written, pnpm writes outside `$TMP`: three kinds of
files, all small, none an archive of the checked tree.** With two environment variables
added to the command (`XDG_CACHE_HOME=$TMP/xdg/cache` and `XDG_STATE_HOME=$TMP/xdg/state`)
**nothing is written outside `$TMP` and the copy — "nothing outside"** — measured by a
before/after listing of the whole container filesystem, in the root, with `-w`, and in a
member folder, on pnpm 11.23.0 and 11.29.0. No lifecycle script and no marker ran in any
run of the design line, also when the workspace explicitly allowed the package to build.

Maintainer's condition ("nothing left or written outside the temp folders"): **met only
with the two added variables; not met by the command line of D§5.1 as it stands.** The
design line writes, outside `$TMP` (listing in 4 below):

* `$HOME/.cache/pnpm/…` — pnpm's metadata cache (the registry documents of the packages
  that were looked at: `left-pad.jsonl`, `ms.jsonl`, and `pnpm.jsonl` for pnpm's own
  self-update check) and `lockfile-verified.jsonl`;
* `$HOME/.local/state/pnpm/pnpm-state.json`.

These are the "pnpm's metadata cache" the design's table already lists under "Outside
`$TMP`" for the non-workspace case; the state file is new to the table. The package
archives (the real size of the tree) stay under `--store-dir`.

Also found, and worth the design's attention:

* **The workspace `node_modules` is version dependent.** pnpm **11.23.0** (the version of
  N2) installs into the copy whenever the folder is a workspace with at least one member
  (a `node_modules` with the packages linked; 5 packages added for `esbuild` plus `core-js`); pnpm **11.29.0** (what `npm i -g pnpm@11` gives today) honours
  `--lockfile-only` in a workspace — no `node_modules`, nothing downloaded. Both are
  covered by the design (the note line appears when `node_modules` appears); on 11.29.0 the
  "workspace install" simply does not happen.
* **`--store-dir` is needed.** Without it pnpm writes its content store under
  `$HOME/.local/share/pnpm/store` (275 entries after the same run on 11.23.0, which does
  install in a workspace).
* **The lockfile is the one a real `pnpm add` writes**, byte for byte (d).
* `pnpm add` has no resolve-only switch (e).

### (a) What switches the install-in-workspace behaviour on

Command, in a fresh container per pnpm version, one throwaway project per case (script
`n6a.sh`, kept in the scratch folder):

```
pnpm add left-pad --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir $TMP/…
```

| Case | pnpm 11.23.0 | pnpm 11.29.0 |
|---|---|---|
| L1 `pnpm-workspace.yaml` with `packages: ["packages/*"]` and one member `packages/a` | exit 0, **node_modules created** | exit 0, no node_modules |
| L1b same file, no member folder exists | exit 0, no node_modules | exit 0, no node_modules |
| L2 file **without** a `packages:` key (`autoInstallPeers: true`), member folder exists | exit 0, no node_modules | exit 0, no node_modules |
| L2b file with `packages: []` | exit 0, no node_modules | exit 0, no node_modules |
| L3 no workspace file, a `packages/a/package.json` next to it | exit 0, no node_modules | exit 0, no node_modules |
| L4 no workspace file, another project in a sibling folder | exit 0, no node_modules | exit 0, no node_modules |
| L5 plain project | exit 0, no node_modules | exit 0, no node_modules |

All seven cases wrote a `pnpm-lock.yaml`. So on 11.23.0 the trigger is **the `packages:`
list of `pnpm-workspace.yaml` matching at least one project**; the file alone, a file
without that key, an empty list, or a folder layout without the file do not trigger it. On
11.29.0 nothing triggers it.

Verdict: **different in detail** — the switch is the `packages:` key with a matching member
(on the version that has the behaviour); the behaviour is gone in 11.29.0.

### (b) The design line, with a before/after listing of the whole container filesystem

Fixture (called "fixture2" in the scratch folder; the wave 0 workspace shape of P4): root
`package.json` with `ms` 2.0.0, a local `file:` dependency `scriptdep` whose `postinstall`
writes a marker, root `preinstall`, `install`, `postinstall`, `prepare` scripts that write
markers into `/tmp/markers/` (outside `$TMP`, so a marker would show in the listing),
members `packages/a` and `packages/b` with their own `postinstall` marker scripts, and the
`pnpm-lock.yaml` made by `pnpm install --lockfile-only`. A copy of it is at `$TMP/copy`.
Fixture lockfiles: `tests/fixtures/add-tree/pnpm-n6-ws-before.pnpm-lock.yaml` (before) and
`pnpm-n6-ws-after-leftpad.pnpm-lock.yaml` (after the design line, 11.29.0).

Method: a fresh `node:22` container per case; pnpm installed with `npm i -g pnpm@<v>`;
`pnpm --version` run once as a warm-up; **listing 1** of every file, directory and symbolic
link on the root filesystem (`find / -xdev`, minus `/proc /sys /dev /run`, the mounted
`/work`, and `$TMP`), with a sha256 prefix for each file (about 34 700 entries); the pnpm
command in `$TMP/copy`; **listing 2**; then `rm -rf $TMP`; **listing 3**. The reported
"outside" is the diff of listing 1 against listing 2 (written outside) and against listing 3
(left after the temp folder is gone). Script: `n6b.sh`; raw listings kept per case.

The command (cwd is `$TMP/copy` unless noted):

```
pnpm add left-pad --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir $TMP/pnpm/store
```

**1. The design line exactly as written (no other environment), root of the workspace, 11.29.0 and 11.23.0**

| | 11.29.0 | 11.23.0 |
|---|---|---|
| exit | 0 | 0 |
| `node_modules` in the copy | no | **yes** (`.modules.yaml`, `.pnpm`, links for `left-pad`, `ms`, `scriptdep`) |
| markers in `/tmp/markers` | none | none |
| written outside `$TMP`, still there after `rm -rf $TMP` | the 13 entries below | the 13 entries below (cache folder is `v11/metadata/registry.npmjs.org` instead of `v12/…`) |

The entries (11.29.0), identical in listing 2 and listing 3, nothing else differs:

```
$HOME/.cache/pnpm/lockfile-verified.jsonl                       (file)
$HOME/.cache/pnpm/v12/metadata/https%3A+registry.npmjs.org/left-pad.jsonl
$HOME/.cache/pnpm/v12/metadata/https%3A+registry.npmjs.org/ms.jsonl
$HOME/.cache/pnpm/v12/metadata/https%3A+registry.npmjs.org/pnpm.jsonl
$HOME/.local/state/pnpm/pnpm-state.json                         (file)
… plus the parent directories .cache, .cache/pnpm, .cache/pnpm/v12, .../metadata,
  .../https%3A+registry.npmjs.org, .local, .local/state, .local/state/pnpm
```

(`ms.jsonl` is there because the workspace depends on it; `pnpm.jsonl` is pnpm's check for
its own newer version.) `$TMP` itself held the copy (with `package.json`,
`pnpm-lock.yaml`, and on 11.23.0 `node_modules`) and `pnpm/store/v11` (1.1 MB).

**2. Control: without `--store-dir`, 11.23.0, same fixture**: exit 0; after `rm -rf $TMP`
**292 diff lines remain**, 275 of them under `$HOME/.local/share/pnpm/store/v11/files/…`
(the package archives' content), plus the cache and state entries of 1. This is why
`--store-dir` is needed and sufficient for the store.

**3. What redirects the rest.** Same line plus an environment:

| Added | Result (listing 1 vs 2 and vs 3, 11.29.0 and 11.23.0) |
|---|---|
| `XDG_CACHE_HOME=$TMP/xdg/cache` `XDG_STATE_HOME=$TMP/xdg/state` | **0 differing lines in both listings.** pnpm created `$TMP/xdg/cache/pnpm` and `$TMP/xdg/state/pnpm` and used them. |
| `--cache-dir $TMP/pnpm/cache` only | cache and `lockfile-verified.jsonl` go to `$TMP`; **`$HOME/.local/state/pnpm/pnpm-state.json` is still written** (5 diff lines: the file and its three parent directories) |
| `--state-dir $TMP/…` | does not exist: `[ERROR] Unknown option: 'state-dir'`, exit 1 |

So the pair of `XDG_*` variables is the way; `--cache-dir` plus `XDG_STATE_HOME` would also
do. The resolved lockfile was identical with and without the variables (checksum).

**4. Where the writes were in each run of the design line + the two variables**

| Run | exit | node_modules in copy | listing 1 vs 2 | listing 1 vs 3 (after `rm -rf $TMP`) |
|---|---|---|---|---|
| 11.29.0, root, no `-w` | 0 | no | 0 lines | 0 lines |
| 11.29.0, root, `-w` | 0 | no | 0 lines | 0 lines |
| 11.29.0, in `packages/a` | 0 | no | 0 lines | 0 lines |
| 11.23.0, root, no `-w` | 0 | yes | 0 lines | 0 lines |
| 11.23.0, root, `-w` | 0 | yes | 0 lines | 0 lines |
| 11.23.0, in `packages/a` | 0 | yes | 0 lines | 0 lines |

**Nothing outside.** (`/tmp/markers` absent in every run.) `$HOME` here is a fresh
container home, and the warm-up `pnpm --version` ran before listing 1, so pnpm's own
first-run files are not part of the diff. On a Mac whose real `~/.cache/pnpm` already
exists the same holds: the listing carries a checksum of every file, and with the variables
set no pre-existing file changed in the container either (the warm-up files are in listing
1). **Not run on macOS** — Docker only; pnpm's default locations on macOS are
`~/Library/Caches/pnpm` and `~/Library/pnpm` (P4), which the XDG variables may not
redirect there. That is a gap: T3 should repeat the before/after listing once on the host
(read-only listing, pnpm in a temp folder) before the line is final.

Verdict (b): **different in detail** — the claim "with `--store-dir` nothing is written
outside `$TMP` and the copy" is **contradicted** for the line as written (metadata cache,
`lockfile-verified.jsonl`, `pnpm-state.json` in `$HOME`); **confirmed** for the line with
`XDG_CACHE_HOME` and `XDG_STATE_HOME` set under `$TMP`.

### (c) A registry dependency with an install script, added in the workspace

`esbuild` (postinstall `node install.js`) and `core-js` (postinstall banner script), added
together with the design line in the fixture2 workspace, inside the container with
`strace -f -e trace=execve` (strace 6.1, installed in the container), the two XDG variables
set. Detection of the script: any `execve` of `sh -c node install.js` or `node -e
…postinstall…`; and the first bytes of `node_modules/…/esbuild/bin/esbuild` (`#!` — a node
script — if the script did not run; `ELF` — the native binary — if it ran). Script
`n6c.sh`, output `out/c-*.strace`.

| Variant | pnpm | exit | node_modules | execve besides pnpm/node | esbuild bin | markers |
|---|---|---|---|---|---|---|
| design line, default settings | 11.23.0 | 0 | yes (core-js, esbuild, ms, scriptdep) | none | `#!` script | none |
| design line, workspace file **allows** the builds (`onlyBuiltDependencies` and `allowBuilds` for esbuild, core-js) | 11.23.0 | 0 | yes | none | `#!` script | none |
| same, 11.29.0 | 11.29.0 | 0 | no | none | (not installed) | none |
| **control:** allowed and **without `--ignore-scripts`**, `--lockfile-only` removed too | 11.23.0 | 0 | yes | `sh -c node install.js` (esbuild), `node -e "try{require('./postinstall')}…"` (core-js), `ps` | `ELF` | root `preinstall`, `install`, `postinstall` markers |

The control shows the detection works (it sees the scripts and the markers when they run),
so "none" in the first three rows is a real absence. **No lifecycle script of a registry
dependency, of the local dependency or of the project ran in any run of the design line.**

Verdict (c): **confirmed.**

### (d) The lockfile of the line against the lockfile of a real `pnpm add`

Two copies of the same fixture2 workspace: copy 1 the design line, copy 2 `pnpm add left-pad`
with no extra switches (scripts allowed, default store; it exits 1 with
`ERR_PNPM_IGNORED_BUILDS` for `scriptdep` after the files are written, and root
`preinstall/install/postinstall` markers appear — as expected for a real install).

| pnpm | design copy exit | real copy exit | `pnpm-lock.yaml` | `package.json` |
|---|---|---|---|---|
| 11.29.0 | 0 | 1 (ignored builds, after writing) | **identical** (sha256 `0da0df82…`) | identical |
| 11.23.0 | 0 | 1 (same) | **identical** (sha256 `0da0df82…`) | identical |

Verdict (d): **confirmed** (the lockfile is identical to the one from a real add).
A side finding for T3: a real `pnpm add` can exit 1 with `ERR_PNPM_IGNORED_BUILDS` although
it wrote everything; the design line never reaches that step.

### (e) A resolve-only form

* `pnpm add --help` (both versions): no `--lockfile-only`, no `--resolution-only`, no
  `--ignore-pnpmfile`; it lists `--ignore-scripts`, `--offline`, `--prefer-offline`,
  `--store-dir`, `--virtual-store-dir`.
* `pnpm install --help`: lists `--lockfile-only` ("Dependencies are not downloaded"),
  `--resolution-only` ("Re-runs resolution: …"), `--ignore-pnpmfile`, `--ignore-scripts`.
* `pnpm add left-pad --resolution-only …`: **exit 1**, `[ERROR] Unknown option:
  'resolution-only'`, `Did you mean 'lockfile-only'?`; nothing written (no
  `node_modules`, no lockfile entry, no manifest change). So `pnpm add` has no resolve-only
  form beyond the `--lockfile-only` it accepts without listing it.
* `pnpm install --resolution-only --ignore-scripts --store-dir …` in the workspace: exit 0,
  no `node_modules` (both versions) — but it only re-resolves what the manifests already
  say; it does not add a package (option 3 of D§5.1, still rejected).

Verdict (e): **confirmed** — no resolve-only form of `pnpm add` exists; the `--lockfile-only`
accepted-but-unlisted switch stays the only one.

### N6 verdict and what it means for D9

**Different in detail.** The maintainer's condition (D9) holds **if** the pnpm run gets
`XDG_CACHE_HOME` and `XDG_STATE_HOME` set under `$TMP` in addition to `--store-dir`. Without
them pnpm leaves `$HOME/.cache/pnpm/…` and `$HOME/.local/state/pnpm/pnpm-state.json` (small
files: registry metadata of the named packages and pnpm's own state) — the same kind of file
the design already accepts for npm's and pnpm's metadata caches outside a workspace. No
script ran. Proposal for the design: add the two variables to the pnpm line (it makes the
pnpm line the same as the Yarn 4 line in spirit: every location moved), update the "Written"
table row, and keep the `node_modules` note line — it is needed on pnpm 11.23 and earlier
11.x, and does not appear on 11.29.0.

## G2 — gem: installed dependencies on the `--explain` list

Image `ruby:3.3` (Ruby 3.3.14, RubyGems 3.5.22), a fresh `GEM_HOME` (`$TMP/gems`) per state.
`sinatra` 4.2.2 requires `rack >= 3.0.0, < 4` (`gem specification sinatra --remote`). Script
`g2.sh`.

| State | `gem install --explain sinatra --no-document` (exit 0) | real `gem install sinatra --no-document` |
|---|---|---|
| nothing installed | `tilt-2.10.0 rack-3.2.9 base64-0.2.0 rack-session-2.1.2 logger-1.6.0 rack-protection-4.2.2 mustermann-3.1.1 sinatra-4.2.2` | installs 6 gems: tilt, **rack 3.2.9**, rack-session, rack-protection, mustermann, sinatra |
| `rack 3.2.9` installed (the version sinatra would pick) | **the same eight lines, `rack-3.2.9` included** | installs 5 gems; rack not touched |
| only an older satisfying `rack 3.0.0` installed | the same list with **`rack-3.0.0`** (the installed version, not 3.2.9) | installs 5 gems; rack stays 3.0.0 |

Findings: (1) `--explain` **names the installed dependency**, at the version that is
installed (3.2.9 in the first state, 3.0.0 in the third); it does not say it is already
there. (2) The list also names `base64-0.2.0` and `logger-1.6.0`; both are default gems of this Ruby, already present at exactly those versions (`gem list`: `base64 (default: 0.2.0)`, `logger (default: 1.6.0)`), and the real install does not install them. So the list is "everything the resolved tree uses", installed or not; the 5- and 6-gem results show what is new. (3) For the README (T10): "gem checks every gem the
install would use, including ones already installed, at the installed version" is true;
what the install does with an older installed `rack` is leave it.

Verdict (G2): **confirmed** — installed, unnamed dependencies are on the list, at the
installed version (also an older one), default gems included.

## C1 — Composer: is `$HOME/.subversion` created? (optional)

Images `composer:2.8.12` (Alpine, Composer 2.8.12), root, `$HOME=/root`, nothing under
`$HOME` before. The D§5.7 command in a throwaway project (script `c1.sh`):

```
env -u COMPOSER COMPOSER_HOME=$TMP/composer/home COMPOSER_CACHE_DIR=$TMP/composer/cache \
  composer require --no-install --no-scripts --no-plugins --no-interaction monolog/monolog
```

| Image state | `svn` on PATH | exit | `$HOME/.subversion` after |
|---|---|---|---|
| as pulled (`svn` present, `/usr/bin/svn`) | yes | 0 | **created**: `README.txt auth config servers` |
| `svn` removed (`apk del subversion`, binaries deleted) | none | 0 | **not created** |

Caveat: Docker on Linux, not a Mac. The condition (svn present or not) is the same; where
macOS's `svn` keeps its files (also `~/.subversion`) was not run.

Verdict (C1): **confirmed** — with `svn` on PATH `$HOME/.subversion` is created by the
command; without it, nothing under `$HOME`.

## N7 — Yarn 2 and 3 with the six settings; alias entry under Yarn 4 (optional)

Image `node:22`, Yarn through corepack (`packageManager` pin in the fixture). Fixture: root
`package.json` with `ms` 2.0.0, a local `scriptdep` with a `postinstall` marker, root
`preinstall/install/postinstall/prepare` markers into `/tmp/markers`, a `yarn.lock` made by a
separate `yarn install` run. The line of D§5.1 (script `n7.sh`; `yarn --version` was run in
the copy first, as a warm-up, before listing 1):

```
env YARN_ENABLE_SCRIPTS=false YARN_ENABLE_IMMUTABLE_INSTALLS=false YARN_ENABLE_GLOBAL_CACHE=false \
    YARN_CACHE_FOLDER=$TMP/yarn/cache YARN_ENABLE_MIRROR=false YARN_GLOBAL_FOLDER=$TMP/yarn/global \
    yarn add left-pad --mode=update-lockfile
```

| Yarn | exit | message / result | outside `$TMP` (listing of the whole filesystem before vs after, and after `rm -rf $TMP`) | markers | `node_modules` |
|---|---|---|---|---|---|
| **2.4.3** | **1** | `Unknown Syntax Error: Command not found` — `yarn add` of 2.4.3 has no `--mode` option | nothing (the command did nothing) | none | no |
| **3.8.7** | 0 | resolution step ran, left-pad 1.3.0 resolved, fetch step fetched into `$TMP/yarn/cache`, `YN0073 Skipped due to mode=update-lockfile` for the link step; copy gained `.yarn` and the updated `yarn.lock` | **nothing** (0 differing lines, both comparisons) | none | no |

Side finding for the project fixtures: in the **generation** container (not part of the
design line) `YARN_ENABLE_SCRIPTS=false yarn install` on 2.4.3 and 3.8.7 still ran the
**root project's** `preinstall`, `install`, `postinstall` (markers appeared). The design
line does not reach them (`--mode=update-lockfile` skips the link step; none appeared in the
run above), but it shows that on these generations the setting alone does not stop a
project's own scripts in a full install.

Alias under Yarn 4 (Yarn 4.19.0, a project with `"x": "npm:left-pad@1.3.0"` and `ms`
2.0.0; fixture file `tests/fixtures/add-tree/yarn4-alias.yarn.lock`): the lockfile entry is
`"x@npm:left-pad@1.3.0":` with `resolution: "left-pad@npm:1.3.0"`. The D§5.1 rule
(distinct `resolution:` values containing `@npm:`) counts **2** (`ms@npm:2.0.0`,
`left-pad@npm:1.3.0`; the workspace entry has `@workspace:` and is not counted); osv-scanner
2.7.0 on the same file lists **2** packages (`left-pad@1.3.0`, `ms@2.0.0`).

Verdicts (N7): Yarn 3.8.7 with the six settings: **confirmed** (writes nothing outside
`$TMP`, runs nothing). Yarn 2.4.3: **contradicted** — the line does not exist there
(exit 1, usage error before anything runs; "not covered" stays right for Yarn 2). Alias
count: **confirmed**. Yarn 3 can move out of "could not be checked" for this line; the
version check of D§5.1 ("`2` or `3` → NOT CHECKED") would then say 2 only. One caveat: Yarn
3.8.7 was run on one fixture, one version.

## Index of verdicts

| Probe | Verdict | The one fact |
|---|---|---|
| N6 | different in detail | the design line leaves pnpm's metadata cache and `pnpm-state.json` in `$HOME`; with `XDG_CACHE_HOME` and `XDG_STATE_HOME` under `$TMP` nothing is written outside; no script ran |
| G2 | confirmed | `--explain` names an installed dependency at its installed version |
| C1 | confirmed | `$HOME/.subversion` appears only when `svn` is on PATH |
| N7 | Yarn 3 confirmed, Yarn 2 contradicted, alias count confirmed | `yarn add --mode` does not exist in 2.4.3; 3.8.7 writes nothing outside `$TMP` |
