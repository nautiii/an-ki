import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/core/services/biometric_service.dart';
import 'package:an_ki/features/auth/providers/session_providers.dart';
import 'package:an_ki/features/finances/domain/finance_lock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Verrou de Finances ([FinanceLock]) : fermé au démarrage et à chaque
/// changement de compte, ouvert par la biométrie ou le code du téléphone,
/// refermé après [relockAfter] en arrière-plan. Indépendant du verrou
/// d'empreinte de l'app, qui peut être coupé.
class FinanceLockController extends AsyncNotifier<FinanceLock> {
  /// Une invite est à l'écran : une seconde demande est ignorée.
  bool _asking = false;

  @override
  Future<FinanceLock> build() async {
    ref.watch(currentUidProvider);
    final secure = await ref
        .read(biometricServiceProvider)
        .canAuthenticateDevice();
    return FinanceLock(deviceSecure: secure);
  }

  /// Demande la biométrie ou le code du téléphone, avec le texte [reason]
  /// choisi par l'écran ; vrai si Finances s'ouvre.
  Future<bool> unlock({required String reason}) async {
    final lock = state.value;
    if (lock == null || !lock.deviceSecure || _asking) return false;
    if (lock.unlocked) return true;
    final biometrics = ref.read(biometricServiceProvider);
    _asking = true;
    try {
      final opened = await biometrics.authenticateDevice(reason: reason);
      if (!ref.mounted) return false;
      if (opened && state.value == lock) state = AsyncData(lock.opened);
      return opened;
    } finally {
      _asking = false;
    }
  }

  /// Referme Finances tout de suite.
  void lock() {
    if (state.value case final lock?) state = AsyncData(lock.closed);
  }

  /// Finances quitte l'écran (app en arrière-plan, autre onglet) : l'heure
  /// du départ est notée, la première si deux départs se suivent.
  void backgrounded() {
    if (state.value case final lock?
        when lock.unlocked && lock.backgroundedAt == null) {
      state = AsyncData(lock.backgroundedSince(ref.read(clockProvider)()));
    }
  }

  /// Finances revient à l'écran : il se referme s'il est resté absent trop
  /// longtemps ([shouldRelock]).
  void resumed() {
    if (state.value case FinanceLock(:final backgroundedAt?) && final lock) {
      final relock = shouldRelock(
        backgroundedAt: backgroundedAt,
        now: ref.read(clockProvider)(),
      );
      state = AsyncData(relock ? lock.closed : lock.opened);
    }
  }

  /// Relit le verrouillage d'écran du téléphone : l'utilisateur vient
  /// peut-être d'en créer un dans les réglages.
  void recheckDevice() => ref.invalidateSelf();
}

final financeLockProvider =
    AsyncNotifierProvider<FinanceLockController, FinanceLock>(
      FinanceLockController.new,
    );

/// Finances est ouvert, d'après une valeur à jour du verrou : pendant qu'il
/// se reconstruit (changement de compte), l'ancien « ouvert » ne compte pas.
bool isFinanceOpen(AsyncValue<FinanceLock>? lock) =>
    lock is AsyncData<FinanceLock> && lock.value.unlocked;
