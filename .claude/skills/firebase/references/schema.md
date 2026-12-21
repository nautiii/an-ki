# Data map — every Firestore path AnKi reads or writes

Firestore has no schema: this file is it. It was written from the repositories on 2026-10-25;
update it in the same change as a repository's mapping, a query or `firestore.rules`. Types are
Firestore types; « absent » means older documents may lack the field and the reader must cope.

## Contents
1. `user/{uid}` — profile
2. `user/{uid}/categories/{id}` — private groups
3. `user/{uid}/birthdays/{id}` — birthdays (M10), and the older `birthday/{id}`
4. `books/{id}` — closed
5. `category/{id}` — shared groups
6. Firebase Auth
7. Queries and indexes
8. Account deletion
9. Shapes still read for old documents
10. Guest move to an existing Google account (B5.5)
11. `user/{uid}/bookSeries/{id}` — Livres series
12. `user/{uid}/bookVolumes/{id}` — Livres volumes
13. `user/{uid}/financeMonths/{month}` and `financeSettings/main` — Finances (encrypted)
14. `user/{uid}/ideas/{id}` — gift ideas (B4)

---

## 1. `user/{uid}` — profile

Owner: the path (`{uid}` = `request.auth.uid`). Rules: owner reads and writes, nobody else; the marked address deletes a marked profile (§10).

| Field | Type | Meaning, default when absent |
|-------|------|------------------------------|
| `name`, `surname` | string | names shown in the greeting; `''` |
| `pseudo` | string, optional | nickname |
| `categories` | array of string, legacy | shared groups picked before private groups (2026-10-24); ignored since 2026-11-04, never written |
| `themeMode` | string `system` · `light` · `dark` | absent → the legacy `isDark`, else `system` |
| `isDark` | bool, legacy | read only when `themeMode` is absent; deleted by the next theme change |
| `locale` | string `fr` · `en`, optional | language picked in Settings; absent → the phone's (first translated one of its preferred languages, else English). Not written at creation since 2026-11-08; older profiles keep the `'fr'` they were created with |
| `biometricToken` | string or null | set by the auth feature when the fingerprint lock is on; null or absent = off |
| `reminders` | map `{leads: [string], hour: int, minute: int}`, optional | default reminder setting (B6); absent → J-7 + J-0 at 10:00; unknown leads skipped, `sameDay` always added; written only by `ReminderPreferencesRepository.savePreferences` (`update`) |
| `transferTo` | string, optional | a guest moving to a Google account (§10): that account's address; the marked document is deleted by it |
| `modules` | map `{<module id>: bool}`, optional | the user's explicit module choices (D13, since 2026-11-09), e.g. `{books: true}`; absent or a missing id → that module's default (`enabledByDefault`: Anniversaires on, Livres off), `alwaysOn` wins (Anniversaires); a non-bool value or a non-map field is ignored; an id the registry doesn't know is kept and ignored |
| `quickAdd` | bool, optional | the add mode picked last (since 2026-11-20): `true` → « + » opens the one-line add, else the form (the default, also when absent or not a bool); not carried by a guest takeover |
| `migrations` | array of string, optional | data migrations done for this account (since 2026-12-21): `m10` once its birthdays are under `user/{uid}/birthdays` (§3); absent → none; non-strings skipped; written only by `recordMigration` (`arrayUnion`), never at creation |

- Written by `UserRepository.markForTransfer` (§10), `UserRepository.createUser` (transaction: creates only if absent, never overwrites;
  `modules` only when a choice exists),
  `updatePreferences` (`update`: `pseudo`, `themeMode` + delete `isDark`, `locale`), `updateNames`
  (`update`), `setModuleEnabled` (`update` of the field path `modules.<id>` alone, so two devices
  choosing two modules don't overwrite each other), `setQuickAddPreferred` (`update` of
  `quickAdd` alone), `recordMigration` (`arrayUnion` on `migrations`, §3), `deleteUser`;
  `AuthRepository.setBiometricToken` (`set` with `merge`).
- Read by `UserRepository.watchUser` (stream; null while the document doesn't exist),
  `fetchUser` (server read: the M10 move, §3) and
  `AuthRepository.isBiometricTokenValid` (`get`), `ReminderPreferencesRepository.watchPreferences`
  (the `reminders` field of the profile document).

## 2. `user/{uid}/categories/{id}` — private groups

Groups a user creates since 2026-10-24, plus the older ones copied from `category` on
2026-11-04 (§5). Owner: the path. Rules: owner reads and writes.

| Field | Type | Meaning |
|-------|------|---------|
| `name` | string | typed by the user |
| `icon` | int | Material icon code point; absent → `0xe148` (`Icons.category`) |
| `tone` | int, optional | index of the tone seed (`LabelTones`); absent on groups older than 2026-10-24 |
| `transferTo` | string, optional | guest move (§10): deleted by the marked address once copied |

- Ids come from `CategoryRepository.newCategoryId()`, generated on the shared `category`
  collection reference, so a private id never collides with a shared one and birthdays can
  point at either.
- Written by `createCategory` (`set` on that id), `updateCategory` (name, icon, tone; 43aa09e),
  `deleteCategory` (deletes the group and removes it from its birthdays' `categories` in the same
  `writeInBatches`, 3a6c87d; beyond one batch it is no longer atomic), `markForTransfer` and
  `takeOver` (§10); erased by `deleteAllUserCategories`. Read by `watchOwnCategories` (the whole
  subcollection, stream) and `fetchOwnCategories` (server read).

## 3. `user/{uid}/birthdays/{id}` — birthdays (M10), and the older `birthday/{id}`

Since step M10 (2026-12-21, rules 0463352), an account's birthdays live under its profile.
Owner: the path. Rules: owner reads and writes; the marked address deletes a marked document
(§10), as for `ideas`.

| Field | Type | Meaning, default when absent |
|-------|------|------------------------------|
| `name`, `surname` | string | trimmed; `surname` may be `''` |
| `day`, `month` | int | the birth date; **a document without them, or with a date that doesn't exist (month 13, 30 February, 29 February of a common year), is skipped** |
| `year` | int, optional | birth year; absent → unknown (no age); removed with `FieldValue.delete()` when an edit drops it; a non-int → unknown |
| `categories` | array of string | group ids, shared or private; `[]` |
| `picture` | string, optional | base64 JPEG (picked at 512 px, quality 80); undecodable → no photo |
| `wishedYears` | array of int | years the birthday was wished; `[]`; non-int values ignored |
| `reminders` | array of string, optional | the person's own leads (`monthBefore`, `weekBefore`, `dayBefore`, `sameDay`): absent → the default setting, `[]` → no reminder; written alone by `updateReminders` (person page), erased with `FieldValue.delete()` when back to the default |
| `wishMessage` | string, optional | the person's own wish message (≤ 500 characters, trimmed), shared by « Souhaiter » on the day and the day after: absent or blank → the default message; written alone by `updateWishMessage` (person page), erased with `FieldValue.delete()` when back to the default |
| `transferTo` | string, optional | guest move (§10): the marked address copies the document under its own path, then deletes it |

- No `uid` field, no timestamp: a date in three integers has no timezone, so a birthday no longer
  moves to the day before when read further west.
- Written by `BirthdayRepository.createBirthday` (`set` on an id drawn client-side by
  `newBirthdayId`, so the app can open the new person's page offline), `createBirthdays`
  (contacts import, batches of ≤ 500), `updateBirthday` (`update` of every draft field; `picture`
  only when a new one is given; never `reminders` nor `wishMessage`), `updateReminders`
  (`update` of `reminders` only), `updateWishMessage` (`update` of `wishMessage` only),
  `markWished` / `unmarkWished` (`update` with `arrayUnion` / `arrayRemove`), `deleteBirthday`,
  `CategoryRepository.deleteCategory` (`arrayRemove` of the group on its carriers),
  `copyLegacyBirthdays` (below), `deleteAllUserBirthdays`, `markForTransfer` and `takeOver` (§10).
- Read by `watchBirthdays` (whole subcollection, stream) and `fetchBirthdays`.

### Which path an account uses

The profile says it: `user/{uid}.migrations` holds `m10` once the account has moved (§1).
`legacyBirthdaysProvider` waits for a profile of the signed-in uid (never the previous account's,
during a switch), then every read and write of the account goes to one path: without the marker
(or without a profile), the older `birthday` collection, as before M10; with it,
`user/{uid}/birthdays`. Every `BirthdayRepository` method takes the uid and a `legacy` flag
(default `false`, the new path). The list therefore waits for the profile (from the cache,
usually at once); an unreadable profile stops the background replan (it fails, WorkManager
retries, the alarms already set stay).

A write made while the account moves (`BirthdayMigrationPasses.legacyFor`, in `BirthdayEditor`,
`CategoryEditor.remove`, `ContactImport`) waits for the switch, at most 10 s (the copy's server
reads), then goes to the new path if the account switched: written to the old path after the
copy read it, it would be lost. Account deletion and a guest's marks wait for a running move to
end, at most 30 s (`settle`): the copy would write documents back after the erasure, or leave the
guest's copies unmarked under its uid.

The move, `BirthdayMigration.run(uid)` (birthday feature): started by `AppInitializer` once per
session when the profile lacks the marker (never during an account deletion), and by `GuestMerge`
for the account a guest opens. It reads the profile on the server (marked: done), then
`copyLegacyBirthdays`: a server read of `birthday where uid ==` and of `user/{uid}/birthdays`,
then a `set` of each older document missing from the new path, same id (batches of 50: whole
documents, photos included, under the 10 MiB of a commit), in the new shape (`day`,
`month`, `year` from `date` read in the phone's timezone — the day the app showed — `year` only
when `yearKnown` isn't `false`; `uid`, `date`, `yearKnown` and `transferTo` dropped, every other
field kept as it is; a document without `date` isn't copied). A document already on the new path
is never overwritten (another device or a takeover may have changed it), so the copy run twice
writes nothing. Then `recordMigration` (`arrayUnion` on `migrations`), sent right after the
batches without waiting for their acknowledgement: Firestore sends one device's writes in order,
so the marker reaches the server after the documents, and the account switches as soon as both
sit in the cache — a network cut after the reads no longer sends its writes to the old path.
Without a profile read, the account switches only once the marker found one (`recordMigration`
false on `not-found`: a profile created meanwhile, the account a guest opens, gets it; else
`AppInitializer` runs the move once more when the profile appears). Offline, the server reads
fail and nothing changes until the next launch. Concurrent runs for one account share one.

What the switch can lose: a second device whose cached profile lacks `m10` shows the older list,
and plans reminders from it, until the server profile reaches it; its writes made offline before
it learns of the switch stay in the older collection, invisible after it. Only the maintainer's
devices use the app (decision of 2026-12-21): open the new build on each one online, and never an
older APK after the switch. A copy batch the server refuses after the switch (a rules bug, not a
network cut, which only delays it) fails the move with the marker kept: those documents are
missing from the new path but still in `birthday`, so a copy run again catches them up — check
the counts before M10b.

The older documents stay where they are, the rollback until the cleanup (`architecture`
`references/migration.md` §3).

### The older `birthday/{id}` (until every account has moved)

Owner: the `uid` field. Rules: read and delete by the owner; create only with one's own `uid`;
update by the owner without changing `uid`; the marked address deletes or takes over a marked
document (§10). Same fields as above, except the date and the owner:

| Field | Type | Meaning, default when absent |
|-------|------|------------------------------|
| `uid` | string | owner; on every document, written on create and update |
| `date` | timestamp | local midnight of the birth date; year 2000 when unknown; **a document without it is skipped** (and not copied) |
| `yearKnown` | bool | absent → `true`; `false` → ignore the year in `date` |

- Written, for an account without the marker, by the same methods with `legacy: true`
  (`createBirthday` and `createBirthdays` write `uid`, `updateBirthday` rewrites `uid` and always
  writes `yearKnown`), and by a guest's `markForTransfer`; deleted by `deleteBirthday`,
  `deleteAllUserBirthdays` (both paths, whatever the marker) and a takeover (§10).
- Read by `watchBirthdays` / `fetchBirthdays` with `legacy: true`
  (`where('uid', isEqualTo: uid)`) and by `copyLegacyBirthdays`.

## 4. `books/{id}` — closed

The old scanner list, replaced by the Livres shelf (§11, §12) on 2026-11-09. The app no longer
reads, writes, imports, erases or moves it, the rules no longer open it and its index is out of
`firestore.indexes.json`; the console showed no document left on 2026-11-27 (no migration). The
held rules deploy and the production index deletion: `console.md` §11.

## 5. `category/{id}` — shared groups

The four predefined groups, created by hand in the console and flagged `predefined: true`. Rules:
a signed-in user reads documents with `predefined == true`; nobody creates, updates or deletes.
Older users' groups (app versions before 2026-10-24) were copied by the maintainer under
`user/{uid}/categories` on 2026-11-04 (`console.md` §10) and are no longer readable here.

| Field | Type | Meaning |
|-------|------|---------|
| `name` | string | a key the UI translates (`family`, `friend`, `colleague`, `other`) |
| `predefined` | bool | `true`; required by the rules and the query (added in the console, `console.md` §10) |
| `icon` | int | Material code point |
| `tone` | int, optional | absent on these documents |

- Read by `CategoryRepository.watchCategories`: `where('predefined', isEqualTo: true)`, mandatory
  (rules are not filters). The app never writes here.

## 6. Firebase Auth

- Providers: Google (needs each signing key's SHA-1, console runbook §4), e-mail/password (reset
  link in the app's language: `setLanguageCode` before `sendPasswordResetEmail`, templates in the
  console), anonymous (« invité »).
- Linking a guest to Google keeps the uid, so every document stays its own. A Google account
  that already has data takes the guest's documents over instead (§10).
- E-mail enumeration protection is on: a wrong e-mail or password answers
  `invalid-credential` (`AuthFailure.invalidCredentials`); a reset to an unknown address
  « succeeds » silently.
- Deleting the Auth account deletes no document and fails with `requires-recent-login` on an
  old sign-in, so the app confirms the identity first (§8); a guest cannot, and is signed out
  after its data is erased.

## 7. Queries and indexes

| Query | Index | Where |
|-------|-------|-------|
| `user/{uid}/birthdays` (all, stream and server reads) | none | — |
| `birthday` where `uid ==` (accounts not moved yet, the M10 copy, account deletion) | automatic single-field | — |
| `user/{uid}/bookSeries`, `user/{uid}/bookVolumes` (all, streams and server reads) | none | — |
| `user/{uid}/bookVolumes` where `seriesId ==` (merge of two series) | automatic single-field | — |
| `category` where `predefined ==` | automatic single-field | — |
| `user/{uid}/categories` (all) | none | — |
| `user/{uid}/ideas` (all, stream and server reads) | none | — |
| `user/{uid}/ideas` where `personId ==` (a person deleted) | automatic single-field | — |

`firestore.indexes.json` also carries a field override on `user.name` that exists in production
(its default indexes, listed explicitly); keep it so a deploy doesn't offer to remove it. The
emulator serves every query without indexes: a missing one surfaces only against production, as
`FAILED_PRECONDITION` with a console link in logcat.

## 8. Account deletion

`AccountDeletion.deleteAccount()` (settings feature) runs `AuthController.confirmIdentity()`
(Google picker, the password typed in the dialog, nothing for a guest), then `_eraseData(uid)`,
then `AuthController.deleteAccount()`; nothing is erased unless the identity is confirmed.
`_eraseData` runs every module's eraser (`userDataErasersProvider`, a `core` provider that `app/`
overrides from the module registry, `app/modules/module_data_hooks.dart`; it throws without the
override), in registry order, then deletes the profile. Every registered module counts, active or
not: a disabled module keeps its data, which still leaves with the account (decision D13). The
first eraser that fails stops the run, and the profile and the account stay.

| Order | Module | Erases | How |
|-------|--------|--------|-----|
| 1 | Anniversaires (`birthdaysModule.data`) | `user/{uid}/birthdays` and `birthday` where `uid ==`, whatever the marker (§3) | server reads, then batches of deletes |
| 2 | Anniversaires | `user/{uid}/categories` | query, then batches (a subcollection survives its parent) |
| 2b | Anniversaires (`ideaDataEraserProvider`) | `user/{uid}/ideas` | server read, then batches of deletes |
| 3 | Livres (`booksModule.data`, `shelfDataEraserProvider`) | `user/{uid}/bookVolumes`, then `user/{uid}/bookSeries` | server reads, then batches of deletes, one collection after the other |
| 4 | Anniversaires | the contact links of this phone (`contact_links_<uid>`, secure storage, not Firestore: decision D16) | best effort: a storage failure is logged, the deletion goes on |
| 5 | Finances (`financesModule.data`, `financeDataEraserProvider`) | `user/{uid}/financeMonths`, `user/{uid}/financeSettings`, then this phone's key (`finance_key_<uid>`, secure storage) | server reads, then batches of deletes; the key best effort (another phone keeps its own, useless without the documents) |
| 6 | — | `user/{uid}` | delete |
| 7 | — | the Auth account | after the data, identity confirmed first (a guest that gets `requires-recent-login` is signed out) |

Rules of the run:
- The deletion queries read the server (`Source.server`): offline nothing starts, else a partial
  cache would leave documents (a66f754).
- `AppInitializer` doesn't recreate the profile during `AccountDeletion`, and recreates it if the
  Auth deletion fails (`app/bootstrap/app_initializer.dart`; a66f754).
- After `deleteCurrentUser` nothing is written to the profile (the session is gone, the rules
  refuse); only the device's biometric token is cleared (a660627).
- What survives: the older non-predefined `category/{id}` documents (`console.md` §10, last
  step, not done) and, after a takeover, the guest's empty anonymous Auth user.

Not in Firestore on purpose: a person's link to a phone contact (P5) lives on the phone only,
`flutter_secure_storage` key `contact_links_<uid>` (JSON `{birthday id: {number, name}}`), read
and written by `ContactLinkRepository`. Another device, or this one after a reinstall, shows the
person unlinked. Deleting a birthday forgets its link; a guest takeover moves the links (§10).

Deleting one person (`BirthdayEditor.delete`, once the « Annuler » snackbar closes) also runs
every module's person eraser (`personDataErasersProvider`, a `core` provider that `app/`
overrides from the registry, `ModuleData.personEraser`; empty without the override): today
`IdeaRepository.deleteIdeasOf` (§14), unawaited, best effort, offline from the cache. An idea
left behind is shown nowhere and leaves with the account.

Invariant: every per-user path in this file appears in this table. A new collection adds its
`deleteAllUser…` method, a call in its module's eraser (`ModuleData.eraser`, in
`app/modules/<module>_module.dart`) and a test (`test/app/modules/module_data_hooks_test.dart`).

## 9. Shapes still read for old documents

Delete a line only when no such document can remain (migrated, or the field rewritten
everywhere):
- `birthday` documents themselves: read for an account without the `m10` marker and copied by
  the M10 move (§3), until every account has moved and the collection is deleted.
- `birthday` without `yearKnown` (year known), `wishedYears` (never wished), `reminders` (default setting) or `wishMessage` (default message); `user/{uid}/birthdays` without `year` (unknown), `wishedYears`, `reminders` or `wishMessage`.
- `user` without `migrations` (every profile before 2026-12-21): no migration done.
- `user` without `reminders` (default setting).
- `user` without `modules` (every profile before 2026-11-09): no choice, the defaults —
  Anniversaires alone, Livres off. No migration: an account that had scanned books sees them
  again once Livres is turned on (Réglages › Modules).
- `user` with `isDark` instead of `themeMode`.
- `user.categories` (shared groups picked before): no longer read nor written since 2026-11-04;
  older profiles keep it, ignored, until the account is deleted.
- `category` without `tone`; any group without `icon`.
- `birthday` without `date`: skipped, not shown.
- `bookSeries` without `keys` (matched by its folded name), `complete` (not complete), `next` or
  with a `next` whose `status` or `source` is unknown (no information); `bookVolumes` without
  `lookup` (found when it has a title, else pending), `addedAt` (the oldest), with a decimal
  `number` (whole: kept; else unclassified).
- A contact imported before 2026-10-12 without a year: `date` in 2000 without `yearKnown`, so read
  as born in 2000; only the birthday form fixes it (99771e2).

## 10. Guest move to an existing Google account (B5.5)

A guest whose Google account already has AnKi data opens that account with its birthdays
(`GuestMerge`, `lib/features/settings/providers/guest_merge.dart`, d99cce9). Signing in replaces the anonymous session, so a plain copy
would leave the guest's documents orphaned under a uid nobody opens again. They move instead:

1. As the guest, online (server reads, marks awaited until the server acknowledges them, within
   20 s for all of them: `markTimeout`, else `GuestMergeFailure.offline`):
   `markForTransfer` writes `transferTo` = the chosen Google address (an owner's ordinary
   update), in this order: the birthdays, where the guest has them (its profile read on the
   server: `birthday` before its M10 move, else `user/{uid}/birthdays`), `user/{uid}/categories`, then each other module's
   transfer, then `user/{uid}`. `GuestMerge` marks the birthdays and groups itself (their
   duplicate plan); the other modules go through `guestDataTransfersProvider`, a `core` provider
   that `app/` overrides from the module registry (`app/modules/module_data_hooks.dart`), every
   registered module, active or not: Anniversaires (`ideaGuestTransferProvider`) reads on the
   server and marks `user/{uid}/ideas`; Livres (`shelfGuestTransferProvider`) reads on the server
   and marks `user/{uid}/bookSeries` and `user/{uid}/bookVolumes`; each keeps what it read in
   memory (`MarkedShelf`, the ideas list).
2. Sign-in with that Google account (`AuthController.openGoogleAccount`).
3. As the target, by the ids and contents kept in memory (no query on someone else's data):
   the target's own birthdays move first (`BirthdayMigration.run`, §3: copied under
   `user/{target}/birthdays`, the marker recorded when it has a profile), and are read there for
   the duplicate plan. `takeOver` then copies each guest birthday the target doesn't have, whole
   (the guest's `Birthday` read at step 1), under `user/{target}/birthdays` with its id and
   remapped `categories`, and skips one the target already has (the import's matching rule:
   folded name, day and month), the record kept receiving what it lacks and a duplicate had
   (`GuestMergePlan.fills`, ux D29: photo, own reminders unless « none », wish message, the
   `wishedYears` added — `arrayUnion` on a record of the target, a union written with the copy
   on a moved one); once every copy is acknowledged, it deletes the guest's birthdays, moved and
   duplicate, where the guest had them (a failed copy deletes nothing); guest groups are recreated under `user/{target}/categories` with their
   ids, or mapped to a target group of the same folded name, and deleted under
   `user/{guest}/categories` (before the birthdays move); then each module's takeover runs,
   receiving `GuestMergePlan.keptFor` (each duplicate guest record → the record kept)
   (Anniversaires' ideas: copied under `user/{target}/ideas` with `set` and their ids, each
   `personId` mapped to the record kept when its person was a duplicate, then the guest's marked
   ideas deleted; Livres: the target reads its own shelf, `planShelfTakeOver` maps a guest series sharing a key
   with one of the target's to it and adds its keys, skips a volume whose id or ISBN the target
   owns, copies the rest under `user/{target}/…` with `set`, then deletes the guest's marked
   series and volumes), and the guest profile is deleted.
   Before those writes, the guest's contact links on this phone (§8) move to the target: a
   moved record keeps its link, a duplicate's goes to the record kept
   (`GuestMergePlan.keptFor`) unless that one has its own.
   A takeover that fails leaves `GuestMergeFailure.incomplete` and the guest profile in place.
   First of all, as soon as the account opens, the modules the guest had turned on
   (`modules.<id> = true` of the guest profile read at step 1) are turned on for the target
   (`setModuleEnabled`, unawaited optimistic writes; never one turned off), so moved data shows
   even when a takeover stops halfway. A target without a profile document keeps its defaults
   (the `update` fails, logged).

Rules (`rules.md` §1): the marked address may delete a marked document, and update a marked
`birthday` document only to make it its own without the mark (`isTakenOver`: what the app did
before M10, which copies instead; kept for older installs until the old collection closes); it
never reads them.
What stays: the empty anonymous Auth user; a move cut between steps 2 and 3 (app killed) leaves
marked documents nobody claims; an unverified address (marks set, takeover refused:
`GuestMergeFailure.incomplete`) leaves the documents marked; on a duplicate, what the record
kept already has wins (its photo, reminders, message), and a guest's « no reminder » is not
carried over; a guest copy cut midway (M10 path) leaves the guest's documents under
`user/{guest}/birthdays`, marked, until a new attempt.

## 11. `user/{uid}/bookSeries/{id}` — Livres series

A series the user follows (One Piece, Blacksad…). Owner: the path. Rules: owner reads and writes;
the marked address deletes a marked document (§10). Added 2026-11-09, rules deployed
(`rules.md` §1).

| Field | Type | Meaning, default when absent |
|-------|------|------------------------------|
| `name` | string | shown name; `''` |
| `keys` | array of string | matching keys (`seriesKey`: folded name, punctuation as spaces): the name's, plus former names after a rename or a merge; `[]` → matched by its folded name; non-strings skipped |
| `complete` | bool, optional | closed by the user; written only when true at creation; absent → false |
| `next` | map, optional | the next volume: `number` int, `status` `released` · `announced` · `unknown`, `date` string `2026-12-03` or `2026-12` (optional, never a `Timestamp`: no timezone shift), `source` `bnf` · `googleBooks` · `user`, `checkedAt` timestamp, `coverUrl` string (optional: that volume's cover from the BnF, Decitre or Google Books, kept when a date is entered; a volume out without one is checked once more from 2026-12-08 if its last check came before that day or before its release); unreadable or an unknown status/source → no information |
| `artwork` | map, optional | the series image from AniList (D15): `url` string or null (nothing matched), `forName` string (the name of the last lookup: a rename asks again only when nothing matched, a found image stays), `checkedAt` timestamp, `lastVolume` int (optional: the work is finished in that many volumes per AniList, matched by a whole title; not positive → unknown), `endChecked` true (written only true: the lookup read the work's status; absent on a found image → asked again once); unreadable → not looked up yet |
| `edition` | map, optional | the edition the series collects (D14), read in the BnF record of its highest volume with an ISBN: `name` string (absent: the usual edition), `isbn` the volume read, `since` timestamp (when that name was first read: catalogue information older than it is checked again), `unknown` true when the BnF had no record and no edition was known (no filtering until a higher volume; written only true); without `isbn` or `since` → not read yet (no filtering) |
| `createdAt` | timestamp | the app's clock at creation; not read |
| `transferTo` | string, optional | guest move (§10) |

- Ids drawn client-side (`newSeriesId`), so a series exists offline before its write.
- Written by `BookshelfRepository.createSeries` (`set`), `renameSeries` (`update` of `name`,
  `keys` with `arrayUnion`), `mergeSeries` (the target's `keys` with `arrayUnion`, the source
  deleted, in the batch that moves its volumes), `setSeriesComplete`, `setNextVolume` (`next`,
  `FieldValue.delete()` to clear), `setSeriesArtwork` (`artwork`, the whole map), `setSeriesEdition` (`edition.name`,
  `edition.isbn`, `edition.since`, `edition.unknown` field by field, `name` and `unknown`
  deleted when absent),
  `takeOver` (§10); deleted with its last filed volume by `deleteVolumes`
  and `classifyVolume` (`emptiedSeries`, §12); erased by
  `deleteAllUserData`.
- Read by `watchSeries` (whole subcollection, stream; `bookSeriesProvider`) and `fetchShelf`
  (server read: import, takeover).

## 12. `user/{uid}/bookVolumes/{id}` — Livres volumes

A volume the user owns. **Id = its ISBN-13** for a scanned volume (normalised, check digit
verified): rescanning, offline or from two devices, rewrites the same document; a volume added without scanning (« Ajouter une
série », « J'ai aussi les tomes … ») has a client id (`newVolumeId`), even once a search gave it an
`isbn`. Owner: the path. Rules: as §11.

| Field | Type | Meaning, default when absent |
|-------|------|------------------------------|
| `seriesId`, `number` | string, int, optional | its series and whole number; absent (or a series that no longer exists, or a number outside 1–1000) → « à classer » |
| `isbn` | string, optional | ISBN-13: the scanned one (= the id), or the one of the record found by series and number for a volume added without scanning (since 2026-11-15); a scan of that ISBN is « déjà dans votre collection » |
| `title` | string | catalogue title, then « : subtitle »; written only when not empty; `''` |
| `authors` | array of string | written only when not empty; `[]` |
| `imageUrl`, `publisher`, `publishedDate` | string, optional | from the catalogues (`publishedDate` as the source gives it: `2013`, `2013-06-28`) |
| `lookup` | string `found` · `notFound` | metadata search; **`pending` is never written** (a merge must not downgrade a found volume): absent → `found` with a title, else `pending`. A volume added without scanning is written without it (pending), then searched by its series and number; the volumes added by hand before 2026-11-15 carry `found` and are never searched |
| `addedAt` | timestamp | the app's clock at the scan; absent → the oldest |
| `coverCheckedAt` | timestamp, optional | the last time every catalogue answered for this volume (BnF record and its cover, Google Books by ISBN): set by a scan or a catch-up pass (`ShelfEditor`, `volumesToRefresh`) where none failed, kept as it was otherwise; absent → asked again at the next pass. An incomplete volume (`notFound`, no `imageUrl`, a `publishedDate` without its day, unsorted) is asked again 2, 7 and 30 days after `addedAt`, and once more from 2026-12-08 if it has no cover and was checked before that day (fewer cover sources then: BnF and Decitre since D18). `imageUrl` may be the BnF cover address (`catalogue.bnf.fr/couverture?…idArk=…`) |
| `transferTo` | string, optional | guest move (§10) |

- No summary or description (size, Google APIs terms §5(e)(1)).
- Written by `saveScannedVolume` (`set` with merge, known fields only: a pending rescan erases
  nothing), `classifyVolume` (`update`, `FieldValue.delete()` to unclassify), `deleteVolumes`,
  `mergeSeries` (`seriesId`), `takeOver` (§10); erased by
  `deleteAllUserData`. A new series and the volume that opens it go in one batch
  (`saveScannedVolume(withSeries:)`). `ShelfEditor.addScanned`, already identified (today's
  scanner sheet: the lookup ran before « Ajouter »), writes the volume found at once; without
  it, writes it pending, then completes it from the lookup (BnF and Google Books,
  `VolumeLookup`): found → its series (same key, or a new one at medium or high confidence) or
  unclassified; unknown to both → `notFound`; network or quota error → stays pending, for
  `completePending`. A volume removed or classified during the lookup is neither recreated nor
  moved. `completePending` (every Livres page, on opening and resume) then searches the volumes
  added without scanning by series name and number (BnF, then Google Books when the BnF has no
  record; `describesVolume` checks the series key and number; then the series' usual publisher (else the most frequent among the records), a volume numbered in its publisher's collection (BnF 225, not an art book or box set the 461 also links) and the latest printing first: `backfillRecordOf`),
  40 per pass: found → `completeVolume` (`update`, so a volume removed by « Annuler » is not
  recreated) with title, authors, cover, publisher, date and `isbn`; known nowhere → `found`
  without title; BnF error → the pass stops; Google error → stays pending. A scanned volume placed
  at a number already held by a volume that was not scanned replaces it in the same batch
  (`saveScannedVolume(replacing:)`); two scanned editions of a number both stay.
  `addManualVolumes` writes the volumes added without scanning; `deleteVolumes` removes volumes
  (the volume sheet, the scanner ticket, « Annuler »). A series never outlives its last filed
  volume: a removal (`deleteVolumes(emptiedSeries:)`) or a move to another series or back to
  « À classer » (`classifyVolume(emptiedSeries:)`) deletes the `bookSeries` document it
  empties in the same batch (`seriesEmptiedBy`).
- Read by `watchVolumes` (whole subcollection, stream; `bookVolumesProvider`, joined with the
  series by `shelfOf` in `shelfProvider`), `fetchShelf` (server read) and `mergeSeries` (`where
  seriesId ==`, cache or server).

## 13. `user/{uid}/financeMonths/{month}` and `financeSettings/main` — Finances (encrypted)

The Finances module (decision D20): the operations of the BoursoBank current account, imported
from its CSV export. **Every document is an envelope**: Firestore never sees an amount, a label
or a category. Owner: the path. Rules: the owner reads and deletes; writes only the envelope
(exact keys, `v == 1`, a 12-byte `nonce`, `ct` under 900 000 bytes), a month id `yyyy-MM`, the
settings id `main`.

| Field | Type | Meaning |
|-------|------|---------|
| `v` | int | envelope version, 1 |
| `keyId` | string | id of the key that sealed it (≤ 64 chars): another one → unreadable on this phone |
| `nonce` | bytes (12) | random per write |
| `ct` | bytes | ChaCha20-Poly1305 ciphertext and tag (RFC 8439); associated data: `anki-finance/v1/` + the document path |
| `updatedAt` | timestamp | the app's clock at the write |

Plaintext (JSON, inside `ct`), read tolerantly (unknown keys ignored, a malformed entry
skipped):
- month `{yyyy-MM}`: `{"ops": [{"id", "d" (day of month), "a" (amount in cents, signed), "l"
  (label, without card, IBAN or account numbers; `''` when nothing else was left), "c"
  (category, `''` = to categorize), "s" (BoursoBank's subcategory, optional)}]}`.
  The id hashes the operation's date, amount, raw bank label and rank among identical ones in
  the file, so importing a statement again adds nothing; the raw label itself isn't kept.
- `main`: `{"rules": {folded label: category}, "excluded": [categories left out of the budget],
  "lastImport": ISO date}`.

- Key: 32 random bytes per account, on this phone only (`flutter_secure_storage`
  `finance_key_<uid>`, JSON `{id, key}`, namespace `anki_finance`, `resetOnError: false`),
  created at the first import once `hasData` (server reads of one month and `main`) found
  nothing; offline, the first import waits. Absent or unreadable while documents exist
  (another phone, reinstall, restored backup): the module offers to erase them and import
  again.
- Written by `FinanceRepository.saveMonths` / `saveSettings` (batches of `set`; an import, a new
  category), months older than 24 months deleted by the next import; erased by
  `deleteAllUserData` (server reads, batches; through `erase` from the screen, and
  `deleteMonths` for the months sealed elsewhere). Read by `watchMonths` and `watchSettings`
  (whole collection / document, streams, decrypted on the phone).
- No index: whole-collection reads only.

## 14. `user/{uid}/ideas/{id}` — gift ideas (B4)

Gift ideas noted for a person, on their page (feature `ideas`, module Anniversaires). Owner: the
path. Rules: owner reads and writes; the marked address deletes a marked document (§10), as for
`bookSeries`. Added 2026-12-10 (65d2f78), rules deployed by the maintainer, confirmed
2026-12-13 (`rules.md` §1).

| Field | Type | Meaning, default when absent |
|-------|------|------------------------------|
| `personId` | string | the person's id (`user/{uid}/birthdays/{id}`, or `birthday/{id}` before M10: the move keeps it); absent or empty → the idea isn't read (reserved for a future « to sort » box, never written at step 1) |
| `title` | string | the text without the link; `''` (or another type) → shown by the link's domain |
| `url` | string, optional | an http(s) link, removed with `FieldValue.delete()`; `''` → none |
| `createdAt` | timestamp | the app's clock (`clockProvider`) when noted: the list's order; absent or unreadable → the oldest |
| `givenAt` | timestamp, optional | given at; absent → still an idea; `FieldValue.delete()` to take it back |
| `transferTo` | string, optional | guest move (§10) |
| *reserved* | — | `source` (`suggested`, step 2), `offers` (step 3): never written at step 1, ignored |

- Ids drawn client-side (`newIdeaId`).
- Written by `IdeaRepository.createIdea` (`set`), `updateIdea` (`title`, `url`), `setGiven` /
  `clearGiven`, `deleteIdea`, `deleteIdeasOf(uid, personId)` (a person deleted, §8),
  `deleteAllUserIdeas` (account, §8), `markForTransfer` / `takeOver` (§10).
- Read by `watchIdeas` (whole subcollection, stream; `ideasProvider`), sorted on the phone
  (`personIdeas`: open ideas by `createdAt` ascending, given ones by `givenAt` descending).
- No composite index; nothing to migrate (new collection).
