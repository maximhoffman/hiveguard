# Report: where a vulnerable package came from (dependency origin, local-source note) — design

Status: product decisions 1–2 made by the maintainer (2026-11-29); technical design
resolved; five product questions open (section 9, each with a recommendation — the plan is
written for the recommended answers and says what changes otherwise); tasks in
`docs/superpowers/plans/2026-11-29-report-dependency-origin-plan.md`
Date: 2026-11-29
Extends: `2026-10-14-report-rerender-design.md` (the `render` block, `--render`),
`2026-10-20-report-advisory-details-design.md` (the row layout, the advisory list row).
Baseline: hiveguard `main` at `2ffa7b3` (1.9.1), worktree `report-dependency-origin`,
branch `worktree-report-dependency-origin`.

## Answer first

The scanner does not say how a package got into a project, and for Python it does not say
that a package is local either — both have to be read from the lockfile by hiveguard. The
design reads the lockfile at scan time, attaches one small optional `origin` object to the
saved record of each vulnerable package, and the report shows it on the row: *direct
dependency*, *via boto3 → botocore*, and — for a package the lockfile installs from a local
source — a *local* badge plus a visible one-sentence note. Nothing about counting, alerting,
muting or the saved baseline changes.

First version covers **`uv.lock`** (the motivating case) and **`package-lock.json`
(lockfileVersion 2/3)** — both parse with the standard library and carry their own
dependency graph; together they are 187 of the 669 rows of the maintainer's current report
(28 %). Every other lockfile, and anything unreadable, renders exactly as today — no label
at all rather than a guessed one.

The part that must not be wrong is small and named (section 7): deciding that a package is
local, and matching the scanner's package to the right lockfile entry. A wrong "local, most
likely a false alarm" on a real registry package would talk the user out of a real finding.

## 1. Problem

`auto-trading-bot/uv.lock` lists the project itself as a package:

    [[package]]
    name = "srp"
    version = "0.1.0"
    source = { editable = "." }

osv-scanner reports every `[[package]]` entry by name against PyPI, so the project's own
package inherits CVE-2021-4286 (PYSEC-2022-43014 / GHSA-xmc3-9m9j-w9x4) of the unrelated
PyPI package `srp`. The report showed a plain finding on `srp`. The maintainer muted it and
later could not tell whether it was their own code, a same-named foreign package, or
something pulled in transitively. The same question — "why is this package here at all?" —
applies to every row: a vulnerable `urllib3` is actionable in a different way when it is a
direct pin than when it arrives through `boto3 → botocore`.

## 2. Product decisions (made, not reopened here)

1. A finding on a package the lockfile installs from a local source is **not** hidden or
   skipped. It counts, alerts and can be muted like any other, and carries a visible note:
   local package, the name coincides with a registry package, most likely a false alarm if
   it is your own code. (A local source can also be a patched copy of a real library.)
2. Every vulnerable package shows how it got into the project: direct, or through a chain.

## 3. Facts (verified by running, unless marked)

- **The scanner gives no chain.** osv-scanner 2.7.0, `scan source --format json` (also with
  `--all-packages`): a package object has `package {name, version, ecosystem, purl}`,
  `groups`, `vulnerabilities`, and for npm dev-only packages `dependency_groups: ["dev"]`.
  No parent, no path, no depth.
- **The scanner gives no source type for uv.** The editable `srp` comes out as
  `pkg:pypi/srp@0.1.0`, indistinguishable from a registry package, and is matched
  (fixture `tests/fixtures/origin/uv-simple.lock.toml`: pyyaml, urllib3 and srp reported).
- **For npm the scanner already knows local packages**: workspace members and `file:`
  links come out with `purl …?source=LOCAL`, git dependencies with ecosystem `GIT`, and in
  the one successful run none of them was matched against the registry (a workspace
  `lodash 4.17.15` and a linked `tar 4.4.0` produced no finding). So the name collision of
  section 1 is a uv/PyPI problem in practice; for npm the local note is a safety net only.
- **Real lockfile shapes** (generated with uv 0.13.6 and npm 11.20.0, kept as fixtures):
  `uv.lock` has `[manifest] members` for a workspace, `source = { editable | virtual |
  directory | path | git | url | registry = … }`, `dependencies` entries with optional
  `extra = […]`, `[package.optional-dependencies]` and `[package.dev-dependencies]`.
  `package-lock.json` v3 keys entries by install path, links workspace members and `file:`
  folders through `{"resolved": "<folder>", "link": true}`, and omits `name` on a folder
  entry whose folder name equals the package name.
- **Python.** The report python is `python3` on `PATH` (python@3.14 under brew; under a git
  install whatever comes first — `/usr/bin/python3` is 3.9.6 on this machine). `tomllib`
  exists from 3.11. There is no YAML parser in the standard library.
- **Mutes and the baseline** are keyed by (lockfile path, package name) → advisory ids
  (`findings` in the state, `osv-acks.json`). Neither reads the per-package records' other
  fields (read in `bin/osv-daily`, `bin/osv-ack`; inferred from the code, covered by a test
  in the plan).
- **Existing tests create empty lockfiles** at the stubbed source paths
  (`: > proj/web/package-lock.json`). The origin code therefore meets unparseable input in
  every existing suite; "never raises, no label" is what keeps those reports byte-identical.
- Not verified: the scanner's result for the workspace fixture (the vendored `jinja2 2.10`
  folder, the member `libb`) — the OSV API answered 403 during the design session. Nothing
  in the design depends on it; tests use the stub scanner.

## 4. Design

### 4.1 Where it is computed

In the scan branch of `report_python` (`bin/osv-daily`), while the per-package records are
built: for each lockfile path that has at least one vulnerable package, hiveguard parses
that lockfile once (cached per path), builds a small graph — nodes (name, version, source
kind), edges (who depends on whom), roots (the project itself and its workspace members) —
and asks it for the origin of the record's (name, version). `--probe` scans use the same
code. `--render` never reads a lockfile: the origin saved with the scan describes the
lockfile as it was when the findings were made.

The code is a transfer of the reference implementation
`docs/superpowers/plans/2026-11-29-report-dependency-origin-reference.py`, which was run
against the three fixtures and 28 edge cases during design (plan §2.2 lists the results).

### 4.2 Rules

- **Roots.** uv: the packages named in `[manifest] members` (with an `editable`/`virtual`
  source) plus any package whose source is `editable = "."` / `virtual = "."`.
  npm: the `""` entry plus every folder entry matching a `workspaces` pattern.
- **Edges.** uv: `dependencies`; an optional-dependency group only when that extra is
  switched on (all of a root's; for others, the extras named on an incoming edge — a
  fixpoint); `dev-dependencies` of roots only. A dependency entry that names a `version`
  resolves to that version only (forked resolutions). npm: `dependencies`,
  `optionalDependencies`, `peerDependencies` (and `devDependencies` of roots), each resolved
  the way node does — the nearest `node_modules/<name>` walking up from the dependent's
  path — and through `link` entries to the folder they stand for.
- **Matching.** The record's package is matched by normalised name (PEP 503 for PyPI,
  lower-case for npm) **and exact version**. No node → no origin.
- **How.** `self` (the package is a root), else `direct` (a root depends on it), else
  `transitive` (reachable from a root), else nothing. A package that is both direct and
  transitive is `direct`.
- **Chains** (transitive): one shortest route per direct dependency that leads to the
  package, the route's elements being the names from the direct dependency down to the
  package's parent; ties broken alphabetically so output is deterministic; at most 3 stored,
  shortest first, the rest counted in `more`; a route longer than 20 names is counted, not
  stored. Cycles cannot loop (breadth-first distances). When the lockfile has more than one
  root, every chain starts with the root's name and the origin is marked `rooted`; a direct
  dependency then lists the roots that depend on it.
- **Source.** `editable`, `virtual`, `directory`, `path`, `workspace` are **local**;
  `git`, `url` are **not from the registry**; the registry itself and any source kind this
  code does not know produce no source label. When a (name, version) has several instances
  (npm) the source is stated only if all of them agree. `where` (the folder, file or URL
  from the lockfile) is stored with credentials stripped from URLs and cut at 200 chars.

### 4.3 Saved state (additive, no schema bump)

A record in `render.packages` may carry one more key:

    "origin": {
      "how":    "self" | "direct" | "transitive",   // absent when unknown
      "chains": [["boto3", "botocore"]],            // transitive; direct when rooted
      "more":   2,                                  // routes not stored; absent when 0
      "rooted": true,                               // chains start with a root's name
      "source": "editable",                         // absent for the registry
      "where":  "."                                 // with source
    }

The key is **absent** when nothing is known (uncovered format, unreadable lockfile, package
not in the graph). `render.schema` stays `1`: an older hiveguard ignores the key; a state
saved before this feature has no key and renders exactly as before, exit 0. On the render
side every origin — fresh or saved — goes through one sanitiser (`norm_origin`), so a
hand-edited or future-shaped value can at worst lose its label, never break the page.
`findings`, `counts`, `osv-run.json`, `status --json` and the ack store are untouched.

### 4.4 The report row

Only in the current row layout (a state without advisory texts keeps the legacy layout and
gets nothing new). Both sections — Active and Acknowledged — show it: the maintainer's
muted `srp` sits in Acknowledged, and that is where the question was asked.

- **Package cell, second line** (small, faint): `direct dependency` ·
  `via boto3 → botocore` (`+2 more` when several routes; the tooltip lists every stored
  route) · `this project's own package` · `workspace member of this project`. In a
  workspace: `direct dependency of libb`, `via srp → boto3 → botocore`.
- **Badge after the package name**: `local`, or `git` / `url`.
- **A visible note row** directly under the package row (above the hidden advisory list)
  for a local package:

  > **Local package.** The lockfile installs `srp` from a local source (editable, `.`), not
  > from PyPI. These advisories were matched by name against the PyPI package “srp”. If this
  > is your own code, this is most likely a false alarm; if it is a local copy of that
  > library, the finding is real.

  and for git / direct-URL sources (open question 1): **Not from the registry.** … matched
  by name and version … apply only if that source is the same library.
- CSS for these is emitted only when at least one label is shown — a report without labels
  stays byte-identical to 1.9.1's (the `paused_css` pattern).
- Lockfile strings are untrusted: every name, path and URL is HTML-escaped.

### 4.5 Degradation

No label and no note — today's row — when: the lockfile is not `uv.lock`,
`package-lock.json` or `npm-shrinkwrap.json`; `package-lock.json` is lockfileVersion 1; the
file is missing, unreadable, larger than 64 MB or malformed; python has no `tomllib`
(< 3.11, uv only); the package or its version is not in the graph; the package is not
reachable from a root (source label still shown if it has one). `hiveguard doctor` says so
when the python on the scan's `PATH` is older than 3.11.

## 5. Lockfile formats

| Format | v1 | Why |
|---|---|---|
| `uv.lock` | **covered** | TOML (stdlib ≥ 3.11), graph and source kinds in the file; the motivating case |
| `package-lock.json` / `npm-shrinkwrap.json` v2–v3 | **covered** | JSON, graph in the file; 182 rows of the current report |
| `package-lock.json` v1 | deferred | nested `dependencies`/`requires` tree, a different walk; old projects only |
| `Cargo.lock` | deferred, cheapest next | TOML with the graph; roots (workspace members vs path deps) need a rule |
| `poetry.lock` | deferred | graph present but the direct dependencies live in `pyproject.toml` (PEP 508 strings, groups) |
| `go.mod` | deferred | only `// indirect` is known — "direct / indirect" without a chain (open question 4) |
| `pnpm-lock.yaml` | deferred | YAML, no stdlib parser; a hand-written subset parser is exactly where silent misreads come from |
| `yarn.lock` | deferred | own format, no roots in the file (needs `package.json`, workspaces); 228 rows — the biggest gap |
| `Gemfile.lock` | deferred | own format; graph and `DEPENDENCIES` are there, a parser is a task of its own (137 rows) |
| `requirements.txt`, `Pipfile.lock`, `composer.lock`, `mix.lock` | not planned | no graph in the file |

## 6. Non-goals

- Changing what the scanner matches (skipping local packages) — decision 1.
- Origin in `osv-run.json`, `status --json`, the notification, the menu bar app's dialog
  (open question 3).
- Marking dev-only dependencies (open question 2), private-registry sources, and showing
  the transitive routes of a package that is also direct.
- A pre-existing quirk, left as is: when one lockfile holds two versions of a name, the
  report merges them into one row under the first version; the origin describes that
  version only.
- `safe-add`, `deps-audit`, `ack --list` output.

## 7. Critical core

A silent error here misattributes a finding or argues one away:

1. **Source classification and node matching** — the code that decides a package is local
   (uv `source` table, npm folder/link entries, "all instances agree") and that pairs the
   scanner's (name, version) with a lockfile node. A false "local" puts "most likely a false
   alarm" on a real registry vulnerability.
2. **Edge resolution and the chain search** — uv extras/versions, npm nearest-`node_modules`
   resolution and links, the breadth-first distances. A wrong edge names the wrong parent.
3. **The no-effect invariant** — with and without origin, `findings`, `counts`, the ack
   store, the run file, and the set and order of report rows are identical; origin code
   never raises into the scan.

Fable reviews exactly this (plan task T1) and the final branch.

## 8. What it costs if wrong

- A missing label: the row looks like today's. Cheap.
- A wrong chain: the user upgrades the wrong parent, sees the finding stay, looks again.
  Annoying, self-correcting.
- A wrong *local* note: a real vulnerability is muted as a false alarm. This is the
  expensive one and the reason for exact-version matching, the all-instances rule, "unknown
  source kind → no label", and the review seat.

## 9. Open product questions (recommendations; not decided here)

1. **Packages installed from git or a direct download link.** They are not local, but the
   scanner still matches them by name against the registry, so the same doubt exists (a
   fork with the same name and version number). *Recommendation:* show a softer note — "not
   from the registry; the advisories apply only if this source is the same library" — and
   no "false alarm" wording. If the answer is no: such packages get only the direct/via
   line (one table entry in the plan).
2. **Dev-only dependencies.** Should the label say that a package is only there for
   development (tests, linters)? It changes how urgent a finding feels. *Recommendation:*
   not in this version; add it once the labels have been lived with.
3. **The menu bar app.** Should its confirmation dialog ("mark as known") repeat the local
   note? *Recommendation:* later, as a separate change on the app side; the report is where
   the decision to mute is read.
4. **A label without a chain.** For Go the file only says "direct" or "indirect", never
   through what. Is "indirect dependency" without a chain worth showing? *Recommendation:*
   yes, as the next small step after this version, together with Cargo.
5. **Which uncovered format matters most next.** yarn (228 rows) and Bundler (137 rows) are
   the biggest gaps but each needs its own parser. *Recommendation:* decide after using the
   two covered formats for a while.
