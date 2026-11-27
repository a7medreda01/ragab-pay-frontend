import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/models/map_models.dart';
import '../../../data/services/map_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';

/// Matches `src/app/listings/map-point/map-point.ts` & `.html`:
/// - Loads `GET /regions` and `GET /host/listings/:id/map-point`
/// - Saves public approximate map pin (`PUT /host/listings/:id/map-point`)
/// - Removes map pin (`DELETE /host/listings/:id/map-point`)
Future<void> showMapPointSheet(
  BuildContext context, {
  required String listingId,
  required String listingName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTopRadius),
    builder: (_) => _MapPointSheet(
      listingId: listingId,
      listingName: listingName,
    ),
  );
}

class _MapPointSheet extends ConsumerStatefulWidget {
  const _MapPointSheet({
    required this.listingId,
    required this.listingName,
  });

  final String listingId;
  final String listingName;

  @override
  ConsumerState<_MapPointSheet> createState() => _MapPointSheetState();
}

class _MapPointSheetState extends ConsumerState<_MapPointSheet> {
  final _latCtrl = TextEditingController();
  final _lngCtrl = TextEditingController();

  List<MapRegion> _regions = const [];
  PublicMapPoint? _point;
  String _selectedRegion = '';
  bool _loading = true;
  bool _busy = false;
  String _statusKey = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _latCtrl.dispose();
    _lngCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _statusKey = '';
    });
    try {
      final mapService = ref.read(regionMapServiceProvider);
      final results = await Future.wait([
        mapService.regions(),
        mapService.getHostMapPoint(widget.listingId).catchError((_) => null),
      ]);
      if (!mounted) return;
      final regions = results[0] as List<MapRegion>;
      final point = results[1] as PublicMapPoint?;
      setState(() {
        _regions = regions;
        _point = point;
        _selectedRegion = point?.regionSlug ?? '';
        _latCtrl.text = point != null ? point.latitude.toString() : '';
        _lngCtrl.text = point != null ? point.longitude.toString() : '';
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusKey = 'map.failed';
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final lat = double.tryParse(_latCtrl.text.trim());
    final lng = double.tryParse(_lngCtrl.text.trim());
    if (_selectedRegion.isEmpty ||
        lat == null ||
        lng == null ||
        lat < -90 ||
        lat > 90 ||
        lng < -180 ||
        lng > 180) {
      setState(() => _statusKey = 'map.failed');
      return;
    }

    setState(() {
      _busy = true;
      _statusKey = '';
    });
    try {
      final point = PublicMapPoint(
        regionSlug: _selectedRegion,
        latitude: lat,
        longitude: lng,
      );
      await ref
          .read(regionMapServiceProvider)
          .saveHostMapPoint(widget.listingId, point);
      if (!mounted) return;
      setState(() {
        _point = point;
        _statusKey = 'map.saved';
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusKey = 'map.failed';
        _busy = false;
      });
    }
  }

  Future<void> _remove() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusKey = '';
    });
    try {
      await ref
          .read(regionMapServiceProvider)
          .removeHostMapPoint(widget.listingId);
      if (!mounted) return;
      setState(() {
        _point = null;
        _selectedRegion = '';
        _latCtrl.clear();
        _lngCtrl.clear();
        _statusKey = 'map.removed';
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusKey = 'map.failed';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);

    return Directionality(
      textDirection: i18n.direction,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            12,
            18,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: AppColors.line,
                      borderRadius: AppRadius.pillRadius,
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            i18n.text('map.point'),
                            style: const TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          Text(
                            widget.listingName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const AppIcon(AppIconName.close, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  i18n.text('map.publicPosition'),
                  style: const TextStyle(fontSize: 13, color: AppColors.muted),
                ),
                const SizedBox(height: 12),
                if (_loading)
                  const SkeletonLoader(variant: SkeletonVariant.form)
                else ...[
                  DropdownButtonFormField<String>(
                    initialValue: _selectedRegion.isEmpty ? null : _selectedRegion,
                    decoration: InputDecoration(
                      labelText: i18n.text('map.region'),
                      hintText: i18n.text('map.choose'),
                    ),
                    items: _regions
                        .map(
                          (r) => DropdownMenuItem(
                            value: r.slug,
                            child: Text(r.localizedName(i18n.isArabic)),
                          ),
                        )
                        .toList(),
                    onChanged: _busy
                        ? null
                        : (val) {
                            if (val == null) return;
                            final reg = _regions.firstWhere((r) => r.slug == val);
                            setState(() {
                              _selectedRegion = val;
                              if (_latCtrl.text.trim().isEmpty) {
                                _latCtrl.text = ((reg.south + reg.north) / 2)
                                    .toStringAsFixed(4);
                              }
                              if (_lngCtrl.text.trim().isEmpty) {
                                _lngCtrl.text = ((reg.west + reg.east) / 2)
                                    .toStringAsFixed(4);
                              }
                            });
                          },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _latCtrl,
                          enabled: !_busy,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(
                            labelText: i18n.text('map.latitude'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _lngCtrl,
                          enabled: !_busy,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(
                            labelText: i18n.text('map.longitude'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_statusKey.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      i18n.text(_statusKey),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _statusKey == 'map.failed'
                            ? AppColors.errorText
                            : AppColors.successText,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      if (_point != null) ...[
                        OutlinedButton(
                          onPressed: _busy ? null : _remove,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.errorText,
                            side: const BorderSide(color: AppColors.errorBorder),
                          ),
                          child: Text(i18n.text('map.remove')),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _busy ? null : _save,
                          child: Text(i18n.text('host.save')),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
