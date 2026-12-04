import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_gym_babe/app_shell.dart';
import 'package:flutter_gym_babe/services/backup_service.dart';
import 'package:flutter_gym_babe/services/local_store.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('AppShell renders offline navigation with Backup tab and no login/logout', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: AppShell()));
    await tester.pumpAndSettle();

    expect(find.text('Dashboard & Katalog'), findsWidgets);
    expect(find.text('Input Data'), findsOneWidget);
    expect(find.text('Backup & Data'), findsOneWidget);
    expect(find.text('Masuk ke GymBabe'), findsNothing);
    expect(find.byIcon(Icons.logout), findsNothing);
  });

  test('LocalStore stamps created_at separately from occurred_at and calculates summary', () async {
    final cats = await LocalStore.instance.categories();
    expect(cats.length, 6);

    final barangCat = cats.firstWhere((c) => c['tracks_margin'] == true);
    final membershipCat = cats.firstWhere((c) => c['name'] == 'Membership');
    final persediaanCat = cats.firstWhere((c) => c['name'] == 'Persediaan');

    final inputTime = DateTime(2026, 11, 29, 13, 45);
    final txDate = DateTime(2026, 11, 28, 10, 0);

    final created = await LocalStore.instance.createEntry(
      {
        'direction': 'income',
        'category_id': barangCat['id'],
        'amount': 100000,
        'occurred_at': txDate.toIso8601String(),
        'payment_method': 'cash',
        'description': 'Whey 2 sachet',
        'items': [
          {
            'item_name': 'Whey Protein',
            'quantity': 2,
            'unit_revenue': 50000,
            'unit_cost': 35000,
          },
        ],
      },
      nowOverride: inputTime,
    );

    expect(created['created_at'], inputTime.toIso8601String());
    expect(created['occurred_at'], txDate.toIso8601String());

    await LocalStore.instance.createEntry(
      {
        'direction': 'income',
        'category_id': membershipCat['id'],
        'amount': 200000,
        'occurred_at': DateTime(2026, 11, 29, 9, 0).toIso8601String(),
        'payment_method': 'transfer',
        'description': 'Member Bulanan Budi',
      },
      nowOverride: DateTime(2026, 11, 29, 9, 5),
    );

    await LocalStore.instance.createEntry(
      {
        'direction': 'expense',
        'category_id': persediaanCat['id'],
        'amount': 50000,
        'occurred_at': DateTime(2026, 11, 29, 11, 0).toIso8601String(),
        'payment_method': 'cash',
        'description': 'Beli galon',
      },
      nowOverride: DateTime(2026, 11, 29, 11, 2),
    );

    final summary = await LocalStore.instance.summary(
      from: DateTime(2026, 11, 1),
      to: DateTime(2026, 11, 30),
    );
    expect(summary['total_income'], 300000);
    expect(summary['total_expenses'], 50000);
    expect(summary['cash_net'], 250000);
    expect(summary['product_gross_profit'], 30000); // 2 * (50000 - 35000)
    expect(summary['estimated_profit'], 180000); // 200000 + 30000 - 50000
  });

  test('BackupService JSON and Excel round-trip preserves entries, items, and created_at', () async {
    final cats = await LocalStore.instance.categories();
    final barangCat = cats.firstWhere((c) => c['tracks_margin'] == true);
    final inputTime = DateTime(2026, 11, 29, 14, 20);

    await LocalStore.instance.createEntry(
      {
        'direction': 'income',
        'category_id': barangCat['id'],
        'amount': 75000,
        'occurred_at': DateTime(2026, 11, 29, 14, 15).toIso8601String(),
        'payment_method': 'transfer',
        'description': 'Creatine 1 pack',
        'items': [
          {
            'item_name': 'Creatine',
            'quantity': 1,
            'unit_revenue': 75000,
            'unit_cost': 50000,
          },
        ],
      },
      nowOverride: inputTime,
    );

    // JSON round-trip
    final jsonBytes = await BackupService.instance.buildJsonBytes();
    final parsedJson = BackupService.instance.parseJsonBackup(jsonBytes);
    expect(parsedJson.entries.length, 1);
    expect(parsedJson.entries.first['created_at'], inputTime.toIso8601String());

    // Excel round-trip
    final excelBytes = await BackupService.instance.buildExcelBytes();
    final parsedExcel = BackupService.instance.parseExcelBackup(excelBytes);
    expect(parsedExcel.entries.length, 1);
    final restoredCreated = DateTime.parse('${parsedExcel.entries.first['created_at']}');
    expect(restoredCreated.hour, 14);
    expect(restoredCreated.minute, 20);
    expect((parsedExcel.entries.first['items'] as List).first['item_name'], 'Creatine');

    // Clear and restore from Excel
    final res = await LocalStore.instance.importData(
      incomingEntries: parsedExcel.entries,
      replace: true,
    );
    expect(res.added, 1);
    final entriesAfter = await LocalStore.instance.entries(all: true);
    expect(entriesAfter.length, 1);
    expect(entriesAfter.first['amount'], 75000);
  });
}
