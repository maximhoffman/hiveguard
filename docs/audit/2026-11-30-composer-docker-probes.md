# Composer behaviour probes (Docker) — 2026-11-30

Facts observed only. No design, no conclusions beyond the output shown.

## Environment

- Image: `composer:2.8.12`, digest `sha256:5248900ab8b5f7f880c2d62180e40960cd87f60149ec9a1abfd62ac72a02577c` (image ID `5248900ab8b5`, 292 MB)
- `composer --version`: `Composer version 2.8.12 2025-09-19 13:41:59`
- `php --version`: `PHP 8.4.14 (cli) (built: Oct 24 2025 19:07:37) (NTS)`
- Image env: `COMPOSER_HOME=/tmp`, `COMPOSER_ALLOW_SUPERUSER=1`; default cache dir `/tmp/cache` (inside the container, so gone on `--rm`)
- Host osv-scanner: `osv-scanner version: 2.7.0`, `osv-scalibr version: 0.5.3`
- Probe root (host): `/Users/mh/.claude/jobs/6175e8d0/tmp/composer-probe/` (one subfolder per probe, each mounted at `/app`). Helper scripts live one level up (`cx.sh`, `run3.sh`, `run3g.sh`, `run4.sh` .. `run7.sh`).
- Base invocation used by all probes: `docker run --rm -v <probe-dir>:/app -w /app composer:2.8.12 sh -c "<cmd>"`
- Timings are wall clock including container start (a few seconds each).
- All `composer` runs used `--no-interaction` unless the command shown omits it.

## Probe 1 — bare-package resolution

Folder: empty (`p1a`, `p1b`).

**1a. `composer require monolog/monolog --no-install`**

```
docker run --rm -v $P/p1a:/app -w /app composer:2.8.12 sh -c 'composer require monolog/monolog --no-install'
```
- Exit 0, about 3-4 s.
- Output: `./composer.json has been created`, `Running composer update monolog/monolog`, `Lock file operations: 2 installs, 0 updates, 0 removals`, `Locking monolog/monolog (3.13.0)`, `Locking psr/log (3.0.2)`, `Writing lock file`, `No security vulnerability advisories found.`, `Using version ^3.13 for monolog/monolog`.
- Files created: `composer.json` (62 bytes, `{"require":{"monolog/monolog":"^3.13"}}`), `composer.lock` (7057 bytes). **No `vendor/` created.**
- Cache after run (inside the same container): `/tmp/cache` 116 KB, files: 1 `.htaccess` + 3 under `repo/` (package metadata). **No `/tmp/cache/files` directory exists, i.e. no package archives downloaded.**
- Same with `guzzlehttp/guzzle` (9 packages locked): cache = `.htaccess` + 46 `repo/` files, still no `files/` directory.

**1b. init + update route**

```
composer init --name=probe/x --no-interaction -q            # exit 0
composer require monolog/monolog:^3 --no-install --no-update # exit 0, "./composer.json has been updated"
composer update --no-install                                 # exit 0
```
- `init` creates `composer.json` (`{"name":"probe/x","require":{}}`). Both later commands print `Composer could not detect the root package (probe/x) version, defaulting to '1.0.0'` (stderr notice).
- `update --no-install`: `Lock file operations: 2 installs`, same two packages/versions as 1a, `Writing lock file`.
- Result: `composer.json` + `composer.lock` only (lock 7057 bytes, identical size to 1a); no `vendor/`; cache again `repo/` only, no `files/`.

## Probe 2 — known-vulnerable target

```
docker run --rm -v $P/p2:/app -w /app composer:2.8.12 sh -c 'composer require guzzlehttp/guzzle:6.5.0 --no-install'
```
- Exit 0, about 2 s. `composer.json` = `{"require":{"guzzlehttp/guzzle":"6.5.0"}}`. Composer itself printed `Found 18 security vulnerability advisories affecting 2 packages.` (it did not block).
- `composer.lock` lists 5 packages (`packages`: 5, `packages-dev`: 0): `guzzlehttp/guzzle 6.5.0`, `guzzlehttp/promises 1.5.3`, `guzzlehttp/psr7 1.9.1`, `psr/http-message 1.1`, `ralouphie/getallheaders 3.0.3`. No `vendor/`.

Scanner: `osv-scanner scan source -L composer.lock --format json` (run from the folder; stderr kept in `p2-osv.err`).

- **First attempt: exit 127, stderr** `Error during extraction: (extracting as vulnmatch/osvdev) client error: status="403 Forbidden" body=<!DOCTYPE html>... Error 403 (Forbidden)!!1 ... Your client does not have permission to get URL /v1/querybatch from this server.` Recorded as an OSV service refusal, not as "no findings".
- **Second attempt (about 10 s later, same command): exit 1** (findings), no 403 in stderr. stderr: `Scanned .../composer.lock file and found 5 packages`.
- Scanner reported 5 packages scanned (stderr). JSON `results[].packages[]` contains only the 2 packages that have vulnerabilities:
  - `guzzlehttp/guzzle 6.5.0` — 14 advisories: GHSA-25mq-v84q-4j7r, GHSA-94pj-82f3-465w, GHSA-cwmx-hcrq-mhc3, GHSA-cwxw-98qj-8qjx, GHSA-f283-ghqc-fg79, GHSA-f2wf-25xc-69c9, GHSA-f7vp-7xgx-4w4r, GHSA-g446-98w2-8p5w, GHSA-h95v-h523-3mw8, GHSA-q559-8m2m-g699, GHSA-v5mv-p594-2x33, GHSA-w248-ffj2-4v5q, GHSA-wm3w-8rrp-j577, GHSA-wpwq-4j6v-78m3
  - `guzzlehttp/psr7 1.9.1` (**transitive**) — 4 advisories: GHSA-34xg-wgjx-8xph, GHSA-c2w2-prh8-qm98, GHSA-hq7v-mx3g-29hw, GHSA-vm85-hxw5-5432
  - Sum 14 + 4 = 18, equal to Composer's own count. The other 3 packages have no entries in the JSON.
- Direct `curl -X POST https://api.osv.dev/v1/querybatch` and `/v1/query` (no content-type header) both returned HTTP 403 at the time; not investigated further.

## Probe 3 — does anything execute during resolution?

Fixture (`p3-src/`, copied per run to `p3-<name>/`; all `path` repos with `symlink:false`):
- `probe/plug` — `type: composer-plugin`, `Plugin::activate()` appends to `/app/markers/plugin-activate`.
- `probe/scripted` — library with its own `scripts` (`pre/post-install-cmd`, `pre/post-update-cmd`, `post-autoload-dump`, each `touch /app/markers/dep-<event>`) and an autoload `files` entry `boot.php` that touches `dep-autoload-file`.
- Root `composer.json` requires both, `config.allow-plugins.probe/plug = true`, and root scripts `pre/post-update-cmd`, `pre/post-install-cmd`, `pre/post-autoload-dump`, `pre-command-run`, each touching `/app/markers/root-<event>`.

Command (fresh copy each time): `composer update --no-interaction <flags>`. All exit 0. Lock created in every run (2 packages locked).

| Flags | Markers that appeared | Files in folder |
|---|---|---|
| none | `plugin-activate`, `root-pre-command-run`, `root-pre-update-cmd`, `root-post-update-cmd`, `root-pre-autoload-dump`, `root-post-autoload-dump` | composer.json, composer.lock, markers, pkgs, vendor |
| `--no-install` | `root-pre-command-run`, `root-pre-update-cmd`, `root-post-update-cmd` | no vendor |
| `--no-install --no-plugins` | `root-pre-command-run`, `root-pre-update-cmd`, `root-post-update-cmd` | no vendor |
| `--no-install --no-scripts` | (none) | no vendor, no markers dir |
| `--no-install --no-scripts --no-plugins` | (none) | no vendor, no markers dir |

- **No marker for any dependency's own scripts (`dep-*`) appeared in any run, including the full install.** `dep-autoload-file` (autoload `files` entry) did not appear either (Composer never loads it).
- The plugin marker appeared only in the full install (plugin installed to vendor, then activated within the same run).
- Without `config.allow-plugins` in root `composer.json`, `composer update --no-interaction` (no flags): exit 1, `probe/plug contains a Composer plugin which is blocked by your allow-plugin ...` markers: `root-pre-command-run`, `root-pre-update-cmd` only.
- Under `--dry-run` (separate check, `composer update --dry-run`): marker `root-pre-command-run` only (`root-pre-update-cmd` did not run); files left in folder: `composer.json`, `markers`, `pkgs` (no lock, no vendor); plugin not activated. With `--dry-run --no-install --no-scripts --no-plugins`: no markers dir, no lock.

**Plugin installed GLOBALLY** (`p3g/`): `composer global require probe/plug` with `COMPOSER_HOME=/ch` (mounted from host, plugin source mounted at `/pkgs`, `allow-plugins.probe/plug=true` in the global config); then, in a fresh work folder, `composer require monolog/monolog --no-install --no-interaction`:

| Case | COMPOSER_HOME | Flag | `plugin-activate` marker |
|---|---|---|---|
| A | `/ch` (plugin installed) | none | **appeared** |
| B | `/ch` | `--no-plugins` | absent |
| C | empty folder | none | absent |

All three exit 0 and locked monolog/monolog 3.13.0 + psr/log 3.0.2.

## Probe 4 — in-project versus bare

Project `p4-proj`: `{"require":{"psr/log":"^1.1"}}`, fully installed (`composer update`), 28 files, tree checksum `8279a66af8b107b1`. Command: `composer require monolog/monolog --no-install`.

| Where | Lock result |
|---|---|
| (i) bare, empty folder | `monolog/monolog 3.13.0`, `psr/log 3.0.2` |
| (ii) copy of project | `monolog/monolog 2.11.1`, `psr/log 1.1.4` (`Locking monolog/monolog (2.11.1)`, "1 install, 0 updates") |

- Version differences: monolog 3.13.0 vs 2.11.1; psr/log 3.0.2 vs 1.1.4.
- Original project folder: 28 files, checksum `8279a66af8b107b1` before and after — unchanged. `diff -rq` original vs copy shows only `composer.json` and `composer.lock` differing (vendor identical).
- The copy's `composer.json` after: `{"require":{"psr/log":"^1.1",\n        "monolog/monolog": "^2.11"}}` (rewritten with mixed formatting).

## Probe 5 — what `--no-install` / `--dry-run` do to a project copy

Copy of `p4-proj` (checksum `8279a66af8b107b1`, 28 files).

- `--no-install` (probe 4 copy): changed `composer.json` (new require line added) and `composer.lock` (monolog added). `vendor/` untouched (diff shows no vendor differences).
- `composer require monolog/monolog --dry-run`: exit 0; checksum and file count after = before (nothing written). Output lists `Lock file operations: 1 install, 0 updates, 0 removals`, `- Locking monolog/monolog (2.11.1)`, `Package operations: 1 install, 0 updates, 0 removals`, `- Installing monolog/monolog (2.11.1)`, `No security vulnerability advisories found.`
- `composer require monolog/monolog --dry-run --no-install`: exit 0, nothing written, same Locking lines, no "Installing" lines.
- Bare empty folder, `composer require monolog/monolog --dry-run`: exit 0. Output says `./composer.json has been created` but the folder is empty afterwards. Lists `Locking monolog/monolog (3.13.0)`, `Locking psr/log (3.0.2)` plus `Installing` lines. Last audit line: `No installed packages - skipping audit.` (no advisory check in the bare dry-run). `guzzlehttp/guzzle` bare dry-run: all 9 packages listed as `- Locking name (version)`; cache: `repo/` only, no `files/`.
- Parseability: lines are `  - Locking <name> (<version>)`. In the project copy only packages that are **new or changed** are listed (psr/log 1.1.4, unchanged, was not printed); in a bare folder every package is listed.

## Probe 6 — failure modes

| Case | Exit | Last lines | Files afterwards |
|---|---|---|---|
| Unknown package, bare | 1 | `Could not find a matching version of package nonexistent-vendor-zzz/nonexistent-pkg-zzz. Check the package spelling, your version constraint and that the package is available in a stability which matches your minimum-stability (stable).` then the `require` usage line | folder empty |
| Unknown package, project copy | 1 | (usage line) | checksum identical to before |
| Unsatisfiable (`monolog/monolog:^99`), bare | 2 | `Your requirements could not be resolved to an installable set of packages.` `Problem 1 - Root composer.json requires monolog/monolog ^99, found monolog/monolog[...] but it does not match the constraint.` `Installation failed, deleting ./composer.json.` | folder empty |
| Unsatisfiable in project (`monolog/monolog:^3` with `psr/log ^1.1`), copy | 2 | `monolog/monolog[3.0.0, ..., 3.13.0] require psr/log ^2.0 \|\| ^3.0 -> found psr/log[...] but it conflicts with your root composer.json require (^1.1).` `Installation failed, reverting ./composer.json and ./composer.lock to their original content.` | checksum identical to before |
| `--network none`, bare | 1 | `curl error 6 while downloading https://repo.packagist.org/packages.json: Could not resolve host: repo.packagist.org` | folder empty |
| `--network none`, project copy | **100** | same curl error 6 text | checksum identical to before |

No partial or stale `composer.lock` / `composer.json` was left in any of these runs.

## Probe 7 — how a package is actually installed

**7a. Into a project** — `composer require squizlabs/php_codesniffer --no-scripts --no-plugins` in empty `p7a/`: exit 0. Created `composer.json`, `composer.lock`, `vendor/` with `autoload.php`, `composer/` (incl. `installed.json`, `installed.php`), `squizlabs/php_codesniffer/` (4.0.4), and `vendor/bin/phpcs`, `vendor/bin/phpcbf`. Output shows `Downloading ... Extracting archive` (archive download happens here, unlike probes 1/2/5).

**7b. Global** — `composer global require squizlabs/php_codesniffer --no-scripts --no-plugins` with `COMPOSER_HOME=/ch`: exit 0. Output begins `Changed current directory to /ch`. Files land in `$COMPOSER_HOME`: `composer.json` (`{"require":{"squizlabs/php_codesniffer":"^4.0"}}`), `composer.lock`, `vendor/` (same layout as 7a, bins in `vendor/bin/phpcs`, `vendor/bin/phpcbf`), plus `cache/{files,repo}` and `.htaccess`. `composer global config bin-dir` -> `/ch/vendor/bin`; `composer global exec -- which phpcs` -> `/ch/vendor/bin/phpcs`.

**7c. Flags accepted by `composer global require psr/log <flag>`** (each run exit 0, no "unknown option" error): `--no-install`, `--dry-run`, `--no-plugins`, `--no-scripts`, `--no-audit`, `--ignore-platform-reqs`. (Each run reused the same persisted `/ch`, so the global `composer.json` accumulated state across those runs.)

## Could not run / unexpected

- OSV returned **HTTP 403** on the first osv-scanner call (exit 127, error in stderr); an identical retry about 10 s later succeeded (exit 1, findings). Direct `curl` POSTs to `api.osv.dev` also returned 403. The 403 was intermittent, not stable.
- The first global-plugin run (case A) showed **no marker** because I had not mounted the plugin's source folder (the global plugin is symlinked to `/pkgs/plug`, which was missing in that container); I fixed the mount and re-ran in new folders (`work-a2/b2/c2`). The table above is from the corrected run. The earlier folders (`work-a`, `work-b`, `work-c`) hold the invalid first run.
- Exit 100 for the no-network project-copy case versus exit 1 for the bare case was not investigated.
- `composer --dry-run` printed `./composer.json has been created` in a bare folder although nothing was written.
- The "Locking" line count in `--dry-run` output depends on the project (only changes listed), see probe 5.
- Not tested: Composer 2.9+ (this image is 2.8.12, so no `audit.block-insecure` behaviour observed), private repositories, `composer.json` with `require-dev`, Windows/PHP version constraints (`--ignore-platform-reqs` only checked as an accepted global flag).
- Cleanup: image `composer:2.8.12` was pulled and is still present on the host (`docker rmi composer:2.8.12` to remove). All containers were `--rm`. Probe folders remain under `/Users/mh/.claude/jobs/6175e8d0/tmp/composer-probe/`.
