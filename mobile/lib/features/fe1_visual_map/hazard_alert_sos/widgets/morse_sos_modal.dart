import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rancakin_mobile/core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';

enum _TorchMode { morseSos, steadyLight }

/// Modal Darurat 100% Offline: Senter LED Fisik Pola Morse SOS (· · · — — — · · ·)
/// - Mengendalikan lampu LED senter belakang HP asli melalui Android CameraManager (tanpa internet)
/// - Layar tetap gelap tenang agar hemat baterai & tidak menyilaukan mata pengguna
/// - Dilengkapi tombol pindah ke mode "Senter Nyala Terus" untuk penerangan darurat
/// - Otomatis fallback ke kedipan layar jika dibuka di Web / perangkat tanpa lampu flash
class MorseSosModal extends StatefulWidget {
  const MorseSosModal({super.key});

  @override
  State<MorseSosModal> createState() => _MorseSosModalState();
}

class _MorseSosModalState extends State<MorseSosModal> {
  static const MethodChannel _torchChannel =
      MethodChannel('com.rancakin.wisgo/torch');

  bool _isLightOn = false;
  bool _hasHardwareTorch = false;
  bool _hardwareChecked = false;
  _TorchMode _mode = _TorchMode.morseSos;
  String _currentMorseStep = 'S (· · ·)';
  Timer? _morseTimer;
  int _stepIndex = 0;

  bool get _isAutomatedWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  // Pola Morse SOS: 3 dot, 3 dash, 3 dot (on/off dalam satuan waktu ms)
  final List<_MorseTiming> _timings = const [
    // S: dot dot dot
    _MorseTiming(true, 200, 'S (· · ·)'),
    _MorseTiming(false, 140, 'S (· · ·)'),
    _MorseTiming(true, 200, 'S (· · ·)'),
    _MorseTiming(false, 140, 'S (· · ·)'),
    _MorseTiming(true, 200, 'S (· · ·)'),
    _MorseTiming(false, 380, 'Jeda Huruf'),

    // O: dash dash dash
    _MorseTiming(true, 560, 'O (— — —)'),
    _MorseTiming(false, 140, 'O (— — —)'),
    _MorseTiming(true, 560, 'O (— — —)'),
    _MorseTiming(false, 140, 'O (— — —)'),
    _MorseTiming(true, 560, 'O (— — —)'),
    _MorseTiming(false, 380, 'Jeda Huruf'),

    // S: dot dot dot
    _MorseTiming(true, 200, 'S (· · ·)'),
    _MorseTiming(false, 140, 'S (· · ·)'),
    _MorseTiming(true, 200, 'S (· · ·)'),
    _MorseTiming(false, 140, 'S (· · ·)'),
    _MorseTiming(true, 200, 'S (· · ·)'),
    _MorseTiming(false, 1200, 'Siklus Selesai (Jeda)'),
  ];

  @override
  void initState() {
    super.initState();
    _initTorchAndStart();
  }

  Future<void> _initTorchAndStart() async {
    bool available = false;
    if (!kIsWeb && !_isAutomatedWidgetTest) {
      try {
        final res = await _torchChannel.invokeMethod<bool>('isAvailable');
        available = res == true;
      } catch (_) {
        available = false;
      }
    }
    if (!mounted) return;
    setState(() {
      _hasHardwareTorch = available;
      _hardwareChecked = true;
    });
    _runMorseLoop();
  }

  Future<void> _setHardwareTorch(bool enabled) async {
    if (!_hasHardwareTorch || kIsWeb || _isAutomatedWidgetTest) return;
    try {
      await _torchChannel.invokeMethod<bool>('setTorch', {'enabled': enabled});
    } catch (_) {
      // Fallback diam-diam jika hardware sibuk
    }
  }

  void _runMorseLoop() {
    if (!mounted || _mode != _TorchMode.morseSos) return;
    final current = _timings[_stepIndex];
    setState(() {
      _isLightOn = current.isOn;
      _currentMorseStep = current.label;
    });
    unawaited(_setHardwareTorch(current.isOn));

    _morseTimer?.cancel();
    _morseTimer = Timer(Duration(milliseconds: current.durationMs), () {
      if (!mounted || _mode != _TorchMode.morseSos) return;
      _stepIndex = (_stepIndex + 1) % _timings.length;
      _runMorseLoop();
    });
  }

  void _switchMode(_TorchMode nextMode) {
    if (_mode == nextMode) return;
    HapticFeedback.selectionClick();
    _morseTimer?.cancel();
    setState(() {
      _mode = nextMode;
      if (nextMode == _TorchMode.steadyLight) {
        _isLightOn = true;
        _currentMorseStep = 'Senter Nyala Terus';
      } else {
        _stepIndex = 0;
      }
    });
    if (nextMode == _TorchMode.steadyLight) {
      unawaited(_setHardwareTorch(true));
    } else {
      _runMorseLoop();
    }
  }

  @override
  void deactivate() {
    _morseTimer?.cancel();
    unawaited(_setHardwareTorch(false));
    super.deactivate();
  }

  @override
  void dispose() {
    _morseTimer?.cancel();
    unawaited(_setHardwareTorch(false));
    super.dispose();
  }

  String _localizedMorseStep(String step) {
    switch (step) {
      case 'Jeda Huruf':
        return AppLocale.tr('Jeda Huruf', 'Letter Pause');
      case 'Siklus Selesai (Jeda)':
        return AppLocale.tr('Siklus Selesai (Jeda)', 'Cycle Complete (Pause)');
      case 'Senter Nyala Terus':
        return AppLocale.tr('Senter Nyala Terus', 'Steady Torch');
      default:
        return step;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Jika senter LED fisik tersedia -> layar tetap gelap tenang (hemat baterai & tidak menyilaukan mata).
    // Jika perangkat tanpa LED flash (Web/Desktop) -> layar otomatis fallback menjadi senter kedip.
    final bool useScreenFlashFallback = _hardwareChecked && !_hasHardwareTorch;
    final bool flashScreenWhite = useScreenFlashFallback && _isLightOn;

    final bgColor = flashScreenWhite ? Colors.white : AppColors.ink;
    final textColor = flashScreenWhite ? AppColors.ink : Colors.white;
    final accentColor = _mode == _TorchMode.steadyLight
        ? Colors.amber.shade400
        : (flashScreenWhite ? AppColors.danger : Colors.redAccent);

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Header Info
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: accentColor.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _hasHardwareTorch
                                ? Icons.flashlight_on_rounded
                                : Icons.flash_on_rounded,
                            size: 16,
                            color: accentColor,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _hasHardwareTorch
                                  ? AppLocale.tr(
                                      'SENTER LED BELAKANG • OFFLINE',
                                      'REAR LED TORCH • OFFLINE',
                                    )
                                  : AppLocale.tr(
                                      'MODE LAYAR (TANPA LED FLASH)',
                                      'SCREEN MODE (NO LED FLASH)',
                                    ),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: accentColor,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: textColor, size: 28),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),

              // Visual Indikator Sinkron Senter LED / Morse Utama
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 90),
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _isLightOn
                          ? Colors.amber.shade400
                          : Colors.grey.shade900,
                      boxShadow: _isLightOn
                          ? [
                              BoxShadow(
                                color: Colors.amber.withValues(alpha: 0.55),
                                blurRadius: 36,
                                spreadRadius: 12,
                              ),
                            ]
                          : [],
                    ),
                    child: Center(
                      child: Icon(
                        _mode == _TorchMode.steadyLight
                            ? Icons.flashlight_on_rounded
                            : Icons.flare_rounded,
                        size: 68,
                        color: _isLightOn
                            ? AppColors.ink
                            : Colors.white24,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    _mode == _TorchMode.steadyLight
                        ? AppLocale.tr('SENTER AKTIF', 'TORCH ACTIVE')
                        : 'S  O  S',
                    style: TextStyle(
                      fontSize: _mode == _TorchMode.steadyLight ? 30 : 46,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                      letterSpacing: _mode == _TorchMode.steadyLight ? 2 : 8,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _mode == _TorchMode.steadyLight
                        ? AppLocale.tr(
                            'Penerangan Darurat Kontinu',
                            'Continuous Emergency Light',
                          )
                        : '· · ·    — — —    · · ·',
                    style: TextStyle(
                      fontSize: _mode == _TorchMode.steadyLight ? 15 : 26,
                      fontWeight: FontWeight.bold,
                      color: accentColor,
                      letterSpacing: _mode == _TorchMode.steadyLight ? 0.5 : 4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: flashScreenWhite
                          ? Colors.grey.shade200
                          : Colors.white12,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _mode == _TorchMode.steadyLight
                          ? AppLocale.tr(
                              'LED Belakang: NYALA TERUS',
                              'Rear LED: ALWAYS ON',
                            )
                          : AppLocale.tr(
                              'Pola Aktif: ${_localizedMorseStep(_currentMorseStep)}',
                              'Active Pattern: ${_localizedMorseStep(_currentMorseStep)}',
                            ),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _hasHardwareTorch
                        ? AppLocale.tr(
                            'Lampu flash LED kamera belakang sedang menyala. Layar dibuat gelap agar hemat baterai dan tidak menyilaukan mata Anda.',
                            'Your rear camera LED flash is active. The screen stays dark to save battery and avoid glare.',
                          )
                        : AppLocale.tr(
                            'Perangkat ini tidak memiliki lampu flash LED, sehingga layar otomatis digunakan sebagai sinyal kedipan darurat.',
                            'This device has no LED flash, so the screen automatically flashes as an emergency signal.',
                          ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: textColor.withValues(alpha: 0.72),
                      height: 1.45,
                    ),
                  ),
                ],
              ),

              // Switch 2 Mode (Kedip Morse SOS vs Senter Nyala Terus) + Tombol Matikan
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: flashScreenWhite
                          ? Colors.black.withValues(alpha: 0.08)
                          : Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildModeTab(
                            label: AppLocale.tr(
                              'Kedip Morse SOS',
                              'Morse SOS Flash',
                            ),
                            icon: Icons.flare_rounded,
                            selected: _mode == _TorchMode.morseSos,
                            flashScreenWhite: flashScreenWhite,
                            onTap: () => _switchMode(_TorchMode.morseSos),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _buildModeTab(
                            label: AppLocale.tr(
                              'Senter Nyala Terus',
                              'Steady Torch',
                            ),
                            icon: Icons.flashlight_on_rounded,
                            selected: _mode == _TorchMode.steadyLight,
                            flashScreenWhite: flashScreenWhite,
                            onTap: () => _switchMode(_TorchMode.steadyLight),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.danger,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: const Icon(Icons.power_settings_new_rounded),
                      label: Text(
                        AppLocale.tr(
                          'MATIKAN SENTER DARURAT',
                          'TURN OFF EMERGENCY TORCH',
                        ),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeTab({
    required String label,
    required IconData icon,
    required bool selected,
    required bool flashScreenWhite,
    required VoidCallback onTap,
  }) {
    final Color fgColor = selected
        ? AppColors.ink
        : (flashScreenWhite ? AppColors.ink : Colors.white70);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? Colors.amber.shade400 : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: fgColor),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: fgColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MorseTiming {
  final bool isOn;
  final int durationMs;
  final String label;

  const _MorseTiming(this.isOn, this.durationMs, this.label);
}
