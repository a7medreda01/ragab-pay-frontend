import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/api_config.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/listing_models.dart';
import '../../../data/services/catalog_service.dart';
import '../../../shared/widgets/favorite_toggle_button.dart';
import '../../../shared/widgets/ragab_image.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';
import '../widgets/booking_form_widget.dart';
import '../widgets/listing_features_widget.dart';
import '../widgets/listing_reviews_widget.dart';

/// Full Stay Detail page matching `src/app/catalog/listing-detail/listing-detail.ts` & `.html`:
/// - Photo carousel with gallery counter + fullscreen zoomable photo viewer
/// - Favorite toggle + Share stay link copy
/// - Facts & preview amenities (links to `/stay/:id/amenities`)
/// - Description with "Show more about this stay" link (`/stay/:id/about`)
/// - Map location link (`/map?region=...&stay=...`)
/// - Reviews preview (links to `/stay/:id/reviews`)
/// - Full BookingFormWidget
class ListingDetailScreen extends ConsumerStatefulWidget {
  const ListingDetailScreen({
    super.key,
    required this.listingId,
  });

  final String listingId;

  @override
  ConsumerState<ListingDetailScreen> createState() => _ListingDetailScreenState();
}

class _ListingDetailScreenState extends ConsumerState<ListingDetailScreen> {
  final PageController _photoController = PageController();

  Listing? _listing;
  bool _loading = true;
  Object? _error;
  int _photoIndex = 0;
  String? _lastLoadedLang;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(covariant ListingDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listingId != widget.listingId) {
      _photoIndex = 0;
      _load();
    }
  }

  @override
  void dispose() {
    _photoController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final lang = ref.read(i18nProvider).language.code;
    _lastLoadedLang = lang;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final listing = await ref
          .read(catalogServiceProvider)
          .getById(widget.listingId, language: lang);
      if (!mounted) return;
      setState(() {
        _listing = listing;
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

  Future<void> _shareLink(I18nState i18n) async {
    final shareUrl = '${ApiConfig.origin}/stay/${Uri.encodeComponent(widget.listingId)}';
    try {
      await Clipboard.setData(ClipboardData(text: shareUrl));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(i18n.text('detail.linkCopied'))),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(i18n.text('detail.copyFailed'))),
      );
    }
  }

  void _openFullscreenGallery(List<String> photos, int initialIndex, I18nState i18n) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _FullscreenGalleryViewer(
          photos: photos,
          initialIndex: initialIndex,
          i18n: i18n,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    if (_lastLoadedLang != null && _lastLoadedLang != i18n.language.code) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }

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
                context.go('/');
              }
            },
            icon: const AppIcon(AppIconName.back, size: 22, matchTextDirection: true),
          ),
          title: Text(_listing?.name ?? i18n.text('discover.stays')),
          actions: [
            IconButton(
              tooltip: i18n.text('detail.share'),
              onPressed: () => _shareLink(i18n),
              icon: const Icon(Icons.share_outlined, size: 21, color: AppColors.blue),
            ),
            if (_listing != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: FavoriteToggleButton(listingId: _listing!.id),
              ),
          ],
        ),
        body: _loading
            ? const SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: SkeletonLoader(variant: SkeletonVariant.detail),
              )
            : _error != null || _listing == null
                ? ErrorStateView(
                    message: i18n.text('detail.unavailable'),
                    error: _error,
                    onRetry: _load,
                  )
                : _buildContent(_listing!, i18n),
      ),
    );
  }

  Widget _buildContent(Listing listing, I18nState i18n) {
    final photos = listing.galleryPhotos;
    final encodedId = Uri.encodeComponent(listing.id);

    return RefreshIndicator(
      color: AppColors.blue,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          // Photo Gallery Carousel
          AspectRatio(
            aspectRatio: 16 / 10,
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.cardLarge),
                  child: PageView.builder(
                    controller: _photoController,
                    itemCount: photos.length,
                    onPageChanged: (index) => setState(() => _photoIndex = index),
                    itemBuilder: (_, index) => GestureDetector(
                      onTap: () => _openFullscreenGallery(photos, index, i18n),
                      child: RagabImage(
                        url: photos[index],
                        semanticLabel: listing.name,
                      ),
                    ),
                  ),
                ),
                PositionedDirectional(
                  bottom: 12,
                  end: 12,
                  child: InkWell(
                    onTap: () => _openFullscreenGallery(photos, _photoIndex, i18n),
                    borderRadius: AppRadius.pillRadius,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.navy.withValues(alpha: 0.82),
                        borderRadius: AppRadius.pillRadius,
                      ),
                      child: Text(
                        photos.length > 1
                            ? i18n.text('detail.photoNumber', {
                                'number': _photoIndex + 1,
                                'total': photos.length,
                              })
                            : i18n.text('detail.allPhotos'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.surface,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (RagabMedia.isDemoPhoto(listing.imageUrl)) ...[
            const SizedBox(height: 6),
            Text(
              i18n.text('listing.demoPhoto'),
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
          const SizedBox(height: 16),

          // Title, Badges & Rate
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusBadge(
                label: i18n.text('category.${listing.category}'),
                tone: StatusTone.neutral,
              ),
              if (listing.ownerVerified == true)
                StatusBadge(
                  label: i18n.text('listing.verified'),
                  tone: StatusTone.verified,
                ),
              if (listing.rating != null && listing.rating! > 0)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const AppIcon(
                      AppIconName.star,
                      size: 15,
                      color: AppColors.star,
                      filled: true,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      listing.rating!.toStringAsFixed(1),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    if (listing.reviewCount != null && listing.reviewCount! > 0) ...[
                      const SizedBox(width: 4),
                      Text(
                        '(${i18n.text('listing.reviewCount', {'count': listing.reviewCount})})',
                        style: const TextStyle(fontSize: 13, color: AppColors.muted),
                      ),
                    ],
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            listing.name,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const AppIcon(AppIconName.map, size: 16, color: AppColors.blue),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  listing.location,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${CairoTime.formatEgp(listing.nightlyRate, i18n)} / ${i18n.text('discover.night')}',
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 18),

          // Booking Form Panel
          BookingFormWidget(listing: listing),
          const SizedBox(height: 22),

          // About / Description
          Text(
            i18n.text('detail.about'),
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            listing.description,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14.5,
              height: 1.6,
              color: AppColors.ink,
            ),
          ),
          if (listing.description.length > 180) ...[
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => context.push('/stay/$encodedId/about'),
                child: Text(i18n.text('detail.moreAbout')),
              ),
            ),
          ],
          const SizedBox(height: 18),

          // Facts & Amenities
          ListingFeaturesWidget(
            listing: listing,
            previewOnly: true,
            onShowMore: () => context.push('/stay/$encodedId/amenities'),
          ),
          const SizedBox(height: 20),

          // Map Link Card
          if (listing.mapPoint != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.tile),
                border: Border.all(color: AppColors.lineCard),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: AppIcon(AppIconName.map, size: 20, color: AppColors.blue),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          listing.location,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        Text(
                          i18n.text('map.approximate'),
                          style: const TextStyle(fontSize: 12, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.push(
                      '/map?region=${Uri.encodeComponent(listing.mapPoint!.regionSlug)}&stay=$encodedId',
                    ),
                    child: Text(i18n.text('map.openListing')),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
          ],

          // Reviews Preview
          ListingReviewsWidget(
            listingId: listing.id,
            previewOnly: true,
            onShowAll: () => context.push('/stay/$encodedId/reviews'),
          ),
        ],
      ),
    );
  }
}

class _FullscreenGalleryViewer extends StatefulWidget {
  const _FullscreenGalleryViewer({
    required this.photos,
    required this.initialIndex,
    required this.i18n,
  });

  final List<String> photos;
  final int initialIndex;
  final I18nState i18n;

  @override
  State<_FullscreenGalleryViewer> createState() => _FullscreenGalleryViewerState();
}

class _FullscreenGalleryViewerState extends State<_FullscreenGalleryViewer> {
  late final PageController _ctrl;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _ctrl = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: widget.i18n.direction,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(
            widget.i18n.text('detail.photoNumber', {
              'number': _index + 1,
              'total': widget.photos.length,
            }),
            style: const TextStyle(color: Colors.white, fontSize: 15),
          ),
          leading: IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const AppIcon(AppIconName.close, size: 22, color: Colors.white),
          ),
        ),
        body: PageView.builder(
          controller: _ctrl,
          itemCount: widget.photos.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (_, idx) => InteractiveViewer(
            minScale: 1.0,
            maxScale: 3.5,
            child: Center(
              child: RagabImage(
                url: widget.photos[idx],
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
