/// Verrou de Finances, propre au module : fermé à chaque démarrage et à
/// chaque changement de compte, refermé après [relockAfter] en arrière-plan,
/// quel que soit le réglage d'empreinte de l'app.
class const FinanceLock({
  /// Le téléphone a un verrouillage d'écran (code, schéma, mot de passe ou
  /// empreinte) : sans lui, Finances ne s'ouvre pas.
  required final bool deviceSecure,

  /// Passé par l'empreinte ou le code du téléphone.
  final bool unlocked = false,

  /// Moment où l'app est passée en arrière-plan déverrouillée ; null au
  /// premier plan.
  final DateTime? backgroundedAt,
}) {
  /// Verrou ouvert, au premier plan.
  FinanceLock get opened =>
      FinanceLock(deviceSecure: deviceSecure, unlocked: true);

  /// Verrou fermé.
  FinanceLock get closed => FinanceLock(deviceSecure: deviceSecure);

  /// Passé en arrière-plan à [time], ouvert.
  FinanceLock backgroundedSince(DateTime time) => FinanceLock(
    deviceSecure: deviceSecure,
    unlocked: unlocked,
    backgroundedAt: time,
  );

  @override
  bool operator ==(Object other) =>
      other is FinanceLock &&
      other.deviceSecure == deviceSecure &&
      other.unlocked == unlocked &&
      other.backgroundedAt == backgroundedAt;

  @override
  int get hashCode => Object.hash(deviceSecure, unlocked, backgroundedAt);
}

/// Temps en arrière-plan au-delà duquel Finances se referme.
const relockAfter = Duration(minutes: 5);

/// Finances se referme au retour à [now] après être passé en arrière-plan à
/// [backgroundedAt] : au-delà de [relockAfter], ou si l'horloge a reculé
/// (elle ne dit plus combien de temps a passé).
bool shouldRelock({required DateTime backgroundedAt, required DateTime now}) =>
    now.isBefore(backgroundedAt) ||
    now.difference(backgroundedAt) >= relockAfter;
