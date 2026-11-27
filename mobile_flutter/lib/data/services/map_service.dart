import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/dio_client.dart';
import '../models/map_models.dart';

/// Matches `src/app/core/maps/region-map-api.ts` including in-memory cache and OSM fallback.
class RegionMapService {
  RegionMapService(this._dio);
  final Dio _dio;
  final Map<String, RegionPins> _cache = {};

  Future<List<MapRegion>> regions() async {
    final response = await _dio.get<List<dynamic>>('/regions');
    return (response.data ?? const [])
        .map((e) => MapRegion.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<MapTiles> tiles() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/regions/tiles');
      if (response.data != null) {
        final parsed = MapTiles.fromJson(response.data!);
        if (parsed.hasSecureTemplate) return parsed;
      }
    } catch (_) {}
    return MapTiles.defaultOpenStreetMap;
  }

  Future<RegionPins> regionMap({
    required String slug,
    required String language,
    String category = '',
    MapQueryFilters filters = const MapQueryFilters(),
  }) async {
    final effectiveCategory =
        (filters.category != null && filters.category!.isNotEmpty) ? filters.category! : category;
    final params = <String, dynamic>{
      'language': language,
      if (effectiveCategory.isNotEmpty) 'category': effectiveCategory,
      if (filters.minPrice != null && filters.minPrice! > 0) 'minPrice': filters.minPrice,
      if (filters.maxPrice != null && filters.maxPrice! > 0) 'maxPrice': filters.maxPrice,
      if (filters.guests != null && filters.guests! > 0) 'guests': filters.guests,
      if (filters.bounds != null) ...{
        'south': filters.bounds!.south.toStringAsFixed(4),
        'west': filters.bounds!.west.toStringAsFixed(4),
        'north': filters.bounds!.north.toStringAsFixed(4),
        'east': filters.bounds!.east.toStringAsFixed(4),
      },
    };
    final cacheKey = '$slug|${params.entries.map((e) => '${e.key}=${e.value}').join('&')}';
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    final response = await _dio.get<Map<String, dynamic>>(
      '/regions/${Uri.encodeComponent(slug)}/map',
      queryParameters: params,
    );
    final result = RegionPins.fromJson(response.data!);
    if (_cache.length > 40) _cache.clear();
    _cache[cacheKey] = result;
    return result;
  }

  Future<PublicMapPoint?> getHostMapPoint(String listingId) async {
    final response = await _dio.get<dynamic>(
      '/host/listings/${Uri.encodeComponent(listingId)}/map-point',
    );
    if (response.data is Map<String, dynamic>) {
      return PublicMapPoint.fromJson(response.data as Map<String, dynamic>);
    }
    return null;
  }

  Future<void> saveHostMapPoint(String listingId, PublicMapPoint point) async {
    await _dio.put<void>(
      '/host/listings/${Uri.encodeComponent(listingId)}/map-point',
      data: point.toJson(),
    );
  }

  Future<void> removeHostMapPoint(String listingId) async {
    await _dio.delete<void>(
      '/host/listings/${Uri.encodeComponent(listingId)}/map-point',
    );
  }
}

final regionMapServiceProvider = Provider<RegionMapService>((ref) {
  return RegionMapService(ref.watch(dioProvider));
});
