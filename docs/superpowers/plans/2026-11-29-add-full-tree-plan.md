# `hiveguard add`: the whole tree for every manager — task plan

Second version, rewritten 2026-12-01. Design:
`docs/superpowers/specs/2026-11-29-add-full-tree-design.md` (sections are cited as D§n).
Every task below is written to be handed to an agent that has not seen the design
session: read the cited design sections first, they are the specification.

## 0. Answer first

Ten tasks in five waves. Wave 0 is probes only: ten facts about third-party tools the
design could not back with a recorded run (D§9, V1–V11). Nothing that depends on a probe
starts before its result is written down. Waves 1 and 2 build the critical core, one task
at a time, each with a Fable review. Wave 3 is six resolver files that touch no common
file and run in parallel. Wave 4 is the live checks and the documents. Then one Fable
review of the whole branch.

The branch is **not usable between wave 2 and the end of wave 3** (the new flow exists,
the resolvers do not; `add` answers "could not be checked" for a manager without a
resolver file). Nothing is merged before the final review.

| Wave | Task | What | Model | Files (owner) | Review |
|---|---|---|---|---|---|
| 0 | P1 | host probes V1–V7 (pip, uv, npm, scanner, go, gem on this machine) | sonnet | `docs/audit/2026-12-01-add-tree-probes.md` (part 1), new fixtures | read by the orchestrator |
| 0 | P2 | Docker probes V7 (current RubyGems), V8, V9, V11 (Composer) | sonnet | same document (part 2), new fixtures | read by the orchestrator |
| 0 | P3 | only if a probe contradicts the design: amend D§5/§9 | fable | the design file | — |
| 1 | T1 | the gate, bounded run, retry, test helpers | opus | `bin/add-gate.sh`, `tests/add-helpers.sh`, `tests/add-gate.test.sh` | **fable** (core A) |
| 2 | T2 | flow, outcome decision, flags, exit codes, install step | opus | `bin/safe-add`, `tests/add-flow.test.sh` | **fable** (core B) |
| 3 | T3 | npm / pnpm / yarn / bun resolver | sonnet | `bin/add-resolve-node.sh`, `tests/add-node.test.sh` | opus |
| 3 | T4 | gem resolver | sonnet | `bin/add-resolve-gem.sh`, `tests/add-gem.test.sh` | fable, readings only (core C) |
| 3 | T5 | pip and uv resolver | opus | `bin/add-resolve-python.sh`, `tests/add-python.test.sh` | opus |
| 3 | T6 | cargo resolver | opus | `bin/add-resolve-cargo.sh`, `tests/add-cargo.test.sh` | opus + fable, lockfile states only (core C) |
| 3 | T7 | go resolver, three modes | opus | `bin/add-resolve-go.sh`, `tests/add-go.test.sh` | opus + fable, mode B transfer only (core C) |
| 3 | T8 | Composer resolver and install | opus | `bin/add-resolve-composer.sh`, `tests/add-composer.test.sh` | opus |
| 4 | T9 | labelled live checks (network, Docker) | sonnet | `tests/integration/add-live.sh`, `tests/integration/README.md` | final review only |
| 4 | T10 | README, CHANGELOG | sonnet | `README.md`, `CHANGELOG.md` | final review only |
| 5 | R | whole-branch review, then one fix wave | fable; fixes opus, re-review sonnet | — | — |

## 1. Rules for every task

- **bash 3.2.** No associative arrays, no `mapfile`, no `${var,,}`, no `timeout`. An array
  that may be empty is expanded as `"${arr[@]+"${arr[@]}"}"` — the missing guard is defect
  P15 of this very file.
- **Fail closed.** Any branch that does not positively establish "checked" must end in
  "could not be checked". No `|| true` on a resolver or scanner call, no `2>/dev/null` on
  one (capture to a file), no default value that reads as an empty result.
- **Only `bin/safe-add` prints an outcome line and decides to install** (D§8 B). Resolver
  files and the gate return status and set variables; they print nothing except through
  the helpers of §2.3.
- **Tests:** `tests/*.test.sh`, run by `bash tests/run.sh`; isolated `HOME=$(mktemp -d)`;
  no network; no real manager and no real scanner — stubs on `HIVEGUARD_TOOL_PATH`
  (§2.4). Assertions compare text with colour codes stripped. A test that needs the
  network or Docker goes to T9, never into `tests/*.test.sh`.
- **No real install on the host** in any test or probe. Probes that install run in Docker
  or in a temp prefix that is deleted.
- **One owner per file** (table above). A task that needs a change in a file it does not
  own reports it to the orchestrator instead of editing.
- Wave 3 agents work in the same worktree on disjoint files; **the orchestrator commits**,
  one commit per task, conventional-commit subject, the repository's trailer. Before each
  commit: `bash -n` on every changed script, `bash tests/run.sh` green.
- Reviewer reports: at most 40 lines — verdict, blocking findings with file and line,
  non-blocking findings as a list. Findings that touch neither the critical core nor
  fail-closed behaviour go to the log for the single fix wave after R.
- No TODO comments; an unresolved point goes into the task report.

## 2. Shared contracts (fixed here so wave 3 can run in parallel)

### 2.1 Files and loading

`bin/safe-add` sources `bin/add-gate.sh` and exactly one resolver file, chosen by manager:

| Manager | File | Family name in function names |
|---|---|---|
| npm, pnpm, yarn, bun | `add-resolve-node.sh` | `node` |
| pip, uv | `add-resolve-python.sh` | `python` |
| gem | `add-resolve-gem.sh` | `gem` |
| cargo | `add-resolve-cargo.sh` | `cargo` |
| go | `add-resolve-go.sh` | `go` |
| composer | `add-resolve-composer.sh` | `composer` |

A resolver file that is missing or does not define both functions → "could not be
checked", reason `internal: no resolver for <manager>`. The Homebrew formula installs the
whole `bin/` folder, so new files ship without a formula change (T10 confirms by reading
`packaging/hiveguard.rb`).

### 2.2 Resolver interface

Set by `safe-add` before any call: `MGR`, `USER_ARGS` (array: everything after the
manager, hiveguard's own flags removed), `TMP` (the run's temp folder, removed by a trap),
`HG_TIMEOUT`.

`hg_plan_<family>` — pure: no network, no manager call, no file outside `$TMP`.

| Return | Must set |
|---|---|
| 0 | `PKG_LABEL` (comma-separated, for the first output line), `INSTALL_ARGV` (array, the exact install command), optionally `INSTALL_ARGV_UNCHECKED` (the command under `--allow-unchecked`; default = `INSTALL_ARGV`) |
| 1 | `UNCHECKED_REASON` (one line, D§2.4), optionally `UNCHECKED_HINT`; `INSTALL_ARGV` still set when a plain install command exists, so that `--allow-unchecked` has something to run |
| 2 | `USAGE_MSG` |

`hg_resolve_<family>` — runs the manager through `run_bounded`.

| Return | Must set |
|---|---|
| 0 | `TREE_LOCKS` (array of absolute paths, each file named so the scanner recognises it), `TREE_MIN` (parallel array, integers ≥ 1), `TREE_BASE` (parallel array, a baseline lockfile path or empty), `TREE_NAMES` (array, may be empty), `TREE_FOLD` (`exact`, `lower` or `cargo`), `TREE_SKIP` (array, may be empty), `TREE_WHERE` (one line, D§5), optionally `TREE_COUNT_FMT` (cargo's two-number line) |
| 1 | `UNCHECKED_REASON`, optionally `UNCHECKED_HINT` |
| 3 | `NOTHING_TEXT` (D§2.6) |

Resolvers may replace `INSTALL_ARGV` in `hg_resolve_*` (go mode C adds `@latest`).

### 2.3 Helpers in `bin/add-gate.sh` (T1), used by resolvers

- `run_bounded <secs> <stdout-file> <stderr-file> <cmd…>` — returns the command's exit
  code, 124 on the limit. Carried over verbatim from the first plan:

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

- `hg_need <tool> [<text>]` — returns 1 and sets `UNCHECKED_REASON` to
  `<tool> is not installed` (or the given text) when the tool is not on `PATH`.
- `hg_first_line <file> <ere>` — first line matching, trimmed, cut at 200 characters and
  at the first `<`; the last non-empty line when nothing matches.
- `hg_resolve_failed <manager> <exit> <message>` — sets the standard reason
  `<manager> could not resolve the tree (exit N): <message>`; exit 124 becomes
  `resolving took longer than <S>s`.
- `hg_gate_scan` — reads the `TREE_*` variables. Returns 0 with `GATE_JSON` (path of the
  filtered copy, D§3 last paragraph), `GATE_COUNT` (distinct packages counted),
  `GATE_PREEXISTING` (packages with findings left out by the baseline), `GATE_STDLIB`
  (advisories on the skipped Go standard library); returns 1 with `UNCHECKED_REASON`.

### 2.4 Test helpers in `tests/add-helpers.sh` (T1; not a `.test.sh`, sourced by tests)

- `add_sandbox` — temp dir with a copy of `bin/`, an isolated `HOME`, a `stubs/` folder
  exported as `HIVEGUARD_TOOL_PATH`, cleanup trap; `jq` is taken from the real `PATH`.
- `stub_tool <name> <exit> [<stdout-file>] [<stderr-file>]` — a stub that records its
  argv (one argument per line) to `stubs/<name>.argv` and its cwd to `stubs/<name>.cwd`,
  prints the files, exits with the code. `stub_script <name>` installs a here-doc body for
  stubs that must write a lockfile.
- `stub_osv <exit> <spec-file> [<stderr-file>]` — a stub `osv-scanner` that builds its
  JSON from a spec (`<index of -L> <name> <version> [<advisory id> <cvss>]…` per line)
  using the real paths of its `-L` arguments, so that gate rule 3 is exercised with true
  paths. Fixtures with `@LOCK@` (`osv-failed-403.json`, `osv-composer-guzzle.json`,
  `osv-cargo-time.json`) can be served the same way with the placeholder replaced.
- `run_add <args…>` — runs the sandbox `safe-add`, captures stdout, stderr, exit code,
  strips colours. `check <label> <condition>` as in the existing tests.
- `assert_not_run <stub>` — fails if `stubs/<stub>.argv` exists (used for "nothing was
  installed").

## 3. Wave 0 — probes

Both tasks write to `docs/audit/2026-12-01-add-tree-probes.md`: per probe the exact
command, exit code, the relevant output (personal paths replaced by `$HOME`, `$TMP`), and
a one-line verdict **confirmed / contradicted / different in detail** against the claim in
D§9. Outputs worth keeping become fixtures under `tests/fixtures/add-tree/`. Each probe
has a time box of 20 minutes; a probe that cannot be completed is reported as "not
established", which counts as contradicted.

### P1 — host probes (sonnet)

No installs: every command is a dry run, a resolution in a temp folder, or a read.

| Id | Do | Record |
|---|---|---|
| V1 | Rebuild audit probe P06's fixture (a local source package whose `setup.py` writes a marker file; see `docs/audit/2026-11-30-probe-results.md`, P06). Run `python3 -m pip install <it> --only-binary=:all: --dry-run --quiet --report F`, then the same for a registry package with wheels, and for one that depends on the local source package | marker absent or present; exit codes; the last `ERROR:` line |
| V2 | The same command for: one package with dependencies; two packages; `-r reqs.txt`; a package already installed in a throwaway `python3 -m venv` (use that venv's python) | the report's `install[]` shape (`metadata.name`, `metadata.version`, `is_direct`); empty list or not; save a trimmed report as `pip-report-requests.json` |
| V3 | `uv pip compile --help`, `uv tool install --help`: the no-build switch. Then P06's fixture through `uv pip compile` with it | switch name for both subcommands; marker absent or present |
| V4 | In a temp folder: `npm init -y`, `npm install express left-pad --package-lock-only --ignore-scripts --no-audit --no-fund`; again with `--registry https://registry.npmjs.org`. Count with `jq` as in D§5.1 and compare with `osv-scanner scan source --all-packages --format json -L package-lock.json` | both counts for two trees; any difference with the names that differ |
| V5 | Scanner: (a) stderr of a normal clean run and a normal findings run; (b) two `-L`, one of them unreadable: exit code, JSON, stderr; (c) `--all-packages` on `tests/fixtures/add-tree/composer-guzzle-6.5.0.lock.json` copied as `composer.lock`: number of packages listed; a lock with `packages-dev`; (d) a hand-written `go.mod` with only `module`, `go` and a `require` block: listed or not, and what the `stdlib` entry's version is; (e) two `Cargo.lock` in different folders in one run: two `results[]` or one | each answer; the service may refuse (403) — retry up to three times and say how many it took |
| V6 | go, with `GOMODCACHE` in a temp folder, `GOFLAGS=-modcacherw GOTOOLCHAIN=local GOWORK=off`: in a temp module that requires `rsc.io/quote`, copy `go.mod` + `go.sum` elsewhere and run the D§5.6 mode B `go list` for (a) a package of a required module, (b) a package of no required module, (c) a target in the main module (needs source — expect failure in the copy), (d) a module with `replace … => ../local`. Also `go env GOMOD` and `go env GOWORK` inside and outside a module, and `go install rsc.io/quote` (no version) outside a module **with `GOBIN` set to a temp folder** | exit codes, messages, checksum of the copied `go.mod`/`go.sum` before and after, save `go-list-modb.txt` |
| V7a | `gem install --explain rack sinatra`; `gem install --explain <a gem that is installed>`; with `GEM_HOME`/`GEM_PATH` pointing at an empty temp folder | output and exit codes |

Acceptance: all seven sections present with a verdict line; no file outside the temp
folders, the document and the fixtures folder changed (`git status` shown in the report).

### P2 — Docker probes (sonnet)

| Id | Do | Record |
|---|---|---|
| V7b | `ruby:3.3` image: `gem --version`, `gem install --explain sinatra`, two gems, an installed gem, a platform gem (`nokogiri`) | output; save as `gem-explain-current.txt`, `gem-explain-platform.txt` |
| V8 | `composer:2.8` image, the probe-3 fixture of `docs/audit/2026-11-30-composer-docker-probes.md` (root scripts that write markers; a global plugin): the exact command of D§5.7. Then probe 4's project copied **without** `vendor/` and with it: compare the two `composer.lock`. Then two specs with `--dev` in one call. Then list the temp cache folder | markers; lock equality (hash); `packages-dev` content; cache contents |
| V9 | `composer:latest` (record the version; it must be ≥ 2.9, otherwise install the newest in the container): `composer require guzzlehttp/guzzle:6.5.0 --no-install …` with the D§5.7 flags | resolves or refuses; exit code; message; any switch named in the message or in `composer require --help` |
| V11 | `composer config --global --list --source` and `composer config --global home` in the image; from Composer's own help text or source in the image, the home-folder rule for macOS | the list of folders to check on macOS |

Acceptance as P1.

### P3 — design amendment (fable, only if needed)

Triggered by any "contradicted" or "not established". Input: the probe document. Output:
the changed design sections and the changed task text here. V1 or V3 contradicted is a
maintainer question, not an amendment (D§9, right column).

## 4. Wave 1 — T1: the gate (opus; critical core A)

Read: D§2.4, §2.5, §3, §8; `bin/safe-add` as it is (for what is being replaced);
`bin/osv-daily` for the `HIVEGUARD_TOOL_PATH` seam; fixtures `osv-failed-403.json`,
`osv-cargo-time.json`, `osv-composer-guzzle.json`; the probe document, V5.

Build `bin/add-gate.sh` (sourced, no top-level side effects, `set -u` safe) with the
helpers of §2.3 and `tests/add-helpers.sh` (§2.4).

`hg_gate_scan`, in this order:
1. `hg_need jq`, `hg_need osv-scanner "osv-scanner is not installed (brew install osv-scanner)"`.
2. Sanity of the input: at least one lock, every lock a non-empty file, every minimum an
   integer ≥ 1, array lengths equal → otherwise `internal: resolver handed over an invalid tree`.
3. Build the argv: `scan source --all-packages --format json`, one `-L` per lock and per
   non-empty baseline. Run through `run_bounded`; attempt loop per D§2.5 (pauses from
   `HIVEGUARD_ADD_RETRY_PAUSES`, default `5 15`; the "retrying" line goes to stderr).
4. Rules 1–6 of D§3, each with its own reason text from D§2.4. Paths compared after
   `pwd -P` of the lock's folder.
5. Split per D§3 "new versus already in the project"; write the filtered copy; set the
   `GATE_*` variables.

Acceptance (each is a test in `tests/add-gate.test.sh`; stub scanner, no network):

| # | Given | Expect |
|---|---|---|
| 1 | exit 0, all packages listed, no findings | accepted, count correct |
| 2 | exit 1, one finding | accepted, filtered copy holds exactly that package |
| 3 | fixture `osv-failed-403.json`, exit 127, stderr with `403 Forbidden` and an HTML tail, three times | rejected; reason is the D§2.4 "refused" line with `(3 attempts)`, no `<` in it; scanner called 3 times |
| 4 | the same once, then a good answer | accepted; one "retrying (2 of 3)" line |
| 5 | exit 127, stderr "no such file" (not service-looking) | rejected, **one** call, reason "the scanner could not check the tree (exit 127)…" |
| 6 | exit 0, valid JSON, fewer packages than the minimum | rejected, "read fewer packages (X of Y)" |
| 7 | exit 0, `results` holds the packages under a different path | rejected (rule 3) |
| 8 | exit 0, required name absent; and present under the `lower` and `cargo` folding rules | rejected / accepted |
| 9 | exit 0, stdout empty; stdout not JSON; JSON without `results` | rejected, three cases |
| 10 | exit 0 with a finding in the JSON; exit 1 with none | rejected, "disagree" |
| 11 | exit 1, valid JSON, stderr contains `Error during extraction` | rejected (rule 5) |
| 12 | exit 128 | rejected |
| 13 | scanner stub sleeps past `HG_TIMEOUT=2` | rejected, "the scan took longer than 2s", stub process gone |
| 14 | baseline: package A in both with a finding, package B only in the new lock with a finding | filtered copy holds B only; `GATE_PREEXISTING=1` |
| 15 | baseline: same name, different version in the new lock, finding on the new version | counted (changed = new) |
| 16 | skipped name with a finding (`stdlib`, `hiveguard-resolve`) | not in the filtered copy; `GATE_STDLIB` counts the former |
| 17 | a minimum of 0; a missing lock file; unequal array lengths | rejected, "internal" |
| 18 | `osv-scanner` not on the stub path; `jq` hidden | the two "not installed" reasons |
| 19 | `run_bounded`: exit code passed through; 124 on the limit; child of the child killed | as stated |

Fable review seat: the diff of `bin/add-gate.sh` and the test file, against D§3. The
question to answer: is there any input for which `hg_gate_scan` returns 0 without the
scanner having listed the whole tree?

## 5. Wave 2 — T2: flow and outcome (opus; critical core B)

Read: D§2 (all), §7, §8; this plan §2; `bin/safe-add`; `bin/hiveguard` (dispatch of
`add`); probes P15 and P05 in the audit results.

Rewrite `bin/safe-add`:
1. Header comment: what the command does now, the three outcomes, the flags, the exit
   codes; the bumblebee sentence corrected to "npm, pnpm, bun" (D§10).
2. Own flags `--force`, `--check-only`, `--allow-unchecked` accepted **only before the
   manager name or immediately after it, before the first package argument**; everything
   after goes to `USER_ARGS` untouched. (Today they are picked out anywhere, which makes
   it impossible to pass `--force` to a manager; the position rule is stated in `--help`.)
   No manager or no argument → usage, exit 2. Unknown manager → usage, exit 2.
3. `HIVEGUARD_TOOL_PATH` prepended to `PATH` as in `bin/osv-daily`. `TMP=$(mktemp -d)`
   with an `EXIT` trap that removes it (`chmod -R u+w` first — Go's module cache).
4. Source the gate and the resolver (§2.1). Call `hg_plan_*`, print the first line, call
   `hg_resolve_*`, print `TREE_WHERE`, call `hg_gate_scan`, print the count line.
5. **One function, `hg_decide`,** is the only place that prints an outcome line, the
   override lines and the "Nothing was installed" line, and the only place that returns
   the decision. Its input is one state: `clean`, `warn`, `block-critical`, `block-mal`,
   `unchecked`, `nothing`. Truth table (the acceptance tests are this table):

   | State | no flag | `--force` | `--allow-unchecked` | both | `--check-only` (any flags) |
   |---|---|---|---|---|---|
   | clean | install, 0 | install, 0 | install, 0 | install, 0 | no install, 0 |
   | warn | install, 0 | install, 0 | install, 0 | install, 0 | no install, 0 |
   | block | stop, 1 | install, 0 | stop, 1 | install, 0 | no install, 1 |
   | unchecked | stop, 3 | stop, 3 + "--force does not apply" | install unchecked, 0 | install unchecked, 0 | no install, 3 |
   | nothing | install, 0 | install, 0 | install, 0 | install, 0 | no install, 0 |

   "install unchecked" runs `INSTALL_ARGV_UNCHECKED`; when the plan step produced no
   install command (usage-level refusal) it stops with 3.
6. Verdict from `GATE_JSON`: today's counting (MAL ids, CVSS ≥ 9, high 7–9, total), the
   finding rows, the dim lines for `GATE_PREEXISTING` and `GATE_STDLIB`.
7. Install: print `→ installing: <command>`, source the bumblebee guard exactly as today,
   run `"${INSTALL_ARGV[@]}"`, exit 4 with the D§2.4 line when it fails. The per-manager
   `case` of today's `do_install` is deleted — the command comes from the resolver.
8. Deleted outright: `print_findings_api`, every `curl` to `api.osv.dev`, the
   `'{"results":[]}'` default, `resolve_lockfile`, the "coarse" branch.

Tests `tests/add-flow.test.sh` use a **stub resolver file** dropped into the sandbox `bin/`
(`add-resolve-node.sh` replaced by a file whose two functions return what an environment
variable says) and the stub scanner:
- every cell of the truth table (exit code, the outcome line, install stub run or not);
- `--force` on unchecked prints the "does not apply" line; `--allow-unchecked` on a block
  prints nothing about itself and stops;
- install stub exits 7 → `✖ install failed (… exit 7)`, exit 4;
- no extra arguments (probe P15): the install runs and its exit code is reported;
- resolver file missing; resolver returns 0 with an empty `TREE_LOCKS` → unchecked;
- plan returns 2 → usage text, exit 2, scanner and manager stubs not run;
- `--check-only` never runs the install stub, in all states;
- own flag after the package (`add npm left-pad --force`) is **not** hiveguard's: it is in
  `USER_ARGS`;
- no line containing `clean` is printed in any state but `clean` (checked over all cases);
- temp folder removed after the run, also after a stop;
- static check inside the test: `bin/safe-add` contains no `curl`, no `api.osv.dev`, no
  `'{"results":[]}'`.

Fable review seat: `bin/safe-add` whole file. Questions: can the install be reached
without `hg_decide`? can any state other than `clean` print the clean line? does any flag
combination cross the two overrides?

## 6. Wave 3 — resolvers (parallel; disjoint files)

Common to T3–T8: implement `hg_plan_<family>` and `hg_resolve_<family>` per §2.2 and the
design section named; every refusal text is the one quoted in the design; tests use stub
managers that record argv and write a fixture lockfile, plus the stub scanner, and always
include these shared cases:

- a clean tree → exit 0, the where line of D§5, install stub called with the exact argv;
- manager missing → exit 3, reason `<manager> is not installed`, nothing run;
- manager exits non-zero → exit 3, reason carries the stub's message, install not run;
- an unknown flag (allowlist managers) → exit 3, the "not understood" reason, **manager
  stub not run at all**;
- several packages → all appear in the resolver's argv and in `PKG_LABEL`;
- the resolver stub is called with the safety switches the design lists (assert each one
  literally in the recorded argv);
- nothing is written to the test's current folder (compare a listing before and after).

### T3 — node (sonnet). D§5.1; probe V4.
Extra tests: scoped spec with a range; `-D` and `-g` dropped from the resolution argv and
kept in the install argv; `--registry URL` and `--registry=URL` carried; `git+https://…`,
`./dir`, `user/repo`, `name@npm:other` → unchecked; the four install commands
(`npm install`, `pnpm add`, `yarn add`, `bun add`); `add pnpm` with npm missing →
`npm is not installed`; minimum computed from a fixture `package-lock.json` (add a small
one, hand-reduced from the V4 output).

### T4 — gem (sonnet; readings are core C). D§5.4; probes V7a, V7b.
The readings transform is carried over **verbatim** — do not rewrite it:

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

A `?` row, or no header line → unchecked. Extra tests: fixtures
`gem-explain-sinatra.txt` (every gem present once), `gem-explain-ambiguous.txt`
(`http-2-1.3.0` yields `http-2 1.3.0` among its readings; the platform line yields the
true pair among its readings), the two fixtures from V7b; header with no gem lines →
"nothing to check", no clean line, install still run; `foo.gem` and `./x/foo` →
unchecked; minimum equals the number of explain lines (not of readings).
Fable seat: the transform and the generated `Gemfile.lock` only — can a gem that is in the
explain output be absent from the lockfile?

### T5 — python (opus). D§5.2, §5.3; probes V1, V2, V3.
Extra tests: check argv ends with `--only-binary=:all: --dry-run --quiet --report <file>`
after all user arguments; install argv is the user's arguments plus `--only-binary=:all:`;
unchecked install argv is the plain one; `--no-binary x` and `--no-binary=x` → unchecked;
report with `is_direct: true` → unchecked; empty `install` → nothing to check; `-r file`
passed through; pip stub fails with a "No matching distribution" line → reason plus the
source-only hint. uv: one package only (two → unchecked), `--with` carried, the no-build
switch from V3 in both the compile and the install argv, stdin content of the compile
call (the stub records stdin).

### T6 — cargo (opus; lockfile states are core C). D§5.5.
Manifest template, the validation character sets and the `=X` version rule:

    [package]
    name = "hiveguard-resolve"
    version = "0.0.0"
    edition = "2021"
    publish = false

    [dependencies]
    <crate> = { version = "<req>", default-features = <bool>, features = [<list>] }

crate `^[A-Za-z0-9_-]+$`, version requirement `^[0-9A-Za-z.^~<>=*, +-]+$`, feature
`^[A-Za-z0-9_+./-]+$`; a bare `N.N.N` becomes `=N.N.N`; no version → `*`.
The published version is read from the fresh `Cargo.lock` (the `[[package]]` block of the
crate), never from the user's text.
Extra tests: the three rows of the D§5.5 state table, each with stub `curl` and stub `tar`
(member present / archive listed without the member / curl fails / tar listing empty /
extraction empty) — only the first two are "checked"; two crates → two folders, four
locks; `--version` with two crates, `--all-features`, `--git`, `--path`, `--registry` →
unchecked; a crate name with a quote character → unchecked, cargo stub not run; minimum
from fixture `cargo-time.lock.toml`; the count line with two numbers.
Fable seat: the state decision only — is there a path where a failed download or
extraction reads as "no published lockfile"?

### T7 — go (opus; mode B transfer is core C). D§5.6; probes V6, V5(d).
Extra tests: mode selection (versioned / unversioned in a project / unversioned outside)
from a stub `go env GOMOD`; mixed targets → exit 2; the four environment variables present
in every stub call (the stub records its environment); mode A minimum from the stub's
`go list` output; mode B with fixture `go-list-modb.txt`: synthetic `go.mod` contains
exactly the distinct modules, a replaced module appears under its replacement, a local
replace → unchecked, a main-module package → unchecked with the `hiveguard scan` hint,
`GOWORK` set → unchecked; the project's `go.mod` and `go.sum` unchanged (checksums) and
nothing else copied; mode C: resolver and install argv both carry `@latest`, the where
line says so; `-tags x` in the `go list` argv; unknown flag → unchecked.
Fable seat: the mode B transfer — can a module that provides a compiled package be absent
from the synthetic file?

### T8 — composer (opus). D§5.7; probes V8, V9, V11; fixtures `composer-*.lock.json`.
Extra tests: stub `composer` argv contains `require`, `--no-install`, `--no-scripts`,
`--no-plugins`, `--no-interaction`; its environment has `COMPOSER_HOME` and
`COMPOSER_CACHE_DIR` under the temp folder and no `COMPOSER`; its cwd is under the temp
folder, **not** the project; inside a project the temp copy holds exactly `composer.json`
and `composer.lock`, the project's two files are byte-identical afterwards, a `vendor/`
and an `auth.json` placed in the project are not copied; baseline set when the project
lock lists packages (fixtures before/after: outcome counts `monolog/monolog` only), not
set for a project without a lock; outside a project: the "empty project" where line;
`--dev`, `-W` carried; `-d x`, `--working-dir=x`, `global`, an unknown flag → unchecked,
stub not run; `COMPOSER=…` in the environment → unchecked; a global config with
`repositories` (planted in the isolated `HOME` at the V11 locations) → unchecked; stub
exits 1 / 2 / 100 with the probe-6 messages → the D§5.7 message selection; install argv is
`composer require <user args>` and runs in the test's current folder; with fixture
`osv-composer-guzzle.json` adapted to `--all-packages` form (five packages listed, two
with findings) → findings outcome naming `guzzlehttp/guzzle` and `guzzlehttp/psr7`.

## 7. Wave 4

### T9 — live checks (sonnet)
`tests/integration/add-live.sh`, not run by `tests/run.sh`; header states "needs network
and real managers; Composer and RubyGems cases need Docker; installs nothing" — every case
uses `--check-only`. One case per manager present on the machine (skipped with a printed
line when absent). A package believed clean today is not asserted clean (the service may
refuse): the script asserts **only** that the exit code is 0, 1 or 3 and that the outcome
line matches the exit code, and prints a table. Plus the two decisive real cases:
`guzzlehttp/guzzle:6.5.0` (findings or not-checked, never clean) and P06's source-only
fixture through `add pip` (the marker file must not exist afterwards).
`tests/integration/README.md`: how to run, what a refusal by the service looks like.

### T10 — documents (sonnet)
`README.md`: the command table line for `add`; the coverage table (every manager "whole
tree", footnotes for the where-line limits; remove "coarse"); the `hiveguard add` section
(three outcomes, the two override flags, exit codes, the flag position rule, per-manager
one-liners); "How `hiveguard add` resolves without installing" rewritten from D§5–§6;
Limitations from D§10; the bumblebee sentence corrected. `CHANGELOG.md` `[Unreleased]`:
Changed (three outcomes, `--allow-unchecked`, exit codes 3 and 4, pip installs prebuilt
packages only, own flags must precede the package), Added (cargo, go, gem, Composer tree
checks; Composer install step; several packages), Fixed (the D§7 table, one line each),
Removed (the name-only lookup). Wording follows the design's output lines exactly.
Acceptance: every output line quoted in the README exists verbatim in `bin/`.

## 8. Wave 5 — final review and fix wave

Fable, whole branch diff against `3aef8ca`, report ≤ 40 lines, three questions:
1. From `safe-add`'s entry to the install, is there any path that prints the clean line or
   installs without a gate acceptance (or the matching override)?
2. Does every resolver fail toward "could not be checked" on every error path, and does
   any resolver write outside `$TMP` or run a manager without its safety switches?
3. Do the README and the output agree with what the code does, including the limits?

Then one fix wave (opus) over the review's findings plus the log collected during the
waves; re-review by sonnet, limited to the fixes. Then `bash tests/run.sh`, and T9's
script run once by the orchestrator with its table pasted into the hand-over.

## 9. Critical core, by file

| Core (D§8) | Where | Seat |
|---|---|---|
| A — gate | `bin/add-gate.sh`: `hg_gate_scan` and the retry classification | fable after T1 |
| B — outcome decision | `bin/safe-add`: `hg_decide`, flag parsing, the install call | fable after T2 |
| C — own transfers | `add-resolve-gem.sh` readings; `add-resolve-go.sh` mode B module list; `add-resolve-cargo.sh` published-lockfile states | one fable review after wave 3, three narrow diffs |

Not core: argument tables, command lines, wording, the Composer baseline *selection*
(the split itself is in the gate), documents.

## 10. If the maintainer answers an open question differently

| Question (D§11) | Other answer | What changes |
|---|---|---|
| 1 old findings | count everything | T8 does not set a baseline; gate tests 14–15 stay (the mechanism remains for later); one output line dropped |
| 2 gem / pip scope | full tree as on an empty machine | T4: `GEM_HOME`/`GEM_PATH` to an empty temp folder (already observed to work); T5: pip `--ignore-installed` in the dry run (new probe); where lines change |
| 3 Go standard library | counts | T7 drops `stdlib` from `TREE_SKIP`; one line in T2 |
| 4 Go without a version | outside: stop with a hint; inside: means `go get` | T7 mode C becomes a refusal (smaller); "inside = go get" is a new mode with a project-copy `go get` — new probe, roughly doubles T7 |
| 5 npm in the project now | yes | new probes for pnpm, yarn, bun lock-only switches; T3 becomes four resolvers with project copies and a baseline — a wave of its own |
| 6 pip prebuilt only | no | T5 keeps today's commands; `add pip` cannot promise that no package code runs during the check, and D§5.2 has to say so in the output |
| flag name / retries | other | T1/T2 constants and T10 text only |
