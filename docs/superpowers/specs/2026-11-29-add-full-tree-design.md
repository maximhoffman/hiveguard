# `hiveguard add`: the whole dependency tree for every manager — design

Status: fourth version, amended 2026-12-01 after the wave 0 probes (third version: commit
`0e1626a`; second: `fa98268`). The twenty facts the third version marked "to verify by
probe" have been run; section 9.2 records every verdict. Where a probe contradicted the
design, this version changes the design (0.1). Two results change what the user
experiences and are **open questions 8 and 9** (section 14), each with a recommendation
the plan is written for. Seven follow-up probes are named in 9.3, each with the task it
blocks. The maintainer's decisions D1–D7 are in sections 11 and 13.
Tasks: `docs/superpowers/plans/2026-11-29-add-full-tree-plan.md`.
Baseline: branch `worktree-report-dependency-origin` at `3aef8ca` (the dependency-origin
build is committed; nothing in this design touches its files except `README.md` and
`CHANGELOG.md`).

## 0. What changed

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

### 2.3 Arguments: every package is checked, nothing passes unread

Today `ARGS[1]` is "the package" and the rest goes to the installer (probe P05:
`add npm a b` checks `a`, installs both; `add pip -r reqs.txt` checks a package called
`-r`). New rule, one of two forms per manager:

- **Same command with the manager's no-install switch** (gem): the check runs the
  manager's install command with *all* the user's arguments plus the switch. Several
  packages and version flags are honoured by construction, because the resolver that
  reads them is the one that will install.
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
    tree checked: <N> packages (<manager>)
      <TAG>  <name>@<version>   <advisory ids>            one row per package with findings
    already in your project and unchanged by this add: <n> packages with known vulnerabilities — not counted here, see the daily report (or run: hiveguard scan)
    this project has no <lockfile>: every package in the tree counts, not only what this add brings
    your Go toolchain has <n> known advisories — update Go (not counted here)
    the Go toolchain itself (<go version>) is not covered by this check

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
| project copy refused (4.1) | `a <file> above the project (<path>) may change what gets installed; not covered` / `this project changes resolution with <file>; the check does not run project code` / `the project has more than 2000 <manifest> files; not covered` / `the project could not be copied: <message>` / the two content stops of 4.1 (uv `dynamic`, Composer `path` repository) |
| the real project changed during the check | `internal: <file> in your project changed during the check` |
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
`Forbidden`, `rpc error`, `connection`, `dial tcp`, `no such host`, `i/o timeout`) is
repeated: at most three attempts, pauses 5 s and 15 s
(`HIVEGUARD_ADD_RETRY_PAUSES`, tests set `0 0`). Any other failure is not retried.
The offline-database fallback stays out (audit wave 2).

### 2.6 "Nothing to check"

When the manager says the command would install nothing (everything already present), the
run prints `nothing to check: <resolver text>`, prints **no** outcome line, and proceeds to
the (no-op) install; exit 0. It is not called clean, because nothing was looked up.
This happens for **pip only**: its report has an empty `install` list when everything
named is satisfied (V2, confirmed). gem never reports an empty list for a named gem — it
lists the gem even when that exact version is installed (V7a, V7b) — so for gem an
output without a gem line is "could not be checked" (5.4).

## 3. The gate (all managers)

The scanner is called once per run:

    osv-scanner scan source --all-packages --format json [--no-call-analysis=go] -L <lock> [-L <lock> …]

with stdout and stderr captured to files — stderr is never discarded.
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

Observed (N1, N2, N3, N4, U1): for npm, pnpm, bun, Yarn 1, Yarn 4 and uv an install
started in a sub-folder without a manifest lands in the nearest folder above that has
one, and nothing is created in the sub-folder; from a workspace member's folder all of
them write the member's manifest and the **root** lockfile. The "nearest above" rule
stands for all six; no manager needed the "current folder only" fallback. (Yarn 1 in a
folder with no manifest anywhere above creates one in the current folder — that is the
"outside a project" mode, which uses hiveguard's own empty project instead.)

**Which files are the project** — the per-manager list, complete; nothing else is copied:

| Manager | At the copy root | In every folder (relative path kept) | Lockfile = baseline | Stops the run when present |
|---|---|---|---|---|
| npm | `.npmrc` | `package.json` | `package-lock.json`, else `npm-shrinkwrap.json` | — |
| pnpm | `.npmrc`, `pnpm-workspace.yaml` | `package.json` | `pnpm-lock.yaml` | `.pnpmfile.cjs`, `.pnpmfile.mjs` (project code that rewrites the tree during resolution) |
| yarn | `.npmrc`, `.yarnrc`, `.yarnrc.yml`, `.yarn/releases/*` (the project's own copy of Yarn) | `package.json` | `yarn.lock` | a `plugins:` entry in `.yarnrc.yml` |
| bun | `.npmrc`, `bunfig.toml` | `package.json` | `bun.lock` | a `bun.lockb` without a `bun.lock` (binary lockfile the scanner cannot read) |
| uv (project form) | `uv.toml`, `.python-version` | `pyproject.toml` | `uv.lock` | the word `dynamic` followed by `=` in any copied `pyproject.toml` (content stop, below) |
| Composer | — | `composer.json` (current folder only) | `composer.lock` | a repository of type `path` or `artifact` in `composer.json` (content stop, below; 5.7 has further preconditions) |

Basis of the rows: npm N1 (a copy with only these files gives a lockfile byte-identical
to a full copy with `node_modules`; a scoped registry from `.npmrc` is used and the
public registry is not asked); pnpm N2; yarn N3; bun N4 (bun also honours scopes from
`.npmrc`, which is in its row; a project with only `bun.lockb` keeps the binary format
after an add, so the stop is right); uv U1 (the three files are enough, the project's
source is not needed); Composer V8 (a copy without `vendor/` gives a byte-identical
lockfile).

**Two content stops, both decided by reading a copied manifest before the manager
starts.**

- *uv — a project whose own metadata is computed at build time.* U1: for a project with
  `dynamic = ["version"]`, `uv add --no-sync --no-build` did not refuse; it downloaded
  the build backend the manifest names and ran it (5.3 has the details). So: any copied
  `pyproject.toml` that contains `dynamic` followed by `=` → NOT CHECKED, `this project
  computes its own metadata at build time ('dynamic' in <path>); uv would have to run the
  project's build to resolve it`, hint `the check does not run build code. To look at the
  project as it is: hiveguard scan`. The test is a plain text match on purpose: it also
  fires for a `dynamic =` key in some other table, which costs a refused run, and cannot
  miss a spelling that a TOML reader written in shell would.
- *Composer — a local repository.* V8: a project whose `composer.json` has a repository
  of type `path` with a relative address fails in the two-file copy (`The url supplied
  for the path (pkgs/*) repository does not exist`, exit 1). The folders it points at
  are project code and are not copied, so: a `repositories` entry (list or object form)
  whose `type` is `path` or `artifact` → NOT CHECKED, `this project takes packages from a
  local folder (<url>); the check copies only composer.json and composer.lock`.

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
Both are now observed, not assumed: a `.pnpmfile.cjs` hook runs during `pnpm add` unless
`--ignore-pnpmfile` is given (N2, markers), and a Yarn plugin named in `.yarnrc.yml` runs
during `yarn add` when its file is present (N3, marker).

**One file in the table is code that does run, by decision: the project's own copy of
Yarn** (`.yarn/releases/*`, selected by `yarnPath` / `yarn-path`). N3 confirmed that with
the file copied, `yarn --version` and `yarn add` execute that file instead of Yarn, and
that without it Yarn cannot start at all. It is the tool the project chose and the same
file every `yarn` command in that project already runs, including the install that
follows; the check does not run anything the install would not. Section 6 lists it.

**What is not in the copy and makes the manager fail, with its own message:** a patch
file named by pnpm's `patchedDependencies` (N2: exit 254, `[ENOENT] … open
'…/patches/….patch'`), a local package outside the copy root, a Yarn copy that
`yarn-path` points at outside `.yarn/releases/`. These are NOT CHECKED through the
ordinary "could not resolve the tree" reason (5.1).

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
  | pnpm | `pnpm add <specs> <flags> --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir $TMP/pnpm/store` | N2 (pnpm 11.23): the first three switches are accepted and honoured although `pnpm add --help` lists neither `--lockfile-only` nor `--ignore-pnpmfile`. **`--store-dir`: to verify by probe N6** |
  | yarn 4 and later | `yarn add <specs> <flags> --mode=update-lockfile` with `YARN_ENABLE_SCRIPTS=false`, `YARN_ENABLE_IMMUTABLE_INSTALLS=false`, `YARN_ENABLE_GLOBAL_CACHE=false`, `YARN_CACHE_FOLDER=$TMP/yarn/cache`, `YARN_ENABLE_MIRROR=false`, `YARN_GLOBAL_FOLDER=$TMP/yarn/global` | N3 (Yarn 4.19.0, Docker). With the first four alone Yarn wrote 56 archives and package metadata under `$HOME/.yarn/berry`; with all six nothing outside `$TMP` and the copy, and the same `yarn.lock` byte for byte |
  | yarn 1 | `yarn add <specs> <flags> --ignore-scripts --non-interactive --modules-folder $TMP/yarn/modules --cache-folder $TMP/yarn/cache` | N3 (Yarn 1.22.22) — confirmed |
  | bun | `bun add <specs> <flags> --lockfile-only --ignore-scripts` | N4 (bun 1.4.4) — confirmed |

- **pnpm in a workspace — open question 9.** Outside a workspace the pnpm line writes
  the manifest and the lockfile and nothing else (N2 #1; the control without the switch
  creates `node_modules`). **Inside a workspace pnpm ignores `--lockfile-only`**: in all
  three workspace cases (root, root with `-w`, member folder) it performed a full
  install *in the temp copy* — a `node_modules` with the packages linked — also when the
  setting was given as a configuration value or an environment variable (N2 #11). No
  script ran (`--ignore-scripts`; no marker in any case). The three ways out, and the one
  this design takes:
  1. *accept the install in the temp copy* — **the design, recommended in question 9.**
     pnpm downloads the tree's archives and links them into the copy under `$TMP`; with
     `--store-dir` pnpm's package store for this run is also under `$TMP`, so nothing of
     an unchecked tree stays on the machine after the run (*N6: that nothing is written
     outside `$TMP` and the copy with that switch, no script of a registry dependency
     runs, and what in `pnpm-workspace.yaml` switches this behaviour on*). It is the same
     class as Yarn 1 and Go below: archives unpacked in a temp folder, nothing from them
     run. The output says so in a note line;
  2. every pnpm workspace is "could not be checked" — taken if the maintainer answers
     question 9 that way, or if N6 finds a write outside `$TMP` or a script that runs;
  3. hiveguard writes the dependency into the manifest and runs `pnpm install
     --lockfile-only` — rejected as before: hiveguard would be choosing the saved version
     range instead of the manager.
  Because one command line serves both cases, hiveguard does not have to recognise a
  pnpm workspace to pick a command; it only looks, after the run, whether a
  `node_modules` appeared in the copy, to print the note.
- **Which Yarn is running (critical core E).** The generation is read from
  `yarn --version`, run in the working folder of the copy with the same environment as
  the command that follows — so the project's own choice of Yarn decides, exactly as in
  the real project. First number `1` → the Yarn 1 line. `4` or more → the newer line.
  `2` or `3` → NOT CHECKED, `Yarn <version> is not covered (verified: Yarn 1 and Yarn 4
  or later)` — the newer line was run on 4.19.0 only (*N7 may widen this*). Anything
  else → NOT CHECKED, `the Yarn version could not be read: <output>`.
  **Why this is core:** N3 ran the newer-line command where Yarn 1 answered (a project
  without a `packageManager` entry — corepack then hands out Yarn 1, also in hiveguard's
  own empty project): Yarn 1 ignored `--mode=update-lockfile` and performed a **real
  install** into `node_modules`, and that line carries no `--ignore-scripts`. A wrong
  generation therefore means the check itself runs the lifecycle scripts of the packages
  it is supposed to check. The version call and the command are built by one function
  from one answer; the Yarn 1 line and the newer line share no code path after it.
- **Tripwire for all four.** After the manager returns, a `node_modules` folder anywhere
  in the copy → NOT CHECKED, `internal: <manager> installed packages into the copy
  instead of only resolving` — for npm, bun and both Yarn lines. It cannot undo what
  ran; it guarantees that such a run never ends in "clean" and is reported. For pnpm
  the folder is the expected result in a workspace (above) and only triggers the note.
- **Written** (each from a checksum listing of the whole copy before and after):

  | Manager | In the copy | Under `$TMP` | Outside `$TMP` |
  |---|---|---|---|
  | npm | `package.json` (rewritten and reformatted), `package-lock.json`. A lockfile of version 1 is rewritten as version 3 with an extra metadata fetch (N1 #6) — the real install does the same | — | npm's cache |
  | pnpm, no workspace | `package.json`, `pnpm-lock.yaml` | — | pnpm's metadata cache; when the project pins another pnpm version, pnpm 11 starts that version (N2 #6 — where it keeps the download was not located) |
  | pnpm, workspace | the member's or the root `package.json`, the root `pnpm-lock.yaml`, **`node_modules` with the linked packages and `.modules.yaml`** | the package store (*N6*) | as above |
  | yarn 4+ | `package.json`, `yarn.lock`, `.yarn/install-state.gz` | `yarn/cache` (the tree's archives, packed — 68 files, 2.5 MB for `express`), `yarn/global` (metadata) | with a `packageManager` pin, corepack downloads that Yarn into `$HOME/.cache/node/corepack` on first use — the same download any `yarn` command in the project triggers |
  | yarn 1 | `package.json`, `yarn.lock`; **no `node_modules`** | `yarn/cache` (archives, 5.3 MB for `express`) and `yarn/modules` (the packages **unpacked**, 66 of them, 3.9 MB). Yarn 1 has no lockfile-only or resolve-only mode (its help lists none): unpacking is the only way it resolves | only Node's own compile cache for `yarn.js` under the system temp folder |
  | bun | `package.json`, `bun.lock` | — | bun's cache |

  **Never:** anything in the real project (4.1). **Executed:** no lifecycle script of
  the project or of any package — observed for all five lines with a root project whose
  `preinstall`, `install`, `postinstall` and `prepare` scripts write a marker and a
  dependency with an install script: no marker (N1–N4). A project that pins its own
  manager version (`packageManager`, Yarn's `yarnPath`) makes the manager start that
  version — the user's own tool, the same one the install starts (4.1).
- **List:** the lockfile at the copy root (`npm-shrinkwrap.json` is handed to the scanner
  under the name `package-lock.json`). A run after which that file is missing or
  empty → NOT CHECKED. Baseline per 4.1. Required names = the spec names
  (`exact`). Skipped name: `hiveguard-resolve`. Minimum:

  | Lockfile | Minimum = distinct `name@version` counted as | Observed (rule = scanner unless noted) |
  |---|---|---|
  | `package-lock.json` | `packages` entries, key not `""`, not `link: true` (`jq`) | V4: 66 and 78; N5: 1, 65, workspace 5 |
  | `pnpm-lock.yaml` | keys of the top-level `packages:` block | N5: 1, 65, workspace 3 |
  | `yarn.lock`, Yarn 1 (first lines say `yarn lockfile v1`) | entry blocks that have a `version` line and whose head does **not** contain `@npm:` | N5: 1, 66. With an alias entry (`"b-dep-none@npm:left-pad@1.1.0"`) the scanner lists only the real package, so counting the alias block gave 67 against 66 — a false stop; alias blocks are left out |
  | `yarn.lock`, Yarn 4+ (has a `__metadata:` block) | distinct values of the `resolution:` lines that contain `@npm:` | N5: 1, 69; workspace 3 against the scanner's 5 (it also lists the members). An alias entry in this format was not in the probe trees; counting by `resolution` names the real package once (*N7 confirms*) |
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
  | yarn 4+ | `Usage Error`, `Internal Error`, `Unknown Syntax Error`, then a `YN` line that is not `YN0000` | `Internal Error: ENOENT … stat '.../.yarn/releases/yarn-x.cjs'`; `Usage Error: Missing source for the p plugin` (N3) |
  | bun | `error:` | exit 1: `error: GET https://registry.npmjs.org/… - 404`, `error: ConnectionRefused downloading package manifest …` (N4) |

  What the install itself refuses is refused here by the same manager: Yarn 1 at a
  workspace root without `-W`. Nothing else may be relied on — pnpm 11 and Yarn 4 do
  **not** refuse an add at the workspace root (N2 #8, N3); the package goes into the root
  manifest, as it does in the real install.
- **Where lines:** inside `resolved by <manager> in a throwaway copy of this project
  (<copy root, with ~ for the home folder>) — your project was not touched`; outside `no
  package.json in this folder or above: resolved by <manager> in an empty project — the
  newest mutually compatible versions, as installing here would`; with `-g` `global
  install: resolved by <manager> in an empty project`. Without a lockfile also the "no
  lockfile" line of 2.4. Note line, pnpm when a `node_modules` appeared in the copy:
  `note: pnpm resolves a workspace only by installing it — the packages were downloaded
  into a temporary folder and deleted; no script was run`.
- **Install:** `npm install <args>` / `pnpm add <args>` / `yarn add <args>` /
  `bun add <args>` in the current folder, the user's arguments unchanged.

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
  reads `<python> -m pip config list` and the `PIP_*` variables; a value for
  `requirement`, `constraint`, `editable`, `find-links`, `no-binary`, `no-index`,
  `use-pep517` or `config-settings` → NOT CHECKED, `your pip configuration sets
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
  No baseline. V2 confirmed the field names, the empty list (`"install": []`), two
  packages in one call and `-r`; the report also has `requested`, which is not used.
  Fixture: `tests/fixtures/add-tree/pip-report-requests.json`.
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
  `UV_PROJECT_ENVIRONMENT=$TMP/uv/env`. U1 (uv 0.13.6): exit 0; the command writes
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
  files, `uv.lock`, `uv.toml`, `.python-version` — no `setup.py`, no source folder, no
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

  *No switch is named here.* `uv add --help` was not found to offer one that says
  "never start a build backend for the project itself", and guessing one would be a
  claim without a run. ***To verify by probe U3:*** whether uv starts any backend for a
  project whose metadata is fully static (a marker backend named in `[build-system]`);
  for a workspace member with `dynamic`; and whether `--no-build-package`,
  `--no-editable` or a `tool.uv.package = false` project changes it. If U3 shows a
  backend start for a static project, every uv project form run is NOT CHECKED until
  amended. Until U3 is recorded the project-form half of T13 does not start.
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
  `dynamic` stop (*U3 for the static case*).
- **List:** the copy's `uv.lock`; baseline per 4.1. Minimum = number of `[[package]]`
  blocks whose `source` is a registry — a floor: the scanner listed that number or more
  on three lockfiles (U2: 5 against 6, 22 against 22, 2 against 3; the extra entries are
  the project installed in editable form and a workspace member — section 3). Required
  names = the spec names without extras and version (`pep503`).
- **Failures:** as the tool form. Observed (U1): unknown package exit 1, `Because <name>
  was not found in the package registry …`; a real conflict exit 1, `Because
  requests>=2.34.0 depends on urllib3>=1.26,<3 and your project depends on
  urllib3<1.20 …`; outside a project exit 2 (stopped earlier, above).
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
  (the arguments are passed through unread, so hiveguard does not know which words are
  gem names).
- **No "nothing to check" for gem.** Because a named gem is always listed, exit 0 with a
  header and no gem line does not mean "everything is present"; it is unreadable output
  → NOT CHECKED as above. Section 2.6 applies to pip only.
- **Failures:** non-zero exit → `gem could not resolve the tree (exit N): <message>`,
  the message being the first line that starts with `ERROR:`, else the last non-empty
  stderr line.
- **Where line — what `add gem` can honestly say.** Two things were observed, one was
  not. Observed: the list contains the named gems (installed or not) and the gems
  RubyGems would install for them. Not observed: whether a dependency that is already
  installed and that nobody named appears on the list (in every probe case the installed
  gem was also a named one). The line therefore claims only the list:
  `checked: the gems RubyGems lists for this install. Gems already on this machine are
  checked only where that list names them.`
  It is true under either answer and still tells the user what D2 asked for — that
  installed gems are not looked up as such. *Probe **G2** (Docker) settles the open
  half: an installed, un-named dependency at the version the install would pick, and at
  an older version that still satisfies — listed or not, and what the real install
  does. Its result sharpens the README paragraph (T10); it does not block T4.* For pip
  the D2 wording stays as it is (5.2): there the report was observed to leave out what
  is installed and untouched (Y2: `certifi`).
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
The gate's Go flag (section 3) applies here as well: the temp folder has a `go.mod` and
no source, the situation in which V5(d) saw a clean tree exit 127. (V5 ran hand-written
files; T7's live check runs a clean mode A target end to end.)

**Which mode** is decided from two `go env` calls made **in the user's own environment**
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
hiveguard still picks nothing), runs mode A, and the install uses the same `@latest`.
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
- **Install:** `go install <args>`; in mode C each target gets `@latest`.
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
- **A local repository in the project** stops the run before Composer starts (the
  content stop of 4.1; V8 B).
- **Throwaway project** `$TMP/composer/proj/`, made by the shared project copy of 4.1
  (Composer's row: the current folder only; the "file above the project" stop does not
  apply, because Composer does not use a `composer.json` from a folder above without
  asking):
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

- **Written:** the temp folder — and one thing outside it that the design does not
  control: when Subversion is installed, Composer's probing of version-control tools
  makes `svn` create `$HOME/.subversion/` (V8 E: nine entries in the Docker image, on
  2.8.12 and 2.11.3; recreated after deletion). It is `svn`'s own first-run
  configuration, not package content; the install step creates it just the same. It is
  named here and in the README instead of being designed around (redirecting `HOME` for
  the check would also hide the user's credentials and proxy settings from Composer).
  *Optional probe C1: whether this happens on a Mac with `svn` installed.*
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

## 6. What is downloaded, what can execute

| Manager | Downloaded during the check | Written outside the temp folder | Candidate code executed? | Basis |
|---|---|---|---|---|
| npm | registry metadata | npm's cache | no (`--ignore-scripts`, lock only) | N1, V4 |
| pnpm, no workspace | registry metadata | pnpm's metadata cache | no (`--ignore-scripts`, lock only, project hook file refused) | N2 |
| pnpm, workspace | metadata **and the tree's package archives, linked into the temp copy** | pnpm's metadata cache; the package store unless `--store-dir` holds (**to verify N6**) | no script ran (N2); a dependency's install script: **to verify N6** | N2; open question 9 |
| yarn 4 and later | metadata and package archives (kept packed, in the temp cache) | nothing with the six settings; a pinned Yarn version is downloaded by corepack into the user's cache | no (scripts off, no link step) | N3 (4.19.0); Yarn 2 and 3 not covered |
| yarn 1 | metadata and package archives, unpacked into the temp modules folder | nothing but Node's compile cache | no (`--ignore-scripts`) | N3 (1.22.22) |
| bun | registry metadata | bun's cache | no (`--ignore-scripts`, lock only) | N4 |
| pip | metadata, wheels when needed for metadata | pip's cache; nothing in the target environment | no for index packages (`--only-binary=:all:`, V1 b d e); a local path, archive or URL **would** run and is refused before pip starts | V1, Y1; the argument reader is core E; settings from configuration **to verify Y4** |
| uv, tool form | the same | uv's cache | no with `--no-build` | V3 |
| uv, project form | the same | uv's cache | no for dependencies (U1); the project's own build backend would be started for `dynamic` metadata — stopped before uv runs | U1; static projects **to verify U3** |
| gem | spec metadata | RubyGems' spec cache | no | V7a (3.0.3.1), V7b (3.5.22) |
| cargo | index entries; one `.crate` per crate, listed, never unpacked | index cache in cargo home | no | run 2026-11-29 |
| go | `go.mod` files and source archives into the temp module cache | nothing | no — Go has no install hooks, nothing is built | run 2026-11-29 (mode A); V6 (mode B) |
| Composer | package metadata | `$HOME/.subversion/` when `svn` is installed (svn's own first-run files) | no — scripts and plugins off, empty home | Docker probes 1, 3; V8 |

Project code is not executed either: lifecycle scripts of the root project are off for
every manager, and a project file that hooks into resolution stops the run (4.1).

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
  `~/bin`). This is unchanged by this build. One consequence for the output: the guard
  reports every failed install as exit 1, so the number in `✖ install failed (… exit N)`
  is the guard's (2.4).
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
  project and where is its top", the per-manager list of files that are the project, the
  stops (a file above the project, a project hook file, the two content stops), and the
  baseline taken before any manager runs.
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

### 9.3 Still to verify by probe (wave 0b)

Written from the probe results and the tools' help, not from a run. Each blocks the task
named; nothing else waits for it. Rules as for wave 0: Docker for anything that installs
or adds; on the host only read-only commands; never through, around or with a shim of
the bumblebee guard (6.1).

| Id | Claim to settle | Blocks | If the probe says otherwise |
|---|---|---|---|
| **Y4** | `pip config list` shows settings from configuration files and `PIP_*` variables under the key names of 5.2; a constraint or requirement file set there reaches `pip install --dry-run`; the dry run honours `PIP_ONLY_BINARY` / the switch together with them | **T5** | read the variables and the files hiveguard can name itself; a setting that cannot be seen → every pip run NOT CHECKED when a pip configuration file exists |
| **U3** | `uv add --no-sync --no-build` for a project with fully static metadata and a marker build backend in `[build-system]`: no backend is started; the same for a workspace member; a member with `dynamic`; whether `--no-build-package`, `--no-editable` or `tool.uv.package = false` changes any of it | **T13, project form** (the tool form does not wait) | a backend starts for static projects → the project form is NOT CHECKED for every project with a `[build-system]` table, or the form is dropped — back to the maintainer |
| **G1** | `go mod edit -json` in a project prints the module path (`.Module.Path`), writes nothing, and works with `GOFLAGS=-mod=mod` and inside a workspace | **T7** | read the `module` line of `go.mod` with a text match (first `module` directive) |
| **N6** | pnpm (Docker): what makes pnpm treat a folder as a workspace (the file alone, or its `packages:` key); with `--store-dir $TMP/pnpm/store` nothing is written outside `$TMP` and the copy; a registry dependency with an install script does not run it in a workspace add; the lockfile equals the one from the real `pnpm add`; whether `pnpm add --resolution-only` or another form resolves without installing | **T3, pnpm workspace part** (npm and pnpm outside a workspace do not wait) | a write outside `$TMP` or a script that runs → every pnpm workspace NOT CHECKED (option 2 of 5.1) |
| **G2** | gem (Docker): a dependency that is installed and not named — at the version the install would pick, and at an older satisfying version — is or is not on the `--explain` list; what `gem install` then does | nothing; sharpens the README paragraph of **T10** | — |
| **C1** | Composer on a Mac with `svn` installed: is `$HOME/.subversion` created by `composer require --no-install` | nothing; README wording | — |
| **N7** | Yarn 2 and 3 with the six settings: writes and scripts as for 4; a `yarn.lock` of the newer format with an alias entry: the count rule against the scanner | nothing (Yarn 2 and 3 stay NOT CHECKED until it is run) | — |

The answers to open questions 8 and 9 (section 14) are also inputs: T5 is written for
the recommendation of question 8, the pnpm part of T3 for the recommendation of
question 9.

## 10. Limits that remain (said in the output or the README, not hidden)

- pip checks what the install would add or upgrade. A package that is already
  installed — including one the new package will use — is not looked up, in a virtual
  environment as well. The output says "already installed packages were not checked"
  (decision D2). gem checks the list RubyGems prints for the install, which names the
  requested gems even when installed; whether it names installed dependencies is not
  established (probe G2), and the output claims only the list. The follow-up is
  section 12.
- A project without a lockfile has no "before": every package of the resolved tree
  counts, also those the project already depended on. The output says so. In that case
  the project's own workspace members (and a uv project installed in editable form) are
  in the scanner's list too; one whose name and version equal a published vulnerable
  package would show a finding that is not real.
- Not resolvable in a copy, each a NOT CHECKED stop with its reason: a project with a
  resolution hook file (`.pnpmfile.cjs`) or Yarn plugins; a manifest above the project
  top; a binary `bun.lockb` without `bun.lock`; more than 2000 manifests; a uv project
  that declares `dynamic` metadata; a Composer project with a local `path` or `artifact`
  repository; whatever a manager needs that is not in the list of 4.1 (patch files,
  local packages outside the project) — the manager fails and its message is shown.
- Two managers cannot resolve without unpacking packages, and the check lets them, in a
  temp folder, with scripts off: Yarn 1 always; pnpm inside a workspace (open
  question 9). Yarn 2 and 3 are not covered at all until probed.
- pip: only requirements by name are covered. A local folder, an archive, a URL, an
  editable install, and a requirement file that contains one of them are "could not be
  checked" (open question 8); so is a pip configuration that adds such things by itself.
- Composer 2.9 and later refuses a version with known advisories before hiveguard sees a
  tree; `add composer` then reports Composer's refusal, not findings of its own. A
  global Composer setting that can change resolution stops the run.
- `add go` does not look at the Go toolchain itself (the standard library); the output
  says so.
- `uv pip install`, `yarn global add`, `composer global require` are not covered.
- Between the check and the install the manager resolves again; a release published in
  those seconds can change the tree. Closing this needs installing from the checked
  lockfile, which is a different product.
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
- **Yarn 2 and 3** are "could not be checked" until a probe has run them; **`-W`** is
  accepted for Yarn 1 only.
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
