# Remaining work — device checks, open debt, structural steps

Migrations M0–M10 (2026-10-08 → 2026-12-26) brought the code to the target architecture, up to
go_router, the auth split and birthdays under `user/{uid}/birthdays`; git history has the details.

This file lists only what remains. Keep it short: delete a line once it's done, record what you
discover.

## Contents
1. Not verified outside the tests
2. Open debt
3. Remaining steps
4. How to run a step

---

## 1. Not verified outside the tests

Record a new one as a line (what, where, on which device); delete it once done.

Nothing owed.

## 2. Open debt

Record new debt as a row:

| # | Debt | Evidence | Consequence | Step |
|---|------|----------|-------------|------|
| 1 | `settings -> birthday`, kept and declared (2026-11-08, decision D13) | the guest takeover B5.5 (`guest_merge.dart`) is birthday-centric: duplicate plan, shared groups, `transferTo` marks | `settings` knows one module; the other modules' data go through the `core` hooks | Resolve with a generic per-module transfer if Birthdays becomes optional |

UX debt (contrast, 200 % text, labels, raw colors, dates without `DateFormat`) is tracked in the
ux-ui backlog (`ux-backlog.md`), not here.

## 3. Remaining steps

Sizes: S < 1 h, M ≈ half a day, L ≈ a day (agent + review).

None planned.

## 4. How to run a step

1. Re-read the step and the current code; adjust the plan before starting.
2. Lock behaviour first: add the missing tests before moving code.
3. Move with `git mv` (history follows), fix imports — the relative `../support/` imports of a
   moved test too — and keep each commit compiling; never mix a move with a behaviour change.
4. Run `bash .claude/hooks/verify-index.sh` (format, project norms, l10n,
   `dart analyze --fatal-infos`, tests, `test/architecture/` included).
5. After changing providers or shared test fakes, re-run the ux-ui snapshot script: the analyzer
   skips `.claude/` and the script only compiles once copied, so only a run proves it still works
   (steps in its header).
6. Update this file: the finished step and the cleared debt deleted, discoveries added to §2;
   general gotchas go to `patterns.md` §15.
7. Commit through the git-workflow skill, step 4 (stage in one call, commit the index in the next,
   after the checks and the reviewer): one intent per commit.
