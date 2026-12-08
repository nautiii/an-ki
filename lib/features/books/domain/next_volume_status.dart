import 'package:an_ki/features/books/domain/edition.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/shelf.dart';

/// Ce que l'étagère dit du prochain tome d'une série.
enum NextVolumeStatus {
  /// La série est terminée et close : rien à attendre.
  complete,

  /// Un tome est paru et l'utilisateur ne l'a pas : « Tome 109 paru, vous ne
  /// l'avez pas ».
  released,

  /// Une date de sortie, au jour ou au mois, n'est pas passée.
  announced,

  /// Aucune source ne sait : « date inconnue », jamais « non annoncé ».
  unknown,
}

/// Statut du prochain tome de [entry] à [today] (seuls l'année, le mois et le
/// jour comptent ; rien ici ne lit l'horloge).
///
/// 1. Série close, ou terminée selon AniList ([endedByCatalog]) :
///    [NextVolumeStatus.complete].
/// 2. Pas d'information, ou elle est périmée ([currentNextInfo]) :
///    [NextVolumeStatus.unknown].
/// 3. La source dit « paru » : [NextVolumeStatus.released].
/// 4. Une date : [NextVolumeStatus.announced] si elle n'est pas passée (un mois
///    seul compte jusqu'à sa fin), sinon [NextVolumeStatus.released] (le tome
///    devrait être sorti).
/// 5. Sinon [NextVolumeStatus.unknown] : une annonce sans date n'apprend rien.
NextVolumeStatus nextVolumeStatus(ShelfEntry entry, DateTime today) {
  if (entry.series.complete || endedByCatalog(entry)) {
    return NextVolumeStatus.complete;
  }
  final info = currentNextInfo(entry);
  if (info == null) return NextVolumeStatus.unknown;
  if (info.status == ReleaseStatus.released) return NextVolumeStatus.released;
  final date = info.date;
  if (date == null) return NextVolumeStatus.unknown;
  return date.isOnOrAfter(today)
      ? NextVolumeStatus.announced
      : NextVolumeStatus.released;
}

/// Vrai quand [entry] est terminée sans que l'utilisateur l'ait close :
/// AniList dit l'œuvre finie en N tomes (`SeriesArtwork.lastVolume`), le
/// plus haut possédé est le N, et ni la BnF ni l'utilisateur n'ont trouvé
/// le N + 1 (paru ou daté : la série se rouvre d'elle-même ; une date
/// Google ne compte pas). Pas pour une édition nommée,
/// dont le découpage peut différer (Perfect, Grimoire), ni quand le plus
/// haut possédé dépasse N (AniList en retard). Rien n'est écrit : la série
/// reste vérifiée, chaque mois ([endedCheckInterval]).
bool endedByCatalog(ShelfEntry entry) {
  final series = entry.series;
  final lastVolume = series.artwork?.lastVolume;
  if (lastVolume == null ||
      series.edition?.name != null ||
      entry.last != lastVolume) {
    return false;
  }
  final info = currentNextInfo(entry);
  return info == null ||
      // Google se trompe de tome (dates mesurées fausses) : seule la BnF ou
      // l'utilisateur rouvre la série.
      info.source == ReleaseSource.googleBooks ||
      (info.status == ReleaseStatus.unknown && info.date == null);
}

/// Délai entre deux vérifications d'une série terminée selon AniList
/// ([endedByCatalog]) : un tome de plus reste possible (un épilogue).
const endedCheckInterval = Duration(days: 30);

/// Numéro du prochain tome de [entry], celui dont [nextVolumeStatus] parle :
/// le tome que décrit [currentNextInfo], sinon le suivant du dernier possédé
/// (1 pour une série vide) ; null pour une série close.
int? upcomingVolumeNumber(ShelfEntry entry) {
  if (entry.series.complete) return null;
  return currentNextInfo(entry)?.number ?? (entry.last ?? 0) + 1;
}

/// La couverture du prochain tome de [entry] ([currentNextInfo]) ; null
/// quand aucune source n'en a servi.
String? nextVolumeCoverUrl(ShelfEntry entry) =>
    switch (currentNextInfo(entry)?.coverUrl) {
      final url? when url.isNotEmpty => url,
      _ => null,
    };

/// Ce qu'une source a dit du prochain tome de [entry], tant que c'est encore
/// lui : un tome non possédé, au plus le suivant du dernier possédé (un trou
/// compte). Null sinon : périmée quand ce tome a été acheté, quand le
/// dernier tome a été retiré (l'information sur le 15 ne vaut plus quand on
/// n'a plus que jusqu'au 13), ou quand un catalogue l'a dite avant que la
/// série ne passe à son édition ([predatesEdition]).
NextVolumeInfo? currentNextInfo(ShelfEntry entry) {
  final info = entry.series.next;
  if (info == null ||
      entry.owned.contains(info.number) ||
      info.number > (entry.last ?? 0) + 1 ||
      predatesEdition(entry.series, info)) {
    return null;
  }
  return info;
}
