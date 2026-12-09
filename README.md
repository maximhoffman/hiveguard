# 🐝 hiveguard

**Supply-chain safety for local dev on macOS** — two independent layers of protection
around the packages you install, behind one `hiveguard` command.

- **Install-time check** ([hiveguard's list of compromised packages](#hiveguards-list-of-compromised-packages))
  — `hiveguard add` and the shell guard compare what an install brings with a list of
  known-compromised packages (your own files plus the Datadog dataset, downloaded
  automatically) before install scripts run.
- **On-demand & scheduled scanning** ([OSV](https://osv.dev)) — everything already on
  disk is scanned against the OSV database (vulnerabilities **and** malicious packages).

Neither replaces the other. The list stops known malware *at the moment of install*; OSV
catches *newly-disclosed* issues in what's already installed, using a *different*
database. hiveguard runs them together.

---

## Why two layers

Think in two axes — they're orthogonal:

| | list of compromised packages | osv-scanner |
|---|---|---|
| **Malicious packages** | ✅ Datadog dataset + your own files | ✅ `MAL-` records from OSV |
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
| `hiveguard add <mgr> <pkg…>` | Install packages **only after** the whole dependency tree has been checked against OSV. The manager's own resolver works out the tree *without installing*, OSV scans it, and the run ends as **checked and clean**, **findings**, or **could not be checked** — never "clean" for something that was not checked. Ten managers (npm, pnpm, yarn, bun, pip, uv, gem, cargo, go, Composer). Every checked tree is also compared with hiveguard's list of compromised packages. |
| `hiveguard scan [path]` | On-demand scan of a project (or global installs) for known vulnerabilities. Refreshes the downloaded part of hiveguard's list of compromised packages too. |
| `hiveguard list [status\|update]` | hiveguard's list of compromised packages: where it is, what is in it and how old the download is (`status`, the default), or download the Datadog dataset now (`update`). |
| `hiveguard daily <folder>…` | The scan behind the daily report: one pass over the folders you name → compact HTML report + macOS notification on findings. Compares against the previous scan to flag what's **new**. |
| `hiveguard schedule on\|off\|status` | Schedule the daily scan — you pick the time and folders. Catches up on the next wake/startup if the Mac was asleep. Not automatic; you turn it on. |
| `hiveguard brew` | Before `brew upgrade`: one HTML page of changelogs for outdated formulae — **major** jumps highlighted, each formula with a one-line description and a copy-ready `brew upgrade` command. Changelogs are cached so re-runs skip the network. |
| `hiveguard ack <path> [pkg]` | Mute an old project (or a single finding) so it stops counting toward the report totals and the daily alert — **except** a genuinely new advisory, which still surfaces and still alerts until you mark it as known again. Muted items move to a collapsed "Acknowledged" section — never dropped. |
| `hiveguard mark status\|on\|off\|clear\|hook` | Mark flagged project folders (Finder tag + terminal reminder). `off`/`clear` opt out; `hook` prints the line to add to `~/.zshrc`. |
| `hiveguard strict on\|off\|status\|pause\|resume` | **Strict mode** (off by default): a project the daily scan flagged red refuses to run, build, test or install until you fix it or pause it (one project, one hour by default). Terminal-level guard only — it can't stop an IDE Run button, a double-click, Docker Desktop, or a process already running. |
| `hiveguard agents [status\|add\|text\|remove]` | hiveguard's rules for the AI coding agents on this machine (Claude Code, Codex, Gemini CLI, …): see which have them, add them (one question per agent), print the text, or remove hiveguard's block. A request to the agent, not an enforcement. |
| `hiveguard configure` | Set hiveguard up on this Mac: download the list of compromised packages, offer to connect the shell guard, add the AI coding agents' rules and schedule the daily scan. The installer's steps without the file part; run it once after `brew install`. Safe to run again. |
| `hiveguard doctor [--fix]` | Diagnose install/migration health (install method, whether `hiveguard configure` has run on a Homebrew install, PATH shadowing, obsolete `~/bin` links, the launchd agent, the shell guard, prerequisites, and whether your package managers' own protections are on). `--fix` applies only safe, reversible repairs. |
| `hiveguard status [--json]` | Read-only snapshot: last daily scan outcome, last manual check (`hiveguard scan`), new findings still needing attention, and protection health (scheduled? loaded? strict mode on?). `--json` prints the versioned machine-readable contract (`docs/status-json.md`) the companion menu bar app reads. |
| `hiveguard update` | Self-update: `brew upgrade` under a brew install, or move a source checkout to the latest release + re-run the installer (`--main`: the latest `main`). |

---

## Coverage by ecosystem

`hiveguard add`/`scan` cover what osv-scanner can read; the shell guard checks a subset
of installs typed in the terminal against hiveguard's list of compromised packages.

| Ecosystem / manager | shell guard | OSV (scan) | add mode |
|---|:---:|:---:|---|
| Node — npm / pnpm / yarn / bun | ✅ | ✅ | full tree² |
| Python — pip | ✅³ | ✅ | full tree (what the install would add or upgrade)² |
| Python — uv / uv tool / uvx | ✅⁵ | ✅ | full tree² |
| Rust — cargo | ✅¹ | ✅ | full tree² |
| Go — go install / get | ✅⁴ | ✅ | full tree² |
| Ruby — gem | ❌ | ✅ | full tree² |
| PHP — composer | ❌ | ✅ | full tree² |
| Homebrew — brew | ❌ | ❌ | use `hiveguard brew` |

¹ via `cargo audit`, when it is installed.  ³ needs pip 23 or newer for the install
plan; with an older pip only the packages named (on the command and in `-r` files) are
checked, and the guard says so.  ⁴ the named modules
before, `go.mod` after.  ⁵ only the packages named on the command (and in `-r` files),
never their dependencies, and the guard says so; before `uv sync`, `uv run`, `uv add`
and `uv remove` the project's whole `uv.lock` is checked; `uv lock` is not.  ² "full tree" = the manager's own resolver works out everything
the install would bring and OSV scans all of it, not only the package you named. What a
clean answer still does not cover is listed under
[What a clean answer does not cover](#what-a-clean-answer-does-not-cover).

---

## Install

### Homebrew (recommended)

```bash
brew tap maximhoffman/hiveguard
brew trust maximhoffman/hiveguard   # see the note below
brew install hiveguard
hiveguard configure                 # one step left: the setup Homebrew cannot do
```

`hiveguard configure` does what `./install.sh` does for a source install, without the
file part (Homebrew put the files in place): it downloads hiveguard's list of
compromised packages, offers to connect the shell guard to your shell profile, to add
hiveguard's rules to your AI coding agents, to turn on strict mode, and to schedule the
daily scan, with the same questions and flags (`--wire-shell`, `--no-agent-rules`,
`--hour 9`, …; `hiveguard configure --help`). Homebrew's sandbox cannot write to your
home folder, so `brew install` cannot do this itself, and `brew upgrade` never asks
anything. Running it again is safe: what is already set up is left as it is. Until it
has run once, `hiveguard doctor` (and the health line under `hiveguard help`) names it.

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

The daily scan is **not** scheduled without your answer: `hiveguard configure` asks, or
turn it on yourself:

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
`hiveguard` subcommand now). It then offers to schedule the daily scan at 10:00: it
asks which folders to scan, suggesting `~/Projects` when that folder exists (Enter =
yes, `y` = yes, `n` = no, or type other folders separated by spaces). A scan that is
already scheduled is left as it is and not asked about. If you answer `n`, `hiveguard
update` remembers it and does not ask again (a fresh `./install.sh` asks again); any
other outcome (Enter with nothing suggested, a folder that does not exist) is not
remembered, so the next update asks again. Without a
terminal nothing is scheduled; the installer prints the command to do it.

```bash
./install.sh --no-agent      # skip the daily-scan question entirely
./install.sh --hour 9        # if you say yes, scan at 09:00 instead of 10:00
```

You can always turn it on, change or remove the schedule afterwards with
`hiveguard schedule` (e.g. `hiveguard schedule on ~/Projects`).

**Connecting the shell guard (and `~/bin` on your `PATH`).** The shell guard checks
installs typed in the terminal, but only once your shell profile loads it, and the
commands only resolve by name once `~/bin` is on your `PATH`. Run on a terminal, the
installer shows the file and the exact lines and asks `Connect the shell guard now?
[Y/n]`; on yes it appends them to the end of that file between two marker lines:

```bash
# >>> hiveguard shell guard >>>
export PATH="$HOME/bin:$PATH"            # only when no profile line adds ~/bin yet
source "$HOME/bin/hiveguard-guard.sh"
# <<< hiveguard shell guard <<<
```

Then open a new terminal (the one you ran the installer in is not guarded yet).

- **Which file:** your login shell (`$SHELL`) and system decide.
  - zsh → `~/.zshrc` (`$ZDOTDIR/.zshrc` when `ZDOTDIR` is set; it must be exported
    from `~/.zshenv` for the installer to see it, otherwise `~/.zshrc` is used).
  - bash on macOS → `~/.bash_profile`, or `~/.bash_login` / `~/.profile` when that is
    the one you have: macOS terminals open login shells, which read the first of these
    and not `~/.bashrc`. In `~/.profile`, which `sh` reads too, the guard line is
    `[ -n "${BASH_VERSION:-}" ] && . "$HOME/bin/hiveguard-guard.sh"` (bash only).
  - bash on Linux → `~/.bashrc`: Linux terminals start non-login shells, which read it.
  - Any other shell → nothing is written (the guard is zsh/bash only).
- **Already connected:** a line, not commented out, that runs `source` or `.` (at the
  start of the line or after `&&`, `||`, `;`, `then`, `do`, `else`, `{`, or a case pattern's `)`) on a file named
  `hiveguard-guard.sh` or its former name `bumblebee-guard.sh`, and that file exists.
  `~`, `$HOME` and `${HOME}` are expanded; a path with another variable counts when
  hiveguard's own guard file exists. Lines that only mention the guard (`echo …`,
  `export X=…`, an alias, a here-document) do not count, nor do lines of a CRLF file.
  The files read: zsh — `.zshenv`, `.zprofile`, `.zshrc`, `.zlogin`; bash on macOS —
  the login file above, plus `~/.bashrc` only when that login file mentions `.bashrc`
  on a line that is not commented out; bash on Linux — `~/.bashrc`. When connected, the
  file is left as it is; a second run never adds a second block. A line naming the
  former `~/bin/bumblebee-guard.sh` gets that link re-created; a regular file of yours
  in its place is left alone and reported as not connected. A line naming a guard file
  that does not exist is reported (fix it by hand), and nothing is appended.
- **Your file stays yours:** the block is only appended; existing lines are never
  changed or reordered, a symlinked profile (dotfiles repo) is written through the
  link, and a file that cannot be written is left alone.
- **The answer:** empty, `y` or `yes` means yes; `n` or `no` means no; anything else is
  asked once more, then taken as no. End of input is no.
- **Without a terminal** (a script, CI, or output piped to a file) nothing is asked or
  written unless you pass `--wire-shell`; `--no-wire-shell` skips the question.
  `hiveguard update` never asks: it writes only with `--wire-shell`.
- **When the guard ends up not connected** (you said no, no terminal, another shell, an
  unwritable file, a broken line), the installer's last output is a warning block saying
  installs of npm, pnpm, yarn, bun, pip / pip3 / python -m pip, uv / uvx, go and cargo are NOT
  checked, with the lines to add by hand. It stays last even when a later install step
  fails (the exit code is kept). `hiveguard update` repeats it while the guard stays
  unconnected. `hiveguard doctor` reports the same state with ✖ and the same lines;
  it never writes the profile, `--fix` included.
- **To disconnect:** delete the lines from `# >>> hiveguard shell guard >>>` to
  `# <<< hiveguard shell guard <<<`. There is no uninstall script.

```bash
./install.sh --wire-shell      # connect without asking
./install.sh --no-wire-shell   # leave the shell profile alone (the warning still shows)
```

**The list of compromised packages is downloaded at the end.** Its last step runs the
same download as `hiveguard list update` (the open Datadog dataset for npm and PyPI,
with the same checks), so the shell guard and `hiveguard add` have something to check
against from the first terminal. No question is asked, with or without a terminal: it
is a public file, and the request carries nothing about you (a fixed HTTPS URL, the
User-Agent `hiveguard-list-update`, no cookies, `~/.curlrc` ignored). A copy downloaded
less than 6 hours ago is kept, as the daily scan does, and `compromised_download=0` in
`~/.hiveguard/config` is respected. The result is one line, e.g.
`✓ list of compromised packages downloaded: npm 15234 entries, pypi 8120 entries`, or
`✓ list of compromised packages kept: … (downloaded less than 6 hours ago)` when the
copy is that recent. When a download fails but an earlier copy exists, one line says
so and names each copy's age (`npm 15234 entries (downloaded 3 days ago), …`), which
stays in use.
When the download fails (offline, a timeout, data that is not the dataset, `curl`
missing) the install still succeeds with its usual exit code, and a red block near the
end says the list was NOT downloaded, why, and to run `hiveguard list update`; the
not-connected warning, when it applies, still comes last. curl's own limits apply
(15 s to connect, 120 s per file) and the whole step is stopped after 300 s, leaving
no partial file. Ctrl-C during the download stops it within a few seconds (no partial
file, the previous copy kept); the installer then prints its closing warnings and
exits with 130. A deleted dataset file is fetched again on the next run, however
recent its last download. `hiveguard update` re-runs the installer and so downloads it the same
way (once; not again within 6 hours).

```bash
./install.sh --no-list-update  # skip the download (the warning still shows while nothing was ever downloaded)
```

### Rules for AI coding agents

AI coding agents (Claude Code, Codex, Gemini CLI, …) run package installs in their own
shell, which often does not load your shell profile, so the shell guard may not be there.
hiveguard can add a short set of rules (`share/agent-rules.md`, under 20 lines) to each
agent's **global** instructions. They ask the agent to load the guard in the same command
before any install (`source "<guard>" && npm install …`), not to install when it cannot be
loaded, to stop and tell you when hiveguard blocks something instead of retrying another
way, and not to disable the guard or edit the block unless you ask. They also name what
the guard does not see (`npx`, `npm exec`, `pnpm dlx`, `yarn dlx`, `bunx`, `pipx`, and
installs run by npm scripts or Makefiles) and ask the agent to check those first with
`hiveguard add --check-only`. **These rules are a request to the agent, not an
enforcement: the shell guard is the protection.**

The installer finds the agents present (an agent counts only when its own folder exists)
and asks once per agent, after saying: *None of your existing rules are deleted or
changed: hiveguard's rules are added at the end, between two marker lines, and you can
remove them by deleting that block (or with: hiveguard agents remove).* For Kiro, Roo
Code and Cline it says instead that the rules go into a new file of their own, which you
delete to remove them. Without a terminal it writes only with `--agent-rules`;
`--no-agent-rules` never asks.

Versions: the block's start line carries the version of the text. An update never asks
and never adds a block; it refreshes only a block of an **older** version. A block from a
newer hiveguard is never touched. A block of the same version whose text differs (edited
by hand, or written by a second hiveguard install with other paths, e.g. Homebrew and a
clone) is left alone and reported; only `hiveguard agents add` on a terminal rewrites it,
after its own question (default no), so two installs never flip each other's block.

**Homebrew installs do not run `install.sh`**: `hiveguard configure` asks the same
question there, and the command below does it at any time:

```bash
hiveguard agents              # which agents were found, and which have the rules
hiveguard agents add          # add them (one question per agent; --yes without asking)
hiveguard agents text         # print the text, to paste into an app's own settings
hiveguard agents remove       # remove hiveguard's block (nothing else is touched)
```

| Agent | Where the rules go |
|---|---|
| Claude Code | end of `~/.claude/CLAUDE.md` (`$CLAUDE_CONFIG_DIR` if set) |
| Codex CLI | end of `~/.codex/AGENTS.md` (`$CODEX_HOME` if set), or of `AGENTS.override.md` when that file exists and is not empty (Codex then reads it instead) |
| Gemini CLI | end of `~/.gemini/GEMINI.md` (under `$GEMINI_CLI_HOME` if set) |
| GitHub Copilot CLI | end of `~/.copilot/copilot-instructions.md` (`$COPILOT_HOME` if set) |
| Amp | end of `~/.config/amp/AGENTS.md` |
| OpenCode | reaches it through `~/.claude/CLAUDE.md` while it has no `~/.config/opencode/AGENTS.md`; hiveguard does not create that file (it would switch the fallback off), it writes there only if the file exists |
| Zed | end of `~/.config/zed/AGENTS.md` |
| Junie | end of `~/.junie/AGENTS.md` |
| Goose | end of `~/.config/goose/.goosehints` |
| Kiro, Roo Code, Cline | a file of their own, `hiveguard.md`, in the agent's global rules folder |
| Cursor, Windsurf, Aider, Continue | nothing is written (no stable file in their docs): paste `hiveguard agents text` into the app's rules settings |

The block keeps your file byte for byte (a missing final newline or CRLF lines are
handled, a symlink is written through, the file keeps its permissions) and is never
added twice. A rewrite goes through a copy next to the file that is moved over it, so a
failure leaves your file unchanged (the copy's path is printed). Replacing the file
keeps its content byte for byte, its permissions and a symlink, but not ACLs, extended
attributes or hard links (the new file is a different one). An append that stops
part way names the exact lines to delete. Marker lines inside a fenced code block (an
example you quote) do not count; two blocks, a start line without an end line, or a file
ending in an unclosed code fence: nothing is touched, and the run says so. hiveguard
writes only regular files you own under your home folder; a file outside it (an agent's
variable or a link leads there) only after a terminal question that says so (default
no), and a link to nothing is refused. If hiveguard's own folder holds `"`, `$`, a
backtick, a backslash or a line break, no file is written and you paste the text
yourself. `remove` also looks in Codex's other file and Cline's other rules folder.
OpenCode without a `~/.claude` folder: create `~/.config/opencode/AGENTS.md` (empty is
enough), then `hiveguard agents add opencode`. `hiveguard doctor` lists agents found
without the rules as a note, never a failure.

A source install pulls the required tools yourself:

```bash
brew install jq osv-scanner
```

If `jq` or `osv-scanner` is missing, the installer says so and stops before linking
anything (exit 1); install them and re-run it (it prints its own full path). It looks for
the tools where hiveguard's scripts do: your `PATH` plus the Homebrew folders
(`/opt/homebrew/bin`, `/usr/local/bin`), so a shell without `brew shellenv` is not a
problem. A missing optional tool (`gh`, `brew`) is one line saying what it adds, and the
install carries on.

### Updating

```bash
hiveguard update
```

`hiveguard update` does the right thing for how you installed it:

- **Homebrew install** → runs `brew upgrade hiveguard`.
- **Source install** → moves the clone to the **latest release** (the highest
  `vX.Y.Z` tag, no pre-releases), then re-runs `install.sh` (refreshing the
  symlinks and the list of compromised packages; a daily scan that is already
  scheduled is left as it is, and if none is, it asks unless you said no
  before). On a branch it fast-forwards to the release
  tag; with a detached HEAD it checks the release out, still detached. It only
  ever moves forward: a clone already ahead of the latest release (it follows
  `main`) stays where it is and says so. Local changes, or commits the release
  does not contain, stop it before anything moves.
  Before it moves, the release tag must be signed with hiveguard's release key:
  the key listed in `share/release-signers` of the copy you have installed now,
  never the copy just downloaded. An unsigned tag, a tag signed by any other
  key, or a signed older release passed off under a newer name stops it:
  "release vX.Y.Z is not signed by hiveguard's release key — nothing was
  changed", exit 1. Releases tagged before the first signed one cannot be
  checked; until your copy has the key, update says "release signatures are
  not checked yet (no release key in this copy)" and moves as before.
  How releases are signed: [docs/releasing.md](docs/releasing.md).
- **`hiveguard update --main`** → the latest state of the `main` branch instead
  (`git pull --ff-only`, what `hiveguard update` did before it followed releases).
  Commits on `main` are not signature-checked; only releases are. Not available under Homebrew.

You can also run the native update directly — `brew upgrade hiveguard` under brew, or
`cd /path/to/hiveguard && git pull && ./install.sh` from a clone.

#### The update reminder

hiveguard never updates itself. The daily scan (and `hiveguard scan`) looks up
the latest release at most once a day and writes it to
`~/.hiveguard/latest-release`. While your installed version is older, every new
interactive terminal prints one line:

```
hiveguard: version 1.12.0 is out, you have 1.11.0 — update: hiveguard update
```

(under Homebrew it names `brew upgrade hiveguard`). The terminal only reads that
small file — no network, no extra process. `hiveguard status` and
`hiveguard doctor` say the same; a release never checked yet is not a problem.

The lookup sends one `git ls-remote --tags` to the clone's `origin` when it is an
https URL or a local path (otherwise, and under Homebrew, to the public
`https://github.com/maximhoffman/hiveguard.git`), without credentials and with a
time limit. It ignores git settings from the folder it runs in and from the
environment, but still reads your own `~/.gitconfig` (proxies, certificates). A failure is silent and keeps the previous record; a record older than
30 days is not used. `compromised_download=0` (every download off) also stops it.

The line and `hiveguard update` can name different releases. If your clone's
`origin` is a fork reached over ssh, the lookup asks the public upstream while
`update` fetches the fork. If a release is tagged off the main line, `update`
does not move a clone that is ahead of it. In both cases the line stays;
`hiveguard update --main` or a manual `git checkout` is the way out. After a
manual `git pull` the terminal line can lag behind `hiveguard status` for up to
24 hours. The terminal reads the installed version from a file, which the
installer, `hiveguard update` and the daily lookup refresh; run `./install.sh`
to refresh it at once.

To switch the line off, put `update_reminder=0` in `~/.hiveguard/config`; for one
shell, `export HIVEGUARD_UPDATE_REMINDER=0` before the guard loads (it wins over
the file; `=1` turns it on for that shell).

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

### When OSV's online service can't be reached

The daily scan and `hiveguard scan` normally ask OSV's online service about your
packages. When that service refuses your network address (this happens behind some VPN
or proxy exits) or can't be reached at all, hiveguard checks the same packages against a
local copy of the OSV database instead of giving up. The copy is downloaded on first
need into `~/.hiveguard/osv-db`, only for the package ecosystems your projects use, and
is downloaded again at most once every 20 hours while the online service stays out of
reach. If a fresh copy can't be downloaded either, the copy you already have is used and
its age is said; with no copy at all the scan fails as before.

A result from the copy is never shown as an ordinary one: the scan's last line, the
report and `hiveguard status` say "checked against a local copy of the OSV database from
<date>", because advisories published after that date are not in it. The date is that of
the oldest part of the copy the scan used. When the copy is more than 7 days old,
`hiveguard status` reports protection as not working, and strict mode does not count
that scan as a recent check of your projects. If the copy turns out to be incomplete or
damaged, the folder is reported as not checked, never as clean. Two scans running at
the same time take turns with the copy instead of downloading it twice.

Disk use: the copy holds one file per ecosystem. Sizes on 8 Dec 2026: npm about 224 MB,
PyPI 39 MB, Go 13 MB, Packagist 12 MB, Maven 11 MB, RubyGems 5 MB, crates.io 4 MB. You
can delete the folder at any time; it comes back the next time it is needed.

### Prerequisites

Under Homebrew the required tools (`jq`, `osv-scanner`, `python`) arrive automatically.
For a source install, grab them yourself: `brew install jq osv-scanner`.

Everything below is **optional but recommended**:

- **gh** (`brew install gh`, then `gh auth login`) — `hiveguard brew` uses it to pull
  release notes from GitHub.
- **terminal-notifier** (`brew install terminal-notifier`) — desktop notifications when
  a scan finds something. Without it, findings still land in the report and the log.
- **The shell guard** — checks `npm`, `pnpm`, `yarn`, `bun`, `pip` (also `pip3` and
  `python3 -m pip`), `go` and `cargo` installs typed in the terminal against
  [hiveguard's list of compromised packages](#hiveguards-list-of-compromised-packages).
  It is part of hiveguard (no separate tool). A source install offers to connect it
  to your shell profile ([see above](#from-source--development)); otherwise source it
  in your shell yourself:

  ```bash
  # ~/.zshrc
  source "$HOME/bin/hiveguard-guard.sh"     # Homebrew: see `brew info hiveguard`
  ```

  Without it, `hiveguard add`/`scan` still work — you just lose the check on installs
  typed directly. Inside `hiveguard add` the guard steps aside after a check (add
  checked the whole tree itself) and says so in one line.

Run `hiveguard doctor` at any time to see which of these are present and whether your
install is healthy. On a Homebrew install it also says when `hiveguard configure` has
not been run yet (a `!` line; it reads `~/.hiveguard/configured`, which
`hiveguard configure` and `./install.sh` write when they finish).

---

## hiveguard's list of compromised packages

One folder holds every package hiveguard treats as compromised:
`~/.hiveguard/compromised/` (move it with `HIVEGUARD_COMPROMISED=<folder>`).
`hiveguard add`, the shell guard, `hiveguard list` and `hiveguard doctor` all read it.

- **Your own files:** every `*.json` directly in that folder. hiveguard never writes there.
- **The Datadog dataset:** `downloaded/` inside it, written only by hiveguard.

```text
~/.hiveguard/compromised/
├── my-team.json                    # yours (any name ending in .json)
└── downloaded/                     # hiveguard's; do not edit
    ├── datadog-npm.json   datadog-npm.state
    ├── datadog-pypi.json  datadog-pypi.state
    └── NOTICE-datadog.txt
```

**The format of your own files.** An object with an `entries` array; each entry names an
ecosystem (`npm`, `pypi`, `rubygems`, `packagist`, `go`), a package and its versions.
`"*"` means every version.

```json
{
  "entries": [
    { "ecosystem": "npm",  "package": "@scope/evil-pkg", "versions": ["*"] },
    { "ecosystem": "npm",  "package": "left-pad",        "versions": ["1.3.1", "1.3.2"] },
    { "ecosystem": "pypi", "package": "requestz",        "versions": ["*"] }
  ]
}
```

Names are compared the way each registry does (npm exactly, scope and case included;
PyPI in its normal form; RubyGems and Packagist in lower case; Go module paths exactly);
versions as written, with a leading `v` dropped for Packagist and Go. Files in the older
catalogue layout (one `entries` list with `id`, `ecosystem`, `package`, `versions`) are
read the same way. A file that is not valid JSON is named in the run's note; the files
that could be read are still compared. An empty folder, or no entries for the ecosystem
being checked, is not an error: `hiveguard add` says the list was not consulted and why
(`hiveguard's list has no entries for rubygems`), and goes on; it never says "compared"
against zero entries. `hiveguard doctor` runs the real reader on every file (yours and
the downloaded ones) and names any it cannot read; `hiveguard list verify` does the same
on its own. Under `downloaded/` only `datadog-<ecosystem>.json` is read; any other file
there is named (`✖ downloaded/<name>: not read: unknown dataset name`). Control
characters in your own files are read as `?`, as in the downloaded ones. Only one update
runs at a time: a second one says `another update is running` and changes nothing.
Ctrl-C, `kill` or a closed terminal release the lock and the temp folder; a lock left by
a run killed harder is taken over after 10 minutes.

**The downloaded part.** hiveguard downloads the npm and PyPI manifests of Datadog's
[Malicious Software Packages Dataset](https://github.com/DataDog/malicious-software-packages-dataset)
(about 50,000 npm and 1,800 PyPI entries; most list every version):

- when the daily scan runs and on `hiveguard scan` (at most once every 6 hours), and on
  `hiveguard list update` (at once);
- **never** during `hiveguard add` or an install — those only say when the copy is
  missing or older than 7 days (`note: hiveguard's copy of the Datadog dataset for npm
  was downloaded 9 days ago: run \`hiveguard list update\``). `hiveguard list status`
  shows both when the copy was downloaded and when its content last changed, so an old
  copy is told apart from an upstream that simply has not changed.

How a download is made: HTTPS only, the fixed host `raw.githubusercontent.com` and fixed
paths, no redirects, at most 32 MiB and 120 s, a generic User-Agent; into a temp file,
checked with `jq` for the expected shape, converted, then moved into place in one step.
A result with fewer than half the previous entries is refused. A failure keeps the
previous copy, is reported (`✖ npm: not updated: <reason>; the previous copy stays in
use`, and in `hiveguard list status` and `hiveguard doctor`), and never stops a scan.
Names and versions from the data are read only with `jq` and cleaned of control
characters before they are printed.

To switch downloading off, put `compromised_download=0` in `~/.hiveguard/config` (or
set `HIVEGUARD_COMPROMISED_DOWNLOAD=0`); your own files are still read.

```bash
hiveguard list            # where the list is, what is in it, how old the download is
hiveguard list update     # download the Datadog dataset now
hiveguard list verify     # read every file of the list with the real reader
```

**Attribution.** The downloaded data is Datadog's Malicious Software Packages Dataset,
licensed under the [Apache License 2.0](https://github.com/DataDog/malicious-software-packages-dataset/blob/main/LICENSE).
Its NOTICE reads: "Malicious Software Packages / Copyright 2023-Present Datadog, Inc. /
This product includes software developed at Datadog (https://www.datadoghq.com/)."
hiveguard converts the manifests to the format above (adding nothing to the data) and
keeps the notice next to them in `downloaded/NOTICE-datadog.txt`.

### The shell guard

Sourced in `~/.zshrc` (bash works too), the guard wraps `npm`, `pnpm`, `yarn`, `bun`,
`pip`, `pip3`, `python -m pip`, `go` and `cargo`. Commands that do not install (`npm run`,
`npm test`, `python3 script.py`, …) pass straight through; `gem` and `composer` are not wrapped.

- **A listed exact version, or a package whose every version is listed** — stopped
  before anything is downloaded:

  ```text
    ⛔ hiveguard: COMPROMISED PACKAGE
  npm install stopped before anything was downloaded:
    ✖ evil@1.0.0 is on hiveguard's list of compromised packages (the Datadog dataset)
  Nothing was installed.
  ```
- **Only some versions listed, and no version asked for** — a warning naming them and
  how to check first (`hiveguard add npm <name>`); the install goes on.
- **After the install** (npm, pnpm, bun and yarn 1: run with `--ignore-scripts`; yarn 2
  and later, which refuse that flag on `add`: with its setting `enableScripts` off) the
  lockfile is compared. It is looked for in the current folder and then upward to the
  project: the nearest folder with a `package.json` (go: `go.mod`). The walk goes above
  it only to a workspace root (a `package.json` with `workspaces`, or
  `pnpm-workspace.yaml`), never above the nearest folder with `.git`, your home folder
  or `/`, and the line names the file it read. A lockfile of another project above
  yours is never read: `not checked: there is no package-lock.json in <project> (the
  folder of the nearest package.json; hiveguard does not look above it)`. Clean: the install scripts run
  (`npm rebuild`, `npm rebuild -g` after a global install, `pnpm rebuild`, `yarn
  rebuild`) and the guard says what it checked against: `✓ hiveguard: checked
  ../package-lock.json (N packages) against its list of compromised packages: none
  listed (N entries for npm: …)`. yarn 1 has no `rebuild`: its scripts did not run, and
  the guard says to run `yarn install --force` once you trust the packages. A hit: the
  packages are on disk but their install scripts did not run, and the guard says how to
  roll back.
- **Command shapes.** Flags before the subcommand (`npm --prefix x install …`, `npm -g i
  …`, `pip -v install …`, `go -x get …`), bundled short flags (`-gD`), `yarn global
  add` and npm's aliases (`it`, `cit`, `isntall`, `install-test`, `install-ci-test`, …)
  are read; `--ignore-scripts` goes before a `--`; npm's `v1.2.3` and `=1.2.3` are the version 1.2.3. A command whose shape
  hiveguard cannot read says `not checked` and runs as typed; it never passes silently.
- **pip**: the named packages first (stopped when listed; no green line here, as
  versions on the command line are compared as written), then pip's own install plan
  (`--dry-run --report`, pip 23 or newer), which gives the verdict. Computing that plan
  **builds source distributions, which runs their build code before the plan is
  checked**; for a check before any code runs, use `hiveguard add pip …`. **A pip that
  cannot compute the plan** (older than 23, such as the pip 21 of Apple's Command Line
  Tools): the packages named on the command and in its requirement files (`-r`, and the
  `-r` lines inside them) are checked; a listed one stops the install as above.
  Otherwise one yellow line says the check was partial: `⚠ hiveguard: partly checked:
  only the packages named (…) were checked …; their dependencies were NOT checked: pip
  could not compute an install plan (…); for a full check, upgrade pip: python -m pip
  install -U pip; pip installs as typed`. It also names what could not be checked by
  name (`-e`, paths, URLs, `${VAR}` lines, an option it cannot read and the argument
  after it, requirement files it could not read) and names with only some versions
  listed. An exact version also matches its trailing-zero forms (`==1.0.0` is stopped
  when `1.0` is listed); other spellings are compared as written. With nothing
  checkable by name (`pip install ./pkg`) it stays `not checked`, naming any
  requirement file it could not read. The same checks cover `pip3`, `python -m pip` and
  `python3 -m pip` (interpreter options before `-m` such as `-I` or `-X dev` are read), each
  run with the program you typed, so the plan is that program's own; versioned names
  (`pip3.12`, `python3.12`) are wrapped when they are on `PATH` as the guard is loaded.
  Every other use of python (a script, `-c`, `-m venv`) runs as typed with nothing said,
  and a `python` function of your own is left alone. `pip`, `pip3`, `python` and `python3`
  are wrapped even when not installed, so a virtual environment activated later is guarded.
  The guard works by name: a full path (`/opt/homebrew/bin/python3 -m pip`, or an alias
  to one) is not guarded; an alias to another name (`alias pip=pip3`) reaches that
  name's wrapper. Because these names are shell functions now, in zsh `time python3 …`
  prints no timing and `which python3` prints the function: use `command time python3 …`,
  and `whence -p python3` (bash: `type -P python3`) for the program. `pipx`, `pip
  download` and `pip wheel` are not covered.
- **uv, uvx**: only the packages **named** on the command, before uv runs: `uv add`,
  `uv pip install`, `uv tool install`, `uv tool run` and `uvx` (the command's package,
  or `--from`, and `--with`), `uv run --with` / `--with-requirements` (only those
  packages, not the script), `uv tool upgrade <name>`, `uv pip sync <files>`, and
  requirements.txt files given with `-r`. `name@1.2` and `name@latest` (uvx, uv tool)
  are read; names are compared normalised (`Bad_All` is `bad-all`); `--with 'a, b'` is
  two packages, `--with 'a>=1,<2'` one. Only uv's own options are read: after the
  command (`uv run x.py --with y`), the words are the command's. A package with only
  some versions listed is named with a hint to pin a version that is not listed, or to
  check it first with `hiveguard add uv …`. A listed one stops the command with exit 2 and the
  same block as pip (`uv add stopped before anything was downloaded: …`). Otherwise uv runs
  as typed after one yellow line: `⚠ hiveguard: partly checked: only the packages named
  (…) were checked …; their dependencies were NOT checked: the shell guard reads only the
  command line, not what uv resolves; …; uv runs as typed` — never the green line. For
  the whole tree checked before anything is installed, use `hiveguard add uv …`. Named as
  NOT checked: git, URL and path requirements, `name @ url`, editable installs,
  pyproject.toml, pylock.toml and `.py` inputs, an option the guard cannot read (and the
  argument after it, which is still checked by name; for `uv run` and `uvx` the word
  after that too, and what follows is said to be unread). Commands that name no package
  and install nothing from a lock (`uv lock`, `uv tool upgrade --all`, …) run as typed
  with nothing said and no process started first; so do `uv --version` and `--help`.
  A script with a `#!/usr/bin/env -S uv run --script` line starts uv directly, not
  through the shell, and is not guarded.
- **uv sync, uv run, uv add, uv remove: the project's `uv.lock`** (owner decision, 7 Dec 2026). Before
  `uv sync` and `uv run`, the name and version of every entry in the `uv.lock` uv may
  install from are checked against the list, so cloning someone's project and typing
  `uv run main.py` stops before uv installs a listed package (exit 2, uv not run; the
  block names the command and the lock file: `uv run stopped before anything was
  installed: found in uv.lock:`). A listed entry stops the command in every mode.
  **The lock is checked as it is on disk** (owner decision, 7 Dec 2026 19:10): in an
  ordinary `uv sync` / `uv run`, uv may update the lock before it installs (a changed
  `pyproject.toml`, a new member, an upgrade, an index), and what it adds then is not
  checked; the guard does not try to predict that. The complete ways are `--frozen` /
  `--locked` (or `UV_FROZEN` / `UV_LOCKED`), where uv installs exactly the lock or
  fails, and `hiveguard add uv …`. So a clean lock gives:
  - with `--frozen` / `--locked`: one green line for `uv sync` (`✓ hiveguard: checked
    uv.lock (N packages) against its list of compromised packages: none listed (…)`),
    nothing for `uv run`;
  - without them: one dim line, `hiveguard: uv.lock checked, none of N packages listed;
    uv may update the lock before installing, and what it adds is not checked (exactly
    this lock: uv sync --locked)` (`uv run`: once per shell).

  **`uv add` and `uv remove` get the same check** (8 Dec 2026): by default they update
  the lock and then install the project's environment from it, every locked package
  included, so they are treated as `uv sync`: the same project discovery, the same
  stop (`uv add stopped before anything was installed: found in uv.lock:`), the same
  lines (`--locked` / `UV_LOCKED`: the green one; otherwise the dim one, without the
  "exactly this lock" hint, as adding or removing changes the lock by design), and a
  full check every time. `uv add` checks the packages it names first; a listed name
  stops it before the lock is read. Not checked, as uv then neither locks nor syncs:
  `--no-sync`, `--frozen`, `--script <file>` (the script's metadata, not the project),
  and `UV_NO_SYNC` / `UV_FROZEN` set true.

  The project is the first folder from where uv starts (the current folder as the
  system resolves it, symlinks followed; or `--directory` / `--project`, or
  `UV_WORKING_DIRECTORY` / `UV_PROJECT`) upward that has a `pyproject.toml`, with or
  without `[project]`, as uv takes it (one that declares nothing uv installs and has
  no `uv.lock` beside it is left alone). For a `[project]`, the workspace root is
  looked for as uv does: the first `pyproject.toml` above decides, whatever it holds
  (uv 0.13.13 stops there even at a tool-settings-only file), and nothing higher is
  read; a workspace there that takes the project in is its root. Where the guard
  cannot be sure which lock uv uses, it checks more, never less: a workspace member's
  own lock and the workspace root's lock both. A member's own leftover `uv.lock` is
  checked too, although uv installs from the root's: a listed entry in it stops the
  command, and the block names that file by its full path. When the workspace cannot be determined (the project's or that
  deciding `pyproject.toml` cannot be read here, root `members` / `exclude` globs that
  cannot be read here: `**`, other TOML forms, or a member match that differs only in
  letter case on a disk that ignores case), both locks are checked and the line is
  never green (strict: `partly checked: … the workspace could not be determined`).
  Triple quotes count only where uv reads them: in a value, never in a comment or
  inside a one-line string. An excluded folder, or one no member glob matches, uses
  its own lock (none yet: "no uv.lock yet"); a member with its own lock but no root
  lock yet gets the "no uv.lock in <root> yet" line in an ordinary run, as uv creates
  the root's lock. The lock reader is an allowlist: a table, a top-level key, a quoted
  or escaped key or a multi-line string that uv does not write is `not checked … could
  not be read`, never a clean verdict. Versions are compared in PEP 440 form on both
  sides (`v2.0` is `2.0`, `2.0RC1` is `2.0rc1`, `1.0.0` is `1`); a version that is not
  PEP 440 is matched only as written, with a yellow line. Outside a project nothing is
  looked at beyond file tests in the shell, and no process starts before uv. One
  yellow line when the check is partial: git, URL or file entries (checked by name
  and version, what they hold NOT checked), entries without a version other than the
  project's own and local ones (NOT checked), versions that are not PEP 440. No
  `uv.lock` yet: `not checked: there is no uv.lock in … yet (uv creates it, then
  installs what it resolves); to check first: uv lock, then uv sync --locked`.
  `uv run` says such a line once per shell, then one dim line in a new shell, then
  nothing while the project is unchanged: its verdict is kept per lock in
  `~/.hiveguard/guard-uv-locks.tsv` (`HIVEGUARD_UV_LOCK_CACHE`; path, size, time and
  inode of the locks and `pyproject.toml` files up to the deciding one, the member folders at
  every glob level, the list's files and hiveguard's own checking code), so a repeat
  costs one `grep` and one `stat`. A listed verdict is never kept, and `uv sync`
  always checks in full. If the check itself fails (no verdict), the guard says `not
  checked … running unchecked` and uv runs; Ctrl-C during the check stops the
  command. Not checked, as uv installs nothing from the lock there: `uv run
  --no-sync`, `--no-project`, `--script` / `-s`, a `.py` / `.pyw` script with a closed
  inline-metadata block (`# /// script` … `# ///` in its first 64 KiB: uv installs the
  script's own dependencies, which are not checked; one dim line says so), `uv sync
  --dry-run`, `--check`, `--script`, and `UV_NO_SYNC` / `UV_NO_PROJECT` set true
  (both read by uv 0.13.13; `1`/`true`/`yes`/`on` is true, `0`/`false`/`no`/`off`
  false, and an empty value or `2` makes uv stop with an error).
  `uv run --with` and `uv add` get both checks, the names first; one block if either
  finds a listed package. The names line ("… uv runs as typed") is held until the lock
  has not stopped the command, then said just before the lock's line.
  **Not covered** by this check: whatever uv adds when it updates the lock in an
  ordinary `uv sync` / `uv run` (a changed constraint, a new dependency or member, an
  upgrade, another index or config): use `--frozen` / `--locked` or `hiveguard add
  uv` (for `uv add` / `uv remove`, which always re-lock: `hiveguard add uv`); a PEP 723
  script's own dependencies; what a git, URL or file entry holds; and a lock written
  in TOML spellings uv itself does not produce (refused as unreadable, not parsed).
- **go**: `go
  get`, `go install`, `go mod tidy` and `go mod download` only (the named modules first,
  then `go.mod`, except after `go install`, which builds outside the project); `go build` and every other command are untouched. **cargo**: `cargo
  audit` when it is installed.
- **A check that cannot run** (no `jq`, an unreadable list, no entries for the
  ecosystem, an older pip with nothing named) says `⚠ hiveguard: not checked: <reason>` in yellow the first
  time in a shell, then one dim line for the same reason (`hiveguard: not checked (as
  before): hiveguard's list has no entries for go`). A green line appears only after a
  real check against at least one entry.
- **Inside `hiveguard add`** the guard steps aside: `hiveguard add` sets
  `HIVEGUARD_GUARD_CONTEXT=add` for its own install, which it has already checked. The
  variable alone does not switch the guard off: it is honoured only in a
  non-interactive shell started by hiveguard's own `safe-add` (the one next to the
  guard, found by its real path among the shell and up to four processes above it,
  read from `ps` or `/proc`). Anywhere else, in the shell you type in or in a script a
  project's tooling runs, it is ignored and the guard checks, with one dim line:
  `hiveguard: HIVEGUARD_GUARD_CONTEXT=add is ignored: this shell was not started by
  hiveguard add; the guard checks this command`.

**Moving from bumblebee.** hiveguard no longer uses the bumblebee binary or its
`~/bumblebee-src` catalogue, and `BB_CATALOG` is no longer read (hiveguard says so once
when it is set). The guard's file is now `hiveguard-guard.sh`; an existing
`source …/bumblebee-guard.sh` line in `~/.zshrc` keeps working, because that file now
only loads the new guard: the installer counts it as connected and leaves the file
alone, and `hiveguard doctor` suggests the new line. To keep entries from an old catalogue, copy its `*.json` files into
`~/.hiveguard/compromised/`.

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

`hiveguard add` checks the **whole dependency tree** of what you are about to install —
the packages you name and everything they pull in — and installs only if that check
passed. The manager's own resolver works out the tree without installing and without
running code that comes with the candidate packages; osv-scanner then scans that tree;
a gate confirms the scanner really answered for all of it.

#### The problem it solves

Adding one package is rarely adding one package. `npm install express` brings in about
sixty others; a Python or Rust tool can bring hundreds. The vulnerable or malicious one is
usually somewhere in that tree, not the name you typed. Four things go wrong when a tool
tries to check this before the install:

1. **Only the named package is looked at.** A check that asks "is `express` vulnerable?"
   answers for one package out of sixty and prints "clean" for all of them.
2. **Finding out the tree can run the code you wanted to check.** Only the manager knows
   what it would install, and asking it is not free of side effects. pip builds a
   source-only package to read its dependencies. npm, pnpm and Yarn run the lifecycle
   scripts of a dependency that comes from git while they resolve — even with scripts
   turned off. A check that runs the candidate's code is already too late.
3. **A check that did not run looks like a clean one.** The scanner cannot reach its
   service, the lockfile has a form it cannot read, the resolver failed — and the output
   is "0 vulnerabilities". Nothing was found because nothing was looked at.
4. **What is installed is not what was checked.** Most managers resolve the tree again
   at install. A release published in the seconds between the check and the install is
   installed unchecked, after a "clean" line.

`hiveguard add` answers each of them: the whole tree is checked, as worked out by the
manager's own resolver; the resolver runs in a throwaway place with scripts, builds,
plugins and git switched off; every run ends in one of three outcomes, and "could not be
checked" stops the install instead of passing as clean; and the install is held to the
checked versions wherever the manager allows it — where it does not, the output says so.
Each manager needs its own way of doing this; the details are in
[`hiveguard add`, manager by manager](#hiveguard-add-manager-by-manager).

```bash
hiveguard add npm  react-router         # extra words go to the manager: hiveguard add npm react-router -D
hiveguard add npm  left-pad express -D  # every package named is checked, not only the first
hiveguard add pip  requests
hiveguard add uv   serena-agent         # uv tool install — the whole tree (the shell guard checks only the names)
hiveguard add uv   add httpx            # a dependency of the uv project in this folder
hiveguard add gem  nokogiri
hiveguard add cargo ripgrep
hiveguard add go   github.com/rakyll/hey
hiveguard add composer monolog/monolog

hiveguard add --check-only npm lodash@4.17.4   # run the check, print the outcome, never install
hiveguard add --force npm something            # install despite a malicious or critical finding (deliberate)
hiveguard add --allow-unchecked cargo ripgrep  # install although the check could not run (deliberate)
```

The scanner runs with `--no-resolve`: the tree comes from the manager, so the scan needs
no call to deps.dev, only OSV.

Managers: `npm pnpm yarn bun pip uv gem cargo go composer`.

#### Three outcomes

Every run ends in exactly one of three outcomes. There is no fourth, and no outcome
says "clean" for something that was not checked.

| Outcome | Line printed | What happens | Exit |
|---|---|---|:---:|
| **Checked and clean** | `✓ checked and clean — no known vulnerabilities in the tree` | installs | 0 |
| **Findings below the stop line** (known vulnerabilities, none malicious, none critical) | `⚠ findings: <n> known vulnerabilities in <p> packages (high: <h>), none critical — proceeding` | installs | 0 |
| **Findings: malicious (`MAL-`) or critical (CVSS ≥ 9)** | `✖ findings: MALICIOUS packages (MAL): <n> — install stopped. Override deliberately with --force` or `✖ findings: critical (CVSS≥9): <n> — install stopped. Override deliberately with --force` | stops; `--force` installs anyway | 1 |
| **Could not be checked** | `✖ NOT CHECKED — <reason>`, then a hint line where there is one | stops, nothing installed; `--allow-unchecked` installs anyway | 3 |

"Could not be checked" is anything that stops the check from answering for the whole
tree: the manager is not installed, the resolver failed, an argument the check does not
understand, a package form it does not cover (git, URL, file, alias), a project setup it
cannot copy safely, the scanner or the OSV service not answering for the whole tree, a
package in the scanned tree that comes from git (the scanner lists it, but a git source
is not covered), or the time limit. The reason is one concrete line carrying the tool's own message. The
default limit is 300 seconds per resolver call and per scan (`HIVEGUARD_ADD_TIMEOUT`).

#### Flags

| Flag | When it applies |
|---|---|
| `--check-only` | Run the check, print the outcome, never install. The exit code is the outcome's (0, 1 or 3), whatever other flags are present. |
| `--force` | **Only for findings.** Installs despite a malicious or critical finding. On "could not be checked" it does nothing and says so: `--force does not apply: it overrides findings, not a check that could not run`. |
| `--allow-unchecked` | **Only for "could not be checked".** Installs your command as you typed it, without a vulnerability check, and says so: `⚠ --allow-unchecked: installing WITHOUT a vulnerability check`. It has no effect on findings. When the request never reached an install command it says `--allow-unchecked does not apply: there is no install command for this request` and installs nothing. |

hiveguard's own flags go **before the first package** (before the manager name or right
after it); everything after the first package belongs to the manager.
`hiveguard add npm --force left-pad` is hiveguard's `--force`;
`hiveguard add npm left-pad --force` hands `--force` to npm — and since the check does
not know that npm flag, the run is "could not be checked" rather than a silent override.

#### Exit codes

| Exit | Meaning |
|:---:|---|
| 0 | Checked (clean, findings below the stop line, or a stop you overrode with its own flag) and, without `--check-only`, installed. Also "nothing to check" (pip: everything named is already present): the run prints `nothing to check: <reason> — nothing was installed` and installs nothing, under any flag. |
| 1 | Stopped: malicious or critical finding. |
| 2 | Usage error (no package given, unknown manager) — printed on stderr. |
| 3 | Stopped: could not be checked (nothing installed). |
| 4 | The check passed but the manager's install command failed; the line `✖ install failed (<command> exit <N>)` shows its exit code. |

#### After the install: the installed tree is compared with the checked one

For npm, pnpm, Yarn, bun, `uv add` and Composer inside a project, the manager resolves
again at install, so after an install that followed a passed check hiveguard reads the
lockfile the manager wrote in your project (read only, never run) and compares its
registry packages, name and version, with the checked tree. One line says how it went:
`installed tree equals the checked tree (<n> packages)`; or `⚠ the installed tree differs
from the checked tree: <n> packages were installed that the check did not see`, with the
list (the first 10, then `… and <m> more`), the line `the install has ALREADY happened:
install scripts of these packages may have run`, and an OSV scan of exactly those
packages, with its findings in the usual form; or `could not compare the installed tree
with the checked one: <reason>` (no lockfile after the install, a form the comparison does
not read, outside a project, a global install). Checked packages missing from the install
get one dim line.

Entries that do not come from a registry (workspace, local folder or file, git, an
archive URL, patched) have no name and version to scan. They are compared by what the
lockfile says about their source (for example the npm key, `resolved` and version; the
pnpm key; the yarn resolution; the uv source; the Composer dist or source reference). The
same set on both sides gives a dim line `<n> entries that do not come from a registry
(…) are the same in both trees; they cannot be scanned`. An entry the install brought
that was not in the checked tree (a new one, or one whose commit or address changed) means
the trees are not equal: `⚠ the installed tree differs from the checked tree: <n> entries
that do not come from a registry were installed that the check did not see`, the list,
and `these cannot be scanned (they have no registry name and version); the install has
ALREADY happened: their install scripts may have run`. A checked entry missing from the
install joins the dim line.

The exit code then follows the scan of the new packages: 0 when they are clean or below
the stop line; 1 on a malicious or critical finding (0 with `--force`); **3 with `✖ NOT
CHECKED after install: <reason>` when that scan cannot run, or with `✖ NOT CHECKED after
install: <n> installed entries do not come from a registry and were not in the checked
tree` — the install is already in place in both cases.** `--force` does not change the
second case; `--allow-unchecked` turns it into 0 with the yellow line `⚠
--allow-unchecked: keeping the install although the entries above were not checked`.
`--check-only` installs nothing and compares nothing;
an install under `--allow-unchecked` of a check that could not run prints nothing about
the comparison.

An interrupted run (Ctrl-C, terminate, hang-up) stops the manager and the scanner it
started, removes its temp folder, prints `✖ NOT CHECKED — hiveguard add was interrupted`
and `Nothing was installed.`, and exits 128 plus the signal number.

#### Examples

The counts and package lists below are illustrative; the lines around them are the real
ones.

A clean tree. `npm` was asked for `left-pad` with no version, so the install is pinned
to the version that was checked:

```
$ hiveguard add npm left-pad
hiveguard add: checking left-pad (npm) before installing
resolving the dependency tree without installing (npm; can take a few minutes)…
resolved by npm in a throwaway copy of this project (~/Projects/app) — your project was not touched
checked left-pad@latest = 1.3.0; installing exactly that
tree checked: 1 packages (npm)

✓ checked and clean — no known vulnerabilities in the tree
→ installing: npm install left-pad@1.3.0
```

Findings below the stop line install with a warning; a critical one stops:

```
$ hiveguard add --check-only npm lodash@4.17.4
  CRIT  lodash@4.17.4          GHSA-jf85-cpcp-j695,…

✖ findings: critical (CVSS≥9): 1 — install stopped. Override deliberately with --force
--check-only: skipping install
```

(The `hiveguard add: checking …`, `resolving …`, where and `tree checked: …` lines come
first, as above.) Without `--check-only` that run stops with exit 1; repeated with
`--force` it prints `--force: installing despite the findings above` and installs.

Could not be checked — here pip found no prebuilt package of that name, and it will not
build one from source to look inside (that would run the package's build code before
the check):

```
$ hiveguard add pip some-source-only-package
hiveguard add: checking some-source-only-package (pip) before installing
resolving the dependency tree without installing (pip; can take a few minutes)…

✖ NOT CHECKED — pip could not resolve the tree from prebuilt packages only (exit 1): ERROR: No matching distribution found for some-source-only-package
  a package that exists only as source cannot be checked without running its build code — or the name is misspelt
Nothing was installed. To install without this check, repeat the command with --allow-unchecked
```

(exit 3). Where the project already had vulnerabilities before this add, they are shown
in one dim line — `already in your project and unchanged by this add: <n> packages with
known vulnerabilities — not counted here, see the daily report (or run: hiveguard scan)` —
and do not change the outcome: only what this add brings or changes can stop it. A
project with no lockfile has no "before", so every package in the tree counts; the
output says so.

#### Command forms per manager

Every word you type is read against a short list before the manager starts; anything
the check does not understand ends the run as "could not be checked"
(`'<word>' is not understood by the check (<manager>)`) instead of being passed through
unread. A spec in a form the check does not cover (git, URL, file, path, alias) is
refused with `'<spec>' is not a registry package (git, URL, file and alias installs are
not covered)`.

| You type | The install that runs |
|---|---|
| `hiveguard add npm <pkg[@range]…>` | `npm install …` |
| `hiveguard add pnpm <pkg[@range]…>` | `pnpm add …` |
| `hiveguard add yarn <pkg[@range]…>` | `yarn add …` |
| `hiveguard add bun <pkg[@range]…>` | `bun add …` |
| `hiveguard add pip <requirement…>` | `<python> -m pip install … --only-binary=:all:` plus the checked versions |
| `hiveguard add uv <tool> [--with <pkg>]…` | `uv tool install … --no-build` |
| `hiveguard add uv add <pkg…>` | `uv add … --no-build`, with the checked versions as constraints |
| `hiveguard add gem <gem…>` | `gem install …` |
| `hiveguard add cargo <crate[@version]…>` | `cargo install …` (pinned; `--locked` when the published lockfile was checked) |
| `hiveguard add go <package[@version]…>` | `go install …` (pinned to the checked version outside a project) |
| `hiveguard add composer <vendor/package[:constraint]…>` | `composer require …` |

The flags each manager's check understands are listed in
[`hiveguard add`, manager by manager](#hiveguard-add-manager-by-manager).

#### Requirements

`hiveguard add` needs `osv-scanner` and `jq` on your `PATH` (both arrive with the
Homebrew install), the manager you are adding with, and `shasum` (part of macOS). Some
managers need a little more: `cargo` also needs `curl` and `tar` (to read the lockfile a
crate was published with), `pip` needs a Python 3.7 or newer (the one that will install;
`VIRTUAL_ENV` is honoured) with pip 22.2 or newer in it, and Composer needs `jq`. A
missing tool is a "could not be checked" with the reason `<tool> is not installed`.

### `hiveguard scan` — scan on demand

```bash
hiveguard scan                 # scan the project in the current directory
hiveguard scan ~/Projects/app  # scan a specific project
hiveguard scan --global        # scan global installs (npm -g, uv tools)
hiveguard scan --no-refresh    # skip refreshing the downloaded list of compromised packages
```

`scan` prints osv-scanner's table and writes no report. It remembers the last check
(folder, time, whether the scanner answered, how many folders had findings) in
`~/.hiveguard/manual-scan.json`, which `hiveguard status` shows as "Last manual check".
A manual check is not the daily scan: it does not count for "Protection".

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

**`rc=127` and "OSV refused this network address".** Exit 127 is osv-scanner's own
code for a general error, not a missing command. Its most common cause is OSV refusing
the machine's IPv4 exit address (HTTP 403 from `api.osv.dev`), usually behind a VPN or
proxy. `daily`, `scan` and `add` then say so in plain words, followed by one line from a
quick check of which address family OSV answers ("Over IPv6 OSV answers; over IPv4 it
refuses."). Turn the VPN off or exclude `api.osv.dev` from it, then run again.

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

Strict mode composes with the [shell guard](#the-shell-guard) in either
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
daily-scan agent, whether the shell guard is connected (by the installer's rule above:
your shell's profile files, either file name, the named file must exist; ✖ with the
lines to add when not — `--fix` never writes the profile),
hiveguard's list of compromised packages (the folder, your files' form, the download's
age and last error, `jq`, and a canary: a built-in test list that must give exactly one
hit; a dataset that was never downloaded while downloading is on is ✖, since installs
are not compared with it; with downloading switched off it is only a note), strict mode
(enabled but the hook not sourced is flagged as broken), and the prerequisites. Each line is ✓ (healthy)
/ ! (worth noting) / ✖ (broken).

**Package managers' own protections.** For each of npm, pnpm, Yarn, Bun and uv that is
installed, `doctor` also shows whether the package manager's own supply-chain
protections are on, and the exact command to turn on one that is off:

| Tool | Install scripts of dependencies | New versions wait before they install |
|---|---|---|
| npm | `ignore-scripts`; npm 12 runs them only for packages you approve | `min-release-age` (days, npm 11.10 and newer) |
| pnpm | blocked by default since pnpm 10 (unless `dangerouslyAllowAllBuilds`) | `minimumReleaseAge` (minutes, pnpm 10.16 and newer; 1 day by default since pnpm 11, but soft until you set it: an exact fresh version still installs) |
| Yarn | `enableScripts` (off by default since Yarn 4.14); Yarn 1: `ignore-scripts` | `npmMinimalAgeGate` (a bare number is minutes; Yarn 4.10 and newer; on by default since 4.15, the default duration varies by version) |
| Bun | run only for trusted packages (`trustedDependencies`) | `minimumReleaseAge` in `~/.bunfig.toml` (seconds, Bun 1.3 and newer) |
| uv | — | `exclude-newer` in `~/.config/uv/uv.toml` (a duration such as `"1 day"`: uv 0.9.17 and newer) |

A waiting period also holds back a fresh security fix, so every hint names the tool's
exception list for an urgent update (`min-release-age-exclude`,
`minimumReleaseAgeExclude`, `npmPreapprovedPackages`, `minimumReleaseAgeExcludes`,
`exclude-newer-package`). This section is information only: `doctor` never changes
these settings (`--fix` included), an off protection is a note and never turns the
verdict or the health line under `hiveguard help` to a warning, and an older version
that lacks a setting is named ("needs pnpm ≥ 10.16"). The settings are read without
network and without installing anything: the version and npm's and pnpm's own
`config get`, run with a 5-second limit and corepack downloads off, and Yarn's, Bun's
and uv's user-wide config files. In the worst case, when every tool hangs until its
limit, the section adds about 50 seconds to `doctor`. Only your user-wide settings are read; a project's own
config can differ. A tool whose answer cannot be read gets one line, "could not read
<tool> settings"; a tool that is not installed is not mentioned. pip is not covered: it
has no comparable setting worth a machine-wide default.

`--fix` only ever performs **safe, reversible** repairs: it removes obsolete `~/bin`
symlinks that hiveguard itself created (the retired standalone command names and the `hg`
alias), and boots out + removes a launchd agent that points at a missing or foreign
install. It **never** edits `~/.zshrc` and **never** removes a non-symlink file — those
are printed as instructions for you to apply.

### `hiveguard status` — machine-readable snapshot

```bash
hiveguard status          # a few lines: last daily scan, last manual check, new findings, protection health
hiveguard status --json   # the same facts as one versioned JSON document
```

Read-only — it never writes a file, never prunes an expired strict-mode pause, and never
calls `launchctl` with anything but `print`. `--json` prints the schema-versioned
contract described in [`docs/status-json.md`](docs/status-json.md): last scan
outcome, the findings still needing attention (with report anchors for `daily --open
--at`), whether the scheduled scan is configured and loaded, and strict mode's blocked
and paused projects, and the last manual check (`hiveguard scan`). This is the
document the [companion menu bar app](#companion-menu-bar-app) polls.

"Last scan" and "Protection" are about the **daily** scan only. Before it has run once,
status says "No daily scan has completed yet" with a hint: `hiveguard scan` checks one
project and is not counted there; run `hiveguard daily <folder>…` now, or set the
daily scan up with `hiveguard schedule`. The last `hiveguard scan` gets its own line,
"Last manual check (hiveguard scan): <folder> — <time> — <result>", and does not change
"Protection".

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
   (It won't touch `~/.zshrc` — if `doctor` flags the shell guard line, update it by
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
| `config` | Your settings, one `key=value` per line, read as data (never run); the last line with a key wins. Keys include `strict_commands_extra=` (strict mode) and `composer_trusted_plugins=` (Composer plugins `hiveguard add` lets run, see the Composer notes) and `update_reminder=0` (no update line in new terminals, see [Updating](#updating)). Override with `HIVEGUARD_CONFIG`. |
| `osv-projects.html` | The latest daily report. |
| `osv-daily.log` | One line per scan (counts + new/resolved). |
| `osv-acks.json` | Your acknowledgements (advisory-scoped mutes). |
| `osv-last-scan.json` | The scan state / diff baseline — how "new since last scan" is computed — and, under `render`, the saved findings the report is rebuilt from by `hiveguard daily --render` and, where known, each package's origin. Override with `HIVEGUARD_STATE`. |
| `osv-run.json` | Outcome of the last daily run that reached the scan step — ok/failed, counts, the findings new in that run, still-unseen ones carried over until the report is opened, and every active finding of the run. What `hiveguard status` reads. Override `HIVEGUARD_RUN`. |
| `manual-scan.json` | The last manual check (`hiveguard scan`) that reached the scanner — folder (or `global installs`), time, ok/failed, the scanner's exit code, folders with findings. Shown by `hiveguard status`; not a daily scan. Override `HIVEGUARD_MANUAL_SCAN`. |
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
| `latest-release` | The latest hiveguard release the last lookup found — one line `X.Y.Z <epoch>` — read by the update reminder, `status` and `doctor`. `latest-release.tried` holds the time of the last attempt (the once-a-day limit). Override `HIVEGUARD_LATEST_RELEASE`. |
| `installed-version` | The installed release of a source install (`X.Y.Z`), written by the installer, `hiveguard update` and each lookup, so a new terminal needs no `git` to know it. Override `HIVEGUARD_INSTALLED_VERSION`. |

---

## How `hiveguard add` resolves without installing

For every manager the tree comes from the manager's **own resolver**, run so that it
writes only into a throwaway folder and runs no code from the candidate packages.
Your project is never touched: inside a project the resolver works in a copy of it. If
the project holds something the copy cannot reproduce faithfully (a local `replace`,
a pnpm or Yarn plugin file, a settings variable that moves the manager's reads or
writes), the run stops as "could not be checked" with that reason.

**Git is switched off during the check** (not during the install) for npm, pnpm, yarn
and bun: a stand-in `git` records every call, and git's own environment switches are
set. Real Yarn 1, Yarn 3 and 4, npm and pnpm run a git dependency's lifecycle scripts
while they resolve, even with scripts turned off, so any repository access during the
check ends the run as `<manager> needed a git repository to resolve the tree (…);
packages fetched from git are not covered` — even when the manager exits 0, because an
optional git dependency would otherwise vanish from the tree. Corepack's download
prompt is off during the check, so a cold Corepack does not hang.

**Lockfile entries.** For npm, pnpm, yarn and bun the resulting lockfile is read entry
by entry, and the run stops on a git source, an entry that is not a registry package, an entry without an
integrity checksum (npm, pnpm), an entry the check cannot read, an archive URL the
project did not name before the add, and an archive whose URL names another package or
version than the entry. A registry-form URL passes only when name and version match and
its host is `registry.npmjs.org`, `registry.yarnpkg.com`, a registry configured for the
run, or a host already in the project's lockfile before the add.

**Where the install runs.** When the check passes (or you override it with the flag that
applies), the real install runs in your own shell environment, from the folder where you
typed the command (pip is the exception: it runs from an empty folder, see its block
below). The [shell guard](#the-shell-guard) is loaded for it when its file is found:
after a check it steps aside with one line (add checked the whole tree itself); an
unchecked install (`--allow-unchecked`) gets the guard's own checks. hiveguard says
`hiveguard's shell guard not found — installing without it` when the file is missing.
The check itself never goes through the guard. A `pip` install runs as `python -m pip` with the
interpreter's full path, which the guard's wrappers (by name) do not see; the run says on every path whether the
checked versions were compared with the list (`… hiveguard compared the checked
versions with its list of compromised packages instead (N entries for Python in
<folder>: <sources and age>)`, `… its list of compromised packages was not consulted
(<why>); this install is checked by hiveguard only`, or `… an unchecked install is
checked by nothing`).
For every manager but cargo hiveguard compares the checked tree with
[hiveguard's list of compromised packages](#hiveguards-list-of-compromised-packages)
before the install (OSV, which the scan reads, knows few of the list's Packagist,
RubyGems and Go entries); each manager's block below has the rules. cargo is not
compared: the list has no ecosystem for crates. `hiveguard add` never downloads the
list; when the downloaded copy for npm or PyPI is missing or older than 7 days, a note
says so. Notes print once per run.

---

## `hiveguard add`, manager by manager

Each block has the same parts: how the tree is obtained, what the scanner gets, whether
the install is held to what was checked, the flags the check understands, the usual
reasons for "could not be checked", and what a clean answer still leaves open. Click a
manager to open it.

<details>
<summary><b>npm</b> — lockfile-only install in a copy of the project; a package typed without a version is pinned</summary>

- **How the tree is obtained.** `npm install <pkgs> --package-lock-only --ignore-scripts
  --no-audit --no-fund` in a copy of the project (an empty project outside one, or with
  `-g`). Git is switched off for the check.
- **What the scanner gets.** The resulting `package-lock.json`, after it has been read
  entry by entry (see "Lockfile entries" above).
- **Is the install what was checked?** Partly. A package typed bare or with a dist-tag
  is installed as `name@<checked version>`. A range you typed is installed as typed, and
  every dependency is resolved again by npm at install; a release published in between
  was not checked. The run says so (`<name>@<typed> is installed as typed: …`,
  `dependencies of the named packages resolve again at install`). Afterwards the
  `package-lock.json` npm wrote is compared with the checked tree, and new packages are
  scanned (see "After the install" above).
- **Flags the check understands.** `-D --save-dev -E --save-exact -S --save -P
  --save-prod -O --save-optional --save-peer --no-save --legacy-peer-deps`,
  `--registry <url>`, `-w` / `--workspace <name>`, `-g` / `--global`.
- **hiveguard's list of compromised packages.** Before the install, every package of the checked tree
  (the registry packages of the checked lockfile) is compared with
  [hiveguard's list of compromised packages](#hiveguards-list-of-compromised-packages), the
  entries of ecosystem `npm`; names exactly (a scope and the case count), versions as written; a listed version `*` (`null` in the Datadog dataset) matches
  every version. A listed package is a malicious finding, as for pip: `✖ <name>@<version>
  is on hiveguard's list of compromised packages (<source>)`, nothing
  installed, exit 1, `--force` overrides it. The run says `note: hiveguard compared the
  checked versions with its list of compromised packages (N
  entries for npm in <folder>: <sources and age>)`, or `… was not consulted (<why>)`; a list
  that cannot be read never stops the run.
  After the install, the packages the install added are compared too: a listed one
  ends the run with `✖ findings in the packages added at install: on hiveguard's
  list of compromised packages: N — they are installed; remove them`
  (exit 1; `--force` accepts it).
- **Usual reasons for "could not be checked".** A git, URL, file or alias spec — named,
  or anywhere in the project's dependencies, overrides or the resulting lockfile; a flag
  the check does not know; `npm_config_*`-style variables set; installed packages but no
  lockfile; a lock entry without an integrity checksum; a registry named only by a
  `--registry` word or in npm's global npmrc (its host is not among the allowed archive
  hosts).
- **What a clean answer leaves open.** Install scripts are not run by the check; at
  install time they run as the manager runs them (the shell guard steps aside inside
  `hiveguard add`).

</details>

<details>
<summary><b>pnpm</b> — lockfile-only add with store and caches in the temp folder; saves an exact version</summary>

- **How the tree is obtained.** `pnpm add <pkgs> --lockfile-only --ignore-scripts
  --ignore-pnpmfile`, with its store, caches and store lock files inside the run's temp
  folder; nothing is left in `/tmp`. Git is switched off for the check.
- **What the scanner gets.** The resulting `pnpm-lock.yaml`, read entry by entry.
- **Is the install what was checked?** As npm: a bare package is pinned, ranges and
  dependencies resolve again at install. Because the pin is typed as `name@1.3.0`, pnpm
  **saves exactly `1.3.0` to `package.json`, not a `^` range**; the run says so. Edit the
  line if you want the range back. Afterwards the installed `pnpm-lock.yaml` is compared
  with the checked tree (peer suffixes such as `1.3.0(react@18.0.0)` are the same version).
- **Flags the check understands.** `-D --save-dev -P --save-prod -O --save-optional
  --save-peer -E --save-exact -w --workspace-root`, `-g` / `--global`.
- **Workspaces.** A pnpm workspace is checked. Some pnpm versions (9, 10, 11.23) resolve
  a workspace only by installing it: they download the packages into the check's temp
  copy, with scripts off, and the run says so in a note line; the copy is deleted
  afterwards and nothing is left outside the run's folder (listed on Linux and on
  macOS). pnpm 12 only writes the lockfile.
- **hiveguard's list of compromised packages.** Before the install, every package of the checked tree
  (the registry packages of the checked lockfile) is compared with
  [hiveguard's list of compromised packages](#hiveguards-list-of-compromised-packages), the
  entries of ecosystem `npm`; names exactly (a scope and the case count), versions as written; a listed version `*` (`null` in the Datadog dataset) matches
  every version. A listed package is a malicious finding, as for pip: `✖ <name>@<version>
  is on hiveguard's list of compromised packages (<source>)`, nothing
  installed, exit 1, `--force` overrides it. The run says `note: hiveguard compared the
  checked versions with its list of compromised packages (N
  entries for npm in <folder>: <sources and age>)`, or `… was not consulted (<why>)`; a list
  that cannot be read never stops the run.
  After the install, the packages the install added are compared too: a listed one
  ends the run with `✖ findings in the packages added at install: on hiveguard's
  list of compromised packages: N — they are installed; remove them`
  (exit 1; `--force` accepts it).
- **Usual reasons for "could not be checked".** A `pnpmfile` or hook file;
  `modulesDir` or `virtualStoreDir` settings; git, URL or file specs, also in catalogs
  and `pnpm-workspace.yaml`; `npm:` alias keys in the lock.
- **What a clean answer leaves open.** As npm. Corepack may download the project's
  pinned pnpm release during the check without saying so.

</details>

<details>
<summary><b>yarn</b> — Yarn 1, 3 and 4; the generation is read from the project; saves an exact version</summary>

- **How the tree is obtained.** Yarn 1: `yarn add … --ignore-scripts` with modules and
  cache in the temp folder. Yarn 3 and 4: `yarn add … --mode=update-lockfile` with
  scripts and the global cache off. Which one applies is read from `yarn --version` in
  the project. Git is switched off for the check, and Corepack's download prompt is off,
  so a cold Corepack does not hang.
- **What the scanner gets.** The resulting `yarn.lock`, read entry by entry.
- **Is the install what was checked?** As npm: a bare package is pinned, ranges and
  dependencies resolve again at install. Yarn saves the exact version it was given to
  `package.json`, not a range; the run says so. Afterwards the installed `yarn.lock`
  (Yarn 1 or Berry; an `npm:` alias counts as the package it names) is compared with the
  checked tree.
- **Flags the check understands.** `-D --dev -P --peer -O --optional -E --exact -T
  --tilde -W --ignore-workspace-root-check`.
- **hiveguard's list of compromised packages.** Before the install, every package of the checked tree
  (the registry packages of the checked lockfile) is compared with
  [hiveguard's list of compromised packages](#hiveguards-list-of-compromised-packages), the
  entries of ecosystem `npm`; names exactly (a scope and the case count), versions as written; a listed version `*` (`null` in the Datadog dataset) matches
  every version. A listed package is a malicious finding, as for pip: `✖ <name>@<version>
  is on hiveguard's list of compromised packages (<source>)`, nothing
  installed, exit 1, `--force` overrides it. The run says `note: hiveguard compared the
  checked versions with its list of compromised packages (N
  entries for npm in <folder>: <sources and age>)`, or `… was not consulted (<why>)`; a list
  that cannot be read never stops the run.
  After the install, the packages the install added are compared too: a listed one
  ends the run with `✖ findings in the packages added at install: on hiveguard's
  list of compromised packages: N — they are installed; remove them`
  (exit 1; `--force` accepts it).
- **Usual reasons for "could not be checked".** Yarn 2, or 5 and later; a Yarn plugin or
  `packageExtensions`; a `yarnPath` outside the project, or settings that move reads or
  writes; `YARN_*` variables; `yarn global add` (not covered at all); git, URL or file
  specs.
- **What a clean answer leaves open.** As npm. Corepack may download the project's
  pinned Yarn release during the check without saying so.

</details>

<details>
<summary><b>bun</b> — lockfile-only add; settings that move bun's cache stop the check</summary>

- **How the tree is obtained.** `bun add <pkgs> --lockfile-only --ignore-scripts`. Git is
  switched off for the check.
- **What the scanner gets.** The resulting `bun.lock`, read entry by entry.
- **Is the install what was checked?** As npm: a bare package is pinned, ranges and
  dependencies resolve again at install. Afterwards the installed `bun.lock` is compared
  with the checked tree.
- **Flags the check understands.** `-d --dev --optional --peer -E --exact`,
  `--registry <url>`, `-g` / `--global`.
- **hiveguard's list of compromised packages.** Before the install, every package of the checked tree
  (the registry packages of the checked lockfile) is compared with
  [hiveguard's list of compromised packages](#hiveguards-list-of-compromised-packages), the
  entries of ecosystem `npm`; names exactly (a scope and the case count), versions as written; a listed version `*` (`null` in the Datadog dataset) matches
  every version. A listed package is a malicious finding, as for pip: `✖ <name>@<version>
  is on hiveguard's list of compromised packages (<source>)`, nothing
  installed, exit 1, `--force` overrides it. The run says `note: hiveguard compared the
  checked versions with its list of compromised packages (N
  entries for npm in <folder>: <sources and age>)`, or `… was not consulted (<why>)`; a list
  that cannot be read never stops the run.
  After the install, the packages the install added are compared too: a listed one
  ends the run with `✖ findings in the packages added at install: on hiveguard's
  list of compromised packages: N — they are installed; remove them`
  (exit 1; `--force` accepts it).
- **Usual reasons for "could not be checked".** `BUN_*` variables; `bun.lockb` (the
  binary lockfile); a `.env` file with a line the check cannot read as a setting (a
  multi-line quoted value stops every `bun add` in that folder), or one that sets
  `BUN_INSTALL_CACHE_DIR` or `BUN_INSTALL`; a `bunfig.toml` that sets the install cache
  folder; git, URL or file specs.
- **What a clean answer leaves open.** `bun add -g` checks only the new package, not
  what is already installed globally.

</details>

<details>
<summary><b>pip</b> — dry run with prebuilt packages only, from an empty folder; the whole tree is pinned</summary>

- **How the tree is obtained.** `<python> -m pip install … --only-binary=:all: --dry-run
  --report`, with the Python that will install (`VIRTUAL_ENV`, else `python3`). Prebuilt
  packages only: pip would have to run a source-only package's build code to read its
  dependencies. **pip runs from an empty folder** inside the run's temp folder — for the
  check and for the install — so no file of your project can load in place of pip's own
  code, on any Python version; relative paths typed in the command are made absolute
  first.
- **What the scanner gets.** The packages the install would add or upgrade, as a pinned
  requirements list.
- **Is the install what was checked?** **Yes, the whole tree.** The install is `-m pip
  install … --only-binary=:all:` plus `name==version` for every checked package.
- **Flags the check understands.** `-r` / `-c <file>`, `--pre --prefer-binary -U
  --upgrade --user --no-deps --force-reinstall -I --ignore-installed
  --break-system-packages --no-cache-dir -q -v`, `-i` / `--index-url`,
  `--extra-index-url`, `--trusted-host`, `--only-binary :all:`, `-t` / `--target`,
  `--prefix`, `--upgrade-strategy`.
- **hiveguard's list of compromised packages.** The install runs as `python -m pip`,
  which the shell guard's `pip` wrapper does not see. So hiveguard compares every
  checked `name==version` with
  [the list](#hiveguards-list-of-compromised-packages) before the install, the entries
  for Python. Names
  are compared in PyPI's normal form (`Charset_Normalizer` is `charset-normalizer`),
  versions as written; a listed version `*` (`null` in the Datadog dataset) matches every version. A listed package counts as a malicious finding: the line
  `✖ <name>@<version> is on hiveguard's list of compromised packages
  (<source>)`, nothing installed, exit 1; `--force` overrides it like any malicious
  finding (if the scan itself could not run as well, `--allow-unchecked` is needed
  too). A clean comparison says `hiveguard compared the checked versions with its
  list of compromised packages instead (N entries for Python in <folder>: <sources and
  age>)`. When the folder is missing or unreadable, the list is empty, or a file in it
  is not valid JSON, the run goes on and says the list was not consulted and why; a listed package found in the files
  that could be read still stops the run. An install after a refused argument
  (`--allow-unchecked`) compares nothing.
- **Usual reasons for "could not be checked".** A source-only package; a local path,
  archive, URL, `-e` or `@` reference; Python older than 3.7; pip older than 22.2 (it
  has no `--dry-run`; a virtual environment made by macOS's own Python 3.9 starts with
  pip 21.2.4 — the run names the command that upgrades it, and never upgrades pip
  itself); a relative path in pip's
  configuration or in `PYTHONPATH`, `PYTHONHOME`, `PYTHONUSERBASE` or
  `PYTHONPYCACHEPREFIX` (it would name another place from the empty folder; give it as an
  absolute path); a uv-managed environment; a named package missing from pip's own
  report of the tree.
- **What a clean answer leaves open.** Packages that are already installed (the output
  says *already installed packages were not checked*); when everything named is already
  satisfied the run installs nothing, so `-U` on a satisfied package does not upgrade. A
  requirements file that changes between the check and the install. An absolute `PYTHONPATH` that points into a project, and
  `.pth` files in site-packages. After a refused argument, `--allow-unchecked` installs
  from your own folder with the words as typed; below Python 3.11 with a shadowing file
  in the folder that override does not apply.

</details>

<details>
<summary><b>uv</b> — two forms: <code>uv add</code> installs the checked versions, the tool form resolves again</summary>

- **How the tree is obtained.** Tool form (`hiveguard add uv <tool>`): `uv tool install …
  --no-build`, resolved for a new tool environment. Project form (`hiveguard add uv add
  <pkg>`): `uv add … --no-build` in a copy of the project.
- **What the scanner gets.** The resulting tool tree, or the project's `uv.lock`.
- **Is the install what was checked?** **`uv add`: yes, the whole tree.** The install
  gets the checked versions as a constraints file, and `pyproject.toml` keeps what you
  typed. Your own `UV_CONSTRAINT` files still apply. When `uv.lock` holds two versions of
  one package (a project that allows a wide Python range, or a split by platform), each
  version is passed with the Python or platform range `uv.lock` gives it, so the install
  is held per range. The exception: if that range is missing or cannot be read safely,
  no constraints are passed and the run says the install is not held to the checked
  versions. After a `uv add` the installed `uv.lock` is compared with the checked tree
  (names folded as PyPI folds them; two versions of one package are two entries).
  **Tool form: no** — uv resolves again at install, and the run says so; nothing is
  compared.
- **Flags the check understands.** Tool form: `--with <pkg>` (one tool per run;
  `--with a,b` is split, and any piece that is not a plain spec is refused). Project
  form: `--dev`, `--group`, `--optional`, `--package`, `--index <https url>`.
- **hiveguard's list of compromised packages.** Before the install, every package of the checked tree
  (`uv add`: the checked `uv.lock`; the tool form: the checked requirements list) is compared with
  [hiveguard's list of compromised packages](#hiveguards-list-of-compromised-packages), the
  entries of ecosystem `pypi`; names in PyPI's normal form, versions as written; a listed version `*` (`null` in the Datadog dataset) matches
  every version. A listed package is a malicious finding, as for pip: `✖ <name>@<version>
  is on hiveguard's list of compromised packages (<source>)`, nothing
  installed, exit 1, `--force` overrides it. The run says `note: hiveguard compared the
  checked versions with its list of compromised packages (N
  entries for Python in <folder>: <sources and age>)`, or `… was not consulted (<why>)`; a list
  that cannot be read never stops the run.
  After a `uv add`, the packages the install added are compared too (exit 1 on a hit;
  `--force` accepts it).
- **Usual reasons for "could not be checked".** Source-only packages (`--no-build`); uv
  environment variables and user or system config; the project form with no
  `pyproject.toml`; a constraints flag of your own on the command line; `uv pip …` and
  `uv tool …` as first words (use the two forms above; a tool literally named `add` or
  `pip` is reachable with a version spec, for example `hiveguard add uv 'add>=0'`).
- **What a clean answer leaves open.** For the tool form, a release published between
  the check and the install. uv also remembers the tool form's `--no-build`, so a later
  `uv tool upgrade` takes only releases that ship a ready-made wheel; the run says so,
  and `uv tool install <tool> --reinstall`, run yourself, lifts it. `uv pip install` has
  no `hiveguard add` form; typed in the terminal, the shell guard checks only the package
  names on it (and in its `-r` files), not their dependencies.

</details>

<details>
<summary><b>gem</b> — <code>gem install --explain</code>, which installs nothing; resolves again at install</summary>

- **How the tree is obtained.** `gem install --explain <args>`.
- **What the scanner gets.** A minimal `Gemfile.lock` of every gem the install would
  use, including already installed ones at their installed version.
- **Is the install what was checked?** **No.** `gem install` resolves again, and the run
  says so.
- **Flags the check understands.** The long and short options of `gem install` in a
  table the check holds. `--ignore-dependencies`, `--local`, `--both`, `--file`,
  `--source`, `--clear-sources` and `--no-explain` are refused.
- **hiveguard's list of compromised packages.** Before the install, every package of the checked tree
  (the gems of the explain list) is compared with
  [hiveguard's list of compromised packages](#hiveguards-list-of-compromised-packages), the
  entries of ecosystem `rubygems`; names in lower case, versions as written; a listed version `*` (`null` in the Datadog dataset) matches
  every version. A listed package is a malicious finding, as for pip: `✖ <name>@<version>
  is on hiveguard's list of compromised packages (<source>)`, nothing
  installed, exit 1, `--force` overrides it. The run says `note: hiveguard compared the
  checked versions with its list of compromised packages (N
  entries for RubyGems in <folder>: <sources and age>)`, or `… was not consulted (<why>)`; a list
  that cannot be read never stops the run.
- **Usual reasons for "could not be checked".** An option the table does not hold;
  `--local`, `--source`, `-g`; `RUBYGEMS_GEMDEPS` set; a gemrc with another source or
  default arguments; `.gem` files in the folder.
- **What a clean answer leaves open.** A release published between the check and the
  install. Native extensions are compiled at install, which the check did not run.
- **macOS system Ruby.** Its gems live in `/Library/Ruby/Gems/2.6.0`, which only root
  may write, and its RubyGems (3.0) does not fall back to your home folder: the check
  passes and the install fails (exit 4). The run then says that Ruby's gem folder is
  not writable by you. Repeat with `--user-install`, or use a Ruby of your own (rbenv,
  Homebrew). hiveguard never adds the flag for you and never uses `sudo`.

</details>

<details>
<summary><b>cargo</b> — two trees per crate; <code>--locked</code> is added when the published lockfile was checked</summary>

- **How the tree is obtained.** Two trees per crate: a fresh `cargo generate-lockfile`,
  and the lockfile the crate was published with, read from the crate's archive. Before
  any cargo call the config files the install would read are read too.
- **What the scanner gets.** Both trees.
- **Is the install what was checked?** **The crate: yes** (`name@<checked version>`).
  **Its dependencies: only with `--locked`**, which hiveguard adds when the published
  lockfile was checked. You then get the dependency versions the author published; they
  can be older than what a plain `cargo install` would pick, but they are the ones that
  were scanned. When no lockfile was published, cargo resolves the dependencies again at
  install, and the run says so.
- **Flags the check understands.** `--version`, `--features` / `-F`,
  `--no-default-features`, `--locked --bins --debug -q -v`, `--bin`, `--profile`, `-j`,
  `--root`. `--git`, `--path`, `--registry`, `--index`, `--all-features` and `--example`
  are refused.
- **Usual reasons for "could not be checked".** `--git`, `--path`, `--registry`,
  `--index`; `CARGO_REGISTRY_DEFAULT` set; a cargo config file (cargo home, or `.cargo/`
  from the current folder upward) that sets `registry.default` or replaces crates.io; a
  missing `curl`, `tar` or `shasum`.
- **What a clean answer leaves open.** Build scripts run at install, not at the check.
  `CARGO_SOURCE_*` and `CARGO_REGISTRIES_*` variables are not read. With `--locked`, a
  finding in the fresh tree still stops the add although the published tree is the one
  installed.

</details>

<details>
<summary><b>go</b> — resolved in an empty module, or with a copy of your project's <code>go.mod</code></summary>

- **How the tree is obtained.** The `go install` targets are resolved in an empty module
  (a version is named, or none is given outside a project), or with a copy of your
  project's `go.mod` and `go.sum` (no version given inside a project). The check pins
  `GOTOOLCHAIN=local`.
- **What the scanner gets.** The resulting module list.
- **Is the install what was checked?** **Yes** when a version is named or no project is
  involved: the checked version is installed, and without a version outside a project
  that is the newest one. Inside a project the tool is built with your project's
  versions, as checked.
- **Flags the check understands.** `-v -x -trimpath`, `-ldflags`, `-gcflags`, `-tags`.
  Name a version on every package or on none.
- **hiveguard's list of compromised packages.** Before the install, every package of the checked tree
  (the `require` lines of the checked `go.mod`) is compared with
  [hiveguard's list of compromised packages](#hiveguards-list-of-compromised-packages), the
  entries of ecosystem `go`; module paths exactly, a leading `v` dropped on both sides (`v1.3.3` and `1.3.3` match); a listed version `*` (`null` in the Datadog dataset) matches
  every version. A listed package is a malicious finding, as for pip: `✖ <name>@<version>
  is on hiveguard's list of compromised packages (<source>)`, nothing
  installed, exit 1, `--force` overrides it. The run says `note: hiveguard compared the
  checked versions with its list of compromised packages (N
  entries for Go in <folder>: <sources and age>)`, or `… was not consulted (<why>)`; a list
  that cannot be read never stops the run.
- **Usual reasons for "could not be checked".** `go.work`; a local `replace` (also
  `replace => ./dir`); a `GOFLAGS` that changes the build; a mix of versioned and
  unversioned targets; a module that needs a newer Go than the one installed.
- **What a clean answer leaves open.** The Go toolchain and standard library are not
  covered: the output says so, or says that your toolchain has known advisories and
  should be updated; those never stop the add. A `GOTOOLCHAIN` setting of yours is not
  read. With `--allow-unchecked` inside a project and a module that is not in `go.mod`,
  the unchecked command is the typed target at `@latest`.

</details>

<details>
<summary><b>Composer</b> — <code>composer require</code> without install, scripts or plugins; resolves again at install</summary>

- **How the tree is obtained.** `composer require --no-install --no-scripts --no-plugins
  --no-interaction` in a copy of the project's `composer.json` and `composer.lock` (an
  empty project if there is none), with an empty Composer home.
- **What the scanner gets.** The resulting `composer.lock`.
- **Is the install what was checked?** **No.** `composer require` resolves again, and
  the run says so. Inside a project, the installed `composer.lock` (`packages` and
  `packages-dev`) is then compared with the checked tree and new packages are scanned.
- **Flags the check understands.** `--dev -w --update-with-dependencies -W
  --update-with-all-dependencies --prefer-stable --prefer-lowest --ignore-platform-reqs
  --ignore-platform-req=<x> --sort-packages`.
- **hiveguard's list of compromised packages.** Before the install, every package of the checked tree
  (the checked `composer.lock`) is compared with
  [hiveguard's list of compromised packages](#hiveguards-list-of-compromised-packages), the
  entries of ecosystem `packagist`; names in lower case, a leading `v` dropped on both sides (Composer writes a tag as `v3.4.5` or `3.4.5`); a listed version `*` (`null` in the Datadog dataset) matches
  every version. A listed package is a malicious finding, as for pip: `✖ <name>@<version>
  is on hiveguard's list of compromised packages (<source>)`, nothing
  installed, exit 1, `--force` overrides it. The run says `note: hiveguard compared the
  checked versions with its list of compromised packages (N
  entries for Packagist in <folder>: <sources and age>)`, or `… was not consulted (<why>)`; a list
  that cannot be read never stops the run.
  After the install, the packages the install added are compared too: a listed one
  ends the run with `✖ findings in the packages added at install: on hiveguard's
  list of compromised packages: N — they are installed; remove them`
  (exit 1; `--force` accepts it).
- **Usual reasons for "could not be checked".** A git, URL or file spec, `dev-` branches
  and aliases; global Composer config that can change resolution; **a
  globally installed Composer plugin** (other global packages do not stop the check; a
  global setup with its own vendor folder does); a Symfony Flex version pin in a form
  other than `X.Y.*`, or when Flex 2.12 is not both allowed and locked, or when the
  pin's list of Symfony versions cannot be downloaded; local `path` repositories.
- **Plugins your project allows.** The check runs without plugins, so a plugin
  allowed in `config.allow-plugins` that is not on its short list of harmless ones
  (Flex without a pin, `symfony/runtime`, `composer/installers` and similar) stops
  the check when it is installed: listed in `composer.lock` or in
  `vendor/composer/installed.json`. One that is installed nowhere and is not part of
  the new tree cannot act, and the check goes on with a dim note saying so; the
  standard Symfony skeleton pre-allows `php-http/discovery` this way. One that
  **arrives with the package you add** (libraries such as `openai-php/client` bring
  `php-http/discovery`) stops the check after the resolve: at install it would add
  HTTP client packages the check never saw. Set it to `false` in `allow-plugins`, or
  require the client and PSR-17 factory packages yourself. Without a `composer.lock`,
  with a custom `vendor-dir` or `COMPOSER_VENDOR_DIR`, an allowed plugin always
  stops; a wildcard (`"*": true`, `vendor/*`, `allow-plugins: true`) counts as
  allowing every plugin, so any installed or arriving package of plugin type
  outside the harmless list stops.
- **Plugins you trust.** List them in your own hiveguard settings, never in the
  project: `composer_trusted_plugins=php-http/discovery` in `~/.hiveguard/config`
  (or the file named by `HIVEGUARD_CONFIG`); several names are separated by spaces.
  A trusted plugin that is installed or arrives with the add does not stop the
  check: it still runs without plugins, and prints a visible warning that the
  plugin runs at install and may add packages the check did not see. After the
  install, the installed tree is compared with the checked one and anything new
  is listed and scanned, with the usual outcomes. If that comparison cannot run,
  a second warning says what the plugin added was not checked (exit stays 0, as
  for any comparison that cannot run). Each entry is an exact `vendor/name`, case
  ignored; an entry with `*` or one that is not a package name is ignored with a
  note naming it, and a settings file that cannot be read trusts nothing. With a
  wildcard in `allow-plugins` a plugin passes only when its exact name is trusted.
  Trust does not lift the fail-closed stops: no `composer.lock`, a custom
  `vendor-dir` or `COMPOSER_VENDOR_DIR`, a project that is a plugin itself,
  the merge plugin (`extra.merge-plugin`). The stop for an untrusted plugin shows the
  exact line that would trust it.
- **Symfony projects.** A Flex version pin (`extra.symfony.require`, such as `8.1.*`,
  which the standard Symfony project has) is applied by the check itself: it
  downloads the list of Symfony packages that Flex limits (from Symfony's recipe
  index on GitHub, as data; no plugin code runs) and keeps them inside the pin, as
  Flex does at install. A live comparison found the same packages and versions as
  a Flex install. A `SYMFONY_REQUIRE` that differs from the pin, another Flex
  index, `minimum-stability` other than stable or `symfony/symfony` stop the check.
  A pack package (`symfony/*-pack`) is counted by the check but unpacked by Flex at
  install.
- **What a clean answer leaves open.** Your project's scripts and the plugins it has
  allowed run at install, although the check ran with both off. A repository of type
  `composer` that your `composer.json` declares is trusted as declared. `composer global
  require` is not covered at all. Composer 2.9 and later also refuses versions with
  advisories on its own, which is a separate layer.

</details>

---

## What a clean answer does not cover

"Checked and clean" means: the tree this resolver produced, at the moment of the check,
has no vulnerability that OSV knows about. It does not mean everything below.

What stays open for one manager is the last line of its block in
[`hiveguard add`, manager by manager](#hiveguard-add-manager-by-manager). For all of
them:

- **All managers.** OSV knows only **known** issues, and a finding without a severity
  score is never more than a warning. A project with no lockfile has no "before", so
  every package in its tree counts. `--force` and `--allow-unchecked` are your own
  deliberate overrides; nothing checks them.
- **Not covered by `hiveguard add`:** `uv pip install` (the shell guard checks only the
  package names typed, not the tree), `yarn global add`, `composer global require`,
  and git, URL, file or alias installs. Composer 2.9 and later also refuses advisory
  versions on its own, which is a separate layer.

Known limits of the check itself:

- A network timeout reaching the scanner service is not retried and ends as "could not be
  checked". Service errors are retried up to three times, after 5 and 15 seconds.
- Some setups stop early rather than guess: a relative path in pip's configuration or
  in a Python path variable; a local `replace => ./dir` in go;
  Composer with a global plugin or a Flex pin it cannot reproduce; a `.env` file with a multi-line value for
  every `bun add` in that folder; npm lock entries without integrity and pnpm `npm:`
  alias keys. Read these as "could not be checked", not as errors.
- cargo with `--locked`: a finding in the fresh tree still stops the add, even though
  `--locked` would install the published tree.
- Corepack may download the project's pinned Yarn or pnpm release during the check
  without saying so.
- The comparison after the install matches registry packages by name and version; it
  does not compare archive URLs or integrity hashes, so the same name and version fetched
  from another registry or with another checksum counts as equal.

---

## Limitations

- The report's "where a package comes from" line covers `uv.lock` and `package-lock.json`
  (v2/v3) only; yarn, pnpm, Bundler, Poetry, Cargo and Go lockfiles are not covered yet,
  and reading `uv.lock` needs python ≥ 3.11.
- OSV finds only **known** issues. A brand-new attack not yet in OSV (or in hiveguard's
  list of compromised packages) passes.
- Paths assume Apple Silicon Homebrew (`/opt/homebrew`). Adjust `PATH` in the scripts
  for Intel Macs (`/usr/local`).
- The real install step of `hiveguard add` runs in your own environment, from the folder
  you typed the command in — run it from the root of the target project, like a normal
  `npm install`. The check itself runs in a throwaway copy and does not depend on that.
- Strict mode is a **terminal-level** guard only. It judges where a command is
  typed and where it points (argument paths, the resolved binary, `VIRTUAL_ENV` /
  `CONDA_PREFIX`) — not paths hardcoded inside scripts, absolute paths to binaries,
  `sudo`, shims, an IDE Run button, a double-click, Docker Desktop, cron, launchd,
  `zsh -c`, or a process that's already running.
- `hiveguard add` inside a strict-flagged project is **not** stopped by strict mode — it
  runs its own install from bash, where the strict-mode hook isn't loaded. Its own
  check and outcomes apply as usual.
- The shell guard knows only what is on the list, and only installs typed as `npm`,
  `pnpm`, `yarn`, `bun`, `pip`, `pip3`, `python -m pip`, `uv`, `uvx`, `go` or `cargo`
  (not `gem`, `composer`, `npx`, `pipx`, or an absolute path to a binary); for uv it
  checks the packages named (never their dependencies) and, before `uv sync` and `uv
  run`, the `uv.lock` as it is on disk: what uv adds when it updates the lock in an
  ordinary `uv sync` / `uv run` (only `--frozen` / `--locked` install exactly the
  checked lock), what `uv add` / `uv remove` re-lock, a script's inline dependencies
  and what git / URL / file entries hold are not checked. The full-tree check of
  `hiveguard add` is what covers the rest. The guard's `pip install` builds source
  distributions while computing its plan, before that plan is checked; `hiveguard add
  pip` checks before any code runs.
- The downloaded dataset can only add entries, so a tampered upstream could at worst
  stop installs (a false alarm), never let a listed package through; the download is
  not signed, and a poisoned copy that names popular packages would block them until
  the next good update.

---

## License

MIT — see [LICENSE](./LICENSE).
</content>
</invoke>
