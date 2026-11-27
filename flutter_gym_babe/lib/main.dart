import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_shell.dart';
import 'pages/login_page.dart';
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
      title: 'Terra Gym Management',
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
  late Future<bool> _signedIn;

  @override
  void initState() {
    super.initState();
    _signedIn = ApiService.instance.isSignedIn;
  }

  void _refresh() => setState(() {
        _signedIn = ApiService.instance.isSignedIn;
      });

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
        future: _signedIn,
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          // Login berhasil -> AppShell (halaman pertamanya Dashboard)
          if (snapshot.data!) return AppShell(onLogout: _refresh);
          return LoginPage(onSignedIn: _refresh);
        },
      );
}