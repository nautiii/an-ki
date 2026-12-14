import 'dart:async';

import 'package:an_ki/core/common/anki_empty_state.dart';
import 'package:an_ki/core/constants/app_assets.dart';
import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/features/finances/providers/finance_reset.dart';
import 'package:an_ki/features/finances/domain/finance_failure.dart';
import 'package:an_ki/features/finances/providers/finance_lock_controller.dart';
import 'package:an_ki/features/finances/widgets/finance_failure_text.dart';
import 'package:an_ki/features/finances/widgets/finance_guard.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Icône d'un message plein écran de Finances.
class _MessageIcon extends StatelessWidget {
  const _MessageIcon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => Icon(
    icon,
    size: AppSpacing.xxl,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  );
}

/// Finances verrouillé : ce qui est protégé, et le bouton qui ouvre.
class FinanceLockedView extends ConsumerWidget {
  const FinanceLockedView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AnKiEmptyState(
      illustration: const _MessageIcon(Icons.lock_rounded),
      title: l10n.financeLockedTitle,
      message: l10n.financeLockedMessage,
      primaryLabel: l10n.authUnlock,
      primaryIcon: Icons.fingerprint_rounded,
      onPrimary: () => unawaited(unlockFinances(context, ref)),
    );
  }
}

/// Le téléphone n'a pas de verrouillage d'écran : Finances ne s'ouvre pas.
class FinanceNoScreenLockView extends ConsumerWidget {
  const FinanceNoScreenLockView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AnKiEmptyState(
      illustration: const _MessageIcon(Icons.phonelink_lock_rounded),
      title: l10n.financeNoScreenLockTitle,
      message: l10n.financeNoScreenLockMessage,
      primaryLabel: l10n.financeNoScreenLockDone,
      onPrimary: () => ref.read(financeLockProvider.notifier).recheckDevice(),
    );
  }
}

/// Rien d'importé : à quoi sert Finances, et comment importer un relevé.
class FinanceFirstImport extends StatelessWidget {
  const FinanceFirstImport({super.key, required this.onImport});

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return AnKiEmptyState(
      illustration: Image.asset(AppAssets.moon),
      title: l10n.financeFirstTitle,
      message: l10n.financeFirstMessage,
      primaryLabel: l10n.financeImport,
      primaryIcon: Icons.upload_file_rounded,
      onPrimary: onImport,
      footer: Text(
        l10n.financeFirstHelp,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Des opérations scellées ailleurs, rien de lisible ici : les effacer pour
/// repartir de ce téléphone.
class FinanceForeignData extends ConsumerWidget {
  const FinanceForeignData({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final erasing = ref.watch(
      financeResetProvider.select((state) => state.isLoading),
    );
    return AnKiEmptyState(
      illustration: const _MessageIcon(Icons.phonelink_erase_rounded),
      title: l10n.financeForeignTitle,
      message: l10n.financeForeignMessage,
      primaryLabel: l10n.financeStartOver,
      onPrimary: erasing
          ? null
          : () => unawaited(confirmReset(context, ref, everything: true)),
    );
  }
}

/// Lecture impossible : ce qui s'est passé, et de quoi réessayer ; quand la
/// clé de ce téléphone ne se lit plus ([FinanceFailure.keyStorage]), aussi
/// de quoi repartir de zéro, sans quoi l'écran resterait une impasse.
class FinanceLoadError extends ConsumerWidget {
  const FinanceLoadError({
    super.key,
    required this.error,
    required this.onRetry,
  });

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final canStartOver = error == FinanceFailure.keyStorage;
    final erasing = ref.watch(
      financeResetProvider.select((state) => state.isLoading),
    );
    return AnKiEmptyState(
      illustration: const _MessageIcon(Icons.sync_problem_rounded),
      title: l10n.financeErrorTitle,
      message: financeFailureText(l10n, error),
      primaryLabel: l10n.retry,
      onPrimary: onRetry,
      secondaryLabel: canStartOver ? l10n.financeStartOver : null,
      onSecondary: canStartOver && !erasing
          ? () => unawaited(confirmReset(context, ref, everything: true))
          : null,
    );
  }
}

/// Des mois scellés sur un autre téléphone, à côté de ceux qui se lisent.
class FinanceUnreadableBanner extends ConsumerWidget {
  const FinanceUnreadableBanner({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.errorContainer,
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.xs,
          AppSpacing.xs,
        ),
        child: Row(
          children: [
            Icon(
              Icons.phonelink_erase_rounded,
              color: theme.colorScheme.onErrorContainer,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                l10n.financeUnreadableMonths(count),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
            TextButton(
              onPressed: () =>
                  unawaited(confirmReset(context, ref, everything: false)),
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.onErrorContainer,
              ),
              child: Text(l10n.moduleErase),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fait confirmer l'effacement — irréversible, il vaut aussi pour l'autre
/// téléphone —, puis le lance : [everything], tout Finances et la clé de ce
/// téléphone ; sinon les mois illisibles ici. L'écran de Finances, qui
/// écoute [financeResetProvider], annonce un échec.
Future<void> confirmReset(
  BuildContext context,
  WidgetRef ref, {
  required bool everything,
}) async {
  final l10n = context.l10n;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => FinancePopupGuard(
      child: AlertDialog(
        title: Text(l10n.financeStartOverTitle),
        content: Text(l10n.financeStartOverMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.moduleErase),
          ),
        ],
      ),
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final reset = ref.read(financeResetProvider.notifier);
  unawaited(everything ? reset.startOver() : reset.eraseUnreadable());
}
