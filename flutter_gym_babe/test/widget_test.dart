import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_gym_babe/app_shell.dart';
import 'package:flutter_gym_babe/main.dart';
import 'package:flutter_gym_babe/services/backup_service.dart';
import 'package:flutter_gym_babe/services/gym_store.dart';
import 'package:flutter_gym_babe/services/local_store.dart';
import 'package:flutter_gym_babe/theme.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GymStore.instance.resetForTest();
  });

  testWidgets('Desktop POS layout (>= 1024px) renders fixed sidebar, quick search, network badge, and zero-spinner tabs', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: AppShell()));
    await tester.pumpAndSettle();

    expect(find.text('OPERASIONAL KASIR'), findsOneWidget);
    expect(find.text('Dashboard & Katalog'), findsWidgets);
    expect(find.text('Input Data'), findsOneWidget);
    expect(find.text('Backup & Data'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.textContaining('Online'), findsWidgets);

    // Switch to Input Data & Backup & Data without any full-screen spinner
    await tester.tap(find.text('Input Data'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Simpan Transaksi'), findsOneWidget);

    await tester.tap(find.text('Backup & Data'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Hubungkan Supabase'), findsOneWidget);

    // Simulate offline transition -> shows Mode Offline indicator cleanly without crashing
    GymStore.instance.setOnlineForTest(false);
    await tester.pump();
    expect(find.textContaining('Mode Offline'), findsWidgets);
  });

  testWidgets('Mobile layout (< 768px) renders Bottom NavigationBar and offline banner when offline', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: AppShell()));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('OPERASIONAL KASIR'), findsNothing);

    GymStore.instance.setOnlineForTest(false);
    await tester.pump();
    expect(find.textContaining('Mode Offline - Menampilkan data terakhir'), findsOneWidget);
  });

  testWidgets('All pages use rectangular 8px rounded button shapes instead of full pill shapes', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final theme = Theme.of(tester.element(find.byType(AppShell)));
    expect(theme.filledButtonTheme.style?.shape?.resolve({}), equals(kButtonShape));
    expect(theme.outlinedButtonTheme.style?.shape?.resolve({}), equals(kButtonShape));
    expect(theme.elevatedButtonTheme.style?.shape?.resolve({}), equals(kButtonShape));
    expect(theme.textButtonTheme.style?.shape?.resolve({}), equals(kButtonShape));
    expect(theme.segmentedButtonTheme.style?.shape?.resolve({}), equals(kButtonShape));

    // Verify rendered FilledButton on Dashboard ("Tambah Data Baris") resolves to RoundedRectangleBorder(8)
    final addButtonMaterial = tester.widget<Material>(
      find.descendant(
        of: find.widgetWithText(FilledButton, 'Tambah Data Baris'),
        matching: find.byType(Material),
      ).first,
    );
    expect(addButtonMaterial.shape, equals(kButtonShape));

    // Switch to Input Data and verify SegmentedButton & FilledButton render cleanly
    await tester.tap(find.text('Input Data'));
    await tester.pumpAndSettle();
    final saveButtonMaterial = tester.widget<Material>(
      find.descendant(
        of: find.widgetWithText(FilledButton, 'Simpan Transaksi'),
        matching: find.byType(Material),
      ).first,
    );
    expect(saveButtonMaterial.shape, equals(kButtonShape));

    // Switch to Backup & Data and verify FilledButton & OutlinedButton
    await tester.tap(find.text('Backup & Data'));
    await tester.pumpAndSettle();
    final backupOutlinedMaterial = tester.widget<Material>(
      find.descendant(
        of: find.widgetWithText(OutlinedButton, 'Hubungkan Supabase'),
        matching: find.byType(Material),
      ).first,
    );
    expect(
      backupOutlinedMaterial.shape,
      isA<RoundedRectangleBorder>().having(
        (s) => s.borderRadius,
        'borderRadius',
        BorderRadius.circular(kButtonRadius),
      ),
    );
  });

  test('GymStore optimistic createEntry, quickSearch, and voidEntry update state immediately', () async {
    await GymStore.instance.init();
    final barangCat = GymStore.instance.categories.firstWhere((c) => c['tracks_margin'] == true);

    final created = await GymStore.instance.createEntry({
      'direction': 'income',
      'category_id': barangCat['id'],
      'amount': 90000,
      'occurred_at': DateTime.now().toIso8601String(),
      'payment_method': 'cash',
      'description': 'Beli Whey Coklat',
      'items': [
        {
          'item_name': 'Whey Isolate',
          'quantity': 1,
          'unit_revenue': 90000,
          'unit_cost': 60000,
        }
      ],
    });

    expect(GymStore.instance.entries.length, 1);
    expect(GymStore.instance.matchesQuickSearch(created, 'whey'), isTrue);
    expect(GymStore.instance.matchesQuickSearch(created, 'tidak-ada'), isFalse);

    await GymStore.instance.voidEntry('${created['id']}');
    expect(GymStore.instance.entries, isEmpty);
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
        'member_type': 'Member Baru',
        'member_ktp': '3578010101990001',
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
    expect(summary['product_gross_profit'], 30000);
    expect(summary['estimated_profit'], 180000);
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

    final jsonBytes = await BackupService.instance.buildJsonBytes();
    final parsedJson = BackupService.instance.parseJsonBackup(jsonBytes);
    expect(parsedJson.entries.length, 1);
    expect(parsedJson.entries.first['created_at'], inputTime.toIso8601String());

    final excelBytes = await BackupService.instance.buildExcelBytes();
    final parsedExcel = BackupService.instance.parseExcelBackup(excelBytes);
    expect(parsedExcel.entries.length, 1);
    final restoredCreated = DateTime.parse('${parsedExcel.entries.first['created_at']}');
    expect(restoredCreated.hour, 14);
    expect(restoredCreated.minute, 20);
    expect((parsedExcel.entries.first['items'] as List).first['item_name'], 'Creatine');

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
