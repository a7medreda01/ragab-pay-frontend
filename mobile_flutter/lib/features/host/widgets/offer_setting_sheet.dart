import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/models/negotiation_models.dart';
import '../../../data/services/negotiation_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';

/// Matches `src/app/listings/offer-setting/offer-setting.ts` & `.html`:
/// - Reads `GET /negotiations/settings/:listingId`
/// - Saves `PUT /negotiations/settings/:listingId` (`enabled` + `minimumSubtotal`)
Future<void> showOfferSettingSheet(
  BuildContext context, {
  required String listingId,
  required String listingName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTopRadius),
    builder: (_) => _OfferSettingSheet(
      listingId: listingId,
      listingName: listingName,
    ),
  );
}

class _OfferSettingSheet extends ConsumerStatefulWidget {
  const _OfferSettingSheet({
    required this.listingId,
    required this.listingName,
  });

  final String listingId;
  final String listingName;

  @override
  ConsumerState<_OfferSettingSheet> createState() => _OfferSettingSheetState();
}

class _OfferSettingSheetState extends ConsumerState<_OfferSettingSheet> {
  final _minCtrl = TextEditingController();
  final _minWeeklyCtrl = TextEditingController();
  final _minMonthlyCtrl = TextEditingController();
  final _minYearlyCtrl = TextEditingController();
  bool _enabled = false;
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
    _minCtrl.dispose();
    _minWeeklyCtrl.dispose();
    _minMonthlyCtrl.dispose();
    _minYearlyCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _statusKey = '';
    });
    try {
      final setting = await ref
          .read(negotiationServiceProvider)
          .getSettings(widget.listingId);
      if (!mounted) return;
      setState(() {
        _enabled = setting.enabled;
        _minCtrl.text = setting.minimumSubtotal.toStringAsFixed(2);
        _minWeeklyCtrl.text = setting.minWeeklySubtotal != null
            ? setting.minWeeklySubtotal!.toStringAsFixed(2)
            : '';
        _minMonthlyCtrl.text = setting.minMonthlySubtotal != null
            ? setting.minMonthlySubtotal!.toStringAsFixed(2)
            : '';
        _minYearlyCtrl.text = setting.minYearlySubtotal != null
            ? setting.minYearlySubtotal!.toStringAsFixed(2)
            : '';
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusKey = 'offers.actionError';
        _loading = false;
      });
    }
  }

  double? _parseOptional(TextEditingController ctrl) {
    final text = ctrl.text.trim();
    if (text.isEmpty) return null;
    final val = double.tryParse(text);
    if (val == null || val < 0 || val > 30000000) return -1;
    return val;
  }

  Future<void> _save() async {
    if (_busy) return;
    final minVal = double.tryParse(_minCtrl.text.trim()) ?? 0;
    final minWeekly = _parseOptional(_minWeeklyCtrl);
    final minMonthly = _parseOptional(_minMonthlyCtrl);
    final minYearly = _parseOptional(_minYearlyCtrl);
    if (minVal < 0 ||
        minVal > 30000000 ||
        minWeekly == -1 ||
        minMonthly == -1 ||
        minYearly == -1) {
      setState(() => _statusKey = 'offers.actionError');
      return;
    }

    setState(() {
      _busy = true;
      _statusKey = '';
    });

    try {
      await ref.read(negotiationServiceProvider).saveSettings(
            widget.listingId,
            OfferSetting(
              enabled: _enabled,
              minimumSubtotal: minVal,
              minWeeklySubtotal: minWeekly,
              minMonthlySubtotal: minMonthly,
              minYearlySubtotal: minYearly,
            ),
          );
      if (!mounted) return;
      setState(() {
        _statusKey = 'offers.saved';
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusKey = 'offers.actionError';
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
                            i18n.text('offers.setting'),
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
                const SizedBox(height: 12),
                if (_loading)
                  const SkeletonLoader(variant: SkeletonVariant.form)
                else ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _enabled,
                    activeThumbColor: AppColors.blue,
                    title: Text(
                      i18n.text('offers.enable'),
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    onChanged: _busy ? null : (v) => setState(() => _enabled = v),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _minCtrl,
                    enabled: !_busy,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: i18n.text('offers.minimum'),
                      suffixText: 'EGP',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _minWeeklyCtrl,
                    enabled: !_busy,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: i18n.isArabic
                          ? 'الحد الأدنى للأسبوع (اختياري)'
                          : 'Minimum weekly subtotal (optional)',
                      suffixText: 'EGP',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _minMonthlyCtrl,
                    enabled: !_busy,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: i18n.isArabic
                          ? 'الحد الأدنى للشهر (اختياري)'
                          : 'Minimum monthly subtotal (optional)',
                      suffixText: 'EGP',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _minYearlyCtrl,
                    enabled: !_busy,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: i18n.isArabic
                          ? 'الحد الأدنى للسنة (اختياري)'
                          : 'Minimum yearly subtotal (optional)',
                      suffixText: 'EGP',
                    ),
                  ),
                  if (_statusKey.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      i18n.text(_statusKey),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _statusKey == 'offers.saved'
                            ? AppColors.successText
                            : AppColors.errorText,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed: _busy ? null : _save,
                    child: Text(i18n.text('host.save')),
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
