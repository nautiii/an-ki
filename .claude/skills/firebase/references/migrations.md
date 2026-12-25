# Migrations — changing data that already exists

AnKi has no server code and no Admin SDK in the repo. Existing documents change in only two
ways: the app rewrites the signed-in user's own documents, through the rules (a *lazy*
migration), or the maintainer runs a one-off operation with admin rights. Prefer the first:
it is tested like any app code and needs no key. Either way, moving data is a **system** change
(`AGENTS.md`): brief first (§7), build after an explicit go.

## Contents
1. Is it a migration?
2. Additive changes — the default
3. Lazy migration in the app
4. Migration run by the maintainer
5. Older groups out of the shared collection (done 2026-11-04)
6. M10 — birthdays under `user/{uid}/birthdays`
7. Brief

---

## 1. Is it a migration?

| Change | Migration? | How |
|--------|-----------|-----|
| New optional field | no | tolerant read with a default, written from now on |
| New field whose default suits old documents | no | the default lives in the mapper (`quickAdd` absent → `false`) |
| Replace a field | not always | write the new one and delete the old on the next write (`themeMode` replacing `isDark`); read both until no old document can remain |
| Rename or retype a field everywhere | yes | dual read, write the new shape, clean up later |
| Move documents to another path | yes | lazy copy with the same ids, dual read, rules for both paths during the overlap |
| Changing the owner of existing documents (a guest → a Google account) | no | no console step: marks + takeover allowed by the rules (`schema.md` §10, c626403) |
| Tighten a rule on existing data | maybe | check that no existing document (old shapes included) breaks the new rule before deploying it |

## 2. Additive changes — the default

The mapper reads the absent field as a default, the repository writes it from now on, a
repository test feeds an old-shape document, and `schema.md` §9 lists the shape still read.
No script, no deploy coupling, nothing to roll back. Most changes should end here.

## 3. Lazy migration in the app

For data the user owns and the rules let them read in the old place and write in the new one.

- **What to migrate** is a pure domain function (old documents in, new documents out), tested
  without Firebase.
- **The copy** is a repository method: same document ids, `set` (never `add`, so a retry can't
  duplicate), batches of ≤ 500 (`writeInBatches`), idempotent — run twice, nothing changes.
- **When**: in `app/bootstrap`, once the session exists (`currentUidProvider` non-null), at most
  once per session. A marker on the profile (the `migrations` list M10 used, 3f5b404; no longer in
  `lib/`) would save the check when it costs many reads; skip it when the check is cheap.
- **Offline**: the writes wait in Firestore's cache; idempotency lets the next session finish
  the job if the app stops first.
- **Overlap**: the UI reads both places and merges by id, so a half-migrated account looks
  whole. The rules allow the new path *before* the release that writes it, and close the old
  one only once every device in use runs the new version — for AnKi, ask the maintainer which
  devices that is.
- **Cleanup** in a later release (or by the maintainer), never in the commit that copies: the
  old documents are the rollback.
- **Tests**: the domain function; the repository on `FakeFirebaseFirestore` seeded with old
  documents (idempotency included); `test/firestore/` for both paths during the overlap;
  account deletion erasing both; then a test account on a device.

## 4. Migration run by the maintainer

For what the user's own app can't reach: other users' documents, a shared collection, a field
that must change everywhere before a rule tightens.
- A few documents: by hand in the console, from a written list of changes.
- More: an Admin SDK script (Node or Python) the maintainer runs on their machine with a
  service-account key. Agents may draft it in the scratchpad for review; it enters the repo only
  if approved, and the key never enters the repo, the chat or a log.
- Every script has a dry-run mode that only counts, backs up what it will change first (a JSON
  dump; Firestore's managed export needs the Blaze plan and a bucket), and prints the counts to
  compare after the run.

## 5. Older groups out of the shared collection (done 2026-11-04)

Facts (`schema.md` §1, §5): shared `category` documents carry no owner. A user's own old groups
are the ids in `user/{uid}.categories` whose `name` isn't a predefined key (`family`, `friend`,
`colleague`, `other`). Private groups use the same id space, so copying `category/{id}` to
`user/{uid}/categories/{id}` keeps every birthday's `categories` valid.

Decision 2026-11-04: no users besides the maintainer's devices, so the lazy in-app copy
(release N) is dropped for manual console steps.
- **Code, done** (release N+1): `watchCategories` queries `where('predefined', isEqualTo: true)`
  (mandatory: rules are not filters); the rules are
  `allow read: if request.auth != null && resource.data.predefined == true;`, no `create`; rules
  tests cover them.
- **Console, done on 2026-11-04**: `console.md` §10, steps 2-5 (step 1 was skipped; copy old groups, flag the four
  predefined, install the app everywhere, deploy the rules); step 6, the cleanup, is optional.
- **Follow-up, done on 2026-11-04**: the unreachable shared path is gone (`GroupKind.shared`,
  « Retirer de mes groupes », `UserRepository.removeCategory`, `UserProfile.categories`,
  `pickedIds`); the app neither reads nor writes `user.categories` any more.

## 6. M10 — birthdays under `user/{uid}/birthdays` (release N 2026-12-21, N+1 2026-12-25)

Decided 2026-12-21 (maintainer, defaults of the brief): consistency (every per-user collection
under `user/{uid}`, simpler rules, takeover and deletion like the other modules) and a date
without timezone; no sharing in view; only the maintainer's devices, so no dual read merged by
id — one switch per account. How it worked: `schema.md` §3 at 2e0b1c1.
- `birthday/{id}` → `user/{uid}/birthdays/{id}`, same ids; owner by path, the `uid` field and
  filter go; the date becomes `day`, `month` and an optional `year`, read from the old timestamp
  in the device's timezone.
- **Rules** (0463352): the new path opened before release N; deployed 2026-12-21.
- **Release N**: a profile marker (`migrations: ['m10']`) switches an account's reads and writes
  to the new path; the copy (`copyLegacyBirthdays`, never overwriting a document already moved)
  runs at session start, online, then records the marker right behind the copy, switching
  the account once both are in the cache (no wait for the server); a write made during the
  copy's reads waits for the switch (at most 10 s); a guest takeover waits for the guest's
  running move, moves the target first, then copies the guest's birthdays and deletes them
  where they were; account deletion waits for a running move, then erases both paths. The older documents stay: they are the rollback
  (reinstall the previous APK; what was typed since the switch is lost).
- **Maintainer, after N**: install N on every device in use, open each account online once,
  and no older APK afterwards — it would write to `birthday`, which N no longer reads.
- **Release N+1** (M10b, 2026-12-25, the maintainer confirming that every account in use had
  moved, counts equal, N on every device): the old path, the copy and the marker are out of the
  code; an account that never moved would show an empty list, its documents still in `birthday`.
  The rules close `birthday` (deployed 2026-12-26); what the maintainer still does: `console.md` §12.

## 7. Brief

```
Migration : <quoi> · Pourquoi maintenant · Données touchées (chemins, volume estimé)
Étapes livrables : versions de l'app, règles, actions console, dans l'ordre
Chevauchement : combien de temps, quels appareils · Retour arrière à chaque étape
Tests : domaine, repository, règles, appareil · Ce que tu fais, et quand
```
