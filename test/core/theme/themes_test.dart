import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:an_ki/core/theme/anki_colors.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/core/theme/themes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

List<TextStyle?> _allStyles(TextTheme t) => [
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
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundles every Outfit weight the theme uses', () async {
    final manifest = jsonDecode(
      await rootBundle.loadString('FontManifest.json'),
    ) as List<Object?>;
    final outfit = manifest.cast<Map<String, Object?>>().singleWhere(
      (family) => family['family'] == 'Outfit',
    );
    final weights = {
      for (final font
          in (outfit['fonts']! as List<Object?>).cast<Map<String, Object?>>())
        font['asset']! as String: (font['weight'] as int?) ?? 400,
    };

    expect(weights, {
      'lib/assets/fonts/Outfit-Regular.ttf': 400,
      'lib/assets/fonts/Outfit-Medium.ttf': 500,
      'lib/assets/fonts/Outfit-SemiBold.ttf': 600,
      'lib/assets/fonts/Outfit-Bold.ttf': 700,
      'lib/assets/fonts/Outfit-ExtraBold.ttf': 800,
    });
  });

  test('paints the night and gold palette, ink by night, cloud by day', () {
    final day = AppTheme.light.colorScheme;
    final night = AppTheme.dark.colorScheme;

    expect(AppTheme.seedColor, AnKiColors.nightSeed);
    expect(night.primary, AnKiColors.gold);
    expect(night.onPrimary, AnKiColors.nightInk);
    expect(night.surface, const Color(0xFF070B14));
    expect(night.surfaceContainerLow, const Color(0xFF12151E));
    expect(night.surfaceContainerHigh, const Color(0xFF242831));
    expect(night.onSurface, const Color(0xFFE4E8F8));
    expect(night.onSurfaceVariant, const Color(0xFFC2CCE9));
    expect(night.secondaryContainer, const Color(0xFF2A3B6F));
    expect(night.tertiaryContainer, const Color(0xFF08406A));
    expect(night.error, const Color(0xFFFF7D58));
    // Le jour, `primary` est la nuit : l'or ne se lit pas en texte sur le
    // clair (1,6:1), il reste l'aplat de l'action.
    expect(day.primary, AnKiColors.navy);
    expect(day.onPrimary, Colors.white);
    expect(day.surface, const Color(0xFFFAF8FF));
    expect(day.surfaceContainerLow, const Color(0xFFF1F3FF));
    expect(day.surfaceContainerHigh, const Color(0xFFE1E8FF));
    expect(day.onSurface, const Color(0xFF111B31));
    expect(day.onSecondaryContainer, const Color(0xFF18285C));
    expect(day.onTertiaryContainer, const Color(0xFF002E51));
    expect(day.error, const Color(0xFF872100));
  });

  test('the native splash paints the dark surface, as the startup screen', () {
    final hex =
        '#${AppTheme.dark.colorScheme.surface.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(RegExp('color: "$hex"').allMatches(pubspec), hasLength(2));
    for (final styles in [
      'android/app/src/main/res/values-v31/styles.xml',
      'android/app/src/main/res/values-night-v31/styles.xml',
    ]) {
      expect(
        File(styles).readAsStringSync(),
        contains(
          '<item name="android:windowSplashScreenBackground">$hex</item>',
        ),
      );
    }
  });

  test('every tonal button keeps its container colours, not the gold', () {
    // Le thème des boutons pleins vaut aussi pour les tonals : chacun
    // reprend ses couleurs (AppTheme.tonalStyle, ou les siennes).
    final call = RegExp(r'FilledButton\.tonal(Icon)?\(');
    final missing = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      for (final match in call.allMatches(source)) {
        // Les seuls arguments de l'appel : jusqu'à sa parenthèse fermante.
        var depth = 1;
        var end = match.end;
        while (end < source.length && depth > 0) {
          final char = source[end++];
          if (char == '(') depth++;
          if (char == ')') depth--;
        }
        final args = source.substring(match.end, end);
        if (!args.contains('style:') ||
            (!args.contains('tonalStyle(') &&
                !args.contains('backgroundColor:'))) {
          missing.add('${file.path}:${match.start}');
        }
      }
    }
    expect(missing, isEmpty);
  });

  for (final (label, brightness) in [
    ('light', Brightness.light),
    ('dark', Brightness.dark),
  ]) {
    final theme = brightness == Brightness.dark
        ? AppTheme.dark
        : AppTheme.light;
    final scheme = theme.colorScheme;

    test('takes secondary from the night tones and tertiary from the cloud '
        '($label)', () {
      final night = ColorScheme.fromSeed(
        seedColor: AnKiColors.nightSeed,
        brightness: brightness,
      );
      final nightTones = TonalColors.fromSeed(AnKiColors.nightSeed, brightness);
      final cloud = ColorScheme.fromSeed(
        seedColor: AnKiColors.cloudSeed,
        brightness: brightness,
      );
      final cloudTones = TonalColors.fromSeed(AnKiColors.cloudSeed, brightness);

      expect(scheme.secondary, night.primary);
      expect(scheme.onSecondary, night.onPrimary);
      expect(scheme.secondaryContainer, nightTones.container);
      expect(scheme.onSecondaryContainer, nightTones.onContainer);
      expect(scheme.secondaryFixedDim, night.primaryFixedDim);
      // Le nuage plein suit TonalColors : plus profond le jour (ton 34).
      expect(scheme.tertiary, cloudTones.color);
      expect(scheme.onTertiary, cloudTones.onColor);
      expect(scheme.tertiaryContainer, cloudTones.container);
      expect(scheme.onTertiaryContainer, cloudTones.onContainer);
      expect(scheme.tertiaryFixedDim, cloud.primaryFixedDim);
      expect(scheme.onTertiaryFixed, cloud.onPrimaryFixed);
    });

    test('keeps every text at 7:1 or more on the canvas, cards and fields '
        '($label)', () {
      final backgrounds = [
        scheme.surface,
        scheme.surfaceContainerLow,
        scheme.surfaceContainerHigh,
      ];
      for (final background in backgrounds) {
        // Texte principal : « Super » (Coolors) partout.
        expect(
          _contrast(scheme.onSurface, background),
          greaterThanOrEqualTo(12),
        );
        expect(
          _contrast(scheme.onSurfaceVariant, background),
          greaterThanOrEqualTo(7),
        );
        expect(_contrast(scheme.primary, background), greaterThanOrEqualTo(7));
      }
      // L'erreur : 7:1 sur la toile et les cartes ; dans un champ sombre,
      // l'étiquette flottante descend à 5,9:1 (exception de l'identité).
      for (final background in backgrounds.take(2)) {
        expect(_contrast(scheme.error, background), greaterThanOrEqualTo(7));
      }
      expect(
        _contrast(scheme.error, scheme.surfaceContainerHigh),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('keeps text on the coloured fills at 7:1 or more, 8:1 on the brand '
        'containers ($label)', () {
      for (final (on, fill) in [
        (scheme.onPrimary, scheme.primary),
        (scheme.onPrimaryContainer, scheme.primaryContainer),
        (scheme.onSecondaryContainer, scheme.secondaryContainer),
        (scheme.onTertiaryContainer, scheme.tertiaryContainer),
      ]) {
        expect(_contrast(on, fill), greaterThanOrEqualTo(8));
      }
      expect(_contrast(scheme.onError, scheme.error), greaterThanOrEqualTo(7));
      expect(
        _contrast(scheme.onErrorContainer, scheme.errorContainer),
        greaterThanOrEqualTo(7),
      );
    });

    test('keeps the error apart from the primary ($label)', () {
      final gap =
          (HSVColor.fromColor(scheme.error).hue -
                  HSVColor.fromColor(scheme.primary).hue)
              .abs();
      expect(math.min(gap, 360 - gap), greaterThan(20));
    });
  }

  for (final (label, theme, brightness) in [
    ('light', AppTheme.light, Brightness.light),
    ('dark', AppTheme.dark, Brightness.dark),
  ]) {
    group('AppTheme.$label', () {
      test('uses the matching brightness and Material 3', () {
        expect(theme.useMaterial3, isTrue);
        expect(theme.colorScheme.brightness, brightness);
      });

      test('applies Outfit to every text style', () {
        for (final style in _allStyles(theme.textTheme)) {
          expect(style?.fontFamily, 'Outfit');
        }
        for (final style in _allStyles(theme.primaryTextTheme)) {
          expect(style?.fontFamily, 'Outfit');
        }
      });

      test('keeps the base typography sizes', () {
        final base = ThemeData(brightness: brightness).textTheme;

        expect(theme.textTheme.bodyMedium?.fontSize, base.bodyMedium?.fontSize);
        expect(theme.textTheme.labelLarge?.fontSize, base.labelLarge?.fontSize);
      });

      test('emphasizes headlines and large titles', () {
        final onSurface = theme.colorScheme.onSurface;

        expect(theme.textTheme.headlineLarge?.fontWeight, FontWeight.bold);
        expect(theme.textTheme.headlineLarge?.color, onSurface);
        expect(theme.textTheme.headlineMedium?.fontWeight, FontWeight.bold);
        expect(theme.textTheme.headlineMedium?.color, onSurface);
        expect(theme.textTheme.titleLarge?.fontWeight, FontWeight.w600);
        expect(theme.textTheme.titleLarge?.color, onSurface);
      });

      test('styles a transparent, centered app bar', () {
        final appBar = theme.appBarTheme;

        expect(appBar.backgroundColor, Colors.transparent);
        expect(appBar.elevation, 0);
        expect(appBar.scrolledUnderElevation, 0);
        expect(appBar.centerTitle, isTrue);
        expect(appBar.titleTextStyle?.fontFamily, 'Outfit');
        expect(appBar.titleTextStyle?.fontSize, 20);
        expect(appBar.titleTextStyle?.fontWeight, FontWeight.bold);
        expect(appBar.titleTextStyle?.color, theme.colorScheme.onSurface);
      });

      test('keeps status bar icons readable on the theme background', () {
        expect(
          theme.appBarTheme.systemOverlayStyle,
          brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
        );
      });

      test('rings fields in error with the error color', () {
        final input = theme.inputDecorationTheme;
        final shape = BorderRadius.circular(AppRadii.md);

        expect(
          input.errorBorder,
          OutlineInputBorder(
            borderRadius: shape,
            borderSide: BorderSide(color: theme.colorScheme.error),
          ),
        );
        expect(
          input.focusedErrorBorder,
          OutlineInputBorder(
            borderRadius: shape,
            borderSide: BorderSide(color: theme.colorScheme.error, width: 2),
          ),
        );
      });

      test('installs the brand colors for its brightness', () {
        final colors = theme.extension<AnKiColors>();

        expect(colors, isNotNull);
        expect(colors!.hero.colors.first, AnKiColors.navy);
        expect(colors.action, AnKiColors.gold);
        expect(colors.petals, hasLength(3));
      });

      test('keeps the undo action of a snackbar at 7:1 on its background', () {
        // L'action « Annuler » des snackbars reste celle de Material
        // (`inversePrimary`) sur `inverseSurface` : nuit sur clair la nuit,
        // or sur encre le jour.
        expect(theme.snackBarTheme.actionTextColor, isNull);
        final scheme = theme.colorScheme;

        expect(
          _contrast(scheme.inversePrimary, scheme.inverseSurface),
          greaterThanOrEqualTo(7),
        );
        expect(
          _contrast(scheme.onInverseSurface, scheme.inverseSurface),
          greaterThanOrEqualTo(12),
        );
      });

      test('paints every text style in the palette', () {
        for (final style in _allStyles(theme.textTheme)) {
          expect(style?.color, theme.colorScheme.onSurface);
        }
      });

      test('fills the action in gold and keeps tonal buttons tonal', () {
        final filled = theme.filledButtonTheme.style!;
        final tonal = AppTheme.tonalStyle(theme.colorScheme);
        final colors = theme.extension<AnKiColors>()!;
        const enabled = <WidgetState>{};

        expect(filled.backgroundColor?.resolve(enabled), colors.action);
        expect(filled.foregroundColor?.resolve(enabled), colors.onAction);
        expect(
          tonal.backgroundColor?.resolve(enabled),
          theme.colorScheme.secondaryContainer,
        );
        expect(
          tonal.foregroundColor?.resolve(enabled),
          theme.colorScheme.onSecondaryContainer,
        );
        // Désactivé : le gris de Material, pas un or éteint.
        expect(filled.backgroundColor?.resolve({WidgetState.disabled}), isNull);
      });

      test('outlines sheets and dialogs by night only', () {
        final sheet =
            theme.bottomSheetTheme.shape! as RoundedSuperellipseBorder;
        final dialog = theme.dialogTheme.shape! as RoundedSuperellipseBorder;
        final isDark = brightness == Brightness.dark;
        final hairline = isDark
            ? BorderSide(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
              )
            : BorderSide.none;

        expect(sheet.side, hairline);
        expect(dialog.side, hairline);
        expect(
          theme.dialogTheme.backgroundColor,
          isDark ? theme.colorScheme.surfaceContainerLow : null,
        );
      });

      test('shapes the components with the design tokens', () {
        final filled = theme.filledButtonTheme.style!;
        final states = <WidgetState>{};

        expect(filled.minimumSize?.resolve(states), const Size(64, 56));
        expect(filled.shape?.resolve(states), const StadiumBorder());
        expect(
          theme.outlinedButtonTheme.style!.side?.resolve(states)?.color,
          theme.colorScheme.outline,
        );
        expect(
          theme.textButtonTheme.style!.minimumSize?.resolve(states),
          const Size(48, 48),
        );
        expect(theme.cardTheme.elevation, 0);
        expect(theme.cardTheme.shape, isA<RoundedSuperellipseBorder>());
        expect(theme.dialogTheme.shape, isA<RoundedSuperellipseBorder>());
        expect(theme.bottomSheetTheme.showDragHandle, isTrue);
        expect(
          theme.bottomSheetTheme.backgroundColor,
          theme.colorScheme.surfaceContainerLow,
        );
        expect(theme.snackBarTheme.behavior, SnackBarBehavior.floating);
        expect(theme.inputDecorationTheme.filled, isTrue);
        expect(theme.chipTheme.shape, const StadiumBorder());
        expect(
          theme.segmentedButtonTheme.style!.minimumSize?.resolve(states),
          const Size(48, 48),
        );
        expect(theme.listTileTheme.minVerticalPadding, AppSpacing.sm);
      });
    });
  }
}
