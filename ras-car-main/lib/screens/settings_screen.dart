import 'package:flutter/material.dart';
import '../services/linux_camera_service.dart';
import '../widgets/tap_scale_button.dart';
import 'home_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _showDebugInfo = false;
  List<LinuxCamera> _cameras = [];
  int _selectedIdx = 0;

  @override
  void initState() {
    super.initState();
    _loadCameras();
  }

  Future<void> _loadCameras() async {
    final cameras = await LinuxCameraService.detectCameras();
    if (!mounted) return;
    final home = context.findAncestorStateOfType<HomeScreenState>();
    setState(() {
      _cameras = cameras;
      _selectedIdx = home?.selectedCameraIndex ?? 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final home = context.findAncestorStateOfType<HomeScreenState>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        automaticallyImplyLeading: false,
        actions: [
          TapScaleButton(
            onTap: () {
              context.findAncestorStateOfType<HomeScreenState>()?.switchToTab(0);
            },
            child: Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.map, size: 24),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          // ─── Camera ─────────────────────────────────────────────────
          _buildSection('CAMERA', [
            if (_cameras.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A1A),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.videocam_off, color: Colors.white38, size: 22),
                    SizedBox(width: 12),
                    Text('No cameras detected', style: TextStyle(color: Colors.white38, fontSize: 15)),
                  ],
                ),
              )
            else
              ...List.generate(_cameras.length, (i) {
                final cam = _cameras[i];
                final isSelected = i == _selectedIdx;
                return Padding(
                  padding: EdgeInsets.only(bottom: i < _cameras.length - 1 ? 8 : 0),
                  child: TapScaleButton(
                    onTap: () {
                      home?.selectCamera(i);
                      setState(() => _selectedIdx = i);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFF4285F4).withOpacity(0.15) : const Color(0xFF1A1A1A),
                        borderRadius: BorderRadius.circular(12),
                        border: isSelected ? Border.all(color: const Color(0xFF4285F4), width: 1.5) : null,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.videocam,
                            color: isSelected ? const Color(0xFF4285F4) : Colors.white54,
                            size: 22,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  cam.name,
                                  style: TextStyle(
                                    color: isSelected ? Colors.white : Colors.white70,
                                    fontSize: 15,
                                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                                  ),
                                  maxLines: 1, overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  '${cam.devicePath} • ${cam.driver}',
                                  style: const TextStyle(color: Colors.white30, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                          if (isSelected)
                            const Icon(Icons.check_circle, color: Color(0xFF4285F4), size: 20),
                        ],
                      ),
                    ),
                  ),
                );
              }),
          ]),

          const SizedBox(height: 16),

          // ─── System ──────────────────────────────────────────────────
          _buildSection('SYSTEM', [
            _buildBigSwitch(
              icon: Icons.bug_report,
              title: 'Debug Info',
              value: _showDebugInfo,
              onChanged: (v) => setState(() => _showDebugInfo = v),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A1A),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.white54, size: 22),
                  SizedBox(width: 12),
                  Text('Version', style: TextStyle(color: Colors.white, fontSize: 16)),
                  Spacer(),
                  Text('1.0.0', style: TextStyle(color: Colors.white38, fontSize: 16)),
                ],
              ),
            ),
          ]),

          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSection(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 13, fontWeight: FontWeight.w700,
              color: Colors.white38, letterSpacing: 1.5,
            ),
          ),
        ),
        ...children,
      ],
    );
  }

  Widget _buildBigSwitch({
    required IconData icon,
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white54, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 16)),
          ),
          Transform.scale(
            scale: 1.2,
            child: Switch.adaptive(
              value: value,
              onChanged: onChanged,
              activeColor: const Color(0xFF4285F4),
            ),
          ),
        ],
      ),
    );
  }
}
