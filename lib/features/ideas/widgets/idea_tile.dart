import 'dart:async';

import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/theme/anki_colors.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/features/ideas/domain/idea.dart';
import 'package:an_ki/features/ideas/widgets/idea_actions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

/// Une idée à offrir : son texte (2 lignes au plus, TalkBack lit tout), le
/// domaine de son lien dessous, et ↗ qui ouvre le lien. Un toucher ouvre sa
/// feuille ([onTap]).
class IdeaTile extends StatelessWidget {
  const IdeaTile({super.key, required this.idea, required this.onTap});

  final Idea idea;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final url = idea.url;
    final domain = idea.domain;

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            AppSpacing.md,
            AppSpacing.sm,
            url == null ? AppSpacing.md : AppSpacing.xxs,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      idea.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                    // Un lien seul se lit déjà par son domaine.
                    if (domain != null && idea.title.isNotEmpty)
                      Text(
                        domain,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (url != null)
                IconButton(
                  onPressed: () => unawaited(openIdeaLink(context, url)),
                  tooltip: context.l10n.ideaOpenLink,
                  color: scheme.primary,
                  icon: const Icon(Icons.open_in_new_rounded),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Une idée déjà offerte : l'icône cadeau menthe (le « fait »), son texte et
/// le mois où elle l'a été (« Décembre 2025 »). Un toucher ouvre sa feuille.
class GivenIdeaTile extends StatelessWidget {
  const GivenIdeaTile({super.key, required this.idea, required this.onTap});

  final Idea idea;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context).languageCode;
    final month = toBeginningOfSentenceCase(
      DateFormat.yMMMM(locale).format(idea.givenAt!),
      locale,
    );

    return InkWell(
      onTap: onTap,
      customBorder: const RoundedSuperellipseBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.md)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.redeem_rounded,
                  color: context.ankiColors.success.color,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      idea.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      month,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
