import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// Represents a detected camera device
class LinuxCamera {
  final String devicePath;   // /dev/video0 or 'csi:0'
  final String name;         // e.g. "UVC Camera" or "ov5647"
  final String driver;       // v4l2, libcamera, rpicam
  final bool isCsi;          // true if CSI/libcamera camera

  LinuxCamera({
    required this.devicePath,
    required this.name,
    required this.driver,
    this.isCsi = false,
  });

  @override
  String toString() => '$name ($devicePath)';
}

/// Service for detecting and capturing from Linux cameras
/// Supports: USB cameras (v4l2/ffmpeg) and Pi CSI cameras (rpicam/libcamera)
class LinuxCameraService {
  Process? _captureProcess;
  bool _closed = false;
  StreamSubscription? _stdoutSub;
  StreamSubscription? _stderrSub;
  final StreamController<Uint8List> _frameController = StreamController<Uint8List>.broadcast();

  Stream<Uint8List> get frameStream => _frameController.stream;

  /// Detect all available cameras (CSI + USB)
  static Future<List<LinuxCamera>> detectCameras() async {
    final cameras = <LinuxCamera>[];

    // 1. Detect CSI cameras via rpicam-list or libcamera-list
    await _detectCsiCameras(cameras);

    // 2. Detect USB cameras via /dev/video*
    await _detectV4l2Cameras(cameras);

    return cameras;
  }

  /// Detect Pi CSI cameras using rpicam-hello --list-cameras or libcamera-hello
  static Future<void> _detectCsiCameras(List<LinuxCamera> cameras) async {
    // Try rpicam-hello first (newer Pi OS), then libcamera-hello
    for (final cmd in ['rpicam-hello', 'libcamera-hello']) {
      try {
        final result = await Process.run(
          cmd, ['--list-cameras'],
          runInShell: true,
        ).timeout(const Duration(seconds: 5));

        if (result.exitCode == 0) {
          final output = '${result.stdout}\n${result.stderr}';

          // Parse: "0 : ov5647 [2592x1944 ..."
          final matches = RegExp(r'(\d+)\s*:\s*(\S+)\s*\[([^\]]+)\]').allMatches(output);
          for (final m in matches) {
            final index = m.group(1)!;
            final sensorName = m.group(2)!;
            cameras.add(LinuxCamera(
              devicePath: 'csi:$index',
              name: '$sensorName (CSI)',
              driver: cmd.contains('rpicam') ? 'rpicam' : 'libcamera',
              isCsi: true,
            ));
          }
          if (cameras.isNotEmpty) return; // Found cameras, done
        }
      } catch (_) {}
    }
  }

  /// Detect USB cameras via /dev/video*
  static Future<void> _detectV4l2Cameras(List<LinuxCamera> cameras) async {
    try {
      final result = await Process.run('sh', ['-c', 'ls /dev/video* 2>/dev/null']);
      if (result.exitCode != 0) return;

      final paths = (result.stdout as String)
          .split('\n')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList()
        ..sort();

      for (final devicePath in paths) {
        String name = devicePath.split('/').last;
        String driver = 'v4l2';
        bool hasVideoFormats = false;

        try {
          final fmtResult = await Process.run(
            'v4l2-ctl', ['--device=$devicePath', '--list-formats'],
            runInShell: true,
          );
          if (fmtResult.exitCode == 0) {
            final fmtOutput = fmtResult.stdout as String;
            hasVideoFormats = RegExp(r"\[\d+\]:").hasMatch(fmtOutput);
          }
        } catch (_) {
          hasVideoFormats = true; // v4l2-ctl not available, include anyway
        }

        if (!hasVideoFormats) continue;

        try {
          final info = await Process.run(
            'v4l2-ctl', ['--device=$devicePath', '--info'],
            runInShell: true,
          );
          if (info.exitCode == 0) {
            final output = info.stdout as String;
            final cardMatch = RegExp(r'Card type\s*:\s*(.+)').firstMatch(output);
            if (cardMatch != null) name = cardMatch.group(1)!.trim();
            final driverMatch = RegExp(r'Driver name\s*:\s*(.+)').firstMatch(output);
            if (driverMatch != null) driver = driverMatch.group(1)!.trim();

            // Skip Pi ISP/codec/unicam devices — not real USB cameras
            if (driver.contains('bcm2835') || driver.contains('rpivid') || driver.contains('unicam')) continue;
          }
        } catch (_) {}

        cameras.add(LinuxCamera(
          devicePath: devicePath,
          name: name,
          driver: driver,
        ));
      }
    } catch (_) {}
  }

  /// Start capturing frames from a camera
  Future<bool> startCapture(LinuxCamera camera, {int fps = 15, String resolution = '640x480'}) async {
    await stopCapture();
    _closed = false;

    // Kill ALL stale capture processes
    try {
      await Process.run('sh', ['-c', 'pkill -f "rpicam-vid" 2>/dev/null; pkill -f "libcamera-vid" 2>/dev/null; pkill -f "ffmpeg.*v4l2" 2>/dev/null']);
      await Future.delayed(const Duration(milliseconds: 500));
    } catch (_) {}

    if (camera.isCsi) {
      return _startCsiCapture(camera, fps: fps, resolution: resolution);
    } else {
      return _startV4l2Capture(camera.devicePath, fps: fps, resolution: resolution);
    }
  }

  /// Capture from CSI camera using rpicam-vid or libcamera-vid
  Future<bool> _startCsiCapture(LinuxCamera camera, {int fps = 15, String resolution = '640x480'}) async {
    final parts = resolution.split('x');
    final width = parts[0];
    final height = parts[1];

    // Determine command: rpicam-vid (newer) or libcamera-vid
    final cmd = camera.driver == 'rpicam' ? 'rpicam-vid' : 'libcamera-vid';

    // Extract camera index from devicePath 'csi:0'
    final cameraIndex = camera.devicePath.replaceAll('csi:', '');

    try {
      final which = await Process.run('which', [cmd], runInShell: true);
      if (which.exitCode != 0) return false;

      _captureProcess = await Process.start(cmd, [
        '-t', '0',                    // Run indefinitely
        '--camera', cameraIndex,
        '--width', width,
        '--height', height,
        '--framerate', '$fps',
        '--codec', 'mjpeg',
        '-q', '50',                   // JPEG quality (lower = smaller frames)
        '-o', '-',                    // Output to stdout
        '-n',                         // No preview window
      ]);

      _setupJpegParser();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Capture from USB camera using ffmpeg + v4l2
  Future<bool> _startV4l2Capture(String devicePath, {int fps = 15, String resolution = '640x480'}) async {
    // Kill stale ffmpeg processes
    try {
      await Process.run('sh', ['-c', 'pkill -f "ffmpeg.*v4l2" 2>/dev/null']);
      await Future.delayed(const Duration(milliseconds: 300));
    } catch (_) {}

    try {
      final which = await Process.run('which', ['ffmpeg'], runInShell: true);
      if (which.exitCode != 0) return false;

      _captureProcess = await Process.start('ffmpeg', [
        '-f', 'v4l2',
        '-input_format', 'mjpeg',
        '-video_size', resolution,
        '-framerate', '$fps',
        '-i', devicePath,
        '-f', 'image2pipe',
        '-vcodec', 'mjpeg',
        '-q:v', '5',
        '-',
      ]);

      _setupJpegParser();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Parse MJPEG stream from stdout into individual JPEG frames
  void _setupJpegParser() {
    final buffer = BytesBuilder();
    bool inJpeg = false;

    _stdoutSub = _captureProcess!.stdout.listen((data) {
      for (int i = 0; i < data.length; i++) {
        if (i < data.length - 1 && data[i] == 0xFF && data[i + 1] == 0xD8) {
          if (inJpeg && buffer.length > 0) {
            if (!_closed) _frameController.add(buffer.takeBytes());
          }
          buffer.clear();
          inJpeg = true;
        }
        if (inJpeg) {
          buffer.addByte(data[i]);
        }
        if (i > 0 && data[i - 1] == 0xFF && data[i] == 0xD9 && inJpeg) {
          if (!_closed) _frameController.add(buffer.takeBytes());
          inJpeg = false;
        }
      }
    });

    _stderrSub = _captureProcess!.stderr.listen((_) {});
  }

  /// Stop capturing
  Future<void> stopCapture() async {
    _stdoutSub?.cancel();
    _stderrSub?.cancel();
    if (_captureProcess != null) {
      _captureProcess!.kill(ProcessSignal.sigterm);
      try {
        await _captureProcess!.exitCode.timeout(const Duration(seconds: 2));
      } catch (_) {
        _captureProcess!.kill(ProcessSignal.sigkill);
      }
      _captureProcess = null;
    }
  }

  void dispose() {
    _closed = true;
    stopCapture();
    _frameController.close();
  }
}
