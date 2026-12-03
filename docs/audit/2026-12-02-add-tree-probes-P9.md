# Probes P9 — does the project copy resolve the same tree? (S1–S5, C2)

Run on 2026-12-02 by sonnet-probe-P9. Context: `hiveguard add` runs a manager's resolver in a throwaway COPY of the
project (manifests, that manager's own lockfile, settings files; no `node_modules`, no other managers' lockfiles).
Each probe asks whether the copy resolves the same tree as the real project. Format model: P7, P8.

## How it was run

Every command ran inside `docker run --rm` containers named `p9-…`; the only mount was the scratch folder
(`/w` in the container). Nothing was installed on the host, the repository holds only this file and the scripts in
`tests/fixtures/add-tree/p9/`, the real `~/.hiveguard` and launchd were not touched. Outside requests: package-registry
reads for `ms`, `left-pad`, `psr/log`, `monolog/monolog` and the manager downloads; the pnpm docs page.
`$TMP` = the in-container working folder (`/t/…`). Registry caches were kept apart per manager.

| Tool | Version | Image / source |
|---|---|---|
| node | v22.23.5 | `node:22` |
| npm | 10.9.9 | image |
| pnpm | 11.29.0 (S1, S3, S4 used 9.15.0 / 8.15.9 through corepack); 12.25.1 (S3 repeat, current `latest`) | `npm i -g` |
| bun | 1.4.5 | `npm i -g bun@1.4.5` |
| Yarn 1 | 1.22.22 | image (used only to make a `yarn.lock`) |
| corepack | 0.36.0 | image |
| Composer | 2.8.12, Subversion 1.14.5 | `composer:2.8.12` |

Scripts: `s1.sh … s5.sh`, `c2.sh`, `reg.js` (S3 local registry) in `tests/fixtures/add-tree/p9/`.

## Verdicts at a glance

| Id | Verdict | The fact that matters |
|---|---|---|
| S1 bun | **copy resolves differently** | bun migrates `package-lock.json`, `yarn.lock` and `pnpm-lock.yaml` into `bun.lock` and keeps the pinned old version (`ms` 2.0.0); a copy with only `package.json` gets 2.1.3. `package-lock.json` and `pnpm-lock.yaml` must go into bun's copy list when there is no `bun.lock`; `yarn.lock` too, only when its keys match the ranges. |
| S2 npm | **copy resolves differently** | With `node_modules` and no lockfile npm keeps the installed version (2.0.0), also without `node_modules/.package-lock.json`; the copy gets 2.1.3. |
| S3 pnpm | **no code ran** with `--ignore-pnpmfile`; code ran without it | Config dependencies are downloaded and unpacked (into `node_modules/.pnpm-config` in the copy) even with `--ignore-pnpmfile`; their hook file loads only without that flag. No lifecycle script of the config dependency ran in any case. |
| S4 corepack | **copy resolves differently** | A `packageManager` field in a manifest above the project selects the pnpm version in the project (9.15.0), although the project has no such field and no workspace. A copy without that manifest does not get it. |
| S5 bun `.env` | **copy resolves differently** | `bun add` reads `.env` from the project folder: `BUN_CONFIG_REGISTRY`, `NPM_CONFIG_REGISTRY` and `npm_config_registry` there change the registry, and `$VAR` / `${VAR}` in `bunfig.toml` and `.npmrc` are expanded from it. A copy without `.env` uses the default registry (or fails on the unexpanded name). |
| C2 Composer | confirmed (with a correction) | With `svn` on `PATH` and no `~/.subversion` the design command creates it. With a failing `svn` first on `PATH` it does not, exit 0, same `composer.lock` checksum as with `svn` absent. An existing folder is not touched unless its `README.txt` is missing: then `README.txt` is added. |

---

## S1 — bun: lockfile migration

Script: `s1.sh`. Command (cwd = layout folder, same in both): `BUN_INSTALL_CACHE_DIR=/bc bun add left-pad --lockfile-only
--ignore-scripts`. Exit 0 in every run below.

**Layout** `$TMP/<kind>/real/`: `package.json` with `"ms": "^2.0.0"`, plus one lockfile pinning `ms` 2.0.0 (made by the
manager with `"ms": "2.0.0"`, then the `package.json` range was widened to `^2.0.0`; for npm the root `packages[""]`
range in the lockfile was edited too, for Yarn 1 the key `ms@2.0.0:` was renamed to `ms@^2.0.0:`). No `bun.lock`.
`$TMP/<kind>/copy/`: only `package.json`.

| Source lockfile in real layout | bun message in real | `ms` in real `bun.lock` | `ms` in copy `bun.lock` |
|---|---|---|---|
| `package-lock.json` | `migrated lockfile from package-lock.json` | **2.0.0** | **2.1.3** |
| `yarn.lock` (key matches the range) | `migrated lockfile from yarn.lock` | **2.0.0** | **2.1.3** |
| `yarn.lock` (key `ms@2.0.0` does not match `^2.0.0`) | `migrated lockfile from yarn.lock` | 2.1.3 (pin not used) | 2.1.3 |
| `pnpm-lock.yaml` | `migrated lockfile from pnpm-lock.yaml` | **2.0.0** | **2.1.3** |

Real run leaves the foreign lockfile in place and writes `bun.lock` beside it (`bun.lock package-lock.json package.json`).
The `left-pad` line is the same in both (1.3.0).

Verdict: **copy resolves differently** — when `bun.lock` is absent bun seeds its resolution from the project's npm, Yarn 1
or pnpm lockfile; the copy rule for bun must include those lockfiles in that case. (Yarn lockfiles only seed entries
whose key equals the manifest range.)

## S2 — npm: installed tree without a lockfile

Script: `s2.sh`. Command: `npm install --package-lock-only --ignore-scripts --no-audit --no-fund left-pad`.

**Layout** `$TMP/s2/real/`: `package.json` (`"ms": "^2.0.0"`), `node_modules/` from an earlier `npm install` with
`ms` 2.0.0 (`node_modules/ms`, `node_modules/.package-lock.json`), `package-lock.json` deleted.
`$TMP/s2/copy/`: `package.json` only.

| | exit | `package-lock.json` after: `node_modules/ms` |
|---|---|---|
| real | 0 (`up to date`) | **2.0.0** |
| copy | 0 | **2.1.3** |
| variant: real with `node_modules/.package-lock.json` also deleted | 0 | **2.0.0** |

Verdict: **copy resolves differently** — npm reads the real directory tree under `node_modules` (not only npm's hidden
lockfile) as the starting tree. A project that has `node_modules` and no `package-lock.json` resolves to the installed
versions; the copy cannot reproduce that.

## S3 — pnpm: configDependencies

Script: `s3.sh`, local registry `reg.js`. Mechanism from the pnpm docs page (`pnpm.io/config-dependencies`, read
2026-12-02): `configDependencies:` in `pnpm-workspace.yaml`; installed to `node_modules/.pnpm-config/<name>`, before the
regular dependencies; a package named `pnpm-plugin-*`, `@*/pnpm-plugin-*` or `@pnpm/plugin-*` gets its
`pnpmfile.mjs` / `pnpmfile.cjs` loaded automatically; otherwise `pnpmfile:` can point at a file inside the config
dependency; "config dependencies cannot define lifecycle scripts"; they must come from a registry.

No public package could write an observable marker, so **a local package was built** and served by `reg.js` (a small
registry on `127.0.0.1:4873` that serves two crafted packages and proxies everything else to `registry.npmjs.org`):
`pnpm-plugin-p9probe` (auto-load name) and `p9hooks` (plain name), each with `pnpmfile.cjs` that appends a marker line in
`/tmp/markers/` when loaded and when its `updateConfig` hook runs, and each with a `postinstall` script that would write
a marker. Both are listed in `configDependencies` with `registry: http://127.0.0.1:4873/` in the same
`pnpm-workspace.yaml`.

Command (cwd `$TMP/s3-<case>`, the two XDG variables and `XDG_DATA_HOME` under `/x`, as P7):

```
pnpm add left-pad --lockfile-only --ignore-scripts [--ignore-pnpmfile] --store-dir /pstore-<case>
```

Case A = `configDependencies: {pnpm-plugin-p9probe: "1.0.0"}`; case B = `configDependencies: {p9hooks: "1.0.0"}` and
`pnpmfile: node_modules/.pnpm-config/p9hooks/pnpmfile.cjs`. Exit 0 in all eight runs.

| Case | pnpm 11.29.0 | pnpm 12.25.1 |
|---|---|---|
| A with `--ignore-pnpmfile` | **no marker**; output `Installing config dependencies… Installed config dependencies: pnpm-plugin-p9probe@1.0.0` | no marker |
| A without the flag | marker `auto-plugin`: `loaded`, `updateConfig called` | same (the file is loaded twice, in two processes) |
| B with `--ignore-pnpmfile` | **no marker**; `Installed config dependencies: p9hooks@1.0.0` | no marker |
| B without the flag | marker `named-hooks`: `loaded`, `updateConfig called` | same |

In every run: the registry log shows the config dependency's metadata (two `GET`s) and its tarball fetched; the copy then
holds `node_modules/.pnpm-config/<name>`; `pnpm-lock.yaml` records the config dependency (the boot section, three
mentions). The `postinstall` marker (`auto-plugin-postinstall`, `named-hooks-postinstall`) never appeared, with or
without `--ignore-scripts` on the command line — not tried without `--ignore-scripts`.

Verdicts: **no code ran** with `--ignore-pnpmfile` (nothing from the package was executed; the package is downloaded and
unpacked). **Code ran** without it (the hook file and `updateConfig`). Also: a config dependency makes the check
download from the registry named in `pnpm-workspace.yaml` — an attacker-chosen host in a project's settings would be
contacted. The copy rule for pnpm resolves the same tree only if the config dependencies are installed too (they are,
from the copied `pnpm-workspace.yaml`); with `--ignore-pnpmfile` their `updateConfig` effects (catalogs, settings) do
not apply in the copy, while the real project's own `pnpm install` would apply them. Whether that changes the tree was not
measured here.

## S4 — corepack and a stray manifest above

Script: `s4.sh`. Layout: `$HOME/work/package.json` = `{"name":"above","packageManager":"pnpm@9.15.0"}`;
`$HOME/work/app/package.json` = `{"name":"app","version":"1.0.0"}` (no `packageManager`); `corepack enable`;
`COREPACK_ENABLE_DOWNLOAD_PROMPT=0`. Command: `pnpm --version`, exit 0 in all.

| cwd | pnpm that ran |
|---|---|
| `~/work` (control) | 9.15.0 |
| `~/work/app` | **9.15.0** |
| `~/work/app/src` (no manifest) | 9.15.0 |
| `~/work/app` with its own `packageManager: pnpm@8.15.9` | 8.15.9 (nearest wins) |
| `~/work/app` with a `pnpm-workspace.yaml` above naming `app` | 9.15.0 |
| `~/work/app`, `COREPACK_ENABLE_STRICT=0` | 9.15.0 |
| `npm --version` in `~/work/app` | 10.9.9 (npm is not blocked) |
| `yarn --version` in `~/work/app` | refused: `This project is configured to use pnpm because /root/work/package.json has a "packageManager" field` |

Verdict: **copy resolves differently** — corepack walks up to the nearest manifest that has a `packageManager` field, with
or without a workspace; a manifest above matters even when it declares no workspace. A copy made without that manifest
runs corepack's default version, and a Yarn or npm check in a project whose manifest above names pnpm is refused by
corepack. (The default version in a copy was not run.)

## S5 — bun and `.env`

Script: `s5.sh`. Command in each folder: `env -u BUN_CONFIG_REGISTRY -u NPM_CONFIG_REGISTRY bun add left-pad --lockfile-only
--ignore-scripts`. Real layout: `package.json` and `.env`; copy: `package.json` only (plus the same `bunfig.toml` / `.npmrc`
in the two cases that have one). The unreachable host is `http://127.0.0.1:9/`.

| `.env` content (real only) | other file | real | copy |
|---|---|---|---|
| `BUN_CONFIG_REGISTRY=http://127.0.0.1:9/` | — | exit 1 `ConnectionRefused downloading package manifest left-pad` (bun printed `".env"` as loaded) | exit 0, `bun.lock` written |
| `NPM_CONFIG_REGISTRY=…` | — | exit 1, same error | exit 0 |
| `npm_config_registry=…` | — | exit 1, same error | exit 0 |
| `HGREG=http://127.0.0.1:9/` | `bunfig.toml`: `registry = "$HGREG"` | exit 1 `ConnectionRefused` | exit 1 `Failed to join registry "$HGREG"` |
| `HGREG=…` | `.npmrc`: `registry=${HGREG}` | exit 1 `ConnectionRefused` | exit 1 `Failed to join registry "${HGREG}"` |
| `NPM_CONFIG_TOKEN=abc` | — | exit 0 | exit 0 (no visible effect; not tested against an authenticated registry) |
| control: variable in the process environment, no `.env` | — | exit 1 `ConnectionRefused` | — |

Verdict: **copy resolves differently** — bun loads `.env` from the project folder for `bun add` and uses registry
variables from it, including for expanding `$VAR` in `bunfig.toml` / `.npmrc`. A copy needs the `.env` (or the check must
refuse a project that has one); a copy with a `.npmrc`/`bunfig.toml` that uses a variable but no `.env` fails instead of
resolving.

## C2 — Composer and Subversion

Script: `c2.sh`; image `composer:2.8.12` (Subversion 1.14.5 is on `PATH` at `/usr/bin/svn`). The image ships a `~/.subversion`
(created at build time); the script removes it inside the throwaway container first. Command (design 5.7), cwd a project
with `composer.json` requiring `monolog/monolog ^2.0`:

```
env -u COMPOSER COMPOSER_HOME=$TMP/home COMPOSER_CACHE_DIR=$TMP/cache \
  composer require --no-install --no-scripts --no-plugins --no-interaction psr/log
```

| Run | `~/.subversion` before | `svn` | exit | `composer.lock` | `~/.subversion` after |
|---|---|---|---|---|---|
| plain | absent | `/usr/bin/svn` | 0 | `997211d55fe3` | **created**: `README.txt auth config servers` |
| hidden | absent | `$TMP/nosvn/svn` (exits 127) first on `PATH` | 0 | `997211d55fe3` | **absent** |
| `svn` removed from the image | absent | none | 0 | `997211d55fe3` | **absent** |
| existing folder, complete (`README.txt auth config servers`, image's own, two files overwritten with my content) | present | `/usr/bin/svn` | 0 | `997211d55fe3` | listing of all files **identical** (sha256 prefixes before = after) |
| existing folder without `README.txt` (`config`, `servers` only) | present | `/usr/bin/svn` | 0 | `997211d55fe3` | `config` and `servers` unchanged, **`README.txt` added** (`1dc0e46ed8df`), `auth/` created |

Verdict: **copy resolves the same** for Composer with `svn` hidden — the lockfile is byte-identical in all three runs
and Composer does not fail with a failing `svn` first on `PATH`; the design's hiding branch works and can replace the
fail-closed stop. Correction to "an existing `~/.subversion` is left untouched": it is untouched only while `README.txt`
(and `auth/`) are there; Subversion re-creates missing template files. The design's rule (run with the user's `PATH`
when the folder exists) can therefore still write into it. Not run: the macOS host with Homebrew Subversion (the task
named Docker only).

## Containers

Started with `docker run --rm`, all named `p9-…` (`p9-s1`, `p9-s1b`, `p9-s1c`, `p9-s2`, `p9-s3doc`, `p9-s3a`, `p9-s3`,
`p9-s3b`, `p9-s4`, `p9-s5`, `p9-c2-plain`, `p9-c2-hidden`, `p9-c2-nosvn-binary`, `p9-c2-premade`). `docker ps -a --filter
name=p9-` after the last run lists none.
