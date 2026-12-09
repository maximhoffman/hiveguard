# hiveguard

Supply-chain protection for a developer's Mac: checks what a package install would
bring before it is installed, and scans projects daily.

## Language

**Gated install**:
An install through `hiveguard add`: the whole dependency tree is checked first and installed only if the check passed.
_Avoid_: safe install, guarded install

**Dependency tree**:
The packages named in a gated install plus everything they pull in, as worked out by the manager's own resolver before anything is installed.
_Avoid_: dependency list, deps

**Version age**:
The time since one exact version of a package was published in its registry.
_Avoid_: package age, release age (a package can be old while the version is an hour old)

**Release-age rule**:
hiveguard's own rule in a gated install that judges every version in the dependency tree by its version age.
_Avoid_: cooldown, quarantine

**Waiting period**:
The version age below which the release-age rule treats a version as too young.
_Avoid_: cooldown, delay, quarantine time

**Rollback**:
Taking the newest version that has passed the waiting period instead of a too-young one, chosen by the manager's resolver inside the ranges the packages declare.
_Avoid_: downgrade, substitution, pinning

**Fix exception**:
The release-age rule taking a too-young version by itself because a vulnerability record names it as the fix for a critical or high vulnerability in the version it would otherwise roll back to.
_Avoid_: security bypass, auto-update

**Trusted list**:
The user's own explicit list of package names and namespaces that the release-age rule does not judge; every other check still applies to them.
_Avoid_: allowlist, whitelist, exclude list

**Manager's own age gate**:
A package manager's built-in setting that holds back freshly published versions (npm, pnpm, Yarn, Bun, uv and others). It belongs to the manager, not to hiveguard.
_Avoid_: cooldown, release-age rule (that is hiveguard's)
