---
paths:
  - "android/**"
  - "ios/**"
  - "lib/core/services/**"
  - "pubspec.yaml"
---

# Platform code — Android, iOS, plugin wrappers, dependencies

## Android (`android/`)

- Toolchain: Gradle 9.3.1, AGP 9.1.1, Kotlin Gradle plugin 2.4.21, google-services 4.6.0 — the
  newest combination Flutter 3.47.9's tool knows (Gradle at its tested ceiling, AGP and KGP
  within their lines); Java/Kotlin target 17, builds run on
  JDK 21. Keep `android.builtInKotlin=false` and `android.newDsl=false` (written by Flutter's
  migrator; plugins that apply KGP break on AGP 9 otherwise). Bumping any of them is a toolchain
  upgrade: approval and its own `BUILD` commit.
- Application id `com.github.nautiii.an_ki`; `minSdk`/`targetSdk` come from Flutter; `compileSdk`
  is set to 37 by hand, which flutter_local_notifications 23 requires while Flutter still sets 36:
  back to `flutter.compileSdkVersion` once Flutter reaches 37. Core library desugaring stays on
  (flutter_local_notifications needs it).
- `MainActivity` (a `FlutterFragmentActivity`, which `local_auth` needs) hosts five platform
  channels: `an_ki/messaging_apps` (`MessagingAppsChannel.kt`: the installed messaging apps and a
  text sent to one, read by `MessagingAppsService`, since `share_plus` can't filter its sheet); `an_ki/notification_permission` (`canAskAgain`), what flutter_local_notifications
  doesn't expose, read by `NotificationService` (`reminders.md`); `an_ki/phone_contact`
  (`PhoneContactChannel.kt`: `pickPhone`, `dial`, `sendSms`, `reachesWhatsApp`, `sendWhatsApp`, results through `onActivityResult`),
  read by `PhoneContactService`, because no plugin returns a picked number without
  `READ_CONTACTS` (decision D16); and `an_ki/screen_awake` (`setAwake`: `FLAG_KEEP_SCREEN_ON`),
  read by `ScreenAwakeService`, which counts its holders, for the scanner: the dozen lines beat
  a wakelock package (maintainer's choice, 2026-12-14; iOS has no native side yet); and the event
  channel `an_ki/network_status` (`NetworkStatusChannel.kt`: the default network's validated
  Internet access, pushed on each change), read by `NetworkStatusService` for the Books offline
  banner instead of a billed Firestore probe (maintainer's choice, 2026-12-15; iOS keeps the
  cache-and-probe fallback). Native code
  stays that small: a plugin API that exists wins over a new channel.
- `app/google-services.json` is tracked on purpose (client config, not a secret). A new signing
  key needs its SHA-1 registered in the Firebase console by the maintainer, or Google Sign-In
  fails.
- Release builds are still signed with the debug key (`app/build.gradle.kts`): publishing needs a
  real signing config first. Never commit a keystore or `key.properties`.
- Manifest permissions are user-facing and store-policy-sensitive: add or remove one only with
  approval. Google Play restricts `USE_EXACT_ALARM` to alarm-clock and calendar apps;
  `SCHEDULE_EXACT_ALARM` isn't granted by default on Android 14+. The
  `ScheduledNotificationReceiver` and `ScheduledNotificationBootReceiver` entries are required by
  flutter_local_notifications (reboot, app update).
- Launcher icons and splash resources are generated from the pubspec config
  (`dart run flutter_launcher_icons`, `dart run flutter_native_splash:create`): change the config,
  not the PNGs.

## iOS (`ios/`)

Never built on the current setup: deployment target 12.0 and no Podfile, while Firebase and
image_picker_ios need iOS 15 and flutter_secure_storage iOS 13. The first `flutter build ios`
fixes the target itself: Flutter's migration (`flutter_tools`
`ios_deployment_target_migration.dart`) raises 12.0 to 15.0 and drops `MinimumOSVersion` from
`AppFrameworkInfo.plist`; commit that diff with the build. Keep the Dart code platform-correct;
don't touch `ios/` without a plan to build it.

## Web

No web target (`web/` removed). `lib/core/firebase_options.dart` and
`firebase.json` still describe the Firebase web app until the maintainer reruns flutterfire
(firebase skill, `references/console.md` §5).

## Plugin wrappers (`lib/core/services/`)

- A service is a thin, stateless door to a plugin: no business rule, no policy (*when* to remind
  is a domain rule of the `reminders` feature, `reminder_plan.dart`), no text of its own, no
  feature import. Features map their objects onto `core` value objects
  (`ReminderNotification`, `ImportedBirthday`). Before calling a plugin once per item, check what
  each call costs natively (`reminders.md`: `zonedSchedule` is O(n)).
- `.instance` singletons serve `main()` initialization and provider defaults
  (`notificationServiceProvider`, `biometricServiceProvider`, `firestoreProvider`…), or sit inside
  a plugin wrapper (`share_service.dart`); everything else reads the provider, so tests can
  override it. Keep the `@visibleForTesting` constructors.
- The phone's encrypted storage is `deviceSecureStorage` (`device_secure_storage.dart`), shared
  by the fingerprint token, `DeviceSettings` and the contact links: `resetOnError: false`, since
  the plugin's default erases the value read, even the whole storage, when a Keystore key is
  briefly unavailable, and its options are read per call (one default instance would wipe the
  others). A read error reaches the caller, which decides; none erases, except an explicit sign-in,
  which forgets a fingerprint it can't attribute. Never construct a
  `FlutterSecureStorage()` with default options. Its files stay out of Android backups and
  device transfers (`res/xml/backup_rules.xml`, `data_extraction_rules.xml`, both wired in the
  manifest): the Keystore key never follows, and a restored storage without it can't be read
  again. A storage with its own `storageNamespace` adds its files there (`<namespace>.xml`,
  `FlutterSecureKeyStorage:<namespace>.xml`, `FlutterSecureStorageConfiguration:<namespace>.xml`).
- Unit tests can't prove platform behaviour (permissions, scheduled notifications, biometrics,
  camera): check it on a device (`device-runner`) and say on which one, or that it wasn't.

## Dependencies (`pubspec.yaml`)

- Exact versions only, no `^`. A new package or plugin needs approval and a reason; record it in
  `decisions.md` when it's structural.
- A plugin may need a manifest permission, a higher `minSdk` or iOS version: apply its setup
  steps in the same change.
- After a dependency change: `flutter pub get`, `bash .claude/hooks/verify-index.sh` (format,
  analysis, the full test suite), and a run on a device (`device-runner`) when a plugin changed.
- Upgrades (Flutter, packages, Gradle/AGP/KGP) follow `/deps-upgrade`, which only the maintainer
  starts: asked to upgrade otherwise, suggest the command rather than improvising the procedure.
