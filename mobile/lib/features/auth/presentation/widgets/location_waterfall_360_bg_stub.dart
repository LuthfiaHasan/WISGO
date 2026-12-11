import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:webview_flutter/webview_flutter.dart';

/// Widget Mobile (Android & iOS) yang merender scene Three.js `lembah_nusantara_3d.html`
/// di dalam WebView berakselerasi WebGL, dengan fallback aman untuk unit test / desktop.
Widget buildLocationWaterfall360Bg() {
  final isTestEnv = Platform.environment.containsKey('FLUTTER_TEST');
  final isMobilePlatform = Platform.isAndroid || Platform.isIOS;
  if (isTestEnv || !isMobilePlatform) {
    return const _LembahMorningFallbackBackdrop();
  }
  return const _MobileLembah3DWebView();
}

class _LembahMorningFallbackBackdrop extends StatelessWidget {
  const _LembahMorningFallbackBackdrop();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF2B72B8),
            Color(0xFF90CDF4),
            Color(0xFF4C8C4A),
            Color(0xFF2282A8),
          ],
          stops: [0.0, 0.42, 0.72, 1.0],
        ),
      ),
    );
  }
}

class _MobileLembah3DWebView extends StatefulWidget {
  const _MobileLembah3DWebView();

  @override
  State<_MobileLembah3DWebView> createState() => _MobileLembah3DWebViewState();
}

class _MobileLembah3DWebViewState extends State<_MobileLembah3DWebView> {
  WebViewController? _controller;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _initThreeJsWebView();
  }

  Future<void> _initThreeJsWebView() async {
    try {
      final htmlContent =
          await rootBundle.loadString('assets/html/lembah_nusantara_3d.html');
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.transparent)
        ..setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: (request) {
              final url = request.url.trim().toLowerCase();
              if (url == 'about:blank' ||
                  url.startsWith('https://cdn.jsdelivr.net/')) {
                return NavigationDecision.navigate;
              }
              return NavigationDecision.prevent;
            },
          ),
        );

      await controller.loadHtmlString(
        htmlContent,
        baseUrl: 'https://cdn.jsdelivr.net/',
      );

      if (!mounted) return;
      setState(() {
        _controller = controller;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _hasError = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_hasError || controller == null) {
      return const _LembahMorningFallbackBackdrop();
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        const _LembahMorningFallbackBackdrop(),
        WebViewWidget(
          controller: controller,
          gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
            Factory<OneSequenceGestureRecognizer>(
              () => EagerGestureRecognizer(),
            ),
          },
        ),
      ],
    );
  }
}
