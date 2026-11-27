import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/map_models.dart';
import '../../../data/services/map_service.dart';
import '../../../shared/widgets/ragab_image.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';

class _PinCluster {
  _PinCluster({
    required this.latitude,
    required this.longitude,
    required this.pins,
  });

  final double latitude;
  final double longitude;
  final List<MapPin> pins;

  bool get isSingle => pins.length == 1;
}

/// Interactive region map matching `src/app/catalog/region-map/region-map.ts`:
/// - Loads regions (`GET /regions`) & HTTPS tile config (`GET /regions/tiles`)
/// - Loads bounded stay pins (`GET /regions/:slug/map`) filtered by category
/// - Supports `flutter_map` camera clamping to region bounds, zoom controls, pin clustering,
///   focused stay highlight (`?stay=`), truncated 300-pin banner, and pin detail card
class RegionMapScreen extends ConsumerStatefulWidget {
  const RegionMapScreen({
    super.key,
    this.initialRegionSlug,
    this.initialCategory,
    this.focusedStayId,
  });

  final String? initialRegionSlug;
  final String? initialCategory;
  final String? focusedStayId;

  @override
  ConsumerState<RegionMapScreen> createState() => _RegionMapScreenState();
}

class _RegionMapScreenState extends ConsumerState<RegionMapScreen> {
  static const List<String> _categories = [
    '',
    'apartment',
    'chalet',
    'villa',
    'corporate',
  ];
  static const String _defaultTileTemplate =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  final MapController _mapController = MapController();

  List<MapRegion> _regions = const [];
  MapTiles? _tiles;
  RegionPins? _regionPins;
  String? _selectedSlug;
  String _category = '';
  MapPin? _selectedPin;
  double _currentZoom = 11;

  bool _loadingRegions = true;
  bool _loadingPins = false;
  Object? _error;
  String? _lastLoadedLang;

  @override
  void initState() {
    super.initState();
    if (widget.initialCategory != null && _categories.contains(widget.initialCategory)) {
      _category = widget.initialCategory!;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _initLoad());
  }

  Future<void> _initLoad() async {
    setState(() {
      _loadingRegions = true;
      _error = null;
    });
    try {
      final service = ref.read(regionMapServiceProvider);
      final results = await Future.wait([service.regions(), service.tiles()]);
      if (!mounted) return;
      final regions = results[0] as List<MapRegion>;
      final tiles = results[1] as MapTiles?;
      String? targetSlug;
      if (widget.initialRegionSlug != null &&
          regions.any((r) => r.slug == widget.initialRegionSlug)) {
        targetSlug = widget.initialRegionSlug;
      } else if (regions.isNotEmpty) {
        targetSlug = regions.first.slug;
      }
      setState(() {
        _regions = regions;
        _tiles = tiles;
        _selectedSlug = targetSlug;
        _loadingRegions = false;
      });
      if (targetSlug != null) {
        await _loadPins(targetSlug, moveCamera: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loadingRegions = false;
      });
    }
  }

  Future<void> _loadPins(String slug, {bool moveCamera = false}) async {
    final lang = ref.read(i18nProvider).language.code;
    _lastLoadedLang = lang;

    setState(() {
      _loadingPins = true;
      _error = null;
    });

    try {
      final data = await ref.read(regionMapServiceProvider).regionMap(
            slug: slug,
            language: lang,
            category: _category,
          );
      if (!mounted) return;
      MapPin? focused;
      if (widget.focusedStayId != null) {
        for (final p in data.pins) {
          if (p.id == widget.focusedStayId) {
            focused = p;
            break;
          }
        }
      }
      setState(() {
        _regionPins = data;
        _selectedPin = focused ?? (_selectedPin != null && data.pins.any((p) => p.id == _selectedPin!.id) ? _selectedPin : null);
        _currentZoom = data.region.zoom;
        _loadingPins = false;
      });
      if (moveCamera) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final r = data.region;
          final center = focused != null
              ? LatLng(focused.latitude, focused.longitude)
              : LatLng((r.south + r.north) / 2, (r.west + r.east) / 2);
          final zoom = focused != null ? math.max(r.zoom, 13.5) : r.zoom;
          _mapController.move(center, zoom);
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loadingPins = false;
      });
    }
  }

  /// Lightweight zoom-aware pin clustering (matches Angular cluster badge behavior).
  List<_PinCluster> _clusterPins(List<MapPin> pins, double zoom) {
    if (zoom >= 13.5 || pins.length <= 12) {
      return pins
          .map((p) => _PinCluster(latitude: p.latitude, longitude: p.longitude, pins: [p]))
          .toList();
    }
    final thresholdDeg = 0.08 / math.pow(2, (zoom - 10).clamp(0, 6));
    final clusters = <List<MapPin>>[];

    for (final pin in pins) {
      var placed = false;
      for (final group in clusters) {
        final anchor = group.first;
        final dLat = (anchor.latitude - pin.latitude).abs();
        final dLng = (anchor.longitude - pin.longitude).abs();
        if (dLat <= thresholdDeg && dLng <= thresholdDeg) {
          group.add(pin);
          placed = true;
          break;
        }
      }
      if (!placed) clusters.add([pin]);
    }

    return clusters.map((group) {
      final avgLat = group.fold<double>(0, (s, p) => s + p.latitude) / group.length;
      final avgLng = group.fold<double>(0, (s, p) => s + p.longitude) / group.length;
      return _PinCluster(latitude: avgLat, longitude: avgLng, pins: group);
    }).toList();
  }

  void _zoomBy(double delta) {
    final camera = _mapController.camera;
    final nextZoom = (camera.zoom + delta).clamp(6.0, 18.0);
    _mapController.move(camera.center, nextZoom);
    setState(() => _currentZoom = nextZoom);
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    if (_lastLoadedLang != null &&
        _lastLoadedLang != i18n.language.code &&
        _selectedSlug != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedSlug != null) {
          _loadPins(_selectedSlug!, moveCamera: false);
        }
      });
    }

    final region = _regionPins?.region ??
        (_regions.isNotEmpty
            ? _regions.firstWhere(
                (r) => r.slug == _selectedSlug,
                orElse: () => _regions.first,
              )
            : null);

    final tileUrl = (_tiles?.hasSecureTemplate == true)
        ? _tiles!.template!
        : _defaultTileTemplate;

    final clusters = _regionPins != null
        ? _clusterPins(_regionPins!.pins, _currentZoom)
        : const <_PinCluster>[];

    return Column(
      children: [
        // Top Controls: Section Tabs + Region Selector + Category Pills
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedSlug,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: i18n.text('map.region'),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                      items: _regions
                          .map(
                            (r) => DropdownMenuItem<String>(
                              value: r.slug,
                              child: Text(
                                r.localizedName(i18n.isArabic),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (slug) {
                        if (slug != null && slug != _selectedSlug) {
                          setState(() {
                            _selectedSlug = slug;
                            _selectedPin = null;
                          });
                          _loadPins(slug, moveCamera: true);
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final cat = _categories[idx];
                    final selected = _category == cat;
                    final label = cat.isEmpty
                        ? i18n.text('category.all')
                        : i18n.text('category.$cat');
                    return ChoiceChip(
                      selected: selected,
                      label: Text(label),
                      selectedColor: AppColors.verifiedBg,
                      onSelected: (_) {
                        if (_category != cat) {
                          setState(() => _category = cat);
                          if (_selectedSlug != null) {
                            _loadPins(_selectedSlug!, moveCamera: false);
                          }
                        }
                      },
                    );
                  },
                ),
              ),
              if (_regionPins?.truncated == true) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.warningBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    i18n.text('map.truncated'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.warningText,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1),

        // Interactive Map Area
        Expanded(
          child: _loadingRegions
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: SkeletonLoader(variant: SkeletonVariant.map),
                )
              : _error != null && region == null
                  ? ErrorStateView(
                      message: i18n.text('map.locationUnavailable'),
                      error: _error,
                      onRetry: _initLoad,
                    )
                  : region == null
                      ? EmptyStateView(
                          title: i18n.text('map.locationUnavailable'),
                          icon: AppIconName.map,
                        )
                      : Stack(
                          children: [
                            FlutterMap(
                              mapController: _mapController,
                              options: MapOptions(
                                initialCenter: LatLng(
                                  (region.south + region.north) / 2,
                                  (region.west + region.east) / 2,
                                ),
                                initialZoom: region.zoom,
                                minZoom: 5,
                                maxZoom: 18,
                                cameraConstraint: CameraConstraint.contain(
                                  bounds: LatLngBounds(
                                    LatLng(region.south - 0.5, region.west - 0.5),
                                    LatLng(region.north + 0.5, region.east + 0.5),
                                  ),
                                ),
                                onTap: (_, __) => setState(() => _selectedPin = null),
                                onPositionChanged: (position, _) {
                                  if ((position.zoom - _currentZoom).abs() >= 0.4) {
                                    setState(() => _currentZoom = position.zoom);
                                  }
                                },
                              ),
                              children: [
                                TileLayer(
                                  urlTemplate: tileUrl,
                                  userAgentPackageName: 'com.ragabpay.mobile',
                                ),
                                MarkerLayer(
                                  markers: clusters.map((cluster) {
                                    if (!cluster.isSingle) {
                                      return Marker(
                                        point: LatLng(cluster.latitude, cluster.longitude),
                                        width: 44,
                                        height: 44,
                                        child: GestureDetector(
                                          onTap: () {
                                            final nextZoom = (_currentZoom + 2).clamp(6.0, 17.0);
                                            _mapController.move(
                                              LatLng(cluster.latitude, cluster.longitude),
                                              nextZoom,
                                            );
                                            setState(() => _currentZoom = nextZoom);
                                          },
                                          child: Container(
                                            decoration: const BoxDecoration(
                                              color: AppColors.navy,
                                              shape: BoxShape.circle,
                                              boxShadow: AppShadows.mapPin,
                                            ),
                                            alignment: Alignment.center,
                                            child: Text(
                                              '${cluster.pins.length}',
                                              style: const TextStyle(
                                                color: AppColors.surface,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    }

                                    final pin = cluster.pins.first;
                                    final focused = _selectedPin?.id == pin.id;
                                    return Marker(
                                      point: LatLng(pin.latitude, pin.longitude),
                                      width: 96,
                                      height: 36,
                                      child: GestureDetector(
                                        onTap: () => setState(() => _selectedPin = pin),
                                        child: Center(
                                          child: AnimatedContainer(
                                            duration: AppMotion.fast,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: focused
                                                  ? AppColors.mapPinFocused
                                                  : AppColors.mapPin,
                                              borderRadius: AppRadius.pillRadius,
                                              border: Border.all(
                                                color: AppColors.surface,
                                                width: focused ? 2 : 1.5,
                                              ),
                                              boxShadow: focused
                                                  ? [
                                                      const BoxShadow(
                                                        color: AppColors.mapPinHalo,
                                                        blurRadius: 12,
                                                        spreadRadius: 3,
                                                      ),
                                                    ]
                                                  : AppShadows.mapPin,
                                            ),
                                            child: Text(
                                              CairoTime.formatEgp(pin.nightlyRate, i18n),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: AppColors.surface,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ),

                            // Approximate location note pill
                            PositionedDirectional(
                              top: 12,
                              start: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: AppColors.pillOverlay,
                                  borderRadius: AppRadius.pillRadius,
                                  border: Border.all(color: AppColors.line),
                                ),
                                child: Text(
                                  i18n.text('map.approximate'),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                            ),

                            // Zoom In / Out Buttons
                            PositionedDirectional(
                              top: 12,
                              end: 12,
                              child: Column(
                                children: [
                                  _MapZoomButton(
                                    tooltip: i18n.text('map.zoomIn'),
                                    icon: Icons.add_rounded,
                                    onTap: () => _zoomBy(1.5),
                                  ),
                                  const SizedBox(height: 6),
                                  _MapZoomButton(
                                    tooltip: i18n.text('map.zoomOut'),
                                    icon: Icons.remove_rounded,
                                    onTap: () => _zoomBy(-1.5),
                                  ),
                                ],
                              ),
                            ),

                            if (_loadingPins)
                              const Positioned(
                                top: 52,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: Card(
                                    child: Padding(
                                      padding: EdgeInsets.all(10),
                                      child: SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          color: AppColors.blue,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                            // Selected Pin Bottom Card
                            if (_selectedPin != null)
                              Positioned(
                                left: 14,
                                right: 14,
                                bottom: 14,
                                child: _SelectedPinCard(
                                  pin: _selectedPin!,
                                  i18n: i18n,
                                  onOpen: () => context.push(
                                    '/stay/${Uri.encodeComponent(_selectedPin!.id)}',
                                  ),
                                ),
                              ),
                          ],
                        ),
        ),
      ],
    );
  }
}

class _MapZoomButton extends StatelessWidget {
  const _MapZoomButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppColors.line),
      ),
      elevation: 2,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
        icon: Icon(icon, size: 20, color: AppColors.ink),
      ),
    );
  }
}

class _SelectedPinCard extends StatelessWidget {
  const _SelectedPinCard({
    required this.pin,
    required this.i18n,
    required this.onOpen,
  });

  final MapPin pin;
  final I18nState i18n;
  final VoidCallback onOpen;

  String _unitLabel() {
    switch (pin.pricePeriod) {
      case 'Week':
        return i18n.isArabic ? 'أسبوع' : 'week';
      case 'Month':
        return i18n.isArabic ? 'شهر' : 'month';
      case 'Year':
        return i18n.isArabic ? 'سنة' : 'year';
      default:
        return i18n.text('discover.night');
    }
  }

  @override
  Widget build(BuildContext context) {
    final thumb = (pin.thumbnails != null && pin.thumbnails!.isNotEmpty)
        ? pin.thumbnails!.first
        : null;
    final metaParts = <String>[];
    if (pin.guests != null && pin.guests! > 0) {
      metaParts.add(i18n.text('discover.guests', {'count': pin.guests!}));
    }
    if (pin.bedrooms != null && pin.bedrooms! > 0) {
      metaParts.add(
        i18n.isArabic ? '${pin.bedrooms} غرف' : '${pin.bedrooms} bd',
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.cardRadius,
        border: Border.all(color: AppColors.line),
        boxShadow: AppShadows.sheet,
      ),
      child: Row(
        children: [
          if (thumb != null && thumb.isNotEmpty) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: RagabImage(
                url: thumb,
                width: 74,
                height: 74,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        pin.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    if (pin.rating != null && pin.rating! > 0) ...[
                      const SizedBox(width: 6),
                      const AppIcon(AppIconName.star, size: 13, color: AppColors.star),
                      const SizedBox(width: 2),
                      Text(
                        pin.rating!.toStringAsFixed(1),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ],
                ),
                if (pin.location != null && pin.location!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    pin.location!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
                if (metaParts.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    metaParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  '${CairoTime.formatEgp(pin.nightlyRate, i18n)} / ${_unitLabel()}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            onPressed: onOpen,
            child: Text(i18n.text('detail.open')),
          ),
        ],
      ),
    );
  }
}
