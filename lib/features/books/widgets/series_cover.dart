import 'package:an_ki/core/common/anki_avatar.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/features/books/domain/cover_status.dart';
import 'package:an_ki/features/books/providers/cover_images.dart';
import 'package:an_ki/features/books/widgets/cover_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Couverture d'une série ou d'un tome, au format d'un livre (2:3).
///
/// L'image passe par le cache du téléphone ([CoverImage]) : téléchargée une
/// fois, puis lue du disque, décodée à la taille affichée.
///
/// Quand l'adresse change, l'image d'avant reste affichée jusqu'à ce que la
/// nouvelle soit prête ; pour une autre série ([name]), la jaquette.
///
/// Sans image, ou tant qu'elle n'est pas chargée (hors ligne sans copie :
/// jamais), une « jaquette » tonale : à partir de 72 dp le nom composé en haut,
/// en dessous les initiales, avec la pliure côté dos et le bandeau du bas dès
/// 48 dp. Un repli qui reste un livre, jamais un trou ni une icône d'erreur.
/// Décorative : le nom est lu à côté.
///
/// Un tome sans couverture ([placeholder]) montre à la place l'aplat du
/// livre et ses marques, sans nom : une loupe tant que sa couverture n'a pas
/// été cherchée jusqu'au bout, une image barrée quand aucune source n'en a.
class SeriesCover extends ConsumerWidget {
  const SeriesCover({
    super.key,
    required this.name,
    this.imageUrl,
    this.width = defaultWidth,
    this.onTonal = false,
    this.placeholder,
  });

  final String name;
  final String? imageUrl;
  final double width;

  /// Posée sur un conteneur tonal (`secondaryContainer`) : le repli prend la
  /// toile et l'encre `primary`, sinon il s'y fondrait.
  final bool onTonal;

  /// Le repli d'un tome sans couverture (`coverStatusOf`) ; null : la
  /// jaquette au nom de la série.
  final CoverStatus? placeholder;

  /// Largeur dans une ligne de l'étagère.
  static const double defaultWidth = 56;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final background = onTonal
        ? colorScheme.surface
        : colorScheme.secondaryContainer;
    final ink = onTonal
        ? colorScheme.primary
        : colorScheme.onSecondaryContainer;
    final radius = BorderRadius.all(
      Radius.circular(
        width >= 96
            ? AppRadii.md
            : width >= 48
            ? AppRadii.sm
            : AppRadii.xs,
      ),
    );
    final fallback = switch (placeholder) {
      final status? => _Placeholder(
        status: status,
        width: width,
        background: background,
        ink: ink,
      ),
      null when width >= 72 => _Jacket(
        name: name,
        width: width,
        background: background,
        ink: ink,
      ),
      null => _Initials(
        name: name,
        width: width,
        background: background,
        ink: ink,
      ),
    };
    final url = imageUrl;

    return ExcludeSemantics(
      child: ClipRSuperellipse(
        borderRadius: radius,
        child: SizedBox(
          width: width,
          height: width * 1.5,
          child: url == null || url.isEmpty
              ? fallback
              // Le repli dessous, l'image par-dessus : visible tant qu'elle
              // n'est pas là, ou en échec. Quand l'adresse change, l'image
              // d'avant reste jusqu'à ce que la nouvelle soit prête : jamais
              // de repli entre deux couvertures.
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    fallback,
                    Image(
                      // Une autre série (ligne d'une liste filtrée) : un autre
                      // élément, la jaquette tant que sa couverture manque,
                      // jamais celle de la série d'avant.
                      key: ValueKey(name),
                      image: ResizeImage(
                        CoverImage(url, ref.watch(coverLoaderProvider)),
                        width: (width * MediaQuery.devicePixelRatioOf(context))
                            .round(),
                      ),
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Pliure côté dos et bandeau du bas : ce qui fait d'un aplat un livre.
class _BookMarks extends StatelessWidget {
  const _BookMarks({required this.ink, required this.fold, required this.band});

  final Color ink;
  final double fold;
  final double band;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          width: fold,
          child: ColoredBox(color: ink.withValues(alpha: 0.08)),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: band,
          child: ColoredBox(color: ink.withValues(alpha: 0.75)),
        ),
      ],
    );
  }
}

/// Repli d'un tome sans couverture : l'aplat du livre, ses marques dès
/// 48 dp, et au centre une loupe (en recherche) ou une image barrée
/// (introuvable), plus discrète.
class _Placeholder extends StatelessWidget {
  const _Placeholder({
    required this.status,
    required this.width,
    required this.background,
    required this.ink,
  });

  final CoverStatus status;
  final double width;
  final Color background;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      switch (status) {
        CoverStatus.searching => Icons.image_search_rounded,
        CoverStatus.missing => Icons.hide_image_rounded,
      },
      size: (width * 0.4).clamp(16, 48),
      color: switch (status) {
        CoverStatus.searching => ink,
        CoverStatus.missing => ink.withValues(alpha: 0.6),
      },
    );
    return ColoredBox(
      color: background,
      child: width >= 48
          ? Stack(
              fit: StackFit.expand,
              children: [
                _BookMarks(ink: ink, fold: width * 0.06, band: width * 0.08),
                Center(child: icon),
              ],
            )
          : Center(child: icon),
    );
  }
}

/// Les initiales au centre (un livre sans titre : une icône de livre).
class _Initials extends StatelessWidget {
  const _Initials({
    required this.name,
    required this.width,
    required this.background,
    required this.ink,
  });

  final String name;
  final double width;
  final Color background;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final initials = AnKiAvatar.initialsOf(name);
    final textTheme = Theme.of(context).textTheme;
    final book = width >= 48;
    final mark = Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxs),
        child: FittedBox(
          child: initials.isEmpty
              ? Icon(Icons.menu_book_rounded, color: ink)
              : Text(
                  initials,
                  // L'échelle du texte ne grandit pas la vignette : les
                  // initiales tiennent dans la couverture, à toute taille.
                  textScaler: TextScaler.noScaling,
                  style: (book ? textTheme.titleLarge : textTheme.titleMedium)
                      ?.copyWith(color: ink, fontWeight: FontWeight.w700),
                ),
        ),
      ),
    );
    return ColoredBox(
      color: background,
      child: book
          ? Stack(
              fit: StackFit.expand,
              children: [
                _BookMarks(
                  ink: ink,
                  fold: AppSpacing.xxs,
                  band: AppSpacing.xxs,
                ),
                mark,
              ],
            )
          : mark,
    );
  }
}

/// Grande couverture sans image : le nom composé comme un vrai titre.
class _Jacket extends StatelessWidget {
  const _Jacket({
    required this.name,
    required this.width,
    required this.background,
    required this.ink,
  });

  final String name;
  final double width;
  final Color background;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final big = width >= 136;
    final pad = big ? AppSpacing.md : AppSpacing.xs;
    final band = big ? AppSpacing.xs : AppSpacing.xxs;
    final fold = big ? AppSpacing.xs : AppSpacing.xxs;
    return ColoredBox(
      color: background,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _BookMarks(ink: ink, fold: fold, band: band),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              pad + fold / 2,
              pad,
              pad,
              pad + band,
            ),
            // Un livre sans titre (inconnu des catalogues) : une icône de
            // livre, comme en petit, plutôt qu'un aplat vide.
            child: name.trim().isEmpty
                ? Center(
                    child: Icon(
                      Icons.menu_book_rounded,
                      color: ink,
                      size: width / 3,
                    ),
                  )
                : Align(
                    alignment: AlignmentDirectional.topStart,
                    child: Text(
                      name,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      textScaler: TextScaler.noScaling,
                      style: (big ? textTheme.titleLarge : textTheme.titleSmall)
                          ?.copyWith(
                            color: ink,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
