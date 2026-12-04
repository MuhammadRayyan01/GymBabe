import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/gym_store.dart';
import '../services/local_store.dart';
import '../theme.dart';
import '../widgets/entry_detail_dialog.dart';
import '../widgets/product_tour.dart';

bool _skipInputConfirmForSession = false;
const int _newMemberFee = 20000;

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
  final _store = GymStore.instance;
  final Map<int, GlobalKey<FormState>> _formKeys = {};
  final _fallbackFormKey = GlobalKey<FormState>();
  final Map<int, _CategoryDraft> _drafts = {};
  final _fallbackDraft = _CategoryDraft();

  String _direction = 'income';
  int? _categoryId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _syncDefaultCategory();
  }

  @override
  void dispose() {
    for (final draft in _drafts.values) {
      draft.dispose();
    }
    _fallbackDraft.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _availableCategories =>
      _store.categories.where((c) => c['direction'] == _direction).toList();

  void _syncDefaultCategory() {
    final avail = _availableCategories;
    if (avail.isEmpty) {
      _categoryId = null;
    } else if (!avail.any((c) => c['id'] == _categoryId)) {
      _categoryId = avail.first['id'] as int;
    }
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

  Map<String, dynamic>? get _selectedCategory {
    for (final category in _availableCategories) {
      if (category['id'] == _categoryId) return category;
    }
    return _availableCategories.isEmpty ? null : _availableCategories.first;
  }

  bool get _isMembership => _direction == 'income' && _selectedCategory?['name'] == 'Membership';

  bool get _usesItemPricing {
    final category = _selectedCategory;
    if (category == null) return false;
    if (category['tracks_margin'] == true) return true;
    final name = '${category['name'] ?? ''}'.trim();
    return _direction == 'expense' && (name == 'Peralatan' || name == 'Persediaan');
  }

  double get _parsedQuantity => double.tryParse(_draft.quantity.text.replaceAll(',', '.').trim()) ?? 0;

  List<Map<String, dynamic>> get _filteredEntries {
    final selected = _selectedCategory;
    if (selected == null) return const [];
    final selectedId = selected['id'];
    final selectedName = '${selected['name'] ?? ''}'.trim().toLowerCase();
    final matched = _store.entries.where((entry) {
      if (entry['direction'] != _direction) return false;
      final cat = entry['category'] as Map?;
      final catId = entry['category_id'] ?? cat?['id'];
      final catName = '${cat?['name'] ?? ''}'.trim().toLowerCase();
      final sameCategory =
          (selectedId != null && catId == selectedId) || (selectedName.isNotEmpty && catName == selectedName);
      if (!sameCategory) return false;
      return _store.matchesQuickSearch(entry);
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
      final matched = _store.knownMemberKtps.contains(ktp);
      draft.ktpMatched = matched;
      if (!draft.memberTypeManualOverride) {
        draft.memberType = matched ? 'Member Lama' : 'Member Baru';
      }
    });
  }

  Future<void> _changeDirection(String value) async {
    setState(() {
      _direction = value;
      final avail = _availableCategories;
      _categoryId = avail.isEmpty ? null : avail.first['id'] as int;
    });
  }

  int _integer(String value) => int.tryParse(value.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  Future<bool> _confirmSave({
    required Map<String, dynamic> category,
    required _CategoryDraft draft,
    required bool usesItemPricing,
    required int unitPrice,
    required double quantity,
    required int baseAmount,
    required int newMemberFee,
    required int amount,
  }) async {
    if (_skipInputConfirmForSession) return true;
    var dontAskAgain = false;
    final method = methodLabel[draft.paymentMethod] ?? draft.paymentMethod;
    final qtyText = quantity == quantity.roundToDouble() ? '${quantity.round()}' : quantity.toStringAsFixed(2);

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
                        ] else if (_isMembership && newMemberFee > 0) ...[
                          _confirmRow('Harga Membership', money(baseAmount)),
                          _confirmRow('Biaya Member Baru', '+ ${money(newMemberFee)}'),
                          _confirmRow('Total Pembayaran', money(amount), bold: true),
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
                      'Jangan tampilkan konfirmasi untuk sesi saat ini',
                      style: TextStyle(fontSize: 13, color: cText),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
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
            SizedBox(width: 125, child: Text(label, style: const TextStyle(fontSize: 12.5, color: cSub))),
            Expanded(
              child: Text(
                value,
                style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.w700 : FontWeight.w500, color: cText),
              ),
            ),
          ],
        ),
      );

  Future<void> _save() async {
    if (!(_activeFormKey.currentState?.validate() ?? false)) return;
    final category = _selectedCategory;
    if (category == null) {
      _message('Kategori tidak tersedia.');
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
    final baseAmount = usesItemPricing ? (unitPrice * quantity).round() : _integer(draft.amount.text);
    if (baseAmount < 1) {
      _message('Jumlah transaksi harus lebih dari 0.');
      return;
    }
    final newMemberFee = (_isMembership && draft.memberType == 'Member Baru') ? _newMemberFee : 0;
    final amount = baseAmount + newMemberFee;

    final ok = await _confirmSave(
      category: category,
      draft: draft,
      usesItemPricing: usesItemPricing,
      unitPrice: unitPrice,
      quantity: quantity,
      baseAmount: baseAmount,
      newMemberFee: newMemberFee,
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
      final created = await _store.createEntry(payload);
      draft.clear();
      final timeStr = shortTime(created['created_at']?.toString());
      if (_store.syncError != null) {
        _message('Tersimpan lokal ($timeStr), gagal masuk database: ${_store.syncError}');
      } else if (_store.isCloudConfigured && !_store.isOnline) {
        _message('Transaksi tersimpan lokal ($timeStr) • masuk antrean sync offline.');
      } else if (_store.isCloudConfigured) {
        _message('Transaksi tersimpan ke database Cloud ($timeStr).');
      } else {
        _message('Transaksi tersimpan lokal ($timeStr).');
      }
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
        backgroundColor: cBg,
        title: const Text('Batalkan transaksi?'),
        content: Text(
          'Transaksi "${entry['description']}" senilai ${money(entry['amount'])} akan dibatalkan dan tidak dihitung di laporan.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Tidak')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: cExpense),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ya, batalkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _store.voidEntry('${entry['id']}');
      if (_store.syncError != null) {
        _message('Dibatalkan lokal, gagal sync cloud: ${_store.syncError}');
      } else {
        _message('Entri dibatalkan.');
      }
    } catch (e) {
      _message(e.toString());
    }
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        _syncDefaultCategory();
        return RefreshIndicator(
          onRefresh: () => _store.isCloudConfigured
              ? _store.syncWithCloud(silent: true)
              : _store.refreshFromLocal(alsoSyncCloud: false),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final isMobile = width < kMobileBreakpoint;
              final isDesktopPos = width >= kDesktopPosBreakpoint;
              final wideSplit = width >= 900;

              final formWidget = KeyedSubtree(key: widget.tourKeys?.inputForm, child: _entryForm(isDesktopPos: isDesktopPos));
              final historyWidget = KeyedSubtree(
                key: widget.tourKeys?.inputHistory,
                child: _history(isMobile: isMobile, isDesktopPos: isDesktopPos),
              );

              return SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.all(isDesktopPos ? 16 : 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_store.syncError != null) _syncWarningCard(_store.syncError!),
                    _summaryStrip(width, isDesktopPos: isDesktopPos),
                    const SizedBox(height: 14),
                    if (wideSplit)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: isDesktopPos ? 420 : 370, child: formWidget),
                          const SizedBox(width: 14),
                          Expanded(child: historyWidget),
                        ],
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          formWidget,
                          const SizedBox(height: 14),
                          historyWidget,
                        ],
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
              const Icon(Icons.warning_amber_rounded, size: 17, color: cOfflineFg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(message, style: const TextStyle(fontSize: 12, color: cOfflineFg)),
              ),
              TextButton(
                onPressed: _store.isSyncing ? null : () => _store.syncWithCloud(),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                child: const Text('Sync Ulang'),
              ),
            ],
          ),
        ),
      );

  Widget _summaryStrip(double width, {required bool isDesktopPos}) {
    final data = _store.monthSummary;
    final cards = [
      ('Pemasukan Bulan Ini', data['total_income'], Icons.south_west, cPrimary),
      ('Pengeluaran Bulan Ini', data['total_expenses'], Icons.north_east, cExpense),
      ('Kas Bersih', data['cash_net'], Icons.account_balance_wallet_outlined, cText),
      ('Estimasi Laba', data['estimated_profit'], Icons.trending_up, cTertiary),
    ];

    if (isDesktopPos) {
      return Row(
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(
              child: Card(
                margin: EdgeInsets.zero,
                elevation: 0,
                color: cCard,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: const BorderSide(color: cLine),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      Icon(cards[i].$3, size: 18, color: cards[i].$4),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(cards[i].$1, style: const TextStyle(fontSize: 11, color: cSub)),
                            Text(
                              money(cards[i].$2),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: cards[i].$4),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    }

    final n = width >= 640 ? 4 : 2;
    final w = ((width - 28 - 10 * (n - 1)) / n).clamp(130.0, 420.0);
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final card in cards)
          SizedBox(
            width: w,
            child: Card(
              margin: EdgeInsets.zero,
              elevation: 0,
              color: cCard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: cLine),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(card.$3, size: 18, color: card.$4),
                    const SizedBox(height: 6),
                    Text(card.$1, style: const TextStyle(fontSize: 11, color: cSub)),
                    const SizedBox(height: 2),
                    Text(
                      money(card.$2),
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: card.$4),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _entryForm({required bool isDesktopPos}) {
    final draft = _draft;
    final categoryName = '${_selectedCategory?['name'] ?? ''}'.trim();
    final calcTotal = _usesItemPricing ? (_integer(draft.unitPrice.text) * _parsedQuantity).round() : 0;
    final baseMembershipAmount = _isMembership ? _integer(draft.amount.text) : 0;
    final isNewMemberSelected = _isMembership && draft.memberType == 'Member Baru';

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: cCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: cLine)),
      child: Padding(
        padding: EdgeInsets.all(isDesktopPos ? 16 : 16),
        child: Form(
          key: _activeFormKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      categoryName.isEmpty ? 'Catat Transaksi Kasir' : 'Catat $categoryName',
                      style: headline(17),
                    ),
                  ),
                  if (_store.isCloudConfigured && !_store.isOnline)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: cOfflineBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: cOfflineBorder),
                      ),
                      child: const Text(
                        'Antrean Offline',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: cOfflineFg),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'income', label: Text('Pemasukan'), icon: Icon(Icons.add, size: 16)),
                  ButtonSegment(value: 'expense', label: Text('Pengeluaran'), icon: Icon(Icons.remove, size: 16)),
                ],
                selected: {_direction},
                onSelectionChanged: (value) => _changeDirection(value.first),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                key: ValueKey('cat_${_direction}_${_availableCategories.length}_$_categoryId'),
                initialValue: _categoryId,
                isDense: true,
                decoration: const InputDecoration(
                  labelText: 'Kategori',
                  border: OutlineInputBorder(),
                  filled: true,
                  fillColor: cBg,
                ),
                items: [
                  for (final category in _availableCategories)
                    DropdownMenuItem(value: category['id'] as int, child: Text('${category['name']}')),
                ],
                onChanged: (value) => setState(() => _categoryId = value),
                validator: (value) => value == null ? 'Pilih kategori' : null,
              ),
              if (_isMembership) ...[
                const SizedBox(height: 10),
                TextFormField(
                  controller: draft.memberKtp,
                  maxLength: 16,
                  decoration: InputDecoration(
                    labelText: 'Nomor KTP (16 digit)',
                    border: const OutlineInputBorder(),
                    filled: true,
                    fillColor: cBg,
                    isDense: true,
                    helperMaxLines: 2,
                    helperText: draft.ktpMatched == true
                        ? 'KTP terdaftar • otomatis terdeteksi Member Lama'
                        : draft.ktpMatched == false
                            ? 'KTP belum terdaftar • otomatis terdeteksi Member Baru'
                            : '16 digit angka KTP untuk cek Member Lama / Baru otomatis',
                    helperStyle: TextStyle(
                      fontSize: 11,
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
                    if (!RegExp(r'^[0-9]+$').hasMatch(raw)) return 'Nomor KTP hanya boleh berisi angka';
                    if (raw.length != 16) return 'Nomor KTP harus tepat 16 digit';
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  key: ValueKey('member_type_${_categoryId}_${draft.memberType}'),
                  initialValue: draft.memberType,
                  isDense: true,
                  decoration: const InputDecoration(
                    labelText: 'Status member',
                    border: OutlineInputBorder(),
                    filled: true,
                    fillColor: cBg,
                  ),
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
                const SizedBox(height: 10),
                TextFormField(
                  controller: draft.itemName,
                  decoration: const InputDecoration(
                    labelText: 'Nama barang',
                    border: OutlineInputBorder(),
                    filled: true,
                    fillColor: cBg,
                    isDense: true,
                  ),
                  validator: (value) => value == null || value.trim().isEmpty ? 'Nama barang wajib diisi' : null,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        controller: draft.unitPrice,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Harga (Rp)',
                          border: OutlineInputBorder(),
                          prefixText: 'Rp ',
                          filled: true,
                          fillColor: cBg,
                          isDense: true,
                        ),
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        validator: (value) => _integer(value ?? '') < 1 ? 'Harga > 0' : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: draft.quantity,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Qty',
                          border: OutlineInputBorder(),
                          filled: true,
                          fillColor: cBg,
                          isDense: true,
                        ),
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
                          if (raw.isEmpty) return 'Wajib diisi';
                          final qty = double.tryParse(raw.replaceAll(',', '.'));
                          if (qty == null || qty <= 0) return 'Qty > 0';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                if (calcTotal > 0) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: cTint,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Total Otomatis', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cPrimary)),
                        Text(money(calcTotal), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: cPrimary)),
                      ],
                    ),
                  ),
                ],
              ] else ...[
                const SizedBox(height: 10),
                TextFormField(
                  controller: draft.amount,
                  onChanged: _isMembership ? (_) => setState(() {}) : null,
                  decoration: InputDecoration(
                    labelText: _isMembership ? 'Harga Membership (Rp)' : 'Jumlah (Rp)',
                    border: const OutlineInputBorder(),
                    prefixText: 'Rp ',
                    filled: true,
                    fillColor: cBg,
                    isDense: true,
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (value) => _integer(value ?? '') < 1 ? 'Jumlah harus lebih dari 0' : null,
                ),
                if (isNewMemberSelected) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: cTint,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Biaya Member Baru (+Rp 20.000)',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cPrimary),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          baseMembershipAmount > 0
                              ? 'Total: ${money(baseMembershipAmount + _newMemberFee)}'
                              : '+ ${money(_newMemberFee)}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: cPrimary),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('pay_${_categoryId}_${draft.paymentMethod}'),
                      initialValue: draft.paymentMethod,
                      isDense: true,
                      decoration: const InputDecoration(
                        labelText: 'Metode',
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: cBg,
                      ),
                      items: const [
                        DropdownMenuItem(value: 'cash', child: Text('Tunai')),
                        DropdownMenuItem(value: 'transfer', child: Text('Transfer')),
                        DropdownMenuItem(value: 'card', child: Text('Kartu')),
                        DropdownMenuItem(value: 'other', child: Text('Lainnya')),
                      ],
                      onChanged: (value) => setState(() => draft.paymentMethod = value ?? 'cash'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: _pickDate,
                      borderRadius: BorderRadius.circular(4),
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Tanggal',
                          border: OutlineInputBorder(),
                          filled: true,
                          fillColor: cBg,
                          isDense: true,
                          suffixIcon: Icon(Icons.calendar_today_outlined, size: 17),
                        ),
                        child: Text(shortDate(draft.occurredAt.toIso8601String()), style: const TextStyle(fontSize: 13)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: draft.description,
                decoration: const InputDecoration(
                  labelText: 'Keterangan',
                  border: OutlineInputBorder(),
                  filled: true,
                  fillColor: cBg,
                  isDense: true,
                ),
                maxLines: 2,
                validator: (value) => value == null || value.trim().isEmpty ? 'Keterangan wajib diisi' : null,
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _saving || _availableCategories.isEmpty ? null : _save,
                icon: _saving
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save_outlined, size: 18),
                label: const Text('Simpan Transaksi'),
                style: FilledButton.styleFrom(
                  backgroundColor: cPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _history({required bool isMobile, required bool isDesktopPos}) {
    final categoryName = '${_selectedCategory?['name'] ?? ''}'.trim();
    final entries = _filteredEntries;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: cCard,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: cLine)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    categoryName.isEmpty ? 'Riwayat Transaksi' : 'Riwayat $categoryName',
                    style: headline(16),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: cBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: cLine),
                  ),
                  child: Text(
                    '${entries.length} entri',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cSub),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: cLine),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  categoryName.isEmpty ? 'Belum ada transaksi.' : 'Belum ada transaksi $categoryName.',
                  style: const TextStyle(color: cSub, fontSize: 13),
                ),
              ),
            )
          else if (isMobile)
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  for (var i = 0; i < entries.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: cLine),
                    _historyTile(entries[i]),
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
                    columnSpacing: 14,
                    horizontalMargin: 14,
                    headingRowColor: const WidgetStatePropertyAll(Color(0xFFEBE4D6)),
                    headingTextStyle: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .7,
                      color: cText,
                    ),
                    dataTextStyle: const TextStyle(fontSize: 12.5, color: cText),
                    columns: [
                      const DataColumn(label: Text('DETAIL / KETERANGAN')),
                      if (_isMembership) const DataColumn(label: Text('KTP / STATUS')),
                      const DataColumn(label: Text('JUMLAH'), numeric: true),
                      const DataColumn(label: Text('METODE')),
                      const DataColumn(label: Text('WAKTU DIINPUT')),
                      const DataColumn(label: Text('AKSI')),
                    ],
                    rows: [
                      for (final entry in entries.take(25))
                        DataRow(
                          onSelectChanged: (_) => showEntryDetailDialog(context, entry),
                          cells: [
                            DataCell(
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 210),
                                child: Text(
                                  entryItemSummary(entry).isNotEmpty
                                      ? '${entryItemSummary(entry)} — ${entry['description']}'
                                      : '${entry['description']}',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                            if (_isMembership)
                              DataCell(
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${entry['member_type'] ?? '-'}',
                                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: cPrimary)),
                                    Text('${entry['member_ktp'] ?? '-'}', style: const TextStyle(fontSize: 10.5, color: cSub)),
                                  ],
                                ),
                              ),
                            DataCell(
                              Text(
                                money(entry['amount']),
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            DataCell(
                              Text(
                                methodLabel[entry['payment_method']] ?? '${entry['payment_method']}',
                                style: const TextStyle(fontSize: 12, color: cSub),
                              ),
                            ),
                            DataCell(
                              Text(
                                shortDateTime(entryCreatedAt(entry)),
                                style: const TextStyle(fontSize: 11.5, color: cSub),
                              ),
                            ),
                            DataCell(
                              IconButton(
                                tooltip: 'Batalkan entri',
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                onPressed: () => _voidEntry(entry),
                                icon: const Icon(Icons.delete_outline, size: 18, color: cExpense),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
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
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: isIncome ? const Color(0xFFE8F1E9) : const Color(0xFFF8E8E5),
              child: Icon(
                isIncome ? Icons.add : Icons.remove,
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
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: cText),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(money(entry['amount']), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cText)),
                      IconButton(
                        tooltip: 'Batalkan entri',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                        onPressed: () => _voidEntry(entry),
                        icon: const Icon(Icons.delete_outline, size: 18, color: cExpense),
                      ),
                    ],
                  ),
                  Text(
                    '$catName${memberType.isNotEmpty ? ' ($memberType)' : ''} • ${shortDateTime(entryCreatedAt(entry))}',
                    style: const TextStyle(fontSize: 11.5, color: cSub),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}