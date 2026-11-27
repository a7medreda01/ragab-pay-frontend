import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/listing_models.dart';
import '../../../data/services/favorites_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';
import '../widgets/listing_card.dart';

/// Matches `src/app/catalog/favorites-page.ts`:
/// - Displays paginated saved stays (`GET /favorites?language=&offset=`)
/// - Reacts immediately when a stay is unsaved via [favoritesProvider]
class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key, this.scrollController});

  final ScrollController? scrollController;

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen> {
  static const int _pageSize = 24;

  List<Listing> _items = const [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  Object? _error;
  String? _lastLoadedLang;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(reset: true));
  }

  Future<void> _load({required bool reset}) async {
    final lang = ref.read(i18nProvider).language.code;
    _lastLoadedLang = lang;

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
      final offset = reset ? 0 : _items.length;
      final fetched = await ref
          .read(favoritesProvider.notifier)
          .list(language: lang, offset: offset);
      if (!mounted) return;
      setState(() {
        _items = reset ? fetched : [..._items, ...fetched];
        _hasMore = fetched.length >= _pageSize;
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

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final favState = ref.watch(favoritesProvider);

    if (_lastLoadedLang != null && _lastLoadedLang != i18n.language.code) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load(reset: true);
      });
    }

    // Filter out items removed locally while keeping list instant and responsive.
    final visibleItems = favState.ready
        ? _items.where((item) => favState.has(item.id)).toList()
        : _items;

    return RefreshIndicator(
      color: AppColors.blue,
      onRefresh: () => _load(reset: true),
      child: CustomScrollView(
        controller: widget.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    i18n.text('favorites.title'),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  if (!_loading && visibleItems.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      i18n.text('favorites.subtitle', {'count': visibleItems.length}),
                      style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (_loading)
            const SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(
                child: SkeletonLoader(variant: SkeletonVariant.cards, count: 4),
              ),
            )
          else if (_error != null)
            SliverToBoxAdapter(
              child: ErrorStateView(
                message: i18n.text('state.error'),
                error: _error,
                onRetry: () => _load(reset: true),
              ),
            )
          else if (visibleItems.isEmpty)
            SliverToBoxAdapter(
              child: EmptyStateView(
                title: i18n.text('favorites.empty'),
                subtitle: i18n.text('favorites.emptyHint'),
                icon: AppIconName.heart,
                actionLabel: i18n.text('nav.discover'),
                onAction: () => context.go('/'),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              sliver: SliverGrid.builder(
                itemCount: visibleItems.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.67,
                ),
                itemBuilder: (_, idx) {
                  final listing = visibleItems[idx];
                  return ListingCard(
                    listing: listing,
                    onTap: () => context.push('/stay/${Uri.encodeComponent(listing.id)}'),
                  );
                },
              ),
            ),
          if (!_loading && _hasMore)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                child: OutlinedButton(
                  onPressed: _loadingMore ? null : () => _load(reset: false),
                  child: Text(
                    _loadingMore
                        ? (i18n.isArabic ? 'جاري التحميل…' : 'Loading…')
                        : i18n.text('detail.showMore'),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
