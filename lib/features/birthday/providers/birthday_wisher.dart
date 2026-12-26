import 'dart:async';
import 'dart:ui';

import 'package:an_ki/core/services/messaging_apps_service.dart';
import 'package:an_ki/core/services/phone_contact_service.dart';
import 'package:an_ki/features/birthday/data/share_service.dart';
import 'package:an_ki/features/birthday/domain/contact_link.dart';
import 'package:an_ki/features/birthday/domain/wish_apps.dart';
import 'package:an_ki/features/birthday/domain/wish_failure.dart';
import 'package:an_ki/features/birthday/providers/birthday_editor.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Souhaiter un anniversaire depuis AnKi : la conversation (SMS ou WhatsApp)
/// de la personne reliée à son contact (P5), sinon une app de messagerie du
/// téléphone, puis « souhaité » dès que l'app s'ouvre ; ou l'appeler. La
/// feuille de partage du système ne sert que sans app de messagerie.
///
/// État : `AsyncLoading` tant que la feuille est ouverte, puis `AsyncData`, ou
/// `AsyncError(WishFailure)`.
class BirthdayWisher extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Envoie [message] : dans la conversation de [to] quand elle est donnée
  /// (son canal, texte prêt), sinon — ou si elle ne s'ouvre pas — par l'app
  /// que [chooseApp] rend parmi celles du téléphone (null : aucun choix). Sans
  /// app de messagerie, par la feuille de partage. L'app ouverte, ou choisie, marque souhaité l'anniversaire
  /// [birthdayId] de [year] et renvoie vrai ; la feuille fermée sans choix, ou
  /// déjà ouverte, renvoie faux. Lève [WishFailure.shareUnavailable] quand la
  /// feuille ne s'ouvre pas, pour que l'UI choisisse son message.
  Future<bool> wish({
    required String birthdayId,
    required int year,
    required String message,
    required Future<MessagingApp?> Function(List<MessagingApp> apps) chooseApp,
    Rect? origin,
    ContactLink? to,
  }) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
    if (to != null) {
      final phone = ref.read(phoneContactServiceProvider);
      final opened = to.channel == WishChannel.whatsApp
          ? await phone.sendWhatsApp(to.number, message)
          : await phone.sendSms(to.number, message);
      if (!ref.mounted) return false;
      if (opened) {
        _wished(birthdayId, year);
        return true;
      }
      // Pas d'app de SMS, WhatsApp désinstallé : les autres apps.
    }
    final messaging = ref.read(messagingAppsServiceProvider);
    final apps = await messaging.installed(wishAppPackages);
    if (!ref.mounted) return false;
    if (apps.isNotEmpty) {
      final app = await chooseApp(apps);
      if (!ref.mounted) return false;
      if (app == null) {
        state = const AsyncData(null);
        return false;
      }
      final opened = await messaging.send(app, message);
      if (!ref.mounted) return false;
      if (opened) {
        _wished(birthdayId, year);
        return true;
      }
      // Désinstallée entre-temps : la feuille du système.
    }
    ShareOutcome outcome;
    try {
      outcome = await ref
          .read(shareServiceProvider)
          .shareText(message, origin: origin);
    } on Exception {
      // Plugin absent ou erreur de la plateforme : la feuille n'a pas pu
      // s'ouvrir.
      outcome = ShareOutcome.unavailable;
    }
    if (!ref.mounted) return false;
    switch (outcome) {
      case ShareOutcome.shared:
        _wished(birthdayId, year);
        return true;
      case ShareOutcome.dismissed:
        state = const AsyncData(null);
        return false;
      case ShareOutcome.unavailable:
        state = AsyncError(WishFailure.shareUnavailable, StackTrace.current);
        throw WishFailure.shareUnavailable;
    }
  }

  /// Ouvre le composeur avec [number] (n'appelle pas tout seul) : un appel
  /// est aussi un vœu, qui marque souhaité l'anniversaire [birthdayId] de
  /// [year]. Lève [WishFailure.dialUnavailable] sans app de téléphone.
  Future<bool> dial({
    required String birthdayId,
    required int year,
    required String number,
  }) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
    final opened = await ref.read(phoneContactServiceProvider).dial(number);
    if (!ref.mounted) return false;
    if (!opened) {
      state = AsyncError(WishFailure.dialUnavailable, StackTrace.current);
      throw WishFailure.dialUnavailable;
    }
    _wished(birthdayId, year);
    return true;
  }

  void _wished(String birthdayId, int year) {
    state = const AsyncData(null);
    // Écriture optimiste : l'éditeur publie un échec éventuel.
    unawaited(
      ref.read(birthdayEditorProvider.notifier).markWished(birthdayId, year),
    );
  }
}

final birthdayWisherProvider =
    AsyncNotifierProvider.autoDispose<BirthdayWisher, void>(BirthdayWisher.new);
