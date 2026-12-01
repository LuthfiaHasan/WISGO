import 'package:flutter/widgets.dart';

/// Fallback non-web menampilkan background air terjun HD statis.
Widget buildLocationWaterfall360Bg() {
  return Image.asset(
    'assets/images/onboarding_location_bg.jpg',
    fit: BoxFit.cover,
    alignment: Alignment.center,
  );
}
