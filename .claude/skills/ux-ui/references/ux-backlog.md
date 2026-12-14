# UX backlog — what is left to do

Living list of what to improve, from the audit of 2026-10-07 (snapshot tool: light, dark, 200 %
text, 360×640, palette audit) and the friction review of 2026-11-14. The current UI is a **draft,
not a constraint**: the big bets deliberately question structure, not just polish.

Only open work lives here: shipped items are gone (git history and the decisions hold them),
device checks still owed are in architecture `migration.md` §1.

Rules: verify an item still exists before acting (code moves); delete items you fix; add what you
find (one line, evidence, priority). Big bets and anything touching the data model, navigation,
auth or dependencies → design brief + maintainer approval first.

Ids (B, D, P) are this backlog's; elsewhere cite them as « ux D17 » (P1–P10 are the friction
review's). Architecture decisions live in `architecture/references/decisions.md`, cited
« decision D9 ».

## Contents
- Friction review — what is left of P1–P10
- Big bets — B10 Finances (lot 1 built), B9 Livres (finishing), B9-ext, B8, B4 (steps 1a, 1b built)
- Polish — D17, D28
- Suggested roadmap

---

## Friction review — 2026-11-14, what is left

Method and references: the key flows counted against the friction budgets (patterns §O) and set
against current practice (Nielsen Norman Group, Google's Material 3 Expressive research, widget
quality tiers, Smart Reply, the Android 17 contact picker). Approved by the maintainer on
2026-11-15. Shipped since: P2 (plum cold start), P3 (app shortcuts), P4 + P6 (suggested and late
wishes), P5 (contact link, decision D16), P7 + P8 (quick add), P10 (person page), the error red,
the release icon build.

| Id | Job | Left to do |
|----|-----|------------|
| P1 | See who's next | Home-screen widget (next birthdays, J-0 « Souhaiter »): needs its brief — `home_widget`, native Glance code |
| P2 | See who's next | Cold start **4.1 s** (median of 5, profile build, emulator), over the < 2 s promise: measure on the phone, then profile the start |
| P5 | Wish | « Autre app » in « Autres messages » and on the day-after card (a linked person gets those wishes by SMS only); a « Message » action on the J-0 notification; the Android 17 picker once the app targets API 37; WhatsApp (`wa.me`, E.164 numbers) |
| P9 | Capture | A suggestion when a phone contact gains a birthday — later, once access is granted |
| — | All | Error vs primary by night still close: `#FFB5A0` vs `#FFB2BC`, ΔE 4.1 — option: dark error at tone 75 (`#FFA086`, ΔE 6.9), decide after a device check |
| — | Capture | Android 17 contact picker for a single add: check that a birthday can be requested; Play declaration for `READ_CONTACTS` (the bulk import justifies it) |

Rejected: a vertical feed (Spotify, TikTok) or a bento dashboard for the home — a year of dates
reads better as an agenda; a chatbot; streaks or guilt copy; moving familiar navigation.

---

## Big bets

### B10 — Finances module (decision D20, approved 2026-11-29, lot 1 built)
- **Job**: see where the month stands (spent, income, balance, categories) in under 2 s after the
  unlock; import the month's statement in under a minute, export included; fix a category in
  two taps (« toujours pour ce libellé »).
- **Lot 1 (built, on `main` and checked on the emulator 2026-12-09)**: CSV import from the
  BoursoBank app, month view (summary card in lotus, bars per category, operations by day),
  category sheet, own lock. Left: the phone session with a real export
  (`migration.md` §1). Snapshots of its states not taken yet: light · dark · 200 % · 360×640
  first.
- **Next, in order**: lot 2, a monthly budget proposed from the median of the last three months
  per category, « reste à dépenser » on the summary; lot 3, 12-month trends and recurring costs;
  « Partager vers AnKi » from the BoursoBank app (an intent filter for `text/csv`: one step
  fewer than the file picker); lot 4, automatic sync (Enable Banking, its own brief: backend
  relay or device key).
- **Open**: pending operations. The maintainer's exports use the French 2026 layout and carry
  them, marked by a word in the label; one counts twice once booked (D20 Limits). The fix comes
  next, once that word is known.

### B9 — Livres module (approved 2026-11-08, built)
Built 2026-11-09 to 2026-11-15 (modules, shelf, series page, burst scan, release dates,
discovery card, earlier volumes; decisions D13–D15), its rules deployed. Redesigned
2026-11-24 → 25 (8d67a6d → f7ab712): the shelf leads with « À acheter » and « Prochaines
sorties »; blurred cover header and spines on the series page; an always-dark scanner with a
« Cette session » ticket; one-tap « À classer »; the sheets share a header and the shelf's
look (volume, release date, ISBN), « Classer » searches or creates the series, « Ajouter une
série » previews its spines; an owned number is never filed in one tap; a series leaves with
its last volume. Left:
- The one phone session in `migration.md` §1 (« Livres redesign and its sheets »), which also
  covers the real barcode never seen on the emulator.
- A scan during the « Annuler » of a series' last volume files into that hidden series, whose
  ticket row hides until the write (low: a 5 s window).
- A second copy scanned into an owned number isn't named on the ticket (« ✓ One Piece · tome
  108 », no « 2e exemplaire »). Priority: low.
- A wrong AniList image (another work) can't be removed: since 2026-12-08 a rename keeps a found
  image (D15), where it used to ask again. A « Retirer l'image » in the series menu would mark it
  not found. Priority: low (no wrong image seen in use yet).
- **Out of the lot**: Birthdays that can be turned off, a « Plus » tab, a disk cache for covers,
  summaries, a wishlist, prices, loans, sharing, export; a privacy policy before any publication.

### B9-ext — Release reminders (after Livres)
- A local notification on the day of an announced release (or the eve), through the combined
  plan of decision D13 (revisit): an id range of its own, payload `books:<seriesId>` opening the
  series. To propose once the reliability of the dates is measured.
- **Order** (maintainer, 2026-11-25): not next. First the phone session above, then about three
  weeks noting, per series, the announced date (BnF, Google Books) against the real one (« vérifié
  le … » is already kept); the brief comes after B8 step 2, which rewrites the same combined
  plan (one-shots, ids).
- **Cost**: medium (the combined notification plan in `app/`, the Books planning rule, tests).

### B8 — The age in reminders (brief 2026-10-25; workmanager approved 2026-11-01)
Step 1 is in (workmanager, daily background replan on Android, `reminders.md`).
- **Left, step 1**:
  - Not proven on a device: a run offline with the app's process dead (the emulator can't show
    it: earlier clock moves left a future « FORCE STOP » exit record).
  - The measure on the Honor: debug APK through `scripts/build_and_deploy.ps1` (no
    `flutter run`, its tab force-stops the app), default battery settings, a daily reading for at
    least 10 days, with 3 days without opening AnKi, a reboot and a time offline, one
    `scripts/b8_reading.ps1` a day (`-Force` on day 0; device recipes §2). Good: +1 per ~24 h
    (≤ 36 h apart), reboot and offline included → step 2. Nothing runs → revisit decision D12.
- **Step 2** (after the measure): one-shots with the age inside a 45-day window, the yearly
  ageless repeat beyond it, on the same ids (`planReminders(…, oneShotUntil:)`,
  `PlannedReminder.repeats`, `ReminderNotification.repeats`); ARB age variants of the two bodies
  (ICU plural, « son premier anniversaire » for 1); `reminders.md` invariants rewritten. Step 3:
  iOS (BGTaskScheduler, with D17).
- **Why**: « Demain, Léa fête ses 30 ans » turns a reminder into a thoughtful wish (patterns §I);
  a yearly repeat keeps its scheduled text, so the age needs one-shots replanned in the
  background. Rejected: one-shot + yearly fallback (Android's `matchDateTimeComponents` drops
  the year, both fire the same day); one-shots replanned at app start only; a native receiver.
- **Risk**: the window's one-shot is the only alarm for that occurrence; aggressive OEMs can
  delay the worker, hence the measure and a wide window.
- **Cost of what's left**: medium (plan and service changes, the measure).

### B4 — Gift ideas per person (steps 1a, 1b built)
- **Reframed** on 2026-12-08 (brief v1, `Docs\AnKi\B4-idees-cadeaux-brief.md`): decoupled from
  Livres (no ISBN, no edge `ideas -> books`), manual first; AnKi suggesting ideas (step 2) and
  finding products, prices and shops (step 3) come later, each with its own system brief.
- **Step 1a, built 2026-12-10**: feature `ideas` in the
  Anniversaires module (decision D13). « Idées cadeaux » on the person page, after the contact:
  ideas in the order noted, « Ajouter une idée » that becomes an inline field (C1: the new idea
  appears just above the field, which stays open), « Déjà offert (N) » folded, the idea sheet
  (edit, open the link, mark given / take back, delete with « Annuler »). `user/{uid}/ideas`
  (firebase `schema.md` §14), erased with the person and the account, moved with a guest
  (following the record kept of a duplicate). `url_launcher` 6.3.3.
- **Step 1b, built 2026-12-14**: « 3 idées » (« Une idée de cadeau ? » without one) on the home
  hero from D-7 to D-1, nothing on the day; one tap opens the person's page scrolled to the
  section (`AppRoutes.personIdeas`, slot `HomeScreen.heroExtra`).
- **Next**: 1c the J-7 notification (after B8 step 2); 1d a « to sort » box and sharing into
  AnKi.
- **Cost of what's left**: medium (1c rides on B8 step 2).

## Polish

- **D17 iOS wish button**: iOS notifications have no « Souhaiter » (Darwin categories are
  declared at initialization, before the texts are localized) → add a category once iOS builds.
- **D28 cold-start theme**: the very first launch on a phone (no theme kept yet) follows the
  system until the profile loads.

## Suggested roadmap

1. **P1** widget brief; **P5** follow-ups (« Autre app » everywhere first).
2. **B9** phone checks.
3. **B8** measure on the Honor, then step 2; **D17** with iOS.
4. **P2** cold start on the phone.
5. **B9-ext** release reminders once the dates are measured and B8 step 2 is in; **B4** 1c with
   B8 step 2, once 1a and 1b are checked on the phone.
