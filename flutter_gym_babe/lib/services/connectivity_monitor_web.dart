import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'connectivity_monitor.dart';

class _WebConnectivityMonitor implements ConnectivityMonitor {
  final _controller = StreamController<bool>.broadcast();
  late final JSFunction _onOnline;
  late final JSFunction _onOffline;
  bool _online = true;

  _WebConnectivityMonitor() {
    try {
      _online = web.window.navigator.onLine;
    } catch (_) {
      _online = true;
    }
    _onOnline = (web.Event _) {
      if (!_online) {
        _online = true;
        if (!_controller.isClosed) _controller.add(true);
      }
    }.toJS;
    _onOffline = (web.Event _) {
      if (_online) {
        _online = false;
        if (!_controller.isClosed) _controller.add(false);
      }
    }.toJS;
    web.window.addEventListener('online', _onOnline);
    web.window.addEventListener('offline', _onOffline);
  }

  @override
  bool get isOnline {
    try {
      _online = web.window.navigator.onLine;
    } catch (_) {}
    return _online;
  }

  @override
  Stream<bool> get onStatusChanged => _controller.stream;

  @override
  void dispose() {
    web.window.removeEventListener('online', _onOnline);
    web.window.removeEventListener('offline', _onOffline);
    _controller.close();
  }
}

ConnectivityMonitor createPlatformConnectivityMonitor() => _WebConnectivityMonitor();
