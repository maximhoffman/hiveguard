# Resolving a dependency tree "as of a date": ten package managers, run for real

Date: 2026-12-09. Method: every row below comes from real runs in a clean macOS 15.6
virtual machine (restored from a snapshot, nothing on the developer host), using the
same resolve commands hiveguard runs today (`bin/add-resolve-*.sh`), plus the age
limit. Claims that were not run are marked "docs only" with a link, and are collected
in the last section.

## The answer

**Nine of the ten managers can resolve a tree with a release-age limit, per command,
without touching the user's config, and roll a transitive dependency back to an older
version: npm, pnpm, Yarn (Berry), Bun, pip, uv, RubyGems, Cargo and Composer. Go is the
only one with no mechanism at all.** For Go the tool can only stop, or it would have
to run its own filtering module proxy. In none of the nine does the limit cost
measurable time: every run took 0.5–4 s with or without it.

Every manager that rolls back also **stops** in the same three cases. A top-level range
or exact version that only a too-young release satisfies fails with a non-zero exit
code. So does a package whose versions are all too young. So does a young parent let
through by an exclusion, when it needs young children. **None of them backtracks to an
older parent.**

The biggest surprises:
1. **An existing lockfile behaves three different ways.** npm, Yarn, Bun, Cargo,
   Composer and Bundler keep pinned young versions untouched. pnpm refuses the whole
   command ("Lockfile failed supply-chain policy check") until those pins are listed
   by exact version in its exclusion list. The uv project form discards the lockfile
   and re-resolves everything, silently downgrading pins (boto3 1.44.21 → 1.44.19). It
   also fails outright if `pyproject.toml` already demands the young version.
2. **Only four tools say what they held back:** RubyGems and Cargo always, Composer
   with `-vv` (just a count without it), and Bun with `--verbose`. npm, pnpm, Yarn,
   pip and uv print nothing, so hiveguard has to compute that list itself by diffing
   against a run without the limit.
3. **Some limits are already switched on by default.** pnpm 12 and Yarn 4.19 apply a
   one-day gate out of the box, and that already shifts versions (minimatch,
   @rolldown/pluginutils). pnpm's default is non-strict and lets an exact young version
   through.
4. **Unit and plumbing traps.** Yarn reads a bare number as minutes (`=3` let a
   one-day-old version through). Bun ignores the `BUN_CONFIG_MINIMUM_RELEASE_AGE`
   environment variable, so only the flag or `bunfig.toml` work. Cargo's
   `--publish-time` flag is nightly-only, but the age setting works on stable 1.100.
5. **Composer combined two policies and ended up with nothing.** At 30 days every
   laravel/framework release old enough was blocked by Composer's security-advisory
   policy, so the resolve failed (rc=2), even though a 30-day cut alone would have
   found older versions.

## Table

| Manager | Tool version | Mechanism (per command) | Works in hiveguard's resolve mode? | Transitive rollback | Range needs fresh | Exact fresh version | All versions fresh | Per-version exclusion? | Pinned young versions in an existing lockfile | Shows what was held back? | Seconds, no limit / limit |
|---|---|---|---|---|---|---|---|---|---|---|---|
| npm | 12.2.3 | `--min-release-age=<days>`, `--before=<ISO>`, env `npm_config_min_release_age` | yes (`--package-lock-only`) | yes | rc=1 ETARGET | rc=1 ETARGET | rc=1 ENOVERSIONS | **no**, name or glob only (`--min-release-age-exclude`) | kept | no | 1.8–4.3 / 1.8–1.9 |
| pnpm | 12.28.0 | `--config.minimum-release-age=<minutes>`, env `pnpm_config_minimum_release_age`, or `minimumReleaseAge` in the copy's `pnpm-workspace.yaml`; **default 1 day, non-strict** | yes (`--lockfile-only`) | yes | rc=1 NO_MATURE_MATCHING_VERSION | rc=1, same | rc=1, same | **yes**, `minimumReleaseAgeExclude: [vite@8.4.2]` | **command fails** unless the pins are excluded by exact version | no | 0.9–1.4 / 0.5–0.6 |
| Yarn Berry | 4.19.0 | env `YARN_NPM_MINIMAL_AGE_GATE=3d` or `.yarnrc.yml npmMinimalAgeGate`; **default 1 day**; a bare number means minutes | yes (`--mode=update-lockfile`) | yes | rc=1 YN0016 quarantined | rc=1 YN0016 | rc=1 YN0016 "no lower version" | **yes**, `npmPreapprovedPackages` (name or `name@version`) | kept | no | 1.2–1.3 / 0.9–1.1 |
| Bun | 1.4.5 | `--minimum-release-age=<seconds>` or `bunfig.toml [install] minimumReleaseAge`; the env variable is **ignored** | yes (`--lockfile-only`) | yes | rc=1 "blocked by minimum-release-age" | rc=1, same | rc=1 "all versions blocked" | **yes**, `--minimum-release-age-excludes=` or bunfig (name or `name@version`) | kept | **only with `--verbose`** | 0.7 / 0.5–1.3 |
| pip | 26.3 | `--uploaded-prior-to=P3D` or an ISO time; env `PIP_UPLOADED_PRIOR_TO` | yes (`--dry-run --report`) | yes | rc=1 "No matching distribution" | rc=1, same | rc=1 "(from versions: none)" | **no** option of any kind | n/a; an already-installed young package is left alone | no | 2.4 / 2.2 |
| uv | 0.13.13 | `--exclude-newer "3 days"` or a timestamp; env `UV_EXCLUDE_NEWER` | yes, both `pip compile` and `uv add --no-sync` | yes | rc=1, with a hint naming the cutoff | rc=1, with a hint | rc=1 | per package **by date**, not by version (`--exclude-newer-package name=<date>/false`) | **re-resolves the whole lock**: downgrades the pins, or fails if pyproject demands them | no | 0.9 / 1.0 |
| RubyGems | gem 4.1.0 | `gem install --explain --cooldown <days>`; env `BUNDLE_COOLDOWN` | yes (`--explain`) | yes | rc=2 "version solving has failed" + cooldown line | rc=2, same | rc=2 | **no**; only `--cooldown 0` for everything | kept (Bundler `lock --cooldown`) | **yes, always** | 2.4 cold, 0.6–0.7 warm / 0.6–0.7 |
| Cargo | 1.100.1 | env `CARGO_REGISTRY_GLOBAL_MIN_PUBLISH_AGE="3 days"` or `--config registry.global-min-publish-age=...` (stable); `--publish-time` is nightly-only | yes (`generate-lockfile`) | yes | rc=101 "is too new", suggests the version to downgrade to | rc=101, same | rc=101 | **no** per package; `CARGO_RESOLVER_INCOMPATIBLE_PUBLISH_AGE=allow` lifts it for everything | kept | **yes, always** | 2.8–3.9 / 1.8–2.7 |
| Go | 1.27.5 | **none** | n/a | **no** | n/a | n/a | n/a | n/a | n/a | n/a | 5.8 / n/a |
| Composer | 2.11.3 | env `COMPOSER_POLICY_COOLDOWN_PERIOD="3 days"` or `config.policy.cooldown.period` in the copy's composer.json; `--no-cooldown` | yes (`require --no-install`) | yes | rc=2 "not loaded … cooldown period" | rc=2, same | rc=2 | ignore list accepts a name or a `{name: version}` map (only the matching-version case was run) | kept | count by default, **full list with `-vv`** | 4.4–9.1 / 4.2–9.6 |

Timings: node managers measured with a fresh cache directory per run, Python ones with
caches off, the rest warm. Network noise (±1 s) is larger than any difference the limit
makes. The pnpm "cold" runs may still have hit a metadata cache outside the redirected
folders.

## Details per manager

Test packages, chosen because they had fresh releases on the test day: npm vite 8.4.2
(published 2026-12-08), eslint 10.16.0, yargs 18.2.1. PyPI boto3/botocore 1.44.21
(2026-12-08), fastapi 0.166.0 (2026-12-09). crates rand 0.10.5 (2026-12-09), clap.
RubyGems aws-sdk-core 3.275.0 (2026-12-07). Packagist guzzlehttp/guzzle 8.6.4
(2026-12-07), laravel/framework v13.46.0 (2026-12-08). "3 days" and "30 days" are the
limits used.

### npm 12.2.3
- `npm install eslint --package-lock-only --ignore-scripts --no-audit --no-fund --min-release-age=3`.
  `--before=<ISO>` and `npm_config_min_release_age=3` give the same tree.
- Rollback at 3 days:
  - eslint: brace-expansion 5.1.4→5.1.2, minimatch 11.0.12→11.0.10.
  - vite: vite 8.4.2→8.4.1, rolldown 1.4.0→1.3.4 (plus 17 platform bindings),
    @oxc-project/types 0.161→0.160, @rolldown/pluginutils 1.1.2→1.1.1.
- Rollback at 30 days: eslint 10.16.0→10.14.0 plus 8 transitive dependencies.
- npm writes the rolled-back range into package.json (`"vite": "^8.4.1"`).
- `vite@^8.4.2` and `vite@8.4.2`: rc=1, `npm error code ETARGET`,
  `No matching version found for vite@^8.4.2 with a date before 12/6/2026, 8:10:12 PM.`
- 100000 days: rc=1, `ENOVERSIONS No versions available for vite`.
- `--min-release-age-exclude=vite` and `=vite*` let vite through. `=vite@8.4.2` is
  ignored (still ETARGET), so the exclusion takes names only.
- Excluding eslint and asking for eslint@10.16.0 at 30 days: rc=1, ETARGET for
  `@eslint/config-array@^0.23.7`.
- Existing lock with vite 8.4.2 and yargs 18.2.1: `npm install debug --min-release-age=3`
  keeps both, and so does a plain `npm install`.
- Nothing about held-back versions is printed, even with `--loglevel verbose`.

### pnpm 12.28.0
- `pnpm add <pkg> --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir … --config.minimum-release-age=4320`.
  `--minimum-release-age`, env `pnpm_config_minimum_release_age` /
  `PNPM_CONFIG_MINIMUM_RELEASE_AGE` and `minimumReleaseAge` in `pnpm-workspace.yaml`
  are equivalent. The unit is minutes.
- The default is 1 day and non-strict: it already moves minimatch to 11.0.11 and
  pluginutils to 1.1.1. An exact young version passes under the default.
- Rollbacks are the same as npm.
- Range or exact too young: rc=1,
  `ERR_PNPM_NO_MATURE_MATCHING_VERSION … vite@8.4.2 was published at 2026-12-08T08:02:45.290Z, within the minimumReleaseAge cutoff (2026-12-06T13:11:33.563Z)`.
- All versions too young: rc=1, the same error code.
- `minimumReleaseAgeExclude` (yaml, or `--config.minimum-release-age-exclude=vite@8.4.2`)
  is version-aware: `vite@8.4.0` does not let 8.4.2 through, `vite@8.4.2` does.
- Excluded parent eslint@10.16.0 at 30 days: rc=1, naming `@eslint/config-array@0.23.7`.
- Existing lock with young pins:
  - `pnpm add debug` fails with rc=1, NO_MATURE_MATCHING_VERSION for vite@8.4.2, and
    `✗ Lockfile failed supply-chain policy check`.
  - `pnpm install` fails with `ERR_PNPM_MINIMUM_RELEASE_AGE_VIOLATION`, listing three
    lockfile entries.
  - Putting the pinned versions into `minimumReleaseAgeExclude` by exact version makes
    `add debug` pass (`✓ Lockfile passes supply-chain policies`).
- With `minimumReleaseAgeStrict: false`, an exact young version is accepted, and pnpm
  writes `minimumReleaseAgeExclude` into `pnpm-workspace.yaml` by itself. That is
  harmless in a throwaway copy, and would be a config write in the user's project.
- No held-back list, not even in ndjson output.

### Yarn Berry 4.19.0
- `YARN_NPM_MINIMAL_AGE_GATE=3d yarn add <pkg> --mode=update-lockfile`, or
  `npmMinimalAgeGate: 3d` in `.yarnrc.yml`.
- The default gate is 1 day. A bare number is minutes: `=3` let vite 8.4.2 through.
- Rollbacks are the same as npm; Yarn's tree additionally shifted node-gyp and tar
  entries.
- Range or exact too young: rc=1, `YN0016: │ vite@npm:^8.4.2: All versions satisfying "^8.4.2" are quarantined`.
- All versions too young: rc=1, `YN0016: The version for tag "latest" is quarantined, and no lower version is available`.
- `npmPreapprovedPackages` (or env `YARN_NPM_PREAPPROVED_PACKAGES`) takes a name or
  `name@version`. `vite@8.4.0` does not let 8.4.2 through.
- Excluded parent: rc=1, YN0016 for @eslint/config-array.
- Existing lock: young pins are kept by `yarn add debug` and by `yarn install`.
- No held-back list.

### Bun 1.4.5
- `bun add <pkg> --lockfile-only --ignore-scripts --minimum-release-age=259200`
  (seconds), or `bunfig.toml [install] minimumReleaseAge`.
  `BUN_CONFIG_MINIMUM_RELEASE_AGE` has no effect.
- Range or exact too young: rc=1,
  `error: No version matching "^8.4.2" found for specifier "vite" (blocked by minimum-release-age: 259200 seconds)`.
- All versions too young: rc=1,
  `Package "vite" with tag "latest" not found (all versions blocked by minimum-release-age: 8640000000 seconds)`.
- `--minimum-release-age-excludes=` (replaces the bunfig list) or
  `minimumReleaseAgeExcludes` take a name or `name@version`. `vite@8.4.0` does not let
  8.4.2 through.
- Excluded parent: rc=1 for @eslint/config-array.
- Existing lock: pins kept.
- With `--verbose` only, Bun prints one line per held-back package, e.g.
  `[minimum-release-age] vite@>=8.0.0 <9.0.0-0 selected 8.4.1 instead of 8.4.2 due to 259200-second filter`.
  For eslint at 30 days it printed 8 lines, matching the diff.

### pip 26.3
- `python -m pip install <pkg> --only-binary=:all: --dry-run --quiet --report r.json --uploaded-prior-to=P3D`.
  Also accepts an ISO datetime, and env `PIP_UPLOADED_PRIOR_TO`. Help text: "Only
  effective when using indexes that provide upload-time metadata."
- Rollback:
  - boto3 1.44.21→1.44.19, together with botocore.
  - fastapi 0.166.0→0.165.2.
  - At 30 days: certifi, charset-normalizer and idna.
- `boto3==1.44.21`: rc=1, `ERROR: Could not find a version that satisfies the requirement boto3==1.44.21 (from versions: …)`,
  then `ERROR: No matching distribution found`.
- All too young: rc=1, `(from versions: none)`.
- `pip install --help` lists no per-package exception.
- An already-installed young package in the environment is left alone.
- No held-back list in `-v`.

### uv 0.13.13
- `uv pip compile - -o requirements.txt --quiet --no-build --exclude-newer "3 days"`,
  or env `UV_EXCLUDE_NEWER`. Rollbacks are the same as pip.
- Range too young: rc=1,
  `Because only boto3<=1.44.19 is available and you require boto3>=1.44.21 …`, with a
  hint naming the cutoff and the publish time and suggesting `exclude-newer-package`.
- Exact too young: rc=1, `there is no version of boto3==1.44.21`.
- All too young: rc=1.
- `--exclude-newer-package boto3=<date>|false` works per package, but by date, not by
  version. Excluding boto3 alone still fails, because botocore>=1.44.21 stays filtered;
  excluding both works.
- `-v` only shows `Solving with exclude-newer: global: …`.
- Project form, `uv add requests --no-sync --no-build --exclude-newer "3 days"`: uv
  prints `Resolving despite existing lockfile: Global exclude-newer cutoff set`.
  - With `boto3>=1.40` in pyproject, the lock is rewritten with boto3 and botocore
    1.44.21→1.44.19 (rc=0).
  - With `boto3>=1.44.21` in pyproject (what a previous `uv add` writes), it fails with
    rc=1. `uv lock --check` fails the same way.

### RubyGems 4.1.0 / Bundler 4.1.0
- `gem install aws-sdk-s3 --explain --cooldown 3`, or env `BUNDLE_COOLDOWN=3`.
- Rollback at 3 days: aws-partitions 1.1318.0→1.1316.0, aws-sdk-core 3.275.0→3.274.0,
  jmespath 1.7.0→1.6.2, rexml 3.4.7→3.4.4. At 30 days aws-sdk-s3 and aws-sdk-kms also
  roll back.
- Output always contains:
  `The following gem versions were skipped by the cooldown setting:`, then lines like
  `* aws-sdk-core 3.275.0 (available in 2 days), resolved 3.274.0 instead`.
- Range or exact too young: rc=2,
  `ERROR: Error installing aws-sdk-core: Because aws-sdk-core = 3.275.0 could not be found in any repository … version solving has failed.`
  and `aws-sdk-core 3.275.0 published within the cooldown period (3 days). Use --cooldown 0 to bypass it.`
- All too young, and an exact parent aws-sdk-s3 1.247.0 at 30 days: rc=2.
- `gem --config-file` does not exist in gem 4.1, so the gemrc route was not used.
- Bundler `bundle lock --cooldown=3` exists. Adding a gem to an existing lock kept the
  pins.

### Cargo 1.100.1 (stable)
- `CARGO_REGISTRY_GLOBAL_MIN_PUBLISH_AGE="3 days" cargo generate-lockfile --manifest-path <throwaway>/Cargo.toml`,
  or `--config registry.global-min-publish-age="30 days"`.
- Rollback: rand 0.10.5→0.10.4 (3 days) or 0.10.3 (30 days), getrandom 0.4.4→0.4.3,
  r-efi 7.2.0→6.0.0. clap at 30 days: clap 4.6.10→4.6.7 plus 8 anstyle/anstream crates,
  and windows-sys 0.101→0.61.2.
- Output always lists what was held back:
  `Locking 8 packages to highest compatible versions as of 3 days ago`, then
  `Adding rand v0.10.4 (available: v0.10.5, published 3 hours ago)`.
- `rand = "0.10.5"` or `"=0.10.5"`: rc=101,
  `error: failed to select a version for the requirement ... version 0.10.5 is too new (published 3 hours ago, minimum age 3 days)`,
  `help: to preserve the min-publish-age, downgrade the requirement to "0.10.4"`,
  `help: to use too-new packages anyways, re-resolve with CARGO_RESOLVER_INCOMPATIBLE_PUBLISH_AGE=allow`.
- All too young: rc=101, one "is too new" line per version.
- `CARGO_RESOLVER_INCOMPATIBLE_PUBLISH_AGE=allow` resolves `=0.10.5` and annotates
  `Adding rand v0.10.5 (published 3 hours ago, minimum age 3 days)`. It applies to all
  packages. `=fallback` is rejected as an invalid value.
- `--publish-time <ISO>` exists, but on stable it gives rc=101 "only available on the
  nightly channel".
- Existing lock (clap pinned with crates 7 days old), then rand added to the manifest
  and resolved at 30 days: the clap pins stayed and rand came in at 0.10.3.

### Go 1.27.5
- `go help get` and `go help environment` mention no age or date setting.
- `GOFLAGS='-minreleaseage=3d' go get …`: rc=1, `unknown flag -minreleaseage`.
- `go list -m -json <mod>@latest` does report a `Time` for the chosen version (from the
  proxy's `.info`), so a hiveguard-side check can judge the result after the fact, but
  cannot make `go get` pick an older version. Making it pick one would need a local
  GOPROXY that hides young versions from `@v/list` and `@latest`.

### Composer 2.11.3
- `COMPOSER_POLICY_COOLDOWN_PERIOD="3 days" composer require <pkg> --no-install --no-scripts --no-plugins --no-interaction`,
  or `{"config":{"policy":{"cooldown":{"period":"3 days"}}}}` in the copy's
  composer.json. No cooldown is on by default.
- Rollback:
  - guzzle at 3 days: 8.6.4→8.6.2.
  - guzzle at 30 days: 8.3.1, with promises 3.2.0→3.1.0 and psr7 3.6.1→3.2.0.
  - laravel at 3 days: framework v13.46.0→v13.45.0, prompts v0.3.29→v0.3.28,
    guzzle→8.6.2.
- Composer writes the rolled-back range into composer.json (`^8.3`, `^13.45`).
- Default output: `Cannot use guzzlehttp/guzzle's latest version 8.6.4 as it is still in the cooldown period … (available in 13 hours)`
  and `4 package version(s) withheld by the cooldown policy (run with -vv to list them)`.
  With `-vv` each withheld version is listed with its publish time.
- `guzzle:^8.6.4` or `:8.6.4`: rc=2,
  `Root composer.json requires guzzlehttp/guzzle ^8.6.4, found guzzlehttp/guzzle[8.6.4] but these were not loaded, because they are still in the cooldown period`.
  composer.json is reverted.
- All too young: rc=2, one line per version.
- laravel at 30 days: rc=2. Every old-enough version is blocked by
  `affected by security advisories` (the advisory policy, which is on by default), so
  nothing is left.
- `"ignore":["guzzlehttp/guzzle"]`, `"ignore":{"guzzlehttp/guzzle":"8.6.4"}` and
  `--no-cooldown` all let 8.6.4 in.
- Existing lock with young guzzle 8.6.4 and laravel v13.46.0: `composer require monolog/monolog`
  at 3 days keeps both.

## NOT VERIFIED / docs only

- **Composer version-map exclusion.** It was not checked that `{"guzzlehttp/guzzle": "8.6.3"}`
  does not also let 8.6.4 through. Docs: https://getcomposer.org/doc/06-config.md
  (policy section). Secondary sources: https://www.socket.dev/blog/composer-dependency-cooldowns
  and https://nesbitt.io/2026/05/29/composer-dependency-policies.html.
- **Cargo per-package or per-registry settings.** `registries.<name>.min-publish-age`
  and `registry.min-publish-age` are docs only. No per-crate exclusion was found in
  the RFC. Sources: https://rust-lang.github.io/rfcs/3923-cargo-min-publish-age.html,
  https://doc.rust-lang.org/cargo/reference/config.html. `cargo help config` in 1.100.1
  printed nothing about it.
- **Go.** The proposal for a `GOCOOLDOWN`-style setting is open, not implemented:
  https://github.com/golang/go/issues/76485. A secondary source says it is on hold in
  favour of proxy-side filtering. Module reference: https://go.dev/ref/mod.
- **Bundler per-source `cooldown:` in a Gemfile.** Seen in help text only, not run.
  hiveguard's resolve uses `gem install --explain`, not Bundler.
- **npm `--min-release-age-exclude` syntax.** Only name and glob were run. Docs:
  https://docs.npmjs.com/cli/using-npm/config.
- **Yarn Classic (1.x).** Not tested; it has no age gate, per the 2026-12-04 defences
  note.
- **Timings under a real cold network and cache.** The numbers are single small runs
  inside one VM and say only "no measurable difference".
