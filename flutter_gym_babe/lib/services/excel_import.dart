import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

const maxFile = 5 * 1024 * 1024;    // 5 MB
const maxUnzip = 50 * 1024 * 1024;  // 50 MB setelah di-unzip
const maxEntries = 200, maxRows = 5000, maxCols = 50, maxCell = 500;

// 1. Pilih file (hanya xlsx), ambil bytes langsung agar jalan di web juga
Future<Uint8List?> pickExcel() async {
  final r = await FilePicker.platform.pickFiles(
      type: FileType.custom, allowedExtensions: ['xlsx'], withData: true);
  return r?.files.single.bytes;
}

// 2. Validasi file sebelum diparse
void validate(Uint8List b) {
  if (b.length > maxFile) throw 'File terlalu besar (maks 5 MB)';
  if (b.length < 4 || b[0] != 0x50 || b[1] != 0x4B) throw 'Bukan file xlsx valid';
  final files = ZipDecoder().decodeBytes(b).files;
  if (files.length > maxEntries) throw 'Struktur file mencurigakan';
  var total = 0;
  for (final f in files) {
    total += f.size;
    final n = f.name.toLowerCase();
    if (n.contains('..') || n.contains('vbaproject') || n.contains('externallinks')) {
      throw 'File mengandung konten berbahaya';
    }
  }
  if (total > maxUnzip) throw 'Ukuran setelah ekstrak terlalu besar';
}

// 3. Bersihkan nilai sel
String clean(Object? v) {
  var s = (v?.toString() ?? '').replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '').trim();
  return s.length > maxCell ? s.substring(0, maxCell) : s;
}

// 4. Parse (dijalankan di isolate lewat compute)
List<List<String>> parse(Uint8List b) {
  final sheet = Excel.decodeBytes(b).tables.values.first;
  return sheet.rows
      .take(maxRows)
      .map((r) => r.take(maxCols).map((c) => clean(c?.value)).toList())
      .toList();
}

// 5. UI
class ImportPage extends StatefulWidget {
  const ImportPage({super.key});
  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  List<List<String>> data = [];
  String? error;

  Future<void> _import() async {
    try {
      final b = await pickExcel();
      if (b == null) return;
      validate(b);
      final rows = await compute(parse, b);
      setState(() { data = rows; error = null; });
    } catch (e) {
      setState(() => error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Import Excel')),
        body: Column(children: [
          ElevatedButton(onPressed: _import, child: const Text('Pilih Excel')),
          if (error != null) Text(error!, style: const TextStyle(color: Colors.red)),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SingleChildScrollView(
                child: DataTable(
                  columns: data.isEmpty
                      ? const []
                      : data.first.map((h) => DataColumn(label: Text(h))).toList(),
                  rows: data.skip(1)
                      .map((r) => DataRow(cells: r.map((c) => DataCell(Text(c))).toList()))
                      .toList(),
                ),
              ),
            ),
          ),
        ]),
      );
}