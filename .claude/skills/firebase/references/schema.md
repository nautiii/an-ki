# Data map — every Firestore path AnKi reads or writes

Firestore has no schema: this file is it. It was written from the repositories on 2026-10-25;
update it in the same change as a repository's mapping, a query or `firestore.rules`. Types are
Firestore types; « absent » means older documents may lack the field and the reader must cope.

## Contents
1. `user/{uid}` — profile
2. `user/{uid}/categories/{id}` — private groups
3. `birthday/{id}`
4. `books/{id}`
5. `category/{id}` — shared groups
6. Firebase Auth
7. Queries and indexes
8. Account deletion
9. Shapes still read for old documents
10. Guest move to an existing Google account (B5.5)
11. `user/{uid}/bookSeries/{id}` — Livres series
12. `user/{uid}/bookVolumes/{id}` — Livres volumes
13. `user/{uid}/financeMonths/{month}` and `financeSettings/main` — Finances (encrypted)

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

- Written by `UserRepository.markForTransfer` (§10), `UserRepository.createUser` (transaction: creates only if absent, never overwrites;
  `modules` only when a choice exists),
  `updatePreferences` (`update`: `pseudo`, `themeMode` + delete `isDark`, `locale`), `updateNames`
  (`update`), `setModuleEnabled` (`update` of the field path `modules.<id>` alone, so two devices
  choosing two modules don't overwrite each other), `setQuickAddPreferred` (`update` of
  `quickAdd` alone), `deleteUser`; `AuthRepository.setBiometricToken` (`set` with `merge`).
- Read by `UserRepository.watchUser` (stream; null while the document doesn't exist) and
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

## 3. `birthday/{id}`

Owner: the `uid` field. Rules: read and delete by the owner; create only with one's own `uid`;
update by the owner without changing `uid`; the marked address deletes or takes over a marked document (§10).

| Field | Type | Meaning, default when absent |
|-------|------|------------------------------|
| `uid` | string | owner; on every document, written on create and update |
| `name`, `surname` | string | trimmed; `surname` may be `''` |
| `date` | timestamp | local midnight of the birth date; year 2000 when unknown; **a document without it is skipped** |
| `yearKnown` | bool | absent → `true`; `false` → ignore the year in `date` |
| `categories` | array of string | group ids, shared or private; `[]` |
| `picture` | string, optional | base64 JPEG (picked at 512 px, quality 80); undecodable → no photo |
| `wishedYears` | array of int | years the birthday was wished; `[]`; non-int values ignored |
| `reminders` | array of string, optional | the person's own leads (`monthBefore`, `weekBefore`, `dayBefore`, `sameDay`): absent → the default setting, `[]` → no reminder; written alone by `updateReminders` (person page), erased with `FieldValue.delete()` when back to the default |
| `wishMessage` | string, optional | the person's own wish message (≤ 500 characters, trimmed), shared by « Souhaiter » on the day and the day after: absent or blank → the default message; written alone by `updateWishMessage` (person page), erased with `FieldValue.delete()` when back to the default |
| `transferTo` | string, optional | guest move (§10): the marked address takes the document (`uid` its own, mark removed) or deletes it |

- Written by `BirthdayRepository.createBirthday` (`set` on an id drawn client-side by
  `newBirthdayId`, so the app can open the new person's page offline), `createBirthdays`
  (contacts import, batches of ≤ 500), `updateBirthday` (`update` of every draft field plus
  `uid`; `picture` only when a new one is given; never `reminders` nor `wishMessage`), `updateReminders`
  (`update` of `reminders` only), `updateWishMessage` (`update` of `wishMessage` only), `markWished` / `unmarkWished` (`update` with `arrayUnion` /
  `arrayRemove`), `deleteBirthday`, `deleteAllUserBirthdays`, `markForTransfer` and `takeOver`
  (§10).
- Read by `watchBirthdays`: `where('uid', isEqualTo: uid)`, stream; `fetchBirthdays` (same filter).

## 4. `books/{id}` — legacy scanned books

The scanner's list before the Livres shelf (§11, §12). No longer written by a scan since
2026-11-09: each document is imported once into the shelf, then kept as the way back until a
later version (or a console step) removes the collection, its rules and its index. Owner: the
`uid` field. Rules: same as `birthday`; the marked address deletes or takes over a marked document (§10).

| Field | Type | Meaning |
|-------|------|---------|
| `uid` | string | owner |
| `title` | string | from Google Books |
| `authors` | array of string | |
| `isbn` | string | as scanned |
| `imageUrl`, `publishedDate`, `description` | string, optional | from Google Books (`publishedDate` is its free-form string) |
| `pageCount` | int, optional | |
| `scannedAt` | timestamp | the app's clock at saving; the list's order |
| `transferTo` | string, optional | guest move (§10), as on `birthday` |
| `importedAt` | timestamp, optional | set when the document was imported into the shelf (§11, §12); never imported again |

- Written (until 2026-11-09) by `BookRepository.saveBook` (`add`). Now only by
  `BookshelfRepository`: `applyLegacyImport` (`update` of `importedAt`, in the batch of its
  volume), `markForTransfer` and `takeOver` (§10); erased by `deleteAllUserData`.
- Read by `fetchLegacyBooks`: `where('uid', isEqualTo: uid)`, server read, documents with
  `importedAt` skipped (filtered on the client: no index). Imported lazily by
  `legacyImportProvider` when a Livres screen opens, once per session: legacy `books` → volumes
  (one per normalised ISBN, duplicates merged, the oldest scan first), `guessVolume` on the title
  (medium or high confidence: the series of the same key, or a new one), a volume already on the
  shelf only marked. Offline, it retries at the next opening.
- The old reader (`watchBooks`, ordered by `scannedAt`) is gone; its composite index (§7) stays
  deployed until the collection goes.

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
| `birthday` where `uid ==` | automatic single-field | — |
| `books` where `uid ==`, order by `scannedAt` desc | composite `uid` ASC, `scannedAt` DESC | `firestore.indexes.json` (deployed); no longer queried since 2026-11-09, removed with the collection |
| `books` where `uid ==` (import, erase, guest mark) | automatic single-field | — |
| `user/{uid}/bookSeries`, `user/{uid}/bookVolumes` (all, streams and server reads) | none | — |
| `user/{uid}/bookVolumes` where `seriesId ==` (merge of two series) | automatic single-field | — |
| `category` where `predefined ==` | automatic single-field | — |
| `user/{uid}/categories` (all) | none | — |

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
| 1 | Anniversaires (`birthdaysModule.data`) | `birthday` where `uid ==` | query, then batches of deletes |
| 2 | Anniversaires | `user/{uid}/categories` | query, then batches (a subcollection survives its parent) |
| 3 | Livres (`booksModule.data`, `shelfDataEraserProvider`) | `user/{uid}/bookVolumes`, then `user/{uid}/bookSeries`, then legacy `books` where `uid ==` | server reads, then batches of deletes, one collection after the other |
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

Invariant: every per-user path in this file appears in this table. A new collection adds its
`deleteAllUser…` method, a call in its module's eraser (`ModuleData.eraser`, in
`app/modules/<module>_module.dart`) and a test (`test/app/modules/module_data_hooks_test.dart`).

## 9. Shapes still read for old documents

Delete a line only when no such document can remain (migrated, or the field rewritten
everywhere):
- `birthday` without `yearKnown` (year known), `wishedYears` (never wished), `reminders` (default setting) or `wishMessage` (default message).
- `user` without `reminders` (default setting).
- `user` without `modules` (every profile before 2026-11-09): no choice, the defaults —
  Anniversaires alone, Livres off. No migration: an account that had scanned books sees them
  again once Livres is turned on (Réglages › Modules).
- `user` with `isDark` instead of `themeMode`.
- `user.categories` (shared groups picked before): no longer read nor written since 2026-11-04;
  older profiles keep it, ignored, until the account is deleted.
- `category` without `tone`; any group without `icon`.
- `birthday` without `date`: skipped, not shown.
- `books` (legacy) without `importedAt`: not imported yet, imported at the next opening of Livres.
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
   update), in this order: `birthday`, `user/{uid}/categories`, then each other module's
   transfer, then `user/{uid}`. `GuestMerge` marks the birthdays and groups itself (their
   duplicate plan); the other modules go through `guestDataTransfersProvider`, a `core` provider
   that `app/` overrides from the module registry (`app/modules/module_data_hooks.dart`), every
   registered module, active or not: Livres (`shelfGuestTransferProvider`) reads on the server
   and marks `user/{uid}/bookSeries`, `user/{uid}/bookVolumes` and legacy `books`, keeping what it
   read in memory (`MarkedShelf`).
2. Sign-in with that Google account (`AuthController.openGoogleAccount`).
3. As the target, by the ids kept in memory (no query on someone else's data): `takeOver`
   gives each guest birthday to the target (`uid`, remapped `categories`, `transferTo`
   removed), or deletes a birthday the target already has (the import's matching rule: folded
   name, day and month); guest groups are recreated under `user/{target}/categories` with their
   ids, or mapped to a target group of the same folded name, and deleted under
   `user/{guest}/categories` (before the birthdays move); then each module's takeover runs
   (Livres: the target reads its own shelf, `planShelfTakeOver` maps a guest series sharing a key
   with one of the target's to it and adds its keys, skips a volume whose id or ISBN the target
   owns, copies the rest under `user/{target}/…` with `set`, then deletes the guest's marked
   series and volumes; legacy `books` get the target `uid`, without the mark), and the guest
   profile is deleted.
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
`birthday` or `books` document only to make it its own without the mark; it never reads them.
What stays: the empty anonymous Auth user; a move cut between steps 2 and 3 (app killed) leaves
marked documents nobody claims; an unverified address (marks set, takeover refused:
`GuestMergeFailure.incomplete`) leaves the documents marked; on a duplicate, the guest's photo,
`wishedYears`, own reminders and own wish message are lost (ux D29, open).

## 11. `user/{uid}/bookSeries/{id}` — Livres series

A series the user follows (One Piece, Blacksad…). Owner: the path. Rules: owner reads and writes;
the marked address deletes a marked document (§10). Added 2026-11-09, rules deployed
(`rules.md` §1).

| Field | Type | Meaning, default when absent |
|-------|------|------------------------------|
| `name` | string | shown name; `''` |
| `keys` | array of string | matching keys (`seriesKey`: folded name, punctuation as spaces): the name's, plus former names after a rename or a merge; `[]` → matched by its folded name; non-strings skipped |
| `complete` | bool, optional | closed by the user; written only when true at creation; absent → false |
| `next` | map, optional | the next volume: `number` int, `status` `released` · `announced` · `unknown`, `date` string `2026-12-03` or `2026-12` (optional, never a `Timestamp`: no timezone shift), `source` `bnf` · `googleBooks` · `user`, `checkedAt` timestamp; unreadable or an unknown status/source → no information |
| `artwork` | map, optional | the series image from AniList (D15): `url` string or null (nothing matched), `forName` string (the name looked up: a rename makes it stale), `checkedAt` timestamp; unreadable → not looked up yet |
| `createdAt` | timestamp | the app's clock at creation; not read |
| `transferTo` | string, optional | guest move (§10) |

- Ids drawn client-side (`newSeriesId`), so a series exists offline before its write.
- Written by `BookshelfRepository.createSeries` (`set`), `renameSeries` (`update` of `name`,
  `keys` with `arrayUnion`), `mergeSeries` (the target's `keys` with `arrayUnion`, the source
  deleted, in the batch that moves its volumes), `setSeriesComplete`, `setNextVolume` (`next`,
  `FieldValue.delete()` to clear), `setSeriesArtwork` (`artwork`, the whole map),
  `applyLegacyImport`, `takeOver` (§10); deleted with its last filed volume by `deleteVolumes`
  and `classifyVolume` (`emptiedSeries`, §12); erased by
  `deleteAllUserData`.
- Read by `watchSeries` (whole subcollection, stream; `bookSeriesProvider`) and `fetchShelf`
  (server read: import, takeover).

## 12. `user/{uid}/bookVolumes/{id}` — Livres volumes

A volume the user owns. **Id = its ISBN-13** for a scanned volume (normalised, check digit
verified): rescanning, offline or from two devices, rewrites the same document; a legacy book
whose ISBN is unreadable keeps its `books` id; a volume added without scanning (« Ajouter une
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
| `addedAt` | timestamp | the app's clock at the scan (legacy: its `scannedAt`); absent → the oldest |
| `transferTo` | string, optional | guest move (§10) |

- No summary or description (size, Google APIs terms §5(e)(1)).
- Written by `saveScannedVolume` (`set` with merge, known fields only: a pending rescan erases
  nothing), `classifyVolume` (`update`, `FieldValue.delete()` to unclassify), `deleteVolumes`,
  `mergeSeries` (`seriesId`), `applyLegacyImport`, `takeOver` (§10); erased by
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

The Finances module (decision D17): the operations of the BoursoBank current account, imported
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
  (label), "c" (category, `''` = to categorize), "s" (BoursoBank's subcategory, optional)}]}`.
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

