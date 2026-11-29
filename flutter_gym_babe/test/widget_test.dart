import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_gym_babe/pages/login_page.dart';

void main() {
  testWidgets('Login page renders without API URL field and toggles register mode', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: LoginPage(onSignedIn: () {})));

    expect(find.text('Masuk ke GymBabe'), findsOneWidget);
    expect(find.text('Alamat API'), findsNothing);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Kata sandi'), findsOneWidget);

    await tester.tap(find.text('Belum punya akun? Daftar'));
    await tester.pump();

    expect(find.text('Buat akun GymBabe'), findsOneWidget);
    expect(find.text('Nama'), findsOneWidget);
    expect(find.text('Nama gym'), findsOneWidget);
  });
}
