import 'package:camera/camera.dart' show FlashMode;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_zxing/flutter_zxing.dart';
import '../theme.dart';

/// The `camera` plugin flutter_zxing reads through has no desktop implementation.
bool get qrScanSupported =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

class QrScannerScreen extends StatefulWidget {
  final String title;

  const QrScannerScreen({super.key, required this.title});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  CameraController? _controller;
  String? _error;
  double _minZoom = 1;
  double _maxZoom = 1;
  double _zoom = 0;
  double _zoomOnPinchStart = 0;
  bool _torch = false;
  bool _handled = false;

  Future<void> _onControllerCreated(
      CameraController? controller, Exception? error) async {
    if (controller == null) {
      if (mounted) setState(() => _error = error?.toString());
      return;
    }
    _controller = controller;
    try {
      _minZoom = await controller.getMinZoomLevel();
      _maxZoom = await controller.getMaxZoomLevel();
    } on Exception {
      _minZoom = _maxZoom = 1;
    }
    if (mounted) setState(() => _error = null);
  }

  void _onScan(Code code) {
    final raw = code.text;
    if (_handled || raw == null || raw.isEmpty) return;
    _handled = true;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(raw);
  }

  Future<void> _setZoom(double value) async {
    setState(() => _zoom = value.clamp(0.0, 1.0));
    await _controller?.setZoomLevel(_minZoom + (_maxZoom - _minZoom) * _zoom);
  }

  Future<void> _toggleTorch() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.setFlashMode(_torch ? FlashMode.off : FlashMode.torch);
      setState(() => _torch = !_torch);
    } on Exception {
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            onScaleStart: (_) => _zoomOnPinchStart = _zoom,
            onScaleUpdate: (details) {
              if (details.pointerCount < 2) return;
              _setZoom(_zoomOnPinchStart + (details.scale - 1) * 0.4);
            },
            // Whole frames at full resolution: an address is a dense code.
            child: ReaderWidget(
              onScan: _onScan,
              onControllerCreated: _onControllerCreated,
              codeFormat: Format.qrCode,
              tryHarder: true,
              tryInverted: true,
              resolution: ResolutionPreset.veryHigh,
              cropPercent: 0,
              scanDelay: Duration.zero,
              showScannerOverlay: false,
              showFlashlight: false,
              showToggleCamera: false,
              showGallery: false,
              allowPinchZoom: false,
            ),
          ),
          if (_error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textMuted),
                ),
              ),
            ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.accent, width: 2),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  IconButton.filled(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                    style: IconButton.styleFrom(
                        backgroundColor: AppColors.surface),
                  ),
                  const Spacer(),
                  IconButton.filled(
                    onPressed: _toggleTorch,
                    tooltip: 'Torch',
                    icon: Icon(_torch ? Icons.flash_on : Icons.flash_off),
                    style: IconButton.styleFrom(
                      backgroundColor:
                          _torch ? AppColors.accent : AppColors.surface,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.title,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Pinch to zoom',
                      style: TextStyle(color: AppColors.textFaint, fontSize: 13),
                    ),
                    Row(
                      children: [
                        const Icon(Icons.zoom_out,
                            color: AppColors.textMuted, size: 18),
                        Expanded(
                          child: Slider(
                            value: _zoom,
                            activeColor: AppColors.accent,
                            onChanged: _maxZoom > _minZoom ? _setZoom : null,
                          ),
                        ),
                        const Icon(Icons.zoom_in,
                            color: AppColors.textMuted, size: 18),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
