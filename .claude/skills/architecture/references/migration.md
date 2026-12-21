# Remaining work — device checks, open debt, structural steps

The code follows the target since steps M0–M9 (2026-10-08/11; the commits of those days hold the
details). This file lists only what remains. Keep it short: delete a line once it's done, record
what you discover.

## Contents
1. Not verified outside the tests
2. Open debt
3. Remaining steps
4. How to run a step

---

## 1. Not verified outside the tests

Record a new one as a line (what, where, on which device); delete it once done.

- M10 release N (2026-12-21), on the phone, after the rules deploy (firebase `backlog.md` F12):
  install the APK, open each account online once — its list intact, then a birthday added,
  edited, wished and deleted, a group deleted, reminders still there; the console shows
  `user/{uid}/birthdays` filled and `migrations: ['m10']` on the profile.

## 2. Open debt

Record new debt as a row:

| # | Debt | Evidence | Consequence | Step |
|---|------|----------|-------------|------|
| 1 | `settings -> birthday`, kept and declared (2026-11-08, decision D13) | the guest takeover B5.5 (`guest_merge.dart`) is birthday-centric: duplicate plan, shared groups, `transferTo` marks | `settings` knows one module; the other modules' data go through the `core` hooks | Resolve with a generic per-module transfer if Birthdays becomes optional |

UX debt (contrast, 200 % text, labels, raw colors, dates without `DateFormat`) is tracked in the
ux-ui backlog (`ux-backlog.md`), not here.

## 3. Remaining steps

Sizes: S < 1 h, M ≈ half a day, L ≈ a day (agent + review).

### M10b — Close the older `birthday` collection · M · system change, release N+1
M10 release N (2026-12-21) moved birthdays to `user/{uid}/birthdays`, an account at a time
(firebase `references/migrations.md` §6, `schema.md` §3). Once every account in use carries
`migrations: ['m10']` (the maintainer checks in the console) and N runs on every device:
- drop the old path from the code: the `legacy` flags of `BirthdayRepository` and
  `CategoryRepository.deleteCategory`, `legacyBirthdaysProvider`, `copyLegacyBirthdays`,
  `BirthdayMigration`, `BirthdayMigrationPasses` and their calls (`AppInitializer`,
  `GuestMerge`, the writers' `legacyFor`, the eraser's `settle`), `perBatch` of the copy, the
  old mapping, the `migratedBirthdays` test override; `deleteAllUserBirthdays` keeps only the
  new path; the birthday list stops waiting for the profile;
- close `birthday` in the rules, `isTakenOver` with it — narrower than the installed N, so a
  `firestore.rules.hold` until N+1 is everywhere;
- the maintainer deletes the `birthday` collection in the console (the rollback goes with it);
  `UserProfile.migrations` may stay for the next migration.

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
