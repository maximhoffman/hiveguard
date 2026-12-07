# Releasing hiveguard

Release tags (`vX.Y.Z`) are signed with a dedicated SSH key, the release key.
`hiveguard update` on a git install checks the signature of the release tag it
is about to move to, against `share/release-signers` **of the copy installed
now** (never the copy it just fetched, so a release can never bring its own
key). A tag that is unsigned, lightweight, signed by another key, or whose
signed name is not exactly `vX.Y.Z` is refused: the clone is not moved and
update exits 1. Homebrew installs are checked by the formula's sha256 instead.

Old tags cannot be signed after the fact: the check works from the first
release whose *installed* copy already lists a key. Until `share/release-signers`
has a key line, update moves as before and prints
"release signatures are not checked yet (no release key in this copy)".

## One-time: the release key

```bash
ssh-keygen -t ed25519 -C hiveguard-release -f ~/.ssh/hiveguard_release
```

Keep the private key off shared machines (a passphrase, or a hardware key via
`ssh-keygen -t ed25519-sk`). Add the public key to `share/release-signers`, one
line, principal `hiveguard-release`, namespace `git`:

```text
hiveguard-release namespaces="git" ssh-ed25519 AAAA...
```

and remove the `# release-key: unset` marker line in the same commit (the test
suite checks that the marker is there exactly when no key line is). That
commit goes out in a release first; the release after it is the first one
whose update is checked.

## Each release

1. Update `CHANGELOG.md` (`## [X.Y.Z] - YYYY-MM-DD`), commit, merge to `main`.
2. Tag the release commit, signed:

   ```bash
   git -c gpg.format=ssh -c user.signingkey="$HOME/.ssh/hiveguard_release.pub" \
     tag -s vX.Y.Z -m "hiveguard X.Y.Z"
   ```

   (or set `gpg.format=ssh` and `user.signingkey` in the repo's config). Never
   a lightweight tag, never `git tag -a` without `-s`.
3. Verify it against the file users will check it with, before pushing:

   ```bash
   git -c gpg.format=ssh -c gpg.ssh.allowedSignersFile=share/release-signers \
     -c gpg.minTrustLevel=fully verify-tag vX.Y.Z
   ```

   The output must say `Good "git" signature for hiveguard-release`. "No
   principal matched" means the key is not in the file: do not push.
4. `git push origin vX.Y.Z`. The tag push runs `.github/workflows/bump-tap.yml`
   (Homebrew formula and the GitHub Release).

## Key rotation

A new key must be vouched for by the old one:

1. Add the new key as a second line in `share/release-signers` (same principal
   `hiveguard-release`), and release that change **signed with the old key**.
   Installed copies accept it because they still list the old key; after the
   update they list both.
2. Sign the following releases with the new key. Keep the old line for a
   transition (at least until most installs have taken a release that lists
   the new key), then drop it in a release signed with the new key.

Retire a key only by deleting its line from `share/release-signers`; never use
`valid-before` / `valid-after` for that: git checks them against the tag's own
tagger date, which whoever makes the tag chooses.

If the old key is lost or compromised there is no in-band way to rotate:
installs that list only the old key refuse the new releases. Announce it, and
users reinstall from a fresh clone (or run `hiveguard update --main` once,
after checking the change by hand).
