import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class RouteService {
  // OSRM public server
  Future<RouteResult?> routeAndDistance(LatLng from, LatLng to) async {
    final url =
        'https://router.project-osrm.org/route/v1/driving/${from.longitude},${from.latitude};${to.longitude},${to.latitude}?overview=full&geometries=geojson';
    final res = await http.get(Uri.parse(url));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      if (data['routes'] != null && data['routes'].isNotEmpty) {
        final route = data['routes'][0];
        final distanceMeters = (route['distance'] as num).toDouble();
        final durationSeconds = (route['duration'] as num).toDouble();
        final coords = (route['geometry']['coordinates'] as List)
            .map<LatLng>((c) => LatLng(c[1].toDouble(), c[0].toDouble()))
            .toList();
        return RouteResult(
          polyline: coords,
          distanceMeters: distanceMeters,
          durationSeconds: durationSeconds,
        );
      }
    }
    return null;
  }
}

class RouteResult {
  final List<LatLng> polyline;
  final double distanceMeters;
  final double durationSeconds;
  RouteResult({
    required this.polyline,
    required this.distanceMeters,
    required this.durationSeconds,
  });
}
