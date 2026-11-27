import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/models/listing_models.dart';

/// Matches `src/app/catalog/listing-features.ts`:
/// - Displays stay facts (guests, studio/bedrooms, beds, bathrooms)
/// - Displays up to 6 amenities in preview mode (or all amenities when [previewOnly] is false)
/// - Optional "Show more amenities" action when truncated
class ListingFeaturesWidget extends ConsumerWidget {
  const ListingFeaturesWidget({
    super.key,
    required this.listing,
    this.previewOnly = true,
    this.onShowMore,
  });

  final Listing listing;
  final bool previewOnly;
  final VoidCallback? onShowMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final facts = <String>[
      i18n.text('discover.guests', {'count': listing.guests}),
      if (listing.bedrooms != null)
        listing.bedrooms == 0
            ? i18n.text('listing.studio')
            : i18n.text('listing.bedrooms', {'count': listing.bedrooms}),
      if (listing.beds != null) i18n.text('listing.beds', {'count': listing.beds}),
      if (listing.bathrooms != null)
        i18n.text('listing.bathrooms', {'count': listing.bathrooms}),
    ];

    final allAmenities = listing.amenities ?? const <String>[];
    final visibleAmenities =
        previewOnly && allAmenities.length > 6 ? allAmenities.take(6).toList() : allAmenities;
    final hasHidden = previewOnly && allAmenities.length > 6;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Stay capacity & room facts
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: facts
              .map(
                (fact) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: AppRadius.pillRadius,
                  ),
                  child: Text(
                    fact,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 18),

        // Amenities heading
        Text(
          i18n.text('listing.amenities'),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 10),

        if (allAmenities.isEmpty)
          Text(
            i18n.text('detail.noAmenities'),
            style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
          )
        else ...[
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: visibleAmenities.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 3.1,
            ),
            itemBuilder: (_, index) {
              final amenity = visibleAmenities[index];
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: AppRadius.buttonRadius,
                  border: Border.all(color: AppColors.lineCard),
                ),
                child: Row(
                  children: [
                    AppIcon(
                      amenityIconFor(amenity),
                      size: 18,
                      color: AppColors.blue,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        i18n.text('amenity.$amenity'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          if (hasHidden && onShowMore != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onShowMore,
              child: Text(i18n.text('detail.moreAmenities')),
            ),
          ],
        ],
      ],
    );
  }
}
