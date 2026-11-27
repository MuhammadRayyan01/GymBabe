import 'package:flutter/material.dart';
import 'pages/dashboard_page.dart';
import 'pages/input_page.dart';
import 'services/api_service.dart';
import 'theme.dart';

// Kerangka navigasi: mobile = bottom nav, desktop (>= 850 px) = sidebar di samping
class AppShell extends StatefulWidget {
  final VoidCallback onLogout;
  const AppShell({super.key, required this.onLogout});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0; // 0 = Dashboard, 1 = Input Data
  static const _items = [('Dashboard & Katalog', Icons.grid_view_outlined), ('Input Data', Icons.add_circle_outline)];

  Future<void> _logout() async {
    try {
      await ApiService.instance.logout();
    } finally {
      if (mounted) widget.onLogout();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Halaman dibuat ulang tiap pindah tab, jadi dashboard selalu memuat data terbaru
    final page = _index == 0
        ? DashboardPage(onLogout: _logout, onAdd: () => setState(() => _index = 1))
        : InputPage(onLogout: _logout);

    if (MediaQuery.sizeOf(context).width < 850) {
      return Scaffold(
        body: page,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          backgroundColor: cCard,
          indicatorColor: cTint,
          destinations: [for (final item in _items) NavigationDestination(icon: Icon(item.$2), label: item.$1)],
        ),
      );
    }
    return Scaffold(body: Row(children: [_sidebar(), Expanded(child: page)]));
  }

  Widget _sidebar() => Material(
        color: cCard,
        child: SizedBox(
          width: 256,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: cPrimary, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.fitness_center, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Terra Gym', style: headline(16)),
                  const Text('Management', style: TextStyle(fontSize: 12, color: cSub)),
                ]),
              ]),
              const SizedBox(height: 32),
              for (var i = 0; i < _items.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    selected: _index == i,
                    selectedTileColor: cTint,
                    selectedColor: cPrimary,
                    iconColor: cSub,
                    textColor: cText,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    leading: Icon(_items[i].$2),
                    title: Text(_items[i].$1, style: const TextStyle(fontWeight: FontWeight.w600)),
                    onTap: () => setState(() => _index = i),
                  ),
                ),
              const Spacer(),
              FutureBuilder<String?>(
                future: ApiService.instance.gymName,
                builder: (context, snap) => Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: cLine, borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    const CircleAvatar(radius: 16, backgroundColor: cPrimary, child: Icon(Icons.person, size: 18, color: Colors.white)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(snap.data ?? 'Admin', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      );
}