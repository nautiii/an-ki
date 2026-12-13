import 'package:an_ki/features/books/domain/isbn.dart';
import 'package:an_ki/features/books/domain/release_date.dart';
import 'package:an_ki/features/books/domain/volume.dart';

// Rattrapage : un tome scanné reste incomplet quand un catalogue ne le
// connaissait pas encore (la notice de la BnF arrive souvent quelques jours
// après la sortie, Google l'ajoute plus tard encore) ou qu'il n'a pas pu
// répondre. Il est redemandé à quelques âges, puis laissé ; « tirer pour
// actualiser » sur sa série le redemande sans attendre.

/// Âges (depuis l'ajout) auxquels un tome incomplet est redemandé ; au-delà
/// du dernier, plus rien.
///
/// La première relance, quelques heures après : un scan en rafale laisse des
/// couvertures que les catalogues n'ont pas données sur le moment.
const refreshAges = [
  Duration(hours: 6),
  Duration(days: 2),
  Duration(days: 7),
  Duration(days: 30),
];

/// Tomes rattrapés au plus par passe : la BnF a déjà refusé des rafales.
const refreshesPerPass = 20;

/// Jour où comptent les sources de couverture d'aujourd'hui (la BnF, puis
/// Decitre, puis Google) : un tome sans image vérifié avant, avec moins de
/// sources (éventuellement par la version d'avant encore installée), est
/// redemandé une fois, à partir de ce jour : le lendemain de la livraison,
/// pour qu'une vérification faite le jour même par la version d'avant ne
/// lui ôte pas cette chance.
final coverSourcesSince = DateTime(2026, 12, 8);

/// Vrai quand il manque quelque chose à [volume] qu'un catalogue pourrait
/// donner : il est introuvable, ou trouvé sans couverture, sans date au jour,
/// ou sans série et numéro (« à classer »).
bool isIncomplete(Volume volume) => switch (volume.lookup) {
  LookupState.pending => false,
  LookupState.notFound => true,
  LookupState.found =>
    (volume.imageUrl ?? '').isEmpty ||
        !hasReleaseDay(volume.publishedDate) ||
        volume.seriesId == null ||
        volume.number == null,
};

/// Vrai quand [published] donne le jour (`2026-05-20`).
bool hasReleaseDay(String? published) =>
    ReleaseDate.tryParse(published ?? '')?.day != null;

/// Vrai quand [volume] est à redemander aux catalogues à [now] : un tome
/// scanné ([isIncomplete]) jamais interrogé jusqu'au bout
/// (`coverCheckedAt`), ou qui a passé un des [refreshAges] depuis la
/// dernière fois ; une fois aussi, à partir de [coverSourcesSince], un tome
/// sans image vérifié avant (avant ce jour, rien : une vérification d'avant
/// ne le relancerait pas en boucle).
bool needsRefresh(Volume volume, DateTime now) {
  final isbn = volume.isbn;
  if (isbn == null || !isBookIsbn(isbn) || !isIncomplete(volume)) return false;
  final checked = volume.coverCheckedAt;
  if (checked == null) return true;
  if (volume.lookup == LookupState.found &&
      (volume.imageUrl ?? '').isEmpty &&
      !now.isBefore(coverSourcesSince) &&
      checked.isBefore(coverSourcesSince)) {
    return true;
  }
  for (final age in refreshAges) {
    final due = volume.addedAt.add(age);
    if (!now.isBefore(due) && checked.isBefore(due)) return true;
  }
  return false;
}

/// Les tomes de [volumes] à redemander à [now] ([needsRefresh]), les plus
/// récemment ajoutés d'abord, [limit] au plus.
List<Volume> volumesToRefresh(
  Iterable<Volume> volumes,
  DateTime now, {
  int limit = refreshesPerPass,
}) {
  final due = [
    for (final volume in volumes)
      if (needsRefresh(volume, now)) volume,
  ]..sort((a, b) => b.addedAt.compareTo(a.addedAt));
  return due.take(limit).toList();
}

/// Les tomes de la série [seriesId] qu'un catalogue pourrait compléter
/// ([isIncomplete], avec un ISBN de livre), sans attendre leurs âges : « tirer
/// pour actualiser » sur la série. Ceux sans couverture d'abord, puis les
/// moins récemment vérifiés (jamais : en tête), puis les plus récemment
/// ajoutés ; [limit] au plus. Un tome vérifié depuis moins de [recentCheck]
/// à [now] est laissé : chaque tirage avance dans la série au lieu de
/// redemander ce qu'une passe vient de régler.
List<Volume> seriesVolumesToRefresh(
  Iterable<Volume> volumes,
  String seriesId,
  DateTime now, {
  int limit = refreshesPerPass,
}) {
  final due = [
    for (final volume in volumes)
      if (volume.seriesId == seriesId &&
          isBookIsbn(volume.isbn ?? '') &&
          isIncomplete(volume) &&
          !_checkedSince(volume, now.subtract(recentCheck)))
        volume,
  ]..sort(_seriesRefreshOrder);
  return due.take(limit).toList();
}

/// Délai pendant lequel un tome vérifié n'est pas redemandé par un tirage.
const recentCheck = Duration(minutes: 10);

bool _checkedSince(Volume volume, DateTime since) {
  final checked = volume.coverCheckedAt;
  return checked != null && checked.isAfter(since);
}

int _seriesRefreshOrder(Volume a, Volume b) {
  final coverless = _coverless(b).compareTo(_coverless(a));
  if (coverless != 0) return coverless;
  final aChecked = a.coverCheckedAt;
  final bChecked = b.coverCheckedAt;
  if (aChecked != bChecked) {
    if (aChecked == null) return -1;
    if (bChecked == null) return 1;
    return aChecked.compareTo(bChecked);
  }
  return b.addedAt.compareTo(a.addedAt);
}

int _coverless(Volume volume) => (volume.imageUrl ?? '').isEmpty ? 1 : 0;

/// La plus précise de deux dates de parution : [found] quand elle précise
/// [known] (`2026` → `2026-05-20`) ou que [known] manque ; sinon [known].
String? morePreciseDate(String? known, String? found) {
  if (known == null || known.trim().isEmpty) return found;
  if (found != null &&
      found.length > known.length &&
      found.startsWith(known.trim())) {
    return found;
  }
  return known;
}

/// [known] complété par [found] (ce qu'une nouvelle recherche en dit),
/// vérifié à [checkedAt] (null : jamais jusqu'au bout) : ce qui manquait est
/// rempli (couverture, titre, auteurs, éditeur), la date devient la plus
/// précise des deux ; la série, le numéro et l'état de la recherche sont
/// ceux de [found], qui garde un classement déjà fait.
Volume refreshedVolume(
  Volume known,
  Volume found, {
  required DateTime? checkedAt,
}) => Volume(
  id: known.id,
  seriesId: found.seriesId,
  number: found.number,
  isbn: known.isbn ?? found.isbn,
  title: known.title.isNotEmpty ? known.title : found.title,
  authors: known.authors.isNotEmpty ? known.authors : found.authors,
  imageUrl: (known.imageUrl ?? '').isNotEmpty ? known.imageUrl : found.imageUrl,
  publisher: known.publisher ?? found.publisher,
  publishedDate: morePreciseDate(known.publishedDate, found.publishedDate),
  lookup: found.lookup,
  addedAt: known.addedAt,
  coverCheckedAt: checkedAt,
);
