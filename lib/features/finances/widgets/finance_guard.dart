import 'dart:async';

import 'package:an_ki/core/extensions/localization_extension.dart';
import 'package:an_ki/core/services/screen_privacy_service.dart';
import 'package:an_ki/core/theme/app_tokens.dart';
import 'package:an_ki/features/finances/domain/finance_lock.dart';
import 'package:an_ki/features/finances/providers/finance_lock_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lancé avec `--dart-define=FINANCE_ALLOW_CAPTURE=true`, un build de debug
/// laisse capturer Finances : les captures de device-runner, sur des
/// données fictives (décision D20). Un build de release protège toujours.
const financeAllowsCapture =
    kDebugMode && bool.fromEnvironment('FINANCE_ALLOW_CAPTURE');

/// Garde de Finances, autour de son écran. Tant que Finances est à l'écran
/// (son onglet affiché, l'app au premier plan) : la fenêtre refuse captures,
/// enregistrement et aperçu des apps récentes ([ScreenPrivacyService]), et
/// le verrou s'ouvre par une invite, demandée d'elle-même une fois par
/// visite. Hors de l'écran, l'heure du départ est notée : au retour, le
/// verrou se referme après [relockAfter]. Quand l'app perd le premier plan
/// (sélecteur d'apps), un voile cache le contenu.
class FinanceGuard extends ConsumerStatefulWidget {
  const FinanceGuard({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<FinanceGuard> createState() => _FinanceGuardState();
}

class _FinanceGuardState extends ConsumerState<FinanceGuard> {
  late final ScreenPrivacyService _privacy = ref.read(
    screenPrivacyServiceProvider,
  );
  late final AppLifecycleListener _lifecycle;

  /// L'onglet de Finances est affiché.
  bool _visible = false;

  /// L'app est au premier plan.
  bool _foreground = true;

  /// La fenêtre est protégée.
  bool _secured = false;

  /// L'invite a déjà été proposée pendant cette visite.
  bool _prompted = false;

  bool get _present => _visible && _foreground;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => _update(foreground: false),
      onShow: () => _update(foreground: true),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Un onglet caché, ou couvert par une page, a ses tickers coupés.
    _update(visible: TickerMode.valuesOf(context).enabled, building: true);
  }

  /// Finances arrive à l'écran ou le quitte : le verrou le note. Pendant la
  /// construction ([building]), après elle : Riverpod refuse qu'un provider
  /// change alors. Hors d'elle (l'app passe en arrière-plan), tout de suite :
  /// l'app cachée ne dessine plus, une notation remise à plus tard
  /// n'arriverait qu'au retour, et l'absence semblerait nulle.
  void _update({bool? visible, bool? foreground, bool building = false}) {
    final wasPresent = _present;
    final wasVisible = _visible;
    _visible = visible ?? _visible;
    _foreground = foreground ?? _foreground;
    final present = _present;
    _secure(_visible && !financeAllowsCapture);
    if (present == wasPresent) return;
    // Une invite par visite : l'onglet qui revient en propose une ; l'app qui
    // revient au premier plan, seulement si le verrou s'est refermé entre-temps.
    // Une invite annulée qui passait par une autre activité (le code du
    // téléphone) ne revient donc pas en boucle.
    final tabReturned = !wasVisible && _visible;
    void note() {
      if (!mounted) return;
      final lock = ref.read(financeLockProvider.notifier);
      if (present) {
        final wasOpen = ref.read(financeLockProvider).value?.unlocked ?? false;
        lock.resumed();
        final isOpen = ref.read(financeLockProvider).value?.unlocked ?? false;
        if (tabReturned || (wasOpen && !isOpen)) _prompted = false;
        _promptOnce();
      } else {
        lock.backgrounded();
      }
    }

    if (building) {
      WidgetsBinding.instance.addPostFrameCallback((_) => note());
    } else {
      note();
    }
  }

  void _secure(bool secure) {
    if (secure == _secured) return;
    _secured = secure;
    unawaited(_privacy.setSecure(secure));
  }

  /// Propose l'invite une fois par visite, si Finances est verrouillé.
  void _promptOnce() {
    if (!mounted || !_present || _prompted) return;
    final lock = ref.read(financeLockProvider).value;
    if (lock == null || lock.unlocked || !lock.deviceSecure) return;
    _prompted = true;
    unawaited(unlockFinances(context, ref));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    if (_secured) unawaited(_privacy.setSecure(false));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // L'état du verrou connu après coup (démarrage) : l'invite part alors.
    ref.listen(financeLockProvider, (previous, next) {
      if (previous?.value == null && next.value != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _promptOnce());
      }
    });
    return _FinanceVeil(child: widget.child);
  }
}

/// Ouvre une feuille de Finances au-dessus de la barre d'onglets, sous la
/// garde de [FinancePopupGuard].
Future<void> showFinanceSheet(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => FinancePopupGuard(child: builder(context)),
    );

/// Garde d'une feuille ou d'un dialogue ouvert depuis Finances. Ouvert
/// au-dessus de l'écran, hors de [FinanceGuard] : il ne reste à l'écran que
/// Finances ouvert, et se ferme dès qu'il se verrouille (délai, bouton,
/// changement de compte), sans animation qui le laisserait lire ; son propre
/// voile le cache quand l'app perd le premier plan.
class FinancePopupGuard extends ConsumerStatefulWidget {
  const FinancePopupGuard({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<FinancePopupGuard> createState() => _FinancePopupGuardState();
}

class _FinancePopupGuardState extends ConsumerState<FinancePopupGuard> {
  ModalRoute<Object?>? _route;

  @override
  void initState() {
    super.initState();
    // L'état, pas seulement son changement : une feuille ouverte alors que
    // Finances est déjà fermé (un import fini pendant l'invite) part aussi.
    ref.listenManual(financeLockProvider, (_, next) {
      // Hors de la notification, qui peut tomber en pleine construction, et
      // avant l'image suivante.
      if (!isFinanceOpen(next)) scheduleMicrotask(_close);
    }, fireImmediately: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  void _close() {
    final route = _route;
    if (mounted && route != null && route.isActive) {
      route.navigator?.removeRoute(route);
    }
  }

  @override
  Widget build(BuildContext context) => _FinanceVeil(child: widget.child);
}

/// Voile de Finances : tant que l'app n'a plus le focus (sélecteur d'apps,
/// invite du système), il cache [child] à l'écran et au lecteur d'écran.
class _FinanceVeil extends StatefulWidget {
  const _FinanceVeil({required this.child});

  final Widget child;

  @override
  State<_FinanceVeil> createState() => _FinanceVeilState();
}

class _FinanceVeilState extends State<_FinanceVeil> {
  late final AppLifecycleListener _lifecycle;

  /// L'app a perdu le focus.
  bool _veiled = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onInactive: () => setState(() => _veiled = true),
      onResume: () => setState(() => _veiled = false),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Le voile prend la taille du contenu : une feuille garde la sienne.
    return Stack(
      children: [
        ExcludeSemantics(excluding: _veiled, child: widget.child),
        if (_veiled)
          Positioned.fill(
            child: ColoredBox(
              color: scheme.surface,
              child: Center(
                child: Icon(
                  Icons.lock_rounded,
                  size: AppSpacing.xxl,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Demande la biométrie ou le code du téléphone pour ouvrir Finances ; une
/// vibration confirme l'ouverture.
Future<void> unlockFinances(BuildContext context, WidgetRef ref) async {
  final opened = await ref
      .read(financeLockProvider.notifier)
      .unlock(reason: context.l10n.financeUnlockReason);
  if (opened) await HapticFeedback.mediumImpact();
}
