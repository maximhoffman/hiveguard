# bumblebee threat_intel catalogue: sources, authors, lag

Collected 2026-12-04. Local copy `~/bumblebee-src` read only; GitHub via `gh api` (public data).
Legend: "seen in X" = verified in that source; "not found" = looked and absent. No independent web check of
disclosure dates was done: "disclosure date" below is the date the catalogue itself cites for the report
(seen in the file's `_comment`/README row), NOT verified against an earlier first disclosure.

"Date added" = date of first commit touching the file (seen in `gh api commits?path=`). For PR-based files the
merge-to-main date is also given (seen in `gh pr list`). "Entries" = package entries; "versions" = sum of versions.

## 1. Per-campaign table (15 files)

| file | campaign | ecosystems (entries) | entries / versions | cited sources (seen in file / threat_intel/README.md) | disclosure date (as cited) | added to repo (first commit) | merged to main | lag days (disclosure -> first commit) | added by | OSV coverage (copied from brief) |
|---|---|---|---|---|---|---|---|---|---|---|
| mini-shai-hulud.json | Mini/Shai-Hulud May 2026 (OX Security affected-package table) | npm 170, pypi 2 | 172 / 406 | "OX Security affected package table; corroborate ... with Fleet, Socket, Snyk, Mistral, TanStack, and The Hacker News" (no URLs in file; README: "Cross-checked against Fleet, Socket, Snyk, Mistral, TanStack, The Hacker News") | not found (file says "May 2026", no date, no URL) | 2026-05-22 (initial public release v0.1.1) | n/a, initial commit | not computable | adel-pplx | 406/406 |
| mini-shai-hulud-redhat-cloud-services.json | Mini Shai-Hulud, @redhat-cloud-services ("Miasma: The Spreading Blight") | npm 32 | 32 / 95 | https://socket.dev/blog/mini-shai-hulud-campaign-hits-red-hat-cloud-services-npm-packages | 2026-06-01 | 2026-06-02 13:33Z (PR #46 opened 2026-06-01 21:11Z) | 2026-06-02 | 1 | adel-pplx | 95/95 |
| mini-shai-hulud-leoplatform-2026-06-24.json | Mini Shai-Hulud / Miasma (Hades variant), LeoPlatform/RStreams | npm 26, go 1 | 27 / 27 | https://socket.dev/blog/miasma-mini-shai-hulud-hits-leoplatform-npm-packages-go-ecosystem ; https://www.ox.security/blog/alright-lets-see-if-this-works-shai-hulud-miasma-hades-variant-spreads-on-npm/ | 2026-06-24 | 2026-06-25 21:00Z (PR #60 opened 20:37Z, merged 21:00Z) | 2026-06-25 | 1 | adel-pplx | 23/27 |
| antv-mini-shai-hulud.json | AntV / Mini Shai-Hulud May 2026 worm wave (scoped to artifacts first detected on/after 2026-05-13) | npm 323, pypi 1 | 324 / 643 | https://socket.dev/blog/antv-packages-compromised (tracker attackId 22) | 2026-05-19 | 2026-05-22 (initial public release) | n/a | 3 | adel-pplx | 73/643 |
| mastra-2026-06-17.json | Mastra npm compromise (@mastra/*, create-mastra, easy-day-js typosquat) | npm 141 | 141 / 141 | https://socket.dev/blog/mastra-npm-packages-compromised | 2026-06-17 | 2026-06-18 15:03Z (PR #57 opened 2026-06-17 14:00Z) | 2026-06-18 | 1 | adel-pplx | 89/141 |
| laravel-lang-2026-05-23.json | Laravel Lang Composer compromise (window 2026-05-22/23 UTC) | packagist 4 | 4 / 700 | https://socket.dev/blog/laravel-lang-compromise ; https://socket.dev/supply-chain-attacks/laravel-lang-compromise (in entry `references`) | 2026-05-23 (date in filename and README row) | 2026-05-23 08:06Z (PR #9 opened 08:07Z, merged 09:16Z) | 2026-05-23 | 0 | adel-pplx | 0/700 |
| gemstuffer.json | GemStuffer RubyGems exfil campaign (UK local government) | rubygems 123 | 123 / 155 | https://socket.dev/blog/gemstuffer | 2026-05-13 | 2026-05-22 (initial public release) | n/a | 9 | adel-pplx | 0/155 |
| shopsprint-decimal-typosquat.json | Go github.com/shopsprint/decimal v1.3.3 typosquat, DNS TXT backdoor | go 1 | 1 / 1 | https://socket.dev/blog/popular-go-decimal-library-typosquat-dns-backdoor | 2026-05-19 (README row; `_comment` says "Socket's 2026-05-19 report") | 2026-05-22 (initial public release) | n/a | 3 | adel-pplx | 0/1 |
| node-ipc-credential-stealer.json | node-ipc 2026-05 credential stealer (7 versions) | npm 1 | 1 / 7 | https://socket.dev/blog/node-ipc-package-compromised | 2026-05-14 (README row) | 2026-05-22 (initial public release) | n/a | 8 | adel-pplx | 7/7 |
| nx-console-vscode-2026-05-18.json | Nx Console VS Code ext. nrwl.angular-console 18.95.0 (live 12:36-12:47 UTC 2026-05-18) | editor-extension 1 | 1 / 1 | https://www.stepsecurity.io/blog/nx-console-vs-code-extension-compromised | 2026-05-18 | 2026-05-22 (initial public release) | n/a | 4 | adel-pplx | editor extension (not in OSV scope) |
| trapdoor-crypto-stealer.json | TrapDoor Crypto Stealer (npm, PyPI; 6 Cargo pkgs in `_cargo_packages`, unmatched) | npm 21, pypi 7 | 28 / 378 | https://socket.dev/blog/trapdoor-crypto-stealer-npm-pypi-crates | 2026-05-24 (README row) | 2026-05-24 18:13Z (PR #17 opened 17:05Z) | 2026-05-24 | 0 | adel-pplx | 378/378 |
| glassworm.json | GlassWorm IDE-extension worm (Open VSX / VS Code) + 2 npm | editor-extension 243, npm 2 | 245 / 383 | https://socket.dev/supply-chain-attacks/glassworm-v2 (CSV, continuously updated) ; https://socket.dev/blog/open-vsx-transitive-glassworm-campaign (2026-03-13) ; https://www.koi.ai/blog/glassworm-first-self-propagating-worm-using-invisible-code-hits-openvsx-marketplace (2025-10-18) ; https://checkmarx.com/zero-post/glassworm-targets-developer-ides-again-hiding-staged-malware-behind-runtime-rebuilt-loaders/ (2026-03) ; https://www.sonatype.com/blog/hijacked-npm-packages-deliver-malware-via-solana-linked-to-glassworm (2026-03-17) | first disclosure 2025-10-18 (Koi); large wave report 2026-03-13 (Socket) | 2026-06-06 11:31Z (PR #51 opened 11:00Z) | 2026-06-06 | 85 from the 2026-03-13 report; 231 from 2025-10-18 (campaign is long-running, not one incident) | adel-pplx | editor extension (not in OSV scope) |
| openapi-react-query-codegen-2026-08-28.json | Mini Shai-Hulud, @7nohe/openapi-react-query-codegen (10 versions, 2026-08-28 20:00-20:20Z) | npm 1 | 1 / 10 | https://socket.dev/blog/openapi-react-query-codegen-npm-compromise ; corroboration cited in `_comment`: npm registry timestamps, deps.dev | 2026-08-28 (Socket `date_published` 20:49:35Z per PR #77 body) | 2026-08-28 22:07Z (PR #77 opened 22:07Z) | 2026-10-02 17:06Z (PR open 35 days) | 0 to first commit; 35 to merge | ronheichman | 10/10 (file `_comment`: "OSV and the GitHub Advisory Database had not yet published entries at the time of cataloging") |
| memtensor-2026-09-23.json | MemTensor npm + PyPI credential stealer (4 versions) | npm 1, pypi 1 | 2 / 4 | https://socket.dev/blog/memtensor-compromise ; references: https://osv.dev/vulnerability/MAL-2026-16475, MAL-2026-16476, https://github.com/advisories/GHSA-mhjf-v53x-7p87, https://api.deps.dev/v3/systems/PYPI/packages/MemoryOS/versions/2.0.34 | 2026-09-23 | 2026-09-23 14:06Z (PR #80 opened 14:06Z) | 2026-09-23 15:48Z | 0 (PR merged 1h42 after opening) | ronheichman | 4/4 |
| tensorlake-2026-10-08.json | Tensorlake (ChainDrop / Shai-Hulud) npm 0.5.144, published 2026-10-08T01:12:07Z | npm 1 | 1 / 1 | https://socket.dev/blog/tensorlake-compromise ; references: https://osv.dev/vulnerability/MAL-2026-17650, https://github.com/advisories/GHSA-rqxj-g25x-4v9v (both published 2026-10-08T02:54:39Z per `_comment`) | 2026-10-08 | 2026-10-08 14:14Z (PR #83 opened 14:14Z) | 2026-10-08 14:30Z | 0 (PR merged in 16 min) | ronheichman | 1/1 |

Note: the commit author logins are the GitHub logins shown by the API; commit author "adel-pplx" wrote all 11 earlier files, "ronheichman" the 4 newest, both seen in `gh api commits`. Whether either is a Perplexity employee/agent: not found in the sources I read, except that PR #95/#96 comments carry "Created with [Perplexity](https://www.perplexity.ai/teammate/...)" (seen in PR #95, #96 comments by ronheichman) and PR #71/#72 say ronheichman "has pull-only access on this repo" and works from a fork (seen in PR #71/#72 comments).

## 2. Cadence summary (computed from the table)

- First 11 catalogues (to 2026-06-25): lag disclosure -> first commit 0 to 9 days; median about 1-3 days for post-launch campaigns (laravel 0, trapdoor 0, redhat 1, mastra 1, leoplatform 1). The 7 files in the initial commit of 2026-05-22 are backfill of incidents from 2026-05-13..05-19 (3-9 days).
- Gap with no new catalogue merged: 2026-06-25 to 2026-08-28 (about 2 months); `main` later got 2026-08-28 (committed, merged 2026-10-02), 2026-09-23, 2026-10-08, then nothing more merged after 2026-10-08 (seen in `commits?path=threat_intel`; last commit touching the folder 2026-10-08).
- Submissions after 2026-10-08 are open PRs, not merged (as of 2026-12-04): #89 litellm (opened 2026-10-27, source Socket 2026-10-21), #95 bee-js (opened 2026-11-10, Socket 2026-11-09), #96 strutil-core + pystr-codec (opened 2026-11-10, Socket 2026-11-06), #99 agent-framework (draft, opened 2026-11-18, Socket 2026-11-17). Each blocked by govulncheck CI failure per comments in #95/#96 ("needs the shared CI/release toolchain update in #89"). PRs #87/#88 (Go version bump to 1.27, author moritzdagee) were closed, not merged.
- Closed unmerged: #71 keyv/Cacheable (2026-08-17 -> closed 2026-08-24), #72 Alibaba-targeted RAT (same dates), both ronheichman; reason not found (no closing comment seen). Issue #68 (2026-08-05, "Updated threat intel for keyv supply chain attack 03 August 2026?") open, one reply "Wondering the same, but I guess its to many packages? Would need to split them?".
- Releases (seen in `gh api releases`): v0.1.1 2026-05-22, v0.1.2 2026-06-18, v0.2.0 2026-12-03T14:38Z. Issue #67 (2026-08-02, comment 2026-10-07 by sandstream): v0.1.2's bundled catalogues were all schema 0.1.0 and main's were 0.2.0, which v0.1.2 rejects; "catalogs only reach us through releases".

## 3. Branches (seen in `gh api branches`)

advisory-catalog/agent-framework-2026-11-17, advisory-catalog/bee-js-2026-11-09, advisory-catalog/litellm-2026-10-21, advisory-catalog/strutil-core-2026-11-06, bumblebee-managed-scan, feat-catalog-any-version, main, ronheichman/pr-78-scan-uvx-cache. Repo created 2026-05-20, pushed 2026-12-03, 55 open issues.

## 4. Full commit list for `threat_intel/` (all 15, seen in `gh api commits?path=threat_intel`)

| date (UTC) | author | message |
|---|---|---|
| 2026-05-22 15:37 | adel-pplx | initial public release (v0.1.1) |
| 2026-05-23 08:06 | adel-pplx | Add Laravel Lang exposure catalog |
| 2026-05-23 08:54 | adel-pplx | clean up: trim catalog metadata, complete version coverage to 700 tags |
| 2026-05-24 18:13 | adel-pplx | feat(threat_intel): add TrapDoor Crypto Stealer exposure catalog (#17) |
| 2026-06-02 13:33 | adel-pplx | feat(threat_intel): add Mini Shai-Hulud Red Hat Cloud Services exposure catalog (#46) |
| 2026-06-02 13:34 | adel-pplx | feat: add offline OSV-to-catalog generator (tools/osvcatalog) (#45) |
| 2026-06-06 11:31 | adel-pplx | feat(threat_intel): add GlassWorm exposure catalog (#51) |
| 2026-06-18 15:03 | adel-pplx | feat(threat_intel): add Mastra npm supply-chain exposure catalog (#57) |
| 2026-06-25 21:00 | adel-pplx | feat(threat_intel): add Mini Shai-Hulud / Miasma LeoPlatform exposure catalog (#60) |
| 2026-07-08 19:52 | adel-pplx | feat(exposure): add any-version ("*") catalog entries in schema v0.2.0 |
| 2026-07-08 20:28 | adel-pplx | chore(threat_intel): bump shipped catalogs to schema_version 0.2.0 |
| 2026-08-28 22:07 | ronheichman | feat(threat_intel): add @7nohe/openapi-react-query-codegen Mini Shai-Hulud npm compromise catalog |
| 2026-09-23 14:06 | ronheichman | advisory-catalog: add MemTensor compromise |
| 2026-10-01 23:52 | ronheichman | fix(threat_intel): merge main and preserve both catalog entries |
| 2026-10-08 14:14 | ronheichman | advisory-catalog: add tensorlake compromise |

## 5. Other PRs touching the catalogue area (all seen in `gh pr list`)

- Open third-party: #20 huncho-tensei GlassWorm v2 editor-extension catalogue (73 entries), opened 2026-05-26, open 192 days; #36 jviehhauser conda ecosystem support, 2026-05-28, open; #14 vincent-peng "test(exposure): cover shipped threat intel catalogs", 2026-05-23, open. #37 jviehhauser conda/pixi catalogues closed unmerged same day (2026-05-28).
- Merged with catalogue-adjacent infrastructure: #45 osvcatalog (opened 2026-05-29, merged 2026-06-02), #65 any-version "*" schema 0.2.0 (opened 2026-07-08, merged 2026-07-16).
- Issue #21 (aviveldan, 2026-05-26) "Add osv.dev as package source ... could be the main source, instead of hard coding the packages in this repo"; maintainer reply (adel-pplx, 2026-05-26): "We should not fetch from osv.dev during scans, but OSV/OpenSSF makes sense as an upstream source for generating Bumblebee exposure catalogs." Closed.
- Issue #64 (adel-pplx, 2026-07-08, closed): osvcatalog drops range-only MAL records: "drops 197,180 of 215,070 npm malicious packages (~92%), 6,372 of 11,486 for PyPI, and all 18 for Go".
- Issue #98 (open, 2026-11-18): case-insensitive npm matching causes false positives against OSSF advisories. Issue #90 (open, 2026-11-03): "osv: records with both `versions` and `introduced: "0"` are converted to the listed versions only".

## 6. Sourcing method of recent PRs (seen in PR bodies #77, #89, #95, #96, #99)

Each new catalogue PR cites ONE Socket blog post as the origin, plus "non-origin corroborators" (OSV MAL id, GHSA, npm/PyPI registry, deps.dev), a "Yank observation", and "Dropped" items. E.g. PR #99 body: "Also reviewed from the same feed window and not cataloged: ..." (suggests a feed of Socket posts is reviewed). PR #77: "OSV ... and the GitHub Advisory Database ... had no entries for this package at the time of cataloging ... This will not delay publication given the strong registry-side corroboration."

## 7. Verbatim quotes on purpose and how users obtain catalogues

- README.md: "It answers a narrow supply-chain response question: when an advisory names a package, extension, or version, which developer machines show a match in their on-disk metadata right now?"
- README.md: "flags exact matches for fast, read-only exposure checks when responders already know what they are looking for."
- README.md ("Sample exposure catalogs"): "The threat_intel/ directory holds maintained exposure catalogs built from public threat-intelligence reporting on recent supply-chain campaigns, assembled with Perplexity Computer and updated via PRs as new campaigns are reported."
- threat_intel/README.md: "Maintained exposure catalogs for recent supply-chain campaigns, built from public threat-intelligence reporting with Perplexity Computer and updated via PRs as fresh campaigns are reported."
- threat_intel/README.md: "Pass a catalog to a scan with `--exposure-catalog <path>`. Review the entries against current advisories before production use."
- threat_intel/README.md: "Bumblebee never queries osv.dev at scan time." and tool `tools/osvcatalog` "converts a local OSV snapshot into a catalog offline"; "Output is deterministic, validates against the schema, and should be reviewed before use."; recommended input: OSSF malicious-packages repo (`https://github.com/ossf/malicious-packages`) "recommended, all ecosystems in one tree".
- README.md: `--exposure-catalog` "accepts a JSON file or a directory of `*.json` catalogs (merged non-recursively, all files must share `schema_version`)".
- docs/deployment-macos.md (seen, grep): deep profile is for "on-demand incident or campaign checks, usually with --ecosystem, --exposure-catalog, and --findings-only" (README profile table); deployment example uses `--exposure-catalog /var/db/bumblebee/campaign-catalog.json` (operator-managed path, not fetched by the tool).
- SECURITY.md: "does not download package contents or fetch threat intelligence at runtime" and "Exposure catalogs supplied via `--exposure-catalog` are treated as trusted operator input; the operator is responsible for the integrity of the catalog file."
- CONTRIBUTING.md ("Adding an exposure catalog"): "Include a `_comment` field at the catalog root with the methodology and source for the entries."; "Include `source` on each entry pointing at the public advisory or research writeup that backs it."; "(`critical` is the only one used by shipped catalogs today ...)"; "Catalogs can also be generated offline from OSV data with `tools/osvcatalog`".
- Catalogue file `mini-shai-hulud.json` `_comment`: "Best-effort public Mini/Shai-Hulud May 2026 package exposure catalog ... Public reporting says 170+ packages were affected; this file contains the static package/version rows available from the cited public table at generation time. Keep it updated from authoritative advisories before production use."
- Statement on delivery to users: no auto-update mechanism found in README/docs/SECURITY (not found). Users get catalogues via a git checkout of `threat_intel/` or release assets; issue #67 comment (sandstream, 2026-10-07): "catalogs only reach us through releases"; v0.1.2 shipped 11 catalogues of schema 0.1.0, main had 14 of 0.2.0.
- No SLA / freshness commitment or stated turnaround found in README, threat_intel/README.md, CONTRIBUTING.md, SECURITY.md (not found).
- Who adds entries: README says "assembled with Perplexity Computer"; authors in git are adel-pplx (2026-05-22..2026-07-08) and ronheichman (2026-08-28 onward, PR bodies show agent-style structure; PR #95/#96 comment footer "Created with Perplexity").
