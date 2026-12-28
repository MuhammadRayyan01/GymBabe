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
  final wholesalePrice = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final memberKtp = TextEditingController();
  final saleSearch = TextEditingController();
  final Map<String, TextEditingController> saleQtyControllers = {};
  final Map<String, FocusNode> saleQtyFocusNodes = {};
  final Set<String> selectedSaleKeys = {};
  String paymentMethod = 'cash';
  String memberType = 'Member Baru';
  bool memberTypeManualOverride = false;
  bool? ktpMatched;
  DateTime occurredAt = DateTime.now();

  TextEditingController saleQtyControllerFor(String key) =>
      saleQtyControllers.putIfAbsent(key, TextEditingController.new);

  FocusNode saleQtyFocusFor(String key) =>
      saleQtyFocusNodes.putIfAbsent(key, FocusNode.new);

  void clear() {
    amount.clear();
    description.clear();
    itemName.clear();
    unitPrice.clear();
    wholesalePrice.clear();
    quantity.text = '1';
    memberKtp.clear();
    saleSearch.clear();
    selectedSaleKeys.clear();
    for (final ctrl in saleQtyControllers.values) {
      ctrl.clear();
    }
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
    wholesalePrice.dispose();
    quantity.dispose();
    memberKtp.dispose();
    saleSearch.dispose();
    for (final ctrl in saleQtyControllers.values) {
      ctrl.dispose();
    }
    for (final node in saleQtyFocusNodes.values) {
      node.dispose();
    }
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
  final _inventoryNameFocus = FocusNode();

  final Map<String, int> _lastCategoryByDirection = {};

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
    _inventoryNameFocus.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _availableCategories =>
      _store.categories.where((c) => c['direction'] == _direction).toList();

  void _syncDefaultCategory() {
    final avail = _availableCategories;
    if (avail.isEmpty) {
      _categoryId = null;
      return;
    }
    if (!avail.any((c) => c['id'] == _categoryId)) {
      final saved = _lastCategoryByDirection[_direction];
      if (saved != null && avail.any((c) => c['id'] == saved)) {
        _categoryId = saved;
      } else {
        _categoryId = avail.first['id'] as int;
      }
    }
    if (_categoryId != null) {
      _lastCategoryByDirection[_direction] = _categoryId!;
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

  bool get _isProductSale {
    final category = _selectedCategory;
    if (category == null || _direction != 'income') return false;
    if (category['tracks_margin'] == true) return true;
    return '${category['name'] ?? ''}'.trim().toLowerCase() == 'penjualan barang';
  }

  bool get _isInventoryExpense {
    final category = _selectedCategory;
    if (category == null || _direction != 'expense') return false;
    return '${category['name'] ?? ''}'.trim().toLowerCase() == 'persediaan';
  }

  bool get _usesItemPricing {
    final category = _selectedCategory;
    if (category == null) return false;
    final name = '${category['name'] ?? ''}'.trim().toLowerCase();
    return _direction == 'expense' && name == 'peralatan';
  }

  bool get _isDescriptionOptional => _isProductSale || _isInventoryExpense;

  double _parseDecimal(String raw) => double.tryParse(raw.replaceAll(',', '.').trim()) ?? 0;

  double get _parsedQuantity => _parseDecimal(_draft.quantity.text);

  List<({InventoryItem item, double qty, int subtotal})> _selectedSaleItems(_CategoryDraft draft) {
    final list = <({InventoryItem item, double qty, int subtotal})>[];
    for (final item in _store.inventory) {
      if (item.isOutOfStock || !draft.selectedSaleKeys.contains(item.key)) continue;
      final raw = draft.saleQtyControllers[item.key]?.text ?? '';
      final qty = _parseDecimal(raw);
      if (qty > 0) {
        list.add((item: item, qty: qty, subtotal: (qty * item.sellingPrice).round()));
      }
    }
    return list;
  }

  List<InventoryItem> _checkedMissingQtyItems(_CategoryDraft draft) {
    final list = <InventoryItem>[];
    for (final item in _store.inventory) {
      if (item.isOutOfStock || !draft.selectedSaleKeys.contains(item.key)) continue;
      final raw = draft.saleQtyControllers[item.key]?.text ?? '';
      if (_parseDecimal(raw) <= 0) {
        list.add(item);
      }
    }
    return list;
  }

  List<({InventoryItem item, double requested})> _overStockItems(_CategoryDraft draft) {
    final list = <({InventoryItem item, double requested})>[];
    for (final item in _store.inventory) {
      if (item.isOutOfStock || !draft.selectedSaleKeys.contains(item.key)) continue;
      final raw = draft.saleQtyControllers[item.key]?.text ?? '';
      final qty = _parseDecimal(raw);
      if (qty > item.stock + 0.0001) {
        list.add((item: item, requested: qty));
      }
    }
    return list;
  }

  void _toggleSaleItem(_CategoryDraft draft, InventoryItem item, bool checked) {
    if (item.isOutOfStock) return;
    final ctrl = draft.saleQtyControllerFor(item.key);
    final focus = draft.saleQtyFocusFor(item.key);
    setState(() {
      if (checked) {
        draft.selectedSaleKeys.add(item.key);
        if (_parseDecimal(ctrl.text) <= 0) {
          final defaultQty = item.stock < 1 ? formatQty(item.stock) : '1';
          ctrl.value = TextEditingValue(
            text: defaultQty,
            selection: TextSelection(baseOffset: 0, extentOffset: defaultQty.length),
          );
        }
      } else {
        draft.selectedSaleKeys.remove(item.key);
        ctrl.clear();
        focus.unfocus();
      }
    });
    if (checked) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && draft.selectedSaleKeys.contains(item.key)) {
          focus.requestFocus();
          ctrl.selection = TextSelection(baseOffset: 0, extentOffset: ctrl.text.length);
        }
      });
    }
  }

  String _displayEntryTitle(Map<String, dynamic> entry) {
    final summary = entryItemSummary(entry);
    final desc = '${entry['description'] ?? ''}'.trim();
    if (summary.isNotEmpty) {
      return (desc.isEmpty || desc == '-') ? summary : '$summary — $desc';
    }
    return desc.isEmpty ? '-' : desc;
  }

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
    if (value == _direction) return;
    setState(() {
      if (_categoryId != null) {
        _lastCategoryByDirection[_direction] = _categoryId!;
      }
      _direction = value;
      final avail = _availableCategories;
      final saved = _lastCategoryByDirection[value];
      if (saved != null && avail.any((c) => c['id'] == saved)) {
        _categoryId = saved;
      } else {
        _categoryId = avail.isEmpty ? null : avail.first['id'] as int;
      }
      if (_categoryId != null) {
        _lastCategoryByDirection[_direction] = _categoryId!;
      }
    });
  }

  int _integer(String value) => int.tryParse(value.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  Future<bool> _confirmSave({
    required Map<String, dynamic> category,
    required _CategoryDraft draft,
    required bool isProductSale,
    required bool isInventoryExpense,
    required bool usesItemPricing,
    required List<({InventoryItem item, double qty, int subtotal})> saleItems,
    required int wholesalePrice,
    required int unitCost,
    required int unitPrice,
    required double quantity,
    required int baseAmount,
    required int newMemberFee,
    required int amount,
  }) async {
    if (_skipInputConfirmForSession) return true;
    var dontAskAgain = false;
    final method = methodLabel[draft.paymentMethod] ?? draft.paymentMethod;
    final qtyText = formatQty(quantity);
    final descText = draft.description.text.trim().isEmpty ? '-' : draft.description.text.trim();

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
                        if (isProductSale) ...[
                          const Divider(height: 12, color: cLine),
                          for (final line in saleItems)
                            _confirmRow(
                              '${line.item.name} × ${formatQty(line.qty)}',
                              '${money(line.item.sellingPrice)} → ${money(line.subtotal)}',
                            ),
                          const Divider(height: 12, color: cLine),
                          _confirmRow('Total Penjualan', money(amount), bold: true),
                        ] else if (isInventoryExpense) ...[
                          _confirmRow('Nama Barang', draft.itemName.text.trim()),
                          _confirmRow('Harga Grosir', money(wholesalePrice), bold: true),
                          _confirmRow('Kuantitas', qtyText),
                          _confirmRow('Modal / Satuan', money(unitCost)),
                          _confirmRow('Harga Jual / Satuan', money(unitPrice)),
                        ] else if (usesItemPricing) ...[
                          _confirmRow('Nama Barang', draft.itemName.text.trim()),
                          _confirmRow('Harga Barang', money(unitPrice)),
                          _confirmRow('Kuantitas', qtyText),
                          _confirmRow('Total Pengeluaran', money(amount), bold: true),
                        ] else if (_isMembership && newMemberFee > 0) ...[
                          _confirmRow('Harga Membership', money(baseAmount)),
                          _confirmRow('Biaya Member Baru', '+ ${money(newMemberFee)}'),
                          _confirmRow('Total Pembayaran', money(amount), bold: true),
                        ] else
                          _confirmRow('Jumlah', money(amount), bold: true),
                        _confirmRow('Metode', method),
                        _confirmRow('Tanggal', shortDate(draft.occurredAt.toIso8601String())),
                        _confirmRow('Keterangan', descText),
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
    final isProductSale = _isProductSale;
    final isInventoryExpense = _isInventoryExpense;
    final usesItemPricing = _usesItemPricing;

    List<({InventoryItem item, double qty, int subtotal})> saleItems = const [];
    int wholesalePrice = 0;
    int unitCost = 0;
    int unitPrice = 0;
    double quantity = 0.0;
    int baseAmount = 0;

    if (isProductSale) {
      final over = _overStockItems(draft);
      if (over.isNotEmpty) {
        final detail = over
            .map((e) => '${e.item.name} (stok ${formatQty(e.item.stock)}, diminta ${formatQty(e.requested)})')
            .join(', ');
        _message('Stok tidak mencukupi: $detail.');
        return;
      }
      final missingQty = _checkedMissingQtyItems(draft);
      if (missingQty.isNotEmpty) {
        final names = missingQty.map((e) => e.name).join(', ');
        _message('Isi Qty lebih dari 0 untuk barang yang dicentang: $names.');
        return;
      }
      saleItems = _selectedSaleItems(draft);
      if (saleItems.isEmpty) {
        _message('Centang minimal 1 barang dari tabel untuk dimasukkan ke keranjang.');
        return;
      }
      baseAmount = saleItems.fold<int>(0, (sum, line) => sum + line.subtotal);
    } else if (isInventoryExpense) {
      wholesalePrice = _integer(draft.wholesalePrice.text);
      quantity = _parsedQuantity;
      unitPrice = _integer(draft.unitPrice.text);
      if (wholesalePrice < 1) {
        _message('Harga grosir harus lebih dari 0.');
        return;
      }
      if (quantity <= 0) {
        _message('Kuantitas harus lebih dari 0 dan tidak boleh negatif.');
        return;
      }
      if (unitPrice < 1) {
        _message('Harga per satuan harus lebih dari 0.');
        return;
      }
      unitCost = (wholesalePrice / quantity).round();
      baseAmount = wholesalePrice;
    } else if (usesItemPricing) {
      unitPrice = _integer(draft.unitPrice.text);
      quantity = _parsedQuantity;
      if (quantity <= 0) {
        _message('Kuantitas harus lebih dari 0 dan tidak boleh negatif.');
        return;
      }
      baseAmount = (unitPrice * quantity).round();
    } else {
      baseAmount = _integer(draft.amount.text);
    }

    if (baseAmount < 1) {
      _message('Jumlah transaksi harus lebih dari 0.');
      return;
    }
    final newMemberFee = (_isMembership && draft.memberType == 'Member Baru') ? _newMemberFee : 0;
    final amount = baseAmount + newMemberFee;

    final ok = await _confirmSave(
      category: category,
      draft: draft,
      isProductSale: isProductSale,
      isInventoryExpense: isInventoryExpense,
      usesItemPricing: usesItemPricing,
      saleItems: saleItems,
      wholesalePrice: wholesalePrice,
      unitCost: unitCost,
      unitPrice: unitPrice,
      quantity: quantity,
      baseAmount: baseAmount,
      newMemberFee: newMemberFee,
      amount: amount,
    );
    if (!ok || !mounted) return;

    final trimmedDesc = draft.description.text.trim();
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
      'description': trimmedDesc.isEmpty && _isDescriptionOptional ? '-' : trimmedDesc,
      'reference': null,
    };
    if (isProductSale) {
      payload['items'] = [
        for (final line in saleItems)
          {
            'item_name': line.item.name,
            'quantity': line.qty,
            'unit_revenue': line.item.sellingPrice,
            'unit_cost': line.item.unitCost,
          },
      ];
    } else if (isInventoryExpense) {
      payload['items'] = [
        {
          'item_name': draft.itemName.text.trim(),
          'quantity': quantity,
          'unit_revenue': unitPrice,
          'unit_cost': unitCost,
          'wholesale_price': wholesalePrice,
        },
      ];
    } else if (usesItemPricing) {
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
                onChanged: (value) => setState(() {
                  _categoryId = value;
                  if (value != null) {
                    _lastCategoryByDirection[_direction] = value;
                  }
                }),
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
              if (_isProductSale) ...[
                const SizedBox(height: 12),
                _productSaleTableSection(draft),
                const Divider(height: 22, color: cLine),
              ] else if (_isInventoryExpense) ...[
                const SizedBox(height: 10),
                _inventoryExpenseFields(draft),
              ] else if (_usesItemPricing) ...[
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
                        const Expanded(
                          child: Text('Total Otomatis', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cPrimary)),
                        ),
                        const SizedBox(width: 8),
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
                decoration: InputDecoration(
                  labelText: _isDescriptionOptional ? 'Keterangan (opsional)' : 'Keterangan',
                  border: const OutlineInputBorder(),
                  filled: true,
                  fillColor: cBg,
                  isDense: true,
                ),
                maxLines: 2,
                validator: _isDescriptionOptional
                    ? null
                    : (value) => value == null || value.trim().isEmpty ? 'Keterangan wajib diisi' : null,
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

  Widget _decimalQtyField({
    required TextEditingController controller,
    required String label,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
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
      validator: validator,
    );
  }

  Widget _inventoryExpenseFields(_CategoryDraft draft) {
    final existing = _store.findInventoryItem(draft.itemName.text);
    final wholesale = _integer(draft.wholesalePrice.text);
    final qty = _parseDecimal(draft.quantity.text);
    final sellingPrice = _integer(draft.unitPrice.text);
    final unitCost = (wholesale > 0 && qty > 0) ? (wholesale / qty).round() : 0;
    final margin = (unitCost > 0 && sellingPrice > 0) ? sellingPrice - unitCost : null;
    final options = [for (final item in _store.inventory) item.name];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RawAutocomplete<String>(
          textEditingController: draft.itemName,
          focusNode: _inventoryNameFocus,
          optionsBuilder: (textEditingValue) {
            final q = textEditingValue.text.trim().toLowerCase();
            if (q.isEmpty) return const Iterable<String>.empty();
            return options.where((name) => name.toLowerCase().contains(q));
          },
          onSelected: (selection) => setState(() => draft.itemName.text = selection),
          fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) => TextFormField(
            controller: controller,
            focusNode: focusNode,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Nama barang',
              border: const OutlineInputBorder(),
              filled: true,
              fillColor: cBg,
              isDense: true,
              helperMaxLines: 2,
              helperText: existing != null
                  ? 'Restock • Stok saat ini: ${formatQty(existing.stock)} • Harga jual sebelumnya: ${money(existing.sellingPrice)}'
                  : null,
              helperStyle: const TextStyle(fontSize: 11, color: cPrimary, fontWeight: FontWeight.w600),
            ),
            validator: (value) => value == null || value.trim().isEmpty ? 'Nama barang wajib diisi' : null,
          ),
          optionsViewBuilder: (context, onSelected, iterableOptions) => Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 4,
              color: cCard,
              borderRadius: BorderRadius.circular(8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180, maxWidth: 360),
                child: ListView(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  children: [
                    for (final opt in iterableOptions)
                      ListTile(
                        dense: true,
                        title: Text(opt, style: const TextStyle(fontSize: 13)),
                        onTap: () => onSelected(opt),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: TextFormField(
                controller: draft.wholesalePrice,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Harga grosir (Rp)',
                  helperText: 'Total harga beli',
                  helperStyle: TextStyle(fontSize: 10.5, color: cSub),
                  border: OutlineInputBorder(),
                  prefixText: 'Rp ',
                  filled: true,
                  fillColor: cBg,
                  isDense: true,
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (value) => _integer(value ?? '') < 1 ? 'Wajib > 0' : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: _decimalQtyField(
                controller: draft.quantity,
                label: 'Qty',
                validator: (value) {
                  final raw = (value ?? '').trim();
                  if (raw.isEmpty) return 'Wajib diisi';
                  final parsed = _parseDecimal(raw);
                  if (parsed <= 0) return 'Qty > 0';
                  return null;
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: draft.unitPrice,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Harga per satuan (Rp)',
            helperText: 'Harga jual satuan ke pelanggan',
            helperStyle: TextStyle(fontSize: 10.5, color: cSub),
            border: OutlineInputBorder(),
            prefixText: 'Rp ',
            filled: true,
            fillColor: cBg,
            isDense: true,
          ),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          validator: (value) => _integer(value ?? '') < 1 ? 'Harga satuan > 0' : null,
        ),
        (wholesale > 0 && qty > 0)
            ? Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: (margin != null && margin < 0) ? const Color(0xFFF6E3DF) : cTint,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Text('Total Pengeluaran', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: cText)),
                          ),
                          const SizedBox(width: 8),
                          Text(money(wholesale), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: cExpense)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Text('Modal / satuan', style: TextStyle(fontSize: 11, color: cSub)),
                          ),
                          const SizedBox(width: 8),
                          Text(money(unitCost), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: cText)),
                        ],
                      ),
                      if (margin != null) ...[
                        const SizedBox(height: 2),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Expanded(
                              child: Text('Margin / satuan', style: TextStyle(fontSize: 11, color: cSub)),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${margin >= 0 ? '+' : ''}${money(margin)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: margin >= 0 ? cPrimary : cExpense,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              )
            : const SizedBox.shrink(),
      ],
    );
  }

  Widget _productSaleTableSection(_CategoryDraft draft) {
    final allItems = _store.inventory;
    final query = draft.saleSearch.text.trim().toLowerCase();
    final shownItems = query.isEmpty
        ? allItems
        : allItems.where((i) => i.name.toLowerCase().contains(query)).toList();

    final selected = _selectedSaleItems(draft);
    final overStock = _overStockItems(draft);
    final totalAmount = selected.fold<int>(0, (sum, line) => sum + line.subtotal);
    final totalQty = selected.fold<double>(0, (sum, line) => sum + line.qty);
    final estProfit = selected.fold<double>(
      0,
      (sum, line) => sum + line.qty * (line.item.sellingPrice - line.item.unitCost),
    ).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (allItems.length > 5) ...[
          TextField(
            controller: draft.saleSearch,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Cari nama barang...',
              prefixIcon: Icon(Icons.search, size: 17),
              border: OutlineInputBorder(),
              filled: true,
              fillColor: cBg,
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Container(
          decoration: BoxDecoration(
            color: cBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: overStock.isNotEmpty ? cExpense : cLine),
          ),
          clipBehavior: Clip.antiAlias,
          child: allItems.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 20),
                  child: Column(
                    children: [
                      Icon(Icons.inventory_2_outlined, size: 26, color: cSub),
                      SizedBox(height: 6),
                      Text(
                        'Belum ada barang di persediaan.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: cText),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Catat Pengeluaran → Persediaan terlebih dahulu agar barang & harga jual muncul di tabel ini.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11.5, color: cSub),
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Table header
                    Container(
                      color: const Color(0xFFEBE4D6),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      child: const Row(
                        children: [
                          SizedBox(
                            width: 26,
                            child: Center(
                              child: Icon(Icons.check_box_outlined, size: 14, color: cText),
                            ),
                          ),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'BARANG',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .6, color: cText),
                            ),
                          ),
                          SizedBox(width: 6),
                          SizedBox(
                            width: 74,
                            child: Text(
                              'HARGA',
                              textAlign: TextAlign.right,
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .6, color: cText),
                            ),
                          ),
                          SizedBox(width: 6),
                          SizedBox(
                            width: 58,
                            child: Text(
                              'QTY',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .6, color: cText),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: cLine),
                    if (shownItems.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(14),
                        child: Text(
                          'Barang tidak ditemukan.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: cSub),
                        ),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 280),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: shownItems.length,
                          separatorBuilder: (_, _) => const Divider(height: 1, color: cLine),
                          itemBuilder: (context, index) => _productSaleTableRow(draft, shownItems[index]),
                        ),
                      ),
                  ],
                ),
        ),
        _saleStatusBanner(
          overStock: overStock,
          selected: selected,
          missingQty: _checkedMissingQtyItems(draft),
          totalAmount: totalAmount,
          totalQty: totalQty,
          estProfit: estProfit,
        ),
      ],
    );
  }

  Widget _saleStatusBanner({
    required List<({InventoryItem item, double requested})> overStock,
    required List<({InventoryItem item, double qty, int subtotal})> selected,
    required List<InventoryItem> missingQty,
    required int totalAmount,
    required double totalQty,
    required int estProfit,
  }) {
    if (overStock.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFFF6E3DF),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: cExpense.withAlpha(110)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.error_outline, size: 16, color: cExpense),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Jumlah melebihi stok: ${overStock.map((e) => '${e.item.name} (sisa ${formatQty(e.item.stock)})').join(', ')}. Kurangi Qty sebelum menyimpan.',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: cExpense),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (selected.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: cTint,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Total (${selected.length} barang • ${formatQty(totalQty)} item)',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cPrimary),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    money(totalAmount),
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: cPrimary),
                  ),
                ],
              ),
              if (estProfit != 0) ...[
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text('Estimasi laba kotor', style: TextStyle(fontSize: 11, color: cSub)),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      money(estProfit),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: estProfit >= 0 ? cPrimary : cExpense,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    }
    if (missingQty.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: cOfflineBg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: cOfflineBorder),
          ),
          child: Row(
            children: [
              const Icon(Icons.info_outline, size: 15, color: cOfflineFg),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Isi Qty > 0 untuk: ${missingQty.map((e) => e.name).join(', ')}.',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: cOfflineFg),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _productSaleTableRow(_CategoryDraft draft, InventoryItem item) {
    final qtyCtrl = draft.saleQtyControllerFor(item.key);
    final qtyFocus = draft.saleQtyFocusFor(item.key);
    final isOutOfStock = item.isOutOfStock;
    final isChecked = !isOutOfStock && draft.selectedSaleKeys.contains(item.key);
    final qty = isChecked ? _parseDecimal(qtyCtrl.text) : 0.0;
    final isOverStock = isChecked && qty > item.stock + 0.0001;
    final isValidSelected = isChecked && qty > 0 && !isOverStock;

    return Container(
      key: ValueKey('sale_row_${item.key}'),
      color: isOverStock
          ? const Color(0xFFFBECE9)
          : isValidSelected
              ? const Color(0xFFEEF4EF)
              : isChecked
                  ? const Color(0xFFF7F4EC)
                  : null,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 26,
                height: 26,
                child: Checkbox(
                  value: isChecked,
                  onChanged: isOutOfStock ? null : (v) => _toggleSaleItem(draft, item, v ?? false),
                  activeColor: cPrimary,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: InkWell(
                  onTap: isOutOfStock ? null : () => _toggleSaleItem(draft, item, !isChecked),
                  borderRadius: BorderRadius.circular(4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: isOutOfStock ? cSub : cText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (isOutOfStock)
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
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 74,
                child: Text(
                  money(item.sellingPrice),
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isOutOfStock ? cSub : cText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 58,
                child: TextField(
                  key: ValueKey('sale_qty_${item.key}'),
                  controller: qtyCtrl,
                  focusNode: qtyFocus,
                  enabled: isChecked,
                  onChanged: (_) => setState(() {}),
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    TextInputFormatter.withFunction((oldValue, newValue) {
                      final text = newValue.text;
                      if (text.isEmpty) return newValue;
                      return RegExp(r'^\d*([.,]\d*)?$').hasMatch(text) ? newValue : oldValue;
                    }),
                  ],
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isOverStock ? cExpense : cText,
                  ),
                  decoration: InputDecoration(
                    hintText: isChecked ? '0' : '-',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
                    filled: true,
                    fillColor: isChecked ? Colors.white : cLine.withAlpha(120),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: const BorderSide(color: cLine),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(
                        color: isOverStock
                            ? cExpense
                            : isValidSelected
                                ? cPrimary
                                : cLine,
                        width: (isOverStock || isValidSelected) ? 1.4 : 1,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(
                        color: isOverStock ? cExpense : cPrimary,
                        width: 1.6,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          isOverStock
              ? Padding(
                  padding: const EdgeInsets.only(top: 4, left: 32),
                  child: Text(
                    'Melebihi stok (tersisa ${formatQty(item.stock)})',
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: cExpense),
                  ),
                )
              : const SizedBox.shrink(),
        ],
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
                                  _displayEntryTitle(entry),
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
    final title = _displayEntryTitle(entry);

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