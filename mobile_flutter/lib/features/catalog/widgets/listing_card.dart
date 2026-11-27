import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/listing_models.dart';
import '../../../shared/widgets/favorite_toggle_button.dart';
import '../../../shared/widgets/ragab_image.dart';
import '../../../shared/widgets/state_views.dart';

/// Listing card matching `discover.html` / `discover.css` card design:
/// - 4:3 rounded media with press zoom (`250ms`), category pill, and overlay FavoriteToggleButton
/// - Verified owner badge, rating star + count, location, guests capacity, and nightly EGP rate
class ListingCard extends ConsumerStatefulWidget {
  const ListingCard({
    super.key,
    required this.listing,
    required this.onTap,
    this.width,
  });

  final Listing listing;
  final VoidCallback onTap;
  final double? width;

  @override
  ConsumerState<ListingCard> createState() => _ListingCardState();
}

class _ListingCardState extends ConsumerState<ListingCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final listing = widget.listing;
    final photoUrl = RagabMedia.cardPhotoUrl(listing.imageUrl);

    return SizedBox(
      width: widget.width,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.98 : 1.0,
          duration: AppMotion.fast,
          curve: AppMotion.standardEase,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.cardRadius,
              border: Border.all(
                color: _pressed ? AppColors.hoverBorder : AppColors.lineCard,
              ),
              boxShadow: AppShadows.card,
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // 4:3 Media with Overlay Badges & Favorite Toggle
                AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AnimatedScale(
                        scale: _pressed ? 1.03 : 1.0,
                        duration: AppMotion.mediaZoom,
                        curve: AppMotion.standardEase,
                        child: RagabImage(
                          url: photoUrl,
                          semanticLabel: listing.name,
                        ),
                      ),
                      // Subtle top scrim for heart visibility
                      const Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 56,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0x55000000), Colors.transparent],
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Category pill
                      PositionedDirectional(
                        top: 10,
                        start: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.pillOverlay,
                            borderRadius: AppRadius.pillRadius,
                          ),
                          child: Text(
                            i18n.text('category.${listing.category}'),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ),
                      // Favorite heart toggle (44x44)
                      PositionedDirectional(
                        top: 4,
                        end: 4,
                        child: FavoriteToggleButton(
                          listingId: listing.id,
                          overlayStyle: true,
                        ),
                      ),
                    ],
                  ),
                ),
                // Card Copy
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              listing.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          if (listing.rating != null && listing.rating! > 0) ...[
                            const SizedBox(width: 6),
                            const AppIcon(
                              AppIconName.star,
                              size: 13.5,
                              color: AppColors.star,
                              filled: true,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              listing.rating!.toStringAsFixed(1),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        listing.location,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text(
                            i18n.text('discover.guests', {'count': listing.guests}),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                          if (listing.ownerVerified == true) ...[
                            const SizedBox(width: 8),
                            StatusBadge(
                              label: i18n.text('listing.verified'),
                              tone: StatusTone.verified,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      Builder(
                        builder: (context) {
                          final price = listing.displayPrice(i18n.isArabic);
                          return RichText(
                            text: TextSpan(
                              style: DefaultTextStyle.of(context).style,
                              children: [
                                TextSpan(
                                  text: CairoTime.formatEgp(price.amount, i18n),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.navy,
                                  ),
                                ),
                                TextSpan(
                                  text: ' / ${price.unit}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w400,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
