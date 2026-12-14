import 'dart:async';

import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/theme/anki_colors.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/features/ideas/domain/idea.dart';
import 'package:an_ki/features/ideas/domain/idea_draft.dart';
import 'package:an_ki/features/ideas/providers/idea_editor.dart';
import 'package:an_ki/features/ideas/widgets/idea_actions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Feuille d'une idée : son texte modifiable (lien compris), « Ouvrir le
/// lien », « Marquer comme offerte » (ou « Remettre dans les idées »),
/// « Supprimer » ; « Enregistrer » n'apparaît que si le texte a changé.
class IdeaSheet extends ConsumerStatefulWidget {
  const IdeaSheet({super.key, required this.personName, required this.idea});

  /// Prénom de la personne, dans le titre.
  final String personName;
  final Idea idea;

  static Future<void> show(
    BuildContext context, {
    required String personName,
    required Idea idea,
  }) => showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => IdeaSheet(personName: personName, idea: idea),
  );

  @override
  ConsumerState<IdeaSheet> createState() => _IdeaSheetState();
}

class _IdeaSheetState extends ConsumerState<IdeaSheet> {
  late final _text = TextEditingController(text: widget.idea.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  IdeaDraft get _draft => parseIdeaText(_text.text);

  bool get _changed =>
      _draft != IdeaDraft(title: widget.idea.title, url: widget.idea.url);

  void _save() {
    final draft = _draft;
    if (!draft.isValid) return;
    unawaited(
      ref.read(ideaEditorProvider.notifier).edit(widget.idea.id, draft),
    );
    unawaited(HapticFeedback.lightImpact());
    Navigator.pop(context);
  }

  /// Ferme la feuille, puis agit depuis la page : la snackbar et son
  /// « Annuler » vivent sous elle.
  void _closeThen(void Function(BuildContext context, Idea idea) action) {
    final idea = widget.idea;
    action(context, idea);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final idea = widget.idea;
    final draft = _draft;
    const tilePadding = EdgeInsets.symmetric(horizontal: AppSpacing.lg);

    return SingleChildScrollView(
      padding: EdgeInsets.only(
        bottom: AppSpacing.md + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.ideaSheetTitle(widget.personName),
                          style: theme.textTheme.headlineSmall,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    IconButton.filledTonal(
                      onPressed: () => Navigator.pop(context),
                      tooltip: l10n.close,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _text,
                  minLines: 1,
                  maxLines: 5,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: l10n.ideaField,
                    errorText: draft.isTooLong
                        ? l10n.ideaTooLong(IdeaDraft.maxTitleLength)
                        : null,
                    counterText: draft.title.length >= IdeaDraft.counterFrom
                        ? '${draft.title.length}/${IdeaDraft.maxTitleLength}'
                        : null,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (idea.url case final url?)
            ListTile(
              contentPadding: tilePadding,
              leading: Icon(Icons.open_in_new_rounded, color: scheme.primary),
              title: Text(l10n.ideaOpenLink),
              subtitle: Text(
                idea.domain ?? url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              // Fermer d'abord : un échec s'annonce dans la snackbar de la
              // page, que la feuille cacherait.
              onTap: () => _closeThen(
                (context, _) => unawaited(openIdeaLink(context, url)),
              ),
            ),
          if (idea.isGiven)
            ListTile(
              contentPadding: tilePadding,
              leading: Icon(Icons.undo_rounded, color: scheme.onSurfaceVariant),
              title: Text(l10n.ideaUnmarkGiven),
              onTap: () {
                unawaited(
                  ref.read(ideaEditorProvider.notifier).unmarkGiven(idea.id),
                );
                Navigator.pop(context);
              },
            )
          else
            ListTile(
              contentPadding: tilePadding,
              leading: Icon(
                Icons.redeem_rounded,
                color: context.ankiColors.success.color,
              ),
              title: Text(l10n.ideaMarkGiven),
              onTap: () => _closeThen(markIdeaGivenWithUndo),
            ),
          ListTile(
            contentPadding: tilePadding,
            leading: Icon(Icons.delete_outline_rounded, color: scheme.error),
            title: Text(l10n.delete, style: TextStyle(color: scheme.error)),
            onTap: () => _closeThen(deleteIdeaWithUndo),
          ),
          if (_changed)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xs,
                AppSpacing.lg,
                0,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton(
                  onPressed: draft.isValid ? _save : null,
                  child: Text(l10n.save),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
