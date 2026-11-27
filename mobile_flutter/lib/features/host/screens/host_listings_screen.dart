import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/listing_models.dart';
import '../../../data/services/host_service.dart';
import '../../../shared/widgets/ragab_image.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';
import '../widgets/listing_calendar_sheet.dart';
import '../widgets/listing_wizard_sheet.dart';
import '../widgets/map_point_sheet.dart';
import '../widgets/offer_setting_sheet.dart';

/// Matches `src/app/listings/listing-management.ts` & `.html` (Host portal `/host`):
/// - Quick navigation bar to Offers, QR Check-in Scanner, Earnings, Host Bookings, Host Experiences
/// - Create new listing via step wizard (`POST /host/listings`)
/// - Edit Draft/Paused listings (`PUT /host/listings/:id`) + upload cover photo (`POST /image`)
/// - Publish / Withdraw / Pause (`PUT /publication`)
/// - Open per-listing Calendar, Offer Settings, Map Point, and filtered Host Bookings
class HostListingsScreen extends ConsumerStatefulWidget {
  const HostListingsScreen({super.key});

  @override
  ConsumerState<HostListingsScreen> createState() => _HostListingsScreenState();
}

class _HostListingsScreenState extends ConsumerState<HostListingsScreen> {
  final _picker = ImagePicker();

  List<ManagedListing> _listings = const [];
  bool _loading = true;
  bool _busy = false;
  String _errorKey = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _errorKey = '';
    });
    try {
      final rows = await ref.read(hostServiceProvider).listListings();
      if (!mounted) return;
      setState(() {
        _listings = rows;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorKey = 'host.error';
        _loading = false;
      });
    }
  }

  Future<void> _createListing() async {
    final draft = await showListingWizardSheet(context);
    if (draft == null || !mounted) return;
    setState(() {
      _busy = true;
      _errorKey = '';
    });
    try {
      await ref.read(hostServiceProvider).createListing(draft);
      if (!mounted) return;
      await _load();
    } catch (_) {
      if (mounted) setState(() => _errorKey = 'host.error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editListing(ManagedListing item) async {
    final draft = await showListingWizardSheet(context, existing: item);
    if (draft == null || !mounted) return;
    setState(() {
      _busy = true;
      _errorKey = '';
    });
    try {
      await ref.read(hostServiceProvider).updateListing(item.id, draft);
      if (!mounted) return;
      await _load();
    } catch (_) {
      if (mounted) setState(() => _errorKey = 'host.error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uploadPhoto(ManagedListing item) async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1920,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _busy = true;
      _errorKey = '';
    });
    try {
      await ref
          .read(hostServiceProvider)
          .uploadListingImage(item.id, File(picked.path));
      if (!mounted) return;
      await _load();
    } catch (_) {
      if (mounted) setState(() => _errorKey = 'host.error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePublication(ManagedListing item) async {
    if (_busy) return;
    final publish = item.status != 'Published' && item.status != 'Pending';
    setState(() {
      _busy = true;
      _errorKey = '';
    });
    try {
      await ref.read(hostServiceProvider).setPublication(item.id, publish);
      if (!mounted) return;
      await _load();
    } catch (_) {
      if (mounted) setState(() => _errorKey = 'host.error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _statusLabel(String status, I18nState i18n) {
    final key = 'status.$status';
    final translated = i18n.text(key);
    return translated == key ? status : translated;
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
                context.go('/account');
              }
            },
            icon: const AppIcon(AppIconName.back, size: 22, matchTextDirection: true),
          ),
          title: Text(i18n.text('host.title')),
        ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: AppColors.blue,
          foregroundColor: AppColors.surface,
          onPressed: _busy ? null : _createListing,
          icon: const Icon(Icons.add_home_work_rounded),
          label: Text(i18n.text('host.add')),
        ),
        body: RefreshIndicator(
          color: AppColors.blue,
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
            children: [
              // Host Portal Shortcuts
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => context.push('/host/bookings'),
                    icon: const AppIcon(AppIconName.trips, size: 15, color: AppColors.blue),
                    label: Text(i18n.text('hostBookings.title')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/host/check-in'),
                    icon: const AppIcon(AppIconName.ticket, size: 15, color: AppColors.blue),
                    label: Text(i18n.text('access.scan')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/host/earnings'),
                    icon: const AppIcon(AppIconName.star, size: 15, color: AppColors.blue),
                    label: Text(i18n.text('earnings.title')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/host/experiences'),
                    icon: const AppIcon(AppIconName.discover, size: 15, color: AppColors.blue),
                    label: Text(i18n.text('experience.host')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.go('/offers'),
                    icon: const AppIcon(AppIconName.messages, size: 15, color: AppColors.blue),
                    label: Text(i18n.text('offers.title')),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              if (_errorKey.isNotEmpty) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.errorBg,
                    borderRadius: AppRadius.buttonRadius,
                    border: Border.all(color: AppColors.errorBorder),
                  ),
                  child: Text(
                    i18n.text(_errorKey),
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.errorText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],

              if (_loading)
                const SkeletonLoader(variant: SkeletonVariant.cards, count: 3)
              else if (_listings.isEmpty)
                EmptyStateView(
                  title: i18n.text('host.empty'),
                  icon: AppIconName.home,
                  actionLabel: i18n.text('host.add'),
                  onAction: _createListing,
                )
              else
                ..._listings.map((row) => _buildListingCard(row, i18n)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildListingCard(ManagedListing row, I18nState i18n) {
    final canEdit = row.status == 'Draft' || row.status == 'Paused';
    final moderateLabel = row.status == 'Pending'
        ? i18n.text('host.withdraw')
        : row.status == 'Published'
            ? i18n.text('host.pause')
            : i18n.text('host.publish');

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.cardRadius,
        border: Border.all(color: AppColors.lineCard),
        boxShadow: AppShadows.card,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RagabImage(url: row.imageUrl, semanticLabel: row.name),
                PositionedDirectional(
                  top: 10,
                  start: 10,
                  child: StatusBadge(
                    label: _statusLabel(row.status, i18n),
                    tone: StatusBadge.toneForStatus(row.status),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.name,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${row.location} · ${i18n.text('category.${row.category}')} · ${CairoTime.formatEgp(row.nightlyRate, i18n)}',
                  style: const TextStyle(fontSize: 13, color: AppColors.muted),
                ),
                const Divider(height: 20),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => showListingCalendarSheet(
                        context,
                        listingId: row.id,
                        listingName: row.name,
                      ),
                      icon: const AppIcon(AppIconName.calendar, size: 15, color: AppColors.blue),
                      label: Text(i18n.text('calendar.title')),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.push(
                        '/host/bookings?listingId=${Uri.encodeComponent(row.id)}',
                      ),
                      icon: const AppIcon(AppIconName.trips, size: 15, color: AppColors.blue),
                      label: Text(i18n.text('hostBookings.title')),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => showOfferSettingSheet(
                        context,
                        listingId: row.id,
                        listingName: row.name,
                      ),
                      icon: const AppIcon(AppIconName.messages, size: 15, color: AppColors.blue),
                      label: Text(i18n.text('offers.setting')),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => showMapPointSheet(
                        context,
                        listingId: row.id,
                        listingName: row.name,
                      ),
                      icon: const AppIcon(AppIconName.map, size: 15, color: AppColors.blue),
                      label: Text(i18n.text('map.point')),
                    ),
                    if (canEdit) ...[
                      OutlinedButton.icon(
                        onPressed: _busy ? null : () => _uploadPhoto(row),
                        icon: const Icon(Icons.photo_camera_outlined, size: 16),
                        label: Text(i18n.text('host.image')),
                      ),
                      OutlinedButton(
                        onPressed: _busy ? null : () => _editListing(row),
                        child: Text(i18n.text('host.editAction')),
                      ),
                    ],
                    ElevatedButton(
                      onPressed: _busy ? null : () => _togglePublication(row),
                      child: Text(moderateLabel),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
