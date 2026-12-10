import 'package:an_ki/core/services/biometric_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:local_auth/local_auth.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// In-memory mock of the `local_auth` and `flutter_secure_storage` platform
/// channels so [BiometricService] can run in unit tests.
class FakeBiometricChannels {
  final Map<String, String?> storage = {};

  /// Lectures du stockage en erreur, comme une clé du Keystore indisponible.
  bool storageReadFails = false;

  /// Effacements du stockage en erreur.
  bool storageDeletesFail = false;

  /// Options Android reçues par le stockage, un élément par appel.
  final List<Map<String, Object?>> storageOptions = [];
  bool deviceSupported = true;
  List<String> availableBiometrics = const ['fingerprint'];
  bool authenticateResult = true;

  /// Arguments du dernier appel `authenticate` reçu par le plugin.
  Object? authenticateArguments;
  bool throwPlatformException = false;

  /// Le stockage sécurisé échoue à chaque appel (clé du Keystore perdue).
  bool storageFails = false;

  /// Levée par `authenticate`, comme local_auth le fait sur Android pour une
  /// invite fermée ou une empreinte bloquée : le canal simulé ne sait lever
  /// que des `PlatformException`.
  LocalAuthException? authenticateException;

  /// Levée par `getAvailableBiometrics`, comme local_auth le fait sur Android
  /// sans écran pour l'invite (`uiUnavailable`).
  LocalAuthException? availableBiometricsException;

  /// Vrai service biométrique sur ces canaux, [authenticateException] et
  /// [availableBiometricsException] comprises.
  late final BiometricService biometricService = BiometricService(
    _FakeLocalAuthentication(this),
  );

  static const _localAuth = MethodChannel('plugins.flutter.io/local_auth');
  static const _secureStorage = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );

  TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void install() {
    _messenger.setMockMethodCallHandler(_localAuth, (call) async {
      if (throwPlatformException) {
        throw PlatformException(code: 'NotAvailable');
      }
      switch (call.method) {
        case 'isDeviceSupported':
          return deviceSupported;
        case 'getAvailableBiometrics':
          return availableBiometrics;
        case 'authenticate':
          authenticateArguments = call.arguments;
          return authenticateResult;
      }
      return null;
    });

    _messenger.setMockMethodCallHandler(_secureStorage, (call) async {
      if (storageFails) throw PlatformException(code: 'Exception');
      final args = (call.arguments as Map?)?.cast<String, dynamic>() ?? {};
      final key = args['key'] as String?;
      storageOptions.add(
        (args['options'] as Map?)?.cast<String, Object?>() ?? const {},
      );
      switch (call.method) {
        case 'read':
          if (storageReadFails) throw PlatformException(code: 'keystore');
          return storage[key];
        case 'write':
          storage[key!] = args['value'] as String?;
          return null;
        case 'delete':
          if (storageDeletesFail) throw PlatformException(code: 'keystore');
          storage.remove(key);
          return null;
        case 'containsKey':
          return storage.containsKey(key);
        case 'readAll':
          return storage;
        case 'deleteAll':
          storage.clear();
          return null;
      }
      return null;
    });
  }

  void uninstall() {
    _messenger.setMockMethodCallHandler(_localAuth, null);
    _messenger.setMockMethodCallHandler(_secureStorage, null);
  }
}

/// Client local_auth qui passe par les canaux simulés, sauf quand
/// [FakeBiometricChannels.authenticateException] est posée.
class _FakeLocalAuthentication extends LocalAuthentication {
  _FakeLocalAuthentication(this._channels);

  final FakeBiometricChannels _channels;

  @override
  Future<List<BiometricType>> getAvailableBiometrics() async {
    if (_channels.availableBiometricsException case final exception?) {
      throw exception;
    }
    return super.getAvailableBiometrics();
  }

  @override
  Future<bool> authenticate({
    required String localizedReason,
    // Type élargi : `AuthMessages` n'est pas exporté par local_auth. Textes
    // ignorés : le service n'en passe pas, ceux du plugin s'appliquent.
    Iterable<Object> authMessages = const <Object>[],
    bool biometricOnly = false,
    bool sensitiveTransaction = true,
    bool persistAcrossBackgrounding = false,
  }) async {
    if (_channels.authenticateException case final exception?) {
      throw exception;
    }
    return super.authenticate(
      localizedReason: localizedReason,
      biometricOnly: biometricOnly,
      sensitiveTransaction: sensitiveTransaction,
      persistAcrossBackgrounding: persistAcrossBackgrounding,
    );
  }
}

/// A no-op [GoogleSignInPlatform] so flows that call `signOut()`/`disconnect()`
/// do not hit real platform channels. Interactive sign-in returns [account]
/// with fake tokens; without one, it is not supported.
class FakeGoogleSignInPlatform extends GoogleSignInPlatform
    with MockPlatformInterfaceMixin {
  FakeGoogleSignInPlatform({this.account, this.remembered});

  /// Compte que rend le sélecteur Google.
  final GoogleSignInUserData? account;

  /// Compte que Google connaît encore, rendu sans sélecteur.
  final GoogleSignInUserData? remembered;

  @override
  Future<void> init(InitParameters params) async {}

  @override
  Future<AuthenticationResults?>? attemptLightweightAuthentication(
    AttemptLightweightAuthenticationParameters params,
  ) async => switch (remembered) {
    final user? => AuthenticationResults(
      user: user,
      authenticationTokens: const AuthenticationTokenData(idToken: 'id-token'),
    ),
    null => null,
  };

  @override
  bool supportsAuthenticate() => true;

  @override
  Future<AuthenticationResults> authenticate(
    AuthenticateParameters params,
  ) async {
    final account = this.account;
    if (account == null) {
      throw UnimplementedError('authenticate is not supported in tests');
    }
    return AuthenticationResults(
      user: account,
      authenticationTokens: const AuthenticationTokenData(idToken: 'id-token'),
    );
  }

  @override
  bool authorizationRequiresUserInteraction() => false;

  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(
    ClientAuthorizationTokensForScopesParameters params,
  ) async =>
      (account ?? remembered) != null && params.request.promptIfUnauthorized
      ? const ClientAuthorizationTokenData(accessToken: 'access-token')
      : null;

  @override
  Future<ServerAuthorizationTokenData?> serverAuthorizationTokensForScopes(
    ServerAuthorizationTokensForScopesParameters params,
  ) async => null;

  @override
  Future<void> signOut(SignOutParams params) async {}

  @override
  Future<void> disconnect(DisconnectParams params) async {}
}
