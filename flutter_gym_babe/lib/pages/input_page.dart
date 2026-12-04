import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/local_store.dart';
import '../theme.dart';
import '../widgets/entry_detail_dialog.dart';
import '../widgets/product_tour.dart';

bool _skipInputConfirmForSession = false;

class _CategoryDraft {
  final amount = TextEditingController();
  final description = TextEditingController();
  final itemName = TextEditingController();
  final unitPrice = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final memberKtp = TextEditingController();
  String paymentMethod = 'cash';
  String memberType = 'Member Baru';
  bool memberTypeManualOverride = false;
  bool? ktpMatched;
  DateTime occurredAt = DateTime.now();

  void clear() {
    amount.clear();
    description.clear();
    itemName.clear();
    unitPrice.clear();
    quantity.text = '1';
    memberKtp.clear();
    memberType = 'Member Baru';
    memberTypeManualOverride = false;
    ktpMatched = null;
    occurredAt = DateTime.now();
  }

  void dispose() {
    amount.dispose();
    description.dispose();
    itemName.dispose();
    unitPrice.dispose();
    quantity.dispose();
    memberKtp.dispose();
  }
}

class InputPage extends StatefulWidget {
  final TourKeys? tourKeys;
  const InputPage({super.key, this.tourKeys});

  @override
  State<InputPage> createState() => _InputPageState();
}

class _InputPageState extends State<InputPage> {
  final Map<int, GlobalKey<FormState>> _formKeys = {};
  final _fallbackFormKey = GlobalKey<FormState>();
  final Map<int, _CategoryDraft> _drafts = {};
  final _fallbackDraft = _CategoryDraft();

  String _direction = 'income';
  int? _categoryId;
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _entries = [];
  Set<String> _knownMemberKtps = {};
  Map<String, dynamic>? _summary;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    for (final draft in _drafts.values) {
      draft.dispose();
    }
    _fallbackDraft.dispose();
    super.dispose();
  }

  GlobalKey<FormState> get _activeFormKey {
    final id = _categoryId;
    if (id == null) return _fallbackFormKey;
    return _formKeys.putIfAbsent(id, GlobalKey<FormState>.new);
  }

  _CategoryDraft get _draft {
    final id = _categoryId;
    if (id == null) return _fallbackDraft;
    return _drafts.putIfAbsent(id, _CategoryDraft.new);
  }

  List<Map<String, dynamic>> get _availableCategories => _categories
      .where((category) => category['direction'] == _direction)
      .toList();

  Map<String, dynamic>? get _selectedCategory {
    for (final category in _availableCategories) {
      if (category['id'] == _categoryId) return category;
    }
    return null;
  }

  bool get _isMembership =>
      _direction == 'income' && _selectedCategory?['name'] == 'Membership';

  bool get _usesItemPricing {
    final category = _selectedCategory;
    if (category == null) return false;
    if (category['tracks_margin'] == true) return true;
    final name = '${category['name'] ?? ''}'.trim();
    return _direction == 'expense' && (name == 'Peralatan' || name == 'Persediaan');
  }

  double get _parsedQuantity =>
      double.tryParse(_draft.quantity.text.replaceAll(',', '.').trim()) ?? 0;

  List<Map<String, dynamic>> get _filteredEntries {
    final selected = _selectedCategory;
    if (selected == null) return const [];
    final selectedId = selected['id'];
    final selectedName = '${selected['name'] ?? ''}'.trim().toLowerCase();
    final matched = _entries.where((entry) {
      if (entry['direction'] != _direction) return false;
      final cat = entry['category'] as Map?;
      final catId = entry['category_id'] ?? cat?['id'];
      final catName = '${cat?['name'] ?? ''}'.trim().toLowerCase();
      if (selectedId != null && catId == selectedId) return true;
      return selectedName.isNotEmpty && catName == selectedName;
    }).toList();
    return matched.length > 100 ? matched.sublist(0, 100) : matched;
  }

  void _onKtpChanged(String value) {
    final draft = _draft;
    final ktp = LocalStore.normalizeKtp(value);
    setState(() {
      if (ktp.length < 16) {
        draft.ktpMatched = null;
        if (!draft.memberTypeManualOverride) {
          draft.memberType = 'Member Baru';
        }
        return;
      }
      final matched = _knownMemberKtps.contains(ktp);
      draft.ktpMatched = matched;
      if (!draft.memberTypeManualOverride) {
        draft.memberType = matched ? 'Member Lama' : 'Member Baru';
      }
    });
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        LocalStore.instance.categories(),
        LocalStore.instance.entries(all: true),
        LocalStore.instance.summary(),
        LocalStore.instance.knownMemberKtps(),
      ]);
      if (!mounted) return;
      setState(() {
        _categories = results[0] as List<Map<String, dynamic>>;
        _entries = results[1] as List<Map<String, dynamic>>;
        _summary = results[2] as Map<String, dynamic>;
        _knownMemberKtps = results[3] as Set<String>;
        if (!_availableCategories.any((category) => category['id'] == _categoryId)) {
          _categoryId = _availableCategories.isEmpty ? null : _availableCategories.first['id'] as int;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _changeDirection(String value) async {
    setState(() {
      _direction = value;
      _categoryId = _availableCategories.isEmpty ? null : _availableCategories.first['id'] as int;
    });
  }

  int _integer(String value) => int.tryParse(value.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  Future<bool> _confirmSave({
    required Map<String, dynamic> category,
    required _CategoryDraft draft,
    required bool usesItemPricing,
    required int unitPrice,
    required double quantity,
    required int amount,
  }) async {
    if (_skipInputConfirmForSession) return true;
    var dontAskAgain = false;
    final method = methodLabel[draft.paymentMethod] ?? draft.paymentMethod;
    final qtyText = quantity == quantity.roundToDouble()
        ? '${quantity.round()}'
        : quantity.toStringAsFixed(2);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: cBg,
          title: Row(
            children: [
              Icon(
                _direction == 'income' ? Icons.south_west : Icons.north_east,
                color: _direction == 'income' ? cPrimary : cExpense,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text('Konfirmasi Simpan', style: headline(18))),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Pastikan detail transaksi berikut sudah benar sebelum disimpan:',
                    style: TextStyle(fontSize: 13, color: cSub),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cCard,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: cLine),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _confirmRow('Jenis', _direction == 'income' ? 'Pemasukan' : 'Pengeluaran'),
                        _confirmRow('Kategori', '${category['name'] ?? '-'}'),
                        if (_isMembership) ...[
                          _confirmRow('No. KTP', LocalStore.normalizeKtp(draft.memberKtp.text)),
                          _confirmRow('Status Member', draft.memberType),
                        ],
                        if (usesItemPricing) ...[
                          _confirmRow('Nama Barang', draft.itemName.text.trim()),
                          _confirmRow('Harga Barang', money(unitPrice)),
                          _confirmRow('Kuantitas', qtyText),
                          _confirmRow(
                            _direction == 'income' ? 'Total / Keuntungan' : 'Total Pengeluaran',
                            money(amount),
                            bold: true,
                          ),
                        ] else
                          _confirmRow('Jumlah', money(amount), bold: true),
                        _confirmRow('Metode', method),
                        _confirmRow('Tanggal', shortDate(draft.occurredAt.toIso8601String())),
                        _confirmRow('Keterangan', draft.description.text.trim()),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    value: dontAskAgain,
                    onChanged: (v) => setDialogState(() => dontAskAgain = v ?? false),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: cPrimary,
                    dense: true,
                    title: const Text(
                      'Jangan tampilkan konfirmasi untuk login saat ini',
                      style: TextStyle(fontSize: 13, color: cText),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: cPrimary),
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.check, size: 17),
              label: const Text('Ya, simpan'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && dontAskAgain) {
      _skipInputConfirmForSession = true;
    }
    return confirmed == true;
  }

  Widget _confirmRow(String label, String value, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 120,
              child: Text(label, style: const TextStyle(fontSize: 12.5, color: cSub)),
            ),
            Expanded(
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                  color: cText,
                ),
              ),
            ),
          ],
        ),
      );

  Future<void> _save() async {
    if (!(_activeFormKey.currentState?.validate() ?? false)) return;
    final category = _selectedCategory;
    if (category == null) {
      _message('Kategori tidak tersedia. Periksa koneksi dan muat ulang.');
      return;
    }
    final draft = _draft;
    final usesItemPricing = _usesItemPricing;
    final unitPrice = usesItemPricing ? _integer(draft.unitPrice.text) : 0;
    final quantity = usesItemPricing ? _parsedQuantity : 0.0;
    if (usesItemPricing && quantity <= 0) {
      _message('Kuantitas harus lebih dari 0 dan tidak boleh negatif.');
      return;
    }
    final amount = usesItemPricing
        ? (unitPrice * quantity).round()
        : _integer(draft.amount.text);
    if (amount < 1) {
      _message('Jumlah transaksi harus lebih dari 0.');
      return;
    }

    final ok = await _confirmSave(
      category: category,
      draft: draft,
      usesItemPricing: usesItemPricing,
      unitPrice: unitPrice,
      quantity: quantity,
      amount: amount,
    );
    if (!ok || !mounted) return;

    final payload = <String, dynamic>{
      'direction': _direction,
      'category_id': category['id'],
      'amount': amount,
      'occurred_at': draft.occurredAt.toIso8601String(),
      'payment_method': draft.paymentMethod,
      if (_isMembership) ...{
        'member_type': draft.memberType,
        'member_ktp': LocalStore.normalizeKtp(draft.memberKtp.text),
      },
      'description': draft.description.text.trim(),
      'reference': null,
    };
    if (usesItemPricing) {
      payload['items'] = [
        {
          'item_name': draft.itemName.text.trim(),
          'quantity': quantity,
          'unit_revenue': unitPrice,
          'unit_cost': 0,
        }
      ];
    }

    setState(() => _saving = true);
    try {
      final created = await LocalStore.instance.createEntry(payload);
      draft.clear();
      await _refresh();
      _message('Transaksi tersimpan (diinput ${shortTime(created['created_at']?.toString())}).');
    } catch (e) {
      _message(e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickDate() async {
    final draft = _draft;
    final picked = await showDatePicker(
      context: context,
      initialDate: draft.occurredAt,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null && mounted) {
      final now = DateTime.now();
      setState(() {
        draft.occurredAt = DateTime(picked.year, picked.month, picked.day, now.hour, now.minute);
      });
    }
  }

  Future<void> _voidEntry(Map<String, dynamic> entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Batalkan transaksi?'),
        content: Text('Transaksi "${entry['description']}" senilai ${money(entry['amount'])} akan dibatalkan dan tidak dihitung di laporan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Tidak')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB45345)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ya, batalkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await LocalStore.instance.voidEntry('${entry['id']}');
      await _refresh();
      _message('Entri dibatalkan.');
    } catch (e) {
      _message(e.toString());
    }
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: cBg,
        appBar: AppBar(
          title: const Text('GymBabe • Input Data'),
          backgroundColor: cBg,
          actions: [
            IconButton(onPressed: _loading ? null : _refresh, tooltip: 'Muat ulang', icon: const Icon(Icons.refresh)),
          ],
        ),
        body: _loading && _summary == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _refresh,
                child: LayoutBuilder(builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 850;
                  final formWidget = KeyedSubtree(key: widget.tourKeys?.inputForm, child: _entryForm());
                  final historyWidget = KeyedSubtree(key: widget.tourKeys?.inputHistory, child: _history());
                  return SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_error != null) _errorCard(_error!),
                        if (_summary != null) _summaryCards(constraints.maxWidth),
                        const SizedBox(height: 20),
                        wide
                            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Expanded(child: formWidget),
                                const SizedBox(width: 20),
                                Expanded(child: historyWidget),
                              ])
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [formWidget, const SizedBox(height: 20), historyWidget],
                              ),
                      ],
                    ),
                  );
                }),
              ),
      );

  Widget _summaryCards(double width) {
    final wide = width >= 850, n = wide ? 4 : 2;
    final w = ((width - 40 - 12 * (n - 1)) / n).floorToDouble();
    final data = _summary!;
    final cards = [
      ('Pemasukan', data['total_income'], Icons.south_west, cPrimary),
      ('Pengeluaran', data['total_expenses'], Icons.north_east, const Color(0xFFB45345)),
      ('Kas bersih', data['cash_net'], Icons.account_balance_wallet_outlined, cText),
      ('Estimasi laba', data['estimated_profit'], Icons.trending_up, const Color(0xFF826B34)),
    ];
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final card in cards)
          SizedBox(
            width: w,
            child: Card(
              margin: EdgeInsets.zero,
              color: cCard,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(card.$3, color: card.$4),
                  const SizedBox(height: 10),
                  Text(card.$1, style: const TextStyle(color: cSub)),
                  const SizedBox(height: 4),
                  Text(money(card.$2), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: cText)),
                ]),
              ),
            ),
          ),
      ],
    );
  }

  Widget _entryForm() {
    final draft = _draft;
    final categoryName = '${_selectedCategory?['name'] ?? ''}'.trim();
    return Card(
      color: cCard,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _activeFormKey,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              categoryName.isEmpty ? 'Catat transaksi' : 'Catat $categoryName',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'income', label: Text('Pemasukan'), icon: Icon(Icons.add)),
                ButtonSegment(value: 'expense', label: Text('Pengeluaran'), icon: Icon(Icons.remove)),
              ],
              selected: {_direction},
              onSelectionChanged: (value) => _changeDirection(value.first),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              key: ValueKey('cat_${_direction}_${_availableCategories.length}_$_categoryId'),
              initialValue: _categoryId,
              decoration: const InputDecoration(labelText: 'Kategori', border: OutlineInputBorder()),
              items: [for (final category in _availableCategories) DropdownMenuItem(value: category['id'] as int, child: Text('${category['name']}'))],
              onChanged: (value) => setState(() => _categoryId = value),
              validator: (value) => value == null ? 'Pilih kategori' : null,
            ),
            if (_isMembership) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: draft.memberKtp,
                maxLength: 16,
                decoration: InputDecoration(
                  labelText: 'Nomor KTP (16 digit)',
                  border: const OutlineInputBorder(),
                  helperMaxLines: 2,
                  helperText: draft.ktpMatched == true
                      ? 'KTP terdaftar di database • otomatis terdeteksi Member Lama'
                      : draft.ktpMatched == false
                          ? 'KTP belum terdaftar • otomatis terdeteksi Member Baru'
                          : 'Masukkan 16 digit angka KTP untuk cek Member Lama / Baru otomatis',
                  helperStyle: TextStyle(
                    color: draft.ktpMatched == true ? cPrimary : cSub,
                    fontWeight: draft.ktpMatched == true ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(16),
                ],
                onChanged: _onKtpChanged,
                validator: (value) {
                  final raw = (value ?? '').trim();
                  if (raw.isEmpty) return 'Nomor KTP wajib diisi';
                  if (!RegExp(r'^[0-9]+$').hasMatch(raw)) {
                    return 'Nomor KTP hanya boleh berisi angka';
                  }
                  if (raw.length != 16) {
                    return 'Nomor KTP harus tepat 16 digit';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('member_type_${_categoryId}_${draft.memberType}'),
                initialValue: draft.memberType,
                decoration: const InputDecoration(labelText: 'Status member', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'Member Lama', child: Text('Member Lama')),
                  DropdownMenuItem(value: 'Member Baru', child: Text('Member Baru')),
                ],
                onChanged: (value) => setState(() {
                  draft.memberType = value ?? 'Member Baru';
                  draft.memberTypeManualOverride = true;
                }),
              ),
            ],
            if (_usesItemPricing) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: draft.itemName,
                decoration: const InputDecoration(labelText: 'Nama barang', border: OutlineInputBorder()),
                validator: (value) => value == null || value.trim().isEmpty ? 'Nama barang wajib diisi' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: draft.unitPrice,
                decoration: const InputDecoration(labelText: 'Harga barang (Rp)', border: OutlineInputBorder(), prefixText: 'Rp '),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (value) => _integer(value ?? '') < 1 ? 'Harga barang harus lebih dari 0' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: draft.quantity,
                decoration: const InputDecoration(labelText: 'Kuantitas', border: OutlineInputBorder()),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  TextInputFormatter.withFunction((oldValue, newValue) {
                    final text = newValue.text;
                    if (text.isEmpty) return newValue;
                    return RegExp(r'^\d*([.,]\d*)?$').hasMatch(text) ? newValue : oldValue;
                  }),
                ],
                validator: (value) {
                  final raw = (value ?? '').trim();
                  if (raw.isEmpty) return 'Kuantitas wajib diisi';
                  if (raw.contains('-')) return 'Kuantitas tidak boleh negatif';
                  final qty = double.tryParse(raw.replaceAll(',', '.'));
                  if (qty == null) return 'Format kuantitas tidak valid';
                  if (qty < 0) return 'Kuantitas tidak boleh negatif';
                  if (qty == 0) return 'Kuantitas harus lebih dari 0';
                  return null;
                },
              ),
            ] else ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: draft.amount,
                decoration: const InputDecoration(labelText: 'Jumlah (Rp)', border: OutlineInputBorder(), prefixText: 'Rp '),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (value) => _integer(value ?? '') < 1 ? 'Jumlah harus lebih dari 0' : null,
              ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('pay_${_categoryId}_${draft.paymentMethod}'),
              initialValue: draft.paymentMethod,
              decoration: const InputDecoration(labelText: 'Metode pembayaran', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'cash', child: Text('Tunai')),
                DropdownMenuItem(value: 'transfer', child: Text('Transfer')),
                DropdownMenuItem(value: 'card', child: Text('Kartu')),
                DropdownMenuItem(value: 'other', child: Text('Lainnya')),
              ],
              onChanged: (value) => setState(() => draft.paymentMethod = value ?? 'cash'),
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(4),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Tanggal transaksi',
                  border: OutlineInputBorder(),
                  suffixIcon: Icon(Icons.calendar_today_outlined),
                ),
                child: Text(shortDate(draft.occurredAt.toIso8601String())),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: draft.description,
              decoration: const InputDecoration(labelText: 'Keterangan', border: OutlineInputBorder()),
              maxLines: 2,
              validator: (value) => value == null || value.trim().isEmpty ? 'Keterangan wajib diisi' : null,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _saving || _availableCategories.isEmpty ? null : _save,
              icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
              label: const Text('Simpan transaksi'),
              style: FilledButton.styleFrom(backgroundColor: cPrimary, padding: const EdgeInsets.all(16)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _history() {
    final categoryName = '${_selectedCategory?['name'] ?? ''}'.trim();
    final entries = _filteredEntries;
    return Card(
      color: cCard,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            categoryName.isEmpty ? 'Riwayat transaksi' : 'Riwayat $categoryName',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Text(
                  categoryName.isEmpty ? 'Belum ada transaksi.' : 'Belum ada transaksi $categoryName.',
                  style: const TextStyle(color: cSub),
                ),
              ),
            )
          else
            for (final entry in entries) _historyTile(entry),
        ]),
      ),
    );
  }

  Widget _historyTile(Map<String, dynamic> entry) {
    final isIncome = entry['direction'] == 'income';
    final catName = '${(entry['category'] as Map?)?['name'] ?? ''}';
    final memberType = (entry['member_type'] ?? '').toString().trim();
    final itemSummary = entryItemSummary(entry);
    final title = itemSummary.isNotEmpty ? '$itemSummary — ${entry['description']}' : '${entry['description']}';

    return InkWell(
      onTap: () => showEntryDetailDialog(context, entry),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: isIncome ? const Color(0xFFE8F1E9) : const Color(0xFFF8E8E5),
              child: Icon(
                isIncome ? Icons.add : Icons.remove,
                color: isIncome ? cPrimary : const Color(0xFFB45345),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: cText),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(money(entry['amount']), style: const TextStyle(fontWeight: FontWeight.w700, color: cText)),
                      IconButton(
                        tooltip: 'Batalkan entri',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () => _voidEntry(entry),
                        icon: const Icon(Icons.delete_outline, size: 20),
                      ),
                    ],
                  ),
                  Text(
                    '$catName${memberType.isNotEmpty ? ' ($memberType)' : ''} • Tgl ${shortDate('${entry['occurred_at']}')}',
                    style: const TextStyle(fontSize: 13, color: cSub),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(Icons.schedule, size: 13, color: cPrimary),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Diinput ${shortDateTime(entryCreatedAt(entry))}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cPrimary),
                        ),
                      ),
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

  Widget _errorCard(String message) => Card(
        color: const Color(0xFFFFE8E5),
        child: ListTile(
          leading: const Icon(Icons.error_outline, color: Color(0xFF9E3329)),
          title: const Text('Tidak dapat memuat data lokal'),
          subtitle: Text(message),
          trailing: TextButton(onPressed: _refresh, child: const Text('Coba lagi')),
        ),
      );
}