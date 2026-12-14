import 'package:an_ki/core/theme/anki_colors.dart';
import 'package:an_ki/core/theme/anki_scheme.dart';
import 'package:an_ki/core/theme/themes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('builds the scheme of each brightness, the one the app themes use', () {
    for (final (brightness, theme) in [
      (Brightness.light, AppTheme.light),
      (Brightness.dark, AppTheme.dark),
    ]) {
      final scheme = AnKiScheme.of(brightness);

      expect(scheme.brightness, brightness);
      expect(scheme, theme.colorScheme);
    }
  });

  test('gold is the action by night, night is the primary by day', () {
    final night = AnKiScheme.of(Brightness.dark);
    final day = AnKiScheme.of(Brightness.light);

    expect(night.primary, AnKiColors.gold);
    expect(night.surfaceTint, AnKiColors.gold);
    expect(day.primary, AnKiColors.navy);
    expect(day.surfaceTint, AnKiColors.navy);
    // Snackbars : action nuit sur clair la nuit, or sur encre le jour.
    expect(night.inversePrimary, AnKiColors.navy);
    expect(day.inversePrimary, AnKiColors.gold);
  });

  test('keeps the fixed gold roles the same in both themes', () {
    final night = AnKiScheme.of(Brightness.dark);
    final day = AnKiScheme.of(Brightness.light);

    expect(night.primaryFixed, day.primaryFixed);
    expect(night.primaryFixedDim, day.primaryFixedDim);
    expect(night.onPrimaryFixed, day.onPrimaryFixed);
    expect(night.onPrimaryFixedVariant, day.onPrimaryFixedVariant);
  });
}
