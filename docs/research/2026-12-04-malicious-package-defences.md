# Defences against malicious / compromised packages: landscape, 2026-12-04

Collected 2026-12-04 by web research (page fetches same day). Facts only. "unconfirmed" = page could not be read or did not say. Many figures come from vendor blogs (marked V) or secondary aggregators (marked S); primary = registry / project pages (marked P).

---
## A. Data feeds of malicious packages

### A1. OSV.dev `MAL-` records and OpenSSF `ossf/malicious-packages`
- What: repo of malicious-package reports in OSV JSON, IDs `MAL-YYYY-N`, path `osv/malicious/<ecosystem>/<pkg>/MAL-*.json`. Scope: "any package in an ecosystem supported by the OSV schema". https://github.com/ossf/malicious-packages (P, read 2026-12-04)
- Run by: OpenSSF (Securing Critical Projects / Malicious Packages WG); OSV.dev aggregates it.
- Entry routes (CONTRIBUTING, P): individual PRs; bulk-import PRs (issue first); automated ingestion from producers' S3/GCS buckets (producer must have low false-positive rate, contact email, frequent reports). Records from several sources for one package are merged. https://github.com/ossf/malicious-packages/blob/main/CONTRIBUTING.md
- Named reporters in the README/CONTRIBUTING: none found. From a vendor analysis of an npm OSV dump of 2026-10-19 (V, https://safeguard.sh/resources/blog/who-reports-malicious-npm-packages-in-osv-by-source): 222,536 npm MAL records; sources: amazon-inspector 153,528 (69%), ghsa-malware 28,403, ossf-package-analysis 5,291, google-open-source-security 1,921, one vendor 142; 20% name no source. ReversingLabs says it contributes its malicious-package lists to the OpenSSF DB (https://secure.software). Config naming ingest sources (`config/config.yaml`) not read.
- Ecosystems and volumes (stats file `https://ossf.github.io/malicious-packages/stats/all.json`, "Last updated 2026-12-04T00:59Z"; my hand-summed totals, approximate): npm ~225,000; PyPI ~12,100; RubyGems ~4,360 (2,540 of them in 2026-07); NuGet ~786; crates.io ~26; Go ~20; Maven 2; Packagist 1 (one record, 2026-05); VSCode 4; Open VSX 17; Git 1.
  - Recent months: npm 1,774 in 2026-11; PyPI 145; RubyGems 25; crates.io 5; NuGet 4. Per-year 2026 to 23 Oct (S, safeguard.sh ecosystem post, listing dated 2026-10-23): npm 13,031 (72.5%), RubyGems 3,369, PyPI 1,520, NuGet 22, crates 18, Go 10, Open VSX 4, Packagist 1.
- Delay: no measured latency published. Ingestion "executed regularly (TBC)" (CONTRIBUTING). OpenSSF blog 2026-05-20 (Cloudsmith author, P-ish) claims "most [malicious packages] get classified by OSV.dev within the first 3 days" and "most in the first 24 hours", with no source. https://openssf.org/blog/2026/05/20/detecting-malicious-packages-using-the-osv-api/
- Access: repo licence Apache-2.0 (OSV data page lists it so; the LICENSE file itself not opened). Bulk: `gs://osv-vulnerabilities/all.zip` and per-ecosystem `<ECOSYSTEM>/all.zip` (https://storage.googleapis.com/osv-vulnerabilities/PyPI/all.zip), incremental `modified_id.csv`. Query: `POST https://api.osv.dev/v1/query` (package+version) and `/v1/querybatch`; MAL- filter is client-side (`id` startswith `MAL-`). https://google.github.io/osv.dev/data/ . Consumers: osv-scanner, osv-scanner GitHub Action, deps.dev(?), rubygems.org (hourly OSV refresh, 2026-10-15).
- Known gaps: false positives are moved to `osv/withdrawn/`, "support for handling false positives is TBC"; borderline spam/typosquats/empty packages included. Packagist (1 record) and RubyGems (see above) are thin/bursty; Go and crates.io tiny even in cross-ecosystem campaigns (S). Reason for thin Packagist/RubyGems coverage: unconfirmed (no source states one). Observation: Packagist routes malware via its own Aikido-fed feed (A3), and rubygems.org takes its warnings from OSV rather than writing its own.

### A2. GitHub Advisory Database, `type: malware`
- Types: GitHub-reviewed, unreviewed, malware. Malware advisories are "published automatically" from the npm security team and the OpenSSF Malicious Packages repo; no fix versions. https://docs.github.com/en/code-security/security-advisories/working-with-global-security-advisories-from-the-github-advisory-database/about-the-github-advisory-database (P)
- Ecosystems with malware advisories: not stated in docs. Sources suggest npm-dominated (npm security team) plus whatever OpenSSF carries. REST `ecosystem` enum: rubygems, npm, pip, maven, nuget, composer, go, rust, erlang, actions, pub, other, swift. Whether `composer` has malware entries: unconfirmed.
- API: `GET /advisories?type=malware&ecosystem=...&affects=pkg@ver` (up to 1000 packages), cursor pagination, `per_page` max 100; default responses EXCLUDE malware. Docs name 429 but give no numeric rate limits and do not say whether auth is required; API version header `2026-03-10`. https://docs.github.com/en/rest/security-advisories/global-advisories
- Licence: CC-BY 4.0 (repo README). Bulk git mirror `github/advisory-database` has `advisories/github-reviewed` and `advisories/unreviewed` only; no `malware` directory seen (so malware not available via the git mirror; unconfirmed whether subdirs hide any).
- Delay: not published. Dependabot malware alerts exist "when malware alerts are enabled".

### A3. Registry-side
- **npm** (P, https://docs.npmjs.com/reporting-malware-in-an-npm-package, edited 2025-06-09): confirm report, remove package, publish a "security placeholder" package, publish advisory, may ban account. No machine-readable removal list documented. Advisories feed GHSA malware (A2).
- **PyPI** (P): report via web button ("Report project as malware") or beta malware-reporting API (Observers, Google-Form access); reviewed by admins, outcome usually "within a couple of business days" (2024-03-06 post, stated expectation). Quarantine (LifecycleStatus, in use since Aug 2024; release-level quarantine now in docs): quarantined project/release cannot be installed, excluded from search and index APIs. ~140 quarantined Aug-Dec 2024, 1 restored (2024-12-30 post). No machine-readable list of removed/quarantined projects found; an Observer-only list API was considered and not built. 2025 stat via S: ">2,000 malware reports, 66% handled within four hours and 92% within 24 hours" (PyPI 2025 year-in-review as cited by safeguard.sh; PyPI post itself not read). 2026: stricter sdist/wheel upload checks (2026-11-18), uploads rejected >14 days after first upload (2026-07-22), provenance UI (2026-11-06). https://docs.pypi.org/about/security-and-internals/ , https://blog.pypi.org/posts/2024-12-30-quarantine/
- **RubyGems** (P, https://blog.rubygems.org): since 2026-10-15 rubygems.org shows security warnings fed from OSV (hourly), labels MAL- versions as malware; next step "advisory data in the Compact Index" (not yet; `gem/bundle install` unchanged). Data dumps (weekly sanitized Postgres) contain no malware list. Own removal feed: none found.
- **Packagist** (P, https://blog.packagist.com/an-update-on-composer-packagist-supply-chain-security/, https://packagist.org/apidoc): since 2026-03 imports Aikido malware detections; flags shown in UI and included in Composer package metadata; Composer 2.10 policy framework `policy.malware.block/ignore`; Private Packagist returns HTTP 410 for flagged dists (2026-06-02); Composer 2.11 (2026-10-29) cooldown policy. Apidoc "Malware feed format" is an INBOUND format for third-party providers (JSON array: package_name, version constraint, reason, url; schema `https://packagist.org/schema/malware-feed.json`), not a public endpoint. Per-package page `.../filter-lists/malware/` exists (not fetched). Deletion feed `metadata/changes.json?since=` keeps 24h only; malware removal after manual review "can take hours". Security Advisories API (`/api/security-advisories/`) did not show malware (inference). Transparency log requires login.
- **crates.io** (P): since 2026-02-13, a RustSec advisory is always published when a crate is removed for malware; RSS https://rustsec.org/feed.xml; OSV export on `osv` branch of rustsec/advisory-db (CC0 per OSV page). Removal fast: arrayref incident 2026-08-20 deleted within ~86-107 min of report. https://blog.rust-lang.org/2026/02/13/crates.io-malicious-crate-update/ . Whether advisories carry a machine tag for "malicious": unconfirmed.
- **Go**: no malware list or malware-removal process found. Authors retract versions via `retract` in go.mod; pkgsite removal request hides docs only; module proxy/sumdb keep cached copies. https://pkg.go.dev/about . vuln.go.dev malware content: unconfirmed.

### A4. Vendor feeds
| Vendor | What / ecosystems | Free machine-readable feed? | Terms for OSS-tool use |
|---|---|---|---|
| Aikido Intel + Safe Chain | Intel: 195.1K malware entries, 8.1M packages; filter lists npm, PyPI, Packagist, Ruby, NuGet, Maven, Rust, Go, C++, Dart, Elixir, Swift (https://intel.aikido.dev, 2026-12-04). Safe Chain consumes only npm+PyPI files | Static JSON files on `https://malware-list.aikido.dev/`: `malware_predictions.json` (npm), `malware_pypi.json`, `releases/npm.json`, `releases/pypi.json` (safe-chain README); mirror configurable | Intel site says "openly available and commercially licensed"; full DB via commercial API (book a demo). Licence/rate limit of the JSON files: unconfirmed. Feeds Packagist's malware flags (A3) |
| Socket | Own AI+human-reviewed verdicts; sfw-free covers npm/yarn/pnpm, pip/uv, cargo (release notes also mention rubygems v1.15.0, Go fix; Free coverage beyond README unconfirmed) | No bulk feed; per-request "Socket's security API" via sfw; free sfw "not rate-limited except abuse", no numbers | sfw-free licence PolyForm Shield 1.0.0 (source-available, no competing products); telemetry always on. API quota docs: units/hour per token, 429; free-plan numbers unconfirmed |
| Datadog `malicious-software-packages-dataset` | 29,847 packages "and counting"; npm, PyPI, IDE extensions, AI Skills; human-triaged; `manifest.json` per ecosystem (null = all versions malicious; list = compromised versions) | Yes, git repo | Apache-2.0; samples are `infected`-password zips; "regularly" updated, no cadence; not accepting contributions; selection bias (found mostly by GuardDog) |
| Phylum (now Veracode?) | CLI GPL-3.0 is a client for Phylum API | None found; registration required | unconfirmed (phylum.io redirects to veracode.com, not followed) |
| Snyk | security.snyk.io shows "Malicious Package" entries (npm, pip examples 2026-07-27) | No free API/bulk found | ToS (2026-09-18) s.2(e) bars copying/distributing the Services; treat redistribution as not permitted (unconfirmed for DB site) |
| Sonatype | OSS Index now part of Sonatype Guide; Free plan "up to 500 credits", API + MCP, Bearer token | API yes, credit-limited; malware inclusion unconfirmed | Terms not read |
| JFrog | research.jfrog.com lists malicious packages in JFrog Catalog | None found | unconfirmed |
| ReversingLabs Spectra Assure Community | npm 5.7M+, PyPI 900k+, RubyGems 240k+, NuGet 800k+, Maven 700k+; MCP, VS Code | Free account gives "APIs and developer tools" (limits unconfirmed); malicious lists contributed to OpenSSF DB | Terms not read |
| Checkmarx | `Checkmarx/malicious-package-feed` URL 404 | none confirmed | - |
| StepSecurity | Compromised-package list proprietary (SOC), reachable only via hosted Secure Registry | No public export found (API unconfirmed) | harden-runner/dev-machine-guard Apache-2.0 |
| Safety (pyupio) | PyPI; CLI MIT; free plan single user "not recommended for commercial"; paid DB has "3x more ... malicious packages" | safety-db (PyPI vulns, monthly) CC BY-NC-SA 4.0; no malware list | commercial use needs licence |
| Endor Labs | Commercial Malicious Package Detection (Threat Center, Package Firewall); free OSS Risk Explorer (unread) | none found | unconfirmed |
| Semgrep Supply Chain | Malicious-dependency findings (critical) in platform; ingests GHSA, OSV | none | platform feature |
| OpenSSF Package Analysis | gVisor sandbox dynamic analysis; behaviour data, not verdicts; pypi named, others unconfirmed; rel-38 (May, year not shown, probably 2026) | Public BigQuery `ossf-malware-analysis.packages.analysis` (freshness unconfirmed) | code Apache-2.0; dataset licence not stated |
| deps.dev API v3 | GO, RUBYGEMS, NPM, CARGO, MAVEN, PYPI, NUGET (no Packagist); advisories via OSV keys | Free JSON/gRPC, no key shown | Google API ToS; caching permitted; data CC-BY 4.0 (from summarised text). No explicit malware field; whether MAL- appear in `advisoryKeys`: unconfirmed |

### A5. Aggregators / comparisons (2025-2026)
- No head-to-head coverage-overlap or time-to-detection study across OSV, GHSA and vendor feeds was found.
- Partial data (S, safeguard.sh, Oct 2026): OSV logged 192,730 npm-dominated (99.3% npm) reports in 2025; one unnamed vendor counted ">454,600" new malicious packages in 2025 (factor >2 difference, unreconciled); for Shai-Hulud second wave the vendor listed 49 packages vs researcher counts of 600-800+. Within OSV npm MAL records only 4.6% (10,290) have more than one source.
- Detection speed claims (V/S, TuxCare 2026-08): Socket flagged jscrambler release 6 min after publication; TrapDoor packages "averaged under six minutes from publication to detection".
- The owner's own measurement (OSV knew 42% of catalogue entries) is consistent with thin Packagist/RubyGems records above.

---
## B. Defences that do not depend on a list

### B1. Cooldowns / minimum release age
Sources: https://cooldowns.dev/ (updated 2026-11-16), https://sublimecoding.com/blog/dependency-cooldowns-every-package-manager (2026-12-01, table as of 2026-11-27), gist https://gist.github.com/eapotapov/ae8c5eebf05776918f46a3f61c56cd43 (2026-03-30, partly stale). All secondary/community; official docs not individually verified.

| Tool | Option / file | Unit | Introduced | Default |
|---|---|---|---|---|
| npm | `min-release-age` (.npmrc, env NPM_CONFIG_MIN_RELEASE_AGE); `min-release-age-exclude[]` | days | 11.10.0 (2026-02-11); exclude 11.17.0 | off |
| pnpm | `minimumReleaseAge` (pnpm-workspace.yaml; `minimum-release-age` in .npmrc v10); `minimumReleaseAgeExclude` | minutes | 10.16.0 | v10: 0; v11+: 1440 (1 day) |
| Yarn | `npmMinimalAgeGate` (.yarnrc.yml); `npmPreapprovedPackages` | duration string ("3d") | 4.10.0 (cooldowns.dev verbatim; its summary says 4.15) | 1d since 4.15.0 |
| Bun | `[install] minimumReleaseAge`, `minimumReleaseAgeExcludes` (bunfig.toml) | seconds | 1.3 | off |
| Deno | `minimumDependencyAge` / `--minimum-dependency-age`; also reads `min-release-age` since 2.8 | ISO8601/minutes/timestamp | 2.6 | 24h since 2.9 |
| uv | `exclude-newer` (uv.toml/[tool.uv], env UV_EXCLUDE_NEWER), `exclude-newer-package` | timestamp or duration ("3 days") | relative durations 0.9.17; per-index 0.11.5 | off |
| pip | `--uploaded-prior-to`, env PIP_UPLOADED_PRIOR_TO | ISO8601 (P3D) | flag 26.0; P3D 26.1 (Apr 2026) | off |
| Bundler | `bundle config cooldown N`, `--cooldown`, Gemfile `cooldown: N` | days | 4.0.13 (2026-06-03) | off |
| Cargo | `[registry] global-min-publish-age` | "3 days" etc. | Rust 1.100 (2026-11-12) | "0" (off); `cargo install` ignores it; entries without pubtime not held back |
| Composer | `policy.cooldown.period` | duration / seconds | 2.11 (2026-10-29, Packagist blog) | none (summary-level source) |
| Go | none | - | - | - |
| Dependabot | `cooldown` in dependabot.yml (default-days, semver-*-days, include/exclude) | days | n/s | 3 days since 2026-07-14, version updates only; security updates exempt (sublime) |
| Renovate | `minimumReleaseAge` | "3 days" | n/s | off (sublime); cooldowns.dev summary claims 3 days for npm via best-practices preset (unverified) |
Safe Chain (A4) also applies a 48h default (README; Aikido blog says 24h, conflict). StepSecurity Secure Registry: 2-day default (0-30). Socket enterprise registry mode has a cooldown policy. Unit conflicts: npm days, pnpm minutes, Bun seconds.
- Effectiveness data: no source gives "% removed within 24h/72h/7d" for 2026. Closest: cooldowns.dev citing Yossarian: of ten major attacks, eight had exploitation windows <1 week, all but one <2 weeks; page's "80-90% exposure reduction" unsourced. Unit 42 (V, 2026-07-15) says most malicious packages are identified and removed within 24-72h, no figure. PyPI 2025: 66% of >2,000 reports handled within 4h, 92% within 24h (S). Incident windows: axios ~2-3h; Nx 4-5h (2025); LiteLLM detected 10:39 UTC, quarantined 13:38 UTC; arrayref (crates) ~86 min after report; Bitwarden CLI ~1.5h; ChainDrop unpublish began ~1h, spread ~4h. Counter-examples (S, 2025): RubyGems stealers 3-8 days; crates.io typosquats ~122 days; sublime warns a 3-week-long compromise passes a 7-day cooldown. Unread follow-up: safeguard.sh post `/resources/blog/npm-takedown-sla-shai-hulud-2026`.

### B2. Install-script controls
- npm: `ignore-scripts=true` (.npmrc). npm 12.x docs (edited 2026-11-06): "Dependency install scripts are blocked by default"; approve via `allowScripts` in package.json, `npm install-scripts approve|deny|ls|prune`, version-pinned entries; version that made it default not stated. https://docs.npmjs.com/cli/v12/commands/npm-install-scripts (P)
- pnpm: dependency scripts blocked by default since v10; `pnpm approve-builds` (gist, 2026-03; `onlyBuiltDependencies` not named there).
- Yarn: `enableScripts: false` (.yarnrc.yml), per-package re-enable via `dependenciesMeta`.
- Bun: `trustedDependencies` not covered by fetched pages (unconfirmed).
- Deno: scripts blocked by default; `deno approve-scripts`.
- Python: uv `no-build`, pip `--only-binary :all:` block sdist builds; does not stop `.pth` payloads (LiteLLM 1.82.8 example, gist).
- Composer `allow-plugins`: not covered in fetched pages (unconfirmed). Packagist notes Composer 2.10 policy framework.

### B3. Provenance and publishing hardening
- npm (P, docs edited 2026): legacy tokens removed Nov 2025, only granular tokens; token expiry >= 1 day (max not stated); bypass-2FA tokens cannot do account-identity actions from Aug 2026; stage-only tokens + `npm stage publish` with 2FA approval (`npm stage approve <id> --otp`); direct publish with granular tokens to be removed January 2027; trusted publishing (GitHub Actions, GitLab.com shared, CircleCI cloud; npm CLI >= 11.5.1; defaults to `npm stage publish` for configs after 2026-09-03; provenance automatic for GitHub/GitLab public repos). https://docs.npmjs.com/about-access-tokens , https://docs.npmjs.com/trusted-publishers
- Provenance is not a safety guarantee: TanStack May 2026 worm reported as shipping malicious packages with valid signed provenance (S).
- PyPI: trusted publishing (OIDC, 15-minute tokens); attestations PEP 740 (2024-11), Integrity API, 2026-11-06 UI shows provenance states; adoption percentage not found.
- RubyGems: trusted publishing and mandatory MFA referenced as existing (blog 2026-06-03); details unconfirmed. crates.io: trusted publishing not found in 2026 posts (unconfirmed). Packagist (2026-05-27 post): stable-version immutability; planned mandatory MFA (no date); Alpha-Omega-funded artifact integrity (2026-11-12) and transparency log (2026-11-24; teasers only).
- GitHub blog post on npm plan (post-Shai-Hulud) not read (redirect).

### B4. Local behavioural / static tools (free)
- GuardDog (Datadog, Apache-2.0): PyPI, npm, Go, crates, RubyGems, GitHub Actions JS, VS Code ext.; YARA source rules + metadata detectors; score 0-10 (low 0.1-3, medium 3.1-7.5, high 7.6-10); sandboxed scan (Landlock/Seatbelt); v3.2.0 Aug 2026. No published false-positive rate found (v3.0 notes mention reduced FP and an evals suite). https://github.com/DataDog/guarddog
- OpenSSF Package Analysis: sandbox detonation, behaviour dataset (A4).
- Socket CLI/sfw free: verdicts from cloud API (A4). dev-machine-guard (StepSecurity, Apache-2.0, v1.19.1 2026-11-13): endpoint inventory, config audit, IOC file rules; "not a malware detector".
- Bumblebee (below).

### B5. Install-time wrappers / firewalls
| Tool | Checks | Ecosystems | Verdict source | Licence |
|---|---|---|---|---|
| Aikido Safe Chain 1.5.30 (2026-11-26) | local proxy, blocks known malware + min-age (48h default) | npm, PyPI (tools: npm/npx/yarn/pnpm/bun, pip/uv/poetry/pipx/pdm) | Aikido Intel JSON files, mirror-able | AGPL-3.0 + commercial dual; free to use |
| Socket Firewall Free sfw 1.16.1 (2026-12-01 inferred) | wrapper, blocks confirmed malware only; AI-flagged = warn | npm/yarn/pnpm, pip/uv, cargo (+ unconfirmed rubygems/Go) | Socket API (network needed) | PolyForm Shield 1.0.0; telemetry always on; binaries unsigned |
| Datadog scfw 4.1.0 (2026-09-17; 4.2.0 pre-release 2026-11-12) | `scfw run -- <cmd>`, proxy mode | npm, PyPI (npm/npx/pip/poetry/uv/yarn/pnpm/bun) | local mode: Datadog dataset + OSV.dev API (v4.1.0 added local evaluation without credentials; v4.0.0 notes conflict, unconfirmed); Datadog mode adds threat-intel feed | Apache-2.0 |
| StepSecurity harden-runner 2.24.0 (2026-12-02) + Secure Registry | CI egress control; registry mode: 2-day cooldown + known-compromised block | Community: npm/pnpm/Bun (partial Yarn1), public repos on GitHub-hosted runners only; Enterprise adds PyPI, Maven, NuGet, Go, RubyGems, Cargo, Packagist | proprietary SOC list | Apache-2.0 action; hosted service |
| Bumblebee (perplexityai) v0.2.0 (2026-12-02) | read-only endpoint inventory of lockfiles/extensions/MCP; matches exact (ecosystem,name,version) against a supplied exposure catalog | npm family, pypi, go, rubygems, packagist, mcp, agent-skill, extensions, homebrew (cargo not yet) | no own feed; shipped hand-curated per-campaign catalogs in `threat_intel/` (mostly citing Socket posts); `tools/osvcatalog` converts OSV/ossf MAL data to catalog | Apache-2.0 |
| Composer 2.10+ policy | `policy.malware.block`, advisories, abandoned, cooldown (2.11) | Packagist | Packagist malware flags (Aikido-fed) | Composer OSS |
| osv-scanner / OSV GitHub Action | lockfile scan incl. MAL records | all OSV ecosystems | OSV | Apache-2.0 |
Note: the owner's guard-wrapper note says bumblebee is a shell-function supply-chain guard; the perplexityai/bumblebee repo fetched here is a scanner, not an install wrapper. Whether the same project: unconfirmed.

---
## C. 2026 threat picture (V/S sources unless noted; sizes vary by source and by what is counted)
Sources: Unit 42 (2026-07-15), StepSecurity (2026-08-22), TuxCare (2026-08-11, modified 2026-11-13), safeguard.sh (Oct 2026), Rust blog (P).
| Campaign | Date 2026 | Ecosystems | Size | Time live |
|---|---|---|---|---|
| TeamPCP (Trivy Action, KICS Action, telnyx, LiteLLM) | Mar 19-24 (wider Feb-May per TuxCare) | GitHub Actions, PyPI | 76 of 77 Trivy Action tags; 78,330 secrets/2,186 orgs (CloudSEK via StepSecurity) | LiteLLM ~3h from detection to quarantine; others n/s |
| CanisterWorm | March | npm | n/s | n/s |
| axios 1.14.1 hijack | Mar 31 | npm | 2 versions; >100M weekly downloads (StepSecurity) | ~3h |
| @bitwarden/cli 2026.4.0 ("Shai-Hulud: Third Coming") | Apr 22 | npm (+Docker Hub, Actions, VS Code per Checkmarx) | 1 package | ~1.5h |
| Mini Shai-Hulud SAP wave | Apr 29 | npm | 4 packages, ~570k weekly dl | n/s |
| intercom-client / intercom-php | Apr (intercom-php Apr 30 per Packagist) | npm, Packagist | 361k weekly dl (npm) | n/s |
| TanStack Mini Shai-Hulud | May 11 | npm, PyPI | 84 artifacts/42 packages in 6 min; 373 versions/169 packages by day end; valid provenance | n/s |
| @antv wave | May 19 | npm | 639 versions/323 packages in ~1h | n/s |
| Laravel-Lang | May 22-23 | Packagist | >700 versions, tags rewritten in ~90 min | n/s |
| TrapDoor | May | npm, PyPI, crates.io | 34 packages, 384+ versions | detected avg <6 min (TuxCare) |
| Red Hat / Miasma | Jun 1 | npm | >=32 packages, ~80k weekly dl | n/s |
| Hades | Jun 7-8 | PyPI | 19 packages, 37 wheels | n/s |
| Mastra takeover | Jun 17 | npm | >140 packages in ~88 min | n/s |
| jscrambler | Jul 11 | npm | 5 versions | n/s (Socket flagged in 6 min) |
| AsyncAPI | Jul 14 | npm | 5 versions | n/s |
| keyv-family worm (MAL-2026-11773) | Aug 4 | npm | 400 to 868+ packages | n/s |
| arrayref and others | Aug 20 | crates.io | arrayref@0.3.10, internment@0.8.7, append-only-vec@0.1.9 + 6 crates | deleted within ~86-107 min of report (P) |
| ChainDrop | Aug | npm (Bun-loaded) | n/s | unpublish began ~1h, spread ~4h |
| PolinRider | Mar onward | npm, Go, Packagist | 108 packages/extensions | "weeks" (S) |
| Contagious Interview | since Jan 2025 | npm, PyPI, Go, Rust, Packagist | >1,700 packages | n/s |
StepSecurity alert frequency: 13 (Mar), 9 (Apr), 9 (May), 10 (Jun), 6 (Jul); 6 incidents Aug 2025-Jan 2026 vs 50 since Feb 2026 (V). Miasma attribution to TeamPCP uncertain (worm source public since May 12, Unit 42).

---
## Comparison table: feeds (ecosystems x access x freshness)
| Feed | Ecosystems with malware data | Access | Bulk / per-version | Freshness evidence |
|---|---|---|---|---|
| OSV MAL / ossf/malicious-packages | npm (dominant), PyPI, RubyGems, NuGet; crates ~26, Go ~20, Packagist 1, Maven 2, VS Code | Free, Apache-2.0 | Bulk all.zip + API query/querybatch per pkg+version | Stats updated daily; "most within 3 days" (unsourced claim); ingest cadence TBC |
| GHSA malware | npm-led (+OpenSSF); others unconfirmed | Free API, CC-BY 4.0 | API per pkg@ver; not in git mirror | not published |
| Aikido Intel JSON | npm, PyPI files public; Intel claims 12+ ecosystems | free JSON files (licence unconfirmed); full DB commercial | Bulk JSON | Safe Chain releases weekly; "real-time" (vendor) |
| Datadog dataset | npm, PyPI, IDE ext., AI Skills | Free, Apache-2.0 | git manifests | "regularly" |
| Socket | npm, PyPI, cargo (+?) | Free API via sfw, restrictive licence | per-request only | claims detection in minutes (V) |
| RustSec | crates.io | Free, CC0 | git/OSV branch/RSS | published on every removal since 2026-02 |
| Packagist malware flags | Packagist | via Composer metadata/Private Packagist; inbound feed format only | per-version in metadata | removal after manual review "hours" |
| PyPI quarantine | PyPI | no list | - | 2025: 66% reports <4h, 92% <24h (S) |
| Vendors (Snyk, Sonatype, JFrog, Endor, Phylum, Semgrep, StepSecurity, Safety) | various | commercial/gated or restrictive | none open | n/a |

## Not covered / unconfirmed
Checkmarx feed (404); Phylum/Veracode terms; Sonatype malware inclusion and ToS; JFrog and Endor feeds; GitHub blog on npm post-Shai-Hulud plan (redirect not followed); Composer `allow-plugins`; Bun `trustedDependencies`; RubyGems/crates.io trusted publishing details; `config/config.yaml` ossf sources; `ecosystems.txt` of OSV; the safeguard.sh takedown-SLA post.
