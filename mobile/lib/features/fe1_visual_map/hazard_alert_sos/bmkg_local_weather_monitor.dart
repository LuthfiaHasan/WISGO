import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/services/network_gps_monitor_service.dart';
import '../data/destination_repository.dart';
import 'bmkg_weather_coverage.dart';

class BmkgLocalWeatherMonitor extends ChangeNotifier {
  BmkgLocalWeatherMonitor._();

  static final instance = BmkgLocalWeatherMonitor._();

  final _gps = NetworkGpsMonitorService.instance;
  final _repository = DestinationRepository();
  BmkgWeatherCoverage? _coverage;
  Timer? _timer;
  bool _refreshingCoverage = false;
  bool _findingLocation = false;

  bool get refreshingCoverage => _refreshingCoverage;
  bool get findingLocation => _findingLocation;

  LatLng? get position {
    final fixedAt = _gps.lastFixAt;
    return _gps.hasRealOrCachedFix &&
            fixedAt != null &&
            DateTime.now().difference(fixedAt) <= const Duration(minutes: 5)
        ? _gps.currentPosition
        : null;
  }

  BmkgWeatherCoverage? get coverage {
    final data = _coverage;
    return data != null &&
            DateTime.now().difference(data.syncedAt) <= const Duration(minutes: 6)
        ? data
        : null;
  }

  BmkgAreaWarning? get localWarning {
    final location = position;
    return location == null
        ? null
        : coverage?.warningAt(location, DateTime.now());
  }

  bool get _automatedTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  void watch(VoidCallback listener) {
    final alreadyWatching = hasListeners;
    addListener(listener);
    if (alreadyWatching) return;
    _gps.addListener(notifyListeners);
    if (!_automatedTest) {
      _timer = Timer.periodic(const Duration(minutes: 1), (_) => refresh());
    }
    // Both screens render their first frame before refreshing the shared state.
    scheduleMicrotask(() {
      if (hasListeners) refresh();
    });
  }

  void unwatch(VoidCallback listener) {
    removeListener(listener);
    if (hasListeners) return;
    _timer?.cancel();
    _timer = null;
    _gps.removeListener(notifyListeners);
  }

  void refresh({bool requestLocation = false}) {
    final fixedAt = _gps.lastFixAt;
    if (!_automatedTest &&
        !_findingLocation &&
        (requestLocation ||
            position == null ||
            (fixedAt != null &&
                DateTime.now().difference(fixedAt) >=
                    const Duration(minutes: 4)))) {
      unawaited(_refreshLocation(requestLocation));
    }
    if (!_refreshingCoverage) unawaited(_refreshCoverage());
  }

  Future<void> _refreshLocation(bool requestPermission) async {
    _findingLocation = true;
    notifyListeners();
    try {
      await _gps.refreshLocationNow(requestPermission: requestPermission);
    } finally {
      _findingLocation = false;
      notifyListeners();
    }
  }

  Future<void> _refreshCoverage() async {
    _refreshingCoverage = true;
    notifyListeners();
    try {
      _coverage = await _repository.getBMKGWeatherCoverage() ?? _coverage;
    } finally {
      _refreshingCoverage = false;
      notifyListeners();
    }
  }
}
