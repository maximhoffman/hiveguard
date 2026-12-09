# Release-age rule for gated installs: decisions log

Idea-stage session, 2026-12-09, with the owner. Product decisions only; no spec,
no code. Terms: `CONTEXT.md`. Background facts:
`docs/research/2026-12-04-malicious-package-defences.md` (section B1) and
`docs/research/2026-12-04-fast-sources-and-measured-delay.md`.

## Starting point

- A gated install (`hiveguard add`) does not look at version age today: a version
  published an hour ago passes as "checked and clean" unless it is already reported.
- Five of the ten supported managers have an age gate of their own (npm, pnpm, Yarn,
  Bun, uv), gem and Composer got one recently, pip / cargo / go have none in our
  research. Units, defaults and exception lists differ per manager.
- Owner's constraint from the earlier round: the rule must not stop someone from
  taking an urgent security fix.

## Decisions

### D1. Whose rule it is (2026-12-09)

**Decided: A now, C later.** The release-age rule lives in `hiveguard add` itself:
one rule, same behaviour for all ten managers, one place for exceptions. Helping
the user turn on the managers' own age gates (for installs that bypass hiveguard)
is a later step; until then they stay as hints in `hiveguard doctor`.

Rejected: relying only on the managers' own gates (pip, cargo and go would stay
uncovered; exceptions for urgent fixes would differ per manager).

Accepted cost: registries must be asked for publication dates, which is one more
way for a gated install to end as "could not be checked" and makes it slower.

### D2. What the rule does with a too-young version (2026-12-09)

**Decided: roll back where an honest tree exists, stop otherwise.** The manager's
own resolver works out the tree as if versions younger than the waiting period
did not exist yet (the tree someone installing a period ago would have got).
Three limits:

1. **Only inside declared ranges.** The manager picks the versions; hiveguard
   never substitutes one itself. If no tree satisfies every declared range
   without a too-young version, the install stops.
2. **Every replacement is shown**: "took 2.3.0 instead of 2.3.1: 2.3.1 was
   published 4 hours ago". When the package the user named was itself rolled
   back, that is said separately and prominently, not inside the general list.
3. **An exact version is never rolled back.** `express@5.2.0` named by the user
   and too young → stop, no substitution.

The rule also stops when there is nothing to roll back to (every version of a
package is younger than the period) and when a manager cannot work out a tree
"as of a date".

**Owner's requirement:** whenever the rule stops an install, the message states
the threat plainly and prominently (bold): why a freshly published version is
dangerous and what the user risks by going around the rule and installing it by
hand. A user who bypasses must have understood the risk first.

Owner's concern, answered: a rollback could break the main package if it needs
a feature of the newer dependency. Inside declared ranges this happens only
when a package's declared range is wrong, the same risk as any install made a
day earlier or from a lockfile.

Rejected: always stop (a fresh transitive dependency is common; frequent stops
teach `--force`); warn only (no protection); forbidding a rollback of the named
package (more stops; the prominent line covers the surprise).

Accepted cost: behaviour differs by manager (rollback where the manager can
resolve as of a date, stop where it cannot); each manager must be verified on
the VM.

### D3. The waiting period (2026-12-09)

**Decided: 3 days by default; the user can change it or turn the rule off in
hiveguard's settings.**

Why: in our measurements (12 incidents of 2026) the OSV record appeared 1.3 to
20 hours after publication, so 1 day covers them with no margin (20 of 24 hours,
small sample); 3 days gives a threefold margin and part of the slow tail; 7 days
keeps everyone a week behind for a tail that no reasonable period catches fully
(months-long cases). With rollback a longer period mostly costs slightly older
versions; the real cost is the stops (a brand-new package, an exact fresh
version), which last the whole period.

Follow-up (small, separate): `hiveguard doctor` hints for the managers' own age
gates recommend 1 day today; bring them to the same 3 days.

### D4. A too-young version that fixes a vulnerability (2026-12-09)

**Decided: B, an automatic exception, with a full explanation every time it
fires.** When the version the rule would roll back to has a known vulnerability
and a vulnerability record names the too-young version as its fix, the rule
takes the fix by itself instead of rolling back.

The source of trust is the vulnerability record, not the publication: a record
is kept by the curators of a vulnerability database, and publishing a version
is not enough to make one appear. Whoever publishes a version cannot grant
himself the exception.

**Owner's requirement:** the exception is never silent. Each time, the output
explains (a) what happened: a version younger than the waiting period was
taken; (b) why: the older version has a known vulnerability and the record
names this version as the fix; (c) what the trust rests on: the record in the
vulnerability database, with its identifier; (d) the remaining risk in plain
words: an attacker who took over the author's account or repository can
publish a malicious version dressed as a fix; hiveguard relies on him not
being able to write the database record as well, and that is strong but not
absolute; (e) how to refuse the exception and wait.

Draft wording (to be settled with the other messages):

    ⚠ express 5.2.1 was taken although it is only 5 hours old (the waiting period is 3 days).
      Why: express 5.2.0 has a known vulnerability, GHSA-xxxx (high), and the
      vulnerability database names 5.2.1 as the version that fixes it.
      What this rests on: the database record, not the fact that 5.2.1 was published.
      A fresh version is the usual way a hijacked account delivers malicious code,
      often presented as a fix. Such a version would not have a database record;
      this one has. The risk is small, not zero.
      To wait instead: <command>

Rejected: stop and offer one command (owner: the tool must not stand in the
way of a fix); a manual exception list only.

Accepted risk: an automatic bypass of the rule driven by outside data. If a
database record is ever forged or wrong, a malicious version installs by
itself.

### D5. Boundaries of the automatic exception (2026-12-09)

**Decided:**

1. **Only the version the record names as the fix, nothing newer.** Record says
   "fixed in 5.2.1" and 5.2.2 came out an hour ago: 5.2.1 is taken, 5.2.2 waits
   its period. Otherwise an attacker could ride someone else's record with a
   "next version after the fix".
2. **Only for critical and high vulnerabilities** in the version the rule would
   roll back to. For medium and low the older version is installed, and the
   output says that a fix exists and from which date it will install by itself.

Why not all severities: low and medium records are numerous; the exception
would fire regularly, each firing is a fresh version past the waiting period,
and users would stop reading the explanation. Why not critical only: a high
vulnerability with an existing fix should not be installed for three days by
default.

Open detail for the spec: a record with no severity yet. Proposed, not yet
confirmed by the owner: treat it as high.

### D6. A publication date that cannot be learned (2026-12-09)

**Decided: the run ends as "could not be checked" and the install stops**, as
everywhere else in hiveguard: what was not checked is never passed as clean.
The message names the versions whose date was not obtained and why. The
existing deliberate override for "could not be checked" applies.

Rejected: treating such a version as old enough with a warning (an attacker
only needs the date request to fail); treating it as too young (without dates
there is nothing to roll back to).

Mitigation for the spec: a few retries before giving up.
Consequence: private registries that give no dates need a way to live with the
rule (next question).

### D7. The user's own packages: a trusted list (2026-12-09)

**Decided: a trusted list in hiveguard's settings**, with four limits:

1. It lifts only the release-age rule; the vulnerability check and the list of
   compromised packages still apply.
2. Only what the user named explicitly: a package name or a namespace
   (`@mycompany/*`); no catch-all patterns.
3. Every use is visible in the output: "age not checked: the package is on
   your trusted list".
4. `hiveguard doctor` shows the whole list, so it is not forgotten.

Why: a rule that stands in the way of installing one's own code a minute after
publishing it gets switched off entirely; a narrow, explicit, visible list is
better than a rule that is off. It also covers private registries that give no
dates.

Accepted risk: a listed package has no age protection; if the user's own
publishing account is taken over, a malicious version of his package passes at
once.

Rejected: a one-off override only (it would become a habit); a list for private
registries only (the user's own public packages would need the flag forever).

A one-off override exists as well (its shape: next question).

### D8. The one-off override (2026-12-09)

**Decided: an override that names the exact version**: "I allow exactly
`some-new-tool` 1.0.3". The rest of the tree stays under the rule and rolls
back as usual. It is a flag of its own, separate from the override for findings
and the one for "could not be checked".

The stop message has three parts: the threat, prominent ("this version is 2
days old; hijacked accounts and fake packages are usually exposed in the first
days; installing it now runs code nobody has had time to look at"); the date
from which the version passes by itself; the ready-to-copy override command.

Rejected: a flag that switches the rule off for the whole command (another
fresh version in the tree would pass unnoticed, with no rollback); reusing the
findings override (one flag would mean two things and let a malicious finding
through along with a fresh version).

### D9. AI coding agents (2026-12-09)

**Decided: hiveguard's rules for agents forbid going around the rule without
the human.** On a stop by the release-age rule the agent does not use the
one-off override and does not change the trusted list; it shows the human the
whole message and asks, and may offer another package or an older version
meanwhile. Rollback and the fix exception work for an agent as for a person
(automatic, visible in the output). The stop message itself carries a line
addressed to an agent: do not apply the override yourself, show this message
to the human.

This is a request to the agent, not a lock, like the rest of the agent rules.

Rejected: nothing special (the risk explanation would be read by the one who
does not carry the risk); a typed confirmation (an agent in a terminal can
type it too, and it breaks honest scripts).

### D10. Which versions the rule judges (2026-12-09)

**Decided: only the versions this install adds or changes, plus a note about
the rest.** Versions already pinned in the project's lockfile are not judged
and never rewritten. If some of them are younger than the waiting period, one
line says so ("the project already has version X, 2 days old; this install did
not change it") and nothing stops.

Why: the rule is about the moment new code is let onto the machine. A pinned
version cannot be rolled back (it is exact), so judging it would mean either a
stop over someone else's update or rewriting what the user did not ask to
change. The vulnerability check of this install and the daily scan still cover
pinned versions.

Accepted gap: a fresh version that entered the lockfile past hiveguard is only
mentioned. Closed later by turning on the managers' own age gates (D1, step C).

Rejected: judging the whole tree; judging new versions with no note.

### D11. Who gets the rule switched on (2026-12-09)

**Decided: on for everyone, existing users included, with a one-time notice.**
The first run after the update explains once what changed, why, the period,
and how to change it or turn it off. After that the rule is visible in
`hiveguard doctor` and in the output of every install where it did something.
Every stop message says in one line that this is the release-age rule and
where it is configured.

Why: hiveguard is installed to protect without configuration; every other
check is on from the start; protection that must be switched on protects few.

Rejected: on for new installs only (two kinds of hiveguard, existing users
mostly stay unprotected); off for everyone.

### D12. Small points, accepted as a list (2026-12-09)

1. A vulnerability record with no severity yet counts as high for the fix
   exception.
2. `hiveguard doctor` hints for the managers' own age gates change from 1 day
   to 3, so hiveguard has one number everywhere.
3. Check-only mode shows everything without installing: what would be rolled
   back, what would stop, where the fix exception would fire.
4. A waiting period of zero turns the rule off, visibly: `doctor` shows a note
   "the release-age rule is off" (a note, not a warning).
5. The shell guard does not apply the release-age rule. Installs typed directly
   are still compared only with the list of compromised packages; by age they
   are covered by the later step (the managers' own age gates, D1 step C).
   Until then the rule protects only installs made through `hiveguard add`.

## Idea stage: closed 2026-12-09

All product branches are decided (D1–D12). Final wording of the messages is
settled with the spec; the drafts in D4 and D8 carry the required content.

## For the technical walkthrough (not decided here)

- How to learn publication dates from each of the ten registries, how fast,
  and what each private-registry setup returns.
- Which managers can work out a tree "as of a date" (rollback) and which
  cannot (stop); to be verified with real tools on the VM.
- How the fix exception reads "the version named as the fix" from a record,
  and which records count as curated.
- How "versions this install adds or changes" is told apart from pinned ones,
  per manager.
- Where the settings live (period, trusted list) and how the one-time notice
  is remembered.
- What the rule costs in time per install.
