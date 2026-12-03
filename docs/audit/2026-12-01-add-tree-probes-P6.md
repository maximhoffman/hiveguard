# Add full-tree probes P6 — pip configuration, uv build backends, go module path (Y4, U3, G1)

Run 2026-12-01 on macOS (arm64): pip 26.2.2 (inside a throwaway venv, called as
`$TMP/V/bin/python -m pip`), Homebrew `python3` 3.15.2, uv 0.13.6, go 1.27.3.
Claims tested are those of `docs/superpowers/specs/2026-11-29-add-full-tree-design.md`
section 9.3 (Y4, U3, G1) with 5.2, 5.3 and 5.6. `$TMP` =
`$HOME/.claude/jobs/<job>/tmp/probe-P6`. Nothing was installed anywhere but into
throwaway venvs, temp projects and a temp module cache under `$TMP`. The pip dry runs
used the venv's own interpreter, so the shell-function guard (`pip`) was not in the path
and was not bypassed: no command here needed it. No personal data is in this document.

## Summary

| Id | Verdict |
|---|---|
| Y4 | confirmed (key names and the three reach claims hold); one addition that matters for T5: a `requirement` or `editable` setting makes every pip run fail before any build code runs, so the stop is for clarity, not for safety |
| U3 | confirmed for static projects and static workspaces (no backend starts, with or without `--no-build`); a backend starts as soon as any project of the workspace has `dynamic`, and `--no-build-package` / `--no-editable` do not prevent it — the `dynamic` stop must read every `pyproject.toml` in the copy |
| G1 | confirmed: `go mod edit -json` gives `.Module.Path`, writes nothing, works under `-mod=mod`, in a sub-folder and in a workspace; an empty path with exit 0 is possible and must count as unreadable |

## Y4 — pip configuration

pip's own configuration was empty on this machine before the probe (`pip config debug`:
no file exists in the global, site or user locations, no `PIP_*` variable). Every scenario
below sets exactly one source and removes it afterwards.

### Y4-1 What `pip config list` prints

Config file (`PIP_CONFIG_FILE=$TMP/y4/pip.conf`, `[global]` and `[install]` sections):

```
$ $TMP/V/bin/python -m pip config list          # rc=0
global.constraint='$TMP/y4/constraints.txt'
global.only-binary=':all:'
install.config-settings='a=b'
install.editable='$TMP/y4'
install.find-links='$TMP/y4'
install.no-binary='nothing-here'
install.no-index='false'
install.requirement='$TMP/y4/reqs.txt'
install.use-pep517='true'
:env:.config-file='$TMP/y4/pip.conf'
```

Environment variables (`PIP_CONSTRAINT`, `PIP_ONLY_BINARY`, `PIP_REQUIREMENT`,
`PIP_NO_BINARY`, `PIP_FIND_LINKS`, `PIP_NO_INDEX`, `PIP_USE_PEP517`,
`PIP_CONFIG_SETTINGS`, `PIP_EDITABLE`; rc=0):

```
:env:.config-settings='a=b'
:env:.constraint='$TMP/y4/constraints.txt'
:env:.editable='$TMP/y4'
:env:.find-links='$TMP/y4'
:env:.no-binary='foo'
:env:.no-index='0'
:env:.only-binary=':all:'
:env:.requirement='$TMP/y4/reqs.txt'
:env:.use-pep517='1'
```

Facts for the reader: a value from a file is `<section>.<key>='<value>'`, from the
environment `:env:.<key>='<value>'` (the prefix is literally `:env:`); the key is the
long option name without `--`, so all eight keys of 5.2 (`requirement`, `constraint`,
`editable`, `find-links`, `no-binary`, `no-index`, `use-pep517`, `config-settings`)
exist under exactly those names. The section is `global` or `install`; a rule that
looks at the text after the last `.` and before `=` sees both. `PIP_CONFIG_FILE` itself
is listed (`:env:.config-file`), and `pip config debug` names the file and says
`exists: True`. A value is printed even when it is switched off (`no-index='false'`,
`PIP_NO_INDEX=0` → `'0'`): presence of the key is the only safe test, not its value.
Empty configuration → no output, rc=0.

Verdict (names and listing): confirmed.

### Y4-2 A constraint or requirement file from the configuration reaches the dry run

Dry run: `$TMP/V/bin/python -m pip install <pkg> --only-binary=:all: --dry-run --quiet --report F`
(rc=0 each time); `idna` shown, other entries unchanged.

| Setting | Named package | `idna` in the report |
|---|---|---|
| none | `requests` | 3.20 |
| `PIP_CONSTRAINT` → file with `idna==2.10` | `requests` | **2.10** |
| config file `[global] constraint` → same file | `requests` | **2.10** |
| config file `[install] requirement` → file with `idna` | `certifi` | report has `certifi` **and `idna` 3.20** |
| `PIP_REQUIREMENT` → same file | `certifi` | `certifi` and `idna` 3.20 |

So a constraint and a requirement file set by configuration both change what the dry
run resolves, without appearing on the command line. Verdict: confirmed.

### Y4-3 The prebuilt-only switch together with configuration

`docopt` exists only as a source archive; the control without any switch resolves
(rc=0). Commands as above, report path omitted:

| Scenario | rc | Result |
|---|---|---|
| `PIP_ONLY_BINARY=:all:` and no switch on the command line, `docopt` | 1 | `ERROR: No matching distribution found for docopt` — the environment variable alone is honoured |
| control: no switch, no configuration, `docopt` | 0 | `docopt==0.6.2` (source archive read) |
| command-line `--only-binary=:all:` and `PIP_NO_BINARY=:all:`, `requests` | 0 | resolves from wheels: the command-line switch wins |
| same, `docopt` | 1 | `No matching distribution found` |
| command-line switch and config file `[install] no-binary = :all:`, `docopt` | 1 | same |
| command-line switch and `PIP_NO_BINARY=docopt`, `docopt` | 1 | same |

In no row did `no-binary` from the configuration make pip accept a source archive over
the command-line switch. Verdict: confirmed.

### Y4-4 What a configured local folder does (the case the stop exists for)

Fixture: a local source package whose `setup.py` appends to a marker file (`$TMP/y4/pkg`).
Control: the folder on the command line with the switch:

```
$ pip install $TMP/y4/pkg --only-binary=:all: --dry-run --quiet --report F      # rc=0
hgmarker==0.1 (is_direct: true)       MARKER PRESENT (build code ran)
```

Same folder reached through configuration, command line `certifi --only-binary=:all:`:

| Setting | rc | Message | Marker |
|---|---|---|---|
| `PIP_REQUIREMENT` → file naming the folder | 1 | `ERROR: Failed to build 'file://$TMP/y4/pkg' when installing build dependencies` | absent |
| `PIP_EDITABLE` → the folder | 1 | same | absent |
| config file `[install] requirement` → same file | 1 | same | absent |
| config file `[install] editable` → the folder | 1 | same | absent |

Why: pip starts its build environment by running pip again; that inner pip inherits the
same variable or reads the same file, so it tries to install the folder into its own
build environment and fails before `setup.py` runs. This is an observation of pip 26.2.2
on one fixture, not a guarantee: the inner pip failed here, but the dry run did start
the build machinery. The stop in 5.2 stays right (a clean failure is not a check); it is
not what keeps the user safe in this build of pip.

Verdict (the claim "the switch together with them"): confirmed; difference in detail
as stated.

### Y4 — result for the design

Confirmed: read `<python> -m pip config list` plus the `PIP_*` environment; stop on the
eight keys by name, whatever the section, whatever the value. Not seen by this
command and so not covered: `--isolated` / `PIP_ISOLATED` was not tried; a
`PIP_CONFIG_FILE` pointing at a missing file was not tried. Neither is needed for the
claim.

## U3 — uv and build backends

Setup. Fixtures are written by hand (no `uv init`, so no git identity is written).
The marker backend is an in-tree module (`mybackend.py`, `[build-system] requires = []`,
`backend-path = ["."]`) whose every PEP 517 hook appends its own name to a marker file
and then raises, so "started" shows as a marker line plus a failing uv, "not started" as
exit 0 and no marker. Each case runs in a fresh copy: **full** = the whole fixture,
**copy** = only the `pyproject.toml` files, as the copy of 4.1 would be. Command (uv
0.13.6, run as the `uv` shell function, `--cache-dir $TMP/uvcache`, no environment
variable that would change uv's behaviour):

```
uv --directory <copy> add requests --no-sync --no-build        # unless a row says otherwise
```

Fixtures: `static` (name, version, one dependency all static), `dyn`
(`dynamic = ["version"]`), `dynnopkg` (`dyn` plus `[tool.uv] package = false`), `ws`
(root, static member `m1`, `dynamic` member `m2`), `ws2` (root and `m1` only), `stsetup`
(static, `requires = ["setuptools"]`, a `setup.py` that writes the marker), `stdyn`
(the same with `dynamic = ["version"]`).

### U3-1 A project with fully static metadata

| Case | Where uv ran | rc | Backend started | Written |
|---|---|---|---|---|
| `static`, full tree | project | 0 | **no** | `uv.lock` |
| `static`, bare copy | project | 0 | **no** | `uv.lock` |
| `static`, full tree, **without** `--no-build` | project | 0 | **no** | `uv.lock` |
| `nopkg` (static, `tool.uv.package = false`), full | project | 0 | no | `uv.lock` |
| `stsetup` (real setuptools backend, `setup.py` writes marker), full | project | 0 | **no**, `setup.py` did not run | `uv.lock` |

In every static case uv resolved ("Resolved 8 packages"), exited 0, wrote `uv.lock` and
nothing else; no `.venv`, no `__pycache__`, no `egg-info`. The build table of a static
project is read and not acted on, and that is true without the switch too, so for a
static project `--no-build` is not what protects. Verdict (static project: no backend
is started): confirmed.

### U3-2 A workspace

| Case | rc | Backend started |
|---|---|---|
| `ws2` (static root and static member), from the root | 0 | **no** |
| `ws2`, from the root with `--package u3m1` | 0 | **no** |
| `ws2`, from the member's folder | 0 | **no** |
| `ws2`, bare copy (only the `pyproject.toml` files), from the member's folder | 0 | **no** |
| `ws` (a member with `dynamic`), from the root with `--package u3m1` (the **static** member) | 1 | **yes**, `get_requires_for_build_editable` of the dynamic member `m2`; `error: Failed to add dependencies … Failed to build u3m2 … The build backend returned an error` |

One dynamic member anywhere in the workspace is enough for uv to build it, even when
the add is aimed at another member. Verdict (a static workspace member): confirmed; (a
member with `dynamic`): the backend starts, as for a single project.

### U3-3 A project with `dynamic`

| Case | rc | Result |
|---|---|---|
| `dyn`, full tree, `--no-build` | 1 | marker present: `get_requires_for_build_editable`; `error: … The build backend returned an error … RuntimeError: marker backend started`; leaves a `__pycache__` in the project |
| `dyn`, bare copy | 1 | marker absent; uv tries to build, the backend module is not in the copy: `… [tool.uv.extra-build-dependencies] u3dyn = ["mybackend"] …` — a failure, not a check |
| `stdyn` (setuptools backend, `dynamic` version, `setup.py` writes marker), full | **0** | `setup.py` ran four times; `*.egg-info` written into the project; `uv.lock` written |

So `--no-build` does not stop the project's own backend when its metadata is dynamic
(U1's finding, now with a marker and a real backend), and in the full tree the
project's `setup.py` ran with exit 0 — an exit code 0 says nothing about whether code
ran. In the bare copy nothing of the project exists to run; the failure is uv's, with a
hint that names `extra-build-dependencies`.

### U3-4 Do `--no-build-package`, `--no-editable` or `package = false` change it?

On `dyn`, full tree:

| Flag or setting | rc | Backend started |
|---|---|---|
| `--no-build-package u3dyn` (with `--no-build`) | 1 | **yes** — same marker as without |
| `--no-editable` (with `--no-build`) | 1 | **yes** — same marker |
| `dynnopkg` (`dynamic` plus `tool.uv.package = false`), `--no-build` | 1 | **no**: `cause: Building source distributions for u3dynnopkg is disabled` — uv refuses, nothing built, no marker |

`tool.uv.package = false` on a dynamic project makes uv refuse (not build) **under
`--no-build`**; this was not tried without `--no-build`, and a hiveguard rule need not
rely on it, since `dynamic` is stopped before uv starts. The two flags change nothing.

### U3 — result for the design

Verdict: **confirmed in the part that decides the design.** A project whose metadata is
fully static starts no backend, in the full tree or in the copy, alone or in a
workspace, with or without `--no-build`; the build table does not matter. A backend
starts exactly when some project of the workspace declares `dynamic` — which includes a
member other than the one the add is for. The `dynamic` content stop of 4.1 therefore
has to look at **every** `pyproject.toml` in the copy (root and all members), not only
the one at the current folder; with that, the project form needs no further condition.
`--no-build-package` and `--no-editable` are no substitute for it. Not tried: `uv lock` as a
command of its own; a dynamic project under `--no-build` with `package = false` but
without the switch.

## G1 — go module path

Setup: go 1.27.3, `GOMODCACHE=$TMP/g1/modcache GOTOOLCHAIN=local` on every call (and
`GOWORK=off` unless the row is about a workspace); `go` called as the shell function.
Module `$TMP/g1/mod`: `go.mod` = `module example.test/g1mod`, `go 1.21`,
`require rsc.io/quote v1.5.2`; a `main.go`; no `go.sum`. Before/after: `shasum` and
`stat` of `go.mod` (mtime and size), listing of the folder and of the module cache.

### G1-1 The command, and that it writes nothing

```
$ go mod edit -json                          # rc=0
{ "Module": { "Path": "example.test/g1mod" }, "Go": "1.21",
  "Require": [ { "Path": "rsc.io/quote", "Version": "v1.5.2" } ] }
```

`go.mod` byte-identical (same checksum), same mtime and size; no `go.sum`, no `vendor`,
no file of any kind added; the module cache folder was **never created** (so the call
neither reads nor writes it and needs no network). `jq -r '.Module.Path'` gives the
module path.

### G1-2 Settings and places

| Case | rc | `.Module.Path` |
|---|---|---|
| `GOFLAGS=-mod=mod` | 0 | `example.test/g1mod` |
| `GOFLAGS="-mod=vendor -modcacherw"` (no `vendor` folder) | 0 | same |
| run from a **sub-folder** of the module | 0 | same (go finds the `go.mod` above) |
| workspace: `go.work` with `use ./mod ./other`, `GOWORK` unset (auto, `go env GOWORK` = the `go.work`) | 0 | `example.test/g1mod` for `mod`, `example.test/g1other` for `other` — **the module of the current folder**, not a list |
| the same with `GOFLAGS=-mod=mod`, from `other` | 0 | `example.test/g1other` |

In the workspace case `go.work`, both `go.mod` files and both folders are unchanged
(checksums and listings equal). The command does not consult the workspace.

### G1-3 Odd `go.mod` files

| `go.mod` | rc | Result |
|---|---|---|
| `module "example.test/quoted" // note` | 0 | `{"Path":"example.test/quoted"}` — quotes and comment removed by go |
| `// header`, `module<TAB>example.test/tabbed`, a `replace` | 0 | `example.test/tabbed` |
| no `module` line at all | 0 | `{"Path":""}` — **an empty path with exit 0** |
| no `go.mod` in the folder or above | 1 | `go: go.mod file not found in current directory or any parent directory; see 'go help modules'` |

Two consequences for T7: an empty `.Module.Path` must be treated as "could not read",
not as a path (a main-module test against `""` would match nothing and silently pass
every target); and because go looks upward, the command must be run in the folder
whose `go.mod` the design means (or on the file copy), and compared with the folder of
the check, since "no `go.mod` here" can still print the module above.

### G1 — result for the design

Verdict: **confirmed.** `go mod edit -json` prints the module path in `.Module.Path`,
writes nothing, needs neither the module cache nor the network, and works with
`GOFLAGS=-mod=mod`, with `-mod=vendor`, from a sub-folder, and inside a workspace
(where it reports the module of the current folder). The text match fallback of 9.3 is
not needed; the two conditions above (empty path; upward search) are.
