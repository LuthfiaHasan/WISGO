import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

const String _viewType = 'wisgo-location-waterfall-360-pagi';
bool _registered = false;

void _ensureViewFactoryRegistered() {
  if (_registered) return;
  _registered = true;
  ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
    final iframe = web.HTMLIFrameElement()
      ..src = 'waterfall_morning_360.html'
      ..style.border = 'none'
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.borderRadius = '50%'
      ..style.overflow = 'hidden'
      ..style.display = 'block'
      ..setAttribute('title', 'Panorama 360 Air Terjun Ngarai Pagi');
    return iframe;
  });
}

/// Widget Web yang menampilkan pemandangan Three.js 360° air terjun pagi secara langsung.
Widget buildLocationWaterfall360Bg() {
  _ensureViewFactoryRegistered();
  return const HtmlElementView(viewType: _viewType);
}
