import 'dart:async';

import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/birthday/widgets/birthday_deletion.dart';
import 'package:an_ki/features/ideas/domain/idea.dart';
import 'package:an_ki/features/ideas/domain/idea_failure.dart';
import 'package:an_ki/features/ideas/providers/idea_editor.dart';
import 'package:an_ki/features/ideas/providers/ideas_provider.dart';
import 'package:an_ki/features/ideas/widgets/idea_failure_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Ouvre le lien d'une idée hors d'AnKi ; « Impossible d'ouvrir ce lien »
/// quand aucune app ne le prend.
Future<void> openIdeaLink(BuildContext context, String url) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  final opened = await container
      .read(ideaEditorProvider.notifier)
      .openLink(url);
  if (opened) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(IdeaFailure.linkUnavailable.message(l10n))),
    );
}

/// Supprime [idea] avec « Annuler », comme une personne
/// (`deleteWithUndo`) : elle disparaît tout de suite, l'effacement ne part
/// qu'à la fermeture de la snackbar sans annulation.
void deleteIdeaWithUndo(BuildContext context, Idea idea) {
  // Tout est lu maintenant : la feuille qui supprime n'existe plus quand la
  // snackbar se ferme.
  final container = ProviderScope.containerOf(context, listen: false);
  final pending = container.read(pendingIdeaDeletionsProvider.notifier);
  final uid = container.read(currentUidProvider);
  final l10n = context.l10n;
  final accessible = MediaQuery.accessibleNavigationOf(context);

  unawaited(HapticFeedback.mediumImpact());
  pending.hide(idea.id);
  final closed = (ScaffoldMessenger.of(context)..hideCurrentSnackBar())
      .showSnackBar(
        SnackBar(
          content: Text(l10n.ideaDeleted),
          // Depuis Flutter 3.44, une snackbar avec action reste sinon ouverte.
          persist: false,
          duration: accessible ? undoDelay * 2 : undoDelay,
          action: SnackBarAction(
            label: l10n.undo,
            onPressed: () => pending.restore(idea.id),
          ),
        ),
      )
      .closed;

  unawaited(
    closed.then((reason) async {
      if (reason == SnackBarClosedReason.action) return;
      // Masquée jusqu'à la fin de l'écriture : le flux la retire de
      // lui-même, un échec la rend visible à nouveau.
      await container
          .read(ideaEditorProvider.notifier)
          .delete(idea.id, uid: uid);
      pending.restore(idea.id);
    }),
  );
}

/// Marque [idea] offerte, avec « Annuler » : elle passe sous « Déjà
/// offert ».
void markIdeaGivenWithUndo(BuildContext context, Idea idea) {
  final container = ProviderScope.containerOf(context, listen: false);
  final l10n = context.l10n;
  final accessible = MediaQuery.accessibleNavigationOf(context);

  unawaited(HapticFeedback.lightImpact());
  unawaited(container.read(ideaEditorProvider.notifier).markGiven(idea.id));
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(l10n.ideaMarkedGiven),
        persist: false,
        duration: accessible ? undoDelay * 2 : undoDelay,
        action: SnackBarAction(
          label: l10n.undo,
          onPressed: () => unawaited(
            container.read(ideaEditorProvider.notifier).unmarkGiven(idea.id),
          ),
        ),
      ),
    );
}
