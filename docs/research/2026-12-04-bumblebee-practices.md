# bumblebee scanning practices: what is worth taking over into hiveguard

Read-only study, 2026-12-04. bumblebee source: `~/bumblebee-src` (Go, Apache-2.0). hiveguard:
worktree `report-dependency-origin`. File references are relative to each repo root.

## 1. Answer

**Worth taking:** the *map of where things live*, not the scanner. bumblebee's real value is
its curated list of places on a developer Mac where executable third-party code sits outside
any project: global npm trees, Python user/tool environments (pipx, uv tool envs, pyenv),
Homebrew Cellar/Caskroom receipts, editor extensions (VS Code, Cursor, Windsurf, VSCodium and
their `-server` twins), MCP server configs (Claude Code, Claude Desktop, Cursor, Windsurf,
Gemini, Codex), skills.sh lock files and browser extensions (`cmd/bumblebee/roots.go:234-314`,
`docs/inventory-sources.md`). Several small practices are cheap and good: read metadata only and
never run a package manager; refuse to follow directory symlinks; cap file size; never read
`.env`/credential dirs; per-ecosystem name normalisation (PEP 503 for PyPI, lowercase for npm,
`internal/normalize/normalize.go`); a selftest with an embedded known-bad fixture that proves
detection still works (`cmd/bumblebee/selftest.go`); and from `tools/osvcatalog` the rule "keep
only MAL- records, turn an `introduced: "0"`-only range into any-version, drop bounded ranges,
count every drop" (`internal/osv/osv.go:144-160, 274-382`).

**Not worth taking:** the catalogue format and exact-string matching (no version ranges, no
version normalisation — OSV via osv-scanner already does this better); fleet features (HTTP
sink, HMAC auth, `--all-users`, device id, NDJSON schema, scan lock); the hand-curated
`threat_intel/` catalogues (already decided against). Also do not copy its error model: a
timed-out scan still reports `status=complete` and exit 0 (`main.go:288-308` only looks at
`runErr`, and `walk.Walk` always returns nil, `walk.go:193`), unreadable or oversize files become
stderr diagnostics with exit 0, and findings never change the exit code. hiveguard's own
"checked and clean / findings / could not be checked" model and `osv-run.json ok:false` are
already stricter than bumblebee here.

**Biggest gap:** hiveguard looks only inside the folders you name, and inside them it explicitly
excludes the very places bumblebee covers (`bin/osv-daily:213-216` excludes `.claude .codex
.cursor .vscode .vscode-server .nvm .pyenv .bun .cargo …` at any depth, and `~/Library`, `~/go`
under `$HOME`). So the daily report never sees: global npm/pnpm/bun packages, uv/pipx tools,
editor extensions, MCP servers configured in Claude Code/Desktop/Cursor, agent skills or plugin
trees. `hiveguard scan --global` (`bin/deps-audit:45-51`) touches only `npm root -g` and
`~/.local/share/uv/tools`, is not part of the daily run, and whether osv-scanner's source mode
actually extracts packages from those two trees is unverified (they hold per-package
`package.json` / `dist-info`, not lockfiles). Editor extensions and MCP servers are the two
surfaces with recent real compromises (GlassWorm, Nx Console — both in bumblebee's own
`threat_intel/README.md`) and hiveguard has zero coverage of them.

## 2. Practice table

| Practice | What bumblebee does (refs) | hiveguard today | Gap | Effort |
|---|---|---|---|---|
| Installed-outside-project inventory ("baseline" roots) | Curated per-home roots: `~/go`, `~/.cargo`, `~/.rbenv`, `~/.rvm`, `~/.pyenv/versions`, `~/.asdf/installs`, `~/.nvm/versions`, `~/.local/lib/python*`, pipx venvs, uv cache envs; system `/opt/homebrew/{Cellar,Caskroom,lib}`, `/usr/local/...`, `/Library/Python` (`roots.go:234-314, 484-511`) | `scan --global`: `npm root -g` + `~/.local/share/uv/tools` only, on demand (`deps-audit:45-51`); daily excludes these trees (`osv-daily:213-216`) | Large: no global/tool inventory in the daily run | medium |
| Editor extensions | `<root>/<publisher>.<name>-<ver>/package.json` under 8 known roots (`internal/ecosystem/editorext/editorext.go:40-70`); vendored lockfiles inside extensions also parsed as npm | none; `.vscode`, `.cursor`, `.vscode-server` excluded | Full gap. OSV has a `VSCode` ecosystem (osvcatalog maps it, `osv.go:211-218`) so ids could be queried | medium |
| MCP server configs | `mcp.json`, `.mcp.json`, `claude_desktop_config.json`, `mcp_config.json`, `mcp_settings.json`, `cline_mcp_settings.json`, `~/.gemini/settings.json`, `~/.claude.json` incl. `projects.<dir>.mcpServers` (`mcp/mcp.go:57-100, 211-256`); derives package from `npx/bunx/pnpm dlx/uvx/pipx/uv tool run --from/docker run/python -m` (`mcp.go:393-541`) | none; `.claude`, `.codex`, `.cursor` excluded | Full gap. Note bumblebee files these under ecosystem `mcp`, so an npm MAL entry never matches `npx evil-pkg` in an MCP config — do better: query OSV as npm/PyPI | medium |
| Agent skills | Only skills.sh locks `~/.agents/.skill-lock.json`, `skills-lock.json` (`skills/skills.go`); loose `~/.claude/skills/*` explicitly not covered | none | Low value for us; listing installed skill/plugin sources is a report item, no DB to match | small (list only) |
| Browser extensions | Chromium `Default`, `Profile 1-9` `Extensions/<id>/<ver>/manifest.json`; Firefox `extensions.json`; enters only those dirs to avoid cookies/Login Data (`roots.go:691-764`, `browserext.go`) | none | Gap, but no free DB to match ids against; out of hiveguard's scope | skip |
| Homebrew inventory | Name/version from `Cellar/<f>/<v>/INSTALL_RECEIPT.json` path; casks from `.metadata/<v>/<ts>/Casks/*`; never runs `brew` (`homebrew/homebrew.go`) | `brew-changelog` (changelogs, runs `brew`) | No compromise check, but OSV has no Homebrew ecosystem; nothing to match | skip |
| Global node trees beyond npm | not covered either: no `~/Library/pnpm`, `~/.bun/install/global`, `~/.volta` (grep: no hits) | not covered | Shared gap; easy to add to a hiveguard root list | small |
| Python user site on macOS | not covered: only `/Library/Python` and Linux-style `~/.local/lib/python*`; `~/Library/Python/3.x` missing (`roots.go:250, 494`) | not covered | Shared gap | small |
| uv tools dir | not covered: bumblebee reads `~/.cache/uv/environments-v*` and linked `archive-v*` envs (`roots.go:366-432`) but not `~/.local/share/uv/tools` | `--global` passes it to osv-scanner | hiveguard ahead, if osv-scanner reads it (verify) | small (probe) |
| Read metadata only, never execute | No `npm ls`/`pip show`/`brew list`; reads only targeted files (`inventory-sources.md:644-660`) | `add` resolves via the real managers in a throwaway copy with `--ignore-scripts` (`add-resolve-node.sh:1388-1404`); scans run osv-scanner only | Equivalent for scans; a new global inventory should keep to file reads | — |
| Read PyPI METADATA headers only | stops at first blank line (`inventory-sources.md:193-194`, `pypi.go:177`) | n/a | Adopt if hiveguard parses dist-info itself | small |
| Directory-symlink refusal + inode loop guard | skips any dir symlink, tracks dev/inode (`walk.go:212-233`); uv links followed only into the same cache's `archive-v*` with every component checked by `Lstat` (`roots.go:396-463`) | osv-scanner's own walk; `canon_path` for targets | Adopt for any new walker (`find -P`, no `-L`) | small |
| Per-file size cap | 5 MiB default, checked via `Stat` before reading, non-regular files refused (`npm.go:244-262`); catalog 64 MiB | none of its own | Adopt (`stat -f%z` before `jq`) | small |
| Privacy excludes | `.ssh .gnupg .aws .azure .config/gcloud .kube .docker`, ~50 macOS `Library/*` TCC trees, browser profile dirs; `.env`/`.envrc` never opened (`walk.go:30-162`, `scanner.go:405-408`); MCP env values/keys never kept, remote URLs cut to `scheme://host` (`mcp.go:126-152`) | excludes for speed, not privacy (`osv-daily:213-216`) | Adopt the credential list and the "strip MCP URL to host, drop env" rule if MCP inventory is added | small |
| Wall-clock bound | `--max-duration` → context timeout (`scanner.go:136-140`) — but fails open (see §1) | none; osv-scanner runs unbounded | Add a timeout that turns into `ok:false`, not "clean" | small |
| Name normalisation per ecosystem | PyPI PEP 503, npm lowercase, others lowercase+trim; applied to both catalog and records (`normalize.go`, `exposure.go:354-367`) | OSV does it; but `_bb_catalog_hit` in the guard compares raw names and ignores `["*"]` (`bumblebee-guard.sh:66-70`) | Moot once the guard goes; keep the rule for any local match | — |
| Version matching | exact string equality only; `["*"]` any-version (schema 0.2.0, must be the sole element, rejected under 0.1.0) (`exposure.go:108-131, 299-335`) | OSV ranges via osv-scanner/API | Do not take: no `v`-prefix or PEP 440 normalisation (Go catalog uses `v1.3.3`, osvcatalog copies OSV strings as-is) | — |
| Catalogue validation | requires `schema_version` + `entries`, each `id/ecosystem/package/versions`; dir mode merges `*.json`, schema versions must agree; empty file = empty catalog (`exposure.go:153-297`) | n/a | Not needed after dropping the catalogue | — |
| Finding record | type, severity (free text, echoed), catalog id/name, ecosystem, name, normalized name, version, root_kind, project_path, source_type, source_file, confidence, evidence string (`scanner.go:205-233`) | report rows: package, version, advisory, severity, origin, folder | Take two fields: **where the file was** (`source_file`) and **confidence** (lockfile = high, installed metadata = medium, config reference = low) | small |
| One finding per matching entry | `MatchAll`, overlapping advisories never masked (`exposure.go:103-131`) | OSV groups per package, report lists every advisory | Equivalent | — |
| Lifecycle-script flag | records `has_lifecycle_scripts` + hook names from lockfile/`package.json`, pnpm `requiresBuild` (`npm.go:159-172`) | `add` runs resolvers with `--ignore-scripts`; nothing reports which installed deps have hooks | Nice to have in the report: "N packages here run install scripts" | small |
| Root kind / scan profiles | baseline (known tool roots, refuses bare `$HOME`), project (`~/code ~/src ~/Developer ~/Projects ~/workspace`), deep (any root, needs explicit `--root`) (`roots.go:1-121`) | daily = named folders; no whole-home default (`osv-daily:15-23`) | Take the idea of a fixed "machine" section separate from project folders | small |
| Root preview | `bumblebee roots` prints resolved roots, notes "N present, M absent" (`main.go:362-395`, `roots.go:766-793`) | none | Add to `doctor` or `scan --global --list` | small |
| Selftest canary | embedded fixtures + catalog, asserts exactly 5 findings (`selftest.go:20-40`) | unit tests in `tests/`, no on-machine detection check | Add `doctor` check: scan a fixture lockfile with a known MAL- package, expect a finding | small |
| Errors surfaced | diagnostics on stderr with level; EACCES/EPERM → debug, ENOENT → info (`scanner.go:54-96, 344-362`) | osv-daily keeps last 5 stderr lines into `osv-run.json` | hiveguard stronger; keep | — |
| OSV → catalogue | `tools/osvcatalog`: dir/zip/json input, MAL- ids or MAL- aliases only, skip withdrawn, id shape regex, unmapped ecosystems dropped, all-versions range → `*`, bounded-only ranges dropped, deterministic sort, stats in `_comment` (`osvcatalog/main.go`, `osv.go`) | not needed: hiveguard queries OSV directly | Take only the idea of logging skip counts if hiveguard ever builds an offline MAL- list | — |

## 3. Notes per ecosystem

- **npm / pnpm / yarn / bun.** bumblebee reads `package-lock.json`, `npm-shrinkwrap.json`,
  `node_modules/.package-lock.json` (v1-3); `node_modules/<pkg>/package.json` and
  `@scope/<pkg>/package.json` using the *last* `node_modules` segment (`npm.go:64-122`);
  `pnpm-lock.yaml` v5/6/9 with a line parser over `packages:` and the `.pnpm/<name>@<ver>` store
  layout (`+` → `/` for scopes); `yarn.lock` v1 and Berry; text `bun.lock` (JSONC stripped);
  `bun.lockb` only noted. Workspace links (`link: true`) and the root `""` key are skipped. Global
  npm comes only via `/opt/homebrew/lib`, `/usr/local/lib` and `~/.nvm/versions`.
  hiveguard: lockfiles in named folders via osv-scanner; `node_modules` excluded in the daily
  run (`osv-daily:213`), so what is *installed* is never compared with the lockfile in the daily
  report (the post-install compare in `add` covers only `add`).
- **Python.** `*.dist-info/METADATA` (+ `INSTALLER`, `direct_url.json`), `*.egg-info/PKG-INFO`,
  headers only. Roots: pyenv, asdf, `~/.local/lib/python*`, pipx venvs, uv cache environments.
  Missing in both tools: macOS `~/Library/Python/3.x`, `~/.local/share/uv/tools` (bumblebee).
  hiveguard daily excludes `.pyenv`. A hiveguard "machine" scan could list dist-info name/version
  pairs and send them to OSV querybatch, the same path `add` already uses.
- **Go.** `go.sum` (high) and `go.mod` require block (lower); `~/go/pkg/mod` cache gives every
  module ever downloaded — "tens of thousands of lines" by their own note
  (`inventory-sources.md:226-234`). hiveguard excludes `~/go`. Scanning the module cache is noisy
  (a downloaded module is not necessarily built into anything); skip it, but `~/go/bin` binaries
  could be listed via `go version -m` — that executes nothing but is a new idea, not bumblebee's.
- **RubyGems.** `Gemfile.lock` 4-space lines in GEM/GIT/PATH; installed `*.gemspec` only under a
  recognised gems root, regex for `s.name`/`s.version`, no Ruby evaluated
  (`inventory-sources.md:245-264`). hiveguard: lockfiles via OSV; `.rbenv`/`.gem` excluded.
- **Composer.** `composer.lock` (packages + packages-dev), `vendor/composer/installed.json` v1
  and v2. Global `~/.composer/vendor` or `~/.config/composer/vendor` not in bumblebee's roots;
  hiveguard does not scan them either (README: `composer global require` not covered).
- **Cargo.** bumblebee walks `~/.cargo` but has no Cargo parser; crates are not inventoried.
  hiveguard is ahead (`cargo audit`, OSV on `Cargo.lock`); `~/.cargo/.crates2.json` would list
  `cargo install` tools — a small addition, not from bumblebee.
- **Homebrew.** Name/version from Cellar paths and cask metadata markers; no OSV ecosystem, so
  nothing to match; leave to `hiveguard brew`.
- **Editor extensions.** VS Code family only. Not covered by either: JetBrains plugins
  (`~/Library/Application Support/JetBrains/<IDE>/plugins`), Zed, Sublime packages. OSV's
  `VSCode` ecosystem (Open VSX malicious records in ossf/malicious-packages) gives a database
  for VS Code-family ids; check coverage before promising it.
- **MCP / agent tooling.** Highest-value new surface for this owner (Claude Code, Cursor,
  Codex all in use). Read-only: list servers per config, derive `npm:`/`pypi:` package from the
  launcher, flag unpinned `@latest`/no-version launchers (they fetch fresh code on every start),
  query OSV for the derived package. Keep bumblebee's privacy rule: never store env values or
  full remote URLs. Codex `config.toml` is not parsed by bumblebee (TOML) — hiveguard would need
  it too.
- **Browser extensions.** Covered by bumblebee only as inventory; no free matching database.
  Out of hiveguard's scope.

## 4. Licence

bumblebee is Apache-2.0 (`LICENSE`). Ideas, lists of file locations, file-format knowledge and
behaviour are not protected by copyright, so re-implementing them in bash needs no notice. If
any text is copied verbatim — e.g. the `DefaultExcludes` list (`walk.go:30-162`) or the
launcher-parsing rules transcribed line by line — keep it short or add an attribution line
("adapted from perplexityai/bumblebee, Apache-2.0") and ship the Apache NOTICE/licence text with
the copied part. hiveguard is MIT; MIT code may include Apache-2.0 parts if those parts keep
their own licence notice (the whole is then effectively MIT + Apache-2.0 for that file). The catalogue JSON
files in `threat_intel/` are data built from third-party reports; not reusing them is consistent
with the owner's decision. Schema files (`docs/schema/v0.2.0/*`) need not be reused at all.
