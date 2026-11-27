import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/services/booking_service.dart';
import '../../../shared/widgets/state_views.dart';

/// Matches `src/app/host/access-scanner/access-scanner.ts` & `.html` (`/host/check-in`):
/// - Live camera QR scanning via `mobile_scanner`
/// - Gallery image QR decoding via `MobileScannerController.analyzeImage`
/// - Manual access token entry + Verify (`POST /access-passes/check-in`)
/// - Revoke access pass directly after verification (`POST /access-passes/:id/revoke`)
class AccessScannerScreen extends ConsumerStatefulWidget {
  const AccessScannerScreen({super.key});

  @override
  ConsumerState<AccessScannerScreen> createState() => _AccessScannerScreenState();
}

class _AccessScannerScreenState extends ConsumerState<AccessScannerScreen> {
  final _tokenCtrl = TextEditingController();
  final _picker = ImagePicker();
  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );

  bool _cameraActive = false;
  bool _busy = false;
  String _statusKey = '';
  CheckIn? _checkedIn;

  @override
  void dispose() {
    _scannerController.dispose();
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanToken(String token) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _statusKey = '';
      _checkedIn = null;
      _cameraActive = false;
    });

    try {
      final receipt =
          await ref.read(bookingServiceProvider).scanAccessPass(trimmed);
      if (!mounted) return;
      _tokenCtrl.clear();
      setState(() {
        _checkedIn = receipt;
        _statusKey = 'access.checkedIn';
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusKey = 'access.error';
        _busy = false;
      });
    }
  }

  Future<void> _scanFromGallery() async {
    if (_busy) return;
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null || !mounted) return;
    setState(() {
      _busy = true;
      _statusKey = '';
      _checkedIn = null;
    });
    try {
      final capture = await _scannerController.analyzeImage(picked.path);
      final raw = capture?.barcodes.firstOrNull?.rawValue;
      if (raw == null || raw.trim().isEmpty) {
        if (!mounted) return;
        setState(() {
          _statusKey = 'access.imageError';
          _busy = false;
        });
        return;
      }
      setState(() => _busy = false);
      await _scanToken(raw);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusKey = 'access.imageError';
        _busy = false;
      });
    }
  }

  Future<void> _revoke(String bookingId) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusKey = '';
    });
    try {
      await ref.read(bookingServiceProvider).revokeAccessPass(bookingId);
      if (!mounted) return;
      setState(() {
        _checkedIn = null;
        _statusKey = 'access.revoked';
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusKey = 'access.error';
        _busy = false;
      });
    }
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
          title: Text(i18n.text('access.scan')),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
          children: [
            // Camera / Image QR Scan Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadius.cardRadius,
                border: Border.all(color: AppColors.lineCard),
                boxShadow: AppShadows.card,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_cameraActive) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        height: 260,
                        child: MobileScanner(
                          controller: _scannerController,
                          onDetect: (capture) {
                            final raw = capture.barcodes.firstOrNull?.rawValue;
                            if (raw != null && raw.isNotEmpty && !_busy) {
                              _scanToken(raw);
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _cameraActive = false),
                      icon: const AppIcon(AppIconName.close, size: 16),
                      label: Text(i18n.text('host.cancel')),
                    ),
                  ] else ...[
                    ElevatedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _cameraActive = true;
                                _statusKey = '';
                              }),
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      label: Text(i18n.text('access.scan')),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _scanFromGallery,
                      icon: const Icon(Icons.photo_library_outlined),
                      label: Text(i18n.text('access.image')),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Manual Token Entry Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadius.cardRadius,
                border: Border.all(color: AppColors.lineCard),
                boxShadow: AppShadows.card,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _tokenCtrl,
                    enabled: !_busy,
                    maxLength: 512,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: i18n.text('access.token'),
                      counterText: '',
                    ),
                    onSubmitted: _scanToken,
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _busy ? null : () => _scanToken(_tokenCtrl.text),
                    child: Text(i18n.text('access.verify')),
                  ),
                ],
              ),
            ),

            if (_statusKey.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _statusKey == 'access.checkedIn'
                      ? AppColors.successBg
                      : _statusKey == 'access.revoked'
                          ? AppColors.warningBg
                          : AppColors.errorBg,
                  borderRadius: AppRadius.cardRadius,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StatusBadge(
                      label: i18n.text(_statusKey),
                      tone: _statusKey == 'access.checkedIn'
                          ? StatusTone.confirmed
                          : _statusKey == 'access.revoked'
                              ? StatusTone.pending
                              : StatusTone.error,
                    ),
                    if (_checkedIn != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        '${i18n.text('booking.reference')}: ${_checkedIn!.bookingId}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        CairoTime.formatDateTime(
                          _checkedIn!.checkedInAt,
                          i18n.language,
                        ),
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed:
                            _busy ? null : () => _revoke(_checkedIn!.bookingId),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.errorText,
                          side: const BorderSide(color: AppColors.errorBorder),
                        ),
                        child: Text(i18n.text('access.revoke')),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
