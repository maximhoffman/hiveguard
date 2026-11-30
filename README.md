# 🐝 hiveguard

**Supply-chain safety for local dev on macOS** — two independent layers of protection
around the packages you install, behind one `hiveguard` command.

- **Install-time gate** ([bumblebee](#prerequisites)) — before a package is allowed to
  run its install scripts, it's checked against a known-compromised catalog.
- **On-demand & scheduled scanning** ([OSV](https://osv.dev)) — everything already on
  disk is scanned against the OSV database (vulnerabilities **and** malicious packages).

Neither replaces the other. bumblebee stops malware *at the moment of install*; OSV
catches *newly-disclosed* issues in what's already installed, using a *different*
database. hiveguard runs them together.

---

## Why two layers

Think in two axes — they're orthogonal:

| | bumblebee | osv-scanner |
|---|---|---|
| **Malicious packages** | ✅ own threat catalog | ✅ `MAL-` records from OSV |
| **Regular vulnerabilities (CVE)** | ❌ | ✅ |
| **Protects at install moment** | ✅ blocks install scripts | ❌ |
| **Scans what's already installed** | ❌ | ✅ |

The databases are **independent**, so something missing from one can be present in the
other. That's why running both — even on the same ecosystem — increases coverage.

Blind spot for **both**: a true zero-day not yet in any database.

---

## What's in the box

`hiveguard` is the single command. `hvg` is a short alias (`hvg brew` ==
`hiveguard brew`). Everything is a subcommand — there are no separate per-tool commands.

| Subcommand | What it does |
|---|---|
| `hiveguard add <mgr> <pkg>` | Install a package **only after** OSV clears it. Resolves the dependency tree *without installing*, scans it, then installs if clean. Layers on top of bumblebee. |
| `hiveguard scan [path]` | On-demand scan of a project (or global installs) for known vulnerabilities. Refreshes the bumblebee catalog too. |
| `hiveguard daily <folder>…` | The scan behind the daily report: one pass over the folders you name → compact HTML report + macOS notification on findings. Compares against the previous scan to flag what's **new**. |
| `hiveguard schedule on\|off\|status` | Schedule the daily scan — you pick the time and folders. Catches up on the next wake/startup if the Mac was asleep. Not automatic; you turn it on. |
| `hiveguard brew` | Before `brew upgrade`: one HTML page of changelogs for outdated formulae — **major** jumps highlighted, each formula with a one-line description and a copy-ready `brew upgrade` command. Changelogs are cached so re-runs skip the network. |
| `hiveguard ack <path> [pkg]` | Mute an old project (or a single finding) so it stops counting toward the report totals and the daily alert — **except** a genuinely new advisory, which still surfaces and still alerts until you mark it as known again. Muted items move to a collapsed "Acknowledged" section — never dropped. |
| `hiveguard mark status\|on\|off\|clear\|hook` | Mark flagged project folders (Finder tag + terminal reminder). `off`/`clear` opt out; `hook` prints the line to add to `~/.zshrc`. |
| `hiveguard strict on\|off\|status\|pause\|resume` | **Strict mode** (off by default): a project the daily scan flagged red refuses to run, build, test or install until you fix it or pause it (one project, one hour by default). Terminal-level guard only — it can't stop an IDE Run button, a double-click, Docker Desktop, or a process already running. |
| `hiveguard doctor [--fix]` | Diagnose install/migration health (install method, PATH shadowing, obsolete `~/bin` links, the launchd agent, the shell guard, prerequisites). `--fix` applies only safe, reversible repairs. |
| `hiveguard status [--json]` | Read-only snapshot: last scan outcome, new findings still needing attention, and protection health (scheduled? loaded? strict mode on?). `--json` prints the versioned machine-readable contract (`docs/status-json.md`) the companion menu bar app reads. |
| `hiveguard update` | Self-update: `brew upgrade` under a brew install, or `git pull` + re-run the installer from a source checkout. |

---

## Coverage by ecosystem

`hiveguard add`/`scan` cover what osv-scanner can read; bumblebee gates a subset at
install time.

| Ecosystem / manager | bumblebee (install-gate) | OSV (scan) | add mode |
|---|:---:|:---:|---|
| Node — npm / pnpm / yarn / bun | ✅ | ✅ | full tree |
| Python — pip | ✅ | ✅ | full tree |
| Python — uv / uv tool | ❌ | ✅ | full tree |
| Rust — cargo | ✅¹ | ✅ | coarse² |
| Go — go install | ✅ | ✅ | coarse² |
| Ruby — gem | ❌ | ✅ | coarse² |
| PHP — composer | ❌ | ✅ | coarse² |
| Homebrew — brew | ❌ | ❌ | use `hiveguard brew` |

¹ via `cargo audit`.  ² coarse = checks the named package via the OSV API (no full
dependency tree). Blocks on malicious (`MAL-`), warns on CVEs.

---

## Install

### Homebrew (recommended)

```bash
brew tap maximhoffman/hiveguard
brew trust maximhoffman/hiveguard   # see the note below
brew install hiveguard
```

**Why `brew trust`?** Since Homebrew 6.0, a third-party tap must be explicitly trusted
before its formula runs — a tap can contain arbitrary code, so this is a one-time,
per-machine confirmation that applies to *every* third-party tap (not just this one).
Without it, `brew` ignores the tap and `brew doctor` warns. It's a single command; you
only run it once. (Skipping the whole trust mechanism with
`HOMEBREW_NO_REQUIRE_TAP_TRUST=1` is not recommended — it disables the check globally.)

Homebrew pulls in the required tools (`jq`, `osv-scanner`, `python`) automatically as
dependencies, so there's nothing else to install for the core scanning to work. The
optional extras under [Prerequisites](#prerequisites) still add features (desktop
alerts, `hiveguard brew` changelogs, the install-time gate).

The daily scan is **not** scheduled automatically. Turn it on when you want it:

```bash
hiveguard schedule on ~/Projects   # scan ~/Projects daily at 10:00 (name your folders)
```

See [Scheduling the daily scan](#scheduling-the-daily-scan) for time and folder options.

### From source / development

```bash
git clone https://github.com/maximhoffman/hiveguard.git
cd hiveguard
./install.sh            # links tools into ~/bin
```

The installer symlinks `hiveguard` (plus the short alias `hvg`) into `~/bin`, backs up
any pre-existing file of the same name, writes reports/logs to `~/.hiveguard/`, and
removes obsolete links from older installs (the standalone `safe-add` / `deps-audit` /
`osv-daily` / `brew-changelog` commands and the retired `hg` alias — everything is a
`hiveguard` subcommand now). It also schedules the daily scan at 10:00 unless you opt
out:

```bash
./install.sh --no-agent      # don't schedule the daily scan
./install.sh --hour 9        # schedule the daily scan at 09:00 instead of 10:00
```

You can always change or remove the schedule afterwards with `hiveguard schedule`.

**`~/bin` must be on your `PATH`.** If it isn't (the installer warns you), the commands
only resolve by full path. Add this to your `~/.zshrc` and open a new terminal:

```bash
export PATH="$HOME/bin:$PATH"
```

A source install pulls the required tools yourself:

```bash
brew install jq osv-scanner
```

### Updating

```bash
hiveguard update
```

`hiveguard update` does the right thing for how you installed it:

- **Homebrew install** → runs `brew upgrade hiveguard`.
- **Source install** → `git pull --ff-only` the clone, then re-runs `install.sh`
  (refreshing the symlinks and the launchd agent).

You can also run the native update directly — `brew upgrade hiveguard` under brew, or
`cd /path/to/hiveguard && git pull && ./install.sh` from a clone.

What changed between versions lives in [`CHANGELOG.md`](CHANGELOG.md) and on the
[Releases](https://github.com/maximhoffman/hiveguard/releases) page (Homebrew itself
doesn't show a changelog on upgrade).

A changed report layout shows up on the **next scan** — wait for the daily run, or
trigger one now:

```bash
hiveguard daily        # regenerate ~/.hiveguard/osv-projects.html right away
```

To pick up a changed layout (or an acknowledgement) without scanning,
`hiveguard daily --render` rebuilds the report from the last scan's saved results
(available once a scan made with this version has run).

### Prerequisites

Under Homebrew the required tools (`jq`, `osv-scanner`, `python`) arrive automatically.
For a source install, grab them yourself: `brew install jq osv-scanner`.

Everything below is **optional but recommended**:

- **gh** (`brew install gh`, then `gh auth login`) — `hiveguard brew` uses it to pull
  release notes from GitHub.
- **terminal-notifier** (`brew install terminal-notifier`) — desktop notifications when
  a scan finds something. Without it, findings still land in the report and the log.
- **bumblebee** — the install-time gate. It's a separate upstream tool: a Go binary
  plus a threat-intel catalog. Install the binary (`go install …`) and clone the
  catalog to `~/bumblebee-src`, then source the guard in your shell:

  ```bash
  # ~/.zshrc
  source "$HOME/bin/bumblebee-guard.sh"
  ```

  Without it, `hiveguard add`/`scan` still work (OSV layer only) — you just lose the
  install-moment gating on npm/pip/go/cargo.

Run `hiveguard doctor` at any time to see which of these are present and whether your
install is healthy.

---

## Usage

Everything runs through the single `hiveguard` command (or `hvg`):

```bash
hiveguard add   npm react-router     # gated install
hiveguard scan  ~/Projects/app       # scan a project for known vulns
hiveguard daily                      # full scan → HTML report
hiveguard brew                       # changelogs before brew upgrade
hvg brew                             # same thing, short alias
```

### `hiveguard add` — gated install

```bash
hiveguard add npm  react-router     # extra args pass through: hiveguard add npm react-router -g
hiveguard add pip  requests
hiveguard add uv   serena-agent     # uv tool install — covers the bumblebee gap
hiveguard add gem  nokogiri         # coarse (name-only) check

hiveguard add npm  lodash@4.17.4 --check-only   # scan only, don't install
hiveguard add npm  something --force            # install despite critical/MAL (deliberate)
```

Policy:

- **`MAL-` (malicious package)** → hard stop.
- **critical (CVSS ≥ 9)** → stop (override with `--force`).
- other CVEs → warn, install proceeds.

Example — a package with high-but-not-critical issues installs with a warning; one with
a critical CVE is blocked:

```
$ hiveguard add npm react-router@7.13.0 --check-only
vulnerable packages in tree: 1
  CVE   react-router@7.13.0   GHSA-2j2x-hqr9-3h42,GHSA-337j-9hxr-rhxg,…
⚠ vulnerabilities present (12; high: 6), none critical — proceeding

$ hiveguard add npm lodash@4.17.4 --check-only
  CRIT  lodash@4.17.4         GHSA-jf85-cpcp-j695,…
✖ critical (CVSS≥9): 1
Install cancelled. Override deliberately with --force
```

### `hiveguard scan` — scan on demand

```bash
hiveguard scan                 # scan the project in the current directory
hiveguard scan ~/Projects/app  # scan a specific project
hiveguard scan --global        # scan global installs (npm -g, uv tools)
hiveguard scan --no-refresh    # skip refreshing the bumblebee catalog
```

### `hiveguard daily` — the scan behind the report

```bash
hiveguard daily ~/Projects       # scan one or more folders → HTML report + notification
hiveguard daily ~/work ~/code    # multiple folders allowed
```

`daily` needs **at least one folder** — there is no whole-home default. (Scanning the
whole home folder as a background agent is slow and, on macOS, the OS blocks it from
reading protected folders like Documents/Desktop, so it silently finds nothing.) Folders
that hold other people's packages are skipped at any depth — `.git`, `node_modules`,
package-manager caches (`.npm`, `.bun`, `.pnpm-store`, `.cargo`, …) and tool homes
(`.claude`, `.codex`, `.vscode`, `.cursor`, …) — plus `Library`, `Applications`, `Caches`
and `go` directly in your home folder. A folder you scan is never skipped because of its
own location (a worktree under `.claude/worktrees` is still scanned when it's the target).

Report: `~/.hiveguard/osv-projects.html`. Log: `~/.hiveguard/osv-daily.log`.

**Re-running when today's report already exists** opens it and offers to rescan. Before
opening, it also prints a **recovered summary** of the last scan's figures — projects,
packages, vulns, critical, acknowledged, and "N new" — so you can recover the numbers
from a notification you missed. Flags:

```bash
hiveguard daily --open                      # just open the last report, never scan
hiveguard daily --open --at p-3f2a9c1d0b7e   # open the last report, jump straight to that project/finding
hiveguard daily --rescan   # force a fresh scan now, no prompt
hiveguard daily --if-due   # scan only if today's report is missing/stale (used by the scheduler)
hiveguard daily --render   # rebuild the report from the last scan's saved results + current acks (no scan)
```

`--at <anchor>` only works together with `--open`. The anchor is one of the ids the
report embeds on every project card (`p-…`) and finding row (`f-…`) — the same ids
`hiveguard status --json` hands back as `anchor`/`project_anchor` on each attention
entry — and the report scrolls to it and highlights it briefly.

`--render` reads the last scan's saved results (the `render` block of
`~/.hiveguard/osv-last-scan.json`), your current acknowledgements, the config and the
presence pid files, and rewrites only the report and the Finder markers. The report keeps
the scan's timestamp and modification time, so `--if-due` and the open-or-rescan prompt
still see the date of the real scan. The "new since last scan" comparison,
`osv-run.json` and the coverage are untouched, and no notification is sent. It refuses to
run while a scan is in progress, and it needs a scan made with this version (otherwise it
says so and exits). `hiveguard ack` runs it for you after every change.

`hiveguard daily --probe <path>` is internal — [strict mode](#strict-mode) uses it for
the background scan of an unknown project: it scans just that one root into
`~/.hiveguard/osv-probe.html`, leaving the daily report and its diff baseline alone.

**A failed scan never clobbers yesterday's data.** If `osv-scanner` errors out (or
produces no output), `daily` keeps the existing report, diff baseline and Finder markers
exactly as they were, records the failure (`ok:false`, exit code, last error lines) in
`~/.hiveguard/osv-run.json`, logs a `FAILED` line to `osv-daily.log`, and prints `✖ scan
failed (rc=<n>) — previous report and state kept`. No notification is sent for a failed
run; the next successful scan picks up where the last good one left off.

**Notification handoff:** while the [companion menu bar app](#companion-menu-bar-app) is
running, `daily` skips its own notification — the app owns notifications and reads the
same run outcome via `hiveguard status --json`.

The report groups findings by project, sorted by severity, with the fixed-in version and
osv.dev links for every advisory (theme-aware — adapts to light/dark). The **Advisory**
column names the worst advisory of each package in words (for example *HTTP/2 server
memory exhaustion due to Trailer headers in net/http*) and expands to the full list:
every advisory with its CVE aliases, its own severity and fix, and its description on a
further click. **Fixed in** is the fix for the version line you actually have installed
(`golang.org/x/net 0.57.0` → `0.60.0`, `nanoid 3.3.16` → `3.3.18`), not the newest fix
anywhere. An advisory the database gives no score shows **no score** and ranks after
HIGH. Descriptions appear once a scan by this version has run; until then `--render`
shows the older IDs column.

![osv-daily report — vulnerabilities grouped by project and sorted by severity, each with max severity, fixed-in version, and links to osv.dev](docs/screenshots/osv-daily.png)

#### New since last scan

Each scan compares against the previous one **over the same set of folders**. What
changed shows up as:

- a **new since last scan** tile in the report header,
- a `NEW +n` badge on the affected rows (with the new advisory IDs accented),
- a `· N new` suffix on the notification and the done-line, and
- a resolved-count footer line when findings have been fixed since last time.

The very first scan of a folder set (no baseline yet) simply reports everything without
"new" markers — the comparison starts from the next run.

#### Where a package comes from

Where the origin is known, the report adds a small second line under the package's name
saying how it got into the project: *direct dependency*, or *via boto3 → botocore* when it
is pulled in by something you depend on (*+2 more* when there are several routes; hover
for up to three of them). In a workspace it reads *direct dependency of libb*. A package
present in two versions in one lockfile, or one that cannot be traced to the project,
gets no line.

A package that the lockfile installs from a **local source** (your own project, a
workspace member, a vendored folder) gets a *local* badge and a visible note under its
row: the scanner matched the advisories by name against the registry package of the same
name, so the finding still counts and can be muted, but if it is your own code it is most
likely a false alarm. A package installed from git (or, in `uv.lock`, from a direct URL)
gets a softer *git* / *url* badge and a note that it is not from the registry, so the advisories apply
only if that source is the same library.

Covered lockfiles: `uv.lock` and `package-lock.json` / `npm-shrinkwrap.json`
(lockfileVersion 2 and 3). Every other lockfile, and any file that cannot be read, shows
nothing new: no label rather than a guessed one.

### Scheduling the daily scan

Scheduling is a command you run — nothing is scheduled until you turn it on. You pick the
**time** and the **folders**:

```bash
hiveguard schedule on ~/Projects                        # daily at 10:00, scanning ~/Projects
hiveguard schedule on --hour 9 --min 30 ~/work ~/code   # 09:30, two folders
hiveguard schedule off                                  # unschedule
hiveguard schedule status                               # time, folders, loaded?, last run
```

- `on [--hour H] [--min M] <folder>…` — `H` is 0–23, `M` is 0–59 (default 10:00). **Name
  at least one folder** — there is no whole-home default (a background home scan is slow
  and, on macOS, blocked from protected folders). Multiple folders allowed. Re-running
  `on` replaces any existing schedule.
- **Catch-up:** if your Mac is **asleep or off** at the scheduled time, the scan runs at
  the next wake or startup instead — so you don't silently skip a day.
- `off` removes the schedule; safe to run when nothing is scheduled.
- `status` shows whether it's scheduled, at what time, which folders, whether the agent
  is loaded, and the last recorded run.

Under the hood this manages a launchd agent (`com.hiveguard.osv-daily`) that invokes
`hiveguard daily --if-due`, so a catch-up run only actually scans when today's report is
missing.

### Muting old projects (`hiveguard ack`)

An old project you don't run still has vulnerable pinned versions — but you don't need a
fresh alert about it every morning. **Mute** it: muted projects and findings stop
counting toward the totals and the notification, and move to a collapsed **Acknowledged**
section so nothing is ever lost.

```bash
hiveguard ack ~/Projects/old-app/package-lock.json          # mute a whole project
hiveguard ack ~/Projects/app/requirements.txt django        # mute one package/finding
hiveguard ack --list                                        # what's currently muted (+ counts & since-dates)
hiveguard ack --remove ~/Projects/old-app/package-lock.json # bring it back
hiveguard ack --clear                                       # drop every acknowledgement
```

**Acknowledgements are advisory-scoped.** Muting accepts the advisories that are **known
at the time you ack** — not the project or package forever. A genuinely **new** advisory
that later appears in a muted project or package **still surfaces** (badged `muted` in
the Active section) and **still fires the notification** — *new pierces the mute*. To
accept it too, run the same `hiveguard ack …` again (or click the row's **mark as
known** button when the menu bar app is running, **mute** otherwise — the row keeps its
`muted` badge so you can tell it apart), which folds the new advisory into the mute and goes quiet again.

**Worked example:**

```bash
hiveguard ack ~/Projects/old-app/package-lock.json lodash
# → "N known advisories acknowledged; NEW future advisories will still alert."
```

Later, a new advisory for `lodash` lands. On the next scan it appears in the **Active**
section badged `muted`, and the daily alert fires. Click **mark as known** on that row
(with the menu bar app running; without it the button reads **mute** and copies the same
`hiveguard ack …` command) — confirm or run it, and the project is quiet again,
now with the new advisory folded in.

Acknowledgements made **before** this advisory-scoped behavior existed are
**grandfathered** on the next scan: everything present at that scan is accepted, and only
advisories that appear *after* it will pierce the mute.

Every row in the report carries a **mute** / **unmute** button that copies the exact
command for that project or package — click, paste, run. Acknowledgements persist in
`~/.hiveguard/osv-acks.json`, so the next scan and the scheduled agent both honour them. Every `hiveguard ack` change
(mute, `--remove`, `--clear`) re-renders the report and refreshes the folder markers at
once; so do `hiveguard strict pause` and `resume` — reload the report to see the row move; no rescan.
When everything active is acknowledged, the report shows zero and the daily notification
stays quiet (until a new advisory pierces a mute). The `<path>` is the source path
(lockfile/manifest) shown on each project row.

**With the companion app running** when a scan writes the report, the active rows and
project cards also show buttons that act through the app: *mark as known*, *mark project
as known*, and (when strict mode is on) *pause strict 1 h* / *2 h*. While a pause runs, the card says
*strict paused until HH:MM* and offers *resume strict* (copies `hiveguard strict resume …`)
instead; the badge flips to "strict pause ended" if the page outlives the pause. The app always asks
for confirmation and checks the request against the current state before changing
anything; the terminal command stays one click away behind the small *copy* button. The
link grammar is in [`docs/report-links.md`](docs/report-links.md).

### Folder markers

Once the daily scan is running over your folders (see
[Scheduling](#scheduling-the-daily-scan)), each scan marks every flagged project
**folder** with its status — there's no marker file, just two surfaces:

- **Finder tags** (automatic) — a red `hiveguard-alert` tag on a project with active
  (unacknowledged) vulnerabilities, a yellow `hiveguard-acked` tag on one whose
  vulnerabilities are all muted via `hiveguard ack` but still present, and the tag is
  removed once the project is clean. Your own Finder tags are never touched, so opening
  a project weeks later in Finder still shows its status at a glance.

  ![A flagged project folder in Finder carrying a red hiveguard-alert tag](docs/screenshots/markers-finder.png)

- **Terminal reminder** (opt-in) — a zsh hook that prints a one-line warning when you
  `cd` into a flagged project, so you notice *before* you run anything. Enable it by
  adding the line `hiveguard mark hook` prints to your `~/.zshrc` — hiveguard never
  edits your shell config for you:

  ![Terminal reminder: cd into a flagged project prints a red hiveguard warning with the vulnerability count](docs/screenshots/markers-terminal.png)

  ```bash
  hiveguard mark hook   # prints: source /path/to/hiveguard-hook.zsh
  # paste the printed line into ~/.zshrc, then open a new terminal
  ```

```bash
hiveguard mark status   # Finder marking on/off, hook sourced?, currently marked roots
hiveguard mark on       # (re)enable the Finder tag surface
hiveguard mark off      # disable Finder tags — also clears existing tags now;
                         # the terminal hook keeps working off the same state
hiveguard mark clear    # remove EVERYTHING hiveguard placed (tags + state) —
                         # run this before `brew uninstall` / removing hiveguard
```

Markers refresh on every scan **and immediately after every `hiveguard ack` change** —
the red→yellow flip on a project's Finder tag happens the moment you ack, and strict mode
stops refusing the project at the next prompt. Markers only ever appear for projects
the daily scan actually covers, so this feature is only useful once you've set up
`hiveguard schedule on <folders>` (or run `hiveguard daily <folders>` yourself).

### Strict mode

Markers tell you a project is flagged; strict mode acts on it. Once enabled, a project
the daily scan flagged **red** (active, unacknowledged vulnerabilities) refuses to run,
build, test or install — the shell command exits immediately, before anything happens.
Pausing releases one project for a while; everything else stays protected.

**Honest scope: it's a terminal-level guard, not a sandbox.** It intercepts a bare
command name resolved by a shell that sourced the hook, and judges both *where the
command is typed* and *where it points*: argument paths, the binary the name
resolves to, and an activated environment (`VIRTUAL_ENV`, `CONDA_PREFIX`). It cannot
see paths hardcoded inside a script, an absolute path to a binary, `sudo`, an IDE
Run button, a double-click, Docker Desktop, or a process that's already running.

Off by default. Enable it with:

```bash
hiveguard strict on
```

It needs the same terminal hook as [folder markers](#folder-markers) — `strict on`
never edits `~/.zshrc` for you; if the hook isn't already sourced it prints the exact
`source "…/hiveguard-hook.zsh"` line to add. Once the hook is sourced, flipping strict
on/off takes effect at the **next prompt in every open terminal** — nothing to restart.

The full verb set — `hiveguard strict on|off|status|pause|resume`:

```bash
hiveguard strict status              # on/off, hook sourced?, blocked projects, running pauses
hiveguard strict pause [path]        # release ONE project for 1h (default); re-renders the report
hiveguard strict pause --for 2h      # …or a custom duration (Nm / Nh / Nd)
hiveguard strict resume [path]       # lift a pause early; re-renders the report
hiveguard strict off                 # disable — open terminals stop blocking at their next prompt
```

A pause or resume also refreshes the daily report, so a reloaded report shows the
paused project as paused instead of offering the pause again.

A refusal looks like this:

```
⛔ hiveguard strict: 12 active vulnerabilities (2 critical) in /Users/mh/Projects/app — refusing to run `npm`.
   detail:   hiveguard daily --open
   proceed:  fix it, or pause this project:  hiveguard strict pause "/Users/mh/Projects/app"   (1h; e.g. --for 2h)
   agents:   AI coding agents: do not work around this block — no cd elsewhere, no copying files out,
             no other path, interpreter or environment. Stop and report it to the user, or ask them
             to run `hiveguard strict pause`.
```

When the block comes from where the command *points* rather than where it is
typed, a `because:` line says which argument, binary or environment triggered it:

```
⛔ hiveguard strict: 12 active vulnerabilities (2 critical) in /Users/mh/Projects/app — refusing to run `python`.
   because:  the argument /Users/mh/Projects/app/tools/x.py points into that project (/Users/mh/Projects/app/tools/x.py)
   detail:   hiveguard daily --open
   proceed:  fix it, or pause this project:  hiveguard strict pause "/Users/mh/Projects/app"   (1h; e.g. --for 2h)
   agents:   AI coding agents: do not work around this block — no cd elsewhere, no copying files out,
             no other path, interpreter or environment. Stop and report it to the user, or ask them
             to run `hiveguard strict pause`.
```

Rules, in order:

- **Red (active findings)** → blocked.
- **Acked** (muted via `hiveguard ack`) → allowed — there's data, and it's acknowledged.
- **Target-aware.** The gate also refuses when the command *points into* a red
  project from somewhere else: an argument that is an existing path inside it
  (`python ~/Projects/app/tools/x.py`, `pip install -r ../app/requirements.txt`,
  `npm --prefix=../app install`, `pip install -e ../app`), a binary that lives in it
  (an activated `.venv/bin`, `node_modules/.bin` on `PATH`), or its activated
  environment (`VIRTUAL_ENV`, `CONDA_PREFIX` — `cd /tmp && uv pip install …` with
  the project's venv active). Each location is judged on its own by the same
  innermost-root rule; a pause for the *target* project releases it. Targets are
  only ever compared against markers — pointing at a never-scanned project does not
  refuse and does not scan it; only working in it does.
- **No repair exemption.** `npm install`, `npm update`, `npm audit fix` and friends are
  refused exactly like everything else — the gate reads arguments only as paths, never as verbs,
  so there's no "just let me fix it" carve-out. Pausing the project is the only way
  through.
- **Unknown or stale** (no marker, and no scan of this folder in the last 7 days) →
  runs now, and kicks off one debounced background scan (judged for the current
  directory only). Nothing to wait for — but if that scan finds something, the **next**
  attempt is blocked. The exception is a command run from your home folder itself (or
  above it, e.g. `/`): it just runs, with no background scan — scanning the whole home
  folder would flag every tool cache in it.

Intercepted (the default set — extend it with `strict_commands_extra=<space-separated
names>` in `~/.hiveguard/config`):

```
npm pnpm yarn bun npx pnpx bunx node deno
pip pip3 python python3 uv uvx poetry pipenv pytest
cargo go
gem bundle bundler rake ruby
composer php
make cmake gradle mvn mix swift just
```

**Never intercepted** (by construction — not being in the list above *is* the
allowlist): `hiveguard`/`hvg` (every subcommand always works), `git`, `gh`, `brew`,
`docker`, editors (`vim`, `nvim`, `code`, `subl`, `emacs`, `open`), navigation and
inspection (`cd`, `ls`, `cat`, `less`, `find`, `rg`, `grep`), and all shell builtins.
Only a **bare command name** resolved through the shell is intercepted — `./gradlew`,
`./node_modules/.bin/x` typed as a path (on `PATH` it *is* caught), `sudo npm …`,
`env`/`xargs`/`sh -c`, version-manager shims (asdf, mise), an `alias npm=…` defined
after the hook, and anything launched outside a shell that sourced the hook (IDE Run,
double-click, Docker Desktop, an already-running process, `zsh -c`, cron, launchd) all
bypass it. A script copied out of the project that reaches back in through paths
hardcoded inside it is invisible to the gate, which reads the command line, not file
contents. The refusal carries an `agents:` line telling AI coding agents not to work
around the block and to report it to you instead.

Strict mode composes with the [bumblebee](#prerequisites) install-time gate in either
`source` order — both checks run regardless of which one loads first.

### `hiveguard brew` — read before you upgrade

```bash
hiveguard brew                 # all outdated formulae → HTML page, majors on top
hiveguard brew --no-update     # skip `brew update` first (faster)
hiveguard brew --refresh       # ignore the cache, refetch changelogs from GitHub
hiveguard brew --no-cache      # don't read or write the cache
ONLY=z3,ffmpeg hiveguard brew  # only these
```

Each formula card shows a **one-line description** (what the package is), its changelog
across the version range, and a **copy button** with the exact `brew upgrade <formula>`
command — click it, paste into your terminal, upgrade just that one. Nothing is upgraded
automatically — it's a read-first tool.

**Changelog cache.** Release notes are cached per formula + target version under
`~/.hiveguard/cache/brew-releases/`, so re-running within the TTL (default 6h) skips the
network. A real version bump changes the cache key and refetches — you never see a stale
changelog for a new upgrade. Tune with `BREW_CHANGELOG_TTL` (seconds) and
`BREW_CHANGELOG_CACHE` (dir); bypass with `--refresh` / `--no-cache`.

Major jumps are separated from minor/patch updates; each card carries the package
description, its changelog for the version range, and a copy-ready `brew upgrade` command:

![brew changelog report — outdated formulae with descriptions, version ranges, expandable release notes, and a copy-to-clipboard upgrade command; major jumps highlighted](docs/screenshots/brew-changelog.png)

### `hiveguard doctor` — check your install

```bash
hiveguard doctor          # read-only health check (exits non-zero on any ✖)
hiveguard doctor --fix    # also apply safe, reversible repairs
hiveguard doctor --quiet  # print a single verdict word: fail|warn|ok
```

`doctor` diagnoses install and migration health: how hiveguard was installed and its
version, whether `hiveguard`/`hvg` on your `PATH` resolve to the active install (PATH
shadowing), obsolete `~/bin` symlinks from older installs, the state of the launchd
daily-scan agent, whether the bumblebee guard is sourced, strict mode (enabled but the
hook not sourced is flagged as broken), and the prerequisites. Each line is ✓ (healthy)
/ ! (worth noting) / ✖ (broken).

`--fix` only ever performs **safe, reversible** repairs: it removes obsolete `~/bin`
symlinks that hiveguard itself created (the retired standalone command names and the `hg`
alias), and boots out + removes a launchd agent that points at a missing or foreign
install. It **never** edits `~/.zshrc` and **never** removes a non-symlink file — those
are printed as instructions for you to apply.

### `hiveguard status` — machine-readable snapshot

```bash
hiveguard status          # a few lines: last scan, new findings, protection health
hiveguard status --json   # the same facts as one versioned JSON document
```

Read-only — it never writes a file, never prunes an expired strict-mode pause, and never
calls `launchctl` with anything but `print`. `--json` prints the schema-versioned
contract described in [`docs/status-json.md`](docs/status-json.md): last scan
outcome, the findings still needing attention (with report anchors for `daily --open
--at`), whether the scheduled scan is configured and loaded, and strict mode's blocked
and paused projects. This is the document the [companion menu bar
app](#companion-menu-bar-app) polls.

### Companion menu bar app

A separate, personal repository (`hiveguard-menubar`, built from source, not
distributed) adds a macOS menu bar icon on top of hiveguard: calm/red/yellow/scanning at
a glance, a menu to acknowledge or pause findings, trigger a scan, or jump to the report,
and a notification when something needs attention. It is a thin client — it reads
`hiveguard status --json` (contract: [`docs/status-json.md`](docs/status-json.md)) and
shells out to `hiveguard`/`bin/osv-daily` for every action; nothing in this repository
depends on it, and `hiveguard daily`'s own per-scan notification hands off to it (steps
aside) while its pid is alive. While it runs, the report's buttons hand off to it too
(see [`docs/report-links.md`](docs/report-links.md)). It is not part of this repo and not published yet — see
the sibling checkout if you have it.

---

## Migrating from the source install to Homebrew

Already using a `git clone` + `./install.sh` install and want to switch to Homebrew?

1. **Install via Homebrew:**

   ```bash
   brew install maximhoffman/hiveguard/hiveguard
   ```

2. **Clean up the old install:**

   ```bash
   hiveguard doctor --fix
   ```

   This removes the old `~/bin` symlinks and a stale launchd agent pointing at the clone.
   (It won't touch `~/.zshrc` — if `doctor` flags the bumblebee guard line, update it by
   hand as instructed.)

3. **Verify the brew copy wins on your `PATH`:**

   ```bash
   which hiveguard        # should point at the Homebrew copy, not ~/bin
   ```

   If it still points at `~/bin`, reorder your `PATH` (or remove the leftover `~/bin`
   symlinks `doctor` mentions) so the brew install resolves first.

4. **Re-enable scheduling** (it replaces the old agent):

   ```bash
   hiveguard schedule on
   ```

5. **Optionally delete the old clone** once everything checks out.

Your `~/.hiveguard` data — acknowledgements, cache, reports, and logs — carries over
untouched; nothing is lost in the move.

---

## Where hiveguard keeps its data (`~/.hiveguard`)

| Path | What it is |
|---|---|
| `osv-projects.html` | The latest daily report. |
| `osv-daily.log` | One line per scan (counts + new/resolved). |
| `osv-acks.json` | Your acknowledgements (advisory-scoped mutes). |
| `osv-last-scan.json` | The scan state / diff baseline — how "new since last scan" is computed — and, under `render`, the saved findings the report is rebuilt from by `hiveguard daily --render` and, where known, each package's origin. Override with `HIVEGUARD_STATE`. |
| `osv-run.json` | Outcome of the last daily run that reached the scan step — ok/failed, counts, the findings new in that run, still-unseen ones carried over until the report is opened, and every active finding of the run. What `hiveguard status` reads. Override `HIVEGUARD_RUN`. |
| `osv-daily.pid` | Pid of a daily scan currently in progress; removed when the run ends. Override `HIVEGUARD_SCAN_PID`. |
| `osv-report-opened` | Epoch timestamp of the last time the report was opened via `hiveguard daily --open`. Override `HIVEGUARD_REPORT_OPENED`. |
| `osv-markers.tsv` | Flagged project folders — `root<TAB>status<TAB>summary`, drives Finder tags, the terminal reminder, and strict mode. |
| `strict-pauses.tsv` | Running strict-mode pauses — `root<TAB>until_epoch`. |
| `osv-coverage.tsv` | Which folders a scan has covered and when — `target<TAB>scanned_epoch`. How strict mode tells a never-scanned project from a known-clean one. |
| `strict-attempts.tsv` | Debounce record for strict mode's background scans — `root<TAB>attempt_epoch`. |
| `strict.log` | One line per strict-mode background scan. |
| `osv-probe.html` | The report from strict mode's one-project background scan (`hiveguard daily --probe`). |
| `menubar.pid` | Pid of the [companion menu bar app](#companion-menu-bar-app), when running — `daily`'s notification hands off to it while this is alive. Override `HIVEGUARD_APP_PID`. |
| `menubar.log` | The companion app's own log of its background actions (fixed path, like `strict.log`). |
| `cache/brew-releases/` | Cached `hiveguard brew` changelogs. |

---

## How `hiveguard add` resolves without installing

Per ecosystem it computes the full dependency tree **without touching your system**,
then scans the result:

- **npm/pnpm/yarn/bun** — `npm install <pkg> --package-lock-only --ignore-scripts` in a
  temp dir → `package-lock.json` → osv-scanner.
- **pip** — `pip install <pkg> --dry-run --report` → `requirements.txt` → osv-scanner.
- **uv** — `uv pip compile` → `requirements.txt` → osv-scanner.
- **others** — OSV API query on the named package (no tree).

If clean (or `--force`), it sources the bumblebee guard and runs the real install, so
on npm/pip/go/cargo you get **both** databases at once.

---

## Limitations

- Coarse mode (gem/cargo/go/composer) checks only the top-level package, not its
  dependencies. Full-tree support needs a lockfile-generation step per manager.
- The report's "where a package comes from" line covers `uv.lock` and `package-lock.json`
  (v2/v3) only; yarn, pnpm, Bundler, Poetry, Cargo and Go lockfiles are not covered yet,
  and reading `uv.lock` needs python ≥ 3.11.
- OSV finds only **known** issues. A brand-new attack not yet in OSV (or the bumblebee
  catalog) passes.
- Paths assume Apple Silicon Homebrew (`/opt/homebrew`). Adjust `PATH` in the scripts
  for Intel Macs (`/usr/local`).
- The `real install` step of `hiveguard add` runs in the current directory — run it from
  the root of the target project, like a normal `npm install`.
- Strict mode is a **terminal-level** guard only. It judges where a command is
  typed and where it points (argument paths, the resolved binary, `VIRTUAL_ENV` /
  `CONDA_PREFIX`) — not paths hardcoded inside scripts, absolute paths to binaries,
  `sudo`, shims, an IDE Run button, a double-click, Docker Desktop, cron, launchd,
  `zsh -c`, or a process that's already running.
- `hiveguard add` inside a strict-flagged project is **not** gated — it runs its own
  install from bash, where the strict-mode hook isn't loaded.

---

## License

MIT — see [LICENSE](./LICENSE).
</content>
</invoke>
