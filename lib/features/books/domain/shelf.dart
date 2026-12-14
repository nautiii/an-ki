import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/series_artwork.dart';
import 'package:an_ki/features/books/domain/volume.dart';
import 'package:an_ki/features/books/domain/volume_number.dart';
import 'package:an_ki/features/books/domain/volume_ranges.dart';
import 'package:flutter/foundation.dart';

/// L'étagère : une entrée par série, plus les tomes « à classer ».
class const Shelf({
  /// Une entrée par série, dans l'ordre reçu ; à l'écran de trier.
  required final List<ShelfEntry> entries,

  /// Tomes sans série, sans numéro (ou hors de 0 à `maxVolumeNumber`), ou d'une
  /// série inconnue : le plus récent d'abord.
  required final List<Volume> unclassified,
}) {
  @override
  bool operator ==(Object other) =>
      other is Shelf &&
      listEquals(other.entries, entries) &&
      listEquals(other.unclassified, unclassified);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(entries), Object.hashAll(unclassified));
}

/// Ce que l'on possède d'une série, et ce qu'il reste à acheter.
class const ShelfEntry({
  required final Series series,

  /// Tomes numérotés de la série, par numéro puis du plus ancien au plus
  /// récent (deux éditions d'un même numéro restent toutes les deux).
  required final List<Volume> volumes,

  /// Numéros possédés, triés, sans doublon.
  required final List<int> owned,

  /// Dernier numéro possédé ; null quand on n'en possède aucun.
  final int? last,

  /// Numéros manquants entre 1 et [last].
  required final List<int> holes,

  /// Prochain tome à acheter : le premier trou, sinon [last] + 1 (1 pour une
  /// série vide). Null quand la série est terminée et sans trou.
  final int? nextToBuy,

  /// Image de la série : la couverture du dernier tome de la collection (le
  /// plus haut numéro possédé qui en a une), qui suit les achats ; sinon
  /// celle d'AniList (`artworkUrlOf`).
  final String? coverUrl,
}) {
  @override
  bool operator ==(Object other) =>
      other is ShelfEntry &&
      other.series == series &&
      listEquals(other.volumes, volumes) &&
      listEquals(other.owned, owned) &&
      other.last == last &&
      listEquals(other.holes, holes) &&
      other.nextToBuy == nextToBuy &&
      other.coverUrl == coverUrl;

  @override
  int get hashCode => Object.hash(
    series,
    Object.hashAll(volumes),
    Object.hashAll(owned),
    last,
    Object.hashAll(holes),
    nextToBuy,
    coverUrl,
  );
}

/// Range [volumes] dans leurs [series] : par série, les numéros possédés, le
/// dernier, les trous, le prochain à acheter et la couverture ; le reste est
/// « à classer ».
Shelf shelfOf(List<Series> series, List<Volume> volumes) {
  final byId = {for (final s in series) s.id: s};
  final grouped = <String, List<Volume>>{};
  final unclassified = <Volume>[];
  for (final volume in volumes) {
    final seriesId = volume.seriesId;
    // Un numéro hors de 0 à [maxVolumeNumber] (document corrompu, saisie
    // ancienne) ne doit pas créer des milliers de trous : à classer.
    if (seriesId != null && isFiled(volume) && byId.containsKey(seriesId)) {
      grouped.putIfAbsent(seriesId, () => []).add(volume);
    } else {
      unclassified.add(volume);
    }
  }
  unclassified.sort((a, b) => b.addedAt.compareTo(a.addedAt));

  return Shelf(
    entries: [
      for (final s in series) _entryOf(s, grouped[s.id] ?? const <Volume>[]),
    ],
    unclassified: unclassified,
  );
}

ShelfEntry _entryOf(Series series, List<Volume> numbered) {
  final sorted = [...numbered]
    ..sort((a, b) {
      final byNumber = a.number!.compareTo(b.number!);
      return byNumber != 0 ? byNumber : a.addedAt.compareTo(b.addedAt);
    });
  final ownedSet = sorted.map((v) => v.number!).toSet();
  final owned = ownedSet.toList();
  final last = owned.isEmpty ? null : owned.last;
  final holes = holesIn(owned);
  final int? nextToBuy;
  if (holes.isNotEmpty) {
    nextToBuy = holes.first;
  } else if (series.complete) {
    nextToBuy = null;
  } else {
    nextToBuy = (last ?? 0) + 1;
  }

  // La couverture du plus haut numéro qui en a une (de deux éditions, la
  // dernière ajoutée), sinon l'image de la série : la vignette montre où en
  // est la collection.
  String? coverUrl;
  for (final volume in sorted.reversed) {
    if (volume.imageUrl case final url? when url.isNotEmpty) {
      coverUrl = url;
      break;
    }
  }
  coverUrl ??= artworkUrlOf(series);

  return ShelfEntry(
    series: series,
    volumes: sorted,
    owned: owned,
    last: last,
    holes: holes,
    nextToBuy: nextToBuy,
    coverUrl: coverUrl,
  );
}

/// Tomes possédés de 1 au dernier : ce que compte « 3 tomes sur 3 ». Le
/// tome 0, facultatif, n'y entre pas : il n'est pas sous le dernier numéro.
int ownedThroughLast(ShelfEntry entry) =>
    entry.owned.where((number) => number >= 1).length;

/// Vrai quand [volume] se range dans sa série : une série et un numéro de 0
/// à [maxVolumeNumber] ([isVolumeNumber]). Sinon l'étagère le montre « à
/// classer ».
bool isFiled(Volume volume) {
  final number = volume.number;
  return volume.seriesId != null && number != null && isVolumeNumber(number);
}

/// Les séries que le départ des tomes [leaving] (retirés, ou rangés
/// ailleurs) laisse sans aucun tome : celles d'un tome qui part, qu'aucun
/// autre tome rangé de [volumes] ([isFiled]) ne porte plus. Une série
/// n'existe pas sans tome : elle part avec son dernier.
List<String> seriesEmptiedBy(List<Volume> volumes, Set<String> leaving) {
  final left = {
    for (final volume in volumes)
      if (leaving.contains(volume.id)) ?volume.seriesId,
  };
  final kept = {
    for (final volume in volumes)
      if (!leaving.contains(volume.id) && isFiled(volume)) ?volume.seriesId,
  };
  return [
    for (final id in left)
      if (!kept.contains(id)) id,
  ];
}

/// Le numéro où ranger un nouveau tome de [entry] faute de mieux : le
/// prochain à acheter, sinon (série terminée sans trou) le suivant du dernier.
int nextNumberOf(ShelfEntry entry) => entry.nextToBuy ?? (entry.last ?? 0) + 1;

/// Tous les tomes de [shelf], rangés ou non, le plus récemment ajouté d'abord.
List<Volume> volumesByRecency(Shelf shelf) =>
    [for (final entry in shelf.entries) ...entry.volumes, ...shelf.unclassified]
      ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
