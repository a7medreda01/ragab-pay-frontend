import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/experience_models.dart';
import '../../../data/services/experience_service.dart';
import '../../../shared/widgets/cairo_date_picker.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';

/// Matches host mode of `src/app/experiences/experiences.ts` & `.html` (`/host/experiences`):
/// - Lists host's own experiences (`GET /host/experiences?offset=`) with pagination
/// - Create new draft experience (`POST /host/experiences`)
/// - Submit / Withdraw / Pause publication (`PUT /host/experiences/:id/publication`)
/// - View & add schedule slots (`GET/POST /host/experiences/:id/schedule`)
/// - Redeem 32-char guest voucher (`POST /host/experiences/voucher`)
class HostExperiencesScreen extends ConsumerStatefulWidget {
  const HostExperiencesScreen({super.key});

  @override
  ConsumerState<HostExperiencesScreen> createState() =>
      _HostExperiencesScreenState();
}

class _HostExperiencesScreenState extends ConsumerState<HostExperiencesScreen> {
  static const int _pageSize = 20;
  static const List<String> _categories = ['marine', 'safari', 'tour', 'transfer'];

  List<ExperienceActivity> _rows = const [];
  int _offset = 0;
  bool _more = false;
  bool _loading = true;
  bool _busy = false;
  bool _error = false;
  String _noticeKey = '';

  String? _openScheduleId;
  List<ExperienceSlot> _slots = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(0));
  }

  Future<void> _load(int offset) async {
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final list = await ref
          .read(experienceServiceProvider)
          .list(offset: offset, isHost: true);
      if (!mounted) return;
      setState(() {
        _rows = list.take(_pageSize).toList(growable: false);
        _offset = offset;
        _more = list.length > _pageSize;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _loading = false;
      });
    }
  }

  Future<void> _togglePublication(ExperienceActivity row, bool publish) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = false;
      _noticeKey = '';
    });
    try {
      await ref.read(experienceServiceProvider).setPublication(row.id, publish);
      if (!mounted) return;
      await _load(_offset);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openSchedule(String experienceId) async {
    if (_openScheduleId == experienceId) {
      setState(() {
        _openScheduleId = null;
        _slots = const [];
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = false;
      _openScheduleId = experienceId;
      _slots = const [];
    });
    try {
      final slots = await ref
          .read(experienceServiceProvider)
          .schedule(experienceId, isHost: true);
      if (!mounted) return;
      setState(() {
        _slots = slots;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _busy = false;
      });
    }
  }

  Future<void> _showCreateExperienceModal({ExperienceActivity? editing}) async {
    final i18n = ref.read(i18nProvider);
    final titleCtrl = TextEditingController(text: editing?.title ?? '');
    final locationCtrl = TextEditingController(text: editing?.location ?? '');
    final priceCtrl = TextEditingController(
      text: editing != null ? editing.unitPrice.toStringAsFixed(2) : '',
    );
    final durationCtrl = TextEditingController(
      text: editing != null ? '${editing.durationMinutes}' : '90',
    );
    final descCtrl = TextEditingController(text: editing?.description ?? '');
    var category = (editing != null && _categories.contains(editing.category))
        ? editing.category
        : 'marine';
    var pricing = (editing != null &&
            (editing.pricing == 'Person' || editing.pricing == 'Group'))
        ? editing.pricing
        : 'Person';
    var submitting = false;

    await showModalBottomSheet<void>(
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
                18,
                14,
                18,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      editing != null
                          ? (i18n.isArabic ? 'تعديل الخدمة' : 'Edit service')
                          : i18n.text('experience.create'),
                      style: const TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      maxLength: 120,
                      decoration: InputDecoration(
                        labelText: i18n.text('experience.name'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: locationCtrl,
                      maxLength: 120,
                      decoration: InputDecoration(
                        labelText: i18n.text('host.location'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: category,
                            decoration: InputDecoration(
                              labelText: i18n.text('host.category'),
                            ),
                            items: _categories
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(i18n.text('experience.$c')),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setModalState(() => category = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: pricing,
                            decoration: InputDecoration(
                              labelText: i18n.text('experience.pricing'),
                            ),
                            items: ['Person', 'Group']
                                .map(
                                  (p) => DropdownMenuItem(
                                    value: p,
                                    child: Text(i18n.text('experience.$p')),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setModalState(() => pricing = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: priceCtrl,
                            keyboardType:
                                const TextInputType.numberWithOptions(decimal: true),
                            textDirection: TextDirection.ltr,
                            decoration: InputDecoration(
                              labelText: i18n.text('experience.price'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: durationCtrl,
                            keyboardType: TextInputType.number,
                            textDirection: TextDirection.ltr,
                            decoration: InputDecoration(
                              labelText: i18n.text('experience.duration'),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: descCtrl,
                      maxLines: 4,
                      maxLength: 2000,
                      decoration: InputDecoration(
                        labelText: i18n.text('host.description'),
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton(
                      onPressed: submitting
                          ? null
                          : () async {
                              final title = titleCtrl.text.trim();
                              final loc = locationCtrl.text.trim();
                              final desc = descCtrl.text.trim();
                              final price = double.tryParse(priceCtrl.text.trim());
                              final dur = int.tryParse(durationCtrl.text.trim());
                              if (title.length < 5 ||
                                  loc.length < 2 ||
                                  desc.length < 20 ||
                                  price == null ||
                                  price <= 0 ||
                                  dur == null ||
                                  dur < 15 ||
                                  dur > 1440) {
                                return;
                              }
                              setModalState(() => submitting = true);
                              try {
                                final payload = {
                                  'title': title,
                                  'location': loc,
                                  'category': category,
                                  'pricing': pricing,
                                  'unitPrice': price,
                                  'durationMinutes': dur,
                                  'description': desc,
                                };
                                final svc = ref.read(experienceServiceProvider);
                                if (editing != null) {
                                  await svc.updateHostExperience(editing.id, payload);
                                } else {
                                  await svc.createHostExperience(payload);
                                }
                                if (!ctx.mounted) return;
                                Navigator.of(ctx).pop();
                                await _load(editing != null ? _offset : 0);
                              } catch (_) {
                                setModalState(() => submitting = false);
                              }
                            },
                      child: Text(
                        editing != null
                            ? i18n.text('host.save')
                            : i18n.text('wizard.saveDraft'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    titleCtrl.dispose();
    locationCtrl.dispose();
    priceCtrl.dispose();
    durationCtrl.dispose();
    descCtrl.dispose();
  }

  Future<void> _showRedeemVoucherModal() async {
    final i18n = ref.read(i18nProvider);
    final codeCtrl = TextEditingController();
    var submitting = false;

    await showModalBottomSheet<void>(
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
                18,
                14,
                18,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    i18n.text('experience.redeem'),
                    style: const TextStyle(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: codeCtrl,
                    maxLength: 32,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: i18n.text('experience.voucher'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: submitting
                        ? null
                        : () async {
                            final code = codeCtrl.text.trim();
                            if (code.length != 32) return;
                            setModalState(() => submitting = true);
                            try {
                              await ref
                                  .read(experienceServiceProvider)
                                  .redeemHostVoucher(code);
                              if (!ctx.mounted) return;
                              Navigator.of(ctx).pop();
                              setState(() => _noticeKey = 'experience.redeemed');
                            } catch (_) {
                              setModalState(() => submitting = false);
                              if (mounted) setState(() => _error = true);
                            }
                          },
                    child: Text(i18n.text('experience.redeem')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    codeCtrl.dispose();
  }

  Future<void> _deleteSlot(String experienceId, String slotId) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = false;
    });
    try {
      final svc = ref.read(experienceServiceProvider);
      await svc.deleteHostSlot(experienceId: experienceId, slotId: slotId);
      final slots = await svc.schedule(experienceId, isHost: true);
      if (!mounted) return;
      setState(() {
        _slots = slots;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _busy = false;
      });
    }
  }

  Future<void> _showAddSlotModal(String experienceId) async {
    final i18n = ref.read(i18nProvider);
    var dateIso = CairoTime.todayIso();
    final timeCtrl = TextEditingController(text: '10:00');
    final capCtrl = TextEditingController(text: '10');
    final overrideCtrl = TextEditingController();
    final placeCtrl = TextEditingController();
    var submitting = false;

    await showModalBottomSheet<void>(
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
                18,
                14,
                18,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    i18n.text('experience.newSlot'),
                    style: const TextStyle(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  CairoDatePickerField(
                    label: i18n.text('experience.date'),
                    value: dateIso,
                    minIso: CairoTime.todayIso(),
                    required: true,
                    onChanged: (v) {
                      if (v != null) setModalState(() => dateIso = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: timeCtrl,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(
                            labelText: '${i18n.text('experience.time')} (HH:mm)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: capCtrl,
                          keyboardType: TextInputType.number,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(
                            labelText: i18n.text('experience.capacity'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: overrideCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: i18n.text('experience.override'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: placeCtrl,
                    decoration: InputDecoration(
                      labelText: i18n.isArabic
                          ? 'نقطة التجمع / المكان (اختياري)'
                          : 'Meeting place (optional)',
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed: submitting
                        ? null
                        : () async {
                            final cap = int.tryParse(capCtrl.text.trim());
                            final timeText = timeCtrl.text.trim();
                            final special = overrideCtrl.text.trim().isEmpty
                                ? null
                                : double.tryParse(overrideCtrl.text.trim());
                            final place = placeCtrl.text.trim().isEmpty
                                ? null
                                : placeCtrl.text.trim();
                            if (cap == null ||
                                cap < 1 ||
                                cap > 150 ||
                                timeText.length < 4) {
                              return;
                            }
                            setModalState(() => submitting = true);
                            try {
                              await ref.read(experienceServiceProvider).addHostSlot(
                                    experienceId: experienceId,
                                    date: dateIso,
                                    timeHhMm: timeText,
                                    capacity: cap,
                                    specialPrice: special,
                                    place: place,
                                  );
                              if (!ctx.mounted) return;
                              Navigator.of(ctx).pop();
                              final slots = await ref
                                  .read(experienceServiceProvider)
                                  .schedule(experienceId, isHost: true);
                              if (mounted) {
                                setState(() {
                                  _openScheduleId = experienceId;
                                  _slots = slots;
                                });
                              }
                            } catch (_) {
                              setModalState(() => submitting = false);
                            }
                          },
                    child: Text(i18n.text('experience.addSlot')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    timeCtrl.dispose();
    capCtrl.dispose();
    overrideCtrl.dispose();
    placeCtrl.dispose();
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
                context.go('/host');
              }
            },
            icon: const AppIcon(AppIconName.back, size: 22, matchTextDirection: true),
          ),
          title: Text(i18n.text('experience.host')),
          actions: [
            TextButton(
              onPressed: _busy ? null : _showRedeemVoucherModal,
              child: Text(i18n.text('experience.redeem')),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: AppColors.blue,
          foregroundColor: AppColors.surface,
          onPressed: _busy ? null : _showCreateExperienceModal,
          icon: const Icon(Icons.add_rounded),
          label: Text(i18n.text('experience.create')),
        ),
        body: RefreshIndicator(
          color: AppColors.blue,
          onRefresh: () => _load(_offset),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
            children: [
              if (_noticeKey.isNotEmpty) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.successBg,
                    borderRadius: AppRadius.buttonRadius,
                  ),
                  child: Text(
                    i18n.text(_noticeKey),
                    style: const TextStyle(
                      color: AppColors.successText,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
              if (_error) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.errorBg,
                    borderRadius: AppRadius.buttonRadius,
                  ),
                  child: Text(
                    i18n.text('operations.failed'),
                    style: const TextStyle(
                      color: AppColors.errorText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              if (_loading)
                const SkeletonLoader(variant: SkeletonVariant.rows, count: 4)
              else if (_rows.isEmpty)
                EmptyStateView(
                  title: i18n.text('experience.empty'),
                  icon: AppIconName.ticket,
                  actionLabel: i18n.text('experience.create'),
                  onAction: _showCreateExperienceModal,
                )
              else ...[
                ..._rows.map((row) => _buildExperienceCard(row, i18n)),
                if (_offset > 0 || _more)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      OutlinedButton(
                        onPressed: !_busy && _offset > 0
                            ? () => _load((_offset - _pageSize).clamp(0, 100000))
                            : null,
                        child: Text(i18n.text('trips.previous')),
                      ),
                      OutlinedButton(
                        onPressed:
                            !_busy && _more ? () => _load(_offset + _pageSize) : null,
                        child: Text(i18n.text('trips.next')),
                      ),
                    ],
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExperienceCard(ExperienceActivity row, I18nState i18n) {
    final isOpen = _openScheduleId == row.id;
    final canSubmit = row.status == 'Draft' || row.status == 'Paused';
    final canPause = row.status == 'Pending' || row.status == 'Published';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.cardRadius,
        border: Border.all(color: AppColors.lineCard),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  row.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              StatusBadge(
                label: i18n.text('status.${row.status}'),
                tone: StatusBadge.toneForStatus(row.status),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${row.location} · ${i18n.text('experience.${row.category}')} · ${i18n.text('experience.minutes', {'count': row.durationMinutes})}',
            style: const TextStyle(fontSize: 13, color: AppColors.muted),
          ),
          const SizedBox(height: 6),
          Text(
            '${CairoTime.formatEgp(row.unitPrice, i18n, decimalDigits: 2)} · ${i18n.text('experience.${row.pricing}')}',
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
          const Divider(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canSubmit)
                ElevatedButton(
                  onPressed: _busy ? null : () => _togglePublication(row, true),
                  child: Text(i18n.text('experience.submit')),
                ),
              if (canPause)
                OutlinedButton(
                  onPressed: _busy ? null : () => _togglePublication(row, false),
                  child: Text(
                    i18n.text(
                      row.status == 'Pending' ? 'host.withdraw' : 'host.pause',
                    ),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _showCreateExperienceModal(editing: row),
                icon: const AppIcon(AppIconName.edit, size: 15, color: AppColors.blue),
                label: Text(i18n.isArabic ? 'تعديل' : 'Edit'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _openSchedule(row.id),
                icon: const AppIcon(AppIconName.calendar, size: 15, color: AppColors.blue),
                label: Text(i18n.text('experience.schedule')),
              ),
            ],
          ),
          if (isOpen) ...[
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  i18n.text('experience.schedule'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                TextButton.icon(
                  onPressed: _busy ? null : () => _showAddSlotModal(row.id),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: Text(i18n.text('experience.newSlot')),
                ),
              ],
            ),
            if (_slots.isEmpty)
              Text(
                i18n.text('experience.noSlots'),
                style: const TextStyle(fontSize: 13, color: AppColors.muted),
              )
            else
              ..._slots.map(
                (slot) => Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.canvas,
                    borderRadius: AppRadius.buttonRadius,
                    border: Border.all(color: AppColors.lineLight),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${CairoTime.formatDateTime(slot.startsAt, i18n.language)} · ${i18n.text('experience.available', {'count': slot.availableSeats})}',
                              style: const TextStyle(fontSize: 13),
                            ),
                            if (slot.place != null && slot.place!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                slot.place!,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Text(
                        CairoTime.formatEgp(slot.price, i18n, decimalDigits: 2),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: i18n.isArabic ? 'حذف الموعد' : 'Delete slot',
                        onPressed: _busy ? null : () => _deleteSlot(row.id, slot.id),
                        icon: const AppIcon(
                          AppIconName.trash,
                          size: 16,
                          color: AppColors.errorText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
