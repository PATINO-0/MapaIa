import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;

import '../theme/app_theme.dart';
import '../services/geocode_service.dart';
import '../services/groq_service.dart';
import '../services/route_service.dart';
import '../models/favorite.dart';
import '../widgets/favorite_list.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final mapController = MapController();
  final searchCtrl = TextEditingController();
  final geocode = GeocodeService();
  late final GroqService groq;
  final routeService = RouteService();

  LatLng? selected;     // Destino seleccionado
  String? selectedName; // Nombre legible del destino
  String? datoCurioso;  // Resumen IA
  List<LatLng> routeLine = [];
  double? routeDistance; // m
  double? routeDuration; // s

  // Marcadores base (Colombia con animales/emoji)
  final List<Marker> baseMarkers = [
    _emojiMarker(lat: -4.2099, lon: -69.9406, emoji: '🦜', label: 'Leticia (Amazonas)'),
    _emojiMarker(lat: 5.5333, lon: -73.3678, emoji: '🦅', label: 'Boyacá (cóndor en PNN El Cocuy)'),
    _emojiMarker(lat: 11.3140, lon: -74.1978, emoji: '🐢', label: 'Tayrona'),
    _emojiMarker(lat: 5.7066, lon: -76.6500, emoji: '🐋', label: 'Nuquí (ballenas)'),
    _emojiMarker(lat: 10.3910, lon: -75.4794, emoji: '🦩', label: 'Cartagena'),
    _emojiMarker(lat: 6.2442, lon: -75.5812, emoji: '🦇', label: 'Medellín'),
    _emojiMarker(lat: 4.7109, lon: -74.0721, emoji: '🦉', label: 'Bogotá'),
  ];

  static Marker _emojiMarker({
    required double lat,
    required double lon,
    required String emoji,
    required String label,
  }) {
    return Marker(
      point: LatLng(lat, lon),
      width: 60,
      height: 60,
      alignment: Alignment.center,
      child: Tooltip(
        message: label,
        child: Text(emoji, style: const TextStyle(fontSize: 28)),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    final key = const String.fromEnvironment('GROQ_API_KEY', defaultValue: '');
    groq = GroqService(apiKey: key);
  }

  Future<void> _geocodeAndSelect(String q) async {
    final results = await geocode.search(q);
    if (results.isEmpty) {
      setState(() {
        datoCurioso = 'No encontré el lugar. Intenta con otro nombre.';
      });
      return;
    }
    final r = results.first;
    final latLng = LatLng(r.lat, r.lon);
    setState(() {
      selected = latLng;
      selectedName = r.displayName;
      routeLine = [];
      routeDistance = null;
      routeDuration = null;
    });
    mapController.move(latLng, 13);
    final dato = await groq.interestingFactForPlace(
      name: r.displayName,
      lat: r.lat,
      lon: r.lon,
    );
    setState(() {
      datoCurioso = dato;
    });
  }

  Future<void> _computeRouteFromUser() async {
    if (selected == null) return;
    // Para demo: fallback Bogotá; integra geolocator si quieres GPS real.
    LatLng from = LatLng(4.7109, -74.0721);
    final res = await routeService.routeAndDistance(from, selected!);
    if (res == null) {
      setState(() {
        routeLine = [];
        routeDistance = null;
        routeDuration = null;
      });
      return;
    }
    setState(() {
      routeLine = res.polyline;
      routeDistance = res.distanceMeters;
      routeDuration = res.durationSeconds;
    });
  }

  Future<void> _toggleManual(LatLng p) async {
    setState(() {
      selected = p;
      selectedName = 'Marcador manual';
      routeLine = [];
      routeDistance = null;
      routeDuration = null;
      datoCurioso = null;
    });
    final dato = await groq.interestingFactForPlace(
      name: 'Marcador manual en Colombia',
      lat: p.latitude,
      lon: p.longitude,
    );
    setState(() {
      datoCurioso = dato;
    });
  }

  Future<void> _saveFavorite({bool asNext = false}) async {
    if (selected == null) return;
    final supa = Supabase.instance.client;
    final user = supa.auth.currentUser!;
    final favInsert = {
      'user_id': user.id,
      'name': selectedName ?? 'Destino en Colombia',
      'latitude': selected!.latitude,
      'longitude': selected!.longitude,
      'info': datoCurioso,
      'is_next_destination': asNext,
    };
    final inserted =
        await supa.from('favorites').insert(favInsert).select().single();
    final favId = inserted['id'] as String;

    // Guardar JSON en Storage bucket
    final path = '${user.id}/favorites/$favId.json';
    final jsonStr = jsonEncode({
      'id': favId,
      'name': favInsert['name'],
      'lat': favInsert['latitude'],
      'lon': favInsert['longitude'],
      'info': favInsert['info'],
      'is_next_destination': favInsert['is_next_destination'],
      'saved_at': DateTime.now().toIso8601String(),
    });
    await supa.storage.from('user-places').uploadBinary(
          path,
          utf8.encode(jsonStr),
          fileOptions: const FileOptions(
            contentType: 'application/json',
            upsert: true,
          ),
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          asNext ? 'Guardado como próximo destino' : 'Favorito guardado',
        ),
      ),
    );
  }

  Future<void> _openFavorite(Favorite f) async {
    setState(() {
      selected = LatLng(f.latitude, f.longitude);
      selectedName = f.name;
      routeLine = [];
      routeDistance = null;
      routeDuration = null;
      datoCurioso = null;
    });
    mapController.move(selected!, 13);
    final dato = await groq.interestingFactForPlace(
      name: f.name,
      lat: f.latitude,
      lon: f.longitude,
    );
    setState(() {
      datoCurioso = dato;
    });
  }

  Widget _buildTopBar() {
    return Container(
      color: AppTheme.gray,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: searchCtrl,
              decoration: const InputDecoration(
                labelText: 'Buscar destino (ej: Tayrona, Cartagena...)',
                prefixIcon: Icon(Icons.search),
              ),
              onSubmitted: (q) => _geocodeAndSelect(q),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            onPressed: () => _geocodeAndSelect(searchCtrl.text),
            icon: const Icon(Icons.arrow_forward),
            label: const Text('Ir'),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCard() {
    return Card(
      color: AppTheme.gray,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              selectedName ?? 'Selecciona un destino',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            if (selected != null)
              Text(
                'Lat: ${selected!.latitude.toStringAsFixed(5)}  •  Lon: ${selected!.longitude.toStringAsFixed(5)}',
              ),
            const SizedBox(height: 8),
            if (datoCurioso != null) Text('Dato: $datoCurioso'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed:
                      selected == null ? null : () => _saveFavorite(asNext: false),
                  icon: const Icon(Icons.favorite_border),
                  label: const Text('Guardar favorito'),
                ),
                OutlinedButton.icon(
                  onPressed:
                      selected == null ? null : () => _saveFavorite(asNext: true),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppTheme.red),
                  ),
                  icon: const Icon(Icons.flag),
                  label: const Text('Marcar como próximo destino'),
                ),
                ElevatedButton.icon(
                  onPressed: selected == null ? null : _computeRouteFromUser,
                  icon: const Icon(Icons.alt_route),
                  label: const Text('Calcular ruta'),
                ),
                if (routeDistance != null)
                  Chip(
                    label: Text(
                      'Distancia: ${(routeDistance! / 1000).toStringAsFixed(1)} km',
                    ),
                  ),
                if (routeDuration != null)
                  Chip(
                    label: Text(
                      'Tiempo: ${(routeDuration! / 3600).toStringAsFixed(1)} h',
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Marker> _selectedMarker() {
    if (selected == null) return [];
    return [
      Marker(
        point: selected!,
        width: 80,
        height: 80,
        alignment: Alignment.bottomCenter,
        child: const Icon(Icons.location_on, size: 40, color: Colors.redAccent),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final colombiaCenter = LatLng(4.5709, -74.2973);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Explora Colombia'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: () => Supabase.instance.client.auth.signOut(),
            icon: const Icon(Icons.logout),
          )
        ],
      ),
      body: Column(
        children: [
          // Mapa predominante en la pantalla
          Expanded(
            flex: 2,
            child: Container(
              margin: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.darkBlue),
                boxShadow: const [BoxShadow(blurRadius: 8, color: Colors.black54)],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: FlutterMap(
                  mapController: mapController,
                  options: MapOptions(
                    initialCenter: colombiaCenter,
                    initialZoom: 5.3,
                    onTap: (tapPosition, point) => _toggleManual(point),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                      subdomains: const ['a', 'b', 'c'],
                      userAgentPackageName: 'com.example.colombia_map_ai',
                    ),
                    PolylineLayer(
                      polylines: routeLine.isEmpty
                          ? const []
                          : [
                              Polyline(
                                points: routeLine,
                                strokeWidth: 4,
                                color: Colors.redAccent,
                              ),
                            ],
                    ),
                    MarkerLayer(markers: [...baseMarkers, ..._selectedMarker()]),
                  ],
                ),
              ),
            ),
          ),
          // Barra de búsqueda debajo del mapa
          _buildTopBar(),
          // Info y acciones
          Padding(
            padding: const EdgeInsets.all(10),
            child: _buildInfoCard(),
          ),
          // Biblioteca: Favoritos / Próximo destino
          SizedBox(
            height: 280,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Card(
                color: AppTheme.gray,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: FavoriteList(onSelect: _openFavorite),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
