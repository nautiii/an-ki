// ignore_for_file: avoid_print
//
// PALETTE AUDIT — outil du skill `ux-ui` (source : .claude/skills/ux-ui/scripts/).
// Imprime les rôles réels du ColorScheme (clair + sombre) et vérifie le contraste
// des couples premier plan / fond utilisés par l'UI (WCAG 2.2 AA) :
// texte 4.5:1 · gros texte (≥ 24px, ou ≥ 18.66px gras) 3:1 · bordures/icônes utiles 3:1 ;
// la règle maison (identité §3) demande 7:1 à tout texte, 8:1 sur un aplat de marque.
//
// 1. mkdir -p build/ui_snapshots/_src && cp .claude/skills/ux-ui/scripts/*.dart build/ui_snapshots/_src/
// 2. Ajouter dans `pairs` les couples du composant travaillé (alpha et ThemeExtension compris).
// 3. flutter test build/ui_snapshots/_src/palette_audit_test.dart

import 'dart:math' as math;

import 'package:an_ki/core/theme/anki_colors.dart';
import 'package:an_ki/core/theme/label_tones.dart';
import 'package:an_ki/core/theme/themes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

// ═══ COUPLES À VÉRIFIER — compléter selon le composant ════════════════════════

final List<Pair> pairs = [
  // Règle maison : tout texte ≥ 7:1 (identité §3), au-delà de l'AA (4.5).
  Pair(
    'texte principal',
    (t) => t.colorScheme.onSurface,
    (t) => t.colorScheme.surface,
    min: 7,
  ),
  Pair(
    'texte secondaire',
    (t) => t.colorScheme.onSurfaceVariant,
    (t) => t.colorScheme.surface,
    min: 7,
  ),
  Pair(
    'texte secondaire sur carte ou champ',
    (t) => t.colorScheme.onSurfaceVariant,
    (t) => t.colorScheme.surfaceContainerHigh,
    min: 7,
  ),
  Pair(
    'accent / lien (or la nuit, nuit le jour)',
    (t) => t.colorScheme.primary,
    (t) => t.colorScheme.surface,
    min: 7,
  ),
  Pair(
    "l'action en or (bouton flottant, boutons pleins)",
    (t) => _brand(t).onAction,
    (t) => _brand(t).action,
    min: 8,
  ),
  Pair(
    'tonal primaire (chips, badges)',
    (t) => t.colorScheme.onPrimaryContainer,
    (t) => t.colorScheme.primaryContainer,
    min: 8,
  ),
  Pair(
    'tonal secondaire (bouton tonal, indicateur de barre)',
    (t) => t.colorScheme.onSecondaryContainer,
    (t) => t.colorScheme.secondaryContainer,
    min: 8,
  ),
  Pair(
    'tonal tertiaire',
    (t) => t.colorScheme.onTertiaryContainer,
    (t) => t.colorScheme.tertiaryContainer,
    min: 8,
  ),
  // Statut du prochain tome (SeriesStatusLine) : le texte prend la teinte.
  Pair(
    'statut « annoncé » : nuage (tertiary) en texte',
    (t) => t.colorScheme.tertiary,
    (t) => t.colorScheme.surface,
    min: 7,
  ),
  Pair(
    'statut « terminée » : menthe (success) en texte',
    (t) => _brand(t).success.color,
    (t) => t.colorScheme.surface,
    min: 7,
  ),
  // Son vrai fond : la carte de l'étagère (ShelfGroupItem).
  Pair(
    'statut « annoncé » sur la carte de l\'étagère',
    (t) => t.colorScheme.tertiary,
    (t) => t.colorScheme.surfaceContainerLow,
    min: 7,
  ),
  Pair(
    'statut « terminée » sur la carte de l\'étagère',
    (t) => _brand(t).success.color,
    (t) => t.colorScheme.surfaceContainerLow,
    min: 7,
  ),
  // Paires tonales pleines `color` / `onColor` : bouton de la carte invité
  // (texte), pastilles cochées, avatars des groupes.
  Pair(
    'tonal plein : nuage (tertiary / onTertiary)',
    (t) => t.colorScheme.onTertiary,
    (t) => t.colorScheme.tertiary,
    min: 7,
  ),
  for (final (name, tones) in [
    ('menthe', (ThemeData t) => _brand(t).success),
    ('lune', (ThemeData t) => _brand(t).moonlight),
    ('or des marques du jour', (ThemeData t) => _brand(t).blossom),
  ]) ...[
    Pair(
      'tonal plein : $name',
      (t) => tones(t).onColor,
      (t) => tones(t).color,
      min: 7,
    ),
    Pair(
      'tonal plein : $name, aplat sur son conteneur (bord du bouton, non-texte)',
      (t) => tones(t).color,
      (t) => tones(t).container,
      min: 3,
    ),
  ],
  // Surlignage de recherche (agenda) : lettres lune sur le conteneur lune.
  Pair(
    'surlignage de recherche : lune',
    (t) => _brand(t).moonlight.onContainer,
    (t) => _brand(t).moonlight.container,
    min: 7,
  ),
  for (final (index, _) in LabelTones.seeds.indexed)
    Pair(
      'tonal plein : étiquette $index',
      (t) => LabelTones.of(index, t.brightness).onColor,
      (t) => LabelTones.of(index, t.brightness).color,
      min: 7,
    ),
  Pair(
    'erreur',
    (t) => t.colorScheme.error,
    (t) => t.colorScheme.surface,
    min: 7,
  ),
  // Exception documentée (identité §3.1) : 5,85:1 la nuit.
  Pair(
    'erreur sur un champ',
    (t) => t.colorScheme.error,
    (t) => t.colorScheme.surfaceContainerHigh,
  ),
  Pair(
    'snackbar : texte',
    (t) => t.colorScheme.onInverseSurface,
    (t) => t.colorScheme.inverseSurface,
    min: 7,
  ),
  Pair(
    'snackbar : action',
    (t) => t.colorScheme.inversePrimary,
    (t) => t.colorScheme.inverseSurface,
    min: 7,
  ),
  Pair(
    'bordure de champ (composant)',
    (t) => t.colorScheme.outline,
    (t) => t.colorScheme.surface,
    min: 3.0,
  ),
  Pair(
    'outlineVariant = décoratif seulement',
    (t) => t.colorScheme.outlineVariant,
    (t) => t.colorScheme.surface,
    min: 1.0,
  ),
  // Héros (S1) : dégradé nuit `AnKiColors.hero`, texte `onHero` opaque ; les
  // deux bouts. Plus de texte secondaire translucide sur un dégradé.
  Pair(
    'héros : texte (début)',
    (t) => _brand(t).onHero,
    (t) => _start(_brand(t).hero),
    min: 7,
  ),
  Pair(
    'héros : texte (fin)',
    (t) => _brand(t).onHero,
    (t) => _end(_brand(t).hero),
    min: 7,
  ),
  Pair(
    "héros : l'âge du lendemain en or pâle (début)",
    (t) => _brand(t).dayAccent,
    (t) => _start(_brand(t).hero),
    min: 7,
  ),
  Pair(
    "héros : l'arc d'or de l'orbite (début)",
    (t) => _brand(t).heroAccent,
    (t) => _start(_brand(t).hero),
    min: 3.0,
  ),
  // Célébration (J-0), dégradé saphir, et son bouton plein « Souhaiter ».
  Pair(
    'célébration : texte (début)',
    (t) => _brand(t).onCelebration,
    (t) => _start(_brand(t).celebration),
    min: 7,
  ),
  Pair(
    'célébration : texte (fin)',
    (t) => _brand(t).onCelebration,
    (t) => _end(_brand(t).celebration),
    min: 7,
  ),
  Pair(
    "célébration : l'âge en or pâle (début)",
    (t) => _brand(t).dayAccent,
    (t) => _start(_brand(t).celebration),
    min: 7,
  ),
  Pair(
    'célébration : texte sur la bulle du vœu (voile à 10 %, début)',
    (t) => _brand(t).onCelebration,
    (t) => Color.alphaBlend(
      _brand(t).onCelebration.withValues(alpha: 0.10),
      _start(_brand(t).celebration),
    ),
    min: 7,
  ),
  Pair(
    'célébration : bouton « Souhaiter »',
    (t) => _brand(t).onCelebrationAction,
    (t) => _brand(t).dayAccent,
    min: 8,
  ),
];

AnKiColors _brand(ThemeData theme) => theme.extension<AnKiColors>()!;
Color _start(LinearGradient gradient) => gradient.colors.first;
Color _end(LinearGradient gradient) => gradient.colors.last;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('palette audit', () async {
    for (final (name, theme) in [
      ('light', AppTheme.light),
      ('dark', AppTheme.dark),
    ]) {
      final s = theme.colorScheme;
      print('\n── palette $name');
      print(
        '   primary ${_hex(s.primary)} · onPrimary ${_hex(s.onPrimary)} · '
        'primaryContainer ${_hex(s.primaryContainer)} · tertiary ${_hex(s.tertiary)} · '
        'tertiaryContainer ${_hex(s.tertiaryContainer)}',
      );
      print(
        '   surface ${_hex(s.surface)} · containerLow ${_hex(s.surfaceContainerLow)} · '
        'container ${_hex(s.surfaceContainer)} · containerHigh ${_hex(s.surfaceContainerHigh)} · '
        'onSurface ${_hex(s.onSurface)} · onSurfaceVariant ${_hex(s.onSurfaceVariant)}',
      );
      for (final pair in pairs) {
        final bg = pair.bg(theme);
        final fg = Color.alphaBlend(
          pair.fg(theme).withValues(alpha: pair.alpha),
          bg,
        );
        final ratio = _contrast(fg, bg);
        final ok = ratio >= pair.min;
        final alpha = pair.alpha < 1 ? ' @${(pair.alpha * 100).round()}%' : '';
        print(
          '   ${ok ? '✓' : '✗'} ${ratio.toStringAsFixed(2).padLeft(5)} '
          '${pair.label}$alpha (min ${pair.min})',
        );
      }
    }
  });
}

/// Couple premier plan (alpha éventuel) / fond, lus depuis le ThemeData réel.
class Pair {
  const Pair(this.label, this.fg, this.bg, {this.min = 4.5, this.alpha = 1.0});

  final String label;
  final Color Function(ThemeData theme) fg;
  final Color Function(ThemeData theme) bg;
  final double min;
  final double alpha;
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
