# Decisions — what AnKi chose, why, and when to revisit

Architecture decision records, from the research of 2026-10-07 (sources at the end). Each one
says what would make it wrong. Before proposing a change to one of them, check its "Revisit
when"; changing one is a **system** change (brief + approval) and updates this file.

## Contents
- D1 Feature-first, layered MVVM on Riverpod
- D2 No use-case layer; a pure domain layer
- D3 Riverpod 3 without code generation; controllers, not Mutations
- D4 Hand-written immutable models with primary constructors
- D5 Concrete repositories, no abstract interfaces
- D6 Typed failures + AsyncValue, no Result type
- D7 State derives from the session
- D8 Firestore: SDK cache as source of truth, optimistic writes, per-user paths
- D9 Navigation: go_router 18, on material_ui
- D10 Executable architecture
- D11 Scale-out path: packages only on real signals
- D12 Background replan with workmanager
- D13 Modules: a static registry in `app/`, activation in the profile
- D14 Book metadata and release dates
- D15 Series artwork from AniList
- D16 Contact link: a number picked by the user, kept on this phone
- D17 Launcher shortcuts with quick_actions
- D18 Volume covers from the BnF, kept on the phone
- D19 HCT tones from material_color_utilities, pinned to the SDK's version
- D20 Finances: bank-statement imports, encrypted on the phone
- Sources

---

## D1 — Feature-first, layered MVVM on Riverpod

**Decision.** `lib/features/<feature>/{domain,data,providers,screens,widgets}` + `core/` +
`app/` composition root; Flutter's MVVM roles (View, ViewModel, Repository, Service) mapped onto
those folders; dependencies only point down; features form a declared DAG.

**Why.** AnKi is one app, one maintainer working with an AI agent, ~55 files growing to ~10
features (ideas, reminders, onboarding, person page). Feature folders keep every change local
(commit scopes already follow them), give an agent a bounded context, and make deletion or
extraction mechanical. The layers inside give each kind of code one obvious home.

**Rejected.**
- *Official case-study layout* (`ui/<feature>/`, `data/repositories/`, `domain/models/`): the
  Flutter team's default and agent skill. It shares data naturally, but scatters one feature over
  three trees and loses the per-feature boundary the repo already has. We keep its vocabulary and
  rules (repositories as source of truth, unidirectional flow, no logic in widgets).
- *Clean Architecture everywhere* (use cases + repository interfaces + DTOs per feature): ceremony
  without payoff at this size; the Flutter guide calls the domain layer "Conditional" and use
  cases "unnecessary overhead" in most apps.
- *VGV Feature-First Clean Architecture* (packages per feature, 2026): built for features shared
  across apps or teams; its own guidance keeps layered architecture for a single app with a
  handful of features.

**Revisit when** features must be shared with another app, or a second developer owns a feature
(→ D11).

## D2 — No use-case layer; a pure domain layer

**Decision.** `domain/` holds models, drafts, enums, failures and pure rule functions. No use-case
classes, no repository interfaces. Orchestration lives in controllers; cross-feature flows in the
lowest feature that depends on all participants, or in `app/bootstrap`. A pure text helper that
two domains need (rule of two) lives in `core/text/`, the only `core/` folder `domain/` may
import, under the `core-text-purity` rule; any other shared pure helper needs its own decision.

**Why.** The previous rule "no domain layer, logic in Notifiers" left rules with no pure home:
the next-birthday computation existed twice (UI extensions and `NotificationService`),
`DateTime.now()` was read in 9 places, and models imported Firestore and Flutter (all fixed by
M3 and M6). A domain folder of plain functions
fixes that without adding indirection — a function is the smallest possible "use case".

**Revisit when** a single flow combines 3+ repositories *and* is triggered from 2+ places (then a
named application function/class in the owning feature's `providers/`), or when the domain
grows complex enough to deserve its own package.

## D3 — Riverpod 3 without code generation; controllers, not Mutations

**Decision.** Hand-written providers (`Provider`, `StreamProvider`, `NotifierProvider`,
`AsyncNotifierProvider`, `.family`, `.autoDispose`). Data through session-scoped
`StreamProvider`s; writes through per-concern `AsyncNotifier` controllers. No `StateNotifier`,
no `legacy.dart`.

**Why.** Riverpod's docs say (2026-10-07) codegen is optional, "only if you already use code generation
for other things"; AnKi doesn't. Without it we lose generic providers, multi-argument families
(use records) and some lints — none needed here. Mutations are the documented answer to "form
submission state" but are still `experimental/` and "may change in a breaking way without a
major version bump"; the controller pattern gives the same separation of action state from data
state on stable APIs.

**Revisit when** Mutations leave `experimental/` (likely Riverpod 4), or the project adopts
build_runner for another reason (then riverpod_generator becomes cheap).

## D4 — Hand-written immutable models with primary constructors

**Decision.** No freezed/json_serializable. Models use Dart 3.13 primary constructors
(`class const X({required final …})`) and hand-written `==`/`hashCode`, plus a `copyWith`
(`clearX` flags) only where code copies the object; Firestore mapping in `data/`.

**Why.** Dart 3.13 removed the field/constructor duplication (Effective Dart prefers the
concise syntax); what remains (`==`, mapping, the odd `copyWith`) is small for ~10 models,
explicit, and free of build steps. A hand-written `copyWith` that nobody calls is upkeep without
payoff: every new field must be copied too, and `null` can't clear a field without a flag. Models
come from Firestore and from drafts, they are not edited in memory: on 2026-10-11 five of the six
`copyWith` were called by their own tests only, and were removed. The Flutter guide only "recommends" freezed; immutability is what it
strongly recommends, and we have it.

**Revisit when** models pass ~20 or carry deep nesting, `copyWith`/`==` bugs appear in review,
or the project adopts build_runner anyway. Then freezed 4 "mixed mode" (plain classes +
generated `==`/`copyWith`) is the lightest step. Dart's "value semantics" work (no spec on 2026-10-07) would
remove most of the boilerplate — watch the Dart blog.

## D5 — Concrete repositories, no abstract interfaces

**Decision.** `class XRepository` with constructor-injected SDKs, exposed by `xRepositoryProvider`.

**Why.** The Flutter guide strongly recommends abstract repositories to swap implementations per
environment. In Dart every class is an implicit interface (`class FakeXRepository extends Fake
implements XRepository`), and Riverpod overrides swap implementations in tests or per environment
without an extra abstract type per repository. Same benefit, half the files.

**Revisit when** a repository genuinely has two production implementations (local-only mode,
another backend) — then add the abstract class for that repository only.

## D6 — Typed failures + AsyncValue, no Result type

**Decision.** Repositories translate SDK exceptions into feature failures (`enum` or `sealed`,
implementing `Exception`); controllers expose them through `AsyncValue`; widgets map them to
`l10n` with an exhaustive `switch`. Providers never hold strings or take `AppLocalizations`.

**Why.** Under Riverpod a `Result` returned by repositories is unwrapped and rethrown inside
notifiers anyway; `AsyncValue` is already the data-or-error type at the UI boundary. Typed
failures give the explicitness `Result` aims for, and moving words to the UI fixed the former
`AuthNotifier` methods that took `l10n` (M5).

**Revisit when** a pure-Dart flow outside Riverpod needs explicit error values (background
isolate, CLI tool).

## D7 — State derives from the session

**Decision.** `currentUidProvider` is the root of all user data; session-scoped providers
`ref.watch` it. No `startListening`/`clear`, no reset lists at sign-out. App-lifecycle reactions
(profile creation, permission requests) live in `app/bootstrap`.

**Why.** Riverpod's docs: providers should initialize themselves; there is deliberately no
"reset all providers"; providers that depend on the user should watch the user. The former
imperative start/clear (replaced in M2) spread session knowledge into `AppInitializer` and
`SettingsScreen` and could leak the previous account's data when a reset was forgotten.

**Revisit when** offline-only (no account) mode arrives: the session then becomes "local profile
or uid", still one provider at the root.

## D8 — Firestore: SDK cache as source of truth, optimistic writes, per-user paths

**Decision.** Repositories expose `snapshots()` streams; no second cache (no Riverpod offline
persistence). UI flows don't await Firestore writes. New collections live under
`user/{uid}/<collection>`; the top-level `birthday` collection kept `uid` filtering until step
M10. Client timestamps from `clockProvider`. Amended 2026-12-21 (M10, release N): birthdays move
to `user/{uid}/birthdays`, an account at a time behind a profile marker (`migrations: ['m10']`),
the date as `day`/`month`/`year`; the old collection and the marker left the code on 2026-12-25
(M10b, firebase `migrations.md` §6). Amended 2026-11-08: the
Books module stores its data under `user/{uid}/bookSeries` and `user/{uid}/bookVolumes` (D13);
the legacy top-level `books` collection was dropped from the code and the rules file on
2026-11-28 after the console showed it empty; the production rules deploy and the index deletion
are held (firebase `console.md` §11).

**Why.** Persistence is on by default on Android/iOS; listeners emit local writes immediately
while write futures resolve only on server acknowledgement — awaiting them freezes the UI
offline. Per-user paths make isolation structural and rules trivial; the cost is explicit
deletion of subcollections at account deletion. Ownership is enforced by the security rules, not
by read-before-write checks in repositories (which would duplicate them and delay every write).

**Revisit when** data must be shared between users (top-level collection + membership rules),
or server-side account cleanup (Cloud Function / "Delete User Data" extension) becomes available
— then client-side deletion shrinks.

## D9 — Navigation: go_router 18, on material_ui

**Decision.** go_router since M7 (2026-10-11), first planned for the first of B3 (notification
actions), B4 (a person page addressed by id) or B5 (onboarding redirects), and brought forward
by the maintainer. Paths stay plain constants in `core/routing/`; the router
lives in `app/router/`.

**Why.** Flutter's docs: small apps without complex deep linking can use Navigator, but named
routes are not recommended once deep links matter; go_router stays the team's recommendation for
most apps and is feature-complete (bug fixes only). Notification taps that must open a screen
with a correct back stack — including from a cold start — are exactly where a Router helps: the
« Souhaiter » action (B3) and the person page (B4, `/person/:id`) go through it.

**How.** Material comes from the `material_ui` package and go_router is 18.x, which depends on
it and on `cupertino_ui` (2026-12-14, before the move to Flutter 3.50, which deprecates
`package:flutter/material.dart`). The two Materials don't share types: a widget reading the
framework's `Theme` or `MaterialLocalizations` doesn't see the app's, so nothing imports
`flutter/material.dart` any more (`test/architecture/` bans it in `lib/` and `test/`, and both
Materials in `data/`). The move came on
1.0.1, the framework's frozen Material copied as is, so it changed nothing on screen; 1.14.0
followed as its own change (2026-12-15): dialog and sheet scrims at `ColorScheme.scrim` 32 %
instead of black 54 %, kept as the Material 3 default, and a snackbar action below its message
at large text. Each later version is an upgrade of its own, checked with the ux-ui snapshots
(`cupertino_ui`, transitive at 1.1.8: check iOS once it builds). Flutter
3.47.9's gen-l10n doesn't know `material_ui` and still generates flutter_localizations'
delegates, so `app.dart` and the test harnesses list `AppLocalizations.delegate` and
`GlobalMaterialLocalizations.delegates` from `material_ui` themselves, until Flutter 3.50's
gen-l10n generates them. The `GoRouter` is built
once in `appRouterProvider`; Riverpod 3.4 had no `Listenable` adapter (3.5 exposes
`provider.listenable`, watch or listen only), so a `ValueNotifier` fed
by `ref.listen(authAccessProvider)` is its `refreshListenable`, and the pure `accessRedirect`
decides (then `moduleRedirect`, D13; the activation becoming known also refreshes it). The tabs
are a `StatefulShellRoute` whose container keeps every running module's branch mounted and
cross-fades the current one (as before, honouring disabled animations); go_router_builder is
out (build_runner).

**Revisit when** Flutter 3.50 is in (back to `AppLocalizations.localizationsDelegates`), or
`material_ui` moves again (check every sheet, dialog and tab on screen).

## D10 — Executable architecture

**Decision.** The rules are tests and lints, not just prose: `test/architecture/` (imports,
layers, feature DAG, debt ratchet), the analyzer with strict modes, `riverpod_lint` through the
analyzer plugin system, and the review checklist for what tools can't see.

**Why.** An architecture that only lives in a document erodes at the first rushed feature — the
25 violations found on 2026-10-07 proved it; the ratchet brought them to zero by 2026-10-11. A
zero-dependency test gives exact, actionable failures in ~1 s and lets debt shrink but never
grow. Off-the-shelf import linters exist (`import_lint` 2.x,
`import_rules`, DCM's paid `avoid-banned-imports`) but none expresses the feature DAG and the
ratchet as simply; one may be added later for in-IDE feedback.

**Revisit when** the test becomes hard to maintain (packages make most of it a pubspec concern).

## D11 — Scale-out path: packages only on real signals

**Decision.** One package (2026-10-07). Extract feature or layer packages (pub workspace) only when two
apps share code, a team owns a feature, or analysis/build time hurts.

**Why.** Packages add pubspecs, versioning and cross-package refactoring friction. The D1 rules
already give features the shape of packages, so extraction stays a mechanical move when needed.

## D12 — Background replan with workmanager

**Decision.** Reminders are also replanned by a daily periodic task (`workmanager`, Android
WorkManager; approved 2026-11-01, ux-backlog B8 step 1). It runs in its own Flutter engine:
`app/bootstrap/background_replan.dart` initializes Firebase and `NotificationService`, reads
the signed-in user's data from the Firestore offline cache through the app's own providers, and
calls the same `scheduleReminders` as `reminderSyncProvider`. No network constraint; Android
only until iOS builds (BGTaskScheduler identifier, B8 step 3).

**Why.** A repeating notification keeps the text it was scheduled with, so anything that
changes yearly (the age, B8 step 2) needs reminders rewritten without the user opening the
app. Rejected: replanning only at app start (a phone left unopened loses the rolling window);
`android_alarm_manager_plus` (one more exact alarm per day, and no iOS path); a native receiver
writing the text at fire time (replaces the plugin's Android code, nothing on iOS).

**Revisit when** the measure on the maintainer's Honor shows the job doesn't run about daily
under the OEM's battery management (then widen the window or reconsider the native receiver),
or when iOS builds.

## D13 — Modules: a static registry in `app/`, activation in the profile

**Decision.** AnKi is a set of modules the user turns on or off (approved 2026-11-08). A module
is a bundle of features assembled by `app/`: Anniversaires = `birthday` + `reminders` (always
on; + `ideas` since B4, 2026-12-10), Livres = `books` (off by default). Features never know they belong to a module, and the
architecture test forbids any edge between the features of two modules.

**Why.** A second product area (series of manga and BD) must not turn the app into one tangle,
and a user who doesn't want it must pay nothing for it. `app/` is already the only code that
knows every feature (D1); a registry there adds a file per module and nothing to the features.

**Rejected.**
- *A descriptor exported by each feature, its type in `core/`*: `core/` would carry routes and
  widgets, and a module made of several features (`birthday` + `reminders`) would have no host
  feature without a forbidden edge.
- *A package per module* (D11): no signal yet (one app, one maintainer, fast builds).
- *Rebuilding the `GoRouter` when activation changes*: it drops every navigation stack, while
  the user is on Settings › Modules when they flip the switch.
- *Remote Config*: a new plugin for a need that isn't there, the choice is the user's.

**How.**
- `AppModule` (`app/modules/app_module.dart`): `id`, `alwaysOn`, `enabledByDefault`, icons,
  `name`/`description` from `AppLocalizations`, `rootPath`, `buildBranch` (a function: a
  `StatefulShellBranch` owns its navigator key, which serves one router only, and every
  `ProviderScope` builds its own; it receives the router's root navigator key, the
  `parentNavigatorKey` of a module page that covers the tabs, such as `/books/scan`), an optional `settingsSection` (a `Widget`), `effects` and
  optional `ModuleData` (erase, guest transfer, and since B4 a person eraser run when one
  person is deleted; a guest takeover receives the duplicate records' mapping, `keptPeople`). The registry `appModules`
  (`module_registry.dart`, read through `appModulesProvider`) fixes the tab order; a registry
  test fails past 4 tabs. The shell maps each visible tab to its branch index (`shellTabs`).
- Activation: `user/{uid}.modules`, the map of explicit choices (`{'books': true}`), written
  field by field. A missing module follows `enabledByDefault`, `alwaysOn` wins, a non-boolean
  value is ignored: no migration. The pure `activeModuleIds(registry, choices)` and
  `activeModulesProvider` (null while the profile loads) live in `app/modules/`; the feature
  `user` stores a map of ids and knows nothing of modules. A guest taken over by an existing
  account adds the modules they had on (union, never a deactivation).
- Navigation: a branch is declared for every module and built lazily by go_router (first
  visit); the shell shows the active modules only (no bar with one, the glass pill for 2 to 4,
  « Plus » from the 5th, designed but not built); `moduleRedirect(active, path)`, pure like
  `accessRedirect`, sends a deep link to an inactive module to the first active root; the
  `refreshListenable` combines access and modules; a deactivated branch is unmounted.
  As built (2026-11-09): the modules part of the `refreshListenable` is « the activation
  became known » only. go_router 17.5 and 18.2.1 (checked 2026-12-14) re-run a refresh's
  redirect on the base location of
  the stack (a push keeps the base URI) and a changed result replaces the whole stack, so a
  module turned off from Réglages › Modules, opened above its tab, would close that screen.
  The shell leaves an inactive current branch itself, once it is the page in front. Revisit
  if a go_router release changes how a refresh re-parses the current route.
- Effects (`reminderSyncProvider` for Anniversaires) are watched by `app/` only while their
  module is active. A disabled module builds nothing and runs nothing.
- Settings: `SettingsScreen` receives `moduleSections`, a slot `app/` fills with the active
  modules' sections, so `settings` no longer depends on them.
- Data hooks: erase and guest transfer go through two `core` providers
  (`userDataErasersProvider`, `guestDataTransfersProvider`) that `app/` overrides from the
  registry, like `notificationStringsProvider`. Without an override they throw: an account can't
  be deleted by forgetting a module's data. Deactivating hides and stops; the data stays,
  synced, and is still erased with the account.
- Remaining debt: `settings -> birthday`, for the guest takeover (`migration.md`).

**Revisit when** Birthdays must become optional (a per-module guest transfer and a home outside
Anniversaires), a 5th module arrives (« Plus »), or a module needs background work or
notifications. The combined plan then: one workmanager dispatcher reading the activation from
the cached profile and running each active module's task; `app/` assembles one notification
plan with an id range per module and prefixed payloads (`books:<id>`; a raw payload stays a
birthday), because `NotificationService.scheduleAll` cancels every id absent from the plan it
receives.

## D14 — Book metadata and release dates

**Decision.** The Books module (D13) fills a volume from its ISBN with the BnF SRU first
(series and volume number in the structured fields 225 and 461, no key, open licence, servers in
France) and Google Books as the fallback (recent books, covers). `xml` 7.1.0 becomes a direct
dependency, pinned (pure Dart, MIT, already resolved in `pubspec.lock` through
`flutter_local_notifications` and `flutter_native_splash`). Approved 2026-11-08.

Release dates, by order of reliability: the user's own entry (shown « date saisie par vous »);
the BnF for « paru » (the volume N+1 has a record, so it is out); Google Books for « à paraître »
only if a measurement on the maintainer's phone justifies it (a title and number search validated
by the series rule, day or month precision, shown with its source and check date); otherwise
« date inconnue ». Never an estimate from the series' pace, never scraping.

**Why.** No free API gives the French release date of an upcoming manga or BD reliably. The BnF
record is created at the legal deposit: nothing before the release (tested 2026-11-08 on a
volume out four days earlier; the volumes of One Piece dated 2026 carry the year only). Google
Books may hold pre-order dates but wasn't measurable (the shared quota was exhausted without a
key).

Measured 2026-11-11: a BnF record can come before the release, from the metadata a publisher
deposits, with the day (One Piece 113: record of 16 Sept., « 23/09/2026 »; Blue Lock 35, record
of 4 Nov.). So the BnF also says « annoncé » when that date is still to come; a record without
one still means « paru ». Searched by title words (`bib.title all "One Piece 109"`, which also
covers the collection field 225); the record is accepted only when the series rule finds the
same series key and number, on the record or on its title alone.

Measured 2026-11-11 with the maintainer's key (`intitle:"<series>" <n>`, `langRestrict=fr`, 26
volumes of 13 series, the first ones absent from the BnF): Google Books gives the French
publisher's date, to the day and still to come, for 3 of them (One Piece 114, Glénat, 2 Dec.;
Spy x Family 17, Kurokawa, 12 Nov.; Sakamoto Days 24, Glénat, 6 Jan. 2027), the very case the
BnF's one-week head start misses. It is noisy: `langRestrict` still returns German, English and
Japanese editions (only the `language` field filters them), Glénat's digital « Chapitre N »
share the number, and past dates can be wrong (Kingdom 76 and 77 both « 2026-04-17 »); six
series found nothing (« n° », short titles). So Google is used, only for « à paraître »: asked
when the BnF has no record of the volume (or only a year to come), French editions only, the
series rule on the title, a day or month not yet past; never « paru », never over a date the
user entered or a BnF date or « paru » (the BnF wins). When Google fails (quota), nothing
undated is written: the series is checked again at the next opening.

**Rejected.**
- *Open Library*: 404 on the four manga ISBNs tested.
- *AniList, MangaUpdates, MangaDex, Jikan*: no French edition.
- *Mangacollec, Manga-news, Nautiljon*: a planning but no public API (Manga-news refuses
  scripts); scraping is out, a partnership is a commercial talk.
- *Electre, Dilicom (FEL)*: the reference, but B2B on quote.
- *Publisher pages* (Glénat's upcoming page has dates and ISBNs): scraping, one publisher,
  fragile.
- *Google Books alone*: no new package, but less reliable series data.

**How.** Google APIs Terms of Service §5(e)(1) forbid permanent copies beyond cache headers:
store the minimum (title, cover URL, publisher, date, never the summary) and let the BnF go first.
Searches leave from the phone (its IP reaches the BnF in France and Google in the United States,
no account data); a privacy policy is needed before any publication. Sources checked 2026-11-08.

**Amended 2026-12-07: novels are suggested, not filed.** A book the BnF classes outside comics
is never filed, backfilled or counted as a volume by itself: its series guess drops to « low »,
so it lands in « À classer » with a suggestion. Outside comics means both a coded form of
contents (105 `$a`, positions 4–7) without `t` and a class of the Bibliographie nationale
française (686) other than 805; one alone isn't enough (One Piece 15 and the publisher records
are `z` without a class, a 1997 One Piece is 803 with `t`). Case: ISBN 9782344019948, the novel
« Moments » the BnF numbers « Tokyo ghoul ; 1 » in the novels' own collection, had been filed as
volume 1 of the manga, hiding the real one from « à acheter ». Accepted cost: a novel series
(Harry Potter) is suggested volume by volume instead of filed.

**Amended 2026-12-08: a rename is cosmetic.** The catalogue searches (next volume at the BnF
then Google, a volume added by number, the AniList image of D15) use the series name, then, when
nothing there describes the volume (or matches the work), its former names: the series keys
other than the name's (`formerNamesOf`, the latest first, 2 at most), already stored by a rename
or a merge, so nothing to migrate. The shelf search also finds a series by a former name. Case:
« L'Atelier des Sorciers » renamed « Atelier des Sorcières : Edition Grimoire » found nothing at
the BnF (its records say « sorciers », and `bib.title all` wants every word) and lost its AniList
image; `bib.title all "l atelier des sorciers 7"` finds the records, and the BnF ignores accents
(« les memoires de vanitas 3 » finds « Les mémoires de Vanitas ») (checked 2026-12-08). Cost: for a
renamed or merged series (a merge or a guest takeover adds keys too) whose next volume isn't out,
up to 3 BnF and 3 Google requests a week instead of 1 each. A volume already backfilled without a
record during the rename stays as it is (« Tome N »).

**Amended 2026-12-08: a series keeps to its edition.** A series collects one edition: the BnF
record of its highest volume with an ISBN says which (205 `$a` « Éd. grimoire », or 225 `$i`/`$e`
« Édition grimoire »; `editionNameOf` keeps the distinctive words, « nouvelle édition française »
is the usual edition) and the series stores it (`edition`: name or none, the ISBN read, since
when). A pass at the shelf opening reads it (`SeriesEditionCheck`, 20 series at most), again only
when the highest volume changes; the completion of pending volumes and the release check start
once it is done and the shelf shows what it wrote (2 s at most). No record and no edition known:
the edition is `unknown` (nothing set aside, read again at the next highest volume), never « the
usual one » — legal deposit is often weeks late, and a fresh Grimoire volume would freeze the
series in the usual edition. Then every BnF search of a named edition drops the word « édition »
from the series names (the BnF abbreviates it « Éd. », `bib.title all` wants every word), adds the
edition's name (« l atelier des sorciers grimoire 7 ») and keeps only the records of that edition
(the usual edition: records naming none); Google, which never names an edition, isn't asked for a named
one; what a catalogue said of the next volume before the edition was read is checked again
(`predatesEdition`). Case: « L'Atelier des Sorciers : Edition Grimoire » 7 read « paru » from the
usual volume 7 of 2020. Not read yet (null): no filtering, as before. Cost: one BnF request per
series, then one per new highest volume; fewer Google requests. A user entry (`source: user`)
is never discarded.

**Revisit when** a source offers French upcoming dates openly (a publisher or a bookseller API),
Google Books stops giving French dates or its dates prove wrong in use, or the app is published
(privacy policy, terms).

---

## D15 — Series artwork from AniList

**Decision.** A series on the shelf shows one image, the work's cover from AniList (public
GraphQL API, no key, `graphql.anilist.co`), looked up by the series name and kept on the series
(`bookSeries.artwork`: `url`, `forName`, `checkedAt`). Accepted only when one of the work's titles
(romaji, English, native or a synonym, French ones included) has a key of the series
(`seriesKey`, or the same letters without spaces and an isolated « x »); otherwise none, and the
row falls back to the cover of the lowest owned volume that has one, then to the initials. Found:
never asked again; renamed: asked again; not found: asked again after 30 days. Up to 20 series per
shelf opening, one at a time, silent, the first network error stops the pass. The volume grid
keeps each volume's own cover. Approved 2026-11-14.

**Amended 2026-12-07.** Since volumes have their own French covers (D18), the series image
(shelf row, series page header, and every card naming the series) is the cover of the last
volume of the collection: the highest owned number that has a cover, the latest edition added
first; AniList's image only when no owned volume has a cover, then the initials. The image
follows the purchases: the maintainer wants to see where the collection stands, and AniList's
image is often the Japanese volume 1 (Tokyo Ghoul). A volume's sheet still falls back to
AniList's image when the volume has no cover (maintainer's choice; reversed 2026-12-08, below).
The AniList lookup is kept.

**Amended 2026-12-07 (next volume).** A volume not owned yet shows its own cover where one is
known: « Paru · pas encore chez vous », « Prochaines sorties » and the next-volume card of the
series page (there only when known, the header already shows the series). The release check
(D14) keeps it on the series (`next.coverUrl`), the first one served of the BnF record's cover,
Decitre's by ISBN (D18), then Google's thumbnail, downloaded to the phone. Case: Gachiakuta 18,
out, showed volume 17's cover although the BnF and Decitre both served its own. From
2026-12-08, a volume « paru » without a cover is checked once more when its last check came
before that day or before its release (covers often come with the volume), then said checked
even if nothing changed; when nothing is new and its cover couldn't be checked (network),
nothing is written, so the next opening tries again. Once found, a cover stays (a Google
thumbnail is not replaced by a later BnF or Decitre one), and Google isn't asked for a volume
already out: one more search for a rare case.

**Amended 2026-12-08 (a volume shows its own cover).** Wherever one volume is shown (« Paru · pas
encore chez vous », « Prochaines sorties », the burst scan's rows, a volume's sheet) the image is
that volume's own cover or the tonal jacket, never another volume's cover nor AniList's image:
the maintainer read a wrong image as a wrong volume (reverses the sheet's fallback chosen the
day before). The series image (rows, header, cards naming the series) is unchanged. AniList's
image is downloaded before it is written on the series: one the CDN doesn't serve counts as not
found; a network error writes nothing and stops the pass.

**Amended 2026-12-08 (renamed series).** A found image stays when the series is renamed, and is
not asked again; a series without one is asked again at once under its new name, then its former
names (D14, « a rename is cosmetic »). `forName` only says which name the last lookup used. Cost: a
rename no longer clears a wrong image (another work); a « Retirer l'image » action is in the ux
backlog (B9).

**Amended 2026-12-08 (a finished work ends its series).** The same request reads the work's
`status`, `volumes` and `format`: a manga (`MANGA`: not the novel « Toradora! » nor a one-shot of
the same title) AniList says `FINISHED` in N volumes, found by a whole title (not the short one:
« Tokyo Ghoul » is not « Tokyo Ghoul:re »), keeps N (`artwork.lastVolume`). A
series whose highest owned volume is N then shows « Série terminée » (`endedByCatalog`) without
being closed: nothing is written, owning fewer or more than N changes nothing, a named edition
(D14) is left out (Perfect or Grimoire volumes may be cut otherwise), and the release check asks
the BnF alone about N + 1 every month instead of the BnF and Google weekly: a record of N + 1
(out or dated) reopens the series by itself, and so does a date the user enters: the « Série
terminée » card of such a series keeps « Ajouter la date » (a closed one has none). A found image
is asked again once for the status (`endChecked` absent), then every 30 days while the work runs;
the image itself never changes; series never looked up go first in the 20 lookups per opening. BD series (not on AniList) are closed by hand, as before. Case: Tokyo Ghoul showed
« Tome 15 · date inconnue » after its last volume, 14 (AniList: FINISHED, 14, checked
2026-12-08). Cost: one AniList request per illustrated series at the update, then one a month
per running work; fewer catalogue requests for finished series.

**Why.** Google Books thumbnails, the only volume covers, are missing for most French manga
(measured 2026-11-14: its by-ISBN image is the « image not available » placeholder for 6 ISBNs
out of 7), and the series row used the highest volume's, so it changed with each purchase. The
same day AniList found One Piece, Blue Lock, Spy x Family and L'Attaque des Titans (French
synonym) by their shelf names, and nothing for Tintin (BD: initials or a volume cover).

**Rejected.**
- *BnF `catalogue.bnf.fr/couverture?idArk=`* for the series row: real covers (400×620), but
  undocumented, many empty or 500 answers, and the server refused every connection after about
  forty requests. Used since for each volume's own cover, one request at a time (D18).
- *Open Library covers by ISBN*: 1 out of 7.
- *Google Books image by ISBN (`books/content?vid=ISBN…`)*: a placeholder, not a cover.

**How.** AniList allows free non-commercial use, 30 to 90 requests a minute depending on its API's state
(a 429 stops the pass, nothing marked); the image is loaded
from AniList's CDN once, then read from the phone's cover cache (D18). The search leaves
from the phone with the series name only.

**Revisit when** AniList limits or changes its API, wrong images show up in use, the shelf needs
BD artwork, or the app is published (AniList's terms for commercial use).

## D16 — Contact link: a number picked by the user, kept on this phone

**Decision.** A person can be linked, one by one and only on the user's request, to one phone
number picked in the system picker (P5). AnKi keeps that number, and the contact's display name,
on this phone only: `flutter_secure_storage`, one entry per account (`contact_links_<uid>`), never
Firestore. The pick and the two actions go through a small channel in `MainActivity`,
`an_ki/phone_contact` (`PhoneContactChannel.kt`): `ACTION_PICK` on `Phone.CONTENT_TYPE` (Android
grants read access to the chosen row only), `ACTION_DIAL` (opens the dialer, never calls) and
`ACTION_SENDTO smsto:` with `sms_body`. No package, no permission. Linked, the wish goes by SMS
(« Message »), the share sheet stays one tap away (« Autre app »), and opening the SMS app or the
dialer marks the birthday wished, with « Annuler ». Approved 2026-11-21 with every default of
the P5 brief.

**Why.** The promise « AnKi ne lit que les noms et les dates » stays true for the import, and
the link asks no global access: the picker shows the address book, AnKi gets one row. A number
synced in Firestore would put a third party's phone number in the cloud (Play Data safety, the
privacy policy) for a link the user rebuilds in two taps on a new phone.

**Rejected.**
- *`flutter_contacts` `native.showPicker`*: without `READ_CONTACTS` it returns the id and the
  display name only on Android (2.6.0, `ShowPickerImpl.kt`); the numbers need the global
  permission.
- *A contact lookup key*: resolving it later needs `READ_CONTACTS` at every use.
- *The number in Firestore* (multi-device, survives a new phone): third-party data in the cloud.
- *`url_launcher`* for the dialer and the SMS: a package for two intents, when the channel exists
  anyway for the picker.
- *The Android 17 contact picker (`ACTION_PICK_CONTACTS`)*: only on Android 17 (API 37) phones,
  so it needs one to test on and the classic picker beside it; the classic picker works without
  permission on every version.

**How.** Account deletion erases the links of the account (best effort: a broken keystore never
blocks a deletion); a storage that can't be read is `ContactLinkFailure.storageFailed`, never an
empty list, so no change writes over an entry that may be intact, and the wish falls back to the
share sheet; the storage stays out of Android backups, so a new phone starts with no link
rather than an unreadable storage (2026-12-10); deleting a person forgets its link; a guest who opens a Google account on
the same phone hands its links over (`takeOverContactLinks`, `GuestMergePlan.keptFor`), before
the Firestore writes. iOS shows nothing (`PhoneContactService.isSupported`).

**Extended 2026-12-26** (maintainer's request):
- *Channel per person*: a link carries SMS (default) or WhatsApp (`wa.me`, addressed to
  `com.whatsapp` only, so the number never reaches a browser). `PhoneNumberUtils` gives the E.164
  form from the SIM's country, else the phone's region; no package.
- *Automatic link*: a person added by hand is linked to the contact of the same full name
  (`contact_match.dart`: exact words, any order; two homonyms with different numbers → nothing),
  only when `READ_CONTACTS` is already granted; « Relier automatiquement » on their page asks for
  it. `contactsPrivacy` says so on the empty home only (Settings › import: backlog P5). Names are
  read first, then the numbers of the matching contact only. Unlinking is final: only an add
  triggers the search.
- *Messaging apps only*: `share_plus` can't filter the system sheet, so a wish lists the installed
  apps of `wishAppPackages` plus the SMS apps (`an_ki/messaging_apps`, `MessagingAppsService`,
  `WishAppSheet`); the system sheet is the fallback without any. `<queries>` declares SEND
  text/plain and SENDTO smsto. Rejected: `EXTRA_EXCLUDE_COMPONENTS`, which a phone brand's own
  chooser may ignore.

**Revisit when** the app targets API 37 (Android then upgrades `ACTION_PICK` to its new picker by
itself: check that the picked number is still read; Play's contacts policy, mandatory on
2027-01-27 for those apps), iOS is built, or users ask for the link to follow them to a new
phone.

---

## D17 — Launcher shortcuts with quick_actions

**Decision.** The long-press shortcuts on the launcher icon (ux P3) go through `quick_actions`
1.1.1 (flutter.dev), wrapped by `AppShortcutService` in `core/services/`. Every shortcut is
dynamic: `app/` decides the list and its words, the service sets it, and hands back the one
touched. A touched shortcut becomes a `LaunchRequest`, run by `LaunchHandler` like a
notification tap (approved 2026-11-21).

**Why.** Only a dynamic shortcut can name today's birthday (« Souhaiter à Léa ») and speak the
app's language rather than the phone's. The plugin uses `ShortcutManagerCompat`, is registered in
every Flutter engine (so workmanager's background isolate can refresh the list), and covers iOS.
On Android its handler gets the launch shortcut during `initialize()`, awaited before `runApp`
(iOS delivers it when the app becomes active; not verified).

**Rejected.**
- *Static `res/xml/shortcuts.xml`*: no package, but no dynamic shortcut, labels in the phone's
  language duplicated outside the ARB files, shortcuts shown before sign-in, and actions such as
  opening a sheet encoded as routes.
- *A `ShortcutManagerCompat` channel in `MainActivity`*: full control (ranks, short and long
  labels, pinning, disabled shortcuts), but Kotlin to maintain, Swift later for iOS, and the
  channel is absent from the background isolate.

**Limits.** No rank (the list order is used), one label for short and long, no pinning from the
app, no disabled shortcut. Icons are drawable names (`res/drawable*/ic_shortcut_*`), adaptive on
Android 8+. The plugin never checks `FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY`: an activity recreated
from the recent apps after its process died would replay the launch shortcut, so `MainActivity`
drops the plugin's extra in that case (its key is internal to the plugin: check it at each
upgrade). Dynamic shortcuts outlive the session: `app/` sets none while signed out, but a
shortcut the user pinned to the home screen survives sign-out or an account switch (only
`ShortcutManagerCompat.disableShortcuts`, out of the plugin's reach, would grey it out). The
night colours (`values-night`) don't reach the emulator's launcher on 2026-11-23: its menu kept
the day icons in dark mode (cause not established; the day icons stay readable there).

**Revisit when** pinning a person to the home screen is wanted (with the home-screen widget, P1),
an upgrade of the plugin changes its launch intent, or a pinned « Souhaiter à … » must be disabled
at sign-out.

---

## D18 — Volume covers from the BnF, kept on the phone

**Decision.** A scanned volume shows its own French cover, served by the BnF catalogue at
`catalogue.bnf.fr/couverture?appName=NE&idArk=<ark>&couverture=1` (the ARK is the `id` of the
SRU record already fetched: no extra API call), else Google Books' thumbnail. At the scan the
cover is downloaded once into the phone's cache (which also proves it exists: no cover answers
HTTP 500); a later catch-up pass only checks it with `HEAD` (downloads it since 2026-12-08). Every cover (BnF, Decitre, Google, AniList)
loads through `CoverStore` instead of `Image.network`: files in the app cache folder, images over
100 KB reduced to 480 px JPEG, least recently seen dropped past 100 MB, covers from
`catalogue.bnf.fr` fetched one at a time. `path_provider` 2.1.6 (already compiled in through
share_plus) and `image` 4.12.0 (pure Dart, already resolved through the icon and splash
generators) become direct pinned dependencies. Volumes still incomplete (unknown, no cover, no
day, unsorted) are asked again in silence at 2, 7 and 30 days, one at a time and 10 per pass,
once the shelf's other searches (pending volumes, release dates) are over; a pass where a
catalogue failed leaves the schedule as it was. Approved 2026-11-29; partly reverses D15's
rejection of the BnF covers and its « no disk cache ».

**Why.** Measured 2026-11-29: Google Books has no cover for the French manga volumes tested
(Gachiakuta 16 and 17, Chiruran 27: `no_cover_thumb`), the BnF served the real cover of 9
records out of 14 (every one since 2022 but Kingdom 60; 600 to 1000 px, 240 to 710 KB) and no
refusal over about 35 requests in ten minutes. Without a disk cache every launch downloaded every
image again: the shelf looked slow.

**Rejected.**
- *`cached_network_image`*: five more packages, `sqflite` (native) among them, for what 250 lines
  and their tests do.
- *Covers stored in Firestore* (base64, like birthday photos): a permanent copy of publishers'
  and Google's images, and every volume document heavier for every read.
- *Keeping the BnF images as downloaded*: about 450 KB each, 135 MB for 300 volumes.

**Amended 2026-12-07: Decitre second.** When the BnF serves no cover, the volume's cover comes
from Decitre's image server, `products-images.di-static.com/image/x/<isbn>-475x500-1.jpg`
(undocumented: the server ignores the `x` that stands for the book's name on decitre.fr; a JPEG of
about 360×500 px, 60 to 85 KB, kept as is; HTTP 403 when it has none), before Google's thumbnail
(about 128 px wide, blurred on the series page). Same handling as the BnF's: downloaded at the
scan, checked by the catch-up (downloaded since 2026-12-08); a coverless volume checked before 2026-12-08 is asked once
more from that day on (`coverSourcesSince`). Measured 2026-12-07: the BnF had no cover for
Tokyo Ghoul 6, 7 and 8 (2014 records) and no record at all for Gachiakuta 15, Google had no cover for any of them;
Decitre served the real French cover of 19 volumes out of 19 (those four, Gachiakuta 1–18,
Tokyo Ghoul 1, Tokyo Ghoul:re 1). Open Library: 1 out of 16. Amazon's image by ISBN-10: none for
the 979 ISBNs. Approved by the maintainer the same day, for a personal app.

**Amended 2026-12-08: covers on screen at once.** A cover address is written only once the image
is on the phone: the catch-up of incomplete volumes downloads instead of checking with `HEAD`,
and so do the search by number (backfill) and Google's thumbnail at the scan (an unserved
thumbnail means no cover). The one-at-a-time BnF queue serves an image asked by the screen (a
scan's cover included) before the background downloads, and promotes a background download the
screen then asks for.
Each shelf opening, after its other searches, downloads up to 20 covers missing from the phone
(series images first, A to Z, then next volumes, then each volume from the highest number), one
at a time, the first network error ending the pass. A cover that changes keeps the previous
image on screen until the new one is decoded (`gaplessPlayback`), never the jacket in between.
Approved by the maintainer the same day: the user took a late or flickering image for a wrong
one.

**Revisit when** the BnF refuses or changes its cover service, Decitre changes or closes its
image server, covers turn out wrong in use, the cache grows a problem on the phone, or the app is
published (cover rights; Decitre's images are a retailer's).

---

## D19 — HCT tones from material_color_utilities, pinned to the SDK's version

**Decision.** The « Nuit & or » palette (2026-12-08, ux-ui identity §3) sets some tones by HCT
tone rather than by Material's tonal-spot roles: `TonalColors.fromSeed` lowers the dark
container to tone 26 and darkens the light container text to tone 18, so derived pairs keep
8:1; by day it also lowers the filled `color` from tone 40 to 34 (2026-12-09), so white on it
holds 8:1 and the tint taken as text 7:1 on the shelf card. `material_color_utilities` (`Hct`),
already in every Flutter app through the SDK, becomes a direct dependency, pinned to 0.13.0: the
exact version the Flutter SDK pins.

**Why.** `ColorScheme.fromSeed` exposes roles, not tones; reaching a tone needs `Hct`. The
package is the one Flutter itself builds schemes with, so no new code ships.

**Rejected.**
- *Tones copied as hex constants*: every derived group (avatars, success, moon, gold marks)
  would need its own table per theme, and a new seed would need hand measurement.
- *A loose constraint (`^0.13.0`)*: the SDK pins it exactly, and the house rule pins every
  dependency.

**Revisit when** Flutter is upgraded: if the SDK pins another version of
material_color_utilities, `flutter pub get` fails to resolve until this pin follows it.

---

## D20 — Finances: bank-statement imports, encrypted on the phone

**Decision.** A third module, Finances (`finances` feature, off by default), shows the
maintainer's spending and income month by month: totals, categories, operations, a monthly
budget later. Scope: the BoursoBank current account and its cards only. Lot 1 reads the CSV
the BoursoBank app exports (picked with `file_selector` 1.1.0, flutter.dev); every document is
encrypted on the phone with ChaCha20-Poly1305 (RFC 8439, `pointycastle` 4.0.0, bouncycastle.org)
under a random key kept by `flutter_secure_storage`, so Firestore and its offline cache hold
ciphertext only (approved 2026-11-29, after the briefs of 2026-11-28).

**Why.** The aim is statistics on operations, not wealth: savings, PEA/CTO and the Amundi PEE are
out (a transfer to them counts as « hors budget »). PSD2 opens payment accounts only and FIDA was
withdrawn (Commission work programme, 2026-11-04); the free automatic route (Enable Banking's
restricted mode) needs a backend and brings no categories, while the CSV carries BoursoBank's
own categories. Operations reveal habits, health or beliefs: encrypted on the phone, a stolen
Google account, a faulty rule or Google itself see ciphertext only, and D8's offline cache stays.
ChaCha20-Poly1305 rather than the AES-GCM of the brief: pointycastle's GCM decrypted two years of
operations (24 × 50 KB) in 1.6 s, ChaCha20-Poly1305 in 60 ms (AOT, measured 2026-11-29).

**Rejected.**
- *webcrypto 0.6.2 (BoringSSL)*: its build hook compiles BoringSSL, so every `flutter test` and
  APK build needs cmake and a C compiler on the maintainer's PC.
- *Plaintext documents with Firestore persistence off for the module*: no offline, and a stolen
  account reads every operation.
- *Aggregators now* (Enable Banking, Powens, Bridge, Tink): a backend (Blaze, Functions, Secret
  Manager, App Check) or a paid B2B contract before the first useful screen; Enable Banking is
  lot 4, behind its own decision (backend relay or device key).
- *Scraping BoursoBank or Amundi*: forbidden — no bank credential ever goes through AnKi.

**How.**
- Data: `user/{uid}/financeMonths/{yyyy-MM}` (one document per month) and
  `user/{uid}/financeSettings/main` (category rules, categories left out of the budget, last
  import), each an envelope `v`, `keyId`, `nonce`, `ct`, `updatedAt`; the plaintext is JSON, the
  associated data the document path, so a document moved to another path or account fails to
  open. Kept 24 months. No IBAN, account number, balance or card digits leave the parser:
  labels lose them too, with any number or reference of six digits or more
  (`cleanBankLabel`).
- Key: 32 random bytes per account on this phone (`finance_key_<uid>`, in a storage namespace
  of its own with `resetOnError: false`: flutter_secure_storage's default erases everything on
  a read error, which would lose the only copy). Created at the first import, online only: the
  server must first confirm that no Finances document exists, or an empty cache would let a
  new key overwrite another phone's months. Another phone, a reinstall or a restored backup
  can't read the documents, nor a key the storage no longer opens: the module says so and
  offers to erase everything and import again (`FinanceReset`). No recovery phrase yet.
- The module requires an account (`AppModule.requiresAccount`, a D13 extension): a guest can't
  turn it on, so it has no guest transfer.
- Behind its own lock (biometrics or the device's code), whatever the app-wide fingerprint
  setting: closed at each start and account change, and again after 5 minutes away (the app in
  the background, another tab or a page over it). The decrypted data lives only while an
  unlocked Finances screen shows it (`autoDispose`): another tab or a page over Finances
  unmounts its content, and its sheets and dialogs stay on screen only while it is open
  (`FinancePopupGuard`); a « Souhaiter » from a notification closes them before going home, as
  the launcher shortcuts do. With the app in the background, the data stays in memory until the
  return, where the lock decides before the first frame. An import that ends once Finances is
  closed or hidden says only « Relevé importé », with no figure. The price: back on the tab,
  the month reloads from the top behind a short skeleton (the chosen month and filter stay), an
  exception to `navigation.md`'s « a tab keeps its scroll and state » to keep, not fix.
  A veil covers Finances and its sheets while the app loses the focus (app switcher). No
  `FLAG_SECURE`: removed on 2026-12-15 at the maintainer's request (screenshots of Finances
  allowed; it blacked out device-runner's captures of the whole app).
- Account deletion erases its documents and this phone's key (module eraser).

**Limits.** The two CSV layouts known on 2026-11-29 (English headers, and the French ones of
2026 whose first « Solde » column is the amount) are recognized from public descriptions, not
from a real file: the maintainer's header line confirms them. Amounts are euros. Categories are
BoursoBank's strings. Exports carry pending operations: one whose date, amount or label changes
once booked counts twice (open, its brief comes next). Two phones importing for the first time
at the same moment can both find the server empty and create two keys: each then reads the
other's months as unreadable and offers to erase them, and a settings document sealed by the
other key is overwritten at the next import. iOS can't block screenshots (a veil covers the app
switcher only).

**Revisit when** the module opens to other users (consent, privacy policy, AIPD), lot 4 brings
automatic sync (then: backend relay or device key), a second phone must read the data (a
recovery phrase wrapping the key), or BoursoBank changes its export again.

---

## Sources (checked 2026-10-07)

- Flutter architecture guide, recommendations and case study — docs.flutter.dev/app-architecture
  (+ "session state" section added 2026-05-04, flutter/website #13352).
- Flutter navigation and deep linking — docs.flutter.dev/ui/navigation (2026-09-29).
- Riverpod 3 — riverpod.dev/docs/whats_new, /docs/3.0_migration, /docs/concepts2/{mutations,
  retry,offline,family,refs}, /docs/root/do_dont, /docs/root/faq, /docs/how_to/testing; package
  CHANGELOG 3.0.0 (2025-09-10) → 3.4.3 (2026-09-04).
- riverpod_lint 3.1.9 on `analysis_server_plugin` (verified locally: active with `dart analyze`,
  silent with `flutter analyze`).
- Dart 3.13 primary constructors — dart.dev/language/primary-constructors, Effective Dart usage;
  verified locally (dot shorthands need 3.10, private named parameters 3.12, primary constructors
  3.13).
- Dart data classes status — dart.dev blog "Bringing primary constructors to Dart" (2026-08-20);
  dart-lang/language #314.
- build_runner 2.13–2.16 performance, freezed 4.0 (2026-08-22) — package changelogs.
- go_router 18.0.2 README ("feature-complete") and changelog — pub.dev.
- Code With Andrea: Riverpod architecture, feature-first structure, repository abstraction,
  error handling (2022–2026).
- Very Good Ventures: layered architecture; Feature-First Clean Architecture (2026-08-10).
- Android domain layer guide (2026-03-05) — use cases optional.
- Firebase: offline persistence, listen to realtime updates, structure data, rules basics,
  "rules are not filters" — firebase.google.com (2026-10).
