# AnKi identity — « Nuit & or »

The source of truth for what makes a screen *look and feel like AnKi*. The palette « Nuit & or »
was chosen by the maintainer on 2026-12-08 among prototypes on the real screens: the dark theme
« Encre de nuit » with « Or plein », the light theme L1 (gold fills, navy lettering). It replaces
« Lotus au clair de lune » (2026-11-15). Every value below is the shipped theme (`AnKiScheme`,
`AnKiColors`, Flutter 3.47.9), measured on Coolors' contrast scale (the WCAG ratio) and held by
`themes_test`, `anki_colors_test` and the palette audit (`scripts/palette_audit_test.dart`); if
a role changes, re-run them and update the tables. The launcher icon and the moon mascot still
carry the lotus: their update comes later.

## Contents
1. Concept · 2. Signature elements · 3. Color · 4. Typography · 5. Shape · 6. Spacing & layout ·
7. Depth & glass · 8. Motion · 9. Haptics · 10. Icons & illustration · 11. Voice & microcopy

---

## 1. Concept

**AnKi** + **Kairos** (the right moment): never miss the moment that
matters to someone you love. The assets: a lotus before a soft blue cloud (`icon.png`, to be
redrawn), a smiling lavender moon (`lune.png`).

The identity is **« Nuit & or »**: a night sky where every birthday is a small light of gold.
By night (« Encre de nuit »), a near-black canvas, night-blue containers, and gold for what
matters: the action, the selection, the age on the day. By day, a pale canvas tinted with night,
navy lettering and the same gold fills. On the day itself the card turns sapphire and the age
pale gold. Three adjectives to test every screen against:
**warm · elegant · precise** (« chaleureux · élégant · précis »).
- *Warm*: the gold light, human copy, the person's name and face first.
- *Elegant*: sober — night and gold dominate, gold stays rare (a fill or an accent, never a
  wash), no pink.
- *Precise*: dates, ages and countdowns exact and legible at a glance; one clear action per
  screen.

A grey or cold screen (blue with no gold anywhere) is off-brand; so is a loud one: gold
everywhere, two golds competing with the one action. **Logo test**: hide the name and the icon;
the screen must still read as AnKi.

Benchmarks for the *feel*: Apple Wallet's dark cards (depth on near-black), Spotify (an accent
that means *act here*), Google Calendar (clarity of time), Things 3 (crafted calm).

## 2. Signature elements

Originality lives in color, surfaces and these signatures; controls stay conventional. Use each
signature where listed, nowhere else: a signature seen everywhere stops being one.

| # | Element | Where | Rules |
|---|---------|-------|-------|
| S1 | **Night hero gradient** | Next-birthday hero, celebration (J-0), onboarding hero, the person page header (`HeroSurface` in `features/birthday/widgets/birthday_hero.dart`, shared by both) | Max one per screen. Before the day: night, navy → deep night, light text, the gold orbit arc — the same in both themes. On J-0: sapphire, the age and its « ans » in pale gold. The day after an unwished birthday the person header stays night (« Hier · a eu 34 ans ») and the late wish sits under it, on the calm surface. Values in §3.4. |
| S2 | **Moon mascot** (`AppAssets.moon`) | Empty states, onboarding, success/zero-inbox moments | Never in dense screens or lists. Max one per screen. Shines on the night canvas — no white plate behind it. |
| S3 | **Orbit countdown** *(`lib/core/common/orbit_countdown.dart`)* | Around the number of the hero and of the person page header before the day (the coming age, else the days), and of every agenda row (the days left) | A small lavender moon travels a thin orbit: the arc covers the last 29 days and closes on the day in gold (`blossom`; mint once wished), around a cake in agenda rows (a check once wished). The drawing is mute: the number and its row text carry the meaning, TalkBack reads « Dans 12 jours » / « Aura 34 ans ». On the hero pass `trackColor: onHero` at 25 % and `arcColor: heroAccent` (gold). Not on the J-0 hero nor the person header on J-0 and the day after (big age instead, S6). Without a birth year, the person header writes no « Dans N jours »: the orbit carries the days and their TalkBack label. The text next to it never repeats the orbit's number (no « Dans 12 jours » under « 12 jours »). The only S3 form in the app. |
| S4 | **Petal rain** *(`features/birthday/widgets/blossom_rain.dart`)* | Hero and person page header on the birthday itself (J-0) | Soft falling petals (lotus and plum-blossom shapes) ≤ 2.5 s (2.4 s), once per person per day across both (`celebratedTodayProvider`: the J-0 notification opens the person page), `mediumImpact`. Skipped when reduce-motion is on. Never generic confetti. Tones `AnKiColors.petals`: pale gold, gold and cream, softer by night (75 %, 90 % by day). |
| S5 | **Floating glass pill navigation** | Main tabs (`core/common/bottom_bar.dart`) | « Éclosion »: a floating-glass pill (§7), radius 32, hugging its tabs at the start edge (centred without an action), content scrolling beneath; the active tab blooms into a night `secondaryContainer` pill with its name (shown only when it fits whole, else its icon alone — never cut), the others stay icons. The tab's action is a round 64 dp gold pebble (`AnKiColors.action`, icon `onAction`) at the end edge, the height of the pill. Every tab keeps a tooltip and its label for TalkBack. |
| S6 | **Big tabular numerals** | Countdown, age, counts, a series' last volume | Outfit w800, `FontFeature.tabularFigures()`, letter-spacing −1. One per card: the orbit's number, the age of the J-0 hero and of the person header on J-0 and the day after (`displaySmall`), or the last owned volume of a shelf row (`headlineMedium`) and of the series page header (`displaySmall`), `LastVolumeNumber` in `features/books/widgets/series_tile.dart`. |

## 3. Color

### 3.1 Base scheme — seed night `#1E3A8A`, roles set by hand

`AnKiScheme.of(brightness)` (`lib/core/theme/anki_scheme.dart`) starts from
`ColorScheme.fromSeed(seedColor: AnKiColors.nightSeed)` (tonalSpot), then sets with `copyWith` the
roles the palette measured:
- `primary*` — **gold by night** (links, focus, selection and the action), **navy by day**: gold
  can't be text on a light canvas (1.6:1), so by day it is only the action's fill. The fixed
  roles are gold in both themes (`#FFDEA3`, `#E6C27C`, on `#402D00`, `#5B4308`).
- `secondary*` ← the night seed's primary roles; containers from `TonalColors.fromSeed`, whose
  dark container sits at HCT tone 26 and light container text at tone 18 (≥ 8:1; decision D19);
  by day the filled `color` sits at tone 34, so white on it holds 8:1 and the tint taken as
  text 7:1 on the canvas and the shelf card.
- `tertiary*` ← the cloud `#C5DEFF`, same treatment: the calm counterpoint.
- Surfaces, text, outlines, inverse roles and error: the tables below, by hand.

AnKi deliberately does **not** use wallpaper dynamic color: the palette is the brand. The
native splash and the startup screen are the dark canvas `#070B14`.

| Role | Light (L1) | Dark (« Encre de nuit ») |
|------|-------|------|
| primary / onPrimary | `#1F345E` navy / `#FFFFFF` | `#EEC05B` gold / `#0D244E` |
| primaryContainer / on | `#D9E2FF` / `#001D4B` | `#1A2F59` / `#FDD275` |
| secondary | `#4C5C92` | `#B6C4FF` |
| secondaryContainer / on | `#DCE1FF` / `#18285C` | `#2A3B6F` / `#DCE1FF` |
| tertiary / onTertiary | `#24527F` / `#FFFFFF` | `#9FCAFD` / `#003257` |
| tertiaryContainer / on | `#D1E4FF` / `#002E51` | `#08406A` / `#D1E4FF` |
| surface | `#FAF8FF` (pale night) | `#070B14` (night ink) |
| surfaceContainerLowest · Low · — · High · Highest | `#FFFFFF` `#F1F3FF` `#E9EDFF` `#E1E8FF` `#D9E2FF` | `#02040A` `#12151E` `#161923` `#242831` `#2D303A` |
| onSurface / onSurfaceVariant | `#111B31` / `#3D465E` | `#E4E8F8` / `#C2CCE9` |
| outline / outlineVariant | `#6D7791` / `#BCC6E3` | `#8790AC` / `#3D465E` |
| inverseSurface / on · inversePrimary | `#1B2438` / `#E4E8F8` · gold | `#E4E8F8` / `#111B31` · navy |
| error / onError | `#872100` / `#FFFFFF` | `#FF7D58` / `#300800` |
| errorContainer / on | `#FFDBD1` / `#601500` | `#872100` / `#FFDBD1` |

Contrast facts (light / dark): onSurface on surface 16.3 / 16.1; onSurfaceVariant on surface
8.9 / 12.3, on a card or field (`surfaceContainerHigh`) 7.7 / 9.2, on `surfaceContainerHighest`
7.3 / 8.2 → secondary text is safe everywhere. Primary on surface 11.7 / 11.6. The gold action
(`onAction` on `action`) 8.9. Container pairs: primary 12.7 / 9.2, secondary 10.9 / 8.3,
tertiary 10.8 / 8.3. Filled tonal pairs (`onColor` on `color`: the guest card's button, checked
dots, group avatars; `onTertiary` on `tertiary`) 8.0–8.1 / 7.7. A tint taken as text (cloud
`tertiary`, mint `success.color`: `SeriesStatusLine`) 7.7 / 11.6 on the canvas, 7.3 / 10.7 on the
shelf card (`surfaceContainerLow`). Snackbar text 12.7 / 14.0, its action 9.1 / 10.1 (gold on
ink by day, navy on light by night). `outline` on surface 4.2 / 6.2 → **meaningful** borders (inputs,
selected outlines, 3:1 rule). `outlineVariant` 1.6 / 2.1 → **decorative dividers only**, and
the unselected chip's border: there the label and icon identify the chip and the selection
shows as a fill with a check.

Error: a deep vermilion by day (`#872100`: 8.9 on the canvas, 7.7 on a card), a coral by night
(`#FF7D58`: 7.8 on the canvas); onError 9.3 / 7.2, containers 10.2 / 7.3. `themes_test` holds
its HCT hue more than 20° from the primary, so a field in error never reads as a focused one.
**By night, the error text on a field (`surfaceContainerHigh`) is 5.85:1** — the floating label
of a field in error, a documented exception (still AA): a lighter coral (`#FF9A7C`) would fix
it but bring the error close to the gold for deuteranopes (ΔE 9.4 → 6.2). An error is never
shown by color alone: icon, label and placement carry it.

### 3.2 Brand accents — what each color means

| Accent | Source | Means | Where |
|--------|--------|-------|-------|
| **Gold** = `AnKiColors.action`, dark `primary` | `#EEC05B` (Coolors « Tuscan Sun », HCT H86 C42 T80) | *Act here*; by night also *this is selected* | The one filled action of a screen in both themes (floating add, filled buttons; `onAction` night ink on it); by night links, focus, selected states; the hero's orbit arc (`heroAccent`). Never text on the light canvas |
| **Pale gold** = `dayAccent` | `#FDD275` | *The day itself* | J-0 only: the age and its « ans », the « Souhaiter » fill. Never a button outside J-0, never an error |
| **Night** = light `primary`, `AnKiColors.navy` | `#1F345E` | Structure; by day *this is selected* | By day links, focus, selected states, the S6 numerals; the hero gradient's start in both themes |
| **Night blue** = `secondary*` | seed `#1E3A8A` | The person, gentle emphasis | Tonal buttons, selected chips, the nav indicator, spines by night |
| **Cloud** = `tertiary*` | `icon.png` cloud `#C5DEFF` | Calm, information, time ahead | Dates to come (release date tiles, the announced next volume), the wish message; never an action, never a to-do (Livres « À classer » is a neutral row, only its icon is cloud) |
| **Sapphire** | `#003A8A → #002358` | *The day itself* | J-0 celebration gradient only |
| **Moonlight** (lavender) | `lune.png` `#D0D0F8` → `AnKiColors.moonlight` | The moon | Orbit moon and arc, mascot, search highlight |
| **Blossom** | gold → `AnKiColors.blossom` | The day's small marks | J-0 cake and orbit in agenda rows |
| **Mint** | leaf `#70D8B8` → `AnKiColors.success` | Done, « souhaité ✓ » | Success states, the wished check |

Avatars without a photo all take the night blue (`AnKiColors.avatarSeed` = `nightSeed`): one tone
for everyone, never mint (it would read « souhaité ») nor gold. `ColorScheme.fromSeed` keeps only
a seed's hue, so night, periwinkle, moon and cloud seeds came out the same blue anyway. Never
paste these hex values into widgets: accents are derived as tonal pairs
(`TonalColors.of(seed, brightness)`) and exposed through `colorScheme` or the `AnKiColors`
ThemeExtension (flutter-recipes.md §2). Derived pairs keep ≥ 8:1 in both themes.

### 3.3 Color in use — night and gold

- **Canvas (~55 %)**: night-tinted — near-black `#070B14` by night, pale night `#FAF8FF` by day.
  Never a neutral grey, never pure white or black as the canvas.
- **Containers (~40 %)**: cards on `surfaceContainer*`, selected chips and tonal buttons in
  night blue, information in cloud, each person's groups in their own tones (§3.5).
- **Gold (≤ ~4 %)**: the one action, the selection by night, the orbit arc, the age on the day.
  One filled gold button per screen.
- Run the logo test on every snapshot: when nothing but night carries the screen, look for its
  one gold; when two golds compete, it is loud.

### 3.4 Hero & celebration gradients (S1)

The same in both themes: the night of the hero is the brand, by day as by night.

| Use | Gradient | Text on it (start / end) |
|-----|----------|-----------|
| Hero (next birthday) | night `#1F345E → #111F3B` | `onHero #E1E8FF` 10.0 / 13.4:1 · gold arc (`heroAccent`) 7.2 / 9.6:1 |
| Celebration (J-0) | sapphire `#003A8A → #002358` | `onCelebration #E9EEFF` 9.2 / 13.1:1 · pale gold age (`dayAccent`) 7.4 / 10.6:1 · on the wish bubble (`onCelebration` at 10 %) 7.2 / 10.2:1 |

- Before the day: night, calm, one gold arc; on the day: sapphire and pale gold. The step from
  the waiting to the day is the story: never make the everyday hero bright.
- A filled button on the celebration (« Souhaiter »): fill `dayAccent`, text and icon
  `onCelebrationAction` `#002358`, 10.6:1.
- Every text on a gradient is **opaque** and ≥ 7:1 on both ends: no translucent secondary text
  (the old 85 % rule is gone). Veils on a gradient (the wish bubble, the call button) stay at
  10 %.
- Direction `topLeft → bottomRight`. Light: the soft night shadow of floating elements (§7).
  Dark: no shadow.

### 3.5 Category colors

Each category tone comes from a seed in `LabelTones` (`lib/core/theme/label_tones.dart`, read
through `category.tones(context)` in `category_display.dart`), with values for both themes: the
main tone for dots, rings and chip icons (≥ 3:1 on the surface), the container pair for chips and
badges (≥ 8:1). Color is never the only cue: keep the icon + label. A grey seed (HCT chroma
below `TonalColors.achromaticChroma`, the « Autres » tone) keeps the tones of its pair at chroma
0: tonal spot would invent a hue for it (the grey came out cyan until 2026-12-09).

A group's tone is the one picked at its creation among `LabelTones.pickable` (eight distinct
tones: no red, read as an error, nor yellow, brown or grey; the first free one is preselected),
else its predefined category's own (grey for « Autres »), else one derived from its id, so older
groups no longer share one ring.

### 3.6 Theme rules

**Both themes**: colors only from `colorScheme`, `AnKiColors` or `LabelTones` — no `Colors.*`, no
hex, no `isDark ? x : y` ternaries in widgets (put both values in the theme extension). Scrims =
`colorScheme.scrim` with alpha; shadows = `colorScheme.shadow` or `primary` with alpha. The
theme fills `FilledButton` in gold; `FilledButton.tonal` inherits that theme too, so every tonal
button passes `AppTheme.tonalStyle(colorScheme)` (or sets its own colors) — `themes_test` scans
`lib/` for it.

**Dark** — « Encre de nuit », not an inverted day:
- Near-black night canvas; depth through tonal surfaces (`surfaceContainerLow → High`), not
  shadows (invisible on dark). Dialogs sit on `surfaceContainerLow`.
- Floating layers (sheets, dialogs) carry a hairline `outlineVariant` at 60 %, from the theme.
- No pure white text on large areas (`onSurface #E4E8F8`).
- Gold in small doses; large colored areas use container tones (night blue `#2A3B6F`, cloud
  `#08406A`).

**Light** — L1:
- Pale night canvas; navy lettering and selection; gold only as the action's fill, with night
  ink on it. Layer with `surfaceContainerLow/High`, avoid white-on-white cards without a tone
  step.
- Shadows only for floating elements (nav pill, hero, floating button): tinted navy (`primary`),
  soft, low alpha.

**Measured exceptions** (accepted 2026-12-08): the error label of a dark field, 5.85:1 (§3.1);
the gold action's edge on the light canvas, 1.5–1.6:1 (non-text: its icon is 8.9:1 and the
round pebble carries the shape); three secondary icons by day at 5.3–5.8:1 (icons need 3:1).

## 4. Typography

**Outfit** (geometric, friendly, excellent numerals), bundled as static TTFs (OFL, weights 400,
500, 600, 700, 800 in `lib/assets/fonts/`) and applied by `ThemeData(fontFamily: 'Outfit')`:
real weights, so `style.copyWith(fontWeight:)` is safe within 400–800; correct offline; identical
in snapshots. A weight outside 400–800 needs its TTF added to the pubspec family first. Outfit has
no glyph for the non-breaking hyphen U+2011 (it draws « e_mail »): write « e-mail » with a plain
hyphen.

| M3 role | AnKi use | Weight |
|---------|----------|--------|
| displaySmall | Onboarding title, big countdown in celebration | 800 |
| headlineMedium / Small | Greeting name, screen titles, sheet titles | 700 |
| titleLarge | Hero name (the theme sets 600; the hero sets 800 with `copyWith`) | 600 · 800 |
| titleMedium | Names in list rows, section headers | 600–700 |
| bodyLarge / Medium | Content, descriptions, settings subtitles | 400 |
| labelLarge | Buttons, tabs, chips | 600 |
| labelMedium | Metadata (dates, countdown badges) | 500–600 |

Rules:
- **Minimum 12 sp** for any text, no exception left (the 11 sp published date went with
  `BookCard`, 2026-11-10).
- Sentence case. No ALL-CAPS overlines (hard to read, shouty); if an overline is needed:
  labelMedium, sentence case, `onSurfaceVariant`, or the gradient's own text color (opaque).
- Tabular figures for anything that counts or aligns: `FontFeature.tabularFigures()`.
- Max two weights per component; hierarchy comes from size and color before weight.
- Body line height ≥ 1.4; line length ≤ ~60 characters on large screens.
- French typography: lowercase months and weekdays ("9 octobre"), no-break space
  (U+00A0; Outfit lacks the narrow U+202F) before `? ! : ;` (` `), « guillemets ».
  Format dates with `intl` `DateFormat` + locale, never by hand.

## 5. Shape

Soft, pebble-like — a petal, never a hard tile. Use **squircles** (`RoundedSuperellipseBorder` /
`ClipRSuperellipse`) for cards, tiles, hero and sheets: continuous corners read softer than
circular arcs (iOS-grade polish, unusual on Android — a quiet signature).

| Token | Radius | Use |
|-------|--------|-----|
| `AppRadii.xs` | 8 | Small badges, countdown chips inside tiles |
| `AppRadii.sm` | 12 | Thumbnails, tooltips, skeletons |
| `AppRadii.md` | 16 | Inner containers, image frames, date field |
| `AppRadii.lg` | 24 | Cards, list tiles, hero, dialogs |
| `AppRadii.xl` | 32 | Bottom-sheet top corners, nav pill |
| `StadiumBorder()` | full | Buttons, chips, search field, segmented controls, FAB-like adds |

Every radius comes from these tokens: the last raw ones, in `BookCard`, went with F5
(2026-10-25). Keep it that way.

## 6. Spacing & layout

4 dp baseline (M3), **8 dp grid for layout**. Tokens `AppSpacing`: `xxs 4 · xs 8 · sm 12 · md 16 ·
lg 24 · xl 32 · xxl 48`.
- Layout (screen gutters, gaps between blocks, sections): multiples of 8 — 8, 16, 24, 32, 48.
- Inside a component (icon ↔ label, chip padding, list-row rhythm): 4, 8, 12 allowed.
- Never 2, 6, 10, 14, 20 (except a 1–2 dp optical nudge, commented).
- Screen gutter **24** (*ma*: the content breathes). Dense grids may use 16.
- Agenda: month headers are list subheaders; their own top margin (16) is the gap, under the
  hero as between two months, with no extra `SizedBox` (exception to the section gap below).
- Section gap 24–32; card-to-card 12; content above the floating nav pill: pad by
  `MediaQuery.paddingOf(context).bottom` (the shell's `extendBody` puts the pill in it), never a
  constant.
- Thumb zone: primary actions in the bottom half or as a bottom CTA; top bar holds navigation and
  secondary actions. Sheets put the main CTA at the bottom, above the keyboard.

## 7. Depth & glass

- **Elevation** = tone first (surface containers), shadow second.
- Light shadow for floating elements: `colorScheme.primary` (navy) or `shadow` at 8–14 %, blur
  24, offset (0, 8) — a night glow rather than a grey smudge.
- Dark: no shadow; lift with a higher container tone + hairline border (sheets and dialogs get it
  from the theme).
- **Glass** (floating toolbars, icon buttons over an image: `GlassCircle` on the series header
  and the scanner camera): `BackdropFilter` blur σ 16–20 + fill `glass` (`surfaceContainer` at
  78 % light / 65 % dark) + hairline `glassBorder`. Never glass on text-heavy surfaces
  (legibility); a hint over the camera sits on glass blended over `scrim` at 60 %, readable on a
  white book back. Aligns with iOS 26 *Liquid Glass* and M3 Expressive floating toolbars without
  depending on either.
- **Floating glass** (the nav pill and its action, S5): shinier, and clearer by day, so the
  colours scrolling beneath show through — blur σ 24, fill `floatingGlass` (`surfaceContainer`
  at 66 % light / 72 % dark), then `glassSheen` (white at 60 % by day, `onSurface` at 8 % by
  night, fading out at mid-height) and the `glassBorder` hairline. The night glass is denser than
  `glass` on purpose: at 65 % a white book cover beneath left the icons at 2.5:1. The sheen sits
  under the tabs, never over a label or the selected pill. The action is an opaque
  gold pebble (`AnKiColors.action`) under the same sheen and hairline: chrome is see-through, an action
  never is. `anki_colors_test` holds `onSurfaceVariant` at ≥ 3:1 on that glass, sheen included,
  over the surfaces, containers, `onSurface`, pure white and pure black.
- **Cover header** (Livres series page): the series cover blurred (σ 32, `cacheWidth` 64) under a
  surface veil from 55 % to 100 %, the sharp cover centred on it; without an image, a tonal band
  (`secondaryContainer` → surface) and a tonal « jacket » cover that carries the name.
- **Always-dark camera**: the scanner wraps itself in `AppTheme.dark` whatever the app theme, like
  a camera app; sheets it opens take its dark context, status-bar icons stay light.
- **Spines** (Livres « Vos tomes »): owned volumes use `AnKiColors.spine` / `onSpine`, every other
  one `spineAlt`, bordered by `spineEdge` (light: navy `primary` spines and edge, white numbers at 12.3 and
  9.7:1; dark: `secondaryContainer` with an `outline` edge, every other spine a quarter toward
  the canvas); a missing volume
  is an `outline` slot with « + », the announced next one is cloud. « Ajouter une série »
  previews its volumes with the same tokens in small (`VolumeRangePreview`, decorative).
- **Livres sheets**: one header (`BookSheetHeader`: a cover, the cloud date tile or a tonal
  icon pad, the title as a heading, one explanation line), one full-width filled action at the
  bottom; the volume sheet floats its cover like the series header and lists its actions.

## 8. Motion

Use the M3 tokens shipped in Flutter (`Durations`, `Easing`) through `AppMotion` aliases.

| Intent | Duration | Curve |
|--------|----------|-------|
| Press / toggle / selection | `Durations.short3–short4` (150–200 ms) | `Easing.standard` |
| Element enters (sheet content, list item, snackbar) | `Durations.medium2` (300 ms) | `Easing.emphasizedDecelerate` |
| Element exits | `Durations.short4` (200 ms) | `Easing.emphasizedAccelerate` |
| Screen / container transform | `Durations.long2` (500 ms) | `Easing.emphasized…` |
| Drag, swipe, dismiss, playful bounce | spring `SpringDescription.withDurationAndBounce(duration: 350 ms, bounce: 0.15–0.25)` | — |

- Motion explains *where things come from and go*; it never decorates idle screens.
- Intros: stagger ≤ 40 ms per item, whole sequence ≤ 600 ms, and **controls are visible and
  interactive from the first frame**. Forms and sign-in pages have none: the page transition
  already says where they come from.
- Animate opacity/transform (cheap), not layout of text blocks.
- `MediaQuery.disableAnimationsOf(context)` → crossfade or no animation, no petals, no bounce.

## 9. Haptics

| Event | Haptic |
|-------|--------|
| Tab change, chip/segment selection, picker tick | `HapticFeedback.selectionClick()` |
| Primary action success (saved, imported, wished) | `HapticFeedback.lightImpact()` |
| Swipe crosses its action threshold, destructive action | `HapticFeedback.mediumImpact()` |
| Birthday celebration (S4), biometric unlock success | `HapticFeedback.mediumImpact()` once |
| Error | none (the message does the job) |

Haptics confirm, they never inform alone.

## 10. Icons & illustration

- Material Symbols **Rounded** (`Icons.*_rounded`). Outlined = inactive, filled = active/selected.
  Sizes 20 (dense) · 24 (default) · 32 (feature). Icon-only buttons always have a `tooltip`.
- Illustration style = the existing assets: flat pastel, rounded, no outlines, 2–3 tone shading,
  kawaii but restrained, in the icon's family (lotus, plum blossom, cloud, moon, mint leaves). New
  art must match or not exist. Max one illustration per screen.
- Avatars: photo if any; otherwise **initials** on the night blue tonal container, the same for
  everyone — more human and recognizable than a generic person icon; the name, the initials and
  the ring of groups tell people apart.

## 11. Voice & microcopy

AnKi talks like a thoughtful friend with a good memory: **warm, brief, concrete**.
- French template (`intl_fr.arb`), **« vous »** (current convention — changing to « tu » is a
  product decision). English mirrors the meaning, not the words.
- Lead with the person and the time: « Léa fête ses 30 ans demain », not « Anniversaire : Léa ».
- Numbers concrete and relative: « dans 3 jours », « aura 34 ans ».
- Buttons = verb (+ object): « Ajouter », « Souhaiter », « Importer mes contacts ». Never « OK ».
- Errors = what happened + what to do, no blame, no jargon: « Impossible d'enregistrer. Vérifiez
  votre connexion et réessayez. » — not « Erreur lors de l'enregistrement de l'anniversaire ».
- Prefer undo to « Êtes-vous sûr… ? ». Confirmations name the object and the consequence.
- Empty states invite: title (what's missing) + one line (why it's worth it) + CTA.
- Emoji: at most one, only for celebration (🎉 today), never in errors or system messages.
