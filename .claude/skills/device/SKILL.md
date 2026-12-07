---
name: device
description: "Run, see and debug AnKi on the shared Honor_Magic7_Pro emulator (claim/release queue) or the phone: launch, hot reload, screenshots, taps, logs, crashes, dark mode, 200 % text, offline, permissions, reminders. The project skill the built-in run skill looks for; from the main session, delegate the checks to the `device-runner` agent. Use when a change must be checked in the running app (« lance l'app », « vérifie sur l'appareil », « ça plante », « libère l'émulateur »). Not for widget tests or PNG snapshots rendered on the host (ux-ui), nor the Firestore emulator (firebase)."
effort: low
---

# AnKi on a device — claim, launch, observe, release

Tests and the ux-ui snapshots render AnKi's widgets on the host. Only a device shows what people
get: colour emoji, Android's nonlinear 200 % text, the system bars, permission dialogs, alarms
and notifications, contacts, Firestore offline, real startup. This skill puts the app on a device
and brings back evidence: screenshots you open with Read, the UI tree, logs, the system's dumps.

From the main session, every device check goes through the `device-runner` agent (it loads this
skill and follows it); without it, the report says « appareil : non vérifié » and why.

## Devices

| | `Honor_Magic7_Pro` emulator — default | Maintainer's phone, on request |
|---|---|---|
| What | the phone's defaults: 366 × 800 dp at 560 dpi, punch-hole cutout (39 dp status bar), dark theme; Android 16, Google APIs, French, Europe/Paris; serial printed by `claim` | over USB: `adb devices`, then `DEVICE=<serial>` before each command |
| Allowed | everything below, `adb root` included | drive the app and vary display settings; never `time`, `contact` or a wipe |
| Best for | every check an agent runs | real performance, the camera (book scanner), MagicOS behaviour |

**Session.** Agents never type passwords or create accounts, anonymous ones included: ask the
maintainer to sign in on the emulator once; Firebase keeps the session on the device.

## One device, many sessions

Sessions (worktrees, both clones) share the one emulator through a queue in `device.sh`: a
device serves one session at a time, and every command is refused to a session that doesn't
hold it, so nobody's APK, theme or clock lands in another's screenshots.

- **`claim` first**, with the Bash `timeout: 600000`: it waits its turn (first come, first
  served), boots or repairs the emulator, undoes what a vanished session left varied, and prints
  the serial. Exit 75 means run it again: queued after 5 min (« en attente : position N
  sur M — <détenteur> tient Honor_Magic7_Pro. Relance … »), or the device came to you after a
  wait with the emulator off (the next call boots it, so a boot never runs past the Bash's
  10 min). A waiting ticket is kept only if `claim` is rerun within 120 s (`TICKET_TTL`).
- **`release` last**, after closing your run tab: it restores your settings and hands over.
  Forgotten, it blocks the others until the 15-min lease runs out. Only `device.sh` commands
  renew it (not `status`, not a Dart MCP hot reload): a build or hot-reload session longer than
  15 min without a `device.sh` command lets the next in line take the device.
- The hold belongs to the whole session: its sub-agents share it (same
  `CLAUDE_CODE_SESSION_ID`). A `claim` that answers « déjà à toi » means your session already
  held it: don't `release` then, the session that claimed does; use `reset` instead, which also
  undoes the parent session's changes (one `baseline.env` per device). Run one `device-runner` at a
  time per session. `status`: who holds, who waits. Internals: recipes §16.

## Where each command runs

Builds (`flutter run`, `scripts/build_and_deploy.ps1`, `flutter pub get`) go to the app's
**Terminal panel** with `run_in_terminal`: Gradle fails in Claude's own shells (Java can't open a
selector there), and the maintainer sees the tab. adb, the emulator and `device.sh` run from the
Bash tool. No Terminal panel: recipes §13.

## Workflow

1. **Claim.** `bash .claude/skills/device/scripts/device.sh claim` (see above). Phone: prefix
   every command, `claim` included, with `DEVICE=<serial>`.
2. **Launch** in the Terminal panel: `run_in_terminal` with
   `& '.\scripts\run.ps1' -Example -d <serial> --print-dtd` (secrets.example.json, dummy Google
   Books key: never the real secrets.json; Books lookups fail there, check them on the phone),
   titled « AnKi - <device> » (`run_in_terminal` accepts only letters, digits, spaces and
   `. _ , & + : # / ' -` in a title). Poll `read_terminal` (`wait_for_output_ms: 60000`) until
   « Flutter run key commands », or until a Gradle or Dart error, which you fix first. The first
   build takes ≈ 5 min; your install replaces the previous session's build, as it should.
   - Your build is already installed, nothing to rebuild: `device.sh start`.
   - `-Clean` runs `flutter clean` and deletes `build/`, the screenshots in `build/device/`
     included.
   - Release, for startup time and smoothness: `run_in_terminal` with
     `$env:ANDROID_SERIAL = '<serial>'; & '.\scripts\build_and_deploy.ps1' -Release -ConfigPath secrets.example.json`.
3. **Observe.** `look <name>` takes the screenshot (prints a Windows path, open it with Read) and
   lists each labelled element as `label | class | x,y`, in one call. `shot` and `ui` do each
   half; `logs`, `crash`, `alarms` and `notifs` give the system's side. `ui` and `tap` see only
   semantics: read the text on the screenshot too, since Outfit has neither U+2011 nor U+202F
   (`.claude/rules/l10n.md`; d162d6b, 75f4995, 535685e).
4. **Drive.** `tap <label>` waits up to 6 s for the label (exact first, else the first one
   containing it, case ignored), so taps during a transition aren't lost; when it fails it lists
   what is visible. `wait <label> [s]` waits for a screen. Also `tap <x> <y>`, `type`,
   `key back`, `scroll down`.
5. **Iterate.** After an edit, hot reload: the Dart MCP `hot_reload` (below), or ask the
   maintainer to press `r` in the tab. Hot restart (`R`) for provider wiring, `initState`,
   routes; a full relaunch (`stop_terminal_tab`, then step 2) for native code, plugins, the
   manifest or `pubspec.yaml`.
6. **Vary.** `theme light`, `text 2.0`, `size compact` (360 × 640 dp), `motion off`, `net off`,
   `tz`, `time`, `perm`, `contact`. The first display, motion, network, clock or time-zone
   variation records the device's settings; `release` (or `reset`) puts them back. Permissions
   and contacts aren't recorded. `perm reset <permission>` revokes and clears the flags, so a
   permission granted before stays revoked: read `perm` first, then restore with `grant` or
   `reset`. `contact clear` deletes every local contact (`account_type IS NULL`), the AVD's test
   contacts included (recipes §8 lists them).
7. **Release.** Close the run tab (`stop_terminal_tab`, `close: true`), then `device.sh release`.
   Leave the emulator running: the next session uses it. Closing the tab (or Ctrl-C) force-stops
   the app: its alarms and the WorkManager task are cancelled until the next launch
   (`.claude/rules/reminders.md`); `device.sh stop` does the same. Run `device.sh start` before
   leaving when the reminders must stay planned. If the maintainer typed in the tab,
   `stop_terminal_tab` can't stop it: ask them to press `q`.
8. **Report** in French: device and build mode, what you checked with the screenshot paths, what
   you couldn't check (camera, phone-only behaviour, a flow behind sign-in), time spent queued.

**Boot fails?** `claim` already repairs the usual causes (recipes §1); if it still fails, read
`~/.android/anki-device/emulator.log`, `release` (others are waiting), say what the log shows,
and ask the maintainer before `-wipe-data` or closing an emulator Android Studio owns.

**Dart MCP** (`dart` server, recipes §14): `dtd` `listDtdUris`, `connect` to the run whose
« Workspace Root » is *your* checkout, then `hot_reload`, `hot_restart`, `get_runtime_errors`,
`widget_inspector` `get_widget_tree` (`summaryOnly: true`). Never launch through it (it drops
`--dart-define-from-file`). Not connected: ask the maintainer to press `r`. No `mcp__dart__*`
tool listed (server not approved yet, or not Windows: `.mcp.json` starts it with `cmd /c`):
don't look for it; after an edit, relaunch (step 2), since `device.sh start` only reopens the
build already installed.

## `device.sh`

`bash .claude/skills/device/scripts/device.sh <command>`; `help` lists everything. Target:
`$DEVICE`, else the only device, else the emulator.

| Need | Commands |
|---|---|
| Queue | `claim` · `release` · `status` |
| Device | `info` · `start` · `stop` (a force-stop also drops the app's alarms until it reopens) · `boot` (inside `claim`) |
| See | `look [name]` · `shot [name]` → `build/device/<name>.png` · `ui` · `wait <label> [s]` · `logs [n]` · `crash [n]` |
| Reminders | `alarms` (AlarmManager entries, plus the plugin's own schedule on debug builds) · `notifs` |
| Drive | `tap <label>` · `tap <x> <y>` · `type <ASCII text>` · `key back\|home\|enter\|tab\|del\|recents` · `scroll down\|up` |
| Vary | `theme dark\|light` · `text <scale>` · `size compact\|reset\|<W>x<H>` · `motion off\|on` · `net off\|on` · `tz <zone>` · `time +3d\|+2h\|+10m\|'YYYY-MM-DD HH:MM'\|auto` (emulator) |
| Permissions | `perm` (state) · `perm grant\|revoke\|reset notifications\|contacts\|camera` |
| Fixtures | `contact "<name>" YYYY-MM-DD` · `contact "<name>" --MM-DD` (unknown year) · `contact clear` (emulator) |
| Undo | `reset` (also done by `release`) |

`references/recipes.md`: the AVD and its repairs, the phone, logs, recordings, TalkBack, a
reminder end to end, permissions, contacts, fingerprint, release startup, the queue (§16), rarer
gotchas (§17).

## Gotchas

- Revoking a permission makes Android kill the app (« Lost connection to device »): relaunch.
- Reminders fire at 10:00 *device* time by default; the time and the leads (J-30, J-7, J-1) are
  set in Réglages › Anniversaires (0746d3b). The app's language comes from the profile, not Android.
- A theme switch while the app runs can leave status-bar icons of the old theme (dark on dark,
  light on light): cold-start the app after any switch before judging the bars. `theme dark|light` changes the app only when its theme is
  « Système » (Réglages › Préférences). A cold start opens in the theme of the last profile
  loaded on the device (ux D28); only the first launch after install follows the system until
  the profile loads. Measure startup in release only (debug is JIT).
- `type` is ASCII only. `ui` and `tap` see only what Flutter exposes to accessibility: an
  unlabelled element is invisible to them, an accessibility finding in itself. A tile's
  semantics merge into one label (« Camille Martin / 15 mars »): tap any part of it.

## Never

- Type a password, create an account, or accept terms or a consent on the maintainer's behalf.
- Touch the device without holding it (`claim`), or stop another session's run tab.
- Change the clock, write contacts, `pm clear`, uninstall or wipe anything on the phone: it is
  the maintainer's own. On the emulator, `pm clear com.github.nautiii.an_ki` and `-wipe-data`
  erase the session and local data: ask first.
- Read or print the app's secure storage: the values (biometric token, `reminders_off_dismissed`)
  are in `shared_prefs/FlutterSecureStorage.xml`, `FlutterSecureKeyStorage.xml` holds only the keys.
