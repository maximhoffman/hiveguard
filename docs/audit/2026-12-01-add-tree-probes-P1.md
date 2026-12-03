# `hiveguard add` full tree — Wave 0 probes, part P1 (host)

Run 2026-12-01 on the maintainer's Mac (macOS 24.6, arm64). Tools: pip 26.2.2 (Python 3.15.2),
uv 0.13.6, npm 11.20.0, osv-scanner 2.7.0, go 1.27.3, RubyGems 3.0.3.1 (system Ruby 2.6.10),
jq. Claims tested: design `docs/superpowers/specs/2026-11-29-add-full-tree-design.md` §9
(V1–V7a). `$TMP` is the probe scratch folder; `$HOME` the home folder. No install was
made on the host: pip and uv ran in throwaway venvs or temp folders (cache, tool folders and
`GEM_SPEC_CACHE` in `$TMP`), npm ran with `--package-lock-only` in temp folders, go with a
temp module cache.

## Summary

| Id | Verdict | The fact that matters for the design |
|---|---|---|
| V1 | **contradicted** (for local paths); confirmed for registry packages | `--only-binary=:all:` does **not** stop pip running a local directory's or local archive's `setup.py` during the dry run (marker present, exit 0). For registry source-only packages it holds: refused, nothing built. `is_direct` in the report arrives too late — the argument must be refused **before** the dry run. |
| V2 | confirmed | `install[].metadata.name/.version`, `is_direct`, `requested` all present; `install` is `[]` for an already satisfied package; two packages and `-r` honoured. |
| V3 | confirmed (with two details) | `--no-build` keeps P06's marker away for `uv pip compile` **and** `uv tool install`, local paths included (unlike pip). But `uv pip compile` on a local path exits 0 and prints the bare path, no `name==version` line. |
| V4 | confirmed | `jq` count = scanner's `--all-packages` count on both trees (66 and 78), no name differs; `--registry` gives the identical lock. |
| V5 | **different in detail**, one part **contradicted** | (a) clean/findings stderr hold no gate pattern; (b) one bad `-L` → exit 127 and **empty stdout**; (c) composer incl. `packages-dev` listed; (d) a synthetic `go.mod` is read, **but a tree with no findings exits 127** (govulncheck line) unless `--no-call-analysis=go`, and `stdlib` is not in the JSON at all; (e) two `Cargo.lock` → two `results[]`; (f) a lockfile with no dependency alone → exit 128, empty stdout. |
| V6 | confirmed, with four differences in detail | Mode B command works and writes nothing; but `go env GOWORK` prints `off` when the user's own `GOWORK=off` is set, messages differ from the design's guesses, and a `replace` to a local folder only fails when the target needs it. |
| V7a | **different in detail** (verdict given by the design amendment P3; raw log in section V7a) | one `Gems to install:` block per named gem; installed gems are listed too; unknown gem exits 2 |

Fixtures kept under `tests/fixtures/add-tree/`: `pip-report-requests.json` (trimmed),
`go-list-modb.txt`, `composer-guzzle-6.5.0-dev.lock.json` (guzzle moved to `packages-dev`),
`go-synthetic-clean.mod.txt`.

---

## V1 — pip dry run with `--only-binary=:all:` and P06's fixture

Fixture (`$TMP/v1/evil/setup.py`, as in audit P06; `$TMP/v1/dep/setup.py` additionally has
`install_requires=["auditprobe-localpkg"]` and writes its own marker):

```
open("$TMP/v1/EXECUTED_BY_CHECK", "a").write("setup.py ran\n")
from setuptools import setup
setup(name="auditprobe-localpkg", version="0.0.1")
```

Python: `$TMP/v1/venv/bin/python` (a fresh venv, pip 26.2.2). Every command below is
`$TMP/v1/venv/bin/python -m pip install <args> --dry-run --quiet --report F`.

| # | Arguments | Exit | Marker | Last `ERROR:` line |
|---|---|---|---|---|
| 0 (control, today's command) | `$TMP/v1/evil` | 0 | **present** (`setup.py ran`) | — |
| a | `$TMP/v1/evil --only-binary=:all:` | 0 | **present** | — |
| a' | `$TMP/v1/evil-0.0.1.tar.gz --only-binary=:all:` (sdist of the fixture) | 0 | **present** | — |
| b | `requests --only-binary=:all:` | 0 | absent | — |
| c | `$TMP/v1/dep $TMP/v1/evil --only-binary=:all:` | 0 | **present, both** (`setup.py ran`, `dep setup.py ran`) | — |
| c2 | `$TMP/v1/dep --only-binary=:all:` (its dependency is only a local source package) | 1 | evil absent; **dep's `setup.py` ran** | `ERROR: No matching distribution found for auditprobe-localpkg` — names the dependency, not the package asked for |
| d | `docopt --only-binary=:all:` (registry package that exists only as source) | 1 | absent | `ERROR: No matching distribution found for docopt` (previous line: `Could not find a version that satisfies the requirement docopt (from versions: none)`) |
| e | `nonexistent-pkg-zzq-12345 --only-binary=:all:` | 1 | absent | `ERROR: No matching distribution found for nonexistent-pkg-zzq-12345` — identical shape to d, as the design says |

Reports of a, a' and c show `is_direct: true` for the local packages
(`{"is_direct":true,"n":"auditprobe-localpkg","v":"0.0.1"}`), so the report does flag them —
but only after the build code ran.

Each run also prints `[notice] A new release of pip is available` after the ERROR line, so
"the last non-empty stderr line" is not the ERROR line; `grep '^ERROR:'` and take the last.

**Verdict: contradicted.** Claim "runs no package build code" holds for **registry**
candidates (b, d, e: nothing runs, a source-only package is refused with exit 1) and fails
for a **local directory or local archive** given as an argument (a, a', c, c2): pip builds
the metadata of a local project regardless of `--only-binary`. D§5.2's row "a URL, a local
folder or a file as the package → NOT CHECKED" is decided from `is_direct` in the report,
which exists only after the build ran. For D6 to hold, hiveguard must refuse local paths,
archives, `file:`/URL/VCS arguments (and the same inside a `-r` file, `-e`, `-c`) by
reading the arguments **before** starting pip. Not decided here: whether this goes back to
the maintainer (V1's own "if otherwise" column says yes for the pip row as written).

## V2 — the report's shape

Venv `$TMP/v2/venv` (fresh, then `idna` installed into it for case d). All with
`-m pip install … --only-binary=:all: --dry-run --quiet --report F`.

| # | Arguments | Exit | `install[]` |
|---|---|---|---|
| a | `requests` | 0 | 5 entries: requests 2.34.2 (`requested: true`), charset-normalizer 3.5.3, idna 3.20, urllib3 2.8.0, certifi 2026.11.20 (all `requested: false`); every `is_direct: false` |
| b | `idna certifi` | 0 | 2 entries, both `requested: true` |
| c | `-r reqs.txt` (`idna`, `certifi`) | 0 | the same 2 entries |
| d | `idna` after it was installed in the venv | 0 | **`"install": []`** (the report still has `version`, `pip_version`, `environment`) |

Top-level keys: `version` (`"1"`), `pip_version`, `install`, `environment`. An `install[]`
entry has `download_info`, `is_direct`, `is_yanked`, `metadata`, `requested`;
`metadata` holds `name`, `version` (and the wheel's full metadata). Stdout is empty with
`--quiet`. Trimmed report saved as `tests/fixtures/add-tree/pip-report-requests.json`
(entry keys kept: `download_info.url`, `archive_info.hashes`, `is_direct`, `is_yanked`,
`requested`, `metadata.{metadata_version,name,version}`).

**Verdict: confirmed.** One addition to the design: the report also carries `requested`,
which tells the named packages from their dependencies without a name-folding comparison.

## V3 — uv with `--no-build` and P06's fixture

`UV_CACHE_DIR`, `UV_TOOL_DIR`, `UV_TOOL_BIN_DIR` in `$TMP/v3`. Fixture is
`$TMP/v1/evil` (same `setup.py`).

| # | Command | Exit | Marker | Message / output |
|---|---|---|---|---|
| control | `printf '%s\n' $TMP/v1/evil \| uv pip compile - -o a0.txt --quiet` | 0 | **present** | — |
| a | the same with `--no-build` | 0 | absent | `a.txt` holds only the header and the bare path `$TMP/v1/evil` — **no `name==version` line** |
| b | `echo requests \| uv pip compile - -o b.txt --quiet --no-build` | 0 | absent | `certifi==2026.11.20`, `charset-normalizer==3.5.3`, `idna==3.20`, `requests==2.34.2`, `urllib3==2.8.0` (each with `# via requests` lines) |
| c | `uv tool install --no-build $TMP/v1/evil` | 1 | absent | `error: Building source distributions is disabled, but attempted to build 'auditprobe-localpkg'`; nothing in the tool folders |
| c0 (control, temp tool folder) | `uv tool install $TMP/v1/evil` | 2 | **present** | `Building … Built …`, `No executables are provided by package`, `error: Failed to install entrypoints` |
| d | `echo docopt \| uv pip compile - -o d.txt --quiet --no-build` | 1 | absent | `error: No solution found when resolving dependencies … Because all versions of docopt have no usable wheels … hint: Wheels are required for 'docopt' because building from source is disabled for all packages (i.e., with '--no-build')` |

**Verdict: confirmed.** `--no-build` keeps the marker away for both commands, and — unlike
pip — also for a local directory, so `uv` does not have pip's hole. Two details for T13:
(1) `uv pip compile --no-build` accepts a local path with exit 0 and no pinned line, so
the list would be missing it; the "minimum = number of pinned lines" check catches it only
if the minimum counts the argument (a spec with a path is refused up front by 5.3 anyway).
(2) The failure message for a source-only package is long and multi-line; the first line
that starts `error:` is `error: No solution found when resolving dependencies`, the useful
line is the `hint:`.

## V4 — npm `--package-lock-only` against the scanner's count

Run from zsh with the supply-chain guard sourced (`source ~/bin/bumblebee-guard.sh`), npm
cache in `$TMP/v4/npmcache`. In each folder: `package.json` =
`{"name":"hiveguard-resolve","private":true}`. Command:
`npm install <specs> [--registry https://registry.npmjs.org] --package-lock-only --ignore-scripts --no-audit --no-fund`.
Count: `jq '[.packages|to_entries[]|select(.key!="" and (.value.link!=true))]|length' package-lock.json`.
Scanner: `osv-scanner scan source --all-packages --format json -L package-lock.json`.

| Tree | Registry flag | npm exit | files written | `jq` count | scanner lists | scanner exit | names that differ |
|---|---|---|---|---|---|---|---|
| `express left-pad` | none | 0 | `package.json`, `package-lock.json` (+ npm's stdout/stderr captures) | 66 | 66 | 0 | none (sorted `name@version` lists identical) |
| `express left-pad` | `--registry https://registry.npmjs.org` | 0 | same | 66 | 66 | 0 | none |
| `eslint` | none | 0 | same | 78 | 78 | 0 | none |
| `eslint` | `--registry …` | 0 | same | 78 | 78 | 0 | none |

`lockfileVersion` 3 in all four; no `node_modules` created; the scanner answered normally
(no 403) on the first attempt every time. Through the guard function the run additionally
prints `✅ bumblebee: clean — running the deferred lifecycle scripts` / `rebuilt
dependencies successfully` on stderr — noise to expect if the user's shell function is in
the path, and a sign that hiveguard's resolver must call the real npm binary (or filter that
text out of its "first line matching `npm error`" logic; the lines contain no `npm error`).

**Verdict: confirmed** for both counts on two trees, and `--registry` is honoured. The
two-tree sample is small; the count excludes only `""` and `link: true`, and nothing
else needed excluding.

## V5 — the scanner

All runs: `osv-scanner scan source --all-packages --format json -L <file>`; osv.dev was
reachable on the first attempt in every run that needs it (no HTTP 403 seen in this
part, so no retries were needed for the network; see (b) for exit 127 that is not a 403).

**(a) stderr of a clean and a findings run.** Clean (the express + left-pad lock, 66
packages): exit 0, stderr exactly three lines:

```
Starting filesystem walk for root: /
Scanned $TMP/v5/a_clean/package-lock.json file and found 66 packages
End status: 0 dirs visited, 1 inodes visited, 1 Extract calls, 978.5µs elapsed, 978µs wall time
```

Findings (a one-package npm lock pinning lodash 4.17.4): exit 1, the same three lines
("found 1 package"). Count of gate patterns (`Error during`, `failed to query`,
`client error`, `rpc error`) in either: **0**. **Confirmed** for these two. Not confirmed
for Go: see (d).

**(b) two `-L`, one unusable.** First is the 66-package lock; second is:

| Second `-L` | Exit | stdout | stderr (relevant) |
|---|---|---|---|
| path does not exist | 127 | **empty (0 bytes)** | `failed to resolve path: stat $TMP/v5/does-not-exist/package-lock.json: no such file or directory` — no gate pattern |
| file `chmod 000` | 127 | **empty** | `Scanned … b2ok/package-lock.json … found 66 packages` then `Error during extraction: (extracting as javascript/packagelockjson) …/b2bad/package-lock.json: … permission denied` and `extraction failed on specified lockfile` |
| file is not JSON | 127 | **empty** | the same two lines, `… could not extract: invalid character 'h' in literal true (expecting 'r')` |

Each was run three times (my retry loop treated exit 127 as a possible 403); the three
results were identical, none contained 403 text. **Different in detail from what rule 1/5
might assume:** one unusable file voids the whole run — the good lockfile's result is **not**
printed (stdout empty, not partial JSON). So "partial results" cannot occur; rule 1 (exit 0
or 1) already rejects all three, rule 5 additionally catches the last two but **not** the
missing-path case (`failed to resolve path` is not in the pattern list — harmless because of rule 1).

**(c) composer.** `composer-guzzle-6.5.0.lock.json` copied as `composer.lock`: exit 1,
`found 5 packages`, 5 listed, 2 with findings. The same lock with `guzzlehttp/guzzle` moved
into `packages-dev` (4 in `packages`, 1 in `packages-dev`; saved as
`composer-guzzle-6.5.0-dev.lock.json`): exit 1, **5 listed**, identical set including
`guzzlehttp/guzzle@6.5.0`. **Confirmed**: `packages-dev` is listed.

**(d) hand-written `go.mod`** (`module hiveguard.invalid/resolve`, `go 1.27.3`, a `require`
block with `rsc.io/quote v1.5.2`, `rsc.io/sampler v1.3.0`, `golang.org/x/text v0.0.0-20170915032832-14c0d48ead0c`):

- Read: yes. 3 packages listed (ecosystem `Go`); `golang.org/x/text` has 8 findings → exit 1.
  The stderr says `found 4 packages` while the JSON lists **3**: the extra one is not in
  the JSON in any run (`grep -i stdlib` over every Go output: nothing). **The origin of a
  `stdlib` version is not established** — with synthetic files it never appears; the `go`
  line (`1.27.3`, `1.21.0`, `1.16`) made no difference, and a `toolchain` line was accepted.
  Consequence: the minimum for a Go lockfile must be the number of modules, not the
  scanner's "found N packages" figure; the existing fixture `advisory-details.json` has
  `stdlib` entries without a version from a real project, so a `stdlib` entry exists in
  other conditions — not reproduced here.
- **Contradicts rule 1:** stderr also has
  `Failed to run code analysis (govulncheck) on '…/go.mod' because govulncheck: no packages matched the provided patterns` / `(the Go toolchain is required)`.
  When the tree has **no findings** the exit code is **127** with valid JSON on stdout
  (`go.mod` with only `rsc.io/quote`: exit 127, 1 listed; with `quote` and `sampler`: 127;
  with no `require` at all: exit 0, 0 listed). With findings it is 1, as expected. So a
  clean synthetic Go tree would fail the gate on rule 1 (127 is not 0 or 1).
  **With `--no-call-analysis=go`** the same files give exit 0 (clean) / 1 (findings), the
  full list, and no govulncheck line. (A bare `--no-call-analysis` without `=go` swallowed
  the next flag and listed nothing — the value is required.)

**(e) two `Cargo.lock` (`cargo-time.lock.toml` copied to `e1/Cargo.lock` and `e2/Cargo.lock`)
in one run:** exit 1, **two** `results[]` entries, `source.path` = the two different
paths, 7 packages each. **Confirmed.**

**(f) a `package-lock.json` of a project with no dependency** (`packages` has only `""`):
alone → exit **128**, stdout empty, stderr `Scanned … found 0 packages` +
`No package sources found, --help for usage information.` (no error-pattern line).
Together with a normal lock in one run (either order) → exit 1, the empty file simply has
**no `results[]` entry**, no error line. **Different in detail from rule 3's note:** the
baseline-with-no-dependency case reads without an error line only when listed next to
another lockfile; alone it is exit 128 and must not be read as a failed scan. A *new*
lockfile with no entry is correctly caught by rule 3 (its minimum is ≥ 1).

**Verdict V5: different in detail** for (b), (f); **contradicted** for the exit code on a
clean synthetic Go tree (d); confirmed for (a), (c), (e). Corrective facts for T1/T7: use
`--no-call-analysis=go` for the Go run (or call the scanner without it and accept 127 only
when stderr contains exactly the govulncheck line and JSON is valid — less safe); minimum
for Go = modules, not "found N".

## V6 — go, mode B

Environment of every call: `GOMODCACHE=$TMP/v6/modcache GOFLAGS=-modcacherw GOTOOLCHAIN=local GOWORK=off`
(plus temp `GOCACHE`, `GOBIN`, `GOTMPDIR`). Run from zsh with the guard sourced for the
module-changing commands (`go mod tidy`). Module `example.invalid/proj`, `require rsc.io/quote v1.5.2`
with indirect `golang.org/x/text v0.0.0-20170915032832-14c0d48ead0c` and `rsc.io/sampler v1.3.0`.
`go.mod` + `go.sum` copied to `$TMP/v6/work/copy/`. Template `TPL`:
`{{.ImportPath}} {{with .Module}}{{.Path}} {{.Version}} main={{.Main}}{{with .Replace}} replace={{.Path}} {{.Version}}{{end}}{{end}}`.
Command: `go list -mod=readonly -deps -f "$TPL" <target>` in the copy.

| Case | Target | Exit | Result |
|---|---|---|---|
| (a) package of a required module | `rsc.io/quote` | 0 | the whole dependency list; standard-library packages print an empty module; module lines: `golang.org/x/text/internal/tag golang.org/x/text v0.0.0-2017… main=false`, `golang.org/x/text/language …`, `rsc.io/sampler rsc.io/sampler v1.3.0 main=false`, `rsc.io/quote rsc.io/quote v1.5.2 main=false`. Also `rsc.io/sampler` as target: 0. Saved: `go-list-modb.txt` |
| (b) package of no required module | `golang.org/x/tools/cmd/stringer` | 1 | stderr (one line): `cannot find module providing package golang.org/x/tools/cmd/stringer: import lookup disabled by -mod=readonly`. Without `-mod=readonly` (control): exit 1, `no required module provides package golang.org/x/tools/cmd/stringer; to add it:\n\tgo get golang.org/x/tools/cmd/stringer` — also not written; both leave `go.mod`/`go.sum` unchanged |
| (c) target in the main module (copy has no source) | `example.invalid/proj` | 1 | `cannot find module providing package example.invalid/proj: import lookup disabled by -mod=readonly` — the same message as (b); not distinguishable by text |
| (d) `replace … => ../localdep` (local folder) and `replace rsc.io/sampler v1.3.0 => rsc.io/sampler v1.3.1` | original project, targets `rsc.io/quote example.invalid/localdep` | 0 | `rsc.io/sampler rsc.io/sampler v1.3.0 main=false replace=rsc.io/sampler v1.3.1`; `example.invalid/localdep example.invalid/localdep v0.0.0 main=false replace=../localdep ` (the local replacement has **empty version**, the only mark of "a folder") |
| (d) same go.mod/go.sum in a copy where `../localdep` is absent | `rsc.io/quote` | 0 | works — the missing replacement folder matters only when a needed package comes from it; the listing still shows the `replace=` of sampler |
| (d) same copy | `example.invalid/localdep` | 1 | `example.invalid/localdep@v0.0.0: replacement directory ../localdep does not exist` |

`go env GOMOD` / `GOWORK`:

| Where | `GOMOD` | `GOWORK` with the probe's `GOWORK=off` | `GOWORK` with the variable unset |
|---|---|---|---|
| inside the module | `$TMP/v6/work/copy/go.mod` | `off` | empty |
| outside any module | `/dev/null` | `off` | empty |
| inside a folder under a `go.work` | — | — | `$TMP/v6/work/ws/go.work` |

`go install rsc.io/quote` (no version), outside a module, `GOBIN=$TMP/v6/gobin`: exit 1,
```
go: 'go install' requires a version when current directory is not in a module
	Try 'go install rsc.io/quote@latest' to install the latest version
```
Same for a main package (`golang.org/x/tools/cmd/stringer`). `GOBIN` was not created.
Control `go install rsc.io/quote@v1.5.2`: exit 1, `package rsc.io/quote is not a main package`.

Checksums of the copied files before and after all of the above (all runs in the copy):
```
43c10e7dd724c0593d2e48deb7413fff1e7b696fbb3bda6db968e1dfe1eebf9d  copy/go.mod
9ecaf40454f07b7c5c384751d5acbe7383e50b876b97c4f6d124ad5bd5153e6d  copy/go.sum
```
identical; the copy still holds only those two files.

**Verdict: confirmed** — the command, its exit codes and "nothing written" hold; the
refusal of `go install pkg` outside a module is exactly as designed. **Different in detail,
for T7:** (1) step 1 of mode B (`go env GOWORK` non-empty → NOT CHECKED) must run in the
user's own environment: with the variable set to `off` (a legitimate user setting, also the
check's own) the command prints `off`, which is non-empty — treat `off` as empty;
(2) "not provided by any required module" and "target in the main module" produce the same
message under `-mod=readonly`, so the design's separate NOT CHECKED text for the main module
must come from comparing the target with the module path, not from the message;
(3) a module replaced by a local folder is recognised by `Replace.Version` being empty (in
the template `replace=<path> ` with a trailing space); (4) a missing replacement folder only
fails when the target needs a package from it, with `replacement directory … does not exist`.

## V7a — gem

The probe agent stopped before writing this section; the raw log of its runs is recorded
here unedited by the orchestrator (host RubyGems; case c with `GEM_HOME`/`GEM_PATH` set to
an empty temp folder). No verdict was written by the probe agent: **verdict to be given by
the design amendment (P3)** together with V7b (Docker, RubyGems 3.5.22), which observed the
same shape: one `Gems to install:` header per named gem, repeated lines across blocks, an
already installed gem still listed, an unknown gem exits 2.

**Verdict (given by P3, 2026-12-01): different in detail.** The claim "the `--explain`
list can be transferred into a lockfile" holds; the details differ from the design's
third version: one header per named gem (not one per run), lines repeated across
blocks, a named gem that is already installed is still listed (so there is no empty
list for a named gem), an unknown gem exits 2 with an `ERROR:` line. Consequences are
in the design, section 5.4. Not established by this probe or by V7b: whether an
installed gem that is *not* named is listed — follow-up probe G2.

```
[a_two] start 21:03:13: gem install --explain rack sinatra
[a_two] rc=0 elapsed=71s
-- stdout:
Gems to install:
  rack-3.2.9
Gems to install:
  tilt-2.10.0
  rack-3.2.9
  base64-0.3.0
  rack-session-2.1.2
  logger-1.7.0
  rack-protection-4.2.2
  mustermann-3.1.1
  sinatra-4.2.2
-- stderr:
[b_installed] start 21:04:24: gem install --explain CFPropertyList
[b_installed] rc=0 elapsed=22s
-- stdout:
Gems to install:
  base64-0.3.0
  nkf-0.3.0
  rexml-3.4.2
  CFPropertyList-4.0.0
-- stderr:
[b2_installed_plus_new] start 21:04:46: gem install --explain CFPropertyList rack
[b2_installed_plus_new] rc=0 elapsed=27s
-- stdout:
Gems to install:
  base64-0.3.0
  nkf-0.3.0
  rexml-3.4.2
  CFPropertyList-4.0.0
Gems to install:
  rack-3.2.9
-- stderr:
[c_emptyhome] start 21:05:13: gem install --explain rack sinatra
[c_emptyhome] rc=0 elapsed=28s
-- stdout:
Gems to install:
  rack-3.2.9
Gems to install:
  tilt-2.10.0
  rack-3.2.9
  base64-0.3.0
  rack-session-2.1.2
  logger-1.7.0
  rack-protection-4.2.2
  mustermann-3.1.1
  sinatra-4.2.2
-- stderr:
[c2_emptyhome_unknown] start 21:05:41: gem install --explain zzq-no-such-gem-12345
[c2_emptyhome_unknown] rc=2 elapsed=23s
-- stdout:
-- stderr:
ERROR:  Could not find a valid gem 'zzq-no-such-gem-12345' (>= 0) in any repository
emptyhome listing after:
total 0
drwxr-xr-x   2 mh  staff   64 Dec  1 21:03 .
drwxr-xr-x  14 mh  staff  448 Dec  1 21:05 ..
```
