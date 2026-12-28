import 'package:flutter/material.dart';

import '../theme.dart';

Future<void> showEntryDetailDialog(BuildContext context, Map<String, dynamic> entry) {
  final isIncome = entry['direction'] == 'income';
  final category = (entry['category'] as Map?)?['name']?.toString() ?? '-';
  final method = methodLabel[entry['payment_method']] ?? '${entry['payment_method'] ?? '-'}';
  final occurredStr = '${entry['occurred_at'] ?? ''}';
  final createdStr = entryCreatedAt(entry);
  final occurredDate = shortDate(occurredStr);
  final createdDate = shortDate(createdStr);
  final dateDiffers = occurredDate != createdDate && occurredDate != '-' && createdDate != '-';
  final items = ((entry['items'] as List?) ?? const []).whereType<Map>().toList();
  final isPersediaan = !isIncome && category.trim().toLowerCase() == 'persediaan';

  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: cBg,
      title: Row(
        children: [
          Icon(
            isIncome ? Icons.south_west : Icons.north_east,
            color: isIncome ? cPrimary : cExpense,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Detail Transaksi', style: headline(18)),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Highlight audit timestamp block for shift verification
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: dateDiffers ? const Color(0xFFFFF3E0) : const Color(0xFFE8F1E9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: dateDiffers ? const Color(0xFFE6A23C) : cPrimary.withAlpha(80),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.schedule,
                          size: 16,
                          color: dateDiffers ? const Color(0xFF9A6700) : cPrimary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Waktu Diinput ke Sistem',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: dateDiffers ? const Color(0xFF9A6700) : cPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      shortDateTime(createdStr),
                      style: headline(16).copyWith(color: cText),
                    ),
                    if (dateDiffers) ...[
                      const SizedBox(height: 4),
                      const Text(
                        'Catatan: Tanggal transaksi berbeda dengan tanggal saat data diinput.',
                        style: TextStyle(fontSize: 11, color: Color(0xFF9A6700)),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _detailRow('Jenis', isIncome ? 'Pemasukan' : 'Pengeluaran'),
              _detailRow('Kategori', category),
              if ((entry['member_type'] ?? '').toString().trim().isNotEmpty)
                _detailRow('Status Member', '${entry['member_type']}'),
              if ((entry['member_ktp'] ?? '').toString().trim().isNotEmpty)
                _detailRow('No. KTP', '${entry['member_ktp']}'),
              _detailRow('Jumlah', money(entry['amount']), bold: true),
              _detailRow('Metode', method),
              _detailRow('Tanggal Transaksi', occurredDate),
              _detailRow('Keterangan', '${entry['description'] ?? '-'}'),
              if (items.isNotEmpty) ...[
                const Divider(height: 20, color: cLine),
                Text(
                  items.length > 1 ? 'Detail Barang (${items.length} item)' : 'Detail Barang',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cSub),
                ),
                const SizedBox(height: 6),
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const Divider(height: 14, color: cLine),
                  ..._buildItemRows(items[i], isIncome: isIncome, isPersediaan: isPersediaan),
                ],
              ],
              const Divider(height: 20, color: cLine),
              Text(
                'ID: ${entry['id'] ?? '-'}',
                style: const TextStyle(fontSize: 11, color: cSub),
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: cPrimary),
          onPressed: () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
      ],
    ),
  );
}

Widget _detailRow(String label, String value, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label, style: const TextStyle(fontSize: 13, color: cSub)),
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

List<Widget> _buildItemRows(Map raw, {required bool isIncome, required bool isPersediaan}) {
  final qty = double.tryParse('${raw['quantity']}') ?? 0;
  final unitRev = int.tryParse('${raw['unit_revenue']}') ?? 0;
  final unitCost = int.tryParse('${raw['unit_cost']}') ?? 0;
  final wholesale = int.tryParse('${raw['wholesale_price']}') ?? 0;

  if (isPersediaan) {
    final totalCost = wholesale > 0 ? wholesale : (unitCost > 0 ? (unitCost * qty).round() : 0);
    return [
      _detailRow('Nama Barang', '${raw['item_name'] ?? '-'}'),
      _detailRow('Kuantitas', formatQty(qty)),
      if (totalCost > 0) _detailRow('Harga Grosir', money(totalCost), bold: true),
      if (unitCost > 0) _detailRow('Modal / Satuan', money(unitCost)),
      _detailRow('Harga Jual / Satuan', money(unitRev)),
    ];
  }

  final subtotal = (qty * unitRev).round();
  final profit = isIncome && unitCost > 0 ? (qty * (unitRev - unitCost)).round() : null;
  return [
    _detailRow('Nama Barang', '${raw['item_name'] ?? '-'}'),
    _detailRow('Kuantitas', formatQty(qty)),
    _detailRow(isIncome ? 'Harga Satuan' : 'Harga Barang', money(unitRev)),
    _detailRow(isIncome ? 'Subtotal' : 'Total', money(subtotal), bold: true),
    if (profit != null) _detailRow('Laba Item', money(profit)),
  ];
}