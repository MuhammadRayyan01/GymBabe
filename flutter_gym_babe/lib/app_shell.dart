import 'package:flutter/material.dart';
import 'pages/backup_page.dart';
import 'pages/dashboard_page.dart';
import 'pages/input_page.dart';
import 'services/local_store.dart';
import 'theme.dart';
import 'widgets/product_tour.dart';

enum _GuideMode { none, tutorial, help }

// Kerangka navigasi: mobile = bottom nav, desktop (>= 850 px) = sidebar di samping
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _tourKeys = TourKeys();
  int _index = 0; // 0 = Dashboard, 1 = Input Data, 2 = Backup & Data
  _GuideMode _guideMode = _GuideMode.none;
  int _guideStep = 0;

  static const _items = [
    ('Dashboard & Katalog', Icons.grid_view_outlined),
    ('Input Data', Icons.add_circle_outline),
    ('Backup & Data', Icons.backup_outlined),
  ];

  void _startTutorial() {
    setState(() {
      _guideMode = _GuideMode.tutorial;
      _guideStep = 0;
      _index = spotlightTutorialSteps.first.tabIndex;
    });
  }

  void _openHelp() {
    setState(() {
      _guideMode = _GuideMode.help;
      _guideStep = 0;
      _index = helpGuideSteps.first.tabIndex;
    });
  }

  void _setTutorialStep(int step) {
    final clamped = step.clamp(0, spotlightTutorialSteps.length - 1);
    setState(() {
      _guideStep = clamped;
      _index = spotlightTutorialSteps[clamped].tabIndex;
    });
  }

  void _setHelpStep(int step) {
    final clamped = step.clamp(0, helpGuideSteps.length - 1);
    setState(() {
      _guideStep = clamped;
      _index = helpGuideSteps[clamped].tabIndex;
    });
  }

  void _closeGuide() {
    setState(() {
      _guideMode = _GuideMode.none;
      _index = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Halaman dibuat ulang tiap pindah tab, jadi dashboard selalu memuat data terbaru
    final page = switch (_index) {
      0 => DashboardPage(
          onAdd: () => setState(() => _index = 1),
          onStartTutorial: _startTutorial,
          onOpenHelp: _openHelp,
          tourKeys: _tourKeys,
        ),
      1 => InputPage(tourKeys: _tourKeys),
      _ => BackupPage(tourKeys: _tourKeys),
    };

    final guideActive = _guideMode != _GuideMode.none;
    final scaffold = MediaQuery.sizeOf(context).width < 850
        ? Scaffold(
            body: page,
            bottomNavigationBar: NavigationBar(
              key: _tourKeys.nav,
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              backgroundColor: cCard,
              indicatorColor: cTint,
              destinations: [
                for (final item in _items)
                  NavigationDestination(icon: Icon(item.$2), label: item.$1),
              ],
            ),
          )
        : Scaffold(body: Row(children: [_sidebar(), Expanded(child: page)]));

    return Stack(
      children: [
        IgnorePointer(ignoring: guideActive, child: scaffold),
        if (_guideMode == _GuideMode.tutorial)
          SpotlightTutorialOverlay(
            tourKeys: _tourKeys,
            stepIndex: _guideStep,
            onStepChanged: _setTutorialStep,
            onClose: _closeGuide,
          )
        else if (_guideMode == _GuideMode.help)
          HelpGuideOverlay(
            stepIndex: _guideStep,
            onStepChanged: _setHelpStep,
            onClose: _closeGuide,
          ),
      ],
    );
  }

  Widget _sidebar() => Material(
        key: _tourKeys.nav,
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
                  Text('GymBabe', style: headline(16)),
                  const Text('Management • Offline', style: TextStyle(fontSize: 12, color: cSub)),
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
              FutureBuilder<String>(
                future: LocalStore.instance.gymName,
                builder: (context, snap) => Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: cLine, borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    const CircleAvatar(radius: 16, backgroundColor: cPrimary, child: Icon(Icons.offline_pin, size: 18, color: Colors.white)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(snap.data ?? 'GymBabe', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          const Text('Penyimpanan Lokal', style: TextStyle(fontSize: 11, color: cSub)),
                        ],
                      ),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      );
}