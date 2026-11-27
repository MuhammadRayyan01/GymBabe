import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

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

const methodLabel = {'cash': 'Tunai', 'transfer': 'Transfer', 'card': 'Kartu', 'other': 'Lainnya'};

TextStyle headline(double size) => GoogleFonts.literata(fontSize: size, fontWeight: FontWeight.w700, color: cText);

String money(dynamic value) {
  final n = int.tryParse('$value') ?? 0;
  final digits = n.abs().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '${n < 0 ? '-' : ''}Rp $digits';
}

String shortDate(String value) {
  final date = DateTime.tryParse(value)?.toLocal();
  if (date == null) return value;
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
}