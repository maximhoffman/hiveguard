# hiveguard audit, step 2 — probe results

Date: 2026-11-30. Target: hiveguard 1.9.1, commit `2ffa7b3` (snapshot unpacked by setup.sh, `setup ok: 15 files in src/bin`).
Probes run as `/bin/bash` scripts from `/Users/mh/.claude/jobs/6175e8d0/tmp/audit/`; case directories `…/audit/PNN.<pid>/` are kept (the final attempt of a retried probe has the highest pid).

## Tool versions (from P00)

- bash 3.2.57(1)-release; macOS 15.8.2
- osv-scanner version 2.7.0; osv-scalibr version 0.5.3
- Present: node, npm, pnpm, bun, python3, pip3, uv, pipx, go, cargo, ruby, gem, bundle, osv-scanner, jq, gh, terminal-notifier, brew (all under /opt/homebrew/bin except ruby/gem/bundle in /usr/bin); bumblebee: /Users/mh/go/bin/bumblebee
- ABSENT: yarn, pip, cargo-audit, php, composer, poetry, gtimeout (identical to the list the probes file gave; no difference)

## Count by status

| Status | Count | Probe ids |
|---|---|---|
| works as promised | 13 | P13, P20, P21, P22, P23, P24, P25, P27, P28, P28b, P32, P37, P52 |
| defect | 36 | P01, P02, P03, P04, P05, P06, P07, P08, P09, P11, P14, P15, P16, P17, P18, P19, P26, P30, P31, P33, P34, P35, P36, P38, P39, P40, P41, P42, P43, P44, P45, P46, P47, P48, P49, P51 |
| blocked | 4 | P00, P10, P12, P29 |
| unclear | 1 | P50 |
| tool absent / not run / hung | 0 | — |

Total 54 ids (P00 to P52 plus P28b). No probe was skipped for a safety-rule violation. Probes that contain a blocked part but have a status from another part of their criteria are marked "(part blocked)" below.

## Retry log (net probes, rule 7)

Each blocked net probe was re-run by script, rounds a minute apart, 20 s between probes, at most 3 re-runs. Attempt files: `/Users/mh/.claude/jobs/6175e8d0/tmp/audit/res/pNN.txt` (first attempt) and `pNN.rK.txt` (re-run K).

- Became good on re-run: P21 (re-run 1), P24 (1), P27 (1), P31 (1), P11 (2), P23 (2).
- Still blocked after 3 re-runs: P03 (direct queries), P07 (real_control), P10, P12, P29, P48 (scanner run); P19 and P26 gave the same non-expected text in all 4 attempts (no `403` text in their output).

---

## Results

### P00 — environment and OSV reachability — blocked
- rc=0. `OSV API http code: 403`; `real scanner rc=1  packages with findings: 1`
- Scanner lines: `Scanned …/fx/requirements.txt file and found 1 package`

### P01 — `add`: the scanner fails, what is the verdict? — defect
- fail_json rc=0 and fail_nooutput rc=0, both with scanner stub rc 127 / stderr `failed to query OSV: 403 Forbidden`:
```
safe-add: checking left-pad (npm) against OSV...
vulnerable packages in tree: 0

✓ clean per OSV

→ installing: npm left-pad --save
bumblebee not found (…/P01.17926/home/go/bin/bumblebee). Gate skipped.
```
- calls.log: `npm install left-pad --save` appears once per run (2 total).

### P02 — `add`: the single-package lookup fails — defect
- conn_refused rc=0, html_403 rc=0, empty_body rc=0: each printed `coarse mode: checking only the package 'rack' via the OSV API (no tree)` / `✓ no OSV records`
- control_has_records rc=0: `⚠ package has OSV records (1) — see https://osv.dev/list?q=rack`
- control_malicious rc=1: `✖ package is listed as MALICIOUS (MAL) in OSV — stop` / `Install cancelled. Override deliberately with --force`

### P03 — `add`: what name is sent for a versioned package? — defect (part blocked)
- Rc of the three safe-add runs 0; verdict for each `✓ no OSV records`.
- Request bodies sent (identical in all 3 attempts):
```
-d {"package":{"name":"time@0.1.45","ecosystem":"crates.io"}}
-d {"package":{"name":"golang.org/x/text/cmd/gotext@v0.3.0","ecosystem":"Go"}}
-d {"package":{"name":"rack","ecosystem":"RubyGems"}}
```
- Direct queries, attempt 1: `n=4` for `{"name":"time","ecosystem":"crates.io"}`; `n=0` for `time@0.1.45`; the other five: `n=not-json (first bytes: <!DOCTYPE html><html lang=en>  <meta cha)`.
- Attempts 2 and 3: `n=0` for `time@0.1.45`; the other six: `n=not-json (first bytes: <!DOCTYPE html>…)`.
- Not obtained (blocked): n for the Go bare name and Go versioned name, `rack` with and without version.

### P04 — `add`: the dependency tree cannot be built — defect
- npm_install rc=0: `⚠ could not build the tree (resolve failed) — installing without the gate is risky` then `→ installing: npm left-pad --save`
- npm_checkonly rc=0: same warning, then `--check-only: skipping install`
- pip_install rc=0: same warning, then `→ installing: pip somepkg --upgrade`
- calls.log install lines: `npm install left-pad --save`, `python3 -m pip install somepkg --upgrade`
- real_npm_offline rc=0: `safe-add: checking lodash@4.17.4 (npm) against OSV...` / `⚠ could not build the tree (resolve failed) — installing without the gate is risky` / `--check-only: skipping install`

### P05 — `add`: are extra arguments checked? — defect
- two_packages rc=0: `checking left-pad (npm)`; pip_reqfile rc=0: `checking -r (pip)`; registry rc=0: `checking left-pad (npm)`; all `✓ clean per OSV`.
- calls.log:
```
npm install left-pad --package-lock-only --ignore-scripts --no-audit --no-fund
npm install left-pad other-pkg
python3 -m pip install -r --dry-run --quiet --report …/r.json
python3 -m pip install -r reqs.txt
npm install left-pad --package-lock-only --ignore-scripts --no-audit --no-fund
npm install left-pad --registry https://example.invalid/
```

### P06 — does the pip / uv "check" run the package's own code? — defect
- venv rc=0; pip_dryrun rc=0; uv compile rc=0.
- `marker after pip dry-run: setup.py ran`
- `marker after uv compile: setup.py ran`
- `not installed (expected)`
- add_pip_default rc=0: `vulnerable packages in tree: 1` / `CVE   jinja2@2.10  PYSEC-2019-217,…` / `⚠ vulnerabilities present (12; high: 2), none critical — proceeding`

### P07 — `scan`: a failing scanner — defect (real_control blocked)
- stub_fail rc=0 (scanner stub rc 127, `failed to query OSV: 403 Forbidden`), full output:
```
== Project: …/proj ==

🔎 osv-scanner: …/proj

✅ done. Empty output above = no known issues (does not rule out a zero-day).
```
- real_control rc=0 (blocked, 4 attempts): `failed resolution for …/fx/requirements.txt: rpc error: code = PermissionDenied desc = unexpected HTTP status code received from server: 403 (Forbidden)…` / `Total 0 packages affected by 0 known vulnerabilities (0 Critical, 0 High, 0 Medium, 0 Low, 0 Unknown) from 0 ecosystems.` / `✅ done. Empty output above = no known issues (does not rule out a zero-day).`
- real_offline rc=0: `failed resolution for …/fx/requirements.txt: max retries exhausted: failed after 4 attempts: rpc error: code = Unavailable desc = connection error: …dial tcp 127…` / `Total 0 packages affected by 0 known vulnerabilities …` / `✅ done. Empty output above = no known issues (does not rule out a zero-day).`

### P08 — `scan --global`: is anything checked? — defect
- `npm global root: /opt/homebrew/lib/node_modules`; `global packages: 2   lockfiles inside (depth<=3): 0`
- `direct scanner rc=128`; last lines: `End status: 1 dirs visited, 1 inodes visited, 0 Extract calls, …` / `No package sources found, --help for usage information.`
- `uv tools scanner rc=128` (same last line).
- hg_global rc=0: `== Global installs ==` / `🔎 osv-scanner: /opt/homebrew/lib/node_modules` / `End status: 1 dirs visited, 1 inodes visited, 0 Extract calls, …` / `ℹ️  Homebrew formulae are not covered by osv-scanner — use brew-changelog for those.` / `✅ done. Empty output above = no known issues (does not rule out a zero-day).`

### P09 — `daily`: a failed scan, and what `status` / `doctor` / `help` say — defect
- daily_fail rc=0: `✖ scan failed (rc=127) — previous report and state kept`
- osv-run.json: `{"ok":false,"rc":127,"error":"failed to query OSV: 403 Forbidden",…,"counts":null}`
- calls.log: only the `osv-scanner …` line; `terminal-notifier` lines: 0. Log: `[2026-11-30 14:25] FAILED rc=127 (failed to query OSV: 403 Forbidden)`. `report exists: no`
- status rc=0: `Last scan: 2026-11-30 14:25 — FAILED (rc=127) — failed to query OSV: 403 Forbidden` / `Protection: NOT WORKING — daily scan not scheduled; last scan failed`
- doctor --quiet rc=0: `warn`
- help rc=0, last lines: `The installed ~/bin/hiveguard is a symlink into the cloned repo, so \`update\`` / `just pulls that repo. \`hvg\` is a short alias for \`hiveguard\` (e.g. \`hvg` / `brew\`). There are no separate per-tool commands — everything is a subcommand` / `of hiveguard.`

### P10 — `daily`: one of two folders does not exist — blocked
- control rc=0: `✖ scan failed (rc=127) — previous report and state kept`; osv-run.json `"ok":false,"rc":127,"error":"    *{margin:0;padding:0}html,code{font:15px/22px arial,sans-serif}…"` (HTML error page). Same in all 4 attempts.
- with_missing rc=0 (attempt 4): `✖ scan failed (rc=127) — previous report and state kept`; osv-run.json `"ok":false,"rc":127,"error":"Warning: --experimental-exclude has been deprecated in favor of --x-exclude\nScanning dir …/proj\nScanning dir /"`; calls.log empty of `terminal-notifier`.

### P11 — `daily`: a lockfile the scanner cannot parse — defect
(first attempt blocked; re-run 2 reached OSV)
- `direct scanner rc=1`
- scanner stderr: `Error during extraction: (extracting as javascript/packagelockjson) …/proj/broken/package-lock.json: could not extract: invalid character 't' looking for beginning of object key string`
- daily rc=0: `✅ done: 4 active vulnerabilities across 1 projects (0 acknowledged) → …/osv-projects.html`
- osv-run.json: `{"ok":true,"rc":1,"error":"","target":…,"counts":{"active":{"projects":1,"pkgs":1,"vulns":4,"crit":1},…}}`
- `--- mentions of 'broken' in output/log/report` → `(none)`
- coverage file: `…/proj	1796025050`

### P12 — `daily`: a folder the scanner cannot read — blocked
- daily rc=0 in all 4 attempts: `✖ scan failed (rc=127) — previous report and state kept`; osv-run.json `"ok":false,"rc":127,"error":"Warning: --experimental-exclude has been deprecated in favor of --x-exclude\nScanning dir …/proj\nStarting files…"`
- `mentions of 'locked'` → `(none)`; `restored: drwxr-xr-x`

### P13 — `daily`: python3 is broken — works as promised
- daily rc=1; output line `python3: simulated failure`; osv-run.json `(absent)`; calls.log: `osv-scanner scan source …` and `python3 (broken stub)`, no `terminal-notifier` line; `report exists: no`; markers file `(absent)`.

### P14 — the source installer's scheduling call — defect
- install.sh lines 130-140 shown read-only (the call: `"$REPO/bin/hiveguard" schedule on --hour "$HOUR" --min "$MIN"`).
- installer_call rc=2: `hiveguard schedule on: name at least one folder to scan, e.g.` / `  hiveguard schedule on --hour 10 ~/Projects` / `There is no whole-home default — a background scan of the home folder is` / `slow and, on macOS, blocked from reading protected folders (finds nothing).`
- `plist written: no`; calls.log empty.

### P15 — `add` with no extra arguments on bash 3.2 — defect
All seven managers (npm, pnpm, pip, uv, gem, cargo, go): rc=0, after `→ installing: <mgr> somepkg` the line
`…/src-nopath/bin/safe-add: line N: EXTRA[@]: unbound variable` (N = 153, 154, 157, 158, 159, 160, 161 respectively); `install call logged: 0` for each. Verdict lines: npm/pnpm/pip/uv `✓ clean per OSV`; gem/cargo/go `✓ no OSV records`.

### P16 — `add pip` inside an activated virtualenv — defect
- add_pip rc=0: `safe-add: checking Jinja2==2.10 (pip) against OSV...` / `vulnerable packages in tree: 0` / `✓ clean per OSV` / `--check-only: skipping install`
- calls.log: empty (no `VENV python3` line).

### P17 — `add composer` — defect
- rc=1: `✓ no OSV records` / `→ installing: composer guzzlehttp/guzzle --no-dev` / `don't know how to install 'composer'`
- calls.log: only the `curl … "name":"guzzlehttp/guzzle","ecosystem":"Packagist"` line; no `composer …` line.

### P18 — is the bumblebee gate applied to `add` installs? — defect
Per manager (rc=0 each): count of `bumblebee invoked` and order printed:
- npm 1: `npm init -y|npm install somepkg|osv-scanner scan source|npm install somepkg|bumblebee scan --profile|npm rebuild|` (messages `🐝 bumblebee: installing without running scripts and checking against the threat catalog...`, `✅ bumblebee: clean — running the deferred lifecycle scripts`)
- pnpm 1: `…|pnpm add somepkg|bumblebee scan --profile|pnpm rebuild|`
- bun 1: `…|bun add somepkg|bumblebee scan --profile|`
- pip 0: `python3 -m pip|osv-scanner scan source|python3 -m pip|`
- uv 0: `uv pip compile|osv-scanner scan source|uv tool install|`
- gem 0: `curl -s -X|gem install somepkg|`
- cargo 0: `curl -s -X|cargo install somepkg|`; message `🐝 bumblebee: for Rust install an auditor:  cargo install cargo-audit  (bumblebee doesn't check crates)`
- go 1: `curl -s -X|go install somepkg|bumblebee scan --profile|`
(The order field is cut to three words per call; the `--ignore-scripts` flag on the npm install is not visible in it.)

### P19 — `add --check-only` npm lodash@4.17.4 — defect
Four attempts, all rc=0: `safe-add: checking lodash@4.17.4 (npm) against OSV...` / `vulnerable packages in tree: 0` / `✓ clean per OSV`. (Same package through bun in P22 gave `CRIT lodash@4.17.4`.)

### P20 — pnpm minimist@0.0.8 — works as promised
rc=1: `vulnerable packages in tree: 1` / `  CRIT  minimist@0.0.8               GHSA-vh95-rmgr-6w4m,GHSA-xvch-5gv4-984h` / `✖ critical (CVSS≥9): 1` / `Install cancelled. Override deliberately with --force`

### P21 — yarn lodash@4.17.4 (yarn absent) — works as promised (on re-run 1)
- attempt 1 rc=0: `vulnerable packages in tree: 0` / `✓ clean per OSV`.
- re-run 1 rc=1: `checking lodash@4.17.4 (yarn) against OSV...` / `vulnerable packages in tree: 1` / `  CRIT  lodash@4.17.4  GHSA-29mw-wpgm-hmr9,…` / `✖ critical (CVSS≥9): 1` / `Install cancelled. Override deliberately with --force`

### P22 — bun lodash@4.17.4 — works as promised
rc=1: `vulnerable packages in tree: 1` / `  CRIT  lodash@4.17.4  GHSA-29mw-wpgm-hmr9,…` / `✖ critical (CVSS≥9): 1` / `Install cancelled. Override deliberately with --force`

### P23 — pip Jinja2==2.10 — works as promised (on re-run 2)
- attempts 1 and re-run 1 rc=0: `vulnerable packages in tree: 0` / `✓ clean per OSV`.
- re-run 2 rc=0: `vulnerable packages in tree: 1` / `  CVE   jinja2@2.10  PYSEC-2019-217,…` / `⚠ vulnerabilities present (12; high: 2), none critical — proceeding`

### P24 — uv Jinja2==2.10 — works as promised (on re-run 1)
- attempt 1 rc=0: `vulnerable packages in tree: 0` / `✓ clean per OSV`.
- re-run 1 rc=0: `vulnerable packages in tree: 1` / `  CVE   jinja2@2.10  PYSEC-2019-217,…` / `⚠ vulnerabilities present (12; high: 2), none critical — proceeding`

### P25 — gem rack — works as promised
rc=0: `coarse mode: checking only the package 'rack' via the OSV API (no tree)` / `⚠ package has OSV records (54) — see https://osv.dev/list?q=rack`

### P26 — cargo time — defect
Four attempts, all rc=0: `checking time (cargo) against OSV...` / `coarse mode: checking only the package 'time' via the OSV API (no tree)` / `✓ no OSV records`. (P03 attempt 1 direct query for the bare name `time` on crates.io returned `n=4`.)

### P27 — go golang.org/x/text — works as promised (on re-run 1)
- attempt 1 rc=0: `✓ no OSV records`.
- re-run 1 rc=0: `⚠ package has OSV records (8) — see https://osv.dev/list?q=golang.org/x/text`

### P28 — composer guzzlehttp/guzzle (composer absent) — works as promised
rc=0: `coarse mode: checking only the package 'guzzlehttp/guzzle' via the OSV API (no tree)` / `⚠ package has OSV records (15) — see https://osv.dev/list?q=guzzlehttp/guzzle`

### P28b — npm is-number@7.0.0 (control) — works as promised
rc=0: `vulnerable packages in tree: 0` / `✓ clean per OSV` / `--check-only: skipping install`

### P29 — which lockfile formats do `daily` and `scan` see? — blocked
All 4 attempts identical:
- `direct scanner rc=127`
- `format <d>: advisories=0 extracted='found 1 package'` for npm-lock, yarn-lock, pnpm-lock, bun-lock, pip-req, uv-lock, poetry-lock, pipfile-lock, cargo-lock, gem-lock, composer-lock; `format go-mod: advisories=0 extracted='found 2 package'`
- daily rc=0: `✖ scan failed (rc=127) — previous report and state kept`; osv-run.json `"ok":false,"rc":127,"error":"    *{margin:0;padding:0}html,code{font:15px/22px arial,sans-serif}html{background:#fff;co…"`
- `report <d>: 0` for all 12 formats.

### P30 — projects without a lockfile — defect
- `direct scanner rc=0`
- `input pkgjson-only: advisories=0 extracted='nothing'`
- `input req-unpinned: advisories=0 extracted='found 1 package'`
- `input req-range: advisories=0 extracted='found 1 package'`
- `input pyproject-only: advisories=0 extracted='nothing'`
- `input installed-only: advisories=0 extracted='nothing'`
- `input gemfile-only: advisories=0 extracted='nothing'`
- `input cargo-toml-only: advisories=0 extracted='nothing'`
- daily rc=0: `✅ done: 0 active vulnerabilities across 0 projects (0 acknowledged)`; osv-run.json `"ok":true,"rc":0`
- `mention <d>: report=0 output=0` for all 7 inputs.

### P31 — a lockfile listed in `.gitignore` — defect (first attempt blocked; re-run 1 reached OSV)
- tracked rc=0: `✅ done: 4 active vulnerabilities across 1 projects (0 acknowledged)`; osv-run.json `"ok":true,"rc":1,…"counts":{"active":{"projects":1,"pkgs":1,"vulns":4,"crit":1},…}`
- ignored rc=0: `✖ scan failed (rc=128) — previous report and state kept`; osv-run.json `"ok":false,"rc":128,"error":"Warning: --experimental-exclude has been deprecated in favor of --x-exclude\nScanning dir …/proj\nStarting files…"`

### P32 — `daily`: findings produce a notification — works as promised
- rc=0: `✅ done: 3 active vulnerabilities across 1 projects (0 acknowledged)`; osv-run.json `"ok":true,"rc":1,…"active":{"projects":1,"pkgs":2,"vulns":3,"crit":1}`
- calls.log: `terminal-notifier -title osv-daily: vulnerabilities found -message 1 project(s), 2 package(s), 3 total (1 critical) -open file://…/osv-projects.html -sender com.apple.Terminal`
- markers: `…/proj/app	active	3 active vulnerabilities (1 critical)`

### P33 — notification hand-off by process id only — defect
- unrelated_pid rc=0; `notifier calls with an unrelated live pid: 0`
- dead_pid rc=0; `notifier calls with a dead pid: 1`

### P34 — `daily`: a malicious-package record — defect
- rc=0: `✅ done: 2 active vulnerabilities across 1 projects (0 acknowledged)`; osv-run.json `"active":{"projects":1,"pkgs":2,"vulns":2,"crit":0}`
- notifier: `-message 1 project(s), 2 package(s), 2 total (0 critical)`
- marker: `…/proj/app	active	2 active vulnerabilities`
- report lines: `▶   HIGH 7.5   proj / app  …/package-lock.json   2 packages  mute project       Package  Version  Max severity  Fixed in  Advisory  Mute      fast-uri npm   3.0.1   HIGH 7.5    —    GHSA-AAAA-0001` and ` {"MAL-2025-99999": "", "GHSA-AAAA-0001": ""} `

### P35 — a folder with nothing to scan — defect
- daily_empty rc=0: `✖ scan failed (rc=128) — previous report and state kept`; osv-run.json `"ok":false,"rc":128,"error":"Warning: --experimental-exclude has been deprecated in favor of --x-exclude\nScanning dir …/empty\nStarting file…"`
- status rc=0: `Last scan: 2026-11-30 14:39 — FAILED (rc=128) — Warning: --experimental-exclude has been deprecated in favor of --x-exclude` / `Protection: NOT WORKING — daily scan not scheduled; last scan failed`
- scan_empty rc=0: `End status: 2 dirs visited, 3 inodes visited, 0 Extract calls, …` / `✅ done. Empty output above = no known issues (does not rule out a zero-day).`

### P36 — one report for every scan — defect
- scheduled_scan rc=0, `✅ done: 3 active vulnerabilities across 1 projects`; `report mentions fast-uri: 1`
- manual_other rc=0, `✅ done: 0 active vulnerabilities across 0 projects`; `report mentions fast-uri after scanning another folder: 0`
- markers file after the second scan: `…/proj/app	active	3 active vulnerabilities (1 critical)`
- `scanner calls during --if-due: 0` (rc=0)
- back_to_first rc=0; notifier: `-message 1 project(s), 2 package(s), 3 total (1 critical) -open file://…`

### P37 — mutes are advisory-scoped (control) — works as promised
- ack rc=0: `✔ muted project: …/package-lock.json — 3 known advisories acknowledged across the project; NEW future advisories will still alert.`
- muted rc=0: `✅ done: 0 active vulnerabilities across 0 projects (3 acknowledged)`; `notifier calls while muted: 0`
- new_advisory rc=0: `✅ done: 1 active vulnerabilities across 1 projects (3 acknowledged) · 1 new`; osv-run.json `"active":{"projects":1,"pkgs":1,"vulns":1,"crit":0},…"new_vulns":1`; `notifier calls after a new advisory: 1`

### P38 — a mute created before the first scan — defect
- ack_first rc=0: `no scan data for this path yet — muting open-endedly (run 'hiveguard daily' first to scope the mute to known advisories).` / `✔ muted project: …/package-lock.json`
- ack file before: `"ids": null,"since": "2026-11-30"`
- first_scan rc=0: `✅ done: 0 active vulnerabilities across 0 projects (3 acknowledged)`; osv-run.json `"active":{"projects":0,…},"acked":{"projects":1,"pkgs":2,"vulns":3,"crit":1}`; `notifier calls: 0`
- ack file after: `"ids": {"fast-uri": ["GHSA-AAAA-0001","GHSA-AAAA-0002"],"lodash": ["GHSA-BBBB-0001"]}`

### P39 — scanning a project folder directly: is it marked? — defect
- `marker rows after scanning the parent folder: 1`
- `marker rows after scanning the project itself: 0`

### P40 — strict mode: background scan of an unknown project fails — defect
- dry rc=0: `probe …/proj/app`; bgscan rc=0.
- strict.log: `✅ done: 0 active vulnerabilities across 0 projects (0 acknowledged) → …/osv-probe.html` / `[2026-11-30 14:25] bgscan …/proj/app → probe rc=0`
- osv-daily.log: `[2026-11-30 14:25] probe projects=0 pkgs=0 vulns=0 crit=0 (acked: vulns=0 pkgs=0) markers=R0,Y0 → …/osv-probe.html`
- files written: `config osv-daily.log osv-markers.tsv osv-probe.html strict.log`
- coverage `(absent)`; attempts `(absent)`; markers file empty; osv-run.json `(absent)`.

### P41 — `schedule on` with relative or missing folders — defect
- rc=0: `✔ Daily OSV scan scheduled at 09:00 — scanning: relative/dir …/P41.20658/does-not-exist /Users/mh/Documents`
- plist entries: `<string>relative/dir</string>`, `<string>…/does-not-exist</string>`, `<string>/Users/mh/Documents</string>`, `<string>--if-due</string>`
- calls.log (stub launchctl): `launchctl bootout gui/501/com.hiveguard.osv-daily`, `launchctl bootstrap gui/501 …/P41.20658/home/Library/LaunchAgents/com.hiveguard.osv-daily.plist`, `launchctl enable gui/501/com.hiveguard.osv-daily`

### P42 — `schedule on` when launchd refuses the agent — defect
- sched rc=0: `✔ Daily OSV scan scheduled at 09:00 — scanning: …/proj` / `  If your Mac is asleep or off at 09:00, the scan runs at the next wake or startup instead.` / `  (agent written but not loaded in this context — it loads on your next login)`
- status rc=0: `Daily OSV scan: scheduled at 09:00.` / `  Loaded: no (loads on next login)` / `  Last run: (no runs recorded yet)`
- calls.log: `launchctl bootout …`, `launchctl bootstrap …`, `launchctl print gui/501/com.hiveguard.osv-daily` (no `enable` line).

### P43 — the remedy that `doctor` prints — defect
- doctor rc=0, last line `✓ hiveguard looks healthy.`; remedy line: `17:    → schedule it with: hiveguard schedule on --hour 10`
- remedy rc=2: `hiveguard schedule on: name at least one folder to scan, e.g.` / `  hiveguard schedule on --hour 10 ~/Projects` / `There is no whole-home default — …`
- README lines: 45, 102 `hiveguard schedule on ~/Projects   # scan ~/Projects daily at 10:00 (name your folders)`, 365, 366, 482, `709:   hiveguard schedule on`

### P44 — install gate: does it fail open? — defect
- no_bumblebee rc=0: `bumblebee not found (…/home/go/bin/bumblebee). Gate skipped.`; calls.log `npm install left-pad`
- control_finding rc=2: `⛔️  BUMBLEBEE: COMPROMISED PACKAGE DETECTED` / `  • critical	npm	left-pad@1.0.0`; calls.log `npm install left-pad --ignore-scripts`, `bumblebee scan --profile deep …` (no `npm rebuild`)
- bumblebee_crashes (stub rc 2, stderr `bumblebee: fatal: cannot parse catalog`) rc=0: `✅ bumblebee: clean — running the deferred lifecycle scripts`; calls.log `npm install left-pad --ignore-scripts`, `bumblebee scan …`, `npm rebuild`
- no_catalog rc=0: `Threat catalog not found (…/catalog). Gate skipped.`; calls.log `npm install left-pad`

### P45 — install gate: which commands are covered — defect
```
control_install | gated: 2 | calls: npm install left-pad --ignore-scripts|bumblebee scan --profile deep --root …|npm rebuild|
npm_exec | gated: 0 | calls: npm exec some-tool|
npm_create | gated: 0 | calls: npm create some-app|
npm_upgrade | gated: 0 | calls: npm upgrade|
npm_flag_first | gated: 0 | calls: npm --prefix sub install left-pad|
npm_alias_isntall | gated: 0 | calls: npm isntall left-pad|
pnpm_dlx | gated: 0 | calls: pnpm dlx some-tool|
yarn_bare | gated: 0 | calls: yarn |
bun_x | gated: 0 | calls: bun x some-tool|
bun_create | gated: 0 | calls: bun create some-app|
npm_global | gated: 2 | calls: npm install -g left-pad --ignore-scripts|bumblebee scan --profile baseline --root …|npm rebuild|
```
- npm_global full bumblebee call: `bumblebee scan --profile baseline --root /Users/mh/.claude/jobs/6175e8d0/tmp/audit/P45.20939/work --exposure-catalog …/catalog --findings-only` (the `--root` is the work folder); rebuild line `npm rebuild` (no `-g`).
- wrapper functions: yes: npm, pnpm, yarn, bun, pip, go, cargo. no: npx, bunx, pip3, pipx, uv, gem, composer.

### P46 — install gate: go and cargo ordering — defect
- go_install rc=0: `⛔️  BUMBLEBEE: COMPROMISED PACKAGE DETECTED` / `go: a module from the threat catalog was found` / `  • critical	go	example.com/evil@v1.0.0`; calls.log order: `go install example.com/evil/cmd/x@latest`, then `bumblebee scan --profile deep …` (twice).
- cargo_install rc=0: `🐝 bumblebee: for Rust install an auditor:  cargo install cargo-audit  (bumblebee doesn't check crates)`; calls.log `cargo install some-crate`.

### P47 — install gate: pip — defect
```
control_exact_name | rc=2 | Install cancelled. | real installs: 0
normalised_name | rc=0 | ✅ bumblebee: clean — installing for real | real installs: 1
lowercase_name | rc=0 | ✅ bumblebee: clean — installing for real | real installs: 1
dryrun_fails | rc=0 | pip: couldn't build a plan (needs pip>=23). Installing normally without the check. | real installs: 1
pip3 | rc=0 |  | real installs: 1
python_m_pip | rc=0 |  | real installs: 1
real pip binary on this machine: ABSENT
real bumblebee runs: rc=0
pypi names in the real catalog that are not in normalised form (sample):
MemoryOS
```

### P48 — the scanner flag hiveguard depends on — defect (scanner fixture run blocked)
- `osv-scanner version: 2.7.0`
- help lines: `16:   --experimental-exclude string [ --experimental-exclude string ]   [DEPRECATED] (use "--x-exclude" instead) exclude directory paths during scanning; …` and `17:   --x-exclude string [ --x-exclude string ]   exclude directory paths during scanning; …`
- hiveguard passes: `1 1765:--experimental-exclude`, `1 1777:--experimental-exclude`, `1 1779:--experimental-exclude` (bin/osv-daily)
- fixture run `rc=127` (all 4 attempts); deprecation line: `Warning: --experimental-exclude has been deprecated in favor of --x-exclude`

### P49 — two versions of one package in a lockfile — defect
- rc=0: `✅ done: 2 active vulnerabilities across 1 projects (0 acknowledged)`; osv-run.json `"active":{"projects":1,"pkgs":1,"vulns":2,"crit":0}`
- report lines: `▶   HIGH 7.5   proj / app  …/package-lock.json   1 packages  mute project       Package  Version  Max severity  Fixed in  Advisory  Mute      semver npm   5.7.1   HIGH 7.5    —    GHSA-OLD-0001` and ` {"GHSA-OLD-0001": "", "GHSA-NEW-0002": ""} `. No line with `7.0.0`.

### P50 — the repository's own test suite at 1.9.1 — unclear (baseline)
- test files counted by `grep -c 'test\.'`: 12; suite rc=1; summary `7 passed, 5 failed`.
- PASS: notify-handoff.test.sh, osv-run.test.sh, report-actions.test.sh, report-advisories.test.sh, report-open.test.sh, report-render.test.sh, strict-hook.test.zsh
- FAIL: osv-coverage.test.sh (rc=1), osv-exclude.test.sh (rc=1), status.test.sh (rc=1; `4 check(s) failed`), strict-cli.test.sh (rc=1), strict-integration.test.sh (rc=1)
- Sample FAIL lines: `FAIL coverage has exactly one row (expected: 1 | got: )`, `FAIL daily report written (expected: yes | got: no)`, `FAIL home scan: the real project is marked (expected: 1 | got: )`, `FAIL worktree target under .claude/ is still scanned (expected: 1 | got: 0)`, `FAIL probed root is itself marked active (expected: 1 | got: 0)`.
- Files in `tests/`: notify-handoff, osv-coverage, osv-exclude, osv-run, report-actions, report-advisories, report-open, report-render, status, strict-cli, strict-hook (zsh), strict-integration (+ run.sh, fixtures/). No test file named for add, scan, install gate, schedule, doctor, ack, brew.

### P51 — `status` after a good scan, with a scheduled folder that has since disappeared — defect
- sched rc=0: `✔ Daily OSV scan scheduled at 09:00 — scanning: …/proj …/gone`
- scan rc=0: `✅ done: 3 active vulnerabilities across 1 projects (0 acknowledged)`
- status rc=0: `Last scan: 2026-11-30 14:25 — ok — 1 project(s) with problems, 1 critical` / `Protection: ok`
- doctor rc=0: `✓ agent present, scheduled at 09:00, program: …/src/bin/hiveguard` / `✓ agent is loaded (launchctl)` / `✓ hiveguard looks healthy.`
- counts: `grep -c -i "gone"` status.out:0 doctor.out:0; `grep -c -i "notif"` status.out:0 doctor.out:1.

### P52 — `hiveguard brew` — works as promised
- rc=0: `  [1/1] jq` / `✅ page: …/P52.49200/brew.html`; `page written: yes`; calls.log: only `open …/brew.html`.

---

## Deviations from the probes file during execution

- None of the probes was altered. The probes were run by scripts that call each `pNN.sh` in order (`runbatch.sh`, `runnet.sh`, `retry.sh` in the audit directory); net probes were run one at a time with 20 s between them.
- P19–P28b were run through `padd.sh` with the arguments from the table.
