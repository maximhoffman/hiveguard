# Full-tree `add` build — findings deferred to the final fix wave

Findings from task reviews that affect neither a false "clean" nor the
critical core. Each is fixed in the wave-5 fix wave, not in a round of its own.

## T1 — the gate (`bin/add-gate.sh`)

Source: Sonnet re-review of the T1 fix wave, 2026-12-02.

1. **A network timeout is no longer retried.** The service class is taken
   after dropping words that contain "/", so `i/o timeout` (and
   `net/http: TLS handshake timeout`) never match. The run ends "could not
   be checked" without the two retries. Fails closed. Fix: match the timeout
   wording before the word-dropping step; add a test with the real line
   `… read tcp 10.0.0.1:5->1.2.3.4:443: i/o timeout`.
2. **Test gap: exemption of the gate's own config line.** A mutation that
   turns the full-line match into a prefix match passes all tests. Not
   exploitable (the path is under the gate's own temp folder). Add a test.
3. **Test gap: per-attempt truncation of the empty config.** No test has a
   stub write into the config on attempt 1 and check it on attempt 2.
## T11 — the project copy (`bin/add-project.sh`)

Source: Opus fix of the Sonnet re-review, 2026-12-02.

1. **Design 4.1 lacks the new stop-14 reason** "`<rel>` has a line the check
   cannot read as a setting; the check cannot tell whether bun takes settings
   from it". Add it to design 4.1 and the README.
2. **A `.env` with a multi-line value (a PEM key) stops every `bun add`** in
   that project. Fails closed, but common enough to annoy. Proposal for the
   final wave: accept a quoted value that spans lines (skip to the closing
   quote, print nothing), keep the stop for what still cannot be classified.
   Needs a look at bun's real `.env` parsing (names with `.` or `-`,
   backtick quoting) in the live wave.

## T7 — go (`bin/add-resolve-go.sh`)

Source: Sonnet re-review of the fix wave, 2026-12-02.

1. **A user GOTOOLCHAIN setting is never read** (environment or `go env -w`):
   the check runs with the local Go, the install may switch to another one.
   Low; an unchecked-install route. Proposal: read `go env GOTOOLCHAIN`; any
   value other than `local` or empty/`auto` with no newer requirement → not
   checked. Confirm the real behaviour in the live wave.
2. **Tests: `mk_go` is safe by sequencing only.** Add `no_real go` to
   `run_add`. Missing cases: vendor as a symlink and as a file; a positive
   pseudo-version and `+incompatible` pin; mode A with two targets from one
   module; `toolchain default` in modes A/C; a `-mod=mod` pass case.

## T3 — npm and pnpm (`bin/add-resolve-node.sh`)

Source: Sonnet re-review of the fix wave, 2026-12-02. G1–G3 are handed to
T12 (same file).

1. **Over-stop:** a spec such as `@1 || beta` is rewritten to the exact lock
   version; `left-pad left-pad@1` becomes `left-pad@1.3.0 left-pad@1`.
2. **Tests missing:** a scoped npm name pin and a prefix-name pin on the npm
   side; a name typed twice; the "up" copy and a member-level `.npmrc` for the
   install-folder stops; `-O` / `-D` placement in the pin.

## T5 — pip (`bin/add-resolve-pip.sh`)

Source: Opus fix wave and Sonnet re-review, 2026-12-02.

1. **The guard note is not printed on two paths.** safe-add prints — closed 2026-12-03: the note now prints on every path
   `TREE_NOTES` only after a resolved tree, so "bumblebee guard does not cover
   'python -m pip'" is missing on "nothing to check" and on an
   `--allow-unchecked` install. Needs a safe-add change.
2. **A requirement file can change between the check and the install** (it is
   read about five times). Needs a writer in the folder; low. Proposal: copy
   the files into the temp folder once and hand pip the copies, or compare a
   checksum right before the install.
3. **`keyring-provider`, `proxy`, `cert`, `client-cert` are allowed** in pip's
   settings; `keyring-provider=subprocess` runs the user's own `keyring`
   program during the dry run. Not package code; decide in the final review.
4. **Below Python 3.11 a folder with importable files stops the check**
   (round 2). Common on the macOS system Python. A gentler design: run the
   check and the install from an empty folder with every relative path made
   absolute.

5. **A plan-phase refusal under `--allow-unchecked` installs without `-P` / — closed 2026-12-03: the override carries the isolation flags by Python version
   `-X utf8`**, because the Python version is not known in the pure plan.
   Decide in the final review whether the override path asks the version first.

## T8 — composer (`bin/add-resolve-composer.sh`)

Source: Sonnet re-review and Opus round 2, 2026-12-02.

1. **Over-stop: any globally required package stops the check**, plugin or
   not (a non-empty `require` / `require-dev` or any `allow-plugins` key in
   the global `composer.json`). Common for PHP developers with global tools.
   Gentler: stop only on an installed package of type `composer-plugin`.
2. **Over-stops:** a trailing-dot host, an array-form `allow-plugins`, an
   existing lock entry with a source only or a dev version stops the whole add.
3. **symfony/flex without `extra.symfony.require` counts as inert**, yet Flex
   also unpacks `*-pack` packages after the install. Confirm in the live wave.
4. **A declared composer-type repository is trusted** for name, version and
   host; the short host list (GitHub, GitLab, Bitbucket) needs evidence to grow.

## T6 — cargo (`bin/add-resolve-cargo.sh`)

1. **`registry.default` in a cargo config file is not read** (only the — closed 2026-12-03: a config file that sets another default registry is now an explicit stop
   environment variable). Live wave.
2. **A `sparse+` source in a lock is refused**, taken from memory of cargo's
   behaviour. Confirm with real cargo in the live wave.

## T13 — uv (`bin/add-resolve-uv.sh`)

1. **The tool form stops whenever it runs inside a uv project** (settings — closed 2026-12-03: live run showed uv tool install does not read project settings, stop lifted
   walk). Lift if the live wave shows `uv tool install` does not read them.
2. **No version pin** (it would be written into the tool receipt or the
   manifest). Owner decision.

## Found while folding the amendments into the design (Fable, 2026-12-02)

1. **go, mode C under `--allow-unchecked`** installs the typed word without a — closed 2026-12-03: the unchecked command is the typed target at @latest
   version, which Go refuses (`bin/add-resolve-go.sh:702`).
2. **gem and Composer installs resolve again in full and print nothing about — closed 2026-12-03: both print a resolves-again note
   it**; only uv says so. Add the same one-line note.
3. **Composer's where line does not say** that the install runs the project's — closed 2026-12-03: the where line now says so
   scripts and allowed plugins, which the check ran without.
4. **cargo with `--locked`: a finding in the fresh tree still stops the add**
   although that tree is not installed. Over-stop; design 16.5 option c.
5. **npm/pnpm: a typed range is installed as typed** and resolves again, with — closed 2026-12-03: a note line is printed
   no note line (`bin/add-resolve-node.sh:538`). Design 16.8.
6. **The tamper test matches error text** (`bin/safe-add:342`): a manager — closed 2026-12-03: the test acts only on hiveguard's own names
   message containing ": readonly variable" stops the run with no override.

## T12 — yarn and bun (`bin/add-resolve-node.sh`, `bin/add-project.sh`)

Source: Fable and Opus reviews, Opus fix wave, Sonnet re-review, 2026-12-02.

1. **Over-stops in the project copy:** a `plugins:` key at any depth of a
   `.yarnrc.yml` and a folder inside `.yarn/releases` stop the check.
2. **bun's preload scan is text-based** and over-stops.
3. **The Yarn version is asked in the real folder before the `.env.yarn`
   stop**, so Yarn reads that file once. The user's own file; low.
4. **A second YAML document in `.yarnrc.yml`** indented deeper than the first
   reads as a value. Yarn rejects multi-document files; low.
5. **Backstop for every manager (owner decision, later task):** after the
   install, compare the installed package set with the checked one.
6. **cargo's where line still says "cargo may use either"** after `--locked`. — closed 2026-12-03: the where line now follows --locked
7. **Test summaries print `failed=1` as a flag, not a count.**
8. **Design 5.x:** `go get` is not offered (only `go install`); uv's checked
   install carries `--no-build`; exit 2 for mixed forms exists for go only.

## Shared test helpers (`tests/add-helpers.sh`)

1. **The colour strip fails on invalid bytes under a UTF-8 locale**, so the
   captured error text comes back empty and a test that looks for a reason
   passes or fails for the wrong cause. Run the strip with `LC_ALL=C`.
2. **Every resolver test adopts `no_real`** before any case that removes or
   replaces a manager stub (safe-add keeps the fixed folders as a fallback).

## T1 — continued

4. **`run_bounded`**: a process that detaches before the limit survives;
   each call costs at least one second. Noted in a comment; revisit when the
   manager resolvers use it.

## Live Docker waves (T9), 2026-12-02/03

Source: live runs of the real managers in Docker (Linux arm64). No macOS run of
any manager has been done.

1. **Git dependencies run scripts while the manager resolves.** Real Yarn 1,
   Yarn 3 and 4, npm and pnpm 9 run a git dependency's lifecycle scripts during
   resolution, even with scripts off. The check now switches git off for every
   check call and stops on any repository access.
2. **Yarn majors 1, 3 and 4 are covered**; the Berry check no longer passes a
   Yarn 1 setting, which had made every Yarn 3/4 check end NOT CHECKED.
3. **uv tool install does not read project settings** (`uv.toml`, `[tool.uv]`,
   `.python-version`); the tool-form stop was lifted. uv accepts constraints, so
   a version pin is possible (tool form: recorded in the receipt; `uv add`: lands
   in the lock, not in `pyproject`). Owner decision on design 16 still open.
4. **bun parses a multi-line quoted `.env` value fine**, so T11.2 stays open as
   an over-stop to fix, not as a doubt about bun.
5. **Composer:** 2.9 and later refuses versions with advisories itself; Flex
   unpacks packs but adds no unchecked package; a globally required non-plugin
   package still stops the check (over-stop, see T8.1).
6. **go:** the tool pins `GOTOOLCHAIN=local` for the check; the built binary's
   modules equal the checked ones in and outside a project; the stdlib line says
   "toolchain itself not covered". A local `replace => ./dir` is not copied and
   ends NOT CHECKED (over-stop).
7. **cargo:** with `--locked` every compiled crate was inside the checked
   published lock (hexyl: 33 of 69). `sparse+` sources did not appear in real
   locks.
8. **Host network fact.** `api.osv.dev` answers 403 over IPv4 and 200 over IPv6
   from this machine; `api.deps.dev` (IPv4 only) answers 403. Cause unknown
   (provider or VPN). `--no-resolve` removes the deps.dev dependency; pip works
   on this host again because of it.

## Final review and re-review, deferred

Source: final whole-branch review and re-review, 2026-12-03. None of these
affects a false "clean".

1. **cargo `CARGO_SOURCE_*` and `CARGO_REGISTRIES_*` environment variables are
   not read.** Confirm with the cargo docs whether source replacement can come
   from the environment.
2. **The gate could refuse every entry that carries a commit.** Composer would
   over-stop on it; needs a study of the scanner's output first.
3. **Corepack silently downloads the project's pinned Yarn or pnpm release
   during the check.** The download is not announced.
4. **Over-stops:** pnpm `npm:` alias keys; an npm lock entry without integrity;
   a bun `.env` with a multi-line quoted value (see T11.2).
5. **go: a local `replace` directory** is not copied and stops the check;
   a `GOTOOLCHAIN` set through `go env -w` was not exercised live.
6. **bun global add checks only the new package** and says "empty project".
7. **Yarn Berry with a git dependency over other git transports** was not
   exercised live.
8. **pnpm workspace switch evidence is Linux only.** D9's macOS condition is
   unmet, so the item stays closed.
9. **The uv `--with a,b` splitting rule** is unverified against the uv docs.
10. **pip below Python 3.11** still stops in a folder with importable files
    (see T5.4).
11. **Composer: a globally required non-plugin package** stops the check
    (see T8.1).
12. **No manager has been run live on macOS.** All live evidence is Linux arm64.
13. **Over-stop: a registry named only by a `--registry` word or in npm's
    global npmrc** is not in the allowed archive hosts, so such a run ends
    "could not be checked".
14. **The allowed archive hosts are a union** of every registry line found,
    not scoped per package.
15. **Yarn 3/4 and an http archive host that is not whitelisted:** Yarn fails
    before the archive check and the reason quotes an info line (YN0013)
    instead of the cause. The outcome is still "could not be checked".
16. **Live control (2026-12-03):** with git disabled by environment only, npm,
    pnpm 9/10 and bun exit 0 and drop an optional git dependency from the
    lock. The stand-in git that records calls is what stops these runs; do not
    remove it in favour of the environment switches.

## Owner decisions of 2026-12-03 — built, and what they leave open

Built the same day (design 16.1 b, 16.2 b, 16.3 global tools b, 16.10 a): pip runs
the check and the install from an empty folder with relative paths made absolute;
`uv add` installs with the checked versions as constraints; Composer stops only
on a globally installed plugin; pnpm's line names the exact version it saves.

1. **pip: an absolute `PYTHONPATH` that points into a project still shadows
   modules, and `.pth` files in site-packages or the user site are not looked
   at.** `-I` would close both but changes user-site and `PYTHON*` behaviour —
   a design decision, not taken.
2. **pip: the unchecked install after an argument the reader refused** still
   runs in the user's folder with the words as typed; below Python 3.11 the
   folder is looked at as before.
3. **Over-stop: a relative path in pip's configuration or in `PYTHONPATH`,
   `PYTHONHOME`, `PYTHONUSERBASE`, `PYTHONPYCACHEPREFIX`** stops the check; it is
   never rewritten.
4. **uv: whether `[tool.uv] constraint-dependencies` combine with command-line
   constraints in `uv add`** was not confirmed in the uv documentation. The
   check ran with them in place, so the pins fall inside them.
5. **uv: a `uv.lock` with two versions of one package** gets no constraints and
   the old "resolves again" note.
6. **uv tool form:** the probe of what recorded constraints do to a later
   `uv tool upgrade` is still to run (16.1). **Run, 2026-12-04** — see "uv: a
   later upgrade after a hiveguard install" at the end.
7. **Composer: a global setup that sets its own vendor folder** (config or
   `COMPOSER_VENDOR_DIR`) and requires packages stops the check (fail closed).
8. **Later tasks decided by the owner:** the bumblebee catalogue compared inside
   hiveguard for pip (16.6 c); the comparison after the install (16.11 b);
   cargo counting only the published tree with `--locked` (16.5 c); Composer
   Flex pin (16.3); installing node managers from the checked lockfile (16.8 b,
   its own stage).
   **16.6 c built, 2026-12-04:** pip's checked `name==version` pairs are compared
   with the guard's catalogue (`BB_CATALOG`, default `~/bumblebee-src/threat_intel`;
   11 Python entries on that day) before the install; a hit is a malicious
   finding (exit 1, `--force` overrides it; when the scan also could not run,
   `--allow-unchecked` is needed as well). A missing, unreadable or broken
   catalogue never stops the run; the note says it was not consulted and why.
   Open: versions are compared as written, not in PEP 440's normal form (`1.0`
   and `1.0.0` differ), as the guard does; gem, Composer and go are not compared.
9. **macOS live run:** not done yet. tart was stopped at the owner's word; the
   owner's Parallels macOS machine has no disk files on this Mac (missing since
   2026-03-13) and is being copied over from the old Mac.

## macOS live run of 2026-12-03 (Parallels, fresh macOS 15.6.1 arm64)

Item 9 above is closed. The run used a fresh macOS in the owner's Parallels (the
old machine was not copied), system Python 3.9.6 and Ruby 2.6.10, everything
else from Homebrew; every manager call and install ran inside the machine.

What held: all ten managers check and install; no hiveguard folder was left in
the temp folders after any run (only the managers' own caches); the critical
stop and one "could not be checked" case per manager; pip from a folder with
`json.py`, `ssl.py`, `sitecustomize.py` and `pip.py` ran none of them; Yarn
4.19.0 through Corepack. For npm, pnpm, Yarn 1 and bun (65 packages) and
Composer (10) the installed versions equal an independent fresh resolve; for
cargo the 33 crates downloaded for the build equal the published lockfile.

Fixed after the run:

1. **go: a `go` or `toolchain` line with a trailing comment** was read as
   unreadable, so `golang.org/x/tools@v0.25.0` and `@v0.30.0` ended "could not
   be checked". The comment is now dropped before the value is read.
2. **pnpm workspaces are open** (16.12): the listing after a workspace check
   with pnpm 11.23.0 was empty outside the run folder. pnpm 12 only writes the
   lockfile and never installs into the copy.
3. **pip older than 22.2** (the pip a macOS system Python 3.9 venv bundles is
   21.2.4) has no `--dry-run`: the run now names the version and the upgrade
   command instead of pip's raw error. hiveguard never upgrades pip.
4. **The Composer suite reached a real `composer` and `php`** on a machine that
   has them: `safe-add` appends the system folders to `PATH`, and cases that
   remove the stub fell through to the real binary. The suite now seals that
   tail in its sandbox copy; the tool is unchanged.

Open after the run:

1. **uv: the constraints of `uv add` often do not apply.** A project that
   allows a wide Python range gets two versions of one package in `uv.lock`
   (one per Python range; seen with `requests` and `urllib3`), and the run then
   says the install is not held to the checked versions. Constraints with
   Python-version markers would close it; the owner decides.
   **Decided by the owner, 2026-12-03:** do both — constraints that carry each
   version with its Python range (after a probe that uv accepts such markers in
   `uv add` and that the resulting `uv.lock` equals the checked one), and the
   comparison after the install (16.11 b) in its own turn. If the probe does not
   confirm, the note stays and the comparison is the only cover.
   **Built, 2026-12-03:** the probe (uv 0.9.30 in Docker; the end-to-end run repeated on
   uv 0.13.12 with the same result; `requires-python =
   ">=3.9"`, `uv add requests`) confirmed it — constraints written as
   `name==version ; <marker>` from each block's `resolution-markers` gave a
   `uv.lock` byte-identical to the checked one, and moving one pin (forked or
   not) moved exactly that version, so uv applies them per range. `uv add` in a
   forked project is now held, with a per-range note; when a forked entry has no
   marker, or one with characters outside a short safe set, the run falls back
   to the old "not held" note. uv's docs do not mention markers in constraints
   files; the support rests on the probe.
2. **gem on the system Ruby:** `gem install` fails with a permission error
   (exit 4) unless the user types `--user-install`; the tool passes the command
   as typed and gives no hint.
   **Built, 2026-12-04:** after the check, the resolver asks `gem env gemdir`
   (bounded, like every manager call) and tests whether the user can write that
   folder, or the nearest existing one above it. When the checked install fails
   and the folder is not writable, one line follows the failure line: the check
   passed; the install failed — Ruby's gem folder (…) is not writable by you:
   repeat with `--user-install`, or use a Ruby of your own (rbenv, Homebrew).
   No hint when the user chose a folder (`--user-install` or an abbreviation of
   it, `--install-dir`, `-i`, `--build-root`, a gemrc naming `--user-install`,
   `--norc` or `--config-file`), when gem names no absolute folder, under
   `--allow-unchecked`, or when the install succeeds. The command is never
   changed and `sudo` is never used. `safe-add` carries the line as a generic
   `INSTALL_FAIL_HINT` (unset at start, printed on the exit-4 path of a checked
   install only). Live in Docker as a non-root user: Ruby 2.6.10 / RubyGems
   3.0.3.1 (the macOS pair) — `Gem::FilePermissionError`, exit 4, the hint line;
   with `--user-install` installed, exit 0, no hint. RubyGems 3.5 (Ruby 3.3)
   falls back to the user's folder by itself, so there the install succeeds and
   no hint appears.
3. **cargo: the count of the published tree** includes dev-dependencies and
   crates for other platforms that cargo does not build here (68 counted, 33
   built for hexyl 0.17.0). The check is wider than the install.
4. **The comparison of installed and checked versions** was made against a
   second fresh resolve, because the check's own tree is removed with its temp
   folder; the comparison after the install (16.11 b) is what closes this.
5. **Not run live on macOS:** `uv add` with constraints compared per
   dependency; gem and go per dependency; case-variant file names.
6. **Suite summary line:** `failed=1` is a flag, not a count of failed checks.

## The comparison after the install (16.11 b), 2026-12-04

Built on `feat/add-compare-after-install` (`bin/add-compare.sh`, `bin/safe-add`).
After an install that followed a passed check, the project lockfile of npm, pnpm,
Yarn 1 and Berry, bun (`bun.lock`), `uv add` and Composer is read with the checked
side's reader and compared by name and version: equal, new packages (named,
scanned, exit by the findings rule; a scan that cannot run is exit 3 with the
install in place), missing ones (one dim line), or "could not compare". This
closes item 4 above. Live in Docker (Linux arm64; OSV reached through a host
proxy over IPv6): every family gave "equal" on a plain add, and a wrapper that
added one more package after the real install gave the difference line and the
scan (minimist 1.2.5: critical, exit 1, for pnpm, Yarn 1, Yarn 4 and bun; ms,
six and psr/container clean, exit 0, for npm, uv and Composer). The scan that
cannot run, missing packages and "could not compare" are covered by the suites
only. Not covered: pnpm lockfile v5, `bun.lockb`, global and tool-form installs.
One existing test (add-node A10, a pre-add lockfile and a stub install that
wrote nothing) now has its stub write the lockfile, as the real npm does.

Review fix, same day: entries not from a registry were only counted, so a git,
file or archive-URL entry that only the install brought still printed "equal".
They are now compared by a source identity per lockfile (see spec §16.11). An
entry only on the installed side is listed as "cannot be scanned", "equal" is
not printed, and the run ends with `NOT CHECKED after install: <n> installed
entries do not come from a registry and were not in the checked tree`, exit 3
(0 with `--allow-unchecked`; `--force` does not apply). npm entries whose
`resolved` is http(s) but not a registry archive (`/-/<file>.tgz`) are now such
entries rather than name and version pairs. The line-set diff also no longer
mistakes an empty checked list for the installed one (awk `FNR == NR`).

## uv: a later upgrade after a hiveguard install (probe of 2026-12-04, 16.1)

Docker, uv 0.13.12 (`ghcr.io/astral-sh/uv:0.13.12-python3.12-trixie-slim`),
the real `hiveguard add` end to end with a recorder in front of uv. The
advisory service refused this machine that day (HTTP 403 from api.osv.dev and
from the offline database bucket, host and container alike), so the real
osv-scanner ran offline against an empty PyPI database: it listed every
package, the gate's completeness checks ran as usual, and no advisory could be
found. Nothing in the answers below depends on the advisories.

1. **Tool form today: a later upgrade is not held to versions.**
   `hiveguard add uv black` installed with `uv tool install black --no-build` —
   no constraints. The receipt holds `requirements = [{ name = "black" }]` and
   `[tool.options] no-build = true`, no constraints. `uv tool upgrade black` and
   `uv tool upgrade --all`: "Nothing to upgrade", exit 0 (black was the newest).
2. **Tool form with constraints (option 16.1 c), for the owner's rule:** uv
   copies the constraints into the receipt (`constraints = [{ name = "black",
   specifier = "==24.1.0" }, …]`), not the file path. Deleting the file changes
   nothing: `uv tool upgrade black` and `--all` print "Nothing to upgrade", exit
   0, with uv's hint that black "is pinned to 24.1.0 (installed with an exact
   version pin)"; black 24.1.0 and click 8.1.3 stay. Only `uv tool install black
   --reinstall` drops them. So (a): held for ever, silently — per the owner's
   decision the tool form keeps the "resolves again" note and gets no
   constraints. Nothing to change.
3. **Defect, open — the tool form's `--no-build` is recorded and holds later
   upgrades.** uv stores `no-build = true` in the receipt and applies it to every
   later `uv tool upgrade`. Probe with a local index: tool 1.0 as a wheel,
   installed with `--no-build`; then 1.1 published as an sdist only; `uv tool
   upgrade`: "Nothing to upgrade", exit 0, 1.0 stays. The same without
   `--no-build`: "Updated v1.0 -> v1.1". A tool installed through hiveguard
   therefore never takes a release (of the tool or of a new dependency version)
   that ships no wheel for the machine, and the upgrade says nothing about it.
   Proposed fix (owner decides): a dim note after a tool-form install — uv
   recorded `--no-build` for this tool; later `uv tool upgrade` takes only
   releases with wheels; `uv tool install <tool> --reinstall` lifts it. Not
   removing `--no-build` from the install: the install resolves again, and
   without it could build an sdist release the check never saw. Not editing
   uv's receipt.
   **Decided by the owner, 2026-12-04:** keep `--no-build` on the tool-form
   install (it keeps a package's build code from running at an install that
   resolves again), and say so once. Built: a dim note in the tool form's notes,
   shown with every checked `uv tool install` (hiveguard always adds the flag
   there; a `--no-build` the user types is refused as not understood, so there
   is no case where the user's own flag gets the note): "uv remembers the
   no-build setting for this tool: a later 'uv tool upgrade' takes only releases
   that ship a ready-made wheel; to lift it, run 'uv tool install <name>
   --reinstall' yourself". The name is the folded, grammar-checked one. No note
   for `uv add` (no receipt), and none for `uv tool run` / `uv tool …` (refused,
   no install) or an `--allow-unchecked` install (no `--no-build`); `uvx` is not
   a form of `hiveguard add`. Tests in `tests/add-uv.test.sh`.
4. **`uv add`: a later plain upgrade behaves normally.** The install was `uv add
   requests --no-build --constraints /tmp/hiveguard-add.…/uv/constraints.txt`
   (five `name==version` lines; project with `dependencies = ["urllib3<2.3"]`).
   Afterwards `pyproject.toml` holds `requests>=2.34.2` and `urllib3<2.3` only;
   `uv.lock` holds no constraint, no manifest entry and no temp path. `uv sync`
   exit 0; `uv lock --upgrade` exit 0; after the user lifts the cap to
   `urllib3`, `uv lock --upgrade` printed "Updated urllib3 v2.2.3 -> v2.8.0" and
   `uv sync` installed it. The deleted temp file is never asked for.

## Composer: the Symfony Flex pin applied by the check (16.3 b), 2026-12-04

The check used to stop on every project with `extra.symfony.require`, which is
the standard Symfony skeleton. It now writes the pin into its throwaway copy as
root `conflict` rules for the packages Flex restricts (read from Flex's two
default index files on GitHub, as data) and resolves without plugins, as
before. Probe in Docker (Composer 2.11.3, Flex 2.12.0; 8.1.* and 7.4.*
skeletons; `symfony/uid`, `symfony/http-client`, `symfony/clock`,
`lexik/jwt-authentication-bundle`, `knplabs/knp-paginator-bundle`,
`symfony/serializer-pack`): the locked names and versions equal a Flex-enabled
`composer require` in all nine cases (packs: equal to Flex's own resolve before
it unpacks). Without the rules the 7.4 skeleton got eight Symfony packages at
8.x. Every form not probed stops with its reason (see the spec, 16.3). Live
end to end in Docker (8.1.* skeleton, `php-http/discovery` set to false):
`hiveguard add composer lexik/jwt-authentication-bundle` checked, came out
clean and installed; the installed `composer.lock` equals the checked one, 45
of 45 names and versions, no Symfony package at 8.2.

Open: (1) the standard skeleton also allows `php-http/discovery`, which is not
on the inert list, so it still stops with the plugin reason until that entry is
removed or set to false; (2) a root constraint outside the pin, which Flex lets
through with a warning, fails the check's resolve and stops; (3) Flex without a
pin also sets `COMPOSER_PREFER_DEV_OVER_PRERELEASE`, which the check does not;
it only matters when a dev and a prerelease version compete.

## Composer: an allowed plugin that is installed nowhere (16.3, variant 2), 2026-12-04

Open point (1) above is closed. The skeleton allows `php-http/discovery`
without installing it, so every fresh Symfony project stopped. Probe (Composer
2.11.3, discovery 1.21.0): the plugin acts only when installed; after a
`require` it adds HTTP client / PSR-17 factory packages and runs a second
install. Owner decision (variant 2): an allowed plugin outside the inert list
that is in neither the project's `composer.lock` nor the resolved tree cannot
act and no longer stops (dim note); one in the lock, or in
`vendor/composer/installed.json` (where Composer loads plugins from), stops as
before; one arriving with the add stops after the resolve with its own reason
and a hint. Fail closed: no lockfile, a custom `vendor-dir` /
`COMPOSER_VENDOR_DIR`, or a project that is itself a plugin keep the old stop;
wildcards count as allowing every plugin and are judged by package type
(`composer-plugin`, `composer-installer`). Tests: `tests/add-composer.test.sh`
section 7c. Live in Docker (8.1.* skeleton, discovery allowed and not
installed): `monolog/monolog` passed with the note, checked clean, installed,
installed tree equal to the checked one (33 packages); `openai-php/client`
stopped after the resolve ("arrives with this install (one of the 37 packages
of the checked tree)"), nothing installed.

Open: (1) the check sees only the tree it resolved; a plugin that a release
published between the check and the install brings in is covered only by the
"resolves again" caveat; (2) a "trusted plugins" setting was not built.

## Owner decisions of 2026-12-04 (not built yet)

1. **Composer plugins the check does not know (Symfony skeleton,
   `php-http/discovery`): configurable, agreed.** The developer lists the
   plugins they trust in hiveguard's settings. For a listed plugin the check
   runs instead of stopping, the output says the plugin may add packages
   beyond the checked tree, and the comparison after the install (16.11 b)
   reports and scans whatever it added. Nothing in the developer's project is
   switched off: the install runs with the project's plugins as before. To do
   first: a live probe of what `php-http/discovery` does at install. Cost if a
   trusted plugin is bad: the extra packages are seen after the install, not
   before.
2. **The bumblebee catalogue is not hiveguard's list.** It is the
   `threat_intel` folder of the open project
   https://github.com/perplexityai/bumblebee, one file per known campaign,
   kept by that project. Seen on 2026-12-04: code commits up to 2026-12-02, the
   last catalogue entry added on 2026-10-08, one catalogue branch of
   2026-11-17 not merged. It is a curated list of specific campaigns, not a
   feed of fresh advisories. Extending the catalogue check to gem and Composer
   is open, not decided.

### Later the same day: two probes and what the owner decided

3. **Catalogue against OSV (measured 2026-12-04).** 2570 package and version
   pairs of the bumblebee catalogue were queried at api.osv.dev: OSV knows
   1088 (42%). npm 1072 of 1697, PyPI 16 of 16, Packagist 0 of 700 (four
   `laravel-lang` packages), RubyGems 0 of 155, Go 0 of 2; controls with
   known-vulnerable packages confirmed the three ecosystems answer. Another
   382 entries are editor extensions, which OSV does not hold. For 625 npm
   misses "OSV knows nothing of the package" was shown on a sample of 15 only.
   **Decision: the catalogue check is extended from pip to the other
   managers** (gem, Composer, Go, the npm family, uv), for the whole checked
   tree.
4. **`php-http/discovery` probed live** (Docker, Composer 2.11.3, PHP 8.5.13,
   discovery 1.21.0, skeletons 7.4.* and 8.1.*). The stock skeleton only
   pre-allows the plugin; it is not installed. Libraries such as
   `openai-php/client` bring it in; then, after the install, it picks a
   missing HTTP client or message factory, writes it into composer.json and
   runs a second install: `require openai-php/client` gave 5 packages more
   than the plugin-less resolution. A run without install shows nothing (the
   plugin reads only installed packages), so the addition can be seen only
   afterwards; a later plain `composer update` adds the same packages.
   Requiring the implementations explicitly, or pinning them in
   `extra.discovery`, makes both trees equal.
   **Decision (variant 2):** a plugin that is allowed but present neither in
   the project's lockfile nor in the checked tree does not stop the check.
   A plugin that is present, or arrives with the added package, stops the
   check unless the developer listed it as trusted; then the check runs with
   a warning and the comparison after the install reports and scans what it
   added. In both cases the output says how to make the result predictable
   (require the HTTP client explicitly). Where the trusted list is written is
   still open.
5. **The shell guard reports "clean" without checking (found 2026-12-04).**
   Fact: the guard (`bin/bumblebee-guard.sh`, hiveguard's own file) calls the
   upstream `bumblebee` binary and discards its stderr. The owner's binary is
   v0.1.1; every catalogue file in `~/bumblebee-src/threat_intel` has
   `schema_version` 0.2.0. A run on an empty folder ends with
   `unsupported exposure catalog schema_version "0.2.0" (supported: "0.1.0")`,
   exit 2. `_bb_scan_dir` counts zero findings and the guard prints
   `bumblebee: clean` for npm, pnpm and bun installs. The pip catalogue check
   of 1.11.0 reads the files itself and is not affected. Since when: not
   established (schema 0.2.0 merged upstream on 2026-07-16).
   Research the same day (`docs/research/2026-12-04-*.md`): the catalogue is a
   hand-kept retelling of public vendor write-ups; the binary is an endpoint
   inventory scanner, not an install gate.
   **Decision:** remove the upstream binary from the guard. The guard reads
   the catalogue files itself, as the pip check does; a check that cannot run
   is said as such, never as "clean". hiveguard stops advising to install the
   binary; the catalogue stays an optional source. Built after the catalogue
   check for all managers lands, since it reuses that reader.
6. **Bumblebee is dropped as a data source too (owner, 2026-12-04, later).**
   Fact: upstream treats its shipped catalogue as an example and "trusted
   operator input"; freshness is meant to come from the operator's own
   intelligence (a paid feed, a security team). A lone developer has neither,
   so the shipped catalogue as the only source is late by design.
   **Decision:** hiveguard ends its use of bumblebee: neither the binary nor
   its catalogue as a named source. The mechanism stays: hiveguard compares
   the tree with its own list, in a format it controls. Two follow-ups:
   read bumblebee's source once for scanning practices worth taking over;
   research which sources (feeds, news, advisories, possibly not open) report
   confirmed compromises fast enough to build hiveguard's own list from.
   The catalogue check for all managers that is being built keeps its value
   as that mechanism; its default source and wording change afterwards.
7. **Where the trusted Composer plugins are listed (owner, 2026-12-04).**
   Options were the developer's own hiveguard settings (`~/.hiveguard/config`)
   or a file inside the project. A list inside the project is written by the
   project's author, so a foreign or compromised repository could declare its
   own plugins trusted. **Decision:** the developer's own settings; a
   project-level list may be added later, only with the developer's
   confirmation.
8. **Where hiveguard's own list of compromised packages comes from (owner,
   2026-12-05).** Measured the day before (`docs/research/2026-12-04-fast-sources-and-measured-delay.md`):
   OSV learns of npm and PyPI compromises in 1.3 to 4.4 hours as a rule, news
   in 10 to 32 hours; the Datadog dataset (npm, PyPI) is open but syncs
   unevenly (a 29-day gap in November 2026). Options were an empty personal
   folder, a list kept by hiveguard's maintainers, or automatic download of
   open datasets. **Decision:** automatic download now: hiveguard keeps its
   own list folder, fills it from the open Datadog dataset by itself, and
   reads the developer's own entries from the same place. A list kept by hand
   in hiveguard's repository is not built. The check for all managers that
   read bumblebee's folder is rebased onto this folder before it is merged;
   no text about bumblebee goes to main with it.

## The guard's catalogue for every manager it covers (16.6 c), 2026-12-04

OSV, which the scan reads, knows 0 of 700 Packagist, 0 of 155 RubyGems and 0 of
2 Go entries of the bumblebee guard's catalogue, and 63% of the npm ones; until
now only pip compared its tree with the catalogue. The reader moved out of the
pip resolver into a shared file (`bin/add-catalogue.sh`), loaded, made
read-only and checksummed with the gate; pip calls it and keeps its own lines.
gem, Composer, Go, uv and npm, pnpm, Yarn, bun now compare the files the gate
scans, with one note line, and the packages that only the install brought
(16.11 b) are compared before their scan verdict. Name and version rules per
ecosystem are in the spec, 16.6. Fix found on the way: a catalogue version `*`
(schema 0.2.0: any version) was compared as the literal version `*`, so pip
never matched it; it now matches every version (test in add-pip, section 8).
cargo is left out: the schema has no crates ecosystem. Tests: a new
`tests/add-catalogue.test.sh` for the rules, and end-to-end cases in add-flow,
add-pip, add-gem, add-composer, add-go, add-node, add-node-yarn-bun and add-uv.
No live run: the comparison only reads JSON files and the checked lockfiles,
which the suites cover with the managers' own lockfile fixtures.

## hiveguard's own list of compromised packages; bumblebee dropped, 2026-12-05

The bumblebee binary and its `~/bumblebee-src` catalogue are no longer used.
hiveguard reads one folder, `~/.hiveguard/compromised/` (`HIVEGUARD_COMPROMISED`):
your own `*.json` files at the top, and `downloaded/` with the npm and PyPI
manifests of Datadog's Malicious Software Packages Dataset (Apache-2.0),
converted to the same entries form (`null` = every version). New:
`bin/compromised-list` (`hiveguard list status|update`, and the checks the shell
guard calls), `bin/hiveguard-guard.sh` (the guard, no binary needed; the old
`bumblebee-guard.sh` only loads it). Downloads happen from the daily scan and
`hiveguard scan` (at most every 6 hours) and `hiveguard list update`, never from
`add` or the guard; HTTPS only, fixed host and paths, no redirects, size and
time caps, `jq` validation, atomic rename; a failure keeps the old copy. Texts
everywhere say "hiveguard's list of compromised packages", with the sources and
the download's age; `BB_CATALOG` set gives one "no longer read" note. doctor
checks the folder, the download, `jq` and a canary; install.sh no longer looks
for bumblebee. Matching rules unchanged. Live check from the host (2026-12-05,
plain curl, read-only GET): npm manifest 1,769,870 bytes, 50,193 entries
(48,116 every version); PyPI 49,800 bytes, 1,835 entries (1,817 every version).
Tests: new `tests/compromised-list.test.sh` (curl stub) and
`tests/guard.test.sh` (bash and zsh); add-* suites and strict-hook moved to the
new folder and wording; other suites set `HIVEGUARD_COMPROMISED_DOWNLOAD=0`.

## The bounded run no longer costs a whole second per call, 2026-12-05

`run_bounded` started its command in the background and checked once a second
whether it had ended, so every bounded call took at least 1 s, even one that
ended in 10 ms; one `hiveguard add` makes several. Now a runner writes the
command's pid and, when it ends, its exit status on a pipe; the watchdog
reads that pipe with `read -t <limit>`. The status line ends the wait at once;
when the limit passes first the watchdog stops the process tree (TERM, 1 s,
KILL, then 124, as before). The limit is never shortened; the exit status, the
two output files and the silence on the terminal are unchanged. No fractional
`sleep` and no timer process are needed.

The first version of this fix (commit 1ecf430) cancelled a sleeping watchdog
with a trapped signal. A signal that arrived just before the watchdog blocked
in `wait` ran its trap only after the whole limit: 38 of 1000 fast calls with a
3 s limit waited the full 3 s, and 15 of 300 with a 23 s limit (3 of them also
returned a false non-zero status). A coordinator's run of the gate suite hit
it once and waited 4711 s. A second attempt (STOP, then kill the timer, then
CONT) left 31 orphan timers in 1000 calls on Linux: STOP takes effect
asynchronously. The pipe version: 0 hangs in 5000 calls on macOS and 3000 in
the `bash:3.2` image (busybox `sleep`, `pgrep`); 20 rounds of a TERM-proof
command at a 1 s limit and of a command ending 1 s before a 2 s limit gave the
right status every time, on both. Test 19g guards it.

Measured on an Apple M4 Max: `tests/add-go.test.sh` 586 s before, 116 s
after; checks over 2 s 104 before, 3 after (the time-limit test and load
noise).

## Composer: trusted plugins from the user's settings (16.3, variant 2, second half), 2026-12-05

Open point (2) of the "allowed plugin that is installed nowhere" section is
closed. Owner decision: the developer lists the
plugins they trust in their own hiveguard settings, never in the project:
`composer_trusted_plugins=vendor/name …` in `~/.hiveguard/config` (or
`HIVEGUARD_CONFIG`). safe-add reads the key as data before the resolver loads
(never sourced; last line wins; exact names in lower case; entries with `*` or
not a package name ignored with a yellow note naming them; an unreadable file
trusts nothing, with a note) and makes the result read-only. A trusted plugin
that is installed or arrives no longer stops: the check runs on without
plugins, prints a yellow warning (plus the php-http/discovery hint), and the
comparison after the install lists and scans what the plugin added with its
usual exits (0 / 1 / 3). When that comparison cannot run, exit stays 0 as for
every such case, and a second yellow line says what the trusted plugin may
have added was not compared and not checked. Under a wildcard a plugin-type
package passes only by its exact trusted name. Fail-closed stops are kept for
trusted plugins (no lock, custom vendor folder, a plugin root, merge-plugin),
with a "does not lift this stop" hint when a trust list exists. An untrusted
plugin's stop now shows the exact line that would trust it. Tests:
`tests/add-composer.test.sh` section 7d and the new hint checks in 7c.
Live in Docker (`composer:2` 2.11.3, 8.1.* skeleton, discovery trusted):
`openai-php/client` warned, checked clean (5 packages), installed; the
comparison listed `nyholm/psr7`, `psr/http-factory`, `symfony/http-client`,
`symfony/http-client-contracts` and scanned them clean, exit 0.

Open: the no-lock and custom-vendor-folder stops could be relaxed for a
plugin whose exact name is trusted; kept closed on purpose until decided.

## hiveguard's list: the review's fix wave, 2026-12-05

- npm `v1.2.3` and `=1.2.3` were not normalised, so a listed 1.2.3 asked as
  `v1.2.3` printed "not listed"; both are now 1.2.3 before matching.
- An ecosystem with no entries was reported as "compared (0 entries)": a false
  green. It is now "not checked: hiveguard's list has no entries for <eco>"
  (exit 2) in the guard and `check-project`, and "not consulted" in add's note.
  The guard says a given reason in yellow once per shell, then one dim line.
- go: only `get`, `install`, `mod tidy`, `mod download` are checked; `go build`
  and the other `mod` subcommands pass untouched.
- `HIVEGUARD_GUARD_CONTEXT=add` is honoured only in a non-interactive shell.
- `hiveguard list verify` (and doctor) runs the real reader on every real file,
  downloaded ones included; a dataset with no entries fails. Canary kept.
  The reader also no longer read an empty tree as the list (awk `NR == FNR`):
  a line that matches nothing is added to the tree.
- `check-project` walks up to the nearest lockfile (stops at `.git`, `$HOME`,
  `/`, and for pnpm at `pnpm-workspace.yaml`) and names the file it read.
- After a global npm install: `npm rebuild -g`. yarn 2+: `YARN_ENABLE_SCRIPTS=false`
  then `yarn rebuild`; yarn 1: `--ignore-scripts` and a line that its scripts did
  not run; an unreadable yarn version: not checked, runs as typed.
- The reader skips `datadog-<other>.json`; the lookup reuses the check's jq
  output. 50k-entry list, 500-package lockfile, best of 3 on an Apple M4 Max:
  `check-command npm install foo` 755 ms before, 427 ms after; `check-project
  npm` 419 ms before, 422 ms after (one pass already).
- pip: no green line from the command line; the plan check gives the verdict.
  Docs: pip's `--dry-run --report` builds source distributions before the plan
  is checked; `hiveguard add pip` is the check before any code runs.
- Flags before the subcommand and npm's aliases are read; `--location global`
  is not a package name; an unreadable shape says "not checked" (check-command
  exit 4 = not an install, run as typed).
- `update` takes a `mkdir` lock (stale after 10 minutes); a second run says
  "another update is running" and changes nothing.

## hiveguard's list: the re-review's fix wave, 2026-12-05

- F1 `pip -v install x` ran unchecked: a version or help flag passes only when
  it is alone; leading flags are read, an unknown one says "not checked".
- F2 `update`: INT, TERM and HUP release the lock and the temp folder (bash
  3.2 runs no EXIT trap on a fatal signal); a stale lock is moved aside in one
  `mv`, so of two runs only one takes it over.
- F3 check-project read the lockfile of an unrelated project above: the walk
  stops at the nearest `package.json` and goes above only to a workspace root.
- F4 an own entry of a control character matched the reader's empty-tree line
  and every check reported a `?` hit: own files now get `?` for control
  characters, and the empty-tree line has no tab and is skipped.
- F5 a `downloaded/` file not named `datadog-<eco>.json` is named by verify
  and doctor ("not read: unknown dataset name"), never read.
- F6 no go.mod check after `go install` (it builds outside the project).
- F7 `yarn global add`, bundled short flags (`-gD`), `go -x get`; npm's
  `--ignore-scripts` goes before `--`.
- F8 `HIVEGUARD_GUARD_CONTEXT=add` also needs hiveguard's own safe-add as an
  ancestor process (resolved path, at most 4 levels, `/proc` or `ps`).
  A path with spaces is recognised (each prefix of the command line that ends
  at a space is tried); a guard linked from `~/bin`, a linked `safe-add` and a
  linked folder all resolve to the same real file (tests in guard.test.sh).

## OSV refusing the network address: said plainly, 2026-12-05

**Measured.** With the owner's VPN on, POST `/v1/query` and `/v1/querybatch` on
`api.osv.dev` over IPv4 got HTTP 403 with Google's HTML error page; the same
request with `curl -6` got 200, a GET of `/v1/vulns/<id>` got 200 over IPv4,
and with the VPN off everything was 200. osv-scanner prints `client error:
status="403 Forbidden" body=<!DOCTYPE html>…` and the whole page, and exits
127. The 127 is osv-scanner's own code for a general error (2.7.0: a bad
`--format` also exits 127), not the shell's "command not found". The daily
scan failed from 22 Nov to 5 Dec with a line of the page's CSS as its reason,
and `hiveguard scan` threw stderr away and said "done".

**Built.** `bin/osv-refusal.sh` recognises the refusal (Google's 403 page for an
OSV `/v1/` path, nothing looser), gives one plain message, and runs one probe:
a fixed lodash 4.17.20 query, no project data, over `-4` and over `-6`, 5 s
each, giving one line such as "Over IPv6 OSV answers; over IPv4 it refuses."
The probe runs only after a recognised refusal. `daily`: the `FAILED` log line,
`osv-run.json`'s error (so `hiveguard status`) and the printed lines carry the
message and the probe line; the printed line explains 127. `scan`: any scanner
failure is reported (its first error line, or the refusal message) and the run
ends with exit 1 instead of "done". `add`: the not-checked reason names the
refusal; outcome, exit code, retries and fail-closed stops are unchanged.
Tests: `tests/osv-refused.test.sh`, `tests/add-gate.test.sh` (3, 3b, 3c, 4, x20).

**Review fix wave.** The probe now passes `-q` as curl's very first argument
(only there does curl skip `~/.curlrc`, whose proxy or `--resolve` lines could
send the probe along another path than the scan); the test stub checks it.
`daily` in a terminal hid its "Last output" lines for any Google "does not have
permission" page, a looser rule than the one used for the failure record; it
now loads the helper once and uses the same strict rule in both places, so a
403 page for another path keeps the scanner's last lines (tested through
script(1), which gives it a terminal). `scan` survives a missing helper (a
leftover `~/bin/deps-audit` copy): a scanner failure is still reported with
the generic line and exit 1. Its error line now also drops DEL, byte-wise in
the C locale. New tests: exit 128 counts as an answer, ESC and DEL never reach
the output, and two near misses (a 429 page for a `/v1/` path, a 403 page for
another path) are not called a refusal.

**Not built: retry over IPv6.** osv-scanner 2.7.0 has no flag or environment
variable for the address family or the API host (`scan --help`; the API base
`https://api.osv.dev` is a constant in the binary), and Go's resolver has no
"prefer IPv6" switch. Forcing it would need a local proxy, `/etc/hosts` or
resolver changes, all ruled out. **Not built either: offline databases** as a
fallback (`--offline-vulnerabilities --download-offline-databases`): the
download comes from a different host (Google Cloud Storage, not the refused
API) and could work behind the VPN, but it is a large per-ecosystem download
and changes what a scan means (data as old as the last download); worth a
separate decision.

## Fresh-install check, 5 Dec 2026: small fixes

A fresh install on a bare macOS 15.6.1 machine showed two rough edges.

- **Installer prerequisites.** With only the optional `gh` missing, install.sh
  printed "Resolve the above, then re-run. Required: jq, osv-scanner." and then
  went on anyway; with a required tool really missing it also printed that line,
  linked everything and exited 0. No test or doc gave a reason to carry on, so
  the behaviour now matches the words: a missing `jq` or `osv-scanner` stops the
  installer before anything is linked (exit 1, the install command, "re-run
  <full path>/install.sh"); a missing optional tool (`gh`, `brew`) is one line
  saying what it adds and how to add it, and the install carries on with no
  re-run request. Review fix wave: the check looks where the scripts look
  (HIVEGUARD_TOOL_PATH, the caller's PATH, then /opt/homebrew/bin,
  /usr/local/bin and the system folders), so a shell without `brew shellenv`
  is not stopped for a tool the scan would find; the stop line says "nothing
  was linked" (not "or changed": under `hiveguard update` the pull already
  happened) and names the installer by its full path; with Homebrew missing,
  every hint says to install Homebrew first. HIVEGUARD_INSTALL_SEARCH_DIRS
  replaces the fixed folders (a test seam: the tests point it at an empty
  folder so this machine's real Homebrew tools stay out of sight).
  `hiveguard update` runs the installer under `set -e`, so a stop there ends the
  update without its "Updated" line. README (source install) says so.
- **`hiveguard --version` without git.** A copy installed from a source archive
  (no `.git`, no VERSION) printed git's "fatal: not a git repository" and exited
  128. It now prints `hiveguard (version unknown: no VERSION file and no git
  checkout)` and exits 0 (a `.git` git cannot read gets its own plain line).
  Git checkouts and VERSION-file (Homebrew) installs print what they did.
  `hiveguard status` turns that line into the empty version string its JSON
  contract asks for (docs/status-json.md).
- Tests: tests/install.test.sh (new; HOME and PATH sandboxed, the installer run
  with --no-agent --no-strict, stubs only, no network).

## The shell guard with a pip that cannot plan (pip 21), 2026-12-05

Observed on a bare macOS 15.6.1: Apple's Command Line Tools ship pip 21.2.4,
which has no `--dry-run --report`. The guard printed `not checked: pip could
not compute an install plan …` and installed as typed. The names typed on the
command line were already checked before the plan (a listed one stopped the
install), but the line said "not checked", the names inside `-r` files were
not read at all, and `-e`, paths and URLs passed without a word.

**Owner decision, 5 Dec 2026.** With a pip that cannot plan, the guard checks
at least the packages NAMED on the command line against the list. A named
package that is listed (every version, or the exact version typed) stops the
install before it runs, with the same block message and exit code as the pip
plan block. Otherwise the install runs as typed, and one line says plainly
that only the named packages were checked, that their dependencies were NOT
checked, and that pip 23 or later is needed for a full check
(`python -m pip install -U pip`). That line is yellow and never looks like the
green "checked" line. A check that could not run is said and does not block.

Built:
- `hiveguard list check-pip-names <reason> <hint> <pip arguments…>`, called by
  the guard when the plan fails (and when it has no temporary file for it):
  the names typed and those of the requirement files (`-r FILE`, `-rFILE`,
  `--requirement[=]FILE`, and `-r` lines inside them, relative to the file
  naming them; at most 20 files, 5 levels). Lines: continuations joined,
  comments, `-c` and other option lines dropped, markers and `--hash` removed.
  Names in PyPI's normal form through the list reader's existing PEP 503 match
  (no second normaliser); the spec parser is now one helper (`_pypi_spec`)
  shared with check-command.
- A hit: the banner, `pip install stopped before anything was installed:`,
  `Install cancelled.`, exit 2 from the guard.
- Otherwise `⚠ hiveguard: partly checked: only the packages named (…) were
  checked against its list of compromised packages, none listed (…)`, then,
  when they apply, `not checkable by name, NOT checked: -e …, <path>, <URL>`,
  `requirement file X could not be read, NOT checked`, `some versions of X are
  on the list (…): the version pip picks was NOT checked (to check first:
  hiveguard add pip X)`, then `their dependencies were NOT checked: <reason>;
  for a full check, upgrade pip: python -m pip install -U pip; pip installs as
  typed`.
- A range or no version, with only some versions listed: not stopped (as for
  npm); named in the partial line. Nothing checkable by name (`pip install
  ./pkg`, `-e .` alone): today's `not checked` line, unchanged.
- pip 23 and later: unchanged (requirement files are still read only by the
  plan). The "some versions" warning before the plan now adds "(pip 23 or
  later; with an older pip, it is not)".
- Not extended: only `pip` is wrapped; `pip3`, `python -m pip`, `uv` are not.

### Review fix wave, 2026-12-05

Each of the first four let a listed package through while the line said
"none listed":
- Short bundles (`-Ur FILE`, `-qrFILE`) and abbreviated long options: a
  bundle is read letter by letter (known no-value letters, then one that
  takes a value: the rest of the word or the next argument). A long option
  is matched exactly or as an unambiguous prefix (`--requirem`), as pip's
  optparse does. An option it cannot read (`--req` is ambiguous, `-Zx`
  unknown) and the argument after it are named as NOT checked, never shown
  as a checked name. Re-review fix: the argument after such an option is
  still checked against the list as a name (`pip install --foo evil`
  stops when `evil` is listed; 30011a3 let it through). An option value that
  happens to equal a listed name also stops: an accepted false block. The
  no-value option table now follows pip's documented `install` and general
  options (`--no-user` was missing), written without running pip. With no
  name checked, the plain not-checked line still names the options and
  arguments it could not read.
- CR line ends and a UTF-8 BOM in requirement files are dropped.
- An exact version also matches its trailing-zero forms (`==1.0.0` stops when
  `1.0` is listed; PEP 440 release padding only, no full comparer). With an
  exact version not listed, the listed ones are named.
- Continuation lines join with nothing, as pip does.
- Markers and spaces on the command line (`'x==1.0;python_version>"3"'`,
  `'x == 1.0'`) keep the version.
- A line with `${` is named as NOT checked (pip expands it).
- One awk pass per file writes the names for the check directly: a
  3,000-line file takes about 0.15 s (was 13 s).
- No names but an unreadable requirement file (`-r -`, a FIFO, a folder): the
  not-checked line names it. Only regular files are read.
- The "some versions" note for a name typed without a version appears once
  (check-command's warning); file names and exact versions are named in the
  partial line.
- The partial line shows at most 5 not-checkable items and 5 unread files,
  then "and N more"; `clean` drops a BOM and shows bidi controls as `?`.

### Shell guard: pip3 and python -m pip, 2026-12-05

Owner decision (5 Dec 2026): the shell guard covers `pip3` and `python -m pip`
the same way as `pip`. On a bare Mac there is no `pip` outside a virtual
environment, only `pip3` and `python3 -m pip`, and those ran with no
hiveguard line. uv follows as a separate task.

- `pip3`, and `pip3.N` found on PATH when the guard is sourced: the same plan
  check (pip 23+), the same named/`-r` check with an older pip, the same block
  (exit 2) and lines. The check runs with the program typed: the pip function
  now takes the program as words (`pip3`, `python3 -I -m pip`), so the plan,
  the names check and the install all use it.
- `python`, `python3`, and `python3.N` found on PATH: only
  `<python> [interpreter options] -m pip …` goes to the pip check, run as
  `<python> [options] -m pip`. Options are read as CPython reads them (bundles
  such as `-IB`, `-Im pip`, `-mpip`; `-W`/`-X` take a value). A script, `-c`,
  `-`, no arguments: one `case`, then `command`. Anything not understood
  (a long option, an unknown letter) runs as typed, silently. Measured
  pass-through cost: about 0.06–0.1 ms per call in bash and zsh.
- Versioned names are discovered at source time (a glob over PATH, no
  subprocess), not a fixed list: a wrapper for a name that is not installed
  would make `command -v python3.99` lie. A version installed later is
  covered from the next shell.
- A python name the user owns is left alone: an alias (defining a function
  over it would also break the parse in zsh), or a function that is neither
  this guard's nor strict mode's bare wrapper. `alias python=python3` then
  reaches the python3 wrapper. `pip3` is defined like `pip` (unconditionally).
- Not installed: the same "command not found" words as the other managers,
  exit 127, for every use of the name (no line number inside the guard).
- `hiveguard add` runs pip as `<absolute path> -m pip`, which no wrapper
  sees; HIVEGUARD_GUARD_CONTEXT=add is honoured by the new wrappers through
  the shared pip check. hiveguard's own scripts that call python3 do not
  source the guard.
- Not covered: uv, pipx, `pip download`, `pip wheel`, `python -m ensurepip`.

Review fix wave (same day):
- A user alias named like a guarded command (`alias pip=pip3`, common on
  macOS, or `alias npm=pnpm`) made zsh refuse the `name() {` line, so sourcing
  stopped with 126 and every later wrapper was missing; in bash it redefined
  the aliased target. Every wrapper is now `function name { … }`, which
  neither shell alias-expands: the guard loads completely and silently. The
  alias still expands first when typed (`pip` → `pip3` → `python3 -m pip`
  reaches a guarded wrapper); an alias to a full path is not guarded (README).
- The python recogniser is public (`hiveguard_guard_py_pip`), so a plain
  python call never reloads the helpers in a shell snapshot, and a recognised
  `-m pip install` with the guard's file gone says "not checked … running
  unchecked"; every other python call stays silent.
- `python3 -m pip.__main__ …` is recognised as pip.
- `pip`, `pip3`, `python`, `python3` are wrapped whether or not installed
  (as `pip` always was), so a virtual environment activated later is
  guarded; `command -v python` then names a function. Versioned names stay
  found-on-PATH only. A user alias is no longer a reason to skip a python
  wrapper; a user function still is.
- `hiveguard add pip` notes now say the guard does not see that install
  (pip runs by the interpreter's full path), instead of "does not cover
  'python -m pip'".

### Shell guard: uv and uvx, the packages named, 2026-12-06

Owner decision (5 Dec 2026): the shell guard covers uv. The packages NAMED in
a uv command are checked against hiveguard's list before uv downloads
anything. A listed one stops the command (exit 2) with the same block as pip,
naming the uv command stopped (`uv add stopped before anything was
downloaded:`). Otherwise uv runs as typed after one yellow "partly checked"
line (their dependencies were NOT checked); never the green line. A check
that cannot run says so and does not block. Commands that name no package
(`uv sync`, `uv run` project sync, `uv lock`, script metadata) say nothing
and pass through.

- Checked: `uv add`, `uv pip install`, `uv tool install`, `uv tool run` and
  `uvx` (the command's package, or `--from`; plus `--with`), `uv run --with`
  / `-w` / `--with-requirements` (only those packages), `uv tool upgrade
  <names>`. `-r` / `--requirements` / `--with-requirements` files in
  requirements.txt format go through pip's existing reader (nested `-r`,
  `-c` skipped, the same not-checked items). pyproject.toml, pylock.toml,
  `.py` and setup.cfg inputs, `-e` / `--with-editable`, and `uv pip install
  --group` are named as NOT checked.
- Specifiers: name, `==`, ranges, extras, markers, and for uvx / uv tool
  `name@1.2` (read as `==1.2`) and `name@latest` (the name). `name @ url`,
  git, URL and path forms are named as NOT checked. Names are compared
  normalised (PEP 503). `uvx python` / `python@3.12` is an interpreter, not a
  package.
- Options are read per subcommand from uv's documented tables (uv 0.13; uv
  was not run). Global options before the subcommand are skipped. An option
  in no table is named as NOT checked and the next argument is checked by name
  all the same and named as uncertain (pip's rule). An unknown option before
  the subcommand: a following subcommand word is taken as the subcommand.
  `--with a,b` is split at commas, except a piece that starts with a version
  operator or sits inside `[extras]` (own reading of uv's splitting).
- Every name typed is checked for "some versions listed" here (pip leaves
  that to check-command, which uv does not go through): `uvx some-py@1.0`
  with 1.0 listed stops; `uv add some-py` says the version uv picks was NOT
  checked.
- Cost: the shell side decides with string tests only; a pass-through
  starts no process before uv (measured +0.0–0.3 ms per call in bash and
  zsh). A check runs `hiveguard list check-uv` once (about 33–56 ms).
- `hiveguard add uv …` sources the guard and runs uv: the wrappers step aside
  there as pip's do (HIVEGUARD_GUARD_CONTEXT=add under hiveguard's own
  safe-add only). `hiveguard add uv` still checks the whole tree; the guard
  checks only names.
- The pip names check's verdict is now shared (`_pn_finish`); pip's lines
  are unchanged byte for byte (guard tests unchanged).
- Not covered: `uv sync`, `uv lock`, `uv run` project sync and PEP 723
  script metadata (they name no package; checking them would mean reading
  uv.lock, see below), `uv pip sync`, pipx, a `#!/usr/bin/env -S uv run
  --script` shebang (the kernel starts uv, not the shell, so no function
  sees it), an absolute path to uv.
- Checking `uv sync` / `uv run` would need: reading `uv.lock` (bin/add-compare.sh
  already has a pure-awk reader giving name/version pairs) and running the
  list check on every pair before uv starts, on every `uv run` (which syncs
  each time). A stale lock (pyproject.toml edited since) is re-resolved by
  uv itself, so a check before uv sees the old tree; the honest version
  checks after the lock step, or says "lock older than pyproject.toml, NOT
  checked". Not built.

Review fix wave (6 Dec 2026): `--with 'good, evil'` let the listed package
through (the space after the comma glued " evil" to the piece before); pieces
are now trimmed, only a piece starting with a version operator continues the
specifier, and a piece inside an open `[extras]` bracket is also checked by
name (fail-safe: an extra check can only stop a listed name). `uv pip sync
<files>` is now checked like `-r` (pyproject.toml / pylock.toml named as NOT
checked), superseding "not covered" above. The shell gate reads `uv run`'s
`--with` only among uv's own options (up to the command word or `--`) and
the second word of `uv tool` / `uv pip` only, so `uv run ./configure
--with-ssl`, `uv run x.py --with y` and `uv tool uninstall run` start no
process (and say nothing even with the list reader missing). After an option
the check does not know, in `uv run` / `uvx`: the next word is checked by name
and named as uncertain, the word after it (if not an option) is checked too,
silently, and parsing stops there, saying what follows was not read; so
`uvx --newbool ruff check` never treats `check` as the package and `uv run
--newopt x.py --with evil` leaves the script's `--with` alone (a residual: if
the unknown option did take `x.py` as its value, that `--with` is not
checked, and the line says what follows was not read). `uv pip install` with
some versions listed now hints "pin a version that is not listed, or in a uv
project: hiveguard add uv add <name>", not `hiveguard add pip`.

Follow-up (6 Dec 2026): the residual above is closed towards a check. After
an unknown option in `uv run` / `uvx` / `uv tool run`, an uncertain word
followed by an option is taken as that option's value and uv's options are
read on, so `uv run --newopt v --with evil x.py` stops. Parsing stops only
when a second non-option word follows (`uvx --newbool ruff check`). Accepted
cost: `uv run --newopt x.py --with evil` now also stops, though that `--with`
may be the script's (only with an option unknown to the table). The shell
gate no longer treats an attached short value (`uv run -p3.12 x.py …`) as
taking the next word.

## The installer connects the shell guard itself, 2026-12-06

The fresh-install check of 5 Dec 2026 found that install.sh put every file in
place but left the shell guard unconnected: the user had to add a line to the
shell profile by hand, a clean Mac has no ~/.zshrc, and the instruction was
one line among many. The user could believe installs were checked while
nothing was.

Owner decision (6 Dec 2026): the installer asks and connects the guard
itself. It shows the exact lines and the file, asks for consent, and appends
them between markers; when the guard ends up NOT connected, it says so loudly
at the end.

Built:
- Connected means a line, not commented out, that sources
  hiveguard-guard.sh or its former name bumblebee-guard.sh, in the login
  shell's startup files (zsh: .zshenv/.zprofile/.zshrc/.zlogin in
  $ZDOTDIR or ~; bash: ~/.bash_profile, ~/.bash_login, ~/.profile,
  ~/.bashrc). A connected profile is never changed.
- The file written: zsh → $ZDOTDIR/.zshrc or ~/.zshrc; bash → the first of
  ~/.bash_profile, ~/.bash_login, ~/.profile that exists, else
  ~/.bash_profile. macOS terminals open login shells, and a login bash reads
  only that first file, not ~/.bashrc. Another shell: nothing written.
- The block: `# >>> hiveguard shell guard >>>`, the README's PATH line (only
  when ~/bin is not on PATH), `source "$HOME/bin/hiveguard-guard.sh"`,
  `# <<< hiveguard shell guard <<<`. Appended only (a final newline added
  first when missing), written through a symlinked profile, never twice (a
  file that already has the begin marker gets no second block).
- On a terminal: the file and block are shown, then `Connect the shell guard
  now? [Y/n]` (Enter = yes). Without a terminal: nothing written unless
  --wire-shell; --no-wire-shell skips the question.
- `hiveguard update` never asks (HIVEGUARD_INSTALL_FROM_UPDATE=1): it writes
  only with --wire-shell and otherwise shows the warning while the guard is
  not connected. A user who said no sees the warning on each update, which
  is the owner's "say so loudly"; there is no prompt to nag.
- Not connected for any reason (no, no terminal, flag, other shell, a file
  that cannot be written, a gutted block): a red framed block is the last
  thing the installer prints, with the reason and the lines to add.
- There is no uninstall script; the README says to delete the marked block.
  Homebrew installs do not run install.sh; the formula's caveats still give
  the line by hand.
- Tests: tests/install.test.sh section C (HIVEGUARD_INSTALL_ASSUME_TTY=1 is
  the test seam for the prompt; `hiveguard update` is run from a copy with a
  stub git).

### Fix wave after review (6 Dec 2026): "connected" means the guard really loads

The Opus review found that the first version counted a line as connected
when it merely mentioned the guard's file name, so a profile could look
connected while every new terminal loaded nothing. Fixed:
- One shared rule, bin/shell-wire.sh, sourced by install.sh, doctor and
  status --json (new additive key `shell_guard`), so all three agree.
- A line counts only when, uncommented and outside a here-document, a
  `source` or `.` (at line start or after `&&`, `||`, `;`, `then`, `do`,
  `else`, `{`) names hiveguard-guard.sh or bumblebee-guard.sh, AND that file
  exists (`~`, `$HOME`, `${HOME}` expanded; another variable counts only
  when the default guard file exists). `echo`, `export`, alias and CRLF lines
  do not count. A missing file is reported and nothing is appended.
- Former name: the installer re-creates the ~/bin/bumblebee-guard.sh link
  when a profile line needs it; a regular file there is left alone and
  reported as not connected.
- bash: on macOS ~/.bashrc counts only when the login file mentions
  `.bashrc` on an uncommented line; on Linux the target and the only file
  read is ~/.bashrc. In ~/.profile the guard line runs only under bash.
- The PATH line is decided from the profile files, not the installer's PATH.
- Answers: empty/y/yes = yes, n/no = no, anything else asked once more then
  no; end of input = no. "Output is not a terminal" is said when it applies.
- The warning is printed from an EXIT trap, so it is last on every exit
  path (a later failing step keeps its exit code), under update too. It
  lists npm, pnpm, yarn, bun, pip / pip3 / python -m pip, go, cargo.
- doctor shows ✖ "guard not connected" with the lines to add; it never
  writes the profile, --fix included (it never did).
- Tests: install.test.sh C6–C21 and D1–D7 (doctor), status.test.sh
  shell_guard; the read-only-file test is skipped when run as root.

### The installer downloads the list of compromised packages (7 Dec 2026)

Found on a clean Mac (6 Dec 2026): right after install.sh the shell guard
was connected, but the downloaded datasets (~/.hiveguard/compromised/
downloaded/) were empty, so `pip3 install <a listed package>` was not
stopped until the user ran `hiveguard list update` by hand; the installer
only printed the hint "fill it: hiveguard list update".

Owner decision (7 Dec 2026): the installer downloads the list itself at the
end of the install.
- The last step runs bin/compromised-list `update --auto`: the same code
  path as `hiveguard list update` (fixed HTTPS URLs, no redirects, size cap,
  shape check, the fewer-than-half rule), and the same freshness rule as the
  daily scan (a copy downloaded less than 6 hours ago is kept). The
  compromised_download=0 setting is respected. No question is asked, with or
  without a terminal: public data; the request carries a fixed URL, the
  User-Agent hiveguard-list-update and Accept: application/json, nothing else.
- Success is one line with the entries per ecosystem; a recent copy says
  "already up to date".
- Failure is soft and loud: the exit code is unchanged, and a red block,
  printed from the EXIT trap before the not-connected warning (which stays
  last), says the list was NOT downloaded, why, and to run
  `hiveguard list update`. A failed update that leaves an earlier copy in use
  is one warning line instead.
- Bounded: curl's own limits (15 s connect, 120 s per file), plus the whole
  call under run_bounded (300 s; HIVEGUARD_INSTALL_LIST_TIMEOUT is the test
  seam). bin/compromised-list now removes the temp files of a download in
  progress when a signal ends it, so a cut-off call leaves nothing partial.
- `--no-list-update` skips the download (the block still shows when nothing
  was ever downloaded).
- `hiveguard update` did not touch the list before; it re-runs install.sh,
  so it now downloads through the installer, once, and not again within
  6 hours. No second download was added to update itself.
- The not-connected warning now names uv / uvx among the guarded commands.
- Tests: install.test.sh E1–E7 (stub curl), compromised-list.test.sh
  "no partial download left".

#### Fix wave after the Opus review (7 Dec 2026)

- Ctrl-C during the installer's download: a child started with `&` in a
  script ignores SIGINT, so the download went on for up to 300 s. The
  installer now traps INT and TERM around the call, stops its own process
  tree (TERM, then KILL after 3 s), keeps the previous copy, prints the
  closing warnings through the EXIT trap and exits 130 (143); the previous
  traps are restored afterwards.
- A failing `mktemp -d` no longer aborts the installer: the step is skipped
  with the reason in the not-downloaded block (or the one-line outcome when
  a copy exists); the exit code is unchanged.
- Ages are per dataset, from each one's own state: a 3-day-old copy is never
  called "today". The recent-copy line says "kept … (downloaded less than 6
  hours ago)" instead of "already up to date".
- `list update --auto` treats a missing dataset file as not fresh, so a
  deleted file is fetched again at once.
- The not-downloaded block names only the missing ecosystem when one is.
- Tests: install.test.sh E3 (nothing after the block), E3c exit code, E8
  (failure and cut-off with a previous copy: bytes unchanged, per-dataset
  age), E9, E10, E11, E12 (no temp folder), E13 (SIGINT); and
  compromised-list.test.sh "--auto, fresh state, file missing".

#### Residuals from the Sonnet re-review (7 Dec 2026)

- A garbled state time (`fetched=08`: a leading zero, or more than 12
  digits) made `$(( ))` fail ("value too great for base") and aborted the
  installer. `hg_list_epoch_ok` now rejects such values everywhere a state
  time enters arithmetic or `date` (hg_list_age, `list update --auto`,
  fmt_time): the time shows as unknown, `--auto` fetches again, and the exit
  code is kept.
- The trap save/restore around the download was dropped: in bash 3.2
  `$(trap -p INT)` does not report the parent's traps, and install.sh sets no
  other INT/TERM trap, so the traps are simply reset to the default after it.
- The Ctrl-C handler takes a second process snapshot after the TERM wait and
  KILLs whatever is left of the installer's descendants, so a curl started
  after the first snapshot does not survive.

### Rules for AI coding agents (7 Dec 2026)

Owner decisions, 7 Dec 2026:
1. The installer finds the AI coding agents present (an agent counts only when
   its own folder exists) and offers, per agent, to add hiveguard's rules to
   that agent's global instructions. It mirrors the shell-guard wiring:
   prompts, answers (empty/y/yes = yes, n/no = no, other text asked once more
   then no, end of input = no), the seams HIVEGUARD_INSTALL_ASSUME_TTY=1 and
   HIVEGUARD_INSTALL_FROM_UPDATE=1, and the tone. Flags `--agent-rules` /
   `--no-agent-rules`; without a terminal it writes only with the flag.
2. A separate command, `hiveguard agents [status|add [--yes]|text|remove]`,
   because Homebrew installs never run install.sh. doctor mentions agents
   found without the rules as a note, never a warning or a failure.
3. Before each question a reassurance sentence is printed (tested): "None of
   your existing rules are deleted or changed: hiveguard's rules are added at
   the end, between two marker lines, and you can remove them by deleting that
   block (or with: hiveguard agents remove)."
4. Honesty: the text says the rules are a request to the agent, not an
   enforcement; the shell guard is the protection.

Implementation choices:
- The text is one file, share/agent-rules.md (9 lines), with the guard and
  hiveguard paths filled in at write time (Homebrew opt path, else the ~/bin
  link written as `$HOME/bin/...`, else the checkout). The Homebrew formula
  now ships `share`.
- Block markers carry a version (`<!-- >>> hiveguard agent rules v1 >>> -->`;
  `#` lines for Goose's plain-text file). An update never asks and never adds
  a block; it only refreshes an outdated block between its markers.
- Appending keeps the file byte for byte, adds a line break when the file had
  none (and says so in the marker, so remove takes it back), uses CRLF in a
  CRLF file, writes through a symlink, keeps an existing file's mode and
  creates a new one with umask 022. A half block (start line, no end line) is
  never touched. An unwritable file is reported and the run goes on; the
  installer's exit code is unchanged, the command exits 1.
- Claude Code: a block in CLAUDE.md (not a file in rules/), per "added at the
  end". OpenCode: no AGENTS.md is created, because it would switch off
  OpenCode's fallback to ~/.claude/CLAUDE.md; it is written only if it exists.
  Cursor, Windsurf, Aider, Continue: paste-only, nothing is written.
- Verified in a sandbox that `source "<guard>" && npm install <listed pkg>`
  blocks under non-interactive `bash -c` and `zsh -c` (also when sourced
  twice), lets a clean package through, and that a missing guard file stops
  the install.
- Tests: tests/agent-rules.test.sh (227 checks).

Fix wave after the Opus review (7 Dec 2026), text and markers now v2:
- Version rule: only a block with a LOWER version is refreshed (every mode).
  A newer one is never touched. Same version, different text = edited (or
  written by another install with other paths): left alone with one line;
  rewritten only by `hiveguard agents add` on a terminal after its own
  question, default no. `--yes` does not rewrite it either (a deliberate
  choice: a hand edit is only overwritten after a question that says so).
  Homebrew + clone on one machine no longer flip the block (tested).
- Markers count only at the start of a line and outside fenced code (``` or
  ~~~, indented too); the single real block is the one. Two blocks, a half
  block or a file ending in an open fence: nothing touched, said so.
- Atomic rewrites: copy in the resolved target's folder, its mode, size
  checked, `mv` over the resolved target (a link stays a link); on failure
  the file is byte-identical and the copy's path is printed. An append is one
  `cat` of a prepared copy; a short append names the exact line range.
- Targets: regular files the user owns, under $HOME; outside $HOME only after
  an explicit terminal question (default no), never with --yes or in the
  installer; a dangling link is refused; remove refuses outside $HOME.
- Paths go into the text through ENVIRON; a hiveguard folder with `"`, `$`,
  backtick, backslash or newline gives paste-only with a clear line.
- remove looks in both Codex files and both Cline folders. OpenCode without
  ~/.claude: advise creating ~/.config/opencode/AGENTS.md. Own-file agents
  get their own reassurance sentence.
- Text: last line replaced per the review; a line names what the guard does
  not see (npx, npm exec, pnpm dlx, yarn dlx, bunx / bun x, pipx, installs
  run by npm scripts or Makefiles: the guard's functions are not exported)
  and asks for `hiveguard add --check-only <manager> <package>` (the flag
  must come before the package, else it goes to the manager). Correction
  found while checking: cargo is not compared with the list, it gets
  `cargo audit` when cargo-audit is installed; the text now says so.
- Test temp folder: mktemp checked, must resolve under a temp area, trap set
  only after that (MUST-FIX 5). Tests: 319 checks.

Second fix wave after the Sonnet re-review (7 Dec 2026), text and markers v3:
- The user's bytes around the block are cut with head -n / tail -n +N /
  head -c under LC_ALL=C (awk could alter NUL bytes or invalid UTF-8); the
  expected size is the original size minus the block's bytes plus the new
  block's, worked out separately from the copy. Tested with invalid UTF-8,
  a NUL byte, CR-only line ends, with and without a final newline.
- HIVEGUARD_AGENTS_TEST_FAULT acts only when HOME resolves into a temp area.
- A start line's version is 1 to 6 digits; a longer number is user text.
- A block gone between the state check and the write: "the file changed
  meanwhile; nothing was written".
- Text line 2 says exactly what happens for cargo: `cargo audit` on the
  project's lock file after add/install/update/build, when cargo-audit is
  installed; not a check of the crate before it is installed.
- README: replacing the file keeps content, permissions and a symlink, not
  ACLs, extended attributes or hard links. Tests: 344 checks.

### Update reminder and `hiveguard update` to a release (7 Dec 2026)

Owner decisions, 7 Dec 2026:
1. No auto-update. Updating together with the daily scan was considered and
   rejected: hiveguard never changes its own code without being asked.
2. The daily scan records the latest RELEASE in a small file
   (`~/.hiveguard/latest-release`, one line `X.Y.Z <epoch>`). Each new
   interactive terminal reads only that file (no network, no process) and
   prints ONE line while the installed version is older, in every new
   terminal, until updated. A setting turns the line off
   (`update_reminder=0` in the config; `HIVEGUARD_UPDATE_REMINDER=0` for one
   shell).
3. `hiveguard status` (human line + additive `--json` key `update`) and
   `hiveguard doctor` (a `!` note with the command; exit code unchanged;
   "never checked" is fine) say the same.
4. `hiveguard update` installs the latest release; the latest main stays
   reachable through `hiveguard update --main`.

Choices made in the build:
- The lookup (bin/release-check) runs in the daily scan (not in `--probe`)
  and in `hiveguard scan` (not with `--no-refresh`), at most once per 24 h:
  one `git ls-remote --tags --refs` with a 15 s limit, no prompts, no
  credential helper, no askpass, ssh in batch mode. It asks `origin` when that
  is an https URL or a local path; otherwise (ssh origins, Homebrew) the
  public https upstream, so no key is ever offered. `compromised_download=0`
  switches it off too. A failure is silent, keeps the old record and never
  changes the scan's exit code; a record older than 30 days is removed then.
- The installed version: Homebrew's `VERSION` file; for a clone,
  `~/.hiveguard/installed-version`, written by the installer, `update` and
  each lookup (the highest `vX.Y.Z` tag merged into HEAD), so the terminal
  needs no git.
- Age limit 30 days, checked in the terminal with the shell's own clock
  (zsh, bash 4.2+). bash 3.2 has no clock without a process: there the age
  is not checked at load time, and the lookup removes a record that old.
- `update` never moves backwards: a clone ahead of the release stays and
  says so (hint `--main`). On a branch it fast-forwards to the tag; a
  detached HEAD is checked out to the tag, still detached. Local changes or
  commits the release lacks: refused with the existing "resolve it manually"
  message.
- Tests: tests/update-reminder.test.sh (guard in bash and zsh, lookup against
  a local fixture repository, status, doctor, update against a fixture
  upstream); install.test.sh C16 now runs `update --main`.

#### Fix wave after review (7 Dec 2026)

- The lookup no longer reads the current folder's repository: a hostile
  clone's `url.*.insteadOf` → `ext::<command>` ran that command under
  `hiveguard scan`. It now runs from `/` with discovery stopped, no system
  config, `GIT_ALLOW_PROTOCOL` = https (plus file only for a local-path
  URL), and upload-pack named on the command line. `~/.gitconfig` is still
  read (proxies, CA); the protocol pin refuses `ext::` from it too.
  `release-check` and `update` unset GIT_DIR and friends; `update` always
  works on hiveguard's own clone, by `refs/tags/vX.Y.Z`.
- A `.tried` time with a leading zero no longer kills the lookup; the guard
  reads `update_reminder` exactly as status/doctor do (CR, spaces, tabs).
- Tests: hostile folder, global config and GIT_DIR (L11, U12), malformed
  `.tried` (L4b), off-switch spellings (G4b), diverged clone, failing fetch,
  tag on a tree, branch named like the tag (U8–U11). The shared test
  sandbox now fails hard instead of falling back to the current folder.

### Shell guard: uv sync and uv run check the project's uv.lock, 2026-12-07

Owner decision (7 Dec 2026): before `uv sync` and before `uv run`, the guard
checks every package and version in the project's uv.lock against the list.
A listed one stops the command: exit 2, uv is not run, and the usual block
names the command and the lock file (`uv run stopped before anything was
installed: found in uv.lock:`). The case the owner cares about: cloning
someone's project and typing `uv run main.py`.

- Finding the lock (assumptions where uv's docs are silent, see below): from
  the current folder, or `--directory` (from here) and `--project` /
  `UV_PROJECT` (from there), upward to the first pyproject.toml; the project
  is the first folder from there upward whose pyproject.toml has a
  `[project]` or `[tool.uv.workspace]` table (none: silent). Its lock is its
  own uv.lock, else that of the nearest folder above declaring
  `[tool.uv.workspace]` (a member). The shell walks with `[ -f ]` only: no
  process starts outside a project, nor for `uv --version` / `--help`.
- Skipped silently, because uv installs nothing from the lock there:
  `uv run --no-sync` (implies `--frozen`, no sync), `--no-project` (alias
  `--no_workspace`), `--script` / `-s`, a script whose file holds a
  `# /// script` block (uv installs the script's own dependencies; those are
  not checked, as before), `uv sync --dry-run`, `--check`, `--script`,
  `--help`, and `UV_NO_SYNC` / `UV_NO_PROJECT` set true. Checked:
  `--isolated` (it still installs the locked packages, in a fresh
  environment), `--package`, `--extra`, `--group`, `--all-packages` (the
  whole lock is checked: an over-check, never an under-check), `uv run -`,
  a URL script, and `uv run` with no command. An option after the command
  word is the command's (`uv run x.py --no-project` is checked).
- Reading: the existing uv.lock reader of the comparison (add-compare.sh
  `hg_cmp_read`), no second parser. Registry packages are checked by PEP 503
  name and version, each plain release version also in its trailing-zero
  forms (1.0.0 = 1.0 = 1), a hit named with the version as locked. git and
  URL entries (and a registry that is not http(s)) are named as NOT checked;
  path, directory and editable entries (the project and its members) are
  not mentioned.
- Stale lock: a pyproject.toml (the project's, the workspace root's or a
  member's) newer than uv.lock: the lock is still checked, plus "partly
  checked: … uv may re-resolve the lock before it installs, and what that
  adds was NOT checked (to check it first: uv lock, then uv sync)". Not said
  with `--frozen` / `--locked` / `UV_FROZEN` / `UV_LOCKED`. No uv.lock: "not
  checked: there is no uv.lock in … yet (uv creates it, then installs what
  it resolves); to check first: uv lock, then uv sync" and uv runs.
- Output: a listed package always the block; clean `uv run` nothing; clean
  `uv sync` one green line in the full-check style; partly or not checked one
  yellow line. `uv run` shows it once per shell; a new shell on an unchanged
  project gets one dim "(as before)" line from the cache, then nothing.
- Cache: `~/.hiveguard/guard-uv-locks.tsv` (`HIVEGUARD_UV_LOCK_CACHE`), one
  line per key (the first pyproject folder, frozen or not, the list folder):
  the `stat` signature (path, inode, size, nanosecond mtime) of every
  pyproject.toml and uv.lock from the project up to /, the members'
  pyproject.toml, the list folder, downloaded/, the own files and the PyPI
  dataset, taken before the lock is read. A listed verdict and an internal
  error are never kept; `uv sync` always checks in full (and refreshes the
  line). An unreadable, unwritable or garbled cache means a full check; at
  most 200 lines; written through a temp file and `mv`. An override path is
  never created; the default folder ~/.hiveguard is.
- Kept: `--with` names are still checked first (both checks apply, one block
  if either hits); inside `hiveguard add` the guard steps aside; the reader
  or the list missing gives the usual "not checked … uv runs" line and uv
  runs. stdin is not read by the check (`< /dev/null`).
- Sources: uv 0.13's CLI and environment docs (read 5 Dec 2026, uv not run):
  sync re-locks unless `--locked` / `--frozen`; run syncs first unless
  `--no-sync` / `--frozen` / `--no-project`; `--no-sync` implies `--frozen`;
  inline-metadata scripts ignore the project; the run/sync option tables;
  UV_NO_SYNC, UV_FROZEN, UV_LOCKED. Assumptions (not in those docs):
  `--project` relative to `--directory`, discovery upward to /, the
  `[project]` / `[tool.uv.workspace]` rule, the workspace-root rule above,
  UV_NO_PROJECT and the truthy spellings (1, true, yes, y, on).
- Times (tests/guard-uv-lock.bench.sh, 10 runs each, M-series Mac, a list
  of 50,000 npm + 1,800 PyPI entries, a stub uv taking ~7 ms by itself), per
  `uv run`, bash / zsh: lock of 300 packages, first run 176 / 136 ms, cached
  15 / 12 ms; 3,000 packages, first run 239 / 236 ms, cached 15 / 12 ms;
  `uv sync` (always full) 138–246 ms; outside a project 9.6 / 7.3 ms against
  7.2 / 6.9 ms plain. The first-run figure includes one `rm` of the cache.
- Tests: tests/guard-uv-lock.test.sh (bash and zsh, stub uv on a sandboxed
  PATH, `stat` counted).

### Fix wave after review (7 Dec 2026): the uv.lock check never reads clean by mistake

- Test harness: `add_sandbox` stops when `mktemp -d` fails or gives anything
  but a physical `…/hg-add-test.XXXXXX` folder, and its cleanup removes only
  such a folder (a reviewer's run had removed a worktree through the old
  fallback to the current folder).
- Lock reader (add-compare.sh): `[[package]]` with spaces, a tab, a trailing
  comment or spaces inside the brackets; indented keys; the inline
  `package = [ … ]` form (one or more lines). Any other header or top-level
  key that mentions `package` (`[["package"]]`, `[package]`, `[[packages]]`,
  `package.name =`, a version written as a number, …) makes the lock
  unreadable: "not checked … could not be read", never a clean verdict. CRLF
  lines stay unreadable on purpose. Every entry with a name and a version is
  now checked by name, git, URL, path, directory and member entries
  included (`out.vers`); only entries without a version stay "not checkable
  by name".
- Which lock: a workspace member's own lock and the root's lock are both
  read (union); the root's `members` / `exclude` globs decide membership,
  and when they cannot be read here (`**`, braces, other TOML forms) the
  root's lock is read too and the verdict is "partly checked". An excluded
  or non-member nested project without a lock says "no uv.lock yet". A
  member folder with a pyproject.toml that the lock does not list makes the
  verdict "partly … uv may re-resolve" (not with `--frozen` / `--locked`);
  the globs' base folders are in the cache signature, so a new member
  expires a kept verdict. `[ project ]`, a `project` key and
  `[dependency-groups]` count as a project.
- Re-resolving options (`--upgrade`, `-U`, `-P`, `--upgrade-package`,
  `--resolution`, `--prerelease`, `--exclude-newer`, indexes, `-i`, `-f`,
  `--find-links`, `--no-sources`, `--no-index`, `--index-strategy`,
  `--fork-strategy`) and their UV_* variables give "partly checked: … uv may
  re-resolve", never the green line, and neither read nor write the cache;
  `--frozen` (and UV_FROZEN) turns this off. UV_UPGRADE, UV_UPGRADE_PACKAGE,
  UV_NO_SOURCES, UV_CONSTRAINT and UV_OVERRIDE are included without a check
  against uv's docs: the over-check direction.
- Physical folder: zsh `${PWD:A}`, bash a component walk that forks one
  `cd -P` only where a component is a symlink; `--directory` / `--project`
  resolved the same way (`..` after a symlink goes to the target's parent).
- Cache: the signature includes the checking code (compromised-list,
  add-compare.sh, add-catalogue.sh, hiveguard-guard.sh); the lookup is one
  `grep -F -m 1` instead of a shell loop over the file.
- Exit 10 for "listed" from check-uv-lock; the guard maps it to exit 2. Any
  other answer (a crash) is "not checked: the uv.lock check failed …;
  running unchecked", and uv runs.
- `stat`: BSD flags first on macOS / BSD, GNU flags first elsewhere, the
  other form when the first gives nothing (GNU coreutils first on a Mac).
- Global value options whose value is a subcommand word (`--python python`,
  `-p python`, `-qp python`, `--python-platform tree`) are skipped as values.
- Inline metadata: only `.py` / `.pyw`, a closing `# ///` required, at most
  64 KiB (zsh, one `sysread`) or 2000 lines (bash) read; an empty line
  inside the block ends it.
- Times after the wave (tests/guard-uv-lock.bench.sh 5, same list; projects
  8 folders deep with a real 2,000-line x.py, the repeat reading a cache of
  200 records), per `uv run`, bash / zsh: 300 packages, first run 245 /
  140 ms, cached 30 / 18 ms; 3,000 packages, first run 253 / 257 ms, cached
  30 / 17 ms; `uv sync` 147–262 / 143–250 ms; outside a project, 8 deep,
  8.4 / 7.3 ms, through a symlink 8.8 / 7.0 ms, against 6.8 / 6.9 ms plain
  (bash's `cd -P` fork where a symlink is met costs about 0.4 ms). The cached
  run went from 15 / 12 ms to 30 / 18 ms: the code files in the signature, a
  member-folder stat, and in bash one `grep` of x.py for a block opener
  (without it, bash's byte-wise `read` of the 2,000 lines took 88 ms).
- Tests: tests/guard-uv-lock.test.sh, 434 checks over bash and zsh (header
  forms, unrecognised forms, entries by name, workspaces, the re-resolving
  list, symlinks, code identity, a crash, a full cache, GNU stat on macOS,
  global value options, pyproject forms, inline metadata).

### uv.lock check, second fix wave (7 Dec 2026)

Principle from the re-review: whatever the code does not positively
recognise is "could not be read" or "partly checked", never green, never
cached; refuse more rather than parse more TOML.

- Lock reader (add-compare.sh) is an allowlist: headers `[[package]]`,
  `[package.*]`, `[[package.*]]`, `[manifest*]`, `[options*]`; top-level
  keys version, revision, requires-python, resolution-markers,
  supported-markers, required-markers, conflicts, package. Any other header
  or key, a quoted or escaped header or key, `"""` / `'''` anywhere, a key
  line in no known form: unreadable. Multi-line values are skipped by
  bracket depth. The repo fixtures and a uv 0.13-shaped lock read clean.
- Workspace: one shared normaliser for every pyproject read; any workspace
  spelling under tool.uv other than the plain table → both locks, partly.
- Out-of-date lock: file times dropped. The names the project's, the root's
  and the members' pyproject.toml declare are compared with the lock's; a
  missing name is checked by name (listed with every version: stop) and
  gives "partly". Unreadable declarations (dynamic, other forms): partly.
  Skipped with --frozen / --locked.
- Config: uv.toml up the tree, `[tool.uv]`, the user's (XDG_CONFIG_HOME)
  and system (/etc/uv, XDG_CONFIG_DIRS) uv.toml are read; a resolver key →
  partly. All of them are in the signature; the user and system folders
  are in the cache key. `--config-file` / `UV_CONFIG_FILE` → partly, never
  cached. `--no-config` is ignored (more checked).
- Signature: the code files first (a "no project" verdict also expires on
  upgrade); the folders at every level of nested member globs and the
  members' pyproject.toml.
- Versions compared in PEP 440 form on both sides for PyPI (the catalogue
  rule for pypi is now `pep503 pep440`); a lock version that cannot be put
  in that form → "versions not checkable", partly.
- `--script` / PEP 723 scripts: one dim "not checked: the script's own
  dependencies" line. Exit 129/130/143 from the check is returned; uv does
  not run. UV_WORKING_DIRECTORY read like --directory, partly. The cache key
  is TAB-separated (5 parts), cleared if a part holds a TAB or newline.
- Performance: the reader's per-line bracket count was a character loop
  (242 ms for a 3,000-package lock); a regex count for lines with no
  literal string or escape brought it to 73 ms (48 ms before the wave). The
  guard's split of the cached record was a quadratic `${rest#…}` loop in
  bash (43 ms cached); one IFS split brought it to 20 ms.
- Times after the wave (bench 5, same setup), bash / zsh: 300 packages,
  first run 311 / 162 ms (bash noisy: 266 in an earlier run), cached 19 /
  15 ms; 3,000 packages, first run 335 / 355 ms, cached 21 / 19 ms; `uv
  sync` 172–349 / 167–346 ms; outside a project 8.6 / 7.1 ms against 6.6 /
  7.7 ms plain. The full check costs more than after wave 1 (PEP 440 form
  of every version on both sides, the declared-names pass, the config walk).
- Known gap: a changed constraint for a name the lock already holds is not
  detected (names only).
- Tests: tests/guard-uv-lock.test.sh, 311 checks per shell (622 over bash
  and zsh).

## Shell guard uv.lock check, wave 3 (third review; owner decision 7 Dec 2026 19:10)

Owner decision: narrow the promise. The guard no longer predicts whether uv
will update the lock before it installs. It checks the lock as it is on disk.
- A listed entry (name + version) stops the command (exit 2) in every mode.
- Green only in strict mode: `--frozen` / `--locked` (or `UV_FROZEN` /
  `UV_LOCKED`), the lock read completely and the workspace settled. A clean
  strict `uv run` stays silent.
- Ordinary mode, clean lock: one dim line, cached like the green verdict
  (`uv run`: once per shell): `hiveguard: uv.lock checked, none of N
  packages listed; uv may update the lock before installing, and what it
  adds is not checked (exactly this lock: uv sync --locked)`.
- What uv adds by re-locking is not checked; `--frozen` / `--locked` and
  `hiveguard add uv` are the complete ways (README, "Not covered").

Removed (deleted, not disabled), with their signature inputs and tests:
- the declared-names-vs-lock comparison (project, root, members) and the
  "member the lock does not list yet" line;
- the config scan: uv.toml up the tree, `[tool.uv]` resolver keys, the
  user's and system uv.toml, XDG folders in the cache key;
- the re-resolving options and settings (`--upgrade`, `-P`, indexes,
  `--config-file`, `UV_CONFIG_FILE`, `UV_*` resolver variables) and the
  never-cached rule for them; `UV_WORKING_DIRECTORY` still picks the
  project, nothing more;
- sources / index handling (third review SHOULD 1);
- the refusal of any `"""` in a pyproject.toml (SHOULD 3): multi-line
  strings are now skipped by the reader, their text never read as keys;
- the "without a version" note for local projects: an editable, virtual or
  directory entry with no version (a dynamic one) is fine (SHOULD 2);
- the trailing-zero forms built in the uv.lock check and in the pip names
  check: PEP 440 folding now drops trailing release zeros on both sides
  (`1` = `1.0` = `1.0.0`, `1.0rc1` = `1rc1`, `2.0.post1` = `2.post1`,
  epochs too), so one rule covers every form (old SHOULD 2). A pip
  `==1.0.0` against a listed `1.0` is now stopped by the guard's first
  check, before pip computes a plan.

Fixed:
- MUST 1: an unreadable pyproject.toml no longer ends the search for the
  workspace root. The walk goes on up; when membership cannot be settled,
  every uv.lock from the project up to the root is checked and the line is
  never green (strict: "partly checked: … the workspace could not be
  determined"; ordinary: the dim line).
- SHOULD 4: the cache record is the line that starts with the whole key,
  not the first line that holds it (`/a`'s key inside `/x/a`'s).
- SHOULD 5: the `run:--no_workspace` typo removed (also from the names
  check's no-value option list, which already had `--no-workspace`).
- The cache key is now three TAB-separated parts: folder, strict, list.

Times after the wave (bench 5), bash / zsh: 300 packages, first run 252 /
160 ms, cached 22 / 17 ms, `uv sync` 159 / 169 ms; 3,000 packages, first
run 260 / 272 ms, cached 23 / 19 ms, `uv sync` 274 / 268 ms; outside a
project 9.0 / 7.6 ms against 7.2 / 7.1 ms plain.

Lines: bin/ +233 / -398; tests/guard-uv-lock.test.sh 295 checks per shell
(590 over bash and zsh).

## Shell guard uv.lock check, wave 4 (fourth review; uv 0.13.13 in a VM, 7 Dec 2026)

What real uv 0.13.13 does (a VM run, Homebrew build, 7 Dec 2026):
- `UV_NO_PROJECT` exists and works, so the guard's skip stays: confirmed,
  and review MUST 2 is closed. `UV_PROJECT` exists. `UV_WORKING_DIRECTORY`
  is not in the help, but it works.
- `UV_LOCKED` / `UV_FROZEN`: `1`, `true`, `yes`, `on` mean on; `0`,
  `false`, `no`, `off` mean off. An empty value or `2` makes uv stop with
  an error and do nothing. The guard treats those as not strict, which is
  harmless. There is no `--no-frozen` and no `--no-locked`.
- Workspace discovery stops at the first pyproject.toml above the project.
  Example: W is a workspace with `members = ["a/b"]`, a is a plain project
  that is not a member, b is below a. `uv lock` in b wrote b/uv.lock.
- A nearest pyproject.toml with no `[project]` (tool settings only) is
  still the project root; uv does not walk past it.
- Member globs are case-sensitive: `Packages/*` does not match
  `packages/m`, even on a disk that ignores case.
- A member with a stray uv.lock, under `--frozen`, uses the ROOT lock.
- A `'''` inside a comment hides nothing for uv: the sub-folder was its own
  project.
- A real lock holds only `[[package]]` and `[package.metadata]` tables, and
  the top-level keys `version`, `revision`, `requires-python` and
  `resolution-markers`.

Fixed:
- MUST 1: the pyproject.toml reader finds triple quotes inside its
  string-aware scan, and only where a value's string starts. It never finds
  one after an unquoted `#` or inside a one-line string. A triple quote in a
  key or a header, or a header line with anything but a comment after it,
  makes the file unreadable: membership is unsettled, never "no project
  here". Tests cover the review's input (`# '''` around `[project]` in a
  sub-project whose own lock is listed: stopped with `--frozen` and in
  ordinary mode), the `"""` form, a one-line string holding `'''`, and the
  workspace-root form (a commented `'''` around `[tool.uv.workspace]`).
- SHOULD 1: the walk works the way uv's does.
  - The project is the nearest pyproject.toml, with or without `[project]`.
    A file that declares nothing uv installs and has no uv.lock beside it is
    still "no project" (4, silent).
  - Only a `[project]`, or a file that cannot be read, sends the search
    upward. The first pyproject.toml above that declares a `[project]` or a
    workspace decides: a workspace that takes the project in is the root;
    otherwise the project stands alone. Nothing above that file is read.
  - If the deciding file cannot be read, the workspace is unsettled: its
    folder's lock is checked too, and the line is never green.
  - A pyproject.toml with neither a `[project]` nor a workspace on the way
    up is passed by. That follows uv's `find_workspace` source; the VM run
    did not test it. Passing it by can only check more, never less.
  - Tests: a plain project between a member and a higher workspace (the
    higher, listed lock is not read; green on the member's own lock); an
    unreadable file in between; a tool-settings file in between; an
    unreadable file above the deciding one (not read); a tool-settings
    pyproject.toml as the project.
- SHOULD 2: a member's own lock with no root lock, in ordinary mode, gives
  "not checked: there is no uv.lock in <root> yet".
- SHOULD 3: `--python-preference` is read as taking a value, in uv's
  global options and in `uv run` / `uv sync`. Checked against the CLI facts
  file: no other value option in `uv --help`, `uv run` or `uv sync` was
  missing. Options that are not in it (for example `--max-recursion-depth`)
  were not added.
- SHOULD 5: the cache key now has four parts: folder, sub-command, strict,
  list. A `uv sync` dim line is never replayed for `uv run`.
- Member globs and letter case: on a disk that ignores case, the shell's
  glob matches regardless of case. A member match that differs from the
  project path only in letter case is therefore treated as unsettled: both
  locks are checked and the line is never green. uv itself would treat
  such a folder as not a member, so this only over-checks.
- Tests added for:
  - PEP 440 pairs that must stay different: `1.10` / `1.1`,
    `1.0.post0` / `1.0`, `1.0+local` / `1.0`;
  - pairs that must match: `0` / `0.0`, `1.0a` / `1a0`, `1.dev` / `1.0.dev0`;
  - `UV_NO_PROJECT=1 uv run`: no line, and uv runs.

Times after the wave (bench 5), bash / zsh: 300 packages, first run 218 /
148 ms, cached 21 / 15 ms, `uv sync` 153 / 151 ms; 3,000 packages, first
run 258 / 257 ms, cached 21 / 15 ms, `uv sync` 261 / 257 ms; outside a
project 8.6 / 7.0 ms against 6.5 / 6.9 ms plain.

Tests: tests/guard-uv-lock.test.sh 343 checks per shell (686 over bash and
zsh).

## Shell guard uv.lock check, wave 5 (fifth review; uv 0.13.13 in a VM, 7 Dec 2026)

VM fact: in the layout W (a workspace, `members = ["a/b"]`) / a (its
pyproject.toml holds only `[tool.black]`) / a/b (a project), `uv lock` in b
wrote a/b/uv.lock, and W got no lock. So uv does NOT pass a settings-only
pyproject.toml by: its workspace search stops at the first pyproject.toml
above the project, whatever that file holds. Wave 4's pass-by, which
followed uv's source as remembered, was wrong.

Fixed:
- MUST: the walk now stops at the first pyproject.toml above the project,
  whatever it holds (settings only, or only `[dependency-groups]`).
  - A workspace there that takes the project in is the root.
  - Otherwise the project stands alone.
  - If that file cannot be read, the workspace is unsettled, as before.
  - Tests, for a settings-only and for a `[dependency-groups]`-only file in
    the middle:
    - b's lock clean, W's lock listed: not stopped; green in strict mode,
      the dim line otherwise;
    - no lock in b, W's lock clean: ordinary mode gives "no uv.lock in
      W/a/b yet"; strict mode is never green.
- Review item 2, the owner's decision: a member's own leftover uv.lock is
  still checked, and a listed entry in it stops the command, although uv
  installs from the root's lock. When more than one lock was read, the
  block names the lock that holds the entry by its full path. README and
  the code comment say so.
- Review note: when the workspace is unsettled and the project has no lock,
  the yellow line says so plainly: "there is no uv.lock in <proj> yet (uv
  may create one and install what it resolves, NOT checked); only <locks>
  was checked".

Tests: tests/guard-uv-lock.test.sh 352 checks per shell (704 over bash and
zsh).
