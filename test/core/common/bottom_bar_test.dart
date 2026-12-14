import 'package:an_ki/core/common/bottom_bar.dart';
import 'package:an_ki/core/theme/anki_colors.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_harness.dart';

void main() {
  group('BottomBar', () {
    const destinations = [
      BottomBarDestination(
        icon: Icons.cake_outlined,
        selectedIcon: Icons.cake_rounded,
        label: 'Birthdays',
      ),
      BottomBarDestination(
        icon: Icons.qr_code_scanner_rounded,
        selectedIcon: Icons.qr_code_scanner_rounded,
        label: 'Scanner',
      ),
    ];

    Future<List<int>> pumpBar(
      WidgetTester tester, {
      int selected = 0,
      List<BottomBarDestination> destinations = destinations,
      Widget? trailing,
    }) async {
      final picked = <int>[];
      await tester.pumpHarness(
        BottomBar(
          destinations: destinations,
          selectedIndex: selected,
          onSelected: picked.add,
          trailing: trailing,
        ),
      );
      await tester.pumpAndSettle();
      return picked;
    }

    /// La barre et ce qu'elle sélectionne, l'index tenu par la page.
    Future<void> pumpSwitchingBar(WidgetTester tester) async {
      var selected = 0;
      await tester.pumpHarness(
        StatefulBuilder(
          builder: (context, setState) => BottomBar(
            destinations: destinations,
            selectedIndex: selected,
            onSelected: (index) => setState(() => selected = index),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// Le verre de la barre.
    Rect pillRect(WidgetTester tester) => tester.getRect(
      find.ancestor(
        of: find.byMaterialTooltip('Birthdays'),
        matching: find.byType(ClipRSuperellipse),
      ),
    );

    /// La pastille d'une destination.
    Rect itemRect(WidgetTester tester, String label) => tester.getRect(
      find.descendant(
        of: find.byMaterialTooltip(label),
        matching: find.byType(AnimatedContainer),
      ),
    );

    testWidgets('sets the trailing action at its end, round and gold, the '
        'bar at its start', (tester) async {
      var pressed = 0;
      await pumpBar(
        tester,
        trailing: FloatingAction(
          icon: Icons.add_rounded,
          label: 'Add',
          onPressed: () => pressed++,
        ),
      );

      final add = tester.getRect(find.byMaterialTooltip('Add'));
      final pill = pillRect(tester);
      expect(add.left, greaterThan(pill.right));
      expect(pill.left, moreOrLessEquals(24, epsilon: 1));
      // Un galet rond de la hauteur du verre, à sa hauteur.
      expect(add.width, add.height);
      expect(add.height, moreOrLessEquals(pill.height, epsilon: 1));
      expect(add.center.dy, moreOrLessEquals(pill.center.dy, epsilon: 1));

      await tester.tap(find.byMaterialTooltip('Add'));
      expect(pressed, 1);
      final colors = tester.element(find.byMaterialTooltip('Add')).ankiColors;
      final material = tester.widget<Material>(
        find
            .ancestor(
              of: find.byIcon(Icons.add_rounded),
              matching: find.byType(Material),
            )
            .first,
      );
      // L'action : un aplat d'or, son icône en lettres nuit.
      expect(material.color, colors.action);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.add_rounded)).color,
        colors.onAction,
      );
    });

    testWidgets('announces and serves its action as a labelled button', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpBar(
        tester,
        trailing: FloatingAction(
          icon: Icons.add_rounded,
          label: 'Add',
          onPressed: () {},
        ),
      );

      expect(
        tester.getSemantics(find.bySemanticsLabel('Add')),
        isSemantics(label: 'Add', isButton: true, hasTapAction: true),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('opens the selected destination on its name, the others as '
        'icons with a tooltip', (tester) async {
      await pumpBar(tester);

      expect(find.byIcon(Icons.cake_rounded), findsOneWidget);
      expect(find.byIcon(Icons.qr_code_scanner_rounded), findsOneWidget);
      expect(find.text('Birthdays'), findsOneWidget);
      expect(find.text('Scanner'), findsNothing);
      expect(find.byMaterialTooltip('Birthdays'), findsOneWidget);
      expect(find.byMaterialTooltip('Scanner'), findsOneWidget);
      expect(
        itemRect(tester, 'Birthdays').width,
        greaterThan(itemRect(tester, 'Scanner').width),
      );
    });

    testWidgets('keeps the selected destination on its icon when its name '
        'cannot fit whole', (tester) async {
      final long = 'Birthdays ' * 8;
      await pumpBar(
        tester,
        destinations: [
          BottomBarDestination(
            icon: Icons.cake_outlined,
            selectedIcon: Icons.cake_rounded,
            label: long,
          ),
          destinations.last,
        ],
      );

      expect(tester.takeException(), isNull);
      expect(find.text(long), findsNothing);
      expect(find.byIcon(Icons.cake_rounded), findsOneWidget);
      expect(find.byMaterialTooltip(long), findsOneWidget);
      expect(
        tester.getRect(find.byMaterialTooltip(long)).width,
        tester.getRect(find.byMaterialTooltip('Scanner')).width,
      );
    });

    testWidgets('shows the short label when only it fits, the full name '
        'still read and in the tooltip', (tester) async {
      final semantics = tester.ensureSemantics();
      final long = 'Birthdays ' * 8;
      await pumpBar(
        tester,
        destinations: [
          BottomBarDestination(
            icon: Icons.cake_outlined,
            selectedIcon: Icons.cake_rounded,
            label: long,
            shortLabel: 'Bdays',
          ),
          destinations.last,
        ],
      );

      expect(tester.takeException(), isNull);
      expect(find.text(long), findsNothing);
      expect(find.text('Bdays'), findsOneWidget);
      expect(find.byMaterialTooltip(long), findsOneWidget);
      expect(find.bySemanticsLabel(long), findsOneWidget);
      semantics.dispose();
    });

    for (final (from, to) in [(1, 0), (0, 1)]) {
      testWidgets('opens smoothly between a short label and a name '
          '($from to $to)', (tester) async {
        final long = 'Birthdays ' * 8;
        final mixed = [
          BottomBarDestination(
            icon: Icons.cake_outlined,
            selectedIcon: Icons.cake_rounded,
            label: long,
            shortLabel: 'Bdays',
          ),
          destinations.last,
        ];
        var selected = from;
        await tester.pumpHarness(
          StatefulBuilder(
            builder: (context, setState) => BottomBar(
              destinations: mixed,
              selectedIndex: selected,
              onSelected: (index) => setState(() => selected = index),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final target = to == 0 ? long : 'Scanner';

        await tester.tap(find.byMaterialTooltip(target));
        await tester.pump();
        final opening = itemRect(tester, target).width;
        await tester.pumpAndSettle();

        expect(opening, lessThan(itemRect(tester, target).width));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('prefers the full name when it fits', (tester) async {
      await pumpBar(
        tester,
        destinations: [
          const BottomBarDestination(
            icon: Icons.cake_outlined,
            selectedIcon: Icons.cake_rounded,
            label: 'Birthdays',
            shortLabel: 'Bdays',
          ),
          destinations.last,
        ],
      );

      expect(find.text('Birthdays'), findsOneWidget);
      expect(find.text('Bdays'), findsNothing);
    });

    testWidgets('a short label too long as well leaves the icon alone', (
      tester,
    ) async {
      final long = 'Birthdays ' * 8;
      await pumpBar(
        tester,
        destinations: [
          BottomBarDestination(
            icon: Icons.cake_outlined,
            selectedIcon: Icons.cake_rounded,
            label: long,
            shortLabel: long,
          ),
          destinations.last,
        ],
      );

      expect(tester.takeException(), isNull);
      expect(find.text(long), findsNothing);
    });

    testWidgets('an unselected destination never shows its short label', (
      tester,
    ) async {
      await pumpBar(
        tester,
        selected: 1,
        destinations: [
          const BottomBarDestination(
            icon: Icons.cake_outlined,
            selectedIcon: Icons.cake_rounded,
            label: 'Birthdays',
            shortLabel: 'Bdays',
          ),
          destinations.last,
        ],
      );

      expect(find.text('Bdays'), findsNothing);
      expect(find.text('Birthdays'), findsNothing);
      expect(find.text('Scanner'), findsOneWidget);
    });

    testWidgets('hugs its destinations, centred when no action sits beside '
        'it', (tester) async {
      await pumpBar(tester);

      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      final bar = pillRect(tester);
      expect(bar.width, lessThan(screen.width / 2));
      expect(bar.center.dx, moreOrLessEquals(screen.width / 2, epsilon: 1));
    });

    testWidgets('announces each destination and the selected one', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpBar(tester);

      // Le nom affiché n'est pas lu une seconde fois.
      expect(find.bySemanticsLabel('Birthdays'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Birthdays')),
        isSemantics(
          label: 'Birthdays',
          isButton: true,
          isSelected: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Scanner')),
        isSemantics(label: 'Scanner', isButton: true, isSelected: false),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('keeps its name, icons and tap targets at 200 % text', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await pumpBar(tester);

      expect(tester.takeException(), isNull);
      // Le nom grandit jusqu'à 130 %, dans un verre qui garde sa hauteur.
      expect(find.text('Birthdays'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('Birthdays')).textScaler!.scale(10),
        moreOrLessEquals(13),
      );
      expect(pillRect(tester).height, 64);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    });

    testWidgets('shows the name when it fits to the pixel, the icon alone one '
        'pixel short', (tester) async {
      await pumpBar(
        tester,
        trailing: FloatingAction(
          icon: Icons.add_rounded,
          label: 'Add',
          onPressed: () {},
        ),
      );
      final context = tester.element(find.byType(BottomBar));
      final painter = TextPainter(
        text: TextSpan(
          text: 'Birthdays',
          style: Theme.of(context).textTheme.labelLarge!
              .copyWith(fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      addTearDown(painter.dispose);
      // Le verre (8 + 8), deux onglets (48 + 48) et leur écart (4), le nom
      // et son écart (8).
      final pill = 16 + 2 * 48 + 4 + 8 + painter.width;
      // Les marges (24 + 24), l'écart (12) et l'action (64), le nom arrondi
      // au pixel supérieur comme le fait la barre.
      final screen =
          16 + 2 * 48 + 4 + 8 + painter.width.ceilToDouble() + 2 * 24 + 12 + 64;

      tester.view.physicalSize = Size(screen, 1200);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Birthdays'), findsOneWidget);
      expect(pillRect(tester).width, moreOrLessEquals(pill, epsilon: 0.01));

      tester.view.physicalSize = Size(screen - 1, 1200);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Birthdays'), findsNothing);
      expect(find.byIcon(Icons.cake_rounded), findsOneWidget);
      expect(pillRect(tester).height, 64);
    });

    testWidgets('mirrors right to left: the bar at the right edge, the action '
        'at its left', (tester) async {
      await tester.pumpHarness(
        Directionality(
          textDirection: TextDirection.rtl,
          child: BottomBar(
            destinations: destinations,
            selectedIndex: 0,
            onSelected: (_) {},
            trailing: FloatingAction(
              icon: Icons.add_rounded,
              label: 'Add',
              onPressed: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      final pill = pillRect(tester);
      expect(pill.right, moreOrLessEquals(screen.width - 24, epsilon: 1));
      expect(
        tester.getRect(find.byMaterialTooltip('Add')).right,
        lessThan(pill.left),
      );
      expect(find.text('Birthdays'), findsOneWidget);
    });

    testWidgets('opens no destination when the selected index is out of '
        'range', (tester) async {
      await pumpBar(tester, selected: -1);

      expect(tester.takeException(), isNull);
      expect(find.text('Birthdays'), findsNothing);
      expect(find.text('Scanner'), findsNothing);
      expect(find.byIcon(Icons.cake_outlined), findsOneWidget);
    });

    testWidgets('moves its opening to the destination tapped', (tester) async {
      await pumpSwitchingBar(tester);

      await tester.tap(find.byIcon(Icons.qr_code_scanner_rounded));
      await tester.pump();
      final opening = itemRect(tester, 'Scanner').width;
      await tester.pumpAndSettle();

      expect(find.text('Scanner'), findsOneWidget);
      expect(find.text('Birthdays'), findsNothing);
      // La pastille s'élargit en douceur.
      expect(opening, lessThan(itemRect(tester, 'Scanner').width));
    });

    testWidgets('opens at once when animations are off', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await pumpSwitchingBar(tester);

      await tester.tap(find.byIcon(Icons.qr_code_scanner_rounded));
      await tester.pump();
      final opened = itemRect(tester, 'Scanner').width;
      await tester.pumpAndSettle();

      expect(itemRect(tester, 'Scanner').width, opened);
      expect(find.text('Scanner'), findsOneWidget);
    });

    testWidgets('reports the destination tapped', (tester) async {
      final picked = await pumpBar(tester);

      await tester.tap(find.byIcon(Icons.qr_code_scanner_rounded));

      expect(picked, [1]);
    });

    testWidgets('ignores a tap on the selected destination', (tester) async {
      final picked = await pumpBar(tester, selected: 1);

      await tester.tap(find.byIcon(Icons.qr_code_scanner_rounded));

      expect(picked, isEmpty);
    });
  });
}
