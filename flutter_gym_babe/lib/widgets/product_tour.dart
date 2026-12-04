import 'package:flutter/material.dart';

import '../theme.dart';

class TourKeys {
  final nav = GlobalKey();
  final period = GlobalKey();
  final metrics = GlobalKey();
  final chart = GlobalKey();
  final table = GlobalKey();
  final addButton = GlobalKey();
  final inputForm = GlobalKey();
  final inputHistory = GlobalKey();
  final backupExport = GlobalKey();
  final backupImport = GlobalKey();
}

class TourStep {
  final String section;
  final String title;
  final String description;
  final List<String> highlights;
  final IconData icon;
  final Color accentColor;
  final int tabIndex;

  const TourStep({
    required this.section,
    required this.title,
    required this.description,
    required this.highlights,
    required this.icon,
    required this.accentColor,
    required this.tabIndex,
  });
}

class SpotlightStep {
  final String section;
  final String title;
  final String description;
  final List<String> capabilities;
  final IconData icon;
  final Color accentColor;
  final int tabIndex;
  final GlobalKey Function(TourKeys keys) targetKey;

  const SpotlightStep({
    required this.section,
    required this.title,
    required this.description,
    required this.capabilities,
    required this.icon,
    required this.accentColor,
    required this.tabIndex,
    required this.targetKey,
  });
}

List<SpotlightStep> get spotlightTutorialSteps => [
      SpotlightStep(
        section: 'Navigasi Utama',
        title: 'Menu Halaman Aplikasi',
        description: 'Area navigasi utama untuk berpindah antar halaman pembukuan GymBabe.',
        capabilities: const [
          'Buka Dashboard & Katalog untuk melihat ringkasan, grafik, dan tabel.',
          'Buka Input Data untuk mencatat pemasukan & pengeluaran baru.',
          'Buka Backup & Data untuk ekspor dan impor cadangan file.',
        ],
        icon: Icons.menu_open,
        accentColor: cPrimary,
        tabIndex: 0,
        targetKey: (k) => k.nav,
      ),
      SpotlightStep(
        section: 'Dashboard • Filter',
        title: 'Filter Periode Terpusat',
        description: 'Satu dropdown ini mengendalikan periode seluruh kartu dan tabel di Dashboard.',
        capabilities: const [
          'Pilih Bulan ini, Minggu ini, Hari ini, atau Semua bulan.',
          'Semua nominal kartu ringkasan dan baris tabel langsung menyesuaikan otomatis.',
        ],
        icon: Icons.calendar_today_outlined,
        accentColor: cPrimary,
        tabIndex: 0,
        targetKey: (k) => k.period,
      ),
      SpotlightStep(
        section: 'Dashboard • Ringkasan',
        title: 'Kartu Ringkasan Keuangan',
        description: 'Menampilkan ringkasan angka utama sesuai periode yang sedang dipilih.',
        capabilities: const [
          'Pantau total pendapatan & jumlah Membership Aktif (Member Lama dan Member Baru).',
          'Pantau Keuntungan Barang & Suplemen beserta jumlah barang terjual.',
          'Pantau Total Pengeluaran secara langsung.',
        ],
        icon: Icons.analytics_outlined,
        accentColor: cPrimary,
        tabIndex: 0,
        targetKey: (k) => k.metrics,
      ),
      SpotlightStep(
        section: 'Dashboard • Grafik',
        title: 'Grafik Garis Multi-Seri',
        description: 'Grafik garis harian yang dapat ditumpuk untuk membandingkan tren pendapatan.',
        capabilities: const [
          'Tekan tombol Member Lama, Member Baru, atau Barang & Suplemen untuk memunculkan/menyembunyikan garisnya.',
          'Aktifkan beberapa tombol bersamaan agar garis tampil bertumpukan.',
          'Pilih rentang 7 Hari, 30 Hari, 90 Hari, atau Rentang Waktu kustom.',
        ],
        icon: Icons.show_chart,
        accentColor: const Color(0xFF2F6F8F),
        tabIndex: 0,
        targetKey: (k) => k.chart,
      ),
      SpotlightStep(
        section: 'Dashboard • Tabel',
        title: 'Tabel Informasi & Rincian Member',
        description: 'Menampilkan daftar transaksi dengan paginasi 5 baris per halaman.',
        capabilities: const [
          'Lihat total pendapatan Member Lama dan Member Baru di bagian bawah tabel Membership.',
          'Ketuk baris transaksi untuk melihat Detail Transaksi & Waktu Diinput.',
          'Gunakan tombol panah kiri/kanan di bawah tabel untuk berpindah halaman.',
        ],
        icon: Icons.table_chart_outlined,
        accentColor: cTertiary,
        tabIndex: 0,
        targetKey: (k) => k.table,
      ),
      SpotlightStep(
        section: 'Dashboard • Pintasan',
        title: 'Tombol Tambah Data Baris',
        description: 'Pintasan cepat untuk langsung mencatat transaksi baru.',
        capabilities: const [
          'Menekan tombol ini akan langsung membuka halaman Input Data.',
        ],
        icon: Icons.add_circle_outline,
        accentColor: cPrimary,
        tabIndex: 0,
        targetKey: (k) => k.addButton,
      ),
      SpotlightStep(
        section: 'Input Data • Form',
        title: 'Form Pencatatan Per Kategori',
        description: 'Setiap kategori pemasukan & pengeluaran memiliki form isiannya masing-masing.',
        capabilities: const [
          'Membership: isi 16 digit angka KTP untuk deteksi otomatis Member Lama/Baru (bisa diubah manual).',
          'Penjualan Barang, Peralatan & Persediaan: isi nama barang, harga barang, dan kuantitas (tidak boleh negatif); total dihitung otomatis.',
          'Pemasukan Lain & Pengeluaran Lain: isi jumlah nominal, metode pembayaran, tanggal, dan keterangan.',
        ],
        icon: Icons.edit_note,
        accentColor: cPrimary,
        tabIndex: 1,
        targetKey: (k) => k.inputForm,
      ),
      SpotlightStep(
        section: 'Input Data • Riwayat',
        title: 'Riwayat Khusus Kategori Aktif',
        description: 'Daftar riwayat di sisi ini otomatis mengikuti kategori yang sedang Anda pilih.',
        capabilities: const [
          'Saat mengisi Persediaan, riwayat hanya menampilkan transaksi Persediaan (tidak tercampur kategori lain).',
          'Ketuk baris untuk membuka detail lengkap transaksi.',
          'Tekan ikon tempat sampah untuk membatalkan (void) transaksi yang salah.',
        ],
        icon: Icons.history,
        accentColor: cExpense,
        tabIndex: 1,
        targetKey: (k) => k.inputHistory,
      ),
      SpotlightStep(
        section: 'Backup & Data • Export',
        title: 'Cadangkan Data ke JSON & Excel',
        description: 'Karena data disimpan lokal di perangkat, unduh cadangan secara berkala.',
        capabilities: const [
          'Download Backup JSON (.json) untuk restore penuh atau pindah perangkat.',
          'Download Laporan Excel (.xlsx) berisi sheet Transaksi & Ringkasan lengkap dengan Waktu Diinput.',
        ],
        icon: Icons.download_outlined,
        accentColor: cPrimary,
        tabIndex: 2,
        targetKey: (k) => k.backupExport,
      ),
      SpotlightStep(
        section: 'Backup & Data • Import',
        title: 'Pulihkan / Import Data',
        description: 'Muat kembali data dari file backup JSON atau Excel yang pernah disimpan.',
        capabilities: const [
          'Pilih Pulihkan dari JSON (.json) atau Import dari Excel (.xlsx).',
          'Tersedia mode Gabungkan (menambah data baru) atau Ganti Semua (replace data lokal).',
        ],
        icon: Icons.upload_file_outlined,
        accentColor: cTertiary,
        tabIndex: 2,
        targetKey: (k) => k.backupImport,
      ),
    ];

class SpotlightTutorialOverlay extends StatefulWidget {
  final TourKeys tourKeys;
  final int stepIndex;
  final ValueChanged<int> onStepChanged;
  final VoidCallback onClose;

  const SpotlightTutorialOverlay({
    super.key,
    required this.tourKeys,
    required this.stepIndex,
    required this.onStepChanged,
    required this.onClose,
  });

  @override
  State<SpotlightTutorialOverlay> createState() => _SpotlightTutorialOverlayState();
}

class _SpotlightTutorialOverlayState extends State<SpotlightTutorialOverlay> {
  Rect? _targetRect;
  int _locateToken = 0;

  @override
  void initState() {
    super.initState();
    _scheduleLocate();
  }

  @override
  void didUpdateWidget(covariant SpotlightTutorialOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stepIndex != widget.stepIndex) {
      setState(() => _targetRect = null);
      _scheduleLocate();
    }
  }

  void _scheduleLocate() {
    final token = ++_locateToken;
    _locateTarget(token);
  }

  Future<void> _locateTarget(int token, {int attempt = 0}) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || token != _locateToken) return;

    final steps = spotlightTutorialSteps;
    final idx = widget.stepIndex.clamp(0, steps.length - 1);
    final key = steps[idx].targetKey(widget.tourKeys);
    final ctx = key.currentContext;

    if (ctx == null) {
      if (attempt < 25) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        if (mounted && token == _locateToken) {
          await _locateTarget(token, attempt: attempt + 1);
        }
      }
      return;
    }

    await Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      alignment: 0.25,
    );
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || token != _locateToken) return;

    final refreshedCtx = key.currentContext ?? ctx;
    final box = refreshedCtx.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return;

    final rect = box.localToGlobal(Offset.zero) & box.size;
    setState(() => _targetRect = rect);
  }

  @override
  Widget build(BuildContext context) {
    final steps = spotlightTutorialSteps;
    final total = steps.length;
    final current = widget.stepIndex.clamp(0, total - 1);
    final step = steps[current];
    final isFirst = current == 0;
    final isLast = current == total - 1;

    final mq = MediaQuery.of(context);
    final screen = mq.size;
    final safeTop = mq.padding.top + 12;
    final safeBottom = screen.height - mq.padding.bottom - 12;
    final cardWidth = (screen.width - 32).clamp(260.0, 460.0);

    final rect = _targetRect;
    double cardTop;
    double cardLeft;
    double maxCardHeight = (safeBottom - safeTop) * 0.56;

    if (rect == null) {
      cardLeft = (screen.width - cardWidth) / 2;
      cardTop = safeTop + ((safeBottom - safeTop) - maxCardHeight) / 2;
    } else {
      final padded = rect.inflate(8);
      final spaceBelow = safeBottom - padded.bottom;
      final spaceAbove = padded.top - safeTop;

      if (spaceBelow >= 240 || (spaceBelow >= spaceAbove && spaceBelow >= 170)) {
        cardTop = padded.bottom + 10;
        maxCardHeight = (safeBottom - cardTop).clamp(160.0, 360.0);
      } else if (spaceAbove >= 200) {
        maxCardHeight = (spaceAbove - 10).clamp(160.0, 360.0);
        cardTop = (padded.top - 10 - maxCardHeight).clamp(safeTop, safeBottom - maxCardHeight);
      } else {
        // Jika widget yang di-highlight sangat tinggi (mis. seluruh form), taruh kartu di bawah
        maxCardHeight = ((safeBottom - safeTop) * 0.44).clamp(180.0, 320.0);
        cardTop = safeBottom - maxCardHeight;
      }

      cardLeft = (rect.center.dx - cardWidth / 2).clamp(16.0, screen.width - cardWidth - 16.0);
    }

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _SpotlightPainter(
                highlightRect: rect,
                borderColor: step.accentColor,
              ),
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            top: cardTop,
            left: cardLeft,
            width: cardWidth,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxCardHeight),
              child: Card(
                margin: EdgeInsets.zero,
                elevation: 10,
                color: cBg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: step.accentColor.withAlpha(140), width: 1.5),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: step.accentColor.withAlpha(25),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: step.accentColor.withAlpha(80)),
                            ),
                            child: Text(
                              step.section,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: step.accentColor,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${current + 1}/$total',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cSub),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: 'Tutup tutorial',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                            onPressed: widget.onClose,
                            icon: const Icon(Icons.close, size: 18, color: cSub),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: step.accentColor.withAlpha(25),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(step.icon, size: 20, color: step.accentColor),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(step.title, style: headline(16)),
                                const SizedBox(height: 2),
                                Text(
                                  step.description,
                                  style: const TextStyle(fontSize: 12.5, color: cSub, height: 1.35),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: cCard,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: cLine),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Yang bisa dilakukan:',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: cText),
                            ),
                            const SizedBox(height: 6),
                            for (var i = 0; i < step.capabilities.length; i++) ...[
                              if (i > 0) const SizedBox(height: 5),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Icon(Icons.check_circle_outline, size: 14, color: step.accentColor),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      step.capabilities[i],
                                      style: const TextStyle(fontSize: 12, color: cText, height: 1.3),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          TextButton(
                            onPressed: widget.onClose,
                            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                            child: const Text('Lewati', style: TextStyle(color: cSub)),
                          ),
                          const Spacer(),
                          if (!isFirst) ...[
                            OutlinedButton(
                              onPressed: () => widget.onStepChanged(current - 1),
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                foregroundColor: cText,
                                side: const BorderSide(color: cLine),
                              ),
                              child: const Text('Sebelumnya'),
                            ),
                            const SizedBox(width: 8),
                          ],
                          FilledButton.icon(
                            onPressed: isLast ? widget.onClose : () => widget.onStepChanged(current + 1),
                            icon: Icon(isLast ? Icons.check : Icons.arrow_forward, size: 16),
                            label: Text(isLast ? 'Selesai' : 'Lanjut'),
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              backgroundColor: cPrimary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  final Rect? highlightRect;
  final Color borderColor;

  const _SpotlightPainter({
    required this.highlightRect,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final overlayPaint = Paint()..color = Colors.black.withAlpha(140);

    if (highlightRect == null) {
      canvas.drawRect(Offset.zero & size, overlayPaint);
      return;
    }

    final padded = highlightRect!.inflate(8);
    final clamped = Rect.fromLTRB(
      padded.left.clamp(4.0, size.width - 4.0),
      padded.top.clamp(4.0, size.height - 4.0),
      padded.right.clamp(4.0, size.width - 4.0),
      padded.bottom.clamp(4.0, size.height - 4.0),
    );
    final rrect = RRect.fromRectAndRadius(clamped, const Radius.circular(14));

    // PathFillType.evenOdd memastikan area di dalam rrect benar-benar transparan (tidak tergelapkan)
    final overlayPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(rrect);
    canvas.drawPath(overlayPath, overlayPaint);

    final glowPaint = Paint()
      ..color = borderColor.withAlpha(90)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6;
    canvas.drawRRect(rrect, glowPaint);

    final strokePaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawRRect(rrect, strokePaint);
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) =>
      old.highlightRect != highlightRect || old.borderColor != borderColor;
}

const List<TourStep> helpGuideSteps = [
  TourStep(
    section: '1 • Navigasi Utama',
    title: 'Selamat Datang di GymBabe',
    description:
        'GymBabe adalah aplikasi pembukuan gym 100% offline. Semua data tersimpan lokal di perangkat Anda tanpa memerlukan server.',
    highlights: [
      'Dashboard & Katalog: ringkasan pendapatan, grafik garis, dan tabel transaksi.',
      'Input Data: pencatatan pemasukan dan pengeluaran per kategori.',
      'Backup & Data: ekspor/impor data ke JSON maupun Excel (.xlsx).',
    ],
    icon: Icons.fitness_center,
    accentColor: cPrimary,
    tabIndex: 0,
  ),
  TourStep(
    section: '2 • Dashboard & Katalog',
    title: 'Filter Periode & Kartu Ringkasan',
    description:
        'Gunakan 1 dropdown periode di bagian atas halaman untuk menyaring seluruh kartu ringkasan dan tabel secara bersamaan.',
    highlights: [
      'Pilihan periode: Bulan ini, Minggu ini, Hari ini, atau Semua bulan.',
      'Kartu Membership Aktif menampilkan total pendapatan serta jumlah Member Lama & Baru.',
      'Kartu Barang & Pengeluaran langsung menampilkan total sesuai periode aktif.',
    ],
    icon: Icons.calendar_today_outlined,
    accentColor: cPrimary,
    tabIndex: 0,
  ),
  TourStep(
    section: '3 • Dashboard & Katalog',
    title: 'Grafik Garis Multi-Seri Interaktif',
    description:
        'Pantau tren harian dalam bentuk grafik garis yang dapat ditumpuk dan dibandingkan secara bersamaan.',
    highlights: [
      'Tekan tombol Member Lama, Member Baru, atau Barang & Suplemen untuk memunculkan atau menyembunyikan garisnya.',
      'Ketiga kategori dapat diaktifkan bersamaan agar garis tampil bertumpukan.',
      'Atur rentang grafik: 7 Hari, 30 Hari, 90 Hari, atau Rentang Waktu kustom.',
    ],
    icon: Icons.show_chart,
    accentColor: Color(0xFF2F6F8F),
    tabIndex: 0,
  ),
  TourStep(
    section: '4 • Dashboard & Katalog',
    title: 'Tabel Informasi & Detail Transaksi',
    description:
        'Setiap kategori memiliki tabel transaksi lengkap dengan paginasi per 5 baris.',
    highlights: [
      'Tabel Membership menampilkan rincian total pendapatan Member Lama dan Member Baru di bagian bawah tabel.',
      'Ketuk baris transaksi mana saja untuk melihat Detail Transaksi & Waktu Diinput (audit shift).',
      'Gunakan tombol Tambah Data Baris di bawah untuk langsung menuju halaman input.',
    ],
    icon: Icons.table_chart_outlined,
    accentColor: cTertiary,
    tabIndex: 0,
  ),
  TourStep(
    section: '5 • Input Data',
    title: 'Input Membership & Cek KTP Otomatis',
    description:
        'Pencatatan Membership dilengkapi deteksi otomatis Member Lama dan Member Baru berdasarkan Nomor KTP.',
    highlights: [
      'Masukkan 16 digit angka KTP (tanpa huruf) untuk pengecekan otomatis ke database lokal.',
      'Jika KTP sudah pernah terdaftar, status otomatis menjadi Member Lama; jika belum, menjadi Member Baru.',
      'Dropdown Status member tetap dapat diubah secara manual bila diperlukan.',
    ],
    icon: Icons.badge_outlined,
    accentColor: cPrimary,
    tabIndex: 1,
  ),
  TourStep(
    section: '6 • Input Data',
    title: 'Penjualan Barang & Pengeluaran',
    description:
        'Setiap kategori memiliki isian form tersendiri yang terpisah dan tersimpan rapi saat berpindah kategori.',
    highlights: [
      'Penjualan Barang: isi Nama barang, Harga barang (Rp), dan Kuantitas (tidak boleh negatif); keuntungan dihitung otomatis dari harga × kuantitas.',
      'Pengeluaran mendukung Peralatan, Persediaan (nama barang, harga barang, kuantitas), dan Pengeluaran Lain.',
      'Lengkapi Metode pembayaran, Tanggal transaksi, dan Keterangan lalu tekan Simpan transaksi.',
    ],
    icon: Icons.storefront_outlined,
    accentColor: cTertiary,
    tabIndex: 1,
  ),
  TourStep(
    section: '7 • Input Data',
    title: 'Riwayat Per Kategori & Pembatalan',
    description:
        'Daftar riwayat di halaman input otomatis menyesuaikan dengan kategori yang sedang Anda pilih.',
    highlights: [
      'Saat mengisi Persediaan, riwayat yang tampil hanya transaksi Persediaan (tidak tercampur Penjualan Barang atau kategori lain).',
      'Ketuk baris riwayat untuk melihat detail lengkap transaksi.',
      'Tekan ikon tempat sampah untuk membatalkan (void) entri yang keliru agar tidak dihitung di laporan.',
    ],
    icon: Icons.history,
    accentColor: cExpense,
    tabIndex: 1,
  ),
  TourStep(
    section: '8 • Backup & Data',
    title: 'Cadangkan & Pulihkan Data Offline',
    description:
        'Lindungi data pembukuan lokal Anda dengan mengunduh cadangan secara berkala.',
    highlights: [
      'Download Backup JSON (.json) untuk cadangan penuh dan pindah perangkat.',
      'Download Laporan Excel (.xlsx) berisi sheet Transaksi & Ringkasan siap pakai.',
      'Pulihkan/Import data dari file JSON atau Excel dengan pilihan Gabungkan atau Ganti Semua.',
    ],
    icon: Icons.backup_outlined,
    accentColor: cPrimary,
    tabIndex: 2,
  ),
];

class HelpGuideOverlay extends StatelessWidget {
  final int stepIndex;
  final ValueChanged<int> onStepChanged;
  final VoidCallback onClose;

  const HelpGuideOverlay({
    super.key,
    required this.stepIndex,
    required this.onStepChanged,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final total = helpGuideSteps.length;
    final current = stepIndex.clamp(0, total - 1);
    final step = helpGuideSteps[current];
    final isFirst = current == 0;
    final isLast = current == total - 1;

    return Material(
      color: Colors.black.withAlpha(135),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Card(
                margin: EdgeInsets.zero,
                elevation: 8,
                color: cBg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: cLine),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: step.accentColor.withAlpha(25),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: step.accentColor.withAlpha(80)),
                            ),
                            child: Text(
                              step.section,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: step.accentColor,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            'Help ${current + 1}/$total',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cSub),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: 'Tutup help',
                            visualDensity: VisualDensity.compact,
                            onPressed: onClose,
                            icon: const Icon(Icons.close, size: 20, color: cSub),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (current + 1) / total,
                          minHeight: 5,
                          backgroundColor: cLine,
                          valueColor: AlwaysStoppedAnimation<Color>(step.accentColor),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: step.accentColor.withAlpha(25),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: step.accentColor.withAlpha(60)),
                            ),
                            child: Icon(step.icon, color: step.accentColor),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(step.title, style: headline(19)),
                                const SizedBox(height: 4),
                                Text(
                                  step.description,
                                  style: const TextStyle(fontSize: 13.5, color: cSub, height: 1.4),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cCard,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: cLine),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = 0; i < step.highlights.length; i++) ...[
                              if (i > 0) const SizedBox(height: 8),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Icon(Icons.check_circle_outline, size: 16, color: step.accentColor),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      step.highlights[i],
                                      style: const TextStyle(fontSize: 13, color: cText, height: 1.35),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < total; i++)
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => onStepChanged(i),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  width: i == current ? 18 : 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: i == current ? step.accentColor : cLine,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          TextButton(
                            onPressed: onClose,
                            child: const Text('Tutup', style: TextStyle(color: cSub)),
                          ),
                          const Spacer(),
                          if (!isFirst) ...[
                            OutlinedButton(
                              onPressed: () => onStepChanged(current - 1),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: cText,
                                side: const BorderSide(color: cLine),
                              ),
                              child: const Text('Sebelumnya'),
                            ),
                            const SizedBox(width: 8),
                          ],
                          FilledButton.icon(
                            onPressed: isLast ? onClose : () => onStepChanged(current + 1),
                            icon: Icon(isLast ? Icons.check : Icons.arrow_forward, size: 17),
                            label: Text(isLast ? 'Selesai' : 'Lanjut'),
                            style: FilledButton.styleFrom(backgroundColor: cPrimary),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}