import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../services/linux_camera_service.dart';

/// Lightweight camera preview for embedding in the map screen.
/// Lazily initializes camera on first `start()` call.
class CameraPreviewWidget extends StatefulWidget {
  const CameraPreviewWidget({super.key});

  @override
  State<CameraPreviewWidget> createState() => CameraPreviewWidgetState();
}

class CameraPreviewWidgetState extends State<CameraPreviewWidget> {
  final LinuxCameraService _cameraService = LinuxCameraService();
  List<LinuxCamera> _cameras = [];
  Uint8List? _currentFrame;
  bool _isActive = false;
  bool _hasError = false;
  bool _isDetecting = false;

  @override
  void initState() {
    super.initState();
    // Auto-start camera detection when widget is built
    WidgetsBinding.instance.addPostFrameCallback((_) => start());
  }

  /// Start camera detection and capture
  Future<void> start() async {
    if (_isActive) return;
    if (!mounted) return;

    setState(() {
      _isDetecting = true;
      _hasError = false;
    });

    List<LinuxCamera> cameras;
    try {
      cameras = await LinuxCameraService.detectCameras()
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      cameras = [];
    }
    if (!mounted) return;

    _cameras = cameras;

    if (cameras.isEmpty) {
      setState(() {
        _isDetecting = false;
        _hasError = true;
      });
      return;
    }

    final cam = cameras[0];
    final started = await _cameraService.startCapture(
      cam,
      fps: 10,
      resolution: '320x240',
    );

    if (!mounted) return;

    if (started) {
      _isActive = true;
      _cameraService.frameStream.listen((frame) {
        if (mounted) {
          setState(() {
            _currentFrame = frame;
            _isDetecting = false;
          });
        }
      });
    } else {
      setState(() {
        _isDetecting = false;
        _hasError = true;
      });
    }
  }

  /// Stop camera capture
  void stop() {
    _cameraService.stopCapture();
    _isActive = false;
    if (mounted) {
      setState(() {
        _currentFrame = null;
      });
    }
  }

  @override
  void dispose() {
    _cameraService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF111111),
      child: _currentFrame != null
            ? Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(
                    _currentFrame!,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  ),
                  // LIVE indicator
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.7),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, size: 8, color: Colors.white),
                          SizedBox(width: 4),
                          Text('LIVE',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1)),
                        ],
                      ),
                    ),
                  ),
                ],
              )
            : Center(
                child: _isDetecting
                    ? const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                                color: Color(0xFF4285F4), strokeWidth: 2),
                          ),
                          SizedBox(height: 8),
                          Text('Camera...',
                              style: TextStyle(
                                  color: Colors.white38, fontSize: 11)),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _hasError ? Icons.videocam_off : Icons.videocam,
                            color: _hasError ? Colors.red.withOpacity(0.5) : Colors.white24,
                            size: 32,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _hasError ? 'No Camera' : 'Camera Off',
                            style: TextStyle(
                              color: _hasError ? Colors.red.withOpacity(0.5) : Colors.white24,
                              fontSize: 11,
                            ),
                          ),
                          if (_hasError)
                            GestureDetector(
                              onTap: () {
                                _hasError = false;
                                start();
                              },
                              child: const Padding(
                                padding: EdgeInsets.only(top: 6),
                                child: Text('Retry',
                                    style: TextStyle(
                                        color: Color(0xFF4285F4),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600)),
                              ),
                            ),
                        ],
                      ),
              ),
    );
  }
}
