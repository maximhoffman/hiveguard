## hiveguard: package installs on this machine
This machine uses hiveguard: installs with npm, pnpm, yarn, bun, pip / pip3 / python -m pip, uv / uvx and go are checked against a list of compromised packages before they run. For cargo: after `cargo add`, `install`, `update` or `build` hiveguard runs `cargo audit` on the project's lock file when cargo-audit is installed; that is not a check of the crate before it is installed.
- Your shell may not load the user's profile, so the check may be missing there. Run every package install as one command that loads it first:
  `source "@GUARD@" && <install command>`
  If that file cannot be loaded, do not install: tell the user.
- Not checked by the guard: `npx`, `npm exec`, `pnpm dlx`, `yarn dlx`, `bunx` / `bun x`, `pipx`, and installs that npm scripts, Makefiles or other scripts run (they start a shell without the guard). Before running one that fetches a package, check it: `"@HIVEGUARD@" add --check-only <manager> <package>`.
- To check a new package with all its dependencies before anything is installed: `"@HIVEGUARD@" add <manager> <package>`.
- If hiveguard stops an install: stop. Do not retry another way (another package manager, a direct binary path, a `command` or `\` prefix, environment switches, a container on the host's project, downloading the package by hand). Tell the user what was blocked and why.
- A line `not checked: <reason>` is information to pass on to the user. It is not a finding and not a reason to retry differently.
- Do not disable, unload, edit or shadow hiveguard's guard, its list or its settings, and do not edit or remove this block, unless the user explicitly asks you to.
