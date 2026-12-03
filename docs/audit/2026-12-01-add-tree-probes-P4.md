# Wave 0, probes P4 — node managers on the host (N1, N2, N4, N5)

Run 2026-12-01 on macOS, npm 11.20.0, pnpm 11.23.0 (one case switches to 10.0.0), bun 1.4.4,
osv-scanner 2.7.0. Everything ran in temp folders (`$TMP` = the run's scratch folder);
nothing was installed into a real project or globally; `$HOME` configuration untouched.

## How the probes were run (read first)

* **The supply-chain guard changes what a "command" does.** On this machine `npm`, `pnpm`
  and `bun` are shell functions (`~/bin/bumblebee-guard.sh`). For `install|add|…` the guard
  appends `--ignore-scripts` to the command, scans, and — if clean — runs
  **`<manager> rebuild`**, which runs project lifecycle scripts. The first N1 run showed it:
  root `preinstall`, `install`, `postinstall` markers appeared after a `--package-lock-only`
  run, written by the guard's `npm rebuild`, not by the resolution. hiveguard calls the
  managers from a bash script, where those functions do not exist, so the design's commands
  are not affected — but it means "markers" cannot be read from a plain run through the guard.
* **Therefore** every manager call went through the guard, with a logging shim first on
  `PATH` that passes everything through to the real binary **except** the guard's own
  `rebuild` step (logged and skipped). So: the guard still scanned; the real command ran
  with the guard's extra `--ignore-scripts`; markers can only come from the resolution
  command. Each "exact command" below is what the user's command was; the shim log showed
  the real call, e.g. `npm install left-pad --package-lock-only --ignore-scripts --no-audit
  --no-fund --ignore-scripts`. The shim also logged the real exit code (the guard turns
  every failure into exit 1 and prints `<mgr>: install failed`; real codes are given below).
* One exception, stated plainly: in one pnpm workspace case I tried the variant
  `env npm_config_lockfile_only=true pnpm add …`, and `env` runs the binary without the
  guard function. It was a resolution into a temp copy with `--ignore-scripts`, nothing
  installed outside `$TMP`; I did not repeat it.
* **Fixture** (same shape for every manager): root `package.json` with `ms` pinned to
  `2.0.0` in the lockfile while the manifest says `^2.0.0` (latest is 2.1.3), a local
  `file:` dependency `scriptdep` whose `postinstall` writes a marker, root scripts
  `preinstall`, `install`, `postinstall`, `prepare` writing markers, `.npmrc` with
  `@hgscope:registry=http://127.0.0.1:9/` (refuses connections). Workspace variant: root +
  `packages/a`, `packages/b`, each with a `postinstall` marker. Copies hold only manifests,
  the registry file and the lockfile (no `node_modules`). The marker dir is per case.
* The same five things per case: command; markers; files written (checksums before and
  after, whole copy); workspace behaviour; exit codes and messages.
* Fixtures kept: `tests/fixtures/add-tree/{npm,pnpm,bun}-{leftpad,express}.*`,
  `{npm,pnpm,bun}-ws-leftpad.*`, `osv-pnpm-two-same-name-lockfiles.json`. (Yarn fixtures
  were saved by P2.)

---

## N1 — npm, project copy

Verdict: **confirmed** (with two details: an old lockfile is rewritten as version 3 and
fetches metadata; the guard artefact above).

| # | Command (in the copy) | Exit | Result |
|---|---|---|---|
| 1 | `npm install left-pad --package-lock-only --ignore-scripts --no-audit --no-fund` | 0 | markers: none. Files changed: `package.json` (adds `"left-pad":"^1.3.0"`, rewritten/reformatted), `package-lock.json`. Nothing else, no `node_modules`. `ms` stays 2.0.0, `left-pad` 1.3.0. Output: `up to date in 471ms`. |
| 2 | same, in a full copy that also holds `node_modules` (made by a real `npm install --ignore-scripts`) | 0 | **`package-lock.json` and `package.json` byte-identical to #1** (same checksums). No marker. |
| 3 | workspace, from the root with `-w member-a` | 0 | no marker; changed: root `package-lock.json`, `packages/a/package.json`. No `node_modules`. |
| 4 | workspace, from `packages/a`, no `-w` | 0 | same two files, **identical lockfile (same checksum) to #3**; no lockfile created in the member folder. |
| 5 | workspace, from the root without `-w` | 0 | adds to the root `package.json`; root lockfile only. |
| 6 | lockfile version 1 (made with `--lockfile-version=1`), same command | 0 | `npm warn old lockfile … supplemental metadata must be fetched from the registry`; lockfile **rewritten as version 3**; `ms` still 2.0.0 (pinned kept). |
| 7 | unknown package `hiveguard-nonexistent-pkg-zz9` | **1** | `npm error code E404`, `npm error 404 Not Found - GET https://registry.npmjs.org/hiveguard-nonexistent-pkg-zz9 - Not found`. Nothing written. |
| 8 | peer conflict: root pins `react@17.0.2`, `npm install react-dom@18.2.0 …` | **1** | `npm error code ERESOLVE`, `npm error ERESOLVE unable to resolve dependency tree`, … `peer react@"^18.2.0" from react-dom@18.2.0`. Nothing written. |
| 9 | scoped spec `@hgscope/foo` with `.npmrc` scope → `http://127.0.0.1:9/` | **1** | `npm error code ECONNREFUSED`, `request to http://127.0.0.1:9/@hgscope%2ffoo failed`. npm's debug log: `GET http://127.0.0.1:9/@hgscope%2ffoo`; **no request to registry.npmjs.org** for the scoped name. |
| 10 | real `npm install left-pad` in `sub/deep` (no `package.json` there; project root above, a real install in the temp folder) | 0 | lands in the **nearest folder above with a `package.json`**: `package.json`, `package-lock.json`, `node_modules` created at the project root; nothing in `sub/deep`. |

Facts for the design: the pinned dependency kept its version in every case; lock equality
holds; the package-folder rule of 4.1 ("nearest folder above that has the manifest") is
right for npm, so no "current folder only" fallback is needed. `package.json` of the copy
is rewritten by npm (the manifest is part of what the run writes — already in 5.1). The
stderr of failures starts with `npm error` as the message rule expects.

Verdict lines: lock-only without scripts/`node_modules`: **confirmed**; lock equal to full
copy: **confirmed**; workspace root `-w` and member folder: **confirmed**; scoped registry
honoured: **confirmed**; old (v1) lockfile: **different in detail** (upgraded to v3 with a
registry fetch, exit 0); unknown package and peer conflict exit codes: **confirmed** (1,
1); sub-folder landing: **confirmed**.

---

## N2 — pnpm

Verdict: **different in detail on the main question; two claims contradicted** (workspace
case).

**Does `pnpm add` have a lockfile-only form?** The help does not list it
(`pnpm add --help` shows `--ignore-scripts`, `-w, --workspace-root`, `--offline`; no
`--lockfile-only`, no `--ignore-pnpmfile`; `pnpm install --help` lists both and
`--resolution-only`). **But the switches are accepted and work** (exit 0, no error about
an unknown option):

| # | Command | Exit | Result |
|---|---|---|---|
| 1 | `pnpm add left-pad --lockfile-only --ignore-scripts --ignore-pnpmfile` (non-workspace copy) | 0 | changed: `package.json`, `pnpm-lock.yaml` only. **No `node_modules`.** No marker. `ms` stays 2.0.0. Output `+ left-pad ^1.3.0`, `resolved 3 … done`. |
| 2 | same without `--lockfile-only` | 0 | same two files **plus `node_modules` created** (control: proves #1's switch is honoured). Lockfile checksum identical to #1. |
| 3 | `.pnpmfile.cjs` (hooks `readPackage`, `afterAllResolved` write markers), run **without** `--ignore-pnpmfile` | 0 | **both hook markers appear**; the lockfile gains a `pnpmfileChecksum:` line. |
| 4 | same project **with** `--ignore-pnpmfile` | 0 | no marker; lockfile identical to #1. |
| 5 | `patchedDependencies: {ms@2.0.0: patches/ms@2.0.0.patch}` (in `pnpm-workspace.yaml`), the patch file absent from the copy | **254** | `[ENOENT] ENOENT: no such file or directory, open '$TMP/…/patches/ms@2.0.0.patch'`. Nothing written. The message has **no `ERR_PNPM_` prefix and no word `error`** — only the "last non-empty line" fallback of 5.1 would catch it. |
| 6 | `"packageManager":"pnpm@10.0.0"` in `package.json` | 0 | pnpm 11.23 **started pnpm 10.0.0** (`pnpm --version` inside the folder prints `10.0.0`; the run's output switches to the v10 format). Files written as #1. Where the pnpm 10 download is kept I did not locate within the time box (user-level pnpm folders under `~/Library/pnpm` and `~/Library/Caches/pnpm` were touched; no new folder with a version name found). |
| 7 | real `pnpm add left-pad` in `sub/deep` | 0 | lands in the project root (`package.json`, `pnpm-lock.yaml`, `node_modules`); nothing in `sub/deep`. |

**Workspace** (`pnpm-workspace.yaml` with `packages/*`; lock generated by
`pnpm install --lockfile-only`, which writes no `node_modules`):

| # | Command | Exit | Result |
|---|---|---|---|
| 8 | at the root, **without** `-w` | 0 | **no refusal**; left-pad added to the root `package.json`; root lockfile changed. |
| 9 | at the root with `-w` | 0 | identical result to #8 (same checksums). |
| 10 | in `packages/a` | 0 | left-pad added to `packages/a/package.json`; lockfile at the root. |
| 11 | #8, #9, #10 all with `--lockfile-only` | | **`node_modules` was created in the copy in all three**, with the packages linked (`.pnpm/left-pad@1.3.0`, `scriptdep`, …) and `.modules.yaml`. No marker (scripts ignored). So in a workspace `pnpm add --lockfile-only` does a full install. Also tried `--config.lockfile-only=true` and the env var `npm_config_lockfile_only=true`: same, `node_modules` created. |

Verdict lines:
* lockfile-only form exists: **different in detail** — absent from the help, accepted and
  honoured in a plain project; in a workspace **contradicted** (it installs).
* "only `package.json` and `pnpm-lock.yaml`" (no `node_modules`): **confirmed** outside a
  workspace, **contradicted** inside one.
* "a workspace root refuses without `-w`": **contradicted** — pnpm 11.23 does not refuse
  here (no `ERR_PNPM_ADDING_TO_ROOT`).
* `.pnpmfile.cjs` is not run with `--ignore-pnpmfile`: **confirmed**; and it **does run**
  without the switch, so the "stops the run" rule for `.pnpmfile.cjs` is justified.
* patched dependency whose file is missing: **different in detail** (fails, exit 254, message
  without `ERR_PNPM_`).
* project that pins another pnpm: **confirmed** (the pinned version is started).
* sub-folder: **confirmed**.

Design consequences: for a workspace, either `add pnpm` there is NOT CHECKED, or the
resolution is `pnpm install --lockfile-only` after hiveguard edits the manifest (which D§9
refuses), or the node_modules in the temp copy is accepted (packages are downloaded and
linked, scripts do not run) — a decision for the amendment (P3).

---

## N4 — bun

Verdict: **confirmed**, with details.

| # | Command | Exit | Result |
|---|---|---|---|
| 1 | `bun add left-pad --lockfile-only --ignore-scripts` in the copy (text `bun.lock`) | 0 | changed: `bun.lock`, `package.json` only. No `node_modules`, no marker. `ms` stays 2.0.0; `scriptdep` (file dep, `hasInstallScript`) not run. `Saved bun.lock (4 packages)`. |
| 2 | workspace, from the root | 0 | root `bun.lock` + root `package.json` only; no `node_modules`. |
| 3 | workspace, from `packages/a` | 0 | root `bun.lock` + `packages/a/package.json` only; no lockfile in the member. |
| 4 | `bunfig.toml` `[install.scopes] "@hgbun" = "http://127.0.0.1:9/"`, spec `@hgbun/foo` | **1** | `error: ConnectionRefused downloading package manifest @hgbun/foo` (the configured host was used). |
| 5 | scope from `.npmrc` (`@hgscope`), spec `@hgscope/foo` | **1** | same `ConnectionRefused` — **bun reads `.npmrc` scopes too**. |
| 6 | unknown package | **1** | `error: GET https://registry.npmjs.org/hiveguard-nonexistent-pkg-zz9 - 404`. |
| 7 | project with **only `bun.lockb`** (made with `bunfig.toml` `[install] saveTextLockfile = false` and `bun install --lockfile-only`; **there is no `--save-binary-lockfile` switch** in bun 1.4.4), same add command, with and without that `bunfig.toml` | 0 | bun **keeps the binary format**: writes `bun.lockb` ("Saved bun.lockb (4 packages)"), and writes **no `bun.lock`**; manifest changed. The scanner cannot read it — the design's "stop when `bun.lockb` without `bun.lock`" is the right rule. |
| 8 | real `bun add left-pad` in `sub/deep` | 0 | lands in the project root (`bun.lock`, `package.json`, `node_modules`); nothing in `sub/deep`. |

Verdict lines: lock-only with `--ignore-scripts`, files written, no `node_modules`:
**confirmed**; workspaces: **confirmed**; `bunfig.toml` scoped registry: **confirmed**
(and `.npmrc` scopes also honoured); binary-lockfile project: **confirmed** (stays binary;
how to make one is **different in detail** — a `bunfig.toml` setting, not a switch);
sub-folder: **confirmed**. Exit code for an unknown package or a refused connection: 1.

---

## N5 — scanner counts, rule of D§5.1

Counting rule implemented as: npm `packages` entries (key not empty, not `link:true`);
pnpm keys of the top-level `packages:` block; yarn.lock entry blocks with a version and no
`workspace:` resolution; bun `packages` entries. Compared as sets of `name@version` with
`osv-scanner scan source --all-packages --format json -L <file>` (exit 0, no 403 seen). The
two `yarn.lock` pairs and the workspace ones are the **real lockfiles saved by P2 (Docker
probes)**, not hand-written.

| Lockfile | Rule count | Scanner count | Differences |
|---|---|---|---|
| npm, left-pad | 1 | 1 | none |
| npm, express | 65 | 65 | none |
| pnpm, left-pad | 1 | 1 | none |
| pnpm, express | 65 | 65 | none |
| bun, left-pad | 1 | 1 | none |
| bun, express | 65 | 65 | none |
| yarn 1, left-pad | 1 | 1 | none |
| yarn 1, express | 66 | 66 | none |
| yarn 4, left-pad | 1 | 1 | none |
| yarn 4, express | 69 | 69 | none |
| **yarn 1, workspace express** | **67** | **66** | the alias entry `"b-dep-none@npm:left-pad@1.1.0"`: the rule counts it as `b-dep-none@1.1.0`; the scanner lists only the real package. **Rule count exceeds the scanner's** |
| yarn 4, workspace (is-odd) | 3 | 5 | scanner also lists the two members as `a@0.0.0-use.local`, `b@0.0.0-use.local`; the rule excludes them (fine: scanner ≥ rule) |
| npm workspace (`-w`) | 5 | 5 | members appear as `member-a@1.0.0`, `member-b@1.0.0`; the file dep is a normal entry |
| pnpm workspace | 3 | 3 | members **do not appear** (they are `importers`, not `packages`); the `file:` dep appears as `scriptdep@file:scriptdep` |
| bun workspace | 5 | 5 | members appear as `member-a@workspace:packages/a`; the file dep appears as `scriptdep@` (empty version; my name is `scriptdep@file:scriptdep`, same entry) |

Baseline and new file of the same name in two folders, one run
(`-L lp/pnpm/pnpm-lock.yaml -L ex/pnpm/pnpm-lock.yaml`): exit 0, **two separate
`results[]`** with distinct `source.path` and their own package lists (65 and 1), nothing
merged (fixture `osv-pnpm-two-same-name-lockfiles.json`). Excerpt:
`{"source":{"path":"$TMP/n5/ex/pnpm/pnpm-lock.yaml","type":"lockfile"},"packages":[{"package":{"name":"accepts","version":"2.0.0","ecosystem":"npm","purl":"pkg:npm/accepts@2.0.0"}}, …]}`.

Verdict: **confirmed** for npm, pnpm, bun and for Yarn without aliases and without
workspaces; **different in detail** for `yarn.lock` that has `npm:` alias entries — the rule
over-counts by one per alias, so the minimum would exceed what the scanner lists and the
run would fail falsely; either alias entries (`"<name>@npm:<other>@…"` heads) are left out of
the count, or the Yarn minimum falls back to the number of named specs.
Workspace members: listed by the scanner for npm, bun, yarn 4; not listed for pnpm and
yarn 1 — in no case does that push the scanner's count below the rule's, except the yarn
alias case.

---

## Files written by this task

* this document;
* fixtures: `tests/fixtures/add-tree/` — `npm-leftpad.package-lock.json`,
  `npm-express.package-lock.json`, `npm-ws-leftpad.package-lock.json`,
  `pnpm-leftpad.pnpm-lock.yaml`, `pnpm-express.pnpm-lock.yaml`,
  `pnpm-ws-leftpad.pnpm-lock.yaml`, `bun-leftpad.bun.lock`, `bun-express.bun.lock`,
  `bun-ws-leftpad.bun.lock`, `osv-pnpm-two-same-name-lockfiles.json`.
* scratch only under the job's temp folder.
