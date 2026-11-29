import 'dart:convert';

/// Clé qui reconnaît des lignes identiques dans un fichier : leur jour, leur
/// montant et leur libellé brut, espaces réduits.
String operationIdentityKey({
  required DateTime day,
  required int amountCents,
  required String rawLabel,
}) =>
    '${day.year}-${day.month}-${day.day}|$amountCents|'
    '${rawLabel.trim().split(RegExp(r'\s+')).join(' ')}';

/// Identifiant stable d'une ligne de relevé : sa clé ([operationIdentityKey])
/// et son rang [occurrence] parmi les lignes identiques du même fichier, à
/// partir de 0. Réimporter un relevé, ou un autre qui chevauche ses dates,
/// redonne les mêmes identifiants.
///
/// FNV-1a sur 64 bits, en 16 chiffres hexadécimaux : un identifiant, pas une
/// protection (il reste dans le document chiffré).
String operationId({required String identityKey, required int occurrence}) {
  var hash = _fnvOffset;
  for (final byte in utf8.encode('$identityKey|$occurrence')) {
    hash = (hash ^ byte) * _fnvPrime;
  }
  String half(int value) => value.toRadixString(16).padLeft(8, '0');
  return half((hash >> 32) & 0xFFFFFFFF) + half(hash & 0xFFFFFFFF);
}

// Constantes de FNV-1a 64 bits ; le produit déborde sur 64 bits, comme le
// veut l'algorithme (entiers natifs de Dart, pas de cible web).
const _fnvOffset = 0xcbf29ce484222325;
const _fnvPrime = 0x100000001b3;
