import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'finders.dart';

void main() {
  testWidgets('finds a material_ui Tooltip excluded from semantics', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Tooltip(
          message: 'Nom',
          excludeFromSemantics: true,
          child: SizedBox(),
        ),
      ),
    );
    expect(find.byMaterialTooltip('Nom'), findsOneWidget);
    // Le finder du framework rate ce cas : c'est la raison d'être de celui-ci.
    expect(find.byTooltip('Nom'), findsNothing);
  });

  testWidgets('finds a plain Tooltip like byTooltip, and by RegExp', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Tooltip(message: 'Autre', child: SizedBox()),
      ),
    );
    expect(find.byMaterialTooltip('Autre'), findsOneWidget);
    expect(find.byTooltip('Autre'), findsOneWidget);
    expect(find.byMaterialTooltip(RegExp('^Aut')), findsOneWidget);
    expect(find.byMaterialTooltip('Nom'), findsNothing);
  });
}
