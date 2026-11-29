import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';

import 'file_saver.dart';
import 'local_store.dart';

class ParsedBackup {
  final List<Map<String, dynamic>> entries;
  final List<Map<String, dynamic>>? categories;
  final String? exportedAt;
  final String format;

  const ParsedBackup({
    required this.entries,
    this.categories,
    this.exportedAt,
    required this.format,
  });
}

class BackupService {
  BackupService._();
  static final BackupService instance = BackupService._();

  static const _maxFile = 5 * 1024 * 1024; // 5 MB
  static const _maxUnzip = 50 * 1024 * 1024; // 50 MB
  static const _maxZipEntries = 200;
  static const _maxRows = 10000;
  static const _maxCell = 500;

  static const _excelHeaders = [
    'ID',
    'Jenis',
    'Kategori',
    'Jumlah (Rp)',
    'Metode',
    'Tanggal Transaksi',
    'Waktu Diinput',
    'Keterangan',
    'Nama Produk',
    'Kuantitas',
    'Harga/Unit (Rp)',
    'Modal/Unit (Rp)',
    'Laba Kotor (Rp)',
  ];

  // ---------- Export ----------

  Future<Uint8List> buildJsonBytes() async {
    final snapshot = await LocalStore.instance.exportSnapshot();
    final pretty = const JsonEncoder.withIndent('  ').convert(snapshot);
    return Uint8List.fromList(utf8.encode(pretty));
  }

  Future<Uint8List> buildExcelBytes() async {
    final entries = await LocalStore.instance.entries(all: true);
    final summaryAll = await LocalStore.instance.summary(from: DateTime(2000));
    final summaryMonth = await LocalStore.instance.summary();

    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet();
    final txSheet = excel['Transaksi'];

    txSheet.appendRow([for (final h in _excelHeaders) TextCellValue(h)]);

    for (final e in entries) {
      final cat = e['category'] as Map?;
      final items = (e['items'] as List?) ?? const [];
      final firstItem = items.isNotEmpty && items.first is Map ? items.first as Map : null;

      final qty = firstItem != null ? _toDouble(firstItem['quantity']) : 0.0;
      final unitRev = firstItem != null ? _toInt(firstItem['unit_revenue']) : 0;
      final unitCost = firstItem != null ? _toInt(firstItem['unit_cost']) : 0;
      final grossProfit = firstItem != null ? (qty * (unitRev - unitCost)).round() : 0;

      txSheet.appendRow([
        TextCellValue('${e['id'] ?? ''}'),
        TextCellValue(e['direction'] == 'income' ? 'Pemasukan' : 'Pengeluaran'),
        TextCellValue('${cat?['name'] ?? ''}'),
        IntCellValue(_toInt(e['amount'])),
        TextCellValue(_methodToLabel('${e['payment_method'] ?? 'cash'}')),
        TextCellValue(_fmtTimestamp('${e['occurred_at'] ?? ''}')),
        TextCellValue(_fmtTimestamp('${e['created_at'] ?? e['occurred_at'] ?? ''}')),
        TextCellValue('${e['description'] ?? ''}'),
        TextCellValue(firstItem != null ? '${firstItem['item_name'] ?? ''}' : ''),
        firstItem != null ? DoubleCellValue(qty) : TextCellValue(''),
        firstItem != null ? IntCellValue(unitRev) : TextCellValue(''),
        firstItem != null ? IntCellValue(unitCost) : TextCellValue(''),
        firstItem != null ? IntCellValue(grossProfit) : TextCellValue(''),
      ]);
    }

    final sumSheet = excel['Ringkasan'];
    sumSheet.appendRow([TextCellValue('Ringkasan Pembukuan GymBabe'), TextCellValue(_fmtTimestamp(DateTime.now().toIso8601String()))]);
    sumSheet.appendRow([TextCellValue('Periode'), TextCellValue('Bulan Ini'), TextCellValue('Semua Waktu')]);
    sumSheet.appendRow([
      TextCellValue('Total Pemasukan (Rp)'),
      IntCellValue(_toInt(summaryMonth['total_income'])),
      IntCellValue(_toInt(summaryAll['total_income'])),
    ]);
    sumSheet.appendRow([
      TextCellValue('Total Pengeluaran (Rp)'),
      IntCellValue(_toInt(summaryMonth['total_expenses'])),
      IntCellValue(_toInt(summaryAll['total_expenses'])),
    ]);
    sumSheet.appendRow([
      TextCellValue('Kas Bersih (Rp)'),
      IntCellValue(_toInt(summaryMonth['cash_net'])),
      IntCellValue(_toInt(summaryAll['cash_net'])),
    ]);
    sumSheet.appendRow([
      TextCellValue('Laba Kotor Barang (Rp)'),
      IntCellValue(_toInt(summaryMonth['product_gross_profit'])),
      IntCellValue(_toInt(summaryAll['product_gross_profit'])),
    ]);
    sumSheet.appendRow([
      TextCellValue('Estimasi Laba (Rp)'),
      IntCellValue(_toInt(summaryMonth['estimated_profit'])),
      IntCellValue(_toInt(summaryAll['estimated_profit'])),
    ]);

    if (defaultSheet != null && defaultSheet != 'Transaksi' && defaultSheet != 'Ringkasan') {
      excel.delete(defaultSheet);
    }

    final encoded = excel.encode();
    if (encoded == null) {
      throw const StoreException('Gagal membuat file Excel.');
    }
    return Uint8List.fromList(encoded);
  }

  Future<String> downloadJsonBackup() async {
    final bytes = await buildJsonBytes();
    final filename = 'gymbabe-backup-${_fileStamp()}.json';
    await saveBytesAsFile(bytes: bytes, filename: filename, mimeType: 'application/json;charset=utf-8');
    await LocalStore.instance.markBackupNow();
    return filename;
  }

  Future<String> downloadExcelBackup() async {
    final bytes = await buildExcelBytes();
    final filename = 'gymbabe-laporan-${_fileStamp()}.xlsx';
    await saveBytesAsFile(
      bytes: bytes,
      filename: filename,
      mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    await LocalStore.instance.markBackupNow();
    return filename;
  }

  // ---------- Pick & Parse ----------

  Future<ParsedBackup?> pickAndParseJson() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    final bytes = result?.files.single.bytes;
    if (bytes == null) return null;
    return parseJsonBackup(bytes);
  }

  Future<ParsedBackup?> pickAndParseExcel() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
      withData: true,
    );
    final bytes = result?.files.single.bytes;
    if (bytes == null) return null;
    return parseExcelBackup(bytes);
  }

  ParsedBackup parseJsonBackup(Uint8List bytes) {
    if (bytes.length > _maxFile) {
      throw const StoreException('File JSON terlalu besar (maks 5 MB).');
    }
    dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const StoreException('Format file JSON tidak valid.');
    }

    if (decoded is Map<String, dynamic>) {
      final rawEntries = decoded['entries'];
      if (rawEntries is! List) {
        throw const StoreException('File backup JSON tidak memiliki daftar transaksi (entries).');
      }
      final entries = <Map<String, dynamic>>[
        for (final item in rawEntries)
          if (item is Map) Map<String, dynamic>.from(item),
      ];
      List<Map<String, dynamic>>? categories;
      if (decoded['categories'] is List) {
        categories = [
          for (final item in (decoded['categories'] as List))
            if (item is Map) Map<String, dynamic>.from(item),
        ];
      }
      return ParsedBackup(
        entries: entries,
        categories: categories,
        exportedAt: decoded['exported_at']?.toString(),
        format: 'JSON',
      );
    }

    if (decoded is List) {
      final entries = <Map<String, dynamic>>[
        for (final item in decoded)
          if (item is Map) Map<String, dynamic>.from(item),
      ];
      return ParsedBackup(entries: entries, format: 'JSON');
    }

    throw const StoreException('Struktur file backup JSON tidak dikenali.');
  }

  ParsedBackup parseExcelBackup(Uint8List bytes) {
    _validateXlsx(bytes);
    final workbook = Excel.decodeBytes(bytes);
    if (workbook.tables.isEmpty) {
      throw const StoreException('File Excel tidak memiliki sheet.');
    }

    final sheet = workbook.tables['Transaksi'] ?? workbook.tables.values.first;
    final rows = sheet.rows.take(_maxRows).toList();
    if (rows.length < 2) {
      throw const StoreException('File Excel kosong atau tidak memiliki baris transaksi.');
    }

    final headers = [for (final c in rows.first) _clean(c?.value).toLowerCase()];
    int colOf(List<String> names) {
      for (final name in names) {
        final idx = headers.indexWhere((h) => h == name || h.contains(name));
        if (idx >= 0) return idx;
      }
      return -1;
    }

    final idxId = colOf(['id']);
    final idxJenis = colOf(['jenis', 'direction', 'tipe']);
    final idxKategori = colOf(['kategori', 'category']);
    final idxJumlah = colOf(['jumlah', 'amount', 'nominal']);
    final idxMetode = colOf(['metode', 'payment']);
    final idxTanggal = colOf(['tanggal transaksi', 'occurred_at', 'tanggal']);
    final idxWaktuInput = colOf(['waktu diinput', 'waktu input', 'created_at', 'diinput']);
    final idxKet = colOf(['keterangan', 'description', 'catatan']);
    final idxProduk = colOf(['nama produk', 'produk', 'item_name']);
    final idxQty = colOf(['kuantitas', 'qty', 'quantity']);
    final idxHarga = colOf(['harga/unit', 'unit_revenue', 'harga']);
    final idxModal = colOf(['modal/unit', 'unit_cost', 'modal']);

    if (idxJumlah < 0) {
      throw const StoreException('Kolom "Jumlah (Rp)" tidak ditemukan di file Excel.');
    }

    String cellAt(List<Data?> row, int idx) => (idx >= 0 && idx < row.length) ? _clean(row[idx]?.value) : '';

    final entries = <Map<String, dynamic>>[];
    for (var i = 1; i < rows.length; i++) {
      final row = rows[i];
      final amount = _toInt(cellAt(row, idxJumlah));
      if (amount <= 0) continue;

      final jenisRaw = cellAt(row, idxJenis).toLowerCase();
      final direction = (jenisRaw.contains('keluar') || jenisRaw == 'expense') ? 'expense' : 'income';
      final categoryName = cellAt(row, idxKategori);
      final occurredAt = _parseDateString(cellAt(row, idxTanggal)) ?? DateTime.now();
      final createdAt = _parseDateString(cellAt(row, idxWaktuInput)) ?? occurredAt;
      final desc = cellAt(row, idxKet);
      final id = cellAt(row, idxId);

      final items = <Map<String, dynamic>>[];
      final prodName = cellAt(row, idxProduk);
      final qty = _toDouble(cellAt(row, idxQty));
      if (prodName.isNotEmpty && qty > 0) {
        final unitRev = _toInt(cellAt(row, idxHarga));
        final unitCost = _toInt(cellAt(row, idxModal));
        items.add({
          'item_name': prodName,
          'quantity': qty,
          'unit_revenue': unitRev > 0 ? unitRev : (amount / qty).round(),
          'unit_cost': unitCost,
        });
      }

      entries.add({
        if (id.isNotEmpty) 'id': id,
        'direction': direction,
        'category_name': categoryName,
        'amount': amount,
        'payment_method': cellAt(row, idxMetode),
        'occurred_at': occurredAt.toIso8601String(),
        'created_at': createdAt.toIso8601String(),
        'description': desc.isNotEmpty ? desc : (prodName.isNotEmpty ? prodName : '-'),
        'status': 'posted',
        'items': items,
      });
    }

    if (entries.isEmpty) {
      throw const StoreException('Tidak ada baris transaksi valid yang dapat diimpor dari Excel.');
    }

    return ParsedBackup(entries: entries, format: 'Excel');
  }

  // ---------- Helpers ----------

  void _validateXlsx(Uint8List b) {
    if (b.length > _maxFile) throw const StoreException('File terlalu besar (maks 5 MB).');
    if (b.length < 4 || b[0] != 0x50 || b[1] != 0x4B) {
      throw const StoreException('Bukan file .xlsx yang valid.');
    }
    final files = ZipDecoder().decodeBytes(b).files;
    if (files.length > _maxZipEntries) {
      throw const StoreException('Struktur file Excel tidak valid.');
    }
    var total = 0;
    for (final f in files) {
      total += f.size;
      final n = f.name.toLowerCase();
      if (n.contains('..') || n.contains('vbaproject') || n.contains('externallinks')) {
        throw const StoreException('File mengandung konten berbahaya (macro/external links).');
      }
    }
    if (total > _maxUnzip) {
      throw const StoreException('Ukuran file setelah ekstrak terlalu besar.');
    }
  }

  String _clean(Object? v) {
    var s = (v?.toString() ?? '').replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '').trim();
    return s.length > _maxCell ? s.substring(0, _maxCell) : s;
  }

  String _fmtTimestamp(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  DateTime? _parseDateString(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    final direct = DateTime.tryParse(s.replaceFirst(' ', 'T'));
    if (direct != null) return direct;

    // Support DD/MM/YYYY HH:mm or DD/MM/YYYY
    final match = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})(?:\s+(\d{1,2}):(\d{2}))?$').firstMatch(s);
    if (match != null) {
      final d = int.parse(match.group(1)!);
      final mo = int.parse(match.group(2)!);
      final y = int.parse(match.group(3)!);
      final hh = match.group(4) != null ? int.parse(match.group(4)!) : 0;
      final mm = match.group(5) != null ? int.parse(match.group(5)!) : 0;
      return DateTime(y, mo, d, hh, mm);
    }
    return null;
  }

  String _methodToLabel(String method) => switch (method) {
        'cash' => 'Tunai',
        'transfer' => 'Transfer',
        'card' => 'Kartu',
        _ => 'Lainnya',
      };

  String _fileStamp() {
    final n = DateTime.now();
    final y = n.year.toString().padLeft(4, '0');
    final mo = n.month.toString().padLeft(2, '0');
    final d = n.day.toString().padLeft(2, '0');
    final hh = n.hour.toString().padLeft(2, '0');
    final mm = n.minute.toString().padLeft(2, '0');
    return '$y-$mo-${d}_$hh-$mm';
  }

  int _toInt(Object? v) {
    if (v is int) return v;
    if (v is num) return v.round();
    final cleaned = '${v ?? ''}'.replaceAll(RegExp(r'[^0-9\-]'), '');
    return int.tryParse(cleaned) ?? 0;
  }

  double _toDouble(Object? v) {
    if (v is num) return v.toDouble();
    final s = '${v ?? ''}'.replaceAll(',', '.').trim();
    return double.tryParse(s) ?? 0;
  }
}
