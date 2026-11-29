import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_shell.dart';
import 'services/api_service.dart';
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
    );
    return MaterialApp(
      title: 'GymBabe Management',
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(textTheme: GoogleFonts.nunitoSansTextTheme(base.textTheme)),
      home: const AppGate(),
    );
  }
}

class AppGate extends StatefulWidget {
  const AppGate({super.key});
  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> {
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  Future<void> _connect() async {
    setState(() {
      _ready = false;
      _error = null;
    });
    try {
      await ApiService.instance.ensureSession();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Tidak dapat terhubung ke server. Periksa koneksi internet Anda lalu coba lagi.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return const AppShell();
    return Scaffold(
      backgroundColor: cBg,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.fitness_center, size: 48, color: cPrimary),
                const SizedBox(height: 16),
                Text('GymBabe', style: headline(24)),
                const SizedBox(height: 16),
                if (_error == null) ...[
                  const CircularProgressIndicator(color: cPrimary),
                  const SizedBox(height: 12),
                  const Text('Membuka aplikasi...', style: TextStyle(color: cSub)),
                ] else ...[
                  Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: cExpense)),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _connect,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Coba Lagi'),
                    style: FilledButton.styleFrom(backgroundColor: cPrimary, padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
