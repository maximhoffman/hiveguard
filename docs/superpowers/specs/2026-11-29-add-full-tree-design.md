# `hiveguard add`: full dependency tree for cargo, go and gem — design

Status: technical design resolved for cargo, go and gem; composer deferred; six product
questions open (section 9, each with a recommendation — the plan is written for the
recommended answers and says what changes otherwise); tasks in
`docs/superpowers/plans/2026-11-29-add-full-tree-plan.md`
Date: 2026-11-29
Baseline: hiveguard `main` at `2ffa7b3` (1.9.1) plus the uncommitted dependency-origin
build in worktree `report-dependency-origin`. Nothing here touches the files of that build
except `README.md` / `CHANGELOG.md`, which are scheduled after it is committed.

## Answer first

Three of the four coarse managers can get a real tree check now, each with a resolution
step that was run on this machine and observed to execute nothing from the candidate:

- **cargo** — a throwaway manifest in a temp folder and `cargo generate-lockfile`; only the
  registry index is read. Because the tree `cargo install` builds depends on the cargo
  version and on `--locked` (section 2), the check scans **two** trees and takes the worse
  result: the fresh resolution and the lockfile the crate was published with.
- **go** — `go get pkg@version` in a throwaway module with its own module cache; source
  archives are downloaded and unpacked there (nothing is compiled or run) and the folder is
  deleted afterwards.
- **gem** — `gem install --explain` with the user's own arguments: RubyGems itself lists
  what it would install and installs nothing.

**composer is deferred**: PHP is not installed here, so nothing could be run; `hiveguard add
composer` has no install step today; and a Composer package is added to a project, where
resolving the bare package gives a materially different answer than resolving it in the
project. It keeps today's top-level check, now with an honest statement.

The more important finding is not per manager. **Today a failed check prints "clean".**
During this session the OSV service answered HTTP 403 to this machine several times; the
scanner then exits 127 with an empty result list and `hiveguard add` prints `✓ clean per
OSV` and installs. The top-level check does the same on a 403 (`✓ no OSV records`). This
affects npm and pip too. The design therefore introduces one rule for every manager: the
command says *what was actually checked* — the whole tree, only the named package, or
nothing — and "nothing" is never reported as clean. That rule is the critical core
(section 5).

## 1. Problem

`hiveguard add <manager> <package>` resolves what would be installed without installing,
scans it, and only then installs. For npm and pip the whole tree is resolved; for gem,
cargo, go and composer only the name the user typed is looked up (README, "Limitations").
A malicious or vulnerable package below the top level passes.

## 2. Facts

### Verified by running (this machine, 2026-11-29)

Tools: cargo 1.99.1, go 1.27.3, RubyGems 3.0.3.1 / Bundler 1.17.2 on the system Ruby
2.6.10, osv-scanner 2.7.0, `/bin/bash` 3.2.57. PHP is absent (the `composer` alias points
at a `.phar` with no interpreter).

**Scanner and OSV service**

- osv-scanner exit codes: 0 clean, 1 findings, **127** on an unreadable lockfile, a missing
  file, *and on a failed request to the OSV service*, **128** when the lockfile holds no
  packages. On 127 from a refused request it still prints valid JSON on stdout —
  `{"results": []}`, or with `--all-packages` the full package list with zero findings each
  (fixture `tests/fixtures/add-tree/osv-failed-403.json`). The current code
  (`2>/dev/null || true`, empty-string fallback) reads that as clean.
- The OSV service returned 403 intermittently to both `/v1/querybatch` (used by the
  scanner) and `/v1/query` (used by the top-level check), with an HTML body. `curl -s`
  exits 0 on it; the current `jq … || echo 0` turns the HTML into "no OSV records".
- `--all-packages` lists every scanned package (name, version, ecosystem), with or without
  findings. Two `-L` lockfiles in one run give two `results[]` entries keyed by
  `source.path`.
- The scanner reads `Cargo.lock` (53 packages for ripgrep), a `go.mod` produced by `go get`
  and a **minimal hand-written `Gemfile.lock`** (a `GEM` / `specs:` block with one
  `name (version)` line per gem; a platform suffix such as `1.19.7-arm64-darwin` is reduced
  to the version). Findings on a Cargo lock: `time 0.1.45` → RUSTSEC-2020-0071,
  max_severity 6.2 (fixture `osv-cargo-time.json`; obtained with the scanner's offline
  database, because the online service was refusing).
- The top-level API query matches **module** names only for Go: `golang.org/x/text/language`
  answers `{}`. Today's code also sends the version suffix as part of the name
  (`pkg@latest`, `crate@1.2`, `gem:1.2`), which can never match — for those forms the
  top-level check has always answered "no records".

**cargo**

- A temp package whose only dependency is the crate, plus `cargo generate-lockfile`,
  resolves the tree of a binary-only crate (ripgrep) with exit 0. With an isolated
  `CARGO_HOME`: only the registry index cache appeared (3.4 MB), **0 `.crate` files, no
  sources, no `target/`**. Nonexistent crate → exit 101, no lockfile.
- Optional features change the tree: default 53 packages, with `features = ["pcre2"]` 60
  (adds `pcre2`, `pcre2-sys`).
- The crate's **published** lockfile can be read without unpacking:
  `https://static.crates.io/crates/<name>/<name>-<version>.crate` is a gzip tar;
  `tar -tzf` lists it, `tar -xzOf … <name>-<version>/Cargo.lock` prints the one member.
  A library crate (libc) has no such member — `tar` says so and exits 1.
- **The two trees differ materially**: for ripgrep 14.1.0 the published lockfile and the
  fresh resolution share 4 of 54 package versions.
- The installed cargo's manual: "By default, the Cargo.lock file that is included with the
  package will be ignored … The `--locked` flag can be used to force Cargo to use the
  packaged Cargo.lock".
- The scanner also looks up the temp package itself by name on crates.io
  (`hiveguard-resolve 0.0.0` appears in the package list) — it has to be excluded.

**go**

- In a temp module, `go get pkg@version` with `GOMODCACHE` pointing into the temp folder,
  `GOFLAGS=-modcacherw`, `GOTOOLCHAIN=local`, `GOWORK=off`: exit 0, `go.mod` lists every
  module (all marked `// indirect`), the module archives are downloaded **and unpacked**
  into that cache (3 archives, 16–24 MB for the two samples), no binary is produced, the
  user's real module cache is untouched, and `rm -rf` works because of `-modcacherw`.
- For both samples (`rsc.io/quote@v1.5.2`, `golang.org/x/tools/cmd/stringer@v0.24.0`) the
  modules in `go.mod` equal the modules that provide the compiled packages
  (`go list -deps`); `go list -m all` is larger (9 vs 3) — it is the wrong list to scan.
- Nonexistent module → exit 1 after a `git ls-remote` attempt.
- `go help install`: with a version suffix, `go install` ignores the current folder's
  `go.mod` and refuses a target whose own `go.mod` has `replace` / `exclude` directives —
  so the temp module's minimal-version selection is the selection the install will use.
  Without a suffix, `go install` uses the *current project's* `go.mod`.
- `go help get`: "'go get' is dedicated to adjusting dependencies in go.mod" — it no
  longer builds.

**gem**

- `gem install --explain <gem> [-v X]` exits 0 and prints `Gems to install:` followed by
  one `  name-version` line per gem, dependencies first; with an isolated empty `GEM_HOME`
  nothing was written there. Unknown gem → exit 2. sinatra 2.0.0 → 6 gems.
- It is **slow on the system RubyGems**: sinatra took over a minute, nokogiri more than
  four. The real install pays the same cost.
- **Bundler is not a substitute.** `bundle lock` for a bare `gem "nokogiri"` resolved
  nokogiri **1.13.10** + mini_portile2 + racc; `gem install --explain nokogiri` on the same
  machine resolved nokogiri **1.19.7** + racc. A Bundler-made lockfile would describe a
  tree that `gem install` does not install.
- The line format is ambiguous: `http-2-1.3.0` is the gem `http-2`; a platform gem prints
  `name-version-cpu-os[-osversion]`, e.g. `sorbet-static-0.5.11000-universal-darwin-20`.
  No rule that picks one reading is right for both.

**bash**

- A bounded-run helper (background process, one-second poll, kill on deadline, exit 124)
  works under bash 3.2 without `timeout`. Kill the parent before its children — the other
  order lets the parent run on for a moment.

### From documentation, not run

- RubyGems `master` (`lib/rubygems/commands/install_command.rb`, fetched 2026-11-29):
  with `--explain` the command prints `full_name` of each request and takes the `else`
  branch that installs only when the option is absent. `Gem::Platform#to_s` joins
  cpu, os and an optional os version with `-` (the version is digits for darwin, a word
  for linux). **Not run on a current RubyGems** — only on 3.0.3.1.
- The current online page for `cargo install` (as quoted by the fetch agent) says cargo
  *uses* the packaged `Cargo.lock` by default and that `--locked` "does not currently
  change dependency resolution". This **contradicts the installed 1.99.1 manual**. Which
  tree is built therefore depends on the cargo version; the design does not need to know.
- Composer (`getcomposer.org/doc/03-cli.md`, `articles/plugins.md`, `articles/scripts.md`):
  `--no-install` "does not run the install step after updating the composer.lock file";
  `--no-plugins` "disables plugins"; `--no-scripts` skips scripts of the root
  `composer.json`; "only scripts defined in the root package's composer.json are executed";
  globally installed plugins "are loaded before local project plugins". The pages do not
  state that `--no-install` downloads nothing. **Nothing was run.**

## 3. Design

### 3.1 Three outcomes, always stated

Every run ends in exactly one coverage state, printed on its own line before the verdict:

| State | When | Line |
|---|---|---|
| tree | the tree was resolved, the scanner answered, and the sanity gate of 3.2 passed | dim: `tree checked: 53 packages (cargo, resolved without installing)` |
| top-level only | the tree could not be resolved or scanned, but the lookup of the named package answered | yellow: `⚠ only the top-level package 'X' was checked, NOT its dependencies — <reason>` |
| not checked | neither answered, or the request cannot be checked at all | red: `✖ NOT CHECKED — <reason>` |

Reasons are one line and concrete: `cargo is not installed`, `cargo could not resolve the
tree (exit 101): no matching package named …`, `resolving took longer than 300s`,
`the scanner could not reach OSV (exit 127): … 403 Forbidden`, `'--git' installs are not
covered`, `composer trees are not supported yet`.

Verdict (the existing clean / warn / block policy is unchanged for findings):

- **tree** → clean / warn / block from the findings, as today.
- **tree with a note** (3.3: a part of the tree is known to be missing) → the same, but
  never better than warn, and the note is printed in yellow.
- **top-level only** → never better than warn; a MAL record still blocks. Install proceeds
  (as coarse mode does today), now with the statement above.
- **not checked** → the install stops with exit 1 and
  `Install cancelled: nothing was verified. Override deliberately with --force`
  (open question 1 — today this case installs).

`--check-only` exits 0 for tree and top-level-only, 1 for block and not-checked, as the
install path would.

### 3.2 The scan gate (all managers, npm and pip included)

The scanner runs with `--all-packages`, stdout and stderr captured to files (stderr is
never discarded). The result counts as an answer only if **all** hold:

1. exit code is 0 or 1;
2. stdout parses as JSON with a `results` array;
3. for every lockfile handed over, the number of distinct `name@version` the scanner lists
   for that path is at least the minimum the resolver declared (cargo: registry entries of
   the lockfile; go: `require`d modules; gem: gems on the explain list; npm/pip: 1);
4. the package the user asked for is among the listed packages (cargo, go, gem; skipped
   for npm/pip in this version).

Anything else is "the scanner could not check the tree", with the exit code and the first
error line of stderr as the reason — and the run degrades to the top-level lookup.
Finding counts take only packages that have vulnerabilities (with `--all-packages` the
list also holds clean ones). The temp root package of the cargo manifest and Go's
`stdlib` entry are excluded from counts and findings (question 3).

The top-level lookup is hardened the same way: `curl -f` with a time limit, HTTP status
and JSON validity checked, the version suffix stripped from the name, and for Go every
path prefix of the target down to three segments queried (the module is one of them). A
failed lookup is "not checked", not "no records".

### 3.3 Per manager

**cargo** (`hiveguard add cargo ripgrep`, `ripgrep@14.1.0`, `--version`, `--features`)

1. Temp folder: an empty `src/lib.rs` and a manifest for a package named
   `hiveguard-resolve` (`publish = false`) with the crate as its only dependency. Name,
   version requirement and feature names are validated against a fixed character set
   before they are written into the manifest; anything else → not resolvable. A bare
   `MAJOR.MINOR.PATCH` becomes `=X` (cargo install's rule); `--features` / `-F` and
   `--no-default-features` are carried into the dependency entry.
2. `cargo generate-lockfile --manifest-path …` under the time limit. Uses the user's own
   cargo home: the registry index cache there is refreshed, as by any cargo command.
3. The published lockfile: resolved version read from the fresh lockfile, the `.crate`
   downloaded into the temp folder, listed, and — if it has `<name>-<version>/Cargo.lock` —
   that one member extracted to a file. The archive is never unpacked.
4. Both lockfiles go to one scan; the verdict is the worse of the two. Coverage line:
   `tree checked: 52 packages freshly resolved + 53 from the crate's published lockfile`.

   | Published lockfile | Result |
   |---|---|
   | read | both trees scanned |
   | archive read, no lockfile inside | fresh tree is exact — no note |
   | download or listing failed | fresh tree scanned + note: `the crate's published lockfile could not be read; with --locked (or a cargo that uses it by default) other versions are installed` |

   `--all-features` → fresh tree + note `dependencies of optional features are not
   covered`. `--git`, `--path`, `--registry`, `--index` → not checked (`'--git' installs are
   not covered`): the name lookup is meaningless for a crate that is not from crates.io.

**go** (`hiveguard add go golang.org/x/tools/gopls@latest`)

1. The target must carry a version suffix. Without one, `go install` builds from the
   current project's `go.mod`, which `hiveguard scan` covers — top-level only, reason
   `no @version: the tree comes from the current project's go.mod`.
2. Temp module (`go mod init hiveguard.invalid/resolve`), then `go get <target>` with
   `GOMODCACHE=<temp>/modcache`, `GOFLAGS=-modcacherw`, `GOTOOLCHAIN=local`, `GOWORK=off`,
   under the time limit. Proxy, private-module and checksum settings stay the user's.
3. `go list -deps` on the target gives the modules that are actually compiled; the gate's
   "asked-for package" check uses the module that provides the target, and the minimum
   count is the size of that list.
4. The temp `go.mod` goes to the scanner. The temp folder is deleted on exit
   (`chmod -R u+w` first, in case the cache flag did not apply).

`GOTOOLCHAIN=local` is deliberate: a target that needs a newer Go than the installed one
fails to resolve (→ top-level only, with go's own message) instead of downloading and
running another Go toolchain during the check.

**gem** (`hiveguard add gem nokogiri`, `nokogiri:1.16.0`, `-v`, `--pre`, `--source`)

1. `gem install --explain <package> <the user's extra arguments>` under the time limit, in
   the user's real gem environment: the list is **what this install would add** — gems
   already installed that satisfy a dependency are not on it (question 4).
2. Every reading of each line becomes a lockfile entry: for each `-`-separated segment
   after the first that starts with a digit, one `name (version)` pair. `http-2-1.3.0`
   gives `http 2` and `http-2 1.3.0`; a platform gem gives the true pair plus a pair that
   does not exist. The extra pairs can only add findings, never hide one. A line with no
   reading at all makes the resolution fail (→ top-level only).
3. The pairs are written as a minimal `Gemfile.lock` in the temp folder and scanned.
   Minimum count = number of explain lines; the asked-for name must be listed.
4. An empty list (`Gems to install:` and nothing — everything already installed) is a
   valid tree of zero packages: coverage line `nothing new would be installed`, verdict
   clean, no scan.

A package argument that is a path or ends in `.gem` → not checked (`local .gem files are
not covered`).

**composer — deferred.** Stays on the top-level lookup with the reason
`composer trees are not supported yet`. See section 6.

### 3.4 Where resolution runs: bare package, not the project

npm and pip resolve the bare package in a temp folder, not in the context of the current
project. For cargo, go (with a version suffix) and gem that is not a simplification but
the exact semantics of the install: `cargo install`, `go install pkg@v` and `gem install`
install a tool for the user and ignore the project in the current folder. The one place
where project context would give a materially better answer is **composer** (and
`go install` without a suffix): there the package joins a project and its versions depend
on what the project already pins. That is the main reason composer is not squeezed into
this version.

### 3.5 Time limit

Every resolution and the scan run under a limit (default 300 s, `HIVEGUARD_ADD_TIMEOUT`).
Before a resolution starts the command prints
`resolving the dependency tree without installing (gem; can take a few minutes)…`.
On the deadline the process is killed and the run degrades with the reason
`resolving took longer than 300s`.

### 3.6 What does not change

The findings policy (MAL → stop, critical → stop unless `--force`, others → warn), the
install commands, the bumblebee layer at install time, `--force`, `--check-only`, the
resolution commands of npm, pnpm, yarn, bun, pip and uv. No new Homebrew dependency: every
tool used is either the manager the user asked for or already required (`jq`,
`osv-scanner`, system `curl`, `tar`, `awk`).

## 4. What is downloaded, what can execute

| Manager | Downloaded | Written outside the temp folder | Can candidate code execute? | Basis |
|---|---|---|---|---|
| cargo | registry index entries; one `.crate` archive of the named crate (not unpacked) | index cache in the user's cargo home | No: no build script, proc-macro or compile step runs at resolution; the archive is only listed and one text member printed | run (isolated cargo home: 0 crates, no `target/`) |
| go | `go.mod` files and source archives of the whole tree, unpacked into the temp module cache | nothing (cache redirected; build cache untouched — no compile) | No: Go has no install hooks; `go get` does not build; no toolchain switch | run + `go help get` |
| gem | index / spec metadata | RubyGems' own spec cache | No: `--explain` takes the non-installing branch; no gem is fetched, no extension built | run on RubyGems 3.0.3.1; current source read, not run |
| composer | — | — | not established | documentation only |

In every case the user's own configuration can run the user's own programs (a cargo
credential helper, git for a Go module fetched directly, a RubyGems source). That is not
candidate code.

## 5. Critical core

A silent error here lets an install through as "checked" when its tree was not. Three
places, reviewed by Fable:

1. **The scan gate and the coverage decision** (3.1, 3.2): the only code allowed to say
   "tree checked" or "clean". Every path that is not a positively confirmed answer must
   land in top-level-only or not-checked.
2. **The gem readings** (3.3 gem, step 2): the transfer of explain lines into lockfile
   entries. A reading rule that drops the true pair hides a finding.
3. **The cargo lockfile states** (3.3 cargo, table): telling "the crate has no published
   lockfile" from "the published lockfile could not be read".

The manifest writing, the go environment, the wording and the tests are ordinary.

## 6. Deferred and out of scope

- **composer**: no way to run it here; resolving safely needs `--no-install --no-scripts
  --no-plugins` in a temp folder with global plugins and config neutralised — documented,
  not observed; the bare-package answer differs from the in-project answer; and
  `hiveguard add composer` has no install step at all today (it checks, then prints
  "don't know how to install"). A separate small design once question 5 is answered.
- `go install` without a version suffix, cargo `--git` / `--path` / other registries,
  local `.gem` files.
- Falling back to the scanner's offline database when the online service refuses
  (question 6).
- Showing which of the two cargo trees a finding belongs to; the dependency chain of a
  finding.

## 7. Found on the way (not part of this feature's scope, need an owner)

- **Refused or failed OSV requests are reported as clean today**, for every manager and
  for `hiveguard scan` (`bin/deps-audit` also discards stderr and the exit code). The gate
  of 3.2 fixes `add`; `scan` is not touched by this plan.
- **The pip and uv paths can execute candidate code during the check.** To learn the
  dependencies of a package that ships only a source archive, pip builds its metadata,
  which runs the package's build backend; `pip install --dry-run` and `uv pip compile` do
  this too. Known pip behaviour, **not re-verified in this session**. It contradicts the
  promise of the command and deserves its own fix (trying wheels-only first).
- The header comment of `bin/safe-add` says bumblebee kicks in on cargo at install; the
  guard only suggests `cargo audit`.

## 8. Not verified

- Findings on a Go module list and on a gem list through the **online** service, and the
  shape of Go's `stdlib` entry: the service refused (403) and the offline Go database
  could not be fetched. The gem list was verified with the offline database; the code that
  reads findings is ecosystem-independent. Tests use a stub scanner.
- `gem install --explain` on a current RubyGems (output format, speed, platform suffix in
  practice) — source read, not run.
- Which lockfile current cargo releases use by default (documentation and the installed
  manual disagree). The two-tree scan makes the answer irrelevant.
- Whether `go get` loads imports behind non-default build tags (matters only for
  `go install -tags …`).
- Everything about composer.
- `osv-scanner` exit codes other than 0 / 1 / 127 / 128.

## 9. Open product questions

1. **When nothing could be checked (no answer from OSV at all), should the install
   stop?** Today it installs after a warning — and, because of the bug above, usually
   without even the warning. Recommendation: **stop, with an explicit override** — the
   command exists to not install unchecked things; a run with no network should not be the
   one case where it does. Cost if wrong: an extra `--force` when OSV is down.
2. **When only the named package could be checked, should the install go ahead by
   itself?** Recommendation: **yes, with the yellow statement** — this is today's behaviour
   for these managers, and stopping would make the command unusable on a machine without
   the tool's resolver. Cost if wrong: a deep malicious dependency passes exactly as it
   does today, but now the user was told the tree was not checked.
3. **Known advisories of the installed Go itself.** A Go tool is built with the Go on the
   machine, so the scanner also reports the standard library of the local Go. Should an
   outdated local Go block or warn every `add go`? Recommendation: **no — one dim line
   ("your Go toolchain has N known advisories — update Go"), no effect on the verdict**;
   the package being added is not the cause. Cost if wrong: a tool built with a vulnerable
   standard library installs without a stop.
4. **For gems: check what the install would add, or the whole tree including gems already
   on the machine?** Recommendation: **what it would add** — it is exactly what RubyGems
   will download and run, in the same environment; the alternative needs an isolated
   environment whose answer differs from the real install. Cost if wrong: an
   already-installed vulnerable gem that the new one will use is not mentioned.
5. **composer: add an install step and a tree check later, or drop it from the list?**
   Recommendation: **keep it as an honest top-level-only check now, design it separately**
   with PHP available. Dropping it would remove a check some users may rely on.
6. **When the online service refuses, retry with the scanner's downloadable database?**
   Recommendation: **later, separately** — it worked for Rust and Ruby in this session and
   failed for Go from the same network; it needs a cache location, a freshness rule and
   sizes measured for npm. Until then the answer is the "not checked" stop of question 1.
