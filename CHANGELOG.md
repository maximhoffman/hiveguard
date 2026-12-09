# Changelog

All notable changes to hiveguard are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project aims to
adhere to [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.13.0] - 2026-12-09

### Added
- **Scans keep working when OSV's online service can't be reached.** Before, when the
  online service refused your network address (as it does behind some VPN exits) or was
  out of reach, the daily scan and `hiveguard scan` failed and protection showed as not
  working. Now they check the same packages against a local copy of the OSV database,
  downloaded when first needed into `~/.hiveguard/osv-db` (only for the ecosystems your
  projects use; npm alone is about 224 MB). Such a result always says so: "checked
  against a local copy of the OSV database from <date>", in the scan output, the report
  and `hiveguard status`. If no fresh copy can be downloaded, the one you have is used
  and its age is said; a copy older than 7 days shows protection as not working and does
  not count for strict mode. An incomplete or damaged copy means "not checked", never
  "no known issues". With no copy at all the scan fails as before. The status document
  for the menu bar app gains a `vuln_db` field (schema stays 1).
- **`hiveguard configure`: the setup step for a Homebrew install.** `brew install
  hiveguard` only puts the files in place: Homebrew cannot write to your home folder, so
  the list of compromised packages was never downloaded, the shell guard was not
  connected, and nobody asked about the AI coding agents' rules or the daily scan. Run
  `hiveguard configure` once after installing: it does all of that with the same
  questions and flags as `./install.sh`, and links nothing into `~/bin`. Running it
  again is safe; what is set up already is left as it is, and `brew upgrade` still asks
  nothing. The Homebrew notes after the install now start with it, and
  `hiveguard doctor` (and the health line under `hiveguard help`) names it until it has
  run.
- **`hiveguard doctor` shows whether your package managers' own protections are
  on.** npm, pnpm, Yarn and Bun can refuse to run dependencies' install scripts, and
  npm, pnpm, Yarn, Bun and uv can hold back a version for a while after it is
  published, which is when most malicious releases are caught and removed. For each of
  these tools that is installed, a new section lists what is on (✓) and what is off,
  with the exact command to turn it on; when your version is too old for a setting it
  says which version you need. Each hint about waiting also names the tool's
  exception list, so an urgent security fix can still be installed at once. It is
  information only: doctor never changes these settings, and an off protection is a
  note that does not turn the health line under `hiveguard help` to a warning.

### Fixed
- **`uv add` and `uv remove` now check the project's `uv.lock` first, as `uv sync`
  does, because they install it too.** By default both update the lock and then
  install the project's environment from it, every locked package included. Before,
  the shell guard checked only the packages `uv add` named and nothing for
  `uv remove`, so a listed package already in the lock was installed. Now a listed
  entry stops them before uv runs (exit 2), with the same lines as `uv sync`. Not
  checked where uv neither locks nor installs: `--no-sync`, `--frozen`, `--script`,
  and `UV_NO_SYNC` / `UV_FROZEN` set.

### Security
- **`hiveguard update` checks that a release is really hiveguard's before it
  moves a git install to it.** Release tags are now signed with a dedicated
  release key. Before moving the clone, update verifies the tag's signature
  against the key listed in the copy you have installed now, never against the
  one it just downloaded, so a tampered release cannot bring its own key. An
  unsigned tag, a tag signed by any other key, or an older signed release
  re-labelled as a newer one is refused: "release vX.Y.Z is not signed by
  hiveguard's release key — nothing was changed", exit 1, and the clone stays
  where it was. Older releases were never signed, so the check starts with the
  first signed release; until your copy has the key, update says "release
  signatures are not checked yet" and `hiveguard doctor` shows a note.
  `hiveguard update --main` follows main commits, which are not signed, and
  says so. Homebrew installs are unchanged (the formula's checksum). This
  release ships the release key (fingerprint
  `SHA256:qAr178qPlnA7AEtCiJXMDVxC2u/rUzTxYP6eYpNVZF0`), so updating from it
  to the next release is the first checked one.

## [1.12.1] - 2026-12-08

### Added
- **`hiveguard status` shows the last manual check.** `hiveguard scan` now
  remembers its last run (folder, time, whether the scanner answered, how many
  folders had findings) in `~/.hiveguard/manual-scan.json`
  (`HIVEGUARD_MANUAL_SCAN`), and `hiveguard status` prints it as its own line,
  "Last manual check (hiveguard scan): …". It does not count as the daily scan
  and does not change "Protection". `status --json` has a new key
  `manual_scan` (schema stays 1; `null` when there is no record, and a damaged
  record with a missing or mistyped field reads as no record). A failure to
  write the record never changes what `hiveguard scan` prints or its exit code.

### Fixed
- **An interrupted or failed `hiveguard update` no longer leaves a false
  update line.** `hiveguard update` now records the new version as soon as the
  clone has moved, before the installer runs. Before, if the installer was
  stopped (Ctrl-C, or a missing required tool), every new terminal kept saying
  "version X is out, you have Y" for up to a day, until the next daily scan.
- **`hiveguard status` no longer reads as a contradiction after `hiveguard scan`.**
  Before the first daily scan it said "No scan has completed yet" and
  "Protection: NOT WORKING — … no scan yet", even right after a manual
  `hiveguard scan`. It now says "No daily scan has completed yet", explains
  that `hiveguard scan` checks one project and is not counted there, and names
  `hiveguard daily <folder>…` / `hiveguard schedule`; the protection reason
  reads "no daily scan yet".
- **The installer and `hiveguard update` no longer fail at the daily-scan step.**
  Since the daily scan needs you to name the folders to scan, the step printed
  "name at least one folder to scan" on every install and update, followed by a
  "test now" hint for an agent that did not exist, and scheduled nothing. Now a
  daily scan that is already scheduled is left exactly as it is. If none is, the
  installer asks on a terminal: "Scan your projects every day at 10:00?",
  suggesting `~/Projects` when it exists (Enter or `y` = yes, `n` = no, or type
  other folders). Only a "no" is remembered, so `hiveguard update` does not ask again; a
  fresh install asks again. Without a terminal nothing is scheduled, and the
  installer prints `hiveguard schedule on <folder>` to do it. `--no-agent`
  still skips the step. `--hour 08` / `--hour 09` (and the same for `--min`, and for
  `hiveguard schedule on`) are read as 8 and 9 instead of failing.
- **`hiveguard doctor` no longer says "healthy" when hiveguard's list of
  compromised packages was never downloaded.** Installs are then not compared
  with the Datadog dataset at all, yet the line was only a "!" and the verdict
  stayed green (and so did the health line under `hiveguard help`). Now each
  dataset that was never downloaded, while downloading is on, is a ✖ with
  `hiveguard list update` next to it, and the verdict is "Problems found". If
  you switched downloading off (`compromised_download=0`), it is a note and the
  verdict does not change. A missing list folder is now a note too: the
  datasets' lines carry the problem.

## [1.12.0] - 2026-12-07

### Added
- **hiveguard's rules for AI coding agents.** An agent runs installs in its own
  shell, which often does not load your profile, so the shell guard may be
  missing there. The installer now finds the agents on the machine (Claude
  Code, Codex, Gemini CLI and others), shows the short text and asks for each
  one whether to add it to that agent's global instructions. None of your
  existing rules are deleted or changed: the text goes to the end of the file,
  between two marker lines, and removing that block restores the file byte for
  byte. `hiveguard agents status | add | text | remove` does the same later;
  `--agent-rules` / `--no-agent-rules` answer for a run without a terminal
  (which otherwise writes nothing); `hiveguard doctor` notes an agent without
  the rules. The rules are a request to the agent, not an enforcement.
- **Composer: trusted plugins.** List the plugins you trust in your own settings,
  `composer_trusted_plugins=vendor/name …` in `~/.hiveguard/config` (or
  `HIVEGUARD_CONFIG`); never a file of the project. A trusted plugin the project allows
  no longer stops the check: a visible warning says it runs at install, and after the
  install whatever it added is listed and scanned. Entries are exact names; wildcard and
  malformed entries are ignored with a note. The stop for an untrusted plugin shows the
  line that would trust it. The stops for a project without a lockfile, with a custom
  vendor folder, that is a plugin itself or that uses the merge plugin still apply.
- **hiveguard's own list of compromised packages.** It lives in
  `~/.hiveguard/compromised/` (`HIVEGUARD_COMPROMISED` moves it). Your own
  `*.json` files are read next to a downloaded copy of Datadog's Malicious
  Software Packages Dataset (npm and PyPI, Apache-2.0; about 50,000 npm and
  1,800 PyPI entries).
  - The download uses two fixed HTTPS addresses, follows no redirects, and is
    checked before it replaces the old copy; a failed download keeps the
    previous one and is reported.
  - It is refreshed by the daily scan and `hiveguard scan`, at most every
    6 hours, never by `hiveguard add` or the shell guard. Switch it off with
    `compromised_download=0` in `~/.hiveguard/config`.
- **`hiveguard list status | update | verify`.** `status` shows the files,
  their entries, the age of the download and its last error; `update`
  downloads now (one update at a time); `verify` reads every file with the
  real reader and names any it cannot read.
- **`hiveguard add` compares every covered manager's checked tree with the
  list**, before and after the install: npm, pnpm, Yarn, bun, pip, uv,
  Composer, go and gem (cargo is not compared; the list has no crates). A
  listed package stops the install and names package@version and the source.
  A manager for which the list has no entries is said to be "not consulted",
  never "compared".
- **`hiveguard doctor`** checks the list folder, the age of the download,
  `jq`, every list file with the real reader, and a built-in test list that
  must give exactly one hit.

### Changed

- **A reminder when a newer hiveguard release is out; `hiveguard update`
  follows releases.** hiveguard never updates itself. The daily scan and
  `hiveguard scan` look up the latest release at most once a day (one
  `git ls-remote --tags`, no credentials, nothing about the machine sent).
  While the installed version is older, every new interactive terminal prints
  one line, `hiveguard: version X is out, you have Y — update: hiveguard
  update`; the terminal only reads a small file. `hiveguard status` and
  `hiveguard doctor` say the same. Switch the line off with
  `update_reminder=0` in `~/.hiveguard/config` (or
  `HIVEGUARD_UPDATE_REMINDER=0` for one shell). `hiveguard update` on a source
  install now moves the clone to the latest release tag and never backwards;
  `hiveguard update --main` is the former behaviour (the tip of `main`).
- **The installer downloads the list of compromised packages.** The last step
  of `install.sh` runs `hiveguard list update`, so the shell guard has a list
  to check against from the first terminal, not only after the first daily
  scan. It prints the number of entries per ecosystem. A download that fails,
  is interrupted or takes longer than five minutes does not fail the install:
  the installer says the list was not updated, why, and the command to run
  later. Downloading switched off (`compromised_download=0`) is respected and
  said. Ctrl-C during the download stops it and its child processes.
- **The shell guard checks the packages named on `uv` and `uvx` commands.**
  `uv add`, `uv pip install`, `uv pip sync`, `uv tool install / run /
  upgrade`, `uvx` (the command's package or `--from`), `--with` on `uv run`,
  and requirement files are checked against hiveguard's list before uv
  downloads anything; a listed package stops the command, exit 2. It is a
  check of the names only: the line says "partly checked", dependencies are
  not checked, and `hiveguard add uv …` remains the full check of the tree.
  `uv lock` passes through unchecked and silent; a script with a
  `uv run --script` shebang is not seen at all.
- **The shell guard checks the project's `uv.lock` before `uv sync` and
  `uv run`.** A listed package in the lock stops the command before uv
  installs anything, exit 2, and names the lock it was found in. The lock is
  checked as it is on disk: with `--frozen` or `--locked` (or `UV_FROZEN` /
  `UV_LOCKED`) uv installs exactly that lock, so a clean result is a green
  line. Without them uv may update the lock first and what it adds is not
  checked, so a clean result is one dim line that says so and names the
  strict command (`uv run`: once per terminal). In a workspace the root's lock
  is the one read, as uv does; a member's own leftover `uv.lock` is checked
  too. No `uv.lock` yet, a lock that cannot be read completely, or a
  workspace that cannot be worked out: "not checked" or "partly checked",
  never green. Repeat runs on an unchanged lock cost about 20 ms. `uv add` and
  `uv remove` re-lock and are not covered by this check; where uv installs
  nothing from the lock (`--no-sync`, `--no-project`) the guard stays silent.
- **The installer connects the shell guard itself, and says loudly when it is
  not connected.** On a terminal it shows the profile file and a marked block
  of lines and asks `Connect the shell guard now? [Y/n]`; without a terminal
  it writes only with `--wire-shell` (`--no-wire-shell` never writes). zsh:
  `.zshrc` (in `ZDOTDIR` when exported); bash on macOS: the login file bash
  reads; bash on Linux: `.bashrc`; other shells: nothing is written. Existing
  lines are never changed, and a profile that already loads the guard, under
  its former name too, is left alone. Whenever the guard ends up not
  connected, the last thing printed is a red block saying installs are NOT
  checked, with the lines to add. `hiveguard update` never asks. `hiveguard
  doctor` reports a guard that is not connected as a problem (it used to look
  at `~/.zshrc` only and counted a commented-out line), and `status --json`
  has a new optional key `shell_guard`. The guard used to work only after the
  user added the lines by hand, which a fresh install on a clean Mac showed
  is easy to miss.
- **The shell guard covers `pip3` and `python -m pip`.** `pip3`, `pip3.N` and
  `python` / `python3` / `python3.N … -m pip install` are checked exactly like
  `pip`, with the program that was typed. On a bare Mac there is no `pip`
  outside a virtual environment, only these spellings, and they used to run
  with no check. Every other python call passes straight through. `python` is
  now a shell function: in zsh `time python3 …` prints no timing (use
  `command time`) and `which python3` shows the function (use `whence -p`).
  A full path such as `/opt/homebrew/bin/python3 -m pip` is not guarded.
- **The guard loads completely when the shell has an alias named like a
  guarded command.** With `alias pip=pip3` in `~/.zshrc`, zsh stopped reading
  the guard at that line with a parse error, and `go`, `cargo` and everything
  defined after it were left unguarded without a word.
- **The shell guard with an old pip checks what it can and says so.** A pip
  older than 23 (Apple's Command Line Tools ship 21) cannot print an install
  plan. The guard then checks the packages named on the command line and in
  `-r` requirement files against hiveguard's list: a listed one stops the
  install; otherwise a yellow "partly checked" line names what was checked,
  what could not be (`-e`, paths, URLs, unreadable files), says that
  dependencies were NOT checked and how to upgrade pip. Requirement files used
  to go unread and the line said "not checked" although the names had been
  checked.
- **A missing package manager gets the shell's own answer.** With `pip`,
  `npm`, `pnpm`, `yarn`, `bun`, `go` or `cargo` not installed, the guard used
  to print its "checked" line and then an error naming an internal function.
  It now prints only "command not found" and returns 127.
- **The installer stops when a required tool is missing.** Without `jq` or
  `osv-scanner`, `./install.sh` used to print "Resolve the above, then re-run"
  and link everything anyway. It now names the missing tool, prints the
  command that installs it and exits 1 before anything is linked.
  `hiveguard update` re-runs the installer, so it stops the same way. A
  missing optional tool (`brew`, `gh`) is one line and the install goes on;
  the installer no longer asks to re-run because of it.
- **`hiveguard --version` works without git.** Installed from a source archive
  (no `VERSION` file, no `.git`), it printed git's "not a git repository"
  error and exited 128. It now prints "version unknown" with the reason and
  exits 0.
- **The shell guard checks against hiveguard's own list and no longer needs
  bumblebee.** The file is now `hiveguard-guard.sh`.
  - A listed version, or a package with every version listed, is stopped
    before anything is downloaded. When only some versions are listed and no
    exact version was asked for, it warns and names them.
  - For npm, pnpm, Yarn and bun the install runs with install scripts held
    back, the project's lockfile is checked (the nearest one, never above the
    project or its workspace root), and the scripts run only after a clean
    check.
  - A check that could not run says `not checked: <reason>` and the command
    runs as typed; a green line appears only after a real check and says what
    was checked against. Repeats of the same reason in one shell are dimmed.
  - Flags before the subcommand, npm's aliases, `yarn global add` and bundled
    short flags are read; a command it cannot read says "not checked".
  - go is checked on `get`, `install`, `mod tidy` and `mod download` only.
  - Inside `hiveguard add` the guard steps aside only when hiveguard's own
    `add` really started the shell; `HIVEGUARD_GUARD_CONTEXT=add` set by
    anything else is ignored and said so.
  - It no longer fails with "command not found" in shells that replay a
    snapshot of functions (for example an agent's shell): it reloads itself.
- For pip the guard reads pip's own plan (`--dry-run --report`). pip builds
  source distributions to compute it, so build code can run before the plan
  is checked; `hiveguard add pip` is the check that runs before any of it.
- **Composer: an allowed plugin that is not installed no longer stops the check.** A
  plugin allowed in `config.allow-plugins` that is installed nowhere (not in
  `composer.lock`, not in `vendor/composer/installed.json`) and is not part of the new
  tree cannot act; the check goes on and a dim note says so. Fresh Symfony skeletons,
  which pre-allow `php-http/discovery`, now pass. A plugin that arrives with the package
  being added (e.g. `php-http/discovery` via `openai-php/client`) stops after the
  resolve with its own reason and a hint; nothing is installed. Projects without a
  lockfile, with a custom vendor folder, or that are plugins themselves keep the old
  stop.
- **`hiveguard add` is 2 to 7 seconds faster.** Commands that hiveguard runs
  under a time limit (the package manager, the scanner) now return as soon as
  they finish. Each used to cost at least one second, because hiveguard looked
  once a second whether the command had ended. The time limit, its result and
  the clean-up of a hung command's process tree are unchanged. The test suites
  for `add` drop from about 75 minutes to 25.
- **A refusal by OSV is named plainly.** Behind some VPN or proxy exit
  addresses the vulnerability service (api.osv.dev) answers with HTTP 403 and
  Google's error page. The daily scan, `hiveguard scan` and `hiveguard add` now
  say "OSV refused this network address", advise turning the VPN off or
  excluding api.osv.dev, and add one line on which address family answers
  (for example "Over IPv6 OSV answers; over IPv4 it refuses"). The daily log
  used to show a fragment of that page's styling as the reason. The check of
  the address family is one fixed query sent only after a recognised refusal;
  it carries no project data. hiveguard does not retry over IPv6:
  `osv-scanner` has no setting for it. `hiveguard add` still ends as "could
  not be checked", with the same exit code.
- **`rc=127` in the daily scan is explained.** It is `osv-scanner`'s own code
  for a general error, not "command not found"; the failure line now says so.
- **`hiveguard scan` reports a scanner failure.** It used to drop the scanner's
  errors and print "done" even when nothing had been checked. It now prints
  the failure and exits 1. A scanner exit of 1 (vulnerabilities found) or 128
  (no package sources) is still an answer.
- **The test suites can no longer delete the folder they are run from.** When
  the temp folder could not be made (for example `TMPDIR` pointing at a missing
  folder), a suite used the current folder as its sandbox and removed it at
  exit. Every suite now makes and removes its sandbox through one helper,
  `tests/sandbox.sh`: it stops before creating anything when in doubt, and
  removes only the folder it made, after checking it again.
  `tests/sandbox-safety.test.sh` proves it in bash and zsh. `hiveguard list
  update` also refuses a temp folder name that comes back empty.

### Removed

- **The dependence on bumblebee**: its binary, the `~/bumblebee-src`
  catalogue and `BB_CATALOG` (no longer read; hiveguard says so once). With a
  bumblebee binary older than its catalogue the old guard printed "clean"
  without having checked anything.

### Migration

- Run `./install.sh` again to link the new guard. An existing `~/.zshrc`
  line that sources `bumblebee-guard.sh` keeps working: that file now only
  loads the new guard.
- Put your own entries in `~/.hiveguard/compromised/*.json`, then run
  `hiveguard list update` and `hiveguard doctor`.

## [1.11.0] - 2026-12-04

### Added
- **pip: the checked versions are compared with the bumblebee guard's catalogue.** Before
  a pip install, `hiveguard add` compares every package and version of the checked tree
  with the guard's catalogue of known-compromised packages (`BB_CATALOG`, default
  `~/bumblebee-src/threat_intel`). A listed package is treated as malicious: nothing is
  installed, and the line names package@version and its catalogue file. A missing,
  unreadable or broken catalogue does not stop the run and is reported as not consulted.
- **`hiveguard add` compares what was installed with what was checked.** After an install
  with npm, pnpm, Yarn, bun, Composer or `uv add`, the lockfile the manager wrote in the
  project is compared with the checked tree. Equal trees get one confirming line. Packages
  that only the install brought are listed and scanned at once: a malicious or critical
  finding ends the run with 1 (0 with `--force`), a scan that cannot run with 3. Entries
  that do not come from a registry (git, archive URL, local folder) and were not in the
  checked tree cannot be scanned: they are listed and the run ends with 3 (0 with
  `--allow-unchecked`). In all these cases the install has already happened, and the
  output says so. Packages are matched by name and version only; pnpm lockfiles before
  version 6 and a project with only `bun.lockb` are not compared, which is said in the
  output.

### Changed
- **`hiveguard add composer` checks Symfony projects that pin their Symfony version.**
  A project with `extra.symfony.require` (such as `8.1.*`) used to stop as "could not be
  checked". The check now keeps the Symfony packages the Flex plugin limits inside that
  pin itself, reading Flex's version index from GitHub as data and still running no plugin
  code; a live comparison matched a Flex install package for package. Pins in other forms,
  a differing `SYMFONY_REQUIRE`, another Flex index, a Flex version other than 2.12, or an
  index that cannot be downloaded still stop with a reason.

### Fixed
- **`hiveguard add gem install` explains a failed install on a system Ruby.** When the
  check passed and the install fails because Ruby's gem folder is not writable (macOS
  system Ruby), the output now says so and suggests `--user-install` or a Ruby of your
  own. The command itself is never changed.
- **uv tool form: a note that uv remembers `--no-build`.** uv keeps the install's
  `--no-build` in the tool's records, so a later plain `uv tool upgrade` skips any release
  that ships no ready-made wheel, without saying so. The run now says this once and gives
  the way out: `uv tool install <tool> --reinstall`, run yourself. The install keeps
  `--no-build`.

## [1.10.0] - 2026-12-04

### Added
- **`hiveguard add` checks the whole dependency tree for ten managers.** npm, pnpm, yarn,
  bun, pip, uv, gem, cargo, go and Composer each resolve the tree with their own resolver,
  without installing and without running code from the candidate packages, and OSV scans
  all of it. Before, gem, cargo, go and Composer looked only at the package you named.
- **A third outcome: "could not be checked".** Every run now ends as *checked and clean*,
  *findings*, or `✖ NOT CHECKED — <reason>`; a check that could not run is never reported
  as clean, and nothing is installed. `--allow-unchecked` installs anyway, deliberately
  and with a visible warning; `--force` still overrides findings only and says it does not
  apply to an unchecked run.
- **Install pinned to what was checked.** A package typed without a version (npm, pnpm,
  yarn, bun, cargo, go), or the whole tree (pip), is installed at exactly the version that
  was scanned, and the output says so. `uv add` gets the checked versions as constraints.
  Managers that resolve again at install (the uv tool form, gem, Composer) say that
  instead.
- **New exit codes.** `3` for "could not be checked" and `4` for "the check passed but the
  install failed"; `1` stays for a malicious or critical finding.
- **The report says where a vulnerable package comes from.** Where the origin is known, a
  second line under the package name reads *direct dependency* or *via boto3 → botocore*,
  read from the lockfile at scan time. Covers `uv.lock` and `package-lock.json` (lockfileVersion 2 and 3); other
  lockfiles render exactly as before.
- **Local packages are marked.** A package the lockfile installs from a local source (for
  example a project's own `srp` package, which the scanner matched by name against the
  unrelated PyPI `srp`) gets a *local* badge and a note that it is most likely a false
  alarm if it is your own code. The finding still counts and can still be muted. Git packages
  (and, in `uv.lock`, direct-URL ones) get a softer *not from the registry* note.

### Changed
- **`hiveguard add uv add` is held to the checked tree in projects with a wide Python
  range too.** When `uv.lock` holds two versions of one package (one per Python or
  platform range), each version now goes into the constraints with the range `uv.lock`
  gives it, instead of no constraints at all. If a range is missing or contains anything
  outside a short safe set of characters, the run keeps the old "not held" note.
- `hiveguard doctor` notes when the python the daily scan uses is older than 3.11, which
  cannot read `uv.lock` for the new origin lines.
- **`hiveguard add` now stops where it used to guess.** Arguments the check does not
  understand (an unknown flag, a git, URL, file or alias spec, a local path), a project
  setup it cannot copy safely, and a missing tool each end as "could not be checked"
  instead of being passed through unread. Command forms are read strictly per manager;
  see the README for what each accepts. `uv pip …` and `uv tool …` are refused, and
  `uv` takes `hiveguard add uv <tool>` or `hiveguard add uv add <package>`.
- **Installs run exactly the command that was checked.** pip installs use
  `--only-binary=:all:` with every checked version pinned; uv installs add `--no-build`;
  cargo installs add `--locked` when the crate's published lockfile was the one checked.
  The install runs in your own environment from the folder you typed it in, through the
  bumblebee guard where it is found.
- hiveguard's own flags count only before the first package; after it, every word goes to
  the manager (`hiveguard add npm left-pad --force` hands `--force` to npm).
- The coverage table in the README no longer calls gem, cargo, go and Composer "coarse".
- **`hiveguard add`, all managers:** the scanner runs with `--no-resolve`, so no deps.dev
  call is needed. Any package in the tree that the scanner lists as a git source is
  refused as not covered. "Nothing to check" ends the run with exit 0 and installs
  nothing, under any flag. Notes print once per run, also under `--allow-unchecked`.
- **npm, pnpm, yarn, bun:** git, URL and file specs stop the check for all four, before
  the run (dependency kinds, overrides, resolutions, catalogs, `pnpm-workspace.yaml`) and
  after it (the resulting lockfile is read entry by entry; archive URLs must match the
  entry and come from a known registry host). Git is switched off during the check,
  because real managers run a git dependency's scripts while resolving. Yarn 1, 3 and 4
  are covered. A typed range gets a note that it resolves again at install. pnpm's lock
  files stay in the run's temp folder. bun stops on a `bunfig.toml` or a project `.env`
  that moves the install cache.
- **pip:** "nothing to check" installs nothing; every named package must be in the
  checked tree; the guard note prints on every path; `--allow-unchecked` after a plan
  refusal carries pip's isolation flags. pip works again where deps.dev answers 403.
- **gem, Composer:** named gems must be in the checked tree. Both print that the install
  resolves again, and Composer's project mode says the install runs the project's
  scripts and allowed plugins.
- **uv:** `hiveguard add uv <tool>` no longer stops because of project settings in or
  above the folder (uv does not read them for a tool install). `--with a,b` is split.
- **go:** under `--allow-unchecked` in a project, an unchecked install of a module not in
  `go.mod` uses the typed target at `@latest`. A resolve failure shows the last line of a
  multi-line Go error.
- **cargo:** cargo config files (cargo home and `.cargo/` upward) that set another default
  registry or replace crates.io now stop the check. The "where" line says whether the
  install uses `--locked`.
- **pnpm workspaces are checked.** pnpm versions that resolve a workspace only by
  installing it (9, 10, 11.23) download the packages into the check's temp copy, with
  scripts off, and the run says so in a note line; before, such a run ended "could not be
  checked". Opened after a listing on macOS 15.6.1 showed nothing left outside the run's
  folder, as on Linux.
- **go:** a `go` or `toolchain` line with a trailing `//` comment in a module's
  `go.mod` (golang.org/x/tools writes one) is read correctly; before, such modules ended
  "could not be checked".
- **pip:** a pip older than 22.2 (no `--dry-run`; macOS's own Python 3.9 makes virtual
  environments with pip 21.2.4) ends "could not be checked" with a reason that names the
  pip version and a hint with the command that upgrades pip in that environment; before,
  the run showed only pip's own "no such option" error. pip is never upgraded by the
  check.

### Known limits
- A clean answer does not cover everything an install does. Some managers resolve the
  dependencies again at install, scripts and build code run at install, and OSV knows only
  known issues. The README section "What a clean answer does not cover" lists the limits
  per manager; a few setups (for example Composer with a global plugin) stop with "could
  not be checked" rather than guess. pip is checked and installed from an empty folder, so
  a project's own files cannot load in place of pip's code on any Python version.

## [1.9.1] - 2026-10-22

### Fixed
- **The report now shows a running strict pause.** Clicking *pause strict* used to leave
  the project card exactly as it was — the report never read the pauses file and
  `hiveguard strict pause` never re-rendered — so the reloaded page offered the same
  buttons and the next click was refused as "already paused". A paused project's card now
  carries an orange *strict paused until HH:MM* badge and a *resume strict* copy button
  (`hiveguard strict resume "<root>"`) in place of the pause buttons, with or without the
  menu bar app; if the pause runs out while the page is open the badge turns into
  *strict pause ended* and the resume button goes.

### Changed
- `hiveguard strict pause`, `resume` and `resume --all` re-render the daily report from
  the last scan's saved results (no scan), the way `hiveguard ack` does; a refresh that
  cannot happen (scan in progress, a scan older than re-rendering) is a note, never a
  failure, and before any scan nothing is printed. `docs/report-links.md`: no `pause` link
  is emitted for a paused root; a `resume` action is reserved (not emitted, app support
  pending).

## [1.9.0] - 2026-10-22

### Added
- **Strict mode is target-aware.** The gate used to judge only the directory a command
  was typed in, so `cd /tmp && python ~/Projects/app/tools/x.py` or
  `cd /tmp && pip install --upgrade certifi` with the project's venv active went through.
  It now also refuses when the command *points into* a red project: an argument that is
  an existing path inside it (`--opt=path` and `~/` forms included), a binary that lives
  in it (an activated `.venv/bin`, `node_modules/.bin` on `PATH`), or its activated
  environment (`VIRTUAL_ENV`, `CONDA_PREFIX`). Each location is judged by the same
  innermost-root rule; a pause for the target project releases it. Targets are compared
  against markers only — they never start a background scan.

### Changed
- The refusal message: a `because:` line names the argument, binary or environment that
  triggered a target refusal; the `proceed:` line quotes the project path
  (`hiveguard strict pause "/…/app"`) so it is right from any directory; and a closing
  `agents:` entry tells AI coding agents not to work around the block (no cd elsewhere,
  no copying files out, no other path, interpreter or environment) and to report it to
  the user or ask them to pause.

## [1.8.3] - 2026-10-21

### Fixed
- The waiting overlay vanished on its own: the report reloaded itself as soon as the
  throwaway tab closed (before the app's dialog), and the fresh page had no overlay —
  then the real return after the dialog went unnoticed and the project stayed in the
  list until a manual refresh. The overlay now survives reloads and goes only when you
  click it: the click refreshes the report, or, when the report is already fresh, just
  lifts the overlay and plays the "marked as known" note, which waits behind the
  overlay instead of fading out unseen.

## [1.8.2] - 2026-10-21

### Added
- **A waiting overlay after a report button click.** As soon as you click *mark as
  known* / *mark project as known* / *pause strict*, the report is covered by a
  full-page note — "Confirm in the HiveGuard app. The report refreshes itself when you
  come back to it. Click anywhere to refresh now." — so it is clear the report is
  waiting for the app, not ignoring the click. A click on the note reloads at once.

### Fixed
- The report did not always reload by itself after the app's confirmation: the
  throwaway tab that hands the link to the app closes right away and gives the report a
  flash of focus, which the page took for "the user is back" and then ignored the real
  return. That flash no longer counts; tab visibility changes count like focus.

## [1.8.1] - 2026-10-21

### Fixed
- `hiveguard status --json` orders `attention[]` and `active[]` like the report: an
  unscored finding (`sev` 0, "no score") after HIGH and before MED, not last. The lists
  of `osv-run.json` (`new`, `unseen`, `active`) follow the same order. Fields and schema
  unchanged (`docs/status-json.md`).

## [1.8.0] - 2026-10-21

The report says what each advisory is, names the right fix, and stops calling an
unscored advisory "LOW".

### Added
- **Advisory descriptions in the report.** The IDs column is now **Advisory**: it shows
  the worst advisory's id with a one-line description, and expands to every advisory of
  the package with its CVE aliases, its own severity, its own fix and its summary; the
  full text opens on a further click (plain text). The texts are stored once per
  advisory in `osv-last-scan.json` under `render.advisories` (each capped at 4 000
  characters). Descriptions appear once a scan by this version has run; until then
  `hiveguard daily --render` shows the previous IDs column.

### Fixed
- **"Fixed in" is the fix for the package on its own version line.** It used to be the
  highest fix named by the advisories for any package or line: `1.27.2` for
  `golang.org/x/net 0.57.0`, `5.0.0-rc.2` for vitest 3.2.7, `5.1.6` for nanoid 3.3.16.
  It is now `0.60.0`, `4.1.11` and `3.3.18`. The same value reaches `osv-run.json` and
  `hiveguard status --json`.
- **Unknown severity reads `no score`** instead of `LOW 0.0`, and ranks after HIGH
  rather than last. The critical count is unchanged.

### Changed
- The button on a muted row that a new advisory pierced reads **mark as known** (with
  the menu bar app) or **mute** (without), like every other row, instead of `re-ack`.
  The row keeps its `muted` badge.

## [1.7.0] - 2026-10-14

Report actions through the companion menu bar app, and a report that updates the
moment you acknowledge something. The app is optional: without it the report looks
and works as before.

### Added
- **Report action buttons.** When the companion menu bar app is running at scan time,
  active rows and project cards get *mark as known*, *mark project as known* and (with
  strict mode on) *pause strict 1 h / 2 h* buttons. They hand off to the app, which
  checks the request against the current state and always asks for confirmation; the
  terminal command stays behind a small `copy` button. Without the app the report is
  unchanged. Link format: `docs/report-links.md`.
- **The report updates right after an acknowledgement.** `hiveguard daily --render`
  rebuilds the report from the last scan's saved results and the current
  acknowledgements — no scan, no network, no notification, under a second; the report
  keeps the scan's timestamp and modification time, so the daily scan still runs.
- **The report reloads itself** once you come back to it from the app's confirmation
  dialog, keeping the scroll position and the open project cards; a row or card that
  left is replaced for a moment by a highlighted "✓ … — marked as known" note that
  fades out. Only in reports rendered while the app is running.
- **Shorter project card heads:** the lockfile's folder name in bold (e.g.
  `macmigrate`) with the path beneath in small type. A generic folder name (`go`,
  `app`, `src`, `server`, …) is shown with its parent (`reconnect-ident / go`); a
  folder with several lockfiles tags each card with its package manager (`npm`,
  `pnpm`, …).
- `osv-last-scan.json` saves the findings the report is built from (`render` block,
  additive). Re-rendering works once a scan made with this version has run; until then
  `ack` behaves as before and says so.
- `osv-run.json` records `active`, every active finding of the run;
  `hiveguard status --json` gains `active[]` and `active_ids` (additive, schema stays 1).

### Changed
- `hiveguard ack` (mute, `--remove`, `--clear`) re-renders the report and refreshes the
  folder markers right away: a reload shows the row in its new section, and a fully
  acknowledged project is no longer blocked by strict mode at the next prompt. Before,
  both changed only at the next scan.

### Fixed
- `hiveguard daily --open --at <anchor>` now lands on the row: macOS dropped the
  `#anchor` of a `file:` URL before the browser saw it, so the report opened at the top.
  It now opens a small jump page next to the report (`~/.hiveguard/osv-open-at.html`)
  that redirects to the anchor inside the browser.
- Report action buttons open their link in a new tab: followed in the report's own tab,
  Opera and other Chromium browsers closed the report after handing the link to the app.

## [1.6.3] - 2026-10-14

### Fixed
- Scan exclusions never worked: osv-scanner (2.6.0) silently ignores the bare
  folder-name form hiveguard passed, so `node_modules`, `.git`, `Library`, `go` and
  the rest were all scanned. Exclusions are now passed as patterns anchored to each
  scanned folder, so a folder you scan is never dropped because of where it lives.
- Package caches and tool homes (`.bun`, `.pnpm-store`, `.deno`, `.nvm`, `.pyenv`,
  `.claude`, `.codex`, `.cursor`, `.vscode`, `.lmstudio`, `.serena`, …) are now skipped,
  so other people's packages no longer show up as red "projects". `Library`,
  `Applications`, `Caches` and `go` are skipped only directly in the home folder.
- Strict mode no longer starts a background scan of the whole home folder when a
  guarded command runs in `~` (or `/`) outside any git repo; the command just runs.
  Such a scan used to mark dozens of cache and plugin folders red, permanently.

## [1.6.2] - 2026-10-11

### Fixed
- The bumblebee install guard no longer breaks `npm`, `pnpm`, `yarn`, `bun`, `pip`,
  `go` and `cargo` with `command not found: _bb_node_guard` (exit 127) in Claude
  Code's Bash tool. Same cause as the strict-mode fix in 1.6.1: each guarded
  command now re-loads the guard's helpers by absolute path when a shell snapshot
  lost them (without replacing a strict-mode wrapper around it), and warns and
  runs unchecked if the guard file is gone. Restart open Claude Code sessions to
  pick this up.

## [1.6.1] - 2026-10-07

### Fixed
- Strict mode no longer breaks every wrapped command (`npm`, `python3`, `swift`, …)
  with `command not found: _hiveguard_strict_gate` (exit 127) in Claude Code's
  Bash tool. Claude Code replays a snapshot of shell functions that drops
  `_`-prefixed helpers and all globals; the wrappers now re-load the guard by
  absolute path when the gate is missing (so red projects are still refused),
  and warn-and-run if hiveguard is gone. Open Claude Code sessions keep their old
  snapshot — restart them to pick this up.

## [1.6.0] - 2026-10-07

### Added
- `hiveguard status [--json]` — a read-only snapshot of the last scan outcome, new
  findings still needing attention, and protection health (scheduled, loaded, strict
  mode). `--json` prints a versioned, machine-readable contract, documented in the new
  `docs/status-json.md` (schema 1).
- `~/.hiveguard/osv-run.json` — records the outcome of every daily run that reaches the
  scan step (ok/failed, counts, new and still-unseen findings), replacing guesswork about
  "did last night's scan actually run."
- A scan-in-progress pid file (`~/.hiveguard/osv-daily.pid`) so other tools can tell
  whether a daily scan is currently running.
- A report-opened stamp (`~/.hiveguard/osv-report-opened`), updated every time `hiveguard
  daily --open` opens the report.
- `hiveguard daily --open --at <anchor>` — open the report and jump straight to the
  project or finding behind a given report anchor.
- A companion menu bar app (separate repository, not part of this project) now exists and
  consumes `hiveguard status --json` to show scan/protection state and act on findings
  from the menu bar.

### Changed
- A failed daily scan no longer overwrites the report, the diff baseline, or Finder
  markers with empty results — it keeps yesterday's data, records the failure in
  `osv-run.json`, and the interactive failed-scan warning now says so explicitly.
- The daily scan's own per-scan notification is suppressed while the companion menu bar
  app is running — the app owns notifications in that case.

## [1.5.0] - 2026-09-14

### Added
- **Strict mode** (`hiveguard strict on|off|status|pause|resume`): a project the daily
  scan flagged red refuses to run, build, test or install until you fix it or pause it.
  Off by default; opt in with `hiveguard strict on`. The guard lives in a sibling
  `hiveguard-strict.zsh`, auto-sourced by the existing terminal hook, so enabling it
  needs no `~/.zshrc` change. No repair exemption — `npm install`/`update`/`audit fix`
  are refused like everything else; pausing a project (`hiveguard strict pause [--for
  2h]`, default 1h) is the only way through, and it's per-project and time-based.
  Unknown or stale projects run immediately and trigger a debounced background scan, so
  the next attempt is blocked if it finds something. Composes with the bumblebee guard
  in either `source` order.
- `hiveguard daily --probe <path>` — internal, scans one project root into
  `~/.hiveguard/osv-probe.html` without touching the daily report or its diff baseline;
  used by strict mode's background scan.
- `~/.hiveguard/osv-coverage.tsv` — records which folders a scan has covered and when,
  so strict mode can tell a never-scanned project from a known-clean one.
- `hiveguard doctor` gains a strict-mode health section (on/off, hook coverage, running
  pauses, scan coverage).
- Installer: `--strict`/`--no-strict` flags and an interactive prompt (default **no**)
  to enable strict mode on install.

### Changed
- Nothing behavioural changes while strict mode is off — it's inert until you run
  `hiveguard strict on`.
- Terminals opened *before* this upgrade do not pick up the guard until the hook is
  re-sourced (`source "…/hiveguard-hook.zsh"`) or a new window is opened. New terminals
  need nothing.

## [1.4.1] - 2026-08-31

### Fixed
- `hiveguard daily` without a path (including answering "y" to "Rescan now?")
  no longer fails with "no folder to scan" when a daily schedule is
  configured — it now rescans the schedule's folders. Passing a path still
  overrides for that run; without a schedule the old hint remains.

## [1.4.0] - 2026-08-31

### Added
- Batch mute from the report: each active project row has a checkbox, and the
  toolbar gains a select-all control, a selection counter, and a
  "Copy mute command (N)" button that copies one paste-ready block —
  `hiveguard ack '<path>'` per selected project, joined with ` && \` line
  continuations. Selection is page-local; the Acknowledged section is
  unchanged.

### Changed
- Install docs now include the `brew trust maximhoffman/hiveguard` step
  (required for any third-party tap since Homebrew 6.0) with a short
  explanation, and drop the stale "tap not published yet" note.

## [1.3.0] - 2026-08-28

### Added
- Pretty, structured `hiveguard help` output on a terminal (bold title, bold
  section headings, aligned descriptions), with an at-a-glance health line
  (✓/⚠/✖) at the bottom that points to `hiveguard doctor` for detail, and a
  hint that each subcommand has its own `--help`. Every subcommand's `--help`
  uses the same renderer. Piped output is unchanged.
- `doctor --quiet` — prints a single health verdict word (fail|warn|ok), used
  by the help health line and handy for scripts.

## [1.2.0] - 2026-08-28

### Added
- Interactive scans now show a live progress line (spinner, manifests/packages
  counted so far, elapsed time) while osv-scanner walks the tree, and surface a
  real scanner error instead of silently reporting `0` results. Non-interactive
  runs (launchd, pipes, redirects) are unchanged.

### Changed
- `hiveguard mark hook` now prints a comment plus a ready-to-run append
  command, not just the bare `source` line.
- Every subcommand's `--help` is now complete (all verbs/flags documented,
  with the marking engine's internal verbs labeled as such) and clean — it
  shows only the command's header, no longer spilling internal mid-file
  comments.

## [1.1.0] - 2026-08-24

### Added
- **Folder markers** (`hiveguard mark`): each daily scan marks flagged project
  folders with a Finder tag (red for active vulnerabilities, yellow for
  acknowledged-but-still-present, cleared once a project is clean), plus an
  opt-in terminal reminder that warns when you `cd` into a flagged project.
  `hiveguard mark status|on|off|clear|hook` manages it; `mark clear` removes
  everything hiveguard placed (run it before uninstalling).

### Changed
- Release notes are now generated automatically from this changelog on each
  version tag (a GitHub Release is created by CI).

### Fixed
- Formula: the descriptive comment no longer swallows the `url`/`sha256`
  placeholders when the CI renders it.

## [1.0.1] - 2026-08-24

### Fixed
- The daily scan no longer defaults to the whole home folder. A background
  launchd agent on macOS cannot read protected folders (Documents / Desktop /
  Downloads) without Full Disk Access, so a whole-home scan silently found
  nothing and reported `0`. Both `hiveguard daily` and `hiveguard schedule on`
  now require at least one explicit folder and fail with a clear message instead
  of the broken silent fallback.
- Crash (`unbound variable` under `set -u`) when the target folder list was
  empty.

## [1.0.0] - 2026-08-21

Initial Homebrew release.

### Added
- Single `hiveguard` entry point: `add` / `scan` / `daily` / `brew` / `ack` /
  `schedule` / `doctor` / `update`, plus the short `hvg` alias.
- Homebrew distribution via the `maximhoffman/hiveguard` tap
  (`brew install maximhoffman/hiveguard/hiveguard`), with the formula published
  automatically on each release tag.
- `hiveguard daily`: OSV scan → HTML report + macOS notification. On a manual
  re-run it opens today's report and offers to rescan, and recovers the last
  scan's summary on demand.
- **New since last scan**: each scan diffs against the previous one and flags
  new advisories in the report, the notification, and the log.
- **Advisory-scoped acknowledgements** (`hiveguard ack`): muting accepts the
  advisories known at ack time; a genuinely new advisory still surfaces and
  alerts — *new pierces the mute*. Legacy mutes are grandfathered.
- `hiveguard schedule on|off|status`: user-configurable daily scan (time +
  folders) with boot/wake catch-up.
- `hiveguard doctor` (+ `--fix`): install/migration health checks and safe,
  reversible repairs.
- `hiveguard brew`: changelogs of outdated Homebrew formulae before upgrading,
  each with a package description and a copy-ready upgrade command.
- Two independent protection layers: the bumblebee install-time gate and OSV
  on-demand/scheduled scanning.

### Changed
- `hiveguard update` runs `brew upgrade` on a Homebrew install, and `git pull` +
  reinstall on a source checkout.

### Removed
- The `hg` short alias (it collided with Mercurial's `hg`); `hvg` remains.

[Unreleased]: https://github.com/maximhoffman/hiveguard/compare/v1.6.3...HEAD
[1.6.3]: https://github.com/maximhoffman/hiveguard/compare/v1.6.2...v1.6.3
[1.6.2]: https://github.com/maximhoffman/hiveguard/compare/v1.6.1...v1.6.2
[1.6.1]: https://github.com/maximhoffman/hiveguard/compare/v1.6.0...v1.6.1
[1.6.0]: https://github.com/maximhoffman/hiveguard/compare/v1.5.0...v1.6.0
[1.5.0]: https://github.com/maximhoffman/hiveguard/compare/v1.4.1...v1.5.0
[1.4.1]: https://github.com/maximhoffman/hiveguard/compare/v1.4.0...v1.4.1
[1.4.0]: https://github.com/maximhoffman/hiveguard/compare/v1.3.0...v1.4.0
[1.3.0]: https://github.com/maximhoffman/hiveguard/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/maximhoffman/hiveguard/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/maximhoffman/hiveguard/compare/v1.0.1...v1.1.0
[1.0.1]: https://github.com/maximhoffman/hiveguard/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/maximhoffman/hiveguard/releases/tag/v1.0.0
