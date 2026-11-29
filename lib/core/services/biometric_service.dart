import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:uuid/uuid.dart';

class BiometricService {
  BiometricService._();

  static final BiometricService instance = BiometricService._();

  final LocalAuthentication _auth = LocalAuthentication();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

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
    }
  }

  /// Lance l'authentification biométrique (Empreinte uniquement, pas de PIN).
  /// [reason] : texte de l'invite, choisi et traduit par l'UI.
  Future<bool> authenticate({required String reason}) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
      );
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
