import 'package:flutter/material.dart';
import 'app_shell.dart';
import 'theme.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: cPrimary),
      scaffoldBackgroundColor: cBg,
      fontFamily: 'NunitoSans',
    );
    return MaterialApp(
      title: 'GymBabe Management',
      debugShowCheckedModeBanner: false,
      theme: base,
      home: const AppShell(),
    );
  }
}
