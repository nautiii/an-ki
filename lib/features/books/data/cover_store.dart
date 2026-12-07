import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:an_ki/core/providers/clock_provider.dart';
import 'package:an_ki/core/providers/http_client_provider.dart';
import 'package:an_ki/features/books/data/catalog_request.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

final coverStoreProvider = Provider<CoverStore>(
  (ref) => CoverStore(
    httpClient: ref.watch(httpClientProvider),
    clock: ref.watch(clockProvider),
    directory: () async =>
        Directory('${(await getApplicationCacheDirectory()).path}/covers'),
  ),
);

/// Couvertures (BnF, Decitre, Google Books, AniList) gardées sur le téléphone : une
/// image se télécharge une fois, réduite à [coverWidth] px de large, puis se
/// lit du disque, hors ligne compris.
///
/// Le dossier est un cache : Android peut le vider, et au-delà de [maxBytes]
/// les images vues le moins récemment partent en premier. Une adresse qui
/// n'est pas une image (la BnF répond 500 sans couverture) n'est plus
/// redemandée de la session. Les requêtes à la BnF partent une à la fois :
/// elle a déjà refusé des rafales (D15).
class CoverStore {
  CoverStore({
    required this._httpClient,
    required this._clock,
    required this._directory,
    this.maxBytes = 100 * 1024 * 1024,
  });

  final http.Client _httpClient;
  final DateTime Function() _clock;

  /// Dossier des images ; en échec (pas de stockage, tests), les images se
  /// téléchargent sans être gardées.
  final Future<Directory> Function() _directory;

  /// Taille du cache au-delà de laquelle les images les plus anciennes
  /// partent.
  final int maxBytes;

  /// Largeur des images gardées : celle d'une grande couverture (120 dp) sur
  /// un écran à 4 pixels par dp.
  static const coverWidth = 480;

  late final Future<Directory?> _folder = _openFolder();

  /// Adresses qui ne sont pas des images, pour la session.
  final _notImages = <String>{};

  /// Téléchargements en cours : une adresse demandée deux fois ne part
  /// qu'une fois.
  final _inFlight = <String, Future<Uint8List?>>{};

  /// Dernière requête vers un hôte servi une requête à la fois.
  final _queues = <String, Future<void>>{};

  /// Taille du dossier, comptée à la première écriture.
  int? _size;

  /// L'image de [url], du disque ou du réseau ; null quand l'adresse n'est
  /// pas une image, ou que le réseau a échoué (redemandée plus tard).
  Future<Uint8List?> load(String url) async {
    if (_notImages.contains(url) || _uriOf(url) == null) return null;
    final file = await _fileOf(url);
    if (file != null) {
      try {
        final bytes = await file.readAsBytes();
        unawaited(_quietly(() => file.setLastModified(_clock())));
        return bytes;
      } on FileSystemException {
        // Absente (ou illisible) : téléchargée ci-dessous.
      }
    }
    // Le rappel ne rend rien : rendre la future retirée (`remove`) ferait
    // attendre `whenComplete` sur elle-même.
    return _inFlight[url] ??= _download(url, file).whenComplete(() {
      _inFlight.remove(url);
    });
  }

  /// Télécharge l'image de [url] pour qu'elle s'affiche aussitôt plus tard ;
  /// vrai quand elle est là, faux quand l'adresse n'est pas une image, null
  /// quand le réseau a échoué (à redemander).
  Future<bool?> fetch(String url) async {
    if (await load(url) != null) return true;
    return _notImages.contains(url) || _uriOf(url) == null ? false : null;
  }

  /// Vrai quand [url] sert une image, sans la télécharger (`HEAD`) ; faux
  /// quand elle n'en sert pas ; null quand le réseau a échoué.
  Future<bool?> exists(String url) async {
    final uri = _uriOf(url);
    if (_notImages.contains(url) || uri == null) return false;
    try {
      final response = await _serialized(
        uri,
        () => _httpClient.head(uri).timeout(catalogTimeout),
      );
      if (_transient.contains(response.statusCode)) return null;
      final image = _isImage(response.statusCode, response.headers);
      if (!image) _notImages.add(url);
      return image;
    } on Exception catch (e) {
      debugPrint('Cover check failed: $e');
      return null;
    }
  }

  Future<Uint8List?> _download(String url, File? file) async {
    final uri = _uriOf(url)!;
    final http.Response response;
    try {
      // Le délai d'un catalogue pour les en-têtes ; le corps (jusqu'à 700 Ko
      // à la BnF) a plus de temps sur un réseau lent. Dans la file de
      // l'hôte : la requête suivante attend la fin de celle-ci.
      response = await _serialized(uri, () async {
        final streamed = await _httpClient
            .send(http.Request('GET', uri))
            .timeout(catalogTimeout);
        return http.Response.fromStream(streamed).timeout(_bodyTimeout);
      });
    } on Exception catch (e) {
      debugPrint('Cover download failed: $e');
      return null;
    }
    // Un refus passager (débit, panne) n'en dit rien : redemandé plus tard.
    if (_transient.contains(response.statusCode)) return null;
    if (!_isImage(response.statusCode, response.headers)) {
      _notImages.add(url);
      return null;
    }
    final Uint8List? bytes;
    try {
      bytes = await _reduced(response.bodyBytes);
    } on Object catch (e) {
      // JPEG mal formé : `decodeImage` lève plutôt que de rendre null.
      debugPrint('Cover unreadable: $e');
      _notImages.add(url);
      return null;
    }
    final kept = bytes;
    if (kept == null) {
      _notImages.add(url);
      return null;
    }
    if (file != null) await _quietly(() => _keep(file, kept));
    return kept;
  }

  bool _isImage(int status, Map<String, String> headers) =>
      status == 200 && (headers['content-type'] ?? '').startsWith('image/');

  /// [request] vers l'hôte de [uri], après la précédente quand cet hôte est
  /// servi une requête à la fois.
  Future<T> _serialized<T>(Uri uri, Future<T> Function() request) {
    if (!_oneAtATime.contains(uri.host)) return request();
    final previous = _queues[uri.host] ?? Future<void>.value();
    final result = previous.then((_) => request());
    _queues[uri.host] = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<Directory?> _openFolder() async {
    try {
      final folder = await _directory();
      await folder.create(recursive: true);
      return folder;
    } on Object catch (e) {
      debugPrint('Cover cache unavailable: $e');
      return null;
    }
  }

  Future<File?> _fileOf(String url) async {
    final folder = await _folder;
    return folder == null ? null : File('${folder.path}/${_nameOf(url)}');
  }

  /// Écrit [bytes] dans [file] (un fichier temporaire renommé : jamais une
  /// image à moitié écrite), puis fait de la place au-delà de [maxBytes].
  Future<void> _keep(File file, Uint8List bytes) async {
    final partial = File('${file.path}.part');
    final replaced = await file.exists() ? await file.length() : 0;
    try {
      await partial.writeAsBytes(bytes, flush: true);
      await partial.rename(file.path);
    } on Object {
      // Stockage plein : pas de reste à moitié écrit.
      if (await partial.exists()) await partial.delete();
      rethrow;
    }
    final known = _size;
    // Compté une fois, le fichier écrit compris ; ensuite tenu à jour.
    final size = known == null
        ? await _measure(file.parent)
        : known + bytes.length - replaced;
    _size = size;
    if (size > maxBytes) _size = await _trim(file.parent);
  }

  Future<int> _measure(Directory folder) async {
    var total = 0;
    await for (final entry in folder.list()) {
      if (entry is File) total += await entry.length();
    }
    return total;
  }

  /// Retire les images vues le moins récemment jusqu'aux trois quarts de
  /// [maxBytes] ; rend la taille restante.
  Future<int> _trim(Directory folder) async {
    final files = <(File, DateTime, int)>[
      await for (final entry in folder.list())
        if (entry is File)
          (entry, await entry.lastModified(), await entry.length()),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    var total = files.fold<int>(0, (sum, file) => sum + file.$3);
    for (final (file, _, length) in files) {
      if (total <= maxBytes * 3 ~/ 4) break;
      await file.delete();
      total -= length;
    }
    return total;
  }
}

/// La première de [candidates] que [covers] sert comme image, dans l'ordre
/// (téléchargée dans le cache avec [download], seulement vérifiée sinon) ;
/// `settled` faux quand aucune n'en sert et que l'une n'a pas pu être
/// vérifiée (réseau).
Future<({String? url, bool settled})> firstCover(
  CoverStore covers,
  List<String> candidates, {
  bool download = true,
}) async {
  var settled = true;
  for (final candidate in candidates) {
    final served = download
        ? await covers.fetch(candidate)
        : await covers.exists(candidate);
    if (served == true) return (url: candidate, settled: true);
    if (served == null) settled = false;
  }
  return (url: null, settled: settled);
}

/// Hôtes servis une requête à la fois.
const _oneAtATime = {'catalogue.bnf.fr'};

/// Réponses passagères : ni une image ni une absence d'image.
const _transient = {408, 429, 502, 503, 504};

/// Délai de lecture du corps d'une image, après ses en-têtes.
const _bodyTimeout = Duration(seconds: 30);

/// [url] quand c'est une adresse web ; null sinon (jamais demandée).
Uri? _uriOf(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
    return null;
  }
  return uri.host.isEmpty ? null : uri;
}

/// Poids au-delà duquel une image est réduite : les vignettes de Google et
/// d'AniList restent telles quelles, une couverture de la BnF (240 à 710 Ko)
/// passe à [CoverStore.coverWidth] px.
const _reduceAbove = 100 * 1024;

/// [bytes] réduits à [CoverStore.coverWidth] px de large en JPEG, dans un
/// autre isolate ; tels quels quand ils sont légers ou déjà assez petits ;
/// null quand ce n'est pas une image lisible.
Future<Uint8List?> _reduced(Uint8List bytes) async {
  if (bytes.length <= _reduceAbove) return bytes;
  return Isolate.run(() => reduceCover(bytes));
}

/// [bytes] réduits à [CoverStore.coverWidth] px de large, en JPEG de qualité
/// 85 ; tels quels quand l'image est déjà assez petite ; null quand ce n'est
/// pas une image lisible.
@visibleForTesting
Uint8List? reduceCover(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  if (decoded.width <= CoverStore.coverWidth) return bytes;
  final resized = img.copyResize(
    decoded,
    width: CoverStore.coverWidth,
    interpolation: img.Interpolation.average,
  );
  return img.encodeJpg(resized, quality: 85);
}

/// Nom de fichier de [url] : son empreinte FNV-1a sur 64 bits.
String _nameOf(String url) {
  var hash = 0xcbf29ce484222325;
  for (final unit in url.codeUnits) {
    hash ^= unit;
    hash *= 0x100000001b3;
  }
  return '${hash.toUnsigned(64).toRadixString(16).padLeft(16, '0')}.img';
}

/// [action], ses échecs ignorés : le cache n'est qu'un raccourci.
Future<void> _quietly(Future<void> Function() action) async {
  try {
    await action();
  } on Object catch (e) {
    debugPrint('Cover cache: $e');
  }
}
