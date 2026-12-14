import 'package:an_ki/features/settings/widgets/settings_section.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/test_harness.dart';

void main() {
  testWidgets('titles its rows, announced as a header', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpHarness(
      const SettingsSection(
        title: 'Préférences',
        children: [Text('Thème'), Text('Langue')],
      ),
    );

    expect(
      tester.getSemantics(find.text('Préférences')),
      isSemantics(label: 'Préférences', isHeader: true),
    );
    expect(find.text('Thème'), findsOneWidget);
    expect(find.text('Langue'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('keeps each row its own node for TalkBack', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpHarness(
      SettingsSection(
        title: 'Préférences',
        children: [
          const Text('Thème'),
          ListTile(title: const Text('Modules'), onTap: () {}),
        ],
      ),
    );

    // Une carte fusionne d'office ses descendants : la ligne « Thème »
    // finissait lue dans le bouton « Modules ».
    expect(
      tester.getSemantics(find.text('Thème')),
      isSemantics(label: 'Thème', isButton: false),
    );
    expect(
      tester.getSemantics(find.text('Modules')),
      isSemantics(label: 'Modules', isButton: true),
    );
    semantics.dispose();
  });

  testWidgets('separates the rows with one hairline each', (tester) async {
    await tester.pumpHarness(
      const SettingsSection(
        title: 'Compte',
        children: [Text('A'), Text('B'), Text('C')],
      ),
    );

    expect(find.byType(Divider), findsNWidgets(2));
    expect(
      find.descendant(of: find.byType(Card), matching: find.text('C')),
      findsOneWidget,
    );
  });

  testWidgets('a single row has no hairline', (tester) async {
    await tester.pumpHarness(
      const SettingsSection(title: 'Profil', children: [Text('Pseudo')]),
    );

    expect(find.byType(Divider), findsNothing);
  });
}
