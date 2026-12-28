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
    final persediaanCat = GymStore.instance.categories.firstWhere((c) => c['name'] == 'Persediaan');

    await GymStore.instance.createEntry({
      'direction': 'expense',
      'category_id': persediaanCat['id'],
      'amount': 60000,
      'occurred_at': DateTime.now().toIso8601String(),
      'payment_method': 'cash',
      'description': 'Stok Whey Isolate',
      'items': [
        {
          'item_name': 'Whey Isolate',
          'quantity': 1,
          'unit_revenue': 90000,
          'unit_cost': 60000,
          'wholesale_price': 60000,
        }
      ],
    });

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

    expect(GymStore.instance.entries.length, 2);
    expect(GymStore.instance.inventory.single.stock, 0);
    expect(GymStore.instance.inventory.single.isOutOfStock, isTrue);
    expect(GymStore.instance.matchesQuickSearch(created, 'whey'), isTrue);
    expect(GymStore.instance.matchesQuickSearch(created, 'tidak-ada'), isFalse);

    await GymStore.instance.voidEntry('${created['id']}');
    expect(GymStore.instance.entries.length, 1);
    expect(GymStore.instance.inventory.single.stock, 1);
  });

  test('LocalStore stamps created_at separately from occurred_at and calculates summary', () async {
    final cats = await LocalStore.instance.categories();
    expect(cats.length, 6);

    final barangCat = cats.firstWhere((c) => c['tracks_margin'] == true);
    final membershipCat = cats.firstWhere((c) => c['name'] == 'Membership');
    final persediaanCat = cats.firstWhere((c) => c['name'] == 'Persediaan');

    final inputTime = DateTime(2026, 11, 29, 13, 45);
    final txDate = DateTime(2026, 11, 28, 10, 0);

    await LocalStore.instance.createEntry(
      {
        'direction': 'expense',
        'category_id': persediaanCat['id'],
        'amount': 50000,
        'occurred_at': DateTime(2026, 11, 27, 11, 0).toIso8601String(),
        'payment_method': 'cash',
        'description': 'Beli galon dan whey',
        'items': [
          {
            'item_name': 'Whey Protein',
            'quantity': 2,
            'unit_revenue': 50000,
            'unit_cost': 35000,
            'wholesale_price': 70000,
          },
        ],
      },
      nowOverride: DateTime(2026, 11, 27, 11, 2),
    );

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

  test('BackupService Excel round-trip preserves entries, items, and created_at', () async {
    final cats = await LocalStore.instance.categories();
    final barangCat = cats.firstWhere((c) => c['tracks_margin'] == true);
    final persediaanCat = cats.firstWhere((c) => c['name'] == 'Persediaan');
    final inputTime = DateTime(2026, 11, 29, 14, 20);

    await LocalStore.instance.createEntry(
      {
        'direction': 'expense',
        'category_id': persediaanCat['id'],
        'amount': 50000,
        'occurred_at': DateTime(2026, 11, 28, 10, 0).toIso8601String(),
        'payment_method': 'cash',
        'description': '',
        'items': [
          {
            'item_name': 'Creatine',
            'quantity': 1,
            'unit_revenue': 75000,
            'unit_cost': 50000,
            'wholesale_price': 50000,
          },
        ],
      },
      nowOverride: DateTime(2026, 11, 28, 10, 5),
    );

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

    final excelBytes = await BackupService.instance.buildExcelBytes();
    final parsedExcel = BackupService.instance.parseExcelBackup(excelBytes);
    expect(parsedExcel.entries.length, 2);
    final excelSale = parsedExcel.entries.firstWhere((e) => e['direction'] == 'income');
    final restoredCreated = DateTime.parse('${excelSale['created_at']}');
    expect(restoredCreated.hour, 14);
    expect(restoredCreated.minute, 20);
    expect((excelSale['items'] as List).first['item_name'], 'Creatine');

    final res = await LocalStore.instance.importData(
      incomingEntries: parsedExcel.entries,
      replace: true,
    );
    expect(res.added, 2);
    final entriesAfter = await LocalStore.instance.entries(all: true);
    expect(entriesAfter.length, 2);
    final restoredSale = entriesAfter.firstWhere((e) => e['direction'] == 'income');
    expect(restoredSale['amount'], 75000);
  });

  test('Inventory merges restocks, uses latest selling price, handles decimals, and blocks overselling', () async {
    await GymStore.instance.init();
    final persediaanCat = GymStore.instance.categories.firstWhere((c) => c['name'] == 'Persediaan');
    final barangCat = GymStore.instance.categories.firstWhere((c) => c['tracks_margin'] == true);

    // Legacy Persediaan without selling price (unit_revenue == 0) must be hidden.
    await GymStore.instance.createEntry({
      'direction': 'expense',
      'category_id': persediaanCat['id'],
      'amount': 20000,
      'occurred_at': DateTime(2026, 12, 1, 8, 0).toIso8601String(),
      'payment_method': 'cash',
      'description': 'Data lama',
      'items': [
        {
          'item_name': 'Barang Lama',
          'quantity': 10,
          'unit_revenue': 0,
          'unit_cost': 2000,
        },
      ],
    });

    // First Aqua batch: 12 pcs, wholesale 15000 (unit_cost 1250), selling 1500.
    await GymStore.instance.createEntry({
      'direction': 'expense',
      'category_id': persediaanCat['id'],
      'amount': 15000,
      'occurred_at': DateTime(2026, 12, 2, 9, 0).toIso8601String(),
      'payment_method': 'cash',
      'description': '',
      'items': [
        {
          'item_name': 'Aqua',
          'quantity': 12,
          'unit_revenue': 1500,
          'unit_cost': 1250,
          'wholesale_price': 15000,
        },
      ],
    });

    // Restock Aqua (different casing): 12 pcs, wholesale 18000, new selling price 2000.
    await GymStore.instance.createEntry({
      'direction': 'expense',
      'category_id': persediaanCat['id'],
      'amount': 18000,
      'occurred_at': DateTime(2026, 12, 3, 9, 0).toIso8601String(),
      'payment_method': 'cash',
      'description': '',
      'items': [
        {
          'item_name': 'aqua',
          'quantity': 12,
          'unit_revenue': 2000,
          'unit_cost': 1500,
          'wholesale_price': 18000,
        },
      ],
    });

    // Decimal stock item (kg).
    await GymStore.instance.createEntry({
      'direction': 'expense',
      'category_id': persediaanCat['id'],
      'amount': 100000,
      'occurred_at': DateTime(2026, 12, 3, 10, 0).toIso8601String(),
      'payment_method': 'cash',
      'description': '',
      'items': [
        {
          'item_name': 'Whey Curah',
          'quantity': 2.5,
          'unit_revenue': 60000,
          'unit_cost': 40000,
          'wholesale_price': 100000,
        },
      ],
    });

    expect(GymStore.instance.inventory.length, 2);
    final aqua = GymStore.instance.findInventoryItem('AQUA')!;
    expect(aqua.stock, 24);
    expect(aqua.sellingPrice, 2000);
    expect(aqua.unitCost, 1375); // (15000 + 18000) / 24

    // Multi-item sale with decimal qty and optional empty description.
    final sale = await GymStore.instance.createEntry({
      'direction': 'income',
      'category_id': barangCat['id'],
      'amount': 94000,
      'occurred_at': DateTime(2026, 12, 4, 12, 0).toIso8601String(),
      'payment_method': 'cash',
      'description': '',
      'items': [
        {'item_name': 'aqua', 'quantity': 2, 'unit_revenue': 2000, 'unit_cost': 1375},
        {'item_name': 'Whey Curah', 'quantity': 1.5, 'unit_revenue': 60000, 'unit_cost': 40000},
      ],
    });

    expect(GymStore.instance.findInventoryItem('aqua')!.stock, 22);
    expect(GymStore.instance.findInventoryItem('Whey Curah')!.stock, 1.0);
    expect(formatQty(22.0), '22');
    expect(formatQty(1.5), '1.5');
    expect(entryItemSummary(sale), 'aqua × 2, Whey Curah × 1.5');

    // Overselling must throw StoreException and keep stock unchanged.
    await expectLater(
      () => GymStore.instance.createEntry({
        'direction': 'income',
        'category_id': barangCat['id'],
        'amount': 120000,
        'occurred_at': DateTime(2026, 12, 4, 13, 0).toIso8601String(),
        'payment_method': 'cash',
        'description': '',
        'items': [
          {'item_name': 'Whey Curah', 'quantity': 2, 'unit_revenue': 60000, 'unit_cost': 40000},
        ],
      }),
      throwsA(isA<StoreException>()),
    );
    expect(GymStore.instance.findInventoryItem('Whey Curah')!.stock, 1.0);
  });

  testWidgets('InputPage shows inventory table for Penjualan Barang with Habis badge and over-stock warning', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await GymStore.instance.init();
    final persediaanCat = GymStore.instance.categories.firstWhere((c) => c['name'] == 'Persediaan');
    final barangCat = GymStore.instance.categories.firstWhere((c) => c['tracks_margin'] == true);

    await GymStore.instance.createEntry({
      'direction': 'expense',
      'category_id': persediaanCat['id'],
      'amount': 15000,
      'occurred_at': DateTime.now().toIso8601String(),
      'payment_method': 'cash',
      'description': '',
      'items': [
        {
          'item_name': 'Aqua',
          'quantity': 12,
          'unit_revenue': 2000,
          'unit_cost': 1250,
          'wholesale_price': 15000,
        },
      ],
    });
    await GymStore.instance.createEntry({
      'direction': 'expense',
      'category_id': persediaanCat['id'],
      'amount': 10000,
      'occurred_at': DateTime.now().toIso8601String(),
      'payment_method': 'cash',
      'description': '',
      'items': [
        {
          'item_name': 'Pocari',
          'quantity': 1,
          'unit_revenue': 8000,
          'unit_cost': 10000,
          'wholesale_price': 10000,
        },
      ],
    });
    await GymStore.instance.createEntry({
      'direction': 'income',
      'category_id': barangCat['id'],
      'amount': 8000,
      'occurred_at': DateTime.now().toIso8601String(),
      'payment_method': 'cash',
      'description': '',
      'items': [
        {'item_name': 'Pocari', 'quantity': 1, 'unit_revenue': 8000, 'unit_cost': 10000},
      ],
    });

    await tester.pumpWidget(const MaterialApp(home: AppShell()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Input Data'));
    await tester.pumpAndSettle();

    // Switch category from Membership to Penjualan Barang.
    await tester.tap(find.text('Membership').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Penjualan Barang').last);
    await tester.pumpAndSettle();

    expect(find.text('BARANG'), findsOneWidget);
    expect(find.text('HARGA'), findsOneWidget);
    expect(find.text('QTY'), findsOneWidget);
    expect(find.text('Aqua'), findsOneWidget);
    expect(find.text('Stok: 12'), findsOneWidget);
    expect(find.text('Pocari'), findsOneWidget);
    expect(find.text('Habis'), findsOneWidget);
    expect(find.text('Keterangan (opsional)'), findsOneWidget);

    // Qty input for Aqua is disabled until its checkbox is checked.
    final qtyField = find.byKey(const ValueKey('sale_qty_aqua'));
    expect(tester.widget<TextField>(qtyField).enabled, isFalse);
    // Out-of-stock Pocari checkbox is disabled.
    final checkboxes = find.byType(Checkbox);
    expect(tester.widget<Checkbox>(checkboxes.at(1)).onChanged, isNull);

    // Check Aqua -> enables & focuses Qty with default '1'.
    await tester.tap(checkboxes.first);
    await tester.pumpAndSettle();
    final qtyWidgetAfterCheck = tester.widget<TextField>(qtyField);
    expect(qtyWidgetAfterCheck.enabled, isTrue);
    expect(qtyWidgetAfterCheck.focusNode?.hasFocus, isTrue);
    expect(qtyWidgetAfterCheck.controller?.text, '1');

    // Clear Qty to empty -> focus MUST remain inside the Qty field.
    await tester.enterText(qtyField, '');
    await tester.pump();
    final qtyWidgetAfterClear = tester.widget<TextField>(qtyField);
    expect(qtyWidgetAfterClear.focusNode?.hasFocus, isTrue);
    expect(find.textContaining('Isi Qty > 0 untuk: Aqua'), findsOneWidget);

    // Enter over-stock qty for Aqua (15 > 12).
    await tester.enterText(qtyField, '15');
    await tester.pump();
    expect(find.textContaining('Melebihi stok (tersisa 12)'), findsOneWidget);

    // Uncheck Aqua -> removes it from cart and clears warning.
    await tester.tap(checkboxes.first);
    await tester.pump();
    expect(find.textContaining('Melebihi stok'), findsNothing);
    expect(tester.widget<TextField>(qtyField).enabled, isFalse);

    // Switch to Pengeluaran -> Persediaan, then back to Pemasukan -> must reopen Penjualan Barang!
    await tester.tap(find.text('Pengeluaran'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Peralatan').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Persediaan').last);
    await tester.pumpAndSettle();
    expect(find.text('Harga grosir (Rp)'), findsOneWidget);

    await tester.tap(find.text('Pemasukan'));
    await tester.pumpAndSettle();
    expect(find.text('BARANG'), findsOneWidget);
    expect(find.text('Catat Penjualan Barang'), findsOneWidget);

    // Returning to Pengeluaran must reopen Persediaan!
    await tester.tap(find.text('Pengeluaran'));
    await tester.pumpAndSettle();
    expect(find.text('Harga grosir (Rp)'), findsOneWidget);
  });
}
