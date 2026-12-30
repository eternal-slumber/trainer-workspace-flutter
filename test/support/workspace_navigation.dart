import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> openWorkspaceSection(WidgetTester tester, String title) async {
  final tab = find.widgetWithText(NavigationDestination, title);
  if (tab.evaluate().isNotEmpty) {
    await tester.tap(tab);
  } else {
    await tester.tap(find.widgetWithText(NavigationDestination, 'Ещё'));
    await tester.pumpAndSettle();
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await tester.pumpAndSettle();
    final row = find.widgetWithText(ListTile, title);
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(row);
  }
  await tester.pumpAndSettle();
}
