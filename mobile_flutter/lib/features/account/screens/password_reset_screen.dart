import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/services/auth_service.dart';

/// Matches `src/app/account/password-reset.ts` & `.html`:
/// - Forgot password (`/account/forgot-password`): `POST /auth/password-reset`
/// - Reset password (`/account/reset-password?token=...`): `POST /auth/password-reset/confirm`
class PasswordResetScreen extends ConsumerStatefulWidget {
  const PasswordResetScreen({
    super.key,
    required this.resetting,
    this.token,
  });

  final bool resetting;
  final String? token;

  @override
  ConsumerState<PasswordResetScreen> createState() => _PasswordResetScreenState();
}

class _PasswordResetScreenState extends ConsumerState<PasswordResetScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _tokenCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _busy = false;
  bool _obscurePassword = true;
  String _message = '';
  String _error = '';

  @override
  void initState() {
    super.initState();
    if (widget.token != null && widget.token!.isNotEmpty) {
      _tokenCtrl.text = widget.token!;
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _tokenCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false) || _busy) return;
    final i18n = ref.read(i18nProvider);

    setState(() {
      _busy = true;
      _error = '';
      _message = '';
    });

    try {
      final authNotifier = ref.read(authProvider.notifier);
      if (widget.resetting) {
        final token = _tokenCtrl.text.trim();
        if (token.isEmpty) {
          throw StateError('Missing reset token');
        }
        await authNotifier.resetPassword(token, _passwordCtrl.text);
        if (!mounted) return;
        setState(() => _message = i18n.text('account.passwordChanged'));
      } else {
        await authNotifier.requestPasswordReset(_emailCtrl.text.trim());
        if (!mounted) return;
        setState(() => _message = i18n.text('account.resetSent'));
      }
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error = i18n.text(
          widget.resetting ? 'account.resetInvalid' : 'account.failure',
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);

    return Directionality(
      textDirection: i18n.direction,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadius.cardRadius,
                    border: Border.all(color: AppColors.lineCard),
                    boxShadow: AppShadows.card,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: () => context.go('/account/login'),
                          icon: const AppIcon(
                            AppIconName.back,
                            size: 16,
                            color: AppColors.blue,
                            matchTextDirection: true,
                          ),
                          label: Text(i18n.text('account.login')),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        i18n.text('account.recoveryEyebrow'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.blue,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        i18n.text(
                          widget.resetting
                              ? 'account.resetTitle'
                              : 'account.forgotPassword',
                        ),
                        style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        i18n.text(
                          widget.resetting
                              ? 'account.resetHint'
                              : 'account.forgotHint',
                        ),
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.muted,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 18),

                      if (_message.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.successBg,
                            borderRadius: AppRadius.buttonRadius,
                          ),
                          child: Text(
                            _message,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.successText,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (widget.resetting)
                          SizedBox(
                            height: 46,
                            child: ElevatedButton(
                              onPressed: () => context.go('/account/login'),
                              child: Text(i18n.text('account.login')),
                            ),
                          )
                        else
                          OutlinedButton(
                            onPressed: () => context.push('/account/reset-password'),
                            child: Text(i18n.text('account.resetTitle')),
                          ),
                      ] else ...[
                        Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (widget.resetting) ...[
                                if (widget.token == null || widget.token!.isEmpty) ...[
                                  TextFormField(
                                    controller: _tokenCtrl,
                                    enabled: !_busy,
                                    textDirection: TextDirection.ltr,
                                    decoration: InputDecoration(
                                      labelText: i18n.isArabic
                                          ? 'رمز الاستعادة'
                                          : 'Reset token',
                                    ),
                                    validator: (v) =>
                                        (v == null || v.trim().isEmpty)
                                            ? i18n.text('account.resetInvalid')
                                            : null,
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                TextFormField(
                                  controller: _passwordCtrl,
                                  enabled: !_busy,
                                  obscureText: _obscurePassword,
                                  textDirection: TextDirection.ltr,
                                  maxLength: 128,
                                  decoration: InputDecoration(
                                    labelText: i18n.text('account.newPassword'),
                                    counterText: '',
                                    suffixIcon: IconButton(
                                      onPressed: () => setState(
                                        () => _obscurePassword = !_obscurePassword,
                                      ),
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                        size: 20,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ),
                                  validator: (v) {
                                    if ((v ?? '').length < 12) {
                                      return i18n.isArabic
                                          ? 'كلمة المرور يجب أن تكون 12 حرفاً على الأقل'
                                          : 'Password must be at least 12 characters';
                                    }
                                    return null;
                                  },
                                ),
                              ] else ...[
                                TextFormField(
                                  controller: _emailCtrl,
                                  enabled: !_busy,
                                  keyboardType: TextInputType.emailAddress,
                                  textDirection: TextDirection.ltr,
                                  maxLength: 254,
                                  decoration: InputDecoration(
                                    labelText: i18n.text('account.email'),
                                    counterText: '',
                                  ),
                                  validator: (v) {
                                    final val = v?.trim() ?? '';
                                    if (val.isEmpty || !val.contains('@')) {
                                      return i18n.text('account.email');
                                    }
                                    return null;
                                  },
                                ),
                              ],
                              const SizedBox(height: 14),
                              if (_error.isNotEmpty) ...[
                                Container(
                                  padding: const EdgeInsets.all(11),
                                  margin: const EdgeInsets.only(bottom: 12),
                                  decoration: BoxDecoration(
                                    color: AppColors.errorBg,
                                    borderRadius: AppRadius.buttonRadius,
                                    border: Border.all(color: AppColors.errorBorder),
                                  ),
                                  child: Text(
                                    _error,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AppColors.errorText,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                              SizedBox(
                                height: 48,
                                child: ElevatedButton(
                                  onPressed: _busy ? null : _submit,
                                  child: Text(
                                    i18n.text(
                                      _busy
                                          ? 'account.working'
                                          : widget.resetting
                                              ? 'account.resetSubmit'
                                              : 'account.sendReset',
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
