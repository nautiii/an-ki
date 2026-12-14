import 'dart:async';

import 'package:an_ki/core/common/anki_avatar.dart';
import 'package:an_ki/core/common/skeleton_box.dart';
import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/routing/app_routes.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/features/finances/domain/finance_lock.dart';
import 'package:an_ki/features/finances/domain/statement_import.dart';
import 'package:an_ki/features/finances/providers/finance_editor.dart';
import 'package:an_ki/features/finances/providers/finance_lock_controller.dart';
import 'package:an_ki/features/finances/providers/finance_month_view.dart';
import 'package:an_ki/features/finances/providers/finance_providers.dart';
import 'package:an_ki/features/finances/providers/finance_reset.dart';
import 'package:an_ki/features/finances/providers/statement_importer.dart';
import 'package:an_ki/features/finances/widgets/category_breakdown.dart';
import 'package:an_ki/features/finances/widgets/finance_failure_text.dart';
import 'package:an_ki/features/finances/widgets/finance_guard.dart';
import 'package:an_ki/features/finances/widgets/finance_messages.dart';
import 'package:an_ki/features/finances/widgets/import_result_sheet.dart';
import 'package:an_ki/features/finances/widgets/month_overview.dart';
import 'package:an_ki/features/finances/widgets/operation_list.dart';
import 'package:an_ki/features/user/providers/user_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Onglet Finances : derrière son verrou et sa garde ([FinanceGuard]), le
/// bilan d'un mois, ses catégories et ses opérations, importées d'un relevé
/// BoursoBank. Rien ne s'affiche ni ne se déchiffre tant qu'il est fermé.
class FinancesScreen extends ConsumerWidget {
  const FinancesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lock = ref.watch(financeLockProvider);
    final unlocked = isFinanceOpen(lock);
    // Hors de l'écran (un autre onglet, une page par-dessus), le contenu se
    // démonte : ses données déchiffrées quittent la mémoire (`autoDispose`).
    // De retour, le squelette attend que le verrou ait jugé l'absence
    // (`resumed`), puis le mois se recharge.
    final shown =
        TickerMode.valuesOf(context).enabled &&
        lock.value?.backgroundedAt == null;
    final bottom = MediaQuery.paddingOf(context).bottom;
    _announce(context, ref);

    // Un message plein écran, centré au-dessus de la barre flottante.
    Widget message(Widget child) => SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          bottom + AppSpacing.md,
        ),
        child: Center(child: child),
      ),
    );

    final Widget content = switch (lock) {
      AsyncValue(hasError: true) => message(
        FinanceLoadError(
          error: lock.error,
          onRetry: () => ref.invalidate(financeLockProvider),
        ),
      ),
      AsyncValue(value: FinanceLock(deviceSecure: false)) => message(
        const FinanceNoScreenLockView(),
      ),
      _ when unlocked && shown => _UnlockedContent(message: message),
      _ when unlocked => const _FinanceSkeleton(),
      AsyncValue(hasValue: true) => message(const FinanceLockedView()),
      _ => const SliverToBoxAdapter(child: SizedBox.shrink()),
    };

    return FinanceGuard(
      child: Scaffold(
        body: CustomScrollView(
          slivers: [
            _FinancesAppBar(unlocked: unlocked),
            content,
          ],
        ),
      ),
    );
  }
}

/// Annonce le compte rendu d'un import et les échecs d'écriture ou
/// d'effacement, depuis l'onglet toujours monté : un refus du serveur arrivé
/// Finances verrouillé se dit aussi. L'écoute garde leurs contrôleurs en vie.
void _announce(BuildContext context, WidgetRef ref) {
  void announce(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
  void announceFailure(Object? error) =>
      announce(financeFailureText(context.l10n, error));

  ref
    ..listen(statementImporterProvider, (previous, next) {
      switch (next) {
        case AsyncError(:final error):
          announceFailure(error);
        case AsyncData(value: final ImportReport report)
            when previous is AsyncLoading:
          unawaited(HapticFeedback.lightImpact());
          // Finances refermé ou quitté pendant l'import (le sélecteur de
          // fichiers ouvert plus de cinq minutes, un autre onglet) : un mot
          // sans chiffre plutôt que le compte rendu ; les opérations sont là
          // au retour.
          if (isFinanceOpen(ref.read(financeLockProvider)) &&
              TickerMode.valuesOf(context).enabled) {
            unawaited(ImportResultSheet.show(context, report));
          } else {
            announce(context.l10n.financeImported);
          }
        default:
      }
    })
    ..listen(financeEditorProvider, (_, next) {
      if (next case AsyncError(:final error)) announceFailure(error);
    })
    ..listen(financeResetProvider, (_, next) {
      if (next case AsyncError(:final error)) announceFailure(error);
    });
}

/// Barre épinglée : le titre ; déverrouillé, l'import et le verrou ; les
/// réglages.
class _FinancesAppBar extends ConsumerWidget {
  const _FinancesAppBar({required this.unlocked});

  final bool unlocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final name = ref.watch(greetingNameProvider);
    final importing = ref.watch(
      statementImporterProvider.select((state) => state.isLoading),
    );
    return SliverAppBar(
      pinned: true,
      centerTitle: false,
      backgroundColor: Theme.of(context).colorScheme.surface,
      titleSpacing: AppSpacing.gutter,
      title: Text(l10n.moduleFinances),
      actions: [
        if (unlocked) ...[
          IconButton(
            onPressed: importing ? null : () => unawaited(_import(ref)),
            tooltip: l10n.financeImport,
            icon: const Icon(Icons.upload_file_rounded),
          ),
          IconButton(
            onPressed: () {
              HapticFeedback.selectionClick();
              ref.read(financeLockProvider.notifier).lock();
            },
            tooltip: l10n.financeLock,
            icon: const Icon(Icons.lock_outline_rounded),
          ),
        ],
        IconButton(
          onPressed: () => unawaited(context.push(AppRoutes.settings)),
          tooltip: l10n.settings,
          icon: AnKiAvatar(name: name ?? '', radius: 16),
        ),
        const SizedBox(width: AppSpacing.xs),
      ],
    );
  }
}

/// Lance l'import d'un relevé ; son compte rendu et ses échecs s'annoncent
/// depuis l'écran ([_UnlockedContent]).
Future<void> _import(WidgetRef ref) =>
    ref.read(statementImporterProvider.notifier).pickAndImport();

/// Finances ouvert : rien d'importé, des données d'un autre téléphone, une
/// erreur, ou le mois.
class _UnlockedContent extends ConsumerWidget {
  const _UnlockedContent({required this.message});

  final Widget Function(Widget child) message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vault = ref.watch(financeVaultProvider);
    final view = ref.watch(financeMonthViewProvider);
    void retry() => ref.invalidate(financeKeyProvider);

    return switch ((vault, view)) {
      (AsyncValue(hasError: true), _) => message(
        FinanceLoadError(error: vault.error, onRetry: retry),
      ),
      (AsyncValue(value: final vault?), _) when vault.isEmpty => message(
        FinanceFirstImport(onImport: () => unawaited(_import(ref))),
      ),
      (AsyncValue(value: final vault?), _) when vault.isForeign => message(
        const FinanceForeignData(),
      ),
      (_, AsyncValue(hasError: true)) => message(
        FinanceLoadError(error: view.error, onRetry: retry),
      ),
      (_, AsyncValue(hasValue: true, value: final view)) when view != null =>
        SliverMainAxisGroup(
          slivers: [
            if (view.unreadableMonths > 0)
              SliverToBoxAdapter(
                child: FinanceUnreadableBanner(count: view.unreadableMonths),
              ),
            SliverToBoxAdapter(child: MonthHeader(view: view)),
            SliverToBoxAdapter(child: MonthSummaryCard(view: view)),
            SliverToBoxAdapter(child: CategoryBreakdown(view: view)),
            OperationListSliver(view: view),
            // Place de la barre de navigation flottante, puis une respiration.
            SliverToBoxAdapter(
              child: SizedBox(
                height: MediaQuery.paddingOf(context).bottom + AppSpacing.md,
              ),
            ),
          ],
        ),
      _ => const _FinanceSkeleton(),
    };
  }
}

/// Chargement : la forme du bilan et de quelques lignes.
class _FinanceSkeleton extends StatelessWidget {
  const _FinanceSkeleton();

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.all(AppSpacing.md),
    sliver: SliverList.list(
      children: [
        Semantics(
          label: context.l10n.financeLoading,
          child: const SkeletonBox(height: 160, radius: AppRadii.lg),
        ),
        for (var i = 0; i < 4; i++) ...[
          const SizedBox(height: AppSpacing.md),
          const ExcludeSemantics(child: SkeletonBox(height: 48)),
        ],
      ],
    ),
  );
}
