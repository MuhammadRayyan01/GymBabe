import 'package:flutter/material.dart';

import '../services/backup_service.dart';
import '../services/gym_store.dart';
import '../services/local_store.dart';
import '../services/supabase_service.dart';
import '../theme.dart';
import '../widgets/product_tour.dart';

class BackupPage extends StatefulWidget {
  final TourKeys? tourKeys;
  const BackupPage({super.key, this.tourKeys});

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  final _store = GymStore.instance;
  bool _busy = false;

  Future<void> _exportJson() async {
    setState(() => _busy = true);
    try {
      final filename = await BackupService.instance.downloadJsonBackup();
      await _store.refreshFromLocal(alsoSyncCloud: false);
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
      await _store.refreshFromLocal(alsoSyncCloud: false);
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
      if (_store.isCloudConfigured) {
        await _store.queueAllLocalForSync();
      }
      await _store.refreshFromLocal(alsoSyncCloud: true);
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

  Future<void> _syncNow() async {
    final res = await _store.syncWithCloud();
    _snack(res.message);
  }

  Future<void> _openSupabaseConfigDialog() async {
    final current = _store.supabaseConfig;
    final urlCtrl = TextEditingController(text: current.url);
    final keyCtrl = TextEditingController(text: current.anonKey);
    final gymCtrl = TextEditingController(text: current.gymCode);
    final formKey = GlobalKey<FormState>();
    var testing = false;
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: cBg,
          title: Row(
            children: [
              const Icon(Icons.cloud_sync_outlined, color: cPrimary),
              const SizedBox(width: 10),
              Expanded(child: Text('Konfigurasi Supabase Cloud', style: headline(18))),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Tempel Project URL & Anon/Publishable Key dari Supabase Dashboard → Project Settings → API. Pastikan SQL schema (docs/supabase-schema.sql) sudah dijalankan.',
                      style: TextStyle(fontSize: 12.5, color: cSub),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: urlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Supabase Project URL',
                        hintText: 'https://xxxx.supabase.co',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      validator: (v) {
                        final s = (v ?? '').trim();
                        if (s.isEmpty) return 'URL wajib diisi';
                        if (!s.startsWith('https://')) return 'Gunakan URL https://...';
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: keyCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Anon / Publishable Key',
                        hintText: 'eyJhbGciOi... atau sb_publishable_...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      maxLines: 2,
                      validator: (v) => (v ?? '').trim().isEmpty ? 'Anon Key wajib diisi' : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: gymCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Kode Gym / Cabang',
                        hintText: 'default',
                        helperText: 'Gunakan kode yang sama di HP & PC agar data sinkron bersama.',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    if (errorMsg != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF6E3DF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(errorMsg!, style: const TextStyle(fontSize: 12, color: cExpense)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            if (_store.isCloudConfigured && !_store.isUsingEnvConfig)
              TextButton(
                onPressed: testing
                    ? null
                    : () async {
                        await _store.disconnectSupabase();
                        if (context.mounted) Navigator.pop(context);
                        _snack('Koneksi Supabase diputus (kembali ke mode lokal IndexedDB).');
                      },
                child: const Text('Putuskan', style: TextStyle(color: cExpense)),
              ),
            TextButton(
              onPressed: testing ? null : () => Navigator.pop(context),
              child: const Text('Batal'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: cPrimary),
              onPressed: testing
                  ? null
                  : () async {
                      if (!(formKey.currentState?.validate() ?? false)) return;
                      setDialogState(() {
                        testing = true;
                        errorMsg = null;
                      });
                      try {
                        final cfg = SupabaseConfig(
                          url: SupabaseConfig.normalizeUrl(urlCtrl.text),
                          anonKey: keyCtrl.text.trim(),
                          gymCode: gymCtrl.text.trim().isEmpty ? 'default' : gymCtrl.text.trim(),
                        );
                        final msg = await _store.configureSupabase(cfg);
                        if (context.mounted) Navigator.pop(context);
                        _snack(msg);
                      } catch (e) {
                        setDialogState(() {
                          testing = false;
                          errorMsg = e.toString();
                        });
                      }
                    },
              icon: testing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check, size: 17),
              label: Text(testing ? 'Menguji...' : 'Uji & Simpan'),
            ),
          ],
        ),
      ),
    );

    urlCtrl.dispose();
    keyCtrl.dispose();
    gymCtrl.dispose();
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
            const Text('Pilih cara memuat data:', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            const Text('• Gabungkan: menambahkan transaksi baru tanpa menghapus data saat ini.', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 4),
            const Text('• Ganti Semua: menghapus data saat ini dan menggantinya dengan isi file backup.', style: TextStyle(fontSize: 13, color: cExpense)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Gabungkan')),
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
    if (_store.entries.isEmpty || _store.isCloudConfigured) return false;
    final last = _store.lastBackupAt;
    if (last == null) return true;
    final dt = DateTime.tryParse(last);
    if (dt == null) return true;
    return DateTime.now().difference(dt).inDays >= 7;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 850;
            final exportWidget = KeyedSubtree(key: widget.tourKeys?.backupExport, child: _exportCard());
            final importWidget = KeyedSubtree(key: widget.tourKeys?.backupImport, child: _importCard());
            return SingleChildScrollView(
              padding: EdgeInsets.all(wide ? 16 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Cloud Sync (Supabase) & Backup Offline', style: headline(20)),
                  const SizedBox(height: 4),
                  Text(
                    'Cache lokal disimpan di ${_store.storageEngine} agar tetap bisa dibuka saat internet mati, dan dapat disinkronkan ke Supabase Cloud untuk multi-perangkat (PC Kasir + HP Owner).',
                    style: const TextStyle(fontSize: 12.5, color: cSub),
                  ),
                  const SizedBox(height: 14),
                  if (_needsBackupReminder) _reminderBanner(),
                  _cloudStatusCard(),
                  const SizedBox(height: 14),
                  wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: exportWidget),
                            const SizedBox(width: 14),
                            Expanded(child: importWidget),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            exportWidget,
                            const SizedBox(height: 14),
                            importWidget,
                          ],
                        ),
                  const SizedBox(height: 14),
                  _tipsCard(),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _card(Widget child) => Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: cCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: cLine),
        ),
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      );

  Widget _reminderBanner() => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cOfflineBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: cOfflineBorder),
          ),
          child: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: cOfflineFg),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _store.lastBackupAt == null
                      ? 'Kamu memiliki ${_store.entries.length} transaksi yang belum pernah di-backup. Hubungkan Supabase Cloud atau unduh backup JSON/Excel.'
                      : 'Backup terakhir sudah lebih dari 7 hari (${shortDateTime(_store.lastBackupAt)}). Disarankan unduh backup terbaru.',
                  style: const TextStyle(fontSize: 12.5, color: cOfflineFg),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _cloudStatusCard() {
    final cloud = _store.isCloudConfigured;
    final online = _store.isOnline;
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: cloud
                          ? (online ? cOnlineBg : cOfflineBg)
                          : const Color(0xFFE3EDE5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      cloud
                          ? (online ? Icons.cloud_done_outlined : Icons.cloud_off)
                          : Icons.storage_outlined,
                      color: cloud ? (online ? cOnlineFg : cOfflineFg) : cPrimary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cloud ? 'Supabase Cloud Aktif' : 'Mode Lokal (${_store.storageEngine})',
                        style: headline(16),
                      ),
                      Text(
                        cloud
                            ? (_store.isUsingEnvConfig
                                ? 'Terkonfigurasi otomatis via GitHub Actions • Gym: ${_store.supabaseConfig.gymCode}'
                                : 'Terkonfigurasi di browser ini • Gym: ${_store.supabaseConfig.gymCode}')
                            : 'Siap dihubungkan ke Supabase untuk sync PC Resepsionis ↔ HP Owner',
                        style: const TextStyle(fontSize: 12, color: cSub),
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (cloud)
                    FilledButton.icon(
                      onPressed: _store.isSyncing || !online ? null : _syncNow,
                      icon: const Icon(Icons.sync, size: 17),
                      label: Text(_store.isSyncing ? 'Menyinkronkan...' : 'Sinkronkan Sekarang'),
                      style: FilledButton.styleFrom(backgroundColor: cPrimary),
                    ),
                  OutlinedButton.icon(
                    onPressed: _openSupabaseConfigDialog,
                    icon: const Icon(Icons.settings_outlined, size: 17),
                    label: Text(cloud ? 'Ubah Konfigurasi' : 'Hubungkan Supabase'),
                    style: OutlinedButton.styleFrom(foregroundColor: cText, side: const BorderSide(color: cPrimary)),
                  ),
                ],
              ),
            ],
          ),
          const Divider(height: 22, color: cLine),
          Wrap(
            spacing: 24,
            runSpacing: 10,
            children: [
              _statChip('Status Jaringan', online ? 'Online' : 'Offline (Cache)'),
              _statChip('Engine Offline', _store.storageEngine),
              _statChip('Transaksi Aktif', '${_store.entries.length}'),
              _statChip('Antrean Offline', '${_store.pendingSyncCount}'),
              _statChip(
                'Sync Cloud Terakhir',
                _store.lastSyncedAt == null ? 'Belum pernah' : shortDateTime(_store.lastSyncedAt),
              ),
              _statChip(
                'Backup File Terakhir',
                _store.lastBackupAt == null ? 'Belum pernah' : shortDateTime(_store.lastBackupAt),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statChip(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: cSub)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: cText)),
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
                Expanded(child: Text('Export / Cadangkan Data', style: headline(17))),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Simpan salinan data ke HP/laptop. Semua transaksi menyertakan jam & tanggal input (Waktu Diinput) untuk audit shift.',
              style: TextStyle(fontSize: 12.5, color: cSub),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _busy ? null : _exportJson,
              icon: const Icon(Icons.data_object, size: 18),
              label: const Text('Download Backup JSON (.json)'),
              style: FilledButton.styleFrom(
                backgroundColor: cPrimary,
                padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
              ),
            ),
            const SizedBox(height: 6),
            const Text('Paling akurat untuk restore penuh atau pindah perangkat.', style: TextStyle(fontSize: 11.5, color: cSub)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : _exportExcel,
              icon: const Icon(Icons.table_chart_outlined, color: cTertiary, size: 18),
              label: const Text('Download Laporan Excel (.xlsx)'),
              style: OutlinedButton.styleFrom(
                foregroundColor: cText,
                side: const BorderSide(color: cTertiary),
                padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Berisi sheet Transaksi (lengkap dengan Waktu Diinput) & Ringkasan, siap dibuka di Excel / Google Sheets.',
              style: TextStyle(fontSize: 11.5, color: cSub),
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
                Expanded(child: Text('Import / Pulihkan Data', style: headline(17))),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Muat ulang data dari file backup sebelumnya. Jika Supabase aktif, data yang di-import otomatis disinkronkan ke cloud.',
              style: TextStyle(fontSize: 12.5, color: cSub),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _busy ? null : () => _importBackup(isExcel: false),
              icon: const Icon(Icons.restore, size: 18),
              label: const Text('Pulihkan dari JSON (.json)'),
              style: FilledButton.styleFrom(
                backgroundColor: cTertiary,
                padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _importBackup(isExcel: true),
              icon: const Icon(Icons.file_open_outlined, color: cPrimary, size: 18),
              label: const Text('Import dari Excel (.xlsx)'),
              style: OutlinedButton.styleFrom(
                foregroundColor: cText,
                side: const BorderSide(color: cPrimary),
                padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Mendukung file .xlsx hasil export dari GymBabe (termasuk kolom Waktu Diinput & detail barang).',
              style: TextStyle(fontSize: 11.5, color: cSub),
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
                    'Cara Kerja Offline Cache & Supabase Cloud',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: cText),
                  ),
                ),
              ],
            ),
            SizedBox(height: 6),
            Text('1. Semua data krusial (transaksi, member, kategori) otomatis tersimpan di IndexedDB agar tetap bisa dibuka instan tanpa internet.', style: TextStyle(fontSize: 12.5, color: cSub)),
            SizedBox(height: 4),
            Text('2. Saat koneksi internet mati, transaksi baru tetap bisa dicatat dan masuk antrean lokal, lalu otomatis terkirim ke Supabase begitu online kembali.', style: TextStyle(fontSize: 12.5, color: cSub)),
            SizedBox(height: 4),
            Text('3. Untuk mengaktifkan Supabase otomatis di semua perangkat, jalankan docs/supabase-schema.sql di Supabase lalu set SUPABASE_URL & SUPABASE_ANON_KEY di GitHub Actions Variables.', style: TextStyle(fontSize: 12.5, color: cSub)),
          ],
        ),
      );
}
