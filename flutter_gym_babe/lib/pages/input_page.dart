import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/local_store.dart';
import '../theme.dart';
import '../widgets/entry_detail_dialog.dart';

class InputPage extends StatefulWidget {
  const InputPage({super.key});

  @override
  State<InputPage> createState() => _InputPageState();
}

class _InputPageState extends State<InputPage> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _description = TextEditingController();
  final _itemName = TextEditingController();
  final _unitPrice = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  String _direction = 'income';
  String _paymentMethod = 'cash';
  String _memberType = 'Member Lama';
  DateTime _occurredAt = DateTime.now();
  int? _categoryId;
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _entries = [];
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
    _amount.dispose();
    _description.dispose();
    _itemName.dispose();
    _unitPrice.dispose();
    _quantity.dispose();
    super.dispose();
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
      double.tryParse(_quantity.text.replaceAll(',', '.').trim()) ?? 0;

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        LocalStore.instance.categories(),
        LocalStore.instance.entries(),
        LocalStore.instance.summary(),
      ]);
      if (!mounted) return;
      setState(() {
        _categories = results[0] as List<Map<String, dynamic>>;
        _entries = results[1] as List<Map<String, dynamic>>;
        _summary = results[2] as Map<String, dynamic>;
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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final category = _selectedCategory;
    if (category == null) {
      _message('Kategori tidak tersedia. Periksa koneksi dan muat ulang.');
      return;
    }
    final usesItemPricing = _usesItemPricing;
    final unitPrice = usesItemPricing ? _integer(_unitPrice.text) : 0;
    final quantity = usesItemPricing ? _parsedQuantity : 0.0;
    final amount = usesItemPricing
        ? (unitPrice * quantity).round()
        : _integer(_amount.text);
    if (amount < 1) {
      _message('Jumlah transaksi harus lebih dari 0.');
      return;
    }
    final payload = <String, dynamic>{
      'direction': _direction,
      'category_id': category['id'],
      'amount': amount,
      'occurred_at': _occurredAt.toIso8601String(),
      'payment_method': _paymentMethod,
      if (_isMembership) 'member_type': _memberType,
      'description': _description.text.trim(),
      'reference': null,
    };
    if (usesItemPricing) {
      payload['items'] = [
        {
          'item_name': _itemName.text.trim(),
          'quantity': quantity,
          'unit_revenue': unitPrice,
          'unit_cost': 0,
        }
      ];
    }

    setState(() => _saving = true);
    try {
      final created = await LocalStore.instance.createEntry(payload);
      _amount.clear();
      _description.clear();
      _itemName.clear();
      _unitPrice.clear();
      _quantity.text = '1';
      _memberType = 'Member Lama';
      _occurredAt = DateTime.now();
      await _refresh();
      _message('Transaksi tersimpan (diinput ${shortTime(created['created_at']?.toString())}).');
    } catch (e) {
      _message(e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null && mounted) {
      final now = DateTime.now();
      setState(() {
        _occurredAt = DateTime(picked.year, picked.month, picked.day, now.hour, now.minute);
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
                  return ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      if (_error != null) _errorCard(_error!),
                      if (_summary != null) _summaryCards(constraints.maxWidth),
                      const SizedBox(height: 20),
                      wide
                          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Expanded(child: _entryForm()),
                              const SizedBox(width: 20),
                              Expanded(child: _history()),
                            ])
                          : Column(children: [_entryForm(), const SizedBox(height: 20), _history()]),
                    ],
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

  Widget _entryForm() => Card(
        color: cCard,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Catat transaksi', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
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
                key: ValueKey('cat_${_direction}_${_availableCategories.length}'),
                initialValue: _categoryId,
                decoration: const InputDecoration(labelText: 'Kategori', border: OutlineInputBorder()),
                items: [for (final category in _availableCategories) DropdownMenuItem(value: category['id'] as int, child: Text('${category['name']}'))],
                onChanged: (value) => setState(() => _categoryId = value),
                validator: (value) => value == null ? 'Pilih kategori' : null,
              ),
              if (_isMembership) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _memberType,
                  decoration: const InputDecoration(labelText: 'Status member', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'Member Lama', child: Text('Member Lama')),
                    DropdownMenuItem(value: 'Member Baru', child: Text('Member Baru')),
                  ],
                  onChanged: (value) => setState(() => _memberType = value ?? 'Member Lama'),
                ),
              ],
              if (_usesItemPricing) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _itemName,
                  decoration: const InputDecoration(labelText: 'Nama barang', border: OutlineInputBorder()),
                  validator: (value) => value == null || value.trim().isEmpty ? 'Nama barang wajib diisi' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _unitPrice,
                  decoration: const InputDecoration(labelText: 'Harga barang (Rp)', border: OutlineInputBorder(), prefixText: 'Rp '),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (value) => _integer(value ?? '') < 1 ? 'Harga barang harus lebih dari 0' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _quantity,
                  decoration: const InputDecoration(labelText: 'Kuantitas', border: OutlineInputBorder()),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  validator: (value) => (double.tryParse((value ?? '').replaceAll(',', '.')) ?? 0) <= 0 ? 'Kuantitas harus lebih dari 0' : null,
                ),
              ] else ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _amount,
                  decoration: const InputDecoration(labelText: 'Jumlah (Rp)', border: OutlineInputBorder(), prefixText: 'Rp '),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (value) => _integer(value ?? '') < 1 ? 'Jumlah harus lebih dari 0' : null,
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _paymentMethod,
                decoration: const InputDecoration(labelText: 'Metode pembayaran', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'cash', child: Text('Tunai')),
                  DropdownMenuItem(value: 'transfer', child: Text('Transfer')),
                  DropdownMenuItem(value: 'card', child: Text('Kartu')),
                  DropdownMenuItem(value: 'other', child: Text('Lainnya')),
                ],
                onChanged: (value) => setState(() => _paymentMethod = value ?? 'cash'),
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
                  child: Text(shortDate(_occurredAt.toIso8601String())),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(controller: _description, decoration: const InputDecoration(labelText: 'Keterangan', border: OutlineInputBorder()), maxLines: 2, validator: (value) => value == null || value.trim().isEmpty ? 'Keterangan wajib diisi' : null),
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

  Widget _history() => Card(
        color: cCard,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Transaksi terbaru', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (_entries.isEmpty)
              const Padding(padding: EdgeInsets.all(20), child: Center(child: Text('Belum ada transaksi.', style: TextStyle(color: cSub))))
            else
              for (final entry in _entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  onTap: () => showEntryDetailDialog(context, entry),
                  leading: CircleAvatar(
                    backgroundColor: entry['direction'] == 'income' ? const Color(0xFFE8F1E9) : const Color(0xFFF8E8E5),
                    child: Icon(entry['direction'] == 'income' ? Icons.add : Icons.remove, color: entry['direction'] == 'income' ? cPrimary : const Color(0xFFB45345)),
                  ),
                  title: Text(
                    entryItemSummary(entry).isNotEmpty
                        ? '${entryItemSummary(entry)} — ${entry['description']}'
                        : '${entry['description']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${(entry['category'] as Map?)?['name'] ?? ''}'
                        '${(entry['member_type'] ?? '').toString().trim().isNotEmpty ? ' (${entry['member_type']})' : ''}'
                        ' • Tgl ${shortDate('${entry['occurred_at']}')}',
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(Icons.schedule, size: 13, color: cPrimary),
                          const SizedBox(width: 4),
                          Text(
                            'Diinput ${shortDateTime(entryCreatedAt(entry))}',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cPrimary),
                          ),
                        ],
                      ),
                    ],
                  ),
                  isThreeLine: true,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(money(entry['amount']), style: const TextStyle(fontWeight: FontWeight.w700)),
                    IconButton(tooltip: 'Batalkan entri', onPressed: () => _voidEntry(entry), icon: const Icon(Icons.delete_outline)),
                  ]),
                ),
          ]),
        ),
      );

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