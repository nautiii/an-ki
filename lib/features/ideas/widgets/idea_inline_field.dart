import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/features/ideas/domain/idea_draft.dart';
import 'package:material_ui/material_ui.dart';

/// Le champ d'ajout en ligne, en bas de la liste (B4, C1) : Entrée ajoute et
/// garde le clavier ouvert pour la suivante ; ✓ fait de même pour qui ne
/// trouve pas Entrée. Deux lignes au plus : un lien long défile dans le
/// champ plutôt que de cacher les idées au-dessus.
///
/// Le texte et le focus appartiennent à la section, qui sait quand le
/// replier.
class IdeaInlineField extends StatelessWidget {
  const IdeaInlineField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  /// Ajoute le brouillon, valide.
  final ValueChanged<IdeaDraft> onSubmit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) {
        final draft = parseIdeaText(value.text);
        final length = draft.title.length;
        // Relu à l'envoi : Entrée peut suivre la frappe avant le rendu.
        void submit() {
          final current = parseIdeaText(controller.text);
          if (current.isValid) onSubmit(current);
        }

        return Padding(
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            autofocus: true,
            minLines: 1,
            maxLines: 2,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: (_) => submit(),
            // Entrée garde le clavier ouvert : la suivante s'écrit aussitôt.
            onEditingComplete: () {},
            // Le champ entier au-dessus du clavier, pas seulement le curseur.
            scrollPadding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.xxl + AppSpacing.lg,
            ),
            decoration: InputDecoration(
              hintText: l10n.ideaFieldHint,
              hintMaxLines: 2,
              errorText: draft.isTooLong
                  ? l10n.ideaTooLong(IdeaDraft.maxTitleLength)
                  : null,
              counterText: length >= IdeaDraft.counterFrom
                  ? '$length/${IdeaDraft.maxTitleLength}'
                  : null,
              suffixIcon: IconButton(
                onPressed: draft.isValid ? submit : null,
                tooltip: l10n.add,
                icon: const Icon(Icons.check_rounded),
              ),
            ),
          ),
        );
      },
    );
  }
}
