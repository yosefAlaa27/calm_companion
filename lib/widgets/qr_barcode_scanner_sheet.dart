import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import '../l10n/app_localizations.dart';
import '../theme/colors.dart';

/// Opens a full-screen offline QR/Barcode camera scanner to register a code.
/// Requests runtime camera permission cleanly; stores only the decoded string.
Future<String?> scanQrBarcodeForRegistration(BuildContext context) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => const QrBarcodeRegisterScreen(),
    ),
  );
}

class QrBarcodeRegisterScreen extends StatefulWidget {
  const QrBarcodeRegisterScreen({super.key});

  @override
  State<QrBarcodeRegisterScreen> createState() => _QrBarcodeRegisterScreenState();
}

class _QrBarcodeRegisterScreenState extends State<QrBarcodeRegisterScreen> {
  bool _checkingPermission = true;
  bool _cameraGranted = false;
  bool _permanentlyDenied = false;
  bool _captured = false;
  MobileScannerController? _scannerCtrl;

  bool get _supportsNativeCamera =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    if (!_supportsNativeCamera) {
      if (mounted) {
        setState(() {
          _checkingPermission = false;
          _cameraGranted = false;
        });
      }
      return;
    }
    try {
      var status = await Permission.camera.status;
      if (!status.isGranted) {
        status = await Permission.camera.request();
      }
      if (!mounted) return;
      if (status.isGranted) {
        _scannerCtrl = MobileScannerController(
          detectionSpeed: DetectionSpeed.noDuplicates,
        );
        setState(() {
          _checkingPermission = false;
          _cameraGranted = true;
          _permanentlyDenied = false;
        });
      } else {
        setState(() {
          _checkingPermission = false;
          _cameraGranted = false;
          _permanentlyDenied = status.isPermanentlyDenied;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _checkingPermission = false;
          _cameraGranted = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _scannerCtrl?.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_captured) return;
    for (final b in capture.barcodes) {
      final raw = b.rawValue?.trim() ?? '';
      if (raw.isNotEmpty) {
        _captured = true;
        Navigator.of(context).pop(raw);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: MizanColors.alarmBgPureDark,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(
          l10n.translate('mission_qr_scan_register_title'),
          style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: _checkingPermission
            ? const Center(child: CircularProgressIndicator())
            : _cameraGranted && _scannerCtrl != null
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      MobileScanner(
                        controller: _scannerCtrl!,
                        onDetect: _onDetect,
                      ),
                      Center(
                        child: Container(
                          width: 240,
                          height: 240,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: MizanColors.alarmCyanAccent,
                              width: 3,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 20,
                        right: 20,
                        bottom: 24,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: MizanColors.alarmBgPureDark
                                .withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            l10n.translate('mission_qr_scan_instruction'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.camera_alt_outlined,
                            size: 54,
                            color: MizanColors.alarmCyanAccent,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            _supportsNativeCamera
                                ? l10n.translate('mission_qr_camera_permission_needed')
                                : l10n.translate('mission_qr_camera_unavailable'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 18),
                          if (_supportsNativeCamera)
                            FilledButton(
                              onPressed: () async {
                                if (_permanentlyDenied) {
                                  await openAppSettings();
                                } else {
                                  await _initCamera();
                                }
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: scheme.primary,
                              ),
                              child: Text(
                                _permanentlyDenied
                                    ? l10n.translate('perm_restricted_open_app_info')
                                    : l10n.translate('perm_grant_btn'),
                              ),
                            ),
                          const SizedBox(height: 10),
                          OutlinedButton(
                            onPressed: () => Navigator.of(context).pop(),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                            ),
                            child: Text(l10n.translate('cancel')),
                          ),
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }
}

/// Reusable inline live camera scanner widget for QR/Barcode verification
/// inside the alarm ringing screen.
class InlineQrScannerBox extends StatefulWidget {
  final ValueChanged<String> onCodeDetected;

  const InlineQrScannerBox({
    super.key,
    required this.onCodeDetected,
  });

  @override
  State<InlineQrScannerBox> createState() => _InlineQrScannerBoxState();
}

class _InlineQrScannerBoxState extends State<InlineQrScannerBox> {
  bool _checking = true;
  bool _granted = false;
  bool _permanentlyDenied = false;
  MobileScannerController? _controller;
  String? _lastValue;
  DateTime _lastEmitAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get _supportsNativeCamera =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (!_supportsNativeCamera) {
      if (mounted) {
        setState(() {
          _checking = false;
          _granted = false;
        });
      }
      return;
    }
    try {
      var status = await Permission.camera.status;
      if (!status.isGranted) {
        status = await Permission.camera.request();
      }
      if (!mounted) return;
      if (status.isGranted) {
        _controller = MobileScannerController(
          detectionSpeed: DetectionSpeed.normal,
        );
        setState(() {
          _checking = false;
          _granted = true;
          _permanentlyDenied = false;
        });
      } else {
        setState(() {
          _checking = false;
          _granted = false;
          _permanentlyDenied = status.isPermanentlyDenied;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _checking = false;
          _granted = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (!_supportsNativeCamera) {
      return const SizedBox.shrink();
    }
    if (_checking) {
      return const SizedBox(
        height: 180,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (!_granted || _controller == null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: MizanColors.cardDark,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: MizanColors.alarmAmberAccent.withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.translate('mission_qr_camera_permission_needed'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
            const SizedBox(height: 10),
            FilledButton.tonal(
              onPressed: () async {
                if (_permanentlyDenied) {
                  await openAppSettings();
                } else {
                  await _init();
                }
              },
              child: Text(l10n.translate('perm_grant_btn')),
            ),
          ],
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: 220,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            MobileScanner(
              controller: _controller!,
              onDetect: (capture) {
                final now = DateTime.now();
                for (final b in capture.barcodes) {
                  final raw = b.rawValue?.trim() ?? '';
                  if (raw.isEmpty) continue;
                  if (raw == _lastValue &&
                      now.difference(_lastEmitAt).inMilliseconds < 1200) {
                    return;
                  }
                  _lastValue = raw;
                  _lastEmitAt = now;
                  widget.onCodeDetected(raw);
                  return;
                }
              },
            ),
            Center(
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: MizanColors.alarmCyanAccent,
                    width: 2.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
