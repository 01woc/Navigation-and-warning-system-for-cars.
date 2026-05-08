import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class RouteStep {
  final String instruction;
  final String name;
  final double distance; // meters
  final double duration; // seconds
  final String maneuver; // turn type
  final LatLng location;

  RouteStep({
    required this.instruction,
    required this.name,
    required this.distance,
    required this.duration,
    required this.maneuver,
    required this.location,
  });

  String get distanceText {
    if (distance >= 1000) {
      return '${(distance / 1000).toStringAsFixed(1)} km';
    }
    return '${distance.round()} m';
  }

  String get durationText {
    final mins = (duration / 60).round();
    if (mins >= 60) {
      final hours = mins ~/ 60;
      final remainMins = mins % 60;
      return '${hours}h ${remainMins}m';
    }
    return '$mins min';
  }
}

class RouteInfo {
  final List<LatLng> points;
  final List<RouteStep> steps;
  final double totalDistance; // meters
  final double totalDuration; // seconds

  RouteInfo({
    required this.points,
    required this.steps,
    required this.totalDistance,
    required this.totalDuration,
  });

  String get distanceText {
    if (totalDistance >= 1000) {
      return '${(totalDistance / 1000).toStringAsFixed(1)} km';
    }
    return '${totalDistance.round()} m';
  }

  String get durationText {
    final mins = (totalDuration / 60).round();
    if (mins >= 60) {
      final hours = mins ~/ 60;
      final remainMins = mins % 60;
      return '${hours}h ${remainMins}m';
    }
    return '$mins min';
  }
}

class RoutingService {
  static const String _baseUrl = 'https://router.project-osrm.org';

  /// Get driving route between two points using OSRM
  static Future<RouteInfo?> getRoute(LatLng origin, LatLng destination) async {
    final url = '$_baseUrl/route/v1/driving/'
        '${origin.longitude},${origin.latitude};'
        '${destination.longitude},${destination.latitude}'
        '?overview=full&geometries=geojson&steps=true&alternatives=true';

    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode != 200) return null;

      final data = json.decode(response.body);
      if (data['code'] != 'Ok') return null;

      final route = data['routes'][0];
      final geometry = route['geometry']['coordinates'] as List;
      final legs = route['legs'] as List;

      // Decode route points
      final points = geometry
          .map<LatLng>((coord) => LatLng(
                (coord[1] as num).toDouble(),
                (coord[0] as num).toDouble(),
              ))
          .toList();

      // Decode steps
      final steps = <RouteStep>[];
      for (final leg in legs) {
        for (final step in leg['steps'] as List) {
          final maneuver = step['maneuver'];
          final location = maneuver['location'];
          steps.add(RouteStep(
            instruction: _buildInstruction(maneuver),
            name: step['name'] ?? '',
            distance: (step['distance'] as num).toDouble(),
            duration: (step['duration'] as num).toDouble(),
            maneuver: maneuver['type'] ?? 'straight',
            location: LatLng(
              (location[1] as num).toDouble(),
              (location[0] as num).toDouble(),
            ),
          ));
        }
      }

      return RouteInfo(
        points: points,
        steps: steps,
        totalDistance: (route['distance'] as num).toDouble(),
        totalDuration: (route['duration'] as num).toDouble(),
      );
    } catch (e) {
      print('Routing error: $e');
      return null;
    }
  }

  /// Search for a place using Nominatim (OpenStreetMap geocoding)
  static Future<List<SearchResult>> searchPlace(String query) async {
    if (query.trim().isEmpty) return [];

    final url = 'https://nominatim.openstreetmap.org/search'
        '?q=${Uri.encodeComponent(query)}'
        '&format=json&limit=5&addressdetails=1'
        '&countrycodes=vn'
        '&viewbox=102.14,8.18,109.46,23.39&bounded=1';

    try {
      final response = await http.get(
        Uri.parse(url),
        headers: {'User-Agent': 'RasCarApp/1.0'},
      );
      if (response.statusCode != 200) return [];

      final data = json.decode(response.body) as List;
      return data
          .map((item) => SearchResult(
                name: item['display_name'] ?? '',
                lat: double.parse(item['lat']),
                lng: double.parse(item['lon']),
              ))
          .toList();
    } catch (e) {
      print('Search error: $e');
      return [];
    }
  }

  static String _buildInstruction(Map<String, dynamic> maneuver) {
    final type = maneuver['type'] ?? '';
    final modifier = maneuver['modifier'] ?? '';

    switch (type) {
      case 'depart':
        return 'Start';
      case 'arrive':
        return 'Arrive at destination';
      case 'turn':
        return 'Turn $modifier';
      case 'new name':
        return 'Continue';
      case 'merge':
        return 'Merge $modifier';
      case 'fork':
        return 'Fork $modifier';
      case 'roundabout':
        return 'Enter roundabout';
      case 'rotary':
        return 'Enter rotary';
      case 'exit roundabout':
      case 'exit rotary':
        return 'Exit roundabout';
      default:
        return 'Continue $modifier'.trim();
    }
  }
}

class SearchResult {
  final String name;
  final double lat;
  final double lng;

  SearchResult({required this.name, required this.lat, required this.lng});

  LatLng get latLng => LatLng(lat, lng);
}
