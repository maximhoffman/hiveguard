# Report: dependency origin and the local-source note — implementation plan

Status: ready for execution once the maintainer has answered open question 1 of the design
(the plan is written for the recommended answer; §1.4 says what changes otherwise)
Date: 2026-11-29
Design: `docs/superpowers/specs/2026-11-29-report-dependency-origin-design.md`
Reference implementation (normative for the critical core):
`docs/superpowers/plans/2026-11-29-report-dependency-origin-reference.py`
Previous plans: `2026-10-22-report-pause-state-plan.md` (same file, same conventions)

## Conventions

- `HG=/Users/mh/Projects/Develop/hiveguard/.claude/worktrees/report-dependency-origin`,
  branch `worktree-report-dependency-origin`, base `2ffa7b3` (1.9.1).
- Built-in Read/Edit/Write with absolute paths under `$HG` only. The shared Serena symbolic
  tools are bound to the main checkout — not in this worktree.
- **Parallel tasks never write the same file.** Each task's **Owns** list is exhaustive; an
  agent that needs a change elsewhere reports it instead of making it.
- **Agents never run git.** The orchestrator commits (§4).
- bash 3.2 (no associative arrays, guarded empty arrays, no `timeout`). Python: standard
  library only, no new dependencies, must import on 3.9 (no `match`, no `X | Y` types).
- Tests: isolated `HOME=$(mktemp -d)`, every `HIVEGUARD_*` override, the stub
  `osv-scanner` on `HIVEGUARD_TOOL_PATH` — the scaffold of
  `tests/report-advisories.test.sh`. **Never** `schedule on/off`, never the real launchd
  label, never the network.
- **Byte identity:** a report in which no package has an origin must be byte-identical to
  the one 1.9.1 produces from the same input. New CSS is emitted only when a label is shown.
- Commit trailer: `Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>`.

## Facts the design relies on

Verified by running (design session, 2026-11-29):

- osv-scanner 2.7.0 JSON carries no dependency chain and, for uv, no source type; the
  editable `srp` of `uv-simple.lock.toml` is reported like a registry package.
- The reference file, on python 3.15: `uv-simple` → `srp` self/editable, `boto3` and
  `pyyaml` direct, `botocore` via `boto3`, `urllib3` via `boto3 → botocore`.
  `uv-workspace` → roots `libb`, `srp`; `jinja2` direct of `srp` with source `directory`
  `vendor/jinja2`; `idna` direct of `libb`; `jmespath` via `srp → boto3`.
  `npm-workspace` → roots `origin-fixture-app`, `@fixture/tools`; `express` direct of the
  app; `qs 6.5.1`, `minimist 0.0.8` direct of `@fixture/tools`; `ms 0.7.0` direct (dev);
  `ms 2.0.0` via `app → express → debug` and `app → localdep → debug`; `localdep` source
  `directory`; `@fixture/tools` self, source `workspace`.
- 28 edge cases (cycles, forked versions, extras off/on, six routes → 3 + `more: 3`, a
  25-long chain, no root, git/url, virtual root, unknown source kind, malformed / empty /
  missing / wrong-typed files, npm lockfileVersion 1, nested / hoisted / scoped / aliased /
  orphaned npm entries): no exception, results as the design's rules say.
- `/usr/bin/python3` 3.9.6: the reference imports; uv → "no graph"; npm → full output.
- The render half on 14 sample origins, including HTML-hostile names and wrong-typed
  values: escaped output, no exception.

Read in the code, not run:

- Mutes and the diff baseline never read a record's extra keys (`findings`, `id_suppressed`).
- The report script finds a row's neighbours by `previousElementSibling.id` of the
  *package* row and reads the name from `td.pk`'s **first child text node**; the new note
  row sits after the package row and has an id, so neither is disturbed — provided the name
  stays the first child of `td.pk`.

Not verified: the scanner's own output for the workspace fixture (OSV API 403 at the time);
the maintainer's real npm lockfiles (strict mode blocks tools in those flagged projects —
left alone on purpose). Neither is needed by the tests, which stub the scanner.

## 1. Design (resolved)

1. Origin is computed at scan time in `report_python` (`bin/osv-daily`), per record, from
   the lockfile at the record's `src`; one parse per lockfile; never raises.
2. Stored as an optional `origin` key on the record in `render.packages`; **omitted** when
   `None`. `render.schema` stays 1. `--render` reads it back and never opens a lockfile.
3. Shown on the row in the current layout only, Active and Acknowledged alike.
4. Open question 1 (git / direct-URL note) is implemented as recommended. If the maintainer
   answers no: in `origin_parts` return no badge and no note when the source is in
   `OTHER_SOURCES`, drop test section F's git assertions and the "Not from the registry"
   README sentence. Nothing else changes.

### Critical core (named, per the review-seat rule)

**Part 1 of the reference file** — `_uv_graph`, `_npm_graph`, `graph_origin`,
`package_origin` and the constants — plus the six lines that attach its result to a
record. It decides "local" and names the parent. It is transferred **verbatim**; the
implementer does not improve it. Fable reviews T1's diff against the reference and the
final branch. Everything else (markup, CSS, docs, doctor) is ordinary.

## 2. Shared contracts

### 2.1 Record

    rec["origin"]   optional dict, see design §4.3; key absent when unknown

Existing key-list assertions (`report-advisories` H, `report-render` B) stay valid because
their fixtures use empty lockfiles → no origin → no key. Do not edit those tests.

### 2.2 Insertion points in `bin/osv-daily` (line numbers at `2ffa7b3`)

| What | Where |
|---|---|
| imports `fnmatch`, optional `tomllib` | the `import json, os, sys, html, …` line (353) of `report_python` |
| Part 1 functions | directly before `def merge_results` (377) |
| attach | the `records.append({…})` at 689: build the dict, then `o = package_origin(src, name, info.get("version", ""))`; `if o: rec["origin"] = o` |
| forward to rows | the loop at ~838 that builds `act_pkgs` / `ack_pkgs` entries: add `"origin": rec.get("origin")` to both dicts |
| Part 2 functions | directly before `def pkg_row` (1079) |
| row | `pkg_row` return (1129): see 2.3 |
| CSS | next to `paused_css` (1333) and appended at `{links_css}{paused_css}` (1459) → `{links_css}{paused_css}{origin_css}` |
| header comment | the comment block at lines 1–108: one paragraph, 2.5 |

The heredoc is an f-string-free python source inside bash: check how the existing code
escapes `$` and backslashes before pasting (the reference uses neither `$` nor backticks;
its one regex backslash sequence `\s` sits in a raw string — confirm the heredoc delimiter
is quoted, as it is for the existing `re` uses).

### 2.3 Markup (exact)

`origin_parts(p, fid)` → `(badge, line, note)`; called only when `adv_table is not None`,
otherwise all three are `""`.

    <tr id="{fid}"><td class="pk">{name}<span class="eco">{eco}</span>{badge}{line}</td> … </tr>{note}{advrow}

- `badge`: `<span class="srcbadge">local</span>` or `<span class="srcbadge ext">git</span>` / `url`.
- `line`: `<span class="org"[ title="…"]>…</span>`.
- `note`: `<tr class="orgnote" id="o-{fid}"><td colspan="6">…</td></tr>` — `fid` already
  carries the `-k` suffix of an acked twin, so ids stay unique.
- The package name stays the first child of `td.pk`.
- Texts: exactly those of the reference (`origin_line`, `origin_parts`).
- A module flag `origin_shown` is set when any of the three is non-empty; `origin_css` is
  `""` unless it is set (rows are rendered before the CSS is interpolated — confirm the
  order the way `paused_css` does it; if CSS is built first, decide the flag from the row
  dicts instead: any `norm_origin(p.get("origin"))`).

### 2.4 CSS (`origin_css`, both themes use existing variables)

    .org{display:block;font-family:var(--mono);font-size:10.5px;color:var(--faint);margin-top:2px;white-space:normal}
    .srcbadge{font-family:var(--mono);font-size:10px;font-weight:600;padding:1px 6px;border-radius:5px;margin-left:6px;background:var(--high-s);color:var(--high)}
    .srcbadge.ext{background:var(--surface-2);color:var(--muted)}
    tr.orgnote>td{background:var(--surface-2);font-size:12px;padding:6px 12px 8px 28px;color:var(--muted)}
    tr.orgnote code{font-family:var(--mono);font-size:11px}

Use only variables that exist in the file's `:root`; substitute the nearest existing one if
a name above is absent and say so in the task report. Braces are doubled if the CSS lives
inside an f-string, as `paused_css` shows.

### 2.5 Header comment paragraph

    # Origin: for uv.lock and package-lock.json (lockfileVersion 2/3) the scan reads the
    # lockfile's own dependency graph and saves, per vulnerable package, how it got in
    # (direct / via a chain / the project itself) and whether the lockfile installs it from
    # a local or non-registry source (render.packages[].origin, optional). The row shows it;
    # a local package gets a visible note — its advisories were matched by NAME against the
    # registry. Other lockfiles, unreadable files and python < 3.11 (uv) show nothing new.

### 2.6 Fixtures (already in the worktree, real tool output)

`tests/fixtures/origin/uv-simple.lock.toml`, `uv-workspace.lock.toml`,
`npm-workspace.lock.json`. Deliberately not named like lockfiles so that a scan of this
repository does not pick them up. Tests copy them to `$T/proj/<name>/uv.lock` /
`package-lock.json`.

## 3. Tasks

### Wave 1 (parallel: T1 ‖ T3 ‖ T4 ‖ T5 — disjoint files)

#### T1 — origin engine and storage — model: **opus** — critical core, Fable review

Owns: `bin/osv-daily` (scan side only: imports, Part 1, attach, forward).

Transfer Part 1 of the reference verbatim to the insertion points of 2.2. Do not touch
`pkg_row`, CSS or the header comment (T2).

Acceptance:

- `bash -n bin/osv-daily`; `bash tests/run.sh` — every existing file passes unchanged.
- The Part 1 function bodies in `bin/osv-daily` equal the reference's (the agent reports a
  `diff` of the extracted block against the reference: empty apart from indentation).
- With `uv-simple` copied to `$T/proj/atb/uv.lock` and a stub scan reporting `srp 0.1.0`
  and `urllib3 1.26.4`: `jq '.render.packages[] | {pkg, origin}'` on the state shows
  `{"source":"editable","where":".","how":"self"}` and
  `{"how":"transitive","chains":[["boto3","botocore"]]}`; a record of an empty lockfile has
  no `origin` key (`has("origin")` false).
- `findings` and `counts` of that state are identical to those of a run with the lockfile
  emptied (`jq -S '{findings, counts}'`, `cmp`).

#### T3 — tests — model: **opus** (written from the contract, before the code exists)

Owns: `tests/report-origin.test.sh` (new).

Scaffold copied from `tests/report-advisories.test.sh` (helpers `check`, `scan`, `render`,
`rows`, `h12`). Sections:

- **A uv simple** — state origins as in T1; report: `srp` row has `srcbadge">local`, the
  line `this project&#x27;s own package`, one `tr.orgnote` with id `o-f-<h12>` containing
  `most likely a false alarm` and `not from PyPI`; `urllib3` row has
  `via boto3 → botocore` and no note; `pyyaml` row `direct dependency`.
- **B uv workspace** — `jinja2 2.10`: `direct dependency of srp`, local note with
  `vendor/jinja2`; `urllib3 1.26.4`: `direct dependency of libb` (direct wins over the route through
  `boto3`); `jmespath`: `via srp → boto3`;
  `libb`: `workspace member of this project`.
- **C npm workspace** — `qs 6.5.1`: `direct dependency of @fixture/tools`; `ms 2.0.0`:
  `via origin-fixture-app → express → debug +1 more`; `ms 0.7.0` in a separate stub run:
  `direct dependency of origin-fixture-app`; no `orgnote` anywhere.
- **D no effect** — same stub JSON, lockfile present vs emptied: `findings`, `counts`,
  `osv-run.json` (minus timestamps), the number and order of `<tr id="f-` rows identical;
  with the lockfile emptied the report contains none of `class="org"`, `srcbadge`,
  `orgnote`, `.org{` and is byte-identical to a second such run (`cmp`).
- **E render parity and old state** — scan, then `--render`: report byte-identical
  (`cmp`); delete every `origin` key from the state with `jq`, `--render`: rc 0, no origin
  markup, rest of the rows unchanged; set one `origin` to `"x"`, one to
  `{"how":"transitive","chains":"x","source":"nope"}`: rc 0.
- **F mutes** — ack `srp` (`hiveguard ack` through the scaffold's `HIVEGUARD_ACKS`): the
  row moves to Acknowledged and still has the badge and the note (`o-f-<h12>`); the ack
  file contains no `origin`; an ack written before the scan still mutes after it; a
  hand-made lock with a `git` source shows `srcbadge ext">git` and `Not from the registry`
  and no `false alarm`.
- **G hostile and broken input** — a `uv.lock` whose package is named `a<b>&"c` (stub
  reports the same name): the name appears only escaped; malformed TOML, a directory named
  `uv.lock`, a lockfileVersion 1 `package-lock.json`: scan rc as without them, no origin.
- **H python without tomllib** — run section A's scan with `/usr/bin/python3` first on
  `HIVEGUARD_TOOL_PATH`/`PATH` only if `python3 -c 'import tomllib'` fails for it (skip
  with a printed note otherwise): scan succeeds, uv rows carry no origin.

Acceptance: `bash -n`; before T1/T2 land the file fails only on origin assertions (the
scaffold itself runs); after wave 2 `bash tests/run.sh report-origin` passes. Where a test
and the contract (§2) disagree, the contract wins.

#### T4 — doctor note — model: **sonnet**

Owns: `bin/doctor`.

In the prerequisites section: resolve `python3` the way the daily scan does and run
`python3 -c 'import tomllib'`. Success → `ok "python3 <version> (dependency origin for
uv.lock available)"`. Failure → `warn "python3 <version> is older than 3.11 — the report
cannot show where uv.lock packages come from"` + `remedy "brew install python@3.14"`.
No `--fix` action. Under `--quiet` a warn stays a warn (existing behaviour).

Acceptance: `bash -n bin/doctor`; with a stub `python3` first on `PATH` that exits 1 on
`-c 'import tomllib'` the warn line appears and the exit code is unchanged; with the real
one the ok line appears; `HIVEGUARD_TEST_LABEL` set in both runs.

#### T5 — README and CHANGELOG — model: **sonnet**

Owns: `README.md`, `CHANGELOG.md`.

- README, report section: a short subsection "Where a package comes from" — what the
  second line and the *local* badge mean, the note's meaning in one sentence ("the finding
  still counts and can be muted; if it is your own code it is most likely a false alarm"),
  the covered lockfiles, and that every other lockfile shows nothing new. A "Limitations"
  line: yarn, pnpm, Bundler, Poetry, Cargo, Go not covered yet; uv needs python ≥ 3.11.
- README, data-files table, `osv-last-scan.json` row: append "and, where known, each
  package's origin".
- CHANGELOG `## [Unreleased]` → `### Added`: one entry "The report says where a vulnerable
  package comes from" (direct / via chain, uv.lock and package-lock.json v2–3) and one
  "Local packages are marked" (the `srp` case in one sentence, finding still counts);
  `### Changed`: `hiveguard doctor` notes a python older than 3.11.

Acceptance: `grep -c 'Where a package comes from' README.md` = 1; `grep -c 'Local packages
are marked' CHANGELOG.md` = 1; no placeholder tokens of the formula template in either file.

### Wave 2 (after T1 is reviewed and accepted; serialized on `bin/osv-daily`)

#### T2 — row markup, CSS, header comment — model: **opus**

Owns: `bin/osv-daily` (render side: Part 2, `pkg_row`, `origin_css`, header comment).

Transfer Part 2 of the reference; wire it per 2.2–2.5.

Acceptance:

- `bash tests/run.sh` — all files pass, including every existing `cmp` byte-identity check
  and `report-origin` in full.
- `python3 <reference> demo` output for the sample origins equals what the report contains
  for the same origins (spot check: `srp`, `urllib3`, `ms`).
- Served over `python3 -m http.server` from the isolated `$HOME/.hiveguard`: the note row
  reads well at 1100 px in light and dark; expanding the advisory list of a noted row
  still works; acking from a noted row leaves no orphan note after reload.

### Wave 3 (orchestrator)

Full `bash tests/run.sh`; §4; then the final Fable whole-branch review (report ≤ 40 lines)
with the critical core of §1 as its stated focus.

Review seats: T1 — Fable (critical core). T2, T3 — Opus. T4, T5 — no per-task review,
covered by the final one. Fix re-reviews — Sonnet.

## 4. Verification and commits

Independent of the agents' reports:

    cd "$HG"
    bash -n bin/osv-daily bin/doctor tests/report-origin.test.sh
    bash tests/run.sh
    git diff main --stat          # only owned files + the docs and fixtures of the design

Manual probe, isolated HOME, stub scanner: section A's scan, open the report, compare the
`srp` row with the design's §4.4 wording; then `hiveguard daily --render` on a copy of the
maintainer's real `osv-last-scan.json` **copied into the isolated HOME** (never in place):
rc 0 and a report byte-identical to one rendered by 1.9.1 from the same copy.

| Commit | Contents | Gate |
|---|---|---|
| C1 `docs(report): dependency origin — design, plan, reference and fixtures` | the spec, this plan, the reference file, `tests/fixtures/origin/` | — |
| C2 `feat(report): show where a vulnerable package comes from; mark local packages` | T1, T2, T3 | all tests; Fable review of T1; the 1.9.1 byte-identity probe |
| C3 `feat(doctor): note a python too old for uv.lock origins` | T4 | T4 acceptance |
| C4 `docs: README and CHANGELOG for dependency origin` | T5 | T5 greps |

Out of scope (do not implement): every deferred format of the design's §5; dev-only
marking; origin in the run file, `status --json`, the notification or the menu bar app;
the merge-by-name quirk for two versions of one package.

## 5. Open product questions

Listed with recommendations in the design, §9. Only question 1 affects this plan (§1.4).
