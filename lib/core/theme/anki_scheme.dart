import 'package:an_ki/core/theme/anki_colors.dart';
import 'package:material_ui/material_ui.dart';

/// Schémas de couleurs « Nuit & or » (identité §3.1) : une table de rôles par
/// thème, mesurée sur l'échelle de Coolors : tout texte ≥ 7:1, sauf l'étiquette
/// flottante d'un champ en erreur la nuit (5,85:1).
///
/// - Sombre « Encre de nuit » : toile quasi noire, l'or en `primary` (liens,
///   focus, sélection et action).
/// - Clair : `primary` bleu nuit ; l'or n'y est jamais du texte (1,6:1 sur la
///   toile), seulement l'aplat de l'action (`AnKiColors.action`).
///
/// Partout : les rôles secondaires viennent de la graine nuit, les tertiaires
/// du bleu nuage, leurs conteneurs des paires de [TonalColors].
abstract final class AnKiScheme {
  const AnKiScheme._();

  static ColorScheme of(Brightness brightness) =>
      brightness == Brightness.dark ? _dark() : _light();

  // Rôles « fixed » : l'or, les mêmes dans les deux thèmes.
  static const Color _goldFixed = Color(0xFFFFDEA3);
  static const Color _goldFixedDim = Color(0xFFE6C27C);
  static const Color _onGoldFixed = Color(0xFF402D00);
  static const Color _onGoldFixedVariant = Color(0xFF5B4308);

  static ColorScheme _dark() {
    const brightness = Brightness.dark;
    return _base(brightness).copyWith(
      primary: AnKiColors.gold,
      onPrimary: AnKiColors.nightInk,
      // La nuit, lettres d'or pâle.
      primaryContainer: const Color(0xFF1A2F59),
      onPrimaryContainer: AnKiColors.paleGold,
      // L'action des snackbars, posée sur la surface inverse claire.
      inversePrimary: AnKiColors.navy,
      surfaceTint: AnKiColors.gold,
      surface: const Color(0xFF070B14),
      surfaceDim: const Color(0xFF070B14),
      surfaceBright: const Color(0xFF31353F),
      surfaceContainerLowest: const Color(0xFF02040A),
      surfaceContainerLow: const Color(0xFF12151E),
      surfaceContainer: const Color(0xFF161923),
      surfaceContainerHigh: const Color(0xFF242831),
      surfaceContainerHighest: const Color(0xFF2D303A),
      onSurface: const Color(0xFFE4E8F8),
      onSurfaceVariant: const Color(0xFFC2CCE9),
      outline: const Color(0xFF8790AC),
      outlineVariant: const Color(0xFF3D465E),
      inverseSurface: const Color(0xFFE4E8F8),
      onInverseSurface: const Color(0xFF111B31),
      // Vermillon : loin de l'or du focus, même en deutéranopie.
      error: const Color(0xFFFF7D58),
      onError: const Color(0xFF300800),
      errorContainer: const Color(0xFF872100),
      onErrorContainer: const Color(0xFFFFDBD1),
    );
  }

  static ColorScheme _light() {
    const brightness = Brightness.light;
    return _base(brightness).copyWith(
      primary: AnKiColors.navy,
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFD9E2FF),
      onPrimaryContainer: const Color(0xFF001D4B),
      // L'or de l'action des snackbars, sur l'encre de la surface inverse.
      inversePrimary: AnKiColors.gold,
      surfaceTint: AnKiColors.navy,
      surface: const Color(0xFFFAF8FF),
      surfaceDim: const Color(0xFFD0D9F7),
      surfaceBright: const Color(0xFFFAF8FF),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF1F3FF),
      surfaceContainer: const Color(0xFFE9EDFF),
      surfaceContainerHigh: const Color(0xFFE1E8FF),
      surfaceContainerHighest: const Color(0xFFD9E2FF),
      onSurface: const Color(0xFF111B31),
      onSurfaceVariant: const Color(0xFF3D465E),
      outline: const Color(0xFF6D7791),
      outlineVariant: const Color(0xFFBCC6E3),
      inverseSurface: const Color(0xFF1B2438),
      onInverseSurface: const Color(0xFFE4E8F8),
      error: const Color(0xFF872100),
      onError: Colors.white,
      errorContainer: const Color(0xFFFFDBD1),
      onErrorContainer: const Color(0xFF601500),
    );
  }

  /// La graine nuit, ses rôles secondaires et les tertiaires du nuage ; les
  /// rôles propres à chaque thème se posent par-dessus.
  static ColorScheme _base(Brightness brightness) {
    final night = ColorScheme.fromSeed(
      seedColor: AnKiColors.nightSeed,
      brightness: brightness,
    );
    final cloud = ColorScheme.fromSeed(
      seedColor: AnKiColors.cloudSeed,
      brightness: brightness,
    );
    final nightTones = TonalColors.fromSeed(AnKiColors.nightSeed, brightness);
    final cloudTones = TonalColors.fromSeed(AnKiColors.cloudSeed, brightness);
    return night.copyWith(
      primaryFixed: _goldFixed,
      primaryFixedDim: _goldFixedDim,
      onPrimaryFixed: _onGoldFixed,
      onPrimaryFixedVariant: _onGoldFixedVariant,
      secondary: night.primary,
      onSecondary: night.onPrimary,
      secondaryContainer: nightTones.container,
      onSecondaryContainer: nightTones.onContainer,
      secondaryFixed: night.primaryFixed,
      secondaryFixedDim: night.primaryFixedDim,
      onSecondaryFixed: night.onPrimaryFixed,
      onSecondaryFixedVariant: night.onPrimaryFixedVariant,
      // La paire pleine du nuage : le jour, assez profonde pour le statut
      // « annoncé » en texte (7:1) ; ailleurs, des icônes et des bords.
      tertiary: cloudTones.color,
      onTertiary: cloudTones.onColor,
      tertiaryContainer: cloudTones.container,
      onTertiaryContainer: cloudTones.onContainer,
      tertiaryFixed: cloud.primaryFixed,
      tertiaryFixedDim: cloud.primaryFixedDim,
      onTertiaryFixed: cloud.onPrimaryFixed,
      onTertiaryFixedVariant: cloud.onPrimaryFixedVariant,
    );
  }
}
