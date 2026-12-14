import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/core/theme/themes.dart';
import 'package:an_ki/features/birthday/domain/birthday_category.dart';
import 'package:an_ki/features/birthday/domain/birthday_search.dart';
import 'package:an_ki/features/birthday/providers/birthday_provider.dart';
import 'package:an_ki/features/birthday/widgets/add_birthday_sheet.dart';
import 'package:an_ki/features/birthday/widgets/agenda_tile.dart';
import 'package:an_ki/features/birthday/widgets/category_display.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Recherche dans tout le carnet (héros compris) : par nom, filtrée par
/// groupes. Sans résultat, propose de créer la personne cherchée.
///
/// Le texte et les filtres vivent dans des providers `autoDispose` propres à
/// l'écran ([SearchScope]) : ils repartent de zéro à chaque ouverture ;
/// ouverte depuis un groupe de la page d'une personne ([initialCategoryId]),
/// elle part filtrée sur lui.
class BirthdaySearchScreen extends ConsumerStatefulWidget {
  const BirthdaySearchScreen({super.key, this.initialCategoryId});

  final String? initialCategoryId;

  @override
  ConsumerState<BirthdaySearchScreen> createState() =>
      _BirthdaySearchScreenState();
}

class _BirthdaySearchScreenState extends ConsumerState<BirthdaySearchScreen> {
  final _controller = TextEditingController();
  late final SearchScope _scope = (
    token: Object(),
    initialCategoryId: widget.initialCategoryId,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _clear() {
    _controller.clear();
    ref.read(birthdaySearchProvider(_scope).notifier).update('');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final query = ref.watch(birthdaySearchProvider(_scope));
    final filters = ref.watch(birthdayCategoryFilterProvider(_scope));
    final results = ref.watch(birthdaySearchResultsProvider(_scope));
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                0,
              ),
              child: TextField(
                controller: _controller,
                // Ouverte sur un groupe, la liste prime : pas de clavier d'emblée.
                autofocus: widget.initialCategoryId == null,
                textInputAction: TextInputAction.search,
                onChanged: ref
                    .read(birthdaySearchProvider(_scope).notifier)
                    .update,
                decoration: InputDecoration(
                  hintText: l10n.searchHint,
                  border: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(
                      Radius.circular(AppRadii.xl),
                    ),
                    borderSide: BorderSide.none,
                  ),
                  prefixIcon: IconButton(
                    onPressed: () => context.pop(),
                    tooltip: MaterialLocalizations.of(context)
                        .backButtonTooltip,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          onPressed: _clear,
                          tooltip: l10n.clearSearch,
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
            ),
            _CategoryFilters(scope: _scope, selected: filters),
            Expanded(
              child: results.isEmpty
                  ? _NoResults(
                      scope: _scope,
                      query: query.trim(),
                      hasFilters: filters.isNotEmpty,
                    )
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.gutter,
                        AppSpacing.xs,
                        AppSpacing.gutter,
                        bottomInset + AppSpacing.md,
                      ),
                      itemCount: results.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.xs),
                      itemBuilder: (context, index) => AgendaTile(
                        key: ValueKey(results[index].id),
                        birthday: results[index],
                        highlight: results[index].nameMatch(query),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Filtres par groupe (tous requis), seulement quand ils départagent : à
/// partir de deux groupes portés par les anniversaires (`groupFilters`).
class _CategoryFilters extends ConsumerWidget {
  const _CategoryFilters({required this.scope, required this.selected});

  final SearchScope scope;
  final List<String> selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<BirthdayCategory> groups = ref.watch(
      groupFiltersProvider(scope),
    );
    if (groups.isEmpty) {
      return const SizedBox(height: AppSpacing.sm);
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        spacing: AppSpacing.xs,
        children: [
          for (final group in groups)
            FilterChip(
              label: Text(group.localizedName(context)),
              selected: selected.contains(group.id),
              onSelected: (_) {
                HapticFeedback.selectionClick();
                ref
                    .read(birthdayCategoryFilterProvider(scope).notifier)
                    .toggle(group.id);
              },
            ),
        ],
      ),
    );
  }
}

/// Aucun résultat : créer la personne cherchée, ou retirer les filtres.
class _NoResults extends ConsumerWidget {
  const _NoResults({
    required this.scope,
    required this.query,
    required this.hasFilters,
  });

  final SearchScope scope;
  final String query;
  final bool hasFilters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (query.isEmpty && !hasFilters) return const SizedBox.shrink();
    final l10n = context.l10n;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        AppSpacing.xl,
        AppSpacing.gutter,
        MediaQuery.paddingOf(context).bottom + AppSpacing.md,
      ),
      child: Column(
        children: [
          Text(
            query.isEmpty ? l10n.noFilterResults : l10n.noSearchResults(query),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (query.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            FilledButton.tonalIcon(
              style: AppTheme.tonalStyle(Theme.of(context).colorScheme),
              onPressed: () => AddBirthdaySheet.show(context, name: query),
              icon: const Icon(Icons.add_rounded),
              label: Text(l10n.addNamed(query)),
            ),
          ],
          if (hasFilters) ...[
            const SizedBox(height: AppSpacing.xs),
            TextButton(
              onPressed: () => ref
                  .read(birthdayCategoryFilterProvider(scope).notifier)
                  .clear(),
              child: Text(l10n.clearFilters),
            ),
          ],
        ],
      ),
    );
  }
}
