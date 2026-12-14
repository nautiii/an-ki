import 'package:an_ki/core/theme/anki_colors.dart';
import 'package:an_ki/core/theme/anki_scheme.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

class AppTheme {
  static const seedColor = AnKiColors.nightSeed;

  /// Famille embarquée (lib/assets/fonts, licence OFL) : vraies graisses de
  /// 400 à 800, rendu identique hors ligne.
  static const fontFamily = 'Outfit';

  static ThemeData light = _buildTheme(Brightness.light);
  static ThemeData dark = _buildTheme(Brightness.dark);

  /// Style d'un bouton tonal (`FilledButton.tonal`, `.tonalIcon`).
  ///
  /// Le thème des boutons pleins vaut aussi pour les tonals : Flutter ne
  /// distingue pas les variantes. Sans ce style, un bouton tonal prendrait
  /// l'or de l'action ; il garde ici son conteneur secondaire.
  static ButtonStyle tonalStyle(ColorScheme scheme) => FilledButton.styleFrom(
    backgroundColor: scheme.secondaryContainer,
    foregroundColor: scheme.onSecondaryContainer,
  );

  static ThemeData _buildTheme(Brightness brightness) {
    final colorScheme = AnKiScheme.of(brightness);
    final brand = AnKiColors.from(colorScheme);
    final isDark = brightness == Brightness.dark;
    // Tout le texte prend les couleurs de la palette (sinon le gris-mauve
    // par défaut de Material, #E6E0E9 en sombre).
    final base = ThemeData(brightness: brightness, fontFamily: fontFamily)
        .textTheme
        .apply(
          bodyColor: colorScheme.onSurface,
          displayColor: colorScheme.onSurface,
        );
    final textTheme = base.copyWith(
      headlineLarge: base.headlineLarge?.copyWith(fontWeight: FontWeight.bold),
      headlineMedium: base.headlineMedium?.copyWith(
        fontWeight: FontWeight.bold,
      ),
      titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w600),
    );
    // Forme « galet » (superellipse) des cartes et des dialogues.
    const pebble = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadii.lg)),
    );
    // La nuit, un filet dessine les couches flottantes (feuilles, dialogues)
    // sur la toile quasi noire.
    final hairline = isDark
        ? BorderSide(color: colorScheme.outlineVariant.withValues(alpha: 0.6))
        : BorderSide.none;
    const buttonPadding = EdgeInsets.symmetric(
      horizontal: AppSpacing.lg,
      vertical: AppSpacing.md,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      fontFamily: fontFamily,
      textTheme: textTheme,
      extensions: [brand],
      appBarTheme: AppBarThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        // Icônes de la barre d'état lisibles sur le fond du thème (edge-to-edge).
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: colorScheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
      // L'action d'un écran : un aplat d'or, lettres nuit, dans les deux
      // thèmes (en clair, `primary` est le bleu nuit des liens).
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 56),
          padding: buttonPadding,
          shape: const StadiumBorder(),
          textStyle: textTheme.labelLarge,
          backgroundColor: brand.action,
          foregroundColor: brand.onAction,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 56),
          padding: buttonPadding,
          shape: const StadiumBorder(),
          side: BorderSide(color: colorScheme.outline),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: colorScheme.surfaceContainerLow,
        shape: pebble,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: colorScheme.outlineVariant),
        labelStyle: textTheme.labelLarge,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: colorScheme.surfaceContainerHigh,
        contentPadding: const EdgeInsets.all(AppSpacing.md),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: colorScheme.primary, width: 2),
        ),
        // L'erreur se lit aussi au contour, pas seulement au texte rouge.
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: colorScheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: colorScheme.error, width: 2),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        showDragHandle: true,
        backgroundColor: colorScheme.surfaceContainerLow,
        shape: RoundedSuperellipseBorder(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadii.xl),
          ),
          side: hairline,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
      ),
      // La nuit, le dialogue prend le ton des cartes et son filet ; le jour,
      // le fond par défaut de Material (`surfaceContainerHigh`).
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? colorScheme.surfaceContainerLow : null,
        shape: pebble.copyWith(side: hairline),
      ),
      listTileTheme: const ListTileThemeData(
        minVerticalPadding: AppSpacing.sm,
        contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
    );
  }
}
