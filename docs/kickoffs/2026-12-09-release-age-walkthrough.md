# Kickoff: technical walkthrough of the release-age rule

## Session mode and model

- A technical walkthrough with the owner (step 2 of the stage workflow). **No code
  and no spec in this session.**
- Model: the latest Fable. If the session is on anything else, say so in one line,
  suggest `/model`, ask "switch, or continue on the current model?" and wait.
- Skills: `grilling` + `domain-modeling` (not `superpowers:brainstorming`).

## Project state

- hiveguard 1.13.0 is released (first signed release). `hiveguard add` (the gated
  install) checks the whole dependency tree against OSV and the list of
  compromised packages; it does not look at version age.
- The idea stage for the release-age rule closed on 2026-12-09 with twelve product
  decisions.

## The stage

A release-age rule inside `hiveguard add`: versions younger than the waiting period
(3 days) are rolled back inside declared ranges or stop the install; a fix for a
critical or high vulnerability passes by itself with a full explanation; a trusted
list and a one-off override naming an exact version exist; only versions the install
adds or changes are judged.

## What to read first

1. `docs/decisions/2026-12-09-release-age-rule.md`: D1–D12 and the section "For the
   technical walkthrough". The product decisions are closed; do not reopen them
   unless a fact below makes one impossible, and then say exactly which fact.
2. `CONTEXT.md`: the vocabulary. Use these words; add terms as they are resolved.
3. `docs/superpowers/specs/2026-11-29-add-full-tree-design.md` and the README
   section "`hiveguard add` — gated install": how the tree is resolved per manager
   today.
4. Facts gathered for this walkthrough (both dated 2026-12-09; if a file is missing,
   say so and do not guess its content):
   - `docs/research/2026-12-09-registry-publication-dates.md`: where each of the
     registries gives publication dates, at what cost.
   - `docs/research/2026-12-09-resolve-as-of-date.md`: which of the ten managers
     can work out a tree "as of a date", verified with real tools on the test VM.
5. `docs/research/2026-12-04-malicious-package-defences.md` section B1 (the
   managers' own age gates) and `docs/vm-checks.md` (how VM checks are done).

## Branches to walk, one at a time

1. Rollback per manager: for each of the ten, rollback or stop, from the VM facts.
   If many managers can only stop, bring D2 back to the owner with the numbers.
2. Publication dates: the source per registry, what happens with private
   registries, retries, the time budget per install.
3. The fix exception: how "the version the record names as the fix" is read from an
   OSV record, which records count as curated, a record with no severity (D12.1).
4. "Versions this install adds or changes" against pinned ones, per manager.
5. Settings: where the waiting period and the trusted list live, how the one-time
   notice is remembered, what `doctor` and `status` show.
6. The one-off override and the stop outcome: how they sit next to the three
   existing outcomes and the two existing overrides.
7. Order of work and what is verified on the VM before the build.

## How to talk

- The owner decides; write to him in Russian, in plain product language, one
  question per message, each with a "Термины" block, a concrete example, the
  options with consequences, and a recommendation. No function names, file paths or
  code in the conversation.
- A fact that can be looked up is looked up, not asked.
- Each decision is written down at once: an amendment in the decisions log (or an
  ADR when it is hard to reverse, surprising and a real trade-off), the vocabulary,
  open questions.

## Owner's standing limits

- No real installs and no real package managers on this computer: only the `macOS`
  Parallels VM (project memory note `hiveguard-test-vm-access`). Never delete
  snapshots, never touch the Ubuntu VM.
- Do not write to the real `~/.hiveguard`, `~/bin`, `~/.zshrc` or other profile
  files; do not read or change the real AI-agent rule files.
- Tests only from a folder made by a checked `mktemp -d`; reviewers only read.
- Delete nothing in the home folder or temp folders without the owner's word.

## How to finish

- All branches closed and written down; a list of what the spec session must turn
  into a spec.
- Commit the decisions (docs only) on a branch, push, open a PR.
- Propose the next step: the spec session (`superpowers:brainstorming` on Fable,
  a Fable review of the spec, then `superpowers:writing-plans` on Opus). Start it
  only after the owner's "yes".
