# `hiveguard add` full-tree probes, part P2 (Docker) — 2026-12-01

Probes V7b, V8, V9, V11, N3 of `docs/superpowers/plans/2026-11-29-add-full-tree-plan.md` (Wave 0, P2).
Claims under test: `docs/superpowers/specs/2026-11-29-add-full-tree-design.md` §9 (and §4.1, §5.1, §5.4, §5.7).
Facts observed only; the verdict line of each probe compares the observation with the design's claim.

## Answer first

Two probes are **contradicted** and three are **different in detail**; none is "not established".

- **N3, newer Yarn (2+)**: the four environment variables of §5.1 are not enough. Yarn 4.19.0 with exactly
  those four variables wrote 56 package archives into its global folder (`$HOME/.yarn/berry/cache`, the
  "mirror") and package metadata into `$HOME/.yarn/berry/metadata`, outside the temp folders. Adding
  `YARN_ENABLE_MIRROR=false` and `YARN_GLOBAL_FOLDER=$TMP/yarn/global` closes both (nothing outside `$TMP`
  and the copy; same `yarn.lock` byte for byte). Also: `-W` does not exist in Yarn 4 (usage error, exit 1),
  and a root `add` in a workspace is not refused there.
- **V7b, gem**: on RubyGems 3.5.22 `gem install --explain` prints one `Gems to install:` header **per named
  gem** (not one), repeats shared dependencies, and **always lists the named gem even when that exact version
  is installed**. The "empty list" path of §5.4 cannot occur for a named gem, and "already installed gems are
  not on the list" is false. Readings rule still holds on every line seen.
- **V9, Composer ≥ 2.9**: it **refuses** a vulnerable pin by default (exit 2, "affected by security
  advisories"). A switch exists: `--no-security-blocking` (2.9–2.11, deprecated in 2.11) / `--no-blocking`
  (2.11 only); the environment variable `COMPOSER_NO_SECURITY_BLOCKING=1` works on 2.11.3 and is ignored
  silently by 2.8.12, so one setting covers all versions.
- **V8**: the exact command leaves no marker and a copy without `vendor/` gives a byte-identical lock. Two
  details differ from §5.7: a project whose `composer.json` has a relative `path` repository fails in a copy
  that holds only `composer.json` + `composer.lock` (exit 1), and Composer writes `$HOME/.subversion/` during
  `require` (outside the temp folder) when `svn` is installed.
- **V11**: the home rule on macOS is observed and is not just `~/.composer`; see the folder list below.

| Probe | Verdict | The fact that matters for the design |
|---|---|---|
| V7b | different in detail | repeated headers, named gem always listed, no empty list |
| V8 | different in detail | no marker, locks identical; path repositories fail in a 2-file copy; `$HOME/.subversion` written |
| V9 | confirmed (refuses; switch exists) | default refusal, exit 2; use `COMPOSER_NO_SECURITY_BLOCKING=1` |
| V11 | confirmed (rule observed) | home = `$COMPOSER_HOME`, else `~/.config/composer` only if an `XDG_*` variable is set and the folder exists, else `~/.composer` |
| N3 Yarn 1 | confirmed | no script, nothing outside temp folders except node's own compile cache |
| N3 Yarn 2+ | **contradicted** (four variables) | needs two more variables; `-W` invalid; workspace root not refused |

## Environment

- Docker Desktop was not running at the start; it was started (`open -a Docker`). Images: `node:22`
  (node v22.23.5, Yarn 1.22.22, corepack 0.36.0), `ruby:3.3` (ruby 3.3.14, RubyGems 3.5.22, linux/arm64),
  `composer:2.8.12` (PHP 8.4.14), `composer:latest` (**Composer 2.11.3**, PHP 8.5.13).
- `$SCRATCH` = the job's scratch folder `.../probe-P2/`; it is the only thing mounted (`work/` at `/w` or
  `/app`, `scripts/` read-only at `/s`; for Composer also a copy of the earlier probe-3 plugin sources at
  `/pkgs` read-only). Every container ran with `--rm`. Nothing was installed on the host.
- Container paths are written as `/w/...` (= `$SCRATCH/work/...`); inside the container `$HOME` is `/root`.
- "Outside" below means: `find / -xdev -newer <ref>` inside the container after a reference timestamp, i.e. a
  file written on the container's own file system rather than under the mounted scratch folder.
- Fixture project (every manager): `package.json` with `left-pad` pinned at `1.1.0`, root scripts
  `preinstall`/`install`/`postinstall`/`prepare` each running `touch MARK-<name>`, a registry file with a scoped
  registry (`.yarnrc` / `.yarnrc.yml` / `.npmrc`, scope `@fxscope`), its lockfile made by a real
  `yarn install --ignore-scripts` (resp. `--mode=skip-build`) in a scratch folder, then `node_modules` etc.
  removed. Workspace variant: root plus `packages/a` and `packages/b`. The copy is made by hand per §4.1:
  every `package.json` outside `node_modules`, the lockfile, `.npmrc`, `.yarnrc`, `.yarnrc.yml`,
  `.yarn/releases/*`; nothing else.

## V7b — gem on a current RubyGems (image `ruby:3.3`)

Commands (all in one container; log in `$SCRATCH/out/gem.txt`, fixtures below):

    gem --version                                  -> 3.5.22, exit 0
    gem install --explain sinatra                  -> exit 0
    gem install --explain rack sinatra             -> exit 0
    gem install --explain nokogiri                 -> exit 0   (platform gem)
    gem install --explain --platform ruby nokogiri -> exit 0
    gem install --explain nonexistent-gem-zzz-1    -> exit 2
    gem install --explain sinatra:2.0.0            -> exit 0   (also `sinatra -v 2.0.0`)
    gem install --explain rack-protection mustermann -> exit 0

Output of `gem install --explain sinatra` (stdout; stderr empty):

    Gems to install:
      tilt-2.10.0
      rack-3.2.9
      base64-0.2.0
      rack-session-2.1.2
      logger-1.6.0
      rack-protection-4.2.2
      mustermann-3.1.1
      sinatra-4.2.2

`gem install --explain rack sinatra` prints **two** blocks, each with its own `Gems to install:` header:
first `rack-3.2.9`, then the full sinatra list above, which contains `rack-3.2.9` again. Same shape for
`rack-protection mustermann`. Platform gem (arm64 Linux): `racc-1.7.3` and
`nokogiri-1.19.7-aarch64-linux-gnu`; with `--platform ruby`: `racc-1.7.3`, `mini_portile2-2.8.9`,
`nokogiri-1.19.7`. Unknown gem: stderr `ERROR:  Could not find a valid gem 'nonexistent-gem-zzz-1' (>= 0) in
any repository` / `ERROR:  Possible alternatives: nonexistent`, exit 2, stdout empty. `--local`: exit 2, same
error (so `--local` cannot be added to avoid the network).

Installed gem (a real `gem install rack -v 2.2.26`, later `-v 3.2.9`, in the throwaway container):

    gem install --explain rack        -> exit 0, "Gems to install:\n  rack-3.2.9"   (2.2.26 installed)
    gem install --explain rack        -> exit 0, "Gems to install:\n  rack-3.2.9"   (3.2.9 installed: the same version)
    gem install --explain rack -v 3.2.9 -> exit 0, same line
    gem install --explain rack sinatra (rack 3.2.9 installed) -> rack-3.2.9 still listed, twice
    gem install --explain rack:2.2.26 sinatra -> "rack-2.2.26" block, then the sinatra block

Empty `GEM_HOME`/`GEM_PATH` (a scratch folder): same output, exit 0, the folder stays empty.
A local file argument (`./x.gem`) is not handled by `--explain`: it tried the network and failed with a Ruby
stack trace (`FetchError ... 403`), exit 1 — the design already stops local `.gem` arguments earlier (§5.4).

Fixtures: `tests/fixtures/add-tree/gem-explain-current.txt` (sinatra; `rack sinatra`),
`gem-explain-platform.txt` (`nokogiri` and `--platform ruby nokogiri`, with `gem --version`).

**Verdict: different in detail.** `--explain` works with several gems (confirmed) and the readings rule parses
every line seen (`name-version`, `name-version-cpu-os-libc`). Different: (1) one header per gem, so the
parser must accept repeated headers (a single-header check would pass the first block and misread the rest, or
reject valid output); lines repeat across blocks, so "minimum = number of explain lines" counts duplicates;
(2) already-installed gems are **not** omitted, so the output is the full tree, "empty list" (§5.4, §2.6) never
occurs for a named gem, and the where line "already installed packages were not checked" misdescribes it.

## V8 — Composer: the exact §5.7 command (image `composer:2.8.12`)

Command, `$TMP` = `/tmp/hg` in the container (cwd = the project copy):

    env -u COMPOSER COMPOSER_HOME=$TMP/composer/home COMPOSER_CACHE_DIR=$TMP/composer/cache \
      composer require --no-install --no-scripts --no-plugins --no-interaction <specs> <flags>

**A. Probe-3 fixture** (root scripts that write markers under `/app/markers`, path repositories
`pkgs/*` with a plugin and a scripted package). The user's global home `/ch` has the plugin installed
(`COMPOSER_HOME=/ch` exported for the run, overridden by the command).

- Baseline without safety flags and with the plugin's home (`COMPOSER_HOME=/ch composer require
  --no-install --no-interaction monolog/monolog`): exit 0; markers `plugin-activate`, `root-pre-command-run`,
  `root-pre-update-cmd`, `root-post-update-cmd` — the fixture fires.
- The exact command above on the same fixture (full folder): **exit 0, `/app/markers` does not exist** (no
  marker). Lock holds `monolog/monolog 3.13.0`, `probe/plug 1.0.0`, `probe/scripted 1.0.0`, `psr/log 3.0.2`;
  folder afterwards: `composer.json`, `composer.lock`, `pkgs/` (no `vendor/`). The global home `/ch` is
  untouched.

**B. A copy of the fixture with only `composer.json` and `composer.lock`** (the lock made first with
`composer update --no-install --no-scripts --no-plugins`): **exit 1**:

    In PathRepository.php line 163:
      The `url` supplied for the path (pkgs/*) repository does not exist

followed by the whole `require [--dev] [--dry-run] ...` usage line as the last non-empty output. Also printed:
"Plugins have been disabled automatically as you are running as root" (container user). Folder afterwards:
`composer.json`, `composer.lock` only, unchanged. So a project with a relative path repository cannot be
resolved from the two-file copy; with §5.7's failure rule ("else the last non-empty line") the reported message
would be the usage line, not the `PathRepository` line.

**C. Probe-4 project** (`{"require":{"psr/log":"^1.1"}}`, fully installed, with `vendor/`): copy 1 with
`vendor/`, copy 2 with only `composer.json` + `composer.lock`; `... composer require ... monolog/monolog` in
each: both exit 0, `Locking monolog/monolog (2.11.1)`, nothing else locked (psr/log stays 1.1.4).

    sha256 composer.lock   3c2c20e1cd0e04c969d0736f8c3d8c1878988a444fee11c80945d4f46106a810   (both; cmp: identical)
    sha256 composer.json   52b8a3f2e49b732b2b41c41003ebfdd31909ed1e1bc81548422fc788bacb7549   (both)

The original project folder: tree checksum identical before and after (`9fa9d05c...8272`).

**D. Two specs with `--dev` in one call** (copy of the probe-4 project, no `vendor/`): `... --dev
monolog/monolog psr/simple-cache`: exit 0, `Running composer update monolog/monolog psr/simple-cache`,
`Locking monolog/monolog (2.11.1)`, `Locking psr/simple-cache (3.0.0)`. `composer.json` gets
`"require-dev": {"monolog/monolog": "^2.11", "psr/simple-cache": "^3.0"}`; lock: `packages` = `psr/log 1.1.4`,
`packages-dev` = `monolog/monolog 2.11.1`, `psr/simple-cache 3.0.0`. In an empty folder the same call: `packages`
empty, `packages-dev` = `monolog/monolog 3.13.0`, `psr/log 3.0.2`, `psr/simple-cache 3.0.0` (3 entries; the
count must be `packages` + `packages-dev`).

**E. The temp cache folder** after a run: `$TMP/composer/cache/` = `.htaccess` + `repo/https---repo.packagist.org`
(120 KB, no `files/` directory, i.e. no archives); `$TMP/composer/home/` = `.htaccess` only. The image's default
cache (`/tmp/cache`, `/root/.composer`, `/root/.cache/composer`) does not exist. **One stray write outside
`$TMP`**: `/root/.subversion/{config,servers,README.txt,auth/...}` (9 entries) is created by `composer require`
(not by `composer --version`; recreated after deletion; checked on 2.8.12 and 2.11.3); the image has `svn`,
`git` and `hg` installed, which Composer's VCS-driver probing runs. On a host without `svn` this was not
observed (no host run, by rule).

**Verdict: different in detail.** Confirmed: no marker with the exact command, even with a global plugin
installed in the user's home; copy without `vendor/` = identical lock; several specs with `--dev` work;
`COMPOSER_CACHE_DIR` keeps the cache in the temp folder. Different: path repositories in the project fail the
2-file copy (exit 1, message is not what the failure rule would extract); `$HOME/.subversion` is written
outside the temp folder when `svn` exists.

## V9 — Composer ≥ 2.9 on a version with advisories (image `composer:latest` = 2.11.3)

Command: the §5.7 command with spec `guzzlehttp/guzzle:6.5.0` in an empty folder.

    composer require --no-install --no-scripts --no-plugins --no-interaction guzzlehttp/guzzle:6.5.0
    -> exit 2
       Your requirements could not be resolved to an installable set of packages.
       Problem 1
         - Root composer.json requires guzzlehttp/guzzle 6.5.0 (exact version match: 6.5.0 or 6.5.0.0), found
           guzzlehttp/guzzle[6.5.0] but these were not loaded, because they are affected by security advisories
           ("PKSA-cnw1-2ytm-cgr8", "PKSA-gcrk-3vtt-1r14", ...
       Installation failed, deleting ./composer.json.

Folder afterwards: empty. A range where every version is affected (`guzzlehttp/guzzle:^6.0`): exit 2, the same
text ("6.0.0, ..., 6.5.8 ... affected by security advisories"). Control `monolog/monolog`: exit 0.

Switches found in `composer require --help` (2.11.3): `--no-security-blocking` ("DEPRECATED: use --no-blocking
instead. Allows installing packages with security advisories, that are abandoned or that are still in the
cooldown period", env `COMPOSER_NO_SECURITY_BLOCKING`), `--no-blocking` ("Disables all policy blocking ...
including the cooldown period", env `COMPOSER_NO_BLOCKING`), `--no-cooldown`. Results on the same command:

| Setting | 2.11.3 | 2.8.12 |
|---|---|---|
| none | exit 2 (above) | exit 0 (resolves; Composer prints "Found 18 security vulnerability advisories affecting 2 packages") |
| `--no-security-blocking` | exit 0, locks guzzle 6.5.0 + 4 packages | exit 1, `The "--no-security-blocking" option does not exist.` |
| `--no-blocking` | exit 0 | exit 1, option does not exist |
| env `COMPOSER_NO_SECURITY_BLOCKING=1` | exit 0 | exit 0 (ignored) |
| env `COMPOSER_NO_BLOCKING=1` | exit 0 | exit 0 (ignored) |
| `{"config":{"audit":{"block-insecure":false}}}` in the empty home's `config.json` | exit 0 | not run |

A project that already locks the vulnerable guzzle 6.5.0 and adds an unrelated package (`psr/log`): exit 0 (the
existing lock is not re-blocked); output `Found 18 security vulnerability advisories`.

**Verdict: confirmed** (Composer ≥ 2.9 refuses; a switch exists). Detail for the design: without a switch the
run is NOT CHECKED with Composer's message (exit 2); with `COMPOSER_NO_SECURITY_BLOCKING=1` set in the
command's environment the tree resolves on every version seen (2.8.12 ignores it, 2.11.3 honours it) and the
scanner can report the findings. A command-line flag would break old Composers (exit 1, unknown option).

## V11 — Composer's global configuration folders (image `composer:2.8.12`)

    composer config --global home                 -> /tmp   (the image sets COMPOSER_HOME=/tmp), exit 0
    composer config --global --list --source      -> exit 0; every key "(default)"; [home] /tmp (default);
                                                     packagist.org as the only repository
    COMPOSER_HOME=<folder with config.json holding "repositories"> composer config --global --list --source
                                                  -> [repositories.0.url] ... (<folder>/config.json)

The rule from `Composer\Factory::getHomeDir()` (read from the phar in the image) and `composer config --global
home` under `HOME=/Users/probe`, `COMPOSER_HOME` unset:

| State | Result |
|---|---|
| `COMPOSER_HOME` set | that folder, always |
| no `XDG_*` variable, nothing exists | `~/.composer` |
| no `XDG_*` variable, only `~/.config/composer` exists | `~/.composer` (the XDG folder is ignored) |
| any `XDG_*` variable set (even `XDG_RUNTIME_DIR`), `~/.config/composer` exists | `$XDG_CONFIG_HOME/composer` (default `~/.config/composer`) |
| any `XDG_*` variable set, neither exists | `~/.composer` |
| `XDG_*` set, both exist | the XDG one |

(`/etc/xdg` does not exist in the image; whether its presence also switches XDG on was not observed.) On macOS Composer also moves `$home/cache` to `~/Library/Caches/composer` when run with the
real home — the command's `COMPOSER_CACHE_DIR` avoids this.

Which file defines repositories: `config.json` in the home. With the same path repository in the home's
`composer.json` instead, a project `require` of that package fails (exit 1, "Could not find a matching
version") — the home's `composer.json` repositories do not take part in a normal `require`; with it in
`config.json` the require resolves (`Locking probe/plug (1.0.0)`, exit 0). With an empty home: exit 1.

**Folders to check on macOS (V11 result):** (1) `$COMPOSER_HOME/config.json` when the variable is set (and no
other); otherwise (2) `$XDG_CONFIG_HOME/composer/config.json` when any `XDG_*` variable is set and that folder
(`$XDG_CONFIG_HOME` or `~/.config`, plus `/composer`) exists; (3) `~/.composer/config.json` otherwise. Checking
both (2) and (3) always is a safe superset. `auth.json` lives in the same folder (not probed further).

**Verdict: confirmed** (the claim was only "the folders where Composer keeps its global config.json"; they are
the three above, not only `~/.composer`).

## N3 — Yarn (image `node:22`)

Versions: Yarn 1.22.22 (the image's own); newer line: a project with `"packageManager": "yarn@4.19.0"` and
`corepack enable` (corepack 0.36.0; `COREPACK_ENABLE_DOWNLOAD_PROMPT=0`). Logs: `$SCRATCH/out/y1.txt`,
`y4.txt`, `y4b.txt`. Fixtures: `tests/fixtures/add-tree/yarn1-leftpad.yarn.lock`, `yarn1-express.yarn.lock`
(fixture copy + `express`, `left-pad` kept at 1.1.0), `yarn1-ws-express.yarn.lock`, `yarn4-leftpad.yarn.lock`,
`yarn4-express.yarn.lock`, `yarn4-ws-isodd.yarn.lock`.

### Yarn 1 (1.22.22)

Is there a mode that resolves without unpacking? `yarn add --help` / `yarn install --help` list `--offline`,
`--prefer-offline`, `--ignore-scripts`, `--force`, `--no-lockfile`, `--pure-lockfile` ("don't generate a
lockfile"), `--frozen-lockfile`, `--modules-folder`, `--cache-folder`. **No lockfile-only / resolve-only mode.**

The §5.1 line, in the fixture copy (`package.json`, `yarn.lock`, `.yarnrc`, `.npmrc`; `$TMP` = `/w/y1/tmp`):

    yarn add express --ignore-scripts --non-interactive --modules-folder $TMP/yarn/modules --cache-folder $TMP/yarn/cache

1. **Command**: as above. 2. **Markers**: none, in the copy or under `$TMP` (also for a dependency with an
install script, `core-js@2.6.12`: banner not printed, `warning Ignored scripts due to flag.`). 3. **Files
written**: in the copy `package.json` (`"express": "^5.3.0"` added, `left-pad` still `1.1.0`) and `yarn.lock`
(left-pad block unchanged; `Saved 46 new dependencies`); in `$TMP`: `yarn/cache` (5.3 MB) and `yarn/modules`
(3.9 MB, 66 unpacked packages, no scripts run). No `node_modules` in the copy. Outside: only node's own
compile cache `/tmp/v8-compile-cache-0/...yarn.js.{BLOB,MAP}` — nothing else (no `~/.yarnrc`, no `~/.cache/yarn`).
4. **Workspace variant** (root + `packages/a`, `packages/b`): from the root without `-W`: **exit 1**, `error
Running this command will add the dependency to the workspace root rather than the workspace itself ... use
the -W flag`, nothing written; with `-W`: exit 0, root `package.json` gets `express`, one root `yarn.lock`
(`Saved 45 new dependencies`); from `packages/a`: exit 0, `is-odd` added to `packages/a/package.json`, root
`yarn.lock` updated, no lockfile in the member. 5. **Exit codes/messages**: 0 normally; 1 for the `-W` refusal.

Other points: empty throwaway project (`{"name":"hiveguard-resolve","private":true}`): `left-pad@1.3.0`, exit 0.
`packageManager: yarn@1.22.19` in `package.json` is ignored by Yarn 1.22.22 (`yarn --version` prints 1.22.22, no
download). `.yarnrc` `"yarn-path" ".yarn/releases/yarn-missing.cjs"` with the file **not** copied:
`Error: Cannot find module '.../yarn-missing.cjs'` (node stack trace); with the file copied, that file is the one
loaded. Install started in `sub/deeper/` of a project (no `package.json` there): the dependency lands in the
nearest `package.json` above (the copy root); no manifest created in the sub-folder. In a folder with **no**
manifest anywhere above, Yarn 1 creates `package.json` and `yarn.lock` in the current folder.

**Verdict (Yarn 1): confirmed.** The line runs no script, writes only the manifest, `yarn.lock` and the two temp
folders; the packages are unpacked in `$TMP/yarn/modules` as designed.

### Newer Yarn (4.19.0)

`yarn add --help` documents `--mode=update-lockfile` ("skip the link step altogether, and only fetch packages
that are missing from the lockfile"). The §5.1 line with its four variables, fixture copy (`package.json`,
`yarn.lock`, `.yarnrc.yml` with `npmScopes`):

    YARN_ENABLE_SCRIPTS=false YARN_ENABLE_IMMUTABLE_INSTALLS=false YARN_ENABLE_GLOBAL_CACHE=false \
      YARN_CACHE_FOLDER=$TMP/yarn/cache yarn add express --mode=update-lockfile

1. **Command**: as above. 2. **Markers**: none (also with `core-js@2.6.12`). 3. **Files written**: copy:
`package.json` (`express ^5.3.0` added, `left-pad` `1.1.0` unchanged in the lock), `yarn.lock`,
`.yarn/install-state.gz` (a new file in the copy); `$TMP/yarn/cache` 68 archives (2.5 MB); output
`Link step: Skipped due to mode=update-lockfile`. **Outside `$TMP` and the copy, with exactly those four
variables: 56 archives in `$HOME/.yarn/berry/cache` (Yarn's "mirror") and package metadata in
`$HOME/.yarn/berry/metadata/npm/...`.** Re-run in a clean container:

| Variables | Written outside `$TMP` and the copy | `yarn.lock` |
|---|---|---|
| the four of §5.1 | 56 zips in `~/.yarn/berry/cache`, metadata in `~/.yarn/berry/metadata` | reference |
| + `YARN_ENABLE_MIRROR=false` | metadata only (`~/.yarn/berry/metadata`) | identical |
| + `YARN_ENABLE_MIRROR=false` + `YARN_GLOBAL_FOLDER=$TMP/yarn/global` | nothing (only `/tmp` itself) | identical |

4. **Workspace variant**: `yarn add express` at the root **without** `-W`: exit 0 (no refusal; root manifest
gets `express`). `-W` and `--ignore-workspace-root-check`: **exit 1**, `Unknown Syntax Error: Command not
found; did you mean one of: yarn add [--json] [-F,--fixed] ...` — Yarn 4 has no such option. From
`packages/a`: exit 0, `is-odd` added to the member, one root `yarn.lock` (entries `a@workspace:packages/a`,
`b@workspace:packages/b`, `fx-ws@workspace:.`). 5. **Exit codes/messages**: `YN0000` lines; usage errors as
above.

What `yarn --version` downloads: with `packageManager: yarn@4.19.0` the corepack shim downloads
`$HOME/.cache/node/corepack/v1/yarn/4.19.0/yarn.js` on first use (outside the temp folders and the copy; also
`yarn@3.8.7` pinned: `3.8.7` downloaded). A project **without** a pin (also hiveguard's empty
`{"name":"hiveguard-resolve","private":true}`) gets corepack's default, **Yarn 1.22.22** (downloaded to
`$HOME/.cache/node/corepack/v1/yarn/1.22.22`); running the Yarn 4 line there makes Yarn 1 run `yarn add
left-pad --mode=update-lockfile` — exit 0, it **installed** into a new `node_modules` in the project folder, so
the generation check of §5.1 (`yarn --version` first) is load-bearing.

`.yarnrc.yml` `yarnPath`: pointing at a file **not** copied: `Internal Error: ENOENT: no such file or directory,
stat '.../.yarn/releases/yarn-x.cjs'` (exit non-zero, nothing resolved). With the file copied, `yarn --version`
**executes it** (a test file that writes `MARK-yarnpath-ran` and prints a version: marker appeared, output was
that file's); `yarn add` then also runs that file instead of Yarn. `.yarnrc.yml` with `plugins: - path:
.yarn/plugins/p.cjs`: plugin file not copied: `Usage Error: Missing source for the p plugin - please try to
remove the plugin from .yarnrc.yml then reinstall it manually.` (exit 1); plugin file present: it **runs**
(marker `MARK-plugin-ran`) and the add succeeds — so the "stops the run" rule for `plugins:` and the copying of
`.yarn/releases/*` carry project code into the run by design; the probe shows both execute. Sub-folder without
`package.json` inside a project: lands in the copy root's manifest and lockfile (no new manifest in the
sub-folder). In a folder with no manifest above and no pin: Yarn 1 behaviour (above).

**Verdict (Yarn 2+): contradicted** for the claim "with the environment of 5.1 ... writes only the manifest,
`yarn.lock` and the temp cache": it also writes archives and metadata under `$HOME/.yarn/berry`. Fixed by two
more variables (`YARN_ENABLE_MIRROR=false`, `YARN_GLOBAL_FOLDER=$TMP/yarn/global`); no script and no marker with
either set. Different in detail: `-W` is invalid on Yarn 4 (the flag must not be carried; no workspace-root
refusal exists to rely on); `.yarn/install-state.gz` appears in the copy.

## Files written by this task

- `docs/audit/2026-12-01-add-tree-probes-P2.md` (this file)
- `tests/fixtures/add-tree/`: `yarn1-leftpad.yarn.lock`, `yarn1-express.yarn.lock`, `yarn1-ws-express.yarn.lock`,
  `yarn4-leftpad.yarn.lock`, `yarn4-express.yarn.lock`, `yarn4-ws-isodd.yarn.lock`,
  `gem-explain-current.txt`, `gem-explain-platform.txt`
- Everything else under `$SCRATCH` (job temp folder), including the scripts and logs.
