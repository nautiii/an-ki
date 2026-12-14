import 'dart:math' as math;

import 'package:an_ki/core/theme/anki_colors.dart';
import 'package:an_ki/core/theme/label_tones.dart';
import 'package:an_ki/core/theme/themes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  test('every label tone reads well in both themes', () {
    for (var index = 0; index < LabelTones.seeds.length; index++) {
      for (final brightness in Brightness.values) {
        final tones = LabelTones.of(index, brightness);
        final surface =
            (brightness == Brightness.dark ? AppTheme.dark : AppTheme.light)
                .colorScheme
                .surface;

        // Puce : texte sur conteneur, ≥ 8:1 (Coolors « Very good ») ;
        // pastille : couleur pleine sur la toile du thème.
        expect(
          _contrast(tones.onContainer, tones.container),
          greaterThanOrEqualTo(8),
        );
        expect(_contrast(tones.color, surface), greaterThanOrEqualTo(3));
        // Avatar d'un groupe, pastille cochée : icône sur l'aplat, 7:1.
        expect(_contrast(tones.onColor, tones.color), greaterThanOrEqualTo(7));
      }
    }
  });

  test('the neutral tone stays grey in both themes', () {
    // Régression : la graine grise donnait des tons cyan (#82D3E0 la nuit).
    for (final brightness in Brightness.values) {
      final tones = LabelTones.of(LabelTones.neutral, brightness);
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
    }
  });

  test('every coloured tone keeps its hue', () {
    for (var index = 0; index < LabelTones.seeds.length; index++) {
      if (index == LabelTones.neutral) continue;
      for (final brightness in Brightness.values) {
        final tones = LabelTones.of(index, brightness);
        for (final color in [tones.color, tones.container]) {
          expect(
            Hct.fromInt(color.toARGB32()).chroma,
            greaterThan(TonalColors.achromaticChroma),
            reason: '$index $brightness',
          );
        }
      }
    }
  });

  test('wraps around the palette and caches each tone', () {
    expect(
      LabelTones.of(LabelTones.seeds.length, Brightness.light),
      same(LabelTones.of(0, Brightness.light)),
    );
    expect(
      LabelTones.of(LabelTones.neutral, Brightness.dark),
      same(LabelTones.of(LabelTones.neutral, Brightness.dark)),
    );
  });
}
