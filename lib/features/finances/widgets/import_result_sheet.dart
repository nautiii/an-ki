import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/features/finances/domain/statement_import.dart';
import 'package:flutter/material.dart';

/// Compte rendu d'un import : ce qui est arrivé, ce qui reste à faire, et le
/// rappel que le fichier reste en clair dans les téléchargements.
class ImportResultSheet extends StatelessWidget {
  const ImportResultSheet({super.key, required this.report});

  final ImportReport report;

  static Future<void> show(BuildContext context, ImportReport report) =>
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => ImportResultSheet(report: report),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lines = [
      l10n.financeImportAdded(report.added),
      if (report.alreadyKnown > 0) l10n.financeImportKnown(report.alreadyKnown),
      if (report.uncategorized > 0)
        l10n.financeImportUncategorized(report.uncategorized),
      if (report.tooOld > 0) l10n.financeImportTooOld(report.tooOld),
      if (report.skipped > 0) l10n.financeImportSkipped(report.skipped),
    ];

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.financeImported,
                style: theme.textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(line, style: theme.textTheme.bodyLarge),
              ),
            const SizedBox(height: AppSpacing.sm),
            Card(
              color: scheme.tertiaryContainer,
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.folder_delete_rounded,
                      color: scheme.onTertiaryContainer,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        l10n.financeImportFileNote,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.financeImportDone),
            ),
          ],
        ),
      ),
    );
  }
}
