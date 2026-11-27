/// Matches `Activity`, `Slot`, `Estimate` (`experiences.ts`) and `Reservation` (`reservations.ts`).
class ExperienceActivity {
  const ExperienceActivity({
    required this.id,
    required this.title,
    required this.titleEn,
    required this.description,
    required this.descriptionEn,
    required this.location,
    required this.locationEn,
    required this.category,
    required this.pricing,
    required this.unitPrice,
    required this.durationMinutes,
    required this.status,
    required this.imageUrl,
    this.rating,
    this.reviewCount,
    required this.highlightsAr,
    required this.highlightsEn,
    required this.includesAr,
    required this.includesEn,
    required this.hostNameAr,
    required this.hostNameEn,
    this.hostVerified = false,
    this.pickupLocation,
    this.dropoffLocation,
    this.features = const [],
    this.galleryUrls = const [],
    this.places = const [],
  });

  final String id;
  final String title;
  final String titleEn;
  final String description;
  final String descriptionEn;
  final String location;
  final String locationEn;
  final String category; // dynamic slug from /catalog-options ('qr' | 'marine' | 'car-rental' | 'safari' | 'tour' | 'transfer' | ...)
  final String pricing; // 'Person' | 'Group'
  final double unitPrice;
  final int durationMinutes;
  final String status;
  final String imageUrl;
  final double? rating;
  final int? reviewCount;
  final List<String> highlightsAr;
  final List<String> highlightsEn;
  final List<String> includesAr;
  final List<String> includesEn;
  final String hostNameAr;
  final String hostNameEn;
  final bool hostVerified;
  final String? pickupLocation;
  final String? dropoffLocation;
  final List<String> features;
  final List<String> galleryUrls;
  final List<String> places;

  String localizedTitle(bool isEnglish) => isEnglish && titleEn.isNotEmpty ? titleEn : title;
  String localizedDescription(bool isEnglish) =>
      isEnglish && descriptionEn.isNotEmpty ? descriptionEn : description;
  String localizedLocation(bool isEnglish) =>
      isEnglish && locationEn.isNotEmpty ? locationEn : location;
  String localizedHostName(bool isEnglish) => isEnglish
      ? (hostNameEn.isNotEmpty ? hostNameEn : hostNameAr)
      : (hostNameAr.isNotEmpty ? hostNameAr : hostNameEn);
  List<String> localizedHighlights(bool isEnglish) => isEnglish ? highlightsEn : highlightsAr;
  List<String> localizedIncludes(bool isEnglish) => isEnglish ? includesEn : includesAr;

  List<String> get allPhotos {
    final seen = <String>{};
    final result = <String>[];
    for (final p in [resolvedImageAssetOrUrl, ...galleryUrls]) {
      if (p.isNotEmpty && seen.add(p)) result.add(p);
    }
    return result;
  }

  /// Mirrors `Experiences.image()` demo photo mapping from `experiences.ts`.
  String get resolvedImageAssetOrUrl {
    if (imageUrl.startsWith('/assets/experience-photos/')) return imageUrl;
    final file = imageUrl.split('/').last;
    const demoPhotos = <String, String>{
      'exp-pyramids.svg': '/assets/experience-photos/giza-pyramids.jpg',
      'exp-desert.svg': '/assets/experience-photos/desert-safari.jpg',
      'exp-cairo.svg': '/assets/experience-photos/old-cairo.jpg',
      'exp-reef.svg': '/assets/experience-photos/red-sea-snorkeling.jpg',
      'exp-nile.svg': '/assets/experience-photos/cairo-nile.jpg',
      'exp-transfer.svg': '/assets/experience-photos/airport-transfer.jpg',
    };
    if (file == 'exp-boat.svg') {
      return titleEn.toLowerCase().contains('sunset')
          ? '/assets/experience-photos/el-gouna-yacht.jpg'
          : '/assets/experience-photos/red-sea-snorkeling.jpg';
    }
    return demoPhotos[file] ?? (imageUrl.isNotEmpty ? imageUrl : '/assets/exp-cairo.svg');
  }

  factory ExperienceActivity.fromJson(Map<String, dynamic> json) {
    List<String> strList(String key) => (json[key] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);

    return ExperienceActivity(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      titleEn: (json['titleEn'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      descriptionEn: (json['descriptionEn'] ?? '').toString(),
      location: (json['location'] ?? '').toString(),
      locationEn: (json['locationEn'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      pricing: (json['pricing'] ?? 'Person').toString(),
      unitPrice: (json['unitPrice'] as num?)?.toDouble() ?? 0,
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 0,
      status: (json['status'] ?? '').toString(),
      imageUrl: (json['imageUrl'] ?? '').toString(),
      rating: (json['rating'] as num?)?.toDouble(),
      reviewCount: (json['reviewCount'] as num?)?.toInt(),
      highlightsAr: strList('highlightsAr'),
      highlightsEn: strList('highlightsEn'),
      includesAr: strList('includesAr'),
      includesEn: strList('includesEn'),
      hostNameAr: (json['hostNameAr'] ?? '').toString(),
      hostNameEn: (json['hostNameEn'] ?? '').toString(),
      hostVerified: json['hostVerified'] == true,
      pickupLocation: json['pickupLocation'] as String?,
      dropoffLocation: json['dropoffLocation'] as String?,
      features: strList('features'),
      galleryUrls: strList('galleryUrls'),
      places: strList('places'),
    );
  }
}

class ExperienceSlot {
  const ExperienceSlot({
    required this.id,
    required this.startsAt,
    required this.capacity,
    required this.availableSeats,
    required this.price,
    this.specialPrice,
    this.place,
  });

  final String id;
  final String startsAt;
  final int capacity;
  final int availableSeats;
  final double price;
  final double? specialPrice;
  final String? place;

  factory ExperienceSlot.fromJson(Map<String, dynamic> json) => ExperienceSlot(
        id: (json['id'] ?? '').toString(),
        startsAt: (json['startsAt'] ?? '').toString(),
        capacity: (json['capacity'] as num?)?.toInt() ?? 0,
        availableSeats: (json['availableSeats'] as num?)?.toInt() ?? 0,
        price: (json['price'] as num?)?.toDouble() ?? 0,
        specialPrice: (json['specialPrice'] as num?)?.toDouble(),
        place: json['place'] as String?,
      );
}

class ExperienceEstimate {
  const ExperienceEstimate({
    required this.activityId,
    required this.slotId,
    required this.attendees,
    required this.subtotal,
    required this.serviceFee,
    required this.total,
    required this.idempotencyKey,
  });

  final String activityId;
  final String slotId;
  final int attendees;
  final double subtotal;
  final double serviceFee;
  final double total;
  final String idempotencyKey;
}

class ExperienceReservation {
  const ExperienceReservation({
    required this.id,
    required this.title,
    required this.startsAt,
    required this.attendees,
    required this.state,
    required this.total,
    required this.expiresAt,
    this.paymentMethod,
    this.voucherCode,
  });

  final String id;
  final String title;
  final String startsAt;
  final int attendees;
  final String state;
  final double total;
  final String expiresAt;
  final String? paymentMethod;
  final String? voucherCode;

  bool get isConfirmed => state == 'Confirmed' || state == 'Paid';

  factory ExperienceReservation.fromJson(Map<String, dynamic> json) =>
      ExperienceReservation(
        id: (json['id'] ?? '').toString(),
        title: (json['title'] ?? '').toString(),
        startsAt: (json['startsAt'] ?? '').toString(),
        attendees: (json['attendees'] as num?)?.toInt() ?? 1,
        state: (json['state'] ?? '').toString(),
        total: (json['total'] as num?)?.toDouble() ?? 0,
        expiresAt: (json['expiresAt'] ?? '').toString(),
        paymentMethod: json['paymentMethod'] as String?,
        voucherCode: json['voucherCode'] as String?,
      );
}
