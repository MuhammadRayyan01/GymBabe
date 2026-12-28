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

const double kButtonRadius = 8.0;
const OutlinedBorder kButtonShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(kButtonRadius)),
);

ThemeData buildAppTheme() {
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: cPrimary),
    scaffoldBackgroundColor: cBg,
    fontFamily: 'NunitoSans',
    visualDensity: VisualDensity.standard,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: kButtonShape),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(shape: kButtonShape),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(shape: kButtonShape),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: kButtonShape),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(shape: kButtonShape),
    ),
    chipTheme: const ChipThemeData(
      shape: kButtonShape,
    ),
  );
}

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

String formatQty(Object? raw) {
  final parsed = raw is num ? raw.toDouble() : (double.tryParse('${raw ?? ''}'.replaceAll(',', '.').trim()) ?? 0);
  final rounded = (parsed * 1000).round() / 1000.0;
  if (rounded == rounded.roundToDouble()) {
    return '${rounded.round()}';
  }
  return rounded.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
}

String entryItemSummary(Map<String, dynamic> entry) {
  final items = (entry['items'] as List?) ?? const [];
  if (items.isEmpty) return '';
  final parts = <String>[];
  for (final raw in items) {
    if (raw is! Map) continue;
    final name = '${raw['item_name'] ?? ''}'.trim();
    if (name.isEmpty) continue;
    parts.add('$name × ${formatQty(raw['quantity'])}');
  }
  return parts.join(', ');
}
