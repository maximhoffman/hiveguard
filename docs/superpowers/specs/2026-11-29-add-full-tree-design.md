# `hiveguard add`: the whole dependency tree for every manager — design

Status: second version, rewritten 2026-12-01 after the audit of 2026-11-30 and the
maintainer's decisions. Technical design resolved; ten facts about third-party tools are
marked **to verify by probe** (section 9) and are the first wave of the plan; six product
questions are open (section 11), each with a recommendation the plan is written for.
Tasks: `docs/superpowers/plans/2026-11-29-add-full-tree-plan.md`.
Baseline: branch `worktree-report-dependency-origin` at `3aef8ca` (the dependency-origin
build is committed; nothing in this design touches its files except `README.md` and
`CHANGELOG.md`).

## 0. What changed since the first version, and why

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

The gate and the outcome decision are the critical core (section 8): they are the only
code allowed to print the word "clean". Everything else can fail only in the safe
direction, because the gate cross-checks what the resolvers hand over.

What is not solved by this build and is said in the output instead of being hidden:
npm-family and pip trees are still resolved outside the project in the current folder
(question 5); gem and pip report what the install would add, not packages already on the
machine (question 2).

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
- **Allowlist** (npm family, uv, cargo, go, Composer — where the check has to run in a
  throwaway folder or write a manifest): every argument is either a package spec in a form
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
    tree checked: <N> packages (<manager>)
      <TAG>  <name>@<version>   <advisory ids>            one row per package with findings
    already in your project and unchanged by this add: <n> packages with known vulnerabilities — not counted here, see: hiveguard scan
    your Go toolchain has <n> known advisories — update Go (not counted here)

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
3. for every lockfile (baselines included) the scanner lists at least the declared minimum
   of distinct `name@version` under that `source.path` (paths compared after `pwd -P`; a
   minimum below 1 is an internal error and fails the gate);
4. every required name is listed (compared with the resolver's folding rule);
5. stderr contains no extraction or query error line (`Error during`, `failed to query`,
   `client error`, `rpc error`) — *to verify by probe (V5) that a normal run prints none*;
6. exit code and content agree: exit 1 has at least one package with findings, exit 0 has
   none.

Anything else is "could not be checked" with the reason from 2.4 (after the retries of
2.5 where they apply).

**New versus already in the project.** With a baseline, a package counts toward the
outcome if its `name@version` is listed for the new lockfile and **not** for the baseline —
both lists taken from the scanner's own output, so no version normalisation is written by
hand. Findings on packages present in both are counted into the one "already in your
project" line (question 1). Without a baseline every package counts.

The verdict code reads a filtered copy of the accepted JSON: skipped names removed,
packages outside the "new" set removed, only packages with findings kept. Counting and
policy are today's.

Facts this rests on — observed 2026-11-29/30: exit codes 0 / 1 / 127 / 128; on a refused
request the scanner exits 127 and still prints valid JSON, with `--all-packages` the full
list with zero findings (fixture `osv-failed-403.json`); two `-L` give two `results[]`
entries keyed by `source.path`; the scanner reads `Cargo.lock`, a `go.mod`, a minimal
hand-written `Gemfile.lock` and a `composer.lock` (5 packages, 18 advisories, two of the
packages transitive — Docker probe 2).

## 4. Where the tree is resolved

| Manager | Where | Why this is the tree that gets installed |
|---|---|---|
| cargo, `go` with a version, gem, uv | empty throwaway folder / the manager's own dry run | these install a tool for the user and ignore the project in the current folder |
| Composer, `go` without a version — inside a project | a throwaway **copy** of the project's manifest and lockfile | the project's existing constraints decide the versions (probe 4) |
| Composer, `go` without a version — outside a project | an empty throwaway project | the manager picks the newest mutually compatible versions, which is what installing there does; the output says so |
| pip | the Python the install will use (`pip install --dry-run`) | same environment, same command |
| npm, pnpm, yarn, bun | npm in an empty throwaway folder | **not** the project's tree when the install goes into a project — unchanged from today, stated in the output, question 5 |

"Inside a project" means: `composer.json` in the current folder (Composer); `go env GOMOD`
prints a `go.mod` path (Go — *V6*).

hiveguard never picks a version. Every version in a checked tree was chosen by the
manager's resolver.

## 5. Per manager

For each: the commands, what is written where, what can execute, how the tree becomes the
list for the scanner, and how failures map to the outcomes. "→ NOT CHECKED" always means
the stop of 2.1 with the quoted reason.

### 5.1 npm, pnpm, yarn, bun

- **Arguments.** Specs: `name`, `name@range`, `@scope/name[@range]`. Anything else (`git+…`,
  URLs, `file:`, paths, `user/repo`, `alias@npm:…`) → NOT CHECKED, "not a registry
  package". Flags dropped from the resolution (no effect on the tree): `-g --global -D
  --save-dev -E --save-exact -S --save -P --save-prod -O --save-optional --save-peer
  --no-save`. Flags carried into the resolution: `--registry <url>` / `--registry=<url>`,
  `--legacy-peer-deps`. Others → NOT CHECKED.
- **Commands** (cwd = `$TMP/node`):
  `npm init -y`, then
  `npm install <all specs> <carried flags> --package-lock-only --ignore-scripts --no-audit --no-fund`.
  This is today's command (README), now with every spec. *V4: several specs and
  `--registry` in one `--package-lock-only` run.*
- **Written:** `package.json`, `package-lock.json` in the temp folder; npm's own cache.
  **Executed:** no lifecycle scripts (`--ignore-scripts`); no package is unpacked.
- **List:** the `package-lock.json` itself. Minimum = distinct `name@version` over the
  lock's `packages` entries (key not `""`, not `link: true`), computed with `jq`.
  Required names = the spec names. *V4: that this count equals what the scanner lists on
  two real trees; if it does not, the minimum becomes the number of specs and the plan's
  probe table says so.*
- **Failures:** npm missing → `npm is not installed` (pnpm / yarn / bun are resolved by
  npm, as today; the install needs the named manager). Non-zero exit or no lockfile →
  `npm could not resolve the tree (exit N): <first "npm error" line>`.
- **Where line:** `resolved by npm in an empty project — not inside the project in this
  folder; <manager> may choose other versions there`.
- **Install:** `npm install <args>` / `pnpm add <args>` / `yarn add <args>` /
  `bun add <args>`, the user's arguments unchanged.

### 5.2 pip

- **Arguments:** all passed through (form 1 of 2.3). One refusal: `--no-binary` → NOT
  CHECKED, `'--no-binary' builds packages from source, which runs their code before it
  can be checked`.
- **Command:**
  `python3 -m pip install <args> --only-binary=:all: --dry-run --quiet --report $TMP/pip/report.json`
- **What `--only-binary=:all:` is for.** Probe P06: today's dry run **ran a test package's
  `setup.py`**. pip has to build a source-only package to learn its dependencies; there is
  no way to read them without running its build code. With prebuilt packages only, pip
  reads metadata from the wheel and builds nothing. *V1: re-run P06's fixture with the
  switch — the marker must not appear; record the exit code and message for a source-only
  package.*
- **Achievable:** no candidate code runs during the check; every package in the checked
  tree is a prebuilt one. **Not achievable:** checking a tree that contains a package
  published only as source — that run is NOT CHECKED:
  `pip could not resolve the tree from prebuilt packages only (exit N): <last ERROR line>`
  with the hint `a package that exists only as source cannot be checked without running
  its build code`. pip's message for this case is the same as for a misspelt name; the
  hint covers both.
- **Written:** the report in the temp folder; pip's own download cache (wheels are
  fetched to read their metadata when the index does not serve it separately).
  **Executed:** nothing from the candidates (*V1*).
- **List:** `jq -r '.install[] | .metadata | "\(.name)==\(.version)"'` → `requirements.txt`
  in the temp folder (today's transfer). Minimum = number of `install` entries. An entry
  with `is_direct: true` (a URL or a file given on the command line) → NOT CHECKED,
  `'<name>' is installed from a URL or file, not from the package index`. No required
  names (pip normalises and may satisfy the named package from the environment). *V2:
  field names, the empty list, several packages and `-r`.*
- **Empty list** → 2.6, `nothing new would be installed (pip): everything named is
  already present in this Python`.
- **Where line:** `this is what the install would add to this Python; packages already
  there are not re-checked`.
- **Install:** `python3 -m pip install <args> --only-binary=:all:` — the checked command
  without the dry run. Without the switch the real install could choose a newer release
  that exists only as source and build it: an unchecked version, after a "clean" line.
  Under `--allow-unchecked` the install is the plain `python3 -m pip install <args>`.
  (Question 6.)

### 5.3 uv

- **Arguments:** exactly one package spec (`uv tool install` takes one); `--with <pkg>`
  (repeatable) is carried; anything else → NOT CHECKED.
- **Command:** the package and every `--with` value, one per line, on stdin of
  `uv pip compile - -o $TMP/uv/requirements.txt --quiet <no-build switch>`.
  *V3: the name of uv's no-build switch for `pip compile` and for `tool install`, and that
  P06's marker does not appear with it. If uv has no such switch, `add uv` cannot honour
  "no candidate code during the check" and the design goes back to the maintainer.*
- **Written:** the requirements file; uv's cache. **Executed:** nothing from candidates
  (*V3*).
- **List:** the compiled `requirements.txt` (pinned `name==version` lines). Minimum =
  number of such lines. No required names.
- **Failures:** as pip, with uv's message.
- **Where line:** `resolved by uv for the default Python; the tool's own environment may
  differ`.
- **Install:** `uv tool install <args> <no-build switch>`; plain under `--allow-unchecked`.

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
- **Where line:** `this is what the install would add; gems already on this machine are
  not re-checked`.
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
The output says so (question 4).

- **Failures:** go missing → `go is not installed`; non-zero exit →
  `go could not resolve the tree (exit N): <first "go: " line that is not a download line>`.
- **Where lines:** A `resolved in an empty module at the version you named`; B `resolved
  with this project's go.mod, in a throwaway copy — the tool is built with your project's
  versions`; C `no version given and no go.mod in this folder: checked <target>@latest in
  an empty module — that is what will be installed`.
- **Install:** `go install <args>`; in mode C each target gets `@latest`.
- **Go's own advisories.** The scanner also reports the standard library; those findings
  are excluded from the outcome and reported in the dim line of 2.4 (question 3).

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
- **Throwaway project** `$TMP/composer/proj/`:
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
  packages the project already had go to the "already in your project" line (question 1).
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
| npm family | registry metadata | npm's cache | no (`--ignore-scripts`, lock only) | today's behaviour; V4 |
| pip | metadata, wheels when needed for metadata | pip's cache | no with `--only-binary=:all:` | **to verify V1** (without the switch: yes, probe P06) |
| uv | the same | uv's cache | no with the no-build switch | **to verify V3** (without: yes, P06) |
| gem | spec metadata | RubyGems' spec cache | no | run on 3.0.3.1; current version V7 |
| cargo | index entries; one `.crate` per crate, listed, never unpacked | index cache in cargo home | no | run 2026-11-29 |
| go | `go.mod` files and source archives into the temp module cache | nothing | no — Go has no install hooks, nothing is built | run 2026-11-29 (mode A); mode B V6 |
| Composer | package metadata | nothing | no — scripts and plugins off, empty home | Docker probes 1, 3; exact line V8 |

The user's own configuration can run the user's own programs (a cargo credential helper,
git for a Go module, an npm registry setting). That is not candidate code.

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
| `add composer` checks, then says it cannot install | P17 | 5.7 |
| `--check-only` exits 0 for "not checked" | audit A12 | 2.2 |

## 8. Critical core

A silent error in these places makes `add` print "clean" about something that was not
checked or is vulnerable. They get the Fable review seats.

- **A — the gate** (section 3): acceptance rules 1–6, the retry classification, the
  new-versus-baseline split and the filtered copy the verdict reads.
- **B — the outcome decision** (2.1, 2.2): the single place that turns "resolver result +
  gate result + flags" into an outcome line, an exit code and the decision to install;
  in particular that `--force` cannot unlock an unchecked run, `--allow-unchecked` cannot
  unlock a finding, and no path reaches the install without passing through it.
- **C — the three transfers hiveguard writes itself**, where the tree is not handed to the
  scanner as the manager produced it: the gem readings (5.4), the Go module list of mode B
  (5.6), the three states of the published cargo lockfile (5.5).

Everything else — argument tables, the commands, the wording — fails toward "could not be
checked" when wrong, because the gate checks counts and names independently of the
resolver. It is ordinary work with ordinary review.

## 9. Facts: what is backed, what is to verify by probe

Backed by runs recorded in this repository: every statement in sections 3 and 5 that
cites a probe (`docs/audit/2026-11-30-probe-results.md`,
`docs/audit/2026-11-30-composer-docker-probes.md`) or the first design session of
2026-11-29 (cargo, go mode A, gem on RubyGems 3.0.3.1, the scanner's exit codes and
lockfile formats, the bounded-run helper).

**To verify by probe** — written from knowledge of the tools, not from a run. Each is a
task of the plan's first wave; no implementation task that depends on one starts before
its result is recorded.

| Id | Claim | If the probe says otherwise |
|---|---|---|
| V1 | `pip install … --only-binary=:all: --dry-run --report` runs no package build code; a source-only package fails with a non-zero exit | pip cannot be checked without running code → design returns to the maintainer |
| V2 | the pip report has `install[].metadata.name/version` and `is_direct`; `install` is empty when everything is satisfied; several packages and `-r` are honoured | adjust the transfer; an unusable report → NOT CHECKED |
| V3 | uv has a no-build switch for `uv pip compile` and for `uv tool install`, and with it P06's marker does not appear | as V1, for uv |
| V4 | `npm install a b --package-lock-only` resolves several specs and honours `--registry`; the `jq` count over `packages` equals the scanner's `--all-packages` count on two real trees | minimum = number of specs |
| V5 | scanner: normal stderr holds none of the gate's error patterns; behaviour when one of two `-L` files is unreadable; `--all-packages` on `composer.lock` lists all packages including `packages-dev`; a synthetic `go.mod` is read; the origin of the `stdlib` version; two lockfiles with the same file name in different folders | adjust rule 5 / the list format; an unreadable synthetic file → mode B scans the copied `go.mod` and filters to the module list |
| V6 | go: the mode B command, its exit codes and messages, nothing written to the copy; `go env GOMOD` / `GOWORK` outside a module; the refusal of `go install pkg` without a version outside a module | mode B redesigned from what is observed |
| V7 | gem: `--explain` with two gems; with an installed gem; format and exit codes on a current RubyGems | per-gem loop; adjust the readings rule only with a new fixture |
| V8 | Composer: the exact command of 5.7 on the probe-3 fixture leaves no marker; a copy without `vendor/` equals the full copy; several specs with `--dev`; `COMPOSER_CACHE_DIR` | copy more of the project, or run with the documented flags only |
| V9 | Composer ≥ 2.9 on a version with advisories: resolves, or refuses (exit code, text) | add the documented switch if one exists; else keep NOT CHECKED |
| V11 | the folders where Composer keeps its global `config.json` on macOS | the stop of 5.7 checks the observed locations |

## 10. Limits that remain (said in the output or the README, not hidden)

- npm, pnpm, yarn and bun are resolved by npm in an empty folder: a project's lockfile,
  `.npmrc` and the manager's own resolver are not used (question 5). `add pip` uses the
  `python3` on hiveguard's `PATH`, not an activated virtual environment (audit P16) — same
  follow-up.
- gem and pip list what the install would add; a package already on the machine that the
  new one will use is not looked up (question 2).
- Between the check and the install the manager resolves again; a release published in
  those seconds can change the tree. Closing this needs installing from the checked
  lockfile, which is a different product.
- Not covered, each a NOT CHECKED stop with its reason: git / URL / path / alias specs,
  cargo `--git` / `--path` / other registries / `--all-features`, local `.gem` files, pip
  `--no-binary`, Go workspaces and local `replace`, Composer `global`, private Composer
  repositories that need credentials (the empty Composer home has none).
- The scanner knows only published advisories; a finding without a severity score is never
  above a warning (audit A13, wave 4).
- The bumblebee layer at install time covers npm, pnpm and bun only (probe P18); the
  README sentence that promises more is corrected in this build, the coverage is not
  changed.
- Offline-database fallback when the service refuses: out (audit wave 2). `hiveguard scan`
  has the same fail-open defect in `bin/deps-audit`: out (audit wave 1.2).

## 11. Open questions for the maintainer

Each is written for a decision, with a recommendation. The plan assumes the
recommendations and says what changes otherwise.

1. **A PHP project already has a vulnerable package; you add an unrelated one. Should the
   old finding stop the add?** Checking in a copy of the project means the checked tree is
   the whole project after the add. If old findings count, any project with one critical
   package stops every `add` until you type `--force` — which then also waves through
   whatever the new package brings. Recommendation: **count only what this add brings or
   changes; show the rest in one line pointing to `hiveguard scan`.** Affects PHP users
   now, npm users once question 5 is done. Cost if wrong: an old critical finding is
   mentioned but does not stop an install that did not cause it.
2. **For gem and pip: check what the install would add, or everything the new package
   will use, including what is already on the machine?** The manager only tells us what it
   would add. Asking it to pretend the machine is empty gives a full tree, but of versions
   it will not actually use. Recommendation: **what it would add, with the line that says
   so.** Cost if wrong: an already-installed vulnerable package that the new one relies on
   is not mentioned (the daily scan does not see it either).
3. **An outdated Go on the machine has known advisories in its standard library. Should
   that stop or warn every `add go`?** Recommendation: **no — one dim line, not counted**;
   the package being added is not the cause. Cost if wrong: a tool built with a vulnerable
   standard library installs without a stop.
4. **`add go <package>` without a version.** Two halves.
   Outside a project Go itself refuses such an install, so there is nothing to imitate.
   Recommendation: **treat it as "the newest" (`@latest`), check that, install that, and
   say so** — it is what the user almost certainly meant and the version is still chosen by
   Go. Alternative: stop with a hint to add `@latest`.
   Inside a project today's command builds the tool with the project's versions and fails
   if the project does not already depend on it. Recommendation: **keep that meaning**
   (check with the project's versions, as you decided). Alternative: make it mean "add this
   package to the project", like Composer and npm — a different command (`go get`), a
   change to the project's manifest, and a larger build.
5. **npm, pnpm, yarn, bun (and pip in a virtual environment) are still checked outside
   your project** — the same gap this build closes for Composer and Go. Recommendation:
   **next build (audit item 3.4), with the "where" line telling the truth meanwhile.**
   Doing it now roughly doubles this build: four managers' own resolvers and their
   no-install switches have to be probed first. Cost of waiting: for a package added to an
   existing project the checked versions can differ from the installed ones.
6. **`add pip` will install prebuilt packages only.** That is the only way the check can
   avoid running a package's own build code, and the only way the install is guaranteed to
   take the versions that were checked. A package published only as source then needs
   `--allow-unchecked`. Recommendation: **yes.** Cost if wrong: an extra flag for the rare
   source-only package, on a path where the check could not have vouched for it anyway.

Decided without a question, say if you disagree: the override is spelled
`--allow-unchecked`; a refused request is retried twice before the run stops; an argument
the check does not understand stops the run rather than being passed through.
