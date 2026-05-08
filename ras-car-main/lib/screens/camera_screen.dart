import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../services/linux_camera_service.dart';
import '../widgets/tap_scale_button.dart';
import 'home_screen.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => CameraScreenState();
}

class CameraScreenState extends State<CameraScreen> {
  final LinuxCameraService _linuxCameraService = LinuxCameraService();
  List<LinuxCamera> _cameras = [];
  Uint8List? _currentFrame;
  bool _isInitialized = false;
  bool _hasError = false;
  String _errorMessage = '';
  int _activeCameraIndex = -1;

  @override
  void initState() {
    super.initState();
    // Limit image cache for Pi 3B+ GPU memory
    PaintingBinding.instance.imageCache.maximumSize = 3;
    PaintingBinding.instance.imageCache.maximumSizeBytes = 10 * 1024 * 1024; // 10MB
    // Camera is NOT auto-started here — it will be activated
    // when the user switches to the camera tab via resumeCamera().
  }

  Future<void> _initCamera() async {
    if (!mounted) return;

    final cameras = await LinuxCameraService.detectCameras();
    if (!mounted) return;

    setState(() => _cameras = cameras);

    // Also update HomeScreen's shared state
    final home = context.findAncestorStateOfType<HomeScreenState>();
    if (home != null) {
      home.linuxCameras = cameras;
    }

    if (cameras.isEmpty) {
      setState(() {
        _hasError = true;
        _errorMessage = 'No cameras found.\nConnect a USB camera or CSI camera module.';
      });
      return;
    }

    await _startCamera(0);
  }

  Future<void> _startCamera(int index) async {
    if (index < 0 || index >= _cameras.length) return;
    if (index == _activeCameraIndex && _isInitialized) return;

    await _linuxCameraService.stopCapture();
    _activeCameraIndex = index;

    // Update HomeScreen shared state
    final home = context.findAncestorStateOfType<HomeScreenState>();
    home?.selectedCameraIndex = index;

    final cam = _cameras[index];
    final started = await _linuxCameraService.startCapture(
      cam,
      fps: cam.isCsi ? 15 : 15,
      resolution: '640x480',
    );

    if (started) {
      _linuxCameraService.frameStream.listen((frame) {
        if (mounted) setState(() { _currentFrame = frame; _isInitialized = true; _hasError = false; });
      });
    } else {
      final installHint = cam.isCsi
          ? 'Install with: sudo apt install rpicam-apps'
          : 'Install with: sudo apt install ffmpeg';
      setState(() {
        _hasError = true;
        _errorMessage = 'Camera detected but capture tool not found.\n'
            '$installHint\n\n'
            'Detected: ${cam.name}';
      });
    }
  }

  /// Called by Settings when user selects a different camera
  void switchCamera(int index) {
    if (index != _activeCameraIndex) {
      _startCamera(index);
    }
  }

  /// Pause camera to free GPU/CPU (when switching away from camera tab)
  void pauseCamera() {
    _linuxCameraService.stopCapture();
    setState(() {
      _isInitialized = false;
      _currentFrame = null; // Free the frame data from memory
    });
    // Evict cached images to free GPU textures
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  /// Resume camera (when switching back to camera tab)
  void resumeCamera() {
    if (_cameras.isNotEmpty) {
      final idx = _activeCameraIndex >= 0 ? _activeCameraIndex : 0;
      _activeCameraIndex = -1; // Force restart
      _startCamera(idx);
    } else {
      _initCamera();
    }
  }

  @override
  void dispose() {
    _linuxCameraService.dispose();
    super.dispose();
  }

  String get _currentCameraName {
    if (_activeCameraIndex >= 0 && _activeCameraIndex < _cameras.length) {
      return _cameras[_activeCameraIndex].name;
    }
    return 'No camera';
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (_isInitialized && _currentFrame != null)
          Positioned.fill(
            child: Image.memory(
              _currentFrame!,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            ),
          )
        else if (_hasError)
          _buildErrorState()
        else
          _buildLoadingState(),

        // Top bar
        Positioned(
          top: 0, left: 0, right: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [const Color(0xCC000000), Colors.transparent],
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: _isInitialized ? Colors.red.withOpacity(0.3) : Colors.grey.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, size: 10, color: _isInitialized ? Colors.red : Colors.grey),
                      const SizedBox(width: 6),
                      Text(
                        _isInitialized ? 'LIVE' : 'OFF',
                        style: TextStyle(
                          color: _isInitialized ? Colors.red : Colors.grey,
                          fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _currentCameraName,
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Spacer(),
                TapScaleButton(
                  onTap: () {
                    context.findAncestorStateOfType<HomeScreenState>()?.switchToTab(0);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.map, color: Colors.white, size: 24),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Bottom bar
        Positioned(
          bottom: 8, left: 8, right: 8,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildBottomButton(Icons.refresh, 'Reload', () {
                _activeCameraIndex = -1;
                _initCamera();
              }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBottomButton(IconData icon, String label, VoidCallback onTap) {
    return TapScaleButton(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xCC222222),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white12),
        ),
        child: Row(
          children: [
            Icon(icon, color: Colors.white, size: 22),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return Container(
      color: Colors.black,
      child: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Color(0xFF4285F4), strokeWidth: 3),
            SizedBox(height: 16),
            Text('Detecting cameras...', style: TextStyle(color: Colors.white70, fontSize: 16)),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Container(
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.videocam_off, color: Colors.red, size: 48),
            ),
            const SizedBox(height: 16),
            const Text('Camera Unavailable', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(_errorMessage, textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white54, fontSize: 14)),
            ),
            const SizedBox(height: 24),
            TapScaleButton(
              onTap: () {
                _activeCameraIndex = -1;
                _initCamera();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFF4285F4),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh, color: Colors.white, size: 22),
                    SizedBox(width: 8),
                    Text('Retry', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
