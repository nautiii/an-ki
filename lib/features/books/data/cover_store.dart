import 'dart:async';
import 'dart:collection';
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
/// elle a déjà refusé des rafales (D15) ; une image que l'écran attend
/// ([load]) passe devant celles que les passes de fond préparent ([fetch]).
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

  /// File de chaque hôte servi une requête à la fois.
  final _queues = <String, _HostQueue>{};

  /// Taille du dossier, comptée à la première écriture.
  int? _size;

  /// L'image de [url], du disque ou du réseau ; null quand l'adresse n'est
  /// pas une image, ou que le réseau a échoué (redemandée plus tard).
  ///
  /// [urgent] (l'écran l'attend) : dans la file de son hôte, elle passe
  /// devant les images que les passes de fond préparent, même quand l'une
  /// d'elles l'a déjà demandée.
  Future<Uint8List?> load(String url, {bool urgent = true}) async {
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
    if (_inFlight[url] case final pending?) {
      if (urgent) _queues[_uriOf(url)!.host]?.promote(url);
      return pending;
    }
    // Le rappel ne rend rien : rendre la future retirée (`remove`) ferait
    // attendre `whenComplete` sur elle-même.
    return _inFlight[url] = _download(url, file, urgent: urgent).whenComplete(
      () {
        _inFlight.remove(url);
      },
    );
  }

  /// Vrai quand l'image de [url] est déjà sur le téléphone : elle
  /// s'affichera aussitôt, sans réseau.
  Future<bool> has(String url) async {
    if (_uriOf(url) == null) return false;
    final file = await _fileOf(url);
    if (file == null) return false;
    try {
      return await file.exists();
    } on FileSystemException {
      return false;
    }
  }

  /// Vrai quand [url] est déjà connue pour ne pas être une image : [fetch]
  /// rendrait faux sans rien demander.
  bool knownMissing(String url) =>
      _notImages.contains(url) || _uriOf(url) == null;

  /// Télécharge l'image de [url] pour qu'elle s'affiche aussitôt plus tard,
  /// derrière les images que l'écran attend, sauf [urgent] (un scan que
  /// l'écran attend) ; vrai quand elle est là (déjà sur le téléphone : sans
  /// réseau), faux quand l'adresse n'est pas une image, null quand le réseau
  /// a échoué (à redemander).
  Future<bool?> fetch(String url, {bool urgent = false}) async {
    if (knownMissing(url)) return false;
    if (await has(url)) return true;
    if (await load(url, urgent: urgent) != null) return true;
    return _notImages.contains(url) ? false : null;
  }

  Future<Uint8List?> _download(
    String url,
    File? file, {
    required bool urgent,
  }) async {
    final uri = _uriOf(url)!;
    final http.Response response;
    try {
      // Le délai d'un catalogue pour les en-têtes ; le corps (jusqu'à 700 Ko
      // à la BnF) a plus de temps sur un réseau lent. Dans la file de
      // l'hôte : la requête suivante attend la fin de celle-ci.
      response = await _serialized(uri, url, urgent: urgent, () async {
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

  /// [request] (l'image [url]) vers l'hôte de [uri], dans sa file quand cet
  /// hôte est servi une requête à la fois ; [urgent] passe devant.
  Future<T> _serialized<T>(
    Uri uri,
    String url,
    Future<T> Function() request, {
    required bool urgent,
  }) {
    if (!_oneAtATime.contains(uri.host)) return request();
    return _queues
        .putIfAbsent(uri.host, _HostQueue.new)
        .add(url, request, urgent: urgent);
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

/// La première de [candidates] que [covers] sert comme image, dans l'ordre,
/// téléchargée dans le cache du téléphone : une adresse rendue s'affiche
/// aussitôt. `settled` faux quand aucune n'en sert et que l'une n'a pas pu
/// être vérifiée (réseau). [urgent] : l'écran attend (voir [CoverStore.fetch]).
Future<({String? url, bool settled})> firstCover(
  CoverStore covers,
  List<String> candidates, {
  bool urgent = false,
}) async {
  var settled = true;
  for (final candidate in candidates) {
    final served = await covers.fetch(candidate, urgent: urgent);
    if (served == true) return (url: candidate, settled: true);
    if (served == null) settled = false;
  }
  return (url: null, settled: settled);
}

/// Hôtes servis une requête à la fois.
const _oneAtATime = {'catalogue.bnf.fr'};

/// Les requêtes d'un hôte servi une requête à la fois : les urgentes (l'écran
/// attend) d'abord, dans l'ordre d'arrivée, puis celles des passes de fond.
class _HostQueue {
  final _urgent = Queue<_Job<Object?>>();
  final _background = Queue<_Job<Object?>>();
  bool _running = false;

  /// [request] (l'image [url]) mise en file ; sa réponse, une fois servie.
  Future<T> add<T>(
    String url,
    Future<T> Function() request, {
    required bool urgent,
  }) {
    final job = _Job<T>(url, request);
    (urgent ? _urgent : _background).add(job);
    unawaited(_drain());
    return job.done.future;
  }

  /// L'image [url], attendue en fond, passe avec les urgentes.
  void promote(String url) {
    final waiting = _background.where((job) => job.url == url).firstOrNull;
    if (waiting == null) return;
    _background.remove(waiting);
    _urgent.add(waiting);
  }

  Future<void> _drain() async {
    if (_running) return;
    _running = true;
    try {
      while (_urgent.isNotEmpty || _background.isNotEmpty) {
        final job = _urgent.isNotEmpty
            ? _urgent.removeFirst()
            : _background.removeFirst();
        await job.run();
      }
    } finally {
      _running = false;
    }
  }
}

/// Une requête en file et sa réponse à venir.
class _Job<T> {
  _Job(this.url, this._request);

  final String url;
  final Future<T> Function() _request;
  final done = Completer<T>();

  /// Sert la requête ; son échec va à celui qui l'attend, jamais à la file.
  Future<void> run() async {
    try {
      done.complete(await _request());
    } on Object catch (error, stack) {
      done.completeError(error, stack);
    }
  }
}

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
