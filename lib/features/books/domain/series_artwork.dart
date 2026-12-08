import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/series_key.dart';
import 'package:flutter/foundation.dart';

/// Délai avant de redemander l'image d'une série qu'AniList ne connaissait
/// pas : une série récente peut y entrer entre-temps.
const artworkRetryInterval = Duration(days: 30);

/// Séries cherchées au plus à chaque ouverture de l'étagère (AniList accepte
/// 30 à 90 requêtes par minute selon l'état de son API ; au-delà, la passe
/// s'arrête).
const artworkLookupsPerOpening = 20;

/// Une œuvre qu'AniList propose pour un nom : ses titres (romaji, anglais,
/// natif, synonymes) et l'adresse de sa couverture.
class const ArtworkCandidate({
  required final List<String> titles,
  required final String? imageUrl,

  /// Le dernier tome quand AniList dit l'œuvre terminée (`FINISHED`, avec
  /// un nombre de tomes) ; null sinon.
  final int? lastVolume,

  /// Vrai pour un manga en tomes (format `MANGA`) : un roman ou un one-shot
  /// du même titre ne dit rien de la série ([lastVolumeOf] le saute).
  final bool countsVolumes = false,
}) {
  @override
  bool operator ==(Object other) =>
      other is ArtworkCandidate &&
      listEquals(other.titles, titles) &&
      other.imageUrl == imageUrl &&
      other.lastVolume == lastVolume &&
      other.countsVolumes == countsVolumes;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(titles), imageUrl, lastVolume, countsVolumes);
}

/// L'image de [series] à afficher : celle que la recherche a trouvée, même
/// sous un ancien nom (un renommage est cosmétique) ; null sinon (pas
/// cherchée, ou rien trouvé).
String? artworkUrlOf(Series series) {
  final url = series.artwork?.url;
  return url == null || url.isEmpty ? null : url;
}

/// Vrai quand l'image de [series] est à chercher à [now] : jamais cherchée,
/// ou introuvable sous un autre nom (le nouveau peut la trouver) ou depuis
/// [artworkRetryInterval]. Une image trouvée ne change plus, même après un
/// renommage, mais l'œuvre est redemandée pour savoir si elle est terminée
/// (`SeriesArtwork.lastVolume`) : une fois quand la recherche d'avant ne
/// l'a pas lu, puis tous les [artworkRetryInterval] tant qu'elle ne l'est
/// pas.
bool needsArtworkLookup(Series series, DateTime now) {
  if (seriesKey(series.name).isEmpty) return false;
  final artwork = series.artwork;
  if (artwork == null) return true;
  if (artwork.url != null) {
    if (!artwork.endChecked) return true;
    if (artwork.lastVolume != null) return false;
  } else if (artwork.forName != series.name) {
    return true;
  }
  return now.difference(artwork.checkedAt) >= artworkRetryInterval;
}

/// Le dernier tome de l'œuvre que désigne [series] parmi [candidates], quand
/// AniList la dit terminée : seulement d'un manga en tomes
/// (`countsVolumes` : ni le roman « Toradora! », ni un one-shot) dont un
/// titre entier désigne la série (pas son titre court : « Tokyo Ghoul »
/// n'est pas « Tokyo Ghoul:re ») ; le premier qui correspond décide.
int? lastVolumeOf(Series series, List<ArtworkCandidate> candidates) {
  final matches = _matcher(series);
  for (final candidate in candidates) {
    if (candidate.countsVolumes && candidate.titles.any(matches)) {
      return candidate.lastVolume;
    }
  }
  return null;
}

/// Vrai pour un titre qui désigne [series] : même clé `seriesKey` qu'une
/// des siennes, ou les mêmes lettres une fois les espaces ôtées.
bool Function(String title) _matcher(Series series) {
  final keys = {seriesKey(series.name), ...series.keys}
    ..removeWhere((key) => key.isEmpty);
  final compact = keys.map(_compact).toSet();
  return (title) {
    final key = seriesKey(title);
    return key.isNotEmpty &&
        (keys.contains(key) || compact.contains(_compact(key)));
  };
}

/// Les séries de [series] dont l'image est à chercher à [now], [limit] au
/// plus : celles jamais cherchées d'abord (une série ajoutée la veille
/// n'attend pas les relances), puis les autres, dans l'ordre reçu.
List<Series> seriesToIllustrate(
  Iterable<Series> series,
  DateTime now, {
  int limit = artworkLookupsPerOpening,
}) {
  final due = [
    for (final one in series)
      if (needsArtworkLookup(one, now)) one,
  ];
  return [
    ...due.where((one) => one.artwork == null),
    ...due.where((one) => one.artwork != null),
  ].take(limit).toList();
}

/// L'image du premier candidat dont un titre désigne [series] (même clé
/// `seriesKey` qu'une des siennes, ou les mêmes lettres une fois les espaces
/// ôtées : « SPY×FAMILY » et « Spy x Family ») ; null quand aucun : mieux
/// vaut les initiales qu'une couverture d'une autre œuvre.
///
/// Sans titre qui corresponde en entier, le titre avant son sous-titre
/// compte aussi (« Chiruran: Shinsengumi Requiem » pour « Chiruran ») : les
/// éditions françaises gardent souvent le seul nom court.
String? matchArtwork(Series series, List<ArtworkCandidate> candidates) {
  final matches = _matcher(series);

  final withImage = [
    for (final candidate in candidates)
      if (candidate.imageUrl case final url? when url.isNotEmpty)
        (url, candidate.titles),
  ];
  for (final (url, titles) in withImage) {
    if (titles.any(matches)) return url;
  }
  // Le titre court ne compte que s'il désigne une seule œuvre : plusieurs
  // (« Dragon Quest: Dai no Daibouken », « Dragon Quest: Emblem of Roto »),
  // ce serait la couverture d'un dérivé pris au hasard.
  final shortened = {
    for (final (url, titles) in withImage)
      if (titles.any((title) {
        final colon = title.indexOf(':');
        return colon > 0 && matches(title.substring(0, colon));
      }))
        url,
  };
  return shortened.length == 1 ? shortened.single : null;
}

/// [key] sans espaces ni « x » isolé entre deux mots (le « × » des titres
/// japonais) : « Malcolm X » garde son « x ».
String _compact(String key) {
  final words = key.split(' ').where((word) => word.isNotEmpty).toList();
  return [
    for (var i = 0; i < words.length; i++)
      if (words[i] != 'x' || i == 0 || i == words.length - 1) words[i],
  ].join();
}
