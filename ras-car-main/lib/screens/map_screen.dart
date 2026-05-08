import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../theme/app_theme.dart';
import '../services/routing_service.dart';
import '../widgets/virtual_keyboard.dart';
import '../widgets/tap_scale_button.dart';
import '../widgets/camera_preview_widget.dart';
import 'home_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen>
    with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();
  final GlobalKey<CameraPreviewWidgetState> _cameraPreviewKey = GlobalKey();

  // Fixed user position (separate from map center)
  LatLng _userPosition = const LatLng(10.7769, 106.7009);
  double _currentZoom = 16.0;
  bool _showSatellite = false;

  RouteInfo? _activeRoute;
  int _currentStepIndex = 0;
  bool _isNavigating = false;
  bool _isSearching = false;
  bool _isLoadingRoute = false;
  bool _showKeyboard = true;
  LatLng? _destination;

  List<SearchResult> _searchResults = [];
  Timer? _searchDebounce;
  double _speed = 0;

  // Route simulation — smooth interpolation
  Timer? _simulationTimer;
  int _simulationPointIndex = 0;
  double _simProgress = 0.0; // 0..1 progress between current and next point
  bool _followUser = true;
  double _displayBearing = 0.0; // smoothly interpolated bearing (degrees)
  double _targetBearing = 0.0;  // raw target bearing (degrees)
  static const double _simSpeedMetersPerSec = 15.0; // ~54 km/h simulated
  static const double _bearingLerpFactor = 0.12; // smoothing factor per tick
  static const double _navZoom = 18.0; // close-up zoom for driver view
  Timer? _reFollowTimer; // debounce to re-enable follow after user pan

  // Search overlay animation
  late AnimationController _overlayAnim;
  late Animation<Offset> _overlaySlide;
  late Animation<double> _overlayFade;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      _onSearch(_searchController.text);
    });
    _overlayAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _overlaySlide = Tween<Offset>(
      begin: const Offset(0, -0.05),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _overlayAnim, curve: Curves.easeOutCubic));
    _overlayFade = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _overlayAnim, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchDebounce?.cancel();
    _simulationTimer?.cancel();
    _reFollowTimer?.cancel();
    _overlayAnim.dispose();
    super.dispose();
  }

  void _openSearch() {
    setState(() {
      _isSearching = true;
      _showKeyboard = true;
    });
    _overlayAnim.forward(from: 0);
  }

  Future<void> _closeSearch() async {
    await _overlayAnim.reverse();
    if (mounted) {
      setState(() {
        _isSearching = false;
        _searchResults = [];
        _searchController.clear();
        _showKeyboard = true;
      });
    }
  }

  /// Smooth camera move over ~400ms
  void _smoothMoveCamera(LatLng target, double zoom, {double? rotation}) {
    final startPos = _mapController.camera.center;
    final startZoom = _mapController.camera.zoom;
    final startRot = _mapController.camera.rotation;
    final endRot = rotation ?? startRot;
    int frame = 0;
    const totalFrames = 20; // 20 * 20ms = 400ms
    Timer.periodic(const Duration(milliseconds: 20), (timer) {
      frame++;
      final t = Curves.easeInOut.transform(frame / totalFrames);
      final lat = startPos.latitude + (target.latitude - startPos.latitude) * t;
      final lng = startPos.longitude + (target.longitude - startPos.longitude) * t;
      final z = startZoom + (zoom - startZoom) * t;
      final r = startRot + (endRot - startRot) * t;
      _mapController.moveAndRotate(LatLng(lat, lng), z, r);
      if (frame >= totalFrames) timer.cancel();
    });
  }

  void _onSearch(String query) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 500), () async {
      if (query.trim().isEmpty) {
        setState(() => _searchResults = []);
        return;
      }
      final results = await RoutingService.searchPlace(query);
      if (mounted) setState(() => _searchResults = results);
    });
  }

  Future<void> _navigateTo(SearchResult result) async {
    _overlayAnim.reverse();
    setState(() {
      _isSearching = false;
      _isLoadingRoute = true;
      _destination = result.latLng;
      _searchResults = [];
      _searchController.clear();
      _showKeyboard = true;
    });

    final route = await RoutingService.getRoute(_userPosition, result.latLng);

    if (mounted) {
      setState(() {
        _isLoadingRoute = false;
        if (route != null) {
          _activeRoute = route;
          _currentStepIndex = 0;
          _isNavigating = true;
          _speed = 45;
          _simulationPointIndex = 0;
          _simProgress = 0.0;
          _followUser = true;
        }
      });

      if (route != null && route.points.length >= 2) {
        final bounds = LatLngBounds.fromPoints(route.points);
        _mapController.fitCamera(
          CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(40)),
        );
        // Show overview briefly, then zoom into driver view
        Future.delayed(const Duration(milliseconds: 1200), () {
          if (mounted && _isNavigating) {
            _currentZoom = _navZoom;
            _startRouteSimulation();
          }
        });
      }
    }
  }

  /// Lerp between two LatLng by fraction t (0..1)
  LatLng _lerpLatLng(LatLng a, LatLng b, double t) {
    return LatLng(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
  }

  /// Calculate bearing in degrees from point a to point b
  double _bearingBetween(LatLng a, LatLng b) {
    final dLng = (b.longitude - a.longitude) * pi / 180;
    final lat1 = a.latitude * pi / 180;
    final lat2 = b.latitude * pi / 180;

    final x = sin(dLng) * cos(lat2);
    final y = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLng);

    return (atan2(x, y) * 180 / pi + 360) % 360; // 0..360 degrees
  }

  /// Shortest-path angular lerp (handles 0°/360° wrap-around)
  double _lerpAngle(double from, double to, double t) {
    double diff = (to - from) % 360;
    if (diff > 180) diff -= 360;
    if (diff < -180) diff += 360;
    return (from + diff * t) % 360;
  }

  void _startRouteSimulation() {
    _simulationTimer?.cancel();

    // ~20fps — smooth enough without tile thrashing
    const tickMs = 50;
    const tickSec = tickMs / 1000.0;

    int frameCount = 0;

    _simulationTimer = Timer.periodic(const Duration(milliseconds: tickMs), (timer) {
      if (!_isNavigating || _activeRoute == null) {
        timer.cancel();
        return;
      }

      frameCount++;
      final points = _activeRoute!.points;
      if (_simulationPointIndex >= points.length - 1) {
        timer.cancel();
        setState(() {
          _speed = 0;
          _userPosition = points.last;
          _displayBearing = 0;
          _targetBearing = 0;
        });
        return;
      }

      final from = points[_simulationPointIndex];
      final to = points[_simulationPointIndex + 1];

      // Distance of this segment
      final dist = const Distance();
      final segmentDist = dist.as(LengthUnit.Meter, from, to);

      // How much progress per tick
      final progressPerTick = segmentDist > 0
          ? (_simSpeedMetersPerSec * tickSec) / segmentDist
          : 1.0;

      _simProgress += progressPerTick;

      // Advance to next segment(s) if needed
      while (_simProgress >= 1.0 && _simulationPointIndex < points.length - 1) {
        _simProgress -= 1.0;
        _simulationPointIndex++;
      }

      if (_simulationPointIndex >= points.length - 1) {
        timer.cancel();
        setState(() {
          _speed = 0;
          _userPosition = points.last;
          _displayBearing = 0;
          _targetBearing = 0;
        });
        return;
      }

      // Interpolate position smoothly
      final curFrom = points[_simulationPointIndex];
      final curTo = points[_simulationPointIndex + 1];
      final smoothPos = _lerpLatLng(curFrom, curTo, _simProgress.clamp(0.0, 1.0));

      _userPosition = smoothPos;
      _speed = _simSpeedMetersPerSec * 3.6;
      _targetBearing = _bearingBetween(curFrom, curTo);
      _displayBearing = _lerpAngle(_displayBearing, _targetBearing, _bearingLerpFactor);

      setState(() {});

      // Rotate map smoothly to follow bearing
      if (_followUser) {
        _mapController.moveAndRotate(_userPosition, _currentZoom, -_displayBearing);
      }

      // Check step advance every 4 frames (~5 times/sec)
      if (frameCount % 4 == 0) {
        _autoAdvanceStep();
      }
    });
  }

  void _autoAdvanceStep() {
    if (_activeRoute == null) return;

    final steps = _activeRoute!.steps;
    if (_currentStepIndex >= steps.length - 1) return;

    // Check if we are close to the next step's location
    final nextStep = steps[_currentStepIndex + 1];
    final dist = const Distance();
    final distToNext = dist.as(LengthUnit.Meter, _userPosition, nextStep.location);

    if (distToNext < 30) {
      setState(() => _currentStepIndex++);
    }
  }

  void _stopNavigation() {
    _simulationTimer?.cancel();
    _reFollowTimer?.cancel();
    setState(() {
      _isNavigating = false;
      _activeRoute = null;
      _destination = null;
      _currentStepIndex = 0;
      _speed = 0;
      _simulationPointIndex = 0;
      _simProgress = 0.0;
      _displayBearing = 0;
      _targetBearing = 0;
    });
    // Reset map rotation to north
    _mapController.rotate(0);
  }

  IconData _getManeuverIcon(String maneuver) {
    switch (maneuver) {
      case 'turn': return Icons.turn_right;
      case 'depart': return Icons.play_arrow;
      case 'arrive': return Icons.flag;
      case 'merge': return Icons.merge_type;
      case 'fork': return Icons.fork_right;
      case 'roundabout':
      case 'rotary': return Icons.roundabout_right;
      default: return Icons.arrow_upward;
    }
  }



  @override
  Widget build(BuildContext context) {
    final step = _isNavigating && _activeRoute != null && _currentStepIndex < _activeRoute!.steps.length
        ? _activeRoute!.steps[_currentStepIndex]
        : null;

    return Stack(
      children: [
        // ─── Main 3-Panel Row Layout ──────────────────────────────────
        Row(
          children: [
            // ─── Left: Map Panel (~60%) ─────────────────────────────
            Expanded(
              flex: 3,
              child: ClipRRect(
                borderRadius: const BorderRadius.only(
                  topRight: Radius.circular(12),
                  bottomRight: Radius.circular(12),
                ),
                child: Stack(
                children: [
                  Positioned.fill(
                    child: FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: _userPosition,
                        initialZoom: _currentZoom,
                        minZoom: 3,
                        maxZoom: 18,
                        onPositionChanged: (pos, hasGesture) {
                          if (pos.zoom != null) _currentZoom = pos.zoom!;
                          if (hasGesture && _isNavigating) {
                            _followUser = false;
                            _reFollowTimer?.cancel();
                            _reFollowTimer = Timer(const Duration(seconds: 3), () {
                              if (mounted && _isNavigating) {
                                _followUser = true;
                              }
                            });
                          }
                        },
                        onTap: (_, __) {
                          if (_isSearching) _closeSearch();
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: _showSatellite
                              ? 'https://mt1.google.com/vt/lyrs=y&x={x}&y={y}&z={z}'
                              : 'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                          userAgentPackageName: 'com.rascar.app',
                          maxZoom: 18,
                        ),
                        if (_activeRoute != null)
                          PolylineLayer(
                            polylines: [
                              Polyline(points: _activeRoute!.points, color: Colors.black26, strokeWidth: 12),
                              Polyline(points: _activeRoute!.points, color: const Color(0xFF4285F4), strokeWidth: 7),
                            ],
                          ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: _userPosition,
                              width: 52,
                              height: 52,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF4285F4),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 3),
                                  boxShadow: [BoxShadow(color: const Color(0xFF4285F4).withOpacity(0.4), blurRadius: 12, spreadRadius: 2)],
                                ),
                                child: const Icon(Icons.navigation, color: Colors.white, size: 26),
                              ),
                            ),
                            if (_destination != null)
                              Marker(
                                point: _destination!,
                                width: 48, height: 48,
                                child: const Icon(Icons.location_on, color: Colors.red, size: 48),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // ─── Top-Left: Navigation overlay ──────────────────
                  if (_isNavigating && step != null)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        width: 200,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xF0000000),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF4285F4),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Icon(_getManeuverIcon(step.maneuver), color: Colors.white, size: 22),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(step.distanceText, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                                      if (step.name.isNotEmpty)
                                        Text(step.name, style: const TextStyle(color: Colors.white70, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                _buildNavButton(Icons.arrow_back_ios, _currentStepIndex > 0,
                                    () => setState(() => _currentStepIndex--)),
                                const Spacer(),
                                Text('${_currentStepIndex + 1}/${_activeRoute!.steps.length}',
                                    style: const TextStyle(color: Colors.white38, fontSize: 12)),
                                const Spacer(),
                                _buildNavButton(Icons.arrow_forward_ios,
                                    _currentStepIndex < _activeRoute!.steps.length - 1,
                                    () => setState(() => _currentStepIndex++)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                  // ─── Top-Center: Speed ─────────────────────────────
                  Positioned(
                    top: 6,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xF0000000),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('${_speed.round()}', style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.bold)),
                            const SizedBox(width: 4),
                            const Text('km/h', style: TextStyle(color: Colors.white38, fontSize: 12)),
                            if (_isNavigating && _activeRoute != null) ...[
                              Container(width: 1, height: 30, margin: const EdgeInsets.symmetric(horizontal: 10), color: Colors.white24),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_activeRoute!.durationText, style: const TextStyle(color: Color(0xFF4ADE80), fontSize: 18, fontWeight: FontWeight.bold)),
                                  Text(_activeRoute!.distanceText, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),

                  // ─── Bottom-Right: Action Buttons ──────────────────
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildBigButton(Icons.search, 'FIND', _openSearch),
                        const SizedBox(height: 6),
                        _buildBigButton(Icons.settings, 'SET', () {
                          context.findAncestorStateOfType<HomeScreenState>()?.switchToTab(2);
                        }),
                        const SizedBox(height: 6),
                        _buildBigButton(
                          _showSatellite ? Icons.map : Icons.satellite_alt,
                          _showSatellite ? 'MAP' : 'SAT',
                          () => setState(() => _showSatellite = !_showSatellite),
                        ),
                        const SizedBox(height: 6),
                        _buildBigButton(Icons.my_location, 'LOC', () {
                          _followUser = true;
                          if (_isNavigating) {
                            _smoothMoveCamera(_userPosition, _navZoom, rotation: -_displayBearing);
                          } else {
                            _smoothMoveCamera(_userPosition, 16);
                          }
                        }),
                        if (_isNavigating) ...[
                          const SizedBox(height: 6),
                          _buildBigButton(Icons.close, 'STOP', _stopNavigation, color: Colors.red),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              ),
            ),

            // Gap between map and right panel
            const SizedBox(width: 4),

            // ─── Right Panel (~40%) ─────────────────────────────────
            Expanded(
              flex: 2,
              child: Container(
                color: const Color(0xFF0A0A0A),
                child: Column(
                  children: [
                    // ─── Top: Camera Preview ──────────────────────────
                    Expanded(
                      flex: 1,
                      child: ClipRRect(
                        borderRadius: const BorderRadius.only(
                          bottomLeft: Radius.circular(12),
                        ),
                        child: CameraPreviewWidget(key: _cameraPreviewKey),
                      ),
                    ),
                    // Gap between camera and car model
                    const SizedBox(height: 4),
                    // ─── Bottom: Car Model Image ──────────────────────
                    Expanded(
                      flex: 1,
                      child: ClipRRect(
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(12),
                        ),
                        child: SizedBox.expand(
                          child: Container(
                            color: const Color(0xFF111111),
                            child: Image.asset(
                              'assets/object/car.png',
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        // ─── Loading Overlay (full screen) ────────────────────────────
        if (_isLoadingRoute)
          Positioned.fill(
            child: Container(
              color: Colors.black54,
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Color(0xFF4285F4), strokeWidth: 3),
                    SizedBox(height: 16),
                    Text('Finding route...', style: TextStyle(color: Colors.white, fontSize: 18)),
                  ],
                ),
              ),
            ),
          ),

        // ─── Search Overlay (full screen) ─────────────────────────────
        if (_isSearching) _buildSearchOverlay(),

      ],
    );
  }

  Widget _buildSearchOverlay() {
    return Positioned.fill(
      child: FadeTransition(
        opacity: _overlayFade,
        child: SlideTransition(
          position: _overlaySlide,
          child: Container(
            color: const Color(0xFF000000),
            child: Column(
          children: [
            // Search input
            GestureDetector(
              onTap: () => setState(() => _showKeyboard = true),
              child: Container(
                margin: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A1A),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF4285F4), width: 2),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 14),
                    const Icon(Icons.search, color: Colors.white54, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        readOnly: true,
                        showCursor: true,
                        style: const TextStyle(color: Colors.white, fontSize: 18),
                        decoration: const InputDecoration(
                          hintText: 'Nhập địa điểm...',
                          hintStyle: TextStyle(color: Colors.white30, fontSize: 18),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(vertical: 16),
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: _closeSearch,
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.close, color: Colors.white, size: 24),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Search results — tap empty area to close overlay
            Expanded(
              child: GestureDetector(
                onTap: _closeSearch,
                behavior: HitTestBehavior.translucent,
                child: ListView.builder(
                  itemCount: _searchResults.length,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  itemBuilder: (context, index) {
                    final result = _searchResults[index];
                    return GestureDetector(
                      onTap: () => _navigateTo(result),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A1A1A),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF4285F4).withOpacity(0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.location_on, color: Color(0xFF4285F4), size: 24),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                result.name,
                                style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.3),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF4285F4).withOpacity(0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.directions, color: Color(0xFF4285F4), size: 24),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            // Virtual keyboard with slide animation
            if (_showKeyboard)
              VirtualKeyboard(
                controller: _searchController,
                onDone: () {
                  _onSearch(_searchController.text);
                },
                onClose: () => setState(() => _showKeyboard = false),
              ),
          ],
          ),
        ),
        ),
      ),
    );
  }

  /// Large side button for 3.5" screen
  Widget _buildBigButton(IconData icon, String label, VoidCallback onTap, {Color? color}) {
    return TapScaleButton(
      onTap: onTap,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: const Color(0xCC222222),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white12),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.4), blurRadius: 6)],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color ?? Colors.white, size: 24),
            Text(label, style: TextStyle(color: color ?? Colors.white60, fontSize: 8, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _buildNavButton(IconData icon, bool enabled, VoidCallback onTap) {
    return TapScaleButton(
      onTap: enabled ? onTap : () {},
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: enabled ? Colors.white.withOpacity(0.15) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: enabled ? Colors.white : Colors.white12, size: 16),
      ),
    );
  }
}
