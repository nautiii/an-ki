import 'package:an_ki/features/books/domain/isbn.dart';
import 'package:an_ki/features/books/domain/release_date.dart';
import 'package:an_ki/features/books/domain/volume.dart';

// Rattrapage : un tome scanné reste incomplet quand un catalogue ne le
// connaissait pas encore (la notice de la BnF arrive souvent quelques jours
// après la sortie, Google l'ajoute plus tard encore) ou qu'il n'a pas pu
// répondre. Il est redemandé à quelques âges, puis laissé.

/// Âges (depuis l'ajout) auxquels un tome incomplet est redemandé ; au-delà
/// du dernier, plus rien.
const refreshAges = [Duration(days: 2), Duration(days: 7), Duration(days: 30)];

/// Tomes rattrapés au plus par passe : la BnF a déjà refusé des rafales.
const refreshesPerPass = 10;

/// Jour où les couvertures de la BnF comptent : un tome sans image vérifié
/// avant (Google seul, éventuellement par la version d'avant encore
/// installée) est redemandé une fois, à partir de ce jour, laissé à
/// l'installation de la nouvelle version.
final bnfCoversSince = DateTime(2026, 12);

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
/// dernière fois ; une fois aussi, à partir de [bnfCoversSince], un tome
/// sans image vérifié avant (avant ce jour, rien : une vérification d'avant
/// ne le relancerait pas en boucle).
bool needsRefresh(Volume volume, DateTime now) {
  final isbn = volume.isbn;
  if (isbn == null || !isBookIsbn(isbn) || !isIncomplete(volume)) return false;
  final checked = volume.coverCheckedAt;
  if (checked == null) return true;
  if (volume.lookup == LookupState.found &&
      (volume.imageUrl ?? '').isEmpty &&
      !now.isBefore(bnfCoversSince) &&
      checked.isBefore(bnfCoversSince)) {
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
