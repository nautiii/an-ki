import 'package:an_ki/app/modules/app_module.dart';
import 'package:an_ki/core/routing/app_routes.dart';
import 'package:an_ki/features/finances/providers/finance_data_hooks.dart';
import 'package:an_ki/features/finances/screens/finances_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

/// Finances : la feature `finances`, éteinte par défaut et réservée aux
/// comptes (décision D20). Son onglet est le bilan du mois, derrière son
/// propre verrou ; pas d'action flottante : l'import, mensuel, est dans sa
/// barre, et ne se montre que Finances ouvert.
final financesModule = AppModule(
  id: 'finances',
  alwaysOn: false,
  enabledByDefault: false,
  requiresAccount: true,
  icon: Icons.account_balance_wallet_outlined,
  selectedIcon: Icons.account_balance_wallet_rounded,
  name: (l10n) => l10n.moduleFinances,
  description: (l10n) => l10n.moduleFinancesDescription,
  rootPath: AppRoutes.finances,
  buildBranch: (_) => StatefulShellBranch(
    routes: [
      GoRoute(
        path: AppRoutes.finances,
        builder: (_, _) => const FinancesScreen(),
      ),
    ],
  ),
  // Ses mois et ses réglages, effacés avec le compte, puis la clé de ce
  // téléphone. Pas de reprise d'invité : un invité ne l'active pas.
  data: ModuleData(eraser: (ref) => ref.watch(financeDataEraserProvider)),
);
