import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Bloc des réglages : son titre, annoncé comme tel par TalkBack, puis ses
/// lignes dans un même conteneur arrondi, séparées d'un filet. Chaque ligne
/// garde son propre nœud d'accessibilité.
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        ),
        Card(
          // Une carte fusionne d'office ses descendants en un seul nœud :
          // TalkBack lirait toutes les lignes comme un unique bouton.
          semanticContainer: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, child) in children.indexed) ...[
                if (index > 0)
                  const Divider(
                    height: 1,
                    indent: AppSpacing.md,
                    endIndent: AppSpacing.md,
                  ),
                child,
              ],
            ],
          ),
        ),
      ],
    );
  }
}
