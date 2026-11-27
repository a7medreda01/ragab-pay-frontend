import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/models/listing_models.dart';
import '../../../data/services/catalog_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';
import '../widgets/listing_features_widget.dart';
import '../widgets/listing_reviews_widget.dart';

enum ListingSectionType { amenities, about, reviews }

/// Dedicated sub-route page matching:
/// - `/stay/:id/amenities`
/// - `/stay/:id/about`
/// - `/stay/:id/reviews`
class ListingSectionScreen extends ConsumerStatefulWidget {
  const ListingSectionScreen({
    super.key,
    required this.listingId,
    required this.section,
  });

  final String listingId;
  final ListingSectionType section;

  @override
  ConsumerState<ListingSectionScreen> createState() => _ListingSectionScreenState();
}

class _ListingSectionScreenState extends ConsumerState<ListingSectionScreen> {
  Listing? _listing;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final lang = ref.read(i18nProvider).language.code;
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

  String _sectionTitle(I18nState i18n) {
    return switch (widget.section) {
      ListingSectionType.amenities => i18n.text('listing.amenities'),
      ListingSectionType.about => i18n.text('detail.about'),
      ListingSectionType.reviews => i18n.text('reviews.title'),
    };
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
                context.go('/stay/${Uri.encodeComponent(widget.listingId)}');
              }
            },
            icon: const AppIcon(AppIconName.back, size: 22, matchTextDirection: true),
          ),
          title: Text(_sectionTitle(i18n)),
        ),
        body: _loading
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: SkeletonLoader(variant: SkeletonVariant.rows, count: 4),
              )
            : _error != null || _listing == null
                ? ErrorStateView(
                    message: i18n.text('detail.unavailable'),
                    error: _error,
                    onRetry: _load,
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    children: [
                      Text(
                        _listing!.name,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _listing!.location,
                        style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
                      ),
                      const SizedBox(height: 18),
                      switch (widget.section) {
                        ListingSectionType.amenities => ListingFeaturesWidget(
                            listing: _listing!,
                            previewOnly: false,
                          ),
                        ListingSectionType.about => Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: AppRadius.cardRadius,
                              border: Border.all(color: AppColors.lineCard),
                            ),
                            child: Text(
                              _listing!.description,
                              style: const TextStyle(
                                fontSize: 15,
                                height: 1.7,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                        ListingSectionType.reviews => ListingReviewsWidget(
                            listingId: _listing!.id,
                            previewOnly: false,
                          ),
                      },
                      const SizedBox(height: 22),
                      OutlinedButton.icon(
                        onPressed: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/stay/${Uri.encodeComponent(widget.listingId)}');
                          }
                        },
                        icon: const AppIcon(
                          AppIconName.back,
                          size: 16,
                          color: AppColors.blue,
                          matchTextDirection: true,
                        ),
                        label: Text(i18n.text('detail.backToStay')),
                      ),
                    ],
                  ),
      ),
    );
  }
}
