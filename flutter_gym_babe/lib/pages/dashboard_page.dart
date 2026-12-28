import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/gym_store.dart';
import '../services/local_store.dart';
import '../theme.dart';
import '../widgets/entry_detail_dialog.dart';
import '../widgets/product_tour.dart';

const _target = 0.0;
const _periods = ['Bulan ini', 'Minggu ini', 'Hari ini', 'Semua bulan'];
const _ranges = ['7 Hari', '30 Hari', '90 Hari', 'Rentang Waktu'];
const _rangeSub = ['7 hari terakhir / per hari', '30 hari terakhir / per hari', '90 hari terakhir / per hari'];
const _cStrip = Color(0xFFEBE4D6);
const _cNewMember = Color(0xFF2F6F8F);

class _Sec {
  final String key, label, card, table, nominal, count, foot, footValue;
  final IconData icon;
  final Color color, tint;
  final List<Map<String, dynamic>> rows;
  final List<(String label, String value)> breakdown;

  const _Sec({
    required this.key,
    required this.label,
    required this.card,
    required this.table,
    required this.icon,
    required this.color,
    required this.tint,
    required this.nominal,
    required this.count,
    required this.foot,
    required this.footValue,
    required this.rows,
    this.breakdown = const [],
  });
}

class DashboardPage extends StatefulWidget {
  final VoidCallback onAdd;
  final VoidCallback? onStartTutorial;
  final VoidCallback? onOpenHelp;
  final TourKeys? tourKeys;

  const DashboardPage({
    super.key,
    required this.onAdd,
    this.onStartTutorial,
    this.onOpenHelp,
    this.tourKeys,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final _store = GymStore.instance;
  int _period = 0; // 0 = Bulan ini, 1 = Minggu ini, 2 = Hari ini, 3 = Semua bulan
  int _range = 1; // 1 = 30 Hari
  String _activeTableTab = 'all'; // 'all' | 'membership' | 'barang' | 'pengeluaran'
  final Set<String> _activeSeries = {'member_lama', 'member_baru', 'barang'};
  DateTimeRange? _customRange;
  final Map<String, int> _page = {'all': 0, 'membership': 0, 'barang': 0, 'pengeluaran': 0};

  Future<void> _refresh() async {
    if (_store.isCloudConfigured) {
      await _store.syncWithCloud(silent: true);
    } else {
      await _store.refreshFromLocal(alsoSyncCloud: false);
    }
  }

  // ---------- Data helpers ----------

  DateTime? _date(Map<String, dynamic> e) => DateTime.tryParse('${e['occurred_at']}')?.toLocal();

  bool _matches(String key, Map<String, dynamic> e) {
    final c = e['category'] as Map?;
    final memberType = '${e['member_type'] ?? ''}'.trim().toLowerCase();
    return switch (key) {
      'all' => true,
      'membership' => e['direction'] == 'income' && c?['name'] == 'Membership',
      'member_lama' => e['direction'] == 'income' && c?['name'] == 'Membership' && memberType == 'member lama',
      'member_baru' => e['direction'] == 'income' && c?['name'] == 'Membership' && memberType == 'member baru',
      'barang' => e['direction'] == 'income' && c?['tracks_margin'] == true,
      _ => e['direction'] == 'expense',
    };
  }

  bool _inPeriod(DateTime? d, int p) {
    if (d == null) return false;
    final n = DateTime.now(), t = DateTime(n.year, n.month, n.day);
    return switch (p) {
      0 => d.year == n.year && d.month == n.month,
      1 => !d.isBefore(DateTime(t.year, t.month, t.day - (n.weekday - 1))),
      2 => d.year == n.year && d.month == n.month && d.day == n.day,
      _ => true,
    };
  }

  List<Map<String, dynamic>> _rowsOf(String key, {bool applySearch = true}) {
    return _store.entries.where((e) {
      if (!_matches(key, e)) return false;
      if (!_inPeriod(_date(e), _period)) return false;
      if (applySearch && !_store.matchesQuickSearch(e)) return false;
      return true;
    }).toList();
  }

  int _sum(List<Map<String, dynamic>> rows) => rows.fold(0, (s, e) => s + (int.tryParse('${e['amount']}') ?? 0));

  int _grossProfit(List<Map<String, dynamic>> rows) => rows
      .fold<double>(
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
      )
      .round();

  String _qty(List<Map<String, dynamic>> rows) {
    final n = rows.fold<double>(
      0,
      (s, e) => s + ((e['items'] as List?) ?? const []).fold<double>(0, (t, i) => t + (double.tryParse('${i['quantity']}') ?? 0)),
    );
    return n == n.roundToDouble() ? '${n.round()}' : n.toStringAsFixed(2);
  }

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
    final totalDays = math.max(
      1,
      DateTime.utc(endDay.year, endDay.month, endDay.day)
              .difference(DateTime.utc(start.year, start.month, start.day))
              .inDays +
          1,
    );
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

  List<double> _series(String key, List<DateTime> edges) {
    final v = List<double>.filled(edges.length - 1, 0);
    for (final e in _store.entries) {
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
    final allRows = _rowsOf('all');
    final m = _rowsOf('membership');
    final b = _rowsOf('barang');
    final x = _rowsOf('pengeluaran');

    final mAll = _rowsOf('membership', applySearch: false);
    final bAll = _rowsOf('barang', applySearch: false);
    final xAll = _rowsOf('pengeluaran', applySearch: false);

    final memberLama = m.where((e) => '${e['member_type'] ?? ''}'.trim().toLowerCase() == 'member lama').toList();
    final memberBaru = m.where((e) => '${e['member_type'] ?? ''}'.trim().toLowerCase() == 'member baru').toList();
    final memberLamaAll = mAll.where((e) => '${e['member_type'] ?? ''}'.trim().toLowerCase() == 'member lama').toList();
    final memberBaruAll = mAll.where((e) => '${e['member_type'] ?? ''}'.trim().toLowerCase() == 'member baru').toList();

    final month = _store.monthSummary;
    final total = _store.allTimeSummary;

    String nominal(List<Map<String, dynamic>> rows, String apiKey, {bool useProfit = false}) {
      return _period == 0
          ? money(month[apiKey])
          : _period == 3
              ? money(total[apiKey])
              : money(useProfit ? _grossProfit(rows) : _sum(rows));
    }

    final incomeAll = _sum(allRows.where((e) => e['direction'] == 'income').toList());
    final expenseAll = _sum(x);
    final cashNet = incomeAll - expenseAll;

    return [
      _Sec(
        key: 'all',
        label: 'Semua',
        card: 'KAS BERSIH',
        table: 'Semua Transaksi POS',
        icon: Icons.account_balance_wallet_outlined,
        color: cText,
        tint: _cStrip,
        nominal: _period == 0
            ? money(month['cash_net'])
            : _period == 3
                ? money(total['cash_net'])
                : money(cashNet),
        count: '${_rowsOf('all', applySearch: false).length} Transaksi (${_periods[_period]})',
        foot: 'Kas Bersih Terfilter',
        footValue: money(cashNet),
        rows: allRows,
      ),
      _Sec(
        key: 'membership',
        label: 'Membership',
        card: 'MEMBERSHIP AKTIF',
        table: 'Tabel Informasi Membership',
        icon: Icons.badge_outlined,
        color: cPrimary,
        tint: const Color(0xFFE3EDE5),
        nominal: money(_sum(mAll)),
        count: '${mAll.length} Member (Lama: ${memberLamaAll.length} • Baru: ${memberBaruAll.length})',
        foot: 'Total Pendapatan Terdata',
        footValue: money(_sum(m)),
        rows: m,
        breakdown: [
          ('Total Pendapatan Member Lama (${memberLama.length})', money(_sum(memberLama))),
          ('Total Pendapatan Member Baru (${memberBaru.length})', money(_sum(memberBaru))),
        ],
      ),
      _Sec(
        key: 'barang',
        label: 'Barang & Suplemen',
        card: 'KEUNTUNGAN BARANG & SUPLEMEN',
        table: 'Tabel Informasi Barang & Suplemen',
        icon: Icons.storefront_outlined,
        color: cTertiary,
        tint: const Color(0xFFF5ECE0),
        nominal: nominal(bAll, 'product_gross_profit', useProfit: true),
        count: 'Terjual: ${_qty(bAll)} item',
        foot: 'Total Penjualan Terdata',
        footValue: money(_sum(b)),
        rows: b,
      ),
      _Sec(
        key: 'pengeluaran',
        label: 'Pengeluaran',
        card: 'TOTAL PENGELUARAN',
        table: 'Tabel Informasi Pengeluaran',
        icon: Icons.north_east,
        color: cExpense,
        tint: const Color(0xFFF6E3DF),
        nominal: nominal(xAll, 'total_expenses'),
        count: '${xAll.length} Pengeluaran',
        foot: 'Total Pengeluaran Terdata',
        footValue: money(_sum(x)),
        rows: x,
      ),
    ];
  }

  // ---------- Layout ----------

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        return RefreshIndicator(
          onRefresh: _refresh,
          child: LayoutBuilder(
            builder: (context, c) {
              final width = c.maxWidth;
              final isMobile = width < kMobileBreakpoint;
              final isDesktopPos = width >= kDesktopPosBreakpoint;
              final allSecs = _sections();
              // KPI order: Membership, Barang, Pengeluaran, Kas Bersih
              final kpiSecs = [allSecs[1], allSecs[2], allSecs[3], allSecs[0]];
              final activeSec = allSecs.firstWhere(
                (s) => s.key == _activeTableTab,
                orElse: () => allSecs.first,
              );
              final query = _store.quickSearch.trim();

              return SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.all(isDesktopPos ? 16 : 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Compact toolbar: title + period selector + quick add
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isDesktopPos ? 'Ringkasan Operasional & Kasir' : 'Dashboard & Katalog',
                              style: headline(isDesktopPos ? 20 : 22),
                            ),
                            if (!isDesktopPos)
                              const Text('Selamat datang, babe', style: TextStyle(fontSize: 12, color: cSub)),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _periodDropdown(),
                            if (!isMobile)
                              SizedBox(
                                key: widget.tourKeys?.addButton,
                                child: FilledButton.icon(
                                  onPressed: widget.onAdd,
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text('Tambah Data Baris', style: TextStyle(fontSize: 12.5)),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: cPrimary,
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    minimumSize: const Size(0, 36),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    if (_store.syncError != null) _syncWarningCard(_store.syncError!),

                    if (query.isNotEmpty) _searchActiveBanner(query, allSecs.first.rows.length),

                    // KPI Strip: dense 4-col on desktop, 2x2 on mobile/tablet
                    KeyedSubtree(
                      key: widget.tourKeys?.metrics,
                      child: isDesktopPos
                          ? Row(
                              children: [
                                for (var i = 0; i < kpiSecs.length; i++) ...[
                                  if (i > 0) const SizedBox(width: 12),
                                  Expanded(child: _denseKpiCard(kpiSecs[i])),
                                ],
                              ],
                            )
                          : _mobileKpiGrid(kpiSecs),
                    ),
                    const SizedBox(height: 14),

                    // Stok & Harga Barang tersedia (tepat di bawah KPI strip)
                    _inventoryOverviewCard(isDesktopPos: isDesktopPos),
                    const SizedBox(height: 14),

                    // Primary Data Panel: Dense POS Data Table on Desktop/Tablet, Mobile Cards on <768px
                    KeyedSubtree(
                      key: widget.tourKeys?.table,
                      child: _posDataPanel(
                        allSecs: allSecs,
                        activeSec: activeSec,
                        isMobile: isMobile,
                        isDesktopPos: isDesktopPos,
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Multi-series growth chart
                    KeyedSubtree(
                      key: widget.tourKeys?.chart,
                      child: _chart(isDesktopPos: isDesktopPos),
                    ),

                    if (isMobile) ...[
                      const SizedBox(height: 14),
                      SizedBox(
                        key: widget.tourKeys?.addButton,
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: widget.onAdd,
                          icon: const Icon(Icons.add),
                          label: const Text('Tambah Data Baris'),
                          style: FilledButton.styleFrom(
                            backgroundColor: cPrimary,
                            padding: const EdgeInsets.all(14),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    const Divider(height: 1, color: cLine),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Center(
                        child: Text(
                          '© ${DateTime.now().year} GymBabe POS • Cache ${_store.storageEngine}${_store.isCloudConfigured ? ' + Supabase Cloud' : ''}',
                          style: const TextStyle(fontSize: 11.5, color: cSub),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _card(Widget child) => Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: cCard,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: cLine)),
        child: child,
      );

  /// Compact top card showing available inventory items, unit selling prices, and remaining quantities.
  Widget _inventoryOverviewCard({required bool isDesktopPos}) {
    final allItems = _store.inventory;
    final query = _store.quickSearch.trim().toLowerCase();
    final items = query.isEmpty
        ? allItems
        : allItems.where((item) => item.name.toLowerCase().contains(query)).toList();

    return _card(
      Padding(
        padding: EdgeInsets.all(isDesktopPos ? 14 : 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.inventory_2_outlined, size: 17, color: cPrimary),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text('Stok & Harga Barang Tersedia', style: headline(15)),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE3EDE5),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: cPrimary.withAlpha(60)),
                      ),
                      child: Text(
                        '${allItems.length} jenis barang',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cPrimary),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (allItems.isEmpty)
              const Text(
                'Belum ada data persediaan barang. Catat Pengeluaran → Persediaan untuk menampilkan daftar harga & stok di sini.',
                style: TextStyle(fontSize: 12, color: cSub),
              )
            else if (items.isEmpty)
              Text(
                'Tidak ada barang yang cocok dengan pencarian "${_store.quickSearch.trim()}".',
                style: const TextStyle(fontSize: 12, color: cSub),
              )
            else
              Container(
                decoration: BoxDecoration(
                  color: cBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: cLine),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      color: _cStrip,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: const Row(
                        children: [
                          Expanded(
                            child: Text(
                              'BARANG',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .7, color: cText),
                            ),
                          ),
                          SizedBox(width: 8),
                          SizedBox(
                            width: 100,
                            child: Text(
                              'HARGA',
                              textAlign: TextAlign.right,
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .7, color: cText),
                            ),
                          ),
                          SizedBox(width: 12),
                          SizedBox(
                            width: 84,
                            child: Text(
                              'QUANTITY',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .7, color: cText),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: cLine),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 260),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const Divider(height: 1, color: cLine),
                        itemBuilder: (context, index) => _inventoryTableRow(items[index]),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _inventoryTableRow(InventoryItem item) {
    final outOfStock = item.isOutOfStock;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: outOfStock ? cSub : cText,
                  ),
                ),
                const SizedBox(height: 2),
                if (outOfStock)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6E3DF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: cExpense.withAlpha(90)),
                    ),
                    child: const Text(
                      'Habis',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: cExpense),
                    ),
                  )
                else
                  Text(
                    'Stok: ${formatQty(item.stock)}',
                    style: const TextStyle(fontSize: 11, color: cSub),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 100,
            child: Text(
              money(item.sellingPrice),
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: outOfStock ? cSub : cText,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 84,
            child: Text(
              outOfStock ? '0' : formatQty(item.stock),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: outOfStock ? cExpense : cText,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Dense single-row POS KPI card for wide desktop screens.
  Widget _denseKpiCard(_Sec s) => _card(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: s.tint,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: s.color.withAlpha(55)),
                ),
                child: Icon(s.icon, color: s.color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.card,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8, color: cSub),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.nominal,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: headline(19).copyWith(color: s.color),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.count,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: cSub),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _mobileKpiGrid(List<_Sec> secs) {
    Widget cardItem(_Sec s) => _card(
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: s.tint,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(s.icon, size: 16, color: s.color),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.card,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: .5, color: cSub),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  s.nominal,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: headline(17).copyWith(color: s.color),
                ),
                const SizedBox(height: 3),
                Text(
                  s.count,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10.5, color: cSub),
                ),
              ],
            ),
          ),
        );

    return Column(
      children: [
        for (var i = 0; i < secs.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cardItem(secs[i])),
                const SizedBox(width: 10),
                if (i + 1 < secs.length)
                  Expanded(child: cardItem(secs[i + 1]))
                else
                  const Spacer(),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _searchActiveBanner(String query, int matchedCount) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: cTint,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: cPrimary.withAlpha(80)),
          ),
          child: Row(
            children: [
              const Icon(Icons.filter_alt_outlined, size: 16, color: cPrimary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Filter pencarian "$query": ditemukan $matchedCount transaksi pada periode ${_periods[_period]}.',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cText),
                ),
              ),
              TextButton(
                onPressed: () => _store.setQuickSearch(''),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                child: const Text('Reset'),
              ),
            ],
          ),
        ),
      );

  Widget _syncWarningCard(String message) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: cOfflineBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: cOfflineBorder),
          ),
          child: Row(
            children: [
              const Icon(Icons.info_outline, size: 16, color: cOfflineFg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(message, style: const TextStyle(fontSize: 12, color: cOfflineFg)),
              ),
              TextButton(
                onPressed: _store.isSyncing ? null : _refresh,
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
      );

  Widget _periodDropdown() => Container(
        key: widget.tourKeys?.period,
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: cCard, borderRadius: BorderRadius.circular(8), border: Border.all(color: cLine)),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            value: _period,
            isDense: true,
            borderRadius: BorderRadius.circular(10),
            dropdownColor: cCard,
            icon: const Icon(Icons.keyboard_arrow_down, size: 18, color: cSub),
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: cText),
            items: [
              for (var i = 0; i < _periods.length; i++)
                DropdownMenuItem(
                  value: i,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(i == 3 ? Icons.all_inclusive : Icons.calendar_today_outlined, size: 13.5, color: cSub),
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

  /// Dense POS Data Table Panel (Desktop/Tablet) or Mobile Card List (< 768px)
  Widget _posDataPanel({
    required List<_Sec> allSecs,
    required _Sec activeSec,
    required bool isMobile,
    required bool isDesktopPos,
  }) {
    final pageSize = isDesktopPos ? 10 : 5;
    final total = activeSec.rows.length;
    final totalPages = total == 0 ? 1 : (total / pageSize).ceil();
    final page = (_page[activeSec.key] ?? 0).clamp(0, totalPages - 1);
    final startIdx = page * pageSize;
    final shown = activeSec.rows.skip(startIdx).take(pageSize).toList();

    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header with compact POS tab selector
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 14, 10),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(activeSec.icon, size: 18, color: activeSec.color),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        activeSec.table,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: headline(15.5),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: activeSec.tint,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: activeSec.color.withAlpha(55)),
                      ),
                      child: Text(
                        '$total baris',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: activeSec.color),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final sec in allSecs)
                      ChoiceChip(
                        label: Text('${sec.label} (${sec.rows.length})'),
                        selected: _activeTableTab == sec.key,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        selectedColor: sec.tint,
                        backgroundColor: cBg,
                        side: BorderSide(
                          color: _activeTableTab == sec.key ? sec.color.withAlpha(110) : cLine,
                        ),
                        labelStyle: TextStyle(
                          fontSize: 11.5,
                          fontWeight: _activeTableTab == sec.key ? FontWeight.w700 : FontWeight.w500,
                          color: _activeTableTab == sec.key ? sec.color : cSub,
                        ),
                        onSelected: (_) => setState(() => _activeTableTab = sec.key),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: cLine),

          // Body: Mobile cards (<768px) vs Dense POS DataTable (>=768px)
          if (shown.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              child: Center(
                child: Text('Belum ada transaksi sesuai filter aktif.', style: TextStyle(color: cSub, fontSize: 13)),
              ),
            )
          else if (isMobile)
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  for (var i = 0; i < shown.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    _mobileTransactionCard(shown[i]),
                  ],
                ],
              ),
            )
          else
            LayoutBuilder(
              builder: (context, c) => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: c.maxWidth),
                  child: DataTable(
                    showCheckboxColumn: false,
                    headingRowHeight: 34,
                    dataRowMinHeight: 38,
                    dataRowMaxHeight: 46,
                    columnSpacing: isDesktopPos ? 18 : 14,
                    horizontalMargin: 16,
                    headingRowColor: const WidgetStatePropertyAll(_cStrip),
                    headingTextStyle: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .7,
                      color: cText,
                    ),
                    dataTextStyle: const TextStyle(fontSize: 12.5, color: cText),
                    columns: [
                      const DataColumn(label: Text('JENIS')),
                      DataColumn(
                        label: Text(
                          activeSec.key == 'membership'
                              ? 'KATEGORI / MEMBER'
                              : activeSec.key == 'barang'
                                  ? 'PRODUK / KATEGORI'
                                  : 'KATEGORI / DETAIL',
                        ),
                      ),
                      if (activeSec.key == 'membership' || activeSec.key == 'all')
                        const DataColumn(label: Text('NO. KTP')),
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
                            if (activeSec.key == 'membership' || activeSec.key == 'all')
                              DataCell(
                                Text(
                                  '${e['member_ktp'] ?? '-'}'.isEmpty ? '-' : '${e['member_ktp'] ?? '-'}',
                                  style: const TextStyle(fontSize: 12, color: cSub, fontFeatures: [FontFeature.tabularFigures()]),
                                ),
                              ),
                            DataCell(
                              Text(
                                money(e['amount']),
                                style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
                              ),
                            ),
                            DataCell(
                              Text(
                                methodLabel[e['payment_method']] ?? '${e['payment_method']}',
                                style: const TextStyle(fontSize: 12, color: cSub),
                              ),
                            ),
                            DataCell(_inputTimeCell(e)),
                            DataCell(
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 220),
                                child: Text(
                                  '${e['description']}',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, color: cSub),
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),

          // Footer strip: breakdown + total + pagination
          Container(
            width: double.infinity,
            color: _cStrip,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (activeSec.breakdown.isNotEmpty) ...[
                  Wrap(
                    spacing: 20,
                    runSpacing: 4,
                    children: [
                      for (final item in activeSec.breakdown)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('${item.$1}: ', style: const TextStyle(fontSize: 11.5, color: cSub)),
                            Text(item.$2, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cText)),
                          ],
                        ),
                    ],
                  ),
                  const Divider(height: 12, color: cLine),
                ],
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${activeSec.foot.toUpperCase()}: ',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .5, color: cSub),
                        ),
                        Text(activeSec.footValue, style: headline(15).copyWith(color: activeSec.color)),
                      ],
                    ),
                    if (total > pageSize)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${startIdx + 1}–${startIdx + shown.length} dari $total',
                            style: const TextStyle(fontSize: 11, color: cSub),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: 'Halaman sebelumnya',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                            icon: const Icon(Icons.chevron_left, size: 18),
                            onPressed: page > 0 ? () => setState(() => _page[activeSec.key] = page - 1) : null,
                          ),
                          Text(
                            '${page + 1}/$totalPages',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cText),
                          ),
                          IconButton(
                            tooltip: 'Halaman berikutnya',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                            icon: const Icon(Icons.chevron_right, size: 18),
                            onPressed: page < totalPages - 1 ? () => setState(() => _page[activeSec.key] = page + 1) : null,
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Mobile-friendly transaction card (used exclusively for viewport < 768px).
  Widget _mobileTransactionCard(Map<String, dynamic> e) {
    final isIncome = e['direction'] == 'income';
    final catName = '${(e['category'] as Map?)?['name'] ?? '-'}';
    final memberType = '${e['member_type'] ?? ''}'.trim();
    final itemText = entryItemSummary(e);
    final method = methodLabel[e['payment_method']] ?? '${e['payment_method']}';

    return InkWell(
      onTap: () => showEntryDetailDialog(context, e),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: cLine),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: isIncome ? const Color(0xFFE3EDE5) : const Color(0xFFF6E3DF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                isIncome ? Icons.south_west : Icons.north_east,
                size: 16,
                color: isIncome ? cPrimary : cExpense,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          itemText.isNotEmpty ? itemText : catName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: cText),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        money(e['amount']),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: isIncome ? cPrimary : cExpense,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${e['description']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: cSub),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      if (memberType.isNotEmpty)
                        Text(memberType, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cPrimary)),
                      Text(method, style: const TextStyle(fontSize: 11, color: cSub)),
                      Text('• ${shortDateTime(entryCreatedAt(e))}', style: const TextStyle(fontSize: 11, color: cSub)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chart({required bool isDesktopPos}) {
    final bk = _buckets(_range);
    final lama = _series('member_lama', bk.edges);
    final baru = _series('member_baru', bk.edges);
    final barang = _series('barang', bk.edges);

    final allSeries = [
      (key: 'member_lama', label: 'Member Lama', color: cPrimary, values: lama),
      (key: 'member_baru', label: 'Member Baru', color: _cNewMember, values: baru),
      (key: 'barang', label: 'Barang & Suplemen', color: cTertiary, values: barang),
    ];
    final activeLines = [
      for (final s in allSeries)
        if (_activeSeries.contains(s.key)) (values: s.values, color: s.color),
    ];

    final n = bk.labels.length;
    final tot = List<double>.generate(
      n,
      (i) => activeLines.fold<double>(0, (sum, line) => sum + line.values[i]),
    );

    double? growth(List<double> v) {
      final p = v.length > 1 ? v[v.length - 2] : 0.0;
      return p == 0 ? null : (v.last - p) / p * 100;
    }

    String pct(double? v) => v == null ? '–' : '${v >= 0 ? '+' : ''}${v.toStringAsFixed(1)}%';
    final g = growth(tot), up = (g ?? 0) >= 0;
    final maxPoint = tot.isEmpty ? 0 : tot.reduce(math.max).round();
    final sumLama = lama.fold<double>(0, (s, v) => s + v).round();
    final sumBaru = baru.fold<double>(0, (s, v) => s + v).round();
    final sumBarang = barang.fold<double>(0, (s, v) => s + v).round();

    final stats = [
      ('Tertinggi (garis aktif)', money(maxPoint), cText),
      ('Total Member Lama', money(sumLama), cPrimary),
      ('Total Member Baru', money(sumBaru), _cNewMember),
      ('Total Barang & Suplemen', money(sumBarang), cTertiary),
    ];
    final rangeText = _range == 3 && _customRange != null
        ? '${shortDate(_customRange!.start.toIso8601String())} – ${shortDate(_customRange!.end.toIso8601String())} / per hari'
        : _rangeSub[_range];

    return _card(
      Padding(
        padding: EdgeInsets.all(isDesktopPos ? 16 : 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text('Grafik Pertumbuhan Pendapatan', style: headline(16)),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: up ? const Color(0xFFE3EDE5) : const Color(0xFFF6E3DF),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(up ? Icons.trending_up : Icons.trending_down, size: 13, color: up ? cPrimary : cExpense),
                              const SizedBox(width: 4),
                              Text(
                                '${pct(g)} vs kemarin',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: up ? cPrimary : cExpense),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text('Tren $rangeText • klik label untuk toggle garis', style: const TextStyle(fontSize: 11.5, color: cSub)),
                  ],
                ),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in allSeries) _seriesToggle(s.key, s.color, s.label),
                    _rangeSelector(),
                  ],
                ),
              ],
            ),
            const Divider(height: 20, color: cLine),
            LayoutBuilder(
              builder: (context, c) => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: math.max(math.max(600.0, bk.labels.length * 18.0), c.maxWidth),
                  height: isDesktopPos ? 220 : 240,
                  child: CustomPaint(painter: _ChartPainter(activeLines, bk.labels, _target)),
                ),
              ),
            ),
            const Divider(height: 20, color: cLine),
            LayoutBuilder(
              builder: (context, c) {
                final cols = c.maxWidth >= 600 ? 4 : 2;
                final w = (c.maxWidth - 10 * (cols - 1)) / cols;
                return Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    for (final s in stats)
                      SizedBox(
                        width: w,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: cBg,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: cLine),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(s.$1, style: const TextStyle(fontSize: 11, color: cSub)),
                              const SizedBox(height: 2),
                              Text(s.$2, style: headline(14).copyWith(color: s.$3)),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _seriesToggle(String key, Color color, String label) {
    final active = _activeSeries.contains(key);
    return InkWell(
      borderRadius: BorderRadius.circular(kButtonRadius),
      onTap: () => setState(() {
        if (active) {
          _activeSeries.remove(key);
        } else {
          _activeSeries.add(key);
        }
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: active ? color.withAlpha(24) : cBg,
          borderRadius: BorderRadius.circular(kButtonRadius),
          border: Border.all(color: active ? color.withAlpha(110) : cLine),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(radius: 4.5, backgroundColor: active ? color : cSub.withAlpha(90)),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                color: active ? cText : cSub.withAlpha(150),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _rangeSelector() => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: cBg, borderRadius: BorderRadius.circular(8), border: Border.all(color: cLine)),
        child: Wrap(
          spacing: 2,
          runSpacing: 2,
          children: [
            for (var i = 0; i < _ranges.length; i++)
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: i == 3 ? _pickCustomRange : () => setState(() => _range = i),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: _range == i ? _cStrip : null, borderRadius: BorderRadius.circular(6)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (i == 3) ...[
                        Icon(Icons.date_range_outlined, size: 12, color: _range == i ? cText : cSub),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        _ranges[i],
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: _range == i ? FontWeight.w700 : FontWeight.w400,
                          color: _range == i ? cText : cSub,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _categoryCell(Map<String, dynamic> e) {
    final catName = '${(e['category'] as Map?)?['name'] ?? ''}';
    final itemText = entryItemSummary(e);
    final memberType = '${e['member_type'] ?? ''}'.trim();
    if (itemText.isNotEmpty) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(itemText, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: cText)),
          Text(catName, style: const TextStyle(fontSize: 10.5, color: cSub)),
        ],
      );
    }
    if (memberType.isNotEmpty) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(catName, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: cText)),
          Text(memberType, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: cPrimary)),
        ],
      );
    }
    return Text(catName, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500));
  }

  Widget _inputTimeCell(Map<String, dynamic> e) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.schedule, size: 13, color: cPrimary),
          const SizedBox(width: 4),
          Text(
            shortDateTime(entryCreatedAt(e)),
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: cText),
          ),
        ],
      );

  Widget _jenis(bool income) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: income ? const Color(0xFFE3EDE5) : const Color(0xFFF6E3DF),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          income ? 'Pemasukan' : 'Pengeluaran',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: income ? cPrimary : cExpense),
        ),
      );
}

class _ChartPainter extends CustomPainter {
  final List<({List<double> values, Color color})> series;
  final List<String> labels;
  final double target;
  const _ChartPainter(this.series, this.labels, this.target);

  TextPainter _tp(String s, {double fontSize = 10}) =>
      TextPainter(text: TextSpan(text: s, style: TextStyle(fontSize: fontSize, color: cSub)), textDirection: TextDirection.ltr)
        ..layout();

  void _paintText(Canvas c, TextPainter tp, Offset o, {bool right = false, bool center = false}) {
    tp.paint(c, Offset(o.dx - (right ? tp.width : center ? tp.width / 2 : 0), o.dy - tp.height / 2));
  }

  @override
  void paint(Canvas c, Size size) {
    var rawMax = target;
    for (final s in series) {
      for (final v in s.values) {
        if (v > rawMax) rawMax = v;
      }
    }
    final stepY = rawMax > 1500000 ? 1000000.0 : 100000.0;
    final ticks = rawMax <= 0 ? 5 : math.max(1, (rawMax / stepY).ceil());
    final mx = ticks * stepY;

    final yLabels = [for (var i = 0; i <= ticks; i++) _tp(money((i * stepY).round()), fontSize: 10)];
    final maxYWidth = yLabels.fold<double>(0, (m, tp) => math.max(m, tp.width));

    final l = maxYWidth + 12.0;
    const r = 12.0, t = 10.0, bt = 24.0;
    final w = size.width - l - r, h = size.height - t - bt, n = labels.length;
    final slot = w / math.max(1, n);
    double x(int i) => l + (i + 0.5) * slot;
    double y(double v) => t + h * (1 - (v / mx).clamp(0.0, 1.0));

    final grid = Paint()
      ..color = cLine
      ..strokeWidth = 1;
    final labelStepY = ticks > 16 ? (ticks / 12).ceil() : 1;
    for (var i = 0; i <= ticks; i++) {
      final yy = t + h * (1 - i / ticks);
      c.drawLine(Offset(l, yy), Offset(l + w, yy), grid);
      if (i % labelStepY == 0 || i == ticks) {
        _paintText(c, yLabels[i], Offset(l - 8, yy), right: true);
      }
    }

    if (target > 0) {
      final tp = Paint()
        ..color = cExpense.withAlpha(150)
        ..strokeWidth = 1.5;
      for (var dx = l; dx < l + w; dx += 9) {
        c.drawLine(Offset(dx, y(target)), Offset(math.min(dx + 5, l + w), y(target)), tp);
      }
    }

    final haloPaint = Paint()
      ..color = cCard
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;

    for (final s in series) {
      if (s.values.isEmpty) continue;
      final linePaint = Paint()
        ..color = s.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final dotPaint = Paint()
        ..color = s.color
        ..style = PaintingStyle.fill;

      final path = Path();
      final points = <Offset>[];
      for (var i = 0; i < s.values.length && i < n; i++) {
        final pt = Offset(x(i), y(s.values[i]));
        points.add(pt);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      if (points.length > 1) {
        c.drawPath(path, linePaint);
      }
      for (final pt in points) {
        c.drawCircle(pt, 3.4, dotPaint);
        c.drawCircle(pt, 3.4, haloPaint);
      }
    }

    final maxLabels = math.max(2, (w / 75).floor());
    final stepX = math.max(1, (n / maxLabels).ceil());
    for (var i = 0; i < n; i += stepX) {
      _paintText(c, _tp(labels[i], fontSize: 10.5), Offset(x(i), size.height - 9), center: true);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter o) => true;
}