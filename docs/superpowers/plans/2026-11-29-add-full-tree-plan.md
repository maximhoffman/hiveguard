# `hiveguard add`: the whole tree for every manager — task plan

Fourth version, amended 2026-12-01 after the wave 0 probes (third version: commit
`0e1626a`; second: `fa98268`). Design:
`docs/superpowers/specs/2026-11-29-add-full-tree-design.md` (sections are cited as D§n,
the maintainer's decisions of 2026-12-01 as D1–D7, D§11; the open questions as Q8, Q9,
D§14).
Every task below is written to be handed to an agent that has not seen the design
session: read the cited design sections first, they are the specification.

## 0. Answer first

### 0.1 What changed since the third version (wave 0 results)

Wave 0 is done: P1, P2, P4, P5 ran, P3 (this amendment) brought the design and the plan
in line with them. Verdicts: D§9.2.

| Third version | This version | Probe |
|---|---|---|
| wave 0 → wave 1 | a **wave 0b** of two probe tasks (P6, P7, sonnet) runs next to wave 1; each of its probes blocks one named task and nothing else | D§9.3 |
| T5 pip: arguments passed through; opus, opus review | T5 builds an **argument reader** (flags, requirement and constraint files, pip configuration) that refuses local paths, archives and URLs before pip starts; opus, **plus a Fable seat on the reader** (core E). Waits for Q8 and probe Y4 | V1 |
| T12 yarn: generation from `yarn --version`, four settings, `-W` for both | Yarn 1 / Yarn 4+ only (2 and 3 unchecked), six settings, `-W` Yarn 1 only, a `node_modules` tripwire; **plus a Fable seat on the generation choice** (core E) | N3 |
| T3 pnpm: three switches, two files written | one line with `--store-dir`; inside a workspace pnpm installs into the copy — note line; the workspace part waits for Q9 and probe N6 | N2 |
| T13 uv: "dynamic" recognised from uv's message | recognised from the manifest before uv starts (in T11's table); tool-form specs validated and named packages required; project form waits for probe U3 | U1, V3 |
| T1 gate: one scanner command line | `--no-call-analysis=go` when a lock is a `go.mod`; new tests 24–27 | V5 |
| T11: stops = files | plus two content stops (uv `dynamic`, Composer `path` repository) | U1, V8 |
| T7 go: workspace test inside the check, main-module target from Go's message | both decided before `go list` runs; waits for probe G1; a second dim Go line | V6, V5 |
| T4 gem: "nothing to check" for an empty list; D2 where line | no empty-list case; pairs de-duplicated; new where line | V7a, V7b |
| T8 Composer: last line as message; global `repositories` in one place | message selection; three locations; resolution-changing global settings stop; Composer ≥ 2.9 refusal has its own reason; project `path` repository stops | V8, V9, V11 |
| counts "equal the scanner, else number of specs" | counts are floors, rule fixed per lockfile (D§5.1, D§5.3) | N5, U2, V4 |
| §1: tests use stubs | plus the **guard rule**: nobody shims, skips or routes around the bumblebee guard | P4's method |
| critical core A–D | **A–E** (§9) | N3, V1 |

### 0.2 What changed since the second version

| Second version | This version | Why |
|---|---|---|
| ten tasks, two probe tasks, ten probes | **thirteen tasks, four probe tasks, twenty probes** | D5: npm, pnpm, yarn, bun, pip and uv resolve in the context of the current project in this build |
| T3 "node resolver": sonnet, npm in an empty folder for all four | T3 (npm, pnpm) and **T12** (yarn, bun), both **opus**, each manager resolving with itself in a project copy | D5 — no longer mechanical |
| T5 "pip and uv" in one file | T5 (pip, the target Python) and **T13** (uv, tool form and project form), separate files, both opus | D5; two files so that they run in parallel |
| the project copy lived inside the Composer task | **T11**: one shared project-copy helper, wave 1, opus, Fable seat (new critical core D) | D5 makes it the main path of six managers |
| gate: baseline split used by Composer | gate: split used by six managers; a named package always counts; an invalid baseline is refused | D1 |
| §10 "if the maintainer answers differently" for six questions | the six answers are decisions; §10 covers the one new open question and the two probes D6 depends on | answers of 2026-12-01 |

### 0.3 The build

Thirteen tasks in six waves, plus the probe tasks. Wave 0 (done) was probes only: twenty
facts about third-party tools the design could not back with a recorded run. Wave 0b is
seven follow-up probes (D§9.3) that run beside wave 1. Nothing that depends on a probe
starts before its result is written down. Waves 1 and 2 build the critical core — the
gate and the project copy side by side, then the flow — each with a Fable review. Wave 3
is seven resolver files that touch no common file and run in parallel; wave 3b adds yarn
and bun to the node file T3 created. Wave 4 is the live checks and the documents. Then
one Fable review of the whole branch.

The branch is **not usable from the commit of T2 (wave 2) until the end of wave 3b.**
Until T2 is committed `add` behaves exactly as today (T1 and T11 only add files nobody
loads). From T2 on, the old command is gone and `add` answers "could not be checked:
internal: no resolver for <manager>" for every manager whose resolver is not committed
yet — after wave 3 that is still yarn and bun. Nothing is merged before the final review.

| Wave | Task | What | Model | Files (owner) | Review |
|---|---|---|---|---|---|
| 0 ✔ | P1 | host probes V1–V7a (pip, uv tool, npm, scanner, go, gem) | sonnet | `docs/audit/2026-12-01-add-tree-probes-P1.md`, fixtures | done |
| 0 ✔ | P2 | Docker probes V7b, V8, V9, V11 (RubyGems, Composer) and N3 (yarn, both generations) | sonnet | `…-probes-P2.md`, fixtures | done |
| 0 ✔ | P4 | host probes N1, N2, N4, N5 (npm, pnpm, bun in a project copy; the scanner on their lockfiles) | sonnet | `…-probes-P4.md`, fixtures | done |
| 0 ✔ | P5 | host probes Y1–Y3, U1, U2 (pip's target Python; `uv add` in a project copy) | sonnet | `…-probes-P5.md`, fixtures | done |
| 0 ✔ | P3 | amend the design and this plan from the probe results | fable | the design file, this plan | done (this version) |
| 0b | P6 | follow-up probes Y4 (pip configuration), U3 (uv and build backends), G1 (go module path) | sonnet | `docs/audit/2026-12-01-add-tree-probes-P6.md`, fixtures | read by the orchestrator; **blocks T5, T13 project form, T7** |
| 0b | P7 | Docker follow-up probes N6 (pnpm workspace), G2 (gem, installed dependency), C1, N7 (optional) | sonnet | `…-probes-P7.md`, fixtures | read by the orchestrator; **N6 blocks the pnpm workspace part of T3** |
| 1 | T1 | the gate, bounded run, retry, test helpers | opus | `bin/add-gate.sh`, `tests/add-helpers.sh`, `tests/add-gate.test.sh` | **fable** (core A) |
| 1 | T11 | project detection and copy | opus | `bin/add-project.sh`, `tests/add-project.test.sh` | **fable** (core D) |
| 2 | T2 | flow, outcome decision, flags, exit codes, install step | opus | `bin/safe-add`, `tests/add-flow.test.sh` | **fable** (core B) |
| 3 | T3 | node resolver: shared part, npm, pnpm | opus | `bin/add-resolve-node.sh`, `tests/add-node.test.sh` | opus |
| 3 | T4 | gem resolver | sonnet | `bin/add-resolve-gem.sh`, `tests/add-gem.test.sh` | fable, readings only (core C) |
| 3 | T5 | pip resolver, with the argument reader | opus | `bin/add-resolve-pip.sh`, `tests/add-pip.test.sh` | opus + **fable, the argument reader only (core E)** |
| 3 | T13 | uv resolver, tool form and project form | opus | `bin/add-resolve-uv.sh`, `tests/add-uv.test.sh` | opus |
| 3 | T6 | cargo resolver | opus | `bin/add-resolve-cargo.sh`, `tests/add-cargo.test.sh` | opus + fable, lockfile states only (core C) |
| 3 | T7 | go resolver, three modes | opus | `bin/add-resolve-go.sh`, `tests/add-go.test.sh` | opus + fable, mode B transfer only (core C) |
| 3 | T8 | Composer resolver and install | opus | `bin/add-resolve-composer.sh`, `tests/add-composer.test.sh` | opus |
| 3b | T12 | node resolver: yarn (1 and 4+), bun | opus | `bin/add-resolve-node.sh` (after T3), `tests/add-node-yarn-bun.test.sh` | opus + **fable, the Yarn generation choice only (core E)** |
| 4 | T9 | labelled live checks (network, Docker) | sonnet | `tests/integration/add-live.sh`, `tests/integration/README.md` | final review only |
| 4 | T10 | README, CHANGELOG | sonnet | `README.md`, `CHANGELOG.md` | final review only |
| 5 | R | whole-branch review, then one fix wave | fable; fixes opus, re-review sonnet | — | — |

Why the models moved: T3 was "call npm in an empty folder" and is now two managers in a
project copy with a baseline and three modes (project, outside, global); T12 is three
command lines of which one unpacks packages and one manager that is not installed on this
machine; T5 chooses the interpreter the install writes to; T13 has two forms. None of
them is mechanical. T4 stays on sonnet: its only hard part is carried over verbatim.

What the probes moved (fourth version): no implementation task changed its model. Two
gained a narrow Fable seat — T5 (the pip argument reader) and T12 (which Yarn is
running) — because a mistake there makes the check itself run a package's code and no
later step can catch it (D§8 E). Both seats read one function and its tests, not the
file. Wave 0b is sonnet: running commands and recording output.

**What waits for what** (everything not listed starts as planned):

| Task | Waits for |
|---|---|
| T5 | the answer to Q8 (D§14) and probe Y4 |
| T13, project form | probe U3 (the tool form starts with wave 3) |
| T7 | probe G1 |
| T3, pnpm inside a workspace | the answer to Q9 and probe N6 (npm, and pnpm outside a workspace, start with wave 3; until then a `node_modules` in the pnpm copy is "could not be checked") |
| T10, the gem paragraph | probe G2 (wording only) |

File serialization: every file has one owner per wave. The only file with two owners is
`bin/add-resolve-node.sh` — T3 in wave 3, T12 in wave 3b, never at the same time.
`bin/add-project.sh` is written in wave 1 and only *called* later; a resolver task that
needs a change in it reports to the orchestrator.

## 1. Rules for every task

- **bash 3.2.** No associative arrays, no `mapfile`, no `${var,,}`, no `timeout`. An array
  that may be empty is expanded as `"${arr[@]+"${arr[@]}"}"` — the missing guard is defect
  P15 of this very file.
- **Fail closed.** Any branch that does not positively establish "checked" must end in
  "could not be checked". No `|| true` on a resolver or scanner call, no `2>/dev/null` on
  one (capture to a file), no default value that reads as an empty result.
- **Only `bin/safe-add` prints an outcome line and decides to install** (D§8 B). Resolver
  files, the project helper and the gate return status and set variables; they print
  nothing except through the helpers of §2.3.
- **No manager is ever started in the user's project during the check** (D§4.1). A
  resolver that needs the project calls `hg_project_prepare` and works in the copy.
- **Tests:** `tests/*.test.sh`, run by `bash tests/run.sh`; isolated `HOME=$(mktemp -d)`;
  no network; no real manager and no real scanner — stubs on `HIVEGUARD_TOOL_PATH`
  (§2.4). Assertions compare text with colour codes stripped. A test that needs the
  network or Docker goes to T9, never into `tests/*.test.sh`.
- **No real install on the host** in any test or probe. Probes that install run in Docker
  or in a temp folder that is deleted.
- **The bumblebee guard is never shimmed, skipped or routed around** — by an
  implementer, a tester or a probe. On the maintainer's machine `npm`, `pnpm`, `yarn`,
  `bun`, `pip` and `go` are shell functions of that guard; in a non-interactive shell
  they can exit 127 (`command not found: _bb_node_guard`), which is a loading miss, not
  a finding: prefix the command with `source ~/bin/bumblebee-guard.sh &&`. Forbidden:
  a wrapper earlier on `PATH` that intercepts the guard's steps (wave 0's node probe did
  this to read markers — not again), calling a raw binary to get past the guard for
  anything that installs, adds or updates, unsetting its functions, or editing it. The
  unit tests run stub managers only, and the sandbox copy of `bin/` carries the guard
  file **as shipped, untouched**: in the isolated `HOME` it finds no threat catalogue,
  says "Gate skipped" on stderr and passes the stub through unchanged. A test that
  fails because the guard did not pass through on some machine is reported, not worked
  around. **If a test or a
  probe cannot be made without getting around the guard, the task stops and reports**;
  the orchestrator moves the case to Docker, where the guard is not installed, or drops
  it. Product code is a different matter and is fixed by the design (D§6.1): the check
  calls the managers directly with their own safety switches; the install step sources
  the guard as today.
- **One owner per file** (table above). A task that needs a change in a file it does not
  own reports it to the orchestrator instead of editing.
- Wave 3 agents work in the same worktree on disjoint files; **the orchestrator commits**,
  one commit per task, conventional-commit subject, the repository's trailer. Before each
  commit: `bash -n` on every changed script, `bash tests/run.sh` green.
- Reviewer reports: at most 40 lines — verdict, blocking findings with file and line,
  non-blocking findings as a list. Findings that touch neither the critical core nor
  fail-closed behaviour go to the log for the single fix wave after R.
- No TODO comments; an unresolved point goes into the task report.

## 2. Shared contracts (fixed here so waves 1–3 can run in parallel)

### 2.1 Files and loading

`bin/safe-add` sources `bin/add-gate.sh`, `bin/add-project.sh` and exactly one resolver
file, chosen by manager:

| Manager | File | Family name in function names |
|---|---|---|
| npm, pnpm, yarn, bun | `add-resolve-node.sh` | `node` |
| pip | `add-resolve-pip.sh` | `pip` |
| uv | `add-resolve-uv.sh` | `uv` |
| gem | `add-resolve-gem.sh` | `gem` |
| cargo | `add-resolve-cargo.sh` | `cargo` |
| go | `add-resolve-go.sh` | `go` |
| composer | `add-resolve-composer.sh` | `composer` |

A gate, project or resolver file that is missing, or a resolver that does not define both
functions → "could not be checked", reason `internal: no resolver for <manager>`. A
resolver file that does not handle one of its managers yet (yarn and bun between waves 3
and 3b) returns the same reason from its plan function. The Homebrew formula installs the
whole `bin/` folder, so new files ship without a formula change (T10 confirms by reading
`packaging/hiveguard.rb`).

### 2.2 Resolver interface

Set by `safe-add` before any call: `MGR`, `USER_ARGS` (array: everything after the
manager, hiveguard's own flags removed), `TMP` (the run's temp folder, removed by a trap),
`HG_TIMEOUT`, `HG_CWD` (`pwd -P` of the folder the user is in), `HG_USER_PATH` (the `PATH`
hiveguard was called with, before anything is prepended to it — D§5.2).

`hg_plan_<family>` — pure: no network, no manager call, no file outside `$TMP`.

| Return | Must set |
|---|---|
| 0 | `PKG_LABEL` (comma-separated, for the first output line), `INSTALL_ARGV` (array, the exact install command), optionally `INSTALL_ARGV_UNCHECKED` (the command under `--allow-unchecked`; default = `INSTALL_ARGV`) |
| 1 | `UNCHECKED_REASON` (one line, D§2.4), optionally `UNCHECKED_HINT`; `INSTALL_ARGV` still set when a plain install command exists, so that `--allow-unchecked` has something to run |
| 2 | `USAGE_MSG` |

`hg_resolve_<family>` — runs the manager through `run_bounded`.

| Return | Must set |
|---|---|
| 0 | `TREE_LOCKS` (array of absolute paths, each file named so the scanner recognises it), `TREE_MIN` (parallel array, integers ≥ 1), `TREE_BASE` (parallel array, a baseline lockfile path or empty), `TREE_BASE_SUM` (parallel array, the checksum `hg_project_prepare` recorded, or empty), `TREE_NAMES` (array, may be empty), `TREE_FOLD` (`exact`, `lower`, `cargo` or `pep503`), `TREE_SKIP` (array, may be empty), `TREE_WHERE` (one line, D§5), optionally `TREE_NOTES` (array of dim lines), `TREE_NOLOCK` (the lockfile's name when a project has none — prints the "no lockfile" line), `TREE_COUNT_FMT` (cargo's two-number line) |
| 1 | `UNCHECKED_REASON`, optionally `UNCHECKED_HINT` |
| 3 | `NOTHING_TEXT` (D§2.6) |

Resolvers may replace `INSTALL_ARGV` in `hg_resolve_*` (go mode C adds `@latest`; pip
puts the chosen Python in front).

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
- `hg_first_line <file> <ere> [<skip-ere>]` — first line matching, trimmed, cut at 200
  characters and at the first `<`; when nothing matches, the last non-empty line that
  does not match `<skip-ere>` (a tool's usage line or notice — D§2.4: "the last line" is
  never taken unfiltered). `hg_last_line <file> <ere>` — the last line matching (pip).
- `hg_resolve_failed <manager> <exit> <message>` — sets the standard reason
  `<manager> could not resolve the tree (exit N): <message>`; exit 124 becomes
  `resolving took longer than <S>s`.
- `hg_sum <file>` — the file's SHA-256 (`shasum -a 256`), used by the gate and by the
  project helper so that both compute it the same way.
- `hg_gate_scan` — reads the `TREE_*` variables. Returns 0 with `GATE_JSON` (path of the
  filtered copy, D§3 last paragraph), `GATE_COUNT` (distinct packages counted),
  `GATE_PREEXISTING` (packages with findings left out by the baseline), `GATE_STDLIB`
  (advisories on the skipped Go standard library; **empty, not 0, when the scanner did
  not list `stdlib` at all** — `safe-add` then prints the "not covered" Go line of
  D§2.4 for `MGR=go`); returns 1 with `UNCHECKED_REASON`.

### 2.4 Test helpers in `tests/add-helpers.sh` (T1; not a `.test.sh`, sourced by tests)

- `add_sandbox` — temp dir with a copy of `bin/`, an isolated `HOME`, a `stubs/` folder
  exported as `HIVEGUARD_TOOL_PATH`, cleanup trap; `jq` is taken from the real `PATH`.
- `stub_tool <name> <exit> [<stdout-file>] [<stderr-file>]` — a stub that records its
  argv (one argument per line) to `stubs/<name>.argv`, its cwd to `stubs/<name>.cwd` and
  its environment to `stubs/<name>.env`, prints the files, exits with the code.
  `stub_script <name>` installs a here-doc body for stubs that must write a lockfile.
- `stub_osv <exit> <spec-file> [<stderr-file>]` — a stub `osv-scanner` that builds its
  JSON from a spec (`<index of -L> <name> <version> [<advisory id> <cvss>]…` per line)
  using the real paths of its `-L` arguments, so that gate rule 3 is exercised with true
  paths. Fixtures with `@LOCK@` (`osv-failed-403.json`, `osv-composer-guzzle.json`,
  `osv-cargo-time.json`) can be served the same way with the placeholder replaced.
- `run_add <args…>` — runs the sandbox `safe-add`, captures stdout, stderr, exit code,
  strips colours. `check <label> <condition>` as in the existing tests.
- `assert_not_run <stub>` — fails if `stubs/<stub>.argv` exists (used for "nothing was
  installed").
- `assert_tree_unchanged <dir> <listing-file>` — compares a checksum listing of a folder
  with one taken earlier (used for "the project was not touched").

### 2.5 Project helper in `bin/add-project.sh` (T11), used by node, uv, Composer

- `hg_project_prepare <manager>` — implements D§4.1 from `HG_CWD`. Returns 0 with
  `PROJ_MODE` = `project` or `none`. For `project` it has made the copy and sets
  `PROJ_ROOT` (the real copy root), `PROJ_COPY` (`$TMP/<manager>/proj`), `PROJ_COPY_CWD`
  (the folder of the copy that corresponds to `HG_CWD`), `PROJ_NEW_LOCK` (where the
  manager will write the lockfile in the copy), `PROJ_BASE` (`$TMP/<manager>/before/<lock>`
  or empty), `PROJ_BASE_SUM`, `PROJ_LOCK_NAME`. Returns 1 with `UNCHECKED_REASON` for the
  stops of D§4.1.
- `hg_project_empty <manager>` — makes `$TMP/<manager>/proj` for the "outside a project"
  mode (node: with the `hiveguard-resolve` `package.json` of D§5.1) and sets `PROJ_COPY`,
  `PROJ_COPY_CWD`, `PROJ_NEW_LOCK`.
- `hg_project_verify` — after resolution: returns 1 with the `internal: … changed during
  the check` reason when a checksum of the real manifest or lockfile differs from the one
  taken by `hg_project_prepare`. **Called by `safe-add` itself** after every successful
  `hg_resolve_*` when `PROJ_MODE=project`, so that no resolver can forget it.

The manifest limit is `HIVEGUARD_ADD_MAX_MANIFESTS` (default 2000; tests lower it).

## 3. Wave 0 — probes (done 2026-12-01) and wave 0b

**Status.** P1, P2, P4 and P5 ran; their documents are
`docs/audit/2026-12-01-add-tree-probes-P1.md`, `-P2.md`, `-P4.md`, `-P5.md` ("the probe
documents" below), the verdict per probe is in D§9.2, and P3 has amended the design and
this plan. The task texts of P1–P5 are kept as the record of what was asked. **Wave 0b
(P6, P7) is at the end of this section and is the part still to run.**

Each probe task writes its own document `docs/audit/2026-12-01-add-tree-probes-<part>.md`: per probe the exact command, exit code, the relevant
output (personal paths replaced by `$HOME`, `$TMP`), and a one-line verdict **confirmed /
contradicted / different in detail** against the claim in D§9. Outputs worth keeping
become fixtures under `tests/fixtures/add-tree/`. Each probe has a time box of 20
minutes; a probe that cannot be completed is reported as "not established", which counts
as contradicted. All four tasks run in parallel. Acceptance for each: every listed probe
has a section with a verdict line; no file outside the temp folders, its document and the
fixtures folder changed (`git status` shown in the report).

For the project-copy probes (N1–N4, U1) the fixture project is the same shape for every
manager: a root manifest with one pinned, older dependency and its lockfile; root
lifecycle scripts (`preinstall`, `install`, `postinstall`, `prepare`) that each write a
marker file; a registry setting file with a scoped registry; one workspace variant (root
plus two members). The copy is made by hand exactly as D§4.1 lists it, and each probe
records the same five things: **the exact command, markers (none may appear), a listing
of every file written, behaviour in the workspace variant, exit codes and messages**.

### P1 — host probes (sonnet)

No installs: every command is a dry run, a resolution in a temp folder, or a read.

| Id | Do | Record |
|---|---|---|
| V1 | Rebuild audit probe P06's fixture (a local source package whose `setup.py` writes a marker file; see `docs/audit/2026-11-30-probe-results.md`, P06). Run `python3 -m pip install <it> --only-binary=:all: --dry-run --quiet --report F`, then the same for a registry package with wheels, and for one that depends on the local source package | marker absent or present; exit codes; the last `ERROR:` line and whether it names the package |
| V2 | The same command for: one package with dependencies; two packages; `-r reqs.txt`; a package already installed in a throwaway `python3 -m venv` (use that venv's python) | the report's `install[]` shape (`metadata.name`, `metadata.version`, `is_direct`); empty list or not; save a trimmed report as `pip-report-requests.json` |
| V3 | P06's fixture through `uv pip compile - --no-build` and, into a temp tool folder (`UV_TOOL_DIR`, `UV_TOOL_BIN_DIR`), through `uv tool install --no-build` | marker absent or present for both; exit codes; messages |
| V4 | In a temp folder with the `hiveguard-resolve` `package.json`: `npm install express left-pad --package-lock-only --ignore-scripts --no-audit --no-fund`; again with `--registry https://registry.npmjs.org`. Count with `jq` as in D§5.1 and compare with `osv-scanner scan source --all-packages --format json -L package-lock.json` | both counts for two trees; any difference with the names that differ |
| V5 | Scanner: (a) stderr of a normal clean run and a normal findings run; (b) two `-L`, one of them unreadable: exit code, JSON, stderr; (c) `--all-packages` on `tests/fixtures/add-tree/composer-guzzle-6.5.0.lock.json` copied as `composer.lock`: number of packages listed; a lock with `packages-dev`; (d) a hand-written `go.mod` with only `module`, `go` and a `require` block: listed or not, and what the `stdlib` entry's version is; (e) two `Cargo.lock` in different folders in one run: two `results[]` or one; (f) a `package-lock.json` of a project with no dependency: exit code, stderr, what is listed | each answer; the service may refuse (403) — retry up to three times and say how many it took |
| V6 | go, with `GOMODCACHE` in a temp folder, `GOFLAGS=-modcacherw GOTOOLCHAIN=local GOWORK=off`: in a temp module that requires `rsc.io/quote`, copy `go.mod` + `go.sum` elsewhere and run the D§5.6 mode B `go list` for (a) a package of a required module, (b) a package of no required module, (c) a target in the main module (needs source — expect failure in the copy), (d) a module with `replace … => ../local`. Also `go env GOMOD` and `go env GOWORK` inside and outside a module, and `go install rsc.io/quote` (no version) outside a module **with `GOBIN` set to a temp folder** | exit codes, messages, checksum of the copied `go.mod`/`go.sum` before and after, save `go-list-modb.txt` |
| V7a | `gem install --explain rack sinatra`; `gem install --explain <a gem that is installed>`; with `GEM_HOME`/`GEM_PATH` pointing at an empty temp folder | output and exit codes |

### P2 — Docker probes (sonnet)

| Id | Do | Record |
|---|---|---|
| V7b | `ruby:3.3` image: `gem --version`, `gem install --explain sinatra`, two gems, an installed gem, a platform gem (`nokogiri`) | output; save as `gem-explain-current.txt`, `gem-explain-platform.txt` |
| V8 | `composer:2.8` image, the probe-3 fixture of `docs/audit/2026-11-30-composer-docker-probes.md` (root scripts that write markers; a global plugin): the exact command of D§5.7. Then probe 4's project copied **without** `vendor/` and with it: compare the two `composer.lock`. Then two specs with `--dev` in one call. Then list the temp cache folder | markers; lock equality (hash); `packages-dev` content; cache contents |
| V9 | `composer:latest` (record the version; it must be ≥ 2.9, otherwise install the newest in the container): `composer require guzzlehttp/guzzle:6.5.0 --no-install …` with the D§5.7 flags | resolves or refuses; exit code; message; any switch named in the message or in `composer require --help` |
| V11 | `composer config --global --list --source` and `composer config --global home` in the image; from Composer's own help text or source in the image, the home-folder rule for macOS | the list of folders to check on macOS |
| N3 | `node:22` image (it carries Yarn 1; a second fixture with `"packageManager": "yarn@4…"` and `corepack enable` for the newer line; record both versions). Yarn 1: is there any mode that resolves without unpacking (`yarn add --help`, `yarn install --help`); then the D§5.1 Yarn 1 line in the fixture copy. Newer Yarn: the D§5.1 line with its four environment variables. For both: the five things; root `add` in the workspace variant without and with `-W`; what `yarn --version` downloads when the project pins a version; a `.yarnrc.yml` with `yarnPath` pointing at a file that was / was not copied; a `.yarnrc.yml` with `plugins:`; an install started in a sub-folder without `package.json`. Save both `yarn.lock` results as fixtures | the five things per generation; whether Yarn 1 left anything outside the two temp folders and the copy |

### P4 — node probes on the host (sonnet)

npm 11.20, pnpm 11.23 and bun 1.4.4 are installed. Everything runs in temp folders; the
user-level configuration is left as it is. If a manager is a shell function in the probe
shell, source the guard as the repository's notes say — do not call a raw binary around
it for anything that installs.

| Id | Do | Record |
|---|---|---|
| N1 | npm, the fixture copy: `npm install left-pad --package-lock-only --ignore-scripts --no-audit --no-fund`. Then: the same in a full copy that also has `node_modules` — compare the two lockfiles; the workspace variant from the root with `-w <member>` and from the member's folder; a lockfile of version 1; an unknown package; a peer conflict; a private-scope spec with the scoped registry pointing at an unreachable host (the request must go to that host, not to the public registry); `npm install left-pad` in a sub-folder without `package.json` of a temp project (a real install, in the temp folder): where it lands | the five things; that the pinned dependency kept its version; lock equality; the landing folder |
| N2 | pnpm: `pnpm add --help` and `pnpm install --help` for `--lockfile-only`; `pnpm add left-pad --lockfile-only --ignore-scripts --ignore-pnpmfile` in the fixture copy; a `.pnpmfile.cjs` whose hook writes a marker, with and without `--ignore-pnpmfile`; the workspace root without and with `-w`, and a member folder; `patchedDependencies` naming a file that is not in the copy; `"packageManager": "pnpm@<another version>"`; the sub-folder case | the five things; **whether `pnpm add` has a lockfile-only form at all**; markers of the hook; messages |
| N4 | bun: `bun add left-pad --lockfile-only --ignore-scripts` in the fixture copy (text `bun.lock`); a project that has only a binary `bun.lockb` (make one with `bun install --lockfile-only --save-binary-lockfile` if that switch exists, else skip and say so); workspace variant; `bunfig.toml` scoped registry; the sub-folder case | the five things; what bun writes for the binary-lockfile project |
| N5 | For `pnpm-lock.yaml`, `bun.lock` (from N2, N4, two trees each: `left-pad` and `express`) and the two `yarn.lock` fixtures P2 saved (run this part after P2, or on fixtures written by hand from Yarn's documented format if P2 is late — say which): the count rule of D§5.1 computed with `awk` / `jq`, against `osv-scanner scan source --all-packages --format json -L <file>`; a baseline and a new lockfile of the same name in two folders in one run; how workspace members are listed | per lockfile: both counts, names that differ; one or two `results[]` |

### P5 — python probes on the host (sonnet)

| Id | Do | Record |
|---|---|---|
| Y1 | A throwaway `python3 -m venv V`; install an old `urllib3` into it (real install, inside the temp venv). Checksum listing of `V/lib`. `VIRTUAL_ENV=V V/bin/python -m pip install requests --only-binary=:all: --dry-run --quiet --report F`. Listing again. Then `V/bin/python -c 'import sys; print(sys.prefix); print(sys.prefix != sys.base_prefix)'`, and the same one-liner with the Homebrew `python3` | listing equal or not; whether `urllib3` with its new version is in `install[]`; the two outputs |
| Y2 | The Homebrew `python3 -m pip install requests --only-binary=:all: --dry-run --report F` (no venv): refused or not, exit code, message. `uv venv U` in a temp folder: `U/bin/python -m pip --version` (exit code, message); the content of `U/pyvenv.cfg` | as listed |
| Y3 | In a temp folder with `requirements.txt` (`idna==2.0`) and a `pyproject.toml` that depends on `idna<3`: `V/bin/python -m pip install requests --dry-run --report F` | the `idna` version in the report with and without the two files |
| U1 | A temp uv project (`uv init`, `uv add 'idna<3'` — real, inside the temp folder). Copy only `pyproject.toml`, `uv.lock`, `.python-version`. In the copy, with `UV_PROJECT_ENVIRONMENT=$TMP/env`: `uv add requests --no-sync --no-build`. Then: P06's source fixture as a dependency; a project with `dynamic = ["version"]`; a workspace (root and one member, `pyproject.toml` files only) from the root with `--package` and from the member folder; an unknown package; a conflicting spec; `uv add requests` in an empty folder | the five things; whether `idna` kept its pin; whether an environment is created and where; messages; save the resulting `uv.lock` as a fixture |
| U2 | `osv-scanner scan source --all-packages --format json -L uv.lock` on the U1 result and on one larger project: the count rule of D§5.3 against the scanner's list; how the project itself and a workspace member are listed | both counts; names that differ |

### P3 — design amendment (fable) — done

Triggered by any "contradicted" or "not established". Input: the probe documents. Output:
the fourth version of the design and of this plan. **V1 contradicted is a maintainer
question, not only an amendment** (D6): it is Q8 in D§14, the design and T5 are written
for its recommended answer, and T5 does not start before the maintainer has answered.
V3 held. N2 was contradicted for workspaces only: Q9, and the pnpm workspace part of T3
waits.

### Wave 0b — follow-up probes (sonnet; run beside wave 1)

Same form as wave 0: per probe the exact command, exit code, relevant output with
personal paths replaced, a verdict line against the claim in D§9.3, fixtures worth
keeping under `tests/fixtures/add-tree/`, a 20-minute time box, "not established" counts
as contradicted. Rules of §1 apply, the guard rule above all: **anything that installs,
adds or updates runs in Docker** (no guard there, nothing to get around); on the host
only read-only commands and dry runs. A probe whose result is "contradicted" goes back
to a short Fable amendment before the task it blocks starts.

#### P6 — `docs/audit/2026-12-01-add-tree-probes-P6.md`

| Id | Do | Record | Blocks |
|---|---|---|---|
| Y4 | `python:3.13` image, a throwaway `python -m venv`. (a) `python -m pip config list` with nothing set; with `PIP_CONSTRAINT=/tmp/c.txt`, `PIP_REQUIREMENT=/tmp/r.txt`, `PIP_NO_BINARY=:all:`, `PIP_FIND_LINKS=/tmp/w`, `PIP_EDITABLE=/tmp/pkg` set one at a time; with the same keys in a file named by `PIP_CONFIG_FILE` (`[global]` and `[install]` sections); `python -m pip config debug`. (b) For constraint and requirement: a dry run (`pip install requests --only-binary=:all: --dry-run --quiet --report F`) with the setting — does the report change (a constraint `idna==2.10`; a requirement file naming P06's local source fixture with a marker)? (c) the same local fixture named only through `PIP_REQUIREMENT`: marker present or absent | per setting: the exact line `pip config list` prints (key name and value, and whether environment settings appear in it at all); report difference; marker | **T5** |
| U3 | `ghcr.io/astral-sh/uv` image (record the version). A project with fully static metadata whose `[build-system]` names a local marker backend through `backend-path` (the backend's hooks write a marker file) — copy only `pyproject.toml`, `uv.lock`, `.python-version`: `uv add requests --no-sync --no-build`. Then: `requires = ["setuptools"]` and static metadata (is setuptools downloaded or run: uv's cache listing before and after); a workspace whose **member** has `dynamic = ["version"]`, add at the root with and without `--package`; `tool.uv.package = false`; `uv add --help` searched for any switch that forbids building the project itself, and each candidate (`--no-build-package <project>`, `--no-editable`, `--frozen`) tried on the `dynamic` project | per case: exit code, message, marker, whether a build tool was downloaded | **T13 project form** |
| G1 | host, read-only: in a temp module, `go mod edit -json` — the output, a checksum of `go.mod` before and after; the same with `GOFLAGS=-mod=mod`, inside a folder under a `go.work`, and for a `go.mod` with a comment before the `module` line | the field that holds the module path; unchanged checksums; exit codes | **T7** |

#### P7 — `docs/audit/2026-12-01-add-tree-probes-P7.md` (Docker)

| Id | Do | Record | Blocks |
|---|---|---|---|
| N6 | `node:22` image with pnpm 11 (record the version). The wave 0 workspace fixture. (a) What switches the behaviour on: `pnpm-workspace.yaml` with a `packages:` list; the file without that key; no file but another package's folder next to it — `pnpm add left-pad --lockfile-only --ignore-scripts --ignore-pnpmfile` in each: is a `node_modules` created. (b) The D§5.1 pnpm line with `--store-dir /tmp/hg/pnpm/store` in the workspace: a checksum listing of `$HOME`, of pnpm's default store and cache folders and of `/tmp` outside `/tmp/hg` before and after. (c) A registry package that has an install script (for example `esbuild` or `core-js`) added in the workspace with the same line: any sign that the script ran (its output file, a process log with `strace -f -e trace=execve` if available). (d) The lockfile from the line against the lockfile from a real `pnpm add` in a second copy. (e) `pnpm add --help`, `pnpm install --help`: any resolve-only form; try `pnpm add --resolution-only` | per part: the answer; every path written outside `/tmp/hg` and the copy | **T3, pnpm in a workspace** |
| G2 | `ruby:3.3` image. Install `rack` 3.2.9 (the version `sinatra` picks) — real, in the container; `gem install --explain sinatra`: is `rack` on the list? Install only an older satisfying `rack` (per sinatra's requirement) instead: listed, and at which version? Then the real `gem install sinatra` in each state: what it installs | the two lists; what the install did | nothing — README wording (T10) |
| C1 | optional. A `composer` image where `svn` is removed, and one where it is present: is `$HOME/.subversion` created by the D§5.7 command | yes / no per image | nothing |
| N7 | optional. `node:22`, fixtures pinned to `yarn@2.4.3` and `yarn@3.8.7`: the six-setting line of D§5.1 — the five things of wave 0, and a listing of `$HOME` before and after. A Yarn 4 project with an alias dependency (`"x": "npm:left-pad@1.3.0"`): the `yarn.lock` entry and the D§5.1 count against the scanner | per generation: writes, markers; the alias count | nothing — until it has run Yarn 2 and 3 stay "could not be checked" |

## 4. Wave 1

### T1 — the gate (opus; critical core A)

Read: D§2.4, §2.5, §3, §8; `bin/safe-add` as it is (for what is being replaced);
`bin/osv-daily` for the `HIVEGUARD_TOOL_PATH` seam; fixtures `osv-failed-403.json`,
`osv-cargo-time.json`, `osv-composer-guzzle.json`, `go-synthetic-clean.mod.txt`; probe
document P1, section V5 (what the real scanner does with a bad `-L`, an empty lockfile
and a `go.mod`).

Build `bin/add-gate.sh` (sourced, no top-level side effects, `set -u` safe) with the
helpers of §2.3 and `tests/add-helpers.sh` (§2.4).

`hg_gate_scan`, in this order:
1. `hg_need jq`, `hg_need osv-scanner "osv-scanner is not installed (brew install osv-scanner)"`.
2. Sanity of the input: at least one lock, every lock a non-empty file, every minimum an
   integer ≥ 1, array lengths equal; every baseline a file under a `before/` folder of
   `$TMP`, different from every lock, with `hg_sum` equal to its `TREE_BASE_SUM` →
   otherwise `internal: resolver handed over an invalid tree`.
3. Build the argv: `scan source --all-packages --format json`, then
   `--no-call-analysis=go` **exactly when the base name of a lock is `go.mod`** (D§3;
   written as one word with its value), then one `-L` per lock and per non-empty
   baseline. Run through `run_bounded`; attempt loop per D§2.5 (pauses from
   `HIVEGUARD_ADD_RETRY_PAUSES`, default `5 15`; the "retrying" line goes to stderr).
4. Rules 1–6 of D§3, each with its own reason text from D§2.4. Paths compared after
   `pwd -P` of the lock's folder.
5. Split per D§3 "new versus already in the project", including: a required name always
   counts; a baseline for which nothing is listed is no baseline. Write the filtered
   copy; set the `GATE_*` variables.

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
| 8 | exit 0, required name absent; and present under the `lower`, `cargo` and `pep503` folding rules (`Foo_Bar.baz` asked, `foo-bar-baz` listed) | rejected / accepted |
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
| 20 | baseline: package A in both, same version, with a finding, **and A is a required name** | counted: filtered copy holds A; `GATE_PREEXISTING=0` |
| 21 | baseline path equal to the lock; baseline outside a `before/` folder; baseline whose checksum differs from `TREE_BASE_SUM` | rejected, "internal", scanner **not** called |
| 22 | baseline for which the scanner lists nothing, new lock with a finding on a package | accepted; the package counts; `GATE_PREEXISTING=0` |
| 23 | baseline for which the scanner lists fewer packages than it holds | accepted; the packages missing from the baseline listing count as new |
| 24 | a lock named `go.mod` | the stub's argv contains the single word `--no-call-analysis=go`, before the first `-L`; with only a `package-lock.json` it does not |
| 25 | exit 127, **stdout empty**, stderr `failed to resolve path: stat …: no such file or directory` (V5b, one of two `-L` unusable) | rejected, one call (not service-looking), reason carries that stderr line |
| 26 | exit 127 with **valid JSON and no finding**, stderr with the `Failed to run code analysis (govulncheck)` line (V5d without the flag) | rejected (rule 1) — the flag of test 24 is the fix, the gate does not learn to accept 127 |
| 27 | the scanner lists **more** packages for a lock than its minimum, among them a name that is in the baseline at the same version (a workspace member) | accepted; the member is not counted as new |
| 28 | `stdlib` not listed at all → `GATE_STDLIB` empty; listed with two advisories → `2` and not in the filtered copy | as stated |

Fable review seat: the diff of `bin/add-gate.sh` and the test file, against D§3. The
questions to answer: is there any input for which `hg_gate_scan` returns 0 without the
scanner having listed the whole new tree? is there any input for which a package brought
or changed by the add, or a named package, ends up in "already in your project"? Does
the Go flag reach the scanner for every lock set that contains a `go.mod`, and only
then?

### T11 — project detection and copy (opus; critical core D)

Read: D§4.1 (the specification, including the per-manager table), D§5.1 "Where", D§5.3
project form, D§5.7 "Throwaway project", D§8 D; the node, python and Docker probe
documents for the sub-folder cases and the file lists (N1–N4, U1, V8). Runs in parallel
with T1 and does not depend on it: this file uses no gate helper except `hg_sum`, which
it defines itself when the gate file is not loaded (same one-line body), and its test
file carries its own `check`.

Build `bin/add-project.sh` (sourced, no top-level side effects, `set -u` safe) with the
three functions of §2.5. The per-manager lists of D§4.1 are **one table in this file**
(a `case` on the manager that sets the manifest name, the root files, the lockfile names,
the workspace file, the stop files, the content stop and whether the package folder is
"nearest above" or "current folder only"), so that the review reads them in one place.
The two **content stops** of D§4.1 are part of that table: uv — any copied
`pyproject.toml` matching `grep -Eq 'dynamic[[:space:]]*='` (a plain text match on
purpose); Composer — `jq` over `composer.json`: a `repositories` entry, in list or
object form, whose `type` is `path` or `artifact`; a `composer.json` that `jq` cannot
read → the "could not be copied" reason. Copy with `cp` of
regular files only; the search for manifests is one `find` that prunes `node_modules`,
`.git` and `.venv` and does not follow symbolic links.

Acceptance (`tests/add-project.test.sh`; real temp folders, no stubs needed):

| # | Given | Expect |
|---|---|---|
| 1 | manifest in the current folder, `.git` there | `project`; copy root = that folder |
| 2 | current folder is `src/` below the manifest | `project`; `PROJ_COPY_CWD` ends in `/src` and exists |
| 3 | member folder with a manifest, root with manifest, lockfile and workspace file, `.git` at the root | copy root = the root; both manifests in the copy at their relative paths; `PROJ_COPY_CWD` = the member's folder in the copy |
| 4 | a manifest in the folder **above** the one holding `.git` | returns 1, the "above the project" reason naming that path |
| 5 | no `.git` anywhere, manifest two levels up inside `HOME` | found; a manifest placed directly in `HOME` is not used as copy root and is reported by the "above" stop |
| 6 | no manifest up to the boundary | `none`, nothing copied |
| 7 | per manager row of D§4.1: the listed root files are copied when present; planted `node_modules/x/package.json`, `vendor/`, `.venv/`, `src/index.js`, `auth.json`, `.env` and a symbolic link named like a manifest are **not** in the copy | exact listing of the copy per manager |
| 8 | `.pnpmfile.cjs` (pnpm); `plugins:` in `.yarnrc.yml` (yarn); `bun.lockb` without `bun.lock` (bun) | returns 1 with the D§4.1 reason naming the file; the same files under another manager do not stop |
| 9 | `npm-shrinkwrap.json` without `package-lock.json` | baseline saved under the name `package-lock.json` |
| 10 | lockfile present | `PROJ_BASE` under `$TMP/<manager>/before/`, equal to the original, `PROJ_BASE_SUM` = its checksum; a later change of the lockfile in the copy does not change `PROJ_BASE` |
| 11 | no lockfile | `PROJ_BASE` empty |
| 12 | more manifests than `HIVEGUARD_ADD_MAX_MANIFESTS=3` | returns 1, the "more than" reason |
| 13 | after prepare, the real lockfile (and, separately, the real manifest) is modified | `hg_project_verify` returns 1 with the "changed during the check" reason; untouched → 0 |
| 14 | Composer: `composer.json` only in the folder above | `none` (current folder only), no "above" stop |
| 15 | the whole real project tree | checksum listing identical before and after prepare and verify |
| 16 | `hg_project_empty npm` | a folder holding exactly the `hiveguard-resolve` `package.json` |
| 17 | uv: root `pyproject.toml` with `dynamic = ["version"]`; the same key only in a workspace **member**; `dynamic=[…]` without spaces; a project without the word | the first three return 1 with the D§4.1 reason naming the file; the last copies. The same file under `npm` does not stop |
| 18 | Composer: `repositories` as a list with a `path` entry; as an object with an `artifact` entry; with only a `vcs` / `composer` entry; `composer.json` that is not JSON | stop naming the url / stop / copies / "could not be copied" |
| 19 | yarn: `.yarn/releases/yarn-4.x.cjs` and `.yarnrc.yml` with `yarnPath` | both in the copy (D§4.1: the project's own Yarn is copied); `.yarn/cache/`, `.yarn/install-state.gz`, `.pnp.cjs` are not |

Fable review seat: the whole file against D§4.1. Questions: is there a project layout
for which the helper answers `none`, or picks a root below the real one, without
stopping? is any file the manager reads during resolution missing from a list — and is
any file copied that should not leave the project? can `PROJ_BASE` ever be a file a
manager has written to? can a uv project that declares `dynamic`, in any spelling uv
accepts, get past the content stop?

## 5. Wave 2 — T2: flow and outcome (opus; critical core B)

Read: D§2 (all), §7, §8; this plan §2; `bin/safe-add`; `bin/hiveguard` (dispatch of
`add`); probes P15, P05 and P16 in the audit results.

Rewrite `bin/safe-add`:
1. Header comment: what the command does now, the three outcomes, the flags, the exit
   codes; the bumblebee sentence corrected to "npm, pnpm, bun" (D§10).
2. Own flags `--force`, `--check-only`, `--allow-unchecked` accepted **only before the
   manager name or immediately after it, before the first package argument**; everything
   after goes to `USER_ARGS` untouched. (Today they are picked out anywhere, which makes
   it impossible to pass `--force` to a manager; the position rule is stated in `--help`.)
   No manager or no argument → usage, exit 2. Unknown manager → usage, exit 2.
3. `HG_USER_PATH="$PATH"` and `HG_CWD="$(pwd -P)"` saved **before** anything else touches
   `PATH`; then `HIVEGUARD_TOOL_PATH` prepended as in `bin/osv-daily`. `TMP=$(mktemp -d)`
   with an `EXIT` trap that removes it (`chmod -R u+w` first — Go's module cache).
4. Source the gate, the project helper and the resolver (§2.1). Call `hg_plan_*`, print
   the first line, call `hg_resolve_*`, then `hg_project_verify` when `PROJ_MODE=project`
   (a failure is "unchecked"), print `TREE_WHERE`, the `TREE_NOTES`, the "no lockfile"
   line when `TREE_NOLOCK` is set, call `hg_gate_scan`, print the count line.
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
   finding rows, the dim lines for `GATE_PREEXISTING` and `GATE_STDLIB`. Neither dim line
   changes the state (D1, D3).
7. Install: print `→ installing: <command>`, source the bumblebee guard exactly as today
   (the file next to `safe-add`, else `~/bin`; the symlink-following lookup of today's
   `do_install` is kept), run `"${INSTALL_ARGV[@]}"` in `HG_CWD`, exit 4 with the D§2.4
   line when it fails. **The guard is sourced here and nowhere earlier**, in the install
   branch only: every resolver and the gate have returned before its functions exist, so
   no resolution command can pass through it (D§6.1). The exit code printed is whatever
   the install step returned — with the guard in effect that is the guard's. The
   per-manager `case` of today's `do_install` is deleted — the command comes from the
   resolver.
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
- resolver, gate or project file missing; resolver returns 0 with an empty `TREE_LOCKS`
  → unchecked;
- plan returns 2 → usage text, exit 2, scanner and manager stubs not run;
- `--check-only` never runs the install stub, in all states;
- own flag after the package (`add npm left-pad --force`) is **not** hiveguard's: it is in
  `USER_ARGS`;
- no line containing `clean` is printed in any state but `clean` (checked over all cases);
- `GATE_PREEXISTING=3` with no counted finding → the dim "already in your project" line,
  state `clean`, exit 0, install run; the same with `GATE_STDLIB=2`; `MGR=go` with
  `GATE_STDLIB` empty → the dim "is not covered by this check" line, state unchanged;
  another manager with it empty → neither Go line;
- with `--check-only`, and in every stop, the guard file is not sourced (the guard's own
  "Gate skipped" stderr line must not appear anywhere in such a run, and never before
  the `→ installing` line in a run that installs);
- `TREE_NOTES` and `TREE_NOLOCK` are printed between the where line and the count line;
- the stub resolver sets `PROJ_MODE=project` and a stubbed `hg_project_verify` returns 1
  → unchecked, install not run;
- `HG_USER_PATH` holds the caller's `PATH` without the tool path in front (the stub
  resolver echoes it);
- temp folder removed after the run, also after a stop;
- static check inside the test: `bin/safe-add` contains no `curl`, no `api.osv.dev`, no
  `'{"results":[]}'`.

Fable review seat: `bin/safe-add` whole file. Questions: can the install be reached
without `hg_decide`? can any state other than `clean` print the clean line? does any flag
combination cross the two overrides?

## 6. Wave 3 — resolvers (parallel; disjoint files)

Common to T3–T8, T12, T13: implement `hg_plan_<family>` and `hg_resolve_<family>` per
§2.2 and the design section named; every refusal text is the one quoted in the design;
tests use stub managers that record argv, cwd and environment and write a fixture
lockfile, plus the stub scanner, and always include these shared cases:

- a clean tree → exit 0, the where line of D§5, install stub called with the exact argv;
- manager missing → exit 3, reason `<manager> is not installed`, nothing run;
- manager exits non-zero → exit 3, reason carries the stub's message, install not run;
- an unknown flag (allowlist managers) → exit 3, the "not understood" reason, **manager
  stub not run at all**;
- several packages → all appear in the resolver's argv and in `PKG_LABEL`;
- the resolver stub is called with the safety switches the design lists (assert each one
  literally in the recorded argv or environment);
- nothing is written to the test's current folder (`assert_tree_unchanged`).

Common to the resolvers that use the project copy (T3, T12, T13 project form, T8), in
addition:

- inside a project: the manager stub's cwd is under `$TMP`, never the project; the
  baseline and its checksum are handed to the gate; with a finding on a package the
  fixture project already had and one on a package the add brings → `findings` naming
  only the latter, plus the dim "already in your project: 1" line;
- inside a project, a finding **only** on a package the project already had → `checked
  and clean` plus the dim line, exit 0, install run (D1);
- inside a project, the named package already present at the same version with a finding
  → counted, not in the dim line;
- a project without a lockfile → the "no lockfile" line, every package counts;
- outside a project → the "empty project" where line, no baseline;
- a stop from `hg_project_prepare` (use the pnpm hook file or the "above" case) → exit 3
  with its reason, manager stub not run.

### T3 — node: shared part, npm, pnpm (opus). D§4.1, D§5.1; probes V4, N1, N2, N5; Q9.
**The pnpm workspace part waits for Q9 and probe N6.** Until both are in, build the one
pnpm line of D§5.1 and treat a `node_modules` in the pnpm copy as "could not be checked"
(`internal: pnpm installed packages into the copy instead of only resolving`); when Q9
is answered with the recommendation and N6 holds, that branch becomes the note line of
D§5.1 — a two-line change with its test, reported to the orchestrator.
Creates `bin/add-resolve-node.sh` with a per-manager `case` in both functions, so that
T12 adds yarn and bun without touching the npm and pnpm branches; until then yarn and bun
return `internal: no resolver for <manager>` from the plan function. Shared here: spec
parsing, the flag tables of D§5.1 as data, mode selection (project / outside / `-g`), the
minimum counts, the where lines.
Extra tests: scoped spec with a range; every flag of the npm and pnpm rows carried into
the resolution argv and kept in the install argv; `-g` → `hg_project_prepare` not used,
"global install" where line, `-g` absent from the resolution argv and present in the
install argv; `--registry URL` and `--registry=URL`; `git+https://…`, `./dir`,
`user/repo`, `name@npm:other` → unchecked; the two install commands (`npm install`,
`pnpm add`); `add pnpm` with pnpm missing → `pnpm is not installed` although npm is
present; npm argv ends with the four switches of D§5.1, pnpm argv with its four
(`--store-dir` under `$TMP`); the manager stub leaves no lockfile, or an empty one →
unchecked; **tripwire:** an npm stub that also creates `node_modules/` in the copy →
unchecked with the `internal: npm installed packages …` reason, scanner not called; the
same for pnpm until Q9/N6 (above); minimum computed by the D§5.1 rules from the wave 0
node lockfile fixtures in `tests/fixtures/add-tree/` (npm and pnpm, plain and
workspace) — the expected numbers are the ones recorded in D§5.1; the scanner stub
listing **more** than the minimum (workspace members) is accepted; message selection:
`npm error code E404` picked from a stderr that ends in other lines, pnpm's `[ENOENT] …`
line picked although it has no `ERR_PNPM_` prefix; `npm-shrinkwrap.json` project.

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

A `?` row, no header line, or a header with no gem line at all → unchecked (D§5.4: gem
has no "nothing to check" — a named gem is always listed). The transform already
accepts one header per named gem; the pairs it prints are **de-duplicated** (`sort -u`)
before the `Gemfile.lock` is written. Extra tests: fixtures `gem-explain-sinatra.txt`
(every gem present once), `gem-explain-ambiguous.txt` (`http-2-1.3.0` yields `http-2
1.3.0` among its readings; the platform line yields the true pair among its readings),
the V7b fixtures — the two-header output of `rack sinatra`: every gem of both blocks is
in the lockfile, the repeated `rack` line once; the platform fixture; header with no
gem lines → unchecked, install not run; `foo.gem` and `./x/foo` → unchecked; minimum
equals the number of **distinct** explain lines (not of readings, not of repeated
lines); stub exits 2 with the V7 `ERROR:  Could not find a valid gem …` line followed by
a second `ERROR:` line → the reason carries the first; the where line is the D§5.4 one,
verbatim (`checked: the gems RubyGems lists for this install. …`) and does **not**
contain `already installed packages were not checked`.
Fable seat: the transform and the generated `Gemfile.lock` only — can a gem that is in the
explain output be absent from the lockfile?

### T5 — pip (opus; the argument reader is core E). D§5.2, D§8 E; probes V1, V2, Y1, Y2, Y3, Y4; Q8.
**Does not start before the maintainer has answered Q8 (D§14) and probe Y4 is
recorded.** Written for the recommended answer (hiveguard reads the arguments and
refuses local paths, archives and URLs). If the answer is "leave it as today", the
reader shrinks to the flag list and the README loses the sentence that the check runs
no package code — back to a Fable amendment first.

The argument reader is **one function**, `hg_pip_read_args`, called from `hg_plan_pip`
before anything else and pure (it reads files, starts nothing): it walks `USER_ARGS`
with the table of D§5.2, follows `-r` / `-c` files, and returns 0 or 1 with
`UNCHECKED_REASON`. A refusal from it leaves `INSTALL_ARGV` set to the plain install so
that `--allow-unchecked` has something to run. The configuration check (`pip config
list`, `PIP_*`) is a second function, called in `hg_resolve_pip` after the Python is
chosen and before the dry run; its key names come from probe Y4, not from this text.

Reader tests (a table in the test file, one row per case; **in every refused case the
python stub's argv file must not exist**):
- passed: `requests`, `requests==2.31.0`, `requests>=2,<3`, `requests[socks]`,
  `Foo_Bar.baz~=1.0`, `"idna; python_version < '4'"`, every understood flag of D§5.2
  with and without its value, `-r reqs.txt` whose lines are names, comments, blank
  lines, a continued line and a nested `-r more.txt` (relative to the first file);
- refused, reason names the argument: `./mylib`, `mylib/`, `../x`, `/abs/path`, `~/x`,
  `.`, `pkg.whl`, `pkg-1.0.tar.gz`, `pkg.zip`, `https://host/p.whl`, `file:///x`,
  `git+https://host/repo`, `name @ https://host/p.whl` (one word and three words), a
  bare word that is an existing folder in the current folder (`mylib` with `mylib/`
  present), `-e ./x`, `-e./x`, `--editable=./x`, `--no-binary x`, `--no-binary=:all:`,
  `--find-links ./w`, `--config-settings k=v`, `--dry-run`, `--report f`, an unknown
  flag;
- refused, reason names the line and the file: a requirement file containing `./local`,
  `-e .`, a URL, `name @ file:///…`, `--no-binary :all:`, `${HOME}/x`, a nested `-r`
  that does not exist; the same inside a `-c` file; `-r` naming a missing file; `-r
  https://host/reqs.txt`; 21 nested files;
- flags with joined values (`-rreqs.txt`, `--requirement=reqs.txt`, `-cfile`) are read
  as files, not passed unread;
- a value that belongs to a flag is not classified as a requirement (`--index-url
  https://host/simple` passes; `-t ./vendor` passes — a target folder is not a package).
Configuration tests (stub `pip config list` output from the Y4 fixtures): a constraint
or requirement or find-links or no-binary or editable setting → unchecked naming the key
and where it comes from, dry run not started; an index-url setting → passes.

Other tests: **which Python** — `VIRTUAL_ENV` set → the stub at
`$VIRTUAL_ENV/bin/python` is the one called, for the check and in `INSTALL_ARGV` (a
different stub `python3` earlier on `PATH` and on the tool path is not called: this is
P16); `VIRTUAL_ENV` pointing at a folder without python → unchecked; no `VIRTUAL_ENV` →
the first `python3` on `HG_USER_PATH`, also when the tool path holds another; no
`python3` but `python` → used; neither → unchecked; the stub fails `-m pip --version` →
`<path> has no pip`, with the uv hint when a `pyvenv.cfg` with a `uv` line is next to it
(Y2 fixture). Check argv ends with `--only-binary=:all: --dry-run --quiet --report
<file>` after all user arguments; install argv is the same Python, the user's arguments
plus `--only-binary=:all:`; unchecked install argv is the plain one; report with
`is_direct: true` → unchecked with the `internal: pip reported …` reason (second line
behind the reader); empty `install` → nothing to check; pip stub exits 1 with stderr
`ERROR: Could not find a version …`, `ERROR: No matching distribution found for docopt`
and then a `[notice] A new release of pip is available` line → the reason carries the
**second ERROR line**, not the notice, plus the source-only-or-misspelt hint; the where
line carries the prefix and "(virtual environment)" / "(not a virtual environment)" from
the stub's `-c` answer and the words `already installed packages were not checked`; note
lines for an inactive `.venv` and for a `uv.lock` in the current folder; no baseline
handed to the gate.
Fable seat: `hg_pip_read_args`, the configuration check and their tests only. Question:
is there an argument, a requirement-file line or a pip setting with which a local
folder, an archive, a URL or an editable install reaches the dry run?

### T13 — uv (opus). D§5.3, D§4.1 (the uv content stop); probes V3, U1, U2, U3.
Both forms are built (D7). **The tool form starts with wave 3; the project form does
not start before probe U3 is recorded** — the two forms are separate branches of the
two functions, so the file can be committed with the project form answering `internal:
no resolver for uv add` in between.
Extra tests, tool form: one package only (two → unchecked), `--with` carried,
`--no-build` in both the compile and the install argv, stdin content of the compile call
(the stub records stdin), unchecked install argv without `--no-build`, the where line;
a spec or a `--with` value that is a path, a URL or `name @ url` → unchecked, **uv stub
not run**; the compile stub exits 0 and writes a bare path line (V3) → unchecked, "could
not be read"; required names: the spec and the `--with` names, folded (`Foo_Bar` →
`foo-bar`), handed to the gate; uv stub exits 1 with `  × No solution found …` and a
`hint:` line → the reason carries the first `error:` / `×` / `Because` line and the hint
is printed.
Project form: first word `add` selects it; specs with extras and version operators
accepted, `name @ url` and paths → unchecked; flags of D§5.3 carried, `--frozen`,
`--script x`, `-r f` → unchecked; outside a project → unchecked with the "needs a
project" reason and the tool hint, uv stub not run; uv argv is `add <specs> <flags>
--no-sync --no-build`, cwd in the copy, `UV_PROJECT_ENVIRONMENT` under `$TMP`; the copy
holds exactly the D§4.1 uv row; required names folded (`Foo_Bar[extra]>=1` → `foo-bar`);
minimum by the D§5.3 rule from the wave 0 uv lockfile fixtures (project and workspace
member; expected numbers as recorded in D§5.3), with the scanner stub listing one more
(the project itself, the member) → accepted; **a project whose `pyproject.toml` has
`dynamic = ["version"]` → unchecked with the D§4.1 reason, uv stub not run** (the stop
comes from `hg_project_prepare`); uv stub fails with the U1 backend message (`The build
backend returned an error`) → the standard reason plus the "uv had to run this
project's build" hint; **the named package already in the project at another version**
(the before-add fixture as baseline, a new lock where that package moved) with a
finding on the new version → counted, not in the dim line; install argv `uv add <args>
--no-build` run in the user's folder; first word `pip` or `tool` → unchecked with the
D§5.3 wording.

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

### T7 — go (opus; mode B transfer is core C). D§5.6; probes V6, V5(d), G1.
**Does not start before probe G1 is recorded** (how the module path of the project is
read; fallback in D§9.3: a text match on the first `module` directive).
Extra tests: mode selection (versioned / unversioned in a project / unversioned outside)
from a stub `go env GOMOD GOWORK` **called in the user's own environment, before the
four variables are set** — `GOWORK` answered as an empty line or as `off` → no
workspace; a path → unchecked with the workspace reason, `go list` not started; mixed
targets → exit 2; the four environment variables present in every later stub call; mode
A minimum from the stub's `go list` output; mode B with fixture `go-list-modb.txt`:
the `go list` argv carries the D§5.6 template **byte for byte** (compared with a copy in
the test), the synthetic `go.mod` contains exactly the distinct modules, a replaced
module appears under its replacement, a replace with an **empty version** (a local
folder) → unchecked, a target that is the project's own module path or lies under it
(module path from the stub's `go mod edit -json`) → unchecked with the `hiveguard scan`
hint and **`go list` not started**, a `main=true` line in the output all the same →
unchecked (second line); the project's `go.mod` and `go.sum` unchanged (checksums) and
nothing else copied; the failure messages of V6 (`no required module provides package
…`, `go.mod file not found`, `updates to go.mod needed`) → the D§5.6 reason and hint
each; mode C: resolver and install argv both carry `@latest`, the where line says so
(D4); `-tags x` in the `go list` argv; unknown flag → unchecked; the gate stub records
its lock list: it is a file named `go.mod` in every mode (this is what switches on the
gate's Go flag, T1 test 24); a finding on `stdlib` with CVSS 9.8 and nothing else →
`checked and clean`, the dim count line, exit 0 (D3); the scanner listing no `stdlib`
→ `checked and clean` with the dim "is not covered by this check" line naming the
stub's `go version`.
Fable seat: the mode B transfer — can a module that provides a compiled package be absent
from the synthetic file? can a package of the project itself or of a local folder reach
the scanner as if it were checked?

### T8 — composer (opus). D§5.7, D§4.1 (the Composer content stop); probes V8, V9, V11; fixtures `composer-*.lock.json`.
The throwaway project and the baseline come from `hg_project_prepare composer` /
`hg_project_empty composer` (§2.5) — no copying code in this file.
Extra tests: stub `composer` argv contains `require`, `--no-install`, `--no-scripts`,
`--no-plugins`, `--no-interaction`; its environment has `COMPOSER_HOME` and
`COMPOSER_CACHE_DIR` under the temp folder, no `COMPOSER`, and **no
`COMPOSER_NO_SECURITY_BLOCKING`** (also when the user has it set: it is removed for the
check); its cwd is under the temp folder, **not** the project; the project's two files
are byte-identical afterwards, a `vendor/` and an `auth.json` placed in the project are
not copied; baseline from the fixtures before/after: outcome counts `monolog/monolog`
only; outside a project: the "empty project" where line; `--dev`, `-W` carried; `-d x`,
`--working-dir=x`, `global`, an unknown flag → unchecked, stub not run; `COMPOSER=…` in
the environment → unchecked; **a project with a `path` repository → unchecked with the
D§4.1 reason, stub not run** (from `hg_project_prepare`); global settings, each planted
in the isolated `HOME` and each alone: `$COMPOSER_HOME/config.json` when the variable is
set (then the two others are not read), `$XDG_CONFIG_HOME/composer/config.json`,
`$HOME/.config/composer/config.json`, `$HOME/.composer/config.json` — with a
`repositories` key → unchecked; with a `config` key outside the harmless list of D§5.7
→ unchecked naming the key; with only harmless keys → the check runs; a file `jq`
cannot read → unchecked; message selection, one test per rule of D§5.7 with the wave 0
outputs: the line after `In <File>.php line <N>:` is taken, the trailing usage line
`require [--dev] …` is **never** the reason, a `Your requirements could not be resolved`
block yields its first problem line; **Composer ≥ 2.9 refusing a package for its
advisories (V9 output) → unchecked with the "Composer itself refuses" reason and its
hint, exit 3, never "findings" and never a retry with a switch**; install argv is
`composer require <user args>` and runs in the test's current folder; with fixture
`osv-composer-guzzle.json` adapted to `--all-packages` form (five packages listed, two
with findings) → findings outcome naming `guzzlehttp/guzzle` and `guzzlehttp/psr7`.

### Wave 3b — T12: node, yarn and bun (opus; the Yarn generation choice is core E). D§4.1, D§5.1, D§8 E; probes N3, N4, N5.
Starts when T3 is committed; adds the yarn and bun branches to `bin/add-resolve-node.sh`
and changes nothing in the npm and pnpm branches (the T3 test file must stay green
untouched).
The generation choice is **one function**, `hg_yarn_generation`: it runs `yarn
--version` once, in the copy, with the same environment the add will get (so the
project's own Yarn release and `packageManager` pin answer, not the global one), and
prints `1`, `berry` or nothing with `UNCHECKED_REASON`. The two command lines are built
from its answer and from nothing else.
Extra tests (`tests/add-node-yarn-bun.test.sh`):
- generation: `1.22.22` → the Yarn 1 line with `--ignore-scripts`, `--non-interactive`,
  `--modules-folder` and `--cache-folder` under `$TMP`; `4.0.0`, `4.19.0`, `5.0.0` →
  `add … --mode=update-lockfile` with **all six** settings of D§5.1 in the stub's
  environment, every folder among them under `$TMP`; `2.4.3`, `3.8.7` → unchecked, `Yarn
  <version> is not covered …`, **no second yarn call**; `0.9`, empty output, text, a
  non-zero exit → unchecked, `the Yarn version could not be read`, no second call;
- cross-over, both directions (the stub records every argv and its environment): a 1.x
  answer is never followed by a call containing `--mode=update-lockfile`; a 4.x answer
  never by one containing `--modules-folder` or `--ignore-scripts`, and never by a call
  without `YARN_ENABLE_SCRIPTS=false`;
- `yarn --version` ran in the copy, not in the project, and with the same `YARN_*`
  settings as the add;
- `-W`: carried for Yarn 1; with a 4.x answer → unchecked with the D§5.1 reason, add not
  started; `yarn global add x` → unchecked;
- tripwire: a yarn stub (either generation) or a bun stub that creates `node_modules/`
  in the copy → unchecked with the `internal: … installed packages …` reason, scanner
  not called;
- bun argv ends with `--lockfile-only --ignore-scripts`; a bun stub that leaves only
  `bun.lockb` → unchecked; `-g` for bun as for npm;
- minimum by the D§5.1 rules from the wave 0 `yarn.lock` fixtures (both generations) and
  `bun.lock`: the expected numbers recorded in D§5.1; a Yarn 1 lock with an alias entry
  (`"x@npm:left-pad@1.3.0"` head) is not counted; the scanner stub listing more than the
  minimum → accepted;
- message selection: Yarn 1 `error …` line; Yarn 4 `Usage Error:` and a non-`YN0000`
  line; bun `error:` line;
- the two install commands (`yarn add`, `bun add`); `add yarn` with yarn missing → `yarn
  is not installed`, npm stub not called.
Fable seat: `hg_yarn_generation`, the two command builders and their tests only.
Question: is there a version answer, a project pin or an environment with which a
newer Yarn is started with the Yarn 1 line, or any Yarn without its script switch?

## 7. Wave 4

### T9 — live checks (sonnet)
`tests/integration/add-live.sh`, not run by `tests/run.sh`; header states "needs network
and real managers; Composer, RubyGems and Yarn cases need Docker; installs nothing" —
every case uses `--check-only`. One case per manager present on the machine (skipped with
a printed line when absent). A package believed clean today is not asserted clean (the
service may refuse): the script asserts **only** that the exit code is 0, 1 or 3 and that
the outcome line matches the exit code, and prints a table. Plus the decisive real cases:
`guzzlehttp/guzzle:6.5.0` (findings or not-checked, never clean); P06's source-only
fixture through `add pip`, by name from an index **and as a local folder path** (the
marker file must not exist afterwards in either case; the path case ends "could not be
checked" before pip starts); a `dynamic` uv project through `add uv add` (its marker
backend leaves no marker); **for npm, pnpm
and bun, a temp project that pins an old vulnerable dependency (`lodash@4.17.4`) with its
lockfile, then `add <manager> left-pad --check-only` from inside it: the outcome is not
"findings … install stopped" (the old finding is in the dim line), and a checksum listing
of the project is identical before and after**; `add pip` with `VIRTUAL_ENV` pointing at
a throwaway environment: the where line names it.
`tests/integration/README.md`: how to run, what a refusal by the service looks like.
The guard rule of §1 holds here in full: every case is `--check-only`, so no case
reaches the install step or the guard; a case that could only be made by getting around
the guard is not written — report it.

### T10 — documents (sonnet)
`README.md`: the command table line for `add`; the coverage table (every manager "whole
tree", and for npm, pnpm, yarn, bun, uv projects and Composer "in a copy of your
project"; footnotes for the limits of D§10; remove "coarse"); the `hiveguard add` section
(three outcomes, the two override flags, exit codes, the flag position rule, per-manager
one-liners, the two uv forms, which Python `add pip` uses, "only what this add brings or
changes can stop it"); "How `hiveguard add` resolves without installing" rewritten from
D§4–§6; Limitations from D§10, **including, in these words, that for pip "already
installed packages were not checked", for gem the D§5.4 sentence (the check covers the
gems RubyGems lists for the install; the exact wording waits for probe G2 and until
then is the D§5.4 where line), and that packages installed outside project folders
are checked once, at install time, and not again (D§12)**; the fourth-version limits:
what `add pip` refuses to look at (local folders, archives, URLs, editable installs,
requirement files that name them) and why; Yarn 1 and Yarn 4 or later only; pnpm inside
a workspace (per the answer to Q9); uv projects that compute their metadata at build
time and Composer projects with a local-folder repository are not checked; Composer 2.9
or later refuses packages with known advisories by itself; the Go toolchain line; the
`$HOME/.subversion` folder Composer may create. **The bumblebee paragraph says both
halves (D§6.1): the check does not pass through the bumblebee guard — it starts each
manager directly, with that manager's own no-scripts switches, in a temporary folder;
the install that follows a clean check does pass through it, as before.** `CHANGELOG.md` `[Unreleased]`: Changed (three outcomes, `--allow-unchecked`,
exit codes 3 and 4, pip installs prebuilt packages only and uses the active virtual
environment, npm / pnpm / yarn / bun are resolved by themselves in a copy of the project
— `add yarn` now needs yarn, own flags must precede the package), Added (cargo, go, gem,
Composer tree checks; Composer install step; `add uv add`; several packages), Fixed (the
D§7 table, one line each), Removed (the name-only lookup). Wording follows the design's
output lines exactly. Acceptance: every output line quoted in the README exists verbatim
in `bin/`.

## 8. Wave 5 — final review and fix wave

Fable, whole branch diff against `3aef8ca`, report ≤ 40 lines, five questions:
1. From `safe-add`'s entry to the install, is there any path that prints the clean line or
   installs without a gate acceptance (or the matching override)?
2. Does every resolver fail toward "could not be checked" on every error path, and does
   any resolver write outside `$TMP`, start a manager in the user's project, or run a
   manager without its safety switches?
3. For every manager that resolves in a project copy: is the tree that is scanned the
   tree the install will produce, as far as the probe documents establish it — and where
   they do not, does the output say so?
4. Do the README and the output agree with what the code does, including the limits?
5. Core E, whole path: from the user's arguments to the first process started, is there
   an `add pip` input that lets pip see a local folder, archive, URL or editable target,
   or an `add yarn` run in which a Yarn other than the one identified is started, or
   started without its script switch? And is the bumblebee guard sourced anywhere
   before the install branch, or worked around anywhere in the tests?

Then one fix wave (opus) over the review's findings plus the log collected during the
waves; re-review by sonnet, limited to the fixes. Then `bash tests/run.sh`, and T9's
script run once by the orchestrator with its table pasted into the hand-over.

## 9. Critical core, by file

| Core (D§8) | Where | Seat |
|---|---|---|
| A — gate | `bin/add-gate.sh`: `hg_gate_scan`, the baseline split, the retry classification | fable after T1 |
| B — outcome decision | `bin/safe-add`: `hg_decide`, flag parsing, the install call | fable after T2 |
| C — own transfers | `add-resolve-gem.sh` readings; `add-resolve-go.sh` mode B module list; `add-resolve-cargo.sh` published-lockfile states | one fable review after wave 3, three narrow diffs |
| D — project detection and copy | `bin/add-project.sh`, whole file, now with the two content stops (uv `dynamic`, Composer `path` repository) | fable after T11 |
| E — what the check itself starts | `add-resolve-pip.sh`: `hg_pip_read_args` and the configuration check; `add-resolve-node.sh`: `hg_yarn_generation` and the two Yarn command builders | fable after T5; fable after T12 — one function group each |

D came with decision D5, and D5 also moves the baseline split of A from one manager to
six (D§8 explains why the gate cannot catch an error in D). **E is new with the wave 0
results** (V1, N3): in both places a wrong decision makes hiveguard itself run a
package's code or write into the user's home folder during the *check*, before any
outcome exists — the gate and the outcome decision never see it, and no later review of
A–D would. The probes also changed A (the Go flag, the floor rule for counts, one bad
`-L` voiding the call) and C (gem de-duplication, go's main-module and local-replace
recognition); those stay inside the seats they already had.
Not core: the other argument tables and command lines, the pip interpreter choice, the
lockfile counts, message selection, wording, documents — a mistake there ends in "could
not be checked" or is visible in the where line. The pnpm workspace behaviour is not
core either: it is a disclosed property (the note line), not a decision the code makes.

## 10. What can still change the plan

| Trigger | What changes |
|---|---|
| Q8 (D§14) answered "leave pip as today" | T5 loses the reader and its Fable seat, keeps the flag list; core E shrinks to Yarn; T10 drops "the check runs no package code" for pip. Fable amendment of D§5.2 first |
| Q8 answered "refuse every `add pip` with a requirement file" (option 3) | T5: `-r` / `-c` become refused arguments, the file-reading part of the reader and its tests are dropped; the rest stands |
| Q9 (D§14) answered "stop inside a pnpm workspace" | the pnpm workspace branch of T3 stays the stop it starts as; probe N6 is dropped; T10 says so |
| Y4: `pip config list` does not show a setting, or shows other key names | D§9.3 fallback: T5 reads the variables and the files it can name; if a setting can stay invisible, every `add pip` run with a pip configuration file is "could not be checked". Short Fable amendment, then T5 |
| U3: uv starts a build backend for a static project | the uv project form is "could not be checked" for every project with a `[build-system]` table, or is dropped — a maintainer question (it narrows D7); the tool form is not affected |
| G1: `go mod edit -json` writes, fails under a workspace or lacks the path | T7 reads the first `module` directive of `go.mod` with a text match; no amendment |
| N6: a write outside `$TMP`, or an install script that runs | pnpm inside a workspace is "could not be checked" whatever Q9 says; one line in D§5.1 |
| N7 run and clean | Yarn 2 and 3 can be opened by a one-line change in `hg_yarn_generation` plus its tests — with a Fable look, since it is core E |
| N1–N4, U1: a manager needs a file that D§4.1 does not list | P3 adds it to the table by name **before T11 starts**; T11's test 7 follows the table |
| a count rule of D§5.1 / D§5.3 gives more than the scanner lists for a real lockfile | the rule is wrong for that format (counts are floors): the minimum for that lockfile becomes the number of named packages; one line in D§5, no amendment |
