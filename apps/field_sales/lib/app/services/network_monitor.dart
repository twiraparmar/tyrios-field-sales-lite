import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

class NetworkMonitor {
  final _connectivity = Connectivity();
  final _events = StreamController<bool>.broadcast();
  Stream<bool> get changes => _events.stream;
  bool _connected = true;
  bool demoOffline = false;
  bool get online => _connected && !demoOffline;
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  Future<void> start() async {
    _connected = !(await _connectivity.checkConnectivity()).contains(
      ConnectivityResult.none,
    );
    _subscription = _connectivity.onConnectivityChanged.listen((items) {
      _connected = !items.contains(ConnectivityResult.none);
      _events.add(online);
    });
  }

  void toggle() {
    demoOffline = !demoOffline;
    _events.add(online);
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    await _events.close();
  }
}
