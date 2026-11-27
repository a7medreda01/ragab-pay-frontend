import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/models/auth_models.dart';
import '../../../data/services/auth_service.dart';

class _CountryDial {
  const _CountryDial({
    required this.code,
    required this.flag,
    required this.dial,
    required this.nameAr,
    required this.nameEn,
  });

  final String code;
  final String flag;
  final String dial;
  final String nameAr;
  final String nameEn;

  String label(bool isArabic) => '$flag ${isArabic ? nameAr : nameEn} ($dial)';
}

const List<_CountryDial> _kCountries = [
  _CountryDial(code: 'EG', flag: '🇪🇬', dial: '+20', nameAr: 'مصر', nameEn: 'Egypt'),
  _CountryDial(code: 'SA', flag: '🇸🇦', dial: '+966', nameAr: 'السعودية', nameEn: 'Saudi Arabia'),
  _CountryDial(code: 'AE', flag: '🇦🇪', dial: '+971', nameAr: 'الإمارات', nameEn: 'UAE'),
  _CountryDial(code: 'KW', flag: '🇰🇼', dial: '+965', nameAr: 'الكويت', nameEn: 'Kuwait'),
  _CountryDial(code: 'QA', flag: '🇶🇦', dial: '+974', nameAr: 'قطر', nameEn: 'Qatar'),
  _CountryDial(code: 'BH', flag: '🇧🇭', dial: '+973', nameAr: 'البحرين', nameEn: 'Bahrain'),
  _CountryDial(code: 'OM', flag: '🇴🇲', dial: '+968', nameAr: 'عمان', nameEn: 'Oman'),
  _CountryDial(code: 'JO', flag: '🇯🇴', dial: '+962', nameAr: 'الأردن', nameEn: 'Jordan'),
  _CountryDial(code: 'LB', flag: '🇱🇧', dial: '+961', nameAr: 'لبنان', nameEn: 'Lebanon'),
  _CountryDial(code: 'GB', flag: '🇬🇧', dial: '+44', nameAr: 'المملكة المتحدة', nameEn: 'United Kingdom'),
  _CountryDial(code: 'US', flag: '🇺🇸', dial: '+1', nameAr: 'الولايات المتحدة', nameEn: 'United States'),
  _CountryDial(code: 'DE', flag: '🇩🇪', dial: '+49', nameAr: 'ألمانيا', nameEn: 'Germany'),
  _CountryDial(code: 'FR', flag: '🇫🇷', dial: '+33', nameAr: 'فرنسا', nameEn: 'France'),
  _CountryDial(code: 'IT', flag: '🇮🇹', dial: '+39', nameAr: 'إيطاليا', nameEn: 'Italy'),
];

/// Matches `src/app/account/account.ts` & `account.html`:
/// - Login (`/account/login`) & Register (`/account/register`)
/// - Required `accountType` ('customer' | 'owner') and E.164 `phone` with Arabic numeral normalization
/// - Min password length 12 on register
/// - Owner redirect to `/host` when registering or returnUrl == `/trips`
class LoginRegisterScreen extends ConsumerStatefulWidget {
  const LoginRegisterScreen({
    super.key,
    this.initialRegister = false,
    this.returnUrl,
  });

  final bool initialRegister;
  final String? returnUrl;

  @override
  ConsumerState<LoginRegisterScreen> createState() => _LoginRegisterScreenState();
}

class _LoginRegisterScreenState extends ConsumerState<LoginRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  late bool _registering;
  _CountryDial _country = _kCountries.first;
  String? _accountType; // 'customer' | 'owner'
  bool _obscurePassword = true;
  bool _busy = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _registering = widget.initialRegister;
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _toggleMode() {
    setState(() {
      _registering = !_registering;
      _error = '';
    });
  }

  /// Normalizes Arabic/Persian numerals and formats into E.164 (`+<dial><national>`).
  String? _normalizeE164(String raw) {
    final buffer = StringBuffer();
    for (final rune in raw.trim().runes) {
      if (rune >= 0x0660 && rune <= 0x0669) {
        buffer.writeCharCode(0x30 + (rune - 0x0660));
      } else if (rune >= 0x06F0 && rune <= 0x06F9) {
        buffer.writeCharCode(0x30 + (rune - 0x06F0));
      } else {
        buffer.writeCharCode(rune);
      }
    }
    var cleaned = buffer.toString().replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (cleaned.startsWith('00')) {
      cleaned = '+${cleaned.substring(2)}';
    }
    if (!cleaned.startsWith('+')) {
      // Strip single leading 0 for local numbers (e.g., 010... -> +2010...)
      if (cleaned.startsWith('0')) {
        cleaned = cleaned.substring(1);
      }
      cleaned = '${_country.dial}$cleaned';
    }
    if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(cleaned)) {
      return null;
    }
    return cleaned;
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false) || _busy) return;
    final i18n = ref.read(i18nProvider);

    String normalizedPhone = '';
    if (_registering) {
      if (_accountType == null) {
        setState(() {
          _error = i18n.isArabic
              ? 'يرجى اختيار نوع الحساب (ضيف أم مالك وحدة).'
              : 'Please select an account type (Guest or Owner).';
        });
        return;
      }
      final parsed = _normalizeE164(_phoneCtrl.text);
      if (parsed == null) {
        setState(() => _error = i18n.text('account.invalidPhone'));
        return;
      }
      normalizedPhone = parsed;
      if (_passwordCtrl.text.length < 12) {
        setState(() => _error = i18n.text('account.passwordMinimum'));
        return;
      }
    }

    setState(() {
      _busy = true;
      _error = '';
    });

    try {
      final authNotifier = ref.read(authProvider.notifier);
      final AuthUser user;
      if (_registering) {
        user = await authNotifier.register(
          RegisterInput(
            firstName: _firstNameCtrl.text.trim(),
            lastName: _lastNameCtrl.text.trim(),
            email: _emailCtrl.text.trim(),
            password: _passwordCtrl.text,
            preferredLanguage: i18n.language.code,
            phone: normalizedPhone,
            accountType: _accountType!,
          ),
        );
      } else {
        user = await authNotifier.login(
          _emailCtrl.text.trim(),
          _passwordCtrl.text,
        );
      }

      if (!mounted) return;
      if (user.isWebOnlyStaff) {
        context.go('/web-only');
        return;
      }

      final returnUrl = widget.returnUrl;
      final isOwner = user.roles.contains('Host');
      final destination = isOwner && (_registering || returnUrl == '/trips')
          ? '/host'
          : (returnUrl ?? (isOwner ? '/host' : '/'));

      if (destination.startsWith('/') && !destination.startsWith('//')) {
        context.go(destination);
      } else {
        context.go('/');
      }
    } on DioException catch (e) {
      if (!mounted) return;
      final status = e.response?.statusCode;
      String key = 'account.failure';
      if (status == 409) {
        key = 'account.duplicate';
      } else if (status == 401) {
        key = 'account.credentials';
      } else if (status == 400 && _registering) {
        final errorsMap = e.response?.data is Map<String, dynamic>
            ? (e.response!.data['errors'] as Map<String, dynamic>?)
            : null;
        final fields = errorsMap?.keys.map((k) => k.toLowerCase()).toList() ?? const [];
        key = fields.contains('phone')
            ? 'account.invalidPhone'
            : 'account.invalidRegistration';
      }
      setState(() => _error = i18n.text(key));
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = i18n.text('account.failure'));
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
                      // Top Row: Back to Discover + Language Toggle
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton.icon(
                            onPressed: () => context.go('/'),
                            icon: const AppIcon(
                              AppIconName.back,
                              size: 16,
                              color: AppColors.blue,
                              matchTextDirection: true,
                            ),
                            label: Text(i18n.text('nav.discover')),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => ref.read(i18nProvider.notifier).toggleLanguage(),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(64, 34),
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            icon: const AppIcon(AppIconName.globe, size: 15, color: AppColors.blue),
                            label: Text(i18n.isArabic ? 'EN' : 'AR'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Eyebrow + Heading + Hint
                      Text(
                        i18n.text(
                          _registering
                              ? 'account.createEyebrow'
                              : 'account.loginEyebrow',
                        ),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.blue,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        i18n.text(
                          _registering ? 'account.register' : 'account.login',
                        ),
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        i18n.text(
                          _registering ? 'account.createHint' : 'account.loginHint',
                        ),
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.muted,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Credentials Form
                      Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_registering) ...[
                              // Account Type Selector (Customer vs Owner)
                              Text(
                                i18n.isArabic ? 'نوع الحساب' : 'Account type',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: _AccountTypeCard(
                                      icon: AppIconName.person,
                                      title: i18n.isArabic ? 'ضيف' : 'Guest',
                                      subtitle: i18n.isArabic ? 'لحجز الإقامات والخدمات' : 'Book stays & services',
                                      selected: _accountType == 'customer',
                                      onTap: _busy
                                          ? null
                                          : () => setState(() => _accountType = 'customer'),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _AccountTypeCard(
                                      icon: AppIconName.home,
                                      title: i18n.isArabic ? 'مالك وحدة' : 'Host / Owner',
                                      subtitle: i18n.isArabic ? 'لإضافة وإدارة الوحدات' : 'List & manage stays',
                                      selected: _accountType == 'owner',
                                      onTap: _busy
                                          ? null
                                          : () => setState(() => _accountType = 'owner'),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: _firstNameCtrl,
                                      enabled: !_busy,
                                      maxLength: 100,
                                      textInputAction: TextInputAction.next,
                                      decoration: InputDecoration(
                                        labelText: i18n.text('account.firstName'),
                                        counterText: '',
                                      ),
                                      validator: (v) =>
                                          (v == null || v.trim().isEmpty)
                                              ? i18n.text('account.firstName')
                                              : null,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextFormField(
                                      controller: _lastNameCtrl,
                                      enabled: !_busy,
                                      maxLength: 100,
                                      textInputAction: TextInputAction.next,
                                      decoration: InputDecoration(
                                        labelText: i18n.text('account.lastName'),
                                        counterText: '',
                                      ),
                                      validator: (v) =>
                                          (v == null || v.trim().isEmpty)
                                              ? i18n.text('account.lastName')
                                              : null,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              // Phone + Country Code Picker
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 112,
                                    child: DropdownButtonFormField<_CountryDial>(
                                      value: _country,
                                      isExpanded: true,
                                      decoration: const InputDecoration(
                                        contentPadding:
                                            EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                                      ),
                                      items: _kCountries
                                          .map(
                                            (c) => DropdownMenuItem(
                                              value: c,
                                              child: Text(
                                                '${c.flag} ${c.dial}',
                                                style: const TextStyle(fontSize: 13),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          )
                                          .toList(),
                                      onChanged: _busy
                                          ? null
                                          : (v) {
                                              if (v != null) setState(() => _country = v);
                                            },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextFormField(
                                      controller: _phoneCtrl,
                                      enabled: !_busy,
                                      keyboardType: TextInputType.phone,
                                      textDirection: TextDirection.ltr,
                                      textInputAction: TextInputAction.next,
                                      decoration: InputDecoration(
                                        labelText: i18n.isArabic ? 'رقم الهاتف' : 'Phone number',
                                        hintText: '01012345678',
                                      ),
                                      validator: (v) {
                                        if (_normalizeE164(v ?? '') == null) {
                                          return i18n.text('account.invalidPhone');
                                        }
                                        return null;
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                            ],
                            TextFormField(
                              controller: _emailCtrl,
                              enabled: !_busy,
                              keyboardType: TextInputType.emailAddress,
                              textDirection: TextDirection.ltr,
                              maxLength: 254,
                              autofillHints: const [AutofillHints.email],
                              textInputAction: TextInputAction.next,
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
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _passwordCtrl,
                              enabled: !_busy,
                              obscureText: _obscurePassword,
                              textDirection: TextDirection.ltr,
                              maxLength: 128,
                              autofillHints: _registering
                                  ? const [AutofillHints.newPassword]
                                  : const [AutofillHints.password],
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: i18n.text('account.password'),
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
                                final val = v ?? '';
                                final minLen = _registering ? 12 : 1;
                                if (val.length < minLen) {
                                  return _registering
                                      ? i18n.text('account.passwordMinimum')
                                      : i18n.text('account.password');
                                }
                                return null;
                              },
                            ),
                            if (!_registering) ...[
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => context.push('/account/forgot-password'),
                                  child: Text(i18n.text('account.forgotPassword')),
                                ),
                              ),
                            ] else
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
                                        : _registering
                                            ? 'account.register'
                                            : 'account.login',
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Switch Mode Footer
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            i18n.text(
                              _registering
                                  ? 'account.haveAccount'
                                  : 'account.needAccount',
                            ),
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: AppColors.muted,
                            ),
                          ),
                          TextButton(
                            onPressed: _busy ? null : _toggleMode,
                            child: Text(
                              i18n.text(
                                _registering ? 'account.login' : 'account.register',
                              ),
                            ),
                          ),
                        ],
                      ),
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

class _AccountTypeCard extends StatelessWidget {
  const _AccountTypeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final AppIconName icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.buttonRadius,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? AppColors.surfaceTint : AppColors.canvas,
          borderRadius: AppRadius.buttonRadius,
          border: Border.all(
            color: selected ? AppColors.blue : AppColors.lineCard,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIcon(icon, size: 20, color: selected ? AppColors.blue : AppColors.muted),
            const SizedBox(height: 6),
            Text(
              title,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: selected ? AppColors.navy : AppColors.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
