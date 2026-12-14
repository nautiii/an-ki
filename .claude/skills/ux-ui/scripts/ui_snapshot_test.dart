// ignore_for_file: avoid_print
//
// UI SNAPSHOTS — outil du skill `ux-ui` (source : .claude/skills/ux-ui/scripts/).
// Rend de vrais écrans avec AppTheme (sombre / clair / texte 200 %), aux
// réglages par défaut du téléphone du mainteneur (Honor Magic7 Pro : 366 × 800
// dp à 560 dpi, barres système d'environ 40 et 22 dp, thème sombre), écrit des
// PNG et imprime un audit : erreurs de layout (fichier:ligne), cibles tactiles,
// libellés pour lecteurs d'écran, contraste de chaque texte et icône (ratio
// WCAG noté sur l'échelle de coolors.co).
//
// 1. mkdir -p build/ui_snapshots/_src && cp .claude/skills/ux-ui/scripts/*.dart build/ui_snapshots/_src/
// 2. Adapter la section SCÈNES (écran, données, interaction).
// 3. flutter test build/ui_snapshots/_src/ui_snapshot_test.dart --dart-define=UI_SNAPSHOT_LABEL=before
// 4. Lire build/ui_snapshots/before/<scène>.png (planche), <scène>.txt (audit)
//    et <scène>.contrast.tsv (chaque texte : couleurs, fond, ratio, note) ;
//    zoom 3,5x, les pixels du téléphone : build/ui_snapshots/before/<scène>/<variante>.png
// build/ est ignoré par git : rien à nettoyer, rien ne fuit dans test/.
//
// Limites : pas d'emoji ; les plugins natifs appelés au build
// doivent être mockés via `prepare` (cf. test/support/platform_mocks.dart et
// test/support/fake_mobile_scanner_platform.dart).

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:an_ki/app/router/app_router.dart';
import 'package:an_ki/core/providers/http_client_provider.dart';
import 'package:an_ki/core/routing/app_routes.dart';
import 'package:an_ki/core/services/network_status_service.dart';
import 'package:an_ki/core/theme/themes.dart';
import 'package:an_ki/features/auth/domain/biometric_lock.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/birthday/data/birthday_repository.dart';
import 'package:an_ki/features/birthday/data/category_repository.dart';
import 'package:an_ki/features/birthday/domain/birth_date.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/birthday/domain/birthday_category.dart';
import 'package:an_ki/features/birthday/providers/birthday_provider.dart';
import 'package:an_ki/features/books/data/bookshelf_repository.dart';
import 'package:an_ki/features/books/domain/release_date.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/user/data/user_repository.dart';
import 'package:an_ki/features/user/domain/user_profile.dart';
import 'package:an_ki/features/user/providers/user_provider.dart';
import 'package:an_ki/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../../test/support/fake_providers.dart';
import '../../../test/support/network_image_mock.dart';

// ═══ SCÈNES — la seule partie à adapter ═════════════════════════════════════
//
// Une scène = un état d'écran. `act` joue une interaction avant la capture
// (ouvrir une sheet, scroller, saisir du texte…). `prepare` installe des mocks
// de plugins. Variantes par défaut : dark (le téléphone tel quel), light,
// dark-text200 ; ajouter UiVariant.compact (360×640) pour traquer les
// débordements.
//
// Recettes (ajouter l'import de l'écran) :
//   onglet      → build: () => const AppAt(AppRoutes.books),  // l'app routée, barre comprise
//                 prepare: () => FakeMobileScannerPlatform.install()   // ../../../test/support/fake_mobile_scanner_platform.dart
//   chargement  → overrides: sampleOverrides(isLoading: true)
//   paramètres  → build: () => const SettingsScreen(),   // features/settings/screens/
//                 prepare: () => FakeBiometricChannels().install()   // ../../../test/support/platform_mocks.dart
//   connexion   → build: () => const AuthChoiceScreen()
//   recherche   → build: () => const AppAt(AppRoutes.search),   // écran plein, sans onglets
//                 act: (t) => t.enterText(find.byType(TextField), 'Lé')
//   scroll      → act: (t) => t.drag(find.byType(Scrollable).first, const Offset(0, -400))

final List<UiScene> scenes = [
  UiScene(
    name: 'home',
    build: () => const AppAt(AppRoutes.birthdays),
    overrides: sampleOverrides(),
  ),
  UiScene(
    name: 'home_empty',
    build: () => const AppAt(AppRoutes.birthdays),
    overrides: sampleOverrides(birthdays: const []),
  ),
  UiScene(
    name: 'birthday_form',
    build: () => const AppAt(AppRoutes.birthdays),
    overrides: sampleOverrides(),
    act: (tester) => tester.tap(find.byIcon(Icons.add_rounded).first),
  ),
];

void main() => runUiSnapshots(scenes);

// ═══ DONNÉES D'EXEMPLE — réalistes, relatives à aujourd'hui ══════════════════

final List<BirthdayCategory> sampleCategories = [
  BirthdayCategory(
    id: 'family',
    name: 'family',
    icon: Icons.family_restroom_rounded.codePoint,
  ),
  BirthdayCategory(
    id: 'friend',
    name: 'friend',
    icon: Icons.favorite_rounded.codePoint,
  ),
  BirthdayCategory(
    id: 'colleague',
    name: 'colleague',
    icon: Icons.work_rounded.codePoint,
  ),
];

/// Anniversaires répartis dans le temps : aujourd'hui, cette semaine, ce mois, plus tard.
List<Birthday> sampleBirthdays() {
  final today = DateUtils.dateOnly(DateTime.now());
  Birthday person(
    String id,
    String name,
    String surname, {
    required int inDays,
    required int turning,
    List<String> categories = const [],
  }) {
    // En jours de calendrier : un changement d'heure décalerait d'un jour.
    final next = DateTime(today.year, today.month, today.day + inDays);
    return Birthday(
      id: id,
      name: name,
      surname: surname,
      date: BirthDate.fromDate(
        DateTime(next.year - turning, next.month, next.day),
      ),
      categories: categories,
    );
  }

  return [
    person(
      '1',
      'Léa',
      'Martin',
      inDays: 0,
      turning: 29,
      categories: ['friend'],
    ),
    person(
      '2',
      'Hugo',
      'Bernard',
      inDays: 3,
      turning: 34,
      categories: ['colleague'],
    ),
    person(
      '3',
      'Chloé',
      'Dubois',
      inDays: 12,
      turning: 8,
      categories: ['family'],
    ),
    person(
      '4',
      'Louis',
      'Petit',
      inDays: 45,
      turning: 61,
      categories: ['family'],
    ),
    person(
      '5',
      'Inès',
      'Moreau',
      inDays: 130,
      turning: 25,
      categories: ['friend', 'colleague'],
    ),
    person('6', 'Gabriel', 'Laurent', inDays: 280, turning: 42),
  ];
}

/// Étagère d'exemple : six séries (trous, prochain tome daté au jour, au mois,
/// paru, inconnu, séries closes), plus deux tomes « à classer ».
({List<Series> series, List<Volume> volumes}) sampleShelf() {
  final added = DateTime(2026);
  final checked = DateTime.now().subtract(const Duration(days: 2));
  final nextYear = DateTime.now().year + 1;
  final volumes = <Volume>[];
  Series series(
    String id,
    String name, {
    required int last,
    List<int> missing = const [],
    bool complete = false,
    NextVolumeInfo? next,
  }) {
    for (var n = 1; n <= last; n++) {
      if (missing.contains(n)) continue;
      volumes.add(
        Volume(
          id: '$id-$n',
          seriesId: id,
          number: n,
          isbn: '978274931${(1000 + n).toString().substring(1)}$n',
          title: '$name $n',
          authors: const ['Auteur'],
          publisher: 'Éditeur',
          publishedDate: '2013-06-28',
          lookup: LookupState.found,
          addedAt: added.add(Duration(days: n)),
        ),
      );
    }
    return Series(
      id: id,
      name: name,
      keys: [id],
      complete: complete,
      next: next,
    );
  }

  final all = [
    series(
      'one-piece',
      'One Piece',
      last: 108,
      missing: [13, 14],
      next: NextVolumeInfo(
        number: 109,
        status: ReleaseStatus.announced,
        date: ReleaseDate(year: DateTime.now().year, month: 12, day: 3),
        source: ReleaseSource.googleBooks,
        checkedAt: checked,
      ),
    ),
    series(
      'blacksad',
      'Blacksad',
      last: 6,
      next: NextVolumeInfo(
        number: 7,
        status: ReleaseStatus.released,
        source: ReleaseSource.bnf,
        checkedAt: checked,
      ),
    ),
    series('spy', 'Spy x Family', last: 12),
    series(
      'asterix',
      'Astérix',
      last: 40,
      next: NextVolumeInfo(
        number: 41,
        status: ReleaseStatus.announced,
        date: ReleaseDate(year: nextYear, month: 10),
        source: ReleaseSource.user,
        checkedAt: checked,
      ),
    ),
    series('snk', "L'Attaque des Titans", last: 34, complete: true),
    series(
      'fma',
      'Fullmetal Alchemist',
      last: 27,
      missing: [20],
      complete: true,
    ),
  ];
  volumes
    ..add(
      Volume(
        id: '9782070612758',
        isbn: '9782070612758',
        title: 'Le Petit Prince',
        authors: const ['Antoine de Saint-Exupéry'],
        publishedDate: '2007',
        lookup: LookupState.found,
        addedAt: DateTime(2026, 11, 2),
      ),
    )
    ..add(
      Volume(
        id: '9782344001943',
        isbn: '9782344001943',
        title: '',
        authors: const [],
        lookup: LookupState.pending,
        addedAt: DateTime(2026, 11, 3),
      ),
    );
  return (series: all, volumes: volumes);
}

/// Overrides Riverpod complets : utilisateur connecté, catégories, anniversaires,
/// et ses choix de modules ([modules] : `{'books': true}` pour la barre et
/// l'onglet Livres ; sans choix, Anniversaires seul, sans barre). L'étagère :
/// [series] et [volumes] (vide par défaut, `sampleShelf()` pour l'exemple),
/// [offline] pour le bandeau hors ligne (le téléphone sans Internet : tout de
/// suite).
List<Override> sampleOverrides({
  List<Birthday>? birthdays,
  bool isLoading = false,
  List<BirthdayCategory>? categories,
  Map<String, bool> modules = const {},
  List<Series>? series,
  List<Volume>? volumes,
  bool offline = false,
}) {
  final cats = categories ?? sampleCategories;
  return [
    authAccessProvider.overrideWithValue(AuthAccess.granted),
    currentUidProvider.overrideWithValue('fake-uid'),
    // Compte permanent : sans ça, la salutation lit la vraie session Firebase.
    isGuestProvider.overrideWithValue(false),
    // Aucun catalogue de livres n'est appelé : chaque requête répond 404,
    // les catalogues sont indisponibles et les tomes en attente le restent.
    httpClientProvider.overrideWithValue(
      MockClient((_) async => http.Response('', 404)),
    ),
    userProfileProvider.overrideWithValue(
      AsyncData(
        UserProfile(
          id: 'fake-uid',
          name: 'Camille',
          surname: 'Durand',
          pseudo: 'Camille',
          locale: 'fr',
          moduleChoices: modules,
        ),
      ),
    ),
    birthdaysProvider.overrideWithValue(
      isLoading
          ? const AsyncLoading()
          : AsyncData(birthdays ?? sampleBirthdays()),
    ),
    categoryRepositoryProvider.overrideWithValue(
      RecordingCategoryRepository(cats),
    ),
    userRepositoryProvider.overrideWithValue(FakeUserRepository()),
    birthdayRepositoryProvider.overrideWithValue(FakeBirthdayRepository()),
    bookshelfRepositoryProvider.overrideWithValue(
      RecordingBookshelfRepository(
        series: series ?? const [],
        volumes: volumes ?? const [],
      )..offline = offline,
    ),
    // Le téléphone, comme Android le dit : chaque écoute reçoit son état.
    networkStatusServiceProvider.overrideWithValue(
      FakeNetworkStatusService(
        Stream<bool>.multi((listener) => listener.add(!offline)),
      ),
    ),
  ];
}

// ═══ MOTEUR — inutile de modifier en dessous ══════════════════════════════════

/// L'app routée (onglets, barre du bas), ouverte sur [location] ; l'accès est
/// accordé par [sampleOverrides].
class AppAt extends ConsumerStatefulWidget {
  const AppAt(this.location, {super.key});

  final String location;

  @override
  ConsumerState<AppAt> createState() => _AppAtState();
}

class _AppAtState extends ConsumerState<AppAt> {
  @override
  void initState() {
    super.initState();
    ref.read(appRouterProvider).go(widget.location);
  }

  @override
  Widget build(BuildContext context) =>
      Router.withConfig(config: ref.watch(appRouterProvider));
}

/// Un état d'écran à capturer.
class UiScene {
  const UiScene({
    required this.name,
    required this.build,
    this.overrides = const [],
    this.prepare,
    this.act,
    this.variants = const [
      UiVariant.dark,
      UiVariant.light,
      UiVariant.darkLargeText,
    ],
    // L'écran du téléphone : 1280 × 2800 px à 560 dpi.
    this.size = const Size(1280 / _dpr, 2800 / _dpr),
    this.locale = const Locale('fr'),
  });

  final String name;
  final Widget Function() build;
  final List<Override> overrides;
  final void Function()? prepare;
  final Future<void> Function(WidgetTester tester)? act;
  final List<UiVariant> variants;
  final Size size;
  final Locale locale;
}

/// Une variante de rendu : thème × échelle de texte × taille d'écran ; sombre
/// par défaut, comme le téléphone (une variante de prototype aussi, sauf
/// `brightness: Brightness.light`).
class UiVariant {
  const UiVariant(
    this.label, {
    this.brightness = Brightness.dark,
    this.textScale = 1.0,
    this.size,
    this.auditContrast = true,
    this.auditTargets = false,
  });

  final String label;
  final Brightness brightness;
  final double textScale;
  final Size? size;
  final bool auditContrast;
  final bool auditTargets;

  static const dark = UiVariant('dark', auditTargets: true);
  static const light = UiVariant('light', brightness: Brightness.light);
  static const largeText = UiVariant(
    'light-text200',
    brightness: Brightness.light,
    textScale: 2.0,
    auditContrast: false,
  );
  static const darkLargeText = UiVariant(
    'dark-text200',
    textScale: 2.0,
    auditContrast: false,
  );
  static const compact = UiVariant(
    'compact-360x640',
    size: Size(360, 640),
    textScale: 1.3,
    auditContrast: false,
  );
}

const String _label = String.fromEnvironment(
  'UI_SNAPSHOT_LABEL',
  defaultValue: 'current',
);
// La densité du téléphone (560 dpi) : mêmes arrondis au pixel que sur l'appareil.
const double _dpr = 3.5;

// Barre d'état (poinçon de la caméra, 141 px mesurés ≈ 40 dp) et barre de
// navigation gestuelle (≈ 22 dp, déduit de la barre d'onglets, 6 px plus bas que
// sur l'émulateur et ses 24 dp), d'après les captures du téléphone du
// 2026-12-06 (vérifie SafeArea).
const FakeViewPadding _systemBars = FakeViewPadding(
  top: 40 * _dpr,
  bottom: 22 * _dpr,
);

void runUiSnapshots(List<UiScene> scenes) {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await _loadFonts();
  });

  for (final scene in scenes) {
    testWidgets('ui snapshot · ${scene.name}', (tester) async {
      final semantics = tester.ensureSemantics();
      final report = <String>[];
      final contrasts = <String>[];
      final shots = <(UiVariant, ui.Image)>[];
      final errors = <FlutterErrorDetails>[];
      final originalOnError = FlutterError.onError;
      // Les erreurs de rendu sont collectées pour le rapport au lieu de faire échouer la capture.
      FlutterError.onError = errors.add;
      // En test, Flutter dessine les ombres Material comme un contour noir :
      // on les rend réalistes le temps de la capture, puis on restaure.
      final disableShadows = debugDisableShadows;
      debugDisableShadows = false;
      try {
        scene.prepare?.call();
        await mockNetworkImages(() async {
          for (final variant in scene.variants) {
            final image = await _shoot(
              tester,
              scene,
              variant,
              report,
              contrasts,
              errors,
            );
            shots.add((variant, image));
          }
        });
      } finally {
        FlutterError.onError = originalOnError;
        debugDisableShadows = disableShadows;
      }

      final sheet = await _write(tester, scene, shots, report, contrasts);
      semantics.dispose();
      print(
        [
          '',
          '── ${scene.name} → $sheet',
          if (!report.any(_isProblem)) '   ✓ aucun problème détecté',
          ...report,
        ].join('\n'),
      );
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}

Future<ui.Image> _shoot(
  WidgetTester tester,
  UiScene scene,
  UiVariant variant,
  List<String> report,
  List<String> contrasts,
  List<FlutterErrorDetails> errors,
) async {
  final size = variant.size ?? scene.size;
  tester.view
    ..physicalSize = size * _dpr
    ..devicePixelRatio = _dpr
    ..padding = _systemBars
    ..viewPadding = _systemBars;
  tester.platformDispatcher.platformBrightnessTestValue = variant.brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);

  errors.clear();
  final boundary = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: ProviderScope(
        key: UniqueKey(),
        overrides: scene.overrides,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: variant.brightness == Brightness.dark
              ? ThemeMode.dark
              : ThemeMode.light,
          locale: scene.locale,
          // gen-l10n de Flutter 3.47.9 ne connaît pas material_ui : les traductions
          // Material viennent de material_ui. Revenir à
          // AppLocalizations.localizationsDelegates avec Flutter 3.50.
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(variant.textScale)),
            child: child!,
          ),
          home: scene.build(),
        ),
      ),
    ),
  );
  await _settle(tester);
  if (scene.act != null) {
    await scene.act!(tester);
    await _settle(tester);
  }
  await _decodeImages(tester);

  _reportErrors(variant, errors, report);
  if (variant.auditTargets) {
    await _audit(
      tester,
      variant,
      'cibles tactiles < 48dp',
      androidTapTargetGuideline,
      report,
    );
    await _audit(
      tester,
      variant,
      'éléments tactiles sans libellé',
      labeledTapTargetGuideline,
      report,
    );
  }

  final image = (await tester.runAsync(
    () =>
        (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary)
            .toImage(pixelRatio: _dpr),
  ))!;
  if (variant.auditContrast) {
    await _surveyContrast(tester, variant, image, report, contrasts);
  }
  return image;
}

// Fige les animations : settle borné, puis instant fixe si animation infinie (spinner).
Future<void> _settle(WidgetTester tester) async {
  try {
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
  } on FlutterError {
    await tester.pump(const Duration(milliseconds: 600));
  }
}

// Les images (assets, base64, réseau mocké) ne se décodent qu'en vrai async.
Future<void> _decodeImages(WidgetTester tester) async {
  final pending = <(ImageProvider, Element)>[
    for (final element in find.byType(Image).evaluate())
      ((element.widget as Image).image, element),
    for (final element in find.byType(DecoratedBox).evaluate())
      if ((element.widget as DecoratedBox).decoration case BoxDecoration(
        image: DecorationImage(:final image),
      ))
        (image, element),
  ];
  if (pending.isEmpty) return;
  await tester.runAsync(() async {
    for (final (provider, element) in pending) {
      await precacheImage(provider, element);
    }
  });
  await tester.pump();
}

// Une ligne par erreur distincte : message + emplacement dans lib/.
void _reportErrors(
  UiVariant variant,
  List<FlutterErrorDetails> errors,
  List<String> report,
) {
  final seen = <String>{};
  for (final details in errors) {
    final message = _firstLine(details.exceptionAsString());
    final where = RegExp(r'(lib/[\w/]+\.dart):(\d+)')
        .firstMatch(details.toString());
    final line = where == null ? message : '$message — ${where[1]}:${where[2]}';
    if (seen.add(line)) report.add('   ✗ [${variant.label}] $line');
  }
  errors.clear();
}

Future<void> _audit(
  WidgetTester tester,
  UiVariant variant,
  String name,
  AccessibilityGuideline guideline,
  List<String> report,
) async {
  final evaluation = await guideline.evaluate(tester);
  if (evaluation.passed) return;
  // Le verdict suit le nœud sur la même ligne (« ): expected… ») ou la suivante.
  final lines = (evaluation.reason ?? '')
      .split('\n')
      .map((l) => l.trim())
      .toList();
  final issues = <String>[];
  for (var i = 0; i < lines.length; i++) {
    if (!lines[i].startsWith('SemanticsNode')) continue;
    final split = lines[i].lastIndexOf('): ');
    final verdict = split >= 0
        ? lines[i].substring(split + 3)
        : (i + 1 < lines.length ? lines[i + 1] : '');
    try {
      issues.add(_compactNode(lines[i], verdict));
    } on Object {
      // Format inattendu : le verdict brut reste plus utile qu'un crash.
      issues.add(verdict);
    }
  }
  report.add('   ✗ [${variant.label}] $name (${issues.length})');
  _addDetails(report, issues, 6);
}

// Les premières lignes de détail, puis le compte de celles qui restent.
void _addDetails(List<String> report, List<String> lines, int max) {
  report.addAll(lines.take(max).map((l) => '       · $l'));
  if (lines.length > max) report.add('       · … +${lines.length - max}');
}

// Une ligne de problème (✗), par opposition aux notes (·).
bool _isProblem(String line) => line.trimLeft().startsWith('✗');

// Nœud sémantique + verdict → « @(x,y) l×h "libellé" — problème ».
String _compactNode(String node, String verdict) {
  int n(String? v) => double.parse(v!).round();
  const number = r'(-?\d+(?:\.\d+)?)';
  final rect = RegExp('Rect\\.fromLTRB\\($number, $number, $number, $number\\)')
      .firstMatch(node);
  final label = RegExp(r'label: "([^"]*)"').firstMatch(node)?[1];
  final where = rect == null
      ? ''
      : '@(${n(rect[1])},${n(rect[2])}) '
            '${n(rect[3]) - n(rect[1])}×${n(rect[4]) - n(rect[2])} ';
  final target = RegExp('but found Size\\($number, $number\\)')
      .firstMatch(verdict);
  final problem = switch (verdict) {
    _ when target != null => 'cible ${n(target[1])}×${n(target[2])} < 48×48',
    _ when verdict.contains('semantic label') =>
      'aucun libellé lu par TalkBack',
    _ => verdict,
  };
  return '$where${label == null ? '' : '"$label" '}— $problem';
}

// ═══ CONTRASTE ═════════════════════════════════════════════════════════════
//
// Chaque texte et chaque icône visibles : la couleur vient du style (opacité
// des ancêtres comprise), le fond de la capture, le ratio WCAG est noté sur
// l'échelle de coolors.co. Écartés : ce qui est couvert (feuille, dialogue,
// barre), hors de sa zone de défilement ou désactivé (opacité ≤ 40 %, hors
// exigence WCAG).

/// Le contraste d'un texte (ou d'une icône) sur son fond.
class _Contrast {
  const _Contrast({
    required this.text,
    required this.color,
    required this.alpha,
    required this.background,
    required this.ratio,
    required this.size,
    required this.large,
    required this.icon,
    required this.at,
  });

  final String text;
  final Color color;
  final double alpha;
  final Color background;
  final double ratio;
  final double size;
  final bool large;
  final bool icon;
  final Offset at;

  // WCAG AA : 4,5:1, ou 3:1 pour un grand texte et une icône (1.4.3, 1.4.11).
  double get minimum => large || icon ? 3 : 4.5;

  // Le ratio tronqué au centième : affiché, il ne surestime jamais la note, et
  // la note suit ce qui est affiché (3,00 est « Very poor » sur le site).
  double get shown => (ratio * 100).floor() / 100;

  String get grade => _coolors(shown);

  String get kind => icon ? 'icône' : (large ? 'grand' : '${size.round()}px');

  String get opacity => alpha < 0.995 ? '@${(alpha * 100).round()}%' : '';

  String get where => '@(${at.dx.round()},${at.dy.round()})';

  String get line =>
      '${shown.toStringAsFixed(2)} $grade · $kind "$text" '
      '${_hex(color)}$opacity sur ${_hex(background)} $where';

  String row(String variant) => [
    variant,
    shown.toStringAsFixed(2),
    grade,
    if (minimum == 3) '3' else '4.5',
    kind,
    text,
    _hex(color),
    opacity,
    _hex(background),
    where,
  ].join('\t');
}

const _contrastHeader =
    'variante\tratio\tcoolors\tminimum AA\ttype\ttexte\tcouleur\topacité\t'
    'fond\tposition';

const _grades = ['Very poor', 'Poor', 'Good', 'Very good', 'Super'];

// L'échelle de coolors.co/contrast-checker, relevée sur le site (3,00 y est
// « Very poor »).
String _coolors(double ratio) => switch (ratio) {
  >= 12 => 'Super',
  >= 7 => 'Very good',
  >= 4.5 => 'Good',
  > 3 => 'Poor',
  _ => 'Very poor',
};

Future<void> _surveyContrast(
  WidgetTester tester,
  UiVariant variant,
  ui.Image image,
  List<String> report,
  List<String> rows,
) async {
  final pixels = (await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
  ))!;
  final screen = Offset.zero & Size(image.width / _dpr, image.height / _dpr);
  final measures = <_Contrast>[];
  final seen = <String>{};
  // Écartés mais visibles : couverts (compte), et trop pâles pour être lus
  // (nommés : un texte pâle qui n'est pas désactivé est un vrai défaut).
  var covered = 0;
  final pale = <String>{};
  for (final object in tester.allRenderObjects) {
    final InlineSpan? span;
    final TextScaler scaler;
    var obscured = false;
    if (object is RenderParagraph) {
      span = object.text;
      scaler = object.textScaler;
    } else if (object is RenderEditable) {
      span = object.text;
      scaler = object.textScaler;
      obscured = object.obscureText;
    } else {
      continue;
    }
    final box = object as RenderBox;
    if (span == null || !box.attached || !box.hasSize) continue;
    final transform = box.getTransformTo(null);
    final whole = MatrixUtils.transformRect(transform, Offset.zero & box.size);
    final visible = _visibleRect(box, whole).intersect(screen);
    // Une ligne presque entièrement hors champ (bord de liste) ne se lit pas.
    if (visible.width < 1 || visible.height < math.max(1, whole.height / 2)) {
      continue;
    }
    if (!_onTop(tester, box, visible.center)) {
      covered++;
      continue;
    }
    final opacity = _opacity(box);
    // Mise à l'échelle du rendu (FittedBox, libellé flottant réduit), lue sur
    // la hauteur : getMaxScaleOnAxis compterait l'axe z, toujours à 1.
    final scale = box.size.height > 0 ? whole.height / box.size.height : 1.0;
    Color? background;
    var sampled = false;
    for (final (text, style) in _runs(span)) {
      // Un texte en dégradé (shader) n'a pas de couleur unique à mesurer.
      if (style.foreground?.shader != null) continue;
      final color = style.color ?? style.foreground?.color;
      if (color == null) continue;
      final runes = text.runes;
      final icon =
          style.fontFamily == 'MaterialIcons' ||
          (runes.length == 1 && _isPrivateUse(runes.first));
      final shown = icon
          ? 'U+${runes.first.toRadixString(16)}'
          : obscured
          ? '•••'
          : text.replaceAll(RegExp(r'\s+'), ' ');
      final label = shown.characters.length > 34
          ? '${shown.characters.take(33)}…'
          : shown;
      final alpha = color.a * opacity;
      if (alpha <= 0.4) {
        pale.add(label);
        continue;
      }
      if (!sampled) {
        background = _background(pixels, image.width, image.height, visible);
        sampled = true;
      }
      // Rien de peint sous le texte (prototype sans Scaffold) : pas de fond.
      if (background == null) continue;
      final ratio = _ratio(
        Color.alphaBlend(color.withValues(alpha: alpha), background),
        background,
      );
      final size = scaler.scale(style.fontSize ?? 14) * scale;
      final bold = (style.fontWeight ?? FontWeight.w400).value >= 700;
      final measure = _Contrast(
        text: label,
        color: color,
        alpha: alpha,
        background: background,
        ratio: ratio,
        size: size,
        large: size >= 24 || (size >= 18.66 && bold),
        icon: icon,
        at: visible.topLeft,
      );
      if (seen.add('${measure.text}|${measure.shown}')) measures.add(measure);
    }
  }
  measures.sort((a, b) => a.ratio.compareTo(b.ratio));
  rows.addAll(measures.map((m) => m.row(variant.label)));

  final failing = measures.where((m) => m.ratio < m.minimum).toList();
  if (failing.isNotEmpty) {
    report.add('   ✗ [${variant.label}] contraste sous AA (${failing.length})');
    _addDetails(report, [for (final m in failing) m.line], 6);
  }
  final skipped = [
    if (covered > 0) '$covered couvert${covered > 1 ? 's' : ''}',
    if (pale.isNotEmpty)
      '${pale.length} pâle${pale.length > 1 ? 's' : ''}'
          ' (≤ 40 %, désactivé${pale.length > 1 ? 's' : ''} ?) : '
          '${pale.take(4).map((t) => '"$t"').join(', ')}'
          '${pale.length > 4 ? '…' : ''}',
  ];
  final aside = skipped.isEmpty ? '' : ' · écartés : ${skipped.join(' · ')}';
  if (measures.isEmpty) {
    report.add('   · [${variant.label}] contraste : aucun texte visible$aside');
    return;
  }
  final counts = <String, int>{};
  for (final m in measures) {
    counts.update(m.grade, (n) => n + 1, ifAbsent: () => 1);
  }
  final spread = [
    for (final grade in _grades.reversed)
      if (counts[grade] case final n?) '$n $grade',
  ].join(' · ');
  report.add(
    '   · [${variant.label}] contraste (Coolors) : '
    '${measures.length} textes et icônes — $spread'
    ' · mini ${measures.first.shown.toStringAsFixed(2)}$aside',
  );
  // Au-dessus d'AA mais sous « Very good » : les marges les plus minces.
  _addDetails(report, [
    for (final m in measures)
      if (m.ratio >= m.minimum && m.ratio < 7) m.line,
  ], 4);
}

// Un glyphe d'une zone à usage privé : une police d'icônes (Cupertino, une
// police ajoutée plus tard), pas du texte.
bool _isPrivateUse(int rune) =>
    (rune >= 0xE000 && rune <= 0xF8FF) || rune >= 0xF0000;

// Les morceaux de texte d'un paragraphe, chacun avec son style effectif (un
// enfant hérite du style de son parent).
List<(String, TextStyle)> _runs(InlineSpan root) {
  final runs = <(String, TextStyle)>[];
  void walk(InlineSpan span, TextStyle inherited) {
    if (span is! TextSpan) return;
    final style = inherited.merge(span.style);
    final text = span.text?.trim() ?? '';
    if (text.isNotEmpty) runs.add((text, style));
    for (final child in span.children ?? const <InlineSpan>[]) {
      walk(child, style);
    }
  }

  walk(root, const TextStyle());
  return runs;
}

// La partie visible d'une boîte, en coordonnées globales : les découpes de ses
// ancêtres (zone de défilement, clip) retranchées ; vide si un ancêtre ne la
// peint pas (Offstage, onglet caché d'un IndexedStack).
Rect _visibleRect(RenderBox box, Rect whole) {
  var visible = whole;
  RenderObject child = box;
  for (var parent = box.parent; parent != null; parent = parent.parent) {
    if (!parent.paintsChild(child)) return Rect.zero;
    final clip = parent.describeApproximatePaintClip(child);
    if (clip != null) {
      visible = visible.intersect(
        MatrixUtils.transformRect(parent.getTransformTo(null), clip),
      );
    }
    child = parent;
  }
  return visible;
}

// Vrai si rien ne couvre le texte en ce point : le premier RenderObject touché
// est le texte, un de ses enfants, ou un ancêtre quand le texte lui-même ignore
// les touchers (un TextSpan touché n'est pas un RenderObject). La zone de
// saisie d'un champ, transparente, laisse voir le libellé et l'indice posés
// dessous : on la traverse, elle et ses ancêtres.
bool _onTop(WidgetTester tester, RenderObject text, Offset point) {
  final path = [
    ...tester
        .hitTestOnBinding(point)
        .path
        .map((entry) => entry.target)
        .whereType<RenderObject>(),
  ];
  bool within(RenderObject? node, RenderObject ancestor) {
    for (; node != null; node = node.parent) {
      if (identical(node, ancestor)) return true;
    }
    return false;
  }

  final field = path.firstOrNull is RenderEditable ? path.first : null;
  for (final node in path) {
    if (within(node, text) || within(text, node)) return true;
    if (field == null || !within(field, node)) return false;
  }
  return false;
}

// Opacité cumulée des ancêtres (Opacity, AnimatedOpacity, FadeTransition).
double _opacity(RenderObject object) {
  var product = 1.0;
  for (var node = object.parent; node != null; node = node.parent) {
    if (node is RenderOpacity) product *= node.opacity;
    if (node is RenderSliverOpacity) product *= node.opacity;
    if (node is RenderAnimatedOpacityMixin<RenderObject>) {
      product *= node.opacity.value;
    }
  }
  return product;
}

// Le fond d'un texte : la couleur dominante sur le pourtour de sa boîte (1 dp
// de large), là où les glyphes ne vont presque jamais, alors qu'un grand
// chiffre ou une icône remplissent l'intérieur. Moyenne exacte des pixels de la
// classe dominante (64 niveaux par canal) ; les pixels transparents (rien de
// peint) ne comptent pas, et null si l'anneau n'a qu'eux.
Color? _background(ByteData pixels, int width, int height, Rect box) {
  final left = (box.left * _dpr).floor().clamp(0, width - 1);
  final top = (box.top * _dpr).floor().clamp(0, height - 1);
  final right = (box.right * _dpr).ceil().clamp(left + 1, width);
  final bottom = (box.bottom * _dpr).ceil().clamp(top + 1, height);
  final ring = _dpr.round();
  final offsets = [
    for (var y = top; y < bottom; y++)
      if (y < top + ring || y >= bottom - ring)
        for (var x = left; x < right; x++) (y * width + x) * 4
      else ...[
        for (var x = left; x < math.min(left + ring, right); x++)
          (y * width + x) * 4,
        for (var x = math.max(right - ring, left); x < right; x++)
          (y * width + x) * 4,
      ],
  ].where((i) => pixels.getUint8(i + 3) > 0).toList();
  if (offsets.isEmpty) return null;
  int bucket(int i) =>
      (pixels.getUint8(i) >> 2) << 12 |
      (pixels.getUint8(i + 1) >> 2) << 6 |
      pixels.getUint8(i + 2) >> 2;
  final counts = <int, int>{};
  for (final i in offsets) {
    counts.update(bucket(i), (n) => n + 1, ifAbsent: () => 1);
  }
  final mode = counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  var red = 0, green = 0, blue = 0, n = 0;
  for (final i in offsets) {
    if (bucket(i) != mode) continue;
    red += pixels.getUint8(i);
    green += pixels.getUint8(i + 1);
    blue += pixels.getUint8(i + 2);
    n++;
  }
  return Color.fromARGB(
    255,
    (red / n).round(),
    (green / n).round(),
    (blue / n).round(),
  );
}

// Ratio de contraste WCAG 2.
double _ratio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

Future<String> _write(
  WidgetTester tester,
  UiScene scene,
  List<(UiVariant, ui.Image)> shots,
  List<String> report,
  List<String> contrasts,
) async {
  const root = 'build/ui_snapshots/$_label';
  final sheetPath = '$root/${scene.name}.png';
  await tester.runAsync(() async {
    await Directory('$root/${scene.name}').create(recursive: true);
    for (final (variant, image) in shots) {
      await File('$root/${scene.name}/${variant.label}.png')
          .writeAsBytes(await _png(image));
    }
    await File(sheetPath).writeAsBytes(await _png(await _contactSheet(shots)));
    await File(
      '$root/${scene.name}.txt',
    ).writeAsString([if (!report.any(_isProblem)) 'OK', ...report].join('\n'));
    final table = File('$root/${scene.name}.contrast.tsv');
    if (contrasts.isEmpty) {
      // Pas de relevé : une table d'un passage précédent tromperait.
      if (table.existsSync()) await table.delete();
    } else {
      await table.writeAsString([_contrastHeader, ...contrasts].join('\n'));
    }
  });
  return File(sheetPath).absolute.path;
}

// Planche contact à l'échelle 1x : variantes côte à côte, libellées.
Future<ui.Image> _contactSheet(List<(UiVariant, ui.Image)> shots) {
  const gap = 16.0;
  const header = 32.0;
  final sizes = [
    for (final (_, image) in shots)
      Size(image.width / _dpr, image.height / _dpr),
  ];
  final width = sizes.fold<double>(gap, (w, s) => w + s.width + gap);
  final height = header + sizes.map((s) => s.height).reduce(math.max) + gap;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(const Color(0xFF3C4043), BlendMode.src);
  var x = gap;
  for (var i = 0; i < shots.length; i++) {
    final (variant, image) = shots[i];
    final paragraph =
        (ui.ParagraphBuilder(
                ui.ParagraphStyle(fontFamily: 'Roboto', fontSize: 14),
              )
              ..pushStyle(ui.TextStyle(color: const Color(0xFFFFFFFF)))
              ..addText(variant.label))
            .build()
          ..layout(ui.ParagraphConstraints(width: sizes[i].width));
    canvas
      ..drawParagraph(paragraph, Offset(x, 8))
      ..drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        Offset(x, header) & sizes[i],
        Paint()..filterQuality = FilterQuality.medium,
      );
    x += sizes[i].width + gap;
  }
  return recorder.endRecording().toImage(width.ceil(), height.ceil());
}

Future<List<int>> _png(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
        .asUint8List();

String _firstLine(String text) => text
    .split('\n')
    .map((l) => l.trim())
    .firstWhere((l) => l.isNotEmpty, orElse: () => text);

// En test, toute police inconnue s'affiche en carrés (police « FlutterTest »).
// 1) on charge les polices déclarées dans le pubspec (dont MaterialIcons) ;
// 2) pour chaque famille du thème non déclarée (aucune tant qu'Outfit est
//    embarquée), on enregistre Roboto du SDK à la graisse la plus proche.
Future<void> _loadFonts() async {
  final declared = <String>{};
  final manifest = jsonDecode(
    await rootBundle.loadString('FontManifest.json'),
  ) as List<Object?>;
  for (final entry in manifest.cast<Map<String, Object?>>()) {
    final family = entry['family']! as String;
    final loader = FontLoader(family);
    for (final font
        in (entry['fonts']! as List<Object?>).cast<Map<String, Object?>>()) {
      loader.addFont(rootBundle.load(font['asset']! as String));
    }
    await loader.load();
    declared.add(family);
  }

  final sdkFonts = _materialFontsDir();
  if (sdkFonts == null) {
    print(
      'ui snapshot: polices du SDK introuvables, le texte restera illisible.',
    );
    return;
  }
  Future<ByteData> roboto(FontWeight weight) async {
    final file = switch (weight.value) {
      <= 200 => 'roboto-thin.ttf',
      300 => 'roboto-light.ttf',
      400 => 'roboto-regular.ttf',
      500 => 'roboto-medium.ttf',
      600 || 700 => 'roboto-bold.ttf',
      _ => 'roboto-black.ttf',
    };
    return ByteData.sublistView(
      await File('${sdkFonts.path}/$file').readAsBytes(),
    );
  }

  final standIns = <String, Set<FontWeight>>{
    'Roboto': {...FontWeight.values},
  };
  for (final theme in [AppTheme.light, AppTheme.dark]) {
    final t = theme.textTheme;
    for (final style in [
      t.displayLarge,
      t.displayMedium,
      t.displaySmall,
      t.headlineLarge,
      t.headlineMedium,
      t.headlineSmall,
      t.titleLarge,
      t.titleMedium,
      t.titleSmall,
      t.bodyLarge,
      t.bodyMedium,
      t.bodySmall,
      t.labelLarge,
      t.labelMedium,
      t.labelSmall,
      theme.appBarTheme.titleTextStyle,
    ]) {
      final family = style?.fontFamily;
      if (family == null || declared.contains(family)) continue;
      (standIns[family] ??= {}).add(style!.fontWeight ?? FontWeight.w400);
    }
  }
  for (final MapEntry(key: family, value: weights) in standIns.entries) {
    if (declared.contains(family)) continue;
    final loader = FontLoader(family);
    for (final weight in weights) {
      loader.addFont(roboto(weight));
    }
    await loader.load();
  }
}

Directory? _materialFontsDir() {
  final root = Platform.environment['FLUTTER_ROOT'];
  final candidates = [
    if (root != null) '$root/bin/cache/artifacts/material_fonts',
    // flutter_tester vit dans <flutter>/bin/cache/artifacts/engine/<plateforme>/.
    '${File(Platform.resolvedExecutable).parent.parent.parent.path}/material_fonts',
  ];
  for (final path in candidates) {
    if (Directory(path).existsSync()) return Directory(path);
  }
  return null;
}
