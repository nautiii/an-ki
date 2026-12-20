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

Delete each line once done:
- Gift ideas, step 1a (ux B4, 65d2f78, 2026-12-10; its rules deployed by the maintainer). Seen
  on the emulator on 2026-12-20 (a « ZZ Test » person, erased afterwards): three ideas in a row
  with the field open, a link's domain and ↗ opening the browser, edit, « Marquer comme
  offerte » then « Annuler », delete then « Annuler », « Déjà offert » folded, an idea added in
  airplane mode shown at once, dark and 200 %. Left, on the phone: the keyboard never hides the
  new idea (the emulator showed no soft keyboard), one light vibration each, an offline idea
  syncing back, deleting the person leaving no idea of theirs in the console. Step 1b (2026-12-14), with someone due in 1 to
  7 days: « N idées » on the home hero (« Une idée de cadeau ? » without one, nothing on the
  day), one tap opens their page already scrolled to « Idées cadeaux », also at 200 % and with
  a contact linked (the page must not jump once the contact shows).
- Finances, lot 1 (D20, on `main` 2026-12-09, its rules deployed the same day). Seen on the
  emulator on 2026-12-09, on the maintainer's account with the fictitious CSVs, erased
  afterwards: the tab asks by itself, once; the file picker, the report sheet, the month, a
  category filter, an operation moved; « Verrouiller »; 6 minutes in the background or on
  another tab ask again and close an open sheet; a short trip to another tab keeps the month
  and the filter (the skeleton too brief to see); dark and 200 %; no figure or label in the
  logs; « Effacer les données Finances… » empties it (its snackbar not
  seen). Left, on the maintainer's phone with a real export from the BoursoBank app: the file
  imports (French 2026 layout), the categories look right, no label keeps card, IBAN or account
  digits (« Opération sans libellé » when nothing else was left, never seen yet), a second
  import of the same file adds nothing; the « hors budget » switch on internal transfers;
  « Disponible avec un compte » for a guest; erasing Finances data, then deleting a test
  account, leaves no `financeMonths` in the console.
- Livres redesign and its sheets (ux B9, 2026-11-24 → 25, 8d67a6d → f7ab712), one session on the
  maintainer's phone with their real account, about 30 min, online then in airplane mode; it
  also clears the « real barcode » items of steps 6 to 8 below. In order:
  1. **Shelf**: « À acheter » first, « Acheté » in one tap then « Annuler »; « Prochaines
     sorties » (cloud date tiles); « N séries, de A à Z ».
  2. **Scanner**, the app in **light** theme: the camera page stays dark, status-bar icons light,
     the torch on glass; scan five volumes in a row (one light vibration each, the « Cette
     session » ticket grouped by series); an owned volume says « Déjà dans votre collection »
     long enough to read; « Saisir un ISBN » (dark sheet, helper under the title, full-width
     « Ajouter »); retire the only volume of a series a scan just created from the ticket →
     the series is gone from the shelf (no « aucun tome »), « Annuler » brings both back.
  3. **Series page**: blurred cover header, the spine shelf (« Il vous manque … », « Je les
     ai »), a spine opens the **volume sheet**: floating cover, series and title, date and ISBN
     rows, actions as a list; « Retirer de la collection » of the last volume closes the page
     and the series goes with it; with 3-button navigation the last action sits above the bar.
  4. **Date sheet** (« Ajouter la date »): the chosen date in a cloud tile, « Jour précis ·
     Mois seulement », a past date keeps the calendar icon.
  5. **« À classer »**: a one-tap suggestion files the volume; a volume whose number the
     series already has reads « Tome N déjà dans … » and opens « Classer » with the
     second-copy hint; « Classer »: search a series, « Créer « … » », the suggestion selected
     on opening, the keyboard open on the phone (no header, fields keep focus).
  6. **« Ajouter une série »**: « 1-12, 15 » shows the spines, « 13 tomes », « Il vous manque
     13, 14 »; the name of an existing series counts only the new volumes.
  7. TalkBack on the volume sheet (series and title read as one heading) and on « Classer »;
     200 % text on the sheets.
  Existing empty series (from before 36f7865) are deleted by hand from their page.
  Seen on the emulator on 2026-12-20 (a « ZZ Test » series, erased afterwards): in 6, « 1-12,
  15 » with « Série terminée » shows the spines, « 13 tomes », « Il vous manque 13, 14 »; in 3,
  the series page header and spine shelf, a spine opening the volume sheet (title, actions as a
  list, 200 % without overflow), rename, delete. Not seen there: the date and ISBN rows and the
  date sheet (no metadata without a real Google Books key), adding volumes by an existing
  series' name, « Annuler » after deleting a series.
- Contact link (P5, 2026-11-23, branch `claude/contact-link-348cd9`). Seen on the emulator on
  2026-12-20: the system picker opens with no permission asked (contacts refused), the person
  page's « Message » opens Google Messages on the number with an empty field (by design,
  61669e0: the wish is prefilled only through « Souhaiter »), « Appeler » the dialer without
  calling, the link survives a force-stop, « Délier » removes it. Left, on the maintainer's
  phone: « Souhaiter » of a linked person (J-0 notification and in the app) opens the SMS with
  the wish ready, in Google Messages and the phone's own app; the link gone after deleting the
  person and after deleting the account; a guest that opens its Google account keeps its links.
- Modules the user turns on (B9 step 4, 2026-11-09), on the maintainer's phone with their real
  account: an existing profile (no `modules` field) opens on Anniversaires alone, no bar, its
  reminders still scheduled; Réglages › Modules turns Livres on (the bar and the « Livres » tab
  appear) and off; the choice follows to a second device signed in
  to the same account; a guest who turned Livres on and opens an existing Google account
  (B5.5) finds Livres on there; « Effacer les données Livres… » on a test account only, once
  online (`bookSeries` and `bookVolumes` gone in the console) and once in airplane mode (refused, nothing erased).
- Livres step 10, discovery card (2026-11-11, branch `claude/books-discovery-480fbc`), on the
  maintainer's phone with their real account, Livres never chosen: after the agenda, below the
  guest backup card when both show, « Nouveau · Livres » appears (never above the hero, never
  with an empty agenda); « Plus tard » hides it, and it stays hidden after a restart and on a
  second device; with the choice cleared in the console, « Essayer » turns Livres on and opens
  the shelf; TalkBack reads the
  title as a heading, then the message and both buttons.
- Livres step 9, next volume release (2026-11-11, branch `claude/books-release-c62e6a`). On the
  phone, online: open Livres with a series whose next
  volume has a BnF record (« Tome N paru · vous ne l'avez pas », « selon la BnF · vérifié le
  … ») and one without (« date inconnue », « rien à la BnF · vérifié le … »); pull down on a
  series; « Ajouter la date » (a day, then « Je ne connais que le mois »), « Modifier la date »,
  « Effacer la date »; airplane mode: a pull says « Pas de connexion… », the shelf opens without
  any message. Google Books: a series whose next volume Google dates ahead of the BnF (One
  Piece 114, Sakamoto Days 24 at the time of writing) reads « Tome N · sortie le … », « selon
  Google Books · vérifié le … ».
- Livres step 8, burst scanning and corrections (2026-11-11, branch `claude/books-burst-21d5db`).
  Seen on the emulator with the rules refused: the scanner
  page, « Saisir un ISBN » and its inline error, a typed ISBN stacking as « ISBN … · infos à
  compléter » (online and in airplane mode), the « Ajouter une série » sheet and its range
  error, « Terminé », dark and 200 %. **Never seen: a real barcode** (the emulator's camera
  can't present one). On the phone: scan five volumes in a row without closing the page (one
  light vibration and one row each, newest first: « ✓ One Piece · tome 108 »); hold a book in
  front of the camera (one row only); scan an owned volume (« Déjà dans votre collection ·
  One Piece 107 », no vibration, one notice even for a pile); the torch; a row opens its sheet,
  « Introuvable · Classer » the classification. Airplane mode: scan two volumes (« infos à
  compléter »), back online, open Livres → they are completed (series and number) or « à
  classer », nothing marked « introuvable ». « Ajouter une série à la main » from the empty
  shelf and the app bar: « One Piece », « 1-12, 15 », « Série terminée » → the series page with
  13 volumes, holes 13 and 14, complete; the same name again joins it. Corrections on a real
  shelf: move and renumber a volume, remove with « Annuler » (also from the burst, then rescan),
  rename, merge with « Annuler », mark complete, delete with « Annuler ». Not observed on the
  emulator: the « Déjà dans votre collection » notice (2 s, maybe missed by the screenshot) and
  any write-refused snackbar.
- Livres step 7, shelf and series pages (2026-11-10, branch `claude/books-shelf-c8be56`): on the
  phone, Livres on → the
  shelf lists their series A to Z (cover, else initials; the last volume in big digits;
  « Prochain : tome N · date inconnue »; « Il vous manque … » where volumes are missing) and
  « À classer (n) » for the volumes without a series; search « pi » finds One Piece; a series
  page (header, « Prochain » card, holes as chips, grid: owned filled, missing outlined; a tap on
  an owned number opens its sheet); rename, merge, mark complete, delete (each « Annuler »
  restores; without it the console shows the write after ~5 s); a volume's sheet → « Changer
  de série ou de numéro » moves it, « Retirer de la collection » with « Annuler »; the inbox
  classifies a volume into a new series. A real scan from `/books/scan` (« Ajouter » → the
  volume on the shelf), the camera refused then granted from « Ouvrir les réglages ». Airplane
  mode: the shelf still reads from the cache and the « Hors ligne · dates non actualisées »
  banner appears after ~3 s. TalkBack on a row reads « One Piece, dernier tome 108, … ».
- Livres step 6, series and volumes in Firestore (2026-11-09, branch
  `claude/books-firestore-ce51f6`), rules deployed (confirmed 2026-11-23). On the phone (the emulator's camera can't present a barcode): scan a known manga (« One
  Piece », a recent volume) → the sheet, « Ajouter », the volume in the carousel with its cover;
  in the console `user/{uid}/bookVolumes/{isbn}` with `seriesId`, `number`, `lookup: found`, and
  its `bookSeries` document; a second volume of the same series joins it. Scan in airplane mode
  → « Pas de connexion… » and nothing written (the old sheet still needs a lookup first). Account
  deletion erases `bookSeries` and `bookVolumes`;
  a guest with volumes moving to a Google account that already has a series of the same name
  ends with one series.
- B5.5 (2026-11-05; rules of c626403 deployed the same day), behind the maintainer on a test
  Google account that already has AnKi data: a guest with ≥ 3 birthdays (one shared with the
  account) taps « Sauvegarder avec Google », picks that account, then « Ouvrir ce compte avec
  mes N anniversaires »: no second picker (else note it), the account's agenda gains the others
  once, « … ajoutés à ce compte · 1 y était déjà »; in the console no `transferTo` left, no
  `user/{guestUid}` nor its `categories`. Offline before the tap: « Pas de connexion… », still a
  guest. A Google address whose `email_verified` is false (non-Gmail Workspace?) would be refused
  by the rules: check one if you can.
- Private groups and the rules deployed on 2026-11-04 (pinned owner, older shared groups no longer readable), seen on the
  emulator on 2026-12-20: the four predefined groups and the private ones in the birthday form,
  a group created there ticked and shown on the person, then renamed, recoloured and deleted
  from « Groupes » (the person loses it). Left: that group in `user/{uid}/categories` in the
  console; account deletion checks (identity confirmed first, a66f754).
- M2–M6 and M9 on the emulator (`device-runner`), all behind the maintainer: sign-in (email and
  sign-up land on the app, not on the form; Google, where a cancel stays silent; anonymous), a
  restored session locked behind the fingerprint without the app flashing first, unlock, a
  revoked fingerprint (`biometricToken` changed in the console) signing out with « La connexion
  biométrique n'est plus valide… », sign-out with the fingerprint on (lock only) and off,
  enabling and disabling the fingerprint in the settings (the switch shows only once a screen
  lock and a finger are enrolled, device recipes §9), account deletion with the fingerprint on or
  off (identity confirmed first: password in the dialog, the Google picker, nothing for a guest;
  birthdays, books and profile gone, no `user/{uid}` left behind, no error) on a test account, birthdays tab shown again
  after signing back in.
- Settings in sections and the Système / Clair / Sombre theme (UX piste B, 2026-10-24): an older
  profile keeps its light or dark choice; the security section shown once a finger is enrolled
  (seen on the emulator 2026-11-25: the three choices, Système following the dark mode live, the
  section hidden without a finger).
- The forgotten password link (2026-10-24): the Firebase reset e-mail reaching a real
  inbox in the app's language (French and English templates in the console), its link
  setting a new password, and the confirmation shown for an unknown address too.
- Guest backup, behind a guest session the maintainer opens with 3 birthdays or
  more, and the debug SHA-1 in Firebase: the card after the agenda, the Google picker, the link
  (card gone, « Vos N anniversaires sont sauvegardés », the greeting with the Google first name),
  a Google account already used by AnKi explained in the card, a retry offering every account
  again. Checked on 2026-10-19: a saved account sees no card.

## 2. Open debt

Record new debt as a row:

| # | Debt | Evidence | Consequence | Step |
|---|------|----------|-------------|------|
| 1 | `settings -> birthday`, kept and declared (2026-11-08, decision D13) | the guest takeover B5.5 (`guest_merge.dart`) is birthday-centric: duplicate plan, shared groups, `transferTo` marks | `settings` knows one module; the other modules' data go through the `core` hooks | Resolve with a generic per-module transfer if Birthdays becomes optional |

UX debt (contrast, 200 % text, labels, raw colors, dates without `DateFormat`) is tracked in the
ux-ui backlog (`ux-backlog.md`), not here.

## 3. Remaining steps

Recommended order: M10 only on a concrete need. Sizes: S < 1 h, M ≈ half a day, L ≈ a day (agent + review).

### M10 — Per-user collections · L · system change, only on a concrete need
- Left out of M8: move `birthday` to `user/{uid}/…` (`books` is gone, D8 amended) — data migration with dual read,
  rules update deployed by the maintainer, one release of overlap.
- Worth it only for a concrete need: sharing, rules complexity, cost. Brief and approval first;
  the plan is in the firebase skill, `references/migrations.md` §6.
- When it runs, store the birth date as `day`, `month` and an optional `year` instead of `date` +
  `yearKnown` (kept in step 3 of the UX roadmap to avoid a migration).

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
