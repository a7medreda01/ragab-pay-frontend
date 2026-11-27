import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/i18n/i18n_service.dart';
import '../../core/icons/app_icons.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/services/auth_service.dart';
import '../../data/services/favorites_service.dart';

/// Matches `src/app/catalog/favorite-toggle.ts`:
/// - Guaranteed 44x44 tap target
/// - Overlay style (transparent white heart with shadow, `#FF6684` when saved) or surface circular pill
/// - Redirects unauthenticated guests to `/account/login?returnUrl=...`
class FavoriteToggleButton extends ConsumerWidget {
  const FavoriteToggleButton({
    super.key,
    required this.listingId,
    this.overlayStyle = false,
  });

  final String listingId;
  final bool overlayStyle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final auth = ref.watch(authProvider);
    final favorites = ref.watch(favoritesProvider);

    final isSaved = favorites.has(listingId);
    final isPending = favorites.isPending(listingId);

    final Color iconColor;
    if (overlayStyle) {
      iconColor = isSaved ? const Color(0xFFFF6684) : AppColors.surface;
    } else {
      iconColor = isSaved ? const Color(0xFF9B2447) : AppColors.blue;
    }

    return Semantics(
      button: true,
      toggled: auth.isAuthenticated ? isSaved : null,
      label: auth.isAuthenticated
          ? i18n.text('favorites.toggle')
          : i18n.text('favorites.login'),
      child: Material(
        color: overlayStyle ? Colors.transparent : AppColors.surface,
        shape: CircleBorder(
          side: overlayStyle
              ? BorderSide.none
              : const BorderSide(color: AppColors.line),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: isPending && auth.isAuthenticated
              ? null
              : () async {
                  if (!auth.isAuthenticated) {
                    final currentUri = GoRouterState.of(context).uri.toString();
                    context.push(
                      '/account/login?returnUrl=${Uri.encodeComponent(currentUri)}',
                    );
                    return;
                  }
                  try {
                    await ref
                        .read(favoritesProvider.notifier)
                        .setSaved(listingId, !isSaved);
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(i18n.text('state.error'))),
                      );
                    }
                  }
                },
          child: SizedBox(
            width: AppSpacing.minTapTarget,
            height: AppSpacing.minTapTarget,
            child: Center(
              child: AnimatedScale(
                scale: isSaved ? 1.12 : 1.0,
                duration: AppMotion.fast,
                curve: Curves.easeOutBack,
                child: Container(
                  decoration: overlayStyle
                      ? const BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x66000000),
                              blurRadius: 6,
                              offset: Offset(0, 1),
                            ),
                          ],
                        )
                      : null,
                  child: AppIcon(
                    AppIconName.heart,
                    size: 21,
                    color: iconColor,
                    filled: isSaved,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
