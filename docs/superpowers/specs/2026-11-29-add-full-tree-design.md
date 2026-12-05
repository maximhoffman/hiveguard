# `hiveguard add`: the whole dependency tree for every manager — design

Status: fourth version, amended 2026-12-01 after the wave 0 probes (third version: commit
`0e1626a`; second: `fa98268`). The twenty facts the third version marked "to verify by
probe" have been run; section 9.2 records every verdict. Where a probe contradicted the
design, this version changes the design (0.1). Two results change what the user
experiences and are **open questions 8 and 9** (section 14), each with a recommendation
the plan is written for. Seven follow-up probes are named in 9.3, each with the task it
blocks. The maintainer's decisions D1–D7 are in sections 11 and 13.
**Amended 2026-12-01 (evening) after the review of task T11:** section 4.1 is rewritten —
see 0.0; seven more probes are named in 9.4 (wave 0c, plan task P8). The results of probe
P7 (N6, G2, C1, N7) are folded in the same pass — 0.0, second table. No new question for
the maintainer.
**Amended 2026-12-02 after probe round P8 (R1–R7):** stops of 4.1 lifted or kept per
manager, settings above the project copied instead of refused for Yarn and uv, an add
that changes nothing is checked against the lockfile the project has — 0.0, third
table; decisions in section 11. (Probe C2 was not run in that round; it was run in P9,
next paragraph.) No new question for the maintainer.
**Amended 2026-12-02 (second pass) after the second review of T11 and probe round P9
(S1–S5, C2):** the review's findings and the three interim stops it added are settled
from evidence — 0.0, fourth and fifth table; 4.1 gains stops 13 and 14 and the rule for
bun in a project without `bun.lock`; C2 is run and closed (5.7). Two optional probes are
named in 9.4 (S6, S7). No new question for the maintainer.
**Amended 2026-12-02 (third pass) after the build:** these parts are built (flow, gate,
project copy, and the resolvers for gem, go, npm and pnpm, uv, cargo, Composer, pip).
The task reviews added rules the earlier versions do not have; they are collected in
**section 15**, and every earlier paragraph they contradict is corrected in place and
marked "(amended 2026-12-02, see 15.x)". What the owner still has to decide is
**section 16**.
**Amended 2026-12-03 (fourth pass) after the final fix wave and the live Docker
waves:** Yarn (majors 1, 3, 4) and bun are built (15.5). The final wave added rules for
all four node managers (git switched off during every check, an after-scan of the
resulting lockfile, the archive-URL rule — 15.4), for the gate (`--no-resolve`, the
git-source refusal — 15.2), for the flow ("nothing to check" never installs — 15.1) and
for pip, gem, cargo, uv and go. Earlier paragraphs they contradict are corrected in
place and marked "(amended 2026-12-03, see 15.x)". Section 16 carries the live
evidence; all of it is Linux arm64 in Docker, none on macOS (16.13).
Tasks: `docs/superpowers/plans/2026-11-29-add-full-tree-plan.md`.
Baseline: branch `worktree-report-dependency-origin` at `3aef8ca` (the dependency-origin
build is committed; nothing in this design touches its files except `README.md` and
`CHANGELOG.md`).

## 0. What changed

### 0.0 Since the fourth version (the review of task T11, 2026-12-01)

The project copy (4.1, critical core D) was built and reviewed. The review found three
ways in which the check could answer for a tree nobody read, or refuse a common layout.
Section 4.1 is rewritten; 2.4, 5.1, 5.3, 5.7, 8, 9.4, 10 and 11 follow it.

| Fourth version | Now | Why (review finding) |
|---|---|---|
| hiveguard picks the project root: the highest folder with a manifest, a lockfile or a workspace file; the new lockfile is expected at that root | hiveguard copies the layout around the current folder and **observes which lockfile the manager wrote** (the settle step); the result is accepted only in the package folder or in a folder above it that declares a workspace | H1: a project nested in a repository whose top has its own manifest (`frontend/` with its own lockfile, no workspaces) — the old rule scanned the untouched top-level lockfile and could say "clean" |
| settings files and lockfiles copied from the root only | copied from **every** folder of the copy area, relative path kept | H1, M2: a nested project's lockfile and `.npmrc`, a member's `.yarnrc.yml`, a per-folder `.python-version` were left out |
| "a file above the project" stop: manifests, lockfiles, workspace files | also the manager's **settings files** above the copy area (user-level files in `$HOME` excepted); and the same test above hiveguard's own temp folder | H2: Yarn 2+ merges `.yarnrc.yml` from every parent folder; a private scope set there was lost and the package looked up publicly |
| Composer with the current folder = `$HOME`: "no project" | the current folder is tested directly, `$HOME` included | H3 |
| pnpm hook file stopped by its default names only | also when a copied `.npmrc` or `pnpm-workspace.yaml` names one (`pnpmfile`), and when the user's pnpm settings do (5.1) | M1: the check passes `--ignore-pnpmfile`, the install does not |
| a symbolic link named like a manifest, or a member folder that is a link, below the root: skipped silently | stops the run | M3: a member that vanishes gives a complete, different tree |
| uv: `dynamic` and `\u` escapes stop | also `\x`; and a `pyproject.toml` without a `[project]` table (with two stated exceptions) | M4 |
| Yarn `plugins:` looked for on the path from the current folder to the root | in every copied `.yarnrc.yml` | review: surviving mutation |
| after the run only the copied files of the real project are compared | also: no new lockfile or installed-packages folder may have appeared in the real project; and a run whose resolver skipped the settle step is refused | LOW; contract |
| — | an add after which no lockfile changed is "could not be checked" with a hint (section 11) | cross-check asked for by the review |

Adopted from the build as it stands (deviations the review found sound): an
`npm-shrinkwrap.json` takes precedence over `package-lock.json`; `$HOME` itself is never
part of the walk; the "above" stop also holds outside a project; a root settings, lock or
workspace file that is a symbolic link stops the run; `bun.lockb` has its own reason; a
`composer.lock` without packages gives no baseline.

**Probe P7, folded in the same pass** (`docs/audit/2026-12-01-add-tree-probes-P7.md`;
verdicts in 9.2):

| Fourth version | Now | Probe |
|---|---|---|
| pnpm: `--store-dir` keeps everything under the temp folder (to verify) | not enough: pnpm also wrote its metadata cache and a state file into the home folder. The pnpm run gets `XDG_CACHE_HOME` and `XDG_STATE_HOME` under `$TMP`; with them the whole-filesystem comparison was empty. Measured on Linux only — the workspace path stays "could not be checked" until T3 has repeated the listing on a Mac (5.1) | N6 |
| pnpm ignores `--lockfile-only` in a workspace | version dependent: 11.23.0 installs into the copy when `packages:` of `pnpm-workspace.yaml` matches a member; 11.29.0 only writes the lockfile. One command line serves both; the note line appears only when a `node_modules` appeared | N6 |
| Yarn 2 and 3 "could not be checked" until probed | **Yarn 3 is covered** (same line as 4; 3.8.7 wrote nothing outside the temp folder and ran nothing). **Yarn 2 is not and cannot be with this line**: its `yarn add` has no `--mode` — its own reason text | N7 |
| alias entries in a Yarn 4 lockfile: count rule to confirm | confirmed (2 against the scanner's 2) | N7 |
| gem: whether an installed, un-named dependency is on the list — not observed | it is, at its installed version, and Ruby's default gems too: `add gem` checks every gem the install would use. New where line (5.4); a finding on an already installed gem counts (section 11) | G2 |
| Composer: `$HOME/.subversion` created by `svn` is disclosed, not prevented | prevented: when that folder does not exist, the check hides `svn` from Composer for the resolution call; the folder appearing anyway ends the run (5.7). Whether Composer works the same with `svn` hidden is probe C2; until then a failure is "could not be checked" | C1 |

**Probe round P8, folded on 2026-12-02** (`docs/audit/2026-12-01-add-tree-probes-P8.md`;
verdicts in 9.2; versions: npm 10.9.9 and 11.21.3, pnpm 11.29.0 and 10.34.9, Yarn
1.22.22 and 4.19.0, bun 1.4.5, uv 0.13.10, Composer 2.8.12). The line followed: a
common layout is neither left unchecked without a word nor refused; what cannot be
checked says so and stops; never "clean" about a tree nobody read.

| After the T11 review | Now | Probe |
|---|---|---|
| a settings file above the copy area stops the run, for every manager | **npm, pnpm, bun: no stop** — they do not read `.npmrc` / `bunfig.toml` above a project. **Yarn and uv: the files are copied to the matching place above the copy** instead of stopping (`.yarnrc`, `.yarnrc.yml`, `.npmrc`; `uv.toml`) — they are read, and a repository with its registry settings one folder above the projects is ordinary. uv `.python-version` above: not read, no stop | R1 e, R2 c, R4; R3 b, R5 c |
| any manifest or lockfile above the copy area stops the run | npm, pnpm, bun: a `package.json` above that declares no workspace, and a lockfile beside it, are passed over (the stray `~/package.json`). Kept for a workspace above, for yarn and for uv | R1 a b, R2 a, R4 a; kept: R3 a-2, R5 c |
| uv: a `pyproject.toml` without a `[project]` table stops (two exceptions) | lifted: with `--no-build` uv refuses such a member or path source itself and starts nothing | R5 d |
| uv: `\x` stops "until probed" | stays, with `\u` and `\U`: uv decodes all three in a key. The `dynamic` stop stays | R5 e |
| symbolic links stop "until R6" | stay: every probed manager follows a linked member | R6 |
| npm: a `node_modules` folder without a manifest stops "from memory" | stays: npm does install there | R1 d |
| pnpm hook-file stops "may be lifted if the switch covers every route" | stay. The switch does cover every route, and that is why the check is safe; the install still runs the hook, so the tree would differ. The user-level routes of 5.1 are now the observed ones | R2 b |
| an add that changes no lockfile is "could not be checked" | when the manifest is unchanged too and the project has one lockfile of its own, **the lockfile the project has is scanned as it is**, with the named packages required, and the run says the add changes nothing. A workspace member in that situation, and a manifest that changed without a lockfile, stay "could not be checked", each with its reason | R7 |
| — | new stop 12: a project that tells bun (`bunfig.toml`, `save = false`) or Composer (`config.lock` false) to write no lockfile — both obey silently | R7 |
| npm: `yarn.lock` copied as a version hint "from memory" | confirmed, and npm rewrites that `yarn.lock`; it stays outside the settle comparison | R1 f |
| nested projects "supported" pending R1–R5 | observed for npm, pnpm, Yarn 1, bun, uv; Yarn 4 only when the nested project has its own `yarn.lock` (otherwise Yarn refuses, in the copy as in the folder) | R1–R5 |
| C2 "does not block T8" | C2 was not run. It is now **T8's first step**, in Docker, before the hiding of `svn` is built; until it is recorded, an installed `svn` without `~/.subversion` is "could not be checked" before Composer starts (5.7) — **superseded: C2 was run in P9, see the fifth table** | — |

**The second review of T11, folded on 2026-12-02** (accepted after fixes; the code
carries these, the text below now says the same):

| After P8 | Now | Finding |
|---|---|---|
| "declares a workspace" is the text `"workspaces"` in the manifest | a `package.json` that contains a backslash followed by `u` **also counts as declaring one**: its folder is a candidate and, above the project, it is never passed over (a key can be spelled `"workspaces"`) | M1 |
| stop 7 outside a project: looked for up to the boundary | up to `/`, the home folder included — npm walks that far | M2 |
| — | three states in which the manager starts from something the real folder has and the copy does not: another manager's lockfile (bun), installed packages without a lockfile (npm), pnpm `configDependencies`. Built as interim stops; **settled by P9**, next table | M3 |
| "the manifest is unchanged" ignores all white space | only white space **outside quoted strings** (a changed space inside a requirement is a change) | L1 |
| the settle step names the lockfile | it also records that file's checksum, and the "was not written" call compares it again: `internal: <path> in the copy changed after it was settled` | L2 |
| bun `save`, pnpm `pnpmfile` recognised as bare keys | also as quoted keys; a copied `.npmrc` / `pnpm-workspace.yaml` / `package.json` of a pnpm project with a backslash-`u` escape stops (`<file> writes text with escaped characters; the check cannot rule out that it names a pnpm hook file or configDependencies that way`) | L3 |
| — | the current folder inside a folder the copy does not enter (`node_modules`, `.git`, `.venv`) stops: `the project could not be copied: the current folder lies in <path>, which the check does not copy` | L4 |
| outside a project, an add that changes nothing: reason plus the hint "if everything you named is already in the project…" | the reason alone — there is no project the hint could speak of | ruling |

**Probe round P9, folded on 2026-12-02** (`docs/audit/2026-12-02-add-tree-probes-P9.md`;
verdicts in 9.2; npm 10.9.9, pnpm 11.29.0 / 12.25.1 / 9.15.0 / 8.15.9, bun 1.4.5,
corepack 0.36.0, Composer 2.8.12 with Subversion 1.14.5). Each probe asked: does the
copy resolve the same tree as the real folder?

| After the second review | Now | Probe |
|---|---|---|
| bun, no `bun.lock`, another manager's lockfile in the folder: interim stop | **copied.** bun converts `package-lock.json`, `pnpm-lock.yaml` and `yarn.lock` and keeps their pins; the copy now holds them, bun writes a new `bun.lock`, and the single converted lockfile is the "before" of the add (4.1, "bun in a project without `bun.lock`"). One narrow stop stays: a `pnpm-workspace.yaml` beside that `pnpm-lock.yaml` | S1 |
| npm, `node_modules` and no lockfile in any candidate folder: interim stop | **the stop stays, and is narrowed to where it is true**: only where npm *creates* the lockfile. A workspace member with its own `node_modules` under a root that has a lockfile is no longer refused. New stop 13, with a hint that names the way out. pnpm is put under the same rule from memory until probe S6 | S2 |
| pnpm `configDependencies`: interim stop | **the stop stays, for good** (stop 6): the install loads their hook file, the check must not; and even with the switch the package is fetched from the registry the project names and unpacked into the copy | S3 |
| a `package.json` above the project without `workspaces` is passed over for npm, pnpm, bun | **pnpm: not when it has a `packageManager` entry** and no manifest between the current folder and the copy top has one — corepack takes the pnpm version from it. Stops with its own reason and hint (stop 1). npm and bun: unchanged | S4 |
| — | **bun reads `.env`.** New stop 14: the run stops only when a `.env` file sets a `BUN_CONFIG_…` / `NPM_CONFIG_…` variable or a variable the project's `bunfig.toml` / `.npmrc` uses. `.env` files are never copied; a project whose `.env` holds only its application's settings is checked as before | S5 |
| Composer: fail-closed stop until C2 | C2 holds: `svn` is hidden from Composer whenever `~/.subversion` is missing **or incomplete**; the fail-closed stop is gone (5.7) | C2 |

### 0.1 Since the third version (the wave 0 probes of 2026-12-01)

Probe documents: `docs/audit/2026-12-01-add-tree-probes-P1.md` (host), `-P2.md` (Docker),
`-P4.md` (node), `-P5.md` (python). Verdict per probe: section 9.2.

| Third version | This version | Probe |
|---|---|---|
| pip: every argument passed through to the dry run; a local folder, file or URL recognised afterwards from the report | **hiveguard reads every pip argument before pip starts.** A local path, an archive, a URL or version-control address, `-e`, and the same inside requirement and constraint files end the run as "could not be checked", naming the argument. pip moves from "pass everything through" to a short list of understood flags (5.2). **Open question 8** | V1 contradicted in part: with prebuilt-only, pip still ran the build code of a local folder and of a local archive |
| pip's message: the last stderr line | the last line that starts with `ERROR:` (pip prints an upgrade notice after it) | V1 |
| `uv add`: "with `--no-build` uv refuses a project whose own metadata must be built" | uv does **not** refuse: it starts the project's build backend. hiveguard stops before uv starts when a copied `pyproject.toml` declares `dynamic` (4.1, 5.3) | U1 contradicted in part |
| `uv add`: versions the lockfile pins stay | they stay, **except for a package named in the add**: uv replaces the project's own requirement for it. The gate already counts it (a named package always counts; a changed version is new) — now said and tested | U1 |
| lockfile counts: to be compared with the scanner, an equality expected | every count is a **floor**, fixed per lockfile; the scanner may list more (the project itself, workspace members). `yarn.lock`: alias entries are left out of the count | N5, U2, V4 |
| the scanner is called the same way for every lockfile; a clean tree exits 0 | for a `go.mod` the gate adds `--no-call-analysis=go`: without it a clean Go tree written by the check exits 127 | V5(d) contradicted |
| D3: one dim line with the number of advisories in the Go standard library | the scanner does not list the standard library at all for the files the check writes. The count line stays for the case that it does; otherwise `add go` prints that the toolchain is not covered (2.4, 5.6, section 11) | V5(d) |
| go mode B: workspace test by `go env GOWORK` inside the check; main-module target recognised from Go's message | `GOWORK` read in the user's own environment, `off` counts as empty; a target of the project's own module is recognised by comparing with the module path before Go runs; a local `replace` by its empty version | V6 different in detail |
| gem: one header, an already installed gem is not on the list, "already installed packages were not checked" | one header **per named gem** with repeated lines; a named gem is listed even when installed. No "nothing to check" for gem; lines are de-duplicated; a new where line that claims only what was observed (5.4) | V7a, V7b different in detail |
| Composer: copy of the two files always resolves; nothing written outside the temp folder; a vulnerable pin resolves; global configuration in one folder | a project with a local `path` repository is stopped before Composer runs; `$HOME/.subversion` is named as a write outside the temp folder; Composer ≥ 2.9 refuses a vulnerable version itself and the check does **not** lift that (the install would not either); three places for the global configuration, and any global setting that can change resolution stops the run (5.7) | V8, V9, V11 |
| pnpm: `add --lockfile-only` writes two files, always; the workspace root refuses without `-w` | outside a workspace: confirmed. **Inside a workspace pnpm ignores the switch and installs into the temp copy** (packages downloaded and linked, no script). **Open question 9**; the root is not refused on pnpm 11 | N2 contradicted in part |
| Yarn 2 and later with four settings writes only into the temp folders; `-W` for both generations | six settings (two more keep Yarn's own archive and metadata folders inside the temp folder); verified for Yarn 4 only — Yarn 2 and 3 are "could not be checked" until probed; `-W` is a Yarn 1 flag only | N3 contradicted in part |
| the Yarn generation check: one sentence of 5.1 | **critical core E**, together with the pip argument reader: the two places where a wrong decision makes the check itself run a package's code (section 8) | N3 (the newer-line command under Yarn 1 performed a real install), V1 |
| nothing about the bumblebee guard during resolution | 6.1: the check does not pass through the guard, the install does; what the README says | P4, V4 |
| twenty facts to verify | twenty verdicts (9.2); seven follow-up probes (9.3) | — |

### 0.2 Since the second version (the maintainer's answers of 2026-12-01)

| Second version (`fa98268`) | This version | Why |
|---|---|---|
| npm, pnpm, yarn and bun resolved **by npm in an empty folder**, also when the install goes into a project; the output admitted it; the fix was left to the next build | **Each of the four resolves with itself, in a throwaway copy of the current project** (manifests, lockfile, registry settings — 4.1, 5.1); outside a project in an empty throwaway project, said in the output | Decision D5, against the earlier recommendation: it was the last place where `add` could say "clean" about versions that will not be installed |
| `add pip` used the `python3` hiveguard finds first, not an activated virtual environment (audit P16) | `add pip` checks and installs with **the Python the user's `pip` would write to** (active virtual environment first); the output names it | D5 |
| `add uv` = `uv tool install` only | the same, plus a **project form** `add uv add <package>` resolved in a copy of the uv project (5.3) — subject to open question 7 | D5 ("uv where applicable") |
| "Count only what this add brings or changes" applied to Composer | It applies to **every manager that resolves in a project copy**; the packages the user named always count | D1 |
| Six open questions | Six decisions (section 11); one new question (section 13) | answers of 2026-12-01 |
| gem / pip: "packages already there are not re-checked" | The line reads "already installed packages were not checked"; the regular scan of what is installed outside projects is named as separate future work (section 12) | D2 |
| Critical core: gate, outcome decision, three transfers | plus **D — project detection and copy** (section 8) | D5 puts the project copy and the baseline split on the main path of the maintainer's main ecosystems |
| Ten facts to verify by probe | Twenty (section 9): one group per manager that now resolves in a project copy | D5 |
| `add yarn` worked without yarn installed (npm resolved for it) | `add yarn` without yarn is "could not be checked: yarn is not installed" | a consequence of D5: the manager that installs is the one that resolves |

Rows of this table that 0.1 has since changed: the gem / pip line (gem has its own
wording now), "twenty facts" (run), the uv project form (decided: D7).

### 0.3 Since the first version (2026-11-29), and why

Kept from the second version. "Decision 1–5" in this table are the maintainer's
decisions after the audit of 2026-11-30, not D1–D6 of section 11. The row on where
Composer and Go resolve now also describes npm, pnpm, yarn, bun and uv (0.2).

| First version (2026-11-29) | This version | Why |
|---|---|---|
| Tree check for cargo, go, gem; Composer deferred; `go` without a version left as a name-only check | **Every manager gets a tree check**: npm, pnpm, yarn, bun, pip, uv, gem, cargo, go (with and without a version), Composer | Maintainer's decision 1. The Docker probes of 2026-11-30 showed Composer is solvable (tree in 3 s, no archives downloaded). |
| Three coverage states: tree / top-level only / not checked. "Top-level only" installed after a yellow line | **Three outcomes: checked and clean / findings / could not be checked.** The name-only lookup of a single package is removed entirely | Decision 4. A name-only answer is not a check of what gets installed; it was also the source of two confirmed defects (a refused request read as "no records", `name@version` sent as the name). |
| "Not checked" stops, overridable with `--force` | "Could not be checked" stops; the only way past it is a new, narrow `--allow-unchecked`. `--force` keeps its one meaning (install despite a malicious or critical finding) and does **not** unlock an unchecked install | Decision 4. One flag for both would make the override a habit that one day lets a real finding through. |
| Partial knowledge ("tree with a note") downgraded the verdict to a warning and installed | Partial knowledge is "could not be checked" | Decision 4: never a false "clean"; a tree of which a part is known to be missing is not a checked tree. |
| Composer and Go without a version: resolve the bare package, or not at all | Inside a project: resolve in a throwaway **copy** of the project. Outside: resolve in an empty throwaway project and say so | Decision 2; probe 4 (monolog 3.13.0 in an empty folder, 2.11.1 in the project). |
| Composer safety "documented, not observed" | Scripts and plugins off, empty Composer home, metadata only, nothing written to the real project — taken from the Docker probes | Decision 3; probes 1, 3, 4, 5. |
| Only the first argument was the package; the rest went to the installer unchecked | Every named package is checked; an argument the check does not understand stops the run | Decision 5; audit finding A5 (probe P05). |
| pip / uv build-code execution listed as "found on the way" | Resolution from prebuilt packages only; a source-only package is "could not be checked" | Decision 5; probe P06 (`setup.py ran` under both commands). |
| `add composer` had no install step | It has one | Decision 5; probe P17. |
| A failed scan fell back to the name lookup | A refused request is retried twice, then "could not be checked" | The service refuses this machine intermittently (HTTP 403); the same request passes on a second or third try (audit, decision 3). |

## 1. Answer first

`hiveguard add <manager> <packages…>` will work the same way for all ten managers:

1. the manager's **own resolver** computes what would be installed, without installing and
   without running code that comes with the candidate packages;
2. that tree goes to the scanner, and a **gate** decides whether the scanner really
   answered for the whole tree;
3. the run ends in exactly one of three outcomes — **checked and clean**, **findings**, or
   **could not be checked** — and only the first two can lead to an install without an
   override.

Where the install goes into a project (npm, pnpm, yarn, bun, the uv project form,
Composer, `go` without a version), the tree is resolved in a **throwaway copy of that
project**, so the versions checked are the ones the project's own constraints select.
Only what this add brings or changes can stop it; findings the project already had are
shown in one line (decision D1).

The gate, the outcome decision, the three hand-written transfers, the project copy and
the two "no code during the check" decisions (which Yarn is running; which pip arguments
are local) are the critical core (section 8). Everything else can fail only in the safe
direction, because the gate cross-checks what the resolvers hand over.

What is not solved by this build and is said in the output instead of being hidden:
pip checks what the install would add or upgrade, not packages already installed
(decision D2; the follow-up is section 12); gem checks the list RubyGems prints for the
install (5.4); the limits of section 10.

## 2. Rules that hold for every manager

### 2.1 Three outcomes

| Outcome | When | What happens |
|---|---|---|
| **checked and clean** | the tree was resolved, the gate accepted the scanner's answer, no findings | install |
| **findings** | the same, with findings | unchanged policy: a malicious-package record (`MAL-`) or a critical one (CVSS ≥ 9) stops the install unless `--force`; anything else prints a warning and installs |
| **could not be checked** | anything else: manager missing, resolver failed, arguments the check does not understand, the scanner or the service did not answer for the whole tree, time limit | **stop, nothing installed**; `--allow-unchecked` is the only way to install |

There is no fourth state. A run in which nothing would be installed (pip: everything is
already present) prints that fact and ends without a "clean" line (2.6).

### 2.2 Flags and exit codes

| Flag | Meaning |
|---|---|
| `--check-only` | run the check, print the outcome, never install. The exit code is the outcome's, whatever other flags are present |
| `--force` | install despite a malicious or critical **finding**. No effect on "could not be checked" |
| `--allow-unchecked` | install although the check **could not run**. No effect on findings: it is ignored when the tree was checked |

| Exit | Meaning |
|---|---|
| 0 | checked (clean, or findings below the stop line, or a stop overridden by its own flag) and, without `--check-only`, installed |
| 1 | stopped: malicious or critical finding |
| 2 | usage error (no package, mixed forms that cannot be one command) |
| 3 | stopped: could not be checked |
| 4 | the check passed but the manager's install command failed (its own exit code is printed) |

With `--check-only`: 0 for clean and for warn-level findings, 1 for a stopping finding,
3 for "could not be checked" — also when `--force` / `--allow-unchecked` are present.

(amended 2026-12-02, see 15.1) Two more exit codes exist as built: 128 + the signal
number when the run is interrupted (2.4), and 126 inside `✖ install failed` when the
first word of the install command is not a program. An outcome the flow does not know
is "could not be checked" (exit 3) and never installs, also under `--allow-unchecked`.

### 2.3 Arguments: every package is checked, nothing passes unread

Today `ARGS[1]` is "the package" and the rest goes to the installer (probe P05:
`add npm a b` checks `a`, installs both; `add pip -r reqs.txt` checks a package called
`-r`). New rule, one of two forms per manager:

- **Same command with the manager's no-install switch** (gem): the check runs the
  manager's install command with *all* the user's arguments plus the switch. Several
  packages and version flags are honoured by construction, because the resolver that
  reads them is the one that will install. (amended 2026-12-02, see 15.8) As built,
  gem's arguments are no longer passed unread: hiveguard reads every option against
  a table of `gem install` options first, refuses the ones that would make the check
  install or read local files, and refuses an option it does not know.
- **Allowlist** (npm, pnpm, yarn, bun, pip, uv, cargo, go, Composer — where the check has
  to run in a throwaway folder or write a manifest, or, for pip, where an argument can
  make the manager run a package's code before anything is checked — probe V1): every
  argument is either a package spec in a form the check covers, or a flag from a short
  per-manager list (section 5). pip still runs its own install command with the user's
  arguments plus the dry-run switch; the difference from the third version is that
  hiveguard understands each argument first. **Any other
  argument ends the run as "could not be checked"**:
  `'--foo' is not understood by the check (npm)`. Because unknown flags stop, a word that
  does not start with `-` is always a package or the value of a known flag — there is no
  guessing.

Several packages are one run with one outcome. The install happens only if the whole run
is checked (or overridden).

### 2.4 Output lines (exact; tests assert them without colour codes)

    hiveguard add: checking <packages, comma-separated> (<manager>) before installing
    resolving the dependency tree without installing (<manager>; can take a few minutes)…
    <where line — per manager, section 5>
    <note lines, dim, optional — section 5>
    this project has no <lockfile>: every package in the tree counts, not only what this add brings
    tree checked: <N> packages (<manager>)
      <TAG>  <name>@<version>   <advisory ids>            one row per package with findings
    already in your project and unchanged by this add: <n> packages with known vulnerabilities — not counted here, see the daily report (or run: hiveguard scan)
    your Go toolchain has <n> known advisories — update Go (not counted here)
    the Go toolchain itself (<go version>) is not covered by this check

**The order is the one above, as built (T2, 2026-12-02):** the where line, the notes
and the no-lockfile line are printed before the scan starts, because they say what is
about to be checked and stay on the screen when the scan then fails; the count line
comes after the gate has accepted the scanner's answer, then the finding rows, then the
dim "already in your project" and Go lines, then an empty line and the outcome. A
resolver may replace the count line as a whole (cargo, 5.5); `<go version>` is what the
Go resolver read from `go version`, or the words `version unknown`.

The "already in your project" line and the two Go lines are dim and never change the
outcome or the exit code (decisions D1, D3). Exactly one of the Go lines is printed for
every `add go`: the first when the scanner lists the standard library, the second when
it does not — which is what probe V5(d) saw for every file the check writes (5.6).

Outcome lines:

    ✓ checked and clean — no known vulnerabilities in the tree
    ⚠ findings: <n> known vulnerabilities in <p> packages (high: <h>), none critical — proceeding
    ✖ findings: critical (CVSS≥9): <n> — install stopped. Override deliberately with --force
    ✖ findings: MALICIOUS packages (MAL): <n> — install stopped. Override deliberately with --force
    ✖ NOT CHECKED — <reason>
      <hint, optional, one line>
    Nothing was installed. To install without this check, repeat the command with --allow-unchecked

Override and end lines:

    --force: installing despite the findings above
    --force does not apply: it overrides findings, not a check that could not run
    ⚠ --allow-unchecked: installing WITHOUT a vulnerability check
    --check-only: skipping install
    → installing: <the exact command>
    ✖ install failed (<command> exit <N>)
    the vulnerability service refused the request (HTTP <code>) — retrying (<k> of <N>)…
    the vulnerability service (OSV) could not be reached — retrying (<k> of <N>)…
    nothing to check: <text from the resolver> — nothing was installed

(amended 2026-12-03, see 15.1 F9: the "nothing to check" line ends with `— nothing was
installed`, and no install line follows it.)
(amended 2026-12-02, see 15.2: the retry line has two forms and carries the real HTTP
code.)

**Lines printed outside the outcome decision** (as built by T2 and its fix wave,
2026-12-02; texts exact). The decision function prints every line above; these are the
ends it cannot reach, and each of them is still exactly one of "not checked, nothing
installed" or "install failed" — never silence:

    ✖ NOT CHECKED — hiveguard add was interrupted
    Nothing was installed.

Ctrl-C, a terminate or a hang-up signal before the install step: the manager and the
scanner started by the check are stopped, the temp folder is removed, exit code 128 +
the signal number (130, 143, 129). During the install step nothing is added: the
manager's own output is the last word, the exit code is the same.

    ✖ NOT CHECKED — internal: hiveguard add stopped unexpectedly
    Nothing was installed.

The run ended before an outcome was printed, or a resolver or helper ended it on its
own (exit 3). The same stop during the install step cannot say "nothing was installed":

    ✖ install failed (hiveguard add stopped during the install step)

(exit 4). When the outcome allows an install and there is no command to run:

    ✖ install failed (no install command)

(exit 4; an internal fault — a resolver that returns "checked" without an install
command is refused earlier as `internal: the resolver gave no install command`). When
"could not be checked" meets `--allow-unchecked` and the request never got as far as an
install command (unknown situation before the arguments were read, no Python for pip):

    --allow-unchecked does not apply: there is no install command for this request
    Nothing was installed.

(exit 3). And in the install step, right after `→ installing: …`, dim:

    bumblebee guard not found — installing without it

printed when the guard file is absent or cannot be loaded (6.1); the install then runs
unguarded and says so. Internal reasons the flow itself gives (all "could not be
checked", exit 3): `internal: no resolver for <manager>`, `internal: the resolver's plan
failed (exit <N>)`, `internal: the resolver gave no install command`, `internal: the
resolver failed (exit <N>)`, `internal: the <manager> resolver reported nothing to
check`, `internal: the resolver did not confirm where the lockfile was written`,
`internal: the install command does not start with <manager>` (npm, pnpm, yarn, bun —
a command that starts with a path or a wrapper would run around the guard; with it
`--allow-unchecked` has no command either), `internal: the gate gave no package count`,
`internal: the gate counted no packages in the tree`.
(amended 2026-12-02, see 15.1) As built the flow gives these as well: `internal: the
current folder could not be read`, `internal: the temporary folder could not be made`,
`internal: the temporary folder is not private to you`, `internal: the resolver
reported nothing to check without saying why`, `internal: the gate's answer could not
be read`, `internal: a step failed without a reason`, `internal: unknown outcome
'<state>'`, `internal: no reason was given`, and the three tamper reasons of 15.1:
`internal: the resolver or a helper tried to replace a part of hiveguard`, `internal:
the resolver or a helper replaced hiveguard's cleanup of its temp folder`, `internal:
the resolver replaced a function of the gate or the project helper`. After a tamper
reason there is no install command, so `--allow-unchecked` does not apply.

**Usage and where hiveguard's flags go.** A usage error (exit 2) prints on stderr:

    usage: hiveguard add [--check-only] [--force] [--allow-unchecked] <manager> <package…> [manager flags]
    managers: npm pnpm yarn bun pip uv gem cargo go composer
    hiveguard's own flags go before the first package; everything after it goes to the manager
    <message, optional: `no package given`, `unknown manager: '<x>'`, a resolver's own>

`--help` carries the same rule with the two examples: hiveguard's own flags are read
only before the manager name or right after it, before the first package.
`hiveguard add npm --force left-pad` — `--force` is hiveguard's.
`hiveguard add npm left-pad --force` — `--force` goes to npm (and is then an argument
the check must understand, 2.3; for npm it is not on the list, so the run is "could not
be checked" rather than a silent override).

Reasons are one line, concrete, and carry the tool's own message. The complete list:

| Situation | Reason text |
|---|---|
| manager not on `PATH` | `<manager> is not installed` |
| argument not understood | `'<arg>' is not understood by the check (<manager>)` |
| spec in a form that is not covered | `'<spec>' is not a registry package (git, URL, file and alias installs are not covered)` and the per-manager variants of section 5 |
| resolver failed | `<manager> could not resolve the tree (exit <N>): <its message, cut at 200 chars>` |
| time limit | `resolving took longer than <S>s` / `the scan took longer than <S>s` |
| service refused, after retries | `the vulnerability service (OSV) refused the request: HTTP 403 Forbidden (<k> attempts)`; for another code `… refused the request: HTTP <code> (<k> attempts)` (amended 2026-12-02, see 15.2) |
| service unreachable | `the vulnerability service (OSV) could not be reached: <first error line>` |
| scanner failed otherwise | `the scanner could not check the tree (exit <N>): <first error line>`; when nothing usable was printed the message part is `the scanner printed nothing` or `the scanner's output is not a scan result`; when the answer names a file the gate did not hand over, `it listed a file it was not given (<path>)` (amended 2026-12-02, see 15.2) |
| scanner listed too little | `the scanner read fewer packages than were resolved (<X> of <Y>)` |
| named package not in the scanner's list | `the scanner did not see '<name>' in the resolved tree` |
| exit code and output disagree | `the scanner's exit code and its output disagree (exit <N>, <M> packages with findings)` |
| scanner or jq missing | `osv-scanner is not installed (brew install osv-scanner)` / `jq is not installed` |
| project copy refused (4.1, stops 1–12) | `a <file> above the project (<path>) may change what gets installed; not covered` (also `above this folder`, `above hiveguard's temporary folder`, `in <folder> … no project here to copy it with`) / `this project changes resolution with <file>; the check does not run project code` / `this project names a pnpm hook file in <file> (pnpmfile); …` / `a node_modules folder without a package.json (<path>) may make npm install there instead of in this project; not covered` / `this project's lockfile is the binary bun.lockb, …` / `the project has more than 2000 <manifest> files; not covered` / `the project could not be copied: <message>` (also `… is a symbolic link or lies behind one`) / the content stops of 4.1 (uv `dynamic`, escaped characters; Composer `path` repository) / `this project tells <manager> not to write a lockfile (<where>); the check has no tree to read` (bun, Composer) |
| the manager's result does not fit (4.1, settle step) | `<manager> reported success but did not change a lockfile; there is no tree from this add to check` / `<manager> changed <manifest> and wrote no lockfile; the check cannot tell what this add would install` / `<manager> changed more than one lockfile (<a>, <b>); the check cannot tell which tree gets installed` / `<manager> wrote its lockfile to <path>, not where this folder's project keeps it; the check cannot tell which project the package goes into` |
| project copy refused — added after the second review and P9 (4.1) | `a package.json above the project (<path>) names the package manager for this folder ("packageManager"); the check's copy would not see it; not covered` / `this project loads configuration dependencies in <file> (configDependencies); the check does not run project code` / `<file> writes text with escaped characters; the check cannot rule out that it names a pnpm hook file or configDependencies that way` / `this project has installed packages (<path>/node_modules) and no <lockfile>; <manager> would start from the installed versions, which the check does not copy` / `bun would read <NAME> from <file> when it resolves; the check never copies .env files` / `a pnpm workspace (<path>/pnpm-workspace.yaml) without a bun.lock: bun would convert it, and the check does not copy that file; not covered` / `the project could not be copied: the current folder lies in <path>, which the check does not copy` / `internal: <path> in the copy changed after it was settled` |
| the real project changed during the check | `internal: <file> in your project changed during the check` / `internal: <path> appeared in your project during the check` |
| a manager installed where it should only resolve (5.1) | `internal: <manager> installed packages into the copy instead of only resolving` |
| pip argument that would run code (5.2) | `'<arg>' is a local path, archive or URL: pip runs its build code before anything can be checked` — inside a file: `'<line>' in <file> is a local path, …` |

HTML in a scanner error (the refusal page) is cut at the first `<`.

**"The tool's own message" is never "the last line" without a filter.** The probes found
three tools whose last line is not the error: pip prints an upgrade notice after its
`ERROR:` line (V1), Composer prints the whole usage line of `require` after an internal
error (V8), pnpm reports a missing file as `[ENOENT] …` without its usual prefix (N2).
Each manager's rule in section 5 therefore names the lines it looks for first; the last
non-empty line is the fallback only, and never a line that starts with the command's own
usage text.

The exit code in `✖ install failed (<command> exit <N>)` is the one the install step
returned. When the bumblebee guard is in effect for that step (6.1) it is the guard's:
the guard reports every failed install as exit 1.

### 2.5 Time limit and retries

Every resolver call and every scan runs under a limit (default 300 s,
`HIVEGUARD_ADD_TIMEOUT`), implemented with the bounded-run helper verified under bash 3.2
in the first design session (background process, one-second poll, kill parent then
children, exit 124).

A scan that ends with a service-looking error (stderr matches `403`, `429`, `50x`,
`Forbidden`, `rpc error`, `connection`, `dial tcp`, `no such host`) is
repeated: at most three attempts, pauses 5 s and 15 s
(`HIVEGUARD_ADD_RETRY_PAUSES`, tests set `0 0`). Any other failure is not retried.
(amended 2026-12-02, see 15.2; corrected 2026-12-03, see 15.2 G4) A line that ends in
`i/o timeout` is recognised as a service error and retried, as the code stands on
2026-12-03. `net/http: TLS handshake timeout` is still not recognised: the run ends
"could not be checked" at once, without the two repeats. It fails closed. An invalid `HIVEGUARD_ADD_TIMEOUT` falls back to 300.
The offline-database fallback stays out (audit wave 2).

### 2.6 "Nothing to check"

When the manager says the command would install nothing (everything already present), the
run prints `nothing to check: <resolver text> — nothing was installed`, prints **no**
outcome line, and ends with exit 0 **without starting the install**, under any flag
(amended 2026-12-03, see 15.1 F9; before: "proceeds to the (no-op) install"). It is not
called clean, because nothing was looked up.
This happens for **pip only**: its report has an empty `install` list when everything
named is satisfied (V2, confirmed). gem never reports an empty list for a named gem — it
lists the gem even when that exact version is installed (V7a, V7b) — so for gem an
output without a gem line is "could not be checked" (5.4).
The project-copy managers never print it either (R7, 4.1): when an add changes nothing
in a project, the lockfile the project has is scanned and the run ends in one of the
three outcomes with the line `this add changes nothing: …`, or it is "could not be
checked". "Nothing to check" is said only where nothing was scanned and nothing will
be installed.

## 3. The gate (all managers)

The scanner is called once per run:

    osv-scanner scan source --all-packages --format json --config <the gate's own empty file> --no-resolve [--no-call-analysis=go] -L <lock> [-L <lock> …]

with stdout and stderr captured to files — stderr is never discarded.
(amended 2026-12-03, see 15.2 G5 and G6: `--no-resolve` is part of the call, and an
answer that lists a counted package as a git source is refused.)
(amended 2026-12-02, see 15.2: the `--config` word, the "a filter was applied" stop, the
"file it was not given" stop and the two stricter baseline rules are additions of the
build.)
`--no-call-analysis=go` is added by the gate itself, exactly when one of the lockfiles is
named `go.mod` (the resolvers cannot pass scanner flags). Reason, probe V5(d): for a
`go.mod` the scanner also tries to analyse which vulnerable functions are called; in the
check's folders there is no source, the analysis fails, and a tree **without** findings
then exits 127 with valid JSON — rule 1 below would reject every clean Go tree. With the
flag the same files exit 0 / 1 and list every module; advisories are reported whether or
not the code calls them, which is the stricter reading. The value is required: a bare
`--no-call-analysis` swallowed the next flag in the probe.

Each resolver hands
over, per lockfile: the path, the **minimum number of distinct `name@version`** the
scanner must list for it, and optionally a **baseline** lockfile (the project before the
add). For the run: the **names that must be listed** (the packages the user asked for,
where the resolver knows them) and the names to skip (hiveguard's own temp package, Go's
`stdlib`).

The answer is accepted only if **all** hold:

1. exit code is 0 or 1;
2. stdout is JSON with a `results` array;
3. for every new lockfile the scanner lists at least the declared minimum of distinct
   `name@version` under that `source.path` (paths compared after `pwd -P`; a minimum
   below 1 is an internal error and fails the gate). A baseline has no floor: a baseline
   of which the scanner read too little makes *more* packages count as new — the error
   is in the safe direction. A baseline for which the scanner lists nothing (a lockfile
   of a project that has no dependency yet) is treated as no baseline: every package
   counts. V5(f): next to another lockfile such a file simply has no `results[]` entry
   and no error line; scanned alone it would exit 128 with empty output, which cannot
   happen here because a new lockfile is always in the same call. The minimum is a
   **floor, never an equality**: the scanner also lists the project itself and workspace
   members for some lockfiles (N5, U2), so it may list more than the resolver counted;
4. every required name is listed for a new lockfile (compared with the resolver's folding
   rule: `exact`, `lower`, `cargo` — case-insensitive with `-`/`_` folded — or `pep503` —
   lower case with runs of `-`, `_`, `.` folded);
5. stderr contains no extraction or query error line (`Error during`, `failed to query`,
   `failed to resolve path`, `extraction failed`, `client error`, `rpc error`). V5(a): a
   normal clean run and a normal findings run print three lines and none of these;
6. exit code and content agree: exit 1 has at least one package with findings, exit 0 has
   none.

Anything else is "could not be checked" with the reason from 2.4 (after the retries of
2.5 where they apply).

What the probes add to these rules (V5): **one unusable lockfile voids the whole call** —
a missing path, an unreadable file or a file that is not valid each gave exit 127 and an
**empty** stdout, also when another `-L` in the same call was fine. So a partial answer
does not exist; rule 1 rejects all three, and the reason line is the first stderr line
that matches a rule 5 pattern, else the first non-empty one. Exit 127 is therefore not
"the service refused": the retry of 2.5 is decided by the stderr text only, as designed.
A lockfile with no package, scanned alone, exits 128 with `No package sources found` —
also rejected by rule 1.

**What the scanner lists besides registry packages (N5, U2), and why it does not disturb
the split.** For `package-lock.json`, `bun.lock` and a Yarn 4 `yarn.lock` the scanner
lists workspace members as packages (`member-a@1.0.0`, `a@0.0.0-use.local`); for
`uv.lock` it lists a project that is installed in editable form and workspace members;
for `pnpm-lock.yaml` and a Yarn 1 `yarn.lock` it lists no member. These entries are the
same in the baseline and in the new lockfile, so they never count as "brought by this
add". In a project **without** a lockfile they count like everything else; a member whose
name and version happen to equal a published vulnerable package would then show a finding
that is not real — an error in the safe direction, named in section 10. They are not
skipped by name: skipping a name would also hide a real package of that name.

**New versus already in the project (decision D1; every manager that hands over a
baseline: npm, pnpm, yarn, bun, the uv project form, Composer).** With a baseline, a
package counts toward the outcome if

- its `name@version` is listed for the new lockfile and **not** for the baseline (brought
  or changed by this add), **or**
- its name is one of the required names — a package the user named always counts, also
  when the project already had it at the same version. Asking to add a package and being
  told nothing about it would be a false "clean" about the one thing that was asked.

Both lists are taken from the scanner's own output, so no version normalisation is
written by hand. Findings on all other packages present in both are counted into the one
"already in your project" line and never stop the add. Without a baseline every package
counts and the output says so (2.4, the "no lockfile" line).

The gate refuses a baseline that cannot be one: the same path as a new lockfile, a file
inside the folder the resolver wrote to, or a file whose checksum differs from the one
recorded when the project was copied (4.1) → `internal: resolver handed over an invalid
tree`. A baseline that is silently the *new* tree would hide every finding.

The verdict code reads a filtered copy of the accepted JSON: skipped names removed,
packages outside the "new" set removed, only packages with findings kept. Counting and
policy are today's.

Facts this rests on — observed 2026-11-29/30: exit codes 0 / 1 / 127 / 128; on a refused
request the scanner exits 127 and still prints valid JSON, with `--all-packages` the full
list with zero findings (fixture `osv-failed-403.json`); two `-L` give two `results[]`
entries keyed by `source.path`; the scanner reads `Cargo.lock`, a `go.mod`, a minimal
hand-written `Gemfile.lock` and a `composer.lock` (5 packages, 18 advisories, two of the
packages transitive — Docker probe 2); the scanner reads a yarn v1 lock, a pnpm v9 lock,
a text `bun.lock` and a `uv.lock` (audit probe P29, one package each). Observed
2026-12-01 (osv-scanner 2.7.0): the counts on real trees (V4, N5, U2 — fifteen node
lockfiles and three `uv.lock`, the scanner never below the resolver's count once alias
entries are left out); `packages-dev` of a `composer.lock` is listed (V5c); two lockfiles
of the same file name in different folders give two `results[]` entries with their own
paths (V5e, N5 — this is what the baseline relies on); the standard library is **not** in
the JSON for a `go.mod` written by hand, whatever its `go` line says (V5d).

## 4. Where the tree is resolved

| Manager | Where | Why this is the tree that gets installed |
|---|---|---|
| cargo, `go` with a version, gem, `uv tool install` | empty throwaway folder / the manager's own dry run | these install a tool for the user and ignore the project in the current folder |
| npm, pnpm, yarn, bun, `uv add`, Composer, `go` without a version — inside a project | a throwaway **copy** of the project (4.1), resolved by the manager that will install | the project's manifests, lockfile and registry settings decide the versions (Composer probe 4: 2.11.1 in the project, 3.13.0 bare) |
| npm, pnpm, yarn, bun, Composer, `go` without a version — outside a project; npm / pnpm / bun with `-g` | an empty throwaway project | the manager picks the newest mutually compatible versions, which is what installing there does; the output says so |
| pip | the Python the install will write to, read with `pip install --dry-run` (5.2) | pip has no project: the environment is what decides the versions, and the dry run reads the real one without writing to it |

hiveguard never picks a version. Every version in a checked tree was chosen by the
manager's resolver.

### 4.1 The project copy (critical core D)

Amended 2026-12-01 after the Fable review of task T11, and on 2026-12-02 after probe
round P8 (R1–R7; 0.0 lists what changed and why in both passes). Amended a third time
on 2026-12-02 after the second review of T11 and probe round P9 (S1–S5): the candidates
(M1), stops 1, 6, 7, 12, the new stops 13 and 14, "bun in a project without `bun.lock`",
the settle table and the baseline.

One implementation for npm, pnpm, yarn, bun, uv and Composer (`go` without a version
keeps its own two-file copy, 5.6). It answers four questions and nothing else: is there
a project, which files are copied, **which lockfile did the manager write**, and what
was that lockfile before the add.

**The principle.** hiveguard does not decide which folder is "the project" — the manager
does, in the copy, exactly as it would in the real folder. The copy therefore holds the
*layout around the current folder*: every manifest, lockfile, workspace file and
settings file of this manager, each at its relative path. The manager is started in the
copy's counterpart of the current folder, and afterwards hiveguard **looks at which
lockfile it wrote**. That file is the tree that goes to the scanner; its state before
the run is the baseline. What hiveguard knows about the managers is used for two things
only: to stop before the run when the copy cannot reproduce what the manager would see
(the stops below), and to refuse a result that does not fit (the settle step below). A
wrong assumption about a manager therefore ends in "could not be checked", never in a
"clean" about a lockfile nobody wrote.

Why not a rule that picks the project root up front (the fourth version did: "the
highest folder with a manifest, a lockfile or a workspace file"): a repository with
`backend/` and `frontend/`, each with its own manifest and lockfile and no workspace
around them, is a common layout. A second manifest at the repository top (tooling)
made the old rule take the top as the project; the manager, started in `frontend/`,
wrote `frontend/`'s lockfile, and the scanner was handed the untouched top-level one —
"clean" for a tree nobody read (review finding H1). Telling "member of a workspace
whose root is above" from "its own project nested in someone else's repository" needs
the manager's own matching of workspace patterns; hiveguard does not re-implement it,
it observes the outcome.

**The walk.** Start in the current folder and walk up to the *boundary*: the first
folder that holds `.git`; when there is none on the way, the last folder below `$HOME`
(below `/` outside `$HOME`). `$HOME` itself is never part of the walk and never
copied: a project file there is "above" (below).

- *Package folder*: the nearest folder, from the current one up to the boundary, that
  holds the manifest (`package.json`, `pyproject.toml`). None → **outside a project**.
  Composer: the current folder only, as before — tested directly, also when the current
  folder is `$HOME` itself (review finding H3: the walk is empty there, and the fourth
  version answered "no project" although `composer.json` and `composer.lock` were in the
  folder).
- *Copy top*: the **highest** folder between the package folder and the boundary that
  holds the manifest, a lockfile or the workspace file of this manager. Everything
  below it is the *copy area*. It is deliberately wider than the project: the folders
  around a nested project are copied too, so that the manager in the copy meets the same
  neighbours it meets in the real folder and makes the same decision.
- *Candidates* — the folders in which the helper accepts the manager's lockfile: the
  package folder, and every folder above it, up to the copy top, that **declares a
  workspace** (table below; a plain text test that errs toward "declares"). A lockfile
  written anywhere else is refused by the settle step. Erring toward "declares"
  includes escapes (second review, M1): a `package.json` that contains a backslash
  followed by `u` counts as declaring a workspace, because JSON lets the key be
  written `"workspaces"` and the text test would not see it.

**Where each manager puts the package and its lockfile** — observed (wave 0 and probe
P8, `docs/audit/2026-12-01-add-tree-probes-P8.md`). The table does not carry the check:
whatever a manager does, the settle step either sees the lockfile in a candidate folder
and scans that file, or stops. The table says which layouts are *supported*.

| Manager | From a sub-folder / a workspace member | A folder with its own manifest that no workspace above lists |
|---|---|---|
| npm | nearest folder above with a manifest (N1 #10); member: the member's manifest, the root's lockfile (N1 #3–5, R1 c-3) | its own project and its own `package-lock.json`, created when absent; the lockfile above is untouched (R1 a, b, c-1, c-2). A `node_modules` folder without a manifest on the way up **does** move the install: npm creates a `package.json` and a lockfile there (R1 d) — stop 7 |
| pnpm | nearest manifest above (N2 #7); member of a `pnpm-workspace.yaml` above: root lockfile (N2 #10, R2 a-3) | its own `pnpm-lock.yaml`, created when absent; root lockfile untouched (R2 a-1, a-2) |
| Yarn 1 | nearest manifest above; member: root `yarn.lock` (N3, R3 a-5) | its own `yarn.lock`, created when absent (R3 a-1 – a-4) |
| Yarn 4 and later | nearest manifest above; member: root `yarn.lock` (N3, R3 a-5) | its own project **only when it has its own `yarn.lock`** (R3 a-1, a-3); without one Yarn refuses the command (exit 1, `The nearest package directory … doesn't seem to be part of the project declared in …`, nothing written — R3 a-2, a-4). In the copy Yarn refuses in the same way: NOT CHECKED through the ordinary "could not resolve" reason, with Yarn's own sentence |
| bun | nearest manifest above (N4 #8; R4 a-6: a `src` folder with an empty `node_modules` does not move it); member: root `bun.lock` (N4 #3, R4 a-5) | its own `bun.lock`, created when absent (R4 a-1 – a-4) |
| uv | from a sub-folder without a manifest: the project above (R5 a). From a member: the member's manifest, the root's `uv.lock` (U1, R5 b `members=["svc"]`); a `dynamic` anywhere in the workspace is built (U3) | its own `uv.lock`, also below a `pyproject.toml` that has no workspace table, does not list it, or excludes it (R5 b) |
| Composer | the current folder only (5.7) | — |

**What is copied** — per manager, complete; nothing else is copied:

| Manager | Manifest | Settings and workspace files | Lockfiles the settle step watches | A folder declares a workspace when | Stops the run when present |
|---|---|---|---|---|---|
| npm | `package.json` | `.npmrc`; also `yarn.lock` in a folder that has neither npm lockfile (npm takes the versions for its new lockfile from it — R1 f; copied so that the copy resolves as the folder does. npm also **rewrites** that `yarn.lock`, in the copy as it will in the real folder; it is never watched, never the result and never a baseline) | `npm-shrinkwrap.json`, `package-lock.json` (when a folder has both, npm uses the shrinkwrap; the baseline is whichever file npm rewrote) | its `package.json` contains `"workspaces"` (or a backslash-`u` escape — M1) | a `node_modules` folder without a `package.json` beside it, between the current folder and the package folder (stop 7); installed packages where npm would create the lockfile (stop 13) |
| pnpm | `package.json` | `.npmrc`, `pnpm-workspace.yaml` | `pnpm-lock.yaml` | it holds `pnpm-workspace.yaml` | `.pnpmfile.cjs`, `.pnpmfile.mjs` anywhere in the copy area; the word `pnpmfile` in a copied `.npmrc` or `pnpm-workspace.yaml` (a hook file named by path — M1); `configDependencies` in a copied `pnpm-workspace.yaml` or `package.json` (stop 6, S3); a `packageManager` entry in a manifest above when the project has none (stop 1, S4); installed packages where pnpm would create the lockfile (stop 13, from memory) |
| yarn | `package.json` | `.npmrc`, `.yarnrc`, `.yarnrc.yml`; next to each copied `.yarnrc` / `.yarnrc.yml`, `.yarn/releases/*` (the project's own copy of Yarn) | `yarn.lock` | its `package.json` contains `"workspaces"` | a `plugins:` entry in **any** copied `.yarnrc.yml` |
| bun | `package.json` | `.npmrc`, `bunfig.toml`; also `package-lock.json`, `pnpm-lock.yaml`, `yarn.lock` in a folder that has neither `bun.lock` nor `bun.lockb` (bun converts them and keeps their pins — S1; never watched, see "bun in a project without `bun.lock`") | `bun.lock` | its `package.json` contains `"workspaces"` (or a backslash-`u` escape — M1) | a `bun.lockb` without a `bun.lock` in a candidate folder (binary lockfile the scanner cannot read — its own reason); a copied `bunfig.toml` that switches the lockfile off (stop 12); a `.env` file that sets something bun's resolution reads (stop 14); a `pnpm-workspace.yaml` beside a `pnpm-lock.yaml` that bun would convert |
| uv (project form) | `pyproject.toml` | `uv.toml`, `.python-version` | `uv.lock` | its `pyproject.toml` contains the word `workspace` | the two content stops below (stop 9) |
| Composer | `composer.json` (current folder only) | — | `composer.lock` (current folder only) | never | a repository of type `path` or `artifact` in `composer.json` (content stop, below; 5.7 has further preconditions); `config.lock` set to false (stop 12) |

All four file columns are taken **from every folder of the copy area, relative path
kept** (Composer: the current folder only). The fourth version copied settings and
lockfiles from the top folder alone; a member's `.npmrc`, a nested project's lockfile
and a per-folder `.python-version` were silently left out (H1, M2). The choice between
"copy them where they lie" and "stop when one lies below the top" was made for copying:
a settings file beside a member or beside a nested project is an ordinary layout, a stop
would refuse it, and a copy that keeps the layout lets the manager read each file from
the place it reads it in the real folder — hiveguard does not have to know which folders
a manager consults.

Basis of the rows: npm N1 (a copy with only these files gives a lockfile byte-identical
to a full copy with `node_modules`; a scoped registry from `.npmrc` is used and the
public registry is not asked); pnpm N2; yarn N3; bun N4 (bun also honours scopes from
`.npmrc`; a project with only `bun.lockb` keeps the binary format after an add); uv U1
(the three files are enough, the project's source is not needed), U3; Composer V8 (a
copy without `vendor/` gives a byte-identical lockfile).

"From every folder" is one search below the copy top that does not enter
`node_modules`, `.git` or `.venv` and takes regular files only. More than 2000
manifests → NOT CHECKED. When the current folder itself lies inside one of the folders
the search does not enter, or the package folder's manifest does, the run stops (second
review, L4): `the project could not be copied: the current folder lies in <path>,
which the check does not copy` / `… <manifest> lies in a folder the check does not
copy` — making the working folder there would create a `node_modules` in the copy.
**Never copied:** installed packages (`node_modules`,
`vendor/`, `.venv`), source code, `auth.json`, **any `.env` file** (stop 14 reads
variable names in it and nothing else), anything not in the table. Settings
files are copied because without them a private or scoped package would be looked up in
the public registry and a different package of the same name could be called clean;
they may hold a token, and the copy lives in the run's private temp folder, removed at
exit — **on every way out**: each outcome, an internal error, the time limit, an
interrupt or a terminate signal (second review; T2 owns the folder and its removal,
and the helper never leaves a copy anywhere else). For Yarn and uv the settings files of the folders **above** the copy top are
copied as well, to the matching place above the copy (stop 2 below). The user-level
configuration (`~/.npmrc`, `~/.yarnrc`, `~/.yarnrc.yml`, uv's user
settings) stays in effect — the check must see the registries the install will see.
Composer is the exception: its home is emptied, because Composer loads plugins from it
(5.7).

**bun in a project without `bun.lock` (after P9, S1).** A project that was installed
with npm, pnpm or Yarn and now gets its first `bun add` is an ordinary moment, and bun
does not start from nothing there: it converts the lockfile it finds (`migrated
lockfile from package-lock.json` / `… yarn.lock` / `… pnpm-lock.yaml`), keeps the
pinned versions (`ms` stays 2.0.0), writes a new `bun.lock` beside it and leaves the
other lockfile in place. A copy with only `package.json` resolved 2.1.3 — a "clean"
about versions the install would not produce. The second review stopped this state;
P9 measured it, and the rule is now:

- *Copied:* from every folder of the copy area that holds neither `bun.lock` nor
  `bun.lockb`, each of `package-lock.json`, `pnpm-lock.yaml`, `yarn.lock` that is
  there — all of them, at their place. Which one bun prefers when a folder has several
  was not measured; with all of them in the copy, bun makes that choice in the copy as
  it makes it in the folder. (A `yarn.lock` whose keys do not match the manifest's
  ranges seeds nothing — in the copy as in the folder, S1 row 3.) These files are not
  on bun's watch list: the settle step neither counts nor accepts them, as with the
  `yarn.lock` of npm.
- *The result* is the new `bun.lock` — one new lockfile in a candidate folder, the
  first row of the settle table, unchanged.
- *The baseline.* When exactly one such lockfile was copied from the folder in which
  `bun.lock` appeared, its pre-run copy is the baseline, under its own name
  (`$TMP/bun/before/package-lock.json`, …): it is what the project had before this
  add, the scanner reads all three formats, and the gate compares names and versions
  from the scanner's output, not file formats (section 3). A package bun kept at its
  pinned version is "already in your project"; one it resolved differently is new —
  decision D1 holds for the first `bun add` as for every later one. Several such
  lockfiles in that folder → **no baseline**, every package counts and the "no
  lockfile" line says so (hiveguard does not guess which one bun used).
- *Said in the output:* the note line `this project has no bun.lock: bun starts from
  <name> and writes a new bun.lock` (5.1).
- *One stop stays:* a `pnpm-workspace.yaml` in the same folder as a `pnpm-lock.yaml`
  that would be copied under this rule → `a pnpm workspace (<path>/pnpm-workspace.yaml)
  without a bun.lock: bun would convert it, and the check does not copy that file;
  not covered`. S1 ran a single project; what bun takes from the workspace file while
  converting was not observed, and that file is not in bun's copy list.
- An `npm-shrinkwrap.json` is not converted as far as observed and is not copied.

*Cost if wrong.* If bun, converting, also read something the copy lacks (installed
packages — S1's layouts had no `node_modules`; probe S6, 9.4), the copy would resolve
differently and the verdict would be about another tree; nothing known points that
way. The baseline can only err toward counting more: a package is "already there"
only when the scanner lists the same name and version on both sides.

**Stops — what the copy cannot reproduce.** Each is decided before any manager starts
(stop 13 in part afterwards, where it says so) and ends the run as NOT CHECKED with
the quoted reason.

1. *A project file above the copy area.* A manifest, lockfile or workspace file of this
   manager in any folder above the copy top, up to `/` → `a <file> above the project
   (<path>) may change what gets installed; not covered`. What lies beyond the copy
   area is not in the copy, and a manager that looks upward would resolve a different
   tree without saying so.
   *Lifted after P8 for npm, pnpm and bun, for one case:* a `package.json` above that
   **declares no workspace** (the text test of the candidates: no `"workspaces"`; pnpm:
   and no `pnpm-workspace.yaml` in that folder), and a lockfile of the manager lying in
   the same folder as such a manifest, are passed over — neither a stop nor copied. A
   project below such a manifest is its own project and the files above are not
   touched (npm R1 a, b; bun R4 a-1, a-2; pnpm R2 a-1, a-2, where even a workspace
   file above that does not list the folder leaves it alone, and N2 #7). This is the
   stray `~/package.json` with its `~/package-lock.json`, which until now made every
   npm project below the home folder "could not be checked".
   *Kept:* a manifest above that declares a workspace, and a `pnpm-workspace.yaml`
   above (hiveguard does not match member patterns, and the members are not in the
   copy); a lockfile above without such a manifest beside it; **everything for yarn**
   (Yarn 4 decides by the `yarn.lock` above whether the folder is a project of its own,
   R3 a-2 — and the helper does not know which Yarn will run); **everything for uv** (a
   `pyproject.toml` above is read for its `[tool.uv]` table even when it is no project,
   R5 c). Stop 3 (no project) is not touched by the lift: without a manifest of its own
   the manager does use the one above (N1 #10).
   *Never passed over (second review, M1):* a manifest above that contains a backslash
   followed by `u` — it counts as declaring a workspace (candidates, above).
   *Not passed over for pnpm (P9, S4):* a manifest above that contains the text
   `"packageManager"`, **unless** a `package.json` between the current folder and the
   copy top (both included) contains that text too. pnpm is commonly started through
   corepack, and corepack takes the version from the nearest manifest above that has
   the entry, workspace or not: with `~/work/package.json` naming `pnpm@9.15.0`, pnpm
   9.15.0 ran in `~/work/app` and in `~/work/app/src`; an entry in the project's own
   manifest wins (8.15.9). The copy does not hold the manifest above, so the check
   would resolve with another pnpm than the install — or resolve at all where
   corepack refuses the real command (an entry naming Yarn). →
   `a package.json above the project (<path>) names the package manager for this
   folder ("packageManager"); the check's copy would not see it; not covered`, hint
   `put a "packageManager" entry into this project's package.json, then repeat`.
   The same exception holds above hiveguard's temp folder (stop 4, its own reason and
   hint; there "the project" is the copy, the empty project included). Chosen as a
   stop and not as one more file copied above the copy: the layout is rare (a project
   that has run under corepack normally carries its own entry, and then nothing
   stops), and the hint is a one-line fix that also makes the project independent of
   the folder it lies in. A stop is also right when pnpm is *not* started through
   corepack — then it only refuses more than needed; the helper starts no manager and
   cannot tell. npm and bun: not affected (S4: `npm --version` unchanged; bun is not
   started through corepack) — their pass-over stays. Yarn needs nothing new: every
   manifest above already stops it.
2. *A settings file above the copy area* — after P8 decided per manager, by what the
   manager was seen to read:

   | Manager | Settings above the copy top | Evidence | Rule |
   |---|---|---|---|
   | npm | `.npmrc` | not read: above a project, above a workspace root, at a workspace root that does not list the folder (R1 e-1, e-2, e-4, e-8, R10-1) | **stop lifted**; not copied |
   | pnpm | `.npmrc` | not read above the workspace root or the project (R2 c-1, c-2, c-5, c-6) | **stop lifted**; not copied |
   | bun | `.npmrc`, `bunfig.toml` | not read above the project root (R4) | **stop lifted**; not copied |
   | yarn | `.yarnrc`, `.npmrc` (Yarn 1), `.yarnrc.yml` (Yarn 4) | **read**, one and two folders above, also for a nested project that is no member (R3 b, R10-4). Yarn 4 does not read `.npmrc` (R3 b) | **copied above the copy** (below) |
   | uv | `uv.toml` | **read** (R5 c) | **copied above the copy** |
   | uv | `.python-version` | not read above the project (R5 c) | no stop, not copied — the "nearer file wins" exception of the earlier text is gone |

   **Copied above the copy** — the choice made after P8 instead of keeping the stop. A
   repository that keeps its registry settings one folder above the projects
   (`repo/.yarnrc.yml` with `repo/app/package.json`, `repo/uv.toml` with
   `repo/svc/pyproject.toml`, `~/work/.yarnrc.yml` above every checkout) is an ordinary
   layout; the stop refused all of it. Instead: for every folder above the copy top, up
   to `/`, each file with one of the manager's names in the table is copied to the
   **matching folder above the copy**. When the highest such file lies *k* folders
   above the copy top, the copy is made at `$TMP/<manager>/up/…/proj`, *k* folders
   below `up/` (the folders in between are named `u`), and the file from *j* folders
   above the top lies *j* folders above `proj`. With nothing to copy above, the copy
   stays at `$TMP/<manager>/proj`. The manager then finds each file where it finds it
   from the real folder, in the same nearness order; hiveguard does not have to know
   the merge rule, and it does not have to know which Yarn will run (all three Yarn
   names are copied; a generation that does not read one of them ignores it in the copy
   as it does in the real folder). What lies above `$TMP` is covered by stop 4.
   The rules for a file copied above are those of a file copied inside the area: a
   symbolic link or a file that is not a regular file stops the run (`the project could
   not be copied: <path> is a symbolic link` / `… is not a regular file`); the content
   stops apply (`plugins:` in a `.yarnrc.yml` above → stop 6); next to a Yarn settings
   file above, `.yarn/releases/*` is copied as inside the area; the real files are in
   the "was not written" comparison; nothing else of those folders is copied. The
   user-level files `$HOME/.npmrc`, `$HOME/.yarnrc`, `$HOME/.yarnrc.yml` are neither
   copied nor a stop, as before — the manager reads them from anywhere.
   *What it costs if this choice is wrong.* (a) A settings file above that points at
   something beside it which is not copied (a certificate file, a local package
   folder): the manager fails and the run is "could not be checked" with the manager's
   message, or — the exposure a settings file inside the copy area already has — it
   resolves without that source. (b) A token in such a file now also lies in the run's
   private temp folder until exit. (c) If a manager reads a file name above that is not
   in the table, the copy does not have it; the stop did not catch that either. No case
   was found in which the copy answers "clean" where the stop would have been right and
   a settings file inside the copy area is not already exposed in the same way.
3. *The same files when there is no project.* Outside a project the check uses an empty
   project, which has no neighbours at all. A manifest, lockfile or workspace file above
   the walk → `a <file> above this folder (<path>) may change what gets installed; not
   covered` (already built). A settings file of this manager (every settings name of the
   "what is copied" table except `.python-version`) in the current folder or any folder
   above it (user-level files excepted) → `a <file> in <folder> may change what gets
   installed, and there is no project here to copy it with; not covered`. **Unchanged
   by P8, for every manager:** R1–R5 probed projects, not a folder without any
   manifest; how a manager reads the settings around such a folder is not observed.
4. *The same files above hiveguard's own temp folder* (new). The manager in the copy
   looks upward from the copy, not from the project. A manifest, lockfile or workspace
   file of this manager in the temp folder's parents — with the exception of stop 1 for
   npm, pnpm and bun (a stray `/tmp/package.json` that declares no workspace no longer
   stops them) — or, **for yarn and uv only**, one of the settings files of stop 2
   (npm, pnpm and bun do not read theirs from above a project) → `a <file> above hiveguard's temporary folder (<path>) would
   change what the check resolves; not covered`, hint `remove that file, or point TMPDIR
   at another folder`. Applies to the empty project as well.
5. *A symbolic link in the copy area* (new — M3). The search runs a second time
   following links; a manifest, lockfile, workspace, settings or hook file that only the
   second search finds — a link named like one of them, or a file behind a linked folder
   (a workspace member that is a link) — → `the project could not be copied: <relative
   path> is a symbolic link or lies behind one`. The fourth version skipped such files
   silently; a member that vanishes from the copy gives a complete, different tree. The
   same reason when `.yarn`, `.yarn/releases` or a file in it is a link. **Kept after
   P8:** npm, pnpm, Yarn 4, bun and uv all follow a linked member folder and a linked
   manifest and put that member into the lockfile (R6; Yarn 1 was not run) — a copy
   without the linked member would resolve a different tree, and the copy does not
   reach through links.
6. *Project code that takes part in resolution* (extended — M1). pnpm: a
   `.pnpmfile.cjs` / `.pnpmfile.mjs` anywhere in the copy area → `this project changes
   resolution with <file>; the check does not run project code`; the word `pnpmfile`
   (any case, not in a comment line) in a copied `.npmrc` or `pnpm-workspace.yaml` →
   `this project names a pnpm hook file in <file> (pnpmfile); the check does not run
   project code`. The check passes `--ignore-pnpmfile`; without the second stop a hook
   file set by path would rewrite the tree at install and not in the check. A hook file
   named in the **user's** pnpm settings or environment is the resolver's stop (5.1,
   plan T3).
   **Kept after P8 (R2 b), and why the switch does not replace the stops:**
   `--ignore-pnpmfile` was seen to switch off every route to a hook file, in pnpm 10
   and 11 — which makes the check safe, not right: the install that follows runs the
   hook, and a hook exists to change the tree. Resolving without it and saying "clean"
   would be a verdict on a tree the install does not produce; running it would be
   running project code. So the run stops and says so. The routes R2 b observed inside
   a project: the default `.pnpmfile.cjs`, and `pnpmfile:` in `pnpm-workspace.yaml`
   (both majors); `pnpmfile=` / `global-pnpmfile=` in a project `.npmrc` (pnpm 10 only —
   pnpm 11 ignores them). The word test on `.npmrc` stays for both, because the helper
   never starts a manager and cannot know the major; cost: a pnpm 11 project that
   still carries the dead line is refused. The key is recognised bare and quoted
   (`"pnpmfile":`), and a copied `.npmrc`, `pnpm-workspace.yaml` or `package.json` of
   a pnpm project that contains a backslash followed by `u` stops with `<file> writes
   text with escaped characters; the check cannot rule out that it names a pnpm hook
   file or configDependencies that way` (second review, L3).
   **pnpm config dependencies (second review M3c; kept after P9, S3).** The word
   `configDependencies` (not in a comment line) in a copied `pnpm-workspace.yaml` or
   `package.json` → `this project loads configuration dependencies in <file>
   (configDependencies); the check does not run project code`. S3 (pnpm 11.29.0 and
   12.25.1, a marker package from a local registry): with `--ignore-pnpmfile` nothing
   of the package ran — but it **was fetched from the registry `pnpm-workspace.yaml`
   names and unpacked into `node_modules/.pnpm-config` of the copy**, and without the
   switch its hook file ran (`loaded`, `updateConfig called`), for a package with a
   plugin name and for one named by `pnpmfile:`. The install runs without the switch.
   So this is the hook-file case again — the install lets project-chosen code change
   settings and catalogs, the check must not run it, and a verdict would be about a
   tree the install may not produce (whether it differs was not measured, and need
   not be: the check cannot know) — and in addition the check would unpack a package
   into its copy before anything is checked. The stop therefore stays for good, not
   "until probed". *Cost:* a project that uses config dependencies is "could not be
   checked" every time; the feature is recent and rare.
   Yarn: a `plugins:` entry in any copied `.yarnrc.yml` → the same reason with
   `<file> (plugins)`. Both are observed: a `.pnpmfile.cjs` hook runs during `pnpm add`
   unless `--ignore-pnpmfile` is given (N2, markers); a Yarn plugin named in
   `.yarnrc.yml` runs during `yarn add` when its file is present (N3, marker). R3 c: a
   plugin named in a **member's** `.yarnrc.yml` is loaded when the command runs in that
   member or targets it from the root, not for a command at the root itself — the stop
   stays on every copied `.yarnrc.yml`, those copied above the copy included (the
   helper does not model which member a command targets).
7. *npm: a `node_modules` folder that may move the install.* A folder between the
   current folder and the package folder (or, outside a project, **up to `/`, the home
   folder included** — second review, M2: npm's walk does not end at a repository or
   at `$HOME`) that holds `node_modules` and no `package.json` → `a node_modules folder without a
   package.json (<path>) may make npm install there instead of in this project; not
   covered`. **Kept after P8:** R1 d — from `frontend/src` with an empty
   `frontend/src/node_modules`, npm created `package.json` and `package-lock.json` in
   `src`. The copy has no `node_modules`, so the manager in the copy could not show the
   difference. npm only: bun is not moved by such a folder (R4 a-6).
8. *bun: a binary lockfile.* `bun.lockb` without `bun.lock` in a candidate folder →
   `this project's lockfile is the binary bun.lockb, which the scanner cannot read; not
   covered`.
9. *uv — a project whose metadata is not in the manifest* (two text tests on every
   copied `pyproject.toml`, on purpose not a TOML reader):
   - `dynamic` followed by `=` (bare or quoted key, any table) → `this project computes
     its own metadata at build time ('dynamic' in <path>); uv would have to run the
     project's build to resolve it`, hint `the check does not run build code. To look at
     the project as it is: hiveguard scan`. U1, U3: `uv add --no-sync --no-build` does
     not refuse such a project, it downloads and runs the build backend; one such member
     anywhere in the workspace is enough. R5 e repeated it on uv 0.13.10: for the
     project itself `--no-build` does not prevent the backend — this stop is the only
     protection.
   - a backslash followed by `u`, `U` or `x` anywhere in the file → `<path> writes text
     with escaped characters; the check cannot rule out that it declares 'dynamic' that
     way`, same hint. **All three kept after P8:** uv decodes `\u`, `\U` and `\x` in a
     key — `"d\x79namic"` counts as `dynamic` and the backend ran (R5 e).
   - *Lifted after P8:* the third test, "no `[project]` table", with its two
     exceptions. With `--no-build` uv refuses a path source and a workspace member that
     has no `[project]` table — only `[build-system]`, only a `setup.py`, or neither —
     before any backend starts (exit 1 `Building source distributions for … is
     disabled`; exit 2 `No project table found in …` / `… is missing a pyproject.toml`;
     marker absent in all five cases, R5 d). Such a project now ends as "could not be
     checked" through the ordinary "could not resolve" reason with uv's sentence; a
     repository-level `pyproject.toml` that only holds tool settings needs no exception
     any more. The lift rests on `--no-build` being in the command line: 5.3 makes it a
     condition of the uv project form.
10. *Composer — a local repository* (unchanged). V8: a `repositories` entry (list or
    object form) whose `type` is `path` or `artifact` → `this project takes packages
    from a local folder (<url>); the check copies only composer.json and composer.lock`.
11. More than 2000 manifests; a file that cannot be read or copied → `the project could
    not be copied: <message>`; the copy folder already existing → `internal`.
12. *A project that tells its manager to write no lockfile* (new — R7). Two managers
    obey such a setting silently in the lockfile-only run: exit 0, the manifest gains
    the package, no lockfile is written or changed — there is no tree to check, and the
    install would leave none either.
    - bun: a copied `bunfig.toml` with a line, not a comment, in which `save` is set to
      `false` (`[install.lockfile]` `save = false`, in any spelling of the table, the
      key bare or quoted — second review, L3; a text test that errs toward stopping) → `this project tells bun not to write a
      lockfile (save = false in <path>); the check has no tree to read`.
    - Composer: `config.lock` is `false` in `composer.json` → `this project tells
      Composer not to write a lockfile (config.lock in composer.json); the check has no
      tree to read`.

    The other switches R7 tried need no stop: npm ignores `package-lock=false` under
    `--package-lock-only` (also R1 g); pnpm ignores `lockfile=false` in `.npmrc` and
    refuses loudly with `lockfile: false` in `pnpm-workspace.yaml` (exit 1,
    `ERR_PNPM_CONFIG_CONFLICT_LOCKFILE_ONLY_WITH_NO_LOCKFILE` — the ordinary "could not
    resolve" reason); Yarn 1 and Yarn 4 ignore theirs. The same setting in a place the
    copy does not hold (bun's user-level `bunfig.toml`, the environment) is caught
    after the run by the settle step: the manifest changed and no lockfile did.
13. *Installed packages and no lockfile* (second review M3b; P9, S2). npm — and pnpm,
    from memory, until probe S6 (9.4). S2: in a project with `node_modules` and no
    `package-lock.json`, npm takes the installed versions as its starting tree (`ms`
    stays 2.0.0; also with npm's hidden `node_modules/.package-lock.json` deleted — it
    reads the folders); the copy, which has no `node_modules`, resolved 2.1.3. The
    copy cannot reproduce this: installed packages are never copied (they are package
    code, and no single file stands in for the tree), and reading the installed tree
    itself would make hiveguard, not the manager, the resolver. So the run stops and
    names the way out.
    *Where the rule applies* is where the manager **creates** a lockfile. Where a
    lockfile exists the manager starts from it (N1: byte-identical results with and
    without `node_modules`), so a workspace member that has a `node_modules` of its
    own beside a root that has the lockfile — an ordinary sight — is not refused (the
    interim stop of the second review refused it). Which folder gets the lockfile is
    the manager's decision, so the rule has two halves with one reason:
    - *before the run*, when the package folder is the only candidate, holds
      `node_modules` and holds no watched lockfile;
    - *in the settle step*, in every other layout: the lockfile the manager wrote is
      **new** (no pre-run copy), and the real folder it belongs to, or a candidate
      folder below that one, holds `node_modules`.

    → `this project has installed packages (<path>/node_modules) and no <lockfile>;
    <manager> would start from the installed versions, which the check does not
    copy`, hint (npm) `write the lockfile first (npm install --package-lock-only
    --ignore-scripts), then repeat`, (pnpm) `create pnpm-lock.yaml first, then
    repeat`. The npm hint is the command S2 ran in the real layout: exit 0, a
    `package-lock.json` with the installed versions, nothing else written.
    *pnpm, from memory:* without `pnpm-lock.yaml` pnpm falls back to the record of
    what is installed (`node_modules/.pnpm/lock.yaml`) — the same effect, not
    probed. Built as a stop so that the unknown cannot become a false "clean"; S6
    lifts or confirms it. *Yarn and bun are not under this rule:* no such fallback
    is known for them, and for bun it would undo the rule above (a project converted
    from npm normally has a `node_modules`); S6 runs them as well.
    *Cost if wrong:* too wide — a pnpm project in that state is refused without
    need (rare: every install writes the lockfile); too narrow — Yarn or bun do
    read the installed tree, and the check would call a newer tree clean than the
    install produces (S6).
14. *bun: a `.env` file that changes resolution* (P9, S5). `bun add` loads `.env`
    from the folder it runs in: `BUN_CONFIG_REGISTRY`, `NPM_CONFIG_REGISTRY` and
    `npm_config_registry` set there changed the registry, and `$VAR` in `bunfig.toml`
    / `${VAR}` in `.npmrc` were expanded from it. The copy has no `.env`: it resolved
    from the default registry — a "clean" about another registry's packages — or
    failed on the unexpanded name. A `.env` exists in a large share of projects and
    holds the application's secrets, so neither "stop whenever there is one" nor
    "copy it" is acceptable. The rule reads **variable names only**:
    - *Files:* `.env`, `.env.local`, `.env.development`, `.env.production`,
      `.env.test`, `.env.development.local`, `.env.production.local`,
      `.env.test.local` (S5 ran `.env`; the others are the names bun documents) in
      the current folder and every folder above it up to the copy top; outside a
      project, in the current folder.
    - *Stops when* a line of such a file that is not a comment contains (a) a name
      that begins, in any case, with `BUN_CONFIG_` or `NPM_CONFIG_` — the three
      names S5 saw at work, and everything else bun may read under those two
      prefixes (`NPM_CONFIG_TOKEN` showed no effect against the public registry and
      was not tried against one that asks for it); or (b) a name that a copied
      `bunfig.toml` or `.npmrc` refers to as `$NAME` or `${NAME}` (in a project
      only). (amended 2026-12-02, see 15.3) As built, a name counts only where the
      line **defines** it — `NAME=…` or `export NAME=…` at the start of the line —
      not anywhere on the line; and a line the reader cannot classify as a setting,
      or a file it cannot read, stops the run with its own reason: `<file> has a
      line the check cannot read as a setting; the check cannot tell whether bun
      takes settings from it` / `<file> could not be read; the check cannot tell
      whether bun takes settings from it`.
    - → `bun would read <NAME> from <file> when it resolves; the check never copies
      .env files`, hint `set <NAME> in your shell instead of in <file>, then
      repeat` — a variable in the shell reaches the check and the install alike
      (S5, control row). The value is never printed.
    - *Never:* a `.env` file is not copied, not passed on, not written to the temp
      folder, and no value from it is read into a variable. A `.env` with none of
      these names changes nothing: the project is checked as before.
    - Only bun: no other manager reads `.env`.

    *Why a stop and not "carry the line over":* carrying needs facts S5 did not
    measure — which of the files bun loads for `bun add` and from which folder,
    and whether the shell or the file wins when both set a name. A wrong guess
    there is a different tree; the stop cannot be wrong in that direction. Probe S7
    (9.4) can turn it into a carry-over of exactly the matching lines.
    *Cost if wrong:* too wide — a bun project whose `.env` sets, say,
    `NPM_CONFIG_LOGLEVEL`, or holds the registry token its `.npmrc` uses, is "could
    not be checked" until the variable is moved to the shell (the token case is the
    one real group this refuses; today it fails in the copy with a less clear
    message). Too narrow — a name outside the two prefixes that redirects bun's
    resolution from `.env` would go unseen and the check would resolve elsewhere
    than the install; none is known (proxy and certificate variables change the
    route, not the registry).

A file that stops the run under 6 is neither copied nor run — the same line as
`--no-scripts` for Composer — and resolving without it would give a tree the install
will not produce.

**One file in the table is code that does run, by decision: the project's own copy of
Yarn** (`.yarn/releases/*`, selected by `yarnPath` / `yarn-path`). N3 confirmed that with
the file copied, `yarn --version` and `yarn add` execute that file instead of Yarn, and
that without it Yarn cannot start at all. It is the tool the project chose and the same
file every `yarn` command in that project already runs, including the install that
follows; the check does not run anything the install would not. Section 6 lists it.

**What is not in the copy and makes the manager fail, with its own message:** a patch
file named by pnpm's `patchedDependencies` (N2: exit 254, `[ENOENT] … open
'…/patches/….patch'`), a local package outside the copy area, a Yarn copy that
`yarn-path` points at outside `.yarn/releases/`. These are NOT CHECKED through the
ordinary "could not resolve the tree" reason (5.1).

**Before the manager runs.** Every watched lockfile in the copy is recorded (relative
path and checksum) and copied a second time to `$TMP/<manager>/pre/<relative path>` —
outside the folder the manager works in.

**Also recorded before the manager runs (after P8):** the manifest of the package
folder, saved beside the lockfile copies under `pre/`.

**The settle step — which lockfile did the manager write.** Run by every resolver
directly after the manager reported success, before anything is read. The watched
lockfiles in the copy (not entering `node_modules`) are listed again and compared with
the record:

| What the comparison shows | Outcome |
|---|---|
| exactly one lockfile is new or has changed, and its folder is a candidate | that file is the new lockfile; its pre-run copy, if there was one, becomes the baseline of section 3 |
| **no lockfile is new or changed**, the package folder's manifest is unchanged, the package folder is the only candidate, and it holds exactly one watched lockfile | **the add changes nothing; the lockfile the project has is checked as it is** (below) |
| no lockfile changed, the manifest is unchanged, but the package folder is not the only candidate (a workspace is declared above it) or holds no lockfile | NOT CHECKED, `<manager> reported success but did not change a lockfile; there is no tree from this add to check`, hint `if everything you named is already in the project there is nothing to add. To look at the project as it is: hiveguard scan`. **Outside a project** (the empty project of stop 3) the same reason is given **without the hint**: there is no project the hint could speak of (ruling of the second review) |
| exactly one lockfile is **new**, its folder is a candidate, and the real folder it belongs to — or a candidate folder below it — holds `node_modules` (npm; pnpm from memory) | NOT CHECKED, the reason and hint of stop 13 |
| no lockfile changed and the package folder's manifest **did** change | NOT CHECKED, `<manager> changed <manifest> and wrote no lockfile; the check cannot tell what this add would install`, hint `a setting may be telling <manager> not to write a lockfile` |
| more than one | NOT CHECKED, `<manager> changed more than one lockfile (<a>, <b>); the check cannot tell which tree gets installed` |
| one, in a folder that is not a candidate | NOT CHECKED, `<manager> wrote its lockfile to <path>, not where this folder's project keeps it; the check cannot tell which project the package goes into` |
| a recorded lockfile is gone | NOT CHECKED, `internal: a lockfile disappeared from the copy (<path>)` |

A lockfile that is not on the manager's watch list is not part of the comparison: npm
rewrites a copied `yarn.lock` on every add (R1 f), and that is neither "more than one"
nor a result. The same holds for the lockfiles of other managers copied for bun (S1;
bun was seen to leave them as they are).

**The settled lockfile is pinned (second review, L2).** The settle step records the
checksum of the lockfile it chose. The "was not written" call at the end compares that
file again; a difference → NOT CHECKED, `internal: <path> in the copy changed after it
was settled`. Nothing can rewrite the result between the moment it was chosen and the
moment it is scanned without ending the run.

**An add that changes nothing (after P8, R7).** Which adds leave the lockfile alone was
observed: a package that is already a dependency, asked for by name alone or with the
range the manifest already has — Yarn 1, Yarn 4, bun, uv, Composer; and Yarn 1 with
`-D` for a package that is a regular dependency (it stays where it is). npm and pnpm
rewrite manifest and lockfile on every add, so the second row never applies to them.
(Yarn 4 refuses `-D` for a regular dependency with exit 1 and its own sentence — the
ordinary "could not resolve" reason.)

In that case there is a sound thing to check, and the check does it: after the add the
project is exactly what it was, so the tree the install will use is the lockfile the
project already has. That file is handed to the scanner; the named packages are
required names, so the gate's own rules (section 3) apply unchanged — a named package
always counts, baseline or not, and a named package the scanner did not see in that
lockfile is "could not be checked". The outcome is one of the usual three, and the run
adds the line `this add changes nothing: <names> already in <lockfile>; checked as the
lockfile has it`. Everything else in the lockfile is "already there" by the baseline
rule, as in any add.

Three conditions keep this from becoming the mistake the settle step exists to prevent
(an unchanged lockfile scanned as if it were the result — H1):

- *The manifest of the package folder is unchanged.* Compared with its pre-run copy
  byte for byte, and when that differs, once more with white space **outside quoted
  strings** and every comma directly before a closing bracket removed (uv and Yarn 1
  write the file again in their own layout even when nothing changes — R7; white
  space inside quotes is content: `">= 1"` turned into `">=1"` is a change — second
  review, L1). A manager that was told not to
  write a lockfile, by a setting the copy cannot see, still writes the new requirement
  into the manifest (R7: bun, Composer): that is the fourth row, not this one. The
  comparison errs toward "changed".
- *The package folder is the only candidate, and the lockfile lies in it.* The manager
  wrote nothing, so hiveguard cannot observe which lockfile it uses; it accepts only
  the layout in which there is no choice. In H1 the file that was scanned lay outside
  the package folder; this row never takes such a file. A workspace member (a
  workspace declared above it) stays "could not be checked" with the hint — the price
  of not re-implementing workspace membership; R7 probed single projects only.
- *The named packages are in that lockfile* — the gate's rule, not the helper's.

A binary `bun.lockb` as that one lockfile gives the `bun.lockb` reason, not this row.
**Nothing here prints "nothing to check"** (2.6): that phrase stays with pip, where
nothing is scanned. Here either the lockfile is read by the scanner and the outcome is
about a tree that was read, or the run is "could not be checked". A lockfile appearing
somewhere unexpected ends the run, as before.

**The baseline.** The pre-run copy of the lockfile the settle step chose is placed at
`$TMP/<manager>/before/<name>` (an `npm-shrinkwrap.json` under the name
`package-lock.json`), and its checksum must equal the one recorded before the manager
ran — that file, never one in the working copy, is the baseline. No lockfile there
before → no baseline: every package counts and the output says so. A `composer.lock`
that lists no package gives no baseline either (5.7). One exception to "the pre-run
copy of the same file" (S1): for a **new `bun.lock`**, the pre-run copy of the single
other-manager lockfile copied from the same folder is the baseline, under its own name
and with the same checksum rule ("bun in a project without `bun.lock`", above). The
pre-run record therefore also holds those copied files.

**The real project is not written.** No manager is ever started in the real project
during the check. After resolution the checksums of every real file that was copied are
compared with those taken before; a difference → NOT CHECKED, `internal: <file> in your
project changed during the check`. New: a lockfile, or a `node_modules`, `.venv` or
`vendor` folder, that was not in a candidate folder or the current folder before and is
there afterwards → `internal: <path> appeared in your project during the check`. The
same call refuses a run in which the settle step was skipped (`internal: the resolver
did not confirm where the lockfile was written`), so no resolver can hand over a
lockfile it merely expected.

**The working folder.** The manager runs in the folder of the copy that corresponds to
the user's current folder (created empty when it holds no copied file), so that "which
package am I adding to" is answered by the manager exactly as in the real project.

## 5. Per manager

For each: the commands, what is written where, what can execute, how the tree becomes the
list for the scanner, and how failures map to the outcomes. "→ NOT CHECKED" always means
the stop of 2.1 with the quoted reason.

### 5.1 npm, pnpm, yarn, bun

Each manager resolves with itself (decision D5). The four share the argument rules, the
project copy of 4.1 and the outcome handling; they differ in one command line and one
lockfile.

- **Arguments.** Specs: `name`, `name@range`, `@scope/name[@range]`. Anything else (`git+…`,
  URLs, `file:`, paths, `user/repo`, `alias@npm:…`) → NOT CHECKED, "not a registry
  package". (amended 2026-12-03, see 15.4 N7–N9) The typed words are no longer the only
  place looked at: the project's manifests and lockfiles are read before the manager
  runs, the lockfile it wrote is read after, and git is switched off for the run —
  for all four managers. Flags, all carried into the resolution unless noted:

  | Manager | Understood flags |
  |---|---|
  | npm | `-D --save-dev -E --save-exact -S --save -P --save-prod -O --save-optional --save-peer --no-save`, `--registry <url>` / `--registry=<url>`, `--legacy-peer-deps`, `-w <name>` / `--workspace <name>`; `-g --global` (selects the empty project, not carried) |
  | pnpm | `-D --save-dev -P --save-prod -O --save-optional --save-peer -E --save-exact`, `-w --workspace-root`; `-g --global` (as npm) |
  | yarn | `-D --dev -P --peer -O --optional -E --exact -T --tilde`; **Yarn 1 only:** `-W --ignore-workspace-root-check` — Yarn 4 has no such option and answers with a usage error (N3), so with Yarn 4 it is NOT CHECKED, `'-W' does not exist in Yarn <version>` |
  | bun | `-d --dev --optional --peer -E --exact`, `--registry <url>` / `--registry=<url>`; `-g --global` (as npm) |

  Others → NOT CHECKED (2.3). `yarn global add` is a different command form and is not
  covered.
- **Where** (4.1). Inside a project: the copy; the manager runs in the folder of the copy
  that corresponds to the current folder. Outside a project, or with `-g`: an empty
  throwaway project whose only file is a `package.json` written by hiveguard
  (`{"name":"hiveguard-resolve","private":true}`) — no `init` command is run.
- **Commands.**

  | Manager | Command | Basis |
  |---|---|---|
  | npm | `npm install <specs> <flags> --package-lock-only --ignore-scripts --no-audit --no-fund` | N1, V4 — confirmed (npm 11.20) |
  | pnpm | `pnpm add <specs> <flags> --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir $TMP/pnpm/store` with `XDG_CACHE_HOME=$TMP/pnpm/xdg/cache`, `XDG_STATE_HOME=$TMP/pnpm/xdg/state`, and `XDG_RUNTIME_DIR=$TMP/pnpm/xdg/run` (amended 2026-12-03, see 15.4 N11) | N2 (pnpm 11.23): the first three switches are accepted and honoured although `pnpm add --help` lists neither `--lockfile-only` nor `--ignore-pnpmfile`. N6 (11.23.0 and 11.29.0, Docker): without `--store-dir` 275 store entries were left in the home folder; with it and without the two variables, the metadata cache (`$HOME/.cache/pnpm`) and `$HOME/.local/state/pnpm/pnpm-state.json`; with all three **no difference in a listing of the whole filesystem**, in the root, with `-w` and in a member. The lockfile is byte-identical to the one a real `pnpm add` writes and to the one without the variables. `pnpm add` has no other resolve-only form (`--resolution-only` is an unknown option) |
  | yarn 3 and 4 (amended 2026-12-03, see 15.5 YB1; before: "3 and later") | `yarn add <specs> <flags> --mode=update-lockfile` with `YARN_ENABLE_SCRIPTS=false`, `YARN_ENABLE_IMMUTABLE_INSTALLS=false`, `YARN_ENABLE_GLOBAL_CACHE=false`, `YARN_CACHE_FOLDER=$TMP/yarn/cache`, `YARN_ENABLE_MIRROR=false`, `YARN_GLOBAL_FOLDER=$TMP/yarn/global` | N3 (Yarn 4.19.0, Docker), N7 (3.8.7). With the first four alone Yarn wrote 56 archives and package metadata under `$HOME/.yarn/berry`; with all six nothing outside `$TMP` and the copy, and the same `yarn.lock` byte for byte |
  | yarn 1 | `yarn add <specs> <flags> --ignore-scripts --non-interactive --modules-folder $TMP/yarn/modules --cache-folder $TMP/yarn/cache` | N3 (Yarn 1.22.22) — confirmed |
  | bun | `bun add <specs> <flags> --lockfile-only --ignore-scripts` | N4 (bun 1.4.4) — confirmed |

- **pnpm in a workspace — decision D9, probe N6.** Outside a workspace the pnpm line
  writes the manifest and the lockfile and nothing else (N2 #1). Inside a workspace it
  depends on the pnpm version (N6): **11.23.0 ignores `--lockfile-only`** when the
  `packages:` list of `pnpm-workspace.yaml` matches at least one member, and performs a
  full install *in the temp copy* — a `node_modules` with the packages linked (root,
  root with `-w`, member folder; the file alone, a file without that key or with an
  empty list do not trigger it). **11.29.0 honours the switch** — no `node_modules`,
  nothing downloaded. In neither did a script run: no marker, no `execve` of an install
  script under `strace`, also with `esbuild` and `core-js` added and the workspace
  explicitly allowing their builds; the control without `--ignore-scripts` showed the
  scripts, so the absence is real (N6 c).
  The design is unchanged in kind (D9: accept the install in the temp copy, say so in a
  note line) and one command line serves both versions: hiveguard does not have to
  recognise a pnpm workspace or a pnpm version; it only looks, after the run, whether a
  `node_modules` appeared in the copy, to print the note.
  **The environment is part of the contract.** D9's condition — nothing left or written
  outside the temp folders — holds only with `--store-dir` **and** the two `XDG_*`
  variables of the table (N6 b). They are set for every pnpm run, workspace or not.
  **Measured on Linux only.** pnpm's default locations on a Mac are
  `~/Library/Caches/pnpm` and `~/Library/pnpm` (P4), and whether the two variables move
  them was not run. Until T3 has repeated the before/after listing once on the macOS
  host (pnpm 11, a workspace fixture in a temp folder, through the bumblebee guard as
  P4 did; listing of `~/Library/Caches/pnpm`, `~/Library/pnpm`, `~/Library/Preferences/pnpm`,
  `~/.cache`, `~/.local`, `~/.pnpm-state*` with checksums before and after) and it came
  back empty, **a `node_modules` in the pnpm copy stays "could not be checked"**
  (`internal: pnpm installed packages into the copy instead of only resolving`) — the
  stop T3 starts with. If the listing is not empty: add `--cache-dir $TMP/pnpm/cache`
  (N6: moves the cache on Linux) and whatever the listing names; if a write cannot be
  moved, the workspace path stays the stop and the question returns to the maintainer
  (D9's condition). Outside a workspace the same listing decides only the wording of
  the "Written" row below.
  Rejected as before: hiveguard writing the dependency into the manifest and running
  `pnpm install --lockfile-only` — hiveguard would be choosing the saved version range
  instead of the manager.
- **Which Yarn is running (critical core E).** The generation is read from
  `yarn --version`, run in the working folder of the copy with the same environment as
  the command that follows — so the project's own choice of Yarn decides, exactly as in
  the real project. (amended 2026-12-03, see 15.5 YB1–YB3) As built the same question
  is asked a second time in the user's real folder and both answers must be the same
  version; only the first numbers 1, 3 and 4 are covered (5 and later: `Yarn <version>
  is not covered yet`); and every `yarn.lock` the copy started with must be in the
  format of the generation that answered. First number `1` → the Yarn 1 line. `3` or
  `4` → the newer line
  (run on 4.19.0, N3, and on 3.8.7, N7: resolution and fetch into `$TMP/yarn/cache`,
  `YN0073 Skipped due to mode=update-lockfile` for the link step, nothing outside
  `$TMP`, no marker). `2` → NOT CHECKED, `Yarn <version> is not covered: 'yarn add' of
  Yarn 2 cannot resolve without installing` — N7: on 2.4.3 the newer line is a usage
  error (`Unknown Syntax Error: Command not found`; its `yarn add` has no `--mode`),
  and no other form was probed. Anything else → NOT CHECKED, `the Yarn version could
  not be read: <output>`.
  **The link step must never be reached.** N7's side finding: on 2.4.3 and 3.8.7 a full
  `yarn install` with `YARN_ENABLE_SCRIPTS=false` still ran the **project's own**
  `preinstall`, `install` and `postinstall` scripts. The setting therefore does not
  protect a run that installs; only `--mode=update-lockfile` does, by skipping the link
  step. The newer-line builder emits `add … --mode=update-lockfile` and nothing else:
  no `yarn install`, no `add` without the mode, no retry without it when Yarn rejects
  the option (a Yarn 3 release that does not know `--mode` answers with a usage error →
  the ordinary "could not resolve" reason). The `node_modules` tripwire below stays as
  the report if it happens anyway.
  **Why this is core:** N3 ran the newer-line command where Yarn 1 answered (a project
  without a `packageManager` entry — corepack then hands out Yarn 1, also in hiveguard's
  own empty project): Yarn 1 ignored `--mode=update-lockfile` and performed a **real
  install** into `node_modules`, and that line carries no `--ignore-scripts`. A wrong
  generation therefore means the check itself runs the lifecycle scripts of the packages
  it is supposed to check. The version call and the command are built by one function
  from one answer; the Yarn 1 line and the newer line share no code path after it.
- **A pnpm hook file named outside the project.** The project's own hook files are stop
  6 of 4.1. The check passes `--ignore-pnpmfile`, the install does not; a hook file the
  **user's** setup names would run at install and not in the check → NOT CHECKED, `your
  pnpm settings name a hook file (<where>); the check does not run it and the install
  would`. The routes, as observed (R2 b; pnpm 11.29.0 and 10.34.9), each tested before
  the add:
  - the environment: a variable whose name, lower-cased, is `pnpm_config_pnpmfile`,
    `pnpm_config_global_pnpmfile` (read by pnpm 11), `npm_config_pnpmfile` or
    `npm_config_global_pnpmfile` (not read by pnpm 11; pnpm 10 was not probed for
    them, so they stop too);
  - pnpm's own user file `config.yaml` (`$XDG_CONFIG_HOME/pnpm/`, default
    `~/.config/pnpm/`; on a Mac also `~/Library/Preferences/pnpm/`): the word
    `pnpmfile` on a line that is not a comment (`globalPnpmfile` is read by pnpm 11;
    `pnpmfile` there is ignored with a warning — the test does not tell them apart);
  - `~/.npmrc`: the word `pnpmfile` on a line that is not a comment (read by pnpm 10,
    ignored by pnpm 11 — the stop holds for both, as for the project `.npmrc` in 4.1).

  (amended 2026-12-02, see 15.4) As built the list is wider: pnpm's second user file
  `rc` is read next to `config.yaml` in both folders; a variable that points pnpm at
  another settings file (`…_config_userconfig`, `…_config_globalconfig`) stops the
  run; a setting that moves pnpm's install folders stops the run; and a settings
  file with a backslash or a quoted key is refused instead of being searched.

  The files are read by hiveguard itself; `pnpm config list` is no longer the source
  (R2 b recorded where each route is honoured, not that the listing shows every one).
  `PNPM_PNPMFILE` is not a route (R2 b) and does not stop.
- **Tripwire for all four.** After the manager returns, a `node_modules` folder anywhere
  in the copy → NOT CHECKED, `internal: <manager> installed packages into the copy
  instead of only resolving` — for npm, bun and both Yarn lines. It cannot undo what
  ran; it guarantees that such a run never ends in "clean" and is reported. For pnpm
  the folder is the expected result in a workspace (above) and only triggers the note
  — (amended 2026-12-02 and 2026-12-03, see 15.4 N5) as shipped it is a stop for pnpm
  too; the note path is built and switched off.
  (amended 2026-12-03, see 15.5 YB6) For Yarn the tripwire also covers Plug'n'Play
  files that appear in the copy, and the newer line must have printed its own
  confirmation that it only updated the lockfile.
  This is one of the reasons pnpm `configDependencies` stay a stop (4.1, stop 6; S3):
  resolving them unpacks a package into `node_modules/.pnpm-config` of the copy, also
  outside a workspace, and for pnpm that folder would pass as "the expected result".
- **Note line for bun (after P9, S1).** When `PROJ_MIGRATED_FROM` is set (4.1, "bun in
  a project without `bun.lock`"): `note: this project has no bun.lock: bun starts from
  <name> and writes a new bun.lock`.
- **The pnpm version (after P9, S4).** Which pnpm runs is corepack's decision when
  pnpm is started through it; the copy reproduces that decision only when the
  `packageManager` entry lies inside the copy — 4.1, stop 1, stops the one layout in
  which it does not. Not run: which pnpm corepack starts in the copy when no manifest
  anywhere has an entry (its default — the same in the copy and in the project).
- **Written** (each from a checksum listing of the whole copy before and after):

  | Manager | In the copy | Under `$TMP` | Outside `$TMP` |
  |---|---|---|---|
  | npm | `package.json` (rewritten and reformatted), `package-lock.json`. A lockfile of version 1 is rewritten as version 3 with an extra metadata fetch (N1 #6) — the real install does the same | — | npm's cache |
  | pnpm, no workspace | `package.json`, `pnpm-lock.yaml` | `pnpm/xdg/cache` (registry metadata of the packages looked at, `lockfile-verified.jsonl`), `pnpm/xdg/state` (`pnpm-state.json`) | on Linux nothing (N6); on a Mac not yet listed (T3). When the project pins another pnpm version, pnpm 11 starts that version (N2 #6 — where it keeps the download was not located) |
  | pnpm, workspace | the member's or the root `package.json`, the root `pnpm-lock.yaml`; on pnpm 11.23 also **`node_modules` with the linked packages and `.modules.yaml`**, on 11.29 not | as above, and `pnpm/store` (1.1 MB in N6) | as above |
  | yarn 3 and 4 | `package.json`, `yarn.lock`, `.yarn/install-state.gz` | `yarn/cache` (the tree's archives, packed — 68 files, 2.5 MB for `express`), `yarn/global` (metadata) | with a `packageManager` pin, corepack downloads that Yarn into `$HOME/.cache/node/corepack` on first use — the same download any `yarn` command in the project triggers |
  | yarn 1 | `package.json`, `yarn.lock`; **no `node_modules`** | `yarn/cache` (archives, 5.3 MB for `express`) and `yarn/modules` (the packages **unpacked**, 66 of them, 3.9 MB). Yarn 1 has no lockfile-only or resolve-only mode (its help lists none): unpacking is the only way it resolves | only Node's own compile cache for `yarn.js` under the system temp folder |
  | bun | `package.json`, `bun.lock` | — | bun's cache |

  **Never:** anything in the real project (4.1). **Executed:** no lifecycle script of
  the project or of any package — observed for all five lines with a root project whose
  `preinstall`, `install`, `postinstall` and `prepare` scripts write a marker and a
  dependency with an install script: no marker (N1–N4). A project that pins its own
  manager version (`packageManager`, Yarn's `yarnPath`) makes the manager start that
  version — the user's own tool, the same one the install starts (4.1).
- **List:** the lockfile the settle step of 4.1 names — the one the manager wrote, never
  one the resolver expected (`npm-shrinkwrap.json` is handed to the scanner under the
  name `package-lock.json`). No such file, or an empty one → NOT CHECKED. Baseline per
  4.1. Required names = the spec names
  (`exact`). Skipped name: `hiveguard-resolve`. Minimum:

  | Lockfile | Minimum = distinct `name@version` counted as | Observed (rule = scanner unless noted) |
  |---|---|---|
  | `package-lock.json` | `packages` entries, key not `""`, not `link: true` (`jq`) | V4: 66 and 78; N5: 1, 65, workspace 5 |
  | `pnpm-lock.yaml` | keys of the top-level `packages:` block | N5: 1, 65, workspace 3 |
  | `yarn.lock`, Yarn 1 (first lines say `yarn lockfile v1`) | entry blocks that have a `version` line and whose head does **not** contain `@npm:` | N5: 1, 66. With an alias entry (`"b-dep-none@npm:left-pad@1.1.0"`) the scanner lists only the real package, so counting the alias block gave 67 against 66 — a false stop; alias blocks are left out |
  | `yarn.lock`, Yarn 3+ (has a `__metadata:` block) | distinct values of the `resolution:` lines that contain `@npm:` | N5: 1, 69; workspace 3 against the scanner's 5 (it also lists the members). An alias entry in this format was not in the probe trees; counting by `resolution` names the real package once — N7: an entry `"x@npm:left-pad@1.3.0"` with `resolution: "left-pad@npm:1.3.0"` plus `ms` counts 2, the scanner lists 2 |
  | `bun.lock` | entries of `packages` | N5: 1, 65, workspace 5 |

  The count is a floor (section 3): the scanner listing more is normal. If T3 / T12 find
  a real lockfile on which a rule counts **more** than the scanner lists, the minimum for
  that lockfile format falls back to the number of named specs — the required names hold
  in either case.
- **Failures:** the manager missing → `<manager> is not installed` (no resolution by
  another manager). Non-zero exit or no lockfile → `<manager> could not resolve the tree
  (exit N): <message>`. The message is the first line that matches the manager's
  pattern, else the last non-empty line (2.4):

  | Manager | Looked for first | Observed |
  |---|---|---|
  | npm | `npm error` | exit 1: `npm error code E404` (unknown package), `ERESOLVE` (peer conflict), `ECONNREFUSED` (N1) |
  | pnpm | `ERR_PNPM_`, then a line that starts with `[` and an upper-case code | exit 254: `[ENOENT] ENOENT: no such file or directory, open '…/patches/ms@2.0.0.patch'` (N2 #5) |
  | yarn 1 | a line that starts with `error ` | exit 1: `error Running this command will add the dependency to the workspace root rather than the workspace itself … use the -W flag` (N3) |
  | yarn 3 and 4 | `Usage Error`, `Internal Error`, `Unknown Syntax Error`, then a `YN` line that is not `YN0000` | `Internal Error: ENOENT … stat '.../.yarn/releases/yarn-x.cjs'`; `Usage Error: Missing source for the p plugin` (N3) |
  | bun | `error:` | exit 1: `error: GET https://registry.npmjs.org/… - 404`, `error: ConnectionRefused downloading package manifest …` (N4) |

  What the install itself refuses is refused here by the same manager: Yarn 1 at a
  workspace root without `-W`. Nothing else may be relied on — pnpm 11 and Yarn 4 do
  **not** refuse an add at the workspace root (N2 #8, N3); the package goes into the root
  manifest, as it does in the real install.
- **Where lines:** inside `resolved by <manager> in a throwaway copy of this project
  (<project folder, with ~ for the home folder>) — your project was not touched`, where
  the project folder is the real folder whose lockfile the manager rewrote in the copy
  (the workspace root for a member, the nested project's own folder otherwise); outside `no
  package.json in this folder or above: resolved by <manager> in an empty project — the
  newest mutually compatible versions, as installing here would`; with `-g` `global
  install: resolved by <manager> in an empty project`. Without a lockfile also the "no
  lockfile" line of 2.4. Note line, pnpm when a `node_modules` appeared in the copy:
  `note: pnpm resolves a workspace only by installing it — the packages were downloaded
  into a temporary folder and deleted; no script was run`.
- **Install** (amended 2026-12-02, see 15.4): `npm install <args>` / `pnpm add <args>`
  in the current folder, where a package typed without a version, or with a tag such
  as `@latest`, is replaced by `name@<the version the check resolved>`; a version or
  range the user typed stays as typed. Under `--allow-unchecked` the arguments are
  unchanged. (amended 2026-12-03, see 15.5 YB9) `yarn add <args>` / `bun add <args>`
  follow the same rule; Yarn then saves the exact version to `package.json`, and the
  output says so. Two note lines say what resolves again at install (15.4 N10).

### 5.2 pip

- **What "the current project" means for pip.** pip has no project. `pip install X` reads
  no `pyproject.toml`, no `requirements.txt` and no lockfile from the current folder
  unless one is named with `-r` / `-c` (Y3: the report is identical with and without a
  conflicting `requirements.txt` and `pyproject.toml` in the folder). What decides the
  versions is the **environment pip writes to** — the packages already installed there —
  and the arguments. So the check does not copy anything: it runs pip's own dry run **in
  that environment**, which reads it and writes nothing to it (Y1). This is the target
  environment's resolution itself, not a reconstruction of it.
- **Which Python** — decided once, used for the check **and** for the install:
  1. `VIRTUAL_ENV` is set → `$VIRTUAL_ENV/bin/python`. Not executable → NOT CHECKED,
     `VIRTUAL_ENV points at <path>, which has no python`.
  2. otherwise the first `python3`, else `python`, on the `PATH` **the user called
     hiveguard with** — before hiveguard puts its own tool folders in front (that
     prepending is audit defect P16: an activated environment was passed over). This
     also finds conda and pyenv environments.
  3. none → NOT CHECKED, `python3 is not installed`.
  That Python has no pip (`-m pip --version` fails) → NOT CHECKED, `<path> has no pip`;
  when the environment was made by uv (its `pyvenv.cfg` has a `uv` line) with the hint
  `this environment is managed by uv — use: hiveguard add uv add <package>`.
- **What `--only-binary=:all:` does and does not do (decision D6, probe V1).** Probe P06:
  today's dry run **ran a test package's `setup.py`**. With the switch, pip reads metadata
  from wheels and builds nothing **for packages that come from the index**: a package
  that exists only as source is refused (exit 1), nothing runs. But the switch does
  **not** apply to what the user points pip at directly: for a local folder and for a
  local source archive pip ran `setup.py` during the dry run, switch or no switch (V1
  rows a, a', c, c2 — exit 0, marker present). The report marks such a package
  (`is_direct: true`), but only after its code ran. So D6 holds only together with the
  next rule.
- **Arguments: read before pip starts (critical core E; open question 8).** hiveguard
  walks the arguments once and classifies every word; nothing reaches pip unclassified.

  | Word | Result |
  |---|---|
  | a requirement: `name`, `name<op>version[,…]`, `name[extra,…]…`, optionally followed by `; marker` — letters, digits, `. _ -`, the bracket, the operators `== != <= >= < > ~= ===`, `*` | passed |
  | a word that contains `/` or `\`, or starts with `.` or `~`; that contains `://` or starts with `file:`; that contains `@` (a direct reference, `name @ url`); that ends in `.whl .zip .tar .tar.gz .tgz .tar.bz2 .tar.xz .egg`; a word that names an existing file or folder | → NOT CHECKED, `'<arg>' is a local path, archive or URL: pip runs its build code before anything can be checked` |
  | `-e`, `--editable` (and the joined forms `-e<path>`, `--editable=…`) | → NOT CHECKED, same reason with `'-e <path>'` |
  | `--no-binary`, `--no-binary=…`, `--no-use-pep517`, `--use-pep517` | → NOT CHECKED, `'<flag>' makes pip build packages from source, which runs their code before it can be checked` |
  | `-r <file>` / `--requirement <file>`, `-c <file>` / `--constraint <file>` (joined forms too) | the file is **read by hiveguard first** (below), then passed |
  | understood flags, passed: `-U --upgrade`, `--upgrade-strategy X`, `--user`, `-t --target X`, `--prefix X`, `--pre`, `-i --index-url X`, `--extra-index-url X`, `--trusted-host X`, `--no-deps`, `--force-reinstall`, `-I --ignore-installed`, `--break-system-packages`, `--no-cache-dir`, `--only-binary X`, `--prefer-binary`, `-q`, `-v` | passed |
  | anything else, including `-f --find-links`, `--no-index`, `--root`, `--python`, `--config-settings`, `--group`, `--dry-run`, `--report` | → NOT CHECKED, `'<arg>' is not understood by the check` (2.3) |

  **Requirement and constraint files.** Each file is read line by line (comments and
  line continuations as pip does); every line is classified by the same table: a
  requirement passes; a path, URL, direct reference or `-e` line is refused, naming the
  line and the file; `-r` / `-c` lines are followed, relative to the file that names
  them; an option line passes only if its flag is in the understood list. A line that
  contains `${` (pip expands environment variables in these files) → NOT CHECKED,
  `'<line>' in <file> uses an environment variable; the check cannot tell what pip will
  read`. A file that is missing or unreadable, a `-r` given as a URL, or more than 20
  files in one run → NOT CHECKED with that reason. The files are read once, before pip
  starts; pip reads them again itself — the same window as between the check and the
  install (section 10).

  **Settings that reach pip without being typed** — `PIP_*` environment variables and
  pip's configuration files can add a requirement file, a constraint file, an editable
  install, `find-links` or `no-binary` to every pip command. Before the dry run hiveguard
  reads `<python> -m pip config list` and the `PIP_*` variables. (amended 2026-12-02,
  see 15.6) As built the rule is the reverse of a stop list: **a setting passes only
  if it is on a list of settings known not to change what is installed**; any other
  key → NOT CHECKED, `your pip configuration sets
  '<key>' (<where>), which the check cannot follow`. *To verify by probe **Y4**: what
  `pip config list` prints for file and environment settings, that these keys exist under
  these names, and that a constraint file from the configuration really reaches a dry
  run.* Until Y4 is recorded T5 does not start.

  **What this rule cannot see, and what covers it.** A package from the index whose
  metadata names a dependency by URL: pip refuses such a dependency under the prebuilt
  switch unless it is a wheel, and a wheel is not built. The report check below stays as
  the second line for anything the reader missed.
- **Command:**
  `<python> -m pip install <args> --only-binary=:all: --dry-run --quiet --report $TMP/pip/report.json`
  — `<args>` exactly as the user gave them, after every word has passed the table.
  (amended 2026-12-02, see 15.6) As built, `<python>` is followed by `-P -X utf8` on
  Python 3.11 and later and by `-X utf8` on 3.7–3.10, in the check and in the
  install; Python below 3.7 is "could not be checked".
- **What is checked:** everything the install would **add, upgrade or downgrade** in that
  environment — the report lists the new version of a replaced package (Y1: `urllib3`
  1.26.5 installed, 2.8.0 in the report; the environment's listing byte-identical before
  and after). That is decision D1 by construction: an installed package the add does not
  touch is not in the report.
- **What cannot be reproduced, and where it goes:**

  | Case | Outcome |
  |---|---|
  | a package in the tree exists only as source | NOT CHECKED (D6): `pip could not resolve the tree from prebuilt packages only (exit N): <message>`, hint `a package that exists only as source cannot be checked without running its build code — or the name is misspelt`. V1: exit 1, `ERROR: No matching distribution found for docopt`; the same shape for a name that does not exist, hence the double hint. The line may name a **dependency**, not the package asked for |
  | packages already installed that the new one will use | not checked; **named in the where line** (decision D2, section 12) |
  | a system Python that refuses installs (`externally-managed-environment`) | Y2: on the Homebrew Python the **dry run is never refused** (exit 0, report written); the refusal comes at the install → `✖ install failed`, exit 4, with pip's text. hiveguard never adds `--break-system-packages`; the user may pass it |
  | `is_direct: true` on any entry of the report | NOT CHECKED, `internal: pip reported '<name>' as a direct URL or file install — its build code may already have run`. Second line behind the argument reader; the wording is honest about the order of events |
  | a `.venv` in this folder that is not active | not used — pip would not use it either; a note says so |
  | pip too old for `--report` | NOT CHECKED with pip's message |

- **pip's message** is the **last line that starts with `ERROR:`**. Never the last
  line: pip prints `[notice] A new release of pip is available` after it (V1). No
  `ERROR:` line → the last non-empty line that does not start with `[notice]`.
- **Written:** the report in the temp folder; pip's own download cache (wheels are
  fetched to read their metadata when the index does not serve it separately); nothing in
  the environment (Y1). **Executed:** nothing from the candidates — for index packages by
  the switch (V1 b, d, e), for everything else by the argument reader, which is why the
  reader is core.
- **List:** `jq -r '.install[] | .metadata | "\(.name)==\(.version)"'` → `requirements.txt`
  in the temp folder (today's transfer). Minimum = number of `install` entries. No
  required names (pip normalises and may satisfy the named package from the environment).
  (amended 2026-12-03, see 15.6 Y9) As built there are required names: every package
  the report lists for the install, under the name pip's own report gives it.
  No baseline. V2 confirmed the field names, the empty list (`"install": []`), two
  packages in one call and `-r`; the report also has `requested`, which is not used.
  Fixture: `tests/fixtures/add-tree/pip-report-requests.json`.
- **Empty list** → 2.6, `nothing new would be installed (pip): everything named is
  already present in <prefix>`. (amended 2026-12-03, see 15.1 F9) As built the text is
  `everything named is already satisfied in <prefix> (pip)`, and pip is not started.
- **Where line:** `this is what the install would add or upgrade in <sys.prefix of that
  Python> (<virtual environment | not a virtual environment>); already installed packages
  were not checked`. The prefix and the flag come from one `python -c` call
  (`sys.prefix`, `sys.prefix != sys.base_prefix`).
- **Note lines** (dim; they never change the outcome): a `.venv` or `venv` folder with a
  `pyvenv.cfg` in the current folder that is not the target → `note: this folder has a
  virtual environment (<dir>) that is not active — the install goes to <prefix>`; a
  `uv.lock`, `poetry.lock` or `Pipfile.lock` in the current folder → `note: this project
  is managed by <uv|poetry|pipenv>; pip installs into the environment without updating
  <lockfile>`.
- **Install** (amended 2026-12-02, see 15.6): `<python> [-P] -X utf8 -m pip install
  <args> --only-binary=:all: <name==version for every package of the checked tree>` —
  the same Python, the checked command without the dry run, and the checked versions
  named one by one, so pip installs exactly what was looked up. When the user's
  command or files use pip's hash-checking mode, no versions are added (pip would
  refuse a pin without a hash). Without the prebuilt switch the real install could
  choose a release that exists only as source and build it. Under `--allow-unchecked`
  the install is `<python> [-P] -X utf8 -m pip install <args>`, without the switch
  and without pins.

### 5.3 uv

Two forms, told apart by the first word after `uv`. Both are built (decision D7).

**Tool form — `add uv <package> [--with …]`** (today's meaning, `uv tool install`).
A tool gets its own environment and ignores the project in the current folder, so there
is no project to copy.

- **Arguments:** exactly one package spec (`uv tool install` takes one); `--with <pkg>`
  (repeatable) is carried; anything else → NOT CHECKED. The spec and every `--with`
  value follow the spec grammar of the project form below: a value with `/`, `@`, `://`
  or a leading `.` or `~` → NOT CHECKED, "not a registry package". This is not only
  tidiness: for a local folder `uv pip compile --no-build` exits **0** and prints the
  bare path instead of a `name==version` line (V3) — nothing was built, but nothing was
  resolved either.
- **Command:** the package and every `--with` value, one per line, on stdin of
  `uv pip compile - -o $TMP/uv/requirements.txt --quiet --no-build`.
  (amended 2026-12-02, see 15.7) As built the command runs in an empty folder, with
  `VIRTUAL_ENV`, `CONDA_PREFIX` and `UV_SYSTEM_PYTHON` removed and
  `UV_PYTHON_DOWNLOADS=never`, and only after uv's settings files and the folders
  above have been checked for anything that would make the check and the install
  differ.
  (amended 2026-12-03, see 15.7 U2) "The folders above" now means the folders above
  hiveguard's temp folder only. A `uv.toml`, a `pyproject.toml` with `[tool.uv]` or a
  `.python-version` in or above the user's folder no longer stops the tool form: the
  live run showed `uv tool install` does not read them.
  V3 (uv 0.13.6): with `--no-build` P06's marker does not appear, for `uv pip compile`
  and for `uv tool install`, registry and local alike; a registry package that exists
  only as source is refused (exit 1).
- **List:** the compiled `requirements.txt` (pinned `name==version` lines). Minimum =
  number of such lines; a line that is not `name==version` → NOT CHECKED, `the output of
  'uv pip compile' could not be read`. Required names = the spec and the `--with` names
  (`pep503`) — new in this version: uv resolves into a fresh environment, so a named
  package is always in the tree. No baseline.
- **Failures:** non-zero exit → `uv could not resolve the tree (exit N): <message>`, the
  message being the first line that starts with `error:`, else the first line that
  starts with `  ×` or `Because`, else the last non-empty line; a line that starts with
  `hint:` is printed as the hint.
- **Where line:** `uv tool install ignores the project in this folder: resolved by uv for
  a new tool environment with the default Python`.
- **Install:** `uv tool install <args> --no-build`; plain under `--allow-unchecked`.
  (amended 2026-12-02, see 15.7 and 16.1) The install does **not** name the checked
  versions; the output says so: `uv resolves again at install; a release published
  since the check would not have been checked`.

**Project form — `add uv add <packages…>`** (`uv add`: a dependency of the uv project in
the current folder).

- **Arguments.** Specs: `name`, `name<op>version`, `name[extra,…]` with an optional
  version part. A spec with `@`, `://` or a path → NOT CHECKED, "not a registry package".
  Understood flags, all carried: `--dev`, `--group X`, `--optional X`, `--package X`,
  `--index X`. Others (including `--frozen`, `--script`, `--editable`, `-r`) → NOT CHECKED.
- **Where** (4.1). Inside a uv project: the copy — `pyproject.toml` files, `uv.lock`,
  `uv.toml`, `.python-version`; a `uv.toml` in a folder above the project is copied to
  the matching place above the copy (R5 c: uv reads it). **Outside a project there is nothing to imitate**: `uv
  add` itself refuses → NOT CHECKED, `no pyproject.toml in this folder or above: 'uv add'
  needs a project`, hint `to install a tool: hiveguard add uv <package>`.
- **Command** (cwd = the working folder of the copy):
  `uv add <specs> <flags> --no-sync --no-build`, with
  `UV_PROJECT_ENVIRONMENT=$TMP/uv/env`. **`--no-build` is a condition of this form, not
  a tidiness** (R5 d): it is what makes uv refuse a member or path source without a
  `[project]` table instead of building it, and 4.1 no longer stops such a project
  itself. A resolution argv without it must not be producible. U1 (uv 0.13.6): exit 0; the command writes
  `pyproject.toml` and `uv.lock` in the copy and nothing else — the environment folder
  is **not** created; the project's own source is not needed; a workspace resolves from
  its `pyproject.toml` files, from the root with `--package` and from the member's
  folder (member manifest, root lockfile).
- **A project that computes its own metadata — the one case where `--no-build` does not
  hold.** U1: for `dynamic = ["version"]`, uv did not refuse; it downloaded the build
  backend the manifest names (setuptools) and ran it. In the bare copy the backend
  failed (`Call to setuptools.build_meta.get_requires_for_build_editable failed`, exit
  1); in a full project tree with a `setup.py` the same command exited 0 **and
  `setup.py` ran**.

  *What the copy contains, and why project code cannot run in it:* `pyproject.toml`
  files, `uv.lock`, `uv.toml` (also those of the folders above the project, 4.1 stop
  2), `.python-version` — no `setup.py`, no source folder, no
  in-tree build backend (`backend-path` points at files that are not there). What can
  still run if uv starts a backend is the build tooling the manifest names in
  `[build-system] requires`: third-party packages chosen by the project's author,
  downloaded by uv, not the project's source and not the packages being added.

  *The outcome:* the check does not let it get that far. The content stop of 4.1 ends
  the run **before uv starts** whenever a copied `pyproject.toml` declares `dynamic` →
  NOT CHECKED with the message and hint given there. Should uv fail on a build backend
  anyway (stderr has `The build backend returned an error` or `Failed to build`) →
  the ordinary `uv could not resolve the tree (exit N): <first error: line>` with the
  hint `uv had to run this project's build to resolve it; the check copies only the
  manifest`.

  *No switch is named here, and none exists* (probe U3, run in P6 on uv 0.13.6,
  `docs/audit/2026-12-01-add-tree-probes-P6.md`): a project or workspace whose metadata
  is fully static starts no backend, with or without `--no-build`; a backend starts
  exactly when some project of the workspace declares `dynamic`, and neither
  `--no-build-package` nor `--no-editable` prevents it. So the `dynamic` stop reads
  every copied `pyproject.toml`, and it is the whole protection (R5 e, uv 0.13.10: the
  same, also for the key spelled with `\u`, `\U` or `\x`). The project-form half of T13
  no longer waits for a probe.
- **A source-only dependency:** refused by uv, nothing built (U1: `uv add pycrypto` exit
  1, hint `Wheels are required for pycrypto because building from source is disabled`;
  a local folder as the dependency: exit 2, `error: Building source distributions is
  disabled`, marker absent) → NOT CHECKED as pip (D6).
- **A spec that names a package the project already depends on** replaces the project's
  own requirement (U1: `idna>=3` over `idna<3`, exit 0, idna moves 2.10 → 3.20). No
  special handling is needed, and none is added: a named package always counts
  (section 3), and a version that differs from the baseline is new. "Versions the
  lockfile pins stay" is true for everything the add does not name.
- **Written:** `pyproject.toml` and `uv.lock` in the copy; uv's cache. No environment.
  **Executed:** nothing from candidates (V3, U1); nothing of the project, by the
  `dynamic` stop (U3: a static project starts no backend).
- **List:** the `uv.lock` the settle step of 4.1 names; baseline per 4.1. Minimum = number of `[[package]]`
  blocks whose `source` is a registry — a floor: the scanner listed that number or more
  on three lockfiles (U2: 5 against 6, 22 against 22, 2 against 3; the extra entries are
  the project installed in editable form and a workspace member — section 3). Required
  names = the spec names without extras and version (`pep503`).
- **Failures:** as the tool form. Observed (U1): unknown package exit 1, `Because <name>
  was not found in the package registry …`; a real conflict exit 1, `Because
  requests>=2.34.0 depends on urllib3>=1.26,<3 and your project depends on
  urllib3<1.20 …`; outside a project exit 2 (stopped earlier, above).
- **Where line:** `resolved by uv in a throwaway copy of this project (<project folder>,
  as in 5.1) — your project was not touched`; without a `uv.lock` also the "no lockfile" line.
- **Install:** `uv add <args> --no-build` in the current folder; plain `uv add <args>`
  under `--allow-unchecked`. (amended 2026-12-02, see 15.7 and 16.1) Not pinned to
  the checked versions; the same note line as the tool form is printed. As built the
  resolution also runs with `UV_PYTHON_DOWNLOADS=never`, `--index` is accepted only
  as an `https://` address without credentials, and a lockfile entry that does not
  come from a registry stops the run.

`add uv pip install …` and `add uv tool install …` are not forms of this command: `pip`
or `tool` as the first word → NOT CHECKED, `'uv <word>' is not covered — a tool: hiveguard
add uv <package>; a project dependency: hiveguard add uv add <package>` (section 10).

### 5.4 gem

- **Arguments** (amended 2026-12-02, see 15.8): every word is read first. An option is
  looked up in a table of the `gem install` options (abbreviations as RubyGems
  accepts them); an option outside the table, and the options that would install,
  read a Gemfile, read local `.gem` files or name another source, end the run as
  "could not be checked". What passes is handed to gem unchanged. A word that does
  not start with `-` and
  contains `/` or ends in `.gem` → NOT CHECKED, `local .gem files are not covered`.
  Before gem runs, the gem settings files and the current folder are checked too
  (15.8).
- **Command:** `gem install --explain <args>` in the user's real gem environment.
  Observed on RubyGems 3.0.3.1 (host, V7a) and 3.5.22 (Docker, V7b), the same shape on
  both: exit 0; **one `Gems to install:` header per named gem**, each followed by that
  gem's `  name-version` lines, so a gem needed by two named gems is printed twice;
  **a named gem is listed even when that exact version is already installed**; an
  unknown gem exits 2 with `ERROR:  Could not find a valid gem '<name>' (>= 0) in any
  repository`; nothing written to an isolated `GEM_HOME`; slow (71 s for two gems on the
  system Ruby). **Verdict V7a: different in detail** — the same differences as V7b.
- **Written:** RubyGems' spec cache. **Executed:** nothing; no gem is fetched.
- **List — the readings rule (critical core).** `http-2-1.3.0` is the gem `http-2`; a
  platform gem prints `name-version-cpu-os[-osversion]`. No rule picks one reading
  correctly for both, so **every** reading becomes a lockfile entry: for each
  `-`-separated segment after the first that starts with a digit, one `name (version)`
  pair. Extra pairs can only add findings, never hide one. A line with no reading, or
  output without the header → NOT CHECKED, `the output of 'gem install --explain' could
  not be read`. The pairs are written as a minimal `Gemfile.lock` (`GEM` / `specs:` block),
  which the scanner was observed to read. The transform is unchanged by the probes: it
  already skips every header line and reads every indented line, so repeated headers
  need no new rule; repeated lines give repeated pairs, which are **de-duplicated**
  before writing. Minimum = number of **distinct** explain lines. No required names
  (as built, still none: the option table of 15.8 could now tell gem names from
  option values, but the resolver hands the gate an empty list of required names —
  one explain line can stand for several name readings, so there is no single name
  to require). (amended 2026-12-03, see 15.8 R4) As built the required names are
  every gem written to the lockfile handed to the scanner; each must come back.
- **No "nothing to check" for gem.** Because a named gem is always listed, exit 0 with a
  header and no gem line does not mean "everything is present"; it is unreadable output
  → NOT CHECKED as above. Section 2.6 applies to pip only.
- **Failures:** non-zero exit → `gem could not resolve the tree (exit N): <message>`,
  the message being the first line that starts with `ERROR:`, else the last non-empty
  stderr line.
- **Where line — what `add gem` checks (G2).** The list RubyGems prints is every gem
  the install would **use**, not only what it would install: with `rack` 3.2.9 already
  installed, `gem install --explain sinatra` still lists `rack-3.2.9`; with only an
  older satisfying `rack` 3.0.0 installed it lists `rack-3.0.0` — the installed
  version, which the real install then leaves in place; Ruby's default gems the tree
  uses (`base64`, `logger`) are listed too. The line says so:
  `checked: every gem this install would use — also the ones already installed, at the
  version that is installed.`
  **Consequence, stated because it differs from the project managers:** gem has no
  "before" list, so a finding on a gem that is already installed and that the new gem
  will run on counts like any other and stops the add (section 11). The finding names
  gem and version, which is the installed one. For pip the D2 wording stays as it is
  (5.2): there the report was observed to leave out what is installed and untouched
  (Y2: `certifi`).
- **Install:** `gem install <args>`.

### 5.5 cargo

- **Arguments.** Specs: `crate`, `crate@version`. Understood flags: `--version|--vers X`
  (one crate only), `--features|-F X` (repeatable), `--no-default-features`, `--locked`,
  `--bin X`, `--bins`, `--profile X`, `--debug`, `-j N`, `--root X`, `-q`,
  `-v`. (amended 2026-12-02, see 15.9: `--example` and `--examples` are refused, and
  a version must be a full `N.N.N` or a requirement that starts with an operator.)
  `--all-features` → NOT CHECKED, `'--all-features' is not covered; name the
  features with --features`. `--git`, `--path`, `--registry`, `--index` → NOT CHECKED,
  `'<flag>' installs are not covered (the crate does not come from crates.io)`.
  (amended 2026-12-03, see 15.9 C5) Another registry can also come from cargo's
  configuration files without any flag; those files are read before cargo runs, and a
  default registry or a replacement of crates.io named there stops the run.
  Crate name, version and feature names are validated against fixed character sets before
  they are written into a manifest; anything else → NOT CHECKED.
- **Commands, per crate** (`$TMP/cargo/<i>/`; `cargo install` resolves each crate on its
  own):
  1. a manifest for a package `hiveguard-resolve` (`publish = false`) whose only
     dependency is the crate, with the version requirement (`=X` for a bare
     `MAJOR.MINOR.PATCH`, cargo install's rule) and the features; an empty `src/lib.rs`;
  2. `cargo generate-lockfile --manifest-path …` — observed: exit 0, only the registry
     index is read, 0 `.crate` files, no `target/`; unknown crate exits 101;
  3. the crate's **published** lockfile: `curl -fsSL` of
     `https://static.crates.io/crates/<name>/<name>-<ver>.crate` into the temp folder,
     `tar -tzf` to list it, `tar -xzOf … <name>-<ver>/Cargo.lock` to print the one member.
     The archive is never unpacked.
- **Why two trees.** Which lockfile `cargo install` uses depends on the cargo version and
  on `--locked` (the installed manual and the online page disagree); for ripgrep 14.1.0
  the two trees share 4 of 54 versions. Both are scanned; the outcome is the worse.

  | Published lockfile (critical core) | Result |
  |---|---|
  | archive downloaded and listed, the member exists, extracted non-empty | both lockfiles scanned |
  | archive downloaded and listed (non-empty listing), no such member | the fresh tree is the only one — checked |
  | anything else (download, listing or extraction failed or empty, time limit) | → NOT CHECKED, `the lockfile '<crate>' was published with could not be read: <curl or tar message>` |

  (amended 2026-12-02, see 15.9) As built the first row has four more conditions,
  each a NOT CHECKED of the third row's form when it fails: the downloaded archive
  has the checksum the fresh resolution recorded for that crate; the archive holds
  the crate's `Cargo.toml` and no file name outside printable ASCII; the lockfile is
  listed exactly once and under exactly its expected name; and the lockfile, read
  line by line, lists the crate itself at that version and nothing that does not
  come from crates.io.

- **Written:** temp folder; the registry index cache in the user's cargo home.
  **Executed:** nothing — no build script, proc-macro or compile step at resolution.
- **List:** the lockfiles. Minimum per lockfile = number of `[[package]]` blocks with a
  `source =` line. Required names = the crates (case-insensitive, `-`/`_` folded). Skipped
  name: `hiveguard-resolve`.
- **Where line:** `two trees per crate: a fresh resolution and the lockfile the crate was
  published with (cargo may use either)`; the count line reads `tree checked: <N> packages
  freshly resolved + <M> from published lockfiles (cargo)`.
- **Install** (amended 2026-12-02, see 15.9): `cargo install` with every crate named
  as `crate@<the checked version>` and, when every crate's published lockfile was
  checked, with `--locked`, so cargo builds exactly the checked dependency versions.
  A crate published without a lockfile is installed without `--locked` and the
  output says that cargo resolves again. Under `--allow-unchecked`: `cargo install
  <args>` as typed.

### 5.6 go

- **Arguments.** Targets: package paths, all with `@version` or all without (mixed →
  usage error, exit 2). Understood flags: `-v -x -trimpath -ldflags X -gcflags X`;
  `-tags X` is carried into the resolution. Others → NOT CHECKED.
- **Environment of every go call in the check:** `GOMODCACHE=$TMP/go/modcache`,
  `GOFLAGS=-modcacherw`, `GOTOOLCHAIN=local`, `GOWORK=off`. Proxy, private-module and
  checksum settings stay the user's. Observed: the user's module cache is untouched, no
  binary is produced, source archives are downloaded and unpacked into the temp cache and
  deleted with it. `GOTOOLCHAIN=local` on purpose: a target that needs a newer Go fails to
  resolve instead of downloading and running another toolchain during the check.
(amended 2026-12-02, see 15.10) As built, four stops come before any resolution: the
user's own `GOFLAGS` may hold only flags from a short list; a project that builds
from its `vendor` folder is not covered; a `go` or `toolchain` line that asks for a
newer Go than the local one is not covered (the install would switch toolchains); and
a `go version` answer that cannot be read is not covered.

**Mode A — target with a version** (`pkg@v1.2.3`, `pkg@latest`), anywhere. Observed in the
first session:
`go mod init hiveguard.invalid/resolve`, `go get <target>` in `$TMP/go/<i>/`; the temp
`go.mod` lists every module; it equals the modules that provide the compiled packages
(`go list -deps`) for both samples. `go install pkg@version` ignores the current project,
so this is the selection the install uses.
List: the temp `go.mod`. Minimum = number of distinct modules from
`go list -deps -f '{{with .Module}}{{.Path}}{{end}}' <target without version>`.
Required name = the module that provides the target. Skipped name: `stdlib`.
The gate's Go flag (section 3) applies here as well: the temp folder has a `go.mod` and
no source, the situation in which V5(d) saw a clean tree exit 127. (V5 ran hand-written
files; T7's live check runs a clean mode A target end to end.)

**Which mode** is decided from two `go env` calls (amended 2026-12-02, see 15.10: as
built it is one call, `go env GOMOD GOWORK GOFLAGS`, with `GOTOOLCHAIN=local` and
nothing else changed) made **in the user's own environment**
— before the check sets `GOWORK=off` for its own calls, which would make the first one
print `off` (V6): `go env GOMOD` is `/dev/null` or empty → no project (mode C);
`go env GOWORK` — empty or `off` means "no workspace", any other value is a workspace.

**Mode B — no version, inside a project.** `go install pkg` builds the tool with the
versions the project's `go.mod` selects. Run and confirmed by V6 (go on this machine,
fixture `tests/fixtures/add-tree/go-list-modb.txt`).
1. A workspace (above) → NOT CHECKED, `Go workspaces (go.work) are not covered`.
2. **A target of the project's own module is recognised before Go runs.** Go's message
   cannot tell it apart: for a package of the main module and for a package no required
   module provides, the copy gives the same line (V6 b, c). So: the module path is read
   with `go mod edit -json` in the project (*to verify by probe **G1**: the command, the
   field, that it writes nothing*); a target that equals the module path or starts with
   it plus `/`, or that starts with `.` → NOT CHECKED, `<target> is part of this
   project, not a package to add — use: hiveguard scan`. Until G1 is recorded T7 does
   not start.
3. Copy `go.mod` and `go.sum` (nothing else) to `$TMP/go/proj/`.
4. In the copy, the command of the fixture, verbatim:

       go list -mod=readonly -deps [-tags X] -f '{{.ImportPath}} {{with .Module}}{{.Path}} {{.Version}} main={{.Main}}{{with .Replace}} replace={{.Path}} {{.Version}}{{end}}{{end}}' <targets>

   One line per package; a standard-library package prints its import path and nothing
   else. `-mod=readonly` is essential: it fails where the install would fail instead of
   quietly adding the newest version. Observed: exit 0, the two copied files
   byte-identical afterwards and still alone in the folder.
5. Transfer (critical core): lines with no module are dropped (standard library); one
   `path version` pair per distinct module; a `replace=<path> <version>` part replaces
   both; **a `replace=` part with an empty version is a local folder** (the only mark —
   the line ends in `replace=../localdep ` with a trailing space) → NOT CHECKED, `the
   project replaces <module> with a local folder`; any line with `main=true` → the
   NOT CHECKED of step 2 (second line behind it). A local `replace` that the target does
   not use does not appear in the listing and does not stop anything (V6 d) — which is
   right: the tool is not built from it.
6. The pairs are written as a `require` block of a synthetic `go.mod` in `$TMP/go/list/`
   whose `go` line is the local Go version. Minimum = number of pairs — **the module
   count, never the scanner's own "found N packages"** (the gate counts what it parses);
   required names = the modules providing the targets. The scanner reads such a file
   (V5d) when the gate adds its Go flag (section 3).

   The project's own `go.mod` is not scanned instead: it lists modules the tool does not
   use, and — for a tool that lives in a dependency — may not list modules the tool does
   use.

**Mode C — no version, outside a project.** `go install pkg` without a version is refused
by Go outside a module (V6: exit 1, `go: 'go install' requires a version when current
directory is not in a module`), so "what installing there would do" has no
literal meaning. The check treats the target as `pkg@latest` (Go's own "newest" query —
hiveguard still picks nothing), runs mode A, and the install names the exact version
that `@latest` resolved to in the check (amended 2026-12-02, see 15.10; before: "the
install uses the same `@latest`").
The output says so (decision D4).

There is no "add this package to the project" mode (`go get`): decision D4 keeps the
meaning of `go install`.

- **Failures:** go missing → `go is not installed`; non-zero exit →
  `go could not resolve the tree (exit N): <message>`. The message: the first `go: `
  line that is not a download line; in mode B, where `go list` prints its error without
  that prefix, the first non-empty stderr line. Two mode B messages get a hint (V6):
  `cannot find module providing package <pkg>: import lookup disabled by -mod=readonly`
  → hint `this project's go.mod does not require a module that provides <pkg> — go
  install would fail the same way; name a version (<pkg>@latest) to install it on its
  own`; `<module>@<version>: replacement directory <path> does not exist` → the
  local-folder reason of step 5.
- **Where lines:** A `resolved in an empty module at the version you named`; B `resolved
  with this project's go.mod, in a throwaway copy — the tool is built with your project's
  versions`; C `no version given and no go.mod in this folder: checked <target>@latest in
  an empty module — that is what will be installed`.
- **Install** (amended 2026-12-02, see 15.10): modes A and C — `go install <flags>
  <target>@<the version the check resolved>` for every target, with the line `checked
  <target>@<typed> = <resolved>; installing exactly that`; mode B — `go install
  <args>` unchanged (the project's `go.mod` decides, as in the check). Under
  `--allow-unchecked` the typed words are installed; (amended 2026-12-03, see 15.10
  O1) where the typed word has no version and Go would refuse it as typed, the
  unchecked command is the target at `@latest`; a local target (`./x`) has no
  unchecked command.
- **Go's own advisories (decision D3, as the probe leaves it).** D3 says: advisories in
  the standard library never stop `add go`; one dim line with the count and "update Go".
  V5(d) looked for the `stdlib` entry the earlier design session had seen and did not
  find it: for a hand-written `go.mod` with no source next to it — `go` line `1.27.3`,
  `1.21.0` or `1.16`, with or without a `toolchain` line — the scanner's JSON has no
  standard-library package at all (its stderr says "found 4 packages" where the JSON
  lists 3). A `stdlib` entry does exist in other conditions: the repository's fixture
  `advisory-details.json`, taken from a real project, has one. So:
  - the **stop rule of D3 stays** exactly as decided: `stdlib` is a skipped name, and
    if the scanner lists it, its findings go to the count line of 2.4 and never to the
    outcome;
  - the **count line cannot be produced from this scan** in the normal case. It is not
    produced from another source either: the only other source would be a second
    advisory lookup that hiveguard assembles itself (name `stdlib`, the local Go
    version), which is exactly the hand-made query this build removes (defects P02,
    P03). Instead `add go` prints the plain line of 2.4, `the Go toolchain itself (<go
    version>) is not covered by this check`. A scan of a real project folder is
    where a `stdlib` entry was seen (the fixture above).
  This changes what the user sees compared with D3's wording, in the direction of saying
  less; it is listed under "decided without a question" in section 11.

### 5.7 Composer

Everything here is from the Docker probes of 2026-11-30 (Composer 2.8.12, PHP 8.4.14)
unless marked.

- **Arguments.** Specs: `vendor/name`, `vendor/name:constraint`, `vendor/name=constraint`,
  `vendor/name@constraint`. Understood flags, all carried into the resolution: `--dev`,
  `-w --update-with-dependencies`, `-W --update-with-all-dependencies`, `--prefer-stable`,
  `--prefer-lowest`, `--ignore-platform-reqs`, `--ignore-platform-req=X`,
  `--sort-packages`. Others (including `-d/--working-dir` and the `global` form) → NOT
  CHECKED: a flag that redirects Composer must never reach a command that writes
  `composer.json`.
- **Preconditions.** `composer` on `PATH`, else `composer is not installed`. The `COMPOSER`
  environment variable set → NOT CHECKED, `the COMPOSER variable points Composer at another
  manifest; not covered`.
- **The user's global Composer configuration stops the run when it can change what is
  resolved.** The check runs with an empty Composer home, the install with the user's.
  Where the configuration is (V11, read from Composer's own rule and confirmed by
  `composer config --global home`): `$COMPOSER_HOME/config.json` when that variable is
  set, and no other; otherwise **both** `${XDG_CONFIG_HOME:-$HOME/.config}/composer/config.json`
  and `$HOME/.composer/config.json` are looked at — Composer uses one of the two by a
  rule that depends on which `XDG_*` variables exist; checking both is a safe superset.
  (`repositories` in the home's `composer.json` do not take part in a `require` — V11 —
  and are not looked at.) In a file found there:
  - a `repositories` key → NOT CHECKED, `your global Composer configuration adds package
    repositories (<file>); the check runs with an empty Composer home and would not see
    them`. Without this stop the check could resolve a private package's name from the
    public registry and call a different package clean;
  - a `config` key other than the ones known not to change resolution (`process-timeout`,
    `cache-dir`, `cache-files-dir`, `cache-repo-dir`, `cache-vcs-dir`, `cache-ttl`,
    `cache-files-ttl`, `cache-files-maxsize`, `htaccess-protect`, `discard-changes`,
    `notify-on-install`, `sort-packages`, `optimize-autoloader`, `bin-dir`,
    `github-oauth`, `gitlab-oauth`, `gitlab-token`, `http-basic`, `bearer`) → NOT
    CHECKED, `your global Composer configuration sets '<key>' (<file>), which may change
    what gets installed; the check runs with an empty Composer home`. This catches
    `platform`, `secure-http`, `preferred-install` and — the reason the rule was widened
    — `audit.block-insecure`, which on Composer ≥ 2.9 decides whether a vulnerable
    version can be resolved at all (V9). A file that is not valid JSON → NOT CHECKED.
  - (amended 2026-12-02, see 15.11) As built, globally installed plugins stop the run
    as well: a global `composer.json` that requires any package or has an
    `allow-plugins` key, and a global installed-packages list that holds a package of
    type `composer-plugin`. The check runs without plugins and the install runs with
    them.
- **(amended 2026-12-02, see 15.11) The project's own manifest and the resolved
  lockfile are read as well.** A project that allows a plugin outside a short list of
  plugins known not to change what is installed, that pins Symfony versions through
  Flex, that merges other manifests, or that declares any repository other than a
  Composer-type one, is "could not be checked"; so is a resolved tree with a
  development version, a package without a downloadable archive, or an archive from
  a host that is neither a known download host nor a repository the project
  declares.
- **A local repository in the project** stops the run before Composer starts (the
  content stop of 4.1; V8 B).
- **Throwaway project** `$TMP/composer/proj/`, made by the shared project copy of 4.1
  (Composer's row: the current folder only — also when that folder is `$HOME`; the
  "file above the project" stops do not apply, because Composer does not use a
  `composer.json` from a folder above without asking; the settle step applies with the
  current folder as the only candidate):
  - inside a project: a copy of `composer.json` and, if present, `composer.lock`. **Nothing
    else** — no `vendor/`, no `auth.json`, no project code. The original lockfile is also
    kept as the baseline (`$TMP/composer/before/composer.lock`) when it lists at least one
    package. V8 C: a copy without `vendor/` and a copy with it resolve to the same
    `composer.lock`, byte for byte (monolog 2.11.1, psr/log stays 1.1.4).
  - outside a project: empty.
- **Command** (cwd = the throwaway project):

      env -u COMPOSER COMPOSER_HOME=$TMP/composer/home COMPOSER_CACHE_DIR=$TMP/composer/cache \
        composer require --no-install --no-scripts --no-plugins --no-interaction <specs> <flags>

  | Property | Evidence |
  |---|---|
  | resolves and writes `composer.json` + `composer.lock`, no `vendor/` | probe 1a, 2 |
  | downloads metadata only — no package archive | probe 1a (cache holds `repo/` only, no `files/`) |
  | with `--no-install` alone the **root project's scripts run** (`pre-command-run`, `pre/post-update-cmd`); with `--no-scripts` none | probe 3 |
  | a **globally installed plugin is activated** unless `--no-plugins` or an empty Composer home; both are applied | probe 3, cases A–C |
  | scripts of dependencies never run; `autoload` `files` entries are not loaded | probe 3 |
  | inside a project the constraints decide: 2.11.1 / 1.1.4 versus 3.13.0 / 3.0.2 bare | probe 4 |
  | the original project is byte-identical afterwards | probe 4 (checksum before = after) — here by construction: the command never runs there |
  | on failure no partial `composer.json` / `composer.lock` is left | probe 6 |
  | the exact line above on the probe-3 fixture, with a plugin installed in the user's global home: exit 0, **no marker** | V8 A (2.8.12) |
  | two specs with `--dev` in one call land in `packages-dev` | V8 D |
  | the temp cache holds `repo/` only; the temp home holds `.htaccess` only | V8 E |

- **Written:** the temp folder only. One write outside it was observed and is now
  prevented: when Subversion is installed, Composer's probing of version-control tools
  makes `svn` create `$HOME/.subversion/` (V8 E; C1: with `svn` on `PATH` the folder
  appears — `README.txt auth config servers` —, with `svn` removed it does not, exit 0
  both times). It is `svn`'s own first-run configuration, not package content, but the
  check must not write into the home folder. Redirecting `HOME` is still rejected (it
  would hide the user's credentials and proxy settings from Composer). Instead:
  - `$HOME/.subversion` **exists and is complete** before the run — the regular files
    `README.txt`, `config`, `servers` and the folder `auth` are all there → nothing to
    prevent; Composer runs with the user's `PATH` (a project with Subversion
    repositories keeps working). C2: such a folder was byte-identical after the run,
    no file added;
  - it does **not** exist, **or one of those four is missing**, and `svn` is on
    `PATH` → for the resolution call only, a
    folder `$TMP/composer/nosvn/` holding an `svn` that prints nothing and exits 127 is
    put first in `PATH`, so the real `svn` is never started by the check. This is not a
    way around the bumblebee guard — `composer` itself is reached exactly as before
    (6.1). A project that really needs Subversion then fails in Composer → the ordinary
    "could not resolve" reason, with the hint `the check hid svn from Composer so that
    it would not write into ~/.subversion; run svn once yourself, then repeat`;
  - after a run in which `svn` was hidden: the folder exists and did not before →
    NOT CHECKED, `internal: the check created <path>`; it existed incomplete and the
    list of names directly in it is no longer the same → `internal: the check wrote
    into <path>` (it cannot undo; it guarantees the run is not called clean).

  *Probe C2 was run in P9 (Docker, Composer 2.8.12, Subversion 1.14.5) and the rule
  above is built from it; the fail-closed stop of the previous version is gone.* With
  an `svn` first on `PATH` that exits 127, Composer resolved as in the image without
  Subversion — exit 0, the same `composer.lock` — and no `~/.subversion` appeared. A
  complete folder was left untouched. **An incomplete one was not:** in a folder
  holding only `config` and `servers`, `svn` added `README.txt` and created `auth/`
  (the two existing files unchanged) — which is why "exists" became "exists and is
  complete". One half was not run: Subversion from Homebrew on a Mac (9.4). The rule
  does not depend on it — the hiding never starts the real `svn`, and "the folder
  appeared / changed" is checked on every platform.
  **Executed:** PHP runs Composer itself; no script, no plugin, no package code.
- **List:** `$TMP/composer/proj/composer.lock`. Minimum = number of entries in `packages`
  plus `packages-dev` (`jq`). Required names = the spec names, lower-cased. Baseline as
  above: the outcome counts packages that are new or changed by this add; findings in
  packages the project already had go to the "already in your project" line (decision D1,
  section 3). V5(c): the scanner lists `packages-dev` (fixture
  `composer-guzzle-6.5.0-dev.lock.json`, 5 of 5 listed).
- **Failures** (probe 6, V8, V9) — all → NOT CHECKED with
  `composer could not resolve the tree (exit N): <message>`, the message being the first
  line that matches, in this order:
  1. `Could not find a matching version of package …` (exit 1);
  2. the first `- …` line under `Problem 1`, joined with its continuation lines (exit 2,
     unsatisfiable — in a project it names the conflicting constraint);
  3. `curl error …` (exit 1 bare, 100 in a copy);
  4. the first non-empty line after a line of the form `In <File>.php line <N>:`
     (Composer's internal errors — V8 B: `The url supplied for the path (pkgs/*)
     repository does not exist`);
  5. else the last non-empty line that is not Composer's usage line (a line that starts
     with `require [`) and not one of its notices (`Plugins have been disabled …`,
     `Installation failed, deleting …`, `Do not run Composer as root …`).
- **Composer 2.9 and later refuses a vulnerable version itself — and the check leaves
  it that way.** V9 (2.11.3): `composer require guzzlehttp/guzzle:6.5.0` → exit 2,
  `… found guzzlehttp/guzzle[6.5.0] but these were not loaded, because they are affected
  by security advisories ("PKSA-…", …)`; 2.8.12 resolves the same spec. A switch exists
  (`COMPOSER_NO_SECURITY_BLOCKING=1` in the environment is honoured by 2.11 and ignored
  by 2.8). **It is not set.** With it the check would resolve a tree with the affected
  versions *loaded*, while the install — the user's plain `composer require` — resolves
  with them *not loaded*: for a range, the check could look at 6.5.0 and the install
  pick another version or fail. The checked tree must be the one the install produces.
  So this case is NOT CHECKED with its own reason, recognised by `affected by security
  advisories` in the message of rule 2:
  `Composer itself refuses <package>: every version that matches has known security
  advisories (<first ids>)`, hint `Composer would refuse the install as well —
  --allow-unchecked does not change that; choose another version`. The exit code is 3
  like every NOT CHECKED; the outcome word is not "findings", because hiveguard did not
  scan anything — it reports what Composer said.
  A user who sets the variable (or `--no-blocking`-style configuration) themselves: the
  variable is inherited by the check and by the install alike, so both resolve the same
  tree and the scanner reports the findings; a `config.json` setting is caught by the
  global-configuration stop above. A project that already locks a vulnerable version
  and adds an unrelated package resolves normally (V9, exit 0) — decision D1 is not
  disturbed.
- **Where lines:** inside `resolved in a throwaway copy of this project's composer.json and
  composer.lock — your project was not touched`; outside `no composer.json in this folder:
  resolved in an empty project — Composer picked the newest mutually compatible versions,
  as installing here would`.
- **Install (new):** `composer require <args>` in the current folder — the user's normal
  Composer with their own configuration (probe 7a: creates `composer.json`,
  `composer.lock`, `vendor/`). `composer global require` is not offered.
  (amended 2026-12-02, see 15.11 and 15.12) The install is not pinned to the checked
  versions, and it runs the project's own scripts and the plugins the project
  allows — the check ran with both off. "Clean" is about the packages, not about
  what the project's scripts do at install.

## 6. What is downloaded, what can execute

| Manager | Downloaded during the check | Written outside the temp folder | Candidate code executed? | Basis |
|---|---|---|---|---|
| npm | registry metadata | npm's cache | no (`--ignore-scripts`, lock only) | N1, V4 |
| pnpm, no workspace | registry metadata | nothing on Linux with the two `XDG_*` variables (N6); (amended 2026-12-03, see 15.4 N11) pnpm 12.25.1 also left zero-byte store lock files directly under `/tmp` until a third variable was added; with it nothing is left; on a Mac not listed (16.13) | no (`--ignore-scripts`, lock only, project hook file refused) | N2 |
| pnpm, workspace | metadata; on pnpm 11.23 **also the tree's package archives, linked into the temp copy** (11.29: lockfile only) | nothing on Linux with `--store-dir` and the two `XDG_*` variables (N6); on a Mac to be listed by T3 — the workspace path is "could not be checked" until then | no: no script of the project, of a local or of a registry dependency ran, also when the workspace allowed the builds (N6 c, `strace`) | N2, N6; D9 |
| yarn 3 and 4 (amended 2026-12-03, see 15.5 YB1) | metadata and package archives (kept packed, in the temp cache) | nothing with the six settings; a pinned Yarn version is downloaded by corepack into the user's cache | no — the link step is never reached (`--mode=update-lockfile`); the scripts setting alone would not stop the project's own scripts in a full install (N7) | N3 (4.19.0), N7 (3.8.7); Yarn 2 not covered |
| yarn 1 | metadata and package archives, unpacked into the temp modules folder | nothing but Node's compile cache | no (`--ignore-scripts`) | N3 (1.22.22) |
| bun | registry metadata | bun's cache | no (`--ignore-scripts`, lock only) | N4 |
| pip | metadata, wheels when needed for metadata | pip's cache; nothing in the target environment | no for index packages (`--only-binary=:all:`, V1 b d e); a local path, archive or URL **would** run and is refused before pip starts | V1, Y1; the argument reader is core E; settings from configuration **to verify Y4** |
| uv, tool form | the same | uv's cache | no with `--no-build` | V3 |
| uv, project form | the same | uv's cache | no for dependencies (U1); the project's own build backend would be started for `dynamic` metadata — stopped before uv runs | U1; U3 (P6): a static project starts no backend; R5 d, e |
| gem | spec metadata | RubyGems' spec cache | no | V7a (3.0.3.1), V7b (3.5.22) |
| cargo | index entries; one `.crate` per crate, listed, never unpacked | index cache in cargo home | no | run 2026-11-29 |
| go | `go.mod` files and source archives into the temp module cache | nothing | no — Go has no install hooks, nothing is built | run 2026-11-29 (mode A); V6 (mode B) |
| Composer | package metadata | nothing: `svn` is hidden from Composer when `~/.subversion` does not exist yet (C1; 5.7) | no — scripts and plugins off, empty home | Docker probes 1, 3; V8 |

Project code is not executed either: lifecycle scripts of the root project are off for
every manager, and a project file that hooks into resolution stops the run (4.1).

(amended 2026-12-03, see 15.4 N7) **The "no" of the node rows did not hold for a
dependency fetched from git.** Observed in Docker: Yarn 1, Yarn 3 and 4, npm and
pnpm 9 run the lifecycle scripts of a git dependency while they resolve — Yarn also
with scripts switched off and in lockfile-only mode. The node rows are "no" as built
because git is switched off for every check call and any repository access ends the
run "could not be checked"; no marker appeared in any run with that in place.

The user's own configuration can run the user's own programs (a cargo credential helper,
git for a Go module, an npm registry setting, the manager version a project pins for
itself — including a copy of Yarn the project keeps in `.yarn/releases/`, which the check
copies and runs because every `yarn` command in that project runs it, 4.1). That is not
candidate code.

### 6.1 The bumblebee guard: where it is and is not in the path

hiveguard ships a second layer, the bumblebee guard (`bin/bumblebee-guard.sh`): shell
functions that wrap `npm`, `pnpm`, `yarn`, `bun`, `pip` and `go` in the user's shell,
switch package scripts off for an install, scan what was installed against a catalogue
of known-compromised packages, and only then let the scripts run.

- **The check does not pass through it.** The resolution commands of section 5 are run
  by hiveguard from bash, where those shell functions are not defined; the binaries are
  called directly. That is deliberate and safe for a different reason than the guard's:
  every resolution command carries its own switches (lock only, scripts off, prebuilt
  only) and installs nothing — there is nothing for the guard to scan. The probes show
  the difference in practice: the same `npm … --package-lock-only` line that the check
  runs was changed by the guard when a probe ran it from the maintainer's shell (the
  guard appended its flags and ran a rebuild step).
- **The install step does pass through it**, as today: before the real install,
  hiveguard sources the guard when it finds it (next to its own scripts, else in
  `~/bin`). One consequence for the output: the guard reports every failed install as
  exit 1, so the number in `✖ install failed (… exit N)` is the guard's (2.4).
- **An absent or unloadable guard is said, never silent** (T2 review, 2026-12-02; as
  built by the T2 fix wave). When the guard file is in neither place, cannot be loaded,
  or loads without defining its functions, the install step prints the dim line
  `bumblebee guard not found — installing without it` right after `→ installing: …` and
  installs. It is a line, not a stop: the check of this build has already run, and the
  guard is a second layer the user may not have set up. The line is printed for every
  manager, also the ones the guard does not wrap.
- **The guard is never bypassed by the shape of the install command.** The guard works
  by the bare names `npm`, `pnpm`, `yarn`, `bun`: an install command whose first word is
  a path, `env` or `command` would run the binary around it. For these four managers
  the first word of the install command is therefore the bare manager name, and a
  resolver that hands over anything else ends the run as "could not be checked"
  (`internal: the install command does not start with <manager>`) with no command left
  for `--allow-unchecked`. The guard is sourced inside the install step only — in a
  subshell that has the user's environment as it was before the check (exported
  variables, `PATH`, umask, folder), after hiveguard's temp folder is gone — so no
  switch of the check reaches the guarded install and the check itself never sees the
  guard's functions. Before the guard is loaded the first word must be a program or
  not found at all; a function or alias of that name left by anything else stops the
  install (exit 126, reported as `✖ install failed`).
- **Nothing in this design works around the guard.** No command of the check needs it
  switched off, and no test may shim or bypass it (plan, rules for every task).
- **README (T10) says both halves in one paragraph:** the check runs the manager
  directly with its own safety switches and installs nothing; the install that follows
  goes through the bumblebee guard where the guard covers the manager (npm, pnpm, bun —
  probe P18).

## 7. Defects closed by this build (audit ids)

| Defect | Evidence | Closed by |
|---|---|---|
| A refused or failed scan prints `✓ clean per OSV` and installs | P01, P19, P21, P23, P24 | the gate (3); stderr and exit code are read |
| A failed name lookup prints `✓ no OSV records` | P02 | the lookup is removed; no `curl` to the service remains |
| `name@version` sent as the package name | P03, P26 | the same removal — names never go to the service by hand |
| The tree cannot be built → yellow line, install, exit 0 | P04 | outcome 3, exit 3 |
| Only the first argument is checked | P05 | 2.3 |
| pip / uv run the package's code during the check | P06 | 5.2, 5.3 |
| The install step dies on bash 3.2 without extra arguments and the command reports success | P15 | the install command is built as one guarded array; its exit code is reported (exit 4) |
| `add pip` inside an activated virtual environment checks and installs with another Python | P16 | 5.2, "Which Python" |
| `add composer` checks, then says it cannot install | P17 | 5.7 |
| `--check-only` exits 0 for "not checked" | audit A12 | 2.2 |
| npm, pnpm, yarn and bun trees are resolved by npm in an empty folder, not in the project the install goes into | audit inventory ("resolved by npm in an empty temp folder"), audit plan item 3.4 | 4.1, 5.1 |

## 8. Critical core

A silent error in these places makes `add` print "clean" about something that was not
checked, is vulnerable, or is not what will be installed. They get the Fable review
seats.

- **A — the gate** (section 3): acceptance rules 1–6, the retry classification, the
  new-versus-baseline split (including "a named package always counts" and the refusal of
  an invalid baseline) and the filtered copy the verdict reads.
- **B — the outcome decision** (2.1, 2.2): the single place that turns "resolver result +
  gate result + flags" into an outcome line, an exit code and the decision to install;
  in particular that `--force` cannot unlock an unchecked run, `--allow-unchecked` cannot
  unlock a finding, and no path reaches the install without passing through it.
- **C — the three transfers hiveguard writes itself**, where the tree is not handed to the
  scanner as the manager produced it: the gem readings (5.4), the Go module list of mode B
  (5.6), the three states of the published cargo lockfile (5.5).
- **D — project detection and copy** (4.1), one implementation: the answer to "is there a
  project", the per-manager list of files that are copied from every folder, the eleven
  stops, the record taken before any manager runs, and the **settle step** that names
  the lockfile the manager wrote and its baseline. The core's promise after the T11
  review: hiveguard never decides on its own which lockfile is the result — a lockfile
  is scanned only if the manager changed it, in a folder where this folder's project can
  keep it.
- **E — the two decisions that keep package code from running during the check itself**
  (new in the fourth version):
  1. *which Yarn is running* (5.1): the reading of `yarn --version` and the choice of
     command line that follows from it. Wrong → the newer line reaches Yarn 1, which
     performs a real install with scripts on (N3);
  2. *the pip argument reader* (5.2): the classification of every argument and of every
     line of a requirement or constraint file. A path, archive or URL that slips
     through → pip runs its `setup.py` during the dry run (V1).

**Why E is core although the gate stays sound.** A–D protect the sentence "clean means
checked". E protects the other promise of this build — defect P06, "the check does not
run the code of what it checks". The gate cannot see a violation of it: after the code
ran, the tree may well scan clean. The tripwires (`node_modules` in the copy,
`is_direct` in the report) only turn such a run into "could not be checked"; they cannot
undo it. Everything else in the node and pip resolvers stays ordinary work.

**What the probes changed in A–D:** A gains one line (the gate's own Go flag) and loses
an assumption (counts are floors); D gains the two content stops; C is unchanged in
substance (the gem transform as written, the Go transfer now from an observed listing
with the empty-version mark).

**Decision D5 enlarges the core.** In the second version the project copy existed for
Composer only and its file list was two names; the baseline split in the gate was used by
one manager. Now D is new as a core item, and the split in A is on the main path of six
managers. The reason D is core and not ordinary work: the gate cannot catch its errors.
If the detection says "no project" for a folder that is one, or the copy leaves out a
file the manager needs (a registry setting, a workspace file), the manager resolves a
*different but complete* tree, the scanner reads all of it, every count and name
matches — and the "clean" is about versions that will not be installed. The where line
shows which mode ran, which makes the error visible but does not prevent it.

What D5 does **not** add to the core: the node command lines other than the Yarn choice
of E, the pip interpreter choice (one variable serves the check and the install, so they
cannot disagree), the uv forms, the lockfile counts (a count that is too low weakens rule 3 of the gate but cannot
by itself produce a "clean": the required names and rules 5–6 still hold). They, the
argument tables and the wording fail toward "could not be checked" when wrong, because
the gate checks counts and names independently of the resolver. Ordinary work with
ordinary review.

## 9. Facts: what is backed, what the probes found, what is still to verify

### 9.1 Backed before wave 0

Every statement in sections 3 and 5 that cites a probe of
`docs/audit/2026-11-30-probe-results.md` or
`docs/audit/2026-11-30-composer-docker-probes.md`, or the first design session of
2026-11-29 (cargo, go mode A, gem on RubyGems 3.0.3.1, the scanner's exit codes and
lockfile formats, the bounded-run helper).

### 9.2 Wave 0, run 2026-12-01: verdict per probe

Documents: `docs/audit/2026-12-01-add-tree-probes-P1.md` (V1–V7a, host),
`-P2.md` (V7b, V8, V9, V11, N3, Docker), `-P4.md` (N1, N2, N4, N5, host),
`-P5.md` (Y1–Y3, U1, U2, host). Fixtures: `tests/fixtures/add-tree/`. Versions: npm
11.20, pnpm 11.23, bun 1.4.4, Yarn 1.22.22 and 4.19.0, pip 26.2, uv 0.13.6, RubyGems
3.0.3.1 and 3.5.22, Composer 2.8.12 and 2.11.3, osv-scanner 2.7.0.

| Id | Verdict | What the design does with it |
|---|---|---|
| V1 | **contradicted** for a local folder or archive (its `setup.py` ran); confirmed for index packages | pip arguments are read before pip starts (5.2, core E); **open question 8**; message = last `ERROR:` line |
| V2 | confirmed | — (`requested` exists, not used) |
| V3 | confirmed, one detail | D6 holds for uv; a local path prints as a bare path with exit 0 → tool-form specs are validated first, output lines must be `name==version` (5.3) |
| V4 | confirmed | — |
| V5 | **contradicted** for a clean Go tree (exit 127); different in detail for an unusable `-L` and an empty lockfile; rest confirmed | gate adds `--no-call-analysis=go`; one bad `-L` voids the call; `stdlib` not listed → D3's line reworded (3, 5.6, 2.4) |
| V6 | confirmed, four details | where `GOWORK` is read; main-module target recognised before Go; local `replace` = empty version; messages and hints (5.6) |
| V7a | **different in detail** (verdict given by this amendment; raw log in P1) | as V7b |
| V7b | different in detail | repeated headers and lines, no empty list for gem, new where line (5.4, 2.6) |
| V8 | different in detail | project `path` repository stopped before Composer; message selection; `$HOME/.subversion` disclosed (4.1, 5.7, 6) |
| V9 | confirmed (Composer ≥ 2.9 refuses; a switch exists) | the switch is **not** used; a dedicated NOT CHECKED reason (5.7) |
| V11 | confirmed | three locations; the stop widened to resolution-changing settings (5.7) |
| N1 | confirmed | file list stands; v1 lockfile rewritten as v3 noted (5.1) |
| N2 | **contradicted** in a workspace (`--lockfile-only` ignored, full install in the copy); confirmed outside one | one pnpm line with `--store-dir`; note line; **open question 9**; no reliance on a root refusal (5.1) |
| N3 | Yarn 1 confirmed; newer Yarn **contradicted** with four settings (writes under `$HOME`) | six settings; Yarn 4+ only; `-W` Yarn 1 only; generation choice is core E (5.1, 8) |
| N4 | confirmed | — |
| N5 | different in detail | counts are floors; alias entries left out of the `yarn.lock` count; workspace members listed for some formats (3, 5.1) |
| Y1 | confirmed | — |
| Y2 | different in detail | the Homebrew dry run is never refused; the refusal is exit 4 at install (5.2) |
| Y3 | confirmed | — |
| U1 | confirmed, except: **contradicted** for a project with `dynamic` metadata (the build backend ran); different in detail for a spec naming an existing dependency | content stop before uv starts; the replaced requirement counts as changed (4.1, 5.3) |
| U2 | different in detail | the count is a floor; the editable root and members are listed (3, 5.3) |
| N6 (P7) | different in detail: **contradicted** for the line with `--store-dir` alone (cache and state file in the home folder); confirmed with the two `XDG_*` variables; no script ran; lockfile identical to a real add; the workspace install is version dependent | two variables in the pnpm line; Linux only → T3 repeats the listing on a Mac, workspace path closed until then (5.1, 6) |
| G2 (P7) | confirmed: an installed, un-named dependency is listed at its installed version; default gems too | new where line; findings on installed gems count (5.4, 11) |
| C1 (P7) | confirmed: `$HOME/.subversion` is created when `svn` is on `PATH` | `svn` hidden from Composer when the folder does not exist; follow-up C2 (5.7, 9.4) |
| N7 (P7) | Yarn 3.8.7 confirmed; Yarn 2.4.3 **contradicted** (no `yarn add --mode`); alias count confirmed; side finding: the scripts setting does not stop the project's own scripts in a full install | Yarn 3 covered, Yarn 2 its own stop; "the link step must never be reached" (5.1, 8 E) |
| Y4 (P6) | confirmed; a `requirement` or `editable` setting makes every pip run fail before any build code runs | the stop is for clarity (5.2) |
| U3 (P6) | confirmed: a static project or workspace starts no backend; one starts exactly when a project of the workspace declares `dynamic`; `--no-build-package` / `--no-editable` do not prevent it | the `dynamic` stop reads every copied `pyproject.toml`; the project form of T13 no longer waits (4.1, 5.3) |
| G1 (P6) | confirmed; an empty module path with exit 0 is possible | counts as unreadable (5.6) |
| R1 a b c (P8) | confirmed: a nested folder with its own manifest is its own npm project with its own lockfile | supported layout; stop 1 passes over a manifest above that declares no workspace (4.1) |
| R1 d (P8) | **contradicted**: a `node_modules` folder without a manifest moves npm's install | stop 7 stays |
| R1 e (P8) | confirmed: a project `.npmrc` above the project is not read | stop 2 lifted for npm |
| R1 f (P8) | different in detail: npm reads versions from `yarn.lock` and rewrites it | `yarn.lock` stays in npm's copy list and outside the settle comparison |
| R1 g (P8) | confirmed: `package-lock=false` is ignored by `--package-lock-only` | no stop needed |
| R2 a (P8) | confirmed: a folder not listed by the `pnpm-workspace.yaml` above gets its own lockfile | supported layout; stop 1 as for npm |
| R2 b (P8) | different in detail: the routes to a hook file differ between pnpm 10 and 11; `--ignore-pnpmfile` stops all of them | stop 6 stays; the user-level routes of 5.1 rewritten |
| R2 c (P8) | confirmed: `.npmrc` above the workspace root is not read | stop 2 lifted for pnpm |
| R3 Yarn 1 (P8) | **contradicted**: `.yarnrc` and `.npmrc` above the project are read | copied above the copy (4.1 stop 2) |
| R3 Yarn 4 (P8) | different in detail: `.yarnrc.yml` above is merged, `.npmrc` is not read; a nested project without its own `yarn.lock` is refused; member plugins load when the command runs in or targets the member | copied above the copy; stop 1 stays for yarn; the plugin stop stays |
| R4 (P8) | confirmed: nested bun project is its own; `bunfig.toml` / `.npmrc` above are not read; no analogue of stop 7 | stop 2 lifted for bun; stop 1 as for npm |
| R5 a b (P8) | confirmed | supported layouts (4.1) |
| R5 c (P8) | **contradicted**: `uv.toml` and `[tool.uv]` above the project are read; `.python-version` above is not | `uv.toml` copied above the copy; stop 1 stays for uv; `.python-version` leaves the "above" test |
| R5 d (P8) | confirmed: with `--no-build` uv refuses a member or path source without `[project]`, nothing starts | the "no `[project]` table" stop lifted; `--no-build` a condition of the form (5.3) |
| R5 e (P8) | **contradicted**: uv decodes `\u`, `\U` and `\x` in keys; `--no-build` does not stop the backend of the project itself | all three escape stops and the `dynamic` stop stay |
| R6 (P8) | confirmed: npm, pnpm, Yarn 4, bun, uv follow a linked member folder and a linked manifest (Yarn 1 not run) | stop 5 stays |
| R7 (P8) | **contradicted** as a general rule: the lockfile stays unchanged only for Yarn 1 / Yarn 4 / bun / Composer with the same range, uv in the same group, Yarn 1 `-D`; npm and pnpm always rewrite; bun `save = false` and Composer `config.lock=false` write nothing, silently | the "changes nothing" row of the settle step with its three conditions; the "manifest changed, no lockfile" reason; stop 12 (4.1) |
| C2 (P8) | not run in P8; run in P9, below | — |
| S1 (P9) | **the copy was wrong**: bun 1.4.5 without `bun.lock` converts `package-lock.json`, `pnpm-lock.yaml`, `yarn.lock` and keeps their pins (`ms` 2.0.0; a copy without them resolved 2.1.3); leaves the other lockfile in place, writes a new `bun.lock`; a `yarn.lock` whose keys do not match the manifest seeds nothing. Not measured: several such lockfiles at once, a workspace, `node_modules` present | those lockfiles are copied for bun and the single one is the baseline; one narrow stop (4.1, "bun in a project without `bun.lock`") |
| S2 (P9) | **the copy was wrong**: npm 10.9.9 with `node_modules` and no lockfile keeps the installed versions, also without `node_modules/.package-lock.json`; `npm install --package-lock-only --ignore-scripts` writes the lockfile with them | stop 13, narrowed to where npm creates the lockfile; the hint names that command |
| S3 (P9) | with `--ignore-pnpmfile` no code of a config dependency ran (pnpm 11.29.0, 12.25.1) — but the package was downloaded from the project's registry and unpacked into `node_modules/.pnpm-config`; without the switch its hook ran. Effect on the tree not measured | the `configDependencies` stop stays for good (stop 6) |
| S4 (P9) | corepack 0.36.0: the nearest manifest above with a `packageManager` entry decides the pnpm version, without any workspace; the project's own entry wins; an entry naming pnpm makes `yarn` refuse; npm not affected. Not run: the default version inside the copy | pnpm: such a manifest above is not passed over unless the project chain has its own entry (stops 1 and 4) |
| S5 (P9) | bun reads `.env` in the folder it runs in: `BUN_CONFIG_REGISTRY`, `NPM_CONFIG_REGISTRY`, `npm_config_registry` change the registry; `$VAR` in `bunfig.toml` and `${VAR}` in `.npmrc` are expanded from it; `NPM_CONFIG_TOKEN` no visible effect on a public registry. Not measured: other `.env.*` files, folders above, shell against file | stop 14 (names only; `.env` never copied) |
| C2 (P9) | confirmed for the hidden `svn` (exit 0, same lockfile, no folder) and for a complete `~/.subversion` (untouched); **an incomplete folder is completed by `svn`** (`README.txt`, `auth/` added). Homebrew half not run | hiding whenever the folder is missing or incomplete; fail-closed stop removed (5.7) |

### 9.3 Still to verify by probe (wave 0b)

Written from the probe results and the tools' help, not from a run. Each blocks the task
named; nothing else waits for it. Rules as for wave 0: Docker for anything that installs
or adds; on the host only read-only commands; never through, around or with a shim of
the bumblebee guard (6.1).

| Id | Claim to settle | Blocks | If the probe says otherwise |
|---|---|---|---|
| **Y4** — run (P6), see 9.2 | `pip config list` shows settings from configuration files and `PIP_*` variables under the key names of 5.2; a constraint or requirement file set there reaches `pip install --dry-run`; the dry run honours `PIP_ONLY_BINARY` / the switch together with them | **T5** | read the variables and the files hiveguard can name itself; a setting that cannot be seen → every pip run NOT CHECKED when a pip configuration file exists |
| **U3** — run (P6), see 9.2 | `uv add --no-sync --no-build` for a project with fully static metadata and a marker build backend in `[build-system]`: no backend is started; the same for a workspace member; a member with `dynamic`; whether `--no-build-package`, `--no-editable` or `tool.uv.package = false` changes any of it | nothing any more (it blocked the project form of T13) | — |
| **G1** — run (P6), see 9.2 | `go mod edit -json` in a project prints the module path (`.Module.Path`), writes nothing, and works with `GOFLAGS=-mod=mod` and inside a workspace | **T7** | read the `module` line of `go.mod` with a text match (first `module` directive) |
| **N6** — run, see 9.2 | pnpm (Docker): what makes pnpm treat a folder as a workspace (the file alone, or its `packages:` key); with `--store-dir $TMP/pnpm/store` nothing is written outside `$TMP` and the copy; a registry dependency with an install script does not run it in a workspace add; the lockfile equals the one from the real `pnpm add`; whether `pnpm add --resolution-only` or another form resolves without installing | **T3, pnpm workspace part** (npm and pnpm outside a workspace do not wait) | a write outside `$TMP` or a script that runs → every pnpm workspace NOT CHECKED (option 2 of 5.1) |
| **G2** — run, see 9.2 | gem (Docker): a dependency that is installed and not named — at the version the install would pick, and at an older satisfying version — is or is not on the `--explain` list; what `gem install` then does | nothing; sharpens the README paragraph of **T10** | — |
| **C1** — run in Docker, see 9.2; the Mac half is C2 (9.4) | Composer on a Mac with `svn` installed: is `$HOME/.subversion` created by `composer require --no-install` | nothing; README wording | — |
| **N7** — run, see 9.2 | Yarn 2 and 3 with the six settings: writes and scripts as for 4; a `yarn.lock` of the newer format with an alias entry: the count rule against the scanner | nothing (Yarn 2 and 3 stay NOT CHECKED until it is run) | — |

### 9.4 Wave 0c (plan task P8) and round P9 — run; what is still open blocks nothing

R1–R7 were run in Docker (`docs/audit/2026-12-01-add-tree-probes-P8.md`); the verdicts
are in 9.2, and 4.1 is amended from them (0.0, third table). What each one decided:

| Id | Decided |
|---|---|
| **R1** | npm: nested projects supported; stop 1 passes over a manifest above without `workspaces`; stop 2 lifted; stop 7 stays; `yarn.lock` stays copied and is rewritten by npm; `package-lock=false` needs no stop |
| **R2** | pnpm: nested projects supported; stop 1 as npm; stop 2 lifted; hook-file stops stay, user-level routes rewritten (5.1) |
| **R3** | yarn: settings above are copied above the copy; stop 1 stays; Yarn 4 nested without its own `yarn.lock` is refused by Yarn; the plugin stop stays |
| **R4** | bun: nested projects supported; stop 1 as npm; stop 2 lifted |
| **R5** | uv: `uv.toml` above copied above the copy; `.python-version` above no stop; stop 1 stays; "no `[project]` table" lifted; `dynamic` and all three escapes stay |
| **R6** | stop 5 stays (a later amendment may copy through links inside the copy area; nothing is planned) |
| **R7** | the "changes nothing" row and the "manifest changed, no lockfile" reason of the settle step; stop 12 |

Round P9 (`docs/audit/2026-12-02-add-tree-probes-P9.md`) ran S1–S5 and C2; verdicts in
9.2, rules in 4.1 and 5.7 (0.0, fifth table). C2 is closed.

**Still open — every one optional; each can only lift a stop or confirm a rule, none
blocks a task:**

| Id | Claim to settle | Who runs it, when | The rule until then | If the probe says otherwise |
|---|---|---|---|---|
| **S6** (new) | With `node_modules` and no lockfile: does pnpm (9, 11, 12) keep the installed versions (its `node_modules/.pnpm/lock.yaml`)? do Yarn 1, Yarn 4, bun? And bun converting another manager's lockfile with `node_modules` present, with several such lockfiles in one folder, and in a pnpm workspace | whoever wants stop 13 lifted for pnpm or the bun workspace stop opened; a good companion to T3 | pnpm: stop 13 (from memory); Yarn, bun: no stop (no such behaviour known); bun + pnpm workspace file: stop | pnpm ignores the installed tree → stop 13 becomes npm-only; Yarn or bun do read it → stop 13 extends to them **before** T12 is accepted |
| **S7** (new) | bun: which `.env*` files `bun add` loads and from which folders; whether a variable in the shell wins over the same name in `.env`; `NPM_CONFIG_TOKEN` against a registry that asks for it | whoever wants stop 14 turned into "carry the matching lines over" | stop 14 | — (a result can only narrow the stop or replace it by a carry-over) |
| **C2, Mac half** | Subversion from Homebrew: the same two observations as C2 | T8's acceptance run on the Mac, if `svn` is installed there | the rule of 5.7 (does not depend on it) | the hidden `svn` is not what Composer finds → "the folder appeared" catches it; then the hiding is revisited |
| **R8** (new, optional) | Yarn 1, Yarn 4, bun, uv: an add of an already present package **from a workspace member** — lockfile and manifests unchanged? and the same in a project without a lockfile — is one written? | whoever wants the member case of "the add changes nothing" opened; blocks nothing | a workspace member whose add changes nothing is "could not be checked" with the hint (4.1, settle step) | — (a result can only widen the second row of the settle table) |

The answers to open questions 8 and 9 (section 14) are also inputs: T5 is written for
the recommendation of question 8, the pnpm part of T3 for the recommendation of
question 9.

## 10. Limits that remain (said in the output or the README, not hidden)

- pip checks what the install would add or upgrade. A package that is already
  installed — including one the new package will use — is not looked up, in a virtual
  environment as well. The output says "already installed packages were not checked"
  (decision D2). gem checks the list RubyGems prints for the install, which names every
  gem the install would use — also installed ones, at the installed version, and Ruby's
  default gems (G2); gems on the machine that this install does not use are not looked
  up. The follow-up is section 12.
- A project without a lockfile has no "before": every package of the resolved tree
  counts, also those the project already depended on. The output says so. In that case
  the project's own workspace members (and a uv project installed in editable form) are
  in the scanner's list too; one whose name and version equal a published vulnerable
  package would show a finding that is not real.
- Not resolvable in a copy, each a NOT CHECKED stop with its reason: a project with a
  resolution hook file (`.pnpmfile.cjs`, or one named by a `pnpmfile` setting of the
  project or the user) or Yarn plugins; a workspace root, or for yarn and uv any
  manifest or lockfile of the manager, above the repository (or, without a repository,
  above the project's top folder) or above hiveguard's temp folder; a manifest,
  lockfile, workspace file, settings file or member folder that is a symbolic link; a
  binary `bun.lockb` without `bun.lock`; more than 2000 manifests; a uv project that
  declares `dynamic` metadata or writes escaped characters in `pyproject.toml`; a
  Composer project with a local `path` or `artifact` repository; a project that tells
  bun or Composer to write no lockfile; an npm project entered from a folder that has
  a `node_modules` and no `package.json`; an add after which the manager changed more
  than one lockfile, one in a folder that is not this project's, or the manifest and
  no lockfile; an add that changes nothing **in a workspace member** (in a project
  with its own lockfile it is checked against that lockfile); a settings file in a
  folder that has no project; whatever a manager needs that is not in the list of 4.1
  (patch files, local packages outside the project, a file a settings file points at)
  — the manager fails and its message is shown.
- Also "could not be checked", after the second review and P9, each with a way out in
  the hint where there is one: an npm project (pnpm too, until probe S6) that has
  installed packages and no lockfile — write the lockfile first; a pnpm project that
  uses `configDependencies`; a pnpm project whose pnpm version is named only by a
  `package.json` above it; a bun project whose `.env` sets a `BUN_CONFIG_…` /
  `NPM_CONFIG_…` variable or one its `bunfig.toml` / `.npmrc` uses — set it in the
  shell; a bun project without `bun.lock` that is a pnpm workspace; a run started
  inside `node_modules`, `.git` or `.venv`.
- A bun project without `bun.lock` that has another manager's lockfile is checked
  from that lockfile, as bun installs from it (S1). With several such lockfiles in
  one folder there is no "before": every package counts.
- `.env` files are never copied or read for values. bun was probed with `.env` in the
  folder it runs in; which further `.env.*` files it loads is taken from its
  documentation (probe S7).
- Settings files above the project (P8): npm, pnpm and bun do not read them and the
  check does not either; Yarn and uv read them, and the check copies them to the same
  place above its copy. A nested project is supported for npm, pnpm, Yarn 1, bun and
  uv; for Yarn 4 it must have its own `yarn.lock` (Yarn's own rule).
- Two managers cannot resolve without unpacking packages, and the check lets them, in a
  temp folder, with scripts off: Yarn 1 always; pnpm inside a workspace on the versions
  that install there (11.23; D9) — and that pnpm path is "could not be checked" on a
  Mac until T3 has shown that nothing is written outside the temp folder. Yarn 2 is
  not covered: its `yarn add` cannot resolve without installing.
  (amended 2026-12-03, see 15.4 N5 and 15.5 YB1) As shipped the pnpm workspace path
  is "could not be checked" on every system, on the pnpm versions that install there
  (9 and 10 in the live run); the macOS listing was not run (16.12). Yarn 5 and later
  are not covered either. (amended 2026-12-03, see 16.12) The macOS listing was run
  and came back empty; the pnpm workspace path is open, with its note line.
- (added 2026-12-03, see 15.4 N7–N9) A node project that depends on a package fetched
  from git, from a URL or from a local file — directly, through an override, a
  resolution or a catalog, or through a registry package that depends on one — is
  "could not be checked" for npm, pnpm, yarn and bun.
- pip: only requirements by name are covered. A local folder, an archive, a URL, an
  editable install, and a requirement file that contains one of them are "could not be
  checked" (open question 8); so is a pip configuration that adds such things by itself.
- Composer 2.9 and later refuses a version with known advisories before hiveguard sees a
  tree; `add composer` then reports Composer's refusal, not findings of its own. A
  global Composer setting that can change resolution stops the run.
- `add go` does not look at the Go toolchain itself (the standard library); the output
  says so.
- `uv pip install`, `yarn global add`, `composer global require` are not covered.
- Between the check and the install (amended 2026-12-02, see 15.12 — this limit is no
  longer the same for every manager). pip installs exactly the checked versions of
  the whole tree; cargo does when the crate was published with a lockfile; go
  installs the checked version of the tool, and Go's own rules fix the rest. For
  npm and pnpm only a package typed without a version is fixed, its dependencies
  resolve again; uv, gem, Composer, and cargo for a crate without a published
  lockfile resolve again in full — a release published in those seconds can change
  the tree. The table in 15.12 says, per manager, what a "clean" line does not
  cover. (amended 2026-12-03) Yarn and bun follow the npm and pnpm rule; every
  manager that resolves again now says so in a note line (15.4 N10, 15.8 R3, 15.11
  M6).
- Not covered, each a NOT CHECKED stop with its reason: git / URL / path / alias specs,
  cargo `--git` / `--path` / other registries / `--all-features`, local `.gem` files, pip
  `--no-binary` and source-only packages (decision D6), Go workspaces and a local
  `replace` the tool uses, private Composer repositories that need credentials (the
  empty Composer home has none).
- The check does not pass through the bumblebee guard; the install does (6.1).
- The scanner knows only published advisories; a finding without a severity score is never
  above a warning (audit A13, wave 4).
- The bumblebee layer at install time covers npm, pnpm and bun only (probe P18); the
  README sentence that promises more is corrected in this build, the coverage is not
  changed.
- Offline-database fallback when the service refuses: out (audit wave 2). `hiveguard scan`
  has the same fail-open defect in `bin/deps-audit`: out (audit wave 1.2).

## 11. Decisions of the maintainer, 2026-12-01

The six questions of the second version, as answered. D1–D6 are cited throughout this
document and the plan. (The "decision 1–5" of table 0.2 are the earlier decisions taken
after the audit of 2026-11-30.)

| Id | Decision | Where it lives |
|---|---|---|
| **D1** | A vulnerable package already present in a project does not stop adding an unrelated one. `add` stops only for what this add brings or changes; findings the project already had are shown in one line that points at the daily report. The rule applies to **every** manager that resolves in a project copy, not only Composer. | section 3 (split), 2.4 (line), 4.1 (baseline) |
| **D2** | gem / pip into a shared location: `add` checks what the install would add or upgrade and says plainly that already installed packages were not checked. A regular scan of what is installed on the machine outside projects is separate future work, after this build. | 5.2, 5.4 (where lines), 10, 12; README (plan T10) |
| **D3** | Advisories in the Go standard library (an outdated Go) never stop `add go`: one dim line with the count and "update Go". | 5.6, 2.4 |
| **D4** | `add go` without a version: outside a project it means the newest version, said in the output; inside a project it keeps the meaning "build the tool with the project's versions", checked as exactly that tree, said in the output. There is no "add to the project" mode. | 5.6 modes B and C |
| **D5** | **Against the recommendation of the second version:** npm, pnpm, yarn, bun and pip (including pip in a virtual environment, and uv where applicable) resolve in the context of the current project **in this build**. Reason given: it is the only remaining place where `add` could say "clean" about versions that will not actually be installed, and these are the maintainer's main ecosystems. | 4, 4.1, 5.1–5.3, 8 (core D), 9 (N1–N5, Y1–Y3, U1–U2) |
| **D6** | `add pip` resolves and installs from prebuilt packages only; a tree that contains a source-only package is "could not be checked": stop, name the package as far as pip names it, install only with `--allow-unchecked`. This stands or falls with probes V1 and V3; a failed probe goes back to the maintainer before the build. **V3 held. V1 held for index packages and failed for local paths and archives → open question 8 (section 14).** | 5.2, 5.3, 9, 14 |
| **D7** | `hiveguard add uv add <package>` is built in this build (section 13). | 5.3 |

Decided in this design without a question — say if you disagree:

- the override is spelled `--allow-unchecked`; a refused request is retried twice before
  the run stops; an argument the check does not understand stops the run rather than
  being passed through (unchanged from the second version);
- a package the user **named** always counts, even when the project already has it at the
  same version (section 3) — a refinement of D1;
- a project **without a lockfile** has nothing to compare with, so every package counts
  and the output says so (the same rule the second version had for Composer);
- each of npm, pnpm, yarn, bun resolves **with itself**; `add yarn` on a machine without
  yarn is "could not be checked" instead of being resolved by npm;
- a project file that runs code during resolution (`.pnpmfile.cjs`, Yarn plugins) stops
  the run instead of being executed in the check;
- for pip, "the current project" is the Python environment the install writes to; files
  in the current folder that pip itself does not read are not consulted (5.2).

Decided on 2026-12-01 from the review of T11, without a question (4.1) — say if you
disagree:

- **A project nested in someone else's repository is supported, not refused**
  (`backend/` and `frontend/` each with their own manifest and lockfile, no workspace):
  the manager decides in the copy which project the package goes into, and hiveguard
  scans the lockfile it wrote. hiveguard does not work out workspace membership itself.
- **An add that changes no lockfile** — decided on 2026-12-01 as "could not be
  checked"; **changed on 2026-12-02 after R7**, see the next list.
- **Settings files below the top are copied where they lie** (not stopped): a member's
  `.npmrc` or `.yarnrc.yml` is ordinary; they may hold a token and stay in the private
  temp folder like the root's.
- **Settings files above the repository** — decided on 2026-12-01 as a stop for every
  manager; **changed on 2026-12-02 after R1–R5**, see the next list.
- **A symbolic link where a manifest, lockfile, settings file or member folder is
  expected stops the run** (kept after R6: the managers follow such links, the copy
  does not).
- **uv: a `pyproject.toml` without a `[project]` table** — a stop on 2026-12-01;
  **lifted on 2026-12-02 after R5 d**, see the next list.
- **Composer in the home folder itself** is a project when `composer.json` is there.

Decided on 2026-12-02 from probe round P8, without a question (4.1; 0.0, third table) —
say if you disagree. Each follows the line "a common case is neither silently unchecked
nor refused; what cannot be checked says so; never a false clean":

- **Settings above the project: copied for Yarn and uv, ignored for npm, pnpm and
  bun.** Yarn and uv were seen to read them (R3, R5 c), so the check copies them to the
  matching place above its copy instead of refusing the run; npm, pnpm and bun were
  seen not to read them (R1 e, R2 c, R4), so they are neither copied nor a stop.
  *Whom it affects:* everyone whose repository keeps `.yarnrc.yml`, `.npmrc` or
  `uv.toml` one folder above the projects — they were refused, now they are checked.
  *Cost if wrong:* a settings file that points at something beside it which is not
  copied makes the manager fail ("could not be checked") or resolve without that
  source — the exposure settings files inside the project already have; and one more
  file that may hold a token lies in the private temp folder until exit. The
  alternative, keeping the stop, was rejected because it refuses an ordinary layout
  for a risk the in-project copy already carries.
- **A stray `package.json` above the project no longer stops npm, pnpm and bun** when
  it declares no workspace (R1 a b, R2 a, R4 a); with it the lockfile beside it. Kept
  for yarn (Yarn 4 decides by the `yarn.lock` above, R3 a-2) and uv (R5 c), and for
  every workspace root above. *Cost if wrong:* a manager version that does adopt such
  a manifest would write its lockfile elsewhere in the real folder than in the copy;
  the check would have scanned the tree of the nested project alone.
- **An add that changes nothing is checked against the lockfile the project has**
  (R7), not refused: the named packages are looked up in that lockfile like any
  result, and the run says `this add changes nothing: …`. Only when the manifest is
  unchanged too and the project has a lockfile of its own in the package folder with
  no workspace declared above. A workspace member in that situation stays "could not
  be checked" with the hint to use `hiveguard scan` (probe R8 could open it).
  *Why not "nothing to check":* that phrase is for runs in which nothing was scanned;
  here a scan is possible and says more. *Cost if wrong:* if the unchanged lockfile
  were not the tree the install uses, the verdict would be about the wrong tree — the
  three conditions of 4.1 are there to exclude that, and the named package must be in
  the file.
- **A manifest that changed while no lockfile did is "could not be checked"**, with
  its own reason — this is what a manager set up to write no lockfile looks like.
  bun's `save = false` and Composer's `config.lock: false` in the project are stopped
  before the run (stop 12).
- **uv: a member or path source without a `[project]` table is left to uv**, which
  refuses it under `--no-build` (R5 d); hiveguard's own stop and its two exceptions
  are gone. The `dynamic` stop and the three escape stops stay (R5 e).
- **pnpm hook files stay a stop**, although `--ignore-pnpmfile` covers every route
  (R2 b): the install runs the hook and the check must not, so a verdict would be
  about a tree the install does not produce. *Cost:* a project with a hook file is
  "could not be checked" every time.
- **Stops 5 (symbolic links) and 7 (npm, `node_modules` without a manifest) stay**
  (R6, R1 d).
- **Probe C2 belongs to T8 and fails closed until run** (5.7) — superseded on
  2026-12-02: C2 was run in P9, next list.

Decided on 2026-12-02 from the second review of T11 and probe round P9, without a
question (4.1, 5.7; 0.0, fourth and fifth table) — say if you disagree. The line
followed: a common case is neither silently unchecked nor refused; what cannot be
checked says so, with a way out; never a false "clean"; the check never runs project
code.

- **bun in a project that has another manager's lockfile and no `bun.lock` is
  checked, not refused** (S1). The copy now holds that lockfile, bun converts it there
  as it would in the project, and the packages it keeps count as "already in your
  project". A note line says what bun starts from. Refused only: a pnpm *workspace*
  in that state (not probed). Cost if wrong: see 4.1.
- **npm in a project with installed packages and no lockfile stays "could not be
  checked"** (S2), with the command that fixes it in the hint. The copy cannot hold
  what npm starts from there, and hiveguard does not build a tree itself. Narrowed so
  that a workspace member with its own `node_modules` under a root that has the
  lockfile is checked. **This is what a user in that state sees on every `add npm`
  until the lockfile exists** — one command, once.
- **pnpm is under the same rule from memory, not from a probe** (S6 is the probe).
  Yarn and bun are not. Say if pnpm should rather wait for S6 unstopped — the cost of
  that would be a possible false "clean" in the same state.
- **pnpm `configDependencies` stay "could not be checked", for good** (S3) — the
  hook-file decision of P8 applied to the same mechanism.
- **pnpm with a `packageManager` entry only in a `package.json` above the project is
  "could not be checked"** (S4), with the hint to put the entry into the project's own
  manifest. npm and bun are not affected. Chosen over copying the manifest above:
  rare layout, one-line fix.
- **bun and `.env`: the run stops only when a `.env` file sets a `BUN_CONFIG_…` /
  `NPM_CONFIG_…` variable or one the project's `bunfig.toml` / `.npmrc` uses** (S5).
  Nothing of a `.env` is ever copied, passed on or printed. **Seen by:** bun projects
  that keep a registry address or token in `.env` — they are told to set the variable
  in the shell. Every other bun project with a `.env` is checked as before. S7 could
  replace the stop by carrying the matching lines over.
- **Composer and `svn`: hidden whenever `~/.subversion` is missing or incomplete**
  (C2); the fail-closed stop is gone. A user with Subversion installed and never used
  no longer gets "could not be checked" from `add composer`.
- **Outside a project, an add that changes nothing gets the reason without the "already
  in the project" hint** (ruling of the review).
- **The temp folder is removed on every way out** — success, any outcome, an error, an
  interrupt (T2). It can hold copied settings files with registry tokens.

Added by the fourth version, from the probes — each changes something the user can see;
say if you disagree:

- **D3's line.** The scanner does not report on the Go standard library for the trees
  `add go` checks, so the line "your Go toolchain has N known advisories" can normally
  not be printed. `add go` prints `the Go toolchain itself (<version>) is not covered by
  this check` instead, and the count line only if the scanner does list it. D3's rule —
  an outdated Go never stops an add — is unchanged. Cost if wrong: a user reads `add
  go` as covering Go itself; the new line is there to prevent exactly that.
- **gem's where line** says what was observed (the list RubyGems prints) instead of
  D2's "already installed packages were not checked", which the probes showed to be
  wrong for a gem the user names. D2 itself is unchanged and its wording stays for pip.
- **Composer ≥ 2.9 refusing a vulnerable version** is reported as "could not be
  checked — Composer itself refuses", not as hiveguard findings, and the check does not
  switch Composer's refusal off (5.7). Cost if wrong: for that case the user sees
  Composer's advisory ids instead of hiveguard's severity table.
- **A project that computes its own metadata** (uv, `dynamic`) and **a Composer project
  with a local repository** are "could not be checked" before the manager starts.
- **Yarn 2** is "could not be checked" (no way to resolve without installing — N7);
  **Yarn 3** is covered like Yarn 4 (N7: one version, one fixture); **`-W`** is
  accepted for Yarn 1 only.
- **gem: a finding on a gem that is already installed counts** and stops the add, when
  the gem being installed would use it (G2: the list names such gems at the installed
  version). Reason: the new gem will run on it, and gem has no "before" list to split
  by without hiveguard reading the installed set itself — another transfer of its own
  (core C). Cost: `add gem` can stop because of a gem installed long ago; the finding
  names it. Say if these should be shown dimmed instead, as D1 does for projects.
- **Composer: the check hides `svn` from Composer** when `~/.subversion` does not exist
  (after C2: or is incomplete),
  instead of letting `svn` create it (C1). Cost: in exactly that state a project with
  Subversion repositories is "could not be checked" with a hint.
- **pnpm on a Mac inside a workspace** stays "could not be checked" until the listing
  of T3 shows nothing is written outside the temp folder (D9's own condition; N6
  measured Linux). (amended 2026-12-03, see 16.12) The macOS listing came back empty;
  the workspace path is open on every system.
- **A global Composer setting** outside a short harmless list stops the run, not only
  `repositories`.

## 12. Out of scope: a regular scan of what is installed outside projects

Not designed here; recorded so that the gap has a name (decision D2).

Packages installed outside project folders — gems, pip packages in a system, user or
virtual-environment Python, global npm / pnpm / bun packages, tools installed by uv,
cargo and go — are checked **once, at install time, and never again**. An advisory
published a week after the install reaches nobody: the daily scan reads the lockfiles of
project folders, and none of these locations has one. The same holds for the part `add`
does not look at even at install time: packages that were already installed and that the
new package will use. A regular scan of what is installed on the machine would close
both. It is separate work after this build; until then the `add` output and the README
name the limit.

## 13. Question 7 — answered 2026-12-01: YES (decision D7)

The maintainer accepted the recommendation: `hiveguard add uv add <package>` is built in
this build (plan T13, project form; probes U1, U2). The question is kept below as asked.

7. **Adding a dependency to a uv project.** Today `hiveguard add uv <package>` always
   means "install a command-line tool" (`uv tool install`): the tool gets its own
   environment and has nothing to do with the project in the current folder. There is no
   way to add a dependency *to a uv project* through hiveguard — and `add pip` does not
   help there, because an environment made by uv has no pip. Decision D5 asks for uv
   "where applicable"; for the tool form nothing is applicable, since a tool ignores the
   project.
   Recommendation: **add a second form, `hiveguard add uv add <package>`**, that does
   what `uv add` does — resolved in a throwaway copy of the uv project, with the same
   three outcomes and the D1 rule. `hiveguard add uv <package>` keeps its meaning.
   Alternative: leave uv as "tools only" in this build and say so in the README; then a
   uv project's dependencies are covered by the daily scan after the fact, not before
   the install.
   Whom it affects: anyone whose Python projects are managed by uv. Cost of saying yes:
   one more task of medium size and one probe (U1). Cost if the form is built and not
   wanted: an unused command form. Cost of saying no: the build closes the "checked
   outside the project" gap for pip but not for the Python manager actually in use.

## 14. Open questions 8 and 9 (from the wave 0 probes)

Both are written the way they are put to the maintainer. The plan is written for the
recommended answer of each; another answer changes the task named at the end.

### Question 8 — `add pip` with something that is not a package name

> **Answered 2026-12-01: YES, the recommendation (decision D8).** `add pip` refuses a
> local path, archive, URL / VCS argument and `-e` — also inside requirement and
> constraint files — as "could not be checked" before pip starts; install only with
> `--allow-unchecked`. T5 is no longer blocked by this question. Kept below as asked.

**Terms**

- *Package index* — the public catalogue pip downloads from (PyPI) when you give it a
  name such as `requests`.
- *Prebuilt package* — a package published in ready-to-install form. pip can read what
  it depends on without running anything from it.
- *Build code* — a script inside a package that is not prebuilt; pip has to run it just
  to learn what the package needs. Whoever wrote the package wrote that script.
- *Dry run* — the way hiveguard asks pip "what would you install?" without installing.
- *Requirement file* — a text file with a list of packages, given to pip with `-r`
  (commonly `requirements.txt`); a *constraint file* (`-c`) is the same idea for pinning
  versions.

**What happens.** You decided (D6) that `add pip` works from prebuilt packages only, so
that asking pip "what would you install?" never runs a package's own code. The probe
confirmed this for everything that comes from the package index. It also found the one
door that stays open: when the thing to install is not a name but a *folder on disk, an
archive file or a web address* — `hiveguard add pip ./mylib`, `… pip
https://example.com/pkg.tar.gz`, or a line like that inside a `requirements.txt` — pip
runs that package's build code during the dry run, whatever switch is set. The check
would run code before it has checked anything, which is the defect this build exists to
close.

**Options.**

1. *hiveguard reads what you typed before pip starts, and refuses these cases* as
   "could not be checked", naming the argument (or the line and the file). Nothing runs.
   You can still install with `--allow-unchecked`, knowingly. Everyday use —
   `add pip requests`, `add pip -r requirements.txt` with package names in it — is
   unchanged. The price: hiveguard has to understand pip's arguments instead of passing
   them along, so an unusual pip flag it does not know is also "could not be checked"
   until it is added to the list.
2. *Leave it as today:* such installs are checked after their build code has already
   run. Then the README cannot say that the check runs no package code.
3. *Refuse `add pip` altogether* whenever a requirement file is involved. Simpler, but
   it takes away the most common way pip is used in projects.

**Recommendation: option 1.** It affects you only when you install a local folder, an
archive or a URL through hiveguard, or keep such lines in a requirement file — then you
get a clear refusal instead of a silent run. Cost if this is the wrong call: those
installs need `--allow-unchecked` (one extra word, and they are not checked); and the
flag list will need an addition now and then. Cost of option 2 if *it* is wrong: a
malicious or broken local package runs its code on your machine during something you
believed was only a check.

*Changes if the answer is not option 1:* task T5 (and the README text of T10).

### Question 9 — `add pnpm` inside a pnpm workspace

> **Answered 2026-12-01: YES, the recommendation (decision D9).** In a pnpm workspace the
> check accepts that pnpm downloads the tree into the temporary copy, keeps everything in
> the temp folder and says so in one line — on condition that probe N6 confirms nothing is
> left outside it; if N6 fails, the question returns to the maintainer. Kept below as asked.
> **N6, run 2026-12-01:** the condition holds on Linux once two environment variables are
> added to the pnpm line (5.1); no script ran. It was not measured on a Mac: the workspace
> path stays "could not be checked" there until T3 has repeated the listing. No new question.

**Terms**

- *Workspace* — one repository that holds several packages which share one lockfile
  (pnpm marks it with a `pnpm-workspace.yaml` file).
- *Lockfile* — the file in which the manager records the exact version of every package
  of the project.
- *Throwaway copy* — hiveguard copies the few files that describe your project into a
  temporary folder, lets the manager work out the new versions there, and deletes the
  folder. Your project is not touched.
- *Install script* — a command a package asks the manager to run when it is installed.
  This is how a malicious package does damage. The check switches these off.
- *Package store* — pnpm's own folder on disk where it keeps every package it has ever
  downloaded, shared by all projects.

**What happens.** For the check, hiveguard asks each manager to *only work out the
versions* and write the lockfile, without downloading or unpacking packages. pnpm does
that in an ordinary project. In a workspace it ignores the request: the probe showed
that it downloads every package of the tree and links them into the throwaway copy — a
complete install, only in the temporary folder. No install script ran in any of the
three cases tried. So nothing was executed, but the packages of a tree that has not been
checked yet are downloaded to the machine, and unless told otherwise pnpm keeps them in
its shared package store afterwards.

**Options.**

1. *Accept it, contained.* The check lets pnpm do this in the throwaway copy and tells
   pnpm to keep its package store for this run inside the temporary folder as well, so
   that everything is deleted when the check ends. The output says in one line that the
   packages were downloaded to a temporary folder and no script was run. This is the
   same situation the design already accepts for Yarn 1 and for Go, which also cannot
   work out versions without unpacking. The check is slower in workspaces (a real
   download).
2. *Refuse.* Every `add pnpm` in a workspace is "could not be checked"; you install with
   `--allow-unchecked` or outside hiveguard. Nothing is downloaded, and pnpm workspaces
   get no check before the install at all — only the daily scan afterwards.
3. *hiveguard edits your project file itself* and asks pnpm to re-lock. Rejected
   earlier and still: hiveguard would be choosing which version range gets written,
   which is the manager's decision.

**Recommendation: option 1**, on the condition that one more probe (N6) confirms that
with the store inside the temporary folder nothing is left on the machine and that a
package's install script does not run; if the probe fails, option 2 applies
automatically. It affects you in every pnpm workspace project. Cost if option 1 is the
wrong call: packages that turn out to be vulnerable were downloaded and unpacked in a
temporary folder (not run, not installed, deleted) before you were warned. Cost if
option 2 is the wrong call: in workspaces — the larger projects — `add pnpm` gives no
protection, and the habit of typing `--allow-unchecked` forms exactly where it matters.

*Changes if the answer is option 2:* the pnpm part of task T3 becomes a stop with a
reason line; probe N6 is not needed.

## 15. Amendments from the build (2026-12-02)

Built and committed: the flow, the gate, the project copy, and the resolvers for
gem, go, npm and pnpm, uv, cargo, Composer and pip. The task reviews
added rules that sections 1–14 did not have. They are listed here, per part. Where a
rule contradicts an earlier paragraph, that paragraph is corrected in place and
points here. The quoted texts are the ones the tool prints.

Every amendment has four parts. **Rule** — what the tool does now. **Why** — the
failure it prevents. **Cost** — who is stopped or gets a changed install, and how
often. **Status** — one of three:

- *owner* — decided by the owner;
- *orchestrator* — decided by the orchestrator on the owner's behalf during the
  build, awaiting the owner's confirmation;
- *live wave* — rests on an assumption about the manager's behaviour that is to be
  confirmed in the live Docker wave.

No amendment below could be traced to a recorded decision of the owner, so none
carries *owner*. The ones that change what a user experiences are repeated as
questions in section 16.

**Pass of 2026-12-03.** The final fix wave and three live Docker waves are in. New
amendments carry the date in their heading; an earlier amendment the wave changed is
corrected in place with "(2026-12-03)". Where a status said *live wave*, the result
is now written next to it. A fourth status exists: *live-confirmed* — the rule was
exercised against the real manager in Docker (Linux arm64 only, 16.13). Evidence
pointers in parentheses name the live result files (T9a, T9b, T9c).

### 15.1 The flow

**F1. A resolver or helper cannot replace a part of hiveguard.**
- Rule: functions inherited from the caller's shell are removed before anything
  runs. The gate's and the project helper's functions are made read-only and their
  checksum is recorded. After every step the flow looks at three things. The step's
  error output contains a shell message about a read-only function or variable →
  `internal: the resolver or a helper tried to replace a part of hiveguard`. The
  cleanup of the temp folder is no longer the flow's own → `internal: the resolver
  or a helper replaced hiveguard's cleanup of its temp folder`. The checksum
  differs → `internal: the resolver replaced a function of the gate or the project
  helper`. Each is "could not be checked", exit 3, and the install command is
  emptied, so `--allow-unchecked` answers `--allow-unchecked does not apply: there
  is no install command for this request`.
- Why: a resolver bug that redefined a gate function would turn the gate into
  whatever the resolver wrote, and the run could print "clean" without a scan.
- Cost: the error-output test matches the text, not the cause. A manager whose own
  error message happens to contain `: readonly variable` stops the run with an
  internal reason and no override. Not seen in any probe; expected to be rare.
  (2026-12-03) Narrowed: the test acts only when the message names one of
  hiveguard's own functions or variables, so a manager's message about a name of its
  own no longer stops the run.
- Status: orchestrator.

**F2. The install runs in the user's environment, not the check's.**
- Rule: before the install the flow restores the file-creation mask, removes every
  exported variable that was not exported when hiveguard started, puts back the
  values that were, uses the user's own `PATH`, and returns to the folder the
  command was typed in. If the environment cannot be restored the install does not
  run (`✖ install failed`, with exit code 125 in the line). The word-splitting
  setting and the mask are also restored after every step of the check.
- Why: the check sets switches for its managers (cache folders, "no scripts"). One
  of them leaking into the real install would install differently from what the
  user typed, silently.
- Cost: none for the user.
- Status: orchestrator.

**F3. The temp folder is removed before the install starts.**
- Rule: copied settings files (which can hold registry tokens) are deleted before
  the manager installs. If the folder cannot be removed the tool prints on the
  error stream `hiveguard add: could not remove its temp folder <folder> — it may
  hold copied settings files with registry tokens; remove it by hand`.
- Why: a long install, or one that is interrupted, would otherwise leave copies of
  token files in the temp area.
- Cost: none.
- Status: orchestrator.

**F4. An outcome the flow does not know is "could not be checked" and never installs.**
- Rule: `internal: unknown outcome '<state>'`, exit 3, no install, also under
  `--allow-unchecked` and `--force`.
- Why: a new or misspelt state from a resolver must not fall through to the
  install branch.
- Cost: none unless there is a bug; then a stop instead of an install.
- Status: orchestrator.

**F5. Exit codes as built.**
- Rule: 0, 1, 2, 3, 4 as in 2.2. In addition 128 + the signal number when the run
  is interrupted (130, 143, 129), with `✖ NOT CHECKED — hiveguard add was
  interrupted` / `Nothing was installed.` when that happens before the install.
  When the first word of the install command is a shell function or alias instead
  of a program, the install is not started: `hiveguard add: <word> is not a program
  here (<kind>)`, then `✖ install failed (… exit 126)`, exit 4.
- Why: a script that calls hiveguard must be able to tell "interrupted" from
  "stopped by a finding".
- Cost: none.
- Status: orchestrator.

**F6. Which programs the check finds, and which the install finds.**
- Rule: the check looks for its tools in this order: the folders in
  `HIVEGUARD_TOOL_PATH`; the user's own `PATH` entries that are absolute paths
  (relative and empty entries are dropped); then the fixed folders
  `/opt/homebrew/bin`, `/usr/local/bin`, `/usr/bin`, `/bin`, `/usr/sbin`, `/sbin`
  as a fallback. The manager is located once and that location is used for the
  whole check. The install uses the user's own `PATH`; if a different copy of the
  manager would be found there than the one the check used, the check's folder is
  put in front for the install.
- Why: the earlier order put fixed folders before the user's, so an activated
  environment or a version manager was passed over and the check ran another copy
  of the manager than the install. A relative `PATH` entry would let a file in the
  project folder stand in for a tool.
- Cost: a user who relies on a relative `PATH` entry to find the manager gets
  `<manager> is not installed`. Rare.
- Status: orchestrator.

**F7. Lines printed outside the decision function.**
- Rule: the outcome line and the override lines are printed in one place. The lines
  that place cannot reach are exactly the ones listed in 2.4 ("Lines printed outside
  the outcome decision"): the interrupted line, `✖ NOT CHECKED — internal: hiveguard
  add stopped unexpectedly`, `✖ install failed (hiveguard add stopped during the
  install step)`, and the dim `bumblebee guard not found — installing without it`.
- Why: no end of the run may be silent.
- Cost: none.
- Status: orchestrator.

**F8. Known gap: note lines appear only after a resolved tree.**
- Rule: the where line, the note lines and the "no lockfile" line are printed after
  the resolver and the project check have succeeded. On "nothing to check", and on
  a "could not be checked" that is overridden with `--allow-unchecked`, no note
  line is printed.
- Why it matters: pip's note `bumblebee guard does not cover 'python -m pip'` is
  therefore missing on exactly the two paths where an install happens without a
  scanned tree.
- Cost: a pip user on those two paths is not told that the guard is not in the
  path.
- Status: **closed 2026-12-03** by F9 and F10 — one of the two paths no longer
  installs, and the other prints its notes.

**F9 (2026-12-03). "Nothing to check" never installs.**
- Rule: when the manager says the command would add nothing, the run prints `nothing
  to check: <text> — nothing was installed` and ends with exit 0. No install command
  is started, under `--allow-unchecked` and `--force` as well. pip is the only
  manager that reports it (text: `everything named is already satisfied in <place>
  (pip)`).
- Why: the earlier flow went on to the "no-op" install. That install resolves again;
  with `-U`, or after a release published in between, it could bring in a tree
  nobody checked — after a run that scanned nothing. Seen live before the fix: the
  line was followed by an unpinned `pip install` (T9a).
- Cost: a user who repeats `add pip <name> -U` to upgrade a package that is "already
  satisfied" gets no install; they have to name the version they want.
- Status: orchestrator; live-confirmed (T9c item 10 — by the message and the absent
  install line; the harness could not log pip calls directly).

**F10 (2026-12-03). Note lines print once per run, on the override path too.**
- Rule: a resolver's note lines are printed once, also when the run ends "could not
  be checked" and is continued with `--allow-unchecked`.
- Why: F8 — the notes that say what was *not* covered were missing exactly where an
  install ran without a scanned tree.
- Cost: none.
- Status: orchestrator.

### 15.2 The gate

**G1. The scanner runs with the gate's own empty configuration.**
- Rule: the scanner is started with `--config` pointing at an empty file the gate
  writes. If the scanner's output nevertheless says that a filter was loaded or that
  packages were filtered out, the answer is refused as "could not be checked".
- Why: a scanner configuration in the project or in the user's home can ignore
  advisories or packages. With it the scanner would answer "no findings" about a
  vulnerable tree and the gate would accept it.
- Cost: a user who ignores an advisory on purpose in their scanner configuration
  still gets the finding in `hiveguard add`. That is intended.
- Status: orchestrator.

**G2. The answer must be about the files that were handed over.**
- Rule: an answer that lists a file the gate did not pass → `the scanner could not
  check the tree (exit <N>): it listed a file it was not given (<path>)`. An empty
  answer → `the scanner printed nothing`; one that is not a scan result → `the
  scanner's output is not a scan result`. Packages are compared by ecosystem, name
  and version, not by name and version alone.
- Why: without the ecosystem, `foo@1.0.0` in a baseline of one manager would hide
  `foo@1.0.0` of another as "already in the project".
- Cost: none.
- Status: orchestrator.

**G3. A baseline must be the copy made before the add.**
- Rule: besides the rules of section 3, a baseline is accepted only from the
  `before` folder of the temp area and only if it is not a symbolic link; otherwise
  `internal: resolver handed over an invalid tree`.
- Why: a baseline that is really the new tree hides every finding.
- Cost: none.
- Status: orchestrator.

**G4. Retries: two line forms, and a known defect.**
- Rule: the retry line is `the vulnerability service refused the request (HTTP
  <code>) — retrying (<k> of <N>)…` or `the vulnerability service (OSV) could not be
  reached — retrying (<k> of <N>)…`. The final reason for a code other than 403 is
  `the vulnerability service (OSV) refused the request: HTTP <code> (<k> attempts)`.
- Known defect: a network timeout (`… i/o timeout`) is not recognised as a service
  error and is not retried (2.5). The run ends "could not be checked" at once.
- Cost: on a slow network the user sees a stop where two repeats were promised.
- Status: the line forms — orchestrator. The timeout (2026-12-03): `i/o timeout` is
  now in the gate's list of service errors and is retried; `TLS handshake timeout`
  is not in it and still ends the run at once (fix log).

**G5 (2026-12-03). The scanner reads the handed-over files as written
(`--no-resolve`).**
- Rule: the scanner is called with `--no-resolve`. It looks up exactly the packages
  the lockfile or list names and does not work out further dependencies itself.
- Why: for a requirements list the scanner otherwise asks a second service
  (deps.dev) for the dependencies. Every list hiveguard hands over is already the
  full resolved tree, so the second lookup adds nothing — and where that service is
  unreachable it failed every `add pip` closed. Observed: this host's IPv4 address
  gets HTTP 403 from it, and every pip run ended "could not be checked" (T9a) until
  the flag was in; with it `add pip` works on this host again.
- Cost: none for coverage — the resolver's tree is complete by construction, and the
  minimum count and the required names still have to come back. A resolver that
  handed over an incomplete list would no longer be completed by the scanner; that
  is what the count and the required names are for.
- Status: orchestrator; live-confirmed with osv-scanner 2.7.0 (T9c item 1: the
  second service was refusing during the run, so the flag was really in use).

**G6 (2026-12-03). A counted package the scanner lists as a git source is refused.**
- Rule: when the scanner's answer lists a counted package under the git ecosystem,
  under no ecosystem, or with a commit and no version → `the scanner listed <package>
  as a git source, which it cannot look up by version; not covered`.
- Why: advisories are matched by name and version. A package the scanner knows only
  by a commit has nothing to match on, and its "no findings" would mean "not looked
  up" — reported as clean.
- Cost: none beyond what the resolvers already stop; this is the backstop behind
  their own git stops (15.4 N7–N9, 15.7 U4, 15.11 M2). On the fix log: refusing every
  entry that carries a commit at all would over-stop Composer, whose lock entries
  carry one beside the version; that needs a study of the scanner's output first.
- Status: orchestrator.

### 15.3 The project copy

**P1. Stop 14 (bun and `.env`) reads definitions, and refuses what it cannot read.**
- Rule: a variable name counts only where a line defines it (`NAME=…` or `export
  NAME=…` at the start of the line). A line that is neither a comment, nor empty,
  nor a definition → `<file> has a line the check cannot read as a setting; the
  check cannot tell whether bun takes settings from it`. A file that cannot be read
  → `<file> could not be read; the check cannot tell whether bun takes settings from
  it`. The stop for a matching name is unchanged: `bun would read <NAME> from <file>
  when it resolves; the check never copies .env files`, hint `set <NAME> in your
  shell instead of in <file>, then repeat`.
- Why: "the name anywhere on the line" stopped projects whose `.env` merely mentions
  such a name inside a value. But a reader that looks only for definitions can be
  fooled by a line it does not understand, so such a line stops instead of passing.
- Cost: a `.env` with a value that spans several lines — a private key in PEM form
  is the common case — stops every `bun add` in that project. Only bun users are
  affected; among them it is common enough to annoy. The proposal on the fix list:
  accept a quoted value that spans lines, after a look at how bun itself reads
  `.env`.
- Status: orchestrator. The multi-line case (2026-12-03): confirmed live as an
  over-stop — bun 1.4.5 reads a quoted value that spans lines without trouble
  (T9b). Still stopped; on the fix log.

**P2 (2026-12-03). A project `.env` that moves bun's cache stops the check.**
- Rule: stop 14 also matches `BUN_INSTALL_CACHE_DIR` and `BUN_INSTALL` defined in the
  project's `.env`. The same setting in `bunfig.toml` is the resolver's stop (15.5
  YB10).
- Why: observed live (T9b) — with either one, the check wrote bun's cache to a folder
  the project chose, outside the run's folder. The check may write to the manager's
  own cache; it may not write where a project file tells it to.
- Cost: a bun project that keeps its cache folder in `.env` is "could not be
  checked" until the variable is set in the shell instead.
- Status: orchestrator; live-confirmed (T9c item 8: stop, exit 3, the folder was not
  created; the control without hiveguard created it).

### 15.4 npm and pnpm

**N1. A package typed without a version is installed at the checked version.**
- Rule: for a package typed as a bare name, or with a tag such as `@latest` or
  `@next`, the version the manager chose is read from the lockfile the check wrote,
  and the install names it: `left-pad` becomes `left-pad@1.3.0`. One line per such
  package: `checked <name>@<typed, or latest> = <version>; installing exactly that`.
  **A version or range the user typed (`left-pad@^1`) is installed as typed.** The
  dependencies of the named packages are never fixed: npm and pnpm resolve them
  again at install. Under `--allow-unchecked` the arguments are unchanged.
- Why: between the check and the install a new release can be published; without
  the fixed version the install would take it unchecked after a "clean" line.
- Cost: the saved requirement in `package.json` is still written by the manager
  from the exact version (for example `^1.3.0`), as it would be for a bare name.
  Known over-reach on the fix list: a compound spec such as `name@1 || beta` is
  treated as a tag and replaced by the exact version, and a name typed twice
  (`left-pad left-pad@1`) is passed as `left-pad@1.3.0 left-pad@1`.
- Status: orchestrator; live-confirmed (T9a: `left-pad` → `npm install
  left-pad@1.3.0`; `left-pad@^1` installed as typed). That typed ranges and all
  dependencies still resolve again is now said in the output (N10) and remains
  question 16.8.

**N2. When the version cannot be read with certainty, the run stops.**
- Rule: for npm the version is read from the entry of the package in the folder the
  add goes into (walking up to the project root), registry entries only; with `-w
  <workspace>` the entry cannot be located that way. For pnpm it is read from the
  lockfile's entry for the folder the add goes into (`-w` means the root), and every
  listing of the package there must agree. Otherwise → `the version <manager> chose
  for <name> could not be read from <lockfile> with certainty; installing it as
  typed could pick a different one`.
- Why: installing a guessed version would be worse than installing as typed; and
  installing as typed after a "clean" line is the window N1 closes.
- Cost: `npm install <name> -w <workspace>` without a typed version is "could not
  be checked". Typing a version (`name@1.3.0`) avoids the stop. Occasional, in
  workspaces only.
- Status: orchestrator.

**N3. pnpm settings that point outside what the check reads.**
- Rule, each before pnpm runs. A variable (any case) `pnpm_config_userconfig`,
  `pnpm_config_globalconfig`, `npm_config_userconfig` or `npm_config_globalconfig` →
  `<variable> points pnpm at another settings file; the check does not read it; not
  covered`, hint `to check, unset <variable> and repeat`. A setting that moves
  pnpm's install folders (`modules-dir`, `virtual-store-dir`, in the environment, in
  the user's files or in the project's `.npmrc` / `pnpm-workspace.yaml`) → `<where>
  sets <key>, which moves pnpm's installed packages where the check does not look;
  not covered`. The user's files are now five: `config.yaml` and `rc` in each of
  pnpm's two settings folders, and `~/.npmrc`.
- Why: the check proves "nothing was installed during the check" by looking for a
  `node_modules` folder in its copy. A setting that moves that folder elsewhere
  would let an install pass unseen. A settings file the check does not read can
  name a hook file.
- Cost: users who relocate pnpm's folders or keep pnpm settings in a custom file
  are "could not be checked" until they unset it. Rare.
- Status: orchestrator.

**N4. Settings files are read strictly.**
- Rule: a user settings file with a backslash anywhere, or a quoted key → `<file>
  could not be read by the check (a backslash or a quoted key); it could name a pnpm
  hook file that way; not covered`.
- Why: the hook-file test is a text test for the word `pnpmfile`; an escaped
  spelling of the key would pass it.
- Cost: a Windows-style path with backslashes in `~/.npmrc` stops every `add pnpm`.
  Rare on macOS and Linux.
- Status: orchestrator.

**N5. pnpm inside a workspace ships as a stop.**
- Rule: a `node_modules` in pnpm's copy after the run → `internal: pnpm installed
  packages into the copy instead of only resolving`. The note-line path of 5.1
  (decision D9) is built but switched off.
- Why: the macOS listing that D9's condition asks for (5.1) has not been run.
- Cost: on pnpm versions that install inside a workspace despite the lockfile-only
  switch (11.23 in the probes), `add pnpm` in a workspace is "could not be
  checked". On versions that honour the switch (11.29) it works.
- Status (2026-12-03): **still a stop.** Live on Linux (T9a): pnpm 9.15.9 and
  10.34.9 install into the copy and are stopped; 8.15.9 and 12.25.1 only write the
  lockfile and are checked. With the note path switched on, 9 and 10 left nothing
  outside the run's folder and the tree was checked. The owner's condition was a
  listing on a macOS host; that was not run. Question 16.12.

**N6. Local archives by name, and the error line.**
- Rule: a word that names an archive (`.tgz`, `.tar`, `.tar.gz`, in the name or
  after `@`) is not a registry package and stops with the "not a registry package"
  reason. The manager's message is looked for in its error output first, then in
  its normal output; for pnpm a line with `ERR_PNPM_` anywhere wins over a line that
  starts with `[` and an upper-case code.
- Why: `foo.tgz` passes the name grammar but is a file to npm.
- Cost: none.
- Status: orchestrator.

**N7–N12 hold for npm, pnpm, yarn and bun alike.**

**N7 (2026-12-03). Git is switched off during every check call.**
- Rule: every call of a node manager before the install runs with a stand-in `git`
  program first on its search path (also handed to npm as its git). The stand-in
  answers the version question and refuses everything else, writing down each call.
  In addition git's own switches are set: no transport is allowed, git never asks
  for a password, and neither the system's nor the user's git configuration, nor
  one passed through the environment, is read. After each call — **also when the
  manager exits 0** — a recorded call that fetches a repository (clone, fetch,
  ls-remote and the like; probes such as `config` or `rev-parse` do not count), or
  git's own refusal in the manager's output, ends the run: `<manager> needed a git
  repository to resolve the tree (<what was seen>); packages fetched from git are
  not covered`. The install is not affected; it runs with the user's git.
- Why: observed in Docker. Yarn 1, Yarn 3 and 4, npm and pnpm 9 run the lifecycle
  scripts of a dependency fetched from git **while they resolve** — Yarn even with
  scripts switched off and in lockfile-only mode (the control runs left marker
  files; T9c item 4c). In the first live wave a registry package that depended on a
  git repository made Yarn 1 run that repository's code inside the check, before the
  stop that reads the lockfile afterwards could act (T9b). The check must not run
  the code it is checking, so the repository must never arrive. The exit-0 clause:
  a manager may skip an *optional* git dependency it could not fetch and finish
  successfully, leaving no trace in the lockfile — the tree would look complete and
  clean while the install, with git working, fetches it.
- Cost: any tree that needs a git repository is "could not be checked" — together
  with N8 and N9 this is a deliberate limit, common in company projects with
  internal packages on GitHub. A manager that calls git for a reason of its own
  during resolution would be stopped too; none did in the live runs of registry-only
  trees (T9c items 2, 3, 5). bun can fetch a repository with its own code, without
  git; for bun the after-scan (N8) is the guard.
- Status: orchestrator; live-confirmed for npm 10, pnpm 9 and 10, Yarn 1.22, 3.8.7
  and 4.5.3, bun 1.4.5 — every run "could not be checked", no marker file (T9c item
  4b). Yarn 4.19 stops earlier by a block of its own. Exercised over the `git://`
  transport only; other transports rest on the static stops and unit tests (fix
  log).

**N8 (2026-12-03). The lockfile the manager wrote is read entry by entry.**
- Rule: after the run, each package of the resulting lockfile must be a plain
  registry package. Stops, for npm and pnpm: `the tree <manager> resolved names a
  package fetched from a git repository (<name>); the check does not cover git
  packages; not covered`; `… names <name>, which is not a registry package; …`;
  `… names <name> without an integrity checksum; the check cannot tell what would
  be installed; not covered`; `<lockfile> could not be read by the check (an entry
  it cannot read: <name>); not covered`. For yarn and bun the git test on the
  lockfile is a separate one with the same reason line. For all four, the archive
  rule: `the tree <manager> resolved fetches <name> from a URL (<url>) that this
  project did not name before the add; the scanner would trust the version that
  file claims; not covered`, and `… names <name> but fetches it from an archive
  named for another package or version (<url>); not covered`. Left out as the
  project's own code: npm links and workspace folders, pnpm's folder entries.
- The archive-URL rule in full: an archive address passes only when **all three**
  are proven — its path is the registry form for exactly this entry's name and
  version, and its host is one of: the two public registries (`registry.npmjs.org`,
  `registry.yarnpkg.com`), a registry configured for the run (the project's and the
  user's settings files, the registry variable), or a host a lockfile of the
  project already named before the add. An address the project's lockfiles already
  held before the add stays as it was.
- Why: the scanner looks a package up by the name and version the lockfile claims.
  An entry may claim `lodash 4.17.21` and point at any file. The first form of the
  rule accepted "registry form on any host"; it was **withdrawn** because the form
  of a path proves nothing about who serves it — a dependency can name an archive
  on a host of its author's choosing, shaped like a registry address, and the
  scanner would report the claimed version clean. Host alone is not enough either:
  the address must also name this package and this version.
- Cost: over-stops, on the fix log. A registry set only in npm's global settings
  file or by a `--registry` word is not read, so its archives stop. An npm lock
  entry that has no integrity checksum stops. pnpm keys of the `npm:` alias form
  stop.
- Status: orchestrator; live-confirmed for registry-only trees (express, 64
  packages: clean for npm 10 and 11 and pnpm 9 and 10, never a false stop — T9c
  item 2).

**N9 (2026-12-03). Git, URL and file specs are looked for before the manager runs.**
- Rule: the copied `package.json` files are read — every dependency kind,
  `overrides`, `resolutions`, `pnpm.overrides`, catalogs — and `pnpm-workspace.yaml`
  (overrides, catalogs), and the lockfiles the copy started with. A value that
  names a git repository in any spelling → `<file> names a package fetched from a
  git repository (<name>); …`. A value taken from a catalog when no copied file
  holds the catalog, or a workspace file with overrides or a catalog in a form the
  reader does not follow → `<file> could not be read by the check (overrides or a
  catalog it cannot read); not covered`.
- Why: N7 stops the fetch; N9 stops before the manager is started at all, with a
  reason that names the file and the package instead of a git error.
- Cost: a project that already depends on a git package cannot add anything with
  `hiveguard add`, whatever is added. Common where internal packages are installed
  from repositories.
- Status: orchestrator; live-confirmed for all four managers (T9c item 4a).

**N10 (2026-12-03). The output says what resolves again at install.**
- Rule: two note lines. For a typed range: `<name>@<typed> is installed as typed:
  the manager resolves it again at install; a release published in between was not
  checked`. When the tree is larger than the named packages: `dependencies of the
  named packages resolve again at install`.
- Why: N1 fixes only a package typed without a version. The rest was silent, while
  uv and cargo said so (16.8, option a — taken).
- Cost: none.
- Status: orchestrator.

**N11 (2026-12-03). pnpm's store lock files stay in the run's folder.**
- Rule: the pnpm run gets a third folder variable (`XDG_RUNTIME_DIR`, a folder of
  mode 700 inside the run's temp folder) next to the two of 5.1.
- Why: pnpm 12.25.1 left zero-byte lock files for its store directly under `/tmp`,
  not under the run's folder (T9a) — a write outside the temp area, against D9's
  condition, small as it is.
- Cost: none.
- Status: orchestrator; live-confirmed (T9c item 6: listing of `/tmp` before and
  after two runs identical).

**N12 (2026-12-03). Corepack never asks during the check.**
- Rule: Corepack's download question is switched off for every check call, and no
  call reads the terminal.
- Why: with a cold Corepack on a terminal, the question "download this release?"
  made the tool hang with nothing on screen (T9b).
- Cost: Corepack then downloads the release the project pins without asking — into
  the user's Corepack cache, the same download any command of that manager in the
  project triggers. Noted on the fix log as a write the check causes.
- Status: orchestrator; live-confirmed (T9c item 7: 8–10 s, no question, with and
  without a terminal).

### 15.5 Yarn and bun (2026-12-03)

Built. The shared rules are N1, N2 and N6–N12 of 15.4; the ones below are Yarn's and
bun's own.

**YB1. Yarn majors 1, 3 and 4 are covered; 2 and 5 and later are not.**
- Rule: first number 1 → the Yarn 1 line; 3 or 4 → the newer line; 2 → `Yarn
  <version> is not covered: 'yarn add' of Yarn 2 cannot resolve without installing`;
  anything else → `Yarn <version> is not covered yet`.
- Why: the earlier text said "3 and later". A future major was never run; a
  generation the check has not seen may install where the known ones only resolve
  (5.1, critical core E).
- Cost: a new Yarn major is "could not be checked" until it is probed.
- Status: orchestrator; live-confirmed for 1.22.22, 3.8.7, 4.5.3 and 4.19.0 (T9c
  item 3).

**YB2. The Yarn version is asked in the copy and in the real folder.**
- Rule: `yarn --version` runs in the check's copy and then in the folder the
  command was typed in. Different answers → `another Yarn answers in the check's
  copy (<v>) than in this project (<v>); not covered`. An answer that is not one
  version line → `the Yarn version could not be read: <output>`. No second call to
  yarn follows an answer that is not covered.
- Why: which Yarn starts is decided by Corepack and by the project's own pinned
  release. If the copy and the real folder disagree, the check runs one Yarn and
  the install another — possibly of the other generation.
- Cost: one more start of yarn per run; nothing is written.
- Status: orchestrator.

**YB3. A `yarn.lock` must be in the format of the Yarn that runs.**
- Rule: every `yarn.lock` the copy started with is tested before the add. A Yarn 1
  file under Yarn 3 or 4, or the reverse → `<file> is in the format of another Yarn
  generation than Yarn <version>, which runs here; not covered`, hint `run 'yarn
  install' once, then repeat`.
- Why: Yarn 3 and 4 migrate a Yarn 1 lockfile on first contact and re-resolve
  everything; the baseline "before the add" would then be a tree the project never
  had. Yarn 1 cannot read the newer format.
- Cost: a project in the middle of a Yarn upgrade is stopped once, with the way out.
- Status: orchestrator.

**YB4. Yarn's settings files are read strictly.**
- Rule: the `.yarnrc.yml` and `.yarnrc` files copied with the project and the
  user's own are read before yarn runs. Stops: `<file> loads Yarn plugins
  (plugins); the check does not run plugin code; not covered`; `<file> starts a
  Yarn release outside the project (yarnPath); not covered` and, for a release the
  check cannot find as a regular file next to the settings file, `… that the check
  cannot find as a regular file; not covered`; `<file> sets <key>, which moves what
  Yarn reads or writes where the check does not look; not covered` (the lockfile
  name, the install-state path, the Plug'n'Play paths, the virtual and patch
  folders, the environment-file setting; for Yarn 1 the modules folder and the
  offline mirror); `<file> sets <key>, which changes what packages depend on; not
  covered` (`packageExtensions`, catalogs); `<file> adds command-line options to
  Yarn (<option>); the check does not follow them; not covered` (Yarn 1); and
  `<file> could not be read by the check (a key it cannot read); not covered` for a
  byte-order mark, a tab in an indent, a key with a backslash or outside plain
  letters, a line the reader cannot take as a key.
- Why: each of these makes Yarn read, write or resolve somewhere the copy does not
  show. A lenient reader that skips a line it does not understand would let exactly
  such a key through.
- Cost: projects with Yarn plugins or `packageExtensions` — both common in larger
  Yarn 3 and 4 projects — are "could not be checked". A project that pins its Yarn
  release inside the project (`.yarn/releases/`) passes (T9b).
- Status: orchestrator.

**YB5. An offline mirror stops Yarn 1.**
- Rule: `yarn-offline-mirror` in a `.yarnrc`, in a copied `.npmrc` or `~/.npmrc`
  (Yarn 1 reads npm's files too), or as an `npm_config_…` variable → `<where> sets
  yarn-offline-mirror, which moves what Yarn reads or writes where the check does
  not look; not covered`.
- Why: with a mirror Yarn 1 takes archives from a local folder and writes new ones
  into it — a source the scanner knows nothing about, and a write outside the temp
  area.
- Cost: teams that use an offline mirror cannot use `add yarn`. Uncommon.
- Status: orchestrator.

**YB6. Tripwire: Plug'n'Play files, and Yarn's own confirmation.**
- Rule: Yarn's Plug'n'Play files are listed in the copy before and after the add;
  one that appears counts like a `node_modules` folder → `internal: yarn installed
  packages into the copy instead of only resolving`. On the newer line the output
  must contain Yarn's line that the link step was skipped, else `Yarn <version> did
  not confirm that it only updated the lockfile (no YN0073 line); not covered`.
- Why: Yarn 3 and 4 install without a `node_modules` folder by default; the folder
  test alone would not notice an install.
- Cost: none seen.
- Status: orchestrator.

**YB7. Only known Yarn and bun variables may be set.**
- Rule: a `YARN_*` or `BUN_*` variable (any case) outside a fixed list — the ones
  the check sets itself, display, registry, token, proxy and timeout settings →
  `<NAME> is set in your environment and changes what <manager> reads or writes;
  the check does not follow it; not covered`, hint `to check, unset <NAME> and
  repeat`.
- Why: the same reason as YB4, for settings that arrive through the environment.
- Cost: a variable the list does not know stops the run. Seen live: the official
  bun Docker image sets a transpiler-cache variable, so every `add bun` in that
  image is "could not be checked" until it is unset (T9b).
- Status: orchestrator.

**YB8. `.env.yarn` stops Yarn 3 and 4.**
- Rule: a `.env.yarn` between the current folder and the project top → `Yarn reads
  .env.yarn in this project when it starts; the check never copies .env files; not
  covered`, hint `set those variables in your shell instead of in .env.yarn, then
  repeat`.
- Why: the same rule as bun's `.env` (15.3 P1): the copy has no `.env` files, so
  the check would run with other settings than the install.
- Cost: projects that keep Yarn settings in `.env.yarn`. Uncommon.
- Status: orchestrator.

**YB9. The install names the checked version; Yarn then saves it exactly.**
- Rule: N1 for yarn and bun. For Yarn the line reads `checked <name>@<typed, or
  latest> = <version>; installing exactly that; yarn saves exactly <version> to
  package.json (not a range)`.
- Why: as N1. The extra words: Yarn writes what was typed into `package.json`, so
  the pinned word becomes an exact version there, where a bare `yarn add <name>`
  would have saved a caret range. Observed (T9c item 3): `package.json` has
  `left-pad` at `1.3.0`. pnpm does the same (`"debug": "4.3.4"`, T9a) without the
  line saying so; npm and bun keep a range.
- Cost: the user's `package.json` differs from what a plain `yarn add` or `pnpm
  add` would have written. Question 16.10.
- Status: orchestrator; owner decision asked in 16.10.

**YB10. bun: code loaded before the run, and the cache folder.**
- Rule: a `bunfig.toml` (the project's or the user's) that names a preload → `<file>
  names code bun loads before it runs (preload); the check does not run it; not
  covered`; one that sets the install cache folder → `<file> sets the bun cache
  folder (install.cache), which moves what bun reads or writes where the check does
  not look; not covered`. The `.env` route is 15.3 P2.
- Why: preload is project code that would run inside the check. The cache: observed
  live, the check wrote to a folder the project named (T9b).
- Cost: bun projects with a preload or a relocated cache. Uncommon.
- Known limits (fix log): `bun add -g` checks only the new package in an empty
  project; packages already in the global set are not looked at, and the where line
  says "empty project". A binary `bun.lockb` was not exercised (bun 1.4.5 writes
  the text form only).
- Status: orchestrator; live-confirmed (T9c item 8).

**YB11. The Yarn 1 update-check switch is kept away from Yarn 3 and 4.**
- Rule: the setting that silences Yarn 1's self-update check is passed to the
  version question and to the Yarn 1 line only; on the newer line it is removed,
  also when it comes from the user's environment.
- Why: Yarn 3 and 4 refuse every add when they see it as an unknown setting. In the
  first live wave every Yarn 3 and 4 check ended "could not be checked" for that
  reason (T9b) — fail-closed, but the newer line was unusable.
- Cost: none.
- Status: orchestrator; live-confirmed (T9c item 3).

### 15.6 pip

**Y1. The install names every checked version.**
- Rule: the install is the checked command plus `name==version` for every package
  of the checked tree, with the line `note: installing exactly the checked
  versions`. When the user's command or requirement files use pip's hash-checking
  mode, no version is added: `note: hash-checking mode: the install keeps your
  pinned hashes; no versions are added`.
- Why: pip resolves again at install. Without the versions it could pick a release
  published after the check.
- Cost: none in the normal case; pip installs what it would have installed a
  moment earlier. In hash-checking mode the window stays open for any requirement
  the user did not pin exactly — small, because that mode requires pins.
- Status: orchestrator.

**Y2. Python is started so that the current folder cannot stand in for pip.**
- Rule: Python 3.11 and later is started with `-P -X utf8` in the check and the
  install; 3.7–3.10 with `-X utf8`, and there the run stops when the folder holds
  something Python would load first: `this folder holds a file named pip that
  Python would run instead of pip; not covered` (hint `run hiveguard add from
  another folder`), or `Python <v> puts this folder first on its module path and
  the folder holds importable files (<name>); the check cannot rule out that one of
  them runs instead of pip's own code; not covered` (hint `run it from another
  folder, or use Python 3.11 or newer`). "Importable" is any top-level `.py`,
  `.pyc`, `.so`, `.pyd` file or a folder with `__init__.py`. Below 3.7: `Python <v>
  is older than the check supports; not covered`. If Python does not answer the
  version question: `<python> did not say which Python version it is (exit <N>)`.
  Until the version is known there is no install command at all.
- Why: `python -m pip` puts the current folder first on the module path before
  3.11. A file `json.py` in a freshly cloned project would run inside the check,
  with the user's rights — the check itself would execute untrusted code.
- Cost: **high on a common setup.** The macOS system Python is below 3.11; there
  every `add pip` typed inside a Python project folder (any folder with a `.py`
  file at the top) is "could not be checked". Question 16.2.
- Status: orchestrator; owner decision asked in 16.2.

**Y3. Requirement files must be bytes the check reads the way pip does.**
- Rule: a requirement or constraint file with a NUL byte, a lone carriage return, a
  control byte other than tab and line feed, the byte 0x85, the Unicode line and
  paragraph separators, a byte-order mark, invalid UTF-8, or an encoding
  declaration in its first two lines → `'<file>' has bytes or an encoding line the
  check cannot read the way pip does; not covered`. `-X utf8` makes pip read the
  files as UTF-8 too.
- Why: the check reads the file line by line before pip does. If pip splits lines
  at a byte the check treats as ordinary text, pip sees a line — for instance a
  local path that runs build code — that the check never classified.
- Cost: a requirement file saved with a byte-order mark (some Windows editors) is
  "could not be checked". Rare.
- Status: orchestrator.

**Y4. pip settings: only known-harmless keys pass.**
- Rule: every `PIP_*` variable and every key of `pip config list` must be one of:
  `index-url extra-index-url trusted-host timeout default-timeout retries cache-dir
  no-cache-dir proxy cert client-cert disable-pip-version-check no-input quiet
  verbose pre prefer-binary only-binary upgrade upgrade-strategy user target prefix
  break-system-packages require-virtualenv keyring-provider no-color progress-bar
  no-python-version-warning config-file`. Any other key → `your pip configuration
  sets '<key>' (<source>), which the check cannot follow`. If the list cannot be
  read: `your pip configuration could not be read (pip config list, exit <N>)`.
- Why: the earlier rule stopped on eight named keys. A key pip adds later, or one
  that was forgotten, would have passed unread.
- Cost: a user with an unusual pip setting is stopped until it is removed or the
  key is added to the list. Open point on the fix list: `keyring-provider`,
  `proxy`, `cert` and `client-cert` pass, and `keyring-provider=subprocess` runs
  the user's own `keyring` program during the check (the user's program, not
  package code).
- Status: orchestrator.

**Y5. An index must be an http or https address.**
- Rule: the value of `-i`, `--index-url`, `--extra-index-url`, on the command line
  or in a file, that is not an `http://` or `https://` address is treated as a
  local source and stops with the "local path, archive or URL" reason. From the
  settings: `your pip configuration sets '<key>' (<source>) to a source that is not
  an http or https URL; a local source is not covered`.
- Why: an index given as a folder or `file:` address serves local archives, which
  pip may build.
- Cost: users of a local package mirror on disk. Rare.
- Status: orchestrator.

**Y6. Credentials are masked in what is printed.**
- Rule: wherever an argument or setting is echoed, `scheme://user:password@` is
  shown as `scheme://***@`, and the text is cut at 120 characters.
- Why: an index address with a token would otherwise land in the terminal and in
  logs.
- Cost: none.
- Status: orchestrator.

**Y7. Further stops and lines as built.**
- Rule: `-r` given as a URL → `… is a URL: the check reads only local requirement
  files`; more than 20 files → `more than 20 requirement and constraint files in one
  run; not covered`; `--only-binary` passes only with the value `:all:`;
  `--require-hashes` is understood in files only. The report is refused when an
  entry would not come from a prebuilt wheel: `pip's report names a package that
  would not come from a prebuilt wheel (<name>); not covered`. `VIRTUAL_ENV` that
  is not a usable path → `VIRTUAL_ENV is set to a path the check cannot use`. Two
  more note lines: `note: some packages come from <hosts>; advisories are looked up
  by name on PyPI`, and always `note: bumblebee guard does not cover 'python -m
  pip'; this install is checked by hiveguard only`.
- Why: each closes a way for something other than a registry wheel to be installed
  after "clean", or says plainly what was not covered.
- Cost: none beyond the cases named.
- Status: orchestrator. The guard note is question 16.6. (2026-12-03) The note is
  now printed on every path. On a path that installs without a scanned tree it
  reads `bumblebee guard does not cover 'python -m pip'; an unchecked install is
  checked by nothing`.

**Y8. Known gaps (fix list, not decisions).**
- A requirement file can be changed by another process between the check and the
  install; the install reads it again.
- When the arguments are refused before Python is asked for its version and the
  user overrides with `--allow-unchecked`, the install runs without `-P` and `-X
  utf8`. **Closed 2026-12-03:** the override install now carries the same flags,
  chosen by the Python version. Where they cannot protect — Python below 3.8, or a
  file in the folder that would stand in for pip — the override does not apply.

**Y9 (2026-12-03). Every package of pip's plan must come back from the scanner.**
- Rule: the required names handed to the gate are the names of all packages pip's
  own report lists for the install, in the spelling of that report. The earlier
  text said "no required names".
- Why: without names the gate only counted. A scanner answer of the right size
  that left out the named package would have passed.
- Cost: none seen (requests: 5 packages, clean — T9c item 10).
- Status: orchestrator; live-confirmed on Python 3.12 with pip 25.0 and Python 3.9
  with pip 23.0: installed equals checked (T9a).

### 15.7 uv

**U1. The install is not pinned; the output says so.**
- Rule: both forms install with the user's arguments plus `--no-build`. Both print
  `uv resolves again at install; a release published since the check would not have
  been checked`.
- Why not pinned: a version handed to `uv tool install` is recorded as the tool's
  requirement and a version handed to `uv add` is written into the project's
  manifest. The pin would change what the user asked for.
- Cost: uv is the one Python route where a release published in the seconds
  between check and install is installed unchecked after a "clean" line.
- Status: owner decision pending — question 16.1. (2026-12-03) The live run showed
  a third way: uv accepts the checked versions as constraints in both forms (T9a).
  Not built; 16.1 has the detail.

**U2. Tool form: stops for settings the check would not share with the install.**
- Rule, before uv runs. A uv settings file (the one `UV_CONFIG_FILE` names, the
  user's `uv.toml`, the system ones) with a `[pip]` section → `<file> has a [pip]
  section, which changes the check but not the install; not covered`. A settings
  file that cannot be read, or has a backslash before the first `=` on a line →
  `<file> could not be read; uv reads its settings from it; not covered`. A
  `uv.toml`, a `pyproject.toml` with a `[tool.uv]` table, a `.python-version` or
  `.python-versions` file in the current folder or any folder above it → `<file>
  can change what 'uv tool install' picks, and the check does not read it; not
  covered`, hint `run it from a folder outside the project`; the same files above
  the temp folder → hint `remove that file, or point TMPDIR at another folder`.
- Why: the check resolves with one uv command (`uv pip compile`) and the install
  runs another (`uv tool install`). The two do not read the same settings; a
  setting only one of them reads makes the checked tree and the installed tree
  differ.
- Cost: **the tool form stops whenever it is typed inside a uv project** — which
  is where Python developers usually are. The way out is to change folder.
  Question 16.4.
- Status: **lifted 2026-12-03 for the user's folders.** Twelve live cases with uv
  0.13.12 (T9a): `uv tool install` gave the same result with and without a
  `uv.toml`, a `[tool.uv]` table or a `.python-version` in the current folder or
  the one above, and with `VIRTUAL_ENV`, `CONDA_PREFIX` or `UV_SYSTEM_PYTHON` set;
  only `UV_PYTHON` changed it. `uv pip compile` — the check's command — did read
  `uv.toml`, which is why the check runs in an empty temp folder (U3). What still
  stops: the same files in or above that temp folder, the `[pip]` section and
  unreadable settings files of the user and the system, the environment stops, and
  everything for `uv add`.
- Cost now: the evidence is one uv version on Linux. If another uv version reads
  one of those files for `uv tool install`, the check and the install would use
  different Python versions or indexes and "clean" would describe another tree.

**U6 (2026-12-03). `--with a,b` is split.**
- Rule: a `--with` value with commas is taken as several requirements only when
  every piece is a whole plain requirement; otherwise `'<value>' is not understood
  by the check`.
- Why: uv takes the comma form as several packages; the check read it as one word
  and would have left packages out of the checked tree.
- Cost: none seen. Not compared with uv's documentation (fix log).
- Status: orchestrator.

**U3. Tool form: the check runs in an empty folder with a fixed environment.**
- Rule: `VIRTUAL_ENV`, `CONDA_PREFIX` and `UV_SYSTEM_PYTHON` are removed for the
  check and `UV_PYTHON_DOWNLOADS=never` is set (also in the project form). uv's own
  cache is used in both forms; only the throwaway environment folder of the project
  form lies in the temp area.
- Why: with an active environment `uv pip compile` resolves for that environment's
  Python, while `uv tool install` uses the default one. A Python download during
  the check would be a large write outside the temp area.
- Cost: a tool that needs a Python version uv would have to download is "could not
  resolve" in the check.
- Status: orchestrator.

**U4. Project form: `--index` and the lockfile are read strictly.**
- Rule: `--index` is accepted as `https://host[:port]/…` or `name=https://…`
  without credentials, otherwise `'--index' with a local folder or credentials is
  not covered`. In the resolved lockfile only known section headers are accepted,
  byte for byte, else `the uv.lock written by 'uv add' could not be read`. An entry
  that comes from git, a URL, a path, a folder or a local registry, or an editable
  or virtual entry that is not a member of the project → `'<name>' in uv.lock does
  not come from a registry (<kind>); the scanner checks registry names only; not
  covered`.
- Why: the scanner looks packages up by registry name. A lockfile entry from git
  with the name of a clean registry package would be reported clean while other
  code is installed.
- Cost: a uv project with a git or path dependency cannot use `add uv add` at all.
  Not rare in monorepos with internal packages.
- Status: orchestrator.

**U5. `uv pip` and `uv tool` as first word.**
- Rule: unchanged reason (5.3), with the hint `a tool named '<word>': hiveguard add
  uv '<word>>=0'`. There is no install command, so `--allow-unchecked` does not
  apply.
- Status: orchestrator.

### 15.8 gem

**R1. Every option is read against a table before gem runs.**
- Rule: hiveguard holds a table of the long options of `gem install` (taken from
  RubyGems 3.0.3.1) and matches abbreviations the way RubyGems does. For an option
  whose value is optional, the next word is taken as its value unless it starts
  with `-` followed by something — the same choice RubyGems makes. Refused:
  `'--ignore-dependencies' would make the check install the gem; not covered`;
  `the option '<o>' lets gem take .gem files from this folder instead of the
  registry's; not covered` (`--local`, `--both`, `-l`, `-b`); `installing from a
  Gemfile (-g/--file) is not covered`; `a gem source given on the command line is
  not covered: the check knows packages by their rubygems.org names` (`--source`,
  `--clear-sources`, `-s`); `'--no-explain' would install instead of checking`;
  `the option '<o>' is not known to the check`; `an argument names '--config-file'
  after a line break; not covered`.
- Why: the earlier design passed all arguments on unread, on the ground that the
  check runs gem's own command with a no-install switch. Reviews showed arguments
  that switch that protection off: `--no-explain` after hiveguard's `--explain`
  makes the "check" a real install.
- Cost: an option RubyGems added after 3.0.3.1 is "not known to the check" until
  it is added to the table. Occasional.
- Status: orchestrator.

**R2. gem's settings files and the folder are checked.**
- Rule: the system and user `gemrc` files (or the one `--config-file` or `GEMRC`
  names; none with `--norc`) are read. `<file> names another gem source; not
  covered`; `<file> sets default arguments for gem install ('<word>') that the check
  does not cover`, hint `remove it from <file> or pass it on the command line, then
  repeat`; a file with any byte outside tab and printable ASCII, or with a
  construct the reader does not follow (lists, inline collections, anchors, quoted
  keys with escapes) → `<file> could not be read by the check; not covered`.
  `RUBYGEMS_GEMDEPS is set, which makes gem read a Gemfile; not covered`, hint
  `unset RUBYGEMS_GEMDEPS, then repeat`. `.gem` files in the current folder → `this
  folder holds .gem files (<name>), which gem would use instead of the registry's;
  not covered`, hint `run from another folder or add --remote`.
- Why: default arguments in `gemrc` reach gem without being typed, so the table of
  R1 would not see them. A `.gem` file in the folder is preferred by gem over the
  registry's — a file of a clean gem's name with other content.
- Cost: a `gemrc` with a comment in a non-English language (any non-ASCII byte,
  comments included) stops every `add gem`. A user with a private gem source in
  `gemrc` cannot use `add gem`.
- Status: orchestrator.

**R3. The explain output is read strictly.**
- Rule: the output must start with `Gems to install:`, hold no control or
  non-ASCII bytes, and every line must read as a gem name and version in the
  allowed characters; otherwise `the output of 'gem install --explain' could not be
  read`. The install is `gem install <args>` as typed, not pinned.
- Cost: none seen; gem resolves again at install (15.12). (2026-12-03) The output
  now says so: `gem resolves again at install; a release published since the check
  would not have been checked`.
- Status: orchestrator; live-confirmed with gem 3.5.22: installed equals checked
  (T9a).

**R4 (2026-12-03). Every gem of the plan must come back from the scanner.**
- Rule: the required names are all gems written to the lockfile handed to the
  scanner. The earlier text handed over an empty list.
- Why: as pip's Y9 — a count alone does not show that the named gem was looked up.
- Cost: none seen.
- Status: orchestrator.

### 15.9 cargo

**C1. The install names the checked version and, where possible, uses `--locked`.**
- Rule: every crate is installed as `crate@<checked version>` (a typed `--version`
  pair is folded into it), with `checked <crate> <typed, or latest> = <version>;
  installing exactly that`. When **every** crate of the command was published with
  a lockfile and that lockfile was checked, `--locked` is added and the output says
  `installing with --locked: exactly the dependency versions published with <crate>
  <version>, which were checked`. Otherwise the install runs without it and says,
  for one crate, `cargo resolves dependencies again at install; a release published
  since the check, or an older version cargo prefers for this crate, would not have
  been checked`; for several, the same sentence led by `<names> published no
  lockfile, so the install runs without --locked:`.
- Why: the design scanned two trees because it could not tell which one cargo
  would use. With `--locked` the install is tied to one of the two checked trees.
- Cost: the user gets the dependency versions the crate's author published, which
  can be older than a fresh resolution — a changed install compared with typing
  `cargo install` by hand. A finding in the fresh tree still stops the add although
  `--locked` would not install that tree. Question 16.5.
- (2026-12-03) The where line now says which tree the install uses. With
  `--locked`: `checked per crate: a fresh resolution and the lockfile the crate was
  published with; the install uses the published lockfile (--locked)`. Without: `…,
  and the lockfile the crate was published with where there is one; the install
  runs without --locked and resolves again, as the fresh resolution did`.
- Status: orchestrator; owner confirmation asked in 16.5. Live-confirmed with cargo
  1.100.1 (T9b): `hexyl@0.17.0 --locked` compiled 33 crates, all of them among the
  69 of the checked published lockfile. Not demonstrated: that `--locked` fails
  rather than resolves again for a crate published without a lockfile (the one
  sample installed).

**C2. Lockfiles are read line by line; anything unexpected is unreadable.**
- Rule: only the section headers `[[package]]`, `[metadata]`, `[[patch.unused]]`
  and, inside a package, the lines `name`, `version`, `source`, `checksum` and a
  `dependencies` list are accepted. Anything else → `the Cargo.lock it wrote could
  not be parsed` (fresh) or `… could not be read: it could not be parsed`
  (published). A package whose source is not exactly the crates.io index → `'<name>'
  in the resolved tree does not come from crates.io (<source, or a local path>); not
  covered`; in a published lockfile `it holds a package that does not come from
  crates.io (<name>)`.
- Why: the minimum count for the gate and the "crates.io only" rule come from this
  reading. A lenient reader could be made to skip a package.
- Cost: a lockfile source in the `sparse+` form is refused. Whether cargo ever
  writes that form into a lockfile was not observed — taken from memory.
- Status: orchestrator. The `sparse+` point (2026-12-03): the lockfiles cargo
  1.100.1 wrote and the published ones seen name the registry in the one accepted
  form; `sparse+` did not appear (T9b).

**C3. The published lockfile must belong to the archive cargo would install.**
- Rule: the archive is downloaded over https only. Its SHA-256 must equal the
  checksum the fresh resolution recorded for that crate, else `the downloaded
  archive is not the one cargo would install`. The archive must hold the crate's
  `Cargo.toml` (`the archive does not hold <n>-<v>/Cargo.toml`), no file name with
  characters outside printable ASCII in the crate's folder (`the archive holds a
  file name the check does not trust`), and its lockfile exactly once under exactly
  the expected name (`the archive holds its lockfile in a form the check does not
  trust (listed <N> times | listed as '<x>')`). The lockfile must list the crate
  itself at that version (`it does not list <n> <v>`). Each reason follows `the
  lockfile '<crate>' was published with could not be read: `. An archive with no
  lockfile under any spelling → the fresh tree alone is checked.
- Why: an archive with two entries of the same name, or one spelled `cargo.lock`,
  can make the check read one file and cargo another.
- Cost: none seen on real crates.
- Status: orchestrator.

**C4. Arguments.**
- Rule: `--example`, `--example=…`, `--examples` → `'<flag>' builds with the
  crate's development dependencies, which the check does not resolve; not
  covered`. A version must have no blanks and be either a requirement (starts with
  `<`, `>`, `=`, `^`, `~`, or contains `*`) or a full `N.N.N` with optional
  pre-release and build parts, which is taken as exactly that version. `'--version'
  with more than one crate is not covered (cargo)`. `--root` needs a value that is
  not empty and does not start with `-`. An argument with a control character is
  refused.
- Why: examples pull in a part of the tree the check never resolves. A partial
  version such as `1.2` means a range to cargo; guessing its meaning would check
  another version than cargo installs.
- Cost: `cargo install foo --version 1.2` is "could not be checked"; type `^1.2` or
  `1.2.0`.
- Status: orchestrator.

**C5. Another default registry.**
- Rule: `CARGO_REGISTRY_DEFAULT is set; the install would use another registry than
  the check; not covered`, hint `unset CARGO_REGISTRY_DEFAULT, then repeat`.
- Known gap: the same setting written in a cargo configuration file
  (`registry.default`) is not read.
- Cost of the gap: a user whose cargo configuration names another default registry
  gets a tree checked by crates.io names while cargo installs from that registry.
- **Gap closed 2026-12-03.** Rule: before any cargo call, the configuration files
  the install would read are read — `config.toml` and the older `config` in cargo's
  home folder and in every `.cargo/` folder from the current one upward. A default
  registry, or a replacement of crates.io, named there → `<file> sets another
  default registry (or replaces crates.io); the check would look at crates.io while
  the install uses the other; not covered`. Other settings pass.
- Why: confirmed live before the fix (T9b) — with a default registry in the user's
  file the check ran against crates.io and ended clean while plain cargo used the
  other registry.
- Cost: users of a company registry or mirror set as the default cannot use `add
  cargo`. Remaining gap (fix log): the same settings given through cargo's
  per-source and per-registry environment variables are not read; whether a source
  can be replaced that way has to be confirmed first.
- Status: orchestrator; live-confirmed for both file names (T9c item 9).

### 15.10 go

**O1. The install names the version the check resolved.**
- Rule: with a version or outside a project, every target is installed as
  `<target>@<resolved version>`, with `checked <target>@<typed> = <resolved>;
  installing exactly that`. If the chosen version cannot be read: `the version go
  get chose for <target> could not be read`. Inside a project without a version the
  install is unchanged — the project's `go.mod` fixes the versions.
- Why: `@latest` at install is a second lookup; a release published in between
  would be built unchecked.
- Cost: none.
- Known gap: under `--allow-unchecked` the typed words are installed; outside a
  project without a version Go refuses that command. **Closed 2026-12-03** (seen
  live inside a project whose `go.mod` does not hold the module, T9b): the
  unchecked command is then the typed target at `@latest`. A local target (`./x`)
  has no unchecked command.
- Status: orchestrator; live-confirmed with Go 1.27.4 in and outside a project: the
  modules in the built binary equal the checked ones (T9b).

**O2. A project that builds from its vendor folder is not covered.**
- Rule: `the project builds from its vendor folder; the check reads the registry,
  not that folder; not covered`.
- Why: Go then compiles the sources in `vendor/`, which can differ from the
  published modules the scanner looks up by name and version.
- Cost: `add go <tool>` without a version inside a vendoring project stops; naming
  a version (`<tool>@latest`) installs it on its own and works.
- Status: orchestrator.

**O3. A request for a newer Go than the local one is not covered.**
- Rule: the `go` and `toolchain` lines of the project's `go.mod` (inside a project)
  and of the target's own `go.mod` (otherwise) are compared with the local Go. `<who>
  asks for Go <v> (<go|toolchain> line); the local Go is <l>; the install would
  switch toolchains, which the check does not cover`, hint `update Go, then repeat`.
  Not comparable → `the Go version <who> asks for (<kind> line: <v>) could not be
  compared with the local Go (<l>)`. `go version` unreadable → `the local Go
  version could not be read (go version printed: <first line>)`.
- Why: the check runs with toolchain switching off. The install would download and
  run another Go — a program the check never looked at.
- Known gap: the user's own toolchain setting (the `GOTOOLCHAIN` variable or `go
  env -w`) is never read. With a setting that forces a specific toolchain the
  install switches although no `go.mod` line asks for it.
- Cost: users on an older Go are stopped for tools that need a newer one, with a
  clear way out.
- Status: orchestrator; live-confirmed on Go 1.23.12 for a tool that needs 1.24:
  stopped, also with the variable set to switch automatically (T9b). The gap stays
  on the fix log: the `go env -w` route could not be exercised in the live run.

**O4. The user's `GOFLAGS` may hold only known flags.**
- Rule: `-modcacherw -trimpath -v -x -mod=readonly -mod=mod` pass. Anything else →
  `your GOFLAGS setting (<value>) changes what go install builds; the check does not
  cover it`. The value is read with one `go env GOMOD GOWORK GOFLAGS` call in the
  user's environment; unreadable → `the output of go env could not be read`.
- Why: the check replaces `GOFLAGS` for its own calls. A user flag such as
  `-mod=vendor` or `-modfile=…` applies at install only.
- Cost: a user with, say, `-buildvcs=false` in `GOFLAGS` is stopped. Occasional.
- Status: orchestrator.

**O5. Arguments and outputs are read strictly.**
- Rule: flags are understood only before the first target; `-tags` and targets
  have fixed character sets; a control character in any argument is refused. Mixed
  targets → usage error `go: name a version on every package or on none of them`.
  `the output of go list could not be read`; `the go.mod written by go get could not
  be read`; `the go.mod of <m>@<v> could not be read from the check's download`;
  `this project's go.mod (<path>) could not be read`; `internal: go list built
  <m>@<v>, which the resolved go.mod does not list`.
- Cost: none seen.
- Status: orchestrator.

**O6 (2026-12-03). A failure reason carries Go's last line; a local `replace` stops.**
- Rule: when Go's error has several lines, the reason shows the last one, which
  holds the cause. Unchanged but now observed: a project whose `go.mod` replaces a
  module with a local folder is "could not be checked", because the folder is not
  in the check's copy.
- Why: a live run ended with a reason cut off before the cause (T9b).
- Cost: the local-`replace` stop is an over-stop for projects that develop two
  modules side by side (fix log).
- Status: orchestrator.

### 15.11 Composer

**M1. Plugins stop the run — the project's and the global ones.**
- Rule, project: a plugin the project allows (`allow-plugins`) that is not on the
  list below → `plugin '<name>' is allowed in this project; the check runs without
  plugins and cannot tell whether it changes what is installed`. An `allow-plugins`
  that is `true` or not a table counts as "every plugin". Known not to change what
  is installed: `composer/installers`, `phpstan/extension-installer`,
  `dealerdirect/phpcodesniffer-composer-installer`,
  `composer/package-versions-deprecated`, `ergebnis/composer-normalize`,
  `pestphp/pest-plugin`, `infection/extension-installer`, `symfony/runtime`, and two
  conditional entries: `symfony/flex` only when the project has no
  `extra.symfony.require`, `bamarni/composer-bin-plugin` only without
  `extra.bamarni-bin`. With the Flex pin the check applies the pin itself since
  2026-12-04 (16.3, built), or stops with the reason why it cannot. Since
  2026-12-04 (16.3, variant 2) an allowed plugin installed nowhere and absent
  from the resolved tree no longer stops; one arriving with the add stops after
  the resolve. Also `this project merges other composer.json
  files through the merge plugin (extra.merge-plugin); …`.
- Rule, global: `<file> may install global Composer plugins, which the check runs
  without; not covered` when the global `composer.json` requires any package or has
  an `allow-plugins` key; `<file> installs the global Composer plugin '<name>',
  which the check runs without; not covered` for an installed package of type
  `composer-plugin`.
- Why: the check runs with plugins off, the install with them on. A plugin can
  change which versions are chosen (Flex with a Symfony version pin) or add
  packages.
- Cost: **two common over-stops.** Symfony projects that pin their Symfony version
  through Flex — the standard Symfony skeleton does — cannot use `add composer`.
  Any developer with a global tool (`composer global require …`), plugin or not,
  cannot use it either. Question 16.3. Open point: Flex without the pin counts as
  harmless, yet it also unpacks `*-pack` packages after the install.
- Status: orchestrator; the over-stops — 16.3. The Flex points (2026-12-03, Composer
  2.11.3 with Flex 2.12.0, T9a): without the pin, the check counted 46 packages and
  the install left 45 — Flex removed the pack package itself and added none, so no
  unchecked package was installed. The global over-stop is confirmed: a globally
  required package that is not a plugin stops every `add composer`. The Flex pin
  over-stop is lifted (16.3, 2026-12-04).

**M2. Only Composer-type repositories; only known download hosts.**
- Rule: a repository of any type other than `composer` (entries that switch a
  repository off pass) → `this project takes packages from a '<type>' repository;
  the scanner checks registry names only; not covered`. In the resolved lockfile:
  `<n> has no downloadable archive in the lockfile (a source checkout or no dist);
  …`; `<n> is locked to a '<t>' dist; …` (only zip and tar pass); `<n> is downloaded
  from <host>, neither a Packagist download host nor a composer repository this
  project declares; not covered` — the hosts are `api.github.com`, `gitlab.com`,
  `api.bitbucket.org`, `bitbucket.org` and the hosts of the project's declared
  Composer-type repositories. Metapackages (no archive by nature) pass and are not
  counted.
- Why: the scanner looks a package up by its Packagist name. A `vcs` or `package`
  repository can serve other code under a clean name.
- Cost: projects with a `vcs` repository (a fork of a library, a private package
  on GitHub) are "could not be checked" — common in company projects. Known
  over-stops on the fix list: a host written with a trailing dot, and an entry that
  was already in the project's lockfile with a source only. A declared
  Composer-type repository is trusted for names and hosts.
- Status: orchestrator; growing the host list needs evidence.

**M3. Development versions.**
- Rule: a typed spec for a branch → `'<spec>' asks for a development branch; the
  scanner cannot match a branch to advisories; not covered`. In the resolved tree:
  `composer resolved <n> to the development version <v>; …`.
- Cost: a project that already locks one `dev-` package cannot add anything.
- Status: orchestrator.

**M4. Composer's own refusal is recognised narrowly.**
- Rule: the reason `Composer itself refuses <package>: every version that matches
  has known security advisories (<ids>)` is given only when Composer's message has
  the advisory wording and exactly one problem with one item. Any other shape is the
  ordinary "could not resolve" reason. The variable
  `COMPOSER_NO_SECURITY_BLOCKING` is neither set nor removed: the check and the
  install both inherit the user's value (as 5.7 says; the plan said "removed").
- Why: with two problems in one message the reason would name the wrong package.
- Cost: none.
- Status: orchestrator.

**M5. Reading failures and the svn hint.**
- Rule: `your global Composer configuration (<file>) could not be read: …`;
  `composer wrote a lockfile the check cannot read`; `composer wrote a lockfile
  without packages; there is no tree to check`. The svn rule and its hint are as in
  5.7.
- Status: orchestrator.

**M6 (2026-12-03). The output says what the install does that the check did not.**
- Rule: a note line `composer resolves again at install; a release published since
  the check would not have been checked`. In a project the where line ends `— your
  project was not touched; the install runs this project's scripts and allowed
  plugins, which the check ran without`.
- Why: both were true and silent (15.12). Composer 2.9 and later also refuses
  versions with known advisories itself at install — seen live (T9a) — which
  narrows the window but is Composer's protection, not hiveguard's.
- Cost: none.
- Status: orchestrator; live-confirmed with Composer 2.11.3: installed equals
  checked (T9a).

### 15.12 What "clean" does not cover, per manager

"Clean" means: the scanner knows no advisory for the packages of the tree the check
resolved. It never means the packages' code is safe. What the install can still do
differently from the checked tree:

| Manager | Installs the checked versions? | Not covered by "clean" |
|---|---|---|
| npm, pnpm, yarn, bun (amended 2026-12-03) | only a package typed without a version; typed ranges and all dependencies resolve again — two note lines say so (15.4 N10) | a release published between check and install, for a range or a dependency; install scripts of packages (the bumblebee guard's job, 6.1); the project's own scripts; any tree with a git, URL or file package is not checked at all (15.4 N7–N9); for `bun add -g`, the packages already in the global set |
| pip | yes, every package of the tree; not in hash-checking mode | packages already installed; a requirement file changed between check and install; the catalogue of the bumblebee guard (`python -m pip` goes around it) |
| uv | no | the whole tree resolves again at install |
| gem | no | the whole tree resolves again; native extensions are built at install |
| cargo | the crate yes; its dependencies only with `--locked` (crate published with a lockfile) | without a published lockfile the dependencies resolve again; build scripts run at install; (amended 2026-12-03) a default registry given through cargo's environment variables other than `CARGO_REGISTRY_DEFAULT` — the configuration files are now read (15.9 C5) |
| go | yes outside a project or with a version; inside a project the project's `go.mod` decides | the Go toolchain and standard library themselves (the output says so); the user's own toolchain setting |
| Composer | no | the tree resolves again; **the project's own scripts and the plugins it allows run at install** — the check ran with both off; a declared Composer-type repository is trusted |

For every manager: the override paths are the user's own. `--allow-unchecked`
installs the command as typed, without the fixed versions, and `--force` installs
despite findings.

## 16. Open decisions for the owner

(Rewritten 2026-12-03 after the final fix wave and the live Docker waves.)

**Where this stands.** All eight managers are built, Yarn (1, 3, 4) and bun
included. Three live waves against the real managers found no run that called an
unchecked tree "clean" once the final fixes were in, no code of a checked package
run during a check, and no real install that differed from the checked tree. Every
open point below errs toward stopping, or is a window the output now names.

**What remains for you.** Thirteen points. Two are about your machine and take
minutes (16.7, 16.14). Four are confirmations of what is built (16.4, 16.5, 16.9,
16.10). Four are over-stops that decide whether the tool is usable on common
setups (16.2, 16.3, 16.12, and the git limit listed in 16.9). Three are about the
window between check and install (16.1, 16.8, 16.11). One is about the evidence
itself: every live run was Linux arm64 in Docker, none on macOS, where the tool
will be used (16.13).

**Recommendation in one line.** Before a release: run the reduced live suite in a
macOS VM (16.13, which also answers 16.12), fix 16.2 and the global half of 16.3,
and take the uv pin for `uv add` (16.1). Confirm 16.4, 16.5, 16.9 and 16.10 as
built. Schedule 16.6 and 16.11 as tasks of their own; leave 16.8 for a later
stage.

| # | Fact | Covered now | What remains | Proposal | Effort |
|---|---|---|---|---|---|
| 16.1 | uv installs are not fixed to the checked versions; live run: uv accepts them as constraints | a note line | a release published between check and install | build it for `uv add`; probe the tool form's upgrade behaviour first | `uv add`: half a day plus core review; probe: 1–2 h |
| 16.2 | below Python 3.11, `add pip` stops in any folder with importable files (confirmed on 3.9) | fail-closed stop with a hint | unusable inside projects on the macOS system Python | run check and install from an empty folder | half a day plus core review |
| 16.3 | Composer stops for Flex version pins and for any global package (global over-stop confirmed live) | fail-closed stops | Symfony projects and developers with global tools cannot use `add composer` | narrow the global stop; teach the check the Flex pin as its own task | global: 1–2 h; Flex: one task |
| 16.4 | the uv tool-form stop inside projects was lifted on live evidence | twelve live cases, uv 0.13.12, Linux | one uv version only | confirm; keep the twelve cases as a repeatable probe | none now |
| 16.5 | cargo installs with `--locked` when the published lockfile was checked | install equals a checked tree (33 of 69 crates, live) | users get the author's versions, not the newest | confirm as built | none |
| 16.6 | the bumblebee guard does not see `python -m pip` | a note line on every path | the guard's catalogue is not consulted for pip | compare pip's report with the catalogue inside hiveguard | one task plus review |
| 16.7 | three Go module cache entries left in your home by an early test run | nothing | they stay until you say | remove | minutes, by you |
| 16.8 | node managers fix only packages typed without a version | two note lines now say what resolves again | ranges and all dependencies resolve again | keep; installing from the checked lockfile is a stage of its own | a stage |
| 16.9 | rules decided during the build without you | built and reviewed | your yes or no | confirm the list | reading time |
| 16.10 | the pinned install makes Yarn and pnpm save an exact version to `package.json` | Yarn's line says so; pnpm's does not | the file differs from what a plain add writes | keep; add the words for pnpm | under 1 h |
| 16.11 | nothing compares the installed tree with the checked one after the install | done by hand in the live waves: equal every time | a difference would go unnoticed | compare after the install and warn | 1–2 days plus core review |
| 16.12 | pnpm 9 and 10 in a workspace are "could not be checked"; with the built switch on they checked cleanly on Linux | fail-closed stop | your condition was a macOS listing; not run | open on Linux; macOS after the VM run of 16.13 | under 1 h plus the VM run |
| 16.13 | all live evidence is Linux arm64; none on macOS | unit tests run on macOS with stand-in managers | real managers on macOS never exercised | reduced live suite in a macOS VM before release | half a day to a day; needs a VM |
| 16.14 | this machine gets HTTP 403 from the advisory service over IPv4; IPv6 works | the tool works here through IPv6 | if IPv6 drops, every run is "could not be checked" | you check VPN and provider; a hint line for 403 | minutes, by you; hint: under 1 h |

### 16.1 uv: install the checked versions, or keep the note?

- The fact: `add uv <tool>` and `add uv add <package>` check one resolution and
  then let uv resolve again. The output says `uv resolves again at install; a
  release published since the check would not have been checked`. New, from the
  live run (uv 0.13.12): uv accepts a constraints file in both forms. For `uv add`
  the checked versions then land in `uv.lock` and `pyproject.toml` stays as the
  user typed it. For the tool form uv records the constraints in the tool's own
  record; what that does to a later `uv tool upgrade` was not looked at.
- What it costs today: a release published in the seconds between the check and
  the install is installed unchecked after a "clean" line. pip, cargo and go no
  longer have this window; uv does.
- The options: (a) keep the note; (b) hand uv the checked tree as constraints for
  `uv add` only; (c) for both forms; (d) write the version into the user's request
  (`requests` becomes `requests==2.32.3` in `pyproject.toml`).
- Recommendation: (b) now, and (c) after a short probe of the upgrade behaviour —
  if the recorded constraints hold a tool at the checked versions for ever, the
  tool form keeps the note instead. Not (d). It affects every uv user: with (b)
  the installed tree is the checked one. If wrong: a constraint uv cannot satisfy
  at install makes the install fail after a "clean" line — visible, and nothing
  unchecked is installed.
- **Decided by the owner, 2026-12-03: (b), plus the probe of the upgrade
  behaviour for the tool form** — constraints go to the tool form only if a later
  upgrade is not held at the checked versions; otherwise the tool form keeps the
  note. Not built yet.

### 16.2 pip below Python 3.11: the stop in project folders

- The fact: Python before 3.11 loads code from the current folder ahead of pip's
  own. The check therefore stops when the folder holds any top-level `.py` file or
  package folder. Confirmed live: on Python 3.9 a folder with one `app.py` stops
  every `add pip`; on 3.12 a planted `json.py` was not run and nothing stops.
- What it costs today: the macOS system Python is below 3.11. A user on it gets
  "could not be checked" for every `add pip` typed inside a Python project — the
  place where it is typed most. The hint (another folder, or a newer Python) works
  but will be felt as the tool being broken.
- The options: (a) keep the stop; (b) run the check and the install from an empty
  folder, with every relative path in the arguments made absolute — the folder's
  files then cannot be loaded, and no stop is needed; (c) drop the stop and accept
  that a cloned project can run code inside the check.
- Recommendation: (b), before a release. It was not done in the final wave. It
  touches the argument reader, which is critical core, so it needs the core
  review. Not (c): it brings back the defect this build exists to close.
- **Decided by the owner, 2026-12-03: (b), before the merge.** Critical core:
  the argument reader gets the core review after the change.

### 16.3 Composer: Symfony Flex projects and global tools

- The fact: the check runs with plugins off. It stops when the project pins its
  Symfony version through Flex, and when the user's global Composer setup requires
  any package at all — plugin or not. Live (Composer 2.11.3, Flex 2.12.0): a
  globally required package that is not a plugin stops the check, as feared. Flex
  without the pin unpacked a pack package and added nothing the check had not
  seen, so letting that case through was right.
- What it costs today: the standard Symfony project layout has that pin, so
  Symfony projects cannot use `add composer`. Developers with any global Composer
  tool cannot use it in any project.
- The options, global tools: (a) keep; (b) stop only when an installed global
  package really is a plugin — the tool already reads that list. Flex: (a) keep the
  stop; (b) teach the check the pin (apply the same version limit itself); (c) let
  the check run with Flex enabled — which runs plugin code during the check.
- Recommendation: global tools (b) in the next fix round — small, and no loss of
  safety, because a package that is not a plugin does not run in Composer. Flex
  (b) as a task of its own, with a live comparison of both trees; until then the
  stop stays. Never (c).
- **Decided by the owner, 2026-12-03: as recommended.** Global tools (b) in the
  fix round before the merge; Flex (b) as a later task of its own, the stop stays
  until then.
- **Probed and built, 2026-12-04 (Flex (b)).** Probe in Docker (Composer 2.11.3,
  Flex 2.12.0, 8.1.* and 7.4.* skeletons; a component, a third-party bundle with
  wide Symfony ranges, a pack): a plugin-less resolve with one root `conflict`
  per package Flex restricts (`<X.Y || >=X.Y+1`; the PSR-7 bridge keeps below
  6.4) and `COMPOSER_PREFER_DEV_OVER_PRERELEASE=1` locked the same names and
  versions as a Flex-enabled `composer require` in every case; without the
  conflict, up to eight Symfony packages came out a major line higher. The list
  is read as data from Flex's two default index files. Applied only with a pin
  `X.Y.*`, Flex allowed and locked at 2.12.x; every other form, a differing
  `SYMFONY_REQUIRE`, another endpoint, non-stable `minimum-stability`,
  `symfony/symfony`, `--prefer-lowest`, an own conflict on a restricted package,
  a locked version outside the pin, or an index that cannot be fetched or read
  stops with a reason. A root constraint outside the pin (Flex lets it through
  with a warning) fails the resolve and stops.
- **Decided by the owner and built, 2026-12-04 (allowed plugin installed
  nowhere, variant 2).** The skeleton also pre-allows `php-http/discovery`
  without installing it. Probe (Composer 2.11.3, discovery 1.21.0): the plugin
  acts only when installed; it hooks `post-update-cmd` and, after a `require`,
  writes missing HTTP client / PSR-17 factory packages into composer.json and
  runs a second install (5 extra packages for `openai-php/client`). Rule now:
  an allowed plugin outside the inert list (name compared case-insensitively)
  - found in the project's `composer.lock` (`packages`, `packages-dev`) or in
    `vendor/composer/installed.json` (Composer loads plugins from there) → stops
    before Composer, as before (`plugin '<name>' is allowed in this project; …`);
  - found nowhere, but present in the resolved lockfile → stops after the
    resolve: `plugin '<name>' arrives with this install (one of the <n> packages
    of the checked tree) and this project allows it in allow-plugins; it runs at
    install and may add packages the check cannot see; not covered`, with a hint
    (set it to false; for discovery: or require the HTTP client and PSR-17
    factory packages explicitly). Nothing is installed; `--allow-unchecked`
    applies as for any other stop;
  - found nowhere and absent from the resolved lockfile → the check goes on, with
    the dim note `plugin '<name>' is allowed by the project but not installed and
    not part of this install; it cannot act` (several: one line, `plugins … are
    …; they cannot act`).
  Fail closed: without a `composer.lock`, with `config.vendor-dir` or
  `COMPOSER_VENDOR_DIR` (the installed list may lie elsewhere), or when the
  project's own `type` is `composer-plugin` / `composer-installer`, every such
  plugin stops before Composer as before. Wildcards (`"*": true`, `vendor/*`,
  `allow-plugins: true` or not a table) count as allowing every plugin (a
  pattern is not narrowed to its vendor): any package of type `composer-plugin`
  or `composer-installer` outside the inert list (`bamarni/composer-bin-plugin`
  excluded with `extra.bamarni-bin`) in the lock or the installed list stops
  before, in the resolved tree stops after; otherwise the note `Composer plugins
  are allowed in this project by '<pattern>', but none outside the known
  harmless ones is installed or part of this install; none can act`. Live
  (Docker, 8.1.* skeleton): `add composer monolog/monolog` passed the gate with
  the note, came out clean and installed (installed tree equal to the checked
  one, 33 packages); `add composer openai-php/client` stopped with the new
  reason, nothing installed.
- Trusted plugins (built 2026-12-05, owner's variant 2, second half). The user
  lists them in their OWN hiveguard settings (`HIVEGUARD_CONFIG`, default
  `~/.hiveguard/config`; a file of the project never counts):
  `composer_trusted_plugins=<vendor/name> …`, space-separated, compared in lower
  case; read as data before anything is loaded (never sourced), the last line
  with the key wins, read only for `add composer`, then read-only. An entry with
  `*`, or one that is not a package name, is ignored with a yellow note naming it
  (control characters shown as `?`); a settings path that is not a readable
  regular file trusts nothing, with a note; an empty or missing key changes
  nothing. A trusted plugin installed (lock or installed list) or arriving does
  not stop: the check goes on, still with `--no-plugins`, and prints a yellow
  `⚠ plugin '<name>' is allowed by this project and trusted in your hiveguard
  settings (<path>); it runs at install and may add packages the check did not
  see; the installed tree is compared with the checked one afterwards`, plus the
  php-http/discovery hint for that plugin; `--check-only` prints the same. Under
  a wildcard a plugin-type package passes only when its exact name is trusted.
  After the install `_hg_compare` lists and scans what was added (exit 0 clean,
  1 findings, 3 scan failed). When the comparison cannot run, the existing rule
  holds (exit 0) and a yellow `⚠ what the trusted plugin '<name>' may have added
  at install was not compared with the checked tree and not checked` follows, so
  the run does not read as clean. The fail-closed stops stay for trusted plugins
  (no lock, vendor-dir / `COMPOSER_VENDOR_DIR`, a plugin root, merge-plugin),
  with the hint `trusting a plugin in your hiveguard settings does not lift this
  stop: …` when a trust list is set. An untrusted plugin's stop gets the hint
  `to trust it, put this line in your hiveguard settings (<path>):
  composer_trusted_plugins=<current list> <name>`. Live (Docker `composer:2`
  2.11.3, 8.1.* skeleton, `php-http/discovery` trusted): `add composer
  openai-php/client` warned, came out clean (5 packages), installed; the
  comparison listed the 4 packages discovery added (`nyholm/psr7`,
  `psr/http-factory`, `symfony/http-client`, `symfony/http-client-contracts`),
  scanned them clean, exit 0.

### 16.4 uv tool form: the stop inside projects — lifted, to confirm

- The fact: `add uv <tool>` used to stop when the current folder, or one above it,
  had a uv settings file, a `pyproject.toml` with uv settings or a Python version
  file. The live run showed `uv tool install` reads none of them (twelve cases,
  15.7 U2), and the stop was lifted in the final wave. The same files in the
  check's own temp path, the user's and the system's settings, the environment
  and everything for `uv add` still stop.
- What it costs today: nothing for the user. The evidence is one uv version
  (0.13.12) on Linux.
- The options: (a) confirm the lift; (b) confirm, and keep the twelve cases as a
  probe that is repeated when uv's behaviour may have changed; (c) put the stop
  back.
- Recommendation: (b). If a later uv starts reading one of those files for the
  tool form, the check and the install could use different Python versions or
  indexes and "clean" would describe another tree; the probe is what would notice.

### 16.5 cargo: `--locked` added by hiveguard

- The fact: when a crate was published with a lockfile and that lockfile was
  checked, hiveguard adds `--locked` to the install, and says so, in the install
  line and in the where line. Live (cargo 1.100.1): `hexyl` compiled 33 crates,
  every one of them in the checked published lockfile of 69.
- What it costs today: the user gets the dependency versions the author published.
  They can be older than what plain `cargo install` would pick, including versions
  with fixes missing — but those versions were scanned, and a finding stops the
  add. A finding in the fresh tree also stops the add although that tree is then
  not the one installed.
- The options: (a) keep; (b) never add it and print the "resolves again" note for
  every crate; (c) keep, and with `--locked` count only the published tree.
- Recommendation: (a). It is the only way the cargo install equals a checked tree.
  (c) is a reasonable later refinement; it removes an over-stop, not a risk.
- **Decided by the owner, 2026-12-03: (a), keep.** (c) stays on the fix log as a
  later refinement.

### 16.6 The bumblebee guard and `python -m pip` (now: hiveguard's list of compromised packages)

- The fact: the guard wraps the command `pip`. hiveguard installs with `<python>
  -m pip`, so that the Python that was checked is the one that installs. The guard
  never sees that command. A note says so on every path now; on a path that
  installs without a scanned tree it says the install is checked by nothing.
- What it costs today: for pip installs through `hiveguard add`, the guard's
  catalogue of known-compromised packages is not consulted. The advisory scan still
  runs. Section 10 also records that the guard's install-time coverage was observed
  for npm, pnpm and bun only — whether its catalogue holds Python packages at all
  has to be looked at first.
- The options: (a) keep the note; (b) install through the bare `pip` so the guard
  wraps it — and lose the guarantee that the checked Python installs; (c) inside
  hiveguard, compare the name and version pairs of pip's report with the guard's
  catalogue before the install.
- Recommendation: (c), as its own task, starting with a look at what the catalogue
  holds for Python.
- **Decided by the owner, 2026-12-03: (c), as its own task after the merge.**
  First step: look at whether the guard's catalogue holds Python packages; if it
  does not, nothing is built and the note stays.
- **Built, 2026-12-04.** The catalogue held 11 Python entries (`pypi`; also 123
  rubygems, 4 packagist, 2 go, 719 npm), so (c) was built. After pip's report is
  read, every checked `name==version` is compared with the guard's catalogue: the
  folder `BB_CATALOG` names (empty or unset: `~/bumblebee-src/threat_intel`, as in
  the guard), every `*.json`, the entries of ecosystem `pypi`; names in PyPI's
  normal form on both sides, versions as written. A hit is a malicious finding:
  `✖ <name>@<version> is in the bumblebee guard's catalogue of compromised packages
  (<file>)`, nothing installed, exit 1, `--force` overrides it as for `MAL-`; if
  the scan could not run as well, `--force` alone does not apply and
  `--allow-unchecked` is needed too. A clean comparison replaces the note with
  `… hiveguard compared the checked versions with its catalogue instead (N entries
  for Python in <folder>)`. A missing or unreadable folder, a folder without
  `*.json`, or a file that is not valid JSON (or not in the catalogue's form)
  never stops the run and is never called consulted: the note says why; a hit in
  the files that could be read still counts. The unchecked install after a
  refused argument compares nothing and keeps its note.
- **Extended to every manager the catalogue covers, 2026-12-04 (owner).** Why:
  OSV, which the scan reads, knows 0 of 700 Packagist, 0 of 155 RubyGems and 0
  of 2 Go catalogue entries, and 63% of the npm ones. One shared reader
  (`bin/add-catalogue.sh`, loaded with the gate and made read-only like it)
  serves pip and the others; pip's lines are unchanged. For gem (`rubygems`),
  Composer (`packagist`), Go (`go`), uv (`pypi`) and npm, pnpm, Yarn, bun
  (`npm`), safe-add compares the files the gate is about to scan (the checked
  lockfile, requirements list, `Gemfile.lock` or `go.mod`; never a fresh
  resolution) and adds a note: `note: hiveguard compared the checked versions
  with the bumblebee guard's catalogue of compromised packages (N entries for
  <npm|Python|RubyGems|Packagist|Go> in <folder>)` or `note: the bumblebee
  guard's catalogue of compromised packages was not consulted (<why>)`. A hit
  has the same meaning, line and flags as for pip. Matching per ecosystem:
  `pypi` PEP 503 names, versions as written; `npm` names exactly, versions as
  written; `rubygems` names in lower case (rubygems.org refuses names that
  differ only in case; the guard folds them too), versions as written;
  `packagist` names in lower case, one leading `v` of a version dropped on both
  sides (the catalogue holds both `v3.4.5` and `3.12.1` for one package); `go`
  module paths exactly, one leading `v` dropped on both sides. A catalogue
  version `*` matches every version of the name, pip included (before, pip
  compared it as the literal version `*`). cargo is not compared: schema 0.2.0
  has no crates ecosystem (the catalogue keeps its crates outside `.entries`).
  After the install (16.11 b: npm, pnpm, Yarn, bun, Composer, `uv add`), the
  packages only the install brought are compared before their scan verdict: a
  hit prints its line and `✖ findings in the packages added at install: in the
  bumblebee guard's catalogue of compromised packages: N — they are installed;
  remove them` (with a MAL finding as well: `MALICIOUS packages (MAL): X; in
  the bumblebee guard's catalogue: N — …`); exit 1, `--force` accepts it. If
  the second scan cannot run, a hit still ends the run with 1 (with `--force`:
  the scan's 3).
- **hiveguard's own list, bumblebee dropped, 2026-12-05 (owner).** The two
  bullets above stay as history; their folder and wording changed:
  - **The list.** One folder, `~/.hiveguard/compromised/` (`HIVEGUARD_COMPROMISED`
    moves it; empty reads as unset). Own files: every `*.json` at its top level,
    `{entries: [{ecosystem, package, versions[]}]}` (`"*"` = every version; the
    old catalogue files read the same). `downloaded/` holds the Datadog
    Malicious Software Packages Dataset (Apache-2.0) for npm and pypi, written
    only by hiveguard: `datadog-<eco>.json` in the same form (a `null` version
    list in the manifest becomes `["*"]`), a `.state` file (fetched, content
    changed, entries, sha, last error) and `NOTICE-datadog.txt`. `BB_CATALOG`
    is no longer read; when it is set, one note says so.
  - **Wording.** `✖ <name>@<version> is on hiveguard's list of compromised
    packages (<own file> | the Datadog dataset)`; `note: hiveguard compared the
    checked versions with its list of compromised packages (N entries for <eco>
    in <folder>: K own files, the Datadog dataset downloaded <age> | not
    downloaded)`; `note: hiveguard's list of compromised packages was not
    consulted (<why>)`, an empty or missing folder included (never a stop). pip:
    `note: hiveguard's shell guard does not cover 'python -m pip'; …`. The
    outcome lines say `on hiveguard's list of compromised packages: N`.
    Matching rules unchanged.
  - **Downloads.** Only the daily scan and `hiveguard scan` (at most every 6
    hours) and `hiveguard list update` (at once) download; `hiveguard add` and
    the shell guard never do. add adds a note when the npm or pypi copy is
    missing or older than 7 days; `hiveguard list status` shows the download
    time and the time the content last changed, so an old copy is told from an
    unchanged upstream. Rules: HTTPS only (`--proto =https`), the fixed host
    `raw.githubusercontent.com` and fixed paths, no redirects, 32 MiB, 15 s
    connect and 120 s total, generic User-Agent, a temp file, `jq` shape check,
    conversion, atomic rename; a result under half the previous entries is
    refused; a failure keeps the previous copy, is reported, never fatal.
    Opt-out: `compromised_download=0` in `~/.hiveguard/config` (or
    `HIVEGUARD_COMPROMISED_DOWNLOAD=0`).
  - **The shell guard** (`bin/hiveguard-guard.sh`; `bumblebee-guard.sh` is now a
    loader of it, so an existing `~/.zshrc` line keeps working) needs no binary:
    it calls `bin/compromised-list`. A listed exact version or a name with every
    version listed: banner, nothing downloaded, return 2. Some versions listed
    and none asked: a warning naming them and `hiveguard add <mgr> <name>`.
    npm, pnpm, yarn, bun: install with `--ignore-scripts`, then the lockfile is
    checked; clean → `<mgr> rebuild`; a hit → scripts not run, roll-back
    advice, return 2; a lockfile check that cannot run → scripts not run, a
    hint to rebuild. pip:
    names, then `--dry-run --report` (pip ≥ 23). go: names before, `go.mod`
    after. A check that cannot run: `⚠ hiveguard: not checked: <reason>`
    (yellow), the command as typed. Inside `hiveguard add` after a check
    (`HIVEGUARD_GUARD_CONTEXT=add`) the guard steps aside with one line; an
    unchecked install gets the guard's own checks.
  - **doctor** reads the list folder, own files' form, the download age and
    last error, the opt-out, `jq`, and a canary (a built-in fixture list that
    must give exactly one hit). install.sh links `hiveguard-guard.sh`, keeps an
    existing old link, never edits `~/.zshrc`.
  - **Amended 2026-12-05 (review of the list):**
    - No entries for the ecosystem = not checked (exit 2, "hiveguard's list has
      no entries for <eco>"; add: "not consulted"), never "compared" with zero.
      The guard says a given "not checked" reason in yellow once per shell, then
      one dim line (`HG_GUARD_SEEN`, kept across a helpers-only reload; lost
      only with the shell's variables, which makes it yellow again).
    - check-command reads flags before the subcommand and npm's aliases; exit 4
      = not an install (run as typed); an unknown flag before an install word =
      not checked. npm `v1.2.3` and `=1.2.3` are 1.2.3. pip: no green line from
      the command line (versions compared as written); the plan gives the
      verdict. go: only `get`, `install`, `mod tidy|download`.
    - check-project walks up from the current folder to the lockfile (pnpm: also
      stops at `pnpm-workspace.yaml`), never above a `.git` folder, `$HOME` or
      `/`, and names the file it read.
    - After the install: `npm|pnpm rebuild` (`-g` for a global install); yarn
      2+ installs with `YARN_ENABLE_SCRIPTS=false` and runs `yarn rebuild`; yarn
      1 uses `--ignore-scripts` and says its scripts did not run (`yarn install
      --force`); an unreadable yarn version = not checked.
    - `HIVEGUARD_GUARD_CONTEXT=add` is honoured only in a non-interactive shell.
    - `hiveguard list verify` (and doctor) runs the real reader on each real
      file; a downloaded dataset must have entries. The canary stays.
    - The reader skips `downloaded/datadog-<other>.json`; the lookup reuses the
      check's jq output. `update` takes a `mkdir` lock (stale after 10 min).
    - pip's `--dry-run --report` builds source distributions before the plan is
      checked: the guard is not "before any code runs" for pip; `hiveguard add
      pip` is.
  - **Amended 2026-12-05 (re-review of the list):**
    - `HIVEGUARD_GUARD_CONTEXT=add` also needs hiveguard's own safe-add (the
      one next to the guard, by resolved path) as this shell or one of up to
      four processes above it (`/proc`, else `ps -o ppid=,command=`); otherwise
      it is ignored with one dim line and the guard checks.
    - check-project stops at the nearest `package.json` (go: `go.mod`) and goes
      above it only to a workspace root (`workspaces`, `pnpm-workspace.yaml`);
      otherwise "not checked", naming where it stopped.
    - Own files: control characters become `?` (as in the conversion); the
      reader's empty-tree line has no tab and is skipped, so no entry can match
      it. `downloaded/`: only `datadog-<eco>.json` is read; verify and doctor
      name any other file ("not read: unknown dataset name").
    - `update` releases its lock and temp folder on INT, TERM and HUP; a stale
      lock is taken over by one atomic `mv`.
    - Command shapes: leading flags for pip and go, bundled short flags,
      `yarn global add`; `--ignore-scripts` before `--`; no go.mod check after
      `go install`; a version or help flag passes only when it is alone.

### 16.7 Three entries in your Go module cache

- The fact: an early test run downloaded three modules into `~/go/pkg/mod`:
  `rsc.io/quote@v1.5.2`, `rsc.io/sampler@v1.3.0`,
  `golang.org/x/text@v0.0.0-20170915032832-14c0d48ead0c`. The tests now keep Go's
  cache in a temp folder, and every live run was in Docker. The three entries are
  still there: no session removes anything from your home folder without your
  word.
- What it costs today: nothing functional. They are ordinary, checksum-verified
  module copies; Go would download them again if a project needed them. They are a
  trace of a test in your home folder, which the build's own rule forbids.
- The options: keep, or remove those three (their folders and download records
  are read-only and need their permissions changed first; not `go clean -modcache`,
  which empties the whole cache).
- Recommendation: remove them, so the home folder is as it was — by you, or by a
  session once you say so.
- **Decided by the owner, 2026-12-03: remove.** Done the same day: the three
  unpacked folders, their download records created by that run (`.info`, `.lock`,
  `.zip`, `.ziphash`; the whole `rsc.io/quote` record, which did not exist
  before) and their three checksum lookups. Files that were there before the run
  (`rsc.io/sampler` `list` and `v1.3.0.mod`, the old `x/text` `.mod`) and the
  shared checksum-database tiles were left alone.

### 16.8 npm, pnpm, yarn, bun: ranges and dependencies still resolve again

- The fact: only a package typed without a version is fixed to the checked
  version. `left-pad@^1` is installed as typed, and the dependencies of every
  package are resolved again by the manager at install. Since the final wave two
  note lines say so (15.4 N10).
- What it costs today: the same window as 16.1, for most of the tree — named in
  the output, not closed.
- The options: (a) keep the notes; (b) install from the checked lockfile — copy it
  into the project and let the manager install from it; this is what section 10
  called "a different product".
- Recommendation: (a) for this release. (b) is the real fix and deserves its own
  stage, because it means hiveguard writes a file into the user's project. 16.11
  is the cheaper step in between.
- **Decided by the owner, 2026-12-03: (a) for this release.** Installing from the
  checked lockfile (b) is a separate future stage with its own discussion.

### 16.9 Confirmation of the rules decided during the build

Every amendment of section 15 marked *orchestrator* was decided without you. Most
only add stops for unusual setups. These change what an ordinary user sees and
need a yes or no rather than a discussion:

- the install naming checked versions for pip, go, cargo and the four node
  managers (15.4 N1, 15.5 YB9, 15.6 Y1, 15.9 C1, 15.10 O1);
- **a node project with any package from git, a URL or a local file cannot use
  `add` at all** (15.4 N7–N9). The reason is hard evidence — managers run such a
  package's scripts while resolving — but it shuts out company projects with
  internal packages on GitHub. No narrower rule is known that keeps the check from
  running that code;
- "nothing to check" installs nothing, so `add pip <name> -U` on a satisfied
  package does not upgrade (15.1 F9);
- Yarn projects with plugins or `packageExtensions` are not covered (15.5 YB4);
- a cargo default registry other than crates.io is not covered (15.9 C5);
- gem options read against a table (15.8 R1);
- Composer projects with a `vcs` repository not covered (15.11 M2).

### 16.10 Yarn and pnpm: the pinned install saves an exact version

- The fact: to install exactly the checked version, hiveguard types `name@1.3.0`
  for a package typed without a version. Yarn and pnpm save what was typed, so
  `package.json` gets `"1.3.0"` where a plain add would have saved `"^1.3.0"`.
  npm and bun save a caret range either way. Yarn's output line says so; pnpm's
  does not.
- What it costs today: the next plain install in that project will not pick up
  patch releases of that package until someone edits the line. Felt by every Yarn
  and pnpm user of `add`.
- The options: (a) keep, and add the words to pnpm's line; (b) type the caret
  range instead — the file is as usual, but the manager resolves the range again
  and a release published in between is installed unchecked; (c) install exactly
  and rewrite the line in `package.json` afterwards — hiveguard edits the user's
  file.
- Recommendation: (a). An exact version in the file is visible and one edit away
  from a range; (b) reopens the window the pin exists to close.
- **Decided by the owner, 2026-12-03: (a).** The exact version stays; pnpm's
  output line gets the same words as Yarn's (small code item, not built yet).

### 16.11 A comparison after the install

- The fact: after the install nothing compares what was installed with what was
  checked. In the live waves this was done by hand for every real install — npm,
  pnpm, yarn, bun, pip, uv, gem, cargo, go, Composer — and the two were equal each
  time (for npm and pnpm by count and versions, not name by name).
- What it threatens: for the managers that resolve again (uv, gem, Composer, the
  dependencies of the node managers, cargo without `--locked`), a different tree
  at install is named as possible in the output but would not be noticed when it
  happens.
- The options: (a) nothing; (b) after the install, read what the manager wrote
  (its lockfile or its list of installed packages), compare with the checked tree,
  and for anything not checked print a warning and scan it — it cannot undo the
  install, and install scripts have already run; it turns a silent difference into
  a reported one; (c) the full fix of 16.8.
- Recommendation: (b), as a task of its own after this release, first for the
  managers that leave a lockfile in the project (the node managers, `uv add`,
  Composer). It is not built and no part of the design relies on it.
- **Decided by the owner, 2026-12-03: (b), as its own task after the merge,**
  starting with the managers that leave a lockfile in the project.
- **Built, 2026-12-04 (branch `feat/add-compare-after-install`):** for npm, pnpm,
  Yarn 1 and Berry, bun, `uv add` and Composer in a project, after an install
  that followed a passed check, the lockfile the manager wrote is read with the
  checked side's reader and normalisation and compared by name and version. One
  line each: equal (with the count); extra packages named (first 10), "the install
  has ALREADY happened", and an OSV scan of exactly those (findings follow the
  usual rule, `--force` included; a scan that cannot run is `NOT CHECKED after
  install`, exit 3, with the install in place); missing ones as one dim line;
  anything unreadable as "could not compare … : <reason>". Workspace, local, git,
  archive-URL and patched entries cannot be scanned; they are compared by a
  source identity per lockfile (npm key + resolved + version, pnpm key, yarn 1
  first spec + resolved, Berry resolution, bun first array word, uv name + source
  kind + value, Composer name + version + dist/source type + reference;
  control characters shown as `?`, capped at 200 characters, never executed).
  "Equal" needs both sets to match (a dim line counts the matching entries). An
  entry only on the installed side — new, or at another commit or address — is
  listed with "cannot be scanned … the install has ALREADY happened" and ends
  the run with `NOT CHECKED after install: <n> installed entries do not come
  from a registry and were not in the checked tree`, exit 3; `--force` does not
  apply, `--allow-unchecked` gives 0 (the hg_decide rule for "unchecked").
  Registry packages are matched by name and version only: archive URLs and
  integrity hashes are not compared. Not covered: pnpm
  lockfile v5, bun's binary `bun.lockb`, global and tool-form installs, and the
  managers without a project lockfile (pip, gem, cargo, go).

### 16.12 pnpm inside a workspace

- The fact: in a workspace, pnpm 9 and 10 install into the check's copy although
  told to write the lockfile only; pnpm 8 and 12 do not. As shipped that is a
  stop, so workspace users on pnpm 9 and 10 — both widely used — get
  "could not be checked". The path that accepts it (a note line, then the check)
  is built and switched off. With it switched on, the live run on Linux checked
  the tree and left nothing outside the run's folder; scripts stay off.
- Your condition for opening it (decision D9) was a listing on a macOS host
  showing nothing written outside the temp folder. That was not run.
- The options: (a) accept the Linux evidence and open it everywhere; (b) open it
  on Linux now and on macOS after a run in a macOS VM (16.13); (c) keep it closed
  everywhere until that run.
- Recommendation: (b). The Linux evidence is real and the condition was about
  macOS. If opened wrongly, pnpm writes files outside the temp folder during a
  check — a broken promise of the tool, not an unchecked install.
- **Decided by the owner, 2026-12-03: open it once the macOS run (16.13) shows
  nothing left outside the run's folder.** Condition D9 stands unchanged; a
  non-empty listing goes back to the owner with the paths. Until the run, the
  switch stays off.
- **Opened 2026-12-03, after the macOS listing.** On macOS 15.6.1 with pnpm 11.23.0
  (which installs into the copy) the listing of every file newer than a marker under
  `/Users`, `/private`, `/tmp`, `/Library`, `/opt`, `/usr/local`, `/Applications` and
  `/var` came back empty apart from directory timestamps of the temp folders; nothing
  in `~/Library/pnpm` or `~/Library/Caches/pnpm`. The switch now ships on: a pnpm
  workspace is checked, with the note line. pnpm 12.25.1 only writes the lockfile and
  never reaches that path. Every other manager that installs into the copy still stops.

### 16.13 All live evidence is Linux arm64

- The fact: the three live waves ran in Docker on Linux arm64. No real manager was
  run through hiveguard on macOS; the rule that tests never touch your home folder
  kept them off this machine. The unit tests do run on macOS, with stand-ins for
  the managers.
- What it threatens: macOS differs where this tool is sensitive — where temp
  folders and manager caches live, the system Python 3.9 (16.2), a file system
  that ignores case, the BSD versions of the shell tools. A stop that is right on
  Linux can be an over-stop on macOS, and a "nothing written outside" result does
  not carry over.
- The options: (a) release with this stated as a limit; (b) run a reduced suite in
  a macOS VM before a release — one clean add and one stop per manager, the pnpm
  workspace listing, pip on the system Python; (c) run it on this machine, against
  the home-folder rule.
- Recommendation: (b). It needs a macOS VM, which is yours to provide or approve.
  Not (c).
- **Decided by the owner, 2026-12-03: (b), a macOS virtual machine, before the
  merge.** The branch is open as a draft pull request (#1) and stays a draft
  until the run is back; the owner merges. Which VM program carries the run is
  being settled (the owner asked for their Parallels machine; see the fix log).

### 16.14 This machine and the advisory service

- The fact: from this machine the advisory service (`api.osv.dev`) answers HTTP
  403 over IPv4 and 200 over IPv6. The second service the scanner used to ask for
  pip trees (`api.deps.dev`) has IPv4 only and answers 403. The cause is unknown —
  the provider or a VPN, not hiveguard.
- What it costs today: nothing, as long as IPv6 is up — the scanner no longer asks
  the second service (15.2 G5), and reaches the first over IPv6. Without IPv6
  every run on this machine ends "could not be checked" with a service error,
  which is fail-closed and puzzling.
- The options: (a) nothing; (b) you look at the VPN and the provider; (c) a hint
  line when the service answers 403 ("the service refuses this network address").
- Recommendation: (b), and (c) as a small item on the fix log.
