import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

/// Paire tonale accessible dérivée d'une graine : texte ≥ 8:1 sur son
/// conteneur, en clair comme en sombre (identité §3).
///
/// `color`/`onColor` pour les pastilles et accents pleins,
/// `container`/`onContainer` pour les chips, badges et grandes surfaces.
@immutable
class TonalColors {
  const TonalColors({
    required this.color,
    required this.onColor,
    required this.container,
    required this.onContainer,
  });

  /// La nuit, le conteneur descend d'un cran (ton 30 → 26) ; le jour, ses
  /// lettres passent au ton 18. Avec les tons de Material, le texte ne
  /// tenait que 7:1 sur ses conteneurs.
  ///
  /// Le jour, l'aplat descend aussi (ton 40 → 34) : le blanc posé dessus
  /// passe de 6,4 à 8:1, et la teinte prise en texte tient 7:1 jusque sur
  /// une carte `surfaceContainerLow` (5,8 au ton 40).
  factory TonalColors.fromSeed(Color seed, Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );
    final isDark = brightness == Brightness.dark;
    final container = isDark
        ? _atTone(scheme.primaryContainer, 26)
        : scheme.primaryContainer;
    final tones = TonalColors(
      color: isDark ? scheme.primary : _atTone(scheme.primary, 34),
      onColor: scheme.onPrimary,
      container: container,
      onContainer: isDark
          ? scheme.onPrimaryContainer
          : _atTone(container, 18, minChroma: 36),
    );
    // Une graine grise n'a pas de teinte : Material en invente une (un gris
    // donnait du cyan). On garde ses tons, donc ses contrastes, sans couleur.
    final isAchromatic = Hct.fromInt(seed.toARGB32()).chroma < achromaticChroma;
    return isAchromatic ? tones._desaturated() : tones;
  }

  /// Chroma HCT sous laquelle une graine est un gris : ses paires restent
  /// neutres.
  static const double achromaticChroma = 5;

  final Color color;
  final Color onColor;
  final Color container;
  final Color onContainer;

  /// [color] au ton HCT [tone], même teinte ; chroma relevée à [minChroma]
  /// au besoin (des lettres très sombres mais pas grises).
  static Color _atTone(Color color, double tone, {double minChroma = 0}) {
    final hct = Hct.fromInt(color.toARGB32());
    return Color(
      Hct.from(hct.hue, math.max(hct.chroma, minChroma), tone).toInt(),
    );
  }

  /// Les quatre couleurs à chroma nulle, chacune à son ton.
  TonalColors _desaturated() {
    Color grey(Color color) {
      // À chroma nulle, la teinte ne compte plus : seul le ton reste.
      final tone = Hct.fromInt(color.toARGB32()).tone;
      return Color(Hct.from(0, 0, tone).toInt());
    }

    return TonalColors(
      color: grey(color),
      onColor: grey(onColor),
      container: grey(container),
      onContainer: grey(onContainer),
    );
  }

  static final Map<(Color, Brightness), TonalColors> _cache = {};

  /// Version mise en cache, pour les listes (avatars, catégories).
  static TonalColors of(Color seed, Brightness brightness) =>
      _cache[(seed, brightness)] ??= TonalColors.fromSeed(seed, brightness);

  static TonalColors lerp(TonalColors a, TonalColors b, double t) =>
      TonalColors(
        color: Color.lerp(a.color, b.color, t)!,
        onColor: Color.lerp(a.onColor, b.onColor, t)!,
        container: Color.lerp(a.container, b.container, t)!,
        onContainer: Color.lerp(a.onContainer, b.onContainer, t)!,
      );
}

/// Couleurs de marque AnKi (« Nuit & or ») pour un thème donné.
///
/// Ajoutée à `ThemeData.extensions` par `AppTheme` ; lue via `context.ankiColors`.
@immutable
class AnKiColors extends ThemeExtension<AnKiColors> {
  const AnKiColors({
    required this.action,
    required this.onAction,
    required this.hero,
    required this.onHero,
    required this.heroAccent,
    required this.celebration,
    required this.onCelebration,
    required this.dayAccent,
    required this.onCelebrationAction,
    required this.petals,
    required this.blossom,
    required this.success,
    required this.moonlight,
    required this.glass,
    required this.glassBorder,
    required this.floatingGlass,
    required this.glassSheen,
    required this.floatingShadow,
    required this.spine,
    required this.onSpine,
    required this.spineEdge,
    required this.spineAlt,
  });

  /// Bleu nuit : graine du schéma (rôles secondaires et surfaces).
  static const Color nightSeed = Color(0xFF1E3A8A);

  /// Bleu nuage de l'icône : rôles tertiaires.
  static const Color cloudSeed = Color(0xFFC5DEFF);

  /// L'or (Coolors « Tuscan Sun », HCT H86 C42 T80) : l'action, rare.
  static const Color gold = Color(0xFFEEC05B);

  /// Or pâle : l'âge et « Souhaiter » sur la carte du jour J.
  static const Color paleGold = Color(0xFFFDD275);

  /// Encre nuit des lettres posées sur l'or.
  static const Color nightInk = Color(0xFF0D244E);

  /// Bleu nuit profond : le héros, et `primary` du thème clair (liens,
  /// focus, sélection), où l'or ne se lirait pas en texte.
  static const Color navy = Color(0xFF1F345E);

  /// Feuille des illustrations : succès, « souhaité ».
  static const Color mintSeed = Color(0xFF70D8B8);

  /// Lavande de la lune (la mascotte) : accents calmes, motif lunaire.
  static const Color moonSeed = Color(0xFFD0D0F8);

  /// Graine des avatars sans photo : le bleu nuit, celui de la personne,
  /// le même pour tous. La menthe (« souhaité ») et l'or (l'action) gardent
  /// leur sens ; les personnes se distinguent par leurs initiales, leur nom
  /// et l'anneau de leurs groupes.
  static const Color avatarSeed = nightSeed;

  static const Color _heroEnd = Color(0xFF111F3B);
  static const Color _onHero = Color(0xFFE1E8FF);

  /// Jour J : saphir → nuit. Le départ, assez profond pour que l'or pâle
  /// et la bulle de vœu tiennent 7:1 jusque dans le coin clair.
  static const Color _sapphire = Color(0xFF003A8A);
  static const Color _sapphireEnd = Color(0xFF002358);
  static const Color _onCelebration = Color(0xFFE9EEFF);

  /// Crème des pétales, entre l'or pâle et le blanc.
  static const Color _cream = Color(0xFFFFEFD6);

  /// Dérive les couleurs de marque du schéma de base : le héros nuit et la
  /// carte saphir du jour J sont les mêmes dans les deux thèmes.
  factory AnKiColors.from(ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    const top = Alignment.topLeft;
    const bottom = Alignment.bottomRight;
    final petalAlpha = isDark ? 0.75 : 0.9;
    // Dos des tomes : la nuit, le conteneur tonal bordé d'un filet ; le jour,
    // la nuit pleine (le bleu secondaire laissait le numéro à 6,5:1).
    final spine = isDark ? scheme.secondaryContainer : scheme.primary;
    final onSpine = isDark ? scheme.onSecondaryContainer : scheme.onPrimary;
    return AnKiColors(
      action: gold,
      onAction: nightInk,
      hero: const LinearGradient(
        begin: top,
        end: bottom,
        colors: [navy, _heroEnd],
      ),
      onHero: _onHero,
      heroAccent: gold,
      celebration: const LinearGradient(
        begin: top,
        end: bottom,
        colors: [_sapphire, _sapphireEnd],
      ),
      onCelebration: _onCelebration,
      dayAccent: paleGold,
      // La fin du dégradé, sur le bouton or pâle « Souhaiter ».
      onCelebrationAction: _sapphireEnd,
      // Or pâle, or, crème : visibles sur le saphir, adoucis la nuit.
      petals: [
        for (final color in const [paleGold, gold, _cream])
          color.withValues(alpha: petalAlpha),
      ],
      blossom: TonalColors.fromSeed(gold, scheme.brightness),
      success: TonalColors.fromSeed(mintSeed, scheme.brightness),
      moonlight: TonalColors.fromSeed(moonSeed, scheme.brightness),
      glass: scheme.surfaceContainer.withValues(alpha: isDark ? 0.65 : 0.78),
      glassBorder: scheme.outlineVariant.withValues(alpha: isDark ? 0.5 : 0.6),
      // Le jour, plus clair que [glass] : sous un flou plus fort, la barre
      // laisse deviner les couleurs de ce qui passe dessous. La nuit, juste
      // assez dense pour qu'une couverture blanche glissée dessous laisse
      // ses icônes à 3:1 (à 65 %, 2,5:1).
      floatingGlass: scheme.surfaceContainer.withValues(
        alpha: isDark ? 0.72 : 0.66,
      ),
      // Reflet du verre : la lumière prise par le haut de l'élément, qui
      // s'éteint avant sa moitié. Blanc le jour, lueur du texte la nuit.
      glassSheen: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.center,
        colors: [
          (isDark ? scheme.onSurface : scheme.surfaceContainerLowest)
              .withValues(alpha: isDark ? 0.08 : 0.6),
          (isDark ? scheme.onSurface : scheme.surfaceContainerLowest)
              .withValues(alpha: 0),
        ],
      ),
      // Ombre bleu nuit, en clair seulement.
      floatingShadow: isDark
          ? const []
          : [
              BoxShadow(
                color: scheme.primary.withValues(alpha: 0.14),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
      spine: spine,
      onSpine: onSpine,
      spineEdge: isDark ? scheme.outline : scheme.primary,
      // Un dos sur deux d'un ton à part, son numéro toujours ≥ 7:1 : la nuit
      // un ton plus sombre (vers la toile), le jour un ton plus clair.
      spineAlt: isDark
          ? Color.lerp(spine, scheme.surface, 0.25)!
          : Color.lerp(spine, onSpine, 0.08)!,
    );
  }

  /// Aplat de la seule action d'un écran (bouton flottant, boutons pleins) :
  /// l'or dans les deux thèmes ; [onAction] dessus.
  final Color action;
  final Color onAction;

  /// Dégradé du héros « prochain anniversaire » (signature S1).
  final LinearGradient hero;

  /// Texte et icônes sur [hero], opaques.
  final Color onHero;

  /// L'or posé sur [hero] : l'arc de l'orbite.
  final Color heroAccent;

  /// Dégradé du jour J (saphir → nuit).
  final LinearGradient celebration;
  final Color onCelebration;

  /// Or pâle du jour J : l'âge en grand, « ans » et le fond de « Souhaiter »
  /// (aussi l'âge du lendemain, sur [hero]).
  final Color dayAccent;

  /// Texte et icône du bouton plein [dayAccent] posé sur [celebration]
  /// (« Souhaiter »).
  final Color onCelebrationAction;

  /// Teintes de la pluie de pétales (S4) sur [celebration].
  final List<Color> petals;
  final TonalColors blossom;
  final TonalColors success;
  final TonalColors moonlight;

  /// Fond de la barre de navigation flottante (verre dépoli).
  final Color glass;
  final Color glassBorder;

  /// Verre de la barre du bas, à poser sous un flou de σ 24 :
  /// plus transparent que [glass] le jour, réglé la nuit pour que ses icônes
  /// restent lisibles sur ce qui passe dessous, même blanc.
  final Color floatingGlass;

  /// Reflet posé sur le verre des éléments flottants (barre du bas et son
  /// action) : plus clair en haut, transparent dès la moitié.
  final LinearGradient glassSheen;

  /// Ombre des éléments flottants : teintée en clair, aucune en sombre.
  final List<BoxShadow> floatingShadow;

  /// Dos d'un tome possédé sur le rayon d'une série, son numéro et son bord
  /// (≥ 3:1 sur la surface : le bord dessine le livre la nuit).
  final Color spine;
  final Color onSpine;
  final Color spineEdge;

  /// Un dos sur deux, d'un ton à part de [spine] ; [onSpine] dessus.
  final Color spineAlt;

  @override
  AnKiColors copyWith({
    Color? action,
    Color? onAction,
    LinearGradient? hero,
    Color? onHero,
    Color? heroAccent,
    LinearGradient? celebration,
    Color? onCelebration,
    Color? dayAccent,
    Color? onCelebrationAction,
    List<Color>? petals,
    TonalColors? blossom,
    TonalColors? success,
    TonalColors? moonlight,
    Color? glass,
    Color? glassBorder,
    Color? floatingGlass,
    LinearGradient? glassSheen,
    List<BoxShadow>? floatingShadow,
    Color? spine,
    Color? onSpine,
    Color? spineEdge,
    Color? spineAlt,
  }) {
    return AnKiColors(
      action: action ?? this.action,
      onAction: onAction ?? this.onAction,
      hero: hero ?? this.hero,
      onHero: onHero ?? this.onHero,
      heroAccent: heroAccent ?? this.heroAccent,
      celebration: celebration ?? this.celebration,
      onCelebration: onCelebration ?? this.onCelebration,
      dayAccent: dayAccent ?? this.dayAccent,
      onCelebrationAction: onCelebrationAction ?? this.onCelebrationAction,
      petals: petals ?? this.petals,
      blossom: blossom ?? this.blossom,
      success: success ?? this.success,
      moonlight: moonlight ?? this.moonlight,
      glass: glass ?? this.glass,
      glassBorder: glassBorder ?? this.glassBorder,
      floatingGlass: floatingGlass ?? this.floatingGlass,
      glassSheen: glassSheen ?? this.glassSheen,
      floatingShadow: floatingShadow ?? this.floatingShadow,
      spine: spine ?? this.spine,
      onSpine: onSpine ?? this.onSpine,
      spineEdge: spineEdge ?? this.spineEdge,
      spineAlt: spineAlt ?? this.spineAlt,
    );
  }

  @override
  AnKiColors lerp(AnKiColors? other, double t) {
    if (other == null) return this;
    return AnKiColors(
      action: Color.lerp(action, other.action, t)!,
      onAction: Color.lerp(onAction, other.onAction, t)!,
      hero: LinearGradient.lerp(hero, other.hero, t)!,
      onHero: Color.lerp(onHero, other.onHero, t)!,
      heroAccent: Color.lerp(heroAccent, other.heroAccent, t)!,
      celebration: LinearGradient.lerp(celebration, other.celebration, t)!,
      onCelebration: Color.lerp(onCelebration, other.onCelebration, t)!,
      dayAccent: Color.lerp(dayAccent, other.dayAccent, t)!,
      onCelebrationAction: Color.lerp(
        onCelebrationAction,
        other.onCelebrationAction,
        t,
      )!,
      // Même nombre de teintes dans les deux thèmes.
      petals: [
        for (final (index, color) in petals.indexed)
          Color.lerp(color, other.petals[index], t)!,
      ],
      blossom: TonalColors.lerp(blossom, other.blossom, t),
      success: TonalColors.lerp(success, other.success, t),
      moonlight: TonalColors.lerp(moonlight, other.moonlight, t),
      glass: Color.lerp(glass, other.glass, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
      floatingGlass: Color.lerp(floatingGlass, other.floatingGlass, t)!,
      glassSheen: LinearGradient.lerp(glassSheen, other.glassSheen, t)!,
      floatingShadow: BoxShadow.lerpList(
        floatingShadow,
        other.floatingShadow,
        t,
      )!,
      spine: Color.lerp(spine, other.spine, t)!,
      onSpine: Color.lerp(onSpine, other.onSpine, t)!,
      spineEdge: Color.lerp(spineEdge, other.spineEdge, t)!,
      spineAlt: Color.lerp(spineAlt, other.spineAlt, t)!,
    );
  }
}

extension AnKiColorsContextX on BuildContext {
  /// Couleurs de marque du thème courant.
  ///
  /// Repli calculé depuis le ColorScheme si l'extension est absente
  /// (ex. harnais de test sans AppTheme) : un widget ne plante jamais.
  AnKiColors get ankiColors {
    final theme = Theme.of(this);
    return theme.extension<AnKiColors>() ?? AnKiColors.from(theme.colorScheme);
  }
}
