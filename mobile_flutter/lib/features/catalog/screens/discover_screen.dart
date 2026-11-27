import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/listing_models.dart';
import '../../../data/services/catalog_service.dart';
import '../../../shared/widgets/cairo_date_picker.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';
import '../widgets/listing_card.dart';
import '../widgets/listing_sheet.dart';

/// Main Discover screen matching `src/app/catalog/discover/discover.ts` & `.html`:
/// - Section tabs: Stays / Services (Experiences) / Map
/// - Search pill bar (destination, Cairo dates + guests modal, price & sort filters modal)
/// - Category chips (`all`, `apartment`, `chalet`, `villa`, `corporate`)
/// - Horizontal category shelves (`apartment`, `chalet`, `villa`, `corporate`) when `sort == newest`,
///   or unified grid (`all`) when sorted by price, with pull-to-refresh & pagination
class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({
    super.key,
    this.initialCategory,
    this.scrollController,
  });

  final String? initialCategory;
  final ScrollController? scrollController;

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  static const List<String> _categories = [
    'apartment',
    'chalet',
    'villa',
    'corporate',
  ];

  final _destinationCtrl = TextEditingController();
  late final String _todayIso;

  String _category = '';
  String? _checkIn;
  String? _checkOut;
  int? _guests;
  double? _minPrice;
  double? _maxPrice;
  String _sort = 'newest';

  List<Listing> _listings = const [];
  int _page = 1;
  int _totalPages = 0;
  bool _loading = true;
  bool _loadingMore = false;
  Object? _error;
  int _requestVersion = 0;
  String? _lastLoadedLang;

  @override
  void initState() {
    super.initState();
    _todayIso = CairoTime.todayIso();
    if (widget.initialCategory != null && _categories.contains(widget.initialCategory)) {
      _category = widget.initialCategory!;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(reset: true));
  }

  @override
  void didUpdateWidget(covariant DiscoverScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incoming = widget.initialCategory ?? '';
    final normalized = _categories.contains(incoming) ? incoming : '';
    if (oldWidget.initialCategory != widget.initialCategory && normalized != _category) {
      setState(() => _category = normalized);
      _load(reset: true);
    }
  }

  @override
  void dispose() {
    _destinationCtrl.dispose();
    super.dispose();
  }

  ListingSearch _buildQuery(int page, String languageCode) {
    return ListingSearch(
      destination: _destinationCtrl.text.trim().isEmpty ? null : _destinationCtrl.text.trim(),
      category: _category.isEmpty ? null : _category,
      guests: _guests,
      minimumPrice: _minPrice,
      maximumPrice: _maxPrice,
      checkIn: _checkIn,
      checkOut: _checkOut,
      sort: _sort,
      page: page,
      language: languageCode,
    );
  }

  Future<void> _load({required bool reset}) async {
    final lang = ref.read(i18nProvider).language.code;
    _lastLoadedLang = lang;

    if (reset) {
      final version = ++_requestVersion;
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = null;
        _page = 1;
      });
      try {
        final paged = await ref.read(catalogServiceProvider).list(_buildQuery(1, lang));
        if (!mounted || version != _requestVersion) return;
        setState(() {
          _listings = paged.items;
          _page = paged.page;
          _totalPages = paged.totalPages;
          _loading = false;
        });
      } catch (e) {
        if (!mounted || version != _requestVersion) return;
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    } else {
      if (_loadingMore || _loading || _page >= _totalPages) return;
      final version = _requestVersion;
      final nextPage = _page + 1;
      setState(() => _loadingMore = true);
      try {
        final paged = await ref.read(catalogServiceProvider).list(_buildQuery(nextPage, lang));
        if (!mounted || version != _requestVersion) return;
        final existing = _listings.map((e) => e.id).toSet();
        setState(() {
          _listings = [
            ..._listings,
            ...paged.items.where((item) => !existing.contains(item.id)),
          ];
          _page = nextPage;
          _totalPages = paged.totalPages;
          _loadingMore = false;
        });
      } catch (_) {
        if (mounted && version == _requestVersion) {
          setState(() => _loadingMore = false);
        }
      }
    }
  }

  List<({String type, List<Listing> listings})> _groupShelves() {
    if (_sort != 'newest') {
      return [(type: 'all', listings: _listings)];
    }
    final map = <String, List<Listing>>{};
    for (final item in _listings) {
      map.putIfAbsent(item.category, () => <Listing>[]).add(item);
    }
    return map.entries.map((e) => (type: e.key, listings: e.value)).toList();
  }

  void _openListing(Listing listing) {
    final width = MediaQuery.of(context).size.width;
    if (width <= AppBreakpoints.mobile) {
      showListingSheet(context, listing);
    } else {
      context.push('/stay/${Uri.encodeComponent(listing.id)}');
    }
  }

  Future<void> _openDatesAndGuestsModal(I18nState i18n) async {
    var tempCheckIn = _checkIn;
    var tempCheckOut = _checkOut;
    var tempGuests = _guests;
    String? errorMsg;

    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTopRadius),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Directionality(
          textDirection: i18n.direction,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                14,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: AppColors.line,
                        borderRadius: AppRadius.pillRadius,
                      ),
                    ),
                  ),
                  Text(
                    i18n.text('discover.when'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: CairoDatePickerField(
                          label: i18n.text('booking.checkIn'),
                          value: tempCheckIn,
                          minIso: _todayIso,
                          onChanged: (val) => setModalState(() {
                            tempCheckIn = val;
                            if (tempCheckOut != null &&
                                val != null &&
                                tempCheckOut!.compareTo(val) <= 0) {
                              tempCheckOut = null;
                            }
                            errorMsg = null;
                          }),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: CairoDatePickerField(
                          label: i18n.text('booking.checkOut'),
                          value: tempCheckOut,
                          minIso: CairoTime.nextDayIso(tempCheckIn ?? _todayIso),
                          onChanged: (val) => setModalState(() {
                            tempCheckOut = val;
                            errorMsg = null;
                          }),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        i18n.text('booking.guests'),
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      Row(
                        children: [
                          IconButton(
                            onPressed: (tempGuests ?? 0) > 0
                                ? () => setModalState(() {
                                      final next = (tempGuests ?? 1) - 1;
                                      tempGuests = next <= 0 ? null : next;
                                    })
                                : null,
                            icon: const Icon(Icons.remove_circle_outline_rounded),
                          ),
                          Text(
                            tempGuests == null ? '—' : '$tempGuests',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          IconButton(
                            onPressed: () => setModalState(() {
                              tempGuests = ((tempGuests ?? 0) + 1).clamp(1, 50);
                            }),
                            icon: const Icon(Icons.add_circle_outline_rounded),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: const TextStyle(fontSize: 13, color: AppColors.errorText),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => setModalState(() {
                          tempCheckIn = null;
                          tempCheckOut = null;
                          tempGuests = null;
                          errorMsg = null;
                        }),
                        child: Text(i18n.text('discover.clearDates')),
                      ),
                      const Spacer(),
                      ElevatedButton(
                        onPressed: () {
                          final hasIn = tempCheckIn != null && tempCheckIn!.isNotEmpty;
                          final hasOut = tempCheckOut != null && tempCheckOut!.isNotEmpty;
                          if (hasIn != hasOut ||
                              (hasIn && hasOut && tempCheckOut!.compareTo(tempCheckIn!) <= 0)) {
                            setModalState(() => errorMsg = i18n.text('discover.dateError'));
                            return;
                          }
                          Navigator.of(ctx).pop(true);
                        },
                        child: Text(i18n.text('discover.apply')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (applied == true && mounted) {
      setState(() {
        _checkIn = tempCheckIn;
        _checkOut = tempCheckOut;
        _guests = tempGuests;
      });
      _load(reset: true);
    }
  }

  Future<void> _openRefineFiltersModal(I18nState i18n) async {
    final minCtrl = TextEditingController(text: _minPrice?.toStringAsFixed(0) ?? '');
    final maxCtrl = TextEditingController(text: _maxPrice?.toStringAsFixed(0) ?? '');
    var tempSort = _sort;
    String? errorMsg;

    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTopRadius),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Directionality(
          textDirection: i18n.direction,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                14,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: AppColors.line,
                        borderRadius: AppRadius.pillRadius,
                      ),
                    ),
                  ),
                  Text(
                    i18n.text('discover.refine'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: minCtrl,
                          keyboardType: TextInputType.number,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(
                            labelText: i18n.text('discover.minimumPrice'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: maxCtrl,
                          keyboardType: TextInputType.number,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(
                            labelText: i18n.text('discover.maximumPrice'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    i18n.text('discover.sort'),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ('newest', i18n.text('discover.newest')),
                      ('price_asc', i18n.text('discover.priceAsc')),
                      ('price_desc', i18n.text('discover.priceDesc')),
                    ].map((entry) {
                      final selected = tempSort == entry.$1;
                      return ChoiceChip(
                        selected: selected,
                        label: Text(entry.$2),
                        selectedColor: AppColors.verifiedBg,
                        onSelected: (_) => setModalState(() => tempSort = entry.$1),
                      );
                    }).toList(),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: const TextStyle(fontSize: 13, color: AppColors.errorText),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () {
                          minCtrl.clear();
                          maxCtrl.clear();
                          setModalState(() {
                            tempSort = 'newest';
                            errorMsg = null;
                          });
                        },
                        child: Text(i18n.isArabic ? 'إعادة ضبط' : 'Reset'),
                      ),
                      const Spacer(),
                      ElevatedButton(
                        onPressed: () {
                          final minVal = minCtrl.text.trim().isEmpty
                              ? null
                              : double.tryParse(minCtrl.text.trim());
                          final maxVal = maxCtrl.text.trim().isEmpty
                              ? null
                              : double.tryParse(maxCtrl.text.trim());
                          final invalidMin =
                              minCtrl.text.trim().isNotEmpty && (minVal == null || minVal < 0);
                          final invalidMax =
                              maxCtrl.text.trim().isNotEmpty && (maxVal == null || maxVal < 0);
                          if (invalidMin ||
                              invalidMax ||
                              (minVal != null && maxVal != null && minVal > maxVal)) {
                            setModalState(() => errorMsg = i18n.text('discover.priceError'));
                            return;
                          }
                          Navigator.of(ctx).pop(true);
                        },
                        child: Text(i18n.text('discover.apply')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (applied == true && mounted) {
      setState(() {
        _minPrice = minCtrl.text.trim().isEmpty ? null : double.tryParse(minCtrl.text.trim());
        _maxPrice = maxCtrl.text.trim().isEmpty ? null : double.tryParse(maxCtrl.text.trim());
        _sort = tempSort;
      });
      _load(reset: true);
    }
    minCtrl.dispose();
    maxCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    if (_lastLoadedLang != null && _lastLoadedLang != i18n.language.code) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load(reset: true);
      });
    }

    final shelves = _groupShelves();
    final hasDatesOrGuests =
        (_checkIn != null && _checkOut != null) || (_guests != null && _guests! > 0);
    final hasPriceOrSort = _minPrice != null || _maxPrice != null || _sort != 'newest';

    return RefreshIndicator(
      color: AppColors.blue,
      onRefresh: () => _load(reset: true),
      child: CustomScrollView(
        controller: widget.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Section Switcher: Stays | Services | Map (3D nav-icons)
                  Row(
                    children: [
                      _SectionTabChip(
                        active: true,
                        art: NavArtName.stay,
                        label: i18n.text('discover.tabStays'),
                        onTap: () {},
                      ),
                      const SizedBox(width: 8),
                      _SectionTabChip(
                        active: false,
                        art: NavArtName.services,
                        label: i18n.text('discover.tabExperiences'),
                        onTap: () => context.go('/experiences'),
                      ),
                      const SizedBox(width: 8),
                      _SectionTabChip(
                        active: false,
                        art: NavArtName.map,
                        label: i18n.text('discover.tabMap'),
                        onTap: () => context.go('/map'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Hero Heading
                  Text(
                    i18n.text('discover.title'),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    i18n.text('discover.subtitle'),
                    style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
                  ),
                  const SizedBox(height: 14),

                  // Search Bar Card
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: AppRadius.pillRadius,
                      border: Border.all(color: AppColors.filterBorder),
                      boxShadow: AppShadows.card,
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 10),
                        const AppIcon(AppIconName.search, size: 19, color: AppColors.blue),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _destinationCtrl,
                            textInputAction: TextInputAction.search,
                            onSubmitted: (_) => _load(reset: true),
                            decoration: InputDecoration(
                              hintText: i18n.text('discover.searchPlaceholder'),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(vertical: 10),
                              filled: false,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: i18n.text('discover.when'),
                          onPressed: () => _openDatesAndGuestsModal(i18n),
                          icon: Badge(
                            isLabelVisible: hasDatesOrGuests,
                            backgroundColor: AppColors.blue,
                            child: const AppIcon(
                              AppIconName.calendar,
                              size: 19,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: i18n.text('discover.refine'),
                          onPressed: () => _openRefineFiltersModal(i18n),
                          icon: Badge(
                            isLabelVisible: hasPriceOrSort,
                            backgroundColor: AppColors.blue,
                            child: const Icon(
                              Icons.tune_rounded,
                              size: 20,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        ElevatedButton(
                          onPressed: () => _load(reset: true),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(44, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: const StadiumBorder(),
                          ),
                          child: const AppIcon(
                            AppIconName.search,
                            size: 18,
                            color: AppColors.surface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Category Filter Strip
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _CategoryPill(
                          label: i18n.text('category.all'),
                          selected: _category.isEmpty,
                          onTap: () {
                            if (_category.isNotEmpty) {
                              setState(() => _category = '');
                              _load(reset: true);
                            }
                          },
                        ),
                        ..._categories.map(
                          (cat) => Padding(
                            padding: const EdgeInsetsDirectional.only(start: 8),
                            child: _CategoryPill(
                              label: i18n.text('category.$cat'),
                              selected: _category == cat,
                              onTap: () {
                                if (_category != cat) {
                                  setState(() => _category = cat);
                                  _load(reset: true);
                                }
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),

          // Main Content States
          if (_loading)
            const SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(
                child: SkeletonLoader(variant: SkeletonVariant.cards, count: 6),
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
          else if (_listings.isEmpty)
            SliverToBoxAdapter(
              child: EmptyStateView(
                title: i18n.text('state.empty'),
                icon: AppIconName.home,
                actionLabel: i18n.isArabic ? 'مسح الفلاتر' : 'Clear filters',
                onAction: () {
                  _destinationCtrl.clear();
                  setState(() {
                    _category = '';
                    _checkIn = null;
                    _checkOut = null;
                    _guests = null;
                    _minPrice = null;
                    _maxPrice = null;
                    _sort = 'newest';
                  });
                  _load(reset: true);
                },
              ),
            )
          else
            SliverList.builder(
              itemCount: shelves.length,
              itemBuilder: (context, index) {
                final shelf = shelves[index];
                final useGrid = shelf.type == 'all' || _category.isNotEmpty;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          i18n.text('discover.shelf.${shelf.type}'),
                          style: const TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (useGrid)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: shelf.listings.length,
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 14,
                              crossAxisSpacing: 12,
                              childAspectRatio: 0.67,
                            ),
                            itemBuilder: (_, idx) => ListingCard(
                              listing: shelf.listings[idx],
                              onTap: () => _openListing(shelf.listings[idx]),
                            ),
                          ),
                        )
                      else
                        SizedBox(
                          height: 286,
                          child: NotificationListener<ScrollNotification>(
                            onNotification: (notification) {
                              if (notification.metrics.pixels >=
                                  notification.metrics.maxScrollExtent - 140) {
                                _load(reset: false);
                              }
                              return false;
                            },
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              itemCount: shelf.listings.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 12),
                              itemBuilder: (_, idx) => ListingCard(
                                width: 228,
                                listing: shelf.listings[idx],
                                onTap: () => _openListing(shelf.listings[idx]),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),

          if (!_loading && _page < _totalPages)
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
            )
          else
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _SectionTabChip extends StatelessWidget {
  const _SectionTabChip({
    required this.active,
    required this.art,
    required this.label,
    required this.onTap,
  });

  final bool active;
  final NavArtName art;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.pillRadius,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          decoration: BoxDecoration(
            color: active ? const Color(0xFFEAF3FF) : Colors.transparent,
            borderRadius: AppRadius.pillRadius,
            border: Border.all(
              color: active ? AppColors.blue.withValues(alpha: 0.28) : Colors.transparent,
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: AppColors.blue.withValues(alpha: 0.14),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppNavigationArt(art, size: 28),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                    color: active ? AppColors.blue : AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.pillRadius,
      child: AnimatedContainer(
        duration: AppMotion.fast,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.blue : AppColors.surface,
          borderRadius: AppRadius.pillRadius,
          border: Border.all(color: selected ? AppColors.blue : AppColors.filterBorder),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? AppColors.surface : AppColors.ink,
          ),
        ),
      ),
    );
  }
}
