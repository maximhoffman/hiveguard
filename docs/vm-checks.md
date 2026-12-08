# Real-tool checks on a clean macOS VM

hiveguard's automated tests run against stubs, and real package installs are not allowed on the development machine. These checks fill the gap: each one ran real package managers (npm, pnpm, yarn, bun, pip, uv) on a macOS 15.6 VM restored from a clean snapshot before the run. They confirm that the guard stops a listed package before anything is downloaded, says "not checked" instead of staying silent when it cannot check, and does not interfere with commands that install nothing.

Each section gives the date, tool versions, method, results and what the result means for the guard. Raw outputs are not kept in the repository; the tables below are the record.

---

## 1. Fresh install and guard behaviour, 2026-12-05

**What was checked.** A fresh hiveguard install (source: `main` at 354ae89) on a bare Mac: installer, list update, `doctor`/`status`, guarded installs of clean and listed packages with every supported manager, `hiveguard add`, and shell start-up cost.

**Tool versions.** Command Line Tools 16.4 (git 2.39.5), Homebrew 7.0.19, jq 1.8.2, osv-scanner 2.7.1, node 26.14.0, pnpm 12.26.0, yarn 1.22.22, bun 1.4.5, uv 0.13.13, go 1.27.4, cargo/rustc 1.100.1, python3 3.9.6 (CLT) with pip 21.2.4 (later pip 26.0.1).

**How.** Restore snapshot, copy the source in, run `install.sh`, wire the two documented lines into the shell start-up file, then run each step from a login shell and record exit code, output and what ended up on disk.

**Results.**

| Step | Result |
|---|---|
| List update | npm 50,193 and pypi 1,835 entries fetched in 2 s; `status`, `verify`, `doctor` consistent. 48,116 of the 50,193 npm entries are "all versions". |
| Clean installs (npm, pnpm, yarn, bun, pip 26) | Each printed "checked ... not listed" and installed; exit 0; 0-14 s. |
| Listed packages (`000webhost-admin` via npm/pnpm/bun/yarn, `000webhost-api` via npm, `0wneg` via pip) | "COMPROMISED PACKAGE ... stopped before anything was downloaded", exit 2, nothing in `node_modules` or `site-packages`. |
| Version precision | `chalk@5.6.0` (not listed) installed; `chalk@5.6.1` (listed) stopped, exit 2. |
| Commands that install nothing (`npm ls`, `npm run`, `pnpm ls`, `pip list`, `go version`, `cargo --version`) | No guard output, exit 0. |
| List folder missing | "not checked: there is no list folder ... run `hiveguard list update`"; install ran as typed, exit 0. After restoring, `status` and `doctor` healthy. |
| `hiveguard add npm\|pnpm left-pad` | Tree checked (1 / 18 packages), installed the exact checked version, "installed tree equals the checked tree", manifest and lockfile written; 2 s / 13 s. |
| `hiveguard add npm 000webhost-admin` | Tree checked, listed (MAL-2024-11848), "install stopped", exit 1, no lockfile or dependency written. |
| Shell idle cost | Login shell start-up 15-25 ms with the guard against 13 ms with an empty start-up file. |

**Deviations found on a bare Mac.**

| Observation | Note |
|---|---|
| pip 21.2.4 (the CLT Python) cannot compute an install plan (`--dry-run --report` needs pip 23+). | Guard prints "not checked: pip could not compute an install plan ... installs as typed"; a listed package would install. After `pip install -U pip` the guard checked and blocked `0wneg`. A bare Mac hits this by default. |
| `install.sh` run from a non-login shell reports "brew missing, osv-scanner missing". | Homebrew is only on PATH in the login profile. Rerun through a login shell found both. |
| With both required tools present, the installer still prints "Resolve the above, then re-run. Required: jq, osv-scanner." | Misleading message; exit 0, linking done. |
| The installer does not edit the shell start-up file or add `~/bin` to PATH. | Documented lines were added by hand. |
| `install.sh --no-strict` without a folder to scan installs no schedule. | By design; `doctor` says "daily OSV scan is NOT scheduled", `status` says "Protection: NOT WORKING". |
| `hiveguard --version` failed with "not a git repository", exit 128. | The source was a git archive (no `.git`, no `VERSION`); `doctor` reports it cannot tell how hiveguard was installed. |
| `uv add six` was not guarded (at the time of this run). | uv was not among the guarded managers (npm pnpm yarn bun pip go cargo). |
| go: "not checked: hiveguard's list has no entries for go"; cargo: "install an auditor: cargo install cargo-audit". | Both pass through, exit 0. |
| yarn 1 after the check: "install scripts ... did NOT run". | By design; yarn 1 cannot rebuild. |
| `hiveguard add left-pad` without a manager prints usage, exit 2. | Syntax is `hiveguard add <manager> <package>`. |
| `hiveguard add uv six` in a uv project ran `uv tool install six --no-build`, failing with "No executables are provided", exit 4. | It performs a tool install, not a project add; `pyproject.toml` unchanged. |
| After a manual `hiveguard scan` in a project (clean, exit 0), `status` still said "No scan has completed yet". | Recorded, not investigated. |
| `doctor` warnings: python3 3.9.6 < 3.11 (report cannot show where uv.lock packages come from), `gh` and `terminal-notifier` missing, terminal hook not sourced. | Warnings only; `doctor` ended "looks healthy", exit 0. |

**What it means for hiveguard.** Confirms the core rule on real tools: a listed package is stopped before download for npm, pnpm, yarn, bun and pip (and for `hiveguard add`), nothing is left on disk, and every case where the check cannot run is announced as "not checked" rather than shown as green. The pip 21 gap and the items above are the known rough edges of a bare Mac.

---

## 2. uv.lock check against real uv, 2026-12-07

**What was checked.** The uv.lock check (a branch build of the guard at the time) against real uv: which lock file is read, when the guard blocks, when it prints a green or a dim line, and which uv invocations skip it. Listed-package scenarios used a local list entry for `six@1.17.0` placed in the list folder.

**Tool versions.** uv 0.13.13 (Homebrew, aarch64), macOS 15.6 VM.

**How.** Restore snapshot, install the branch build with the agent disabled, source the guard, create small projects (plain, workspace, nested, no lock) with locks made by plain `uv lock`, then run each uv command under the guard and record exit code and whether a `.venv` appeared.

**Results.**

| Scenario | Command | Result |
|---|---|---|
| Clean project | `uv sync`, `uv run` | Dim line "uv.lock checked, none of 2 packages listed; uv may update the lock before installing, and what it adds is not checked (exactly this lock: `uv sync --locked`)"; exit 0. |
| Clean project | `uv sync --locked`, `--frozen`, `UV_FROZEN=1 uv sync` | Green line "checked uv.lock (2 packages) ... none listed"; exit 0. |
| Clean project | `uv run --frozen` | No guard output (see "What it means"); ran, exit 0. |
| Listed `six@1.17.0` in the lock | `uv sync`, `--frozen`, `--locked`, `uv run` | "COMPROMISED PACKAGE ... stopped before anything was installed", exit 2, no `.venv`. |
| Same | `uv run --no-sync` | Ran, exit 0, no check (nothing is installed by this command). |
| Workspace, listed package in the root lock, run from the member | `uv sync`, `--frozen`, `uv run` | Root lock found and checked, blocked, exit 2. A stray clean lock inside the member did not change this; the root lock won. |
| Clean workspace, from member or root | `uv sync --frozen`, `--locked`, plain | Same green/dim split as for a plain project, naming the root lock when it is not in the current folder. |
| Comment with a triple quote hiding a nested `[project]` | `uv sync`, `--frozen` in the nested folder | Nested project treated as its own project; its listed lock blocked, exit 2. |
| Plain project between a member-looking project and a higher workspace | `uv sync --frozen` | Green line for the nearest lock; exit 0. |
| Settings-only `pyproject.toml` between member and workspace root | `uv sync --locked` | Green line; exit 0. |
| `UV_NO_PROJECT=1 uv run`, outside any project, empty folder | `uv run` | No guard output; ran, exit 0. |
| New project, no lock yet | `uv sync`, `uv sync --frozen` | "not checked: there is no uv.lock in ... yet (uv creates it, then installs what it resolves); to check first: `uv lock`, then `uv sync --locked`"; uv ran as typed. `--frozen` then failed in uv itself (no lock), exit 1. |
| Settings-only file in between, member has no lock, higher lock is clean | `uv sync` | Same "not checked" message for the member's folder; uv then created a lock there. |

**What it means for hiveguard.**
- A listed package in any lock the command would use is stopped before install, for `sync` and `run`, with and without `--locked`/`--frozen`, including workspaces (root lock, not a member's stray lock).
- Plain `uv sync`/`uv run` may re-lock before installing, so the check there can only cover the existing lock; the guard says so in its dim line and points to `--locked`. Only the `--locked`/`--frozen` forms get the green line.
- When no lock exists the guard says "not checked" and does not pretend.
- Commands that install nothing (`--no-sync`, `UV_NO_PROJECT`, outside a project) are not checked, which is correct.
- The `uv run --frozen` case printed nothing at all in this run, which differs from `uv sync --frozen`; recorded as observed, not analysed here.

---

## 3. uv `UV_FROZEN`, `UV_NO_SYNC`, `--frozen`, `--no-sync` on `uv add` / `uv remove`, 2026-12-08

**What was checked.** The guard skips its uv.lock check for `uv add` and `uv remove` when `UV_FROZEN` or `UV_NO_SYNC` is set to a true value, or when `--frozen` or `--no-sync` is given. The question: does any value exist for which the guard skips while uv still installs? And what exactly do these switches do to `uv.lock` and `.venv`?

**Tool versions.** uv 0.13.13 (Homebrew, aarch64), macOS 15.6 VM.

**How.** A fresh `uv init --lib` project per case, `uv sync` first so `.venv` exists. For `remove`, `six==1.16.0` was added beforehand. For each case: run `uv add six==1.16.0` (or `uv remove six`) with the env var or flag, and compare the `uv.lock` checksum and whether `six` is in `.venv` site-packages before and after. Shape of the script:

```bash
for sub in add remove; do
  run "no env" $sub
  for var in UV_FROZEN UV_NO_SYNC; do
    for v in 1 true True TRUE 0 false False "" yes y t on 2; do
      run "$var='$v'" $sub "$var=$v"      # fresh project, run uv, compare lock + .venv
    done
  done
  run "--frozen" $sub -- --frozen
  run "--no-sync" $sub -- --no-sync
done
```

**Values uv accepts (same for both variables).**

| Kind | Values |
|---|---|
| True | `1`, `true`, `yes`, `y`, `t`, `on`, in any letter case (`tRuE`, `On`, `Y` ...) |
| False | `0`, `false`, `no`, `n`, `f`, `off`, in any letter case |
| Anything else | Hard error, exit 2, nothing locked or installed: "Failed to parse environment variable `UV_X` with invalid value `...`: expected a boolish value". This covers the empty string (it is not "unset"), `2`, `00`, `-1`, `enabled`, and any value with leading or trailing space. |

**Results: `uv add six==1.16.0`.**

| Case | Exit | `uv.lock` | `six` in `.venv` | Note |
|---|---|---|---|---|
| No env | 0 | changed | no -> yes | Locks and installs. |
| `UV_FROZEN` true (`1`, `true`, `True`, `TRUE`, `yes`, `Yes`, `YES`, `y`, `Y`, `t`, `T`, `on`, `On`, `ON`) | 0 | same | no -> no | No lock, no sync. |
| `UV_FROZEN` false (`0`, `false`, `False`, `no`, `NO`, `n`, `f`, `F`, `off`) | 0 | changed | no -> yes | Treated as false. |
| `UV_FROZEN` empty, `2`, `00`, ` 1`, `true `, `-1`, `enabled` | 2 | same | no -> no | Parse error. |
| `UV_NO_SYNC` true (same list plus `tRuE`) | 0 | changed | no -> no | Locks, does not sync. |
| `UV_NO_SYNC` false | 0 | changed | no -> yes | Treated as false. |
| `UV_NO_SYNC` empty, `2`, `00`, ` 1`, `true `, `-1`, `enabled` | 2 | same | no -> no | Parse error. |
| `--frozen` | 0 | same | no -> no | |
| `--no-sync` | 0 | changed | no -> no | Locks, does not sync. |

**Results: `uv remove six` (project already depends on `six`).**

| Case | Exit | `uv.lock` | `six` in `.venv` | Note |
|---|---|---|---|---|
| No env | 0 | changed | yes -> no | Locks and syncs. |
| `UV_FROZEN` true (`1`, `true`, `True`, `TRUE`, `yes`, `y`, `t`, `on`) | 0 | same | yes -> yes | Nothing touched. |
| `UV_FROZEN=0`, `false`, `False` | 0 | changed | yes -> no | False. |
| `UV_FROZEN` empty, `2` | 2 | same | yes -> yes | Parse error. |
| `UV_NO_SYNC` true (same list) | 0 | changed | yes -> yes | Locks, does not sync. |
| `UV_NO_SYNC=0`, `false`, `False` | 0 | changed | yes -> no | False. |
| `UV_NO_SYNC` empty, `2` | 2 | same | yes -> yes | Parse error. |
| `--frozen` | 0 | same | yes -> yes | |
| `--no-sync` | 0 | changed | yes -> yes | Locks, does not sync. |

**Guard against uv.** The guard's "true" set (`1`, `t`/`T`, `true`, `yes`, `y`/`Y`, `on`, any case) is identical to uv's. Values the guard treats as false either are false for uv too (uv then locks and syncs, and the guard runs its check) or make uv fail (nothing happens, so a check would be harmless).

| Env value | Guard | uv with `UV_FROZEN` | uv with `UV_NO_SYNC` | Match |
|---|---|---|---|---|
| true values, any case | skips | no lock, no sync | locks, no sync | yes, no bypass |
| `0`, `false`, `no`, `n`, `f`, `off` | checks | locks and syncs | locks and syncs | yes |
| empty, `2`, junk, spaces | checks | error, exit 2 | error, exit 2 | yes (uv stops) |

**What it means for hiveguard.**
- `UV_FROZEN` / `--frozen`: uv neither locks nor syncs, so the guard's skip is correct.
- `UV_NO_SYNC` / `--no-sync`: uv does update `uv.lock` but installs and removes nothing in `.venv`. The skip is safe for installs: no case was found where the guard skips while uv still installs.
- Gap, not a bypass: with `UV_NO_SYNC` or `--no-sync`, a compromised package can be written into `uv.lock` without a check. It is installed only by the next plain `uv sync` or `uv run`, and the guard checks the lock at that point.
- The guard comment saying that with either switch uv "neither locks nor syncs" is true only for `UV_FROZEN`/`--frozen`. It is being corrected separately.

---

## How to repeat

1. Use a macOS VM kept only for this purpose, with a clean snapshot taken after the base tools (Command Line Tools, Homebrew, the package managers under test) are installed.
2. Restore the snapshot before every run so each run starts from the same state and leftovers cannot hide a failure.
3. Copy the hiveguard source (or the branch build) and the check script into the VM. Scripts run only inside the VM and write only below a scratch folder in its home directory.
4. Run the script from a login shell, so Homebrew is on PATH, and capture the output to a file.
5. Copy the output back out, then suspend the VM (do not leave it running, and do not keep the changed state: the next run restores the snapshot again).
6. Write the result into this file with the date, tool versions and the guard rule it confirms or corrects. Strip host paths, addresses, identifiers and user names first.
