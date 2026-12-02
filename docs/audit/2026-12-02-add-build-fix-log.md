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

1. **The guard note is not printed on two paths.** safe-add prints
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

5. **A plan-phase refusal under `--allow-unchecked` installs without `-P` /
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

1. **`registry.default` in a cargo config file is not read** (only the
   environment variable). Live wave.
2. **A `sparse+` source in a lock is refused**, taken from memory of cargo's
   behaviour. Confirm with real cargo in the live wave.

## T13 — uv (`bin/add-resolve-uv.sh`)

1. **The tool form stops whenever it runs inside a uv project** (settings
   walk). Lift if the live wave shows `uv tool install` does not read them.
2. **No version pin** (it would be written into the tool receipt or the
   manifest). Owner decision.

## Found while folding the amendments into the design (Fable, 2026-12-02)

1. **go, mode C under `--allow-unchecked`** installs the typed word without a
   version, which Go refuses (`bin/add-resolve-go.sh:702`).
2. **gem and Composer installs resolve again in full and print nothing about
   it**; only uv says so. Add the same one-line note.
3. **Composer's where line does not say** that the install runs the project's
   scripts and allowed plugins, which the check ran without.
4. **cargo with `--locked`: a finding in the fresh tree still stops the add**
   although that tree is not installed. Over-stop; design 16.5 option c.
5. **npm/pnpm: a typed range is installed as typed** and resolves again, with
   no note line (`bin/add-resolve-node.sh:538`). Design 16.8.
6. **The tamper test matches error text** (`bin/safe-add:342`): a manager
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
6. **cargo's where line still says "cargo may use either"** after `--locked`.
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
