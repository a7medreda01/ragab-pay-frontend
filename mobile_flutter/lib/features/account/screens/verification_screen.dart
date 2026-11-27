import 'dart:io';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/models/account_models.dart';
import '../../../data/services/account_service.dart';
import '../../../data/services/auth_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';

/// Matches `src/app/account/verification.ts` & `.html` (Guest + Host scope):
/// - Loads current KYC status (`GET /kyc/me`) & current roles (`GET /auth/me`)
/// - Submits KYC document (`NationalId`, `CommercialRegistration`, `TaxCard`) with front (required)
///   and back (optional) image/PDF files via `POST /kyc`
/// - Activates Host account via `POST /host/account/activate` + refreshes JWT session
/// - Links to Notifications, Corporate Contracts, Support, and Host Portal
class VerificationScreen extends ConsumerStatefulWidget {
  const VerificationScreen({super.key});

  @override
  ConsumerState<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends ConsumerState<VerificationScreen> {
  VerificationStatus? _verification;
  bool _loading = true;
  bool _busy = false;
  bool _isHost = false;

  String _docType = 'NationalId';
  File? _frontFile;
  File? _backFile;
  String _frontName = '';
  String _backName = '';

  String _messageKey = '';
  String _hostErrorKey = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final account = ref.read(accountServiceProvider);
      final authNotifier = ref.read(authProvider.notifier);
      final results = await Future.wait([
        account.getMyVerification().catchError((_) => null),
        authNotifier.fetchRoles().catchError((_) => ref.read(authProvider).user?.roles ?? const <String>[]),
      ]);
      if (!mounted) return;
      final verification = results[0] as VerificationStatus?;
      final roles = results[1] as List<String>;
      setState(() {
        _verification = verification;
        _isHost = roles.contains('Host') || roles.contains('Admin');
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _pickFile({required bool isFront}) async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
    );
    final file = picked?.files.single;
    if (file?.path == null) return;
    setState(() {
      if (isFront) {
        _frontFile = File(file!.path!);
        _frontName = file.name;
      } else {
        _backFile = File(file!.path!);
        _backName = file.name;
      }
      _messageKey = '';
    });
  }

  Future<void> _submitKyc() async {
    if (_frontFile == null) {
      setState(() => _messageKey = 'kyc.error');
      return;
    }
    setState(() {
      _busy = true;
      _messageKey = '';
    });
    try {
      final status = await ref.read(accountServiceProvider).submitKyc(
            documentType: _docType,
            frontFile: _frontFile!,
            backFile: _backFile,
          );
      if (!mounted) return;
      setState(() {
        _verification = status;
        _messageKey = 'kyc.sent';
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messageKey = 'kyc.error';
        _busy = false;
      });
    }
  }

  Future<void> _activateHost() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _hostErrorKey = '';
    });
    try {
      await ref.read(accountServiceProvider).activateHostAccount();
      await ref.read(authProvider.notifier).refreshSession();
      if (!mounted) return;
      setState(() {
        _isHost = ref.read(authProvider).isHost;
        _busy = false;
      });
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _hostErrorKey =
            e.response?.statusCode == 403 ? 'roles.hostRestore' : 'state.error';
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _hostErrorKey = 'state.error';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final verification = _verification;
    final canSubmitForm =
        verification == null || (verification.status != 'Approved' && verification.status != 'Pending');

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
          title: Text(i18n.text('kyc.title')),
        ),
        body: RefreshIndicator(
          color: AppColors.blue,
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
            children: [
              // Quick Account Sub-Navigation
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => context.push('/account/notifications'),
                    child: Text(i18n.text('notice.title')),
                  ),
                  OutlinedButton(
                    onPressed: () => context.push('/corporate/contracts'),
                    child: Text(i18n.text('corporate.title')),
                  ),
                  OutlinedButton(
                    onPressed: () => context.push('/support'),
                    child: Text(i18n.text('support.title')),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // KYC Status Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: AppRadius.cardRadius,
                  border: Border.all(color: AppColors.lineCard),
                  boxShadow: AppShadows.card,
                ),
                child: _loading
                    ? const SkeletonLoader(variant: SkeletonVariant.form)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            i18n.text('kyc.title'),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (verification != null) ...[
                            StatusBadge(
                              label: i18n.text(
                                verification.status == 'Approved'
                                    ? 'kyc.approved'
                                    : verification.status == 'Rejected'
                                        ? 'kyc.rejected'
                                        : 'kyc.pending',
                              ),
                              tone: StatusBadge.toneForStatus(verification.status),
                            ),
                            if (verification.reviewNote != null &&
                                verification.reviewNote!.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                verification.reviewNote!,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ] else
                            Text(
                              i18n.text('kyc.none'),
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppColors.muted,
                              ),
                            ),

                          if (canSubmitForm) ...[
                            const Divider(height: 24),
                            DropdownButtonFormField<String>(
                              initialValue: _docType,
                              decoration: InputDecoration(
                                labelText: i18n.text('kyc.type'),
                              ),
                              items: [
                                DropdownMenuItem(
                                  value: 'NationalId',
                                  child: Text(i18n.text('kyc.nationalId')),
                                ),
                                DropdownMenuItem(
                                  value: 'CommercialRegistration',
                                  child: Text(i18n.text('kyc.commercial')),
                                ),
                                DropdownMenuItem(
                                  value: 'TaxCard',
                                  child: Text(i18n.text('kyc.tax')),
                                ),
                              ],
                              onChanged: _busy
                                  ? null
                                  : (val) {
                                      if (val != null) {
                                        setState(() => _docType = val);
                                      }
                                    },
                            ),
                            const SizedBox(height: 12),

                            _FilePickTile(
                              label: i18n.text('kyc.front'),
                              fileName: _frontName,
                              requiredField: true,
                              onPick: _busy ? null : () => _pickFile(isFront: true),
                            ),
                            const SizedBox(height: 10),
                            _FilePickTile(
                              label: i18n.text('kyc.back'),
                              fileName: _backName,
                              requiredField: false,
                              onPick: _busy ? null : () => _pickFile(isFront: false),
                            ),
                            if (_messageKey.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                i18n.text(_messageKey),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _messageKey == 'kyc.sent'
                                      ? AppColors.successText
                                      : AppColors.errorText,
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: _busy ? null : _submitKyc,
                                child: Text(i18n.text('kyc.submit')),
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
              const SizedBox(height: 16),

              // Host Account Activation Card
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
                    Row(
                      children: [
                        const AppIcon(AppIconName.home, size: 22, color: AppColors.blue),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            i18n.text('host.title'),
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_hostErrorKey.isNotEmpty) ...[
                      Text(
                        i18n.text(_hostErrorKey),
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.errorText,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (!_isHost)
                      ElevatedButton(
                        onPressed: _busy ? null : _activateHost,
                        child: Text(i18n.text('host.activate')),
                      )
                    else
                      ElevatedButton.icon(
                        onPressed: () => context.push('/host'),
                        icon: const AppIcon(
                          AppIconName.home,
                          size: 16,
                          color: AppColors.surface,
                        ),
                        label: Text(i18n.text('host.title')),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilePickTile extends StatelessWidget {
  const _FilePickTile({
    required this.label,
    required this.fileName,
    required this.requiredField,
    required this.onPick,
  });

  final String label;
  final String fileName;
  final bool requiredField;
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPick,
      borderRadius: AppRadius.buttonRadius,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.canvas,
          borderRadius: AppRadius.buttonRadius,
          border: Border.all(
            color: fileName.isNotEmpty ? AppColors.blue : AppColors.line,
          ),
        ),
        child: Row(
          children: [
            Icon(
              fileName.isNotEmpty
                  ? Icons.check_circle_rounded
                  : Icons.upload_file_rounded,
              color: fileName.isNotEmpty ? AppColors.successText : AppColors.blue,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    requiredField ? '$label *' : label,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  if (fileName.isNotEmpty)
                    Text(
                      fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}
