import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/local_store.dart';
import '../theme.dart';
import '../widgets/entry_detail_dialog.dart';

const _pageSize = 5; // jumlah baris yang ditampilkan per halaman tabel
const _target = 0.0; // target pendapatan per titik grafik (0 = garis target disembunyikan)
const _periods = ['Bulan ini', 'Minggu ini', 'Hari ini', 'Semua bulan'];
const _ranges = ['7 Hari', '30 Hari', '90 Hari', 'Rentang Waktu'];
const _rangeSub = ['7 hari terakhir / per hari', '30 hari terakhir / per hari', '90 hari terakhir / per hari'];
const _cStrip = Color(0xFFEBE4D6);

// Data satu blok (kartu ringkasan + tabel) di dashboard
class _Sec {
  final String key, card, table, nominal, count, foot, footValue;
  final IconData icon;
  final Color color, tint;
  final List<Map<String, dynamic>> rows;
  final List<double> spark;
  const _Sec(this.key, this.card, this.table, this.icon, this.color, this.tint, this.nominal, this.count, this.foot, this.footValue, this.rows, this.spark);
}

class DashboardPage extends StatefulWidget {
  final VoidCallback onAdd;
  const DashboardPage({super.key, required this.onAdd});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _period = 0; // indeks ke _periods (terhubung untuk semua kartu & tabel)
  int _range = 1; // indeks ke _ranges (default: 30 Hari)
  DateTimeRange? _customRange;
  final _page = {'membership': 0, 'barang': 0, 'pengeluaran': 0};
  List<Map<String, dynamic>> _entries = [];
  Map<String, dynamic> _month = {}, _total = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await Future.wait([
        LocalStore.instance.entries(all: true),
        LocalStore.instance.summary(), // bulan ini
        LocalStore.instance.summary(from: DateTime(2000)), // semua bulan
      ]);
      if (!mounted) return;
      setState(() {
        _entries = r[0] as List<Map<String, dynamic>>;
        _month = r[1] as Map<String, dynamic>;
        _total = r[2] as Map<String, dynamic>;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ---------- Data ----------

  DateTime? _date(Map<String, dynamic> e) => DateTime.tryParse('${e['occurred_at']}')?.toLocal();

  // Apakah transaksi termasuk blok (kategori) tertentu
  bool _matches(String key, Map<String, dynamic> e) {
    final c = e['category'] as Map?;
    return switch (key) {
      'membership' => e['direction'] == 'income' && c?['name'] == 'Membership',
      'barang' => e['direction'] == 'income' && c?['tracks_margin'] == true,
      _ => e['direction'] == 'expense',
    };
  }

  // Apakah tanggal masuk periode p (0 bulan ini, 1 minggu ini, 2 hari ini, 3 semua)
  bool _inPeriod(DateTime? d, int p) {
    if (d == null) return false;
    final n = DateTime.now(), t = DateTime(n.year, n.month, n.day);
    return switch (p) {
      0 => d.year == n.year && d.month == n.month,
      1 => !d.isBefore(DateTime(t.year, t.month, t.day - (n.weekday - 1))), // minggu mulai Senin
      2 => d.year == n.year && d.month == n.month && d.day == n.day,
      _ => true,
    };
  }

  List<Map<String, dynamic>> _rowsOf(String key) => _entries.where((e) => _matches(key, e) && _inPeriod(_date(e), _period)).toList();

  int _sum(List<Map<String, dynamic>> rows) => rows.fold(0, (s, e) => s + (int.tryParse('${e['amount']}') ?? 0));

  int _grossProfit(List<Map<String, dynamic>> rows) => rows.fold<double>(
        0,
        (s, e) =>
            s +
            ((e['items'] as List?) ?? const []).fold<double>(
              0,
              (t, i) {
                final q = double.tryParse('${i['quantity']}') ?? 0;
                final rev = double.tryParse('${i['unit_revenue']}') ?? 0;
                final cost = double.tryParse('${i['unit_cost']}') ?? 0;
                return t + q * (rev - cost);
              },
            ),
      ).round();

  String _qty(List<Map<String, dynamic>> rows) {
    final n = rows.fold<double>(0, (s, e) => s + ((e['items'] as List?) ?? const []).fold<double>(0, (t, i) => t + (double.tryParse('${i['quantity']}') ?? 0)));
    return n == n.roundToDouble() ? '${n.round()}' : n.toStringAsFixed(2);
  }

  // Batas waktu tiap titik grafik sesuai rentang (edges.length = labels.length + 1), selalu per hari
  ({List<DateTime> edges, List<String> labels}) _buckets(int range) {
    final n = DateTime.now(), t = DateTime(n.year, n.month, n.day);
    final DateTime start;
    final DateTime endDay;
    if (range == 3 && _customRange != null) {
      start = DateTime(_customRange!.start.year, _customRange!.start.month, _customRange!.start.day);
      endDay = DateTime(_customRange!.end.year, _customRange!.end.month, _customRange!.end.day);
    } else {
      final days = switch (range) {
        0 => 7,
        2 => 90,
        _ => 30,
      };
      start = DateTime(t.year, t.month, t.day - (days - 1));
      endDay = t;
    }
    final totalDays = math.max(1, DateTime.utc(endDay.year, endDay.month, endDay.day).difference(DateTime.utc(start.year, start.month, start.day)).inDays + 1);
    final starts = [for (var i = 0; i < totalDays; i++) DateTime(start.year, start.month, start.day + i)];
    final end = DateTime(endDay.year, endDay.month, endDay.day + 1);
    return (edges: [...starts, end], labels: [for (final d in starts) '${d.day}/${d.month}']);
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now(), today = DateTime(now.year, now.month, now.day);
    final firstDate = DateTime(2020);
    final lastDate = DateTime(today.year, today.month, today.day + 1);
    final fallback = DateTimeRange(start: DateTime(today.year, today.month, today.day - 29), end: today);
    final initial = _customRange ?? fallback;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: firstDate,
      lastDate: lastDate,
      initialDateRange: DateTimeRange(
        start: initial.start.isBefore(firstDate) ? firstDate : initial.start,
        end: initial.end.isAfter(lastDate) ? lastDate : initial.end,
      ),
      helpText: 'Pilih rentang tanggal grafik',
      cancelText: 'Batal',
      confirmText: 'Terapkan',
      saveText: 'Terapkan',
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _range = 3;
      });
    }
  }

  // Total nominal per titik grafik untuk satu kategori
  List<double> _series(String key, List<DateTime> edges) {
    final v = List<double>.filled(edges.length - 1, 0);
    for (final e in _entries) {
      final d = _date(e);
      if (d == null || !_matches(key, e)) continue;
      for (var i = 0; i < v.length; i++) {
        if (!d.isBefore(edges[i]) && d.isBefore(edges[i + 1])) {
          v[i] += double.tryParse('${e['amount']}') ?? 0;
          break;
        }
      }
    }
    return v;
  }

  List<_Sec> _sections() {
    final m = _rowsOf('membership'), b = _rowsOf('barang'), x = _rowsOf('pengeluaran');
    final spark = _buckets(0).edges;
    // Bulan ini / semua bulan memakai ringkasan API, minggu & hari ini dihitung dari transaksi
    String nominal(List<Map<String, dynamic>> rows, String apiKey, {bool useProfit = false}) {
      return _period == 0
          ? money(_month[apiKey])
          : _period == 3
              ? money(_total[apiKey])
              : money(useProfit ? _grossProfit(rows) : _sum(rows));
    }

    return [
      _Sec('membership', 'MEMBERSHIP AKTIF', 'Tabel Informasi Membership', Icons.badge_outlined, cPrimary, const Color(0xFFE3EDE5), money(_sum(m)), 'Jumlah Membership: ${m.length}', 'Total Pendapatan Terdata', money(_sum(m)), m, _series('membership', spark)),
      _Sec('barang', 'KEUNTUNGAN BARANG & SUPLEMEN', 'Tabel Informasi Barang & Suplemen Didagangkan', Icons.storefront_outlined, cTertiary, const Color(0xFFF5ECE0), nominal(b, 'product_gross_profit', useProfit: true), 'Jumlah Barang Terjual: ${_qty(b)}', 'Total Penjualan Terdata', money(_sum(b)), b, _series('barang', spark)),
      _Sec('pengeluaran', 'TOTAL PENGELUARAN', 'Tabel Informasi Pengeluaran', Icons.north_east, cExpense, const Color(0xFFF6E3DF), nominal(x, 'total_expenses'), 'Jumlah Pengeluaran: ${x.length}', 'Total Pengeluaran Terdata', money(_sum(x)), x, _series('pengeluaran', spark)),
    ];
  }

  // ---------- Layout ----------

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: cBg,
        appBar: AppBar(
          title: const Text('GymBabe • Dashboard'),
          backgroundColor: cBg,
          actions: [
            IconButton(onPressed: _loading ? null : _load, tooltip: 'Muat ulang', icon: const Icon(Icons.refresh)),
            const Padding(padding: EdgeInsets.only(left: 4, right: 16), child: CircleAvatar(radius: 16, backgroundColor: cPrimary, child: Icon(Icons.person, size: 18, color: Colors.white))),
          ],
        ),
        body: _loading && _entries.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: LayoutBuilder(builder: (context, c) {
                  final threeCols = c.maxWidth >= 700, sideBySide = c.maxWidth >= 1000;
                  final s = _sections();
                  const gap = SizedBox(height: 16);
                  return ListView(padding: const EdgeInsets.all(20), children: [
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Dashboard & Katalog', style: headline(26)),
                      const SizedBox(height: 4),
                      const Text('Selamat datang, babe', style: TextStyle(color: cSub)),
                    ]),
                    const SizedBox(height: 20),
                    if (_error != null) _errorCard(_error!),
                    if (threeCols) ...[
                      _row([for (final x in s) _metric(x)]),
                      gap,
                      _chart(),
                      gap,
                      if (sideBySide) ...[_row([_table(s[0]), _table(s[1])]), gap, _table(s[2])] else ...[for (final x in s) ...[_table(x), gap]],
                    ] else ...[
                      for (final x in s) ...[_metric(x), const SizedBox(height: 12)],
                      _chart(),
                      gap,
                      for (final x in s) ...[_table(x), gap],
                    ],
                    Align(
                      alignment: threeCols ? Alignment.centerRight : Alignment.center,
                      child: SizedBox(
                        width: threeCols ? null : double.infinity,
                        child: FilledButton.icon(
                          onPressed: widget.onAdd,
                          icon: const Icon(Icons.add),
                          label: const Text('Tambah Data Baris'),
                          style: FilledButton.styleFrom(backgroundColor: cPrimary, padding: const EdgeInsets.all(16)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Divider(height: 1, color: cLine),
                    Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Center(child: Text('© ${DateTime.now().year} GymBabe. All rights reserved.', style: const TextStyle(fontSize: 12, color: cSub)))),
                  ]);
                }),
              ),
      );

  Widget _row(List<Widget> items) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(width: 16), Expanded(child: items[i])],
      ]);

  // Kartu dasar dengan border tipis, dipakai semua blok
  Widget _card(Widget child) => Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: cCard,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: cLine)),
        child: child,
      );

  // Kartu ringkasan: ikon + dropdown periode terhubung, nominal, lalu strip bawah (jumlah + sparkline)
  Widget _metric(_Sec s) => _card(Stack(children: [
        Positioned(top: -40, right: -40, child: Container(width: 128, height: 128, decoration: BoxDecoration(color: s.color.withAlpha(25), shape: BoxShape.circle))),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Container(width: 44, height: 44, decoration: BoxDecoration(color: s.tint, borderRadius: BorderRadius.circular(10), border: Border.all(color: s.color.withAlpha(50))), child: Icon(s.icon, color: s.color)),
                const SizedBox(width: 8),
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: _periodDropdown())),
              ]),
              const SizedBox(height: 20),
              Text(s.card, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1, color: cSub)),
              const SizedBox(height: 4),
              Text(s.nominal, style: headline(26).copyWith(color: s.color)),
              const SizedBox(height: 12),
            ]),
          ),
          Container(
            width: double.infinity,
            color: _cStrip.withAlpha(128),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Flexible(child: Text(s.count, style: const TextStyle(fontSize: 12, color: cSub))),
            ]),
          ),
        ]),
      ]));

  // Dropdown periode yang terhubung ke semua kartu ringkasan & tabel
  Widget _periodDropdown() => Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: cBg, borderRadius: BorderRadius.circular(20), border: Border.all(color: cLine)),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            value: _period,
            isDense: true,
            borderRadius: BorderRadius.circular(10),
            dropdownColor: cCard,
            icon: const Icon(Icons.keyboard_arrow_down, size: 16, color: cSub),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cSub),
            items: [
              for (var i = 0; i < _periods.length; i++)
                DropdownMenuItem(
                  value: i,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(i == 3 ? Icons.all_inclusive : Icons.calendar_today_outlined, size: 13, color: cSub),
                    const SizedBox(width: 6),
                    Text(_periods[i]),
                  ]),
                ),
            ],
            onChanged: (value) {
              if (value == null || value == _period) return;
              setState(() {
                _period = value;
                for (final k in _page.keys) {
                  _page[k] = 0;
                }
              });
            },
          ),
        ),
      );

  // Kartu grafik pertumbuhan: judul, legenda, pilihan rentang, grafik batang, 4 statistik
  Widget _chart() {
    final bk = _buckets(_range), m = _series('membership', bk.edges), b = _series('barang', bk.edges);
    final tot = [for (var i = 0; i < m.length; i++) m[i] + b[i]];
    double? growth(List<double> v) {
      final p = v.length > 1 ? v[v.length - 2] : 0.0;
      return p == 0 ? null : (v.last - p) / p * 100;
    }

    String pct(double? v) => v == null ? '–' : '${v >= 0 ? '+' : ''}${v.toStringAsFixed(1)}%';
    final g = growth(tot), gr = growth(b), up = (g ?? 0) >= 0, avg = tot.fold<double>(0, (s, v) => s + v) / tot.length;
    final stats = [
      ('Tertinggi (periode ini)', money(tot.reduce(math.max).round()), cText),
      ('Rata-rata per titik', money(avg.round()), cText),
      ('Pertumbuhan Retail', pct(gr), (gr ?? 0) >= 0 ? cTertiary : cExpense),
      ('Status Target', _target > 0 ? '${(tot.last / _target * 100).round()}% Tercapai' : 'Belum diatur', cPrimary),
    ];
    final rangeText = _range == 3 && _customRange != null
        ? '${shortDate(_customRange!.start.toIso8601String())} – ${shortDate(_customRange!.end.toIso8601String())} / per hari'
        : _rangeSub[_range];
    return _card(Padding(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 12, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
              Text('Grafik Pertumbuhan Penjualan & Pendapatan', style: headline(18)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: up ? const Color(0xFFE3EDE5) : const Color(0xFFF6E3DF), borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(up ? Icons.trending_up : Icons.trending_down, size: 14, color: up ? cPrimary : cExpense),
                  const SizedBox(width: 4),
                  Text('${pct(g)} vs periode sebelumnya', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: up ? cPrimary : cExpense)),
                ]),
              ),
            ]),
            const SizedBox(height: 4),
            Text('Tren pendapatan $rangeText', style: const TextStyle(fontSize: 12, color: cSub)),
          ]),
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 8, children: [
            _legend(cPrimary, 'Membership'),
            _legend(cTertiary, 'Barang & Suplemen'),
            if (_target > 0) _legend(cExpense, 'Target'),
            _rangeSelector(),
          ]),
        ]),
        const Divider(height: 28, color: cLine),
        LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: math.max(math.max(620.0, bk.labels.length * 18.0), c.maxWidth),
              height: 280,
              child: CustomPaint(painter: _ChartPainter(m, b, bk.labels, _target)),
            ),
          ),
        ),
        const Divider(height: 28, color: cLine),
        LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth >= 600 ? 4 : 2, w = (c.maxWidth - 12 * (cols - 1)) / cols;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final s in stats)
              SizedBox(
                width: w,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: cBg, borderRadius: BorderRadius.circular(6), border: Border.all(color: cLine)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.$1, style: const TextStyle(fontSize: 12, color: cSub)),
                    const SizedBox(height: 2),
                    Text(s.$2, style: headline(15).copyWith(color: s.$3)),
                  ]),
                ),
              ),
          ]);
        }),
      ]),
    ));
  }

  Widget _legend(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        CircleAvatar(radius: 6, backgroundColor: c),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: cSub)),
      ]);

  Widget _rangeSelector() => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: cBg, borderRadius: BorderRadius.circular(8), border: Border.all(color: cLine)),
        child: Wrap(spacing: 2, runSpacing: 2, children: [
          for (var i = 0; i < _ranges.length; i++)
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: i == 3 ? _pickCustomRange : () => setState(() => _range = i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: _range == i ? _cStrip : null, borderRadius: BorderRadius.circular(6)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (i == 3) ...[
                    Icon(Icons.date_range_outlined, size: 13, color: _range == i ? cText : cSub),
                    const SizedBox(width: 4),
                  ],
                  Text(_ranges[i], style: TextStyle(fontSize: 12, fontWeight: _range == i ? FontWeight.w700 : FontWeight.w400, color: _range == i ? cText : cSub)),
                ]),
              ),
            ),
        ]),
      );

  Widget _table(_Sec s) {
    final total = s.rows.length;
    final totalPages = total == 0 ? 1 : (total / _pageSize).ceil();
    final page = (_page[s.key] ?? 0).clamp(0, totalPages - 1);
    final startIdx = page * _pageSize;
    final shown = s.rows.skip(startIdx).take(_pageSize).toList();
    return _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
        child: Row(children: [
          Flexible(child: Text(s.table, style: headline(16), overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: s.tint, borderRadius: BorderRadius.circular(20), border: Border.all(color: s.color.withAlpha(50))),
            child: Text('${s.rows.length} Transaksi', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: s.color)),
          ),
        ]),
      ),
      const Divider(height: 1, color: cLine),
      if (shown.isEmpty)
        const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Belum ada transaksi.', style: TextStyle(color: cSub))))
      else
        LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: c.maxWidth),
              child: DataTable(
                showCheckboxColumn: false,
                headingRowHeight: 38,
                dataRowMinHeight: 44,
                dataRowMaxHeight: 58,
                columnSpacing: 20,
                horizontalMargin: 16,
                headingRowColor: const WidgetStatePropertyAll(_cStrip),
                headingTextStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .8, color: cText),
                dataTextStyle: const TextStyle(fontSize: 13, color: cText),
                columns: [
                  const DataColumn(label: Text('JENIS')),
                  DataColumn(label: Text(s.key == 'barang' ? 'PRODUK / KATEGORI' : 'KATEGORI')),
                  const DataColumn(label: Text('JUMLAH'), numeric: true),
                  const DataColumn(label: Text('METODE')),
                  const DataColumn(label: Text('WAKTU DIINPUT')),
                  const DataColumn(label: Text('KETERANGAN')),
                ],
                rows: [
                  for (final e in shown)
                    DataRow(
                      onSelectChanged: (_) => showEntryDetailDialog(context, e),
                      cells: [
                        DataCell(_jenis(e['direction'] == 'income')),
                        DataCell(_categoryCell(e)),
                        DataCell(Text(money(e['amount']), style: const TextStyle(fontWeight: FontWeight.w700))),
                        DataCell(Text(methodLabel[e['payment_method']] ?? '${e['payment_method']}', style: const TextStyle(color: cSub))),
                        DataCell(_inputTimeCell(e)),
                        DataCell(ConstrainedBox(constraints: const BoxConstraints(maxWidth: 200), child: Text('${e['description']}', overflow: TextOverflow.ellipsis, style: const TextStyle(color: cSub)))),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      // Strip total di bagian bawah tabel + kontrol pagination
      Container(
        width: double.infinity,
        color: _cStrip,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Flexible(child: Text(s.foot.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: .6, color: cSub))),
            Text(s.footValue, style: headline(17).copyWith(color: s.color)),
          ]),
          if (total > _pageSize) ...[
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                Text('Menampilkan ${startIdx + 1}–${startIdx + shown.length} dari $total transaksi', style: const TextStyle(fontSize: 11, color: cSub)),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'Halaman sebelumnya',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    icon: const Icon(Icons.chevron_left, size: 18),
                    onPressed: page > 0 ? () => setState(() => _page[s.key] = page - 1) : null,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text('Hal ${page + 1} / $totalPages', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cText)),
                  ),
                  IconButton(
                    tooltip: 'Halaman berikutnya',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    icon: const Icon(Icons.chevron_right, size: 18),
                    onPressed: page < totalPages - 1 ? () => setState(() => _page[s.key] = page + 1) : null,
                  ),
                ]),
              ],
            ),
          ],
        ]),
      ),
    ]));
  }

  Widget _categoryCell(Map<String, dynamic> e) {
    final catName = '${(e['category'] as Map?)?['name'] ?? ''}';
    final itemText = entryItemSummary(e);
    if (itemText.isEmpty) return Text(catName);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(itemText, style: const TextStyle(fontWeight: FontWeight.w600, color: cText)),
        Text(catName, style: const TextStyle(fontSize: 11, color: cSub)),
      ],
    );
  }

  Widget _inputTimeCell(Map<String, dynamic> e) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.schedule, size: 14, color: cPrimary),
          const SizedBox(width: 5),
          Text(
            shortDateTime(entryCreatedAt(e)),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cText),
          ),
        ],
      );

  Widget _jenis(bool income) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: income ? const Color(0xFFE3EDE5) : const Color(0xFFF6E3DF), borderRadius: BorderRadius.circular(20)),
        child: Text(income ? 'Pemasukan' : 'Pengeluaran', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: income ? cPrimary : cExpense)),
      );

  Widget _errorCard(String message) => Card(
        color: const Color(0xFFFFE8E5),
        child: ListTile(
          leading: const Icon(Icons.error_outline, color: Color(0xFF9E3329)),
          title: const Text('Tidak dapat memuat data lokal'),
          subtitle: Text(message),
          trailing: TextButton(onPressed: _load, child: const Text('Coba lagi')),
        ),
      );
}

// ---------- Painter ----------

// Sparkline mini di kartu ringkasan
class _SparkPainter extends CustomPainter {
  final List<double> v;
  final Color color;
  const _SparkPainter(this.v, this.color);

  @override
  void paint(Canvas c, Size s) {
    final mx = v.reduce(math.max), mn = v.reduce(math.min), r = mx - mn;
    double y(double d) => r == 0 ? s.height / 2 : s.height - 2 - (d - mn) / r * (s.height - 4);
    final p = Path()..moveTo(0, y(v[0]));
    for (var i = 1; i < v.length; i++) {
      p.lineTo(s.width * i / (v.length - 1), y(v[i]));
    }
    c.drawPath(p, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 2..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_SparkPainter o) => true;
}

// Grafik batang 2 seri (membership & barang) + garis target putus-putus
class _ChartPainter extends CustomPainter {
  final List<double> a, b;
  final List<String> labels;
  final double target;
  const _ChartPainter(this.a, this.b, this.labels, this.target);

  TextPainter _tp(String s, {double fontSize = 10.5}) =>
      TextPainter(text: TextSpan(text: s, style: TextStyle(fontSize: fontSize, color: cSub)), textDirection: TextDirection.ltr)..layout();

  void _paintText(Canvas c, TextPainter tp, Offset o, {bool right = false, bool center = false}) {
    tp.paint(c, Offset(o.dx - (right ? tp.width : center ? tp.width / 2 : 0), o.dy - tp.height / 2));
  }

  @override
  void paint(Canvas c, Size size) {
    final rawMax = [...a, ...b, target].reduce(math.max);
    // Kelipatan 100.000 sampai batas 1.500.000; di atas 1.500.000 memakai kelipatan 1.000.000
    final stepY = rawMax > 1500000 ? 1000000.0 : 100000.0;
    final ticks = rawMax <= 0 ? 5 : math.max(1, (rawMax / stepY).ceil());
    final mx = ticks * stepY;

    final yLabels = [for (var i = 0; i <= ticks; i++) _tp(money((i * stepY).round()), fontSize: 10.5)];
    final maxYWidth = yLabels.fold<double>(0, (m, tp) => math.max(m, tp.width));

    final l = maxYWidth + 12.0;
    const r = 12.0, t = 10.0, bt = 28.0;
    final w = size.width - l - r, h = size.height - t - bt, n = a.length;
    final slot = w / math.max(1, n);
    double x(int i) => l + (i + 0.5) * slot;
    double y(double v) => t + h * (1 - (v / mx).clamp(0.0, 1.0));

    // Garis grid + label sumbu Y
    final grid = Paint()..color = cLine..strokeWidth = 1;
    final labelStepY = ticks > 16 ? (ticks / 12).ceil() : 1;
    for (var i = 0; i <= ticks; i++) {
      final yy = t + h * (1 - i / ticks);
      c.drawLine(Offset(l, yy), Offset(l + w, yy), grid);
      if (i % labelStepY == 0 || i == ticks) {
        _paintText(c, yLabels[i], Offset(l - 8, yy), right: true);
      }
    }

    // Garis target putus-putus
    if (target > 0) {
      final tp = Paint()..color = cExpense.withAlpha(150)..strokeWidth = 1.5;
      for (var dx = l; dx < l + w; dx += 9) {
        c.drawLine(Offset(dx, y(target)), Offset(math.min(dx + 5, l + w), y(target)), tp);
      }
    }

    // Grafik batang berkelompok: Membership (kiri) & Barang (kanan)
    final groupW = math.min(28.0, slot * 0.72);
    final gap = math.min(3.0, slot * 0.08);
    final barW = math.max(2.0, (groupW - gap) / 2);
    final base = t + h;

    void drawBar(double cx, double val, Color col) {
      if (val <= 0) return;
      final top = y(val);
      final rect = Rect.fromLTRB(cx - barW / 2, top, cx + barW / 2, base);
      c.drawRRect(
        RRect.fromRectAndCorners(rect, topLeft: const Radius.circular(3), topRight: const Radius.circular(3)),
        Paint()..color = col,
      );
    }

    for (var i = 0; i < n; i++) {
      final center = x(i);
      drawBar(center - (barW + gap) / 2, a[i], cPrimary);
      drawBar(center + (barW + gap) / 2, b[i], cTertiary);
    }

    // Label sumbu X (secukupnya supaya tidak bertumpuk)
    final maxLabels = math.max(2, (w / 75).floor());
    final stepX = math.max(1, (n / maxLabels).ceil());
    for (var i = 0; i < n; i += stepX) {
      _paintText(c, _tp(labels[i], fontSize: 11), Offset(x(i), size.height - 10), center: true);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter o) => true;
}