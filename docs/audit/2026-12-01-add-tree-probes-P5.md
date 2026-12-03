# Add full-tree probes P5 — python on the host (Y1, Y2, Y3, U1, U2)

Run 2026-12-01 on macOS (arm64): pip 26.2.2 (inside a throwaway venv), Homebrew
`python3` 3.15.2, uv 0.13.6, osv-scanner from `/opt/homebrew/bin`. Claims tested are
those of `docs/superpowers/specs/2026-11-29-add-full-tree-design.md` section 9 (Y1-Y3,
U1, U2), with 4.1, 5.2 and 5.3. `$TMP` = `$HOME/.claude/jobs/<job>/tmp/probe-P5`.
All installs were real but inside venvs and uv projects under `$TMP`. `UV_CACHE_DIR=$TMP/uvcache`
for every uv command. Nothing was installed into Homebrew Python or any global place.
Shell functions for `pip`/`python3`/`uv` come from the supply-chain and hiveguard guards
(the bumblebee guard was sourced before each run; nothing exited 127).

## Summary

| Id | Verdict |
|---|---|
| Y1 | confirmed |
| Y2 | different in detail (dry run on Homebrew Python is NOT refused; the refusal comes only at a real install) |
| Y3 | confirmed |
| U1 | different in detail, with one claim contradicted: `--no-build` does not stop uv from running the project's own build backend (dynamic metadata); `uv add` also silently rewrites an existing pin |
| U2 | different in detail (the scanner lists an editable root and workspace members that the registry-only count excludes; the count is never lower) |

## Y1 — pip dry run in a throwaway venv changes nothing

Commands (zsh, cwd `$TMP`):

```
python3 -m venv V                                              # rc=0
V/bin/python -m pip install 'urllib3==1.25.11' --only-binary=:all: --quiet   # rc=0, real install into V
( cd V/lib && find . -type f -exec shasum {} + | sort -k2 ) > before.txt     # 967 files
VIRTUAL_ENV=$TMP/V V/bin/python -m pip install requests --only-binary=:all: --dry-run --quiet --report F.json   # rc=0
( cd V/lib && find . -type f -exec shasum {} + | sort -k2 ) > after.txt
cmp before.txt after.txt                                        # equal
```

Also compared name + mtime of every file and link under `V/` before and after: equal.

Report (`jq -r '.install[]|"\(.metadata.name)==\(.metadata.version) direct=\(.is_direct)"' F.json`):

```
requests==2.34.2 direct=false
charset-normalizer==3.5.3 direct=false
idna==3.20 direct=false
urllib3==2.8.0 direct=false        # V had urllib3==1.25.11: the report lists the UPGRADE
certifi==2026.11.20 direct=false
```

Keys of an `install[]` entry: `download_info, is_direct, is_yanked, metadata, requested`.
Note: `is_direct` is false even for the package named on the command line; the field that
marks it is `requested: true` (requests only). `is_direct` is true only for URL / file specs
(not exercised here; that belongs to P1/V2).

`sys.prefix` one-liner:

```
$ V/bin/python -c 'import sys; print(sys.prefix); print(sys.prefix != sys.base_prefix)'
$TMP/V
True
$ /opt/homebrew/bin/python3 -c '...same...'
/opt/homebrew/opt/python@3.15/Frameworks/Python.framework/Versions/3.15
False
```

Side facts: with `--quiet`, pip still printed `WARNING: Cache entry deserialization failed,
entry ignored` and a `[notice] A new release of pip` block on stderr (rc stays 0). The
output contract of 5.2 must not treat stderr as clean. Fixture:
`tests/fixtures/add-tree/pip-report-upgrade-urllib3.json` (trimmed report).

**Verdict: confirmed.** The listing is byte-identical, the replaced `urllib3` 2.8.0 is in
`install[]`, and the prefix one-liner gives the two outputs the design expects.

## Y2 — Homebrew Python and an environment made by uv

```
/opt/homebrew/bin/python3 -m pip install requests --only-binary=:all: --dry-run --report Y2.json   # rc=0
```

Output ended `Requirement already satisfied: certifi>=2023.5.7 in /opt/homebrew/lib/python3.15/site-packages ...`
and `Would install charset-normalizer-3.5.3 idna-3.20 requests-2.34.2 urllib3-2.8.0`.
Same with `--quiet`: rc=0, report written. The report lists those four (certifi is already
installed there and absent from `install[]`, as D§5.2 says).

The interpreter does carry the marker
`.../python@3.15/.../lib/python3.15/EXTERNALLY-MANAGED`, but **the dry run ignores it**.
The refusal appears only at a state-changing command. To see it without installing
anything, `python3 -m pip uninstall -y nonexistent-pkg-xyz` (refused before doing
anything), rc=1:

```
error: externally-managed-environment
× This environment is externally managed
╰─> To install Python packages system-wide, try brew install xyz ...
note: If you believe this is a mistake, ... passing --break-system-packages.
hint: See PEP 668 for the detailed specification.
```

(I did not run a real `pip install` on Homebrew Python; that would have touched the system
interpreter if the refusal had not fired. The refusal text and exit code were taken from
`uninstall`, which goes through the same externally-managed check. Treat the exit code of a
refused real install as "same check, not observed on install itself".)

uv venv:

```
cd $TMP/ytmp && uv venv U                    # rc=0   (Using CPython 3.13.12)
U/bin/python -m pip --version                # rc=1   .../U/bin/python: No module named pip
U/bin/python -m pip install requests --only-binary=:all: --dry-run --quiet --report x.json   # rc=1, same message
cat U/pyvenv.cfg
  home = $HOME/.local/share/uv/python/cpython-3.13-macos-aarch64-none/bin
  implementation = CPython
  uv = 0.13.6
  version_info = 3.13
  include-system-site-packages = false
```

**Verdict: different in detail.** The design says "a dry run that passes and an install that
is refused is exit 4": that is the case, and the dry run in fact always passes on Homebrew
Python, so the NOT CHECKED branch "a refused dry run" never fires for this interpreter; the
refusal is met only at install time. The uv line in `pyvenv.cfg` (`uv = 0.13.6`) and the
"No module named pip" message (rc=1) are as designed.

## Y3 — files in the current folder do not change pip's report

Folder with `requirements.txt` = `idna==2.0` and `pyproject.toml` with
`dependencies = ["idna<3"]`:

```
cd $TMP/y3 && $TMP/V/bin/python -m pip install requests --dry-run --report with.json    # rc=0
cd $TMP/y3b (empty) && same, without.json                                                # rc=0
```

Both reports: `requests==2.34.2, charset-normalizer==3.5.3, idna==3.20, urllib3==2.8.0,
certifi==2026.11.20`. A name+version diff of the two reports is empty.

**Verdict: confirmed.** idna is 3.20 with and without the two files.

## U1 — `uv add --no-sync --no-build` in a project copy

Fixture: `uv init --name u1proj --no-workspace .` then `uv add 'idna<3'` (real; created
`.venv`, `uv.lock`, idna 2.10). Copy = `pyproject.toml`, `uv.lock`, `.python-version` only.
Note: `uv init` wrote the git user's name and email into `[project] authors`; the fixtures
below do not contain them (lockfiles only).

**Main case** (cwd = copy, `UV_PROJECT_ENVIRONMENT=$TMP/u1/env1`):

```
uv add requests --no-sync --no-build        # rc=0   "Resolved 6 packages in 546ms"
```

- Files written: `pyproject.toml` (added `requests>=2.34.2`) and `uv.lock`; nothing else
  in the copy (file listing diff: only those two checksums changed).
- Environment: `$TMP/u1/env1` was **not created**, no `.venv` in the copy.
- Pin kept: idna stays 2.10 in `uv.lock`.
- The project's own source was not needed (no `src/`, no README, in the copy).
- Real project untouched (checksums equal).
- Fixtures: `uv-project-before-add.lock.toml`, `uv-project-after-add.lock.toml`.

**P06 source fixture as a dependency** (`setup.py` writes `$TMP/u1/MARKER-setup-ran`):

| Command | rc | Result | Marker |
|---|---|---|---|
| `uv add ../srcpkg --no-sync --no-build` | 2 | `error: Building source distributions is disabled` | absent |
| `uv add 'srcpkg @ ../srcpkg' --no-sync --no-build` | 1 | `Failed to build srcpkg @ file://... / Building source distributions for srcpkg is disabled`, hint `provide the --frozen flag` | absent |
| contrast: `uv add ../srcpkg --no-sync` (no `--no-build`) | 0 | `Resolved 3 packages` | **present** |
| registry source-only: `uv add pycrypto --no-sync --no-build` | 1 | `Because all versions of pycrypto have no usable wheels ...`; hint `Wheels are required for pycrypto because building from source is disabled for all packages (i.e., with --no-build)` | n/a |

**Dynamic metadata** (`dynamic = ["version"]`, setuptools backend, only `pyproject.toml`
copied, `--no-build`):

```
uv add requests --no-sync --no-build        # rc=1
error: Failed to add dependencies
  cause: Failed to build `dynproj @ file://...`
  cause: The build backend returned an error
  cause: Call to `setuptools.build_meta.get_requires_for_build_editable` failed (exit status: 1)
  ... ModuleNotFoundError: dynproj
hint: Build failures usually indicate a problem with the package or the build environment
hint: If you want to add the package regardless of the failed resolution, provide the `--frozen` flag
```

So `--no-build` did **not** make uv refuse: it started the project's own build backend
(setuptools, downloaded into uv's build cache) and the failure comes from that backend.
With a `setup.py` present next to such a `pyproject.toml` and `--no-build`, the same command
returned rc=0 and **`setup.py` ran** (`MARKER-dyn-setup-ran` written; it also left a
`dynm.egg-info` folder in the project). Under 4.1 `setup.py` is not copied, so in a copy the
backend finds no code of the project, but uv still executes a backend and any
`backend-path` / `requires` of the manifest. A dynamic project cannot be resolved from
`pyproject.toml` alone, as 5.3 says; the message is the backend's traceback, not a uv
refusal.

**Workspace** (root + `member`, `pyproject.toml` files, `uv.lock`, `.python-version` copied;
`uv lock` run first in a full tree to create the lock):

| Where / command | rc | Result |
|---|---|---|
| root, `uv add requests --package wsmember --no-sync --no-build` | 0 | `Resolved 7 packages`; `requests>=2.34.2` in `member/pyproject.toml` only |
| root, no `--package` | 0 | added to the root `pyproject.toml` |
| `member/` folder, no flags | 0 | found the workspace root above, added to `member/pyproject.toml`, updated the ROOT `uv.lock`; files in tree unchanged otherwise (4 files) |

No environment created in any of them. Fixture: `uv-workspace-after-add-member.lock.toml`.

**Unknown package:** `uv add this-package-does-not-exist-hg-probe-zz --no-sync --no-build`
rc=1: `Because this-package-does-not-exist-hg-probe-zz was not found in the package
registry and your project depends on ...`. Files in the copy: checksums unchanged.

**Conflicting spec:**

- `uv add 'idna>=3'` onto a project that has `idna<3`: rc=0, `Resolved 2 packages`. uv
  **replaced** the existing requirement in `pyproject.toml` (`"idna>=3"`) and re-locked
  idna to 3.20. This is not a conflict to uv; a pinned version DID move.
- `uv add 'urllib3>=2.0' 'urllib3<2'` (two specs of one name in one call): rc=0, uv kept
  only `urllib3<2`.
- A real conflict (project depends on `urllib3<1.20`, add `requests>=2.34`): rc=1,
  `Because requests>=2.34.0 depends on urllib3>=1.26,<3 and your project depends on
  urllib3<1.20 ... unsatisfiable`.

**Outside a project** (empty folder): rc=2, `error: No \`pyproject.toml\` found in current
directory or any parent directory`.

**Verdict, by claim:**

- writes only `pyproject.toml` and `uv.lock`, no environment, pins stay, no project source
  needed, unknown package fails with rc=1, outside-project rc=2, workspace from root with
  `--package` and from the member: **confirmed**.
- no build code (P06): **confirmed for a dependency** (source-only dependency refused,
  marker absent); **contradicted for the project itself**: with `--no-build` uv still runs
  the project's own build backend when the version is dynamic, and then executes
  `setup.py` if there is one. The design's "with `--no-build` uv refuses" is wrong; the
  failure is the backend's own error. Handle by detecting `dynamic` in a copied
  `pyproject.toml` before calling uv, or by accepting the backend traceback as the message.
- "pinned versions stay": **different in detail**: stays for transitive and for specs that
  are compatible; a spec for a name already in the project **replaces** the project's own
  requirement (`idna>=3` over `idna<3`). The gate should treat a spec naming an existing
  direct dependency as a changed version (not "already in the project").

## U2 — the scanner on `uv.lock`

`osv-scanner scan source --all-packages --format json -L <lock>`; first attempt each time,
no 403. rc=1 where a finding exists (idna 2.10), rc=0 otherwise. Count rule of D§5.3 =
`[[package]]` blocks whose `source` is a `registry`:

| Lock | `[[package]]` blocks | registry | scanner lists | Names that differ |
|---|---|---|---|---|
| u1 project (root `editable = "."`) | 6 | 5 | 6 | the root `u1proj==0.1.0` is listed |
| larger project (`fastapi httpx rich pydantic jinja2 sqlalchemy`, root `virtual = "."`) | 23 | 22 | 22 | none; the virtual root is **not** listed |
| workspace (root `virtual = "."`, member `virtual = "member"`, 2 registry packages) | 4 | 2 | 3 | the member `wsmember==0.1.0` is listed; the virtual root `wsroot` is not |

Scanner's `Scanned .../uv.lock file and found N packages` equals the "scanner lists"
column in all three. The scanner never lists fewer than the registry count, so the minimum
of 5.3 holds; it is below the scanner's count when the root is editable or when a
workspace member exists.

**Verdict: different in detail.** The count rule is safe as a minimum but not an equality:
an editable root and workspace members (`virtual = "member"`) are listed as packages,
a virtual root is not. Required names / baseline logic must not assume the project itself
or its members are absent from `results[].packages`.

## Fixtures written

`tests/fixtures/add-tree/uv-project-before-add.lock.toml`,
`uv-project-after-add.lock.toml`, `uv-workspace-after-add-member.lock.toml`,
`pip-report-upgrade-urllib3.json`. They contain no personal data (checked with grep for the
name, mail domain, `/Users` and the temp path).
