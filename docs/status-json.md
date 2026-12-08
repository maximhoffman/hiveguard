# `hiveguard status --json` — contract (schema 1)

Owner: hiveguard; consumed by the companion menu bar app (separate repo).

This file is the normative description of the document printed by
`hiveguard status --json` (`bin/status`). It changes in the **same commit** as
`bin/status`. The app repository never redefines the format — it links here.
Background and rationale: `docs/superpowers/specs/2026-10-07-menubar-app-design.md`
(section 2.5).

## Compatibility rule

- `schema` is an integer. **Additive** changes (a new key anywhere, a new value in
  an existing field) keep the number. **Breaking** changes (a key removed,
  renamed, retyped, or a change of meaning) bump it.
- The app declares the schema range it supports (initially exactly `1`). A
  document whose `schema` is missing or outside that range is **not** interpreted:
  the app shows yellow "unsupported status format" and tells the user which side
  to update. The app ignores keys it does not know.
- A hiveguard without the `status` subcommand is detected by the dispatcher's
  `unknown command: status` on stderr with exit 2 → yellow "hiveguard is too old".

## Invocation

- `hiveguard status --json` prints one compact JSON object on one line, exit 0.
- `hiveguard status` prints a short human summary derived from the same document
  (not a contract; not used by the app). Bad arguments exit 2.
- Read-only: it never writes a file, never prunes expired strict pauses (it only
  filters them out of the output), and calls `launchctl` with `print` only.
- Absent inputs are reported as `null` (or an empty array / `false`, as listed
  below) — a key is never missing.

## Fields

Types: `int` = JSON integer, `number` = JSON number, `epoch` = int Unix seconds.
"Nullable" means the value may be `null`; the key itself is always present.

| Path | Type | Nullable | Meaning |
|---|---|---|---|
| `schema` | int | no | Format version of this document; `1` here. See the compatibility rule. |
| `hiveguard` | object | no | The installed engine. |
| `hiveguard.version` | string | no | What `hiveguard version` prints, without the ` (brew)` suffix (e.g. `v1.6.0`, `v1.5.0-3-gabc1234`). Empty string if it could not be determined. |
| `hiveguard.method` | string | no | Install method: `git` \| `brew` \| `unknown`. |
| `now_epoch` | epoch | no | The clock `status` used for every time comparison below. |
| `scan` | object | no | The daily scan. |
| `scan.running` | bool | no | A scan is in progress: the scan pid file (`HIVEGUARD_SCAN_PID`, default `~/.hiveguard/osv-daily.pid`) exists and names a live process. |
| `scan.pid` | int | yes | That pid when `running`, else `null`. |
| `scan.last` | object | yes | Outcome of the last daily run that reached the scan step, from `osv-run.json` (`HIVEGUARD_RUN`). `null` when the file is absent or not a JSON object (no daily scan has completed yet). |
| `scan.last.ok` | bool | no | The scan produced results (scanner exit 0 or 1 and JSON output). |
| `scan.last.rc` | int | no | The scanner's exit code (`1` = vulnerabilities found, not an error). |
| `scan.last.error` | string | yes | When `ok` is false: the last lines of the scanner's stderr (newline-separated, progress lines removed); `null` otherwise or when there was no output. |
| `scan.last.started_epoch` | epoch | no | When the scanner started. |
| `scan.last.finished_epoch` | epoch | no | When the run finished and wrote its outcome. |
| `scan.last.stamp` | string | no | Human timestamp of the run, as in the report (`YYYY-MM-DD HH:MM`). |
| `scan.last.target` | string | no | The scanned folder(s), as `osv-daily` printed them. |
| `scan.last.counts` | object | yes | Verbatim the `counts` of `osv-last-scan.json`: `active` and `acked` blocks of `{projects, pkgs, vulns, crit}` (ints), plus `new_vulns` and `resolved_vulns` (ints). `null` when `ok` is false. |
| `scan.last.counts.active` | object | no | Unacknowledged findings: `{projects, pkgs, vulns, crit}`. |
| `scan.last.counts.acked` | object | no | Acknowledged findings, same shape as `active`. |
| `scan.last.counts.active.projects` | int | no | Projects with findings in that block (same for `acked.projects`). |
| `scan.last.counts.active.pkgs` | int | no | Affected packages in that block (same for `acked.pkgs`). |
| `scan.last.counts.active.vulns` | int | no | Advisory ids in that block (same for `acked.vulns`). |
| `scan.last.counts.active.crit` | int | no | Critical packages in that block (same for `acked.crit`). |
| `scan.last.counts.new_vulns` | int | no | Advisory ids new since the previous scan (the report's "new since last scan"). |
| `scan.last.counts.resolved_vulns` | int | no | Advisory ids gone since the previous scan. |
| `scan.last.vuln_db` | object | yes | Which OSV database answered the scan. `null` when `ok` is false. A run file written before this field (or with a damaged one) reads as `{"source":"online","local_copy_epoch":null}`. |
| `scan.last.vuln_db.source` | string | no | `online` (OSV's online API, the normal case) \| `local_copy`: the API refused this address or could not be reached, and the scan was checked against the local copy of the OSV database in `~/.hiveguard/osv-db` (`HIVEGUARD_OSV_DB`) instead. Advisories published after the copy's date are not covered: never present such a result as equal to an online one. |
| `scan.last.vuln_db.local_copy_epoch` | epoch | yes | When `source` is `local_copy`: the date of the oldest database file the scan used (one per ecosystem it needed); `null` for `online`. `hiveguard status` says "checked against a local copy of the OSV database from <date>". See "The 7-day rule" below: it is derived, not a field. |
| `manual_scan` | object | yes | The last manual check — the last `hiveguard scan` (`bin/deps-audit`) that reached the scanner — from `manual-scan.json` (`HIVEGUARD_MANUAL_SCAN`, default `~/.hiveguard/manual-scan.json`). `null` when the file is absent, not a JSON object, or a damaged record: a record with a missing or mistyped field reads as `manual_scan: null` (`scope` must be `project` or `global`; `target` and `stamp` strings; `started_epoch`, `finished_epoch` and `rc` integers; `ok` a boolean). Only the fields below are passed on; other keys in the file are dropped. It is **not** the daily scan: it never fills `scan.last` and never counts for protection. |
| `manual_scan.scope` | string | no | `project` (one folder) or `global` (global installs: `npm -g`, uv tools). |
| `manual_scan.target` | string | no | The checked folder as an absolute path, or `global installs` for `--global`. |
| `manual_scan.started_epoch` | epoch | no | When the scanner started. |
| `manual_scan.finished_epoch` | epoch | no | When the check finished and wrote the file. |
| `manual_scan.stamp` | string | no | Human timestamp of the check (`YYYY-MM-DD HH:MM`), as `scan.last.stamp`. |
| `manual_scan.ok` | bool | no | Every scanner run gave an answer (exit 0, 1 or 128). |
| `manual_scan.rc` | int | no | The scanner's exit code: the first failing one, else `1` when any folder had vulnerabilities (not an error), else `0`, else `128` (no package sources). |
| `manual_scan.counts` | object | yes | What `hiveguard scan` counts — folders, not advisories (it shows the scanner's table as is). `null` when `ok` is false, or when the file's `counts` is not an object with integer `folders`, `with_findings` and `no_sources` (the rest of the record is still shown). |
| `manual_scan.counts.folders` | int | no | Folders the scanner checked (1 for a project; up to 2 for `--global`). |
| `manual_scan.counts.with_findings` | int | no | Of those, folders where the scanner reported vulnerabilities (exit 1). |
| `manual_scan.counts.no_sources` | int | no | Of those, folders with no package sources (exit 128). |
| `manual_scan.vuln_db` | object | yes | Same shape and meaning as `scan.last.vuln_db`: `local_copy` when any folder was checked against the local copy of the OSV database, with the oldest copy date used; `null` when `ok` is false; a record without it reads as `online`. |
| `manual_scan.vuln_db.source` | string | no | `online` \| `local_copy`, as `scan.last.vuln_db.source`. |
| `manual_scan.vuln_db.local_copy_epoch` | epoch | yes | As `scan.last.vuln_db.local_copy_epoch`. |
| `attention` | array of object | no | Findings that need the user: the run's `unseen` entries (new findings carried over until the report is opened) with each advisory id classified against the ack store (`HIVEGUARD_ACKS`, v1 or v2) by the same rule as the report — see "Ack rule". Entries with no open id are dropped. Sorted by severity rank descending — CRIT (≥ 9), HIGH (≥ 7), no score (`sev` 0 / unknown), MED (≥ 4), LOW — then `sev` descending, then `project`, then `pkg` (the report's order; since 1.8.1 — before, unscored entries came last). `[]` when there is no run. |
| `attention[].src` | string | no | The manifest/lockfile path the finding came from. |
| `attention[].root` | string | no | The project root the finding belongs to. |
| `attention[].project` | string | no | Display label for `root`: `$HOME/Projects/` stripped, else `$HOME` shown as `~`, else the path unchanged. |
| `attention[].pkg` | string | no | Package name. |
| `attention[].version` | string | no | Installed version. |
| `attention[].eco` | string | no | Ecosystem (`npm`, `PyPI`, …). |
| `attention[].sev` | number | no | Highest CVSS-style severity of the package fragment (0 when unknown). |
| `attention[].crit` | bool | no | `sev >= 9`. |
| `attention[].fix` | string | no | First fixed version, `""` when none is known. |
| `attention[].ids_open` | array of string | no | Advisory ids not covered by an ack (never empty). |
| `attention[].ids_acked` | array of string | no | Advisory ids of this entry already covered by an ack. |
| `attention[].anchor` | string | no | Report anchor of the package row, `f-<12 hex>`; pass to `hiveguard daily --open --at`. |
| `attention[].project_anchor` | string | no | Report anchor of the project card, `p-<12 hex>`. |
| `attention_ids` | int | no | Sum of `ids_open` lengths over `attention` — the red count. |
| `active` | array of object | no | Every active finding of the last successful run — the report's Active rows — from the run file's `active` entries, each advisory id classified against the ack store live, exactly like `attention` (same "Ack rule", same `project` label, same sort; entries with no open id are dropped). `[]` when there is no run, or the run file predates this field (a 1.6.0 run file has no `active`). Used by the companion app to validate report action links (`docs/report-links.md`). |
| `active[].*` | — | — | Same fields, types and meanings as `attention[].*` (`src`, `root`, `project`, `pkg`, `version`, `eco`, `sev`, `crit`, `fix`, `ids_open`, `ids_acked`, `anchor`, `project_anchor`). |
| `active_ids` | int | no | Sum of `ids_open` lengths over `active`. |
| `report` | object | no | The HTML report. |
| `report.path` | string | no | `~/.hiveguard/osv-projects.html` (absolute). |
| `report.exists` | bool | no | The report file exists. |
| `report.opened_epoch` | epoch | yes | When the report was last opened through hiveguard, from `HIVEGUARD_REPORT_OPENED` (default `~/.hiveguard/osv-report-opened`); `null` when absent or not an integer. |
| `schedule` | object | no | The scheduled daily scan (launchd agent `com.hiveguard.osv-daily`). |
| `schedule.configured` | bool | no | The agent's plist exists (`HIVEGUARD_SCHED_PLIST`, default `~/Library/LaunchAgents/com.hiveguard.osv-daily.plist`). |
| `schedule.loaded` | bool | no | `launchctl print gui/<uid>/com.hiveguard.osv-daily` succeeds. |
| `schedule.hour` | int | yes | Scheduled hour (0–23) from the plist; `null` when not configured. |
| `schedule.minute` | int | yes | Scheduled minute (0–59); `null` when not configured. |
| `schedule.folders` | array of string | no | The scheduled folders, XML-unescaped; `[]` when not configured. |
| `strict` | object | no | Strict mode (terminal-level guard). |
| `strict.enabled` | bool | no | `strict=1` in the config (`HIVEGUARD_CONFIG`). |
| `strict.hook_sourced` | bool | no | `~/.zshrc` sources `hiveguard-hook.zsh`. |
| `strict.hook_hint` | string | yes | When the hook is not sourced: the line to add, `source "<path to hiveguard-hook.zsh>"` (same resolution as `hiveguard strict`); `null` when sourced. |
| `strict.blocked` | array of object | no | Projects strict mode currently refuses: marker rows (`HIVEGUARD_MARKERS`) with status `active`. |
| `strict.blocked[].root` | string | no | Project root. |
| `strict.blocked[].summary` | string | no | The marker summary, e.g. `12 active vulnerabilities (1 critical)`. |
| `strict.blocked[].crit_pkgs` | int | no | Critical packages: `osv-run.json` `roots[root].crit_pkgs`, else parsed from the summary's `(N critical)`, else `0`. |
| `strict.paused` | array of object | no | Running pauses (`HIVEGUARD_PAUSES`): rows whose until-epoch is still in the future. Expired and malformed rows are omitted (the file is not rewritten). |
| `strict.paused[].root` | string | no | Paused project root. |
| `strict.paused[].until_epoch` | epoch | no | When the pause ends. |
| `shell_guard` | object | no | The shell guard (checks installs typed in the terminal) and the login shell's profile. Same rules as the installer and `doctor` (`bin/shell-wire.sh`). |
| `shell_guard.connected` | bool | no | A line in the profile files the login shell (`$SHELL`) reads, not commented out, sources `hiveguard-guard.sh` or its former name `bumblebee-guard.sh`, and that file exists. |
| `shell_guard.profile` | string | yes | When connected, the file with that line; otherwise the file the installer would write (`~/.zshrc`, `~/.bash_profile` …); `null` for a shell other than zsh or bash. |
| `update` | object | no | The update reminder: the installed release against the latest release the last lookup found (`bin/release-check show`; `status` itself never goes to the network). |
| `update.installed` | string | yes | Installed release, `X.Y.Z`: the Homebrew `VERSION` file, else the highest `vX.Y.Z` tag contained in the clone's HEAD, else `~/.hiveguard/installed-version`; `null` when unknown. |
| `update.latest` | string | yes | The latest release (`X.Y.Z`, no pre-releases) from `~/.hiveguard/latest-release` (`HIVEGUARD_LATEST_RELEASE`), written by the daily scan and `hiveguard scan` at most once per 24 h; `null` when never checked or the record is malformed. |
| `update.checked_epoch` | epoch | yes | When that lookup succeeded; `null` with `latest`. |
| `update.available` | bool | no | `latest` is strictly newer than `installed` and the record is at most 30 days old: the terminal line and the `doctor` note show (the reminder setting `update_reminder` only silences the terminal line). |
| `app` | object | no | The companion menu bar app. |
| `app.running` | bool | no | The app pid file (`HIVEGUARD_APP_PID`, default `~/.hiveguard/menubar.pid`) names a live process. |

### The 7-day rule

The JSON carries no protection verdict; `hiveguard status` derives one in its
text output, and a consumer that shows protection should derive the same:
protection is **not working** when `scan.last.ok` is true,
`scan.last.vuln_db.source` is `local_copy` and
`now_epoch - scan.last.vuln_db.local_copy_epoch > 604800` (more than 7 days:
a week of advisories is missing). The CLI applies it to the daily scan only;
`manual_scan.vuln_db` is shown (date and age) but does not change the verdict.
Such a daily scan is also not recorded as strict-mode coverage, so strict mode
treats those folders as not recently scanned.

### Ack rule

For an `unseen` entry `(src, pkg, ids)`, an id is acked iff

- `acks.projects[src]` exists and (its `ids` is `null`, or `ids[pkg]` contains the id), or
- `acks.packages[src][pkg]` exists and (its `ids` is `null`, or `ids` contains the id).

A v1 store (arrays) reads as v2 with every entry open-ended (`ids: null`). A
missing or unreadable store acks nothing. Acks apply live: `hiveguard ack …` is
reflected by the next `status` call, no rescan needed.

### Example

```json
{"schema":1,"hiveguard":{"version":"v1.6.0","method":"git"},"now_epoch":1791400000,
 "scan":{"running":false,"pid":null,"last":{"ok":true,"rc":1,"error":null,"started_epoch":1791392770,
   "finished_epoch":1791392800,"stamp":"2026-10-07 10:00","target":"/Users/mh/Projects",
   "counts":{"active":{"projects":1,"pkgs":2,"vulns":4,"crit":1},"acked":{"projects":0,"pkgs":0,"vulns":0,"crit":0},
             "new_vulns":4,"resolved_vulns":0},"vuln_db":{"source":"online","local_copy_epoch":null}}},
 "manual_scan":{"scope":"project","target":"/Users/mh/Projects/x/app","started_epoch":1791399000,
   "finished_epoch":1791399012,"stamp":"2026-10-07 11:50","ok":true,"rc":1,
   "counts":{"folders":1,"with_findings":1,"no_sources":0},"vuln_db":{"source":"online","local_copy_epoch":null}},
 "attention":[{"src":"/Users/mh/Projects/x/app/package-lock.json","root":"/Users/mh/Projects/x/app","project":"x/app",
   "pkg":"lodash","version":"4.17.20","eco":"npm","sev":9.1,"crit":true,"fix":"4.17.21",
   "ids_open":["GHSA-…"],"ids_acked":[],"anchor":"f-3f2a9c1d0b7e","project_anchor":"p-9a1b2c3d4e5f"}],
 "attention_ids":1,
 "active":[{"src":"/Users/mh/Projects/x/app/package-lock.json","root":"/Users/mh/Projects/x/app","project":"x/app",
   "pkg":"lodash","version":"4.17.20","eco":"npm","sev":9.1,"crit":true,"fix":"4.17.21",
   "ids_open":["GHSA-…"],"ids_acked":[],"anchor":"f-3f2a9c1d0b7e","project_anchor":"p-9a1b2c3d4e5f"}],
 "active_ids":1,
 "report":{"path":"/Users/mh/.hiveguard/osv-projects.html","exists":true,"opened_epoch":null},
 "schedule":{"configured":true,"loaded":true,"hour":10,"minute":0,"folders":["/Users/mh/Projects"]},
 "strict":{"enabled":true,"hook_sourced":true,"hook_hint":null,
   "blocked":[{"root":"/Users/mh/Projects/x/app","summary":"4 active vulnerabilities (1 critical)","crit_pkgs":1}],
   "paused":[]},
 "shell_guard":{"connected":true,"profile":"/Users/mh/.zshrc"},
 "update":{"installed":"1.11.0","latest":"1.12.0","checked_epoch":1796630400,"available":true},
 "app":{"running":true}}
```

## Schema history

| Schema | Date | Change |
|---|---|---|
| 1 | 2026-10 | initial |
| 1 | 2026-10 | additive: `active[]`, `active_ids` — report action links (same schema per the compatibility rule) |
| 1 | 2026-12 | additive: `shell_guard` (`connected`, `profile`) — is the shell guard connected to the shell profile |
| 1 | 2026-12 | additive: `update` (`installed`, `latest`, `checked_epoch`, `available`) — the update reminder |
| 1 | 2026-12 | additive: `manual_scan` (`scope`, `target`, `started_epoch`, `finished_epoch`, `stamp`, `ok`, `rc`, `counts`) — the last `hiveguard scan`, shown apart from the daily scan |
| 1 | 2026-12 | additive: `vuln_db` (`source`, `local_copy_epoch`) in the daily scan and the last manual check — a scan checked against the local copy of the OSV database when the online API could not be used |
