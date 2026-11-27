import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/models/review_models.dart';
import '../../../data/services/review_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';

/// Matches `src/app/catalog/reviews/guest-review.ts` (`/trips/:bookingId/review`):
/// - Checks eligibility (`GET /bookings/:id/review`)
/// - Shows already-submitted review if present, unavailability notice if stay hasn't ended,
///   or a 6-criterion 1..5 star selector + optional comment form (`POST /bookings/:id/review`)
class GuestReviewScreen extends ConsumerStatefulWidget {
  const GuestReviewScreen({
    super.key,
    required this.bookingId,
  });

  final String bookingId;

  @override
  ConsumerState<GuestReviewScreen> createState() => _GuestReviewScreenState();
}

class _GuestReviewScreenState extends ConsumerState<GuestReviewScreen> {
  final _commentCtrl = TextEditingController();
  final Map<ReviewCriterion, int> _ratings = {
    for (final c in ReviewCriterion.values) c: 5,
  };

  GuestReviewStatus? _status;
  bool _loading = true;
  bool _submitting = false;
  Object? _error;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(reviewServiceProvider)
          .getBookingReview(widget.bookingId);
      if (!mounted) return;
      setState(() {
        _status = result;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      final saved = await ref.read(reviewServiceProvider).submitBookingReview(
            bookingId: widget.bookingId,
            ratings: Map<ReviewCriterion, int>.from(_ratings),
            comment: _commentCtrl.text,
          );
      if (!mounted) return;
      setState(() {
        _status = GuestReviewStatus(canReview: false, review: saved);
        _submitting = false;
      });
      final i18n = ref.read(i18nProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(i18n.text('reviews.saved'))),
      );
    } catch (_) {
      if (!mounted) return;
      final i18n = ref.read(i18nProvider);
      setState(() {
        _submitError = i18n.text('state.error');
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);

    return Directionality(
      textDirection: i18n.direction,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: AppBar(
          leading: IconButton(
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/trips');
              }
            },
            icon: const AppIcon(AppIconName.back, size: 22, matchTextDirection: true),
          ),
          title: Text(i18n.text('reviews.write')),
        ),
        body: _loading
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: SkeletonLoader(variant: SkeletonVariant.form, count: 4),
              )
            : _error != null
                ? ErrorStateView(
                    message: i18n.text('state.error'),
                    error: _error,
                    onRetry: _load,
                  )
                : _buildBody(i18n),
      ),
    );
  }

  Widget _buildBody(I18nState i18n) {
    final review = _status?.review;
    if (review != null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.cardRadius,
              border: Border.all(color: AppColors.lineCard),
              boxShadow: AppShadows.card,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusBadge(
                  label: i18n.text('reviews.saved'),
                  tone: StatusTone.confirmed,
                  icon: AppIconName.check,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const AppIcon(
                      AppIconName.star,
                      size: 22,
                      color: AppColors.star,
                      filled: true,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      review.overall.toStringAsFixed(1),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
                if (review.comment.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    review.comment,
                    style: const TextStyle(
                      fontSize: 14.5,
                      height: 1.6,
                      color: AppColors.ink,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => context.go('/trips'),
                    child: Text(i18n.text('nav.trips')),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (_status?.canReview != true) {
      return EmptyStateView(
        title: i18n.text('reviews.unavailable'),
        icon: AppIconName.star,
        actionLabel: i18n.text('nav.trips'),
        onAction: () => context.go('/trips'),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.cardRadius,
            border: Border.all(color: AppColors.lineCard),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                i18n.text('reviews.criteria'),
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 14),
              ...ReviewCriterion.values.map((criterion) {
                final score = _ratings[criterion] ?? 5;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          i18n.text('reviews.${criterion.key}'),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(5, (idx) {
                          final starValue = idx + 1;
                          final filled = starValue <= score;
                          return IconButton(
                            constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                            padding: EdgeInsets.zero,
                            onPressed: _submitting
                                ? null
                                : () => setState(() => _ratings[criterion] = starValue),
                            icon: AppIcon(
                              AppIconName.star,
                              size: 20,
                              color: filled ? AppColors.star : AppColors.line,
                              filled: filled,
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                );
              }),
              const Divider(height: 22),
              TextField(
                controller: _commentCtrl,
                enabled: !_submitting,
                maxLines: 4,
                maxLength: 1000,
                decoration: InputDecoration(
                  labelText: i18n.text('reviews.comment'),
                  alignLabelWithHint: true,
                ),
              ),
              if (_submitError != null) ...[
                const SizedBox(height: 10),
                Text(
                  _submitError!,
                  style: const TextStyle(fontSize: 13, color: AppColors.errorText),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  child: Text(
                    _submitting
                        ? (i18n.isArabic ? 'جاري النشر…' : 'Submitting…')
                        : i18n.text('reviews.send'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
