import 'dart:async';

import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/routing/app_routes.dart';
import 'package:an_ki/core/services/notification_service.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/features/auth/providers/fresh_sign_in_provider.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/birthday/domain/birthday.dart';
import 'package:an_ki/features/birthday/domain/birthdays_added.dart';
import 'package:an_ki/features/birthday/providers/birthday_additions.dart';
import 'package:an_ki/features/birthday/providers/birthday_provider.dart';
import 'package:an_ki/features/birthday/providers/contact_auto_link.dart';
import 'package:an_ki/features/birthday/widgets/birthday_deletion.dart';
import 'package:an_ki/features/reminders/domain/reminder_offer.dart';
import 'package:an_ki/features/reminders/providers/reminder_permission.dart';
import 'package:an_ki/features/reminders/widgets/reminder_offer_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Propose d'activer les rappels au moment où l'agenda prend de la valeur,
/// jamais au lancement : après un import ou les premiers anniversaires
/// saisis ([reminderOfferAfter]), et quand une connexion retrouve l'agenda
/// d'un compte (nouvel appareil). Au plus une fois par session, et
/// seulement si les notifications ne sont pas accordées.
///
/// La feuille annonce l'ajout qu'elle suit ; sans elle, l'ajout s'annonce
/// ici, par un message : combien pour un import, qui pour une saisie à la
/// main (la feuille de saisie se ferme sans un mot). Vit sous la coquille de
/// l'app : chaque connexion ouvre une nouvelle session.
class ReminderPrompt extends ConsumerStatefulWidget {
  const ReminderPrompt({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ReminderPrompt> createState() => _ReminderPromptState();
}

class _ReminderPromptState extends ConsumerState<ReminderPrompt> {
  /// La proposition de la session est faite, ou en route.
  bool _offered = false;

  /// Le premier agenda rempli de la session a été examiné.
  bool _restoreChecked = false;

  /// Ajout que la feuille doit annoncer : si elle ne s'affiche finalement
  /// pas, le message le fait.
  BirthdaysAdded? _toAnnounce;

  /// Ajout dont le message est affiché en ce moment.
  BirthdaysAdded? _shown;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _message;

  /// Proposition qu'un ajout dit par la feuille restée ouverte (« Ajouter et
  /// continuer ») a rendue due : le prochain ajout feuille fermée la fait.
  ReminderOffer? _dueOffer;

  Timer? _pending;

  @override
  void initState() {
    super.initState();
    // Lue dès l'ouverture de la session : connue au moment de décider.
    ref.listenManual(reminderPermissionProvider, (_, _) {});
    ref.listenManual(birthdayAdditionsProvider, (_, added) {
      if (added != null) _onAdded(added);
    });
    // La recherche du contact finit après le message de l'ajout : elle le
    // complète tant qu'il est affiché, sans jamais fermer un autre message
    // (« Annuler » d'une suppression, par exemple). Un ajout annoncé par une
    // feuille est relié sans un mot : sa page le montre.
    ref.listenManual(contactAutoLinksProvider, (_, added) {
      if (added == null || added != _shown) return;
      _announce(added, linked: true);
    });
    ref.listenManual(birthdaysProvider, fireImmediately: true, (_, next) {
      if (next case AsyncData(:final value)) _onBirthdays(value);
    });
  }

  @override
  void dispose() {
    _pending?.cancel();
    super.dispose();
  }

  void _onAdded(BirthdaysAdded added) {
    // Dit par la feuille restée ouverte : rien à empiler derrière elle. La
    // proposition qu'il appelle attend le prochain ajout feuille fermée.
    if (added.announced) {
      _dueOffer ??= reminderOfferAfter(added);
      return;
    }
    final offer = reminderOfferAfter(added) ?? _dueOffer;
    _dueOffer = null;
    if (offer != null && _mayOffer()) {
      _toAnnounce = added;
      _schedule(offer);
    } else {
      _announce(added);
    }
  }

  /// Agenda d'un compte ouvert par une connexion pendant cette exécution :
  /// ses anniversaires viennent d'arriver sur cet appareil.
  void _onBirthdays(List<Birthday> birthdays) {
    if (_restoreChecked || birthdays.isEmpty) return;
    _restoreChecked = true;
    final uid = ref.read(currentUidProvider);
    if (uid == null || ref.read(freshSignInProvider) != uid) return;
    if (!_mayOffer()) return;
    _schedule(
      ReminderOffer(
        reason: ReminderOfferReason.restored,
        count: birthdays.length,
      ),
    );
  }

  /// Pas encore proposé dans la session, et notifications pas accordées
  /// (ou pas encore lues : la feuille revérifie avant de s'afficher).
  bool _mayOffer() =>
      !_offered &&
      ref.read(reminderPermissionProvider).value != NotificationAccess.granted;

  /// Laisse l'écran d'ajout se fermer et l'agenda se remplir, puis propose.
  /// Une pause, pas une animation : elle vaut aussi sans animations.
  void _schedule(ReminderOffer offer) {
    _offered = true;
    _pending?.cancel();
    _pending = Timer(AppMotion.page, () => unawaited(_show(offer)));
  }

  Future<void> _show(ReminderOffer offer) async {
    // Relue au dernier moment : accordées entre-temps, rien à proposer.
    final access = await ref
        .read(reminderPermissionProvider.notifier)
        .refresh();
    if (!mounted) return;
    final added = _toAnnounce;
    _toAnnounce = null;
    if (access == NotificationAccess.granted) {
      if (added != null) _announce(added);
      return;
    }
    await ReminderOfferSheet.show(context, offer);
  }

  /// Une saisie à la main se nomme et propose « Voir », qui ouvre la page de
  /// la personne ; un import se compte. [linked] : reliée d'elle-même à son
  /// contact.
  void _announce(BirthdaysAdded added, {bool linked = false}) {
    final l10n = context.l10n;
    final snackBar = switch (added) {
      BirthdaysAdded(imported: false, :final name?, :final id?) => SnackBar(
        content: Text(
          linked ? l10n.birthdayAddedLinked(name) : l10n.birthdayAdded(name),
        ),
        // Depuis Flutter 3.44, une snackbar avec action reste sinon ouverte.
        persist: false,
        // TalkBack actif : deux fois plus de temps pour atteindre « Voir ».
        duration: MediaQuery.accessibleNavigationOf(context)
            ? undoDelay * 2
            : undoDelay,
        action: SnackBarAction(
          label: l10n.personView,
          onPressed: () {
            if (mounted) unawaited(context.push(AppRoutes.person(id)));
          },
        ),
      ),
      BirthdaysAdded(imported: false, :final name?) => SnackBar(
        content: Text(l10n.birthdayAdded(name)),
      ),
      _ => SnackBar(content: Text(l10n.birthdaysAdded(added.count))),
    };
    // Le dernier ajout remplace le message du précédent au lieu d'attendre
    // derrière lui : plusieurs saisies de suite ne font pas de file.
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final message = _message = messenger.showSnackBar(snackBar);
    _shown = added;
    unawaited(
      message.closed.then((_) {
        if (_message == message) _shown = _message = null;
      }),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
