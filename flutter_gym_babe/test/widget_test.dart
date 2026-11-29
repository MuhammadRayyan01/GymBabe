import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_gym_babe/app_shell.dart';

void main() {
  testWidgets('AppShell renders dashboard navigation without login or logout controls', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: AppShell()));

    expect(find.text('Dashboard & Katalog'), findsOneWidget);
    expect(find.text('Input Data'), findsOneWidget);
    expect(find.text('Masuk ke GymBabe'), findsNothing);
    expect(find.byIcon(Icons.logout), findsNothing);
  });
}
