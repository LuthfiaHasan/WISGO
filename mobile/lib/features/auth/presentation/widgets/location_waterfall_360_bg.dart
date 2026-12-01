import 'package:flutter/widgets.dart';

import 'location_waterfall_360_bg_stub.dart'
    if (dart.library.js_interop) 'location_waterfall_360_bg_web.dart'
    as impl;

/// Background 360° air terjun pagi (Web Three.js + fallback gambar HD).
class LocationWaterfall360Bg extends StatelessWidget {
  const LocationWaterfall360Bg({super.key});

  @override
  Widget build(BuildContext context) {
    return impl.buildLocationWaterfall360Bg();
  }
}
