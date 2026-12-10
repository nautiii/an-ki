/// Idée saisie, avant d'être écrite : son texte et son lien, tels que
/// [parseIdeaText] les a séparés.
class const IdeaDraft({required final String title, final String? url}) {
  /// Longueur maximale du texte (sans le lien).
  static const maxTitleLength = 300;

  /// Longueur à partir de laquelle le compteur s'affiche.
  static const counterFrom = 250;

  /// Longueur maximale d'un lien : au-delà, ce n'est plus un lien qu'on
  /// copie d'une boutique.
  static const maxUrlLength = 2048;

  /// Rien de saisi : ni texte, ni lien.
  bool get isEmpty => title.isEmpty && url == null;

  /// Texte trop long pour être enregistré.
  bool get isTooLong => title.length > maxTitleLength;

  /// Enregistrable : un texte ou un lien, et pas trop long.
  bool get isValid => !isEmpty && !isTooLong;

  @override
  bool operator ==(Object other) =>
      other is IdeaDraft && other.title == title && other.url == url;

  @override
  int get hashCode => Object.hash(title, url);

  @override
  String toString() => 'IdeaDraft("$title", $url)';
}

/// Sépare le texte saisi en un texte et un lien : le premier mot qui
/// commence par `http://` ou `https://` devient le lien et sort du texte ; la
/// ponctuation qui le suit (« … https://x.fr). ») n'en fait pas partie. Un
/// autre schéma (`mailto:`, `intent:`) reste du texte. Espaces resserrés.
///
/// Un lien seul garde un texte vide : la liste le montre par son domaine
/// ([linkDomain]).
IdeaDraft parseIdeaText(String input) {
  for (final match in _link.allMatches(input)) {
    final url = _trimTrailing(match.group(1)!);
    if (!_isWebLink(url)) continue;
    final start = match.end - match.group(1)!.length;
    final rest =
        '${input.substring(0, start)} ${input.substring(start + url.length)}';
    return IdeaDraft(title: _tidy(rest), url: url);
  }
  return IdeaDraft(title: _tidy(input));
}

/// Domaine d'un lien, en minuscules et sans `www.` (« fnac.com »).
String linkDomain(String url) {
  final host = (Uri.tryParse(url)?.host ?? '').toLowerCase();
  return host.startsWith('www.') ? host.substring(4) : host;
}

/// Un lien en début de texte, après une espace ou une ouverture (« ( », « « »,
/// « " », « ' », « [ ») : jamais au milieu d'un mot.
final _link = RegExp(
  r'''(?:^|[\s(\[«"'])(https?://\S+)''',
  caseSensitive: false,
);

/// Ponctuation collée à la fin d'un lien, qui termine la phrase plutôt que
/// le lien.
const _trailing = '.,;:!?…»"\'';

/// Retire la ponctuation de fin, et une parenthèse ou un crochet fermant sans
/// son ouvrant dans le lien (« (voir https://x.fr) »).
String _trimTrailing(String url) {
  var end = url.length;
  while (end > 0) {
    final last = url[end - 1];
    final body = url.substring(0, end - 1);
    if (_trailing.contains(last) ||
        (last == ')' && !body.contains('(')) ||
        (last == ']' && !body.contains('['))) {
      end--;
    } else {
      break;
    }
  }
  return url.substring(0, end);
}

/// Un lien web lisible : schéma http(s), un hôte, pas trop long.
bool _isWebLink(String url) {
  if (url.length > IdeaDraft.maxUrlLength) return false;
  final uri = Uri.tryParse(url);
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
}

/// Espaces resserrés ; une paire de parenthèses, crochets ou guillemets
/// vidée par le lien, l'espace laissée devant un point ou une virgule, et un
/// séparateur resté en fin (« Lampe : ») retirés. De la ponctuation seule
/// (« https://x.fr. ») ne fait pas un texte.
String _tidy(String text) {
  final tidy = text
      .replaceAll(RegExp(r'\(\s*\)|\[\s*\]|«\s*»|"\s*"'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAllMapped(RegExp(r' ([.,])'), (match) => match.group(1)!)
      .trim()
      .replaceFirst(RegExp(r'\s*[:\-–—]$'), '')
      .trim();
  return _wordChar.hasMatch(tidy) ? tidy : '';
}

final _wordChar = RegExp(r'[\p{L}\p{N}]', unicode: true);
