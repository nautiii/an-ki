import 'dart:async';

import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/core/theme/themes.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/birthday/domain/birthday_dates.dart';
import 'package:an_ki/features/birthday/domain/birthday_wishes.dart';
import 'package:an_ki/features/birthday/domain/contact_link.dart';
import 'package:an_ki/features/birthday/domain/contact_link_failure.dart';
import 'package:an_ki/features/birthday/providers/contact_links.dart';
import 'package:an_ki/features/birthday/widgets/birthday_deletion.dart';
import 'package:an_ki/features/birthday/widgets/birthday_wish.dart';
import 'package:an_ki/features/birthday/widgets/wish_bubble.dart';
import 'package:an_ki/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Le contact d'une personne sur sa page (P5), sur opt-in : rien n'est relié
/// tant que l'utilisateur ne choisit pas un numéro dans le sélecteur du
/// système, et ce numéro reste sur ce téléphone.
///
/// - Non reliée : « Relier à un contact », avec ce qu'AnKi reçoit et où il le
///   garde, avant que le sélecteur ne s'ouvre ; ou « Relier
///   automatiquement », qui cherche le même nom dans le répertoire.
/// - Reliée : le contact et son numéro, « Souhaiter par » quand WhatsApp peut
///   le joindre, « Message » (ou « WhatsApp ») et « Appeler », sauf
///   ceux que l'en-tête (jour J) ou le vœu en retard (lendemain) portent
///   déjà tant que le vœu est à faire ; le menu change de contact ou délie
///   (avec « Annuler »).
///
/// Rien hors Android, où le sélecteur et les intents n'existent pas.
class PersonContactSection extends ConsumerWidget {
  const PersonContactSection({super.key, required this.birthday});

  final Birthday birthday;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(contactLinkSupportedProvider)) {
      return const SizedBox.shrink();
    }
    ref.listen(contactLinkerProvider, (_, next) {
      if (next case AsyncError(error: final ContactLinkFailure failure)) {
        // La snackbar survit à la page : son action ne lit pas `ref`.
        final container = ProviderScope.containerOf(context, listen: false);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              duration: MediaQuery.accessibleNavigationOf(context)
                  ? undoDelay * 2
                  : undoDelay,
              content: Text(contactLinkFailureText(context.l10n, failure)),
              // Depuis Flutter 3.44, une snackbar avec action reste sinon
              // ouverte.
              persist: false,
              action: failure == ContactLinkFailure.accessDenied
                  ? SnackBarAction(
                      label: context.l10n.openAppSettings,
                      onPressed: () => unawaited(
                        container
                            .read(contactLinkerProvider.notifier)
                            .openAppSettings(),
                      ),
                    )
                  : null,
            ),
          );
      }
    });
    // Rien tant que le stockage n'a pas répondu : « Relier » ne doit pas
    // s'offrir, un instant, à une personne déjà reliée. Rien non plus s'il
    // ne se lit pas : la liaison existe peut-être.
    if (!ref.watch(
      contactLinksProvider.select((links) => links.hasValue && !links.hasError),
    )) {
      return const SizedBox.shrink();
    }
    final link = ref.watch(contactLinkProvider(birthday.id));
    final picking = ref.watch(
      contactLinkerProvider.select((state) => state.isLoading),
    );
    // Pas deux fois le même geste sur la page : les conditions mêmes de
    // l'en-tête (« Message » et « Appeler » le jour J, `PersonHeader`) et du
    // vœu en retard (« Message » le lendemain, `_BelatedWish`).
    final today = ref.watch(todayProvider);
    final wishToday =
        birthday.daysUntilNext(today) == 0 && !birthday.isWished(today);
    final belated = birthday.isBelated(today);

    // L'écart qui suit vit ici : sans section, pas d'espace vide.
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: link == null
          ? _LinkTile(birthday: birthday, picking: picking)
          : _LinkedCard(
              birthdayId: birthday.id,
              link: link,
              picking: picking,
              showMessage: !(wishToday || belated),
              showCall: !wishToday,
            ),
    );
  }
}

/// Texte d'un échec de la liaison.
String contactLinkFailureText(
  AppLocalizations l10n,
  ContactLinkFailure failure,
) => switch (failure) {
  ContactLinkFailure.pickerUnavailable => l10n.contactLinkPickerUnavailable,
  ContactLinkFailure.storageFailed => l10n.contactLinkStorageFailed,
  ContactLinkFailure.appUnavailable => l10n.contactAppUnavailable,
  ContactLinkFailure.accessDenied => l10n.contactLinkAccessDenied,
  ContactLinkFailure.noMatch => l10n.contactLinkNoMatch,
};

const _shape = RoundedSuperellipseBorder(
  borderRadius: BorderRadius.all(Radius.circular(AppRadii.lg)),
);

/// « Relier à un contact » : la promesse dite avant le sélecteur.
class _LinkTile extends ConsumerWidget {
  const _LinkTile({required this.birthday, required this.picking});

  final Birthday birthday;
  final bool picking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: scheme.surfaceContainerLow,
      shape: _shape,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
            ),
            // Le bleu nuit : le lien aux gens.
            leading: Icon(
              Icons.person_add_alt_1_rounded,
              color: scheme.secondary,
            ),
            title: Text(l10n.contactLinkAction),
            subtitle: Text(l10n.contactLinkPrivacy),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: scheme.onSurfaceVariant,
            ),
            enabled: !picking,
            onTap: () => unawaited(
              ref.read(contactLinkerProvider.notifier).pick(birthday.id),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.xs,
              0,
              AppSpacing.xs,
              AppSpacing.xs,
            ),
            child: TextButton.icon(
              onPressed: picking
                  ? null
                  : () => unawaited(
                      ref
                          .read(contactLinkerProvider.notifier)
                          .linkByName(birthday.id, birthday.fullName),
                    ),
              icon: const Icon(Icons.search_rounded),
              label: Text(l10n.contactLinkByName),
            ),
          ),
        ],
      ),
    );
  }
}

/// Le contact relié : qui, quel numéro, et les gestes que la page ne porte
/// pas déjà ailleurs.
class _LinkedCard extends ConsumerWidget {
  const _LinkedCard({
    required this.birthdayId,
    required this.link,
    required this.picking,
    required this.showMessage,
    required this.showCall,
  });

  final String birthdayId;
  final ContactLink link;
  final bool picking;

  /// Faux quand l'en-tête (jour J) ou le vœu en retard (lendemain) porte
  /// déjà le geste.
  final bool showMessage;
  final bool showCall;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final linker = ref.read(contactLinkerProvider.notifier);
    final named = link.contactName.isNotEmpty;
    final whatsApp =
        link.channel == WishChannel.whatsApp ||
        (ref.watch(whatsAppReachesProvider(link.number)).value ?? false);

    return Material(
      color: scheme.surfaceContainerLow,
      shape: _shape,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        // Sans rangée de boutons, la carte se referme comme elle s'ouvre.
        padding: EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.xxs,
          showMessage || showCall ? AppSpacing.md : AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Icon(
                    Icons.contact_phone_rounded,
                    color: scheme.secondary,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  // Lu d'un trait : « Léa Martin, 06 12 34 56 78, Numéro gardé
                  // sur ce téléphone ».
                  child: MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          named ? link.contactName : link.number,
                          style: theme.textTheme.titleMedium,
                        ),
                        if (named)
                          Text(
                            link.number,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        Text(
                          l10n.contactLinkOnThisPhone,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                _LinkMenu(birthdayId: birthdayId, enabled: !picking),
              ],
            ),
            if (whatsApp) ...[
              const SizedBox(height: AppSpacing.sm),
              WishChannelChips(
                number: link.number,
                selected: link.channel,
                onSelected: (channel) =>
                    unawaited(linker.setChannel(birthdayId, channel)),
              ),
            ],
            if (showMessage || showCall) ...[
              const SizedBox(height: AppSpacing.sm),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                child: Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    if (showMessage)
                      FilledButton.tonalIcon(
                        style: AppTheme.tonalStyle(
                          Theme.of(context).colorScheme,
                        ),
                        onPressed: () => unawaited(linker.message(link)),
                        icon: Icon(wishIcon(link)),
                        label: Text(wishLabel(l10n, link)),
                      ),
                    if (showCall)
                      OutlinedButton.icon(
                        onPressed: () => unawaited(linker.dial(link.number)),
                        icon: const Icon(Icons.call_rounded),
                        label: Text(l10n.contactCall),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _LinkAction { change, remove }

/// « Changer de contact » et « Délier », rares : dans un menu.
class _LinkMenu extends ConsumerWidget {
  const _LinkMenu({required this.birthdayId, required this.enabled});

  final String birthdayId;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return PopupMenuButton<_LinkAction>(
      tooltip: l10n.contactLinkMenu,
      enabled: enabled,
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (action) => switch (action) {
        _LinkAction.change => unawaited(
          ref.read(contactLinkerProvider.notifier).pick(birthdayId),
        ),
        _LinkAction.remove => unawaited(_unlink(context, ref)),
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: _LinkAction.change,
          child: Text(l10n.contactLinkChange),
        ),
        PopupMenuItem(
          value: _LinkAction.remove,
          child: Text(l10n.contactLinkRemove),
        ),
      ],
    );
  }

  /// Délie tout de suite, « Annuler » rétablit : pas de confirmation pour un
  /// geste qui se défait.
  ///
  /// Tout passe par le conteneur, pas par la page : la snackbar survit à la
  /// page quittée, et « Annuler » doit encore trouver un contrôleur en vie.
  Future<void> _unlink(BuildContext context, WidgetRef ref) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final removed = await _withLinker(
      container,
      (linker) => linker.unlink(birthdayId),
    );
    if (removed == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.contactLinkRemoved),
          // Depuis Flutter 3.44, une snackbar avec action reste sinon ouverte.
          persist: false,
          action: SnackBarAction(
            label: l10n.undo,
            onPressed: () => unawaited(
              _withLinker(
                container,
                (linker) => linker.restore(birthdayId, removed),
              ).then((restored) {
                // La page a pu disparaître : l'échec se dit ici.
                if (!restored) {
                  messenger
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(content: Text(l10n.contactLinkStorageFailed)),
                    );
                }
              }),
            ),
          ),
        ),
      );
  }

  /// Lance [action] sur le contrôleur, gardé en vie jusqu'à sa fin même si
  /// la page qui l'écoutait a disparu.
  static Future<T> _withLinker<T>(
    ProviderContainer container,
    Future<T> Function(ContactLinker linker) action,
  ) {
    final keepAlive = container.listen(contactLinkerProvider, (_, _) {});
    return action(container.read(contactLinkerProvider.notifier))
        .whenComplete(keepAlive.close);
  }
}
