import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../../theme/app_theme.dart';

/// Memproses foto ke Grayscale + Histogram Equalization (sesuai modul dosen
/// applyGrayscale() pada Modul 13 CameraX) di isolate terpisah.
Uint8List _applyGrayscaleEqualize(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return bytes;

  final gray = img.grayscale(decoded);

  // Histogram equalization sederhana pada channel luminance
  final hist = List<int>.filled(256, 0);
  for (final p in gray) {
    hist[p.r.toInt().clamp(0, 255)]++;
  }

  final total = gray.width * gray.height;
  final cdf = List<int>.filled(256, 0);
  var sum = 0;
  for (var i = 0; i < 256; i++) {
    sum += hist[i];
    cdf[i] = ((sum * 255) / total).round().clamp(0, 255);
  }

  for (final p in gray) {
    final v = cdf[p.r.toInt().clamp(0, 255)];
    p.r = v;
    p.g = v;
    p.b = v;
  }

  return Uint8List.fromList(img.encodeJpg(gray, quality: 92));
}

/// Layar CameraX untuk mengambil foto bukti pembayaran,
/// disesuaikan dengan Modul 13 CameraX (Preview 4:3, Flash/Torch,
/// Switch Camera, Grayscale toggle, dan Take Photo).
class CameraXProofScreen extends StatefulWidget {
  const CameraXProofScreen({super.key});

  @override
  State<CameraXProofScreen> createState() => _CameraXProofScreenState();
}

class _CameraXProofScreenState extends State<CameraXProofScreen>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _cameraIndex = 0;
  bool _isTorchOn = false;
  bool _isGrayscaleActive = false;
  bool _initializing = true;
  bool _capturing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCameras();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    if (state == AppLifecycleState.inactive) {
      controller.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _startCamera(_cameraIndex);
    }
  }

  Future<void> _initCameras() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        setState(() {
          _error = 'Kamera tidak ditemukan pada perangkat ini.';
          _initializing = false;
        });
        return;
      }
      // Default kamera belakang (LENS_FACING_BACK)
      final backIdx = _cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
      );
      _cameraIndex = backIdx >= 0 ? backIdx : 0;
      await _startCamera(_cameraIndex);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Gagal memulai kamera: $e';
          _initializing = false;
        });
      }
    }
  }

  Future<void> _startCamera(int index) async {
    setState(() {
      _initializing = true;
      _error = null;
    });

    final old = _controller;
    _controller = null;
    await old?.dispose();

    final controller = CameraController(
      _cameras[index],
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _isTorchOn = false;
        _initializing = false;
      });
    } catch (e) {
      await controller.dispose();
      if (mounted) {
        setState(() {
          _error = 'Gagal memulai kamera: $e';
          _initializing = false;
        });
      }
    }
  }

  Future<void> _toggleFlash() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    try {
      final next = !_isTorchOn;
      await controller.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      if (!mounted) return;
      setState(() => _isTorchOn = next);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(next ? 'Lampu ON' : 'Lampu OFF'),
            duration: const Duration(seconds: 1),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Flash tidak didukung pada kamera ini.')),
      );
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _initializing) return;
    _cameraIndex = (_cameraIndex + 1) % _cameras.length;
    await _startCamera(_cameraIndex);
  }

  Future<void> _takePhoto() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _capturing) {
      return;
    }

    setState(() => _capturing = true);
    try {
      final xFile = await controller.takePicture();
      String resultPath = xFile.path;

      if (_isGrayscaleActive) {
        final rawBytes = await File(xFile.path).readAsBytes();
        final grayBytes = await compute(_applyGrayscaleEqualize, rawBytes);
        final outFile = File(
          '${Directory.systemTemp.path}/camx_gray_${DateTime.now().millisecondsSinceEpoch}.jpg',
        );
        await outFile.writeAsBytes(grayBytes, flush: true);
        resultPath = outFile.path;
      }

      if (!mounted) return;
      Navigator.of(context).pop(resultPath);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengambil foto: $e')),
      );
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Kamera Bukti Pembayaran'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Column(
          children: [
            // ViewFinder 4:3 sesuai modul dosen
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 3 / 4,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _error != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                          )
                        : (_initializing ||
                                controller == null ||
                                !controller.value.isInitialized)
                            ? const Center(
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                ),
                              )
                            : _isGrayscaleActive
                                ? ColorFiltered(
                                    colorFilter: const ColorFilter.matrix(<double>[
                                      0.2126, 0.7152, 0.0722, 0, 0,
                                      0.2126, 0.7152, 0.0722, 0, 0,
                                      0.2126, 0.7152, 0.0722, 0, 0,
                                      0, 0, 0, 1, 0,
                                    ]),
                                    child: CameraPreview(controller),
                                  )
                                : CameraPreview(controller),
                  ),
                ),
              ),
            ),

            // Kontrol bawah: Flash, Switch Grayscale, Switch Camera, Take Photo
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              color: Colors.black,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // fabFlashLight
                      FloatingActionButton.small(
                        heroTag: 'fabFlashLight',
                        backgroundColor: _isTorchOn
                            ? AppColors.terracotta
                            : const Color(0xFF4FC3F7),
                        foregroundColor: Colors.black,
                        onPressed: _toggleFlash,
                        child: Icon(
                          _isTorchOn
                              ? Icons.flashlight_on_rounded
                              : Icons.flashlight_off_rounded,
                        ),
                      ),

                      // swGray ("Grayscale")
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF7986CB),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Grayscale',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Switch(
                              value: _isGrayscaleActive,
                              activeThumbColor: const Color(0xFFFFF176),
                              onChanged: (v) =>
                                  setState(() => _isGrayscaleActive = v),
                            ),
                          ],
                        ),
                      ),

                      // fabSwitchCamera
                      FloatingActionButton.small(
                        heroTag: 'fabSwitchCamera',
                        backgroundColor: const Color(0xFF4FC3F7),
                        foregroundColor: Colors.black,
                        onPressed: _cameras.length > 1 ? _switchCamera : null,
                        child: const Icon(Icons.cameraswitch_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // btnPhoto ("Take Photo")
                  SizedBox(
                    width: 200,
                    child: FilledButton.icon(
                      onPressed:
                          (_initializing || _capturing || _error != null)
                              ? null
                              : _takePhoto,
                      icon: _capturing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.camera_alt_rounded),
                      label: Text(_capturing ? 'Menyimpan...' : 'Take Photo'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

