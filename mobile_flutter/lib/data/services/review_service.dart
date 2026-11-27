import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/dio_client.dart';
import '../models/review_models.dart';

/// Matches review endpoints in `listing-reviews.ts` and `guest-review.ts`.
class ReviewService {
  ReviewService(this._dio);
  final Dio _dio;

  Future<ListingReviewsPage> listForListing(
    String listingId, {
    int offset = 0,
    int? limit,
    ReviewCriterion? criterion,
    bool includeSummary = true,
  }) async {
    final params = <String, dynamic>{
      'offset': offset,
      if (limit != null) 'limit': limit,
      if (criterion != null) 'criterion': criterion.key,
      if (includeSummary) 'includeSummary': true,
    };
    final response = await _dio.get<Map<String, dynamic>>(
      '/listings/${Uri.encodeComponent(listingId)}/reviews',
      queryParameters: params,
    );
    return ListingReviewsPage.fromJson(response.data ?? const {});
  }

  Future<void> replyToReview({
    required String listingId,
    required String reviewId,
    required String text,
  }) async {
    await _dio.post<void>(
      '/listings/${Uri.encodeComponent(listingId)}/reviews/${Uri.encodeComponent(reviewId)}/reply',
      data: {'text': text.trim()},
    );
  }

  Future<GuestReviewStatus> getBookingReview(String bookingId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/bookings/${Uri.encodeComponent(bookingId)}/review',
    );
    return GuestReviewStatus.fromJson(response.data ?? const {});
  }

  Future<Review> submitBookingReview({
    required String bookingId,
    required Map<ReviewCriterion, int> ratings,
    required String comment,
  }) async {
    final payload = <String, dynamic>{
      for (final entry in ratings.entries) entry.key.key: entry.value,
      'comment': comment.trim(),
    };
    final response = await _dio.post<Map<String, dynamic>>(
      '/bookings/${Uri.encodeComponent(bookingId)}/review',
      data: payload,
    );
    return Review.fromJson(response.data!);
  }
}

final reviewServiceProvider = Provider<ReviewService>((ref) {
  return ReviewService(ref.watch(dioProvider));
});
