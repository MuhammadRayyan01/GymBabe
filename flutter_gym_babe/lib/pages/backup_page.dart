import 'package:flutter/material.dart';

import '../services/backup_service.dart';
import '../services/local_store.dart';
import '../theme.dart';
import '../widgets/product_tour.dart';

class BackupPage extends StatefulWidget {
  final TourKeys? tourKeys;
  const BackupPage({super.key, this.tourKeys});

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  int _activeCount = 0;
  int _categoryCount = 0;
  String? _lastBackupAt;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        LocalStore.instance.entries(all: true),
        LocalStore.instance.categories(),
        LocalStore.instance.lastBackupAt,
      ]);
      if (!mounted) return;
      setState(() {
        _activeCount = (results[0] as List).length;
        _categoryCount = (results[1] as List).length;
        _lastBackupAt = results[2] as String?;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _exportJson() async {
    setState(() => _busy = true);
    try {
      final filename = await BackupService.instance.downloadJsonBackup();
      await _loadStats();
      _snack('Backup JSON diunduh: $filename');
    } catch (e) {
      _snack('Gagal export JSON: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportExcel() async {
    setState(() => _busy = true);
    try {
      final filename = await BackupService.instance.downloadExcelBackup();
      await _loadStats();
      _snack('Laporan Excel diunduh: $filename');
    } catch (e) {
      _snack('Gagal export Excel: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importBackup({required bool isExcel}) async {
    setState(() => _busy = true);
    try {
      final parsed = isExcel
          ? await BackupService.instance.pickAndParseExcel()
          : await BackupService.instance.pickAndParseJson();
      if (parsed == null || !mounted) return;

      final replace = await _askImportMode(parsed);
      if (replace == null || !mounted) return;

      final result = await LocalStore.instance.importData(
        incomingEntries: parsed.entries,
        incomingCategories: parsed.categories,
        replace: replace,
      );
      await _loadStats();
      _snack(
        replace
            ? 'Restore ${parsed.format} selesai: ${result.added} transaksi dimuat.'
            : 'Import ${parsed.format} selesai: ${result.added} ditambahkan, ${result.skipped} dilewati.',
      );
    } catch (e) {
      _snack('Gagal import: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool?> _askImportMode(ParsedBackup parsed) {
    final activeInFile = parsed.entries.where((e) => (e['status'] ?? 'posted') == 'posted').length;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: cBg,
        title: Text('Import Data (${parsed.format})', style: headline(18)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ditemukan $activeInFile transaksi aktif di dalam file ${parsed.format}.'),
            if (parsed.exportedAt != null) ...[
              const SizedBox(height: 4),
              Text(
                'Dibuat pada: ${shortDateTime(parsed.exportedAt)}',
                style: const TextStyle(fontSize: 12, color: cSub),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Pilih cara memuat data:',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text('• Gabungkan: menambahkan transaksi baru tanpa menghapus data saat ini.', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 4),
            const Text('• Ganti Semua: menghapus data saat ini dan menggantinya dengan isi file backup.', style: TextStyle(fontSize: 13, color: cExpense)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          OutlinedButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Gabungkan'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: cExpense),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ganti Semua'),
          ),
        ],
      ),
    );
  }

  void _snack(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  bool get _needsBackupReminder {
    if (_activeCount == 0) return false;
    if (_lastBackupAt == null) return true;
    final dt = DateTime.tryParse(_lastBackupAt!);
    if (dt == null) return true;
    return DateTime.now().difference(dt).inDays >= 7;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: cBg,
        appBar: AppBar(
          title: const Text('GymBabe • Backup & Data'),
          backgroundColor: cBg,
          actions: [
            IconButton(
              onPressed: _loading || _busy ? null : _loadStats,
              tooltip: 'Muat ulang',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : LayoutBuilder(
                builder: (context, c) {
                  final wide = c.maxWidth >= 850;
                  final exportWidget = KeyedSubtree(key: widget.tourKeys?.backupExport, child: _exportCard());
                  final importWidget = KeyedSubtree(key: widget.tourKeys?.backupImport, child: _importCard());
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Backup & Penyimpanan Offline', style: headline(24)),
                        const SizedBox(height: 4),
                        const Text(
                          'Semua data disimpan lokal di perangkat ini tanpa server. Cadangkan secara berkala ke file JSON atau Excel.',
                          style: TextStyle(color: cSub),
                        ),
                        const SizedBox(height: 16),
                        if (_needsBackupReminder) _reminderBanner(),
                        _statusCard(),
                        const SizedBox(height: 16),
                        wide
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: exportWidget),
                                  const SizedBox(width: 16),
                                  Expanded(child: importWidget),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  exportWidget,
                                  const SizedBox(height: 16),
                                  importWidget,
                                ],
                              ),
                        const SizedBox(height: 16),
                        _tipsCard(),
                      ],
                    ),
                  );
                },
              ),
      );

  Widget _card(Widget child) => Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: cCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: cLine),
        ),
        child: Padding(padding: const EdgeInsets.all(20), child: child),
      );

  Widget _reminderBanner() => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF3E0),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE6A23C)),
          ),
          child: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Color(0xFF9A6700)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _lastBackupAt == null
                      ? 'Kamu memiliki $_activeCount transaksi yang belum pernah di-backup. Unduh backup JSON/Excel sekarang untuk jaga-jaga.'
                      : 'Backup terakhir sudah lebih dari 7 hari (${shortDateTime(_lastBackupAt)}). Disarankan unduh backup terbaru.',
                  style: const TextStyle(fontSize: 13, color: Color(0xFF6B4700)),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _statusCard() => _card(
        Wrap(
          spacing: 24,
          runSpacing: 14,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE3EDE5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.offline_pin_outlined, color: cPrimary),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Penyimpanan Lokal Aktif', style: headline(16)),
                      const Text(
                        '100% offline • data aman di browser perangkat ini',
                        style: TextStyle(fontSize: 12, color: cSub),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 20,
              runSpacing: 8,
              children: [
                _statChip('Transaksi Aktif', '$_activeCount'),
                _statChip('Kategori', '$_categoryCount'),
                _statChip('Backup Terakhir', _lastBackupAt == null ? 'Belum pernah' : shortDateTime(_lastBackupAt)),
              ],
            ),
          ],
        ),
      );

  Widget _statChip(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: cSub)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cText)),
        ],
      );

  Widget _exportCard() => _card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.download_outlined, color: cPrimary),
                const SizedBox(width: 8),
                Expanded(child: Text('Export / Cadangkan Data', style: headline(18))),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Simpan salinan data ke HP/laptop. Semua transaksi menyertakan jam & tanggal input (Waktu Diinput) untuk audit shift.',
              style: TextStyle(fontSize: 13, color: cSub),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy ? null : _exportJson,
              icon: const Icon(Icons.data_object),
              label: const Text('Download Backup JSON (.json)'),
              style: FilledButton.styleFrom(
                backgroundColor: cPrimary,
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Paling akurat untuk restore penuh atau pindah perangkat.',
              style: TextStyle(fontSize: 12, color: cSub),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _busy ? null : _exportExcel,
              icon: const Icon(Icons.table_chart_outlined, color: cTertiary),
              label: const Text('Download Laporan Excel (.xlsx)'),
              style: OutlinedButton.styleFrom(
                foregroundColor: cText,
                side: const BorderSide(color: cTertiary),
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Berisi sheet Transaksi (lengkap dengan Waktu Diinput) & Ringkasan, siap dibuka di Excel / Google Sheets.',
              style: TextStyle(fontSize: 12, color: cSub),
            ),
          ],
        ),
      );

  Widget _importCard() => _card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.upload_file_outlined, color: cTertiary),
                const SizedBox(width: 8),
                Expanded(child: Text('Import / Pulihkan Data', style: headline(18))),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Muat ulang data dari file backup sebelumnya. Kamu bisa memilih untuk menggabungkan atau mengganti semua data lokal.',
              style: TextStyle(fontSize: 13, color: cSub),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy ? null : () => _importBackup(isExcel: false),
              icon: const Icon(Icons.restore),
              label: const Text('Pulihkan dari JSON (.json)'),
              style: FilledButton.styleFrom(
                backgroundColor: cTertiary,
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _importBackup(isExcel: true),
              icon: const Icon(Icons.file_open_outlined, color: cPrimary),
              label: const Text('Import dari Excel (.xlsx)'),
              style: OutlinedButton.styleFrom(
                foregroundColor: cText,
                side: const BorderSide(color: cPrimary),
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Mendukung file .xlsx hasil export dari GymBabe (termasuk kolom Waktu Diinput & detail barang).',
              style: TextStyle(fontSize: 12, color: cSub),
            ),
          ],
        ),
      );

  Widget _tipsCard() => _card(
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.shield_outlined, size: 18, color: cPrimary),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Tips Keamanan Data Offline',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: cText),
                  ),
                ),
              ],
            ),
            SizedBox(height: 8),
            Text('1. Simpan file backup (.json / .xlsx) ke Google Drive, WhatsApp, atau folder komputer setiap akhir pekan/bulan.', style: TextStyle(fontSize: 13, color: cSub)),
            SizedBox(height: 4),
            Text('2. Jangan menghapus "Data Situs / Site Data" di browser sebelum mengunduh backup terlebih dahulu.', style: TextStyle(fontSize: 13, color: cSub)),
            SizedBox(height: 4),
            Text('3. Setiap transaksi mencatat Waktu Diinput secara otomatis. Ketuk baris transaksi di Dashboard atau Input Data untuk melihat detail lengkapnya.', style: TextStyle(fontSize: 13, color: cSub)),
          ],
        ),
      );
}