import 'connectivity_monitor_stub.dart'
    if (dart.library.js_interop) 'connectivity_monitor_web.dart' as impl;

abstract class ConnectivityMonitor {
  bool get isOnline;
  Stream<bool> get onStatusChanged;
  void dispose();
}

ConnectivityMonitor createConnectivityMonitor() => impl.createPlatformConnectivityMonitor();
