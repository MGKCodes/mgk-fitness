# 0054 — Backup turned off is off for the account

**Status:** Accepted, 2026-12-23. Run 2.0.0.
**Supersedes in part:** [0012](0012-backup-is-consented-restore-only-adds.md), its paragraph "Consent is still per phone"

## Context

The answer about backing up lived on each phone and nowhere else. Turning backup
off on one phone deleted the copy on the server, and another phone on the same
account with a yes of its own sent its copy up again the next time it opened.
The runner had withdrawn consent, been told the copy was gone, and it was back.

## Decision

**Off on one phone is off for the account.** The owner's ruling.

- **The account's answer is a row**, `core.backup_answers`: one for each account
  and app, on or off, and when. The server stamps the time. **No row means
  allowed**, so every account from before this, and the 1.1.0 app, is as it was.
- **The server refuses backup rows while it is off.** A restrictive policy, for
  insert and update only, on every table the backup writes. Reading and deleting
  are never refused: turning backup off has to delete, and a restore reads. In
  the coach's shared tables it is about Run's rows, never Lift's.
- **The phone's own yes still decides whether anything leaves it.** Turning
  backup on on one phone turns it on on no other. What the account adds is that a
  yes stops counting once backup has been turned off somewhere else.
- **Off stops this phone first, then tells the account, then deletes.** That the
  account is owed the off is written down before anything else, so an app closed
  at any point still tells it. Uploads here stop without waiting for the network, and the account knows before the
  delete begins, so a row from another phone during it is refused. On tells the
  account first.
- **Each phone looks once at launch and once when it returns to the front**, and
  never for an upload. A phone with no yes does not look. If the account says
  off, this phone's answer becomes off, what it has not sent stays in its
  outbox, and the runner is told once, on You and by the switch.
- **A refused row is not a failing backup.** The phone looks at the account's
  answer, turns itself off and records nothing.
- **The delete is owed until it has worked.** It is asked for again at each look,
  in this run of the app or a later one, and is dropped once the account has
  heard that backup is on again, from here or from another phone. An on that
  never arrived drops nothing. While it is owed the backup screen says that
  what was stored could not be removed yet.
- **What is owed is kept for its account.** It can only be sent in that account's
  session. If somebody else signs in on the phone first, it waits, erasing the
  phone does not lose it, and it is sent when that account next signs in there.
  Until then that account is not told. Only deleting the login clears it. Holding up the sign-out or the next
  sign-in for it would leave a runner with no signal unable to leave the phone.
- **An off always counts, even one made with no signal.** It is sent when the
  phone reconnects, whatever the account says by then, and what is stored is
  deleted. The owner's ruling, 2026-12-23. A runner who turned backup off has
  withdrawn consent, and must not find it running because another phone had
  turned it on in between.
- **An on made with no signal counts less.** No phone's clock is compared: a phone
  remembers the stamp of the answer it last saw, and passes an on on only if the
  account's answer is still that one. If it has moved, the account's stands. What moved it
  can be this phone's own off, which arrived without this phone hearing so.
  Backup then stays off and what is stored is deleted, and the runner is not told
  that another phone did it.
- **A no from a phone that was not backing up is that phone's alone.** It is the
  answer to "keep a copy?" on a new phone, and it must not end the backup of the
  phone being replaced.
- **An app ahead of its server treats a missing table as allowed.**

## Obvious alternative

**Keep the answer on the server alone.** A yes given on one phone would then send
another phone's training without that phone ever being asked, and an app with no
signal would not know whether it may send. ADR-0012's reason for a local answer
stands: what the server holds here can only stop an upload, never start one.

## Cost function

- **A stale off can remove a newer backup.** An off made with no signal, on a
  phone that is not opened again for days, is sent when it is. If backup was
  turned on from another phone meanwhile, that is turned off and its copy on the
  server is deleted. Both phones keep everything they hold, and the other phone
  is told that backup was turned off on another phone. The same happens if the
  off had arrived but its answer was lost. The owner has accepted this.
- **1.1.0 shows its failure line.** It does not know the answer exists. On an
  account a 2.0.0 phone has turned off, its uploads are refused and it says its
  last backup did not go through, until backup is turned on again or it updates.
- **Our server now holds one fact about a runner who said no**: that they did,
  and when. Only for one who had said yes on that phone first.
- **Deleting Run's data and keeping the login leaves the row**, so an off stays
  off. It goes with the login. If there was no off to keep, another phone with
  its own yes still sends its copy up after such a deletion, as it does today.
- **One statement can land.** A row whose insert had already begun when the off
  was stored is accepted, and may miss the delete. The window is the length of
  one statement.
