# Probes P8 — nested projects, settings above, hook files, symbolic links, uv, no-op adds (R1–R7)

Run on 2026-12-01 / 2026-12-02 by sonnet-probe-P8. Plan: `docs/superpowers/plans/2026-11-29-add-full-tree-plan.md`,
Wave 0c. Design: `docs/superpowers/specs/2026-11-29-add-full-tree-design.md` §4.1 and §9.4. Format model: P7.

## How it was run

Every command ran inside `docker run --rm` containers that mounted only the scratch folder (`$TMP` below
is the in-container working folder `/w`; the host scratch folder was the only mount). Nothing was installed
on the host, nothing was written to the repository except this file and the scripts under
`tests/fixtures/add-tree/p8/`. The real `~/.hiveguard` and launchd were not touched. No personal data left the
machine: the only outside requests were package-registry reads for `left-pad`, `ms`, `idna`, `six`, `psr/log`,
`psr/container` and the manager downloads themselves.

| Tool | Version | Image / source |
|---|---|---|
| node | v22.23.5 | `node:22` |
| npm | 10.9.9 (every probe) and 11.21.3 (R1, R7, R1x repeats; identical results) | image / `npm i -g npm@11` |
| pnpm | 11.29.0 (all of R2, R6, R7); 10.34.9 (R2 hook-file extras only) | `npm i -g` |
| Yarn 1 | 1.22.22 | `npm i -g yarn@1.22.22` |
| Yarn 4 | 4.19.0 | corepack |
| bun | 1.4.5 | `npm i -g bun` in `node:22` |
| uv | 0.13.10, CPython 3.12.16 | `python:3.12-slim` + `pip install uv` |
| Composer | 2.8.12 | `composer:2.8.12` |

Commands are the design's: npm `install <spec> --package-lock-only --ignore-scripts --no-audit --no-fund`;
pnpm `add … --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir /pstore` with `XDG_CACHE_HOME`,
`XDG_STATE_HOME` and `XDG_DATA_HOME` redirected; Yarn 4 `add … --mode=update-lockfile` with the `YARN_*`
variables of the design; Yarn 1 `add … --ignore-scripts --non-interactive --modules-folder … --cache-folder …`;
bun `add … --lockfile-only --ignore-scripts`; uv `add … --no-sync --no-build`; Composer
`require … --no-install --no-scripts --no-plugins --no-interaction`.

**Dead-registry technique.** A scope (`@hgdead`) is pointed at `http://127.0.0.1:9/`. The error shows which registry was
asked: `ECONNREFUSED 127.0.0.1:9` (or Yarn 4 `YN0081 Unsafe http requests … (127.0.0.1)`) means the settings file
was read; `404` from `registry.npmjs.org` / `registry.yarnpkg.com` means it was not.

Lockfile listings are `path  first 12 hex of sha256`. Output below is trimmed to the lines that matter. The full
scripts are in `tests/fixtures/add-tree/p8/`.

## Verdicts at a glance

| Id | Verdict | The fact that matters for the design |
|---|---|---|
| R1 npm (a)(b)(c) | confirmed | A nested folder with its own manifest is its own project; only its own `package-lock.json` is written. Listed in `workspaces`, the root lockfile changes. |
| R1 npm (d) | **contradicted** (hoped lift) | A `node_modules` folder without a manifest moves the install: npm creates `package.json` and `package-lock.json` there. **Stop 7 must stay.** |
| R1 npm (e) | confirmed | A project `.npmrc` above the project is not read; at the workspace root it is read from a member; in a member only it is ignored with a warning. **Stop 2 can be lifted for npm.** |
| R1 npm (f) | different in detail | npm reads versions from `yarn.lock` **and rewrites `yarn.lock`** (adds the new entry). The settle step must know `yarn.lock` can change under npm. |
| R1 npm (g) | confirmed | `package-lock=false` is ignored by `--package-lock-only`; the lockfile is still written. |
| R2 pnpm (a) | confirmed | A folder below a non-matching `pnpm-workspace.yaml` gets its own `pnpm-lock.yaml`, with or without one before; the root lockfile is untouched. |
| R2 pnpm (b) | different in detail | pnpm 11 reads a hook file from `pnpm-workspace.yaml` (`pnpmfile:`, string or list), env `pnpm_config_pnpmfile` / `pnpm_config_global_pnpmfile`, user `config.yaml` `globalPnpmfile`. Not from `.npmrc`, `npm_config_*`, `PNPM_PNPMFILE` (pnpm 11); pnpm 10 reads `.npmrc` routes too. `--ignore-pnpmfile` stops all of them in both majors. **Stop 6 stays** (the install honours what the check does not). |
| R2 pnpm (c) | confirmed | `.npmrc` above the workspace root, or only in a member, or at the workspace root with a non-member folder run: not read. **Stop 2 can be lifted for pnpm.** `registries:` in `pnpm-workspace.yaml` is read in members, not in a non-member folder. |
| R3 Yarn 1 | **contradicted** (hoped lift) | `.yarnrc` and `.npmrc` registries are read from folders above the project and from a member folder. **Stop 2 stays for Yarn 1.** |
| R3 Yarn 4 | different in detail | `.yarnrc.yml` from above **is** merged (H2 confirmed), also for a non-member nested project; `.npmrc` is not read. A nested project without its own `yarn.lock` is refused. Plugins load from a member's `.yarnrc.yml` only when the command runs in or targets that member. **Stop 2 and the plugin stop stay for Yarn 4.** |
| R4 bun | confirmed | Nested project is its own project, own `bun.lock`. `bunfig.toml` / `.npmrc` above the project root are not read. **Stop 2 can be lifted for bun.** |
| R5 uv (a)(b) | confirmed | From `proj/src` uv finds `proj/uv.lock`. Nested `svc` gets its own `uv.lock` unless listed in `members`; `exclude` works. |
| R5 uv (c) | **contradicted** (hoped lift) | `uv.toml` and `[tool.uv]` in a `pyproject.toml` above the project are read (even without `[project]`). `.python-version` above is not read. **Stop 2 stays for uv** except for `.python-version`. |
| R5 uv (d) | confirmed | With `--no-build` uv refuses a path source or member with no `[project]` table; no backend starts. The "no `[project]` table" stop is not needed for safety; it can be lifted (the run ends as "could not be checked" by itself). |
| R5 uv (e) | **contradicted** (hoped lift of `\x`) | uv decodes `\u`, `\U` **and `\x`** escapes in keys: `"d\x79namic"` counts as `dynamic`. All three escape stops stay. Python 3.12 `tomllib` rejects `\x`. Also: for the project itself, `--no-build` still starts the build backend when `dynamic` is declared. |
| R6 | confirmed | npm, pnpm, Yarn 4, bun, uv all follow a symlinked member folder and a symlinked manifest, and put the member in the lockfile. **Stop 5 must stay.** |
| R7 | **contradicted** (as a general rule) | Lockfile unchanged on an add of what is already present: only Yarn 1/4 and bun with the same range, uv same group, Composer. npm and pnpm always change both files. `-D` of an existing regular dependency changes the lockfile (npm, pnpm, uv, Composer, bun), is a no-op (Yarn 1), or is refused (Yarn 4). Silent lockfile off-switches exist: bun `bunfig` `save=false`, Composer `config.lock=false`. |

Not done: probe C2 (Composer with `svn` hidden) is listed in the plan row but not in the task given to this run.

---

## R1 — npm

Scripts: `r1.sh`, `r1x.sh`. Registry asked for installs: `registry.npmjs.org`.

**Layout A** (`$TMP/top/repo`): `repo/package.json`, `repo/package-lock.json`, `repo/frontend/package.json` (+ own
`package-lock.json` in cases that say so). Command run in `repo/frontend`: `npm install left-pad --package-lock-only
--ignore-scripts --no-audit --no-fund`. Exit 0 in every case below.

| Case | Lockfiles before | Lockfiles after |
|---|---|---|
| (a) own lockfile, no `workspaces` | `repo/frontend/package-lock.json 18b0c649541b`, `repo/package-lock.json 918a285d6f5a` | frontend `46540bff403a` (changed); repo `918a285d6f5a` (same) |
| (b) no frontend lockfile | `repo/package-lock.json 918a285d6f5a` | **new** `repo/frontend/package-lock.json 46540bff403a`; repo same |
| (c-1) `workspaces:["packages/*"]`, own lockfile | frontend `18b0c649541b`, repo `7d19b534f081` | frontend `46540bff403a`; repo same |
| (c-2) same, no frontend lockfile | repo `7d19b534f081` | new frontend lockfile `46540bff403a`; repo same |
| (c-3) control: frontend listed in `workspaces` | repo `02799c74c84c` | repo `60987b1bc912` (changed); no frontend lockfile |

**(d)** run from `repo/frontend/src` with an empty `src/node_modules` (and with one containing a file):
before `frontend/package-lock.json 18b0c649541b`, `repo/package-lock.json 918a285d6f5a`; after the same two **plus new
`repo/frontend/src/package-lock.json 56b9e4453280`**; `src/` now holds `package.json` (`{"dependencies":{"left-pad":"^1.3.0"}}`),
`package-lock.json` and `node_modules/.package-lock.json`. `frontend/package.json` untouched. Control, no `node_modules`
in `src`: npm used `frontend` (`frontend/package-lock.json` changed to `46540bff403a`, nothing created in `src`). With no
manifest anywhere (`repo/src/node_modules` only): npm created `package.json`, `package-lock.json` in `src/`.

**(e)** dead scope `@hgdead:registry=http://127.0.0.1:9/` in `.npmrc`, command `npm install @hgdead/foo …` (exit 1 in all; no lockfile changed):

| Case | Where the `.npmrc` is | Registry asked |
|---|---|---|
| e-1 | `repo/` (non-workspace project), run in `frontend` | `registry.npmjs.org` 404 — not read |
| e-2 | folder above `repo/` | `registry.npmjs.org` 404 — not read |
| e-3 | control: in `frontend` | `127.0.0.1:9` ECONNREFUSED — read |
| e-4 | above, no manifest at `repo/` | 404 — not read |
| e-5 | workspace root, run in member `packages/a` | `127.0.0.1:9` — read |
| e-6 | only in member, run in member | 404; `npm warn config ignoring workspace config at …/packages/a/.npmrc` |
| e-7 | only in member, run at root with `-w a` | 404 — not read |
| e-8 | above the workspace root, run in member | 404 — not read |
| R10-1 | at a workspace root whose `workspaces` do not match `frontend`; run in `frontend` | 404 — not read |

**(f)** `yarn.lock` pins `ms@2.0.0` (range `^2.0.0`), no npm lockfile: before `proj/yarn.lock 6814f9878909`; after
`proj/package-lock.json 36dd96408a45` (new, **contains `ms` 2.0.0**, the control without `yarn.lock` gets 2.1.3) and
`proj/yarn.lock 3949ad11389c` (**rewritten**: a `left-pad@^1.3.0` entry appended). With both a `package-lock.json`
(ms 2.1.3) and a `yarn.lock` (ms 2.0.0): `package-lock.json` wins for versions (`ms` stays 2.1.3), `yarn.lock` is still
rewritten (`b83f3986e96c` → `9f0a607d2b98`).

**(g)** `.npmrc` `package-lock=false` with `--package-lock-only`: exit 0, lockfile written (with or without one before).

npm 11.21.3 reproduced every row above.

**Verdicts.** (a)(b)(c): confirmed. (d): **contradicted** (stop 7 stays). (e): confirmed — stop 2 liftable for npm
(user-level `~/.npmrc` is outside this and not tested). (f): different in detail. (g): confirmed.

## R2 — pnpm 11.29.0 (hook-file extras also on 10.34.9)

Scripts: `r2.sh` (first run, partly killed because retries against the dead registry hung), `r2c.sh`, `r10.sh`.
Registry asked: `registry.npmjs.org`; with the dead scope `127.0.0.1:9` (`--fetch-retries=0`).

**(a)** `$TMP/top/ws/pnpm-workspace.yaml` with `packages: ["packages/*"]`, folder `ws/other` with its own `package.json`;
command in `ws/other`: `pnpm add left-pad --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir /pstore`. Exit 0.

| Case | Before | After |
|---|---|---|
| a-1 no own lockfile | `ws/pnpm-lock.yaml ef82325bf8d9` | **new** `ws/other/pnpm-lock.yaml fa366cb1c1b8`; root same |
| a-2 own lockfile | `ws/other/pnpm-lock.yaml d048f2a57189`, root `ef82325bf8d9` | other `fa366cb1c1b8`; root same |
| a-3 control, `other` listed in `packages` | other `d048f2a57189`, root `ef82325bf8d9` | root `2f94830b125a` (changed); other same |

**(b)** a hook file `hooks/pf.cjs` writes a marker line per package. "run" = marker present without
`--ignore-pnpmfile`; "with flag" = marker with `--ignore-pnpmfile`. All exit 0.

| Route to the file | pnpm 11.29.0 run | with flag | pnpm 10.34.9 run | with flag |
|---|---|---|---|---|
| default `.pnpmfile.cjs` | **yes** | no | – | – |
| `pnpm-workspace.yaml` `pnpmfile: hooks/pf.cjs` (string or list) | **yes** | no | **yes** | no |
| project `.npmrc` `pnpmfile=` / `global-pnpmfile=` | no | no | **yes** | no |
| user `~/.npmrc` `global-pnpmfile=` / `pnpmfile=` | no | no | **yes** | no |
| env `npm_config_pnpmfile`, `npm_config_global_pnpmfile`, `PNPM_PNPMFILE` | no | no | – | – |
| env `pnpm_config_pnpmfile`, `pnpm_config_global_pnpmfile` | **yes** | no | – | – |
| user `$XDG_CONFIG_HOME/pnpm/config.yaml` `globalPnpmfile` | **yes** | no | – | – |
| user `config.yaml` `pnpmfile` | no (`WARN … cannot be set in the global config file … ignored`) | no | – | – |

**(c)** dead scope, `pnpm add @hgdead/foo …`, root lockfile `ws/pnpm-lock.yaml ef82325bf8d9` unchanged in all (exit 1):

| Case | Registry asked |
|---|---|
| c-1 `.npmrc` above the workspace root, run in member | `registry.npmjs.org` 404 — not read |
| c-2 same, run at the workspace root | 404 — not read |
| c-3 `.npmrc` at the workspace root, run in member | `127.0.0.1:9` `ERR_PNPM_META_FETCH_FAIL` — read |
| c-4 `.npmrc` only in member | 404 — not read |
| c-5 `.npmrc` at the workspace root, run in non-member `ws/other` | 404 — not read |
| c-6 `.npmrc` above the workspace root, run in non-member | 404 — not read |
| c-7 `registries:` in `pnpm-workspace.yaml`, run in member | `127.0.0.1:9` — read |
| c-8 `.npmrc` only in member, run at the root | 404 — not read |
| R10-2 `registries:` in the enclosing `pnpm-workspace.yaml`, run in non-member `ws/other` | 404 — not read |

**Verdicts.** (a): confirmed. (b): different in detail (see the table); `--ignore-pnpmfile` suppresses every route in both majors, so the *check* is safe; the *install* is not run with the flag, so the stop for hook files named by a copied `pnpm-workspace.yaml` (11) or `.npmrc` (10) stays. (c): confirmed — stop 2 liftable for pnpm, with the note that a setting in the workspace root's `pnpm-workspace.yaml` or `.npmrc` is still read by members.

## R3 — Yarn 1.22.22 and Yarn 4.19.0

Scripts: `r3.sh y1`, `r3.sh y4`, `r9.sh`. Registry for installs: `registry.yarnpkg.com`.

**(a)** same five layouts as R1, command in `repo/frontend` (exit 0 except where noted).

| Case | Yarn 1 result | Yarn 4 result |
|---|---|---|
| a-1 own lockfile, no workspaces | `frontend/yarn.lock 2ff41b2fe495 → 895524e905c5`; repo `2ff41b2fe495` same | `frontend/yarn.lock d74603eb03af → 6f4d053016ca`; repo `1ae023cdef0e` same |
| a-2 no frontend lockfile, repo has one | new `frontend/yarn.lock 895524e905c5`; repo same | **exit 1**: `Usage Error: The nearest package directory (…/frontend) doesn't seem to be part of the project declared in …/repo` (workaround offered: an empty `yarn.lock`); nothing written |
| a-3 `workspaces:["packages/*"]`, own lockfile | frontend changed `895524e905c5`; repo same | frontend `6f4d053016ca`; repo `92905a2a233b` same |
| a-4 same, no frontend lockfile | new frontend lockfile | **exit 1**, same Usage Error |
| a-5 control from member `packages/a` | repo lockfile `2ff41b2fe495 → 895524e905c5` | repo `92905a2a233b → fda5ab670f02` |

**(b)** dead registry; exit 1, no lockfile changed in any:

| Case | Yarn 1: registry asked | Yarn 4: registry asked |
|---|---|---|
| `.yarnrc` / `.yarnrc.yml` in the folder above the project | `127.0.0.1:9` — read | `YN0081 … (127.0.0.1)` — read |
| two folders above | read | read |
| `.npmrc` scope above | read (`127.0.0.1:9`) | **not read**: `registry.yarnpkg.com` 404 |
| `.npmrc` in the project folder | read | – |
| workspace, config only in member, run in member | read | read |
| Yarn 4 workspace, `.yarnrc.yml` only in member, `yarn workspace a add` from root | – | read |
| Yarn 4 workspace root `.yarnrc.yml`, run in member | – | read |
| R10-4 Yarn 4, workspace root `.yarnrc.yml`, run in non-member `frontend` with its own `yarn.lock` | – | `YN0001 ECONNREFUSED 127.0.0.1:9` — read |
| Yarn 1 control, no rc anywhere | `registry.yarnpkg.com … Not found` | – |
| Yarn 1 control, `.yarnrc` in the project folder | `127.0.0.1:9` | – |

**(c)** Yarn 4 `plugins:` with a marker plugin in member `packages/a/.yarnrc.yml`:

| Case | Lockfile | Marker |
|---|---|---|
| c-1 command in member `a` | repo `92905a2a233b → fda5ab670f02` | **loaded** |
| c-2 `yarn add left-pad` at the root | `→ 18361c7c9607` | absent |
| c-3 `yarn workspace a add left-pad` from root | `→ fda5ab670f02` | **loaded** |
| c-4 control: plugin in root `.yarnrc.yml`, command at root | `→ 18361c7c9607` | loaded |

**Verdicts.** Yarn 1: stop 2 **contradicted** (stays; `.yarnrc` and `.npmrc` read above and in member). Yarn 4: H2 confirmed (merges above), `.npmrc` not read, nested project without its own lockfile refused (the run already ends in "could not be checked"; T10 names it not covered), plugin stop stays.

## R4 — bun 1.4.5

Script: `r4.sh`. Registry for installs: `registry.npmjs.org`. Command `bun add left-pad --lockfile-only --ignore-scripts`, exit 0.

| Case | Before | After |
|---|---|---|
| a-1 own `bun.lock` | repo `598bba1cf9d2`, frontend `453b8bd2be0f` | frontend `7f721d8fbc93`; repo same |
| a-2 no frontend lockfile | repo `598bba1cf9d2` | new `frontend/bun.lock 7f721d8fbc93`; repo same |
| a-3 workspaces not matching, own lockfile | repo `69f65907fe4b`, frontend `453b8bd2be0f` | frontend `7f721d8fbc93`; repo same |
| a-4 same, no frontend lockfile | repo `69f65907fe4b` | new frontend lockfile; repo same |
| a-5 control from member `a` | repo `69f65907fe4b` | repo `d2bc3637e6ec` |
| a-6 from `frontend/src` with empty `node_modules` | repo `69f65907fe4b` | new `frontend/bun.lock` (bun does not treat `src` as a project) |

Dead scope (exit 1; no lockfile changed): `bunfig.toml` above (`repo/`, above `repo/`): `registry.npmjs.org` 404 — not read; `.npmrc` above: 404 — not read; control in `frontend`: `ConnectionRefused` — read; workspace root `bunfig.toml` or `.npmrc` run in member: read; only in member: 404 — not read.

**Verdict.** Confirmed; stop 2 liftable for bun (names `bunfig.toml`, `.npmrc` leave `_HGP_ABOVESET`).

## R5 — uv 0.13.10

Scripts: `r5.sh`, `r5x.sh`, `r5u.sh`. Registry for installs: PyPI; dead index `http://127.0.0.1:9/simple/`.

**(a)** `uv add idna --no-sync --no-build` from `proj/src` (no `pyproject.toml` there): exit 0, `proj/uv.lock 71d4426d43cf → cfabd57d547c`.

**(b)** `repo/svc` static project, command in `svc` (exit 0):

| Case | Result |
|---|---|
| `repo/pyproject.toml` only `[tool.ruff]`, svc with / without `uv.lock` | `svc/uv.lock 420f10bc26ef → c6c8b29a5d88` / new `c6c8b29a5d88` |
| workspace `members=["libs/*"]` (not matching) with / without | same: own lock in `svc` |
| `members=["svc"]` | `repo/uv.lock 60263d447495 → 63eb22eef105`; no `svc/uv.lock` |
| `members=["*","libs/*"]`, `exclude=["svc"]` with / without | own `svc/uv.lock` |
| workspace root with its own `[project]`, members `["svc"]` | `repo/uv.lock 3681d5647dc9 → 135eefb9c4c6` |

**(c)** dead index (`http://127.0.0.1:9/simple/idna/` Connection refused = read; exit 2, nothing written): `uv.toml` in `repo/` — read; two folders above — read; control in `svc` — read; `[tool.uv]` index in `repo/pyproject.toml` with no `[project]` and no workspace — read; with `[project]` — read; in the workspace root — read. `.python-version` `3.99`: in `repo/` — **not read** (exit 0); two folders above — not read; control in `svc` — read (`No interpreter found for Python 3.99`); run in `svc/pkg` with the file above — not read.

**(d)** path source / member without `[project]`, `uv add … --no-sync --no-build` (marker backend writes a file when imported):

| Case | Exit | Message | Marker |
|---|---|---|---|
| path dep with only `[build-system]` | 1 | `Failed to build dep … Building source distributions for dep is disabled` | absent (control without `--no-build`: exit 0, **present**) |
| path dep with only `setup.py` | 1 | same | absent (control: setup.py ran) |
| path dep with static `[project]` + `[build-system]` | 0 | `Resolved 3 packages` | absent |
| path dep with `dynamic = ["version"]` | 1 | same refusal | absent |
| workspace member, only `[build-system]` | 2 | `No project table found in …/pyproject.toml` | absent |
| workspace member, `setup.py` only | 2 | `Workspace member … is missing a pyproject.toml` | absent |
| member with neither table | 2 | `No project table found` | absent |

**(e)** a static dep that spells its dynamic key `"dynamic" = ["dependencies"]` in four ways. As a path dependency every
spelling is refused identically (`Building source distributions … is disabled`, exit 1): `"dynamic"`, `"dynamic"`,
`"dynamic"`, `"dynamic"`, `"d\U00000079namic"`, `"d\x79namic"`. A static dep (no such key) resolves (exit 0), so
every escaped spelling was decoded to `dynamic` — including `\x`. For the project itself (`uv add` in a project whose
`[project]` has the key, backend `mkbackend`) the marker is **present** for `"dynamic"`, `"d\U00000079namic"`, `"d\x79namic"`
even with `--no-build` (`Call to mkbackend.build_editable failed`); Python 3.12 `tomllib` reports `Unescaped '\' in a
string` for the `\x` file.

**Verdicts.** (a)(b): confirmed. (c): stop 2 **contradicted** for `uv.toml` and `[tool.uv]` (stays); `.python-version` above not read (liftable). (d): confirmed that `--no-build` refuses — the "no `[project]` table" stop can be lifted. (e): **contradicted** — the `\x` half must stay with `\u`/`\U`; the `dynamic` stop must stay (it is the only protection for the project itself).

## R6 — symbolic links

Script: `r6.sh`, `r5x.sh` (uv). Layout: `ws/packages/c` real; `ws/packages/m → ../../outside/m` (folder outside the workspace);
`ws/packages/n/package.json → ../../../outside/n.json` (uv: `libs/…` and `pyproject.toml`). Commands as above, run at the workspace root.

| Manager | Exit | Lockfile (`path checksum`) | Members present |
|---|---|---|---|
| npm | 0 | `package-lock.json d6f5dd707303` | `packages/c`, `packages/m`, `packages/n` all as `link: true` |
| pnpm (`-w`) | 0 | `pnpm-lock.yaml b90362ab7f86` | importers `packages/c`, `packages/m`, `packages/n` |
| Yarn 4 | 0 | `yarn.lock 92cdde181aae` | `c`, `m`, `n` as `workspace:` |
| bun | 0 | `bun.lock 11c1f7dd1c18` | `packages/c`, `packages/m`, `packages/n` |
| uv | 0 | `uv.lock 42e16e07e564` | `c`, `m`, `nfile` (dir-link alone: `c`, `m`; manifest-link alone: `c`, `nfile`) |

**Verdict.** Confirmed: each manager follows both kinds of link and a member behind one is part of the tree. Stop 5 stays. Yarn 1 was not run (not in the plan row).

## R7 — an add of something already present, and lockfile off-switches

Scripts: `r7.sh`, `r7c.sh`, `r5x.sh`, `r9.sh`. Project: `ms ^2.0.0` locked at 2.1.3 (uv `idna>=3.0`, Composer `psr/log ^3.0`).
Each line: `command → lockfile before → after; manifest`.

| Manager | add same name | add same range | add exact `2.1.3` | `-D`/`--dev` same range | control: new package |
|---|---|---|---|---|---|
| npm 11 | lock **changed**, manifest `^2.0.0 → ^2.1.3` | same | changed, manifest `^2.1.3` | changed, moved to `devDependencies` | changed |
| pnpm 11 | lock changed, manifest `^2.1.3` | same | changed, `2.1.3` | changed, moved to dev | changed |
| Yarn 1 | lock changed (`ms@^2.0.0 → ms@^2.1.3`) | **unchanged** (manifest rewritten) | changed | **unchanged**, stays in `dependencies` | changed |
| Yarn 4 | lock changed | **unchanged** (manifest unchanged) | changed | **exit 1**: `Usage Error: Package "ms" is already listed as a regular dependency - remove the -D,-P flags …` | changed |
| bun | lock changed, `^2.1.3` | **unchanged** (manifest unchanged) | changed | changed, moved to `devDependencies` | changed |
| uv | `uv add idna`: lock **unchanged** (manifest reformatted only) | same | – | `uv add --dev`: lock changed (`dev-dependencies` group added) | changed |
| Composer | `require psr/log`: lock `8abc46993442` **unchanged**, manifest unchanged | `psr/log:^3.0`: lock unchanged | `psr/log:3.0.2`: changed | `--dev`: changed (`5dfb433126e8`) | changed |

Lockfile off-switches with the lockfile-only command (exit 0 unless noted):

| Setting | Result |
|---|---|
| npm `.npmrc` `package-lock=false` | ignored — lockfile written, with or without one before |
| pnpm `.npmrc` `lockfile=false`; env `npm_config_lockfile=false` | ignored — lockfile written |
| pnpm `pnpm-workspace.yaml` `lockfile: false`; env `pnpm_config_lockfile=false` | **exit 1** `ERR_PNPM_CONFIG_CONFLICT_LOCKFILE_ONLY_WITH_NO_LOCKFILE`, nothing written (loud) |
| bun `bunfig.toml` `[install.lockfile] save=false` | **silent**: exit 0, lockfile **not written / not changed** (`bun.lock 54527d40fa3a` unchanged) while the manifest gains `left-pad` |
| Yarn 1 `.yarnrc` `--install.no-lockfile true` | ignored — lockfile written |
| Yarn 4 `enableImmutableInstalls: true` | ignored — lockfile written |
| Composer `composer.json` `config.lock=false` | **silent**: exit 0, no `composer.lock` before or after, manifest changed |

**Verdict.** **Contradicted** as a general rule. "Did not change a lockfile" becomes "nothing to check" only for the
combinations in bold and only if the manifest is also unchanged (bun with `save=false` leaves the lockfile alone while
changing the tree; uv rewrites the manifest layout only). The settings `bunfig` `save=false` and Composer `config.lock=false`
must stop the run or be seen by the settle step. Because npm and pnpm always rewrite both files, "nothing to check" never
triggers for them.

---

## What this allows in design §4.1 (stops)

| Stop | Result |
|---|---|
| 2 settings above the copy area | **Lift** for npm (R1e), pnpm (R2c), bun (R4); also uv `.python-version`. **Keep** for Yarn 1, Yarn 4, uv (`uv.toml`, `[tool.uv]`). |
| 5 symbolic links | **Keep** (R6). |
| 6 project code | **Keep**; pnpm 11 names: `pnpm-workspace.yaml` `pnpmfile`, env `pnpm_config_*pnpmfile`, user `config.yaml` `globalPnpmfile`; pnpm 10 adds `.npmrc` routes. Yarn 4 plugins stay (member `.yarnrc.yml`). |
| 7 npm `node_modules` without manifest | **Keep** (R1d). |
| 9 uv | "no `[project]` table" **can be lifted** (R5d); `dynamic`, `\u`, `\U` **and `\x`** stay (R5e). |
| settle step | `yarn.lock` can change under npm (R1f); bun `save=false` and Composer `config.lock=false` write nothing silently (R7). |

## Files written

`docs/audit/2026-12-01-add-tree-probes-P8.md` and the probe scripts in `tests/fixtures/add-tree/p8/`.
