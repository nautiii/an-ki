import 'package:an_ki/features/books/domain/book_metadata.dart';
import 'package:an_ki/features/books/domain/volume_guess.dart';

/// Un livre identifié par son ISBN : ce que les catalogues en savent, et sa
/// série devinée.
class const IdentifiedVolume({
  required final String isbn,
  required final BookMetadata metadata,

  /// Série et numéro ; null quand rien n'est sûr (« à classer »).
  final VolumeGuess? guess,

  /// Vrai quand chaque catalogue a répondu et que la couverture est
  /// tranchée ; faux, un catalogue en échec sera redemandé (rattrapage).
  final bool settled = true,
}) {
  @override
  bool operator ==(Object other) =>
      other is IdentifiedVolume &&
      other.isbn == isbn &&
      other.metadata == metadata &&
      other.guess == guess &&
      other.settled == settled;

  @override
  int get hashCode => Object.hash(isbn, metadata, guess, settled);
}

/// Identifie le livre [isbn] d'après les réponses de la BnF ([bnf]) et de
/// Google Books ([google]) ; null quand aucune ne le connaît.
///
/// Les réponses sont fusionnées (`mergeMetadata`), puis `guessVolume` passe
/// sur la fusion. Quand la BnF ne numérote pas la série (aucune série, ou la
/// seule collection de l'éditeur, « Pika shônen »), la fusion peut perdre ce
/// que le titre de Google en disait (« Gachiakuta Tome 17 », « Les Aventures
/// de Tintin » + « Tome 11 ») : la réponse de Google seule est aussi devinée,
/// et la meilleure confiance l'emporte (la fusion à égalité). Pas pour un
/// livre que la BnF classe hors de la bande dessinée (un roman tiré d'un
/// manga) : ce que le titre de Google en dit n'y change rien, la devinette
/// reste à proposer.
IdentifiedVolume? identifyVolume(
  String isbn, {
  BookMetadata? bnf,
  BookMetadata? google,
}) {
  final merged = mergeMetadata(bnf, google);
  if (merged == null) return null;
  var guess = guessVolume(merged);
  if (bnf != null &&
      bnf.seriesNumber == null &&
      bnf.comics != false &&
      google != null) {
    final alone = guessVolume(google);
    if (alone != null &&
        (guess == null || alone.confidence.index > guess.confidence.index)) {
      guess = alone;
    }
  }
  return IdentifiedVolume(isbn: isbn, metadata: merged, guess: guess);
}
