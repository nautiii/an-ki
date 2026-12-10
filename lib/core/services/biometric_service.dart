import 'package:an_ki/core/services/device_secure_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:uuid/uuid.dart';

class BiometricService {
  @visibleForTesting
  BiometricService(this._auth);

  BiometricService._() : _auth = LocalAuthentication();

  static final BiometricService instance = BiometricService._();

  /// Codes de local_auth qui disent une invite fermée sans échec : par
  /// l'utilisateur, par le système (app passée en arrière-plan), par
  /// l'expiration, parce qu'une autre invite est déjà ouverte, ou par un
  /// repli demandé (iOS : « Saisir le code » après un échec ; AnKi n'en offre
  /// pas, l'écran garde ses autres connexions).
  static const _dismissals = {
    LocalAuthExceptionCode.userCanceled,
    LocalAuthExceptionCode.systemCanceled,
    LocalAuthExceptionCode.timeout,
    LocalAuthExceptionCode.userRequestedFallback,
    LocalAuthExceptionCode.authInProgress,
  };

  final LocalAuthentication _auth;
  final FlutterSecureStorage _storage = deviceSecureStorage;

  static const String _biometricTokenKey = 'biometric_auth_token';
  static const String _userIdKey = 'biometric_user_id';

  /// Vérifie si l'authentification par empreinte digitale est disponible.
  Future<bool> canUseFingerprint() async {
    try {
      final bool isSupported = await _auth.isDeviceSupported();
      if (!isSupported) return false;

      final bool canCheck = await _auth.canCheckBiometrics;
      if (!canCheck) return false;

      final List<BiometricType> availableBiometrics = await _auth
          .getAvailableBiometrics();

      // On cible uniquement les empreintes (souvent classées en 'strong' sur Android 12+)
      return availableBiometrics.contains(BiometricType.fingerprint) ||
          availableBiometrics.contains(BiometricType.strong);
    } on PlatformException {
      return false;
    } on LocalAuthException {
      // Sans écran pour l'invite (`uiUnavailable`) : pas d'empreinte ici.
      return false;
    }
  }

  /// Lance l'authentification biométrique (Empreinte uniquement, pas de PIN).
  /// [reason] : texte de l'invite, choisi et traduit par l'UI. Faux pour une
  /// empreinte refusée ou une invite fermée ([_dismissals]) ; lève
  /// `LocalAuthException` quand l'empreinte ne peut pas servir (trop
  /// d'essais, doigt retiré, capteur indisponible), pour que l'écran le dise.
  Future<bool> authenticate({required String reason}) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
      );
    } on LocalAuthException catch (error) {
      if (_dismissals.contains(error.code)) return false;
      rethrow;
    } on PlatformException {
      return false;
    }
  }

  /// Le téléphone a un verrouillage d'écran : code, schéma, mot de passe ou
  /// biométrie.
  Future<bool> canAuthenticateDevice() async {
    try {
      return await _auth.isDeviceSupported();
    } on Exception {
      return false;
    }
  }

  /// Demande la biométrie, ou à défaut le code du téléphone. [reason] :
  /// texte de l'invite, choisi et traduit par l'UI. Faux pour un refus, une
  /// annulation ou une erreur : local_auth les lève en `LocalAuthException`
  /// (annulée, expirée, trop d'essais), pas en `PlatformException`.
  Future<bool> authenticateDevice({required String reason}) async {
    try {
      return await _auth.authenticate(localizedReason: reason);
    } on Exception {
      return false;
    }
  }

  /// Génère un nouveau token unique.
  String generateToken() {
    return const Uuid().v4();
  }

  /// Enregistre le token et l'ID utilisateur dans le stockage sécurisé.
  Future<void> saveBiometricData(String userId, String token) async {
    await _storage.write(key: _biometricTokenKey, value: token);
    await _storage.write(key: _userIdKey, value: userId);
  }

  /// Récupère le token stocké localement.
  Future<String?> getStoredToken() async {
    return await _storage.read(key: _biometricTokenKey);
  }

  /// Récupère l'ID utilisateur associé au token.
  Future<String?> getStoredUserId() async {
    return await _storage.read(key: _userIdKey);
  }

  /// Supprime les données biométriques locales.
  Future<void> clearBiometricData() async {
    await _storage.delete(key: _biometricTokenKey);
    await _storage.delete(key: _userIdKey);
  }
}

/// Service biométrique, lu par les features à travers ce provider.
final biometricServiceProvider = Provider<BiometricService>(
  (ref) => BiometricService.instance,
);

/// Empreinte utilisable sur ce téléphone. Relue par chaque écran qui la
/// demande : un doigt a pu être enregistré entre-temps dans les réglages.
final fingerprintAvailableProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(biometricServiceProvider).canUseFingerprint(),
);
