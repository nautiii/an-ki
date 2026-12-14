import 'dart:async';

import 'package:an_ki/core/common/skeleton_box.dart';
import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/ideas/domain/idea.dart';
import 'package:an_ki/features/ideas/domain/idea_draft.dart';
import 'package:an_ki/features/ideas/domain/idea_failure.dart';
import 'package:an_ki/features/ideas/domain/person_ideas.dart';
import 'package:an_ki/features/ideas/providers/idea_editor.dart';
import 'package:an_ki/features/ideas/providers/ideas_provider.dart';
import 'package:an_ki/features/ideas/widgets/idea_failure_text.dart';
import 'package:an_ki/features/ideas/widgets/idea_inline_field.dart';
import 'package:an_ki/features/ideas/widgets/idea_sheet.dart';
import 'package:an_ki/features/ideas/widgets/idea_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// « Idées cadeaux » sur la page d'une personne (B4) : ses idées dans
/// l'ordre où elles ont été notées, « Ajouter une idée » en bas, qui devient
/// un champ (la nouvelle idée apparaît juste au-dessus), puis « Déjà offert
/// (N) », replié. Posée par `app/` dans le slot de `PersonScreen` ; elle
/// porte ses propres écarts.
class PersonIdeasSection extends ConsumerStatefulWidget {
  const PersonIdeasSection({
    super.key,
    required this.person,
    this.reveal = false,
  });

  final Birthday person;

  /// La page s'ouvre déroulée jusqu'à la section (la puce du héros) : son
  /// titre en haut de l'écran, ou aussi près que la page le permet.
  final bool reveal;

  @override
  ConsumerState<PersonIdeasSection> createState() => _PersonIdeasSectionState();
}

class _PersonIdeasSectionState extends ConsumerState<PersonIdeasSection> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _fieldKey = GlobalKey();
  bool _adding = false;
  bool _givenOpen = false;

  @override
  void initState() {
    super.initState();
    if (widget.reveal) {
      // Sans animation : la page s'ouvre déjà à cet endroit.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(Scrollable.ensureVisible(context));
      });
    }
    // Le champ vide qui perd le focus (Retour, un toucher ailleurs)
    // redevient « Ajouter une idée ».
    _focus.addListener(() {
      if (!_focus.hasFocus && _text.text.trim().isEmpty && mounted) {
        setState(() => _adding = false);
      }
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add(IdeaDraft draft) {
    final l10n = context.l10n;
    unawaited(
      ref.read(ideaEditorProvider.notifier).add(widget.person.id, draft),
    );
    unawaited(HapticFeedback.lightImpact());
    _text.clear();
    _focus.requestFocus();
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        l10n.ideaAdded,
        Directionality.of(context),
      ),
    );
    // L'idée arrive au-dessus du champ et le pousse : tout le champ reste
    // au-dessus du clavier, pas seulement son curseur.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final field = _fieldKey.currentContext;
      if (field == null || !field.mounted) return;
      unawaited(
        Scrollable.ensureVisible(
          field,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : AppMotion.enter,
        ),
      );
    });
  }

  void _openSheet(Idea idea) => unawaited(
    IdeaSheet.show(context, personName: widget.person.name, idea: idea),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final ideas = ref.watch(personIdeasProvider(widget.person.id));
    // Une écriture refusée (à l'accusé du serveur) se dit ici.
    ref.listen(ideaEditorProvider, (_, next) {
      if (next case AsyncError(error: final IdeaFailure failure)) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(failure.message(l10n))));
      }
    });

    final Widget card = switch (ideas) {
      AsyncValue(hasError: true) => _ErrorRow(
        onRetry: () => ref.invalidate(ideasProvider),
      ),
      AsyncValue(hasValue: true, :final value?) => _IdeasCard(
        person: widget.person,
        ideas: value,
        adding: _adding,
        field: IdeaInlineField(
          key: _fieldKey,
          controller: _text,
          focusNode: _focus,
          onSubmit: _add,
        ),
        onStartAdding: () => setState(() => _adding = true),
        onOpen: _openSheet,
      ),
      _ => const _LoadingRows(),
    };
    final given = ideas.value?.given ?? const <Idea>[];

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs, bottom: AppSpacing.lg),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              container: true,
              header: true,
              child: Text(l10n.ideasTitle, style: theme.textTheme.titleSmall),
            ),
            const SizedBox(height: AppSpacing.xs),
            card,
            if (given.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xxs),
              _GivenHeader(
                count: given.length,
                open: _givenOpen,
                onTap: () => setState(() => _givenOpen = !_givenOpen),
              ),
              if (_givenOpen)
                for (final idea in given)
                  GivenIdeaTile(
                    key: ValueKey(idea.id),
                    idea: idea,
                    onTap: () => _openSheet(idea),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

/// La carte des idées à offrir : la phrase d'invitation quand il n'y en a
/// pas, chaque idée, puis « Ajouter une idée » ou le champ.
class _IdeasCard extends StatelessWidget {
  const _IdeasCard({
    required this.person,
    required this.ideas,
    required this.adding,
    required this.field,
    required this.onStartAdding,
    required this.onOpen,
  });

  final Birthday person;
  final PersonIdeas ideas;
  final bool adding;
  final Widget field;
  final VoidCallback onStartAdding;
  final ValueChanged<Idea> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return _Card(
      children: [
        if (ideas.open.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.xxs,
            ),
            child: Text(
              context.l10n.ideasEmpty(person.name),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        for (final idea in ideas.open) ...[
          IdeaTile(
            key: ValueKey(idea.id),
            idea: idea,
            onTap: () => onOpen(idea),
          ),
          Divider(
            height: 1,
            indent: AppSpacing.md,
            endIndent: AppSpacing.md,
            color: scheme.outlineVariant,
          ),
        ],
        if (adding) field else _AddRow(onTap: onStartAdding),
      ],
    );
  }
}

/// La surface calme de la section, aux coins `lg`, comme la ligne des
/// rappels.
class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: const RoundedSuperellipseBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.lg)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

/// « + Ajouter une idée », dans la couleur d'action (`primary`) : l'action de
/// la section.
class _AddRow extends StatelessWidget {
  const _AddRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: Icon(Icons.add_rounded, color: primary),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    context.l10n.ideaAdd,
                    style: theme.textTheme.labelLarge?.copyWith(color: primary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// « Déjà offert (N) », repliable : la mémoire de ce qui a été offert.
class _GivenHeader extends StatelessWidget {
  const _GivenHeader({
    required this.count,
    required this.open,
    required this.onTap,
  });

  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      expanded: open,
      child: InkWell(
        onTap: onTap,
        customBorder: const RoundedSuperellipseBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.md)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: kMinInteractiveDimension,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.ideasGiven(count),
                    style: theme.textTheme.labelLarge?.copyWith(color: muted),
                  ),
                ),
                ExcludeSemantics(
                  child: Icon(
                    open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Le flux en erreur : ce qui se passe et « Réessayer » ; le reste de la page
/// vit.
class _ErrorRow extends StatelessWidget {
  const _ErrorRow({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return _Card(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.xs,
            AppSpacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.ideasUnavailable,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(onPressed: onRetry, child: Text(l10n.retry)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Deux lignes squelettes, le temps que les idées arrivent.
class _LoadingRows extends StatelessWidget {
  const _LoadingRows();

  @override
  Widget build(BuildContext context) {
    return const _Card(
      children: [
        Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SkeletonBox(height: AppSpacing.md),
              SizedBox(height: AppSpacing.sm),
              SkeletonBox(height: AppSpacing.md),
            ],
          ),
        ),
      ],
    );
  }
}
