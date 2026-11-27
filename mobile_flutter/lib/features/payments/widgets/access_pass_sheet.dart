import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/services/booking_service.dart';

/// Opens a modal bottom sheet displaying the booking's QR access pass from
/// `GET /api/v1/access-passes/:bookingId`.
Future<void> showAccessPassSheet(BuildContext context, String bookingId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTopRadius),
    builder: (_) => AccessPassSheet(bookingId: bookingId),
  );
}

class AccessPassSheet extends ConsumerStatefulWidget {
  const AccessPassSheet({super.key, required this.bookingId});

  final String bookingId;

  @override
  ConsumerState<AccessPassSheet> createState() => _AccessPassSheetState();
}

class _AccessPassSheetState extends ConsumerState<AccessPassSheet> {
  AccessPass? _pass;
  bool _loading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _loadPass();
  }

  Future<void> _loadPass() async {
    setState(() {
      _loading = true;
      _hasError = false;
    });
    try {
      final pass = await ref.read(bookingServiceProvider).issueAccessPass(widget.bookingId);
      if (!mounted) return;
      setState(() {
        _pass = pass;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _hasError = true;
        _loading = false;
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
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppColors.line,
                  borderRadius: AppRadius.pillRadius,
                ),
              ),
              Row(
                children: [
                  const AppIcon(AppIconName.ticket, size: 22, color: AppColors.blue),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      i18n.text('access.show'),
                      style: const TextStyle(
                        fontSize: 17,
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
              const SizedBox(height: 16),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 42),
                  child: CircularProgressIndicator(color: AppColors.blue),
                )
              else if (_hasError || _pass == null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.errorBg,
                    borderRadius: AppRadius.buttonRadius,
                    border: Border.all(color: AppColors.errorBorder),
                  ),
                  child: Column(
                    children: [
                      Text(
                        i18n.text('access.error'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.errorText,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _loadPass,
                        child: Text(i18n.text('state.retry')),
                      ),
                    ],
                  ),
                )
              else ...[
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadius.cardRadius,
                    border: Border.all(color: AppColors.line),
                    boxShadow: AppShadows.card,
                  ),
                  child: QrImageView(
                    data: _pass!.token,
                    version: QrVersions.auto,
                    size: 228,
                    backgroundColor: AppColors.surface,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: AppColors.navy,
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: AppColors.ink,
                    ),
                    semanticsLabel: i18n.text('access.qr'),
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.canvas,
                    borderRadius: AppRadius.buttonRadius,
                    border: Border.all(color: AppColors.lineCard),
                  ),
                  child: Column(
                    children: [
                      _TimeRow(
                        label: i18n.text('access.validFrom'),
                        value: CairoTime.formatDateTime(_pass!.validFrom, i18n.language),
                      ),
                      const Divider(height: 18),
                      _TimeRow(
                        label: i18n.text('access.expires'),
                        value: CairoTime.formatDateTime(_pass!.expiresAt, i18n.language),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TimeRow extends StatelessWidget {
  const _TimeRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: AppColors.muted),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }
}
