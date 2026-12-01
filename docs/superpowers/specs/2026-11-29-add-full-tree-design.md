# `hiveguard add`: the whole dependency tree for every manager — design

Status: third version, amended 2026-12-01 (second version: commit `fa98268`) after the
maintainer answered the six open questions. The answers are recorded as decisions in
section 11. Technical design resolved; twenty facts about third-party tools are marked
**to verify by probe** (section 9) and are the first wave of the plan; one new product
question is open (section 13), with a recommendation the plan is written for.
Tasks: `docs/superpowers/plans/2026-11-29-add-full-tree-plan.md`.
Baseline: branch `worktree-report-dependency-origin` at `3aef8ca` (the dependency-origin
build is committed; nothing in this design touches its files except `README.md` and
`CHANGELOG.md`).

## 0. What changed

### 0.1 Since the second version (the maintainer's answers of 2026-12-01)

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

### 0.2 Since the first version (2026-11-29), and why

Kept from the second version. "Decision 1–5" in this table are the maintainer's
decisions after the audit of 2026-11-30, not D1–D6 of section 11. The row on where
Composer and Go resolve now also describes npm, pnpm, yarn, bun and uv (0.1).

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

The gate, the outcome decision, the three hand-written transfers and the project copy are
the critical core (section 8). Everything else can fail only in the safe direction,
because the gate cross-checks what the resolvers hand over.

What is not solved by this build and is said in the output instead of being hidden:
gem and pip check what the install would add or upgrade, not packages already installed
(decision D2; the follow-up is section 12); the limits of section 10.

## 2. Rules that hold for every manager

### 2.1 Three outcomes

| Outcome | When | What happens |
|---|---|---|
| **checked and clean** | the tree was resolved, the gate accepted the scanner's answer, no findings | install |
| **findings** | the same, with findings | unchanged policy: a malicious-package record (`MAL-`) or a critical one (CVSS ≥ 9) stops the install unless `--force`; anything else prints a warning and installs |
| **could not be checked** | anything else: manager missing, resolver failed, arguments the check does not understand, the scanner or the service did not answer for the whole tree, time limit | **stop, nothing installed**; `--allow-unchecked` is the only way to install |

There is no fourth state. A run in which nothing would be installed (gem, pip: everything
is already present) prints that fact and ends without a "clean" line (2.6).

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

### 2.3 Arguments: every package is checked, nothing passes unread

Today `ARGS[1]` is "the package" and the rest goes to the installer (probe P05:
`add npm a b` checks `a`, installs both; `add pip -r reqs.txt` checks a package called
`-r`). New rule, one of two forms per manager:

- **Same command with the manager's no-install switch** (pip, gem): the check runs the
  manager's install command with *all* the user's arguments plus the switch. Several
  packages, version flags and index flags are honoured by construction, because the
  resolver that reads them is the one that will install.
- **Allowlist** (npm, pnpm, yarn, bun, uv, cargo, go, Composer — where the check has to
  run in a throwaway folder or write a manifest): every argument is either a package spec in a form
  the check covers, or a flag from a short per-manager list (section 5). **Any other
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
    tree checked: <N> packages (<manager>)
      <TAG>  <name>@<version>   <advisory ids>            one row per package with findings
    already in your project and unchanged by this add: <n> packages with known vulnerabilities — not counted here, see the daily report (or run: hiveguard scan)
    this project has no <lockfile>: every package in the tree counts, not only what this add brings
    your Go toolchain has <n> known advisories — update Go (not counted here)

The "already in your project" line and the Go line are dim and never change the outcome
or the exit code (decisions D1, D3).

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
    the vulnerability service refused the request (HTTP 403) — retrying (<k> of 3)…
    nothing to check: <text from the resolver>

Reasons are one line, concrete, and carry the tool's own message. The complete list:

| Situation | Reason text |
|---|---|
| manager not on `PATH` | `<manager> is not installed` |
| argument not understood | `'<arg>' is not understood by the check (<manager>)` |
| spec in a form that is not covered | `'<spec>' is not a registry package (git, URL, file and alias installs are not covered)` and the per-manager variants of section 5 |
| resolver failed | `<manager> could not resolve the tree (exit <N>): <its message, cut at 200 chars>` |
| time limit | `resolving took longer than <S>s` / `the scan took longer than <S>s` |
| service refused, after retries | `the vulnerability service (OSV) refused the request: HTTP 403 Forbidden (3 attempts)` |
| service unreachable | `the vulnerability service (OSV) could not be reached: <first error line>` |
| scanner failed otherwise | `the scanner could not check the tree (exit <N>): <first error line>` |
| scanner listed too little | `the scanner read fewer packages than were resolved (<X> of <Y>)` |
| named package not in the scanner's list | `the scanner did not see '<name>' in the resolved tree` |
| exit code and output disagree | `the scanner's exit code and its output disagree (exit <N>, <M> packages with findings)` |
| scanner or jq missing | `osv-scanner is not installed (brew install osv-scanner)` / `jq is not installed` |
| project copy refused (4.1) | `a <file> above the project (<path>) may change what gets installed; not covered` / `this project changes resolution with <file>; the check does not run project code` / `the project has more than 2000 <manifest> files; not covered` / `the project could not be copied: <message>` |
| the real project changed during the check | `internal: <file> in your project changed during the check` |

HTML in a scanner error (the refusal page) is cut at the first `<`.

### 2.5 Time limit and retries

Every resolver call and every scan runs under a limit (default 300 s,
`HIVEGUARD_ADD_TIMEOUT`), implemented with the bounded-run helper verified under bash 3.2
in the first design session (background process, one-second poll, kill parent then
children, exit 124).

A scan that ends with a service-looking error (stderr matches `403`, `429`, `50x`,
`Forbidden`, `rpc error`, `connection`, `dial tcp`, `no such host`, `i/o timeout`) is
repeated: at most three attempts, pauses 5 s and 15 s
(`HIVEGUARD_ADD_RETRY_PAUSES`, tests set `0 0`). Any other failure is not retried.
The offline-database fallback stays out (audit wave 2).

### 2.6 "Nothing to check"

When the manager says the command would install nothing (everything already present), the
run prints `nothing to check: <resolver text>`, prints **no** outcome line, and proceeds to
the (no-op) install; exit 0. It is not called clean, because nothing was looked up.
*To verify by probe (V2, V7) that pip and gem really report an empty list in this case.*

## 3. The gate (all managers)

The scanner is called once per run:

    osv-scanner scan source --all-packages --format json -L <lock> [-L <lock> …]

with stdout and stderr captured to files — stderr is never discarded. Each resolver hands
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
   counts (*V5: that the scanner reads such a lockfile without an error line*);
4. every required name is listed for a new lockfile (compared with the resolver's folding
   rule: `exact`, `lower`, `cargo` — case-insensitive with `-`/`_` folded — or `pep503` —
   lower case with runs of `-`, `_`, `.` folded);
5. stderr contains no extraction or query error line (`Error during`, `failed to query`,
   `client error`, `rpc error`) — *to verify by probe (V5) that a normal run prints none*;
6. exit code and content agree: exit 1 has at least one package with findings, exit 0 has
   none.

Anything else is "could not be checked" with the reason from 2.4 (after the retries of
2.5 where they apply).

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
a text `bun.lock` and a `uv.lock` (audit probe P29, one package each — the counts on real
trees are probes N5 and U2).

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

One implementation for npm, pnpm, yarn, bun, uv and Composer (`go` without a version
keeps its own two-file copy, 5.6). It answers three questions and nothing else: is there
a project, which files are the project, and what was its lockfile before the add.

**Is there a project, and where is its top.** Start in the current folder and walk up.
The walk ends at the *boundary*: the first folder that holds `.git`; when there is none
on the way, the last folder below `$HOME` (below `/` outside `$HOME`).

- *Package folder*: the nearest folder, from the current one up to the boundary, that
  holds the manifest (`package.json`, `pyproject.toml`; Composer: the current folder
  only, as before). None → **outside a project**.
- *Copy root*: the **highest** folder between the package folder and the boundary that
  holds the manifest, the manager's lockfile or its workspace file. Taking the highest
  one means hiveguard never has to decide whether a folder is a workspace member: the
  copy keeps the layout, and the manager in the copy makes the same decision it makes in
  the real project.
- A manifest, lockfile or workspace file of this manager in any folder **above** the copy
  root (up to `/`) → NOT CHECKED, `a <file> above the project (<path>) may change what
  gets installed; not covered`. Managers look upward; a copy that lacks what they would
  find there resolves a different tree without saying so.

*N1–N4, U2: for each manager, that an install started in a sub-folder without a manifest
lands in the nearest folder above that has one. Where a manager is observed to create a
new manifest in the current folder instead, its package-folder rule becomes "current
folder only".*

**Which files are the project** — the per-manager list, complete; nothing else is copied:

| Manager | At the copy root | In every folder (relative path kept) | Lockfile = baseline | Stops the run when present |
|---|---|---|---|---|
| npm | `.npmrc` | `package.json` | `package-lock.json`, else `npm-shrinkwrap.json` | — |
| pnpm | `.npmrc`, `pnpm-workspace.yaml` | `package.json` | `pnpm-lock.yaml` | `.pnpmfile.cjs`, `.pnpmfile.mjs` (project code that rewrites the tree during resolution) |
| yarn | `.npmrc`, `.yarnrc`, `.yarnrc.yml`, `.yarn/releases/*` (the project's own copy of Yarn) | `package.json` | `yarn.lock` | a `plugins:` entry in `.yarnrc.yml` |
| bun | `.npmrc`, `bunfig.toml` | `package.json` | `bun.lock` | a `bun.lockb` without a `bun.lock` (binary lockfile the scanner cannot read) |
| uv (project form) | `uv.toml`, `.python-version` | `pyproject.toml` | `uv.lock` | — |
| Composer | — | `composer.json` (current folder only) | `composer.lock` | — (5.7 has its own preconditions) |

"In every folder" is a search below the copy root that does not enter `node_modules`,
`.git` or `.venv` and takes regular files only (no symbolic links). It is a superset of
the workspace members and of local `file:` / path dependencies inside the project; a
manifest that is not part of the project is ignored by the manager. More than 2000
manifests → NOT CHECKED. **Never copied:** installed packages (`node_modules`, `vendor/`,
`.venv`), source code, `auth.json`, anything not in the table. Registry settings
(`.npmrc`, `bunfig.toml`, `.yarnrc*`, `uv.toml`) are copied because without them a
private or scoped package would be looked up in the public registry and a different
package of the same name could be called clean; they may hold a token, and the copy lives
in the run's private temp folder, removed at exit. The user-level configuration
(`~/.npmrc`, uv's and Yarn's user settings) stays in effect — the check must see the
registries the install will see. Composer is the exception: its home is emptied, because
Composer loads plugins from it (5.7).

A file in the "stops the run" column is project code that takes part in resolution. It is
neither copied nor run — the same line as `--no-scripts` for Composer — and resolving
without it would give a tree the install will not produce, so the run is NOT CHECKED:
`this project changes resolution with <file>; the check does not run project code`.

**The baseline.** Before any manager runs, the project's lockfile is copied a second
time to `$TMP/<manager>/before/`, its checksum is recorded, and that file — never the one
in the working copy — is the baseline of section 3. No lockfile → no baseline: every
package counts and the output says so.

**The real project is not written.** No manager is ever started in the real project
during the check. After resolution the checksums of the real manifest and lockfile are
compared with those taken before; a difference → NOT CHECKED, `internal: <file> in your
project changed during the check`.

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
  package". Flags, all carried into the resolution unless noted:

  | Manager | Understood flags |
  |---|---|
  | npm | `-D --save-dev -E --save-exact -S --save -P --save-prod -O --save-optional --save-peer --no-save`, `--registry <url>` / `--registry=<url>`, `--legacy-peer-deps`, `-w <name>` / `--workspace <name>`; `-g --global` (selects the empty project, not carried) |
  | pnpm | `-D --save-dev -P --save-prod -O --save-optional --save-peer -E --save-exact`, `-w --workspace-root`; `-g --global` (as npm) |
  | yarn | `-D --dev -P --peer -O --optional -E --exact -T --tilde`, `-W --ignore-workspace-root-check` |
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
  | npm | `npm install <specs> <flags> --package-lock-only --ignore-scripts --no-audit --no-fund` | today's command in an empty folder (README; audit P20); **in a project copy: N1** |
  | pnpm | `pnpm add <specs> <flags> --lockfile-only --ignore-scripts --ignore-pnpmfile` | **N2.** The help of `pnpm add` in pnpm 11.23 on this machine lists `--ignore-scripts` and `-w` but not `--lockfile-only` — the first thing the probe settles |
  | yarn 2 and later | `yarn add <specs> <flags> --mode=update-lockfile` with `YARN_ENABLE_SCRIPTS=false`, `YARN_ENABLE_IMMUTABLE_INSTALLS=false`, `YARN_ENABLE_GLOBAL_CACHE=false`, `YARN_CACHE_FOLDER=$TMP/yarn/cache` | **N3** (Docker — yarn is not installed on this machine) |
  | yarn 1 | `yarn add <specs> <flags> --ignore-scripts --non-interactive --modules-folder $TMP/yarn/modules --cache-folder $TMP/yarn/cache` | **N3.** Yarn 1 has no lockfile-only mode: the archives are unpacked into the temp folder and nothing from them is run |
  | bun | `bun add <specs> <flags> --lockfile-only --ignore-scripts` | both switches are in the help of bun 1.4.4 on this machine; behaviour **N4** |

  The Yarn generation is read from `yarn --version` run in the working folder of the copy
  (so that the project's own choice of Yarn decides, as in the real project): first
  number 1 → Yarn 1, 2 or more → the newer line, anything else → NOT CHECKED.
  If N3 shows that Yarn 1 runs a script or writes outside the temp folders with that
  line, Yarn 1 becomes NOT CHECKED, `Yarn 1 cannot resolve without installing; not
  covered` — it is not replaced by a resolution through npm.
- **Written:** the manifest and the lockfile in the copy; the manager's own metadata
  cache; Yarn: package archives in the temp cache (Yarn 1: unpacked in the temp modules
  folder). **Never:** anything in the real project (4.1), a `node_modules` in the copy
  (*N1, N2, N4*). **Executed:** no lifecycle script of the project or of any package (the
  switches above; *N1–N4, each with a root project whose `preinstall`, `install`,
  `postinstall` and `prepare` scripts write a marker, and a dependency with an install
  script*). A project that pins its own manager version (`packageManager`, Yarn's
  `yarnPath`) makes the manager start that version — the user's own tool, the same one
  the install starts; the probes record what is downloaded for it.
- **List:** the lockfile at the copy root (`npm-shrinkwrap.json` is handed to the scanner
  under the name `package-lock.json`). A run after which that file is missing or
  empty → NOT CHECKED. Baseline per 4.1. Required names = the spec names
  (`exact`). Skipped name: `hiveguard-resolve`. Minimum:

  | Lockfile | Minimum = distinct `name@version` counted as | Basis |
  |---|---|---|
  | `package-lock.json` | `packages` entries, key not `""`, not `link: true` (`jq`) | V4 |
  | `pnpm-lock.yaml` | keys of the top-level `packages:` block | N5 |
  | `yarn.lock` | entry blocks that have a `version` line and are not a `workspace:` resolution | N5 |
  | `bun.lock` | entries of `packages` | N5 |

  Each count is compared in the probe with what the scanner lists for two real trees;
  **where they differ, the minimum for that lockfile becomes the number of named specs**
  and the plan's probe table says so. The required names hold in either case.
- **Failures:** the manager missing → `<manager> is not installed` (no resolution by
  another manager). Non-zero exit or no lockfile → `<manager> could not resolve the tree
  (exit N): <message>`, the message being the first line matching `npm error` /
  `ERR_PNPM_` / `error` / `YN0…`, else the last non-empty line. This includes what the
  install itself would refuse (pnpm and Yarn at a workspace root without `-w` / `-W`).
  A patch file, a local package outside the project or anything else the copy does not
  hold shows up here, with the manager's own message.
- **Where lines:** inside `resolved by <manager> in a throwaway copy of this project
  (<copy root, with ~ for the home folder>) — your project was not touched`; outside `no
  package.json in this folder or above: resolved by <manager> in an empty project — the
  newest mutually compatible versions, as installing here would`; with `-g` `global
  install: resolved by <manager> in an empty project`. Without a lockfile also the "no
  lockfile" line of 2.4.
- **Install:** `npm install <args>` / `pnpm add <args>` / `yarn add <args>` /
  `bun add <args>` in the current folder, the user's arguments unchanged.

### 5.2 pip

- **What "the current project" means for pip.** pip has no project. `pip install X` reads
  no `pyproject.toml`, no `requirements.txt` and no lockfile from the current folder
  unless one is named with `-r` / `-c` (*Y3*). What decides the versions is the
  **environment pip writes to** — the packages already installed there — and the
  arguments. So the check does not copy anything: it runs pip's own dry run **in that
  environment**, which reads it and writes nothing to it (*Y1*). This is the target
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
- **Arguments:** all passed through (form 1 of 2.3) — `-r`, `-c`, `-U`, `--user`,
  `--target` and index flags are honoured by construction. One refusal: `--no-binary` →
  NOT CHECKED, `'--no-binary' builds packages from source, which runs their code before
  it can be checked`.
- **Command:**
  `<python> -m pip install <args> --only-binary=:all: --dry-run --quiet --report $TMP/pip/report.json`
- **What `--only-binary=:all:` is for (decision D6).** Probe P06: today's dry run **ran a
  test package's `setup.py`**. pip has to build a source-only package to learn its
  dependencies; there is no way to read them without running its build code. With
  prebuilt packages only, pip reads metadata from the wheel and builds nothing. *V1:
  re-run P06's fixture with the switch — the marker must not appear; record the exit code
  and message for a source-only package.*
- **What is checked:** everything the install would **add, upgrade or downgrade** in that
  environment — the report lists replaced versions too (*Y1*). That is decision D1 by
  construction: an installed package the add does not touch is not in the report.
- **What cannot be reproduced, and where it goes:**

  | Case | Outcome |
  |---|---|
  | a package in the tree exists only as source | NOT CHECKED (D6): `pip could not resolve the tree from prebuilt packages only (exit N): <last ERROR line>`, hint `a package that exists only as source cannot be checked without running its build code`. pip's message is the same as for a misspelt name; the hint covers both |
  | packages already installed that the new one will use | not checked; **named in the where line** (decision D2, section 12) |
  | a system Python that refuses installs (`externally-managed-environment`) | whatever pip does: a refused dry run is NOT CHECKED with pip's message; a dry run that passes and an install that is refused is exit 4 (*Y2*). hiveguard never adds `--break-system-packages`; the user may pass it |
  | a URL, a local folder or a file as the package (`is_direct: true` in the report) | NOT CHECKED, `'<name>' is installed from a URL or file, not from the package index` |
  | a `.venv` in this folder that is not active | not used — pip would not use it either; a note says so |
  | pip too old for `--report` | NOT CHECKED with pip's message |

- **Written:** the report in the temp folder; pip's own download cache (wheels are
  fetched to read their metadata when the index does not serve it separately); nothing in
  the environment (*Y1*). **Executed:** nothing from the candidates (*V1*).
- **List:** `jq -r '.install[] | .metadata | "\(.name)==\(.version)"'` → `requirements.txt`
  in the temp folder (today's transfer). Minimum = number of `install` entries. No
  required names (pip normalises and may satisfy the named package from the environment).
  No baseline. *V2: field names, the empty list, several packages and `-r`.*
- **Empty list** → 2.6, `nothing new would be installed (pip): everything named is
  already present in <prefix>`.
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
- **Install:** `<python> -m pip install <args> --only-binary=:all:` — the same Python,
  the checked command without the dry run. Without the switch the real install could
  choose a newer release that exists only as source and build it: an unchecked version,
  after a "clean" line. Under `--allow-unchecked` the install is the plain
  `<python> -m pip install <args>`.

### 5.3 uv

Two forms, told apart by the first word after `uv`. *The project form is new in this
version and is open question 7; if the answer is no, only the tool form is built.*

**Tool form — `add uv <package> [--with …]`** (today's meaning, `uv tool install`).
A tool gets its own environment and ignores the project in the current folder, so there
is no project to copy.

- **Arguments:** exactly one package spec (`uv tool install` takes one); `--with <pkg>`
  (repeatable) is carried; anything else → NOT CHECKED.
- **Command:** the package and every `--with` value, one per line, on stdin of
  `uv pip compile - -o $TMP/uv/requirements.txt --quiet --no-build`.
  `--no-build` is in the help of `uv pip compile`, `uv tool install` and `uv add` (uv
  0.13.6 on this machine). *V3: that P06's marker does not appear with it. If it does,
  `add uv` cannot honour "no candidate code during the check" and the design goes back
  to the maintainer.*
- **List:** the compiled `requirements.txt` (pinned `name==version` lines). Minimum =
  number of such lines. No required names, no baseline.
- **Where line:** `uv tool install ignores the project in this folder: resolved by uv for
  a new tool environment with the default Python`.
- **Install:** `uv tool install <args> --no-build`; plain under `--allow-unchecked`.

**Project form — `add uv add <packages…>`** (`uv add`: a dependency of the uv project in
the current folder).

- **Arguments.** Specs: `name`, `name<op>version`, `name[extra,…]` with an optional
  version part. A spec with `@`, `://` or a path → NOT CHECKED, "not a registry package".
  Understood flags, all carried: `--dev`, `--group X`, `--optional X`, `--package X`,
  `--index X`. Others (including `--frozen`, `--script`, `--editable`, `-r`) → NOT CHECKED.
- **Where** (4.1). Inside a uv project: the copy — `pyproject.toml` files, `uv.lock`,
  `uv.toml`, `.python-version`. **Outside a project there is nothing to imitate**: `uv
  add` itself refuses → NOT CHECKED, `no pyproject.toml in this folder or above: 'uv add'
  needs a project`, hint `to install a tool: hiveguard add uv <package>`.
- **Command** (cwd = the working folder of the copy):
  `uv add <specs> <flags> --no-sync --no-build`, with
  `UV_PROJECT_ENVIRONMENT=$TMP/uv/env`. `--no-sync` and `--no-build` are in the help of
  `uv add` (0.13.6). *U1: what the command writes (the two files only? an environment?),
  that the project's own source is not needed, exit codes and messages for an unknown
  package and for a conflict, a workspace with only its `pyproject.toml` files, P06's
  marker.*
- **Not achievable:** a project whose own metadata must be built (`dynamic` fields) —
  with `--no-build` uv refuses, and without it uv would run the project's build code on a
  copy that has no source. That run is NOT CHECKED with uv's message and the hint `this
  project's own metadata needs a build; uv cannot resolve it from pyproject.toml alone`
  (*U1 records the message*). A source-only dependency: as pip (D6).
- **Written:** `pyproject.toml` and `uv.lock` in the copy, uv's cache, at most an
  environment in the temp folder. **Executed:** nothing from candidates (*V3, U1*).
- **List:** the copy's `uv.lock`; baseline per 4.1. Minimum = number of `[[package]]`
  blocks whose `source` is a registry (*U2: against the scanner's list on two real
  projects; on a difference the minimum is the number of specs*). Required names = the
  spec names without extras and version (`pep503`).
- **Where line:** `resolved by uv in a throwaway copy of this project (<copy root>) — your
  project was not touched`; without a `uv.lock` also the "no lockfile" line.
- **Install:** `uv add <args> --no-build` in the current folder; plain `uv add <args>`
  under `--allow-unchecked`.

`add uv pip install …` and `add uv tool install …` are not forms of this command: `pip`
or `tool` as the first word → NOT CHECKED, `'uv <word>' is not covered — a tool: hiveguard
add uv <package>; a project dependency: hiveguard add uv add <package>` (section 10).

### 5.4 gem

- **Arguments:** all passed through (form 1). A word that does not start with `-` and
  contains `/` or ends in `.gem` → NOT CHECKED, `local .gem files are not covered`.
- **Command:** `gem install --explain <args>` in the user's real gem environment.
  Observed on RubyGems 3.0.3.1: exit 0, `Gems to install:` and one `  name-version` line
  per gem, nothing written to an isolated `GEM_HOME`; unknown gem exits 2; slow (minutes)
  on the system Ruby. *V7: two gems in one command; a gem that is already installed; the
  output format on a current RubyGems (Docker).*
- **Written:** RubyGems' spec cache. **Executed:** nothing; no gem is fetched.
- **List — the readings rule (critical core).** `http-2-1.3.0` is the gem `http-2`; a
  platform gem prints `name-version-cpu-os[-osversion]`. No rule picks one reading
  correctly for both, so **every** reading becomes a lockfile entry: for each
  `-`-separated segment after the first that starts with a digit, one `name (version)`
  pair. Extra pairs can only add findings, never hide one. A line with no reading, or
  output without the header → NOT CHECKED, `the output of 'gem install --explain' could
  not be read`. The pairs are written as a minimal `Gemfile.lock` (`GEM` / `specs:` block),
  which the scanner was observed to read. Minimum = number of explain lines. No required
  names (an already-installed gem is not on the list).
- **Empty list** → 2.6, `nothing new would be installed (gem): everything named is already
  on this machine`.
- **Failures:** non-zero exit → `gem could not resolve the tree (exit N): <last stderr
  line>`.
- **Where line:** `this is what the install would add or upgrade on this machine; already
  installed packages were not checked` (decision D2).
- **Install:** `gem install <args>`.

### 5.5 cargo

- **Arguments.** Specs: `crate`, `crate@version`. Understood flags: `--version|--vers X`
  (one crate only), `--features|-F X` (repeatable), `--no-default-features`, `--locked`,
  `--bin X`, `--bins`, `--example X`, `--profile X`, `--debug`, `-j N`, `--root X`, `-q`,
  `-v`. `--all-features` → NOT CHECKED, `'--all-features' is not covered; name the
  features with --features`. `--git`, `--path`, `--registry`, `--index` → NOT CHECKED,
  `'<flag>' installs are not covered (the crate does not come from crates.io)`.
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

- **Written:** temp folder; the registry index cache in the user's cargo home.
  **Executed:** nothing — no build script, proc-macro or compile step at resolution.
- **List:** the lockfiles. Minimum per lockfile = number of `[[package]]` blocks with a
  `source =` line. Required names = the crates (case-insensitive, `-`/`_` folded). Skipped
  name: `hiveguard-resolve`.
- **Where line:** `two trees per crate: a fresh resolution and the lockfile the crate was
  published with (cargo may use either)`; the count line reads `tree checked: <N> packages
  freshly resolved + <M> from published lockfiles (cargo)`.
- **Install:** `cargo install <args>`.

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

**Mode A — target with a version** (`pkg@v1.2.3`, `pkg@latest`), anywhere. Observed in the
first session:
`go mod init hiveguard.invalid/resolve`, `go get <target>` in `$TMP/go/<i>/`; the temp
`go.mod` lists every module; it equals the modules that provide the compiled packages
(`go list -deps`) for both samples. `go install pkg@version` ignores the current project,
so this is the selection the install uses.
List: the temp `go.mod`. Minimum = number of distinct modules from
`go list -deps -f '{{with .Module}}{{.Path}}{{end}}' <target without version>`.
Required name = the module that provides the target. Skipped name: `stdlib`.

**Mode B — no version, inside a project.** `go install pkg` builds the tool with the
versions the project's `go.mod` selects.
1. `go env GOWORK` non-empty → NOT CHECKED, `Go workspaces (go.work) are not covered`.
2. Copy `go.mod` and `go.sum` (nothing else) to `$TMP/go/proj/`.
3. In the copy:
   `go list -mod=readonly -deps [-tags X] -f '<ImportPath, Module.Path, Module.Version, Module.Main, Module.Replace.Path, Module.Replace.Version>' <targets>`.
   `-mod=readonly` is essential: it fails where the install would fail (package not
   provided by any required module) instead of quietly adding the newest version.
4. Transfer (critical core): one `path version` pair per distinct module; a replaced
   module uses the replacement's path and version; a module replaced by a local folder →
   NOT CHECKED, `the project replaces <module> with a local folder`; any package of the
   project's own module in the list → NOT CHECKED, `<target> is part of this project, not
   a package to add — use: hiveguard scan`.
5. The pairs are written as a `require` block of a synthetic `go.mod` in `$TMP/go/list/`
   whose `go` line is the local Go version. Minimum = number of pairs; required names =
   the modules providing the targets.

   The project's own `go.mod` is not scanned instead: it lists modules the tool does not
   use, and — for a tool that lives in a dependency — may not list modules the tool does
   use.

*V6: everything in mode B is from knowledge of the go command, not from a run — the
`go list` template and exit codes, that nothing is written to the copy, the messages for
"not provided" and for a target in the main module, a `replace` with a path, `go env
GOMOD` outside a module. V5: that the scanner reads the synthetic `go.mod` and where the
`stdlib` entry takes its version from.*

**Mode C — no version, outside a project.** `go install pkg` without a version is refused
by Go outside a module (*V6: exact message*), so "what installing there would do" has no
literal meaning. The check treats the target as `pkg@latest` (Go's own "newest" query —
hiveguard still picks nothing), runs mode A, and the install uses the same `@latest`.
The output says so (decision D4).

There is no "add this package to the project" mode (`go get`): decision D4 keeps the
meaning of `go install`.

- **Failures:** go missing → `go is not installed`; non-zero exit →
  `go could not resolve the tree (exit N): <first "go: " line that is not a download line>`.
- **Where lines:** A `resolved in an empty module at the version you named`; B `resolved
  with this project's go.mod, in a throwaway copy — the tool is built with your project's
  versions`; C `no version given and no go.mod in this folder: checked <target>@latest in
  an empty module — that is what will be installed`.
- **Install:** `go install <args>`; in mode C each target gets `@latest`.
- **Go's own advisories.** The scanner also reports the standard library; those findings
  are excluded from the outcome and reported in the dim line of 2.4. They never stop or
  warn an `add go`, whatever their severity (decision D3).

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
  manifest; not covered`. The user's global Composer configuration defines `repositories`
  → NOT CHECKED, `your global Composer configuration adds package repositories; the check
  runs with an empty Composer home and would not see them` (*V11: where that configuration
  lives on macOS*). Without this stop the check could resolve a private package's name
  from the public registry and call a different package clean.
- **Throwaway project** `$TMP/composer/proj/`, made by the shared project copy of 4.1
  (Composer's row: the current folder only; the "file above the project" stop does not
  apply, because Composer does not use a `composer.json` from a folder above without
  asking):
  - inside a project: a copy of `composer.json` and, if present, `composer.lock`. **Nothing
    else** — no `vendor/`, no `auth.json`, no project code. The original lockfile is also
    kept as the baseline (`$TMP/composer/before/composer.lock`) when it lists at least one
    package. *V8: that a copy without `vendor/` resolves to the same lockfile as the full
    copy of probe 4 (monolog 2.11.1, psr/log 1.1.4).*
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

  *V8: the exact line above (probe 3 used `update`, probe 1 `require` without the safety
  switches — the combination is re-run on the probe-3 fixture), several specs with `--dev`
  in one call, and that `COMPOSER_CACHE_DIR` keeps the cache inside the temp folder.*
- **Written:** temp folder only. **Executed:** PHP runs Composer itself; no script, no
  plugin, no package code.
- **List:** `$TMP/composer/proj/composer.lock`. Minimum = number of entries in `packages`
  plus `packages-dev` (`jq`). Required names = the spec names, lower-cased. Baseline as
  above: the outcome counts packages that are new or changed by this add; findings in
  packages the project already had go to the "already in your project" line (decision D1,
  section 3).
  *V5: that the scanner lists `packages-dev` and, with `--all-packages`, all packages of a
  `composer.lock` (probe 2 ran without the flag and showed only the two with findings).*
- **Failures** (probe 6) — all → NOT CHECKED with
  `composer could not resolve the tree (exit N): <message>`, the message being the first
  line that matches, in this order: `Could not find a matching version of package …`
  (exit 1), the first `- …` line under `Problem 1` (exit 2, unsatisfiable — in a project
  it names the conflicting constraint), `curl error …` (exit 1 bare, 100 in a copy), else
  the last non-empty line.
  *V9: Composer 2.9 and later can refuse to resolve a version with known advisories; the
  probes ran 2.8.12. If it does, the run is NOT CHECKED with Composer's own message —
  safe, but a different outcome than "findings"; the probe decides whether a switch is
  needed.*
- **Where lines:** inside `resolved in a throwaway copy of this project's composer.json and
  composer.lock — your project was not touched`; outside `no composer.json in this folder:
  resolved in an empty project — Composer picked the newest mutually compatible versions,
  as installing here would`.
- **Install (new):** `composer require <args>` in the current folder — the user's normal
  Composer with their own configuration (probe 7a: creates `composer.json`,
  `composer.lock`, `vendor/`). `composer global require` is not offered.

## 6. What is downloaded, what can execute

| Manager | Downloaded during the check | Written outside the temp folder | Candidate code executed? | Basis |
|---|---|---|---|---|
| npm | registry metadata | npm's cache | no (`--ignore-scripts`, lock only) | empty folder: today's behaviour, V4; project copy: **to verify N1** |
| pnpm | registry metadata | pnpm's metadata cache | no (`--ignore-scripts`, lock only, project hook file refused) | **to verify N2** |
| yarn 2 and later | metadata and package archives (kept packed, in the temp cache) | nothing | no (scripts off, no link step) | **to verify N3** |
| yarn 1 | metadata and package archives, unpacked into the temp modules folder | nothing | no (`--ignore-scripts`) | **to verify N3**; if not, NOT CHECKED |
| bun | registry metadata | bun's cache | no (`--ignore-scripts`, lock only) | **to verify N4** |
| pip | metadata, wheels when needed for metadata | pip's cache; nothing in the target environment | no with `--only-binary=:all:` | **to verify V1, Y1** (without the switch: yes, probe P06) |
| uv, both forms | the same | uv's cache | no with `--no-build` | **to verify V3, U1** (without: yes, P06) |
| gem | spec metadata | RubyGems' spec cache | no | run on 3.0.3.1; current version V7 |
| cargo | index entries; one `.crate` per crate, listed, never unpacked | index cache in cargo home | no | run 2026-11-29 |
| go | `go.mod` files and source archives into the temp module cache | nothing | no — Go has no install hooks, nothing is built | run 2026-11-29 (mode A); mode B V6 |
| Composer | package metadata | nothing | no — scripts and plugins off, empty home | Docker probes 1, 3; exact line V8 |

Project code is not executed either: lifecycle scripts of the root project are off for
every manager, and a project file that hooks into resolution stops the run (4.1).

The user's own configuration can run the user's own programs (a cargo credential helper,
git for a Go module, an npm registry setting, the manager version a project pins for
itself). That is not candidate code.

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
  project and where is its top", the per-manager list of files that are the project, the
  stops (a file above the project, a project hook file), and the baseline taken before
  any manager runs.

**Decision D5 enlarges the core.** In the second version the project copy existed for
Composer only and its file list was two names; the baseline split in the gate was used by
one manager. Now D is new as a core item, and the split in A is on the main path of six
managers. The reason D is core and not ordinary work: the gate cannot catch its errors.
If the detection says "no project" for a folder that is one, or the copy leaves out a
file the manager needs (a registry setting, a workspace file), the manager resolves a
*different but complete* tree, the scanner reads all of it, every count and name
matches — and the "clean" is about versions that will not be installed. The where line
shows which mode ran, which makes the error visible but does not prevent it.

What D5 does **not** add to the core: the four node command lines, the pip interpreter
choice (one variable serves the check and the install, so they cannot disagree), the uv
forms, the lockfile counts (a count that is too low weakens rule 3 of the gate but cannot
by itself produce a "clean": the required names and rules 5–6 still hold). They, the
argument tables and the wording fail toward "could not be checked" when wrong, because
the gate checks counts and names independently of the resolver. Ordinary work with
ordinary review.

## 9. Facts: what is backed, what is to verify by probe

Backed by runs recorded in this repository: every statement in sections 3 and 5 that
cites a probe (`docs/audit/2026-11-30-probe-results.md`,
`docs/audit/2026-11-30-composer-docker-probes.md`) or the first design session of
2026-11-29 (cargo, go mode A, gem on RubyGems 3.0.3.1, the scanner's exit codes and
lockfile formats, the bounded-run helper).

Read from the tools' help text on this machine on 2026-12-01, which shows that a switch
exists and nothing about what it does: `bun add --lockfile-only --ignore-scripts` (bun
1.4.4); `uv add --no-sync --no-build`, `uv pip compile --no-build`, `uv tool install
--no-build` (uv 0.13.6); `pnpm add --ignore-scripts`, `-w` (pnpm 11.23 — **no**
`--lockfile-only` in that help); `pip install --dry-run --report --only-binary` (pip
26.2); `npm install --package-lock-only --ignore-scripts -w` (npm 11.20). yarn is not
installed on this machine.

**To verify by probe** — written from knowledge of the tools, not from a run. Each is a
task of the plan's first wave; no implementation task that depends on one starts before
its result is recorded. For N1–N4 and U1 the probe records the same five things per
manager: the exact command, that no script runs (markers), every file it writes,
behaviour in a workspace, exit codes and messages.

| Id | Claim | If the probe says otherwise |
|---|---|---|
| V1 | `pip install … --only-binary=:all: --dry-run --report` runs no package build code; a source-only package fails with a non-zero exit | pip cannot be checked without running code → **back to the maintainer** (decision D6 stands or falls with V1 and V3) |
| V2 | the pip report has `install[].metadata.name/version` and `is_direct`; `install` is empty when everything is satisfied; several packages and `-r` are honoured | adjust the transfer; an unusable report → NOT CHECKED |
| V3 | with `--no-build`, `uv pip compile` and `uv tool install` run no package build code (P06's marker does not appear) | as V1, for uv → **back to the maintainer** |
| V4 | `npm install a b --package-lock-only` resolves several specs and honours `--registry`; the `jq` count over `packages` equals the scanner's `--all-packages` count on two real trees | minimum = number of specs |
| V5 | scanner: normal stderr holds none of the gate's error patterns; behaviour when one of two `-L` files is unreadable; a lockfile that lists no package; `--all-packages` on `composer.lock` lists all packages including `packages-dev`; a synthetic `go.mod` is read; the origin of the `stdlib` version; two lockfiles with the same file name in different folders | adjust rule 5 / the list format; an unreadable synthetic file → mode B scans the copied `go.mod` and filters to the module list |
| V6 | go: the mode B command, its exit codes and messages, nothing written to the copy; `go env GOMOD` / `GOWORK` outside a module; the refusal of `go install pkg` without a version outside a module | mode B redesigned from what is observed |
| V7 | gem: `--explain` with two gems; with an installed gem; format and exit codes on a current RubyGems | per-gem loop; adjust the readings rule only with a new fixture |
| V8 | Composer: the exact command of 5.7 on the probe-3 fixture leaves no marker; a copy without `vendor/` equals the full copy; several specs with `--dev`; `COMPOSER_CACHE_DIR` | copy more of the project, or run with the documented flags only |
| V9 | Composer ≥ 2.9 on a version with advisories: resolves, or refuses (exit code, text) | add the documented switch if one exists; else keep NOT CHECKED |
| V11 | the folders where Composer keeps its global `config.json` on macOS | the stop of 5.7 checks the observed locations |
| N1 | npm, in a copy that holds only the files of 4.1: the command of 5.1 runs no root or dependency script, writes only `package.json` and `package-lock.json`, no `node_modules`; versions the lockfile already pins stay; the result equals the one from a full copy with `node_modules`; a workspace resolves from its `package.json` files alone, from the root with `-w` and from a member folder; `.npmrc` scoped registry is honoured; an old (version 1) lockfile; exit codes for an unknown package and a peer conflict; where an install lands when the current folder has no `package.json` and a folder above has | copy more (named file by file in an amendment), or NOT CHECKED for the case that fails |
| N2 | pnpm: `pnpm add … --lockfile-only --ignore-scripts --ignore-pnpmfile` exists and behaves as N1 (only `package.json` and `pnpm-lock.yaml`); a workspace root refuses without `-w`; a `.pnpmfile.cjs` is not run; patched dependencies without the patch file; a project that pins another pnpm version | no lockfile-only form of `pnpm add` → back for an amendment before T3. hiveguard does not write the dependency into the manifest itself (that would be hiveguard choosing the saved version range), so until amended `add pnpm` is NOT CHECKED |
| N3 | yarn (Docker): Yarn 2+ `add --mode=update-lockfile` with the environment of 5.1 runs no script and writes only the manifest, `yarn.lock` and the temp cache; Yarn 1 `add --ignore-scripts --modules-folder --cache-folder` runs no script and keeps unpacked packages in the temp folder; workspaces (`-W`); `yarn --version` with a pinned Yarn; a `.yarnrc.yml` with `yarnPath` | the failing generation becomes NOT CHECKED with a named reason (5.1) |
| N4 | bun: `bun add … --lockfile-only --ignore-scripts` behaves as N1 (only `package.json` and `bun.lock`); what bun does with a project that has only `bun.lockb`; workspaces; `bunfig.toml` scoped registry | NOT CHECKED for the case that fails |
| N5 | scanner on `pnpm-lock.yaml`, `yarn.lock` (both generations) and `bun.lock` of two real trees with `--all-packages`: the counts of 5.1; how workspace members appear; baseline and new file of the same name in one run | minimum = number of specs for that lockfile |
| Y1 | pip in a throwaway virtual environment, called as `$VIRTUAL_ENV/bin/python -m pip`: the dry run changes nothing in the environment (listing before = after); the report lists a package that would be upgraded; the `sys.prefix` one-liner | if the dry run writes: resolve against a copy of the environment's package list — amendment |
| Y2 | pip on the Homebrew Python: does the dry run refuse (`externally-managed-environment`), exit code and message; the message of `-m pip` in an environment made by uv, and the `uv` line in its `pyvenv.cfg` | adjust the reason and the hint text only |
| Y3 | `pip install X --dry-run` in a folder with a conflicting `requirements.txt` and `pyproject.toml`: the report is unaffected | the where line must name the file pip read, and 5.2's first paragraph is rewritten |
| U1 | `uv add … --no-sync --no-build` in a copy with only `pyproject.toml` and `uv.lock`: what it writes; that pinned versions stay; no build code (P06's fixture as a dependency); a project with `dynamic` metadata; a workspace; exit codes; `uv add` outside a project | the failing case becomes NOT CHECKED with uv's message; if `--no-build` does not hold → as V3 |
| U2 | scanner on `uv.lock` with `--all-packages`: the count of 5.3, how the project itself and workspace members appear | minimum = number of specs |

## 10. Limits that remain (said in the output or the README, not hidden)

- gem and pip check what the install would add or upgrade. A package that is already
  installed — including one the new package will use — is not looked up, in a virtual
  environment as well. The output says "already installed packages were not checked"
  (decision D2). The follow-up is section 12.
- A project without a lockfile has no "before": every package of the resolved tree
  counts, also those the project already depended on. The output says so.
- Not resolvable in a copy, each a NOT CHECKED stop with its reason: a project with a
  resolution hook file (`.pnpmfile.cjs`) or Yarn plugins; a manifest above the project
  top; a binary `bun.lockb` without `bun.lock`; more than 2000 manifests; a uv project
  whose own metadata must be built; whatever a manager needs that is not in the list of
  4.1 (patch files, local packages outside the project) — the manager fails and its
  message is shown.
- Yarn 1 has no lockfile-only mode: the check unpacks packages into a temp folder (no
  script runs). If the probe does not confirm that, Yarn 1 is not covered.
- `uv pip install`, `yarn global add`, `composer global require` are not covered.
- Between the check and the install the manager resolves again; a release published in
  those seconds can change the tree. Closing this needs installing from the checked
  lockfile, which is a different product.
- Not covered, each a NOT CHECKED stop with its reason: git / URL / path / alias specs,
  cargo `--git` / `--path` / other registries / `--all-features`, local `.gem` files, pip
  `--no-binary` and source-only packages (decision D6), Go workspaces and local `replace`,
  private Composer repositories that need credentials (the empty Composer home has none).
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
| **D6** | `add pip` resolves and installs from prebuilt packages only; a tree that contains a source-only package is "could not be checked": stop, name the package as far as pip names it, install only with `--allow-unchecked`. This stands or falls with probes V1 and V3; a failed probe goes back to the maintainer before the build. | 5.2, 5.3, 9 |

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
