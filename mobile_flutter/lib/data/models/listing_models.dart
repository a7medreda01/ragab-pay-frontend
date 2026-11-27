import 'map_models.dart';

/// Matches `CatalogOption` from `src/app/catalog/catalog-options.ts`.
class CatalogOption {
  const CatalogOption({
    required this.kind,
    required this.slug,
    required this.nameAr,
    required this.nameEn,
    required this.icon,
    this.groupSlug,
    required this.sortOrder,
    required this.isActive,
    required this.isPopular,
  });

  final String kind; // 'city' | 'service' | 'amenity' | 'service-feature' | 'category'
  final String slug;
  final String nameAr;
  final String nameEn;
  final String icon;
  final String? groupSlug;
  final int sortOrder;
  final bool isActive;
  final bool isPopular;

  String localizedName(bool isArabic) => isArabic ? nameAr : nameEn;

  factory CatalogOption.fromJson(Map<String, dynamic> json) => CatalogOption(
        kind: (json['kind'] ?? '').toString(),
        slug: (json['slug'] ?? '').toString(),
        nameAr: (json['nameAr'] ?? '').toString(),
        nameEn: (json['nameEn'] ?? '').toString(),
        icon: (json['icon'] ?? '').toString(),
        groupSlug: json['groupSlug'] as String?,
        sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
        isActive: json['isActive'] != false,
        isPopular: json['isPopular'] == true,
      );
}

class ListingDisplayPrice {
  const ListingDisplayPrice({required this.amount, required this.unit});
  final double amount;
  final String unit;
}

/// Mirrors `listingDisplayPrice` from `src/app/catalog/listing.ts`.
ListingDisplayPrice listingDisplayPrice({
  required double nightlyRate,
  double? weeklyRate,
  double? monthlyRate,
  double? yearlyRate,
  String? defaultPricePeriod,
  required bool isArabic,
}) {
  if (defaultPricePeriod == 'Week' && weeklyRate != null && weeklyRate > 0) {
    return ListingDisplayPrice(amount: weeklyRate, unit: isArabic ? 'أسبوع' : 'week');
  }
  if (defaultPricePeriod == 'Month' && monthlyRate != null && monthlyRate > 0) {
    return ListingDisplayPrice(amount: monthlyRate, unit: isArabic ? 'شهر' : 'month');
  }
  if (defaultPricePeriod == 'Year' && yearlyRate != null && yearlyRate > 0) {
    return ListingDisplayPrice(amount: yearlyRate, unit: isArabic ? 'سنة' : 'year');
  }
  return ListingDisplayPrice(amount: nightlyRate, unit: isArabic ? 'ليلة' : 'night');
}

/// Matches `Listing` (`listing.ts`), `ListingSearch` & `PagedListings` (`catalog.service.ts`),
/// `ManagedListing` (`listing-management.ts`), `ListingDraft` (`listing-wizard.ts`),
/// and `Calendar` (`listing-calendar.ts`).
class Listing {
  const Listing({
    required this.id,
    required this.name,
    required this.location,
    required this.category,
    required this.description,
    required this.nightlyRate,
    required this.guests,
    required this.imageUrl,
    this.galleryUrls,
    this.ownerVerified,
    this.bedrooms,
    this.beds,
    this.bathrooms,
    this.amenities,
    this.reviewCount,
    this.rating,
    this.mapPoint,
    this.address,
    this.weekendNightlyRate,
    this.weeklyRate,
    this.monthlyRate,
    this.yearlyRate,
    this.defaultPricePeriod,
  });

  final String id;
  final String name;
  final String location;
  final String category;
  final String description;
  final double nightlyRate;
  final int guests;
  final String imageUrl;
  final List<String>? galleryUrls;
  final bool? ownerVerified;
  final int? bedrooms;
  final int? beds;
  final int? bathrooms;
  final List<String>? amenities;
  final int? reviewCount;
  final double? rating;
  final PublicMapPoint? mapPoint;
  final String? address;
  final double? weekendNightlyRate;
  final double? weeklyRate;
  final double? monthlyRate;
  final double? yearlyRate;
  final String? defaultPricePeriod; // 'Night' | 'Week' | 'Month' | 'Year'

  ListingDisplayPrice displayPrice(bool isArabic) => listingDisplayPrice(
        nightlyRate: nightlyRate,
        weeklyRate: weeklyRate,
        monthlyRate: monthlyRate,
        yearlyRate: yearlyRate,
        defaultPricePeriod: defaultPricePeriod,
        isArabic: isArabic,
      );

  factory Listing.fromJson(Map<String, dynamic> json) {
    return Listing(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      location: (json['location'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      nightlyRate: (json['nightlyRate'] as num?)?.toDouble() ?? 0,
      guests: (json['guests'] as num?)?.toInt() ?? 1,
      imageUrl: (json['imageUrl'] ?? '').toString(),
      galleryUrls: (json['galleryUrls'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .where((s) => s.isNotEmpty)
          .toList(growable: false),
      ownerVerified: json['ownerVerified'] as bool?,
      bedrooms: (json['bedrooms'] as num?)?.toInt(),
      beds: (json['beds'] as num?)?.toInt(),
      bathrooms: (json['bathrooms'] as num?)?.toInt(),
      amenities: (json['amenities'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(growable: false),
      reviewCount: (json['reviewCount'] as num?)?.toInt(),
      rating: (json['rating'] as num?)?.toDouble(),
      mapPoint: json['mapPoint'] is Map<String, dynamic>
          ? PublicMapPoint.fromJson(json['mapPoint'] as Map<String, dynamic>)
          : null,
      address: json['address'] as String?,
      weekendNightlyRate: (json['weekendNightlyRate'] as num?)?.toDouble(),
      weeklyRate: (json['weeklyRate'] as num?)?.toDouble(),
      monthlyRate: (json['monthlyRate'] as num?)?.toDouble(),
      yearlyRate: (json['yearlyRate'] as num?)?.toDouble(),
      defaultPricePeriod: json['defaultPricePeriod'] as String?,
    );
  }

  /// Combines cover image + backend `galleryUrls` + demo gallery fallback.
  List<String> get galleryPhotos {
    final cover = imageUrl.isEmpty ? '/assets/listing-fallback.svg' : imageUrl;
    if (galleryUrls != null && galleryUrls!.isNotEmpty) {
      final seen = <String>{};
      final all = <String>[];
      for (final u in [cover, ...galleryUrls!]) {
        if (u.isNotEmpty && seen.add(u)) all.add(u);
      }
      return all;
    }
    if (cover != '/assets/demo-stays/family.jpg' || id != 'dev-capital-family') {
      return [cover];
    }
    return [
      cover,
      '/assets/demo-stays/gallery/family-balcony.jpg',
      '/assets/demo-stays/gallery/family-bedroom.jpg',
      '/assets/demo-stays/gallery/family-dining.jpg',
      '/assets/demo-stays/gallery/family-twin.jpg',
    ];
  }
}

class ListingSearch {
  const ListingSearch({
    this.amenities,
    this.destination,
    this.category,
    this.guests,
    this.minimumPrice,
    this.maximumPrice,
    this.checkIn,
    this.checkOut,
    this.sort = 'newest',
    this.page = 1,
    this.pageSize = 24,
    this.language = 'ar',
  });

  final String? amenities;
  final String? destination;
  final String? category;
  final int? guests;
  final double? minimumPrice;
  final double? maximumPrice;
  final String? checkIn;
  final String? checkOut;
  final String sort; // 'newest' | 'price_asc' | 'price_desc'
  final int page;
  final int pageSize;
  final String language; // 'ar' | 'en'

  Map<String, dynamic> toQueryParams() {
    final map = <String, dynamic>{
      'language': language,
      'page': page,
      'pageSize': pageSize,
      'sort': sort,
    };
    if (amenities != null && amenities!.trim().isNotEmpty) {
      map['amenities'] = amenities!.trim();
    }
    if (destination != null && destination!.trim().isNotEmpty) {
      map['destination'] = destination!.trim();
    }
    if (category != null && category!.isNotEmpty) map['category'] = category;
    if (guests != null && guests! > 0) map['guests'] = guests;
    if (minimumPrice != null) map['minimumPrice'] = minimumPrice;
    if (maximumPrice != null) map['maximumPrice'] = maximumPrice;
    if (checkIn != null && checkIn!.isNotEmpty) map['checkIn'] = checkIn;
    if (checkOut != null && checkOut!.isNotEmpty) map['checkOut'] = checkOut;
    return map;
  }

  ListingSearch copyWith({
    String? amenities,
    bool clearAmenities = false,
    String? destination,
    bool clearDestination = false,
    String? category,
    bool clearCategory = false,
    int? guests,
    bool clearGuests = false,
    double? minimumPrice,
    bool clearMinPrice = false,
    double? maximumPrice,
    bool clearMaxPrice = false,
    String? checkIn,
    bool clearDates = false,
    String? checkOut,
    String? sort,
    int? page,
    int? pageSize,
    String? language,
  }) {
    return ListingSearch(
      amenities: clearAmenities ? null : (amenities ?? this.amenities),
      destination: clearDestination ? null : (destination ?? this.destination),
      category: clearCategory ? null : (category ?? this.category),
      guests: clearGuests ? null : (guests ?? this.guests),
      minimumPrice: clearMinPrice ? null : (minimumPrice ?? this.minimumPrice),
      maximumPrice: clearMaxPrice ? null : (maximumPrice ?? this.maximumPrice),
      checkIn: clearDates ? null : (checkIn ?? this.checkIn),
      checkOut: clearDates ? null : (checkOut ?? this.checkOut),
      sort: sort ?? this.sort,
      page: page ?? this.page,
      pageSize: pageSize ?? this.pageSize,
      language: language ?? this.language,
    );
  }
}

class PagedListings {
  const PagedListings({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.totalItems,
    required this.totalPages,
  });

  final List<Listing> items;
  final int page;
  final int pageSize;
  final int totalItems;
  final int totalPages;

  factory PagedListings.fromJson(Map<String, dynamic> json) {
    return PagedListings(
      items: (json['items'] as List<dynamic>? ?? const [])
          .map((e) => Listing.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      page: (json['page'] as num?)?.toInt() ?? 1,
      pageSize: (json['pageSize'] as num?)?.toInt() ?? 24,
      totalItems: (json['totalItems'] as num?)?.toInt() ?? 0,
      totalPages: (json['totalPages'] as num?)?.toInt() ?? 0,
    );
  }
}

class ManagedListing {
  const ManagedListing({
    required this.id,
    required this.name,
    this.nameEn,
    required this.location,
    required this.category,
    required this.description,
    this.descriptionEn,
    required this.nightlyRate,
    this.weekendNightlyRate,
    this.weeklyRate,
    this.monthlyRate,
    this.yearlyRate,
    this.defaultPricePeriod,
    required this.guests,
    this.bedrooms,
    this.beds,
    this.bathrooms,
    this.privacyType,
    this.address,
    this.regionSlug,
    this.amenities,
    this.galleryUrls,
    required this.imageUrl,
    required this.status,
  });

  final String id;
  final String name;
  final String? nameEn;
  final String location;
  final String category;
  final String description;
  final String? descriptionEn;
  final double nightlyRate;
  final double? weekendNightlyRate;
  final double? weeklyRate;
  final double? monthlyRate;
  final double? yearlyRate;
  final String? defaultPricePeriod;
  final int guests;
  final int? bedrooms;
  final int? beds;
  final int? bathrooms;
  final String? privacyType;
  final String? address;
  final String? regionSlug;
  final List<String>? amenities;
  final List<String>? galleryUrls;
  final String imageUrl;
  final String status;

  factory ManagedListing.fromJson(Map<String, dynamic> json) {
    return ManagedListing(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      nameEn: json['nameEn'] as String?,
      location: (json['location'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      descriptionEn: json['descriptionEn'] as String?,
      nightlyRate: (json['nightlyRate'] as num?)?.toDouble() ?? 0,
      weekendNightlyRate: (json['weekendNightlyRate'] as num?)?.toDouble(),
      weeklyRate: (json['weeklyRate'] as num?)?.toDouble(),
      monthlyRate: (json['monthlyRate'] as num?)?.toDouble(),
      yearlyRate: (json['yearlyRate'] as num?)?.toDouble(),
      defaultPricePeriod: json['defaultPricePeriod'] as String?,
      guests: (json['guests'] as num?)?.toInt() ?? 1,
      bedrooms: (json['bedrooms'] as num?)?.toInt(),
      beds: (json['beds'] as num?)?.toInt(),
      bathrooms: (json['bathrooms'] as num?)?.toInt(),
      privacyType: json['privacyType'] as String?,
      address: json['address'] as String?,
      regionSlug: json['regionSlug'] as String?,
      amenities: (json['amenities'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(growable: false),
      galleryUrls: (json['galleryUrls'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(growable: false),
      imageUrl: (json['imageUrl'] ?? '').toString(),
      status: (json['status'] ?? 'Draft').toString(),
    );
  }
}

class ListingDraft {
  const ListingDraft({
    required this.name,
    this.nameEn,
    required this.location,
    required this.category,
    required this.description,
    this.descriptionEn,
    required this.nightlyRate,
    this.weekendNightlyRate,
    this.weeklyRate,
    this.monthlyRate,
    this.yearlyRate,
    this.defaultPricePeriod,
    required this.guests,
    this.bedrooms,
    this.beds,
    this.bathrooms,
    this.privacyType,
    this.address,
    this.amenities,
  });

  final String name;
  final String? nameEn;
  final String location;
  final String category;
  final String description;
  final String? descriptionEn;
  final double nightlyRate;
  final double? weekendNightlyRate;
  final double? weeklyRate;
  final double? monthlyRate;
  final double? yearlyRate;
  final String? defaultPricePeriod;
  final int guests;
  final int? bedrooms;
  final int? beds;
  final int? bathrooms;
  final String? privacyType;
  final String? address;
  final List<String>? amenities;

  Map<String, dynamic> toJson() => {
        'name': name,
        if (nameEn != null && nameEn!.isNotEmpty) 'nameEn': nameEn,
        'location': location,
        'category': category,
        'description': description,
        if (descriptionEn != null && descriptionEn!.isNotEmpty) 'descriptionEn': descriptionEn,
        'nightlyRate': nightlyRate,
        if (weekendNightlyRate != null) 'weekendNightlyRate': weekendNightlyRate,
        if (weeklyRate != null) 'weeklyRate': weeklyRate,
        if (monthlyRate != null) 'monthlyRate': monthlyRate,
        if (yearlyRate != null) 'yearlyRate': yearlyRate,
        if (defaultPricePeriod != null) 'defaultPricePeriod': defaultPricePeriod,
        'guests': guests,
        if (bedrooms != null) 'bedrooms': bedrooms,
        if (beds != null) 'beds': beds,
        if (bathrooms != null) 'bathrooms': bathrooms,
        if (privacyType != null) 'privacyType': privacyType,
        if (address != null && address!.isNotEmpty) 'address': address,
        if (amenities != null) 'amenities': amenities,
      };
}

class CalendarRate {
  const CalendarRate({required this.date, required this.rate});
  final String date;
  final double rate;

  factory CalendarRate.fromJson(Map<String, dynamic> json) => CalendarRate(
        date: (json['date'] ?? '').toString(),
        rate: (json['rate'] as num?)?.toDouble() ?? 0,
      );
}

class ListingCalendarData {
  const ListingCalendarData({
    required this.unavailable,
    required this.rates,
  });

  final List<String> unavailable;
  final List<CalendarRate> rates;

  factory ListingCalendarData.fromJson(Map<String, dynamic> json) {
    return ListingCalendarData(
      unavailable: (json['unavailable'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      rates: (json['rates'] as List<dynamic>? ?? const [])
          .map((e) => CalendarRate.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}
