import 'package:flutter/material.dart';

import 'app_shell.dart';
import 'services/gym_store.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Mulai hidrasi IndexedDB + revalidasi background seawal mungkin tanpa memblokir render pertama.
  GymStore.instance.init();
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
      visualDensity: VisualDensity.standard,
    );
    return MaterialApp(
      title: 'GymBabe POS & Management',
      debugShowCheckedModeBanner: false,
      theme: base,
      home: const AppShell(),
    );
  }
}
