import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/services/messaging_apps_service.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Par quelle app envoyer le vœu : les apps de messagerie du téléphone, et
/// rien d'autre (la feuille du système montre aussi notes, navigateurs et
/// réseaux). En toucher une rend l'app.
class WishAppSheet extends StatelessWidget {
  const WishAppSheet({super.key, required this.apps});

  final List<MessagingApp> apps;

  /// Ouvre la feuille au-dessus des onglets ; null si elle se ferme sans
  /// choix. [navigator] est lu avant toute attente : l'écran qui a lancé le
  /// vœu a pu disparaître.
  static Future<MessagingApp?> show(
    NavigatorState navigator,
    List<MessagingApp> apps,
  ) async {
    if (!navigator.mounted) return null;
    return showModalBottomSheet<MessagingApp>(
      context: navigator.context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => WishAppSheet(apps: apps),
    );
  }

  static const double _iconSize = 40;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      // `useSafeArea` laisse le bas à la feuille.
      padding: EdgeInsets.only(
        bottom: AppSpacing.md + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: Semantics(
              header: true,
              child: Text(
                context.l10n.wishSendWith,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ),
          for (final app in apps)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
              ),
              leading: ExcludeSemantics(
                child: Image.memory(
                  app.icon,
                  width: _iconSize,
                  height: _iconSize,
                  errorBuilder: (_, _, _) =>
                      const Icon(Icons.chat_rounded, size: _iconSize),
                ),
              ),
              title: Text(app.name),
              onTap: () => Navigator.pop(context, app),
            ),
        ],
      ),
    );
  }
}
