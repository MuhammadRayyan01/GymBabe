import 'dart:async';

import 'connectivity_monitor.dart';

class _StubConnectivityMonitor implements ConnectivityMonitor {
  final _controller = StreamController<bool>.broadcast();
  final bool _online = true;

  @override
  bool get isOnline => _online;

  @override
  Stream<bool> get onStatusChanged => _controller.stream;

  @override
  void dispose() {
    _controller.close();
  }
}

ConnectivityMonitor createPlatformConnectivityMonitor() => _StubConnectivityMonitor();
