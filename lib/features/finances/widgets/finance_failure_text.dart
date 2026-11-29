import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/l10n/app_localizations.dart';

/// Texte d'un échec de Finances ; un échec inattendu a le message générique.
String financeFailureText(AppLocalizations l10n, Object? error) =>
    switch (error) {
      FinanceFailure.signedOut => l10n.errorUnknown,
      FinanceFailure.unknownFormat => l10n.financeErrorUnknownFormat,
      FinanceFailure.emptyStatement => l10n.financeErrorEmptyStatement,
      FinanceFailure.fileTooLarge => l10n.financeErrorFileTooLarge,
      FinanceFailure.unreadableFile => l10n.financeErrorUnreadableFile,
      FinanceFailure.foreignData => l10n.financeErrorForeignData,
      FinanceFailure.firstImportOffline => l10n.financeErrorFirstImportOffline,
      FinanceFailure.undecryptable => l10n.financeErrorUndecryptable,
      FinanceFailure.keyStorage => l10n.financeErrorKeyStorage,
      FinanceFailure.storage => l10n.financeErrorStorage,
      _ => l10n.errorUnknown,
    };
