# Fast sources of confirmed package compromises and their measured delay

Collected 2026-12-04 (UTC). Read requests only. Facts only, no recommendations. "n/a" = not available. "unconfirmed" = could not verify.
Probe method: curl with generic UA, `gh api` (authenticated, read), OSV API via `curl -6`. Scratch bodies/headers are in `scratch/`.

## Timestamp conventions (measured, matter for Part 2)
- pub = registry publish time. npm: packument `time` (kept for removed versions). crates: Rust blog table. PyPI/RubyGems: vendor blog.
- OSV MAL `published` is NOT a reliable appearance time: for npm GHSA-sourced records it equals the GHSA advisory time; other ossf records carry author-supplied or date-only values (00:00:00Z for antv, arrayref; strutil-core says 2026-11-01T20:00Z but the ossf commit is 2026-11-09T23:47Z). First ossf repo commit touching the record is used as "ossf".
- Datadog "DD" = first commit of `samples/<eco>/manifest.json` that contains the package (binary search over commits, https://github.com/DataDog/malicious-software-packages-dataset). Manifest is synced by an automated commit roughly daily; the commit time of the sample path itself can be days later (e.g. TanStack path commit 2026-05-18T16:05Z vs manifest 2026-05-12T02:18Z).
- RSS pubDates: StepSecurity batch-synced (unreliable), Aikido/Endor use 12:00:00 placeholder (date only), Datadog Security Labs date only.

---------------------------------------------------------------------------
# PART 1 - Sources

## Vendor blogs / feeds (all fetched 2026-12-04, no account)
Structured package+version data: none of the vendor feeds carry it; all are prose (title/summary/link). Licence/terms for feed reuse: not stated in feeds (unconfirmed). Rate limits: none stated.

| Source | Endpoint | HTTP / format | Items, newest | Notes |
|---|---|---|---|---|
| Socket | https://socket.dev/api/blog/feed.atom | 200 Atom | 10, newest 2026-12-04T14:43Z | `/blog/rss.xml` 404. Post pages carry `datePublished` with time. |
| StepSecurity | https://www.stepsecurity.io/blog/rss.xml | 200 RSS | 100, newest 12-03 | pubDates batch-synced, unreliable. |
| Aikido | https://www.aikido.dev/blog/rss.xml | 200 RSS | 100, newest 12-03 (back to 08-26) | pubDate date-only placeholder 12:00. |
| Wiz | https://www.wiz.io/feed/rss.xml | 200 RSS | 741, newest 12-04 (back to 2020) | pubDate has real time. |
| Datadog Security Labs | https://securitylabs.datadoghq.com/rss/feed.xml | 200 RSS | 30, newest 12-01 | date only. |
| Checkmarx | https://checkmarx.com/feed/ | 200 | 10 | |
| ReversingLabs | https://www.reversinglabs.com/blog/rss.xml | 200 | 50 | |
| JFrog | https://jfrog.com/blog/feed/ | 200 | 10 | |
| Snyk | https://snyk.io/blog/feed/ | 200 | 50 | pages often lack date meta. |
| Sonatype | https://www.sonatype.com/blog/rss.xml | 200 | 10 | |
| Endor | https://www.endorlabs.com/blog/rss.xml | 200 | 100 | placeholder 12:00 times. |
| Kaspersky Securelist | https://securelist.com/feed/ | 200 | 10 | |
| Unit 42 | https://unit42.paloaltonetworks.com/feed/ | 200 | 15 | |
| OX Security | https://www.ox.security/blog/feed/ | 200 but comments feed, 0 items | - | no usable blog feed found. |
| Phylum/Veracode | https://www.veracode.com/blog/feed | 200 but comments feed, 0 items | - | |
| Semgrep | .../rss.xml | returns HTML, not a feed | - | |
| Koi | .../rss.xml | returns HTML, not a feed | - | |
| Safety | not probed | - | - | unconfirmed. |

## Aikido malware list (https://malware-list.aikido.dev/)
- `malware_predictions.json` (npm): 11,996,772 B, Last-Modified 2026-12-04 16:04:04 GMT, 161,671 entries (MALWARE 157,850; TELEMETRY 3,617; PROTESTWARE 204). Structured: array of `{package_name, version, reason}`.
- `malware_pypi.json`: 442,493 B, same shape.
- `releases/npm.json` (gzip body, 7,839,953 B): 591,907 `{package_name, version, released_on(epoch)}`, 2026-11-27 to 12-04 (rolling ~7 days). `releases/pypi.json`: 984,938 B, 78,179 releases.
- No account needed; S3/CloudFront with ETag; directory root 403. Per-entry first-seen time: not present (list has no timestamp per entry).
- Contains all measured incident versions that were checked (axios 1.14.1, @bitwarden/cli 2026.4.0, @tanstack/react-router 1.169.5, @antv/g2 5.5.8, @mastra/core 1.42.1, keyv 6.0.0, @ethersphere/bee-js 13.3.0, @wppconnect/server 2.10.82, PyPI agent-framework 1.26.1 and 1.26.2: all MALWARE). When each was added: n/a.
- Licence: only statement found, on https://intel.aikido.dev: "All Intel data is openly available and commercially licensed." Full DB via commercial API ("Book a demo"). Terms of use for the JSON files: unconfirmed.
- Pricing page https://www.aikido.dev/pricing: Developer plan "$0 / free forever, incl. 2 users". Redistribution terms: unconfirmed.

## OSV (https://osv.dev)
- `https://storage.googleapis.com/osv-vulnerabilities/modified_id.csv`: 200, 170 MB, 2,978,758 lines, Last-Modified 2026-12-04 16:04 GMT, rows `2026-12-04T16:00:31.4Z,<eco>/<ID>`; newest MAL row seen 2026-12-04T12:30Z. Per-ecosystem `modified_id.csv` works for PyPI, RubyGems, Packagist. No account.
- API `POST https://api.osv.dev/v1/query` works with `curl -6` (403 over IPv4). Structured package+version ranges. Licence/rate limit not examined (unconfirmed).
- Packagist: OSV query for laravel-lang/lang, /attributes, /http-statuses, /actions returns 0 records.

## ossf/malicious-packages
- https://github.com/ossf/malicious-packages/commits/main.atom: 200 Atom, 20 items, newest 2026-12-04T12:26Z ("Assign IDs"); commit messages "Ingest OSV - GHSA Malware", "Ingest OSV - Cloud Storage", "Assign IDs". Prose only (messages); data is OSV JSON files under `osv/malicious/<eco>/<pkg>/`. Directory names: `crates.io`, `packagist` (only `intercom`).
- Stats: https://ossf.github.io/malicious-packages/stats/all.json, 200, updated 2026-12-04 01:05.
- Licence: unconfirmed (not examined).

## GitHub Advisory API, type=malware, unauthenticated
`GET https://api.github.com/advisories?type=malware&ecosystem=<eco>&per_page=1&sort=published&direction=desc` -> 200 for all six ecosystems, header `x-ratelimit-limit: 60`/hour, cursor pagination via Link. Structured (GHSA id, package, ranges). Advisories are published automatically from npm security team and ossf.
| Ecosystem | Newest malware advisory | Count |
|---|---|---|
| npm | 2026-12-04T11:27Z | not paged (large) |
| pip | 2026-12-03T21:32Z | not paged |
| rubygems | 2026-12-04T12:31Z | not paged |
| go | 2026-12-04T06:31Z | 21 (2026-07: 18, 10: 2, 12: 1) |
| rust | 2026-11-19T18:31Z | 26 (1 in 2022-08; 2026-07: 9, 08: 9, 09: 1, 10: 1, 11: 5) |
| composer | 2026-08-19T06:31Z | 2 (both intercom-php, 2026-07-23 and 08-19) |
`affects=` filter did not filter in the composer query. Licence: unconfirmed.

## Datadog malicious-software-packages-dataset
- Commits feed https://github.com/DataDog/malicious-software-packages-dataset/commits/main.atom: 200, 20 items, newest 2026-12-04T09:24Z ("Synchronize dataset manifest files (#768)"); next-newest listed commit 2026-11-05T08:52Z (gap of ~29 days between manifest syncs in Nov-Dec).
- Data: `samples/npm/manifest.json` (50,193 entries, 1.77 MB), `samples/pypi/manifest.json` (1,835). Layout `samples/<eco>/{compromised_lib,malicious_intent}/<pkg>/<ver>/`, scoped names as `@scope@name`. Structured package+versions. Ecosystems: npm, PyPI only (no crates, RubyGems, Packagist). Licence: unconfirmed.

## RustSec
https://rustsec.org/feed.xml: 200 RSS, 29 items, newest 2026-12-03T12:00Z, Last-Modified 12-04 13:36 GMT. Prose items; advisory files structured in rustsec/advisory-db. `published` date-only 12:00Z.

## Packagist
- Security advisories API `https://packagist.org/api/security-advisories/?updatedSince=<unix>`: 200 JSON, no account; 81 packages / 231 advisories (PKSA ids); no malware flag seen. `?packages[]=laravel-lang/lang` returned an empty list.
- Malware reports page `https://packagist.org/packages/<vendor>/<pkg>/filter-lists/malware/`: 200 HTML (per-package; for laravel/framework "Malware Reports (0) No entries found"). Page footer says "Aikido provides malware detection". Machine-readable global malware list: not found (unconfirmed).

## PyPI / RubyGems / crates.io / Go / npm registries
- PyPI https://pypi.org/rss/updates.xml: 200, 100 items, newest 2026-12-04 16:05; new releases only, no removal feed.
- RubyGems https://rubygems.org/api/v1/activity/latest.json: new gems only; no yanked feed found.
- crates.io `index.crates.io/config.json`: config only; no yanked/removed list found.
- Go: no registry-level feed probed; GHSA/OSV Go malware counts above.
- npm: replicate changes feed `https://replicate.npmjs.com/registry/_changes?limit=2&descending=true` 200 without auth (seq ~149,964,069). Search `https://registry.npmjs.org/-/v1/search?text=maintainer:npm "security holding package"`: 1,624 noisy matches (e.g. bare-security-placeholder 0.0.1-security, publisher npm@npmjs.com, latest hit 2026-11-27). Bulk advisory endpoint `POST /-/npm/v1/security/advisories/bulk` returns GHSA entries (malware not checked).

## Community aggregators
- opensourcemalware.com: https://opensourcemalware.com/ 200 (JS shell ~2.5 KB); `https://opensourcemalware.com/rss.xml` 200 RSS, 61 KB, 104 items, newest 2026-12-03T10:24Z, oldest 2025-11-13; items are blog posts (prose). Per-package pages exist (e.g. /npm/@bitwarden/cli; HN item 2026-04-23T12:53Z) but return the same JS shell to curl. `https://api.opensourcemalware.com/` 404 JSON. robots.txt allows all. Licence/API terms: unconfirmed (/terms returns the JS shell).
- safedep.io: product site 200; blog posts exist (keyv, agent-framework). Machine-readable feed/licence: unconfirmed.
- cooldowns.dev: 200, Last-Modified 2026-11-25; documentation about cooldowns, not a malware list.
- OpenSSF https://openssf.org/feed/: 200. OpenSSF Siren list: not probed (unconfirmed).
- tl;dr sec `tldrsec.com/feed`: HTML (not a feed). r/netsec `.rss`: 404. infosec.exchange tag RSS: 200 but ~385 B. Bluesky: not probed.

## News (all 200, no account)
THN feedburner (50 items, newest 12-04 17:32 +0530); BleepingComputer https://www.bleepingcomputer.com/feed/ (15); The Register https://www.theregister.com/security/headlines.atom (50); SecurityWeek feedburner (10); Risky Business https://news.risky.biz/rss/ (15, newest 12-04); CISA all.xml (30, newest 12-03); HN Algolia `https://hn.algolia.com/api/v1/search_by_date?query=...&tags=story` JSON works, no account. All prose; no structured package/version data.

## Paid options (public pricing found)
- Socket https://socket.dev/pricing: Free $0 dev seat/month (page text: 1,000 API requests, 500 ... "attack coverage 2" - exact meaning of the columns unconfirmed); Team $25 dev seat/month (5,000 API requests); Business $50 dev seat/month (10,000); Enterprise custom. Terms of service URL tried returned 404; redistribution of verdicts to a tool's users: unconfirmed.
- Aikido https://www.aikido.dev/pricing: Developer $0 free forever incl. 2 users; paid tiers not extracted. Redistribution: unconfirmed.
- Others (Snyk, Sonatype, etc.): not probed.

---------------------------------------------------------------------------
# PART 2 - Measured delay (UTC)

Sources of each timestamp are listed per incident. "Report" = first public report found (GitHub issue/social; earlier private or social reports may exist).

## axios 1.14.1 (npm), 2026-03-31
- Published 2026-03-31T00:21:58Z (npm packument; 0.30.4 at 01:00:57Z). Decoy plain-crypto-js published 03-30.
- First report found: axios/axios#10604 03:00:27Z. StepSecurity post on HN 02:54:17Z (https://www.stepsecurity.io/blog/axios-compromised-on-npm-malicious-versions-drop-remote-access-trojan).
- Removal: live until ~03:15Z (StepSecurity); Snyk says removed by 03:29.
- Vendor: Socket 02:52:36Z (https://socket.dev/blog/axios-npm-package-compromised); Wiz RSS 08:26:35Z; Snyk date-only 03-31.
- OSV MAL-2026-2307 03:15:49Z; GHSA-fw8c-xr5c-95f9 03:15:49Z; ossf commit 03:22:23Z.
- Datadog: manifest/sample commit 09:22:17Z (compromised_lib/axios).
- News: SecurityWeek 2026-04-01T08:45:47Z. BleepingComputer/THN: not available.

## @bitwarden/cli 2026.4.0 (npm), 2026-04-22
- Published 2026-04-22T21:22:59Z (packument; Bitwarden states window 5:57-7:30 PM ET = 21:57-23:30Z; 35 min discrepancy). Removal ~23:30Z.
- First report found: bitwarden/clients#20353 (JFrog) 2026-04-23T12:12Z; HN (opensourcemalware) 12:53:33Z.
- Vendor: Socket 13:07:13Z; StepSecurity RSS 05-04 (batch, unreliable).
- MAL-2026-3020 / GHSA-g98r-qjhg-4fmr 17:07:51Z; ossf 17:46:25Z; Datadog 16:21:56Z ("Add Bitwarden compromised lib sample (#543)").
- News: BleepingComputer 2026-04-23T19:21:01Z; SecurityWeek 04-24T08:07Z.

## TanStack (84 versions, 42 packages, npm), 2026-05-11
- Published 19:20:42Z-19:26:17Z (react-router 1.169.5 and 1.169.8).
- First report TanStack/router#7383 19:46:46Z. HN: Socket post 20:41:32Z (blog time itself n/a); TanStack postmortem 21:08:25Z.
- Vendor: Wiz RSS 05-12T01:38:56Z; StepSecurity RSS 05-12T13:58Z.
- MAL-2026-3465 / GHSA-5q7g-gw3w-r3rh 23:44:35Z; reviewed GHSA-g7cv-rxg3-hmpx (CVE-2026-45321) 05-12T00:12:49Z; ossf 05-12T01:09:01Z.
- Datadog manifest 05-12T02:18:02Z (path commit 05-18T16:05:39Z).
- News: heise 05-12T09:38Z; The Register 05-12T12:00Z (probably date-only); Infosecurity 14:45Z.
- Removal time: n/a.

## @antv (323+ packages, npm), 2026-05-19
- Published @antv/g2 5.5.8 01:56:41Z, 5.6.8 02:06:01Z (burst ~22 min).
- First report antvis/G2#7394 03:08:31Z. Socket blog 02:49:34Z (https://socket.dev/blog/antv-packages-compromised).
- Vendor: StepSecurity RSS 06:57:24Z; Wiz 08:29:30Z.
- MAL-2026-3973 `published` 00:00:00Z (date-only, precedes publish: unusable); GHSA-hqrw-phww-294v 05:56:50Z; ossf 06:18:34Z.
- Datadog manifest 09:15:12Z.
- News: CSOonline 05-19T23:19:05Z. Microsoft says 640 packages removed (https://microsoft.com/en-us/security/blog/2026/05/20/mini-shai-hulud-compromised-antv-npm-packages-enable-ci-cd-credential-theft). Removal time: n/a.

## Laravel-Lang (Packagist), 2026-05-22/23
- Tag rewrites began ~22:32Z 05-22, finished ~00:00Z 05-23 (BleepingComputer quoting an unnamed report; unconfirmed). Packagist keeps no clean publish time for rewritten tags.
- First report found: HN story linking Laravel-Lang/http-statuses#277 at 05-23T01:04:53Z. Aikido detected 05-22 (date only; https://aikido.dev/blog/supply-chain-attack-targets-laravel-lang-packages-with-credential-stealer; Aikido blog on HN 05-23T04:35:11Z). Socket blog 05-23T03:08:09Z.
- Packagist removed releases/unlisted packages on 05-23, time n/a.
- OSV: 0 records; GHSA composer: none for laravel-lang; ossf packagist dir has only intercom; Datadog: no Packagist. Snyk has its own record (SNYK-PHP-LARAVELLANGLANG-16801059).
- News: BleepingComputer 05-23T20:48:23Z; SecurityWeek 05-25T10:41Z.

## Mastra (npm), 2026-06-17
- Published @mastra/core 1.42.1 01:15:13Z; easy-day-js 1.11.21 06-16T07:05:42Z, 1.11.22 06-17T01:01:33Z.
- First report mastra-ai/mastra#18044 01:39:11Z (#18045 01:39:55Z).
- Vendor: Endor on HN 03:24:25Z; Socket blog 06:03:40Z; StepSecurity on HN 10:28:30Z (RSS 06-18T10:03Z); Microsoft 06-18T03:43Z.
- MAL-2026-6011 / GHSA-pp62-grrw-hvfp 04:55:41Z (easy-day-js MAL-2026-5979 04:15:30Z); ossf 05:56:20Z.
- Datadog manifest 07:55:23Z (path commit 12:08:30Z).
- Removal time: n/a (easy-day-js packument modified 06:50Z). News: n/a.

## keyv 6.0.0 (npm worm), 2026-08-04
- Published 09:35:00Z.
- First report found: Aikido post on HN 11:01:37Z; Wiz RSS 11:25:22Z; keyv#2051 22:32Z; Socket on HN 15:46:25Z; SafeDep on HN 16:01:45Z.
- MAL-2026-11524 / GHSA-3p9h-f68w-m6fx 11:19:14Z; ossf Cloud Storage ingest 21:33:30Z, bulk PR 23:54Z.
- Datadog manifest 12:50:04Z.
- Snyk and Datadog Security Labs posts date-only 08-04; StepSecurity RSS 08-16 (unreliable). Removal time and news times: n/a (THN URL exists, time not extracted).

## arrayref 0.3.10 (crates.io), 2026-08-20 (https://blog.rust-lang.org/2026/08/20/supply-chain-attack-on-arrayref/)
- Published 07:15:00Z; deleted 08:41:40Z. internment 0.8.7 published 07:34:07Z deleted 09:04:11Z; append-only-vec 0.1.9 published 07:37:49Z deleted 09:25:24Z.
- Reported 07:15Z by Nextron Systems (BleepingComputer says 07:54). HN 09:18:01Z; rustsec issue on HN 10:45:05Z.
- RustSec first commit "Assigned RUSTSEC-2026-0259..." 15:52:09Z; Wiz RSS 15:56:39Z.
- MAL-2026-14336 `published` 00:00:00Z (date-only); ossf 23:22:39Z; GHSA-jwh4-228v-r358 08-21T00:31:25Z.
- News: BleepingComputer 17:53:52Z; The Register 08-21T14:57Z; StepSecurity RSS 08-22 (unreliable). Datadog: not applicable (no crates).

## strutil-core 1.0.0/1.0.1 (RubyGems, standalone malicious gem), Nov 2026 (https://socket.dev/blog/shai-hulud-descendant-malicious-ruby-gem)
- 1.0.0 published 2026-11-01T02:19:56Z; 1.0.1 04:05:04Z. Socket scanner flagged 04:06:14Z. RubyGems removed both between 08:52 and 09:13Z.
- Socket blog 11-06T17:11:11Z. OpenSSF PR #1701 opened 11-01T19:16:47Z; MAL-2026-19054 `published` 11-01T20:00:00Z (author-supplied); ossf commit 11-09T23:47:30Z; GHSA-gv9w-h836-5f8g 11-10T00:32:04Z.
- Datadog: no RubyGems. News: n/a. (Not a hijack of an existing package.)

## Microsoft agent-framework 1.26.1 / 1.26.2 (PyPI), 2026-11-17 (https://www.aikido.dev/blog/two-malicious-agent-framework-releases-hit-pypi-in-33-minutes)
- Published 1.26.1 20:35Z, 1.26.2 21:08Z; both removed ~21:20Z.
- Wiz RSS 22:03:37Z; MAL-2026-20101 22:12:19Z; ossf 22:35:08Z; GHSA-764m-3ppc-5m73 11-18T00:31:26Z.
- Socket on HN 11-18T05:02:34Z; StepSecurity RSS 07:53Z; SafeDep on HN 09:03Z; opensourcemalware on HN 12:36Z.
- Datadog PyPI manifest: not located (binary search not completed; unconfirmed). News: n/a.

## @ethersphere/bee-js 13.3.0 (npm), 2026-11-09
- Published 00:09:50Z; first report ethersphere/bee-js#1294 00:53:54Z; packument modified (removal) 01:24:58Z.
- MAL-2026-18773 / GHSA-hh7j-5m3j-23pf 01:25:27Z; ossf 02:23:30Z.
- Datadog manifest first contains it in the 2026-12-04T09:24:26Z sync (previous manifest commit 2026-11-05T08:52:48Z).

## @wppconnect/server 2.10.82 (npm), 2026-11-16
- Published 03:09:59Z; first report: fix PR wppconnect-server#2733 03:44:58Z (wppconnect#2968 04:00Z).
- MAL-2026-20043/20044 11-16T04:10:00Z (possibly author-supplied); ossf 11-17T05:34:02Z; GHSA-h4r5-vmch-5qgh 11-25T02:34:20Z.
- Datadog manifest first contains it in the 2026-12-04T09:24:26Z sync.

## Newest incidents
No December 2026 registry compromise found. Newest found: agent-framework (11-17) and WPPConnect (11-16). Other autumn incidents seen, not measured: Tensorlake npm (Oct 8), MemTensor supplychain.local worm (Sep 23-30).

## Table: hours after registry publication (first version)
Columns: Rep = first public report found; Rem = registry removal; Vend = earliest vendor blog/HN post of vendor blog; OSV = OSV MAL `published` (only if not date-only/author-supplied); ossf = first ossf repo commit; GHSA = GHSA malware advisory; DD = Datadog manifest; News = first mainstream article found. "-" = not available; "x" = no record exists.

| Incident (eco) | Rep | Rem | Vend | OSV | ossf | GHSA | DD | News |
|---|---|---|---|---|---|---|---|---|
| axios (npm) | 2.6 | ~2.9 | 2.5 (Socket) | 2.9 | 3.0 | 2.9 | 9.0 | 32.4 |
| @bitwarden/cli (npm) | 14.8 | ~2.1* | 15.7 (Socket) | 19.8 | 20.4 | 19.8 | 19.0 | 22.0 |
| TanStack (npm) | 0.4 | - | ~1.3 (Socket HN) | 4.4 | 5.8 | 4.4 | 7.0 | 14.3 |
| @antv (npm) | 1.2 | - | 0.9 (Socket) | unusable | 4.4 | 4.0 | 7.3 | 21.4 |
| Laravel-Lang (Packagist) | ~2.5 (HN-linked issue) | - | 4.6 (Socket) | x | x | x | x | 22.3 |
| Mastra (npm) | 0.4 | - | 2.2 (Endor HN) | 3.7 | 4.7 | 3.7 | 6.7 | - |
| keyv (npm) | - (Aikido HN 1.4) | - | 1.4 (Aikido HN) | 1.7 | 12.0 | 1.7 | 3.3 | - |
| arrayref (crates) | 0.0 | 1.4 | 8.7 (Wiz) | unusable | 16.1 | 17.3 | n/a eco | 10.6 |
| strutil-core 1.0.0 (RubyGems) | - | ~6.5-6.9 | 1.8 (Socket scanner flag, not blog; blog 134.9) | unusable | 213.5 | 214.2 | n/a eco | - |
| agent-framework 1.26.1 (PyPI) | - | ~0.75 | 1.5 (Wiz) | 1.6 | 2.0 | 3.9 | - | - |
| bee-js (npm) | 0.7 | 1.25 | - | 1.26 | 2.2 | 1.26 | ~600 (25 d, manifest sync gap) | - |
| WPPConnect (npm) | 0.6 | - | - | unsure | 26.4 | ~215 | ~600 | - |

*Bitwarden removal ~23:30Z on 04-22 = 2.1 h after the packument time (Bitwarden's own stated window starts 35 min later).
Aikido malware list: all measured npm/PyPI incident versions that were checked are present today; time added is not available.

---------------------------------------------------------------------------
# UNCONFIRMED / NOT AVAILABLE
- Licence/terms for reuse: Aikido JSON files, OSV API, ossf repo, GHSA data, Datadog dataset, vendor feeds, opensourcemalware.com, Socket (ToS URL 404).
- Redistribution of paid-API verdicts (Socket, Aikido): not found. Socket Free-plan column meanings (API requests/attack coverage) ambiguous. Pricing for Snyk, Sonatype, others not probed.
- Not probed: Safety, OpenSSF Siren, Bluesky, Mastodon researcher accounts (infosec.exchange tag feed ~empty), full Kaspersky/Unit 42 content, Go-specific feeds, crates.io/RubyGems yanked feeds (none found).
- GHSA malware counts for npm, pip, rubygems not paged.
- Packagist global malware list in machine-readable form: not found; per-package page only.
- Laravel-Lang publish/removal times; npm removal times for TanStack, antv, Mastra, keyv; first-report times earlier than GitHub issues (social posts not checked); news times for Mastra, keyv, strutil-core, agent-framework, bee-js, WPPConnect; BleepingComputer/THN for axios.
- Datadog manifest time for agent-framework (PyPI); Datadog dataset sync cadence varies (daily around Mar-Aug, ~29-day gap Nov-Dec).
- Bitwarden publish time: packument 21:22:59Z vs company window starting 21:57Z.
- OSV `published` for @wppconnect (04:10:00Z) likely author-supplied; antv/arrayref date-only.
- Aikido list per-entry add time; Aikido terms for the JSON files.
