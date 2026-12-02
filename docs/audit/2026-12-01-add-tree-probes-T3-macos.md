# T3 — pnpm workspace on macOS: the listing that opens the switch

Status (2026-12-02): **not run.** The listing below needs the macOS host, a real
pnpm 11 and the network. The T3 build session ran stub tests only, with no real
manager, so it could not run the listing. Until a run is recorded here with an empty
result, `bin/add-resolve-node.sh` ships with `_HGR_NODE_PNPM_WS_OPEN=0`. With the
switch at 0, a `node_modules` folder in the pnpm copy is reported as
`internal: pnpm installed packages into the copy instead of only resolving`, which
means "could not be checked".

## Why it is needed

Design D§5.1, decision D9, probe N6: pnpm 11.23 ignores `--lockfile-only` inside a
workspace and installs into the temporary copy. D9 accepts that install on one
condition: nothing may be written outside the temp folders. On Linux this holds with
`--store-dir $TMP/pnpm/store`, `XDG_CACHE_HOME=$TMP/pnpm/xdg/cache` and
`XDG_STATE_HOME=$TMP/pnpm/xdg/state` (N6). On a Mac, pnpm's default locations are
`~/Library/Caches/pnpm` and `~/Library/pnpm` (P4), and no run has yet shown that the
two variables move them.

## Procedure (host, through the bumblebee guard, never around it)

1. Copy the P7 workspace fixture to a new temp folder.
2. Take a checksum listing of each of these that exists: `~/Library/Caches/pnpm`,
   `~/Library/pnpm`, `~/Library/Preferences/pnpm`, `~/.cache`, `~/.local`,
   `~/.config/pnpm` and every `~/.pnpm*`. Example:
   `find <dir> -type f -exec shasum -a 256 {} + | sort`.
3. Run the D§5.1 pnpm line there with its two variables:
   `env XDG_CACHE_HOME=$T/xdg/cache XDG_STATE_HOME=$T/xdg/state pnpm add left-pad --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir $T/store`.
   Run it three times: in the root, in the root with `-w`, and in a member folder.
4. Take the listing again after each run, and once more after the temp folder is
   removed. Diff each listing against step 2.

## Outcome

| Run | pnpm version | Diff outside the temp folder |
|---|---|---|
| root | — | not run |
| root `-w` | — | not run |
| member | — | not run |

- **Every diff is empty:** set `_HGR_NODE_PNPM_WS_OPEN=1` in one commit. The test
  for the open position already exists in `tests/add-node.test.sh`.
- **A diff is not empty:** add `--cache-dir $TMP/pnpm/cache`, plus whatever the
  listing names, and repeat the runs. If some write cannot be moved, the switch stays
  closed and the question goes to the maintainer under D9's condition.
