import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/api_config.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/experience_models.dart';
import '../../../data/models/listing_models.dart';
import '../../../data/services/auth_service.dart';
import '../../../data/services/catalog_service.dart';
import '../../../data/services/experience_service.dart';
import '../../../shared/widgets/ragab_image.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';

/// Matches the redesigned Ragab Bay Services view (`experiences.ts` & `experiences.html`):
/// - 3D illustrated top section switcher (Stays | Services active pill | Map)
/// - Unified search pill with city autocomplete + service category dropdown + blue search button
/// - Horizontal visual category icon tiles (`assets/images/service-icons/<slug>.png` or dynamic icon)
/// - Category shelves with horizontal cards, `QR` / duration (`300m`) badges, and `مالك موثق ✓` badge
/// - Booking bottom sheet with highlights, inclusions, schedule slots (with `slot.place`), quote & reserve
class ExperiencesScreen extends ConsumerStatefulWidget {
  const ExperiencesScreen({
    super.key,
    this.initialExperienceId,
    this.initialCategory,
    this.initialCity,
    this.scrollController,
  });

  final String? initialExperienceId;
  final String? initialCategory;
  final String? initialCity;
  final ScrollController? scrollController;

  @override
  ConsumerState<ExperiencesScreen> createState() => _ExperiencesScreenState();
}

class _ExperiencesScreenState extends ConsumerState<ExperiencesScreen> {
  static const List<String> _fallbackCategories = [
    'marine',
    'car-rental',
    'qr',
    'transfer',
    'safari',
    'tour',
    'cleaning',
  ];

  final _searchCtrl = TextEditingController();
  String _category = 'all';

  List<ExperienceActivity> _items = const [];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialCategory != null && widget.initialCategory!.isNotEmpty) {
      _category = widget.initialCategory!;
    }
    if (widget.initialCity != null && widget.initialCity!.isNotEmpty) {
      _searchCtrl.text = widget.initialCity!;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await ref.read(experienceServiceProvider).list(
            offset: 0,
            city: _searchCtrl.text.trim().isEmpty ? null : _searchCtrl.text.trim(),
            category: _category == 'all' ? null : _category,
          );
      if (!mounted) return;
      setState(() {
        _items = rows;
        _loading = false;
      });

      if (widget.initialExperienceId != null && widget.initialExperienceId!.isNotEmpty) {
        final match = rows.where((e) => e.id == widget.initialExperienceId).firstOrNull;
        if (match != null && mounted) {
          _openExperienceSheet(match);
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  List<ExperienceActivity> _filtered(bool isEnglish) {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _items.where((row) {
      if (_category != 'all' && row.category != _category) return false;
      if (q.isEmpty) return true;
      final hay = [
        row.title,
        row.titleEn,
        row.location,
        row.locationEn,
        row.localizedDescription(isEnglish),
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  List<({String category, List<ExperienceActivity> rows})> _groupShelves(
    List<ExperienceActivity> rows,
  ) {
    final groups = <String, List<ExperienceActivity>>{};
    for (final row in rows) {
      groups.putIfAbsent(row.category, () => <ExperienceActivity>[]).add(row);
    }
    return groups.entries.map((e) => (category: e.key, rows: e.value)).toList();
  }

  String _categoryLabel(String slug, CatalogOptionsState opts, I18nState i18n) {
    if (slug == 'all') return i18n.text('experience.all');
    final opt = opts.find('service', slug);
    if (opt != null) return opt.localizedName(i18n.isArabic);
    final translated = i18n.text('experience.$slug');
    return translated == 'experience.$slug' ? slug : translated;
  }

  Widget _buildServiceIconArt(String slug, CatalogOptionsState opts) {
    if (slug == 'all') {
      return Image.asset(
        'assets/images/service-icons/all.png',
        width: 44,
        height: 44,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) =>
            const AppIcon(AppIconName.discover, size: 28, color: AppColors.blue),
      );
    }
    final opt = opts.find('service', slug);
    final ic = opt?.icon ?? '';
    if (ic.startsWith('http://') || ic.startsWith('https://')) {
      return RagabImage(url: ic, width: 46, height: 46, fit: BoxFit.contain);
    }
    if (ic.startsWith('/')) {
      return RagabImage(
        url: '${ApiConfig.apiOrigin}$ic',
        width: 46,
        height: 46,
        fit: BoxFit.contain,
      );
    }
    return Image.asset(
      'assets/images/service-icons/$slug.png',
      width: 46,
      height: 46,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) =>
          const AppIcon(AppIconName.ticket, size: 28, color: AppColors.blue),
    );
  }

  void _openExperienceSheet(ExperienceActivity activity) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTopRadius),
      builder: (_) => _ExperienceBookingSheet(activity: activity),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final opts = ref.watch(catalogOptionsProvider);
    final isEn = !i18n.isArabic;
    final filtered = _filtered(isEn);
    final shelves = _groupShelves(filtered);

    final dynamicServices = opts.list('service').map((e) => e.slug).toList();
    final categories = dynamicServices.isNotEmpty ? dynamicServices : _fallbackCategories;

    return RefreshIndicator(
      color: AppColors.blue,
      onRefresh: _load,
      child: ListView(
        controller: widget.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          // 3D Illustrated Top Section Switcher (matches screenshot)
          Row(
            children: [
              _TopModeTab(
                active: false,
                art: NavArtName.stay,
                label: i18n.text('discover.tabStays'),
                onTap: () => context.go('/'),
              ),
              const SizedBox(width: 8),
              _TopModeTab(
                active: true,
                art: NavArtName.services,
                label: i18n.text('discover.tabExperiences'),
                onTap: () {},
              ),
              const SizedBox(width: 8),
              _TopModeTab(
                active: false,
                art: NavArtName.map,
                label: i18n.text('discover.tabMap'),
                onTap: () => context.go('/map'),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Unified Pill Search Bar (City + Category Dropdown + Blue Search Button)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.pillRadius,
              border: Border.all(color: AppColors.filterBorder),
              boxShadow: AppShadows.card,
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: TextField(
                    controller: _searchCtrl,
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _load(),
                    decoration: InputDecoration(
                      hintText: i18n.isArabic
                          ? 'ابحث أو اختر المدينة...'
                          : 'Search or pick a city...',
                      hintStyle: const TextStyle(fontSize: 13, color: AppColors.muted),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      filled: false,
                    ),
                  ),
                ),
                Container(width: 1, height: 24, color: AppColors.lineLight),
                const SizedBox(width: 6),
                DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _category == 'all' || categories.contains(_category)
                        ? _category
                        : 'all',
                    isDense: true,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'all',
                        child: Text(i18n.text('experience.all')),
                      ),
                      ...categories.map(
                        (slug) => DropdownMenuItem(
                          value: slug,
                          child: Text(
                            _categoryLabel(slug, opts, i18n),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _category = val);
                        _load();
                      }
                    },
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: _load,
                  borderRadius: AppRadius.pillRadius,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: AppColors.blue,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const AppIcon(AppIconName.search, size: 18, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Visual Category Icon Tiles Row (exact match to screenshot)
          SizedBox(
            height: 106,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _CategoryIconTile(
                  label: i18n.text('experience.all'),
                  active: _category == 'all',
                  art: _buildServiceIconArt('all', opts),
                  onTap: () {
                    setState(() => _category = 'all');
                    _load();
                  },
                ),
                ...categories.map(
                  (slug) => Padding(
                    padding: const EdgeInsetsDirectional.only(start: 10),
                    child: _CategoryIconTile(
                      label: _categoryLabel(slug, opts, i18n),
                      active: _category == slug,
                      art: _buildServiceIconArt(slug, opts),
                      onTap: () {
                        setState(() => _category = slug);
                        _load();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (ref.watch(authProvider).isAuthenticated) ...[
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: () => context.push('/experiences/reservations'),
                icon: const AppIcon(AppIconName.ticket, size: 16, color: AppColors.blue),
                label: Text(i18n.text('experience.mine')),
              ),
            ),
          ] else
            const SizedBox(height: 8),

          if (_loading)
            const SkeletonLoader(variant: SkeletonVariant.cards, count: 4)
          else if (_error != null)
            ErrorStateView(
              message: i18n.text('experience.failed'),
              error: _error,
              onRetry: _load,
            )
          else if (filtered.isEmpty)
            EmptyStateView(
              title: i18n.text('experience.empty'),
              icon: AppIconName.ticket,
            )
          else
            ...shelves.map(
              (shelf) => Padding(
                padding: const EdgeInsets.only(bottom: 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          _categoryLabel(shelf.category, opts, i18n),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navy,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 26,
                          height: 26,
                          decoration: const BoxDecoration(
                            color: Color(0xFFEAF2FC),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const AppIcon(
                            AppIconName.forward,
                            size: 14,
                            color: AppColors.navy,
                            matchTextDirection: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 282,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: shelf.rows.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (_, idx) => _buildShelfCard(
                          shelf.rows[idx],
                          opts,
                          i18n,
                          isEn,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildShelfCard(
    ExperienceActivity item,
    CatalogOptionsState opts,
    I18nState i18n,
    bool isEn,
  ) {
    final isQr = item.category == 'qr';
    return SizedBox(
      width: 196,
      child: InkWell(
        onTap: () => _openExperienceSheet(item),
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1.08,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RagabImage(
                      url: item.resolvedImageAssetOrUrl,
                      fallbackAsset: RagabMedia.experienceFallbackAsset,
                      semanticLabel: item.localizedTitle(isEn),
                    ),
                    PositionedDirectional(
                      top: 8,
                      start: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.94),
                          borderRadius: AppRadius.pillRadius,
                        ),
                        child: Text(
                          _categoryLabel(item.category, opts, i18n),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navy,
                          ),
                        ),
                      ),
                    ),
                    if (isQr || item.durationMinutes > 0)
                      PositionedDirectional(
                        top: 8,
                        end: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xCC142438),
                            borderRadius: AppRadius.pillRadius,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isQr)
                                const Icon(Icons.qr_code_2_rounded,
                                    size: 13, color: Colors.white)
                              else
                                const AppIcon(AppIconName.clock,
                                    size: 12, color: Colors.white),
                              const SizedBox(width: 4),
                              Text(
                                isQr ? 'QR' : '${item.durationMinutes}m',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              item.localizedTitle(isEn),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
                height: 1.25,
              ),
            ),
            if (item.hostVerified) ...[
              const SizedBox(height: 2),
              Text(
                i18n.isArabic ? 'مالك موثق ✓' : 'Verified host ✓',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
              ),
            ],
            const SizedBox(height: 2),
            Text(
              item.localizedLocation(isEn),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            const SizedBox(height: 3),
            Text(
              '${CairoTime.formatEgp(item.unitPrice, i18n)} · ${i18n.text('experience.${item.pricing}')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.navy,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopModeTab extends StatelessWidget {
  const _TopModeTab({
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
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          decoration: active
              ? BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFFFFFFF), Color(0xFFEAF4FF)],
                  ),
                  borderRadius: AppRadius.pillRadius,
                  border: Border.all(color: const Color(0xFFC7DFF8)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x180B5ED7),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
                )
              : BoxDecoration(
                  color: Colors.transparent,
                  borderRadius: AppRadius.pillRadius,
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
                    fontWeight: FontWeight.w700,
                    color: active ? AppColors.blue : AppColors.muted,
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

class _CategoryIconTile extends StatelessWidget {
  const _CategoryIconTile({
    required this.label,
    required this.active,
    required this.art,
    required this.onTap,
  });

  final String label;
  final bool active;
  final Widget art;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 82,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: AppMotion.fast,
              width: 72,
              height: 72,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: active ? const Color(0xFFF0F7FF) : AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: active ? AppColors.blue : AppColors.lineLight,
                  width: active ? 1.6 : 1,
                ),
                boxShadow: active
                    ? const [
                        BoxShadow(
                          color: Color(0x180B5ED7),
                          blurRadius: 10,
                          offset: Offset(0, 3),
                        ),
                      ]
                    : null,
              ),
              alignment: Alignment.center,
              child: art,
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                color: active ? AppColors.blue : AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExperienceBookingSheet extends ConsumerStatefulWidget {
  const _ExperienceBookingSheet({required this.activity});

  final ExperienceActivity activity;

  @override
  ConsumerState<_ExperienceBookingSheet> createState() => _ExperienceBookingSheetState();
}

class _ExperienceBookingSheetState extends ConsumerState<_ExperienceBookingSheet> {
  List<ExperienceSlot> _slots = const [];
  ExperienceSlot? _selectedSlot;
  int _attendees = 1;
  ExperienceEstimate? _estimate;
  bool _loadingSlots = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSlots();
  }

  Future<void> _loadSlots() async {
    setState(() {
      _loadingSlots = true;
      _error = null;
    });
    try {
      final slots = await ref.read(experienceServiceProvider).schedule(widget.activity.id);
      if (!mounted) return;
      setState(() {
        _slots = slots;
        _selectedSlot = slots.isNotEmpty ? slots.first : null;
        _loadingSlots = false;
      });
      if (_selectedSlot != null) {
        await _quote();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingSlots = false;
        _error = ref.read(i18nProvider).text('experience.failed');
      });
    }
  }

  Future<void> _quote() async {
    if (_selectedSlot == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final estimate = await ref.read(experienceServiceProvider).quote(
            activityId: widget.activity.id,
            slotId: _selectedSlot!.id,
            attendees: _attendees,
          );
      if (!mounted) return;
      setState(() {
        _estimate = estimate;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _estimate = null;
        _busy = false;
        _error = ref.read(i18nProvider).text('state.error');
      });
    }
  }

  Future<void> _reserve() async {
    if (_estimate == null || _busy) return;
    final auth = ref.read(authProvider);
    if (!auth.isAuthenticated) {
      Navigator.of(context).pop();
      context.push('/account/login?returnUrl=${Uri.encodeComponent('/experiences')}');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(experienceServiceProvider).reserve(_estimate!);
      if (!mounted) return;
      Navigator.of(context).pop();
      context.push('/experiences/reservations');
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = ref.read(i18nProvider).text('booking.requestError');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final isEn = !i18n.isArabic;
    final activity = widget.activity;
    final highlights = activity.localizedHighlights(isEn);
    final includes = activity.localizedIncludes(isEn);

    return Directionality(
      textDirection: i18n.direction,
      child: DraggableScrollableSheet(
        initialChildSize: 0.86,
        minChildSize: 0.5,
        maxChildSize: 0.94,
        expand: false,
        builder: (_, scrollCtrl) => SafeArea(
          top: false,
          child: ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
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
              Row(
                children: [
                  Expanded(
                    child: Text(
                      activity.localizedTitle(isEn),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const AppIcon(AppIconName.close, size: 20),
                  ),
                ],
              ),
              if (activity.hostVerified || activity.pickupLocation != null) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (activity.hostVerified)
                      StatusBadge(
                        label: i18n.isArabic ? 'مالك موثق ✓' : 'Verified host ✓',
                        tone: StatusTone.verified,
                      ),
                    if (activity.pickupLocation != null && activity.pickupLocation!.isNotEmpty)
                      StatusBadge(
                        label: activity.pickupLocation!,
                        tone: StatusTone.neutral,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              AspectRatio(
                aspectRatio: 16 / 9,
                child: RagabImage(
                  url: activity.resolvedImageAssetOrUrl,
                  borderRadius: BorderRadius.circular(16),
                  fallbackAsset: RagabMedia.experienceFallbackAsset,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                activity.localizedDescription(isEn),
                style: const TextStyle(fontSize: 14, height: 1.55, color: AppColors.ink),
              ),
              if (highlights.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  i18n.text('experience.highlights'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                ...highlights.map(
                  (h) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const AppIcon(AppIconName.check, size: 15, color: AppColors.successText),
                        const SizedBox(width: 8),
                        Expanded(child: Text(h, style: const TextStyle(fontSize: 13.5))),
                      ],
                    ),
                  ),
                ),
              ],
              if (includes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  i18n.text('experience.included'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: includes
                      .map((inc) => StatusBadge(label: inc, tone: StatusTone.neutral))
                      .toList(),
                ),
              ],
              const Divider(height: 24),
              Text(
                i18n.text('experience.chooseSession'),
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 10),
              if (_loadingSlots)
                const Center(child: CircularProgressIndicator(color: AppColors.blue))
              else if (_slots.isEmpty)
                Text(
                  i18n.text('experience.noSlots'),
                  style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
                )
              else ...[
                ..._slots.map((slot) {
                  final selected = _selectedSlot?.id == slot.id;
                  return InkWell(
                    onTap: () {
                      setState(() {
                        _selectedSlot = slot;
                        _attendees = _attendees.clamp(
                          1,
                          slot.availableSeats > 0 ? slot.availableSeats : 1,
                        );
                      });
                      _quote();
                    },
                    borderRadius: AppRadius.buttonRadius,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: selected ? AppColors.surfaceTint : AppColors.canvas,
                        borderRadius: AppRadius.buttonRadius,
                        border: Border.all(
                          color: selected ? AppColors.blue : AppColors.line,
                          width: selected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  CairoTime.formatDateTime(slot.startsAt, i18n.language),
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                  ),
                                ),
                                if (slot.place != null && slot.place!.isNotEmpty)
                                  Text(
                                    '📍 ${slot.place}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.blue,
                                    ),
                                  ),
                                Text(
                                  i18n.text('experience.available', {'count': slot.availableSeats}),
                                  style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            CairoTime.formatEgp(slot.price, i18n),
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navy,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 10),
                if (_selectedSlot != null) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        i18n.text('experience.attendees'),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      Row(
                        children: [
                          IconButton(
                            onPressed: _attendees > 1 && !_busy
                                ? () {
                                    setState(() => _attendees--);
                                    _quote();
                                  }
                                : null,
                            icon: const Icon(Icons.remove_circle_outline_rounded),
                          ),
                          Text(
                            '$_attendees',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                          IconButton(
                            onPressed: _attendees < _selectedSlot!.availableSeats && !_busy
                                ? () {
                                    setState(() => _attendees++);
                                    _quote();
                                  }
                                : null,
                            icon: const Icon(Icons.add_circle_outline_rounded),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
                if (_estimate != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.canvas,
                      borderRadius: AppRadius.buttonRadius,
                      border: Border.all(color: AppColors.lineCard),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(i18n.text('experience.fee')),
                            Text(CairoTime.formatEgp(_estimate!.serviceFee, i18n, decimalDigits: 2)),
                          ],
                        ),
                        const Divider(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              i18n.text('experience.total'),
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              CairoTime.formatEgp(_estimate!.total, i18n, decimalDigits: 2),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.navy,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _busy ? null : _reserve,
                      child: Text(i18n.text('experience.reserve')),
                    ),
                  ),
                ],
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(color: AppColors.errorText)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
