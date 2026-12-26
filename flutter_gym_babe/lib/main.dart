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
    return MaterialApp(
      title: 'GymBabe POS & Management',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const AppShell(),
    );
  }
}
