import 'package:an_ki/features/books/data/bnf_catalog.dart';
import 'package:an_ki/features/books/data/cover_store.dart';
import 'package:an_ki/features/books/data/decitre_covers.dart';
import 'package:an_ki/features/books/data/google_books_catalog.dart';
import 'package:an_ki/features/books/domain/book_failure.dart';
import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/edition.dart';
import 'package:an_ki/features/books/domain/series.dart';
import 'package:an_ki/features/books/domain/volume_backfill.dart';
import 'package:an_ki/features/books/domain/volume_identification.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final volumeLookupProvider = Provider<VolumeLookup>(
  (ref) => VolumeLookup(
    bnf: ref.watch(bnfCatalogProvider),
    google: ref.watch(googleBooksCatalogProvider),
    covers: ref.watch(coverStoreProvider),
  ),
);

/// Identifie un livre par son ISBN : la BnF (série et numéro structurés) et
/// Google Books (couverture, tomes récents) sont interrogés ensemble, puis
/// [identifyVolume] fusionne leurs réponses, la BnF d'abord ; la couverture
/// que la BnF sert vient d'abord, puis celle de Decitre, Google ensuite.
/// Trouve aussi un
/// tome sans ISBN par sa série et son numéro ([findByNumber]).
///
/// Sans état : le scanner et le complétant de l'étagère l'appellent.
class VolumeLookup {
  VolumeLookup({
    required this._bnf,
    required this._google,
    required this._covers,
  });

  final BnfCatalog _bnf;
  final GoogleBooksCatalog _google;
  final CoverStore _covers;

  /// Le livre [isbn] (un ISBN-13 normalisé) ; null quand les deux catalogues
  /// ont répondu sans le connaître.
  ///
  /// Sa couverture : la première servie de celle de la BnF pour ce tome, de
  /// celle de Decitre (`decitreCoverUrl`), puis de la vignette de Google,
  /// plus petite ; téléchargée dans le cache du téléphone avant d'être
  /// rendue, pour s'afficher aussitôt. `settled` du résultat est faux quand
  /// un catalogue a échoué, ou qu'aucune couverture n'a été trouvée alors
  /// que l'une n'a pas pu être vérifiée (réseau).
  ///
  /// Une source en échec est ignorée si l'autre connaît le livre. Sinon,
  /// l'échec remonte, pour que le livre reste « en attente » plutôt
  /// qu'« introuvable » : [BookFailure.network] dès qu'une source était
  /// injoignable, puis [BookFailure.quotaExceeded], puis
  /// [BookFailure.unavailable].
  ///
  /// [urgent] (un scan que l'écran attend) : sa couverture passe devant les
  /// téléchargements de fond.
  Future<IdentifiedVolume?> lookUp(String isbn, {bool urgent = false}) async {
    final (bnf, google) = await (
      _ask(() => _bnf.fetchByIsbn(isbn)),
      _ask(() => _google.fetchByIsbn(isbn)),
    ).wait;
    if (identifyVolume(isbn, bnf: bnf.metadata, google: google.metadata)
        case final identified?) {
      final cover = await firstCover(_covers, [
        ?identified.metadata.catalogCoverUrl,
        ?decitreCoverUrl(isbn),
        ?identified.metadata.imageUrl,
      ], urgent: urgent);
      return IdentifiedVolume(
        isbn: isbn,
        metadata: _withImage(identified.metadata, cover.url),
        guess: identified.guess,
        settled: bnf.failure == null && google.failure == null && cover.settled,
      );
    }
    final failures = [?bnf.failure, ?google.failure];
    if (failures.isEmpty) return null;
    final failure = failures.contains(BookFailure.network)
        ? BookFailure.network
        : failures.contains(BookFailure.quotaExceeded)
        ? BookFailure.quotaExceeded
        : BookFailure.unavailable;
    final stack = failure == bnf.failure ? bnf.stack : google.stack;
    Error.throwWithStackTrace(failure, stack ?? StackTrace.current);
  }

  /// La notice du tome [number] de la série cherchée sous [names] (son nom,
  /// puis ses anciens noms : `catalogNamesOf`) et de clés [keys], pour un
  /// tome ajouté sans ISBN : la BnF d'abord, sous chaque nom tant qu'elle
  /// n'en a pas, puis Google Books de même quand [askGoogle] le permet ;
  /// [backfillRecordOf] choisit, l'éditeur [publisher] d'abord, parmi les
  /// notices de l'édition [edition] de la série ([sameEdition]). Google, qui
  /// ne dit pas l'édition, n'est pas interrogé pour une édition nommée : sans
  /// notice BnF, la réponse est définitive. Sa vignette n'est gardée qu'une fois
  /// téléchargée dans le cache du téléphone (sinon le rattrapage, par ISBN,
  /// la cherchera).
  ///
  /// `settled` vrai quand la réponse est définitive (une notice, ou aucune
  /// des sources interrogées n'en a) ; faux quand Google, nécessaire, n'a pas
  /// été interrogé ou n'a pas pu répondre : le tome reste à chercher. Un échec
  /// de la BnF remonte ([BookFailure]).
  Future<({BookMetadata? record, bool settled})> findByNumber(
    List<String> names,
    Set<String> keys,
    int number, {
    String? publisher,
    bool askGoogle = true,
    SeriesEdition? edition,
  }) async {
    for (final name in names) {
      final records = await _bnf.searchVolume(name, number);
      final fromBnf = backfillRecordOf(keys, number, [
        for (final record in records)
          if (sameEdition(edition, record)) record,
      ], publisher: publisher);
      if (fromBnf != null) {
        return (record: await _withDownloadedImage(fromBnf), settled: true);
      }
    }
    if (edition?.name != null) return (record: null, settled: true);
    if (!askGoogle) return (record: null, settled: false);
    for (final name in names) {
      final List<BookMetadata> google;
      try {
        google = await _google.searchVolume(name, number);
      } on BookFailure {
        return (record: null, settled: false);
      }
      final fromGoogle = backfillRecordOf(
        keys,
        number,
        google,
        publisher: publisher,
      );
      if (fromGoogle != null) {
        return (record: await _withDownloadedImage(fromGoogle), settled: true);
      }
    }
    return (record: null, settled: true);
  }

  /// [record], son image gardée seulement si elle est désormais sur le
  /// téléphone.
  Future<BookMetadata> _withDownloadedImage(BookMetadata record) async {
    final url = record.imageUrl;
    if (url == null || await _covers.fetch(url) == true) return record;
    return _withImage(record, null);
  }
}

/// [metadata] avec la couverture [imageUrl].
BookMetadata _withImage(BookMetadata metadata, String? imageUrl) =>
    BookMetadata(
      title: metadata.title,
      subtitle: metadata.subtitle,
      authors: metadata.authors,
      publisher: metadata.publisher,
      publishedDate: metadata.publishedDate,
      imageUrl: imageUrl,
      seriesTitle: metadata.seriesTitle,
      seriesNumber: metadata.seriesNumber,
      numberedInCollection: metadata.numberedInCollection,
      isbn: metadata.isbn,
      catalogCoverUrl: metadata.catalogCoverUrl,
      comics: metadata.comics,
      edition: metadata.edition,
    );

typedef _Answer = ({
  BookMetadata? metadata,
  BookFailure? failure,
  StackTrace? stack,
});

Future<_Answer> _ask(Future<BookMetadata?> Function() fetch) async {
  try {
    return (metadata: await fetch(), failure: null, stack: null);
  } on BookFailure catch (failure, stack) {
    return (metadata: null, failure: failure, stack: stack);
  }
}
