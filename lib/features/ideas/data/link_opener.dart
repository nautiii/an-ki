import 'package:an_ki/features/ideas/domain/idea_failure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

final linkOpenerProvider = Provider<LinkOpener>((ref) => const LinkOpener());

/// Ouvre le lien d'une idée dans le navigateur du téléphone (ou l'app de la
/// boutique qui le revendique), hors d'AnKi : la page vit sa vie, réseau
/// compris. Porte étroite vers url_launcher.
class LinkOpener {
  const LinkOpener();

  /// Ouvre [url] ; [IdeaFailure.linkUnavailable] quand aucune app ne le
  /// prend.
  Future<void> open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) throw IdeaFailure.linkUnavailable;
    final bool opened;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_, stack) {
      Error.throwWithStackTrace(IdeaFailure.linkUnavailable, stack);
    }
    if (!opened) throw IdeaFailure.linkUnavailable;
  }
}
