import 'dart:math' as math;

import 'package:an_ki/core/theme/anki_colors.dart';
import 'package:an_ki/core/theme/themes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

import '../../support/test_harness.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  final light = AppTheme.light.colorScheme;
  final dark = AppTheme.dark.colorScheme;

  test('the hero is night and the day sapphire, the same in both themes', () {
    for (final scheme in [light, dark]) {
      final colors = AnKiColors.from(scheme);

      expect(colors.hero.colors, const [AnKiColors.navy, Color(0xFF111F3B)]);
      expect(colors.onHero, const Color(0xFFE1E8FF));
      expect(colors.heroAccent, AnKiColors.gold);
      expect(colors.celebration.colors, const [
        Color(0xFF003A8A),
        Color(0xFF002358),
      ]);
      expect(colors.onCelebration, const Color(0xFFE9EEFF));
      expect(colors.dayAccent, AnKiColors.paleGold);
      expect(colors.onCelebrationAction, const Color(0xFF002358));
      // L'action : l'or, lettres nuit, dans les deux thèmes.
      expect(colors.action, AnKiColors.gold);
      expect(colors.onAction, AnKiColors.nightInk);
    }
  });

  test('every text on the hero and the day card keeps 7:1 on both ends', () {
    for (final scheme in [light, dark]) {
      final colors = AnKiColors.from(scheme);
      for (final background in colors.hero.colors) {
        expect(_contrast(colors.onHero, background), greaterThanOrEqualTo(7));
        // L'âge du lendemain, en or pâle sur le héros.
        expect(
          _contrast(colors.dayAccent, background),
          greaterThanOrEqualTo(7),
        );
        // L'arc de l'orbite : un trait, 3:1.
        expect(
          _contrast(colors.heroAccent, background),
          greaterThanOrEqualTo(3),
        );
      }
      for (final background in colors.celebration.colors) {
        expect(
          _contrast(colors.onCelebration, background),
          greaterThanOrEqualTo(7),
        );
        expect(
          _contrast(colors.dayAccent, background),
          greaterThanOrEqualTo(7),
        );
        // La bulle de vœu : un voile du texte de fête à 10 %.
        final bubble = Color.alphaBlend(
          colors.onCelebration.withValues(alpha: 0.10),
          background,
        );
        expect(
          _contrast(colors.onCelebration, bubble),
          greaterThanOrEqualTo(7),
        );
      }
    }
  });

  test('text on the gold fills keeps 8:1', () {
    for (final scheme in [light, dark]) {
      final colors = AnKiColors.from(scheme);
      expect(
        _contrast(colors.onAction, colors.action),
        greaterThanOrEqualTo(8),
      );
      // « Souhaiter » : bouton plein [dayAccent] sur la carte du jour J.
      expect(
        _contrast(colors.onCelebrationAction, colors.dayAccent),
        greaterThanOrEqualTo(8),
      );
    }
  });

  test('derived tones keep their text at 8:1 on their containers', () {
    for (final scheme in [light, dark]) {
      final colors = AnKiColors.from(scheme);
      for (final tones in [colors.blossom, colors.success, colors.moonlight]) {
        expect(
          _contrast(tones.onContainer, tones.container),
          greaterThanOrEqualTo(8),
        );
        // Aplat plein (bouton de la carte invité, pastilles cochées).
        expect(_contrast(tones.onColor, tones.color), greaterThanOrEqualTo(7));
      }
    }
  });

  test('a tint taken as text keeps 7:1 on the shelf card, in both themes', () {
    // SeriesStatusLine : menthe (« terminée ») et nuage (« annoncé ») en
    // texte, sur la carte `surfaceContainerLow` de l'étagère.
    for (final scheme in [light, dark]) {
      final colors = AnKiColors.from(scheme);
      for (final tint in [colors.success.color, scheme.tertiary]) {
        for (final background in [scheme.surface, scheme.surfaceContainerLow]) {
          expect(
            _contrast(tint, background),
            greaterThanOrEqualTo(7),
            reason: '$tint on $background, ${scheme.brightness}',
          );
        }
      }
    }
  });

  test('avatars take the night blue, never the mint of « souhaité »', () {
    expect(AnKiColors.avatarSeed, AnKiColors.nightSeed);
    expect(AnKiColors.avatarSeed, isNot(AnKiColors.mintSeed));
  });

  test('avatar initials keep 8:1 on their tone, in both themes', () {
    for (final brightness in Brightness.values) {
      final tones = TonalColors.of(AnKiColors.avatarSeed, brightness);
      expect(
        _contrast(tones.onContainer, tones.container),
        greaterThanOrEqualTo(8),
        reason: '$brightness',
      );
    }
  });

  test('TonalColors lowers the night container to tone 26, the day text to '
      'tone 18 and the day fill to tone 34', () {
    const seed = AnKiColors.mintSeed;
    final night = TonalColors.fromSeed(seed, Brightness.dark);
    final day = TonalColors.fromSeed(seed, Brightness.light);
    final material = ColorScheme.fromSeed(seedColor: seed);

    expect(
      Hct.fromInt(night.container.toARGB32()).tone,
      moreOrLessEquals(26, epsilon: 0.5),
    );
    expect(
      Hct.fromInt(day.onContainer.toARGB32()).tone,
      moreOrLessEquals(18, epsilon: 0.5),
    );
    expect(
      Hct.fromInt(day.color.toARGB32()).tone,
      moreOrLessEquals(34, epsilon: 0.5),
    );
    // Même teinte que l'aplat de Material : seul le ton descend.
    expect(
      Hct.fromInt(day.color.toARGB32()).hue,
      moreOrLessEquals(
        Hct.fromInt(material.primary.toARGB32()).hue,
        epsilon: 1,
      ),
    );
    // Le jour, le conteneur reste celui de Material ; la nuit, l'aplat aussi.
    expect(day.container, material.primaryContainer);
    expect(day.onColor, material.onPrimary);
    expect(
      night.color,
      ColorScheme.fromSeed(
        seedColor: seed,
        brightness: Brightness.dark,
      ).primary,
    );
  });

  test('owned spines stand out from the surface, their number at 7:1', () {
    for (final scheme in [light, dark]) {
      final colors = AnKiColors.from(scheme);
      // Le dos (clair) ou son bord (sombre) dessine le livre : 3:1 au moins.
      expect(
        math.max(
          _contrast(colors.spine, scheme.surface),
          _contrast(colors.spineEdge, scheme.surface),
        ),
        greaterThanOrEqualTo(3),
      );
      for (final fill in [colors.spine, colors.spineAlt]) {
        expect(_contrast(colors.onSpine, fill), greaterThanOrEqualTo(7));
      }
      expect(colors.spineAlt, isNot(colors.spine));
    }
    final day = AnKiColors.from(light);
    final nightColors = AnKiColors.from(dark);
    expect(day.spine, light.primary);
    expect(nightColors.spine, dark.secondaryContainer);
    // La nuit, le dos alterné descend vers la toile.
    expect(
      nightColors.spineAlt.computeLuminance(),
      lessThan(nightColors.spine.computeLuminance()),
    );
    expect(day.lerp(nightColors, 1).spineEdge, nightColors.spineEdge);
    expect(day.lerp(nightColors, 1).spineAlt, nightColors.spineAlt);
    expect(day.copyWith(spineAlt: const Color(0xFF000000)).spineAlt.a, 1);
    const red = Color(0xFFFF0000);
    expect(day.copyWith(spine: red, onSpine: red, spineEdge: red).spine, red);
  });

  test('petals take three golds per theme, softer at night', () {
    final day = AnKiColors.from(light);
    final nightColors = AnKiColors.from(dark);

    expect(day.petals, hasLength(3));
    expect(nightColors.petals, hasLength(3));
    expect(day.petals.map((petal) => petal.withValues(alpha: 1)), const [
      AnKiColors.paleGold,
      AnKiColors.gold,
      Color(0xFFFFEFD6),
    ]);
    for (final (index, petal) in nightColors.petals.indexed) {
      expect(petal.a, lessThan(day.petals[index].a));
    }
    expect(day.lerp(nightColors, 1).petals, nightColors.petals);
    expect(day.copyWith(petals: const []).petals, isEmpty);
    // Les petites marques du jour J (gâteau de l'agenda) prennent l'or.
    expect(
      day.blossom.color,
      TonalColors.fromSeed(AnKiColors.gold, Brightness.light).color,
    );
  });

  test('floating elements cast a night shadow in light only', () {
    final shadow = AnKiColors.from(light).floatingShadow.single;

    expect(shadow.color.withValues(alpha: 1), light.primary);
    expect(shadow.color.a, lessThanOrEqualTo(0.14));
    expect(AnKiColors.from(dark).floatingShadow, isEmpty);
  });

  test('the floating glass is clearer than the others by day, its icons '
      'readable over anything under it', () {
    expect(
      AnKiColors.from(light).floatingGlass.a,
      lessThan(AnKiColors.from(light).glass.a),
    );
    for (final scheme in [light, dark]) {
      final colors = AnKiColors.from(scheme);
      // Ce qui peut passer sous la barre, flouté : fond, cartes, accents,
      // texte, l'or, et une couverture ou une photo toute blanche ou noire.
      for (final under in [
        scheme.surface,
        scheme.surfaceContainerHighest,
        scheme.primaryContainer,
        scheme.secondaryContainer,
        scheme.tertiaryContainer,
        scheme.onSurface,
        colors.action,
        const Color(0xFFFFFFFF),
        const Color(0xFF000000),
      ]) {
        final glass = Color.alphaBlend(colors.floatingGlass, under);
        // Le haut du verre, sous son reflet.
        final sheen = Color.alphaBlend(colors.glassSheen.colors.first, glass);
        for (final background in [glass, sheen]) {
          expect(
            _contrast(scheme.onSurfaceVariant, background),
            greaterThanOrEqualTo(3),
          );
        }
      }
    }
  });

  test('the sheen fades out before the middle of the element', () {
    for (final scheme in [light, dark]) {
      final sheen = AnKiColors.from(scheme).glassSheen;
      expect(sheen.begin, Alignment.topCenter);
      expect(sheen.end, Alignment.center);
      expect(sheen.colors.last.a, 0);
    }
    final day = AnKiColors.from(light);
    final nightColors = AnKiColors.from(dark);
    expect(
      day.lerp(nightColors, 1).glassSheen.colors,
      nightColors.glassSheen.colors,
    );
    expect(day.lerp(nightColors, 1).floatingGlass, nightColors.floatingGlass);
    const red = Color(0xFFFF0000);
    expect(day.copyWith(floatingGlass: red).floatingGlass, red);
    expect(
      day.copyWith(glassSheen: nightColors.glassSheen).glassSheen,
      nightColors.glassSheen,
    );
  });

  test('the moon stays lavender, the mascot of the identity', () {
    expect(
      AnKiColors.from(light).moonlight.color,
      TonalColors.fromSeed(AnKiColors.moonSeed, Brightness.light).color,
    );
  });

  test('copyWith and lerp', () {
    final day = AnKiColors.from(light);
    final nightColors = AnKiColors.from(dark);
    const red = Color(0xFFFF0000);

    expect(day.copyWith(onHero: red).onHero, red);
    expect(day.copyWith().hero, day.hero);
    expect(day.lerp(null, 0.5), same(day));
    expect(day.lerp(nightColors, 0).onHero, day.onHero);
    expect(day.lerp(nightColors, 1).onHero, nightColors.onHero);
    expect(
      day.lerp(nightColors, 1).success.container,
      nightColors.success.container,
    );
    expect(
      day.lerp(nightColors, 1).onCelebrationAction,
      nightColors.onCelebrationAction,
    );
    expect(day.copyWith(onCelebrationAction: red).onCelebrationAction, red);
    expect(day.copyWith(action: red).action, red);
    expect(day.copyWith(onAction: red).onAction, red);
    expect(day.copyWith(heroAccent: red).heroAccent, red);
    expect(day.copyWith(dayAccent: red).dayAccent, red);
    final dim = day.copyWith(
      action: red,
      onAction: red,
      heroAccent: red,
      dayAccent: red,
    );
    final lerped = dim.lerp(nightColors, 1);
    expect(lerped.action, nightColors.action);
    expect(lerped.onAction, nightColors.onAction);
    expect(lerped.heroAccent, nightColors.heroAccent);
    expect(lerped.dayAccent, nightColors.dayAccent);
  });

  test('TonalColors keeps a grey seed grey, its text at 8:1', () {
    const grey = Color(0xFF9E9E9E);
    for (final brightness in Brightness.values) {
      final tones = TonalColors.fromSeed(grey, brightness);
      for (final color in [
        tones.color,
        tones.onColor,
        tones.container,
        tones.onContainer,
      ]) {
        // Un gris pur : trois composantes égales.
        expect(
          (color.r, color.g),
          (color.b, color.b),
          reason: '$color $brightness',
        );
      }
      expect(
        _contrast(tones.onContainer, tones.container),
        greaterThanOrEqualTo(8),
      );
    }
  });

  test('no brand seed is grey enough to lose its hue', () {
    for (final seed in [
      AnKiColors.nightSeed,
      AnKiColors.cloudSeed,
      AnKiColors.gold,
      AnKiColors.mintSeed,
      AnKiColors.moonSeed,
    ]) {
      expect(
        Hct.fromInt(seed.toARGB32()).chroma,
        greaterThan(TonalColors.achromaticChroma),
        reason: '$seed',
      );
    }
  });

  test('TonalColors.of caches one instance per seed and brightness', () {
    const night = AnKiColors.nightSeed;
    expect(
      TonalColors.of(night, Brightness.light),
      same(TonalColors.of(night, Brightness.light)),
    );
    expect(
      TonalColors.of(night, Brightness.dark),
      isNot(same(TonalColors.of(night, Brightness.light))),
    );
  });

  testWidgets('context.ankiColors falls back when the extension is missing', (
    tester,
  ) async {
    late AnKiColors colors;
    await tester.pumpHarness(
      Builder(
        builder: (context) {
          colors = context.ankiColors;
          return const SizedBox();
        },
      ),
    );

    expect(colors.hero.colors, hasLength(2));
  });
}
