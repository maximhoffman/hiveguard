# `hiveguard add`: the whole tree for every manager — task plan

Fourth version, amended 2026-12-01 after the wave 0 probes (third version: commit
`0e1626a`; second: `fa98268`). Design:
`docs/superpowers/specs/2026-11-29-add-full-tree-design.md` (sections are cited as D§n,
the maintainer's decisions of 2026-12-01 as D1–D7, D§11; the open questions as Q8, Q9,
D§14).
Every task below is written to be handed to an agent that has not seen the design
session: read the cited design sections first, they are the specification.
**Amended 2026-12-01 (evening) after the Fable review of T11** — 0.0.
**Amended 2026-12-02 after probe round P8** — 0.0, second table; new section "T11 —
delta after P8" in §4.
**Amended 2026-12-02 (second pass) after the second review of T11 and probe round P9**
— 0.0, third table; new section "T11 — delta after P9" in §4; C2 is run.

## 0. Answer first

### 0.0 What changed since the fourth version (the T11 review)

T11 was built and reviewed; the review found three high and four medium defects in the
rule itself, not only in the code (D§0.0). D§4.1 is rewritten. In this plan:

| Was | Now |
|---|---|
| T11 done after its review | **T11 is reopened as a fix brief** (§4, "T11 — fix brief"), opus, against the existing two files; the Fable seat reads the whole file again |
| `hg_project_prepare` names the root, the new lockfile and the baseline up front | prepare copies the layout and records the lockfiles; a new **`hg_project_settle`**, called by every resolver after the manager's success, names the lockfile the manager wrote and its baseline (§2.5) |
| `hg_project_verify` called in project mode | called in **both** modes; it also refuses a run without a settle and a lockfile or installed-packages folder that appeared in the real project (T2) |
| — | contract changes for T1, T2, T3, T12, T13, T8, T10: the paragraph "Contract changes from the T11 review" at the end of §2.5, and one line at the head of each task |
| P7 results (N6, G2, C1, N7) | folded in — D§0.0 second table; the lines "After probe P7" at the head of T3, T12, T4, T8, T10 below; §10 |
| wave 0b: P6, P7 | plus **wave 0c: P8** (sonnet, Docker), probes R1–R7 and C2 of D§9.4. **P8 blocks no build task** — every rule it concerns is built as a stop or decided by the settle step; a result can only lift a stop (§10) |

**After probe round P8 (2026-12-02; D§0.0 third table, D§4.1, D§11).** R1–R7 are run;
C2 is not.

| Was | Now |
|---|---|
| P8 "can only lift a stop" | it lifted some (stop 2 for npm, pnpm, bun; part of stop 1 for the same three; uv "no `[project]` table"), kept others with evidence (5, 6, 7, uv `dynamic` and escapes), and changed two rules: settings above the project are **copied above the copy** for Yarn and uv, and an add that changes nothing is **checked against the lockfile the project has** |
| T11: the fix brief is the whole task | the fix brief stands as written and is being executed; what P8 changes comes **afterwards** as its own small task, **"T11 — delta after P8"** (§4), opus, with a Fable look at the changed functions (critical core D). T3, T12, T13 project form and T8 wait for the delta, not only for the fix brief |
| `PROJ_COPY` is always `$TMP/<manager>/proj` | it may lie deeper (`$TMP/<manager>/up/…/proj`); resolvers use the variable only (§2.5) |
| settle: five reasons | six reasons and one new good outcome, `PROJ_NOCHANGE=1` (§2.5) |
| C2 inside P8, "blocks nothing" | **C2 is T8's first step**, in Docker; T8 builds the fail-closed stop first and the hiding of `svn` only on a recorded C2 (T8 head) |
| T13 project form waits for probe U3 | U3 is run (P6): it does not wait any more |
| contract lines "After the T11 review" at T3, T12, T13, T8, T10 | plus a line "After probe P8" at each; the table "Contract changes after P8" at the end of §2.5 |

**After the second review of T11 and probe round P9 (2026-12-02; D§0.0 fourth and
fifth table, D§4.1 stops 13 and 14, D§5.7, D§11).** The second review accepted T11
after a fix wave ("fix-wave A": M1, M2, three interim stops M3 a–c, L1–L4 — in the
code and now in D§4.1). P9 (S1–S5, C2) then measured the three interim stops and three
further questions.

| Was | Now |
|---|---|
| three interim stops from the review (bun + another manager's lockfile; npm + `node_modules` without a lockfile; pnpm `configDependencies`) | bun: **lifted, the lockfile is copied** and becomes the baseline; npm: **kept, narrowed** to where npm creates the lockfile, extended to pnpm from memory; pnpm `configDependencies`: **kept for good**. Built by **"T11 — delta after P9"** (§4), opus, with a Fable look |
| stop 1 passes over a manifest above without `workspaces` (npm, pnpm, bun) | pnpm: not when that manifest has a `packageManager` entry and the project has none (S4) — same delta |
| — | bun: stop 14, a `.env` that sets something bun's resolution reads (S5) — same delta |
| C2 is T8's step 0; fail-closed stop first | **C2 is run (P9).** T8 builds the hiding directly, for a missing **or incomplete** `~/.subversion`; step 0 and the fail-closed stop are gone (T8 head) |
| the P8 delta: no-project "nothing changed" row "with the reason and hint as built" | the reason **without** the hint (ruling; item 9 and test 54 of the P8 delta are corrected in place) |
| T2: the temp folder is removed by an `EXIT` trap | on **every** way out, signals included; one flow test (T2, step 3) |
| contract lines at T3, T12, T8, T10 | plus a line "After the second review and probe P9" at each; the table "Contract changes after the second review and P9" at the end of §2.5 |
| open probes: C2, R8 | R8, **S6**, **S7** and the Mac half of C2 — all optional (D§9.4, §10) |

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
| 1 | T11 | project detection and copy — **reopened: fix brief** (§4) | opus | `bin/add-project.sh`, `tests/add-project.test.sh` | **fable** (core D), whole file again |
| 1 | T11 delta | **"T11 — delta after P8"** (§4): what probe round P8 changes, after the fix brief is committed | opus | the same two files | **fable** (core D), the changed functions |
| 0c | P8 | Docker probes R1–R7 and C2 (Composer with `svn` hidden): nested projects, settings files above and below, pnpm hook file by path, symbolic links, uv without a `[project]` table, an add that changes nothing | sonnet | `docs/audit/2026-12-01-add-tree-probes-P8.md`, fixtures | **R1–R7 done 2026-12-01 and folded in (0.0); C2 not run — moved to T8 as its first step** |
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
| T5 | nothing any more: Q8 is answered (D8 — the reader) and Y4 is run (P6) |
| T13, project form | nothing from the probes any more (U3 is run, P6); the T11 delta, as below |
| T7 | nothing any more (G1 is run, P6) |
| T12 | **T3's commit** (same file, `bin/add-resolve-node.sh`) — the only serial pair of wave 3 |
| every wave-3 task | the T2 fix wave committed (the §2.2 rules are enforced by `bin/safe-add` from that commit on; the shared install-environment and guard-word tests of §6 need it) |
| T3, pnpm inside a workspace | Q9 is answered (D9) and N6 is run. What remains is **T3's own macOS listing** (T3 head): until it is recorded empty, a `node_modules` in the pnpm copy is "could not be checked". npm, and pnpm outside a workspace, do not wait |
| T10, the gem paragraph | nothing any more (G2 is run; the where line of D§5.4 is final) |
| T2 | the T11 fix brief committed and its Fable review passed |
| T3, T12, T13 project form, T8 | the T11 fix brief **and the T11 delta after P8** committed and reviewed (they use `hg_project_settle`, `PROJ_COPY` and `PROJ_NOCHANGE`). T8 additionally starts with probe C2 |
| T10, the sentence on nested projects and on settings files above the repository | nothing any more (P8 is run; the wording is in the T10 head) |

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

**As built by T2 and amended by its review (2026-12-02).** Where this section and
`bin/safe-add` / `bin/add-gate.sh` disagree, the code holds and the implementer reports
the difference; items marked "(fix wave)" are being built by the T2 fix wave and are
stated here as the contract the resolvers must already meet.

Set by `safe-add` before any call — **read-only for a resolver**: `MGR` (the manager as
typed; `safe-add` itself decides from its own read-only copy), `USER_ARGS` (array:
everything after the manager and after hiveguard's own flags that directly follow it —
at least one element; the elements are the user's words byte for byte, rule 5 below),
`TMP` (the run's temp folder in its `pwd -P` form, access for the user only; removed on
every way out **and before the install starts** — rule 8), `HG_TIMEOUT` (whole seconds,
≥ 1), `HG_CWD` (`pwd -P` of the folder the user is in), `HG_USER_PATH` (the `PATH`
hiveguard was called with, before anything is prepended to it — D§5.2), `HG_BIN` (the
folder of hiveguard's scripts). `PATH` itself is already changed when a resolver runs:
`HIVEGUARD_TOOL_PATH`, then `/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin`,
then the caller's `PATH`; the install inherits that `PATH`.

Reset by `safe-add` before the resolver file is loaded: every `TREE_*`, `PROJ_*`,
`GATE_*` variable, `NOTHING_TEXT`, `USAGE_MSG`, `PKG_LABEL` are **unset**;
`UNCHECKED_REASON=""`, `UNCHECKED_HINT=""`, `INSTALL_ARGV=()`,
`INSTALL_ARGV_UNCHECKED=()`. A value in the caller's environment therefore never reads
as a resolver's answer, and "unset" means "not handed over" (rule 9).

The order of calls, fixed in `safe-add` (a resolver cannot change it): load the gate,
the project helper and the one resolver file → `hg_plan_<family>` → first output line →
`hg_resolve_<family>` → `hg_project_verify` (when `PROJ_MODE` is non-empty) → where
line, notes, no-lockfile line → `hg_gate_scan` → count line → finding rows → the
decision. `safe-add` empties `UNCHECKED_REASON` / `UNCHECKED_HINT` before the verify
and before the gate: a reason left behind by a resolver that returned 0 is never shown.

`hg_plan_<family>` — pure: no network, no manager call, nothing written outside `$TMP`
(reading the user's files is allowed where the design asks for it — pip's requirement
files).

| Return | Must set |
|---|---|
| 0 | `PKG_LABEL` (one line, comma-separated, for the first output line; non-empty) and `INSTALL_ARGV` (array, the exact install command, at least one word) — a plan that returns 0 without either ends as `internal: the resolver gave no install command`. Optionally `INSTALL_ARGV_UNCHECKED` (array: the command under `--allow-unchecked`; when it is empty `safe-add` falls back to `INSTALL_ARGV`) |
| 1 | `UNCHECKED_REASON` (one line, D§2.4; left empty it is shown as `internal: a step failed without a reason`), optionally `UNCHECKED_HINT`. `INSTALL_ARGV` (or `INSTALL_ARGV_UNCHECKED`) set when a plain install command exists, so that `--allow-unchecked` has something to run — with both empty `--allow-unchecked` answers "does not apply: there is no install command for this request" (D§2.4) and nothing is installed. `PKG_LABEL` set whenever the packages could be read: the first output line is printed only then |
| 2 | `USAGE_MSG` (one line; `safe-add` prints its usage text and this line on stderr, exit 2) |
| anything else | nothing is read; the run ends as `internal: the resolver's plan failed (exit N)` |

`hg_resolve_<family>` — runs the manager through `run_bounded`.

| Return | Must set |
|---|---|
| 0 | `TREE_LOCKS` (array of absolute paths, each file named so the scanner recognises it — for the project-copy managers **`PROJ_NEW_LOCK` as set by `hg_project_settle`, never a path the resolver builds itself**), `TREE_MIN` (parallel array, integers ≥ 1: distinct name@version of the lockfile other than the names in `TREE_SKIP`; the gate compares it with what the scanner lists for that lockfile, skipped names left out), `TREE_BASE` (parallel array, a baseline lockfile path or empty — `PROJ_BASE`), `TREE_BASE_SUM` (parallel array, the checksum recorded before the manager ran — `PROJ_BASE_SUM` —, or empty), `TREE_NAMES` (array, may be empty), `TREE_FOLD` (`exact`, `lower`, `cargo` or `pep503`), `TREE_SKIP` (array, may be empty), `TREE_WHERE` (one line, D§5), optionally `TREE_NOTES` (array of dim lines), `TREE_NOLOCK` (the lockfile's name when a project has none — prints the "no lockfile" line), `TREE_COUNT_FMT` (**the whole count line**, printed in place of `tree checked: <N> packages (<manager>)`; every `{N}` in it is replaced by `GATE_COUNT`, a text without `{N}` is printed as it is — cargo, T6), `TREE_GO_VERSION` (go only: the toolchain's version word as `go version` prints it, e.g. `go1.27.3`, read by the resolver through `run_bounded`; `safe-add` never runs `go version` and prints `version unknown` in the Go line of D§2.4 when it is unset) |
| 1 | `UNCHECKED_REASON`, optionally `UNCHECKED_HINT` |
| 3 | `NOTHING_TEXT` (D§2.6; one line, non-empty) — **pip only**: from any other manager, or without the text, `safe-add` turns it into "could not be checked" (`internal: the <manager> resolver reported nothing to check` / `… without saying why`) |
| anything else | `internal: the resolver failed (exit N)` |

What the gate asks of the hand-over, as built (`_hg_gate_validate`; any miss is
`internal: resolver handed over an invalid tree`): `TREE_LOCKS`, `TREE_MIN`, `TREE_BASE`,
`TREE_BASE_SUM`, `TREE_NAMES`, `TREE_SKIP` **all declared by the resolver**, an empty
one as `TREE_NAMES=()`; the first four of the same length ≥ 1 (no baseline:
`TREE_BASE=("")`, `TREE_BASE_SUM=("")`); `TREE_FOLD` one of the four words; every lock
an absolute path of a regular, non-empty file, no two the same file; every baseline an
absolute path of a regular file that is not a symbolic link, under `$TMP/<manager>/before/`
(or `$TMP/before/`), not in the folder of any lock and not inside `PROJ_COPY`, with
`TREE_BASE_SUM` equal to its `hg_sum`. The scanner's Go flag is switched on by the gate
when a lock or a baseline is named `go.mod`.

Resolvers may replace `INSTALL_ARGV` in `hg_resolve_*` (go mode C adds `@latest`) — as
one complete assignment (`INSTALL_ARGV=(…)`, and `INSTALL_ARGV_UNCHECKED=(…)` when the
plan set it), never by appending to a half-built array (rule 4).

#### Rules every resolver obeys (from the T2 review; each one is testable)

1. **`set -e` does not protect a resolver.** `safe-add` calls both functions as
   `f || rc=$?`, and bash switches `errexit` off for everything called in that
   position, however deep. A command that fails inside `hg_plan_*` / `hg_resolve_*` or
   a helper of theirs is simply followed by the next line. So: **every command's status
   is checked explicitly** (`cmd || { UNCHECKED_REASON=…; return 1; }`, or `rc=0; cmd ||
   rc=$?`), including `mkdir`, `cp`, `printf > file`, `jq`, `awk`, `grep` used as a
   test, and every `$(…)` assignment (`v="$(cmd)" || return 1` — never `local v="$(cmd)"`,
   which hides the status). **Returning 0 is a positive claim**: "the tree was resolved
   and these files hold it". A function reaches `return 0` only on a path where every
   step before it was checked; the last line of both functions is an explicit
   `return 0` or `return 1`, never the status of whatever ran last. A function that sets
   `UNCHECKED_REASON` or any contract variable is **called directly**, never inside
   `$(…)`, a pipeline or `( … )` — a subshell loses the assignment.
2. **Nothing of the main shell's state is changed.** Never `export` (also not
   `declare -x`, not `VAR=… ` in front of a function call), `cd`, `pushd`, `umask`,
   `set`, `shopt`, `trap`, `ulimit`, `exec` (in the main shell), `unset` of a variable
   that is not the resolver's own, and never an assignment to `PATH`, `IFS`, `HOME`, `TMPDIR`, `LC_*`,
   `LANG` in the main shell (`IFS` only as a prefix of `read`: `IFS= read -r …`, or
   `local IFS`). Every switch a manager needs is passed **per command**:
   `run_bounded "$HG_TIMEOUT" "$out" "$err" env VAR=value -u OTHER <manager> …`.
   A manager that must run in a folder is started through a small helper of the
   resolver's own — verified under bash 3.2 with the real `run_bounded` on 2026-12-02:

       _hgr_<fam>_in() { cd "$1" || return 97; shift; exec "$@"; }
       run_bounded "$HG_TIMEOUT" "$out" "$err" _hgr_<fam>_in "$PROJ_COPY_CWD" env VAR=value <manager> …

   `run_bounded` starts its command in the background, so the `cd` and the `exec`
   happen in that child, not in hiveguard's shell (the main shell's folder is unchanged
   afterwards; an unusable folder returns 97 and is reported as any failed call).
   `safe-add` additionally restores a snapshot of its own state before the install
   (fix wave); **a resolver must not rely on it** — the snapshot is a second line, and
   a leaked switch (`GOFLAGS`, `UV_PROJECT_ENVIRONMENT`, `XDG_CACHE_HOME`,
   `COMPOSER_HOME`, `YARN_*`, a changed `PATH`) would otherwise reach the real install.
   Standard input: `run_bounded` gives its command an empty standard input (a
   background job reads `/dev/null`; a `< file` on the `run_bounded` call itself does
   **not** reach the command — observed 2026-12-02). A command that must read a file on
   standard input (uv's tool form) is started with the file passed as an argument:
   `run_bounded "$HG_TIMEOUT" "$out" "$err" sh -c 'f="$1"; shift; exec "$@" < "$f"' sh
   "$file" env VAR=value <manager> …`.
3. **Names.** A resolver file defines exactly `hg_plan_<fam>`, `hg_resolve_<fam>` and
   helpers whose names start with `_hgr_<fam>_` (`_hgr_node_`, `_hgr_pip_`, `_hgr_uv_`,
   `_hgr_gem_`, `_hgr_cargo_`, `_hgr_go_`, `_hgr_composer_`); nothing else, and no code
   at the top level except function definitions and assignments of its own constants.
   Its own global variables are named `_HGR_<FAM>_…`; everything that can be `local`
   is. It never defines or redefines a name `safe-add`, the gate or the project helper
   owns — `run_bounded`, `say`, every `hg_*` and `_hg_*` and `_hgp_*` function: after
   loading they are **read-only functions** (fix wave), and a redefinition aborts the
   run into "could not be checked". It never calls `exit` or `hg_exit` (in the main
   shell or in a helper called directly; `return` only) and never assigns a variable
   named `_HG_*`, `_HGP_*`, `HG_*`, `TMP`, `MGR`, `USER_ARGS`, `GATE_*`, `_V_*`, the
   colour names (`RED GRN YEL DIM BLD NC`), nor any `PROJ_*` (they are the project
   helper's; a resolver only reads them). The named functions of the two core-E seats
   follow the same rule: `_hgr_pip_read_args`, `_hgr_node_yarn_generation`.
4. **`INSTALL_ARGV`.** For npm, pnpm, yarn and bun `INSTALL_ARGV[0]` (and
   `INSTALL_ARGV_UNCHECKED[0]`) is the **bare manager name** — `npm`, not a path, not
   `env`, not `command`: the bumblebee guard is a shell function of exactly that name,
   and anything else in front would step around it; `safe-add` refuses such a command
   (fix wave). The other managers use the bare name as D§5 writes the install line
   (`uv`, `gem`, `cargo`, `go`, `composer`); pip is the one exception — the chosen
   Python's absolute path (D§5.2, defect P16). The array is built **completely or not
   at all** before any return: one assignment of the whole array, user arguments as
   `"${USER_ARGS[@]}"`; a return between two appends is a contract breach. It holds
   words only — no `VAR=value` word in front (that would be run as a command name), no
   redirection, no `cd`: the install runs as `"${INSTALL_ARGV[@]}"` in `HG_CWD` with
   the user's environment.
5. **`USER_ARGS` is hostile text.** An element can be the empty string, contain
   blanks, tabs, newlines, `*`, `?`, `[`, quotes, a leading `-`, or be `--`. It is
   always expanded as `"${USER_ARGS[@]}"` or by index in a counted loop
   (`"${USER_ARGS[$i]}"`), never as `${USER_ARGS[*]}`, never unquoted, never through
   `eval`, `xargs`, `echo` or a `for w in $string`. The allowlist managers (D§2.3)
   **refuse** what the table does not know — the empty string, `--`, and any word with
   a newline or another control character included — with the "not understood"
   reason, before any manager starts; gem, which passes its arguments on unread,
   **quotes** them. `PKG_LABEL` and every reason are one line: a word that would break
   the line is refused, not printed. Each resolver's tests carry one case with an
   argument that contains a blank and a `*` (in a folder with matching files) and one
   with an empty argument.
6. **Return codes.** `hg_plan_*`: 0, 1, 2. `hg_resolve_*`: 0, 1, and 3 **from pip
   only**, with `NOTHING_TEXT`. Anything else — also a manager's own exit code handed
   through by a forgotten `return $rc` — becomes an "internal" reason. A resolver
   therefore never ends with `return "$rc"`; it maps: `hg_resolve_failed <manager> "$rc"
   "<message>"; return 1`.
7. **Every process a resolver starts that can take time or touch the network goes
   through `run_bounded`** — every call of a manager (also `--version`, `config list`,
   `go env`), `curl`, `tar` on a downloaded file: only so do the time limit and the
   signal cleanup reach it. Plain text tools on local files (`jq`, `awk`, `sed`,
   `grep`, `shasum`) are called directly, with their status checked. **Project copy:**
   a resolver for npm, pnpm, yarn, bun, Composer and for uv's project form resolves
   only through `hg_project_prepare` (or, outside a project and for node's `-g`,
   `hg_project_empty`) → the manager → `hg_project_settle`, and leaves `PROJ_MODE` as
   the helper set it; without `PROJ_MODE` the result of these managers is refused
   (`internal: the resolver did not confirm where the lockfile was written`; for uv's
   project form by the fix wave). `hg_project_verify` — called by `safe-add` — checks
   the checksum the settle step recorded for `PROJ_NEW_LOCK`: setting `PROJ_SETTLED=1`
   by hand fails, and **a resolver must not write to `PROJ_NEW_LOCK` after the
   settle** — no normalising, no renaming in place, no re-run of the manager. A
   resolver that must hand the scanner another name (`npm-shrinkwrap.json`) copies the
   file to a folder of its own directly under `$TMP/<manager>/` and hands over the copy.
8. **Nothing of `$TMP` survives into the install.** `safe-add` removes the temp folder
   before the install starts (it can hold copied settings files with tokens).
   `INSTALL_ARGV` / `INSTALL_ARGV_UNCHECKED` must not contain a path inside `$TMP`, and
   — rule 2 — no variable pointing there may be left in the environment. Checked
   against §6 and D§5 on 2026-12-02: **no resolver as specified needs a file from
   `$TMP` at install time** (every install line of D§5 is the manager, its verb, the
   user's arguments and at most a fixed switch). The places where it would happen by
   accident, each covered by the shared install-environment test of §6: pip's
   `--report $TMP/pip/report.json` (check argv only), pnpm's `--store-dir` and `XDG_*`,
   Yarn's folders, uv's `UV_PROJECT_ENVIRONMENT` and compiled `requirements.txt`, go's
   `GOMODCACHE` / `GOFLAGS`, Composer's `COMPOSER_HOME` and the `svn`-hiding folder on
   `PATH`. Should a later change need a file at install time (a constraints file, a
   pinned list), it is not passed from `$TMP`: the task stops and reports — the answer
   is a design amendment, not a second temp folder.
9. **Unset means "not handed over".** The gate refuses a tree whose arrays the
   resolver did not declare itself (above); a resolver never tests "is `TREE_X` set"
   to decide anything and never reads a contract variable it did not set in this run.
   `GATE_COUNT` must be ≥ 1 for a "clean" or a "findings" outcome (fix wave: a count of
   0 is "could not be checked") — a resolver whose `TREE_SKIP` or baseline could leave
   nothing counted (every listed package skipped) has a defect; the named packages are
   handed over in `TREE_NAMES` wherever D§5 gives required names, and "a named package
   always counts".

### 2.3 Helpers in `bin/add-gate.sh` (T1), used by resolvers

- `run_bounded <secs> <stdout-file> <stderr-file> <cmd…>` — returns the command's exit
  code, 124 on the limit. **As built it differs from the listing below in one point**
  (T1 review): the whole process tree is listed before the parent is signalled, so a
  child cannot outlive the limit by being re-parented. For a resolver: the command runs
  in the background with an empty standard input, both output files are always
  written (stderr is never discarded — read the message from the file), each call
  costs at least one second, and `<cmd…>` may be a function of the resolver's own
  (§2.2 rule 2). The first plan's listing, for reference:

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
  Both **print** the cleaned line and always return 0 (an empty answer is an empty
  line): they are the helpers that are meant to be called as `msg="$(hg_first_line …)"`.
- `hg_resolve_failed <manager> <exit> <message>` — sets the standard reason
  `<manager> could not resolve the tree (exit N): <message>`; exit 124 becomes
  `resolving took longer than <S>s`. It **returns 1** and must be called directly
  (not in `$(…)`): `hg_resolve_failed npm "$rc" "$msg"; return 1`.
- `hg_sum <file>` — the file's SHA-256 (`shasum -a 256`), used by the gate and by the
  project helper so that both compute it the same way.
- `hg_gate_scan` — called by `safe-add` only, never by a resolver. Reads the `TREE_*`
  variables (what it asks of them: §2.2) — per lockfile it compares `TREE_MIN` with the
  number of distinct name@version the scanner lists for that file, the names in
  `TREE_SKIP` left out; every name in `TREE_NAMES` must be listed (folded by
  `TREE_FOLD`). Returns 0 with `GATE_JSON` (path of the
  filtered copy, D§3 last paragraph), `GATE_COUNT` (distinct packages counted — new
  against the baseline, or named; ≥ 1 for a "clean" or "findings" outcome, §2.2 rule 9),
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

Amended after the T11 review (D§4.1), and after probe P8 — the P8 changes are marked
"(P8)" and are built by the task "T11 — delta after P8", not by the fix brief. Four
functions; every failure is return 1 with `UNCHECKED_REASON` (and `UNCHECKED_HINT`
where D§4.1 gives one).

- `hg_project_prepare <manager>` — from `HG_CWD`: the walk, the stops 1–11 of D§4.1,
  the copy, the record. Returns 0 with `PROJ_MODE` = `project` or `none`. For `project`
  it sets `PROJ_TOP` (the real copy top), `PROJ_COPY` (`$TMP/<manager>/proj`; (P8)
  for yarn and uv `$TMP/<manager>/up/…/proj` when settings files of folders above the
  top were copied — D§4.1 stop 2; nobody but the helper builds this path),
  `PROJ_COPY_CWD` (the folder of the copy that corresponds to `HG_CWD`), `PROJ_PKG`
  (the package folder, relative to the top, `.` for the top) and `PROJ_CANDS` (the
  candidate folders, relative, one per line). It does **not** set `PROJ_ROOT`,
  `PROJ_NEW_LOCK`, `PROJ_LOCK_NAME`, `PROJ_BASE`, `PROJ_BASE_SUM` any more — they are
  empty until the settle step.
- `hg_project_empty <manager>` — makes `$TMP/<manager>/proj` for the "outside a project"
  mode (node: with the `hiveguard-resolve` `package.json` of D§5.1), sets `PROJ_COPY`,
  `PROJ_COPY_CWD`, `PROJ_CANDS=.`; applies stop 4 of D§4.1 (a project or settings file
  above the temp folder). The resolver calls it when prepare answered `none`.
- `hg_project_settle <manager>` — **called by the resolver directly after the manager
  returned success, before it reads any file of the copy**, in both modes. Implements
  the settle table of D§4.1. Returns 0 with `PROJ_NEW_LOCK` (absolute path of the
  lockfile the manager wrote in the copy), `PROJ_LOCK_NAME` (its name; an
  `npm-shrinkwrap.json` is reported as such, the resolver hands it to the scanner under
  the name `package-lock.json` as before), `PROJ_ROOT` (project mode: the real folder
  that corresponds to the lockfile's folder — the path of the where line),
  `PROJ_BASE` (`$TMP/<manager>/before/<name>` or empty), `PROJ_BASE_SUM`, and
  `PROJ_SETTLED=1`. (P8) `PROJ_NOCHANGE` is `1` when the add changed nothing and the
  lockfile the project has is handed over as it is (then `PROJ_NEW_LOCK` is that
  unchanged file in the copy and `PROJ_BASE` its pre-run copy), otherwise empty.
  Returns 1 with one of the six reasons of the table.
- `hg_project_verify` — after resolution, **called by `safe-add` itself after every
  successful `hg_resolve_*` of a resolver that set `PROJ_MODE`** (`project` or `none`),
  so that no resolver can forget it. Returns 1 with `internal: the resolver did not
  confirm where the lockfile was written` when `PROJ_SETTLED` is not 1; in project
  mode with `internal: <file> in your project changed during the check` when a
  checksum of a real file that was copied differs from the one taken by prepare, and
  with `internal: <path> appeared in your project during the check` when a watched
  lockfile, `node_modules`, `.venv` or `vendor` is present in a candidate folder or in
  `HG_CWD` and was not there at prepare.

**Contract changes from the T11 review — what the other tasks must honour:**

| Task | Change |
|---|---|
| T1 (gate) | none in the code. The baseline still arrives as path plus checksum, and the gate's rule "a baseline lies under `$TMP/<manager>/before/`" stands — the pre-run copies under `$TMP/<manager>/pre/` are deliberately **not** acceptable as a baseline. Test 21 stands |
| T2 (flow) | step 4: `hg_project_verify` is called whenever the resolver left `PROJ_MODE` non-empty, not only for `project`. One more flow test: a stub resolver that returns 0 with `PROJ_MODE=project` and without `PROJ_SETTLED=1` → exit 3, the "did not confirm" reason, install not run |
| T3, T12, T13 project form, T8 | (1) call `hg_project_settle` right after the manager's exit 0 and return its failure unchanged; (2) take the lockfile, its name and the baseline **only** from the variables it sets — no resolver builds `$PROJ_COPY/<lockname>` itself; (3) the where line prints `PROJ_ROOT` (with `~`), not the copy top; (4) "no lockfile → the no-lockfile line" is decided by `PROJ_BASE` being empty after the settle; (5) the `node_modules` tripwire of D§5.1 runs **before** the settle (an install into the copy is reported as that, not as a lockfile question); (6) stub managers in tests must write or change the lockfile where the real manager would — a stub that leaves the lockfile untouched now ends in exit 3 |
| T3 (pnpm) | additionally the stop of D§5.1 "a pnpm hook file named outside the project": `pnpm config list` in the working folder of the copy and the environment, before the add; a stub test for a `pnpmfile=` line and a `global-pnpmfile=` line in that output, and for a `npm_config_pnpmfile` variable |
| T13 (uv) | the project form outside a project stays stopped before uv runs (D§5.3); it never calls `hg_project_empty` |
| T8 (Composer) | `$HOME` as the current folder is a project when `composer.json` is there; the settle applies in both modes (current folder = only candidate) |
| T10 (documents) | README: the new stops of D§10; "an add that changes nothing is not checked — use `hiveguard scan`"; nested projects described as supported only for the managers P8 has shown |

**Contract changes after P8 — what the other tasks must honour** (in addition):

| Task | Change |
|---|---|
| T1 (gate), T2 (flow) | none. A baseline that is byte-identical to the lockfile is an ordinary input: nothing is new, the required names count |
| T3, T12, T13 project form, T8 | (1) never build `$TMP/<manager>/proj` — the copy's place is `PROJ_COPY`, the working folder `PROJ_COPY_CWD`; every temp path of the resolver's own (cache, store, modules folder) stays directly under `$TMP/<manager>/`, never inside or beside the copy's parents; (2) after a settle with `PROJ_NOCHANGE=1` go on exactly as after any settle — same lockfile variables, same minimum count, **the named packages as required names** — and add to `TREE_NOTES` the line `this add changes nothing: <names> already in <PROJ_LOCK_NAME>; checked as the lockfile has it`; never return 3 (`NOTHING_TEXT`) from a project-copy resolver; (3) the two new reasons (stop 12; "changed <manifest> and wrote no lockfile") arrive through the helper and are passed on unchanged; (4) stub managers in tests: one test per resolver in which the stub exits 0 and touches nothing, in a single project with a lockfile that holds the named package → the usual outcome line plus the note; and one in which the stub changes only the manifest → exit 3 with the new reason |
| T3 (pnpm) | the user-level hook-file stop reads the routes of D§5.1 as rewritten (environment names, pnpm's `config.yaml`, `~/.npmrc`) itself; the `pnpm config list` call for this purpose is dropped |
| T12 (yarn) | the generation call and the add run in `PROJ_COPY_CWD` of a copy that may have settings files above it; nothing else changes. A Yarn 4 refusal (`doesn't seem to be part of the project`, `already listed as a regular dependency`) is the ordinary "could not resolve" reason with Yarn's sentence |
| T13 (uv) | `--no-build` is in every resolution argv the project form can produce (D§5.3: it replaces the lifted "no `[project]` table" stop) |
| T8 (Composer) | probe C2 first; the fail-closed `svn` stop of D§5.7 until it is recorded — **superseded, next table** |
| T10 (documents) | the sentences in the T10 head |

**Contract changes after the second review and P9 — what the other tasks must honour**
(in addition; built in the helper by fix-wave A and "T11 — delta after P9"):

| Task | Change |
|---|---|
| the helper itself | stops are now 1–14 of D§4.1. `hg_project_settle` additionally sets **`PROJ_MIGRATED_FROM`** (bun only: the names, space-separated, of the other-manager lockfiles that were copied from the folder in which the new `bun.lock` appeared; otherwise empty; reset like `PROJ_NOCHANGE`) and can return one more reason (stop 13, with a hint). `PROJ_BASE` may now carry **another name than `PROJ_LOCK_NAME`** (`before/package-lock.json` beside a new `bun.lock`). `hg_project_verify` also returns `internal: <path> in the copy changed after it was settled` |
| T1 (gate) | none in the code: the gate asks only that the baseline lies under `$TMP/<manager>/before/` with the recorded checksum, and compares names and versions from the scanner's output. The scanner recognises a lockfile by its file name — which is why the baseline keeps its own name |
| T2 (flow) | (1) the temp folder is removed on every way out — `EXIT` and the signals `INT`, `TERM`, `HUP` (it can hold copied settings files with tokens); one flow test (T2 step 3). (2) nothing else: the new reasons and hints arrive through `UNCHECKED_REASON` / `UNCHECKED_HINT` as every other |
| T3 (npm, pnpm) | nothing to build for stops 1, 6, 13 — they come from prepare and settle; return their failure unchanged. The npm and pnpm stubs of the shared cases must **not** leave a `node_modules` in the real fixture unless the case is about stop 13. Do not pass or read any `.env` |
| T12 (yarn, bun) | bun: (1) when `PROJ_MIGRATED_FROM` is non-empty add the note of D§5.1 to `TREE_NOTES` — one name: `this project has no bun.lock: bun starts from <name> and writes a new bun.lock`; several: `… bun starts from one of <a>, <b> …`; (2) the baseline is `PROJ_BASE` as it comes, whatever its name; empty → the "no lockfile" line as always; (3) never copy, read or pass a `.env` file — stop 14 is the helper's; (4) one stub test each for (1) and (2) |
| T8 (Composer) | the `svn` rule of D§5.7 as rewritten: hide when `~/.subversion` is missing **or incomplete**; no fail-closed stop; no step 0 (T8 head) |
| T10 (documents) | the sentences in the T10 head |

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
for its recommended answer, and T5 did not start before the maintainer answered (answered 2026-12-01: D8).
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

### Wave 0c — P8: probes from the T11 review (sonnet; Docker) — R1–R7 done 2026-12-01; C2 done in round P9, 2026-12-02

**Status.** R1–R7 are recorded in the file named below; the verdicts are in D§9.2 and
folded into D§4.1 (D§0.0, third table) and into "T11 — delta after P8" (§4). C2 was not run in this wave; **it was run in round P9**
(`docs/audit/2026-12-02-add-tree-probes-P9.md`, with S1–S5 — the questions the second
review of T11 raised; verdicts D§9.2). It holds, with one correction (an incomplete
`~/.subversion` is completed by `svn`), and D§5.7 is built from it; T8 has no probe
step any more. The Mac half (Subversion from Homebrew) was not run and blocks nothing
(D§9.4). The text below is kept as the record of what was asked.


`docs/audit/2026-12-01-add-tree-probes-P8.md`. Same form and rules as wave 0b (exact
command, exit code, output, a verdict line per claim of D§9.4, fixtures worth keeping,
time box 20 minutes per id, "not established" is recorded as such and the stop stays).
Images: `node:22` (npm; pnpm 11 and yarn through corepack — record every version),
`oven/bun`, `ghcr.io/astral-sh/uv`, `composer`. For every case record **which lockfiles
exist before and after, by path and checksum** — that is what the settle step sees — and,
for registry questions, which registry was asked (point the scope at
`http://127.0.0.1:9/` and read the error, as P4 did).

| Id | Do | Record | A result lifts / changes |
|---|---|---|---|
| R1 | npm. Layout `repo/package.json` (+ lockfile, no `workspaces`), `repo/frontend/package.json`. In `frontend`: `npm install left-pad --package-lock-only --ignore-scripts` (a) with `frontend/package-lock.json`; (b) without; (c) both again with `"workspaces": ["packages/*"]` at the top (not matching `frontend`); (d) from `frontend/src/` with an empty `frontend/src/node_modules/` folder; (e) a scope pointed at the dead registry in `.npmrc` at `repo/`, at the folder above `repo/`, and in a workspace member folder — is it used when the command runs in `frontend` / in the member; (f) a project with `yarn.lock` and no npm lockfile: are the versions of the new `package-lock.json` taken from it (pin an old version in `yarn.lock`); (g) `package-lock=false` in `.npmrc` with `--package-lock-only` | lockfile listing before / after per case; registry asked | (d) stop 7; (e) stop 2 for npm, and whether a member `.npmrc` matters; (f) `yarn.lock` in npm's copy list; README |
| R2 | pnpm. (a) `pnpm add left-pad --lockfile-only --ignore-scripts` in a folder below a `pnpm-workspace.yaml` whose `packages:` does not match it, with and without its own `pnpm-lock.yaml`; (b) a hook file `hooks/pf.cjs` that writes a marker, named by `pnpmfile: hooks/pf.cjs` in `pnpm-workspace.yaml`; by `pnpmfile=` in the project `.npmrc`; by `global-pnpmfile=` in the user `.npmrc`; by `npm_config_pnpmfile` / `PNPM_…` in the environment — each with and without `--ignore-pnpmfile`: marker or not; the output of `pnpm config list` for each; (c) a scoped registry in `.npmrc` above the workspace root | as R1; marker presence | (b) the two `pnpmfile` stops; (c) stop 2 for pnpm; README |
| R3 | Yarn 1.22 and Yarn 4. (a) the R1 (a)–(c) layouts with `yarn add left-pad` and the switches of D§5.1; (b) Yarn 1: a `registry` line in `.yarnrc` and a scope in `.npmrc`, each in the folder above the project; Yarn 4: `npmScopes` in `.yarnrc.yml` above the project, and in a member folder with the command run in that member; (c) Yarn 4: `plugins:` with a marker plugin in a member-folder `.yarnrc.yml`, command run in the member and at the root | as R1; marker | stop 2 for Yarn 1; confirms H2 for Yarn 4; whether member rc files matter; README |
| R4 | bun. R1 (a)–(c) with `bun add left-pad --lockfile-only --ignore-scripts`; a scope in `bunfig.toml` and in `.npmrc` above the project root and in a member folder | as R1 | stop 2 for bun; README |
| R5 | uv. (a) `uv add idna --no-sync --no-build` from `proj/src/` (no `pyproject.toml` there); (b) `repo/pyproject.toml` (only `[tool.ruff]`), `repo/svc/pyproject.toml` (a static project) — in `svc`: which `uv.lock`; the same with `[tool.uv.workspace] members = ["libs/*"]` at the top (not matching), with `members = ["svc"]`, with `exclude = ["svc"]`; (c) an index set in `uv.toml`, and in `[tool.uv]` of a `pyproject.toml`, in the folder above the project root: asked or not; `.python-version` above; (d) a workspace member, and a `tool.uv.sources` path dependency, whose `pyproject.toml` has only `[build-system]` with a marker backend and no `[project]`; and one with no `pyproject.toml` table at all beside a `setup.py` that writes a marker: marker or not with `--no-build`; (e) a member manifest with the key spelled `"d\u0079namic"`, `"d\U00000079namic"`, `"d\x79namic"`: accepted as `dynamic` or a parse error | lockfile listing; marker; uv's message | stop 2 for uv; the "no `[project]` table" stop; whether `\x` stays; README |
| R6 | npm, pnpm, Yarn 4, bun, uv: a workspace whose member folder is a symbolic link to a folder outside the workspace; a member whose manifest is a symbolic link | is the member in the new lockfile | stop 5 (a later amendment; no task changes now) |
| C2 | Composer (`composer:2.8.12` with `svn` present, `$HOME/.subversion` absent): the D§5.7 command with a folder first in `PATH` holding an `svn` that exits 127 — exit code, lockfile checksum against the run in the image with Subversion removed, `$HOME/.subversion` after; the plain command with a pre-made `~/.subversion` — checksum listing of that folder before and after. Then both on the macOS host with Subversion from Homebrew if it is installed (through the guard, in a temp folder; otherwise record "not run") | as stated | D§5.7: if Composer fails with `svn` hidden, T8's hiding branch becomes a stop before Composer |
| R7 | all six: add a package that is already a dependency at a version that satisfies the request; move one to the dev group (`-D`, `--dev`): checksum of every lockfile before and after; npm with `package-lock=false`, pnpm with `lockfile=false`: what the lockfile-only command writes | changed / unchanged per manager | whether "did not change a lockfile" can become "nothing to check" (D§2.6) — a Fable amendment, then a small change in `hg_project_settle` |

## 4. Wave 1

### T1 — the gate (opus; critical core A)

**After the T11 review:** no change for this task (§2.5, contract table, row T1).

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

### T11 — project detection and copy (opus; critical core D) — built, reviewed, reopened

The first build (files `bin/add-project.sh`, 439 lines, and
`tests/add-project.test.sh`, groups 1–19) followed the fourth version of D§4.1. The
Fable review found the defects of D§0.0. What follows replaces the original task text.

### T11 — fix brief (opus; critical core D)

**Read first:** D§0.0, D§4.1 in full (it is the specification; the stop numbers and
reason texts below are quoted from it), D§2.4, this plan §2.5. Then the two existing
files. Change only those two files. bash 3.2, `set -u` safe, no top-level side effects,
no manager is ever started by this file. Keep what the review found sound: the
shrinkwrap precedence, `$HOME` never walked, the "above" stop in no-project mode, a
symbolic link at a settings / lock / workspace file stops, the `bun.lockb` reason, a
Composer lock without packages gives no baseline.

**The idea in two sentences.** The helper no longer decides which folder is the project
root: it copies the manager's files from every folder below the copy top, records the
lockfiles, and after the manager ran a new function names the one lockfile that
changed. Everything the copy cannot reproduce is a stop before the copy.

#### A. Rule changes, in the order of `hg_project_prepare`

1. **Table (`_hgp_table`).** Replace `_HGP_ROOTF` by `_HGP_SET`, the settings names
   copied from **every** folder: npm `.npmrc`; pnpm `.npmrc`; yarn `.npmrc .yarnrc
   .yarnrc.yml`; bun `.npmrc bunfig.toml`; uv `uv.toml .python-version`; composer none.
   The workspace file (`pnpm-workspace.yaml`) stays `_HGP_WS` and is copied from every
   folder too. Add `_HGP_WATCH`, the lockfile names the settle step watches: npm
   `npm-shrinkwrap.json package-lock.json`; pnpm `pnpm-lock.yaml`; yarn `yarn.lock`;
   bun `bun.lock bun.lockb`; uv `uv.lock`; composer `composer.lock`. Add
   `_HGP_ABOVESET`, the settings names of stop 2: as `_HGP_SET`, for uv only `uv.toml`.
   Add `_HGP_DECL`: `json-workspaces` (npm, yarn, bun), `ws-file` (pnpm),
   `toml-workspace` (uv), `none` (composer). The table stays the one place a reviewer
   reads.
2. **Composer and `$HOME` (H3).** For `_HGP_FOLDER=current` test `HG_CWD` directly for
   the manifest before any walk; the answer does not depend on where `$HOME` is. Present
   → project, top = package folder = `HG_CWD`; absent → `none`. No "above" stop for
   Composer (unchanged).
3. **Walk and package folder** — unchanged (nearest folder with the manifest, up to the
   boundary; a symbolic link named like the manifest counts as present, so that step 6
   can stop on it instead of the walk passing it by).
4. **No project (`none`).** Stop 3: as built for manifests, lockfiles and the workspace
   file above; new — for every name of `_HGP_ABOVESET`, a file of that name in `HG_CWD`
   or any folder above it up to `/` (skip the user-level names `.npmrc`, `.yarnrc`,
   `.yarnrc.yml` when the folder is exactly `$HOME`) → `a <file> in <folder> may change
   what gets installed, and there is no project here to copy it with; not covered`.
   npm only, stop 7: a folder from `HG_CWD` up to the boundary with `node_modules` and
   no `package.json`.
5. **Copy top** — the highest folder between the package folder and the boundary that
   holds the manifest, a watched lockfile, `bun.lockb` or the workspace file (as built;
   it is now called `PROJ_TOP`, and it is the top of the copy area, not "the project").
6. **Stops above the top.** Stop 1 as built. Stop 2: the same loop over the folders
   above the top up to `/` for `_HGP_ABOVESET`, same reason text, same `$HOME`
   exception as in step 4. uv: a `.python-version` above the top stops only when no
   `.python-version` exists in any folder from `HG_CWD` up to the top.
   Stop 4: the same test (manifest, lockfiles, workspace file, `_HGP_ABOVESET`; same
   `$HOME` exception) for the parent of `$TMP` and every folder above it → the "above
   hiveguard's temporary folder" reason and hint. Stop 4 also runs in `hg_project_empty`.
7. **npm stop 7** in project mode: folders from `HG_CWD` up to, not including, the
   package folder.
8. **One search of the copy area** replaces the manifest search and the root-file copy:
   below `PROJ_TOP`, not entering `node_modules`, `.git`, `.venv`, it prints every path
   named like the manifest or like a name of `_HGP_SET`, `_HGP_WS`, `_HGP_WATCH`,
   `_HGP_STOPS` — **without `-type f`**, so that links and odd file types are seen. Then, per hit: a symbolic link → stop 5; not a regular file → `the
   project could not be copied: <rel> is not a regular file`; a `_HGP_STOPS` name → stop
   6 (anywhere in the area, not only at the top); otherwise copied to the same relative
   path. npm: a `yarn.lock` is copied from a folder that holds neither npm lockfile and
   is never watched. yarn: next to **each** copied `.yarnrc` / `.yarnrc.yml`,
   `.yarn/releases/*` with the existing link guards. The 2000 limit counts manifests, as
   before. Composer: no search — `composer.json` and `composer.lock` of `HG_CWD`.
9. **Stop 5, second pass.** The same search once more with links followed (`find -L`,
   same pruning). A path it prints that the first search did not, or any error line
   from it (a link loop), → `the project could not be copied: <rel> is a symbolic link
   or lies behind one`. If the second pass exceeds the manifest limit, that is the
   "more than" stop.
10. **Content stops, on every copied file** (not only on the chain from the current
    folder): yarn `plugins:` in any copied `.yarnrc.yml` (existing expression); pnpm —
    `grep -Ei 'pnpmfile'` on any copied `.npmrc` or `pnpm-workspace.yaml`, lines whose
    first non-blank character is `#` or `;` left out → `this project names a pnpm hook
    file in <rel> (pnpmfile); the check does not run project code`; uv, per copied
    `pyproject.toml`: (i) the `dynamic` expression as built, without its `\u` half;
    (ii) `grep -E '\\[uUx]'` → the "escaped characters" reason; (iii) no line matching
    `^[[:space:]]*\[[[:space:]]*["']?project["']?[[:space:]]*\]` → the "no [project]
    table" reason, **unless** the file contains `workspace`, or it lies in a folder
    strictly above the package folder and has no line matching
    `^[[:space:]]*\[[[:space:]]*build-system[[:space:]]*\]`. Composer as built.
11. **Candidates.** `PROJ_CANDS` = the package folder, plus every folder strictly
    between it and the top, and the top itself, that declares a workspace:
    `json-workspaces` — its `package.json` contains the text `"workspaces"`; `ws-file` —
    it holds `pnpm-workspace.yaml`; `toml-workspace` — its `pyproject.toml` contains
    `workspace`. bun stop 8 (`bun.lockb` without `bun.lock`) is tested in every
    candidate folder, not only at the top.
12. **Record.** For every watched lockfile now in the copy: relative path and checksum
    into `$TMP/<manager>/pre.sums`, a second copy at `$TMP/<manager>/pre/<rel>`; the
    checksum of that second copy and of the real file must both equal the recorded one,
    else `internal: <rel> in your project changed during the check`. `real.sums` as
    built, now over every copied file. New `real.absent`: for each candidate folder and
    for `HG_CWD`, which of the watched names, `node_modules`, `.venv`, `vendor` do not
    exist. The baseline is **not** chosen here.
13. Guards as built: `TMP` unset or not a folder, the copy folder already existing,
    `HG_CWD` unreadable — each `internal: …`.

#### B. `hg_project_settle <manager>` (new)

List the watched names in `PROJ_COPY` (not entering `node_modules`), checksum each,
compare with `pre.sums`; a file is *changed* when it is new or its checksum differs.
Outcomes exactly as the settle table of D§4.1, reasons verbatim; paths in reasons are
relative to the copy. A changed `bun.lockb` → the `bun.lockb` reason. On the one good
outcome: `PROJ_NEW_LOCK`, `PROJ_LOCK_NAME`, `PROJ_ROOT` (project mode: `PROJ_TOP` plus
the lockfile's relative folder), and — if `pre/<rel>` exists — copy it to
`$TMP/<manager>/before/<name>` (`npm-shrinkwrap.json` → `package-lock.json`), require
its checksum to equal the recorded one (`internal: the saved lockfile does not match
its record`), set `PROJ_BASE`, `PROJ_BASE_SUM`; a `composer.lock` whose pre-run copy
lists no package → no baseline (as built). Then `PROJ_SETTLED=1`. Works in `none` mode
(candidates = `.`, nothing recorded). Calling it twice, or before prepare / empty, →
`internal`.

#### C. `hg_project_verify`

As §2.5: the settled flag first (both modes); the checksum comparison over every copied
real file; the `real.absent` comparison → `internal: <path> appeared in your project
during the check`.

#### D. Tests (`tests/add-project.test.sh`)

Keep the file's style (real temp folders, no stub, own `check`). "Simulate the manager"
below means: the test itself writes or changes a file in the copy, then calls
`hg_project_settle`. Existing groups that change:

| # | Change |
|---|---|
| 1, 2 | assert `PROJ_TOP`; `PROJ_ROOT`, `PROJ_NEW_LOCK`, `PROJ_BASE` are empty after prepare |
| 3 | also: `PROJ_CANDS` is the member and the root (root manifest has `workspaces`); the control (no marker at the root) keeps one candidate |
| 7 | the exact listing per manager now holds settings files and lockfiles of **sub-folders** at their relative paths (plant `.npmrc`, a second lockfile, `.yarnrc.yml`, `bunfig.toml`, `.python-version` in a member folder); the symbolic link named like a manifest leaves this fixture (it is test 24) |
| 8 | `.pnpmfile.cjs` in a **member** folder stops; `plugins:` in a **member-folder** `.yarnrc.yml` stops when the current folder is the root and when it is another member (kills the "chain only" mutation) |
| 9–11 | baseline through the settle: prepare, simulate the manager on the lockfile, settle → `PROJ_BASE` under `before/`, equal to the original bytes, `PROJ_BASE_SUM` its checksum; shrinkwrap saved as `package-lock.json`; no lockfile before → new file accepted, `PROJ_BASE` empty |
| 13 | `hg_project_verify` after a settle; before a settle → the "did not confirm" reason |
| 14 | add: Composer with `HG_CWD=$HOME` and `composer.json` there → `project` (H3); without → `none` |
| 16 | after `hg_project_empty npm`, simulate a new `package-lock.json`, settle → accepted, no baseline |
| 17 | the escaped case becomes `"d\u0079namic" = ["version"]` — the file must **not** contain the letters `dynamic`; assert the "escaped characters" reason. Same for `\U00000079` and `\x79`. A `description = "C:\\users"` (doubled backslash followed by `u`) stops too — asserted, so the over-match is a recorded choice |

New groups:

| # | Given | Expect |
|---|---|---|
| 20 | **H1.** `repo/.git`, `repo/package.json` + `package-lock.json` (no `workspaces`), `repo/frontend/package.json` + its own `package-lock.json` + `.npmrc`; cwd `frontend` | `project`; top = `repo`; the copy holds both manifests, **both** lockfiles and `frontend/.npmrc`; `PROJ_CANDS` = `frontend` only. Simulate npm changing `frontend/package-lock.json` → settle 0, `PROJ_ROOT` = `repo/frontend`, baseline = the original `frontend` lockfile. Same layout for pnpm, yarn, bun, uv (`uv.lock`, root `pyproject.toml` with only `[tool.ruff]`) |
| 21 | H1 layout, simulate a change of the **root** lockfile instead | settle 1, the "wrote its lockfile to package-lock.json, not where this folder's project keeps it" reason |
| 22 | any project; settle without touching anything | settle 1, "reported success but did not change a lockfile", hint present |
| 23 | workspace (root declares it); simulate changes of the root lockfile **and** a new lockfile in the member | settle 1, "changed more than one lockfile" naming both; a lockfile deleted from the copy → the "disappeared" reason; a new lockfile inside `node_modules/x/` only → not counted (the "did not change" reason) |
| 24 | **M3.** a symbolic link named `package.json` in a member folder; a member folder that is a symbolic link to a folder with a manifest; a symbolic link `package.json` in the current folder itself (on the walk); a link loop (`a/b -> ..`) | each returns 1 with "is a symbolic link or lies behind one" naming the relative path; a symbolic link to a folder with **no** watched file below it does not stop |
| 25 | **H2.** `~/work/.yarnrc.yml` above `~/work/app/.git` (yarn); `.npmrc` there (npm, pnpm, bun, yarn); `.yarnrc` (yarn); `bunfig.toml` (bun); `uv.toml` (uv) | each returns 1, the "above the project" reason naming file and path; the same files directly in `$HOME` (`.npmrc`, `.yarnrc`, `.yarnrc.yml`) do **not** stop; `.yarnrc.yml` above under manager npm does not stop |
| 26 | uv: `.python-version` above the top, none inside → stop; one also in the project → no stop | as stated |
| 27 | no project, `.npmrc` in the current folder; in a folder above | returns 1, the "no project here to copy it with" reason |
| 28 | stop 4: `TMP` set to `$T/x/tmp`, a `package.json` planted in `$T/x`; a `.npmrc` there | returns 1 from prepare **and** from `hg_project_empty`, the "above hiveguard's temporary folder" reason and hint |
| 29 | **M1.** `pnpmfile: hooks/pf.cjs` in `pnpm-workspace.yaml`; `pnpmfile=x.cjs` and `global-pnpmfile=/x.cjs` in a project `.npmrc`; `PNPMFILE=` in upper case; the word only in a `#` comment line | first four stop with the "names a pnpm hook file" reason naming the file; the comment does not; the same `.npmrc` under npm does not |
| 30 | **M4.** uv member `pyproject.toml` with only `[build-system]`; a root with only `[tool.uv.workspace]` and members; `repo/pyproject.toml` with only `[tool.ruff]` above a nested static project; the same top file with `[build-system]` added | stop naming the member / copies / copies / stop |
| 31 | npm: `src/node_modules/` without `src/package.json`, cwd `src/deep` below the package folder; the same with `src/package.json` present | stop 7 naming the path / `src` is then the package folder, no stop |
| 32 | bun: `bun.lockb` only in a workspace-root candidate while the member has `bun.lock`; `bun.lockb` only in a nested folder that is not a candidate | stop / no stop. Simulated change of a `bun.lockb` at settle → the `bun.lockb` reason |
| 33 | yarn: `.yarn` is a symbolic link; `.yarn/releases` is one; a file in it is one (the existing guards, so far untested) | each returns 1, "could not be copied … symbolic link" |
| 34 | the copy folder exists before prepare; before `hg_project_empty` | `internal: … exists before the copy` (surviving mutation) |
| 35 | the record check: override `hg_sum` in the test so that the second call for the lockfile answers differently (or let a `cp` function wrapper append a byte to the `pre/` copy) | prepare returns 1, `internal: … changed during the check` (surviving mutation: the comparison was removable) |
| 36 | settle: the `pre/` copy is altered between prepare and settle | settle 1, `internal: the saved lockfile does not match its record` |
| 37 | odd path characters: the project lives in a folder named `a b 'q' [x] *` and has a member `-dash/` and a member `ü ñ/`; run tests 1, 3, 20 shapes there | same results; the listing of the copy equals the expected relative paths byte for byte; nothing is created outside `$TMP` |
| 38 | current folder outside `$HOME` **without** `.git`: `$T/out/a/b` with the manifest in `a` | `project`, top = `a`; a manifest in `$T/out` → top = `$T/out`; none at all → `none` |
| 39 | `TMP` unset; `TMP` naming a file | `internal: no temp folder …` from prepare, empty and settle; nothing created |
| 40 | verify: after a settle, create `node_modules/` in the real package folder; a new `yarn.lock` in the real `HG_CWD`; one that existed before prepare | "appeared in your project" naming it ×2 / no failure |
| 41 | settings below the top (M2): scoped registry line in a member `.npmrc`; `.python-version` in a uv member | present in the copy at the same relative path, bytes equal |
| 42 | the whole real project tree and `$HOME`, checksum listing before prepare and after settle + verify, for the H1 and the workspace layouts | identical |

Run the old groups too; every group that passed must still pass or be listed above as
changed. Report per group, and report every place where this brief and D§4.1 disagree
instead of choosing — the design wins, and the disagreement goes back to the
orchestrator.

**Fable review seat** (whole file, again). Questions: is there a layout for which a
lockfile the manager did not write can reach `PROJ_NEW_LOCK`? can `PROJ_BASE` ever be a
file a manager has written to? is there a file a manager reads from a folder inside or
above the copy area that is neither copied nor a stop? does any stop refuse the plain
single-project and the plain workspace layout (tests 1–3 must stay green without
`--allow-unchecked`)? can a uv project that declares `dynamic`, in any spelling uv
accepts, get past stop 9? Re-run the mutations of the first review (the list in D of
this brief) and say which still survive.

### T11 — delta after P8 (opus; critical core D)

**What this is.** A second, small task on `bin/add-project.sh` and
`tests/add-project.test.sh`, started **after** the fix brief above is committed and its
review has passed. It contains only what probe round P8 changes relative to the fix
brief as written; where the two disagree, this section wins. Rules as for the fix
brief (change only those two files; bash 3.2; `set -u` safe; no manager is ever
started by this file).

**Read first:** D§0.0 third table; D§4.1 — stops 1, 2, 4, 9, 12, "Also recorded before
the manager runs", the settle table and "An add that changes nothing"; this plan §2.5.
The evidence is `docs/audit/2026-12-01-add-tree-probes-P8.md` (ids in brackets).

#### What changes

1. **Stop 2 lifted for npm, pnpm, bun** [R1 e, R2 c, R4]. Their settings names leave the
   "above the copy top" test and the "above the temp folder" test (stop 4). `.npmrc`,
   `bunfig.toml` in a folder above the top: no stop, not copied.
2. **uv `.python-version` above the top** [R5 c]: no stop at all (the "none between the
   current folder and the top" rule of step 6 goes).
3. **Stop 3 (no project) keeps every settings name** — `_HGP_SET` without
   `.python-version` — for all managers, as built. It must not shrink with item 1: give
   the no-project scan its own name list instead of `_HGP_ABOVESET`.
4. **Stop 1, one case passed over, for npm, pnpm and bun only** [R1 a b, R2 a, R4 a], in
   the scan above the top and the scan above the temp folder, **not** in the
   no-project scan: a `package.json` that does not contain the text `"workspaces"`
   (pnpm: and whose folder has no `pnpm-workspace.yaml` — that file is a stop by
   itself) is skipped, and so is a watched lockfile in the same folder as such a
   manifest. A lockfile with no manifest beside it, a manifest with `"workspaces"`, a
   symbolic link named like the manifest (cannot be read as "declares none") → stop as
   built. yarn, uv: unchanged.
5. **Yarn and uv: settings above the top are copied above the copy** [R3 b, R5 c]
   instead of stopping. Names: yarn `.npmrc .yarnrc .yarnrc.yml`, uv `uv.toml` (this is
   what `_HGP_ABOVESET` now means; empty for the other managers). For every folder
   above `PROJ_TOP` up to `/`, each such file — skipping the user-level names when the
   folder is exactly `$HOME`, as built — is copied to the matching folder above the
   copy. If the highest file lies *k* folders above the top: `PROJ_COPY` =
   `$TMP/<manager>/up/` + (*k* − 1) × `u/` + `proj`; the file from *j* folders above
   lies *j* folders above `proj`. No such file → `$TMP/<manager>/proj` as built. Per
   file, the rules of a file inside the area: a symbolic link → `the project could not
   be copied: <absolute path> is a symbolic link`; not a regular file → `… is not a
   regular file`; `plugins:` in a `.yarnrc.yml` → the stop 6 reason naming the absolute
   path; next to a copied `.yarnrc` / `.yarnrc.yml`, `.yarn/releases/*` with the
   existing link guards; the real file goes into `real.sums`. `$TMP/<manager>/up`
   existing before prepare → the `internal: … exists before the copy` reason.
   `hg_project_empty` is not touched (no copying above in no-project mode; stop 3
   still refuses those files there). Stop 4 for yarn and uv still tests their settings
   names above the temp folder.
6. **uv: the "no `[project]` table" test and both its exceptions are removed** [R5 d]
   (step 10 (iii) of the fix brief). `dynamic` and `\\[uUx]` stay exactly as built
   [R5 e].
7. **Stop 12, new** [R7]. bun: any copied `bunfig.toml` with a line whose first
   non-blank character is not `#` and that matches
   `(^|[^A-Za-z0-9_])save[[:space:]]*=[[:space:]]*false` → `this project tells bun not
   to write a lockfile (save = false in <rel>); the check has no tree to read`.
   Composer: `jq -e '.config.lock == false or .config.lock == "false"'` on the copied
   `composer.json` → `this project tells Composer not to write a lockfile (config.lock
   in composer.json); the check has no tree to read`. Both before the record step.
8. **Record** (step 12): also save the package folder's manifest to
   `pre/<PROJ_PKG>/<manifest>` (it is in `real.sums` already).
9. **Settle, the "no lockfile changed" branch** [R7] — replaces the single reason:
   - manifest test: the copy's package-folder manifest equals its `pre/` copy byte for
     byte, or after removing white space **outside quoted strings** (second review,
     L1 — as built by fix-wave A, not `tr -d '[:space:]'`) and every `,` that directly
     precedes `]` or `}` on both sides. Missing `pre/` copy (no-project mode) → "changed".
   - manifest **changed** → `<manager> changed <manifest> and wrote no lockfile; the
     check cannot tell what this add would install`, hint `a setting may be telling
     <manager> not to write a lockfile`.
   - manifest unchanged, `PROJ_CANDS` is exactly the package folder, and exactly one
     watched lockfile is recorded in `pre.sums` for that folder: `bun.lockb` → the
     `bun.lockb` reason; otherwise **return 0** with `PROJ_NEW_LOCK` = that file in the
     copy, `PROJ_LOCK_NAME`, `PROJ_ROOT`, `PROJ_BASE` / `PROJ_BASE_SUM` from the `pre/`
     copy exactly as in the changed case (same checksum check, same Composer "no
     packages → no baseline" rule), `PROJ_NOCHANGE=1`, `PROJ_SETTLED=1`.
   - manifest unchanged, anything else (more than one candidate; no lockfile in the
     package folder; two watched lockfiles there) → the reason and hint as built
     (`… reported success but did not change a lockfile; …`). **In no-project mode:
     the reason without the hint** (ruling of the second review — the hint speaks of
     "the project", and there is none).
   `PROJ_NOCHANGE` is reset to empty by prepare, empty and at the start of settle.
10. Nothing else: the walk, the copy area, stops 5, 6, 7, 8, 10, 11, candidates, the
    other settle rows and `hg_project_verify` stay as the fix brief has them (verify
    covers the files copied above through `real.sums`).

#### Tests

Existing groups that change:

| # | Change |
|---|---|
| 22 | split: (a) a single project **with** a lockfile, settle without touching anything → settle **0**, `PROJ_NOCHANGE=1`, `PROJ_NEW_LOCK` is the copy's lockfile, `PROJ_BASE` under `before/` with the original bytes; (b) a workspace member (root declares the workspace, lockfile at the root) → settle 1, "did not change a lockfile", hint present; (c) a single project **without** a lockfile → the same reason |
| 25 | `.npmrc` above the top under npm, pnpm, bun; `bunfig.toml` under bun → **no stop**, and the file is **not** in the copy nor above it. The yarn and uv rows move to test 43. The `$HOME` rows stay |
| 26 | uv `.python-version` above the top, none inside → **no stop**, not copied |
| 28 | the `.npmrc` half: stops for yarn (and `uv.toml` for uv), does **not** stop for npm, pnpm, bun; a `package.json` without `"workspaces"` above the temp folder: no stop for npm, pnpm, bun, stop for yarn; with `"workspaces"`: stop for all |
| 30 | every row → **copies, no stop** (the reason text is gone from the file); the `dynamic` and escape rows of test 17 must still stop |

New groups:

| # | Given | Expect |
|---|---|---|
| 43 | **Copied above.** yarn: `repo/.git`, `repo/.yarnrc.yml` (a scope line), `repo/app/package.json` + `yarn.lock`; cwd `app`. The same with `.yarnrc` and `.npmrc`; uv with `repo/uv.toml` and `repo/svc/pyproject.toml` | `project`; `PROJ_COPY` ends in `/up/proj`; the file lies in the parent of `PROJ_COPY`, bytes equal; `PROJ_COPY_CWD` = `PROJ_COPY`; nothing else in `up/` |
| 44 | two levels: `~/work/.yarnrc.yml` and `~/work/co/.yarnrc`, project `~/work/co/app` (its `.git` there) | `PROJ_COPY` ends in `/up/u/proj`; `.yarnrc` one above `proj`, `.yarnrc.yml` two above; `$HOME/.yarnrc.yml` planted too → not copied, no stop |
| 45 | the file above is a symbolic link; is a folder; `.yarnrc.yml` above with `plugins:`; `.yarnrc.yml` above with `.yarn/releases/yarn-4.cjs` beside it | stop "symbolic link" naming the absolute path / "not a regular file" / the stop 6 reason / the release file is copied beside the copied settings file |
| 46 | verify after test 43's prepare + simulated lockfile change + settle: then alter the real `repo/.yarnrc.yml` | `internal: … changed during the check` naming it |
| 47 | whole-tree checksum listing (as test 42) for the test 44 layout | real tree and `$HOME` identical; nothing created outside `$TMP` |
| 48 | **Stop 1 passed over.** `$HOME/package.json` (no `"workspaces"`) + `$HOME/package-lock.json`, project `~/p/app` with `.git`: npm; pnpm with `pnpm-lock.yaml`; bun with `bun.lock` | `project`, no stop, neither file in the copy |
| 49 | the same manifest **with** `"workspaces"`; a `package-lock.json` above with no manifest beside it; `pnpm-workspace.yaml` above; the manifest above is a symbolic link; the test 48 layout under yarn; `pyproject.toml` above under uv | each stops with the "above the project" reason |
| 50 | no-project mode with `package.json` (no `"workspaces"`) above the walk, npm | still stops, "above this folder" (the lift must not reach stop 3) |
| 51 | **Stop 12.** bun: `[install.lockfile]` / `save = false`; `save=false` in a member-folder `bunfig.toml`; `# save = false`; `saveTextLockfile = false`; `save = true`. Composer: `"config": {"lock": false}`; `"lock": true`; no `config` | stop / stop / no stop / no stop / no stop; stop / no stop / no stop — reasons verbatim |
| 52 | **Manifest changed, no lockfile.** Single project with lockfile; simulate the manager appending a dependency to the manifest only | settle 1, "changed package.json and wrote no lockfile", hint present, `PROJ_NOCHANGE` empty |
| 53 | **Manifest rewritten in another layout.** uv: `dependencies = ["idna>=3"]` rewritten as a multi-line array with a trailing comma; Yarn: `package.json` re-indented | settle 0, `PROJ_NOCHANGE=1`. Control: one character changed inside a requirement string → test 52's reason |
| 54 | no-change with two watched lockfiles in the package folder (`npm-shrinkwrap.json` and `package-lock.json`); with `bun.lockb` alone; Composer project with `composer.lock`, nothing touched; no-project mode, nothing written | "did not change a lockfile" / the `bun.lockb` reason / settle 0 with `PROJ_NOCHANGE=1` / "did not change a lockfile" **with `UNCHECKED_HINT` empty** (the three project rows that give this reason carry the hint) |
| 55 | npm: project with `yarn.lock` and no npm lockfile; simulate npm writing `package-lock.json` **and** rewriting the copied `yarn.lock` [R1 f] | settle 0, `PROJ_NEW_LOCK` = `package-lock.json`, no baseline, `PROJ_NOCHANGE` empty (a changed file outside the watch list is not counted) |
| 56 | H1 layout (test 20), nothing touched | settle 0, `PROJ_NOCHANGE=1`, `PROJ_NEW_LOCK` is **`frontend`'s** lockfile, never the root's (assert the path) |

Mutations the tests must kill (name them in the report): the pass-over of item 4
applied in no-project mode; applied to yarn; a lockfile without a manifest beside it
passed over; the manifest test removed from item 9; the "only candidate" condition
removed; `PROJ_NOCHANGE` left set from an earlier call; the copy-above loop reading
`$HOME`'s user-level names; the depth off by one (test 44).

**Fable look** (the changed functions only): can an unchanged lockfile reach
`PROJ_NEW_LOCK` in any layout other than "one candidate, one lockfile in it, manifest
unchanged"? Is there a manifest change that the white-space comparison calls
"unchanged"? Can a file copied above end up inside `PROJ_COPY`, or a file of the copy
area above it? Does any plain layout of tests 1–3 now behave differently?

### T11 — delta after P9 (opus; critical core D)

**What this is.** A third, small task on `bin/add-project.sh` and
`tests/add-project.test.sh`, started when fix-wave A of the second review (M1, M2,
M3 a–c, L1–L4, the no-project ruling) is committed. It contains **only** what probe
round P9 changes relative to that code; everything fix-wave A built and this section
does not name stays as it is. Rules as for the fix brief (those two files only; bash
3.2; `set -u` safe; this file never starts a manager). Tests are numbered from 70.

**Read first:** D§0.0 fifth table; D§4.1 — "bun in a project without `bun.lock`",
stop 1 (the two "not passed over" paragraphs), stops 6, 13, 14, the settle table, "The
baseline"; this plan §2.5, the table "Contract changes after the second review and
P9". Evidence: `docs/audit/2026-12-02-add-tree-probes-P9.md` (ids in brackets).

#### What changes

1. **bun: the interim stop "a `<f>` without a bun.lock beside it …" is removed; the
   file is copied** [S1].
   - Copy: in every folder of the copy area that holds neither `bun.lock` nor
     `bun.lockb`, each of `package-lock.json`, `pnpm-lock.yaml`, `yarn.lock` that is
     there is copied in place — the mechanism npm's `yarn.lock` already uses (the
     "further names" list), with the extra condition on the folder. The link, "not a
     regular file" and checksum rules of every copied file apply (so `real.sums`
     holds them and verify covers them). They are **not** on the watch list.
   - Record: each such file is also saved under `pre/` with its checksum, like the
     watched lockfiles, in a list of its own (it must not enter the settle
     comparison).
   - One stop, before the record step: a folder in which `pnpm-lock.yaml` is copied
     under this rule also holds `pnpm-workspace.yaml` (present in any form, a link
     included) → `a pnpm workspace (<rel>/pnpm-workspace.yaml) without a bun.lock:
     bun would convert it, and the check does not copy that file; not covered`.
   - Settle, first row only (one lockfile **new**, it is `bun.lock`, folder a
     candidate): collect the names recorded in that list for the same folder into
     `PROJ_MIGRATED_FROM`. Exactly one → `PROJ_BASE=$TMP/bun/before/<that name>`
     made from its `pre/` copy, `PROJ_BASE_SUM` from the record, with the same
     checksum check as every baseline (mismatch → the existing internal reason).
     None or several → `PROJ_BASE` empty. `PROJ_LOCK_NAME` stays `bun.lock`.
     `PROJ_MIGRATED_FROM` is empty in every other row and for every other manager,
     and is reset where `PROJ_NOCHANGE` is.
   - A folder with `bun.lock` or `bun.lockb`: nothing of this — as before.
2. **npm: the interim stop "a node_modules folder without an npm lockfile beside it …"
   is replaced by stop 13, and pnpm joins it** [S2; pnpm from memory, D§4.1].
   - Before the run (where the interim stop stands): only when `PROJ_CANDS` is
     exactly the package folder, that real folder holds `node_modules` (present in
     any form) and none of the manager's watched lockfiles. No other candidate
     layout stops here any more.
   - In settle, first row, when the lockfile is **new** (no `pre/` copy): if
     `PROJ_ROOT`, or the real folder of any candidate at or below it, holds
     `node_modules` → return 1. Project mode only (outside a project the folder
     above is stop 7's business).
   - Both with: `this project has installed packages (<path>/node_modules) and no
     <lockfile>; <manager> would start from the installed versions, which the check
     does not copy` — `<lockfile>` is `package-lock.json` / `pnpm-lock.yaml`, `<path>`
     with `~` as elsewhere — and `UNCHECKED_HINT`: npm `write the lockfile first (npm
     install --package-lock-only --ignore-scripts), then repeat`; pnpm `create
     pnpm-lock.yaml first, then repeat`.
   - Managers: npm and pnpm, by a table entry; yarn and bun never.
3. **pnpm `configDependencies`: no change** [S3]. The stop and both reason texts stay
   as fix-wave A built them; remove only the word "interim" from the comment and cite
   S3.
4. **pnpm: `packageManager` above** [S4]. In the pass-over test of stop 1 (scan above
   the top, and above the temp folder — stop 4; not the no-project scan, which never
   passes over): for pnpm, a manifest that contains the text `"packageManager"` is
   passed over only when some `package.json` on the chain from the current folder up
   to the copy top, both included, contains that text too (for `hg_project_empty`:
   the manifest of the empty project never does, so it is never passed over).
   Otherwise stop: `a package.json above the project (<path>) names the package
   manager for this folder ("packageManager"); the check's copy would not see it;
   not covered`, hint `put a "packageManager" entry into this project's package.json,
   then repeat`. A plain text test on both sides (the M1 escape rule already refuses
   the pass-over for a manifest with a backslash-`u`). npm, bun: unchanged.
5. **bun: stop 14, `.env`** [S5]. A new check in prepare (project and `none`) for bun
   only, before anything is copied.
   - Files: `.env`, `.env.local`, `.env.development`, `.env.production`, `.env.test`,
     `.env.development.local`, `.env.production.local`, `.env.test.local` in
     `HG_CWD` and every folder above it up to the copy top; in mode `none`, `HG_CWD`
     only. A name that exists and cannot be read as a file → stop, `<file> could not
     be read; the check cannot tell whether bun takes settings from it`.
   - (a) a line whose first non-blank character is not `#` and that contains, ignoring
     case, a name starting with `BUN_CONFIG_` or `NPM_CONFIG_` (not preceded by a
     letter, digit or `_`);
   - (b) project mode: collect every name written as `$NAME` or `${NAME}` in the
     `bunfig.toml` and `.npmrc` files of the copy area; a non-comment line that
     contains one of them as a whole word.
   - → `bun would read <NAME> from <rel file> when it resolves; the check never
     copies .env files`, hint `set <NAME> in your shell instead of in <rel file>,
     then repeat`. `<NAME>` is the matched name only, cut with a name pattern —
     **no other part of the line may reach a variable, the reason, or `$TMP`**.
   - No `.env*` file is ever copied: none of these names may enter any copy list.
6. Nothing else. In particular: M1, M2, L1–L4, the no-project ruling, the pnpm escape
   stop, the candidates, every other settle row and verify stay as fix-wave A has
   them.

#### Tests

Existing tests of fix-wave A that change: the test of the bun interim stop becomes
test 70 (copies, no stop); the test of the npm interim stop splits into 76 (still
stops, new text) and 77 (no longer stops). The `configDependencies` and escape tests
stand unchanged.

| # | Given | Expect |
|---|---|---|
| 70 | **bun, converted lockfile.** Single project, no `bun.lock`, with `package-lock.json`; the same with `yarn.lock`; with `pnpm-lock.yaml` | `project`, no stop; the file is in the copy, bytes equal; simulate bun writing `bun.lock` → settle 0, `PROJ_NEW_LOCK` = `bun.lock`, `PROJ_BASE` = `$TMP/bun/before/<that name>` with the original bytes, `PROJ_BASE_SUM` its checksum, `PROJ_MIGRATED_FROM` = the name, `PROJ_NOCHANGE` empty |
| 71 | two of them in the folder | both copied; settle 0; `PROJ_BASE` empty; `PROJ_MIGRATED_FROM` lists both |
| 72 | `bun.lock` **and** `package-lock.json`; `bun.lockb` and `package-lock.json` | the other lockfile is **not** in the copy, settle on a changed `bun.lock` gives the `bun.lock` baseline, `PROJ_MIGRATED_FROM` empty / the `bun.lockb` reason as before |
| 73 | test 70's first layout, and the simulated manager also rewrites the copied `package-lock.json`; the real `package-lock.json` is a symbolic link; the real one is altered between settle and verify | settle 0 with the baseline holding the **original** bytes (the rewritten file is neither a second lockfile nor the baseline) / the symbolic-link stop / verify: `internal: … changed during the check` |
| 74 | `pnpm-lock.yaml` + `pnpm-workspace.yaml`, no `bun.lock`; the same with `bun.lock` present | the pnpm-workspace reason verbatim / no stop |
| 75 | workspace: root declares `"workspaces"` and has `package-lock.json`, cwd is a member, no `bun.lock` anywhere. Simulate `bun.lock` written (a) at the root, (b) in the member | (a) baseline = the root's `package-lock.json`, `PROJ_MIGRATED_FROM` set; (b) settle 0, no baseline, `PROJ_MIGRATED_FROM` empty |
| 76 | **Stop 13, before the run.** npm: single project with `node_modules/` and no lockfile; the same with only a `yarn.lock`; with `package-lock.json`; with `npm-shrinkwrap.json`. pnpm: `node_modules/` and no `pnpm-lock.yaml`; with it | stop, reason and hint verbatim / stop / no stop / no stop; stop with the pnpm texts / no stop |
| 77 | **A member with its own `node_modules` is not refused.** npm workspace: root with lockfile and `node_modules`, member (cwd) with `node_modules`; simulate the root lockfile changing | prepare 0; settle 0 with the root baseline |
| 78 | **Stop 13, in settle.** npm workspace root **without** lockfile, member (cwd) with `node_modules`; simulate a new root `package-lock.json`. Controls: no `node_modules` anywhere; `node_modules` only at the root | prepare 0, settle 1 with the stop 13 reason naming the member's folder and the hint / settle 0, no baseline / settle 1 |
| 79 | test 76's first layout and test 78's under yarn and under bun | no stop at prepare; settle 0 |
| 80 | **`packageManager` above.** `~/work/package.json` = `{"packageManager":"pnpm@9.15.0"}`, project `~/work/app` (its `.git` there). pnpm; pnpm with the entry also in `app/package.json`; pnpm with cwd `app/sub` where only `app/package.json` has it; npm; bun; yarn. And such a manifest above `$TMP`: pnpm in project mode, pnpm through `hg_project_empty`, npm | stop with reason and hint verbatim / no stop / no stop / no stop / no stop / the existing "above the project" reason. Above `$TMP`: stop / stop / no stop |
| 81 | **Stop 14 (a).** bun project with `.env` holding `SECRET=s3cr3t-value` and `BUN_CONFIG_REGISTRY=http://r.example/`; with `npm_config_registry=…`; with `export NPM_CONFIG_REGISTRY=…`; with `# BUN_CONFIG_REGISTRY=…` only; with `MY_BUN_CONFIG_X=1` only; with `DATABASE_URL=…` only; the first content in `.env.local` and in `.env.production.local`; `.env` one folder above cwd inside the top; `.env` above the top; the first layout under npm, pnpm, yarn | stop naming the variable and the file, hint verbatim / stop / stop / no stop / no stop / no stop / stop, stop / stop / no stop / no stop ×3. **In every row:** no file named `.env*` anywhere under `$TMP`; the strings `s3cr3t-value` and `r.example` appear in no file under `$TMP` and not in `UNCHECKED_REASON` / `UNCHECKED_HINT` |
| 82 | **Stop 14 (b).** `bunfig.toml` with `registry = "$MY_REG"` and `.env` with `MY_REG=…`; `.npmrc` with `_authToken=${NPM_TOKEN}` and `.env` with `NPM_TOKEN=…`; the reference without the `.env` line; the `.env` line without the reference; `.env` holds `MY_REGISTRY=…` while the reference is `$MY_REG`; no-project mode with `.env` holding `BUN_CONFIG_REGISTRY`; no-project with `NPM_TOKEN` only; a `.env` that is a folder | stop naming `MY_REG` / stop naming `NPM_TOKEN` / no stop / no stop / no stop (whole word) / stop / no stop / the "could not be read" reason |
| 83 | whole-tree checksum listing (as test 42) around prepare + settle + verify for the layouts of tests 70, 78 and 81 | real tree and `$HOME` identical before and after; nothing created outside `$TMP` |

Mutations the tests must kill (name them in the report): the other-manager lockfile
copied although `bun.lock` exists; such a file added to the watch list (test 73 turns
into "more than one"); the baseline taken from the copy instead of `pre/`; a baseline
chosen when two were copied; `PROJ_MIGRATED_FROM` left set from an earlier call; the
pre-run half of stop 13 applied to every candidate again (test 77); the settle half
applied when the lockfile was not new (test 77); stop 13 applied to yarn or bun; the
`packageManager` exception applied to npm or bun, or looking only at the package
folder's manifest (test 80, `app/sub`); stop 14 matching a comment line, matching
inside a longer name, or writing the matched line anywhere.

**Fable look** (the changed functions only): can a file bun did not start from become
the baseline? Can a new lockfile be accepted while installed packages exist where the
manager would have read them — in any candidate layout? Is there a layout in which
the `packageManager` of a folder above still decides and the run goes on? Can any
byte of a `.env` value reach `$TMP`, a variable that outlives the function, or the
output? Does any plain layout of tests 1–3, or any test of fix-wave A outside the
two named above, now behave differently?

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
   **After the second review of T11:** the folder can hold copied settings files with
   registry tokens (`.npmrc`, `.yarnrc.yml`, `uv.toml`), so it is removed on **every**
   way out: the same cleanup is bound to `INT`, `TERM` and `HUP` (cleanup, then exit
   with the signal's code), it is installed **before** anything is written into the
   folder, no later trap in any sourced file may replace it, and the install step
   starts only after the cleanup has run or runs with the trap still in place. The
   folder is created with access for the user only (`mktemp -d` does; assert `700`).
   Flow tests: a stub resolver that plants `$TMP/x/.npmrc` and (a) returns 1, (b)
   exits the shell with `exit 7`, (c) sends `TERM` to the run, (d) is killed by the
   time limit → in each case the folder is gone afterwards. (`KILL` cannot be
   handled; README says so in one sentence — T10.)
4. Source the gate, the project helper and the resolver (§2.1). Call `hg_plan_*`, print
   the first line, call `hg_resolve_*`, then `hg_project_verify` whenever the resolver
   left `PROJ_MODE` non-empty (`project` or `none` — §2.5; a failure is "unchecked"), print `TREE_WHERE`, the `TREE_NOTES`, the "no lockfile"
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

**From the T2 review — shared cases every resolver test file adds** (§2.2 rules 1–9):

- *install environment* (rules 2, 8): in the clean-tree case the install call's
  recorded environment (`stubs/<manager>.env` of the last call) contains **none** of
  the variables the check passes to the manager, its `PATH` line contains no folder of
  the run's temp folder, no word of its argv starts with that folder, and its cwd is
  the test's current folder. The temp folder's path is taken from the resolution call
  of the same stub (its cwd or an argv word under `hiveguard-add.`), and that folder no
  longer exists when the install stub runs (the stub tests `[ -d … ]` itself and
  records the answer) — as built by the T2 fix wave; until its commit is in, this one
  assertion is reported, not weakened;
- *hostile arguments* (rule 5): an argument with a blank and a `*`, in a current
  folder that holds files the `*` would match → refused with the "not understood" /
  "not a registry package" reason **naming the argument as typed**, manager stub not
  run (gem: carried as **one** argv line into the stub); an empty argument (`''`) →
  refused, stub not run (gem: carried); `--` → refused (gem: carried);
- *status checks* (rule 1): the manager stub exits 0 and writes **nothing** (no
  lockfile, no report, no output) → exit 3, never a clean line; the manager stub
  exits 0 and writes a file the resolver cannot read (binary noise) → exit 3;
- *return codes* (rule 6): the manager stub exits 3 → exit 3 with the "could not
  resolve the tree (exit 3)" reason — not "nothing to check", not an "internal" reason;
- *time limit* (rule 7): `HIVEGUARD_ADD_TIMEOUT=1` and a manager stub that sleeps 5 s →
  exit 3, `resolving took longer than 1s`, and the stub's process is gone afterwards;
- *names and state* (rules 2, 3) — a static check inside the test file, on the resolver
  file's text: every function it defines is `hg_plan_<fam>`, `hg_resolve_<fam>` or
  starts with `_hgr_<fam>_`; no line outside a comment has, as a command, `export`,
  `declare -x`, `exit`, `hg_exit`, `trap`, `umask`, `shopt`, `eval`, `set -…`/`set +…`,
  or a `cd` outside the one `_hgr_<fam>_in` helper; and none assigns `PATH`, `IFS`
  (other than `IFS= read` / `local IFS`), `TMP`, `MGR`, `USER_ARGS` or a name that
  starts with `_HG_`, `_HGP_`, `HG_`, `GATE_` or `PROJ_`;
- *the guard word* (rule 4; npm, pnpm, yarn, bun): the `→ installing: ` line starts
  with the bare manager name followed by a blank (the stub cannot show its own word 0:
  the guard's function of that name is what calls it).

**Stub approach, the same for every task** (`tests/add-helpers.sh`, §2.4 — nobody in
wave 3 edits that file; a missing helper is reported): `add_sandbox` copies the real
`bin/` (gate, project helper, the resolver under test, the guard file as shipped);
the manager is a `stub_script` that branches on its argv — the resolution call writes
the fixture lockfile **into its own cwd** (where the real manager would), the install
call only records; calls are told apart by `stubs/<manager>.argv.<n>` and
`$HG_STUB_CALL`; the scanner is `stub_osv` with a spec that lists what the fixture
lockfile holds (index 1 = the new lockfile, 2 = the baseline). `run_add` gives
`ADD_RC`, `ADD_OUT`, `ADD_ERR`. Fixtures are read from `tests/fixtures/add-tree/`; a
task that needs a new fixture adds it under its own prefix (`npm-`, `pnpm-`, `gem-`,
`pip-`, `uv-`, `cargo-`, `go-`, `composer-`, `yarn1-`, `yarn4-`, `bun-`) and changes no
existing one. Each test file ends with `add_done` and is picked up by `tests/run.sh`
by its name alone.

**Mutation list.** Before reporting, the implementer applies each mutation below to
the resolver, one at a time, runs its own test file, records "red" or "green", and
reverts; the report carries the table. A mutation that stays green is a missing test —
the test is added, not the mutation dropped. Common to all eight tasks:

| # | Mutation of the resolver | Must turn red |
|---|---|---|
| M1 | the manager's non-zero exit is ignored (the `|| rc=$?` result is not tested) | "manager exits non-zero" |
| M2 | each safety switch of D§5 removed from the resolution command, one at a time (also each variable passed with `env`) | the literal-switch assertions |
| M3 | one check-only variable is `export`ed instead of passed with `env` | the install-environment case |
| M4 | the allowlist's fallback branch accepts an unknown flag | "unknown flag", "hostile arguments" |
| M5 | `TREE_MIN` set to the constant `1` | the minimum-count case from the fixture |
| M6 | `"${USER_ARGS[@]}"` replaced by an unquoted expansion in the resolution or install argv | "hostile arguments" |
| M7 | the last `return 1` of the unreadable-output branch changed to `return 0` | "status checks" |
| M8 | `hg_resolve_failed …; return 1` changed to `return "$rc"` | "return codes" |
| M9 | the `run_bounded` wrapper removed from the main manager call | "time limit" |
| M10 | project-copy resolvers: `TREE_LOCKS` built as `$PROJ_COPY/<lockname>` instead of `PROJ_NEW_LOCK`; `TREE_BASE` left empty although `PROJ_BASE` is set; the settle call skipped; the named packages left out of `TREE_NAMES` | the nested-layout case; "a finding only on a package the project already had"; exit 3 with the "did not confirm" reason; "named package already present with a finding" |

Each task head below adds its own rows and names its files, its test file and its
review seat on one **Brief** line. File ownership in wave 3 is disjoint by
construction — one resolver file and one test file per task; the only file with two
owners is `bin/add-resolve-node.sh` (T3, then T12 in wave 3b, never at the same
time). Not owned by any wave-3 task and not edited by one: `bin/safe-add`,
`bin/add-gate.sh`, `bin/add-project.sh`, `tests/add-helpers.sh`, `tests/run.sh`, every
other test file, the existing fixtures.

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
  with its reason, manager stub not run;
- **from the T11 review (§2.5):** the nested layout of T11 test 20 (a top-level manifest
  and lockfile, the current folder a nested project with its own) — the stub changes
  the nested lockfile → clean, the where line names the nested folder, the baseline is
  the nested lockfile's old content; the stub changes the top-level lockfile instead →
  exit 3 with the "wrote its lockfile to" reason, scanner stub not called;
- a manager stub that exits 0 and changes no lockfile → exit 3, the "did not change a
  lockfile" reason and hint, scanner stub not called, install not run;
- a workspace member: the stub changes the root lockfile → the where line names the
  root.

### T3 — node: shared part, npm, pnpm (opus). D§4.1, D§5.1; probes V4, N1, N2, N5; Q9.
**Brief.** Owns: `bin/add-resolve-node.sh` (creates it), `tests/add-node.test.sh`, new fixtures `npm-*` / `pnpm-*`, `docs/audit/2026-12-01-add-tree-probes-T3-macos.md`. Stubs: `npm`, `pnpm` as `stub_script` (resolution call writes the fixture lockfile into its cwd; install call records), `stub_osv`. Review: opus, no critical-core seat. Starts now, in parallel with T4, T5, T13, T6, T7, T8; T12 starts only after this task's commit.
**After the T2 review (2026-12-02) — in addition; where it disagrees, this holds:** obey §2.2 rules 1–9 and add the shared T2-review cases of this wave. (1) Every switch is passed per call: `run_bounded … _hgr_node_in "$PROJ_COPY_CWD" env XDG_CACHE_HOME=… XDG_STATE_HOME=… pnpm add …` — nothing is exported, hiveguard's shell never changes folder. (2) `INSTALL_ARGV=(npm install "${USER_ARGS[@]}")` / `(pnpm add "${USER_ARGS[@]}")`, built in the plan function in one assignment, word 0 the bare name. (3) `-g`: `hg_project_prepare` is not used, **`hg_project_empty` is called directly** and the settle step runs as in every mode — `safe-add` refuses an npm, pnpm, yarn or bun result without `PROJ_MODE`. (4) Until T12: for `MGR` yarn or bun the plan function returns 1 with `UNCHECKED_REASON="internal: no resolver for $MGR"`, `PKG_LABEL` not set, and `INSTALL_ARGV=(yarn add "${USER_ARGS[@]}")` / `(bun add "${USER_ARGS[@]}")` so that `--allow-unchecked` has a command; one test each. (5) `npm-shrinkwrap.json`: `PROJ_NEW_LOCK` is never renamed or rewritten (rule 7) — after the settle the resolver copies it to `$TMP/npm/scan/package-lock.json` (`cp` and `cmp` checked) and hands that copy over in `TREE_LOCKS`; this is the one case in which a project-copy resolver hands over a path other than `PROJ_NEW_LOCK`. (6) The shared part is written for a second owner: the per-manager `case` has a `yarn|bun)` branch that T12 will replace, and every shared helper (`_hgr_node_…`: spec parsing, flag tables, mode selection, minimum counts, where lines, the tripwire, `_hgr_node_in`) takes the manager as an argument and holds no npm- or pnpm-only assumption — T12 calls them and does not edit them. Own mutation rows: the `node_modules` tripwire removed; the tripwire moved after the settle; `-g` carried into the resolution argv; `-g` path calling neither `hg_project_empty` nor the settle; one of the three hook-file sources (environment, pnpm `config.yaml`, `~/.npmrc`) skipped; the `PROJ_NOCHANGE` note dropped; the workspace switch opened; the shrinkwrap copy replaced by a rename.
**After the second review and probe P9 — in addition; where it disagrees, this holds:** starts when "T11 — delta after P9" is committed. Honour "Contract changes after the second review and P9" (§2.5). Nothing new to build: stop 13 (installed packages and no lockfile — npm, pnpm), the pnpm `configDependencies` stop and the pnpm `packageManager` stop come from `hg_project_prepare` / `hg_project_settle` with reason and hint; return them unchanged. Two stub tests that they reach the output with the hint (one from prepare, one from settle). Fixtures of every other case must not contain a real-folder `node_modules` without a lockfile. Probe S6 (D§9.4, optional) fits beside this task: if it is run and pnpm does not read the installed tree, stop 13 becomes npm-only by one table entry in the helper.
**After probe P8 — in addition to everything below; where it disagrees, this holds:** starts when "T11 — delta after P8" is committed. Honour "Contract changes after P8" (§2.5): `PROJ_COPY` only; the `PROJ_NOCHANGE` note line (for npm and pnpm it does not occur with the real managers — R7: both rewrite the lockfile on every add — but the stub tests of the contract are built all the same, the branch is shared with T12). **pnpm user-level hook stop, rewritten (D§5.1, R2 b):** before the add, hiveguard itself tests (a) the environment for a name that, lower-cased, is `pnpm_config_pnpmfile`, `pnpm_config_global_pnpmfile`, `npm_config_pnpmfile` or `npm_config_global_pnpmfile`; (b) `${XDG_CONFIG_HOME:-$HOME/.config}/pnpm/config.yaml` and `$HOME/Library/Preferences/pnpm/config.yaml` and (c) `$HOME/.npmrc` for the word `pnpmfile` on a non-comment line → the D§5.1 reason naming the variable or file. The `pnpm config list` call for this purpose and its stub tests are dropped; tests instead: each of the four variable names (one in upper case), each of the three files, a comment line (no stop), `PNPM_PNPMFILE` (no stop). The project-side stops stay in T11. `--ignore-pnpmfile` stays in the pnpm line. npm: a copied `yarn.lock` may be rewritten by npm in the copy (R1 f) — never read it, never treat it as a result; one stub test in which the npm stub also rewrites `yarn.lock`.
**After probe P7 (N6) — replaces "waits for Q9 and N6" below:** (1) every pnpm call (the version call and the add; the `pnpm config list` call is gone since P8) gets `XDG_CACHE_HOME=$TMP/pnpm/xdg/cache` and `XDG_STATE_HOME=$TMP/pnpm/xdg/state` — passed with `env` in that call, never exported — next to `--store-dir`; tests assert both in the stub's recorded environment. (2) The workspace branch is **built** (a `node_modules` in the copy → the note line of D§5.1) **behind one switch that ships closed**: until the macOS listing below is recorded empty in `docs/audit/2026-12-01-add-tree-probes-T3-macos.md`, a `node_modules` in the pnpm copy is `internal: pnpm installed packages into the copy instead of only resolving`. Tests cover both positions of the switch. (3) **Obligation before the pnpm-workspace path is declared done:** on the macOS host, pnpm 11 through the bumblebee guard (never around it), the P7 workspace fixture copied to a temp folder: checksum listing of `~/Library/Caches/pnpm`, `~/Library/pnpm`, `~/Library/Preferences/pnpm`, `~/.cache`, `~/.local`, `~/.config/pnpm` and any `~/.pnpm*` before the D§5.1 line, after it, and after the temp folder is removed — root, `-w`, member. Empty → open the switch, one commit. Not empty → try `--cache-dir $TMP/pnpm/cache` and what the listing names; a write that cannot be moved → the switch stays closed and the orchestrator takes it to the maintainer (D9's condition). (4) No version test: 11.29 writes only the lockfile, 11.23 installs into the copy; the same code serves both.
**After the T11 review:** honour the contract table at the end of §2.5 (settle call, lockfile and baseline only from its variables, where line from `PROJ_ROOT`, stubs must change the lockfile) and the three extra shared cases of this wave.
pnpm also gets the user-level hook-file stop of D§5.1.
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
the resolution argv and kept in the install argv; `-g` → `hg_project_prepare` not used
(`hg_project_empty` and the settle are), "global install" where line, `-g` absent from the resolution argv and present in the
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
**Brief.** Owns: `bin/add-resolve-gem.sh`, `tests/add-gem.test.sh`, new fixtures `gem-*`. Stubs: `gem` as `stub_script` (the `--explain` call prints a fixture; the install call records), `stub_osv`. Review: **fable, core C** — the transform and the generated `Gemfile.lock` only. Starts now.
**After the T2 review (2026-12-02) — in addition; where it disagrees, this holds:** obey §2.2 rules 1–9 and add the shared T2-review cases of this wave. (1) No project copy: no `PROJ_*` is touched. (2) The one manager call is `run_bounded "$HG_TIMEOUT" "$out" "$err" gem install --explain "${USER_ARGS[@]}"` in the user's own environment and folder — nothing to pass, nothing to `cd` to. (3) gem is the pass-through manager of rule 5: the arguments are **quoted, not judged** — an argument with a blank, a `*`, an empty one and `--` reach the stub as one argv line each; the only refusals are the two of D§5.4 (`.gem` file, a word with `/`). (4) Hand-over: the lockfile is `$TMP/gem/Gemfile.lock`; `TREE_LOCKS=("$TMP/gem/Gemfile.lock")`, `TREE_MIN=(<distinct explain lines>)`, `TREE_BASE=("")`, `TREE_BASE_SUM=("")`, `TREE_NAMES=()`, `TREE_SKIP=()`, `TREE_FOLD=exact` — all seven set, the empty ones too (rule 9). (5) `INSTALL_ARGV=(gem install "${USER_ARGS[@]}")`; `PKG_LABEL`: the arguments that do not start with `-`, comma-separated, with any control character replaced by `?` (a label only — nothing is decided from it); when there is none, plan returns 2 with `USAGE_MSG="no gem named"`. (6) The pipeline around the transform is checked piece by piece (rule 1): the `awk` status, the `sort -u` status and the write of the lockfile each end in "could not be read" when they fail — `set -o pipefail` is not relied on. Own mutation rows: `sort -u` removed; a `?` row accepted; output without the header accepted; the minimum taken from the number of readings; the `.gem` / `/` refusal removed; the transform's `found = 1` line removed.
**After probe P7 (G2):** the where line is now `checked: every gem this install would use — also the ones already installed, at the version that is installed.` (D§5.4); nothing else changes — no "already installed" split, every listed gem counts. One more fixture test from P7's third state (`rack-3.0.0` on the list while 3.2.9 is the newest): the pair handed to the scanner is `rack 3.0.0`.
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
verbatim (`checked: every gem this install would use — also the ones already installed,
at the version that is installed.` — the P7 line above) and does **not** contain
`already installed packages were not checked`.
Fable seat: the transform and the generated `Gemfile.lock` only — can a gem that is in the
explain output be absent from the lockfile?

### T5 — pip (opus; the argument reader is core E). D§5.2, D§8 E; probes V1, V2, Y1, Y2, Y3, Y4; Q8.
**Brief.** Owns: `bin/add-resolve-pip.sh`, `tests/add-pip.test.sh`, new fixtures `pip-*`. Stubs: `python3` / `python` as `stub_script` (also planted at `$VIRTUAL_ENV/bin/python`; branches on `-m pip --version`, `-c`, `-m pip config list`, the dry run — writes the report fixture to the path after `--report` — and the install), `stub_osv`. Review: opus + **fable, core E** — `_hgr_pip_read_args`, the configuration check and their tests only. Starts now: Q8 is answered (decision D8, D§14 — the recommendation) and Y4 is recorded (P6; D§9.2).
**After the T2 review (2026-12-02) — in addition; where it disagrees, this holds:** obey §2.2 rules 1–9 and add the shared T2-review cases of this wave. (1) **The Python is chosen in the plan function, before the reader** — the choice of the path is pure (`$VIRTUAL_ENV/bin/python` when `VIRTUAL_ENV` is set, else the first `python3`, else `python`, found on `HG_USER_PATH` with `py="$(PATH="$HG_USER_PATH"; type -P python3)"` — the `PATH` change stays inside the `$(…)`): so that `INSTALL_ARGV=("$py" -m pip install "${USER_ARGS[@]}" --only-binary=:all:)` and `INSTALL_ARGV_UNCHECKED=("$py" -m pip install "${USER_ARGS[@]}")` are each built in one assignment and both name the Python the check will use (P16). No Python found, or `VIRTUAL_ENV` without one → return 1 with the reason and **both arrays left empty** (`--allow-unchecked` then answers "there is no install command"); pip is the one manager whose word 0 is a path (rule 4). What needs a process — `-m pip --version`, the `-c` prefix question, `pip config list`, the dry run — is in `hg_resolve_pip`, each through `run_bounded`. (2) `_hgr_pip_read_args` sets `UNCHECKED_REASON`: it is called directly, never in `$(…)` (rule 1); a refusal from it leaves the two arrays as built in (1). (3) Return 3 with `NOTHING_TEXT` is this resolver's alone (rule 6): only for exit 0 **and** a readable report **and** an `install` list that is present and empty; an unreadable or missing report is return 1. (4) `--report $TMP/pip/report.json` is in the check argv only (rule 8). (5) The `PIP_*` variables are read, never changed, and nothing is exported for pip. (6) Hand-over as for gem: all seven `TREE_*` set, `TREE_BASE=("")`, `TREE_BASE_SUM=("")`. Own mutation rows: a bare word that is an existing folder passes the reader; a nested `-r` is not followed; `-rreqs.txt` passed unread; a `-c` file not read; the configuration check skipped or run after the dry run; the `is_direct` check removed; the Python taken from `PATH` instead of `VIRTUAL_ENV` / `HG_USER_PATH`; `--only-binary=:all:` missing in the install argv; an unreadable report returns 3; an empty `install` list returns 0.

The argument reader is **one function**, `_hgr_pip_read_args`, called from `hg_plan_pip`
right after the Python is chosen and pure (it reads files, starts nothing): it walks
`USER_ARGS` with the table of D§5.2, follows `-r` / `-c` files, and returns 0 or 1 with
`UNCHECKED_REASON`. A refusal from it leaves `INSTALL_ARGV_UNCHECKED` set to the plain
install so that `--allow-unchecked` has something to run. The configuration check (`pip config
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
Fable seat: `_hgr_pip_read_args`, the configuration check and their tests only. Question:
is there an argument, a requirement-file line or a pip setting with which a local
folder, an archive, a URL or an editable install reaches the dry run?

### T13 — uv (opus). D§5.3, D§4.1 (the uv content stop); probes V3, U1, U2, U3.
**Brief.** Owns: `bin/add-resolve-uv.sh`, `tests/add-uv.test.sh`, new fixtures `uv-*`. Stubs: `uv` as `stub_script` (branches on `pip compile` — records its standard input, writes the file after `-o` —, `add` — writes `uv.lock` and `pyproject.toml` into its cwd —, `tool install`), `stub_osv`. Review: opus, no critical-core seat. Starts now, both forms.
**After the T2 review (2026-12-02) — in addition; where it disagrees, this holds:** obey §2.2 rules 1–9 and add the shared T2-review cases of this wave. (1) **Tool form, standard input:** `run_bounded` gives its command an empty standard input, so the D§5.3 line is started as `run_bounded "$HG_TIMEOUT" "$out" "$err" sh -c 'f="$1"; shift; exec "$@" < "$f"' sh "$TMP/uv/in.txt" uv pip compile - -o "$TMP/uv/requirements.txt" --quiet --no-build` (§2.2 rule 2) — the command uv sees is the probed one, byte for byte; the test that reads the stub's recorded standard input stays. The scanner gets a copy named so that it is recognised (`$TMP/uv/scan/requirements.txt`) or the compiled file itself; the tool form sets **no** `PROJ_*`. (2) **Project form:** `hg_project_prepare uv` → `run_bounded … _hgr_uv_in "$PROJ_COPY_CWD" env UV_PROJECT_ENVIRONMENT="$TMP/uv/env" uv add … --no-sync --no-build` → `hg_project_settle uv`; `PROJ_MODE` stays as the helper set it — `safe-add` refuses a project-form result without it (fix wave), and a hand-built `PROJ_SETTLED=1` fails the verify (rule 7). When prepare answers `none` the resolver returns 1 with the "needs a project" reason before uv runs; it never calls `hg_project_empty`. (3) `UV_PROJECT_ENVIRONMENT` and any cache variable are in the `env` of that one call only (rule 2; the install-environment case proves it). (4) `INSTALL_ARGV`, word 0 `uv`, one assignment each — tool form `(uv tool install "${USER_ARGS[@]}" --no-build)`, unchecked `(uv tool install "${USER_ARGS[@]}")`; project form `(uv "${USER_ARGS[@]}" --no-build)` (the first user word is `add`), unchecked `(uv "${USER_ARGS[@]}")`. (5) The interim state "project form answers `internal: no resolver for uv add`" is not built: both forms go in one commit. Own mutation rows: `--no-build` removed from the compile argv, from the project argv, from the install argv (three rows); the `sh -c … < "$f"` start replaced by a `< file` on the `run_bounded` call; a path or URL spec accepted; a line that is not `name==version` accepted; two packages accepted in the tool form; the project form outside a project calling `hg_project_empty`; `UV_PROJECT_ENVIRONMENT` exported.
**After probe P8 — in addition; where it disagrees, this holds:** U3 is run (P6): the project form no longer waits for a probe; it starts when "T11 — delta after P8" is committed. Honour "Contract changes after P8" (§2.5). (1) `--no-build` is in **every** resolution argv of the project form — one builder test asserts it over all flag combinations (R5 d: it is now the only thing that makes uv refuse a member or path source without a `[project]` table; the helper's own stop is gone). (2) uv refusing such a project (`No project table found`, `Building source distributions for … is disabled`, `is missing a pyproject.toml`) → the ordinary "could not resolve" reason with uv's first error line; stub tests for the three sentences. (3) `PROJ_COPY` may have a `uv.toml` above it (R5 c): the stub records its cwd; assert it equals `PROJ_COPY_CWD`, and `UV_PROJECT_ENVIRONMENT` and the cache stay directly under `$TMP/uv/`. (4) The no-change case is real for uv (`uv add idna` when it is already a dependency — R7): the stub test of the contract, plus one **live** check in T9's list: `uv add` of an existing dependency in a copy ends in the note line, not in exit 3 (it proves the layout comparison of the delta's item 9 on a real uv).
**After the T11 review:** honour the contract table at the end of §2.5 (settle call, lockfile and baseline only from its variables, where line from `PROJ_ROOT`, stubs must change the lockfile) and the three extra shared cases of this wave.
Both forms are built (D7), as separate branches of the two functions, and both start
with wave 3 (U3 is run — the P8 line above; the T11 deltas are committed).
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
**Brief.** Owns: `bin/add-resolve-cargo.sh`, `tests/add-cargo.test.sh`, new fixtures `cargo-*`. Stubs: `cargo` (`generate-lockfile` writes the fixture next to the manifest named after `--manifest-path`; `install` records), `curl` and `tar` as `stub_script` (`tar -tzf` prints a listing, `tar -xzOf` prints the member), `stub_osv`. Review: opus + **fable, core C** — the published-lockfile state decision only. Starts now.
**After the T2 review (2026-12-02) — in addition; where it disagrees, this holds:** obey §2.2 rules 1–9 and add the shared T2-review cases of this wave. (1) No project copy, no `PROJ_*`, no `cd`: cargo gets `--manifest-path "$TMP/cargo/<i>/Cargo.toml"`. (2) `cargo generate-lockfile`, `curl` and **both** `tar` calls go through `run_bounded` (rule 7); the member is taken from `run_bounded`'s stdout file. The three states are decided from explicitly tested statuses and file sizes, in the order of the D§5.5 table — the row "anything else" is the `else`, never a fall-through after an unchecked command (rule 1; this is the Fable seat's question). (3) Each lockfile is handed over under the name `Cargo.lock` in a folder of its own: the fresh one where cargo wrote it (`$TMP/cargo/<i>/Cargo.lock`), the published one at `$TMP/cargo/<i>/published/Cargo.lock`; `TREE_BASE` / `TREE_BASE_SUM` hold one empty string per lockfile; `TREE_SKIP=(hiveguard-resolve)`; `TREE_FOLD=cargo`; `TREE_NAMES` the crates. (4) **The count line.** `TREE_COUNT_FMT` is the whole line and only `{N}` is replaced, by the gate's one number (distinct packages over all lockfiles) — the gate has no per-lockfile numbers to give. The resolver therefore writes the D§5.5 line with **its own** two numbers and no `{N}`: `TREE_COUNT_FMT="tree checked: <F> packages freshly resolved + <P> from published lockfiles (cargo)"`, F and P being the sums of `TREE_MIN` over the fresh and over the published lockfiles (P is `0` when no crate has a published lockfile). They are the lockfiles' own counts, which the gate has confirmed as floors. This reading is reported to the orchestrator with the task (open point, D§5.5): if the maintainer wants the gate's number in the line, the change is one string. (5) `INSTALL_ARGV=(cargo install "${USER_ARGS[@]}")`. Own mutation rows: a failed `curl` read as "no published lockfile"; an empty `tar` listing read as "no such member"; an empty extraction accepted; the time limit (124) on `curl` read as "no member"; the character-set check of the crate name removed; the `=X` rule for a bare version dropped; the published version taken from the user's text; `TREE_SKIP` left empty; the published lockfile written beside the fresh one under another name.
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
**Brief.** Owns: `bin/add-resolve-go.sh`, `tests/add-go.test.sh`, new fixtures `go-*`. Stubs: `go` as `stub_script` (branches on `env`, `version`, `mod edit -json`, `mod init`, `get`, `list`, `install`; writes `go.mod` into its cwd where the real tool would), `stub_osv`. Review: opus + **fable, core C** — the mode B transfer only. Starts now: G1 is recorded (P6; D§9.2 — `go mod edit -json` gives the module path and writes nothing; an empty module path with exit 0 counts as unreadable).
**After the T2 review (2026-12-02) — in addition; where it disagrees, this holds:** obey §2.2 rules 1–9 and add the shared T2-review cases of this wave. (1) **The four variables are never set in hiveguard's shell.** Each later call carries them: `run_bounded … env GOMODCACHE="$TMP/go/modcache" GOFLAGS=-modcacherw GOTOOLCHAIN=local GOWORK=off go …`; the first call, `go env GOMOD GOWORK`, is the same without them — that is what "in the user's own environment" means below. A leaked `GOFLAGS` or `GOMODCACHE` would reach the real `go install` after the temp folder is gone (rule 8). (2) Calls that belong in the user's folder (`go env`, `go mod edit -json`) need no `cd` — hiveguard's shell is still there; calls in a temp folder go through `_hgr_go_in "$TMP/go/<i>" env … go …`. All through `run_bounded`; mode selection therefore happens in `hg_resolve_go`, not in the plan function (which stays pure: target forms, flags, "mixed targets" → 2). (3) `INSTALL_ARGV=(go install "${USER_ARGS[@]}")` from the plan; in mode C `hg_resolve_go` replaces it by one complete assignment with `@latest` on each target. (4) **`TREE_GO_VERSION`:** the resolver reads `go version` (through `run_bounded`, with the four variables) and sets `TREE_GO_VERSION` to its third word (`go1.27.3`) on every path that returns 0; `safe-add` never asks Go itself. Where the version is needed for the synthetic `go.mod` (mode B, D§5.6 step 6) an unreadable answer is return 1; it is never invented. (5) `TREE_SKIP=(stdlib)`, `TREE_FOLD=exact`, every lock a file named `go.mod` in a folder of its own, `TREE_BASE` / `TREE_BASE_SUM` one empty string per lock. (6) No `PROJ_*`: mode B copies its two files itself to `$TMP/go/proj/` as D§5.6 says (the shared project copy is not used for Go) and compares their checksums afterwards. Own mutation rows: `-mod=readonly` dropped; a `main=true` line ignored; a `replace=` with an empty version accepted; a replaced module written under its original path; the own-module test moved after `go list`; a `GOWORK` path ignored; `GOTOOLCHAIN=local` dropped; the lock written under a name other than `go.mod`; `@latest` missing from the mode C install argv; `TREE_GO_VERSION` set to a constant.
Extra tests: mode selection (versioned / unversioned in a project / unversioned outside)
from a stub `go env GOMOD GOWORK` **called in the user's own environment — a call
without the four variables** — `GOWORK` answered as an empty line or as `off` → no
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
**Brief.** Owns: `bin/add-resolve-composer.sh`, `tests/add-composer.test.sh`, new fixtures `composer-*`, and — only if the Mac half of C2 is run — one note `docs/audit/2026-12-02-add-tree-probes-T8-svn-macos.md`. Stubs: `composer` as `stub_script` (the `require --no-install` call writes `composer.json` and `composer.lock` into its cwd; the install call records), `svn` as `stub_tool`, `stub_osv`. Review: opus, no critical-core seat. Starts now.
**After the T2 review (2026-12-02) — in addition; where it disagrees, this holds:** obey §2.2 rules 1–9 and add the shared T2-review cases of this wave. (1) **`svn` is hidden in the one call, not in the shell:** `run_bounded … _hgr_composer_in "$PROJ_COPY_CWD" env -u COMPOSER -u COMPOSER_NO_SECURITY_BLOCKING COMPOSER_HOME="$TMP/composer/home" COMPOSER_CACHE_DIR="$TMP/composer/cache" PATH="$TMP/composer/nosvn:$PATH" composer require --no-install …` — the `PATH=` word is present only in the hidden state; `PATH` is never assigned (rule 2). `env` finds `composer` on the new `PATH`, where it is the same file. (2) Always through the project helper: `hg_project_prepare composer`, on `none` `hg_project_empty composer`, then the call, then `hg_project_settle composer`; `safe-add` refuses a Composer result without `PROJ_MODE`. (3) `INSTALL_ARGV=(composer require "${USER_ARGS[@]}")`, word 0 bare, in the plan, one assignment; the install inherits the user's environment — the shared install-environment case asserts in particular that its `PATH` has no `nosvn` folder and that `COMPOSER_HOME` is not set by hiveguard. (4) The reading of the global `config.json` files is `jq` on local files, called directly with its status checked: "cannot be read" is a refusal, not an empty answer (rule 1). Own mutation rows: the hiding applied by assigning `PATH`; the "complete folder" test inverted; one of the four names of a complete `~/.subversion` not tested; the "folder appeared" check removed; the trailing usage line taken as the reason; Composer's own advisory refusal reported as findings; a `repositories` key in a global `config.json` ignored; the `COMPOSER=` stop removed; `-u COMPOSER_NO_SECURITY_BLOCKING` dropped.
**After the second review and probe P9 — this holds over both lines below:** C2 is run (P9; D§9.2, D§5.7). **There is no step 0 and no fail-closed stop any more** — disregard both in the P8 line. Build the rule of D§5.7 directly: `svn` found on `PATH` and `$HOME/.subversion` missing **or incomplete** (complete = `README.txt`, `config`, `servers` are regular files and `auth` is a folder) → prepend `$TMP/composer/nosvn/` with an `svn` that exits 127, for the resolution call only; complete → the user's `PATH`. After a run with `svn` hidden: the folder appeared → `internal: the check created <path>`; it existed and the list of names directly in it changed → `internal: the check wrote into <path>`. A Composer failure in the hidden state carries the hint `the check hid svn from Composer so that it would not write into ~/.subversion; run svn once yourself, then repeat`. Tests (replace the P7 and P8 `svn` tests): folder absent + `svn` stub → hiding folder first in the composer stub's `PATH`, the real stub never started; folder with only `config` and `servers` → hidden as well; complete folder → not hidden; no `svn` on `PATH` → nothing prepended; composer stub creates the folder → internal reason; composer stub adds `README.txt` to an incomplete folder → internal reason; composer stub fails while hidden → "could not resolve" with the hint; the install step's `PATH` never contains the hiding folder. Mac half of C2 (Subversion from Homebrew): if `svn` is installed on the acceptance machine, run the two C2 observations through the guard and record them; otherwise write "not run" — it blocks nothing.
**After probe P8 — in addition; where it disagrees with the P7 line below, this holds:** starts when "T11 — delta after P8" is committed. **Step 0, before any code: run probe C2 in Docker** (the C2 row of wave 0c, §3; image `composer:2.8.12`) and record it in `docs/audit/` (exact commands, exit codes, lockfile checksums, listing of `~/.subversion`); the macOS half only through the guard, otherwise "not run". **Build order:** first the fail-closed rule of D§5.7 — `svn` on `PATH` and no `$HOME/.subversion` → unchecked before Composer starts, `svn is installed and has not been set up here; Composer would start it and it would create ~/.subversion`, hint `run svn once yourself, then repeat` — with its tests (stub `composer` not run). Only if C2 is recorded as holding (exit 0 and the same lockfile with `svn` hidden; an existing `~/.subversion` unchanged) is that stop replaced by the hiding of the P7 line; if not, the stop stays and the hiding tests of the P7 line are not written. Report which of the two was built. The "folder appeared → `internal: the check created <path>`" rule is built either way. Honour "Contract changes after P8" (§2.5): the no-change case is real for Composer (`composer require psr/log` when it is already required — R7); `config.lock: false` arrives as a stop from the helper (stub not run).
**After probe P7 (C1):** D§5.7 "Written" — before the resolution call: if `$HOME/.subversion` does not exist and `svn` is found on `PATH`, prepend `$TMP/composer/nosvn/` holding an `svn` script that exits 127 (resolution call only, never the install); after the call, the folder existing where it did not → unchecked, `internal: the check created <path>`. A Composer failure in the hidden state carries the D§5.7 hint. Tests: folder absent + `svn` stub on `PATH` → the composer stub sees the hiding folder first in `PATH` and the real `svn` stub is never run; folder present → `PATH` unchanged; composer stub creates `$HOME/.subversion` → exit 3 with the internal reason; the install argv and environment never contain the hiding folder. Probe C2 (P8) may turn the hiding into a stop; it does not block this task.
**After the T11 review:** honour the contract table at the end of §2.5 (settle call, lockfile and baseline only from its variables, where line from `PROJ_ROOT`, stubs must change the lockfile) and the three extra shared cases of this wave.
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
**Brief.** Owns: the `yarn|bun)` branches of `bin/add-resolve-node.sh` and new functions `_hgr_node_yarn_…` / `_hgr_node_bun_…` in it — **after T3's commit, never beside it**; `tests/add-node-yarn-bun.test.sh`; new fixtures `yarn1-*` / `yarn4-*` / `bun-*`. Not owned: T3's npm and pnpm branches, T3's shared `_hgr_node_…` helpers and `tests/add-node.test.sh` — read and called, not edited; a change T12 needs in them is reported. Stubs: `yarn` (answers `--version`; the add writes `yarn.lock` into its cwd), `bun` (writes `bun.lock`), `stub_osv`. Review: opus + **fable, core E** — `_hgr_node_yarn_generation`, the two command builders and their tests only. **Waits for T3.**
**After the T2 review (2026-12-02) — in addition; where it disagrees, this holds:** obey §2.2 rules 1–9 and add the shared T2-review cases of this wave. (1) **`_hgr_node_yarn_generation` does not print its answer** (the text below said "prints"): a function called in `$(…)` runs in a subshell and its `UNCHECKED_REASON` is lost. It is called directly, returns 0 with `_HGR_NODE_YARN_GEN` set to `1` or `berry`, or returns 1 with `UNCHECKED_REASON`; it empties `_HGR_NODE_YARN_GEN` first, and the builders refuse any other value. (2) The version call and the add are each `run_bounded … _hgr_node_in "$PROJ_COPY_CWD" env <the settings of that generation> yarn …` — the six `YARN_*` settings exist only in the `env` of those calls (rule 2; the cross-over tests read them from the stub's recorded environment, the install-environment case proves none reaches `yarn add`). (3) `INSTALL_ARGV=(yarn add "${USER_ARGS[@]}")` / `(bun add "${USER_ARGS[@]}")`, word 0 bare (rule 4): yarn and bun are guard functions too. (4) T3's interim plan branch for yarn and bun (`internal: no resolver for <manager>`) and its two tests are replaced by this task — the one edit in T3's test file that is expected; it is named in the report. Own mutation rows: a first number `2` mapped to `berry`; `3` mapped to "not covered"; an empty or non-numeric version mapped to `1`; the Yarn 1 line built for a `berry` answer and the reverse; `YARN_ENABLE_SCRIPTS=false` dropped; `--mode=update-lockfile` dropped; a second call after a usage error; `--ignore-scripts` dropped from the Yarn 1 and from the bun line; a `bun.lockb` accepted; the `PROJ_MIGRATED_FROM` note dropped; the generation function called inside `$(…)`.
**After the second review and probe P9 — in addition; where it disagrees, this holds:** starts when "T11 — delta after P9" is committed. Honour "Contract changes after the second review and P9" (§2.5). bun: (1) `PROJ_MIGRATED_FROM` non-empty → the note line of D§5.1 in `TREE_NOTES` (one name / "one of <a>, <b>"); (2) `PROJ_BASE` is handed to the gate as it comes — it may be `before/package-lock.json`, `before/yarn.lock` or `before/pnpm-lock.yaml` beside a new `bun.lock`; empty → the "no lockfile" line; the where line and the minimum count come from `bun.lock` as always; (3) the bun call gets no `.env` of any kind and no variable read from one — stop 14 is the helper's and arrives as a reason with a hint. Stub tests: a fixture with `package-lock.json` and no `bun.lock`, the stub writes `bun.lock` → note line printed, the gate receives the `before/package-lock.json` baseline, and a package present at the same version on both sides is reported as already in the project; a fixture with a `.env` that sets `BUN_CONFIG_REGISTRY` → unchecked with the hint, **stub not called**. Yarn: nothing new (stops 13 and 14 do not apply; a manifest above already stops).
**After probe P8 — in addition; where it disagrees, this holds:** starts when T3 and "T11 — delta after P8" are committed. Honour "Contract changes after P8" (§2.5). (1) The copy may lie at `$TMP/yarn/up/…/proj` with `.yarnrc`, `.yarnrc.yml`, `.npmrc` above it (R3 b): the version call and the add both run in `PROJ_COPY_CWD`; the Yarn 1 `--modules-folder` and `--cache-folder` and every folder of the six settings stay directly under `$TMP/yarn/`; one test with a helper fixture that has a `.yarnrc.yml` above the top asserts the stub's cwd and that no resolver temp folder lies under `$TMP/yarn/up`. (2) The no-change case is real for Yarn 1, Yarn 4 and bun (same range; Yarn 1 `-D` — R7): the stub tests of the contract for each of the three lines. (3) Yarn 4 answering exit 1 with `doesn't seem to be part of the project declared in` (a nested project without its own `yarn.lock`, R3 a-2) or `already listed as a regular dependency` (`-D`, R7) → "could not resolve" carrying that sentence; no retry. (4) bun: `save = false` in a project `bunfig.toml` arrives as a stop from the helper (stub not run); the same setting where the copy cannot see it shows as the helper's "changed package.json and wrote no lockfile" reason — one stub test (stub adds to the manifest only). (5) The `plugins:` stop is the helper's and unchanged.
**After probe P7 (N7) — replaces "2 and 3 unchecked" wherever it appears below:** `_hgr_node_yarn_generation`: first number `1` → Yarn 1 line; `3` or more → the newer line; `2` → unchecked with the D§5.1 reason `Yarn <version> is not covered: 'yarn add' of Yarn 2 cannot resolve without installing`. Tests: `3.8.7` → the newer line with all six settings; `2.4.3` → unchecked, **stub not called again after the version call**; `3.8.7` whose stub answers the add with a usage error → "could not resolve", **no second call** (no retry without `--mode`). One builder test asserts that every argv the newer-line builder can produce contains `add` and `--mode=update-lockfile` and that no code path calls `yarn install` (D§5.1 "the link step must never be reached" — on Yarn 2 and 3 the scripts setting does not stop the project's own scripts in a full install). The alias count rule is confirmed; use fixture `yarn4-alias.yarn.lock` (count 2). The Fable seat on core E reads this change.
**After the T11 review:** honour the contract table at the end of §2.5 (settle call, lockfile and baseline only from its variables, where line from `PROJ_ROOT`, stubs must change the lockfile) and the three extra shared cases of this wave.
Starts when T3 is committed; adds the yarn and bun branches to `bin/add-resolve-node.sh`
and changes nothing in the npm and pnpm branches (the T3 test file must stay green
untouched).
The generation choice is **one function**, `_hgr_node_yarn_generation`: it runs `yarn
--version` once, in the copy, with the same environment the add will get (so the
project's own Yarn release and `packageManager` pin answer, not the global one), and
sets `_HGR_NODE_YARN_GEN` to `1` or `berry` and returns 0, or returns 1 with
`UNCHECKED_REASON` (it prints nothing — see point (1) above). The two command lines are built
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
Fable seat: `_hgr_node_yarn_generation`, the two command builders and their tests only.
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

**After the second review and probe P9 — where the text below says otherwise, this holds:** README, in the words of D§10 (first three new items): (1) "could not be checked", each with its way out — an npm or pnpm project with installed packages and no lockfile ("write the lockfile first: `npm install --package-lock-only --ignore-scripts`"); a pnpm project that uses `configDependencies`; a pnpm project whose pnpm version is named only by a `package.json` above it ("put the `packageManager` entry into the project's own `package.json`"); a bun project whose `.env` sets a `BUN_CONFIG_…` / `NPM_CONFIG_…` variable or one its `bunfig.toml` / `.npmrc` uses ("set it in your shell"); a bun project without `bun.lock` that is a pnpm workspace. (2) "a bun project that still has the lockfile of npm, pnpm or Yarn is checked from that lockfile, as bun installs from it". (3) "the check never copies or reads the values of `.env` files". (4) Composer: "the check does not let Composer start `svn` when Subversion has not been set up completely" — no "could not be checked" for an unused Subversion any more. (5) one sentence: the temp folder, which can hold copies of settings files with tokens, is removed on every way out except a forced kill. Stop 13 for pnpm is marked "until probe S6" in the plan only, not in the README.

**After probe P8 — where the text below says otherwise, this holds:** (1) nested projects: "a project inside a larger repository is checked as its own project" for npm, pnpm, Yarn 1, bun and uv; for Yarn 4 add "if it has its own `yarn.lock` — otherwise Yarn itself refuses the command". (2) settings files above the project: "npm, pnpm and bun do not read them, and neither does the check; Yarn and uv do, and the check copies them next to its copy of the project" — no "could not be checked" for this any more. (3) an add of something the project already has: "if the add would change nothing, hiveguard checks the package in the lockfile you already have and says so; inside a workspace member it cannot and tells you to use `hiveguard scan`" — replaces "an add that changes nothing is not checked". (4) Limitations, new or reworded from D§10: a project that tells bun or Composer to write no lockfile; a manifest that changed while no lockfile did; a stray `package.json` above the project no longer matters for npm, pnpm, bun, still stops yarn and uv; pnpm hook files and Yarn plugins stay "could not be checked" (say why in one sentence: the install runs them, the check must not); symbolic links to workspace members; uv projects with `dynamic` metadata. (5) Remove: the uv "no `[project]` table" limit. (6) Composer and `svn`: write the sentence only after T8 has reported which rule it built.

**After probe P7:** gem — "checks every gem the install would use, including installed ones at the installed version; a finding on one of them stops the add"; Yarn — 1 and 3+ covered, 2 not; pnpm — nothing is left outside the temp folder (say "on a Mac" only after T3's listing; until then the workspace case is listed under "could not be checked"); Composer — the `~/.subversion` sentence is replaced by "the check does not let Composer start svn for the first time". Where the text below says otherwise, this paragraph holds.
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
| D — project detection and copy | `bin/add-project.sh`, whole file: the stops 1–11, the copy, the record and **`hg_project_settle`** (D§4.1 as amended after the first review) | fable after T11 (done: defects → fix brief), **fable again after the fix** |
| E — what the check itself starts | `add-resolve-pip.sh`: `_hgr_pip_read_args` and the configuration check; `add-resolve-node.sh`: `_hgr_node_yarn_generation` and the two Yarn command builders | fable after T5; fable after T12 — one function group each |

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
| U3 — run (P6): no backend for a static project | done in D§5.3; T13 project form no longer waits |
| G1: `go mod edit -json` writes, fails under a workspace or lacks the path | T7 reads the first `module` directive of `go.mod` with a text match; no amendment |
| N6 — run: clean on Linux with two added variables | done in D§5.1 and T3. Remaining trigger: **T3's macOS listing not empty and not fixable** → pnpm inside a workspace stays "could not be checked" on a Mac; back to the maintainer (D9's condition) |
| N7 — run: 3.8.7 clean, 2.4.3 has no `--mode` | done in D§5.1 and T12: Yarn 3 opened, Yarn 2 its own stop |
| C2 — run (P9): holds; an incomplete `~/.subversion` is completed by `svn` | done in D§5.7 and the T8 head: hiding for a missing or incomplete folder, no fail-closed stop. Remaining, optional: the Mac half (T8 head) — a surprise there is caught by "the folder appeared / changed" and goes back to a Fable amendment of D§5.7 |
| P9 — run: S1–S5 | done: D§4.1 stops 1, 6, 13, 14 and "bun in a project without `bun.lock`"; "T11 — delta after P9" (§4); the "After the second review and probe P9" heads of T3, T12, T8, T10 |
| probe S6 (D§9.4, optional): pnpm does **not** start from installed packages when the lockfile is missing | stop 13 becomes npm-only: one table entry in the helper, tests 76 and 78 lose their pnpm rows; no amendment |
| probe S6: Yarn or bun **do** read installed packages without a lockfile, or bun's conversion reads them | stop 13 extends to that manager **before T12 is accepted** (for bun together with "bun in a project without `bun.lock`": Fable amendment of D§4.1 first — the conversion case would have to stop when `node_modules` is there) |
| probe S7 (D§9.4, optional): which `.env` files bun loads and who wins against the shell is recorded | Fable amendment: stop 14 may become "pass the matching names on to the bun call"; until then the stop |
| maintainers report stop 14 on projects where the variable changes nothing for resolution (a `NPM_CONFIG_…` name bun does not act on) | the prefix rule of stop 14 (a) is narrowed to a list of names, from a probe; one change in the helper |
| the maintainer wants findings on already installed gems dimmed (D§11) | T4 gains a reading of the installed set (`gem list`), core C grows by it, a probe for its output format first |
| P8 — run: R1–R7 | done: D§4.1 amended, "T11 — delta after P8" (§4), the "After probe P8" heads of T3, T12, T13, T8, T10. Nothing of it is open |
| T9's live check for uv (T13 head) shows that an unchanged `uv add` leaves a manifest the layout comparison calls "changed" | the run is "could not be checked" with the "changed pyproject.toml and wrote no lockfile" reason — safe, but wrong for a common re-run: Fable amendment of the comparison in D§4.1, one change in `hg_project_settle` |
| probe R8 (D§9.4, optional) is run: an unchanged add from a workspace member is observed | Fable amendment: the second settle row may accept the root's lockfile for a member; until then that case stays "could not be checked" |
| a resolver needs to know where the copy is and builds the path itself | contract breach (§2.5, P8 table); caught by the test "no resolver temp folder under `$TMP/<manager>/up`" and by the Fable final review |
| N1–N4, U1: a manager needs a file that D§4.1 does not list | P3 adds it to the table by name **before T11 starts**; T11's test 7 follows the table |
| a count rule of D§5.1 / D§5.3 gives more than the scanner lists for a real lockfile | the rule is wrong for that format (counts are floors): the minimum for that lockfile becomes the number of named packages; one line in D§5, no amendment |

## 11. Deviations from this plan

Added 2026-12-02 after the build of the flow, the gate, the project copy and the
resolvers for gem, go, npm and pnpm, uv, cargo, Composer and pip. The tasks above
are left as written. What was built differently is described in the design,
**section 15 "Amendments from the build (2026-12-02)"** (D§15); the decisions still
open are D§16. Yarn and bun (T12) are not compared yet. Statements of this plan that
no longer hold, one line each:

- §2.2, PATH order ("tool path, then fixed folders, then the caller's PATH; the install inherits that PATH") — the user's absolute entries come before the fixed folders, which are a fallback; the install uses the user's own PATH (D§15.1 F6).
- §2.2, "resolvers may replace INSTALL_ARGV … go mode C adds `@latest`", and T7 (3) — the go install names the exact resolved version (D§15.10 O1).
- §2.2 rule 8, "every install line is the manager, its verb, the user's arguments and at most a fixed switch" — go, cargo, pip, npm and pnpm install lines name checked versions (D§15.4 N1, 15.6 Y1, 15.9 C1, 15.10 O1).
- §2.2 rule 5 and T4 (3), "gem passes its arguments on unread; the only refusals are the two of D§5.4" — every option is read against a table; settings files and the folder are checked (D§15.8).
- T2 item 5, the outcome truth table — an unknown outcome is "could not be checked" and never installs (D§15.1 F4).
- T2 item 3, the traps — extended by the tamper checks, the environment restore and cleanup before the install (D§15.1 F1–F3).
- T1, retry on `i/o timeout` — not retried as built; a defect on the fix list (D§15.2 G4).
- T1, the scanner command line — it carries the gate's own empty configuration file (D§15.2 G1).
- T11, stop 14 "the name anywhere on the line counts" — only a definition counts; unreadable lines and files stop (D§15.3 P1).
- T3 (2), `INSTALL_ARGV=(npm install "${USER_ARGS[@]}")` as final — the resolve step rewrites packages typed without a version (D§15.4 N1, N2).
- T3, the P8 hook stop list (three files, four variable names) — five files, the settings-file variables, the install-folder keys, strict reading (D§15.4 N3, N4).
- T3, the pnpm workspace note path — built but switched off; a workspace install in the copy is a stop (D§15.4 N5).
- T5, install line "the same Python, the user's arguments plus `--only-binary=:all:`" — plus `-P` / `-X utf8` and one `name==version` per checked package (D§15.6 Y1, Y2).
- T5, configuration tests ("an index-url setting passes", the stop list of eight keys) — an allowlist; an index must be an http(s) address (D§15.6 Y4, Y5).
- T5, "no Python found → both arrays left empty" — also empty until the Python version is known (D§15.6 Y2).
- T13 (3) and wave 0c P8 item 3, "`UV_PROJECT_ENVIRONMENT` and the cache stay directly under `$TMP/uv/`" — only the environment folder is there; no cache variable is set and uv's own cache is used, as D§5.3 and D§6 say.
- T13, the tool-form command — runs in an empty folder with three variables removed and Python downloads off, after the settings stops (D§15.7 U2, U3).
- T6 (5), `INSTALL_ARGV=(cargo install "${USER_ARGS[@]}")` — crates are named at the checked version; `--locked` is added when every published lockfile was checked (D§15.9 C1).
- T6, the version requirement character set (blanks allowed) and `--example` as an understood flag — no blanks; `--example` / `--examples` are refused (D§15.9 C4).
- T6, the published-lockfile table — four more conditions, among them the archive checksum (D§15.9 C3).
- T7 (1), first call `go env GOMOD GOWORK` — one call `go env GOMOD GOWORK GOFLAGS` with `GOTOOLCHAIN=local`; the GOFLAGS, vendor and toolchain stops are new (D§15.10 O2–O4).
- T8 (1), `env -u COMPOSER_NO_SECURITY_BLOCKING` and the test "removed for the check" — the variable is inherited unchanged by check and install, as D§5.7 says (D§15.11 M4).
- T8, the stop list — plugin, repository-type, development-version and download-host stops are new (D§15.11 M1–M3).
