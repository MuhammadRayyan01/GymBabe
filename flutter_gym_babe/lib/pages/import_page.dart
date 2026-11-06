import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/excel_import.dart';

// Palet warna dari DESIGN.md (Terra - Rooted Warmth)
const cPrimary = Color(0xFF4A7C59);
const cText = Color(0xFF2E3230);
const cSub = Color(0xFF4A4E4A);
const cSoft = Color(0xFFF0ECE4);
const cInput = Color(0xFFF5F1EA);
const cTert = Color(0xFF705C30);
const cFocus = Color(0x664A7C59);

// Nilai awal form (contoh dari desain)
const sample = {
  'sku': 'SUP-001',
  'nama': 'Whey Protein Isolate 2lbs',
  'modal': '170000',
  'jual': '250000',
  'stok': '12 Botol',
  'rak': 'Rak Suplemen A-02',
  'catatan': 'Distributor Resmi NutriCore, Exp 11/2026',
};

// Kata kunci nama kolom (header) Excel untuk tiap isian form
const alias = {
  'sku': ['sku', 'kode'],
  'nama': ['nama', 'barang'],
  'modal': ['modal', 'beli'],
  'jual': ['jual', 'tarif'],
  'stok': ['stok', 'jumlah'],
  'rak': ['lokasi', 'rak', 'locker'],
  'catatan': ['catatan', 'batch'],
};

class ImportPage extends StatefulWidget {
  const ImportPage({super.key});
  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  final c = {for (final e in sample.entries) e.key: TextEditingController(text: e.value)};
  final sc = ScrollController();
  List<List<String>> data = [];
  String? error;
  String kategori = 'barang'; // 'barang' atau 'membership'
  bool loading = false;
  late bool web; // true = tampilan web (UI 1), false = tampilan mobile (UI 2)

  @override
  void initState() {
    super.initState();
    _loadDraft();
  }

  @override
  void dispose() {
    for (final x in c.values) {
      x.dispose();
    }
    sc.dispose();
    super.dispose();
  }

  // ===== Util =====
  int _n(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  String _rp(int n) {
    final s = n.abs().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
    return '${n < 0 ? '-' : ''}Rp $s';
  }

  void _msg(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating));
    }
  }

  // ===== Penyimpanan lokal (shared_preferences: Android, iOS, dan web) =====
  Future<SharedPreferences> get _sp => SharedPreferences.getInstance();

  Future<List<Map<String, dynamic>>> _load() async {
    final l = (await _sp).getStringList('entries') ?? <String>[];
    return [for (final s in l) jsonDecode(s) as Map<String, dynamic>];
  }

  Future<void> _store(List<Map<String, dynamic>> l) async {
    final p = await _sp;
    await p.setStringList('entries', [for (final e in l) jsonEncode(e)]);
  }

  // Simpan; jika SKU sudah ada maka data lama diperbarui
  Future<void> _upsert(List<Map<String, dynamic>> es) async {
    final l = await _load();
    for (final e in es) {
      l.removeWhere((x) => x['sku'] == e['sku']);
      l.add(e);
    }
    await _store(l);
  }

  // ===== Fungsi form =====
  // Isi semua controller dari map (dipakai draf, riwayat, dan baris Excel)
  void _apply(Map<String, dynamic> m) => setState(() {
        for (final k in c.keys) {
          c[k]!.text = '${m[k] ?? ''}';
        }
        kategori = '${m['kategori'] ?? 'barang'}';
      });

  Future<void> _loadDraft() async {
    final d = (await _sp).getString('draft');
    if (d != null && mounted) _apply(jsonDecode(d) as Map<String, dynamic>);
  }

  Future<void> _draft() async {
    final m = {for (final k in c.keys) k: c[k]!.text, 'kategori': kategori};
    await (await _sp).setString('draft', jsonEncode(m));
    _msg('Draf tersimpan');
  }

  Future<void> _reset() async {
    await (await _sp).remove('draft');
    _apply({});
  }

  Map<String, dynamic> _mk(Map<String, String> m) => {
        'kategori': kategori,
        'sku': m['sku']!.trim(),
        'nama': m['nama']!.trim(),
        'modal': _n(m['modal']!),
        'jual': _n(m['jual']!),
        'stok': m['stok']!.trim(),
        'rak': m['rak']!.trim(),
        'catatan': m['catatan']!.trim(),
        'waktu': DateTime.now().toIso8601String(),
      };

  String? _check(Map<String, dynamic> e) {
    if (e['sku'] == '') return 'Kode SKU wajib diisi';
    if (e['nama'] == '') return 'Nama barang wajib diisi';
    if (e['jual'] == 0) return 'Harga jual harus lebih dari 0';
    if (_n('${e['stok']}') == 0) return 'Jumlah stok harus lebih dari 0';
    return null;
  }

  Future<void> _save() async {
    final e = _mk({for (final k in c.keys) k: c[k]!.text});
    final err = _check(e);
    if (err != null) {
      _msg(err);
      return;
    }
    await _upsert([e]);
    await (await _sp).remove('draft');
    _apply({});
    _msg('"${e['nama']}" tersimpan ke Pembukuan & Katalog');
  }

  // ===== Fungsi Excel =====
  Future<void> _import() async {
    setState(() => loading = true);
    try {
      final b = await pickExcel();
      if (b != null) {
        validate(b);
        data = await compute(parse, b);
        error = null;
      }
    } catch (e) {
      error = e.toString();
    }
    if (mounted) setState(() => loading = false);
  }

  // Ambil isi sel baris Excel untuk isian k, dicocokkan lewat nama header
  String _cell(List<String> r, String k) {
    for (final a in alias[k]!) {
      final i = data.first.indexWhere((h) => h.toLowerCase().contains(a));
      if (i >= 0) return i < r.length ? r[i] : '';
    }
    return '';
  }

  void _fillRow(List<String> r) {
    _apply({'kategori': kategori, for (final k in alias.keys) k: _cell(r, k)});
    if (sc.hasClients) {
      sc.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
  }

  Future<void> _saveAll() async {
    final es = [for (final r in data.skip(1)) _mk({for (final k in alias.keys) k: _cell(r, k)})];
    final ok = es.where((e) => _check(e) == null).toList();
    if (ok.isEmpty) {
      _msg('Tidak ada baris valid. Header harus berisi: SKU, Nama, Harga Modal, Harga Jual, Stok');
      return;
    }
    await _upsert(ok);
    _msg('${ok.length} baris disimpan, ${es.length - ok.length} dilewati');
  }

  // ===== Riwayat entri (bottom sheet) =====
  Future<void> _history() async {
    final list = await _load();
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFFAF6F0),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, rs) => SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.7,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Riwayat Entri (${list.length})', style: _t(18, w: FontWeight.w700, h: true)),
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? Center(child: Text('Belum ada entri', style: _t(13, w: FontWeight.w400, c: cSub)))
                  : ListView(children: [
                      for (final e in list.reversed)
                        ListTile(
                          title: Text('${e['nama']}', style: _t(14)),
                          subtitle: Text(
                            '${e['sku']}  |  ${e['stok']}  |  ${_rp(e['jual'] as int)}  |  margin ${_rp((e['jual'] as int) - (e['modal'] as int))}',
                            style: _t(12, w: FontWeight.w400, c: cSub),
                          ),
                          onTap: () {
                            _apply(e);
                            Navigator.pop(ctx);
                          },
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: cSub),
                            onPressed: () async {
                              list.removeWhere((x) => x['sku'] == e['sku']);
                              await _store(list);
                              rs(() {});
                            },
                          ),
                        ),
                    ]),
            ),
          ]),
        ),
      ),
    );
  }

  // ===== Helper gaya =====
  TextStyle _t(double s, {FontWeight w = FontWeight.w600, Color c = cText, bool h = false}) {
    if (!web) return TextStyle(fontSize: s, fontWeight: w, color: c);
    return h
        ? GoogleFonts.literata(fontSize: s, fontWeight: w, color: c)
        : GoogleFonts.nunitoSans(fontSize: s, fontWeight: w, color: c);
  }

  Widget _lbl(String s) => Text(web ? s.toUpperCase() : s,
      style: _t(11, w: web ? FontWeight.w800 : FontWeight.w600, c: web ? cSub : cText)
          .copyWith(letterSpacing: web ? 0.8 : 0));

  Widget _card(Widget child) => Container(
        width: double.infinity,
        padding: EdgeInsets.all(web ? 32 : 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(web ? 24 : 16),
          boxShadow: const [BoxShadow(color: Color(0x0F2E3230), blurRadius: 20, offset: Offset(0, 4))],
        ),
        child: child,
      );

  Widget _field(String label, String k,
      {String? pre, String? suf, Widget? icon, int lines = 1, bool num = false}) {
    final b = OutlineInputBorder(
        borderRadius: BorderRadius.circular(web ? 16 : 12), borderSide: BorderSide.none);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _lbl(label),
      const SizedBox(height: 6),
      TextFormField(
        controller: c[k],
        maxLines: lines,
        keyboardType: num ? TextInputType.number : null,
        inputFormatters: num ? [FilteringTextInputFormatter.digitsOnly] : null,
        style: _t(web ? 14 : 12),
        decoration: InputDecoration(
          filled: true,
          fillColor: web ? cInput : const Color(0xFFF3F1EA),
          prefixText: pre,
          suffixText: suf,
          suffixIcon: icon,
          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: web ? 16 : 12),
          border: b,
          enabledBorder: b,
          focusedBorder: b.copyWith(borderSide: const BorderSide(color: cFocus, width: 2)),
        ),
      ),
    ]);
  }

  Widget _two(Widget a, Widget b, {int f = 1, int g = 1}) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: f, child: a),
          SizedBox(width: web ? 20 : 10),
          Expanded(flex: g, child: b),
        ],
      );

  Widget _btn(String t, IconData i, bool main, VoidCallback onTap) => FilledButton.icon(
        onPressed: onTap,
        icon: Icon(i, size: 18),
        label: Text(t, style: _t(web ? 13 : 12, w: FontWeight.w700, c: main ? Colors.white : cSub)),
        style: FilledButton.styleFrom(
          backgroundColor: main ? cPrimary : (web ? const Color(0xFFF0E8DB) : const Color(0xFFF5F5F4)),
          foregroundColor: main ? Colors.white : cSub,
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: main ? 18 : 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );

  Widget _cat(String title, String sub, String key) {
    final on = kategori == key;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => kategori = key),
        child: Container(
          padding: EdgeInsets.all(web ? 16 : 10),
          decoration: BoxDecoration(
            color: on ? (web ? const Color(0xFFE3EDE5) : const Color(0xFFEDF3EE)) : (web ? cSoft : const Color(0xFFFAFAF9)),
            borderRadius: BorderRadius.circular(web ? 16 : 12),
            border: web ? null : Border.all(color: on ? cPrimary : const Color(0xFFE7E3D8)),
          ),
          child: Row(children: [
            Icon(
              web ? (on ? Icons.check_circle : Icons.circle) : (on ? Icons.radio_button_checked : Icons.radio_button_unchecked),
              size: web ? 22 : 18,
              color: on ? cPrimary : Colors.black12,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: _t(web ? 14 : 12, w: on ? FontWeight.w700 : FontWeight.w600)),
                if (web) Text(sub, style: _t(12, w: FontWeight.w400, c: cSub)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  // Banner margin: otomatis berubah saat harga modal, harga jual, atau stok diubah
  Widget _margin() => ListenableBuilder(
        listenable: Listenable.merge([c['modal']!, c['jual']!, c['stok']!]),
        builder: (_, _) {
          final jual = _n(c['jual']!.text);
          final m = jual - _n(c['modal']!.text);
          final pct = jual > 0 ? m / jual * 100 : 0.0;
          final ok = m >= 0;
          final sign = ok ? '+' : '';
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: ok ? const Color(0xFFEAF3EC) : const Color(0xFFFFDAD8),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(children: [
              Icon(ok ? Icons.trending_up : Icons.trending_down, size: 18, color: ok ? cPrimary : const Color(0xFFB83230)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Margin $sign${_rp(m)} / unit  |  ${pct.toStringAsFixed(1)}%  |  Nilai stok ${_rp(jual * _n(c['stok']!.text))}',
                  style: _t(12, c: ok ? const Color(0xFF2A6038) : const Color(0xFF690005)),
                ),
              ),
            ]),
          );
        },
      );

  // ===== Bagian form =====
  Widget _cardHead() {
    final icon = Container(
      width: web ? 44 : 32,
      height: web ? 44 : 32,
      decoration: BoxDecoration(
        color: web ? const Color(0xFFC8E8D0) : const Color(0xFFEAF3EC),
        borderRadius: BorderRadius.circular(web ? 12 : 8),
      ),
      child: Icon(web ? Icons.inventory_2_outlined : Icons.description_outlined,
          size: web ? 22 : 16, color: web ? const Color(0xFF2A6038) : cPrimary),
    );
    final title = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Detail Entri Pembukuan & Katalog', style: _t(web ? 20 : 15, w: FontWeight.w700, h: true)),
      Text('Sinkronisasi stok fisik dan marjin laba bersih',
          style: _t(web ? 13 : 11, w: FontWeight.w400, c: cSub)),
    ]);
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: cSoft, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const CircleAvatar(radius: 4, backgroundColor: cPrimary),
        const SizedBox(width: 8),
        Text('Mode Input Aktif', style: _t(12, w: FontWeight.w600, c: cSub)),
      ]),
    );
    return web
        ? Row(children: [icon, const SizedBox(width: 14), Expanded(child: title), badge])
        : Row(children: [Expanded(child: title), const SizedBox(width: 8), icon]);
  }

  Widget _importBox() => Container(
        padding: EdgeInsets.all(web ? 20 : 12),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF5F0),
          borderRadius: BorderRadius.circular(web ? 16 : 12),
          border: Border.all(color: const Color(0xFFC4DAC9)),
        ),
        child: Row(children: [
          const Icon(Icons.upload_file, color: cPrimary, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Impor Data dari Excel', style: _t(web ? 14 : 12, w: FontWeight.w700)),
              Text('Format .xlsx, maks 5 MB. Header: SKU, Nama, Harga Modal, Harga Jual, Stok, Lokasi, Catatan',
                  style: _t(web ? 12 : 10, w: FontWeight.w400, c: cSub)),
            ]),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: loading ? null : _import,
            icon: loading
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.table_view, size: 18),
            label: Text('Pilih Excel', style: _t(web ? 13 : 11, w: FontWeight.w700, c: Colors.white)),
            style: FilledButton.styleFrom(
              backgroundColor: cPrimary,
              padding: EdgeInsets.symmetric(horizontal: web ? 20 : 12, vertical: web ? 16 : 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ]),
      );

  Widget _err() => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFFFFDAD8), borderRadius: BorderRadius.circular(12)),
          child: Text(error!, style: _t(12, c: const Color(0xFF690005))),
        ),
      );

  Widget _form() {
    final gap = SizedBox(height: web ? 24 : 14);
    final sku = _field('Kode SKU / Barcode Produk', 'sku',
        icon: IconButton(onPressed: () {}, icon: const Icon(Icons.qr_code_scanner, size: 20, color: cSub)));
    final name = _field('Nama Barang / Suplemen', 'nama');
    final modal = _field('Harga Modal (Rp)', 'modal', pre: 'Rp   ', num: true);
    final jual = _field('Harga Jual / Tarif (Rp)', 'jual', pre: 'Rp   ', num: true);
    final stok = _field('Jumlah Unit / Stok', 'stok', suf: web ? 'Satuan Unit' : null);
    final rak = _field('Lokasi Rak / Locker', 'rak',
        icon: web ? const Icon(Icons.shelves, size: 18, color: cSub) : null);
    final note = _field('Catatan Transaksi & Batch', 'catatan', lines: 2);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _cardHead(),
      if (web) const Divider(height: 32, color: cSoft) else const SizedBox(height: 16),
      _importBox(),
      error == null ? const SizedBox.shrink() : _err(),
      gap,
      _lbl('Kategori Entri'),
      const SizedBox(height: 8),
      Row(children: [
        _cat('Barang & Suplemen', 'Produk fisik, shaker & nutrisi', 'barang'),
        SizedBox(width: web ? 16 : 10),
        _cat('Paket Membership', 'Langganan, pass harian & PT', 'membership'),
      ]),
      gap,
      if (web) _two(sku, name, f: 5, g: 7) else ...[sku, gap, name],
      gap,
      _two(modal, jual),
      SizedBox(height: web ? 16 : 10),
      _margin(),
      gap,
      _two(stok, rak),
      gap,
      note,
      if (web) ...[
        const Divider(height: 48, color: cSoft),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 12,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              _btn('Reset Form', Icons.refresh, false, _reset),
              const SizedBox(width: 8),
              _btn('Simpan Draf', Icons.save_as, false, _draft),
            ]),
            _btn('+ Simpan ke Pembukuan & Katalog', Icons.add_circle_outline, true, _save),
          ],
        ),
      ] else ...[
        const SizedBox(height: 16),
        SizedBox(width: double.infinity, child: _btn('+ Simpan ke Pembukuan & Katalog', Icons.check_circle_outline, true, _save)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _btn('Reset Form', Icons.refresh, false, _reset)),
          const SizedBox(width: 8),
          Expanded(child: _btn('Simpan Draf', Icons.save_as, false, _draft)),
        ]),
      ],
    ]);
  }

  // ===== Pratinjau data hasil import (maks 50 baris agar ringan) =====
  Widget _preview() {
    final head = data.first;
    final rows = data.skip(1).take(50).toList();
    final total = data.length - 1;
    return _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Pratinjau Data Excel', style: _t(web ? 20 : 15, w: FontWeight.w700, h: true)),
            Text('Ketuk satu baris untuk mengisi form di atas',
                style: _t(web ? 13 : 11, w: FontWeight.w400, c: cSub)),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: cSoft, borderRadius: BorderRadius.circular(20)),
          child: Text('$total baris', style: _t(12, c: cSub)),
        ),
      ]),
      const SizedBox(height: 16),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          showCheckboxColumn: false,
          headingRowColor: const WidgetStatePropertyAll(cSoft),
          headingTextStyle: _t(12, w: FontWeight.w700),
          dataTextStyle: _t(12, w: FontWeight.w500),
          columns: [for (final h in head) DataColumn(label: Text(h))],
          rows: [
            for (final r in rows)
              DataRow(
                onSelectChanged: (_) => _fillRow(r),
                cells: [for (var i = 0; i < head.length; i++) DataCell(Text(i < r.length ? r[i] : ''))],
              ),
          ],
        ),
      ),
      if (total > 50)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text('Menampilkan 50 dari $total baris (Simpan Semua tetap menyimpan seluruh baris)',
              style: _t(12, w: FontWeight.w400, c: cSub)),
        ),
      const SizedBox(height: 16),
      Align(
        alignment: web ? Alignment.centerRight : Alignment.center,
        child: SizedBox(
          width: web ? null : double.infinity,
          child: _btn('Simpan Semua ke Katalog', Icons.playlist_add_check, true, _saveAll),
        ),
      ),
    ]));
  }

  bool get _hasData => data.isNotEmpty && data.first.isNotEmpty;

  // ===== Tampilan WEB (UI 1) =====
  Widget _nav(IconData i, String t, bool on) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
            color: on ? const Color(0xFF78A886) : null, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Icon(i, size: 20, color: on ? const Color(0xFFD8F0DE) : cSub),
          const SizedBox(width: 12),
          Text(t, style: _t(14, w: on ? FontWeight.w700 : FontWeight.w500, c: on ? const Color(0xFFD8F0DE) : cSub)),
        ]),
      );

  Widget _avatar(double r) =>
      CircleAvatar(radius: r, backgroundColor: cPrimary, child: Icon(Icons.person_outline, size: r + 2, color: Colors.white));

  Widget _sidebar() => Container(
        width: 256,
        color: cInput,
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: cPrimary, borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.fitness_center, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Terra Gym', style: _t(16, h: true)),
              Text('Management', style: _t(12, w: FontWeight.w400, c: cSub)),
            ]),
          ]),
          const SizedBox(height: 32),
          _nav(Icons.grid_view, 'Dashboard & Katalog', false),
          _nav(Icons.add_circle_outline, 'Input Data', true),
          _nav(Icons.settings_outlined, 'Pengaturan', false),
          const Spacer(),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: cSoft, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              _avatar(16),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Babe Admin', style: _t(12)),
                Text('Owner', style: _t(11, w: FontWeight.w400, c: cSub)),
              ]),
            ]),
          ),
        ]),
      );

  Widget _topbar() => Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 32),
        decoration: const BoxDecoration(
          color: Color(0xFFFAF6F0),
          boxShadow: [BoxShadow(color: Color(0x0A000000), blurRadius: 8, offset: Offset(0, 1))],
        ),
        child: Row(children: [
          Expanded(child: Text('Gym Management & Katalog', style: _t(18, h: true))),
          Text.rich(TextSpan(text: 'Selamat datang, ', children: [
            TextSpan(text: 'babe', style: _t(14, c: cText)),
          ]), style: _t(14, w: FontWeight.w400, c: cSub)),
          const SizedBox(width: 12),
          Stack(children: [
            IconButton(onPressed: () {}, icon: const Icon(Icons.notifications_none, color: cSub)),
            const Positioned(top: 10, right: 10, child: CircleAvatar(radius: 4, backgroundColor: cTert)),
          ]),
          const SizedBox(width: 12),
          _avatar(16),
        ]),
      );

  Widget _web() => Scaffold(
        backgroundColor: const Color(0xFFFAF6F0),
        body: Row(children: [
          _sidebar(),
          Expanded(
            child: Column(children: [
              _topbar(),
              Expanded(
                child: SingleChildScrollView(
                  controller: sc,
                  padding: const EdgeInsets.all(32),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
                            Text('MODUL INVENTARIS & PENJUALAN',
                                style: _t(12, w: FontWeight.w800, c: cPrimary).copyWith(letterSpacing: 1.5)),
                            const CircleAvatar(radius: 3, backgroundColor: cTert),
                            Text('Buku Kas Harian', style: _t(12, w: FontWeight.w500, c: cSub)),
                          ]),
                          const SizedBox(height: 4),
                          Text('Input & Scan', style: _t(36, w: FontWeight.w700, h: true)),
                          const SizedBox(height: 4),
                          Text.rich(
                            TextSpan(text: 'Selamat datang, ', children: [
                              TextSpan(text: 'babe', style: _t(14, c: cPrimary)),
                              const TextSpan(text: '. Catat aset masuk dan validasi kalkulasi laba riil.'),
                            ]),
                            style: _t(14, w: FontWeight.w400, c: cSub),
                          ),
                        ]),
                      ),
                      const SizedBox(width: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(color: cSoft, borderRadius: BorderRadius.circular(12)),
                        child: Row(children: [
                          const Icon(Icons.verified_outlined, size: 18, color: cPrimary),
                          const SizedBox(width: 8),
                          Text('Stok Terhubung Sistem', style: _t(12, c: cSub)),
                        ]),
                      ),
                      const SizedBox(width: 12),
                      _btn('Riwayat Entri', Icons.history, false, _history),
                    ]),
                    const SizedBox(height: 32),
                    _card(_form()),
                    if (_hasData) ...[const SizedBox(height: 32), _preview()],
                  ]),
                ),
              ),
            ]),
          ),
        ]),
      );

  // ===== Tampilan MOBILE (UI 2) =====
  Widget _tab(IconData i, String t, bool on) {
    final col = on ? cPrimary : const Color(0xFF78716C);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(i, size: 22, color: col),
      const SizedBox(height: 2),
      Text(t, style: _t(10, w: on ? FontWeight.w700 : FontWeight.w500, c: col)),
    ]);
  }

  Widget _mobile() => Scaffold(
        backgroundColor: const Color(0xFFF8F7F2),
        body: SafeArea(
          child: SingleChildScrollView(
            controller: sc,
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Input & Scan', style: _t(20, w: FontWeight.w700)),
                    Text('Selamat datang, babe', style: _t(12, w: FontWeight.w500, c: const Color(0xFF78716C))),
                  ]),
                ),
                IconButton(onPressed: _history, icon: const Icon(Icons.history, color: cSub)),
                IconButton(onPressed: () {}, icon: const Icon(Icons.notifications_none, color: cSub)),
                const SizedBox(width: 4),
                _avatar(16),
              ]),
              const SizedBox(height: 16),
              _card(_form()),
              if (_hasData) ...[const SizedBox(height: 16), _preview()],
            ]),
          ),
        ),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFE7E5E4)))),
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: SafeArea(
            top: false,
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              _tab(Icons.grid_view, 'Dashboard & Katalog', false),
              _tab(Icons.qr_code_scanner, 'Input Data', true),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, cs) {
        web = cs.maxWidth >= 900; // lebar >= 900 = web, selain itu = mobile
        return web ? _web() : _mobile();
      });
}