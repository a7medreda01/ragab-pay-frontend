/// Matches `src/app/core/maps/region-map-api.ts`.
class MapRegion {
  const MapRegion({
    required this.slug,
    required this.nameAr,
    required this.nameEn,
    required this.south,
    required this.west,
    required this.north,
    required this.east,
    required this.zoom,
  });

  final String slug;
  final String nameAr;
  final String nameEn;
  final double south;
  final double west;
  final double north;
  final double east;
  final double zoom;

  factory MapRegion.fromJson(Map<String, dynamic> json) {
    return MapRegion(
      slug: (json['slug'] ?? '').toString(),
      nameAr: (json['nameAr'] ?? '').toString(),
      nameEn: (json['nameEn'] ?? '').toString(),
      south: (json['south'] as num).toDouble(),
      west: (json['west'] as num).toDouble(),
      north: (json['north'] as num).toDouble(),
      east: (json['east'] as num).toDouble(),
      zoom: (json['zoom'] as num).toDouble(),
    );
  }

  String localizedName(bool isArabic) => isArabic ? nameAr : nameEn;
}

class MapBounds {
  const MapBounds({
    required this.south,
    required this.west,
    required this.north,
    required this.east,
  });

  final double south;
  final double west;
  final double north;
  final double east;
}

class MapQueryFilters {
  const MapQueryFilters({
    this.category,
    this.minPrice,
    this.maxPrice,
    this.guests,
    this.bounds,
  });

  final String? category;
  final double? minPrice;
  final double? maxPrice;
  final int? guests;
  final MapBounds? bounds;
}

class MapPin {
  const MapPin({
    required this.id,
    required this.name,
    required this.nightlyRate,
    this.pricePeriod,
    this.categoryCode,
    required this.latitude,
    required this.longitude,
    this.location,
    this.guests,
    this.bedrooms,
    this.thumbnails,
    this.rating,
  });

  final String id;
  final String name;
  final double nightlyRate;
  final String? pricePeriod;
  final String? categoryCode;
  final double latitude;
  final double longitude;
  final String? location;
  final int? guests;
  final int? bedrooms;
  final List<String>? thumbnails;
  final double? rating;

  factory MapPin.fromJson(Map<String, dynamic> json) {
    return MapPin(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      nightlyRate: (json['nightlyRate'] as num?)?.toDouble() ?? 0,
      pricePeriod: json['pricePeriod'] as String?,
      categoryCode: json['categoryCode'] as String?,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      location: json['location'] as String?,
      guests: (json['guests'] as num?)?.toInt(),
      bedrooms: (json['bedrooms'] as num?)?.toInt(),
      thumbnails: (json['thumbnails'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(growable: false),
      rating: (json['rating'] as num?)?.toDouble(),
    );
  }
}

class RegionPins {
  const RegionPins({
    required this.region,
    required this.pins,
    required this.truncated,
  });

  final MapRegion region;
  final List<MapPin> pins;
  final bool truncated;

  factory RegionPins.fromJson(Map<String, dynamic> json) {
    return RegionPins(
      region: MapRegion.fromJson(json['region'] as Map<String, dynamic>),
      pins: (json['pins'] as List<dynamic>? ?? const [])
          .map((e) => MapPin.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      truncated: json['truncated'] == true,
    );
  }
}

class PublicMapPoint {
  const PublicMapPoint({
    required this.regionSlug,
    required this.latitude,
    required this.longitude,
  });

  final String regionSlug;
  final double latitude;
  final double longitude;

  factory PublicMapPoint.fromJson(Map<String, dynamic> json) {
    return PublicMapPoint(
      regionSlug: (json['regionSlug'] ?? '').toString(),
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'regionSlug': regionSlug,
        'latitude': latitude,
        'longitude': longitude,
      };
}

class MapTiles {
  const MapTiles({
    required this.template,
    required this.attribution,
    required this.attributionUrl,
  });

  static const MapTiles defaultOpenStreetMap = MapTiles(
    template: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    attribution: '© OpenStreetMap',
    attributionUrl: 'https://www.openstreetmap.org/copyright',
  );

  final String? template;
  final String? attribution;
  final String? attributionUrl;

  bool get hasSecureTemplate => template != null && template!.startsWith('https://');

  factory MapTiles.fromJson(Map<String, dynamic> json) {
    return MapTiles(
      template: json['template'] as String?,
      attribution: json['attribution'] as String?,
      attributionUrl: json['attributionUrl'] as String?,
    );
  }
}
