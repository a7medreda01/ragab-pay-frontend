/// Matches `src/app/catalog/reviews/review-model.ts`.
enum ReviewCriterion {
  cleanliness('cleanliness'),
  accuracy('accuracy'),
  communication('communication'),
  location('location'),
  checkIn('checkIn'),
  value('value');

  const ReviewCriterion(this.key);
  final String key;

  static ReviewCriterion? tryParse(String? raw) {
    if (raw == null) return null;
    for (final c in ReviewCriterion.values) {
      if (c.key == raw) return c;
    }
    return null;
  }
}

class CriterionStat {
  const CriterionStat({required this.average, required this.topCount});
  final double average;
  final int topCount;

  factory CriterionStat.fromJson(Map<String, dynamic> json) => CriterionStat(
        average: (json['average'] as num?)?.toDouble() ?? 0,
        topCount: (json['topCount'] as num?)?.toInt() ?? 0,
      );
}

class RatingBand {
  const RatingBand({required this.stars, required this.count});
  final int stars;
  final int count;

  factory RatingBand.fromJson(Map<String, dynamic> json) => RatingBand(
        stars: (json['stars'] as num?)?.toInt() ?? 0,
        count: (json['count'] as num?)?.toInt() ?? 0,
      );
}

class ReviewSummary {
  const ReviewSummary({
    required this.count,
    required this.average,
    required this.distribution,
    required this.criteria,
  });

  final int count;
  final double average;
  final List<RatingBand> distribution;
  final Map<ReviewCriterion, CriterionStat> criteria;

  factory ReviewSummary.fromJson(Map<String, dynamic> json) {
    final map = <ReviewCriterion, CriterionStat>{};
    for (final c in ReviewCriterion.values) {
      final raw = json[c.key];
      if (raw is Map<String, dynamic>) {
        map[c] = CriterionStat.fromJson(raw);
      }
    }
    return ReviewSummary(
      count: (json['count'] as num?)?.toInt() ?? 0,
      average: (json['average'] as num?)?.toDouble() ?? 0,
      distribution: (json['distribution'] as List<dynamic>? ?? const [])
          .map((e) => RatingBand.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      criteria: map,
    );
  }
}

class Review {
  const Review({
    required this.id,
    required this.overall,
    required this.comment,
    required this.createdAt,
    required this.scores,
    this.hostReply,
    this.isDemo = false,
    this.guestName,
  });

  final String id;
  final double overall;
  final String comment;
  final String createdAt;
  final Map<ReviewCriterion, int> scores;
  final String? hostReply;
  final bool isDemo;
  final String? guestName;

  factory Review.fromJson(Map<String, dynamic> json) {
    final map = <ReviewCriterion, int>{};
    for (final c in ReviewCriterion.values) {
      map[c] = (json[c.key] as num?)?.toInt() ?? 0;
    }
    return Review(
      id: (json['id'] ?? '').toString(),
      overall: (json['overall'] as num?)?.toDouble() ?? 0,
      comment: (json['comment'] ?? '').toString(),
      createdAt: (json['createdAt'] ?? '').toString(),
      scores: map,
      hostReply: json['hostReply'] as String?,
      isDemo: json['isDemo'] == true,
      guestName: json['guestName'] as String?,
    );
  }
}

class ListingReviewsPage {
  const ListingReviewsPage({
    required this.items,
    required this.canReply,
    this.summary,
  });

  final List<Review> items;
  final bool canReply;
  final ReviewSummary? summary;

  factory ListingReviewsPage.fromJson(Map<String, dynamic> json) => ListingReviewsPage(
        items: (json['items'] as List<dynamic>? ?? const [])
            .map((e) => Review.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
        canReply: json['canReply'] == true,
        summary: json['summary'] is Map<String, dynamic>
            ? ReviewSummary.fromJson(json['summary'] as Map<String, dynamic>)
            : null,
      );
}

class GuestReviewStatus {
  const GuestReviewStatus({required this.canReview, this.review});
  final bool canReview;
  final Review? review;

  factory GuestReviewStatus.fromJson(Map<String, dynamic> json) => GuestReviewStatus(
        canReview: json['canReview'] == true,
        review: json['review'] is Map<String, dynamic>
            ? Review.fromJson(json['review'] as Map<String, dynamic>)
            : null,
      );
}
