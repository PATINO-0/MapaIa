import 'dart:convert';
import 'package:http/http.dart' as http;

class GeocodeService {
  // Nominatim (OSM) - respeta el User-Agent
  static const _userAgent = 'colombia_map_ai_app/1.0 (contact: example@example.com)';

  Future<List<GeocodeResult>> search(String q) async {
    if (q.trim().isEmpty) return [];
    final uri = Uri.parse(
      'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(q)}&format=json&addressdetails=1&limit=5&countrycodes=co',
    );
    final res = await http.get(uri, headers: {'User-Agent': _userAgent});
    if (res.statusCode == 200) {
      final list = jsonDecode(res.body) as List<dynamic>;
      return list.map((e) => GeocodeResult.fromJson(e)).toList();
    }
    return [];
  }
}

class GeocodeResult {
  final String displayName;
  final double lat;
  final double lon;

  GeocodeResult({required this.displayName, required this.lat, required this.lon});

  factory GeocodeResult.fromJson(Map<String, dynamic> json) => GeocodeResult(
        displayName: json['display_name'],
        lat: double.tryParse(json['lat'].toString()) ?? 0,
        lon: double.tryParse(json['lon'].toString()) ?? 0,
      );
}
