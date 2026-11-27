import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/listing_models.dart';
import '../../../shared/widgets/favorite_toggle_button.dart';
import '../../../shared/widgets/ragab_image.dart';
import '../../../shared/widgets/state_views.dart';
import 'booking_form_widget.dart';
import 'listing_features_widget.dart';

/// Opens the custom draggable ListingSheet replicating `src/app/catalog/listing-sheet/listing-sheet.ts`:
/// - Dismisses if `deltaY >= 90` OR (`deltaY >= 24 && velocity >= 550 px/s`)
/// - Snaps back over `240ms` using `Cubic(0.2, 0.75, 0.25, 1.0)`
Future<void> showListingSheet(BuildContext context, Listing listing) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: listing.name,
    barrierColor: Colors.transparent,
    transitionDuration: AppMotion.standard,
    pageBuilder: (ctx, _, __) => ListingSheetOverlay(listing: listing),
  );
}

class ListingSheetOverlay extends ConsumerStatefulWidget {
  const ListingSheetOverlay({super.key, required this.listing});

  final Listing listing;

  @override
  ConsumerState<ListingSheetOverlay> createState() => _ListingSheetOverlayState();
}

class _ListingSheetOverlayState extends ConsumerState<ListingSheetOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entryController;
  double _dragOffsetY = 0;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: AppMotion.standard,
    )..forward();
  }

  @override
  void dispose() {
    _entryController.dispose();
    super.dispose();
  }

  Future<void> _dismiss() async {
    await _entryController.reverse();
    if (mounted) Navigator.of(context).pop();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final next = (_dragOffsetY + details.delta.dy).clamp(0.0, 500.0);
    setState(() {
      _dragging = true;
      _dragOffsetY = next;
    });
  }

  void _onDragEnd(DragEndDetails details) {
    final velocityY = details.velocity.pixelsPerSecond.dy;
    final shouldDismiss = _dragOffsetY >= AppMotion.sheetDismissDistance ||
        (_dragOffsetY >= AppMotion.sheetDismissMinFlickDistance &&
            velocityY >= AppMotion.sheetDismissVelocityPxPerSec);

    if (shouldDismiss) {
      _dismiss();
    } else {
      setState(() {
        _dragging = false;
        _dragOffsetY = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final listing = widget.listing;
    final screenHeight = MediaQuery.of(context).size.height;
    final backdropProgress =
        (1.0 - (_dragOffsetY / 360.0)).clamp(0.0, 1.0);

    return Directionality(
      textDirection: i18n.direction,
      child: Material(
        color: Colors.transparent,
        child: AnimatedBuilder(
          animation: _entryController,
          builder: (context, child) {
            final entryCurve = AppMotion.sheetSpring.transform(_entryController.value);
            final slideY = (1.0 - entryCurve) * screenHeight;
            return Stack(
              children: [
                // Backdrop
                GestureDetector(
                  onTap: _dismiss,
                  child: Container(
                    color: AppColors.backdrop
                        .withValues(alpha: 0.53 * entryCurve * backdropProgress),
                  ),
                ),
                // Sheet surface
                Align(
                  alignment: Alignment.bottomCenter,
                  child: AnimatedContainer(
                    duration: _dragging ? Duration.zero : AppMotion.standard,
                    curve: AppMotion.sheetSpring,
                    transform: Matrix4.translationValues(0, slideY + _dragOffsetY, 0),
                    constraints: BoxConstraints(maxHeight: screenHeight * 0.90),
                    decoration: const BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: AppRadius.sheetTopRadius,
                      boxShadow: AppShadows.sheet,
                    ),
                    child: child,
                  ),
                ),
              ],
            );
          },
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag Handle Header (captures downward drag to dismiss)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragUpdate: _onDragUpdate,
                  onVerticalDragEnd: _onDragEnd,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                    child: Column(
                      children: [
                        Container(
                          width: 44,
                          height: 4.5,
                          decoration: BoxDecoration(
                            color: AppColors.line,
                            borderRadius: AppRadius.pillRadius,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                listing.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                            FavoriteToggleButton(listingId: listing.id),
                            const SizedBox(width: 6),
                            IconButton(
                              onPressed: _dismiss,
                              icon: const AppIcon(AppIconName.close, size: 20),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1),
                // Scrollable Body
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AspectRatio(
                          aspectRatio: 16 / 10,
                          child: RagabImage(
                            url: listing.imageUrl,
                            borderRadius: BorderRadius.circular(18),
                            semanticLabel: listing.name,
                          ),
                        ),
                        if (RagabMedia.isDemoPhoto(listing.imageUrl)) ...[
                          const SizedBox(height: 6),
                          Text(
                            i18n.text('listing.demoPhoto'),
                            style: const TextStyle(fontSize: 12, color: AppColors.muted),
                          ),
                        ],
                        const SizedBox(height: 14),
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
                                    size: 14,
                                    color: AppColors.star,
                                    filled: true,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    listing.rating!.toStringAsFixed(1),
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
                        const SizedBox(height: 10),
                        Text(
                          listing.location,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${CairoTime.formatEgp(listing.nightlyRate, i18n)} / ${i18n.text('discover.night')}',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navy,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          listing.description,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.55,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).pop();
                              context.push('/stay/${Uri.encodeComponent(listing.id)}');
                            },
                            icon: const AppIcon(AppIconName.open, size: 17, color: AppColors.blue),
                            label: Text(i18n.text('detail.open')),
                          ),
                        ),
                        const SizedBox(height: 18),
                        ListingFeaturesWidget(
                          listing: listing,
                          previewOnly: true,
                          onShowMore: () {
                            Navigator.of(context).pop();
                            context.push('/stay/${Uri.encodeComponent(listing.id)}/amenities');
                          },
                        ),
                        const SizedBox(height: 18),
                        BookingFormWidget(listing: listing),
                      ],
                    ),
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
