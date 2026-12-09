# Where registries publish the publication date of a package version

Collected 2026-12-09 by read-only `curl` probes (generic User-Agent `registry-date-probe/1.0`, no auth, no package manager run) plus official documentation. Timings are from one machine in Thailand through each registry's CDN (edge in BKK), 3 runs per URL, median reported. "Measured" = my own request on 2026-12-09. Everything else carries a source URL; secondary sources are marked **(secondary)**.

## Answer first

**One request per package returns dates for all versions** on: npm (full metadata only), PyPI (Simple JSON or legacy JSON), RubyGems (`/api/v1/versions/<gem>.json` and the compact index `/info/<gem>`), crates.io (sparse index, field `pubtime`), Packagist (`p2/<pkg>.json`, field `published-time`). **Go has no per-package date list**: one request per version (`@v/<ver>.info`), and its `Time` is the VCS commit time, not the time the version reached the proxy.

**Cheaper than "all versions" when the tree has exact versions:** PyPI has a per-version endpoint (`/pypi/<pkg>/<ver>/json`, about 3.4 KB gzip) and RubyGems has one (`/api/v2/rubygems/<gem>/versions/<ver>.json`, about 0.9 KB). npm has no such endpoint, and its lighter "abbreviated" metadata carries no dates (measured), so npm is the most expensive registry per package.

**Expected cost (measured samples, extrapolated, gzip on the wire):**

| Tree | Route | Bytes | Wall time |
|---|---|---|---|
| 300 npm packages | full metadata per package. 25 popular packages averaged 217 KB gzip (median 73 KB); `typescript` alone is 2.0 MB gzip / 16 MB raw | about 22 MB (median) to 65 MB (mean of the popular sample) | 37 to 48 s sequential (0.12 to 0.16 s each); 25 packages took 0.69 s with 8 in parallel, so about 8 s for 300 |
| 150 PyPI packages | per-version JSON (one request per exact version) | about 0.5 MB | about 21 s sequential (0.14 s each), a few seconds parallel |
| 150 PyPI packages | per-package Simple JSON / legacy JSON | 23 MB (Simple, mean 153 KB) to 31 MB (JSON, mean 209 KB) | about 30 s sequential |

**Gaps that matter:**
1. npm: no cheap date source on the registry itself. Abbreviated metadata has no `time` (measured). Only the full document carries it.
2. Go: `.info` `Time` is commit time, so a freshly published old commit looks old. The only "first seen by the proxy" time is the global feed `index.golang.org`, which cannot be queried per module.
3. Packagist `p2` is minified: a missing `time` / `published-time` key means "same as the previous entry"; it must be expanded, and the oldest versions have no `published-time` at all (measured on `symfony/console`: 5 of 798 entries).
4. crates.io `pubtime` is documented as optional.
5. Lockfiles: only `uv.lock` (`upload-time`) and `composer.lock` (`published-time`, `time`) carry dates (observed in real files). npm, yarn, bun, Gemfile, Cargo and go.sum carry none.
6. Private registries: mostly "not documented". Only AWS CodeArtifact (npm `time`) and Artifactory PyPI (Simple JSON, opt-in) are documented as returning dates.
7. Native features already exist: npm `min-release-age`, pnpm `minimumReleaseAge`, uv `exclude-newer` and cooldowns, Bundler `cooldown`, Composer cooldown policy. Only their docs were read.

## Main table

| Registry (managers) | Endpoint | Field | Granularity | Size / time (measured, large pkg) | Rate limit (documented) | Lockfile has date? |
|---|---|---|---|---|---|---|
| npm (npm, pnpm, yarn, bun) | `GET registry.npmjs.org/<pkg>` (full) | `time["<ver>"]`, ISO 8601 UTC with ms (`2012-10-01T15:35:41.062Z`) | per package, all versions | `typescript` 2.04 MB gz / 16.0 MB raw, 0.41 s. `@types/node` 1.43 MB gz / 11.2 MB raw, 0.27 s | not found | no (npm, yarn, bun samples); pnpm unconfirmed |
| PyPI (pip, uv) | `GET pypi.org/simple/<pkg>/` with `Accept: application/vnd.pypi.simple.v1+json` | `files[].upload-time`, `yyyy-mm-ddThh:mm:ss.ffffffZ` UTC | per package, all files; per FILE not per version | `boto3` 559 KB gz / 2.26 MB raw, 0.35 s | "no rate limiting of PyPI APIs at the edge" | `uv.lock`: yes (`upload-time`); pip has no lockfile |
| PyPI alt | `GET pypi.org/pypi/<pkg>/<ver>/json` | `urls[].upload_time_iso_8601` | per version | 3.4 KB gz, 0.14 s | same | same |
| RubyGems (gem, bundler) | `GET rubygems.org/api/v1/versions/<gem>.json` | `created_at` (ms, UTC). Do not use `built_at` | per package, all versions | `rails` 58.8 KB gz / 476 KB raw, 0.09 s | 10 req/s API, 15 req/s dependency API | no (`Gemfile.lock`) |
| RubyGems alt | `GET index.rubygems.org/info/<gem>` (compact index, what Bundler fetches) | `created_at:` in the requirements chunk, second precision | per package | `rails` 187 KB (served uncompressed), 0.12 s | 15 req/s | no |
| crates.io (cargo) | `GET index.crates.io/<se>/<rd>/<crate>` (sparse index, JSON lines) | `pubtime`, `YYYY-MM-DDTHH:MM:SSZ` | per crate, all versions | `serde` 165 KB (317 versions, 317 with `pubtime`), 1.41 s. `libc` 82 KB, 1.18 s | sparse index: not found. API: max 1 req/s | no (`Cargo.lock`) |
| crates.io alt | `GET crates.io/api/v1/crates/<crate>/versions` | `versions[].created_at`, microseconds | per crate | `serde` 57.9 KB gz / 439 KB raw, 0.81 s | max 1 req/s, User-Agent required (secondary) | no |
| Go proxy (go) | `GET proxy.golang.org/<module>/@v/<ver>.info` | `Time`, RFC 3339 UTC, **commit time** | per VERSION. `@v/list` has no dates | 190 B, 0.78 s each | not found | no (`go.sum`) |
| Packagist (Composer) | `GET repo.packagist.org/p2/<vendor>/<pkg>.json` | `published-time` (Packagist's time) and `time` (author's time), `+00:00` | per package, all versions, minified | `symfony/console` 48.5 KB gz / 385 KB raw, 1.25 s | none stated; asks for a User-Agent with contact e-mail | `composer.lock`: yes (`published-time`, `time`) |

## Per-registry details

### npm
- Sample (measured): `curl https://registry.npmjs.org/typescript | jq .time` gives `{"created":"2012-10-01T15:35:39.553Z","modified":"2026-12-09T08:16:53.282Z","0.8.0":"2012-10-01T15:35:41.062Z", ... "7.2.0-dev.20261209.1":"2026-12-09T08:16:52.987Z"}`. 3909 versions, 3914 `time` keys (versions + `created` + `modified`).
- Abbreviated metadata (`Accept: application/vnd.npm.install-v1+json`), measured: top-level keys are `dist-tags`, `modified`, `name`, `versions`. No `time` object (0 matches). Per-version keys: bin, dependencies, devDependencies, dist, engines, hasInstallScript, name, optionalDependencies, version. Barely smaller than full for `@types/node`. So abbreviated does not help.
- Per-version document `GET /typescript/5.4.5` (measured, 1.8 KB gz): no `time` key.
- Search endpoint `GET /-/v1/search?text=...` returns `package.date`, but only for the latest version (measured). Not usable for exact versions.
- Cost (measured, median of 3 runs, gz / raw bytes, seconds): `typescript` full 2,044,068 / 16,037,585, 0.41. `typescript` abbreviated 1,713,811 / 8,827,971, 0.29. `@types/node` full 1,429,695 / 11,226,587, 0.27. `@types/node` abbreviated 1,113,342 / 2,343,030, 0.22. `is-number` (small) full 8,673 / 36,183, 0.09. `is-number` abbreviated 4,031 / 9,995, 0.09. Responses carry `cache-control: public, max-age=300` and an ETag; an `If-None-Match` request returned 304 with 0 bytes (measured).
- Does the date change? Policy: "Registry data is immutable, meaning once published, a package cannot change... no other package can ever be published with that name at that version. This is true even if that package is unpublished." https://docs.npmjs.com/policies/unpublish
- Unpublished versions: the policy page allows unpublish within 72 hours or under later conditions. What `time` shows for an unpublished version: **not confirmed**.
- Doc for the field: "`time`: an object mapping versions to the time published, along with `created` and `modified` timestamps". Official npm registry repo, docs/responses/package-metadata.md: https://raw.githubusercontent.com/npm/registry/main/docs/responses/package-metadata.md
- Rate limits: not found in docs.npmjs.com policies or the registry repo.
- Lockfile: the `package-lock.json` docs list `resolved` and `integrity` and no time field (https://docs.npmjs.com/cli/v11/configuring-npm/package-lock-json). Sample `package-lock.json` (npm CLI repo), `yarn.lock` (yarn berry repo) and `bun.lock` (bun repo) had no `time` / `publishedAt` keys (grep, 2026-12-09). pnpm's own `pnpm-lock.yaml` had none either; whether pnpm writes `time` in time-based resolution mode is **unconfirmed**.
- Native gating, for reference: npm config `min-release-age` ("only versions that were available more than the given number of days ago will be installed") https://docs.npmjs.com/cli/v11/using-npm/config . A write-up says pnpm's `minimumReleaseAge` needs full metadata because abbreviated has no timestamps **(secondary)**: https://socket.dev/blog/pnpm-10-16-adds-new-setting-for-delayed-dependency-updates

### PyPI
- Simple JSON (measured): `{"meta":{"api-version":"1.4","_last-serial":...},"files":[{"filename":"boto3-0.0.1-py2.py3-none-any.whl","upload-time":"2014-11-11T20:30:49.562183Z","yanked":false,"size":45469}],"versions":[...],"name":"boto3","project-status":...}`. All 4344 files of `boto3` had `upload-time`. Format from PEP 700: "`upload-time`: This field is optional. If present, it MUST contain a valid ISO 8601 date/time string, in the format yyyy-mm-ddThh:mm:ss.ffffffZ ... the upload time MUST use the UTC timezone." https://peps.python.org/pep-0700/
- A version has several files (wheels, sdist) with different times; "version date" has to be defined (for example the earliest file).
- Legacy JSON `GET /pypi/<pkg>/json` (measured): `releases[<ver>][].upload_time` (no timezone), `upload_time_iso_8601` (`2023-12-13T20:58:40.639483Z`), `yanked`. The `releases` key is deprecated: "projects should shift to using the Index API" https://docs.pypi.org/api/json/ . Per-version `GET /pypi/<pkg>/<ver>/json` has no `releases` key but has `urls[]` with the same time fields (measured).
- Cost (measured, median, gz / raw bytes, s): `boto3` JSON 722,680 / 3,360,157, 0.33. `boto3` Simple 558,559 / 2,258,970, 0.35. `boto3` per-version 3,440 / 8,764, 0.14. `six` (small) JSON 9,567 / 40,256, 0.15. `six` Simple 6,557 / 24,040, 0.14. 25 popular packages: JSON mean 209 KB gz, 5.2 s sequential; Simple mean 153 KB gz, 5.0 s sequential.
- Date stability and yank: yanked files stay in the index with their `upload-time` (measured: `pip-20.0` wheel and sdist, `yanked: true`, `upload-time` `2020-01-21T11:42:56.407994Z`). Yank semantics: PEP 592 https://peps.python.org/pep-0592/ . An explicit statement that `upload-time` never changes: **not found**. File-name reuse after deletion: not confirmed (pypi.org/help does not render for `curl`).
- Rate limits: "Due to the heavy caching and CDN use, there is currently no rate limiting of PyPI APIs at the edge. The XML-RPC API may be rate limited..." and a suggestion to use an own mirror for heavy use. https://docs.pypi.org/api/ . JSON/RSS/Index responses carry an ETag.
- Lockfile: `uv.lock` records `upload-time` on each sdist and wheel, for example `sdist = { url = ..., hash = ..., size = 27697, upload-time = "2..." }` (observed in a real `uv.lock` served by sources.debian.org **(secondary, a sample file, not uv's docs)**: https://sources.debian.org/src/git-repo-updater/0.5.2-1/uv.lock ). No official uv page describing the lockfile field was found.
- Native gating: uv `--exclude-newer`: "The package index must support the upload-time field as specified in PEP 700... PyPI provides upload-time for all packages." https://docs.astral.sh/uv/concepts/resolution/

### RubyGems
- Per-package JSON (measured, rails): 523 versions, e.g. `{"number":"8.1.4.1","created_at":"2026-11-04T02:47:52.512Z","built_at":"1980-01-02T00:00:00.000Z",...}`. `built_at` is a reproducible-build constant (1980-01-02) in this record, so it is not the publication time. Per-version `GET /api/v2/rubygems/rails/versions/7.1.0.json` gives `created_at` `2023-10-05T08:09:44.611Z` and a `yanked` key (measured).
- Compact index (measured): `https://index.rubygems.org/info/rails` has one line per version; all 523 lines end with `created_at:2026-11-04T02:47:52Z` in the requirements chunk (no milliseconds). Doc: "The created_at key was added in version 2 of the format... rubygems.org serves version 2." https://guides.rubygems.org/rubygems-org-compact-index-api/
- Cost (measured, median, gz / raw bytes, s): `rails` versions JSON 58,845 / 476,448, 0.09. `rack` 21,905 / 199,126, 0.07. `racc` 5,425 / 33,521, 0.07. v2 per-version 892 / 2,568, 0.06. Compact index `rails` 187,299 (identity), 0.12. A few first runs were slow (0.6 to 1.3 s), probably cache fill.
- Yank: "When a version is yanked, the info file is recalculated. The file will never list a version as yanked. It will only be excluded from the file." (compact index doc above). `gem yank` "will remove your gem from being available with gem install... This also removes the gem file". https://guides.rubygems.org/removing-a-published-gem/ . So a yanked version has no date source.
- Rate limits: "API and website: 10 requests per second. Dependency API: 15 requests per second." https://guides.rubygems.org/rubygems-org-rate-limits/
- Lockfile: `Gemfile.lock` has no date (Rails' own `Gemfile.lock` sample: versions and checksums only). Official format page not located.
- Native gating: Bundler `cooldown`: "Cooldown filtering depends on the gem server providing a per-version created_at timestamp in the v2 compact-index format. Versions without that metadata are treated as outside the cooldown window". https://guides.rubygems.org/cooldown/

### crates.io
- Sparse index sample (measured): `{"name":"serde","vers":"1.0.230",...,"yanked":false,"rust_version":"1.71","pubtime":"2026-12-08T22:29:31Z"}`; oldest `0.0.0` has `pubtime` `2014-12-05T20:20:39Z`. Counts of lines with `pubtime`: `serde` 317/317, `libc` 209/209, `rand` 96/96, `tokio` 201/201, `time` 135/135.
- Doc (Cargo book, registry index): "The publish time of this package version (optional)... This should be the original publish time and not changed on any status changes, like `yanked`." and "The JSON objects should not be modified after they are added except for the yanked field". https://doc.rust-lang.org/cargo/reference/registry-index.html
- Web API `GET /api/v1/crates/<crate>/versions` gives `created_at` and `updated_at` per version (measured); `GET /api/v1/crates/serde/1.0.200` gives one version (944 B gz, 0.31 to 1.0 s).
- Cost (measured, median, bytes, s): sparse `serde` 165,482 (no compression applied), 1.41. `libc` 82,389, 1.18. `itoa` (small) 9,919, 0.84. API versions `serde` 57,894 gz / 439,038 raw, 0.81.
- Yank: Cargo book on `cargo yank`: "This command does not delete any data"; publishing: "The version can never be overwritten, and the code cannot be deleted." https://doc.rust-lang.org/cargo/commands/cargo-yank.html , https://doc.rust-lang.org/cargo/reference/publishing.html
- Rate limit / policy: "a maximum of 1 request per second" for the API, User-Agent required, contact info recommended; bulk users are pointed to the index repository and database dump. Source is the RFC text https://rust-lang.github.io/rfcs/3463-crates-io-policy-update.html **(secondary: an RFC; current status of the live data-access page not confirmed, crates.io/policies is a JS page and did not render)**. A limit for the sparse index CDN: not found.
- Lockfile: `Cargo.lock` has name, version, source, checksum, dependencies (sample from ripgrep). No date.

### Go
- Sample (measured): `GET https://proxy.golang.org/golang.org/x/sys/@v/v0.20.0.info` gives `{"Version":"v0.20.0","Time":"2024-05-03T20:28:26Z","Origin":{"VCS":"git","URL":"https://go.googlesource.com/sys","Ref":"refs/tags/v0.20.0","Hash":"7d69d9..."}}`. `@v/list` returns plain version names only (51 lines, 399 B, no dates). `@v/list?updates` is rejected ("query parameters not allowed").
- Doc: `type Info struct { Version string; Time time.Time // commit time }` https://go.dev/ref/mod#goproxy-protocol . "version lists and version metadata returned for .info requests are not authenticated and may change over time."
- Time of first caching by the proxy: only in the feed `https://index.golang.org/index` (`{"Path","Version","Timestamp"}` per line, "the time it was first cached by proxy.golang.org"), paged with `since` and `limit` (max 2000), not queryable by module (measured; `index?limit=2` returns 2019 entries). https://proxy.golang.org/
- Cost (measured, median): `.info` 190 B (x/sys) and 50 B (`pkg/errors`), 0.78 s each. A tree of N modules costs N requests.
- Removal: "We do not accept requests to remove cached modules or versions" (same page). Retracted versions stay listed, marked in the module's go.mod (https://go.dev/ref/mod#go-mod-file-retract).
- Rate limit: not found.
- `GOPRIVATE` direct fetch: the go command derives `Time` from the repository revision (pseudo-version rule "a timestamp (yyyymmddhhmmss), which is the UTC time the revision was committed" https://go.dev/ref/mod#pseudo-versions ).
- Lockfile: `go.sum` lines are `module version hash` only (sample from the Caddy repo). No date.

### Packagist
- Sample (measured, `symfony/console`, 798 versions): `{"version":"v8.2.0","time":"2026-11-24T16:01:15+00:00","published-time":"2026-11-28T12:13:07+00:00"}`. The response says `"minified":"composer/2.0"`: entries omit keys unchanged from the previous entry, so `time` was literally absent in 100 of 798 entries and `published-time` in 5 (the oldest, for example `2.0.4` from 2011). Expand before use.
- Docs: "`time`: [release datetime, as set by the package author]", "`published-time`: [datetime the version was published on packagist.org, not influenced by the package author]". https://packagist.org/apidoc
- Cost (measured, median, gz / raw bytes, s): `symfony/console` p2 48,506 / 385,515, 1.25. `psr/log` (small) 1,390 / 6,918, 0.82. `packages/<pkg>.json` API 63,107 gz / 1.39 MB raw, 1.35 (cached 12 h per the apidoc). Dev versions are a separate file `~dev.json`.
- Rate limit: none stated. The apidoc asks: "Send a User-Agent header with all your requests including mailto=you@example.com so we can reach out to you"; `If-Modified-Since` is supported. **Conflict with the privacy rule**: a contact address must not be sent.
- Date change / removal: not documented.
- Lockfile: a real `composer.lock` (Composer's own repo, 30 packages) carries both `time` and `published-time` per package (measured; first package `published-time` `2026-10-29T14:45:12+00:00`).
- Native gating: Composer cooldown "is measured from the publication time reported by the package repository (`published-time`...)... Composer repositories must provide it for every version... otherwise the command errors out"; `require-published-time: false` falls back to the author's `time` ("the protection is weaker"). https://getcomposer.org/doc/06-config.md#cooldown , https://getcomposer.org/doc/05-repositories.md#require-published-time

### Third-party index (extra, not asked): deps.dev
`GET https://api.deps.dev/v3/systems/<npm|pypi|cargo|go|rubygems>/packages/<name>` lists all versions with `publishedAt` (second precision, UTC). Measured for `typescript`: 3909 versions in 38 KB gz, 0.21 s (vs 2.0 MB from npm), newest version present (published 08:16:52Z the same day). Per-version `.../versions/<v>` is 426 B. The Go value equals the commit `Time` (same limitation). It is a service operated by Google **(secondary)**; every dependency name would be sent to a third party. Rate limit: not found at https://docs.deps.dev/api/ (only a Terms link).

## Private and alternative registries

| Registry | Returns publication times? | Source / note |
|---|---|---|
| Verdaccio (npm) | yes, partly | Copies `modified` and `time` into the abbreviated response as a special case for pnpm; added in the 5.x line **(secondary: release notes / issue tracker, not a docs page)**: https://newreleases.io/project/npm/verdaccio/release/5.15.0 , https://github.com/cnpm/cnpmcore/issues/609 . First stable release shipping it: not confirmed |
| JFrog Artifactory, npm remote/virtual | not documented | No page found describing the packument `time`. The npm page only mentions a client-side 24-hour "immaturity policy": https://docs.jfrog.com/artifactory/docs/npm-repositories |
| JFrog Artifactory, PyPI remote/virtual | yes, opt-in | `upload-time` only through the Simple JSON API, which is "not enabled by default"; without it "clients will receive HTML responses which do not contain upload-time metadata". Versions named by JFrog: 7.132.x+ / 7.133.x / SaaS 7.139.1 (the two pages disagree). https://jfrog.com/help/r/artifactory-enabling-time-based-package-filtering-for-pypi-repositories , https://jfrog.com/help/r/artifactory-how-to-support-upload-date-based-package-filtering-for-uv-and-pip-artifactory-7-132-x (read via search summaries; the pages are JS-rendered) |
| GitHub Packages (npm) | no (as of the 2021 notice) | "Packages: time has been dropped from npm package metadata responses" (2021-03-05). Current status not confirmed: https://github.blog/changelog/2021-03-05-packages-time-has-been-dropped-from-npm-package-metadata-responses/ |
| AWS CodeArtifact | yes (npm, PyPI, Maven) with caveats | npm: "returns the original npmjs.org publish timestamp for every version in the npm packument `time` field". `publishedTime` from `describe-package-version` must NOT be used (falls back to ingestion time). PyPI: `upload-time` via Simple JSON, may be absent for legacy-ingested files (search summary). https://docs.aws.amazon.com/codeartifact/latest/ug/package-version-age-gating.html |
| Google Artifact Registry | not documented | Only API reference found; nothing on the packument `time` or PyPI `upload-time` |
| Sonatype Nexus | not documented | Release notes 3.96.0 mention abbreviated npm metadata without saying if `time` is kept: https://help.sonatype.com/en/sonatype-nexus-repository-3-96-0-release-notes.html |
| devpi | not documented | No PEP 700 / `upload-time` mention found |
| Gemfury | not documented | Nothing found |
| Athens (Go proxy) | yes (same shape) | Download protocol example `.info` returns `Time` (RFC 3339): https://docs.gomods.io/intro/protocol/ . Meaning of the value (commit time vs ingest time): not documented |
| GOPRIVATE direct fetch | yes, commit time | The go command derives `Time` from the VCS revision (see Go section) |
| Private Packagist / Satis | Satis: no. Private Packagist: not documented | Composer docs: "repositories that cannot provide publication times, such as Satis-generated ones", fallback to author `time`. https://getcomposer.org/doc/05-repositories.md#require-published-time |

## UNCONFIRMED / NOT AVAILABLE

- npm: what `time` contains for an unpublished version; any documented rate limit; whether pnpm writes publication times into `pnpm-lock.yaml`.
- npm: no per-version date endpoint and no dates in abbreviated metadata (measured; a property of the registry, not an omission of this report).
- PyPI: no official statement that `upload-time` is immutable; file-name reuse policy not read; official uv docs for the `upload-time` lockfile field not found (only a sample file).
- RubyGems: official `Gemfile.lock` format page not located; yanked versions have no date source at all.
- crates.io: rate limit for the sparse index not found; the 1 req/s figure comes from an RFC text (secondary) and applies to the API; `pubtime` is "optional" and crates beyond the five checked may lack it. The live data-access page did not render for curl.
- Go: `Time` is commit time, not publication time; rate limit not found; no per-module "first cached" time.
- Packagist: stability of `published-time` and the effect of deleting a package are not documented; a contact e-mail in the User-Agent is requested (must not be sent).
- Private registries marked "not documented" above (Artifactory npm, Google Artifact Registry, Nexus, devpi, Gemfury, Private Packagist). GitHub Packages behaviour after 2021 not checked.
- Timings come from one network location and warm CDN caches; first requests showed occasional 0.6 to 1.3 s outliers (RubyGems, crates API).
- The npm sample is 25 popular packages (skewed large); real trees contain many small leaf packages, so the 300-package byte figure is a range, not a point estimate.
