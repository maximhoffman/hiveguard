# hiveguard audit, step 1 — inventory of promises versus behaviour

Date: 2026-11-30. Audited: hiveguard **1.9.1, commit `2ffa7b3`** (the committed code; the
uncommitted dependency-origin edits in `bin/osv-daily`, `bin/doctor`, `README.md`,
`CHANGELOG.md` are not part of this audit). All `file:line` references are to that commit
(`git show 2ffa7b3:<path>`). Companion file: `2026-11-30-probes.md` (probe ids `Pnn`).

Machine facts used below (checked 2026-11-30): `/bin/bash` 3.2.57 is the only bash on PATH
(`env bash` resolves to it); osv-scanner 2.7.0; node 26 / npm 11, pnpm, bun, python3 3.15
(Homebrew) with `pip3` but **no `pip` binary**, uv, pipx, go, cargo (no `cargo-audit`),
system ruby/gem/bundle, bumblebee at `~/go/bin`, terminal-notifier, jq, gh. **Absent:**
yarn, php, composer, poetry, gtimeout.

## How to read an item

`ID · severity · evidence` then four labelled parts.

- **Severity** — one criterion. *critical*: the maintainer can be told "safe" (or stay
  un-alerted) when that is not established. *major*: a documented capability is missing or
  misleading. *minor*: rough edge.
- **Evidence** — *read*: confirmed by reading the code (lines cited). *ran*: confirmed by
  running (what ran is stated). *suspected*: needs the probe named.
- "Stub run" means: the 1.9.1 code run on `/bin/bash` 3.2 in an isolated HOME with stub
  programs on PATH (the method of `probes.md`); nothing real was installed or scheduled.
  "Ran Pnn" means that probe script was run once by the author with the result stated.

## Counts

| | critical | major | minor | total |
|---|---|---|---|---|
| ran | 10 | 23 | 5 | 38 |
| read | 1 | 2 | 9 | 12 |
| suspected | 2 | 0 | 0 | 2 |
| total | 13 | 25 | 14 | 52 |

Most "ran" results come from the author's smoke run of the probe scripts on 2026-11-30
(stub programs, isolated HOME). Step 2 repeats all of them and adds the ones that need the
OSV service, which was refusing requests during this work (see "Could not be assessed").

## The pattern behind most critical items

Every external step is written as `cmd 2>/dev/null || true` followed by a default value, so
"the check could not run" and "the check found nothing" produce the same text. It appears in
`add` (A1, A2, A4), `scan` (S1), the install gate (G1) and — in a different form — in the
scheduled scan, where a failed run is recorded but nobody is told (D1, D2). A fix that makes
"not checked" a third, loud outcome everywhere removes most of this list.

---

## 1. `hiveguard add` (bin/safe-add)

Promise: README:42 "Install a package **only after** OSV clears it. Resolves the dependency
tree *without installing*, scans it, then installs if clean. Layers on top of bumblebee";
README:226-228 MAL → hard stop, critical → stop, others → warn; README "How add resolves":
"computes the full dependency tree **without touching your system**".

**A1 · critical · ran** — a failed scan is reported as clean.
- Promise: installs only after OSV clears the tree.
- Actual: `safe-add:169-170` discards the scanner's stderr and exit code; an empty or
  `{"results":[]}` answer becomes `✓ clean per OSV` and the install proceeds.
- Gap: with OSV unreachable or refusing (HTTP 403 was observed on this machine on
  2026-11-29; the scanner then exits 127 and prints `{"results": []}`) every package is
  "clean". Stub run today: scanner stub exit 127 → `✓ clean per OSV`, exit 0, install
  executed. Live today, while OSV was answering 403: `hiveguard add pip Jinja2==2.10
  --check-only` printed `vulnerable packages in tree: 0` and `✓ clean per OSV` (that
  version has published advisories).
- Probe: P01 (live: P06 last run, P23).

**A2 · critical · ran** — a failed single-package lookup is reported as "no records".
- Actual: `safe-add:119-121` — `curl -s … || echo '{}'`, then `jq … || echo 0`. A network
  error, an HTML 403 page or any non-JSON body gives `✓ no OSV records`.
- Gap: gem / cargo / go / composer are told clean whenever the API does not answer.
  Ran P02: curl stub failing with exit 7, returning a 403 HTML page, or returning nothing
  → `✓ no OSV records`, exit 0, all three times (controls with real records behaved).
- Probe: P02.

**A3 · critical · ran** — the single-package lookup cannot match a versioned target.
- Actual: `safe-add:118` puts `$PKG` verbatim into the `name` field, so `time@0.1.45`,
  `golang.org/x/text/cmd/x@latest` are sent as package names. For Go the name must be the
  module, not a command path. The query has no `version` field at all.
- Gap: for these forms the answer is always "no OSV records"; for an unversioned name the
  answer is "has records, ever" regardless of the version being installed.
  Ran P03: the request bodies were `{"name":"time@0.1.45",…}` and
  `{"name":"golang.org/x/text/cmd/gotext@v0.3.0",…}`. The service's answers for those
  names could not be collected (403); the bare name `time` returned 4 records.
- Probe: P03.

**A4 · critical · ran** — when the tree cannot be resolved, the install still happens.
- Actual: `safe-add:172-175` prints `⚠ could not build the tree … risky`, sets the verdict
  to *warn*, and `safe-add:183-184` installs; with `--check-only` the exit code is 0.
- Gap: npm missing, no network, a private registry, a local path, a git URL, any resolver
  error → the package is installed unchecked after one yellow line; a script or an agent
  reading the exit code sees success. Stub run today: resolve stub exit 1 →
  `npm install left-pad --save` was executed.
- Probe: P04.

**A5 · critical · ran** — only the first package argument is checked.
- Actual: `safe-add:43` takes `ARGS[1]` as the package and passes everything else through
  to the installer (`safe-add:154-162`) unchecked.
- Gap: `hiveguard add npm a b` checks `a`, installs `a` and `b`. `hiveguard add pip -r
  requirements.txt` checks the "package" `-r`. Flags that change what is installed
  (`--registry`, `--index-url`, `-g`, `--tag`) are not part of the check either.
  Stub run today: `add npm left-pad other-pkg` → verdict clean, then
  `npm install left-pad other-pkg`.
- Probe: P05.

**A6 · critical · ran** — the pip and uv "check" runs the candidate's own code.
- Promise: nothing touches the system before the verdict.
- Actual: `safe-add:59` (`pip install --dry-run --report`) and `:63` (`uv pip compile`)
  build metadata for a package that ships only a source archive, which runs its build
  backend (`setup.py`). This happens before any OSV answer exists.
- Gap: a malicious source-only package executes during the check that was meant to stop it.
  Ran P06: a local source package whose `setup.py` writes a marker file; the exact resolve
  commands of `safe-add:59` (pip, in a throwaway venv) and `safe-add:63` (uv) each ran
  `setup.py` (twice). The same holds for the install gate's own pip dry-run (G4).
- Probe: P06.

**A7 · major · ran** — on stock macOS bash the install step crashes unless extra arguments
are given, and the command still exits 0.
- Actual: `safe-add:154-162` expand `"${EXTRA[@]}"` under `set -u`; on bash 3.2 an empty
  array is an "unbound variable". The EXIT trap's status becomes the exit status.
- Gap: `hiveguard add npm left-pad` prints clean, `→ installing`, then
  `EXTRA[@]: unbound variable`, installs nothing, exits 0. Stub run today on
  `/bin/bash` 3.2.57. (Safe direction, but the documented main path does not work.)
- Probe: P15.

**A8 · major · read** — the tree that is checked is not the tree that is installed.
- Actual: for npm, pnpm, yarn and bun the tree is resolved by **npm** in an **empty temp
  project** (`safe-add:54-57`): the project's own lockfile, overrides/resolutions, a
  project-level `.npmrc` (registry, scopes) and the other managers' resolvers play no part.
  pip's report lists only packages not yet installed in whatever `python3` is first on the
  script's PATH. uv is checked with `uv pip compile` but installed with `uv tool install`.
- Gap: the verdict describes a neighbouring tree. Not probed (would need real installs to
  compare); stated from the code.

**A9 · major · ran** — the bumblebee layer is not applied to several `add` installs.
- Promise: README:42 "Layers on top of bumblebee"; README:734 "on npm/pip/go/cargo you get
  **both** databases at once".
- Actual: `safe-add:158` installs with `python3 -m pip`, which is not the guard's `pip`
  function; uv and gem have no guard function; go is checked only after the fact and cargo
  only gets a hint (G3). Only the Node managers are really gated.
- Stub run today: `add pip …` produced no bumblebee line at all, `add npm …` did.
- Probe: P18.

**A10 · major · ran** — `add composer` checks, then cannot install (known).
- Actual: `safe-add:163` — "don't know how to install 'composer'", exit 1, after printing
  `✓ no OSV records`. Stub run today. composer/php are absent on this machine. Probe: P17.

**A11 · major · ran** — the script's PATH hides an activated environment.
- Actual: `safe-add:28` puts `/opt/homebrew/bin:/usr/local/bin:/usr/bin:…` **before** the
  caller's PATH, so a virtualenv's `python3` or an nvm/asdf `node` is shadowed by the
  Homebrew one for both the check and the install.
- Gap: `hiveguard add pip X` inside a venv resolves against, and installs into, the wrong
  interpreter (on Homebrew Python the install then fails as "externally managed").
  Ran P16: with a fake venv `python3` first on PATH, `add pip … --check-only` never
  called it and still produced a verdict.
- Probe: P16.

**A12 · minor · read** — exit codes and flags: `--check-only` exits 0 for clean *and*
warn (including "nothing was checked"), 1 only for block; an advisory without a score is
never more than a warning; `--force`, `--check-only`, `-h` are consumed wherever they
appear, so they cannot be passed to the package manager (`safe-add:31-41`).

**A13 · minor · read (known, documented)** — gem / cargo / go / composer check only the
named package (README "Limitations"). A redesign is in progress
(`docs/superpowers/specs/2026-11-29-add-full-tree-design.md`).

## 2. `hiveguard scan` (bin/deps-audit)

Promise: README:43 "On-demand scan of a project (or global installs) for known
vulnerabilities"; final line of the command: "Empty output above = no known issues".

**S1 · critical · ran** — every scanner failure ends in "done, no known issues".
- Actual: `deps-audit:43` — `osv-scanner scan --recursive "$1" 2>/dev/null || true`;
  `deps-audit:59` then prints `✅ done. Empty output above = no known issues`. Exit code is
  always 0.
- Gap: OSV unreachable (rc 127), no lockfile found (rc 128), unreadable folder — all end
  with "done" and exit 0. Ran P07 / P35 today: with OSV answering 403 the scanner's own
  text shows one `failed resolution … 403` line in the middle, then `Total 0 packages
  affected by 0 known vulnerabilities`, then hiveguard's `✅ done`; with OSV unreachable
  (unroutable proxy) the same; for a folder with no lockfiles only the walk statistics and
  `✅ done`. ("Empty output" never happens with this scanner version, so the closing
  sentence cannot be applied by the reader at all.)
- Probes: P07, P35.

**S2 · critical · suspected** — `scan --global` probably checks nothing.
- Actual: `deps-audit:46-51` points the scanner at `npm root -g` and
  `~/.local/share/uv/tools`. Global npm packages have no lockfile there; osv-scanner reads
  lockfiles/manifests, not installed trees. With stderr hidden the user sees "done".
- Probe: P08.

**S3 · minor · read** — the header calls the catalog refresh "Layer 2", but `scan` never
checks the project against the bumblebee catalog (`deps-audit:31-37` only pulls it); a
failed refresh is one stderr line. No summary, no severity policy, no exit code for use in
scripts.

## 3. `hiveguard daily` and the report (bin/osv-daily)

Promise: README:44 "one pass over the folders you name → compact HTML report + macOS
notification on findings"; README:8-9 "everything already on disk is scanned against the
OSV database (vulnerabilities **and** malicious packages)".

**D1 · critical · ran** — a failed scheduled scan is silent.
- Actual: `osv-daily:1838-1880` — a scan that fails writes `ok:false` to `osv-run.json`,
  one `FAILED` line to the log, prints one line to stdout (launchd's log file) and
  **exits 0 with no notification** (documented at README:303-308). There is no retry: the
  next attempt is the next launchd trigger (next day, login or wake).
- Gap: the only place the failure is visible is `hiveguard status` / the menu bar app, if
  the maintainer looks. **Real log on this machine (read-only): 15 `FAILED rc=127` lines,
  including the scheduled 10:00 runs of 23, 24, 27, 28 and 30 November** (the HTML 403
  body of the OSV service is in the log line). Today's scan did not happen.
- Ran: stub scanner exit 127 → exit code 0, no notifier call, `ok:false`.
- Probe: P09.

**D2 · critical · ran** — one bad folder fails the whole scan.
- Actual: all folders go to one osv-scanner run (`osv-daily:1771-1832`); a folder that does
  not exist makes the scanner exit 127 before scanning anything.
- Gap: rename, delete or unmount one scheduled folder and every other folder stops being
  scanned — silently, per D1. Ran today with the real scanner: valid folder + missing
  folder → `✖ scan failed (rc=127)`.
- Probe: P10.

**D3 · major · ran** — a folder with no lockfiles is reported as a failed scan.
- Actual: the scanner exits 128 ("No package sources found"); `osv-daily:1838-1839` treats
  everything above 1 as failure.
- Gap: a clean, empty or not-yet-set-up folder gives "Protection: NOT WORKING" instead of
  "nothing to scan". Ran today. Probe: P35.

**D4 · critical · read** — no desktop alert exists without an optional extra.
- Actual: `osv-daily:1943` notifies only if `terminal-notifier` is on the hard-coded PATH.
  It is not a dependency of the formula (`packaging/hiveguard.rb:15-17`), only a caveat
  line; README:181 documents it as optional.
- Gap: a default Homebrew install finds vulnerabilities every day and tells nobody; doctor
  shows it as a note, `status` does not mention it. Not runnable here (the tool is
  installed and the script's PATH always finds it).

**D5 · major · ran** — any live process id in `menubar.pid` suppresses the notification.
- Actual: `osv-daily:235` — `kill -0 $(cat menubar.pid)`; no check that the pid is the app.
- Gap: after a crash or reboot the stale pid can belong to another process, and alerts stop
  with no trace. (On this machine the pid is the real app, started 22 October.)
- Ran: stub run with the pid of a `sleep` → findings, no notifier call. Probe: P33.

**D6 · major · ran** — malicious-package records get no special treatment.
- Actual: no `MAL-` handling anywhere in `osv-daily`, `status`, `strict-mode`. A `MAL-`
  record normally has no CVSS score, so it reads "no score", ranks below HIGH, is not
  counted as critical, and the notification text does not name it.
- Gap: `add` hard-stops on MAL, the daily report files the same record among hundreds of
  ordinary rows (838 active on this machine). Ran P34 (stub): a `MAL-` record plus one
  HIGH finding → "2 total (0 critical)" in the notification, marker "2 active
  vulnerabilities", project badge HIGH 7.5. Probe: P34.

**D7 · critical · suspected** — partial failures inside a "successful" scan are discarded.
- Actual: the scanner's stderr is kept only when the whole run fails
  (`osv-daily:1826-1830`, `1845-1880`); on rc 0/1 it is dropped, and a coverage row is
  written for every target (so strict mode treats the folder as known).
- Gap (to be confirmed): a lockfile the scanner cannot parse, or a sub-folder it cannot
  read (permissions; macOS-protected Documents/Desktop/Downloads under launchd), is skipped
  without a word while the report and coverage say the folder was scanned.
  Read so far: the scanner does print an extraction error for a malformed lockfile on
  stderr (seen directly); what `daily` does with it could not be observed because OSV
  refused both attempts today.
- Probes: P11, P12.

**D8 · major · ran** — what "everything on disk" leaves out.
- Actual: osv-scanner reads lockfiles and a few manifests. Ran P30 with the real scanner:
  a project with only `package.json`, only `pyproject.toml`, only a `Gemfile`, only
  `Cargo.toml`, or an installed package folder without a lockfile is **not read at all**;
  an unpinned or ranged `requirements.txt` is read but has no version to check. `daily`
  answered `✅ done: 0 active vulnerabilities across 0 projects`, and neither the output
  nor the report names any of these projects. None of this is in the README.
- Sound part, ran P29: all twelve lockfile formats tried (package-lock v3, yarn v1,
  pnpm v9, bun.lock, requirements.txt, uv.lock, poetry.lock, Pipfile.lock, go.mod,
  Cargo.lock, Gemfile.lock, composer.lock) are recognised by the scanner. Whether each
  yields advisories and a report row could not be seen (OSV refused) — step 2.
- Still open: lockfiles listed in `.gitignore` (P31).
- Probes: P29 (format matrix), P30, P31.

**D9 · minor · read** — folders excluded at any depth (`osv-daily:206-209`: `.git
node_modules .cache .cargo … .claude .codex .cursor .vscode …`) are not listed in the
README; anything living under such a name (for example agent worktrees under `.claude/`)
is never scanned.

**D10 · major · ran** — one report and one baseline for every scan, last writer wins.
- Actual: the report path is fixed; "new since last scan" is computed only when the target
  string is identical (`osv-daily:654`); `--if-due` looks only at whether the report file
  is from today (`osv-daily:224`, `1695`).
- Gap: a manual `hiveguard daily ~/other` replaces the scheduled report, resets the diff,
  and makes the same day's scheduled run skip itself. Ran P36 (stub): after scanning a
  second folder the first folder's findings are gone from the report (its marker stays),
  and `daily <first folder> --if-due` made no scanner call. Probe: P36.

**D11 · major · ran** — an open-ended mute swallows first-time findings.
- Actual: `hiveguard ack` on a path or package that is not in the last scan stores
  `ids: null` (`osv-ack:161-162`, `175-176`, a note is printed). Such a mute covers every
  advisory; when the item first appears in a scan its current advisories are adopted as
  "known" (`osv-daily:759-786`) without ever having been shown.
- Gap: mutes are keyed by the exact lockfile path string, so a typo or a pre-emptive ack
  hides the first real findings. Ran P38 (stub): ack before any scan, then a scan with 3
  findings → "0 active (3 acknowledged)", no notification, ids adopted. Probe: P38.

**D12 · minor · ran** — two versions of one package in a lockfile are merged into the
first one's row (`osv-daily:377-403` keys by name): advisories are kept, but shown under
the wrong version and "fixed in". Ran P49 (stub): semver 5.7.1 and 7.0.0 → "1 package",
only 5.7.1 shown, both advisories under it. Probe: P49.

**D13 · major · ran** — the scan depends on a scanner flag that is already deprecated.
- Actual: every run passes `--experimental-exclude`; osv-scanner 2.7.0 prints "has been
  deprecated in favor of --x-exclude" (seen today). When the flag is removed, every scan
  fails — silently (D1). The deprecation line is also what the log records as the "first
  error", hiding the real cause of a failure (seen in P35: status shows the deprecation
  warning as the reason; in other runs the reason shown is a fragment of the 403 page's
  CSS). Probe: P48.

**D14 · major · read** — the threat catalog refresh fails silently and its age is never
shown (`osv-daily:1722-1724`; doctor checks only that the folder exists). A catalog that
has not updated for months still reads as an active install gate.

**D15 · minor · read** — fixed temp-file names: two scans at once (scheduled + manual,
or a strict-mode probe) can interleave writes; `osv-ack:66` can leave an empty store if jq
fails mid-pipe (loses mutes — the safe direction).

**D16 · major · ran** — a project scanned directly is never marked.
- Actual: `osv-daily:890` skips a root that is itself a scan target.
- Gap: `hiveguard daily ~/Projects/app` (or scheduling a project folder itself) reports
  findings but sets no Finder tag, no terminal warning and no strict-mode block. Ran:
  stub run, same findings — marker present for `daily <parent>`, empty for
  `daily <project>`. Probe: P39.

**D17 · major · ran** — a broken `python3` kills the run with no record of it.
The whole report step is Python; under launchd it is whatever `python3` the fixed PATH
finds. Ran P13 (stub scanner with 3 findings, `python3` stub that fails): `daily` exits 1
after the scan, writes no run record, no report, no markers and sends no notification —
`status` therefore keeps showing the previous run. (A scanner answer that is not valid
JSON ends the same way, with a Python traceback.) Probe: P13.

Sound in this area: the success path (scan → report → state → notification with the count
and "N new") — ran with stubs today; a failed scan never overwrites the previous report,
baseline or markers — ran; duplicate scanner results for one file are merged — read;
id-scoped mutes with "new pierces the mute" — read (`osv-daily:735-747`).

## 4. Scheduling (bin/daily-schedule, install.sh)

**C1 · major · ran** — the source installer never schedules the scan.
- Promise: README:119 "It also schedules the daily scan at 10:00 unless you opt out".
- Actual: `install.sh:136` calls `hiveguard schedule on --hour H --min M` with no folder;
  `daily-schedule:150-155` refuses that with exit 2. The installer carries on and prints
  "test now: launchctl kickstart …". `hiveguard update` (git install) repeats it.
  Ran P14: the installer's exact call → exit 2, "name at least one folder", no agent file.
- Probe: P14.

**C2 · major · ran** — the printed remedies are not valid commands: `doctor:233`, `253`,
`256` advise `hiveguard schedule on --hour 10` and README migration step 4 says
`hiveguard schedule on` — both are refused for lack of a folder (ran P43: exit 2).
Probe: P43.

**C3 · major · ran** — scheduled folders are stored as typed (`daily-schedule:140`): no
check that they exist, no absolute path, no warning for Documents/Desktop/Downloads. A
relative path is resolved by the agent against `/`; a missing one triggers D2. Ran P41:
`relative/dir`, a missing folder and `~/Documents` were all accepted with a green tick.
Probe: P41.

**C4 · minor · ran** — a failed `launchctl bootstrap` is reported as "loads on your next
login" (`daily-schedule:122-130`), errors hidden. Probe: P42.

**C5 · major · ran (read-only look at the real agent)** — with the git install the agent
runs the working checkout: `ProgramArguments[0]` is
`/Users/mh/Projects/Develop/hiveguard/bin/hiveguard`. Whatever branch or half-finished
edit is in that checkout at 10:00 is what scans; a syntax error there is a silent D1.

Not assessed: whether launchd really fires the catch-up run after sleep, and whether the
notification is delivered from a background agent — neither can be observed without
touching the real agent.

## 5. `status`, `doctor`, `help`

**H1 · major · ran** — "healthy" does not mean "scanning". `doctor` never reads the
outcome or age of the last scan, the scheduled folders, or the catalog's age; the verdict
line of `hiveguard help` (`bin/hiveguard:98-103`) is `doctor --quiet`. Only
`hiveguard status` says "Protection: NOT WORKING" (`status:278-285`). Ran P09 / P43:
after a failed scan `status` says NOT WORKING while `doctor --quiet` says `warn` (for
unrelated reasons); with no scan scheduled at all `doctor` ends with
"✓ hiveguard looks healthy." Probe: P09.

**H2 · minor · ran** — `status` is blind to a missing notifier (D4) and to scheduled
folders that no longer exist until the next failed run (ran P51: "Protection: ok").
Probe: P51.

**H3 · minor · ran** — test coverage: `tests/` has 12 files, all for the report, status and
strict mode. `add`, `scan`, the install gate, scheduling, doctor, ack and brew have none.
Probe: P50 (does the suite pass at 1.9.1).

Sound: `status` is read-only and reports failed / stale / unscheduled correctly (read;
its tests exist).

## 6. Folder markers and strict mode

**T1 · major · ran** — a failed background scan of an unknown project is recorded as a
clean project.
- Actual: the probe path does not take the failed-scan branch (`osv-daily:1845` is
  non-probe only); it falls through to the empty-result fallback and writes a clean probe
  report (`osv-daily:1826-1830`). The debounce row is written before the scan.
  The strict-mode hook's own debounce (7 days per project, written before the scan) then
  prevents another attempt (read).
- Ran P40: scanner stub exit 127 → `✅ done: 0 active vulnerabilities`, a probe report
  file, log line `probe projects=0 … vulns=0`, `probe rc=0`. In the real log 81 of 90
  probe lines read `projects=0 … vulns=0`.
- Probe: P40.

**T2 · minor · read** — a project created under an already-scanned folder counts as covered
until the next scan (coverage row younger than 7 days); with scans failing (D1) that
window is up to a week.

**T3 · minor · read** — pauses accept `--for 0m` and unbounded durations.

Sound: the limits of strict mode (terminal-only, bare command names, what bypasses it) are
stated plainly in the README and match the code (read); markers preserve the user's own
Finder tags and survive unparseable tag data (read, `folder-mark:146-215`).

## 7. Install gate (bin/bumblebee-guard.sh)

Promise: README:6-7 "before a package is allowed to run its install scripts, it's checked
against a known-compromised catalog"; README:61-70 table: npm/pnpm/yarn/bun ✅, pip ✅,
cargo ✅¹, go ✅.

**G1 · critical · ran** — the gate fails open, twice.
- Missing binary, jq or catalog → "Gate skipped." and the command runs normally with
  scripts (`bumblebee-guard.sh:35-46`, `83`, `150`). Ran: stub run printed the line and
  installed.
- A bumblebee run that crashes or errors has its stderr hidden and counts zero findings →
  `✅ bumblebee: clean` and the deferred install scripts run
  (`bumblebee-guard.sh:49-55`, `95-99`). Ran P44: bumblebee stub exiting 2 with an error
  → "clean", `npm rebuild` executed (the control with a real finding was blocked).
- Probe: P44.

**G2 · major · ran** — many install forms are not gated (`bumblebee-guard.sh:72-74` looks
only at the first word): bare `yarn`, `npm exec` / `npx`, `pnpm dlx`, `bunx`,
`npm create/init`, `npm upgrade`, npm's aliases, and any form with a flag first
(`npm --prefix x install`, `npm -g install`). Ran P45: every one of these passed
straight through; no wrapper exists for `npx`, `bunx`, `pip3`, `pipx`, `uv`, `gem`,
`composer`. Probe: P45.

**G3 · major · ran** — go and cargo are not install gates. `go` runs the command first and
scans afterwards, alert only (`:177-189`); `cargo` runs `cargo audit` afterwards if it is
installed (it is not, here) or prints a hint (`:192-206`). The README table shows both
as ✅. Ran P46: `go install` ran first, the banner came after, exit 0; `cargo install` ran
with a hint only. Probe: P46.

**G4 · major · ran** — the pip gate covers only the literal `pip install`. `pip3`,
`python -m pip`, `uv pip`, `pipx` are not wrapped; a failed dry-run means "Installing
normally without the check" (`:155-159`); the dry-run itself can run a source package's
build code (as A6). On this machine there is no `pip` binary at all, so the gate has
nothing to wrap. Ran P47: `pip3 install` and `python3 -m pip install` of a catalogued
package went through; a failing dry-run led to a normal install. Probe: P47.

**G5 · minor · ran** — catalog matching for pip is an exact string comparison of name
and version (`:66-70`); a name spelled differently in package metadata and in the catalog
(case, `-`/`_`/`.`) does not match (ran P47: catalog `Evil_Pkg` blocks `Evil_Pkg` but not
`evil-pkg` or `evil_pkg`; the real catalog does contain mixed-case names, e.g. `MemoryOS`).
Whether real pip reports a differently spelled name for such packages was not checked. The catalog's `rubygems`, `packagist` and
`editor-extension` entries have no gate at all. Probe: P47.

**G6 · major · ran** — a global Node install is checked by scanning the *current folder*
with a lighter profile, and the deferred scripts are run with `npm rebuild` in the current
project, not globally (`:86-101`). Ran P45: `npm install -g x` → bumblebee `--root
<current folder> --profile baseline`, then plain `npm rebuild`. Probe: P45.

**G7 · minor · read** — the gate exists only in interactive zsh sessions that sourced it;
scripts, IDE tasks and agents run unchecked. (When only the helper functions are missing,
the wrapper reloads itself or warns "running unchecked".)

## 8. `brew`, `update`, release

**U1 · minor · read** — `hiveguard update` on a git install re-runs `install.sh` and
therefore prints C1's scheduling error on every update.

Sound: `hiveguard brew` is read-only, degrades to links without `gh`, never upgrades
(read; probe P52 records one run). The release workflow fills the formula from the tag and
fails on an unfilled placeholder (read).

## Could not be assessed

- The Homebrew install as installed (wrapper PATH, agent pointing at the opt prefix,
  `brew upgrade` leaving the agent valid): hiveguard is not brew-installed on this machine
  and installing it is out of bounds.
- Delivery of notifications from a launchd agent, catch-up after sleep, and reading of
  macOS-protected folders: all need the real agent and real system permissions.
- The companion menu bar app (it owns notifications while it runs, including whether it
  alerts on failed scans): separate repository.
- Anything needing yarn, php/composer or cargo-audit: tools absent.
- Results that depend on the OSV service answering: it refused most requests from this
  machine on 2026-11-30 (HTTP 403, intermittent per request). Still open because of that:
  D7 (P11, P12), the advisory half of the lockfile-format matrix (P29), `.gitignore`d
  lockfiles (P31), `scan --global` (S2, P08), the `add` matrix (P19–P28), and the answers
  for versioned names in A3. The probes say how to recognise and record "blocked".
- Why OSV refuses this machine at all (a 403 from the service's front end, for both the
  scanner and plain curl) was not investigated; it is the direct cause of the 15 failed
  scheduled scans in the real log and deserves its own look.
