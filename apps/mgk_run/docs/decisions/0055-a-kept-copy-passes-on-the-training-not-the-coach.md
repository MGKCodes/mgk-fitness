# 0055 — A kept copy passes on the training, not the coach

**Status:** Accepted, 2026-12-23. Run 2.0.0.
**Supersedes in part:** [0035](0035-the-phones-training-belongs-to-one-account.md), for a copy whose account has been deleted

## Context

A runner deleting their account can keep the phone's copy. The account it
belonged to is gone, so the phone is left with no owner and the next account to
sign in claims it. [0035](0035-the-phones-training-belongs-to-one-account.md)
counts every table as training, so that account was given the coach
conversations, what the coach remembered and the injury notes along with the
runs, and with backup on it sent them to the server as its own.

## Decision

**What passes on is the runs and the plan.** The owner's ruling. When the copy is
left without an owner, and not at the later claim, the phone removes:

- every conversation and turn, the coach's summary, and the note that the summary
  has not been backed up;
- the injury notes on every plan, finished ones included. No session is built
  from them; only the coach reads them;
- the name the coach uses, which the next account would be greeted by and would
  have written to its own profile;
- the profile photo. The owner ruled on 2026-12-23 that it is part of who the
  runner is on the account, as the name is. It is still kept on the phone alone
  and never uploaded.

**Kept, and passed on:**

- the runs, with their routes, splits, best times and race names, and with the
  effort, the heart rate and **the notes** the runner put on them;
- every plan, with its weeks, sessions and marks;
- the rest of the profile, which the plan is worked out from: the goal, the
  current volume, the longest run, the days, the regular runs with the names the
  runner gave them, and a time trial.

**Some of that is health information, and some of it is in the runner's own
words.** A note such as "Knee sore from 5k" goes to the next account with its
run, and up to the server as theirs if they back up. The owner ruled on
2026-12-23 that notes stay with their runs.

**The coach goes first, then the owner record.** The rows go in one transaction.
The owner is a file, which cannot be in it. If the removal fails the phone keeps
its owner, so the next account is asked to erase everything rather than handed
it, and the screen says the copy could not be erased.

The same happens when erasing was asked for and failed, which also leaves a copy
with no owner. **Signing out is unchanged**: without an erase the phone keeps its
owner, and that account finds its conversations when it comes back.

## Obvious alternative

**Remove it when another account claims the phone.** The conversations of a
deleted account would then sit on the phone for as long as nobody signed in,
after the screen had said they were gone, and the same person making a new
account could not be told from a stranger.

## Cost function

Somebody who deletes their account, keeps the copy and signs up again has their
runs and plan and a coach that does not know them, injuries included. The screen
says so before they confirm.
