import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stockage chiffré de ce téléphone, partagé par le jeton de l'empreinte, les
/// réglages de l'appareil et les liaisons aux contacts. Sur Android, une
/// lecture en erreur n'efface rien (`resetOnError: false`) : par défaut, le
/// plugin vide la valeur lue, voire tout le stockage, pour une clé du
/// Keystore un instant indisponible. L'erreur remonte, chaque appelant
/// décide quoi en faire.
///
/// Même stockage que les options par défaut (pas d'espace de noms) : les
/// valeurs déjà écrites restent lisibles. Le plugin relit ses options à
/// chaque appel, et un seul appel avec `resetOnError` vrai suffirait à tout
/// effacer : tout accès à ce stockage passe par cette constante.
const deviceSecureStorage = FlutterSecureStorage(
  aOptions: AndroidOptions(resetOnError: false),
);
