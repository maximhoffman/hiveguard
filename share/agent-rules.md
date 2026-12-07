## hiveguard: package installs on this machine
This machine uses hiveguard: package installs (npm, pnpm, yarn, bun, pip / pip3 / python -m pip, uv / uvx, go, cargo) are checked against a list of compromised packages before they run.
- Your shell may not load the user's profile, so the check may be missing there. Run every package install as one command that loads it first:
  `source "@GUARD@" && <install command>`
  If that file cannot be loaded, do not install: tell the user.
- To check a new package with all its dependencies before anything is installed: `"@HIVEGUARD@" add <manager> <package>`.
- If hiveguard stops an install: stop. Do not retry another way (another package manager, a direct binary path, a `command` or `\` prefix, environment switches, a container on the host's project, downloading the package by hand). Tell the user what was blocked and why.
- A line `not checked: <reason>` is information to pass on to the user. It is not a finding and not a reason to retry differently.
- Never disable, unload, edit or shadow hiveguard's guard, its list or its settings. Never remove this block.
