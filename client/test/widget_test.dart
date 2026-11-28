import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:client/main.dart';

void main() {
  testWidgets('App shell renders without crashing', (WidgetTester tester) async {
    await tester.pumpWidget(const CeylonShieldApp());
    // The app boots with _AppShell which shows HomeScreen tab.
    // We just verify it inflates without error.
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
