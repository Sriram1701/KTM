class MapPlace {
  final String id;
  final String name;
  final String address;
  final double latitude;
  final double longitude;
  final String? placeId;
  final String? category;
  final DateTime savedAt;
  final double? distanceKm;

  MapPlace({
    required this.id,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.placeId,
    this.category,
    DateTime? savedAt,
    this.distanceKm,
  }) : savedAt = savedAt ?? DateTime.now();

  String get coordinatesDisplay =>
      '${latitude.toStringAsFixed(4)}, ${longitude.toStringAsFixed(4)}';

  String? get formattedDistance {
    if (distanceKm == null) return null;
    if (distanceKm! < 1.0) {
      final meters = (distanceKm! * 1000).round();
      return '$meters m';
    }
    return '${distanceKm!.toStringAsFixed(1)} km';
  }

  MapPlace copyWith({
    String? id,
    String? name,
    String? address,
    double? latitude,
    double? longitude,
    String? placeId,
    String? category,
    DateTime? savedAt,
    double? distanceKm,
  }) {
    return MapPlace(
      id: id ?? this.id,
      name: name ?? this.name,
      address: address ?? this.address,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      placeId: placeId ?? this.placeId,
      category: category ?? this.category,
      savedAt: savedAt ?? this.savedAt,
      distanceKm: distanceKm ?? this.distanceKm,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'address': address,
        'latitude': latitude,
        'longitude': longitude,
        'placeId': placeId,
        'category': category,
        'savedAt': savedAt.toIso8601String(),
        if (distanceKm != null) 'distanceKm': distanceKm,
      };

  factory MapPlace.fromJson(Map<String, dynamic> json) => MapPlace(
        id: json['id'] as String? ?? UniqueKeyString.generate(),
        name: json['name'] as String? ?? 'Unnamed Place',
        address: json['address'] as String? ?? '',
        latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
        longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
        placeId: json['placeId'] as String?,
        category: json['category'] as String?,
        savedAt: json['savedAt'] != null
            ? DateTime.tryParse(json['savedAt'] as String)
            : null,
        distanceKm: (json['distanceKm'] as num?)?.toDouble(),
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapPlace &&
          (id == other.id ||
              (name.toLowerCase() == other.name.toLowerCase() &&
                  (latitude - other.latitude).abs() < 0.001 &&
                  (longitude - other.longitude).abs() < 0.001));

  @override
  int get hashCode => name.toLowerCase().hashCode ^ latitude.hashCode;
}

class UniqueKeyString {
  static int _counter = 0;
  static String generate() {
    _counter++;
    return 'place_${DateTime.now().millisecondsSinceEpoch}_$_counter';
  }
}
