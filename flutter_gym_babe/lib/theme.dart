import 'package:flutter/material.dart';

// Palet Terra (dari DESIGN.md wireframe)
const cPrimary = Color(0xFF4A7C59);
const cTertiary = Color(0xFF705C30);
const cExpense = Color(0xFFB45345);
const cText = Color(0xFF2E3230);
const cSub = Color(0xFF686D68);
const cBg = Color(0xFFFAF6F0);
const cCard = Color(0xFFF4EFE5);
const cLine = Color(0xFFE6DFD0);
const cTint = Color(0x264A7C59);

// Status jaringan & sync
const cOnlineBg = Color(0xFFE3F2E8);
const cOnlineFg = Color(0xFF1F6B3B);
const cOfflineBg = Color(0xFFFFF1D6);
const cOfflineFg = Color(0xFF9A5B00);
const cOfflineBorder = Color(0xFFE6A23C);
const cSyncBg = Color(0xFFE3EEF5);
const cSyncFg = Color(0xFF205A7A);

const double kMobileBreakpoint = 768.0;
const double kDesktopPosBreakpoint = 1024.0;

const methodLabel = {'cash': 'Tunai', 'transfer': 'Transfer', 'card': 'Kartu', 'other': 'Lainnya'};

TextStyle headline(double size) => TextStyle(
      fontFamily: 'Literata',
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: cText,
    );

String money(dynamic value) {
  final n = int.tryParse('$value') ?? 0;
  final digits = n.abs().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '${n < 0 ? '-' : ''}Rp $digits';
}

String shortDate(String? value) {
  if (value == null || value.isEmpty) return '-';
  final date = DateTime.tryParse(value)?.toLocal();
  if (date == null) return value;
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
}

String shortDateTime(String? value) {
  if (value == null || value.isEmpty) return '-';
  final date = DateTime.tryParse(value)?.toLocal();
  if (date == null) return value;
  final d = date.day.toString().padLeft(2, '0');
  final m = date.month.toString().padLeft(2, '0');
  final hh = date.hour.toString().padLeft(2, '0');
  final mm = date.minute.toString().padLeft(2, '0');
  return '$d/$m/${date.year} $hh:$mm';
}

String shortTime(String? value) {
  if (value == null || value.isEmpty) return '-';
  final date = DateTime.tryParse(value)?.toLocal();
  if (date == null) return value;
  final hh = date.hour.toString().padLeft(2, '0');
  final mm = date.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

String entryCreatedAt(Map<String, dynamic> entry) =>
    '${entry['created_at'] ?? entry['occurred_at'] ?? ''}';

String entryItemSummary(Map<String, dynamic> entry) {
  final items = (entry['items'] as List?) ?? const [];
  if (items.isEmpty || items.first is! Map) return '';
  final item = items.first as Map;
  final name = '${item['item_name'] ?? ''}'.trim();
  if (name.isEmpty) return '';
  final qty = double.tryParse('${item['quantity']}') ?? 0;
  final qtyText = qty == qty.roundToDouble() ? '${qty.round()}' : qty.toStringAsFixed(2);
  return '$name × $qtyText';
}
