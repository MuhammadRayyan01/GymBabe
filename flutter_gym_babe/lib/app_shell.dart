import 'package:flutter/material.dart';

import 'pages/backup_page.dart';
import 'pages/dashboard_page.dart';
import 'pages/input_page.dart';
import 'services/gym_store.dart';
import 'theme.dart';
import 'widgets/product_tour.dart';

enum _GuideMode { none, tutorial, help }

class _NavItem {
  final String title;
  final String shortLabel;
  final Widget icon;
  final Widget activeIcon;
  final IconData iconData;
  final IconData activeIconData;

  const _NavItem({
    required this.title,
    required this.shortLabel,
    required this.icon,
    required this.activeIcon,
    required this.iconData,
    required this.activeIconData,
  });
}

/// Adaptive POS Shell:
/// - `< 768px` (Mobile): Bottom Navigation Bar + compact mobile top header
/// - `768px – 1023px` (Tablet): Compact Navigation Rail + POS top header
/// - `>= 1024px` (Desktop POS): Fixed left sidebar + compact POS header with quick search & network badge
///
/// Uses [IndexedStack] backed by [GymStore] so tab navigation is instantaneous with zero full-screen spinners.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _tourKeys = TourKeys();
  final _searchCtrl = TextEditingController();
  final _store = GymStore.instance;

  int _index = 0; // 0 = Dashboard & Katalog, 1 = Input Data, 2 = Backup & Data
  _GuideMode _guideMode = _GuideMode.none;
  int _guideStep = 0;
  bool _mobileSearchOpen = false;

  static const _items = [
    _NavItem(
      title: 'Dashboard & Katalog',
      shortLabel: 'Dashboard',
      icon: Icon(Icons.grid_view_outlined),
      activeIcon: Icon(Icons.grid_view_rounded, color: cPrimary),
      iconData: Icons.grid_view_outlined,
      activeIconData: Icons.grid_view_rounded,
    ),
    _NavItem(
      title: 'Input Data',
      shortLabel: 'Kasir / Input',
      icon: Icon(Icons.point_of_sale_outlined),
      activeIcon: Icon(Icons.point_of_sale, color: cPrimary),
      iconData: Icons.point_of_sale_outlined,
      activeIconData: Icons.point_of_sale,
    ),
    _NavItem(
      title: 'Backup & Data',
      shortLabel: 'Cloud & Backup',
      icon: Icon(Icons.cloud_sync_outlined),
      activeIcon: Icon(Icons.cloud_done_outlined, color: cPrimary),
      iconData: Icons.cloud_sync_outlined,
      activeIconData: Icons.cloud_done_outlined,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _store.init();
    _searchCtrl.text = _store.quickSearch;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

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

  Future<void> _manualRefresh() async {
    if (_store.isCloudConfigured) {
      final res = await _store.syncWithCloud();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message), duration: const Duration(seconds: 2)),
      );
    } else {
      await _store.refreshFromLocal(alsoSyncCloud: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Data lokal (${_store.storageEngine}) diperbarui.'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _clearSearch() {
    _searchCtrl.clear();
    _store.setQuickSearch('');
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isMobile = width < kMobileBreakpoint;
    final isDesktopPos = width >= kDesktopPosBreakpoint;
    final guideActive = _guideMode != _GuideMode.none;

    // IndexedStack menjaga state tiap tab tetap hidup -> 0ms pindah menu tanpa spinner!
    final bodyStack = IndexedStack(
      index: _index,
      children: [
        DashboardPage(
          onAdd: () => setState(() => _index = 1),
          onStartTutorial: _startTutorial,
          onOpenHelp: _openHelp,
          tourKeys: _tourKeys,
        ),
        InputPage(tourKeys: _tourKeys),
        BackupPage(tourKeys: _tourKeys),
      ],
    );

    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final Widget scaffold;
        if (isMobile) {
          scaffold = Scaffold(
            backgroundColor: cBg,
            appBar: _mobileAppBar(),
            body: Column(
              children: [
                if (_store.isSyncing)
                  const LinearProgressIndicator(
                    minHeight: 2,
                    backgroundColor: cLine,
                    valueColor: AlwaysStoppedAnimation<Color>(cPrimary),
                  ),
                if (!_store.isOnline) _offlineSlimBanner(),
                Expanded(child: bodyStack),
              ],
            ),
            bottomNavigationBar: NavigationBar(
              key: _tourKeys.nav,
              selectedIndex: _index,
              height: 70,
              onDestinationSelected: (i) => setState(() => _index = i),
              backgroundColor: cCard,
              indicatorColor: cTint,
              destinations: [
                for (final item in _items)
                  NavigationDestination(
                    icon: item.icon,
                    selectedIcon: item.activeIcon,
                    label: item.shortLabel,
                  ),
              ],
            ),
          );
        } else {
          scaffold = Scaffold(
            backgroundColor: cBg,
            body: Row(
              children: [
                isDesktopPos ? _desktopSidebar() : _tabletRail(),
                const VerticalDivider(width: 1, thickness: 1, color: cLine),
                Expanded(
                  child: Column(
                    children: [
                      _desktopTopHeader(isDesktopPos: isDesktopPos),
                      if (_store.isSyncing)
                        const LinearProgressIndicator(
                          minHeight: 2,
                          backgroundColor: cLine,
                          valueColor: AlwaysStoppedAnimation<Color>(cPrimary),
                        ),
                      Expanded(child: bodyStack),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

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
      },
    );
  }

  PreferredSizeWidget _mobileAppBar() {
    if (_mobileSearchOpen) {
      return AppBar(
        backgroundColor: cCard,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Tutup pencarian',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            setState(() => _mobileSearchOpen = false);
            _clearSearch();
          },
        ),
        title: TextField(
          controller: _searchCtrl,
          autofocus: true,
          onChanged: _store.setQuickSearch,
          decoration: const InputDecoration(
            hintText: 'Cari member, KTP, produk, transaksi...',
            border: InputBorder.none,
            isDense: true,
          ),
          style: const TextStyle(fontSize: 14, color: cText),
        ),
        actions: [
          if (_store.quickSearch.isNotEmpty)
            IconButton(
              tooltip: 'Bersihkan',
              icon: const Icon(Icons.close, size: 18),
              onPressed: _clearSearch,
            ),
        ],
      );
    }

    return AppBar(
      backgroundColor: cCard,
      surfaceTintColor: Colors.transparent,
      titleSpacing: 14,
      title: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: cPrimary, borderRadius: BorderRadius.circular(8)),
            child: const Icon(Icons.fitness_center, color: Colors.white, size: 17),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              _items[_index].shortLabel,
              style: headline(16),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          _networkBadge(compact: true),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Cari cepat',
          icon: Icon(
            Icons.search,
            color: _store.quickSearch.isNotEmpty ? cPrimary : cText,
          ),
          onPressed: () => setState(() => _mobileSearchOpen = true),
        ),
        IconButton(
          tooltip: _store.isCloudConfigured ? 'Sinkronkan Cloud' : 'Muat ulang',
          icon: const Icon(Icons.sync, size: 20),
          onPressed: _store.isSyncing ? null : _manualRefresh,
        ),
        _profileMenu(),
        const SizedBox(width: 6),
      ],
    );
  }

  Widget _offlineSlimBanner() => Container(
        width: double.infinity,
        color: cOfflineBg,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          children: [
            const Icon(Icons.cloud_off, size: 15, color: cOfflineFg),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _store.pendingSyncCount > 0
                    ? 'Mode Offline - Menampilkan data terakhir (${_store.pendingSyncCount} antrean sync)'
                    : 'Mode Offline - Menampilkan data terakhir',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cOfflineFg),
              ),
            ),
          ],
        ),
      );

  Widget _desktopTopHeader({required bool isDesktopPos}) => Container(
        height: 58,
        padding: EdgeInsets.symmetric(horizontal: isDesktopPos ? 16 : 12),
        decoration: const BoxDecoration(
          color: cCard,
          border: Border(bottom: BorderSide(color: cLine)),
        ),
        child: Row(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: isDesktopPos ? 210 : 160),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _items[_index].title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: headline(15.5),
                  ),
                  Text(
                    '${_store.entries.length} transaksi • ${_store.knownMemberKtps.length} KTP',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: cSub),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: SizedBox(
                  height: 36,
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: _store.setQuickSearch,
                    style: const TextStyle(fontSize: 13, color: cText),
                    decoration: InputDecoration(
                      hintText: 'Cari member, KTP, produk, keterangan...',
                      hintStyle: const TextStyle(fontSize: 12.5, color: cSub),
                      prefixIcon: const Icon(Icons.search, size: 18, color: cSub),
                      suffixIcon: _store.quickSearch.isNotEmpty
                          ? IconButton(
                              tooltip: 'Bersihkan pencarian',
                              padding: EdgeInsets.zero,
                              icon: const Icon(Icons.close, size: 16, color: cSub),
                              onPressed: _clearSearch,
                            )
                          : null,
                      filled: true,
                      fillColor: cBg,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: cLine),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: cLine),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: cPrimary, width: 1.4),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              flex: 0,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: isDesktopPos ? 280 : 140),
                child: _networkBadge(compact: !isDesktopPos),
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              tooltip: _store.isCloudConfigured ? 'Sinkronkan dengan Supabase' : 'Refresh cache lokal',
              visualDensity: VisualDensity.compact,
              onPressed: _store.isSyncing ? null : _manualRefresh,
              icon: const Icon(Icons.sync, size: 19, color: cText),
            ),
            if (isDesktopPos && _index != 1) ...[
              const SizedBox(width: 4),
              FilledButton.icon(
                onPressed: () => setState(() => _index = 1),
                icon: const Icon(Icons.add, size: 15),
                label: const Text('Transaksi', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                style: FilledButton.styleFrom(
                  backgroundColor: cPrimary,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  minimumSize: const Size(0, 34),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
            const SizedBox(width: 6),
            _profileMenu(),
          ],
        ),
      );

  Widget _networkBadge({required bool compact}) {
    final online = _store.isOnline;
    final syncing = _store.isSyncing;
    final cloud = _store.isCloudConfigured;
    final pending = _store.pendingSyncCount;

    final Color bg;
    final Color fg;
    final Color border;
    final IconData icon;
    final String label;

    if (!online) {
      bg = cOfflineBg;
      fg = cOfflineFg;
      border = cOfflineBorder;
      icon = Icons.wifi_off_rounded;
      label = compact
          ? 'Offline'
          : (pending > 0
              ? 'Mode Offline - Data terakhir ($pending antrean)'
              : 'Mode Offline - Menampilkan data terakhir');
    } else if (syncing) {
      bg = cSyncBg;
      fg = cSyncFg;
      border = cSyncFg.withAlpha(80);
      icon = Icons.sync;
      label = compact ? 'Sync...' : 'Menyinkronkan Cloud...';
    } else if (cloud) {
      bg = cOnlineBg;
      fg = cOnlineFg;
      border = cOnlineFg.withAlpha(70);
      icon = Icons.cloud_done_outlined;
      label = compact
          ? 'Online'
          : (pending > 0 ? 'Online • $pending menunggu sync' : 'Online • Cloud');
    } else {
      bg = cOnlineBg;
      fg = cOnlineFg;
      border = cOnlineFg.withAlpha(70);
      icon = Icons.check_circle_outline;
      label = compact ? 'Online' : 'Online • ${_store.storageEngine}';
    }

    return Tooltip(
      message: !online
          ? 'Koneksi internet terputus. Aplikasi otomatis menampilkan data terakhir dari ${_store.storageEngine}.'
          : cloud
              ? (_store.lastSyncedAt != null
                  ? 'Terhubung ke Supabase Cloud • Sync terakhir ${shortDateTime(_store.lastSyncedAt)}'
                  : 'Terhubung ke Supabase Cloud')
              : 'Online • Penyimpanan lokal ${_store.storageEngine}. Hubungkan Supabase di tab Backup & Data untuk sync multi-perangkat.',
      child: InkWell(
        onTap: () => setState(() => _index = 2),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 11, vertical: 5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _profileMenu() => PopupMenuButton<String>(
        tooltip: 'Menu panduan & bantuan',
        color: cCard,
        offset: const Offset(0, 42),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: cLine),
        ),
        onSelected: (value) {
          if (value == 'tutorial') {
            _startTutorial();
          } else if (value == 'help') {
            _openHelp();
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem<String>(
            value: 'tutorial',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.play_circle_outline, size: 18, color: cPrimary),
                SizedBox(width: 10),
                Text('Tutorial', style: TextStyle(fontWeight: FontWeight.w600, color: cText)),
              ],
            ),
          ),
          PopupMenuItem<String>(
            value: 'help',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.help_outline, size: 18, color: cTertiary),
                SizedBox(width: 10),
                Text('Help', style: TextStyle(fontWeight: FontWeight.w600, color: cText)),
              ],
            ),
          ),
        ],
        child: const CircleAvatar(
          radius: 15,
          backgroundColor: cPrimary,
          child: Icon(Icons.person, size: 17, color: Colors.white),
        ),
      );

  Widget _tabletRail() => NavigationRail(
        key: _tourKeys.nav,
        selectedIndex: _index,
        backgroundColor: cCard,
        indicatorColor: cTint,
        labelType: NavigationRailLabelType.all,
        leading: Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 16),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: cPrimary, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.fitness_center, color: Colors.white, size: 20),
          ),
        ),
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final item in _items)
            NavigationRailDestination(
              icon: item.icon,
              selectedIcon: item.activeIcon,
              label: Text(item.shortLabel, style: const TextStyle(fontSize: 11)),
            ),
        ],
      );

  Widget _desktopSidebar() => Material(
        key: _tourKeys.nav,
        color: cCard,
        child: SizedBox(
          width: 236,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(color: cPrimary, borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.fitness_center, color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('GymBabe', style: headline(16)),
                          Text(
                            _store.isCloudConfigured ? 'POS • Cloud Sync' : 'POS • Offline PWA',
                            style: const TextStyle(fontSize: 11, color: cSub),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Padding(
                  padding: EdgeInsets.only(left: 10, bottom: 6),
                  child: Text(
                    'OPERASIONAL KASIR',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1, color: cSub),
                  ),
                ),
                for (var i = 0; i < _items.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      selected: _index == i,
                      selectedTileColor: cTint,
                      selectedColor: cPrimary,
                      iconColor: cSub,
                      textColor: cText,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      leading: Icon(_index == i ? _items[i].activeIconData : _items[i].iconData, size: 20),
                      title: Text(
                        _items[i].title,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                      onTap: () => setState(() => _index = i),
                    ),
                  ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: cLine),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _store.isCloudConfigured
                                ? (_store.isOnline ? Icons.cloud_done_outlined : Icons.cloud_off)
                                : Icons.storage_outlined,
                            size: 16,
                            color: !_store.isOnline ? cOfflineFg : cPrimary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _store.gymName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: cText),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _store.isCloudConfigured
                            ? (_store.lastSyncedAt != null
                                ? 'Supabase • ${shortTime(_store.lastSyncedAt)}'
                                : 'Supabase • Siap sinkron')
                            : 'Cache ${_store.storageEngine} aktif',
                        style: const TextStyle(fontSize: 11, color: cSub),
                      ),
                      if (_store.pendingSyncCount > 0) ...[
                        const SizedBox(height: 4),
                        Text(
                          '${_store.pendingSyncCount} data di antrean offline',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cOfflineFg),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}