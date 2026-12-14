import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/routing/app_routes.dart';
import 'package:an_ki/core/theme/anki_colors.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/birthday/widgets/next_birthday.dart';
import 'package:an_ki/features/ideas/domain/person_ideas.dart';
import 'package:an_ki/features/ideas/providers/ideas_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// « 3 idées », ou « Une idée de cadeau ? » sans idée, sur le héros de
/// l'accueil la semaine avant l'anniversaire : un toucher ouvre la page de la
/// personne déroulée jusqu'à ses idées (ux B4, étape 1b).
///
/// Une pastille de 36 dp sur un voile de la couleur du texte du héros
/// (16 %), dans une cible de 48 dp. La puce ne dit jamais « aucune » à tort :
/// pendant le chargement, sa place vide, pour que la carte ne grandisse pas
/// sous le doigt ; indisponibles, rien (le héros garde son bas habituel).
class IdeasHeroChip extends ConsumerWidget {
  const IdeasHeroChip({super.key, required this.person});

  final Birthday person;

  /// Le slot du héros (`NextBirthdayCard.extra`) : la puce de J-7 à J-1
  /// ([showsGiftIdeas]), rien avant.
  static Widget? forHero(Birthday person, int daysLeft) =>
      showsGiftIdeas(daysLeft) ? IdeasHeroChip(person: person) : null;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ideas = ref.watch(personIdeasProvider(person.id));
    if (ideas.hasError) {
      return const SizedBox(height: NextBirthdayExtra.emptyHeight);
    }
    if (ideas is! AsyncData) {
      return const SizedBox(height: kMinInteractiveDimension);
    }
    final count = ideas.requireValue.open.length;
    final l10n = context.l10n;
    final onColor = context.ankiColors.onHero;
    const shape = StadiumBorder();

    return Semantics(
      button: true,
      label: count == 0
          ? l10n.ideasHeroNoneSpoken(person.name)
          : l10n.ideasHeroCountSpoken(count, person.name),
      excludeSemantics: true,
      child: InkWell(
        onTap: () => context.push(AppRoutes.personIdeas(person.id)),
        customBorder: shape,
        splashColor: onColor.withValues(alpha: 0.12),
        highlightColor: onColor.withValues(alpha: 0.08),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(
            widthFactor: 1,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: shape,
                color: onColor.withValues(alpha: 0.16),
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.sm,
                  AppSpacing.xs,
                  AppSpacing.md,
                  AppSpacing.xs,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.redeem_rounded, size: 18, color: onColor),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        count == 0
                            ? l10n.ideasHeroNone
                            : l10n.ideasHeroCount(count),
                        style: Theme.of(context).textTheme.labelLarge
                            ?.copyWith(color: onColor),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
