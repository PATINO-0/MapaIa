class Favorite {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final String? info;
  final bool isNextDestination;

  Favorite({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.info,
    this.isNextDestination = false,
  });

  factory Favorite.fromMap(Map<String, dynamic> m) => Favorite(
        id: m['id'] as String,
        name: m['name'] as String,
        latitude: (m['latitude'] as num).toDouble(),
        longitude: (m['longitude'] as num).toDouble(),
        info: m['info'] as String?,
        isNextDestination: (m['is_next_destination'] as bool?) ?? false,
      );

  Map<String, dynamic> toInsert(String userId) => {
        'user_id': userId,
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
        'info': info,
        'is_next_destination': isNextDestination,
      };
}
