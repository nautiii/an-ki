import 'dart:ui';

import 'package:an_ki/core/theme/anki_colors.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Destination de la [BottomBar] : icônes au repos et sélectionnée, libellé
/// (nom de l'onglet actif quand il tient entier, infobulle et nom lu), et un
/// libellé court facultatif, montré à la place du nom quand lui seul tient.
class const BottomBarDestination({
  required final IconData icon,
  required final IconData selectedIcon,
  required final String label,
  final String? shortLabel,
});

/// Flou du verre des éléments flottants : plus fort que celui des autres
/// verres, pour un reflet qui se lit.
const double _floatingBlur = 24;

// Les mesures de la barre, partagées par ses widgets et par le calcul de la
// place du nom (BottomBar._labelFits) : changer l'une change les deux.

/// Marge du verre autour des onglets.
const double _glassPadding = AppSpacing.xs;

/// Marge horizontale d'un onglet autour de son icône (et de son nom) : une
/// pastille d'icône de 48, la cible minimale. Plus large, trois onglets et le
/// bouton d'action ne laissent qu'environ 42 dp au nom sur un téléphone de
/// 366 dp : ni « Finances » ni « Anniv. » à coup sûr.
const double _itemPadding = AppSpacing.sm;

/// Écart entre deux onglets.
const double _itemGap = AppSpacing.xxs;

/// Écart entre l'icône et le nom de l'onglet actif.
const double _labelGap = AppSpacing.xs;

/// Barre de navigation flottante en verre dépoli (signature S5), « Éclosion ».
///
/// Sans état : l'appelant fournit les destinations et l'index sélectionné, et
/// reçoit l'index choisi dans [onSelected] (jamais l'index déjà sélectionné).
/// L'onglet actif s'ouvre en pastille tonale bleu nuit avec son nom, les
/// autres restent des icônes ; si le nom ne tient pas entier, son libellé
/// court le remplace (« Anniv. »), sinon l'onglet actif garde son icône
/// seule, jamais un nom coupé. Le libellé de chaque
/// destination est aussi son infobulle et ce que lisent les lecteurs d'écran.
/// [trailing] (le bouton d'action de l'onglet) se pose au bord de fin, sous
/// le pouce, et la barre au bord de départ ; sans lui, la barre est centrée.
class BottomBar extends StatelessWidget {
  const BottomBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    this.trailing,
  });

  final List<BottomBarDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget? trailing;

  /// Le nom de l'onglet actif suit le texte du téléphone jusqu'à 130 % :
  /// au-delà, il ne tiendrait plus à côté des autres onglets. L'infobulle et
  /// le lecteur d'écran le donnent à toute taille.
  static const double _maxLabelScale = 1.3;

  @override
  Widget build(BuildContext context) {
    final labelStyle =
        (Theme.of(context).textTheme.labelLarge ?? const TextStyle()).copyWith(
          fontWeight: FontWeight.w700,
        );
    final labelScaler = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: _maxLabelScale);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Ce que chaque onglet montrerait sélectionné : selon la
                  // place seule, pas selon la sélection, pour qu'un
                  // changement d'onglet anime au lieu de remonter.
                  final fitted = [
                    for (final destination in destinations)
                      _fittingLabel(
                        context,
                        destination,
                        maxWidth: constraints.maxWidth,
                        style: labelStyle,
                        scaler: labelScaler,
                      ),
                  ];
                  return Align(
                    alignment: trailing == null
                        ? AlignmentDirectional.center
                        : AlignmentDirectional.centerStart,
                    // La hauteur de la barre, pas celle de l'écran.
                    heightFactor: 1,
                    child: _Pill(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final (index, destination)
                              in destinations.indexed) ...[
                            if (index > 0) const SizedBox(width: _itemGap),
                            _BottomBarItem(
                              destination: destination,
                              isSelected: index == selectedIndex,
                              shownLabel: index == selectedIndex
                                  ? fitted[index]
                                  : null,
                              fittedLabel: fitted[index],
                              labelStyle: labelStyle,
                              labelScaler: labelScaler,
                              onTap: () {
                                if (index == selectedIndex) return;
                                HapticFeedback.selectionClick();
                                onSelected(index);
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            if (trailing case final trailing?) ...[
              const SizedBox(width: AppSpacing.sm),
              trailing,
            ],
          ],
        ),
      ),
    );
  }

  /// Ce que montrerait [destination] sélectionnée : son nom s'il tient
  /// entier dans [maxWidth], à côté des icônes des autres onglets, sinon son
  /// libellé court s'il tient, sinon rien (l'icône seule).
  String? _fittingLabel(
    BuildContext context,
    BottomBarDestination destination, {
    required double maxWidth,
    required TextStyle style,
    required TextScaler scaler,
  }) {
    for (final label in [destination.label, ?destination.shortLabel]) {
      if (_labelFits(
        context,
        label,
        maxWidth: maxWidth,
        style: style,
        scaler: scaler,
      )) {
        return label;
      }
    }
    return null;
  }

  /// Vrai si [label] tient entier dans [maxWidth], à côté des icônes des
  /// autres onglets.
  bool _labelFits(
    BuildContext context,
    String label, {
    required double maxWidth,
    required TextStyle style,
    required TextScaler scaler,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final labelWidth = painter.width.ceilToDouble();
    painter.dispose();
    final iconWidth = IconTheme.of(context).size ?? 24;
    final count = destinations.length;
    // Le verre, une pastille d'icône par onglet et leurs écarts, puis le nom.
    final needed =
        2 * _glassPadding +
        count * (iconWidth + 2 * _itemPadding) +
        (count - 1) * _itemGap +
        _labelGap +
        labelWidth;
    return needed <= maxWidth;
  }
}

/// Bouton d'action flottant : galet rond de la hauteur de la [BottomBar], un
/// aplat d'or (`AnKiColors.action`) sous le même reflet que son verre et son
/// filet, lettres nuit. Posé à côté de la barre,
/// ou seul en bas à droite quand elle est cachée ([FloatingActionArea]).
class FloatingAction extends StatelessWidget {
  const FloatingAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;

  /// Infobulle et libellé lu.
  final String label;
  final VoidCallback onPressed;

  /// La hauteur de la barre : une pastille de 48 dans son verre de 8.
  static const double _size = kMinInteractiveDimension + 2 * _glassPadding;

  @override
  Widget build(BuildContext context) {
    final colors = context.ankiColors;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onPressed,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: const CircleBorder(),
            shadows: colors.floatingShadow,
          ),
          child: Material(
            color: colors.action,
            // Le filet du verre, peint par-dessus le reflet.
            shape: CircleBorder(side: BorderSide(color: colors.glassBorder)),
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: ShapeDecoration(
                gradient: colors.glassSheen,
                shape: const CircleBorder(),
              ),
              child: InkWell(
                onTap: onPressed,
                customBorder: const CircleBorder(),
                child: SizedBox.square(
                  dimension: _size,
                  child: Icon(icon, color: colors.onAction),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [child] seul en bas à droite, aux marges de la [BottomBar] : la place de
/// la barre quand un seul onglet la cache.
class FloatingActionArea extends StatelessWidget {
  const FloatingActionArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          // La hauteur du bouton, pas celle de l'écran.
          heightFactor: 1,
          child: child,
        ),
      ),
    );
  }
}

/// Le verre de la barre : flou fort, remplissage clair, reflet en haut et
/// filet ; ses destinations par-dessus.
class _Pill extends StatelessWidget {
  const _Pill({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.ankiColors;
    const radius = BorderRadius.all(Radius.circular(AppRadii.xl));
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: const RoundedSuperellipseBorder(borderRadius: radius),
        shadows: colors.floatingShadow,
      ),
      child: ClipRSuperellipse(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: _floatingBlur,
            sigmaY: _floatingBlur,
          ),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: colors.floatingGlass,
              shape: const RoundedSuperellipseBorder(borderRadius: radius),
            ),
            child: DecoratedBox(
              decoration: ShapeDecoration(
                gradient: colors.glassSheen,
                shape: RoundedSuperellipseBorder(
                  borderRadius: radius,
                  side: BorderSide(color: colors.glassBorder),
                ),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: Padding(
                  padding: const EdgeInsets.all(_glassPadding),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Une destination : son icône dans une pastille, sélectionnée en
/// `secondaryContainer` qui s'ouvre sur [shownLabel] quand il y en a un ; le
/// libellé en infobulle et lu.
class _BottomBarItem extends StatelessWidget {
  const _BottomBarItem({
    required this.destination,
    required this.isSelected,
    required this.shownLabel,
    required this.fittedLabel,
    required this.labelStyle,
    required this.labelScaler,
    required this.onTap,
  });

  final BottomBarDestination destination;
  final bool isSelected;

  /// Le nom montré dans la pastille (onglet actif seulement) ; null : l'icône
  /// seule.
  final String? shownLabel;

  /// Ce qu'elle montrerait sélectionnée, selon la place seule : il ne change
  /// pas avec la sélection.
  final String? fittedLabel;

  /// Le style mesuré par la [BottomBar] : appliqué tel quel, sans hériter
  /// du style par défaut, pour que le nom tienne exactement dans la place
  /// calculée.
  final TextStyle labelStyle;
  final TextScaler labelScaler;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = isSelected
        ? colorScheme.onSecondaryContainer
        : colorScheme.onSurfaceVariant;
    final duration = context.motion(AppMotion.enter);
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isSelected ? destination.selectedIcon : destination.icon,
          color: color,
        ),
        if (shownLabel case final shown?) ...[
          const SizedBox(width: _labelGap),
          DefaultTextStyle(
            style: labelStyle.copyWith(color: color),
            maxLines: 1,
            softWrap: false,
            child: Text(shown, textScaler: labelScaler),
          ),
        ],
      ],
    );
    return Tooltip(
      message: destination.label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: isSelected,
        label: destination.label,
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: AnimatedContainer(
            duration: duration,
            curve: AppMotion.standard,
            // Icône de 24 : une pastille de 48 × 48, plus le nom à l'éclosion,
            // toujours haute de 48 tant que le nom (jusqu'à 130 %) y tient :
            // la barre garde la hauteur de son action, quel que soit l'onglet.
            constraints: const BoxConstraints(
              minHeight: kMinInteractiveDimension,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: _itemPadding,
              vertical: AppSpacing.xxs,
            ),
            decoration: ShapeDecoration(
              color: colorScheme.secondaryContainer.withValues(
                alpha: isSelected ? 1 : 0,
              ),
              shape: const StadiumBorder(),
            ),
            // La pastille s'élargit et découvre le nom, depuis l'icône ;
            // d'un coup sans animations (AnimatedSize refuse une durée nulle).
            // Quand la place change le nom affiché (écran partagé, taille du
            // texte), la clé remonte la pastille à sa nouvelle largeur plutôt
            // que de la faire déborder le temps de l'animation.
            child: context.reduceMotion
                ? content
                : AnimatedSize(
                    key: ValueKey(fittedLabel),
                    duration: duration,
                    curve: AppMotion.enterCurve,
                    alignment: AlignmentDirectional.centerStart,
                    child: content,
                  ),
          ),
        ),
      ),
    );
  }
}
