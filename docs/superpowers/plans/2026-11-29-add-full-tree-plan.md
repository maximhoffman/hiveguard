# `hiveguard add`: full dependency tree for cargo, go and gem — implementation plan

Status: ready for execution once the maintainer has answered open questions 1–4 of the
design (the plan is written for the recommended answers; §1.3 says what changes otherwise)
Date: 2026-11-29
Design: `docs/superpowers/specs/2026-11-29-add-full-tree-design.md`
Fixtures (real tool output, captured in the design session): `tests/fixtures/add-tree/`

## Conventions

- `HG=/Users/mh/Projects/Develop/hiveguard/.claude/worktrees/report-dependency-origin`.
  Built-in Read/Edit/Write with absolute paths under `$HG` only; the shared Serena symbolic
  tools are bound to another checkout.
- **Another build (dependency origin) is uncommitted in this worktree.** It owns
  `bin/osv-daily`, `bin/doctor`, `tests/report-origin.test.sh`, `README.md`,
  `CHANGELOG.md`. Wave 1 of this plan touches none of them. T4 (README, CHANGELOG) starts
  only after that build is committed.
- **Parallel tasks never write the same file.** Each **Owns** list is exhaustive; an agent
  that needs a change elsewhere reports it instead of making it.
- **Agents never run git.** The orchestrator commits (§4).
- bash 3.2: no associative arrays, no namerefs, guarded empty arrays
  (`"${arr[@]+"${arr[@]}"}"`), no `timeout`. `set -euo pipefail` stays on in `bin/safe-add`.
- Tests: isolated `HOME=$(mktemp -d)`, stub tools first on `HIVEGUARD_TOOL_PATH`, **no
  network, no real cargo / go / gem / curl / osv-scanner**, always from a temp working
  directory. Tests never install anything.
- Live probes (§4) are run by the orchestrator, `--check-only` only, isolated `HOME`.
- Commit trailer: `Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>`.

## Facts the plan relies on

Verified by running (design §2): scanner exit codes 0 / 1 / 127 / 128 and its stdout on a
refused request; `--all-packages` and two `-L` in one run; the scanner reads a minimal
`Gemfile.lock`; `cargo generate-lockfile` on a temp manifest downloads no crate; the
published lockfile is readable with `tar -xzOf`; `go get` in a temp module with a
redirected cache; `gem install --explain` output and exit codes; the gem readings awk and
the bounded-run helper under `/bin/bash` 3.2.57 (both reproduced in §2).

Read, not run: RubyGems `master` explain branch; composer documentation.

Not verified: design §8. None of it is needed by the tests.

## 1. Design (resolved)

1. `bin/safe-add` keeps the flow; resolution for the three managers lives in a new sourced
   file `bin/add-resolve.sh` (ships automatically: the formula installs the whole `bin/`).
2. One coverage state per run — `tree` / `top` / `none` — decided only by the gate (§2.3).
3. Recommended answers assumed. If the maintainer decides otherwise:
   - Q1 "install anyway when nothing was checked": in §2.4 `none` sets `VERDICT=warn`
     instead of `block`, the cancel line is not printed; test section F expects rc 0.
   - Q2 "stop on top-level only": `top` sets `VERDICT=block` unless `--force`; test
     sections D, E expect rc 1.
   - Q3 "Go's own advisories count": drop the `stdlib` exclusion in §2.3 and the dim line.
   - Q4 "whole gem tree": `hg_resolve_gem` runs the explain with `GEM_HOME` and `GEM_PATH`
     set to an empty temp folder; the coverage line drops "would be installed".

### Critical core (named, per the review-seat rule)

1. `scan_tree` and `decide_coverage` in `bin/safe-add` (§2.3, §2.4) — T1.
2. `hg_gem_readings` in `bin/add-resolve.sh` (§2.2, transferred verbatim) — T2.
3. The published-lockfile states of `hg_resolve_cargo` (§2.2) — T2.

Fable reviews T1 and T2 and the final branch. Everything else is ordinary.

## 2. Shared contracts

### 2.1 Environment and seams

| Name | Meaning |
|---|---|
| `HIVEGUARD_TOOL_PATH` | prepended to `PATH` at the top of `bin/safe-add`, exactly as `bin/osv-daily` line 109 does |
| `HIVEGUARD_ADD_TIMEOUT` | seconds per resolution step and per scan; default 300; non-numeric → 300 |
| `HIVEGUARD_OSV_API` | base URL of the top-level lookup; default `https://api.osv.dev` |
| `HIVEGUARD_CRATES_DL` | base URL of crate archives; default `https://static.crates.io/crates` |

### 2.2 `bin/add-resolve.sh` (sourced, no top-level side effects, no `set` changes)

Reads globals `PKG`, `EXTRA` (array), `TMP`, `ADD_TIMEOUT`. Never prints to stdout except
the progress line of `hg_progress`. Each resolver is called directly (not in a subshell)
and returns:

- `0` — tree resolved. Sets `TREE_LOCKS` (array of lockfile paths, 1 or 2), `TREE_MIN`
  (array, same length: minimum distinct packages the scanner must list for that path),
  `TREE_NAME` (a package name that must be listed; compared case-insensitively with `-`
  and `_` folded for cargo, exact for go and gem), `TREE_DESC` (text after
  `tree checked: `), `TREE_NOTES` (array, may be empty), `TREE_SKIP` (array of package
  names to drop from counts and findings, e.g. `hiveguard-resolve`, `stdlib`).
  Special case: `TREE_LOCKS` empty with `TREE_DESC` set = a valid tree of zero packages.
- `1` — not resolvable; `TREE_REASON` set (one line). Caller falls back to the top-level
  lookup.
- `3` — cannot be checked at all; `TREE_REASON` set. Caller goes to `none`.

Every resolver also sets `COARSE_NAMES` (array of names for the top-level lookup, version
suffix removed; for go the path prefixes from the full target path down to three
segments) before it does anything that can fail.

Functions:

    run_bounded <seconds> <stdout-file> <stderr-file> <command…>   # 124 on deadline
    hg_progress <manager>           # prints the "resolving … can take a few minutes" line
    hg_resolve_cargo | hg_resolve_go | hg_resolve_gem
    hg_gem_readings                 # stdin: explain output; stdout: name<TAB>version

`run_bounded` (reference, run under bash 3.2; note the kill order):

    run_bounded() {
      local secs="$1" out="$2" err="$3" pid t=0; shift 3
      "$@" > "$out" 2> "$err" &
      pid=$!
      while kill -0 "$pid" 2>/dev/null; do
        if [ "$t" -ge "$secs" ]; then
          kill -TERM "$pid" 2>/dev/null; pkill -TERM -P "$pid" 2>/dev/null
          sleep 1; kill -KILL "$pid" 2>/dev/null; pkill -KILL -P "$pid" 2>/dev/null
          wait "$pid" 2>/dev/null; return 124
        fi
        sleep 1; t=$((t + 1))
      done
      wait "$pid"
    }

Under `set -e` every call site must be `run_bounded … || rc=$?`.

`hg_gem_readings` (**verbatim**, critical core):

    awk '
      /^Gems to install:/ { on = 1; next }
      on && /^  [^ ]/ {
        full = substr($0, 3); n = split(full, seg, "-"); found = 0
        for (i = 2; i <= n; i++) if (seg[i] ~ /^[0-9]/) {
          name = seg[1]; for (k = 2; k < i; k++) name = name "-" seg[k]
          print name "\t" seg[i]; found = 1
        }
        if (!found) print "?\t" full
        next
      }
      on && NF { print "?\t" $0 }
    '

Expected on `tests/fixtures/add-tree/gem-explain-ambiguous.txt`: `ruby2_keywords 0.0.5`,
`http 2`, `http-2 1.3.0`, `nokogiri 1.19.7`, `sorbet-static 0.5.11000`,
`sorbet-static-0.5.11000-universal-darwin 20`, `nokogiri 1.16.0`, `rack 2.2.26`,
`google-protobuf 4.29.0`, `? weird`. Any `?` line, or no `Gems to install:` header → return 1.

**`hg_resolve_gem`**

- `PKG` contains `/` or ends in `.gem` → return 3, `local .gem files are not covered`.
- `gem` missing → return 1, `gem is not installed`.
- `run_bounded "$ADD_TIMEOUT" out err gem install --explain "$PKG" "${EXTRA[@]+"${EXTRA[@]}"}"`.
  124 → `resolving took longer than ${ADD_TIMEOUT}s`; other non-zero →
  `gem could not resolve the tree (exit N): <last non-empty stderr line, cut at 160 chars>`.
- Readings → sorted unique → `$TMP/gem/Gemfile.lock`:

      GEM
        remote: https://rubygems.org/
        specs:
          <name> (<version>)          # four spaces, one line per reading

      PLATFORMS
        ruby

      DEPENDENCIES

- `TREE_MIN` = number of explain lines; `TREE_NAME` = `PKG` up to the first `:`;
  `TREE_DESC` = `N gems would be installed (gem, resolved without installing)`.
- Zero explain lines under the header → `TREE_LOCKS=()`,
  `TREE_DESC="nothing new would be installed (gem)"`, return 0.

**`hg_resolve_cargo`**

- Split `PKG` at the first `@` into name and version; scan `EXTRA` for
  `--version|--vers X` (also `=X`), `--features|-F X` (also `=X`, repeatable, space or
  comma separated), `--no-default-features`, `--all-features`, and for
  `--git|--path|--registry|--index` (also `=…`) → return 3, `'<flag>' installs are not
  covered`. `--locked` needs no handling.
- Validate: name `^[A-Za-z0-9_-]+$`; version `^[0-9A-Za-z.*^~<>=, +-]+$`; each feature
  `^[A-Za-z0-9_+./:-]+$`. Failure → return 1, `the crate name or version cannot be checked
  as written`. A version matching `^[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.+-]*)?$` is
  written as `=<version>`; none → `*`.
- `cargo` missing → return 1, `cargo is not installed`.
- `$TMP/cargo/Cargo.toml` (+ empty `src/lib.rs`):

      [package]
      name = "hiveguard-resolve"
      version = "0.0.0"
      edition = "2021"
      publish = false

      [dependencies]
      <name> = { version = "<req>"[, default-features = false][, features = ["a", "b"]] }

- `run_bounded … cargo generate-lockfile --manifest-path "$TMP/cargo/Cargo.toml"`; reasons
  as for gem (`cargo could not resolve the tree (exit 101): …` — take the first stderr line
  starting with `error:`). No `Cargo.lock` afterwards → return 1.
- Lock 1: `$TMP/cargo/Cargo.lock`; `TREE_MIN[0]` = number of `[[package]]` blocks that have
  a `source =` line; `TREE_SKIP=(hiveguard-resolve)`.
- Resolved version of the crate: the `version` of the `[[package]]` block whose `name`
  equals the crate name (with several, the one named in the root block's `dependencies`
  entry `"<name> <version>"`). Not determinable → treat as "could not be read" below.
- Published lockfile — `run_bounded` around
  `curl -fsSL -o "$TMP/cargo/pub.crate" "$CRATES_DL/<name>/<name>-<ver>.crate"`, then
  `tar -tzf` into a file:

  | Observation | State |
  |---|---|
  | curl 0, listing 0, listing has the exact line `<name>-<ver>/Cargo.lock`, `tar -xzOf … > $TMP/cargo/published/Cargo.lock` 0 and the file is non-empty | **read** → second lock, `TREE_MIN[1]` = its `source =` block count |
  | curl 0, listing 0 **and non-empty**, no such line | **absent** → nothing added, no note |
  | anything else (curl non-zero, 124, listing fails or is empty, extraction fails or is empty) | **unreadable** → note `the crate's published lockfile could not be read; with --locked (or a cargo that uses it by default) other versions are installed` |

- `--all-features` → note `dependencies of optional features are not covered`.
- `TREE_DESC`: `N packages (cargo, resolved without installing)` or `N packages freshly
  resolved + M from the crate's published lockfile (cargo)`. N, M = the `TREE_MIN` values.

**`hg_resolve_go`**

- `PKG` without `@` → return 1, `no @version: the tree comes from the current project's
  go.mod (use: hiveguard scan)`. `go` missing → return 1, `go is not installed`.
- `mkdir "$TMP/go/mod"`; every go call runs as
  `( cd "$TMP/go/mod" && env GOMODCACHE="$TMP/go/modcache" GOFLAGS=-modcacherw GOTOOLCHAIN=local GOWORK=off go … )`
  through `run_bounded` (wrap in a small function; `run_bounded` takes a command, so pass
  `sh -c` or a function exported by name — implementer's choice, state it in the report).
- `go mod init hiveguard.invalid/resolve`, then `go get "$PKG"`. Reasons as above, taking
  the first stderr line starting with `go: ` that is not a `downloading` / `added` line.
- `go list -deps -f '{{with .Module}}{{.Path}}{{end}}' "<target without @version>"` →
  sorted unique non-empty lines = compiled modules; `TREE_MIN[0]` = their count (≥ 1, else
  return 1). `TREE_NAME` = `go list -f '{{with .Module}}{{.Path}}{{end}}' "<target>"`.
- `TREE_LOCKS=("$TMP/go/mod/go.mod")`, `TREE_SKIP=(stdlib)`,
  `TREE_DESC="N modules (go, resolved without installing)"`.

### 2.3 `scan_tree` in `bin/safe-add` (critical core)

    scan_tree            # uses TREE_LOCKS, TREE_MIN, TREE_NAME, TREE_SKIP
                         # 0 → SCAN_JSON holds the accepted JSON (file path)
                         # 1 → SCAN_REASON set

1. `run_bounded "$ADD_TIMEOUT" "$TMP/scan.json" "$TMP/scan.err" osv-scanner scan source
   --all-packages --format json -L <lock> [-L <lock>]`; keep `rc`.
2. Accept only if: `rc` is 0 or 1; `jq -e '.results | type == "array"'` succeeds; for
   every lock `i`: the count of distinct `"\(.package.name)@\(.package.version)"` over
   `.results[] | select(.source.path == <lock>)` (names in `TREE_SKIP` removed) is
   `≥ TREE_MIN[i]`; and, when `TREE_NAME` is non-empty, it is among the listed names of
   any lock. Compare `source.path` after resolving both sides with `pwd -P` — macOS temp
   paths differ between `/var` and `/private/var`.
3. Otherwise `SCAN_REASON`:
   - `rc` 124 → `the scan took longer than ${ADD_TIMEOUT}s`;
   - `rc` > 1 → `the scanner could not check the tree (exit N): <first stderr line that
     contains "rror", cut at 160 chars, HTML stripped at the first '<'>`;
   - count or name check failed → `the scanner read fewer packages than were resolved
     (X of Y)` / `the scanner did not see '<name>' in the resolved tree`.

`print_findings_lockfile` is fed a filtered copy: packages in `TREE_SKIP` removed and only
packages with a non-empty `vulnerabilities` array kept, so its counting code stays as it
is. For go, when the unfiltered JSON has findings on `stdlib`, print one dim line
`your Go toolchain has N known advisories — update Go (not counted here)`.

### 2.4 `decide_coverage` — the main flow of `bin/safe-add`

    COVERAGE=""     # tree | top | none      COVERAGE_REASON=""

    case MGR in
      npm|pnpm|yarn|bun|pip|uv)  existing resolve_lockfile in its subshell; success →
                                 TREE_LOCKS=("$lf") TREE_MIN=(1) TREE_NAME="" TREE_SKIP=()
                                 TREE_DESC="(npm, resolved without installing)"; failure →
                                 rc 1 with TREE_REASON="<mgr> could not resolve the tree";
                                 COARSE_NAMES=() (no top-level lookup for these)
      cargo|go|gem)              hg_progress; hg_resolve_<mgr>
      composer)                  rc 1, TREE_REASON="composer trees are not supported yet",
                                 COARSE_NAMES=("$PKG")
      *)                         rc 3, TREE_REASON="'$MGR' is not a supported manager"
    esac

    rc 0, TREE_LOCKS empty  → COVERAGE=tree, VERDICT=clean, print TREE_DESC line
    rc 0                    → scan_tree: ok  → COVERAGE=tree; print "tree checked: …",
                                               findings, then each TREE_NOTES line in yellow;
                                               notes present and VERDICT=clean → warn
                                        fail → COVERAGE_REASON=$SCAN_REASON → top-level lookup
    rc 1                    → COVERAGE_REASON=$TREE_REASON → top-level lookup
    rc 3                    → COVERAGE=none

    top-level lookup (COARSE_NAMES non-empty and an ecosystem exists):
      for each name: curl -fsS --max-time 20 -X POST "$OSV_API/v1/query" … ; a name counts as
      answered only if curl exits 0 and jq -e 'type == "object"' passes.
      all answered → COVERAGE=top; MAL in any → block; any record → warn; none → warn
                     (never clean); print the yellow "only the top-level package…" line
      any failed, or no names → COVERAGE=none

    none → print "✖ NOT CHECKED — $COVERAGE_REASON"; VERDICT=block; the cancel line reads
           "Install cancelled: nothing was verified. Override deliberately with --force"

Exact lines (tests assert substrings without colour codes):

    tree checked: <TREE_DESC>
    ⚠ only the top-level package '<name>' was checked, NOT its dependencies — <reason>
    ✖ NOT CHECKED — <reason>
    ⚠ <note>

The end of the script (`block` → exit 1 unless `--force`; `--check-only` → exit 0 after the
verdict; `do_install`) is unchanged apart from the cancel line for `none`.
The `trap` becomes `chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"`.

### 2.5 Finding `bin/add-resolve.sh`

Hoist the symlink-chain loop of `do_install` into a function `self_dir` near the top of
`bin/safe-add` and use it both to source `add-resolve.sh` and, in `do_install`, the guard.
A missing `add-resolve.sh` is a hard error (exit 1) — never a silent coarse mode.
The guard is still sourced only inside `do_install`: the resolution steps must run the
real `go` / `cargo`, before any wrapper exists.

### 2.6 Fixtures (already in the worktree)

`tests/fixtures/add-tree/`: `cargo-time.lock.toml` (7 packages, `time 0.1.45`),
`go-quote.mod.txt`, `gem-explain-sinatra.txt`, `gem-explain-ambiguous.txt`,
`osv-cargo-time.json` (real `--all-packages` output, exit 1, lock path replaced by
`@LOCK@`), `osv-failed-403.json` (real stdout of a refused scan, exit 127: four packages,
zero findings). Not named like lockfiles, so a scan of this repository ignores them.

## 3. Tasks

### Wave 1 (parallel: T1 ‖ T2 ‖ T3 — disjoint files)

#### T1 — gate, coverage and flow — model: **opus** — critical core, Fable review

Owns: `bin/safe-add`.

Implement §2.1, §2.3, §2.4, §2.5; update the header comment (usage lines for gem / cargo /
go, the two "Full-tree / Coarse" lines, the bumblebee sentence — design §7) since
`--help` prints it. Do not change `resolve_lockfile`'s npm / pip / uv commands, the
findings policy or `do_install`'s install commands.

Acceptance:

- `bash -n bin/safe-add`; `/bin/bash bin/safe-add --help` prints the new usage.
- With a stub `osv-scanner` that prints `osv-failed-403.json` and exits 127, and a stub
  `curl` that exits 22: `safe-add npm left-pad --check-only` (stub `npm` that writes a
  `package-lock.json`) prints `✖ NOT CHECKED`, does **not** print `clean`, exits 1.
- Same with the scanner stub exiting 0 on that JSON but `TREE_MIN` 5 (via a stub
  resolver): `fewer packages than were resolved (4 of 5)`.
- No `2>/dev/null` remains on an `osv-scanner` or `curl` call whose exit code or stderr
  decides coverage. The agent lists every remaining `|| true` / `|| echo` in the file with
  one line each on why it cannot hide a failed check.
- `bash tests/run.sh` — all existing files pass.

#### T2 — resolvers — model: **opus** — critical core (gem readings, cargo states), Fable review

Owns: `bin/add-resolve.sh` (new).

Implement §2.2. `hg_gem_readings` verbatim. No network in the agent's own checks beyond
one live run per manager if the tool is installed, in a temp folder, reported with its
output; never an install.

Acceptance:

- `bash -n`; sourcing the file in `/bin/bash` with `set -euo pipefail` prints nothing and
  defines the six functions.
- `hg_gem_readings < tests/fixtures/add-tree/gem-explain-ambiguous.txt` equals the list in
  §2.2, in order.
- With stub `curl` / `tar` inputs built in a temp folder (a real `.crate` made with
  `tar -czf`): the three published-lockfile states of §2.2 each produce the stated
  `TREE_LOCKS` length and `TREE_NOTES`; a zero-byte archive and a 404 both land in
  *unreadable*.
- `PKG='x"; evil = "1'` for cargo → return 1 and no file under `$TMP/cargo` contains `evil`.
- `EXTRA=(--git https://example.invalid/r)` → return 3.
- `run_bounded 1 … sh -c 'sleep 20'` returns 124 within 4 s and leaves no `sleep` child.

#### T3 — tests — model: **opus** (written from the contract, before the code exists)

Owns: `tests/add-tree.test.sh` (new).

Scaffold in the style of `tests/osv-run.test.sh` (`check`, isolated `HOME`, stubs in
`$T/stubs` on `HIVEGUARD_TOOL_PATH`, `cd "$T/cwd"`). Stubs: `osv-scanner` (replays
`STUB_JSON` with `@LOCK@` replaced by the `-L` argument it received, exits `STUB_RC`,
writes `STUB_ERR` to stderr), `curl` (serves `STUB_API_BODY` / a crate file, exits
`STUB_CURL_RC`), `cargo` (copies `cargo-time.lock.toml` next to the manifest it is given,
or exits `STUB_CARGO_RC` with an `error:` line), `go` (writes `go-quote.mod.txt` as
`go.mod`, answers the two `go list` forms), `gem` (prints a fixture, exits `STUB_GEM_RC`,
appends its arguments to a log), `npm`. Every run uses `--check-only` except section H.

- **A cargo, tree** — `add cargo time@0.1.45`: line `tree checked:`, a finding row for
  `time@0.1.45`, verdict warn, rc 0; the manifest the stub received contains
  `version = "=0.1.45"`; `hiveguard-resolve` appears nowhere in the output.
- **B cargo, two trees** — crate archive with a `Cargo.lock`: `+ … published lockfile`;
  archive without one: no note; curl failing on the archive: the yellow note and verdict
  at least warn even with no findings.
- **C go and gem, tree** — go: `tree checked: 3 modules`; without `@version`: the
  top-level line with `no @version`. gem with `gem-explain-sinatra.txt`: `6 gems would be
  installed`, the lockfile handed to the scanner has 6 spec lines; with
  `gem-explain-ambiguous.txt` minus its last line: both `http (2)` and `http-2 (1.3.0)`
  are in it; an explain output with only the header: `nothing new would be installed`,
  scanner never called.
- **D degraded: tool missing or resolution failed** — no `cargo` stub on the path;
  `STUB_CARGO_RC=101`; a `gem` stub that sleeps with `HIVEGUARD_ADD_TIMEOUT=1`: each prints
  `only the top-level package`, the specific reason, never `tree checked`, never `clean`;
  rc 0; the API stub was called with the name **without** its version suffix.
- **E degraded: scanner failed** — scanner stub exit 127 with `osv-failed-403.json` and a
  403 line on stderr, API stub answering `{}`: top-level line with `exit 127`, rc 0, no
  `clean`. Scanner exit 128; scanner exit 0 with `{"results":[]}`; scanner output that is
  not JSON: same.
- **F not checked** — scanner 127 **and** API stub exit 22; API stub exit 0 with an HTML
  body; `add cargo x --git https://example.invalid/r`; `add gem ./x.gem`: `✖ NOT CHECKED`,
  the cancel line, rc 1; with `--force --check-only` rc 0.
- **G npm path** — npm stub + scanner 127: `NOT CHECKED`, rc 1 (the bug of design §7);
  scanner exit 1 with a critical finding: block as before; scanner exit 0 with one
  package: `clean`, rc 0.
- **H install** — `add gem sinatra -v 2.0.0` without `--check-only`: the gem stub's log
  shows first `install --explain sinatra -v 2.0.0`, then `install sinatra -v 2.0.0`; with
  a MAL finding in the stub JSON the second call never happens and rc is 1.
- **I composer** — top-level line with `not supported yet`.

Acceptance: `bash -n`; before T1/T2 land the scaffold runs and fails only on assertions;
after wave 2 `bash tests/run.sh add-tree` passes. Where a test and §2 disagree, §2 wins.

### Wave 2 (orchestrator; serialized per file)

Run `bash tests/run.sh`. Each failure goes back to the owner of the file at fault (T1 →
`bin/safe-add`, T2 → `bin/add-resolve.sh`, T3 → the test) as one fix dispatch per file,
never two agents on one file. Then the Fable reviews of T1 and T2 (≤ 40 lines each), the
live probes of §4, the fix wave.

### Wave 3 (after the dependency-origin build is committed)

#### T4 — README, CHANGELOG — model: **sonnet**

Owns: `README.md`, `CHANGELOG.md`.

- README command table and the `hiveguard add` section: gem / cargo / go examples without
  "coarse"; a short paragraph "What was checked" with the three lines of §2.4 and what
  each means.
- README "How `hiveguard add` resolves without installing": add cargo (temp manifest →
  lockfile, plus the crate's published lockfile), go (temp module with its own module
  cache, needs `@version`), gem (`gem install --explain`, lists what would be added);
  "others" → composer only.
- README "Limitations": replace the coarse-mode bullet with: composer is top-level only;
  `go install` without `@version`, cargo `--git` / `--path` / other registries and local
  `.gem` files are not covered; cargo `--all-features` covers default features only.
- CHANGELOG `## [Unreleased]`: `### Added` — full dependency tree for cargo, go and gem in
  `hiveguard add`; `### Fixed` — a failed or refused OSV check is no longer reported as
  clean (`hiveguard add` now says what was checked and stops when nothing was);
  `### Changed` — the top-level check strips the version suffix and no longer reports
  "no records" as clean.

Acceptance: `grep -c 'Coarse mode' README.md` = 0; `grep -c 'NOT CHECKED' README.md` ≥ 1;
the existing `[Unreleased]` entries of the other build are intact; no formula placeholder
tokens in either file.

Review seats: T1, T2 — Fable. T3 — Opus. T4 — none (final review). Fix re-reviews — Sonnet.
Final whole-branch review — Fable, ≤ 40 lines, focus: the critical core of §1.

## 4. Verification and commits

Independent of the agents' reports:

    cd "$HG"
    bash -n bin/safe-add bin/add-resolve.sh tests/add-tree.test.sh
    /bin/bash tests/run.sh
    git status --short        # only owned files + this plan, the design, the fixtures

Live probes (network; isolated `HOME`; a temp working directory; `--check-only` only;
never `gem`/`cargo`/`go` `install` for real):

    hiveguard add cargo ripgrep@14.1.0 --check-only     # two trees named in the line
    hiveguard add cargo time@0.1.45 --check-only        # RUSTSEC-2020-0071 → warn
    hiveguard add go rsc.io/quote@v1.5.2 --check-only   # 3 modules; user's ~/go/pkg/mod mtime unchanged
    hiveguard add gem sinatra -v 2.0.0 --check-only     # 6 gems (slow on the system Ruby)
    HTTPS_PROXY=http://127.0.0.1:9 hiveguard add cargo time@0.1.45 --check-only   # NOT CHECKED, rc 1

If OSV answers 403 during the probes, the expected output is the top-level or NOT CHECKED
line — record it as such, do not retry until it passes. After the go probe confirm the
temp folder is gone (`ls "$TMPDIR" | grep -c hiveguard` unchanged) and that no
`hiveguard-resolve` or `hiveguard.invalid` text appears in the output.

| Commit | Contents | Gate |
|---|---|---|
| C1 `docs(add): full dependency tree for cargo, go and gem — design, plan and fixtures` | the spec, this plan, `tests/fixtures/add-tree/` | — |
| C2 `fix(add): never report a failed or refused check as clean; say what was checked` | T1 + the parts of T3 that cover it (sections E, F, G, I) | tests; Fable review of T1 |
| C3 `feat(add): full dependency tree for cargo, go and gem` | T2 + the rest of T3 | tests; Fable review of T2; live probes |
| C4 `docs: README and CHANGELOG for the add tree check` | T4 | T4 greps |

If splitting C2 / C3 costs more than it gives (the test file is one file), commit them as
one `feat(add)` commit and say so in the message body.

Out of scope (do not implement): composer resolution or install; the offline-database
fallback; the pip / uv source-build issue and `hiveguard scan`'s discarded scanner errors
(design §7 — report to the maintainer, separate work); project-context resolution.

## 5. Open product questions

Listed with recommendations in the design, §9. Questions 1–4 affect this plan (§1.3).
