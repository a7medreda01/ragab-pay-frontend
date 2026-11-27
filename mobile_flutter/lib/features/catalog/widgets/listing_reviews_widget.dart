import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/review_models.dart';
import '../../../data/services/review_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';

/// Matches `src/app/catalog/reviews/listing-reviews.ts`:
/// - Fetches summary + reviews with optional criterion filter (`cleanliness`..`value`)
/// - Shows rating distribution bars, 6-criterion averages (tappable to filter top-5 reviews),
///   verified / demo review badges, pagination ("Show more"), and host reply composer when `canReply`
class ListingReviewsWidget extends ConsumerStatefulWidget {
  const ListingReviewsWidget({
    super.key,
    required this.listingId,
    this.previewOnly = false,
    this.onShowAll,
  });

  final String listingId;
  final bool previewOnly;
  final VoidCallback? onShowAll;

  @override
  ConsumerState<ListingReviewsWidget> createState() => _ListingReviewsWidgetState();
}

class _ListingReviewsWidgetState extends ConsumerState<ListingReviewsWidget> {
  static const int _pageSize = 10;

  ReviewSummary? _summary;
  List<Review> _reviews = const [];
  bool _canReply = false;
  ReviewCriterion? _selectedCriterion;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  Object? _error;

  final Map<String, TextEditingController> _replyControllers = {};
  final Set<String> _replyingIds = {};

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void didUpdateWidget(covariant ListingReviewsWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listingId != widget.listingId) {
      _selectedCriterion = null;
      _load(reset: true);
    }
  }

  @override
  void dispose() {
    for (final ctrl in _replyControllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      if (_loadingMore || !_hasMore) return;
      setState(() => _loadingMore = true);
    }

    try {
      final limit = widget.previewOnly ? 3 : _pageSize;
      final offset = reset ? 0 : _reviews.length;
      final page = await ref.read(reviewServiceProvider).listForListing(
            widget.listingId,
            offset: offset,
            limit: limit,
            criterion: _selectedCriterion,
            includeSummary: reset,
          );
      if (!mounted) return;
      setState(() {
        if (reset && page.summary != null) {
          _summary = page.summary;
        }
        _canReply = page.canReply;
        _reviews = reset ? page.items : [..._reviews, ...page.items];
        _hasMore = !widget.previewOnly && page.items.length >= limit;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  void _toggleCriterion(ReviewCriterion criterion) {
    setState(() {
      _selectedCriterion = _selectedCriterion == criterion ? null : criterion;
    });
    _load(reset: true);
  }

  Future<void> _sendReply(Review review) async {
    final ctrl = _replyControllers[review.id];
    final text = ctrl?.text.trim() ?? '';
    if (text.isEmpty || _replyingIds.contains(review.id)) return;

    setState(() => _replyingIds.add(review.id));
    try {
      await ref.read(reviewServiceProvider).replyToReview(
            listingId: widget.listingId,
            reviewId: review.id,
            text: text,
          );
      if (!mounted) return;
      ctrl?.clear();
      await _load(reset: true);
    } catch (_) {
      if (mounted) {
        final i18n = ref.read(i18nProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(i18n.text('state.error'))),
        );
      }
    } finally {
      if (mounted) setState(() => _replyingIds.remove(review.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          i18n.text('reviews.title'),
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 12),
        if (_loading)
          SkeletonLoader(
            variant: SkeletonVariant.review,
            count: widget.previewOnly ? 2 : 4,
          )
        else if (_error != null)
          ErrorStateView(
            message: i18n.text('state.error'),
            error: _error,
            onRetry: () => _load(reset: true),
          )
        else if (_reviews.isEmpty && (_summary?.count ?? 0) == 0)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.buttonRadius,
              border: Border.all(color: AppColors.lineCard),
            ),
            child: Text(
              i18n.text('reviews.empty'),
              style: const TextStyle(fontSize: 14, color: AppColors.muted),
            ),
          )
        else ...[
          if (_summary != null && _summary!.count > 0) _buildSummary(_summary!, i18n),
          const SizedBox(height: 16),
          Text(
            i18n.text('reviews.guestVoices'),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 10),
          if (_reviews.isEmpty)
            Text(
              i18n.text('reviews.empty'),
              style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
            )
          else
            ..._reviews.map((review) => _buildReviewCard(review, i18n)),
          const SizedBox(height: 12),
          if (widget.previewOnly && (_summary?.count ?? 0) > _reviews.length && widget.onShowAll != null)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: widget.onShowAll,
                child: Text(i18n.text('detail.moreReviews')),
              ),
            )
          else if (!widget.previewOnly && _hasMore)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _loadingMore ? null : () => _load(reset: false),
                child: Text(
                  _loadingMore
                      ? (i18n.isArabic ? 'جاري التحميل…' : 'Loading…')
                      : i18n.text('detail.showMore'),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildSummary(ReviewSummary summary, I18nState i18n) {
    final total = summary.count > 0 ? summary.count : 1;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.cardRadius,
        border: Border.all(color: AppColors.lineCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const AppIcon(AppIconName.star, size: 24, color: AppColors.star, filled: true),
              const SizedBox(width: 8),
              Text(
                summary.average.toStringAsFixed(2),
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      i18n.text('reviews.overall'),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    Text(
                      i18n.text('listing.reviewCount', {'count': summary.count}),
                      style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (summary.distribution.isNotEmpty) ...[
            const SizedBox(height: 14),
            ...summary.distribution.map((band) {
              final ratio = (band.count / total).clamp(0.0, 1.0);
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text(
                        '${band.stars}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: AppRadius.pillRadius,
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 7,
                          backgroundColor: AppColors.surfaceSubtle,
                          valueColor: const AlwaysStoppedAnimation<Color>(AppColors.blue),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 28,
                      child: Text(
                        '${band.count}',
                        textAlign: TextAlign.end,
                        style: const TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
          if (summary.criteria.isNotEmpty) ...[
            const Divider(height: 22),
            Text(
              i18n.text('reviews.topScores'),
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ReviewCriterion.values.map((criterion) {
                final stat = summary.criteria[criterion];
                if (stat == null) return const SizedBox.shrink();
                final selected = _selectedCriterion == criterion;
                return FilterChip(
                  selected: selected,
                  label: Text(
                    '${i18n.text('reviews.${criterion.key}')} · ${stat.average.toStringAsFixed(1)}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? AppColors.blue : AppColors.ink,
                    ),
                  ),
                  selectedColor: AppColors.verifiedBg,
                  backgroundColor: AppColors.canvas,
                  side: BorderSide(color: selected ? AppColors.blue : AppColors.line),
                  onSelected: (_) => _toggleCriterion(criterion),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReviewCard(Review review, I18nState i18n) {
    final replyCtrl = _replyControllers.putIfAbsent(review.id, TextEditingController.new);
    final isReplying = _replyingIds.contains(review.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.tile),
        border: Border.all(color: AppColors.lineCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: AppColors.surfaceSubtle,
                child: const AppIcon(AppIconName.person, size: 18, color: AppColors.blue),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (review.guestName?.isNotEmpty == true)
                          ? review.guestName!
                          : (i18n.isArabic ? 'ضيف' : 'Guest'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    Text(
                      CairoTime.formatShortDate(review.createdAt, i18n.language),
                      style: const TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppIcon(AppIconName.star, size: 14, color: AppColors.star, filled: true),
                  const SizedBox(width: 4),
                  Text(
                    review.overall.toStringAsFixed(1),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              StatusBadge(
                label: review.isDemo ? i18n.text('reviews.demo') : i18n.text('reviews.verified'),
                tone: review.isDemo ? StatusTone.neutral : StatusTone.confirmed,
              ),
            ],
          ),
          if (review.comment.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              review.comment,
              style: const TextStyle(
                fontSize: 14,
                height: 1.5,
                color: AppColors.ink,
              ),
            ),
          ],
          if (review.hostReply != null && review.hostReply!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.canvas,
                borderRadius: AppRadius.buttonRadius,
                border: Border.all(color: AppColors.lineLight),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    i18n.text('reviews.hostReply'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    review.hostReply!,
                    style: const TextStyle(fontSize: 13.5, color: AppColors.ink),
                  ),
                ],
              ),
            ),
          ] else if (_canReply && !review.isDemo) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: replyCtrl,
                    decoration: InputDecoration(
                      hintText: i18n.text('reviews.hostReply'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: isReplying ? null : () => _sendReply(review),
                  child: Text(i18n.text('reviews.sendReply')),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
