import 'package:an_ki/features/ideas/domain/idea_failure.dart';
import 'package:an_ki/l10n/app_localizations.dart';

/// Les mots d'un échec autour des idées : ce qui s'est passé, et quoi faire.
extension IdeaFailureText on IdeaFailure {
  String message(AppLocalizations l10n) => switch (this) {
    IdeaFailure.failed => l10n.errorSavingIdea,
    IdeaFailure.linkUnavailable => l10n.ideaLinkUnavailable,
  };
}
