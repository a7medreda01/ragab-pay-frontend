import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/dio_client.dart';
import '../models/listing_models.dart';

/// Matches `src/app/catalog/catalog.service.ts` and `src/app/catalog/catalog-options.ts`.
class CatalogService {
  CatalogService(this._dio);
  final Dio _dio;

  Future<PagedListings> list([ListingSearch filters = const ListingSearch()]) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/listings',
      queryParameters: filters.toQueryParams(),
    );
    return PagedListings.fromJson(response.data ?? const {});
  }

  Future<Listing> getById(
    String id, {
    String language = 'ar',
    bool includeReviews = true,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/listings/${Uri.encodeComponent(id)}',
      queryParameters: {
        'language': language,
        'includeReviews': includeReviews,
      },
    );
    return Listing.fromJson(response.data!);
  }

  Future<List<CatalogOption>> getCatalogOptions() async {
    final response = await _dio.get<List<dynamic>>('/catalog-options');
    return (response.data ?? const [])
        .map((e) => CatalogOption.fromJson(e as Map<String, dynamic>))
        .where((o) => o.isActive)
        .toList(growable: false);
  }
}

final catalogServiceProvider = Provider<CatalogService>((ref) {
  return CatalogService(ref.watch(dioProvider));
});

/// State holding live `/api/v1/catalog-options` (cities, service categories, amenities, etc.).
class CatalogOptionsState {
  const CatalogOptionsState({
    this.rows = const [],
    this.loaded = false,
    this.failed = false,
  });

  final List<CatalogOption> rows;
  final bool loaded;
  final bool failed;

  List<CatalogOption> list(String kind) =>
      rows.where((r) => r.kind == kind).toList(growable: false);

  List<CatalogOption> popularAmenities() =>
      list('amenity').where((r) => r.isPopular).toList(growable: false);

  String name(String kind, String slug, {required bool isArabic}) {
    for (final row in rows) {
      if (row.kind == kind && row.slug == slug) {
        return row.localizedName(isArabic);
      }
    }
    return slug;
  }

  CatalogOption? find(String kind, String slug) {
    for (final row in rows) {
      if (row.kind == kind && row.slug == slug) return row;
    }
    return null;
  }
}

class CatalogOptionsNotifier extends Notifier<CatalogOptionsState> {
  @override
  CatalogOptionsState build() {
    Future.microtask(reload);
    return const CatalogOptionsState();
  }

  Future<void> reload() async {
    try {
      final rows = await ref.read(catalogServiceProvider).getCatalogOptions();
      state = CatalogOptionsState(rows: rows, loaded: true, failed: false);
    } catch (_) {
      state = CatalogOptionsState(rows: state.rows, loaded: true, failed: true);
    }
  }
}

final catalogOptionsProvider =
    NotifierProvider<CatalogOptionsNotifier, CatalogOptionsState>(CatalogOptionsNotifier.new);
