import 'package:flutter/material.dart';
import '../services/linux_camera_service.dart';
import 'map_screen.dart';
import 'camera_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  int _currentIndex = 0;

  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  // Shared camera state
  List<LinuxCamera> linuxCameras = [];
  int selectedCameraIndex = 0;

  // Key to access CameraScreen state
  final GlobalKey<CameraScreenState> _cameraKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _fadeAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _fadeController, curve: Curves.easeInOut),
    );
  }

  void selectCamera(int index) {
    if (index == selectedCameraIndex) return;
    setState(() => selectedCameraIndex = index);
    _cameraKey.currentState?.switchCamera(index);
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  void switchToTab(int index) async {
    if (index == _currentIndex) return;
    final wasOnCamera = _currentIndex == 1;
    final goingToCamera = index == 1;

    await _fadeController.forward();

    // Stop camera when leaving camera tab to free GPU
    if (wasOnCamera) {
      _cameraKey.currentState?.pauseCamera();
    }

    setState(() => _currentIndex = index);

    // Resume camera when entering camera tab
    if (goingToCamera) {
      _cameraKey.currentState?.resumeCamera();
    }

    await _fadeController.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: IndexedStack(
          index: _currentIndex,
          children: [
            const MapScreen(),
            CameraScreen(key: _cameraKey),
            const SettingsScreen(),
          ],
        ),
      ),
    );
  }
}
