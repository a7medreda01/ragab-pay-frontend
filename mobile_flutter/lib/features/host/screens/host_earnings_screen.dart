import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/services/host_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';

/// Matches `src/app/host/earnings/earnings.ts` & `.html` (`/host/earnings`):
/// - Loads `GET /host/earnings`, `GET /host/earnings/ledger?offset=`, and `GET /host/payouts?offset=`
/// - Displays held, released, and pendingPayout balances
/// - Opens Withdrawal Modal supporting Vodafone Cash, InstaPay, and Bank transfer + 25%/50%/100% quick-fill
/// - Submits idempotent payout (`POST /host/payouts`) with `requestId`, `amount`, `method`, `destination`
class HostEarningsScreen extends ConsumerStatefulWidget {
  const HostEarningsScreen({super.key});

  @override
  ConsumerState<HostEarningsScreen> createState() => _HostEarningsScreenState();
}

class _HostEarningsScreenState extends ConsumerState<HostEarningsScreen> {
  static const int _pageSize = 50;
  static const _uuid = Uuid();

  List<HostBalance>? _balances;
  List<EarningLedgerItem> _ledger = const [];
  List<Payout> _history = const [];
  int _offset = 0;
  bool _busy = true;
  bool _failed = false;
  String _statusKey = '';
  int _activeTab = 0; // 0 = Ledger, 1 = Payout History

  ({String id, double amount})? _attempt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(0));
  }

  Future<void> _load(int offset) async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final host = ref.read(hostServiceProvider);
      final results = await Future.wait([
        host.getEarnings(),
        host.getEarningsLedger(offset: offset).catchError((_) => const <EarningLedgerItem>[]),
        host.listPayouts(offset: offset),
      ]);
      if (!mounted) return;
      setState(() {
        _balances = results[0] as List<HostBalance>;
        _ledger = results[1] as List<EarningLedgerItem>;
        _history = results[2] as List<Payout>;
        _offset = offset;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _busy = false;
      });
    }
  }

  String _methodLabel(String method, I18nState i18n) {
    switch (method) {
      case 'vodafone':
        return i18n.isArabic ? 'فودافون كاش' : 'Vodafone Cash';
      case 'instapay':
        return i18n.isArabic ? 'إنستا باي' : 'InstaPay';
      case 'bank':
        return i18n.isArabic ? 'تحويل بنكي' : 'Bank transfer';
      default:
        return method;
    }
  }

  Future<void> _openWithdrawModal(HostBalance row) async {
    if (_busy || row.released <= 0) return;
    final i18n = ref.read(i18nProvider);
    final amountCtrl = TextEditingController(text: row.released.toStringAsFixed(2));
    final phoneCtrl = TextEditingController();
    final instapayCtrl = TextEditingController();
    final bankNameCtrl = TextEditingController();
    final ibanCtrl = TextEditingController();
    var method = 'vodafone';
    var submitting = false;
    String? modalError;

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
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            i18n.text('payout.request'),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const AppIcon(AppIconName.close, size: 20),
                        ),
                      ],
                    ),
                    Text(
                      '${i18n.text('earnings.released')}: ${CairoTime.formatEgp(row.released, i18n, decimalDigits: 2)}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextField(
                      controller: amountCtrl,
                      enabled: !submitting,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: i18n.isArabic ? 'المبلغ المطلوب سحبه' : 'Withdrawal amount',
                        suffixText: 'EGP',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final pct in [0.25, 0.5, 1.0])
                          ActionChip(
                            label: Text('${(pct * 100).round()}%'),
                            onPressed: submitting
                                ? null
                                : () {
                                    final val = (row.released * pct);
                                    amountCtrl.text = val.toStringAsFixed(2);
                                  },
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    Text(
                      i18n.isArabic ? 'طريقة التحويل' : 'Payout method',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: ['vodafone', 'instapay', 'bank'].map((m) {
                        final selected = method == m;
                        return ChoiceChip(
                          selected: selected,
                          selectedColor: AppColors.verifiedBg,
                          label: Text(_methodLabel(m, i18n)),
                          onSelected: submitting
                              ? null
                              : (_) => setModalState(() {
                                    method = m;
                                    modalError = null;
                                  }),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),

                    if (method == 'vodafone')
                      TextField(
                        controller: phoneCtrl,
                        enabled: !submitting,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText: i18n.isArabic
                              ? 'رقم محفظة فودافون كاش'
                              : 'Vodafone Cash number',
                          hintText: '010XXXXXXXX',
                        ),
                      )
                    else if (method == 'instapay')
                      TextField(
                        controller: instapayCtrl,
                        enabled: !submitting,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText: i18n.isArabic
                              ? 'عنوان InstaPay أو رقم الهاتف'
                              : 'InstaPay handle or phone',
                          hintText: 'name@instapay',
                        ),
                      )
                    else ...[
                      TextField(
                        controller: bankNameCtrl,
                        enabled: !submitting,
                        decoration: InputDecoration(
                          labelText: i18n.isArabic ? 'اسم البنك' : 'Bank name',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: ibanCtrl,
                        enabled: !submitting,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText: i18n.isArabic
                              ? 'رقم الحساب أو IBAN'
                              : 'Account number or IBAN',
                        ),
                      ),
                    ],

                    if (modalError != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.errorBg,
                          borderRadius: AppRadius.buttonRadius,
                        ),
                        child: Text(
                          modalError!,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.errorText,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),

                    ElevatedButton(
                      onPressed: submitting
                          ? null
                          : () async {
                              final amount =
                                  double.tryParse(amountCtrl.text.trim()) ?? 0;
                              if (amount <= 0 || amount > row.released + 0.001) {
                                setModalState(() {
                                  modalError = i18n.isArabic
                                      ? 'أدخل مبلغاً صحيحاً لا يتجاوز الرصيد المتاح.'
                                      : 'Enter a valid amount up to your released balance.';
                                });
                                return;
                              }

                              String destination;
                              if (method == 'vodafone') {
                                destination = phoneCtrl.text.trim();
                              } else if (method == 'instapay') {
                                destination = instapayCtrl.text.trim();
                              } else {
                                final bName = bankNameCtrl.text.trim();
                                final iban = ibanCtrl.text.trim();
                                destination =
                                    bName.isEmpty || iban.isEmpty ? '' : '$bName · $iban';
                              }

                              if (destination.isEmpty) {
                                setModalState(() {
                                  modalError = i18n.isArabic
                                      ? 'يرجى إدخال بيانات التحويل المطلوبة.'
                                      : 'Please enter the payout destination details.';
                                });
                                return;
                              }

                              if (_attempt == null || _attempt!.amount != amount) {
                                _attempt = (id: _uuid.v4(), amount: amount);
                              }

                              setModalState(() {
                                submitting = true;
                                modalError = null;
                              });

                              try {
                                final payout =
                                    await ref.read(hostServiceProvider).requestPayout(
                                          requestId: _attempt!.id,
                                          amount: amount,
                                          method: method,
                                          destination: destination,
                                          simulation: row.simulation,
                                        );
                                _attempt = null;
                                if (!ctx.mounted) return;
                                Navigator.of(ctx).pop();
                                if (mounted) {
                                  setState(() => _statusKey = 'payout.state.${payout.state}');
                                  await _load(0);
                                }
                              } catch (_) {
                                setModalState(() {
                                  submitting = false;
                                  modalError = i18n.text('payout.error');
                                });
                              }
                            },
                      child: Text(
                        submitting
                            ? (i18n.isArabic ? 'جاري الإرسال…' : 'Submitting…')
                            : i18n.text('payout.request'),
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

    amountCtrl.dispose();
    phoneCtrl.dispose();
    instapayCtrl.dispose();
    bankNameCtrl.dispose();
    ibanCtrl.dispose();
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
          title: Text(i18n.text('earnings.title')),
        ),
        body: RefreshIndicator(
          color: AppColors.blue,
          onRefresh: () => _load(_offset),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
            children: [
              if (_statusKey.isNotEmpty) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _statusKey == 'payout.error'
                        ? AppColors.errorBg
                        : AppColors.successBg,
                    borderRadius: AppRadius.buttonRadius,
                  ),
                  child: Text(
                    i18n.text(_statusKey),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: _statusKey == 'payout.error'
                          ? AppColors.errorText
                          : AppColors.successText,
                    ),
                  ),
                ),
              ],

              if (_failed)
                ErrorStateView(
                  message: i18n.text('state.error'),
                  onRetry: () => _load(_offset),
                )
              else if (_balances == null)
                const SkeletonLoader(variant: SkeletonVariant.dashboard)
              else ...[
                if (_balances!.isEmpty)
                  EmptyStateView(
                    title: i18n.text('earnings.empty'),
                    icon: AppIconName.star,
                  )
                else
                  ..._balances!.map((row) => _buildBalanceCard(row, i18n)),

                const SizedBox(height: 16),
                Row(
                  children: [
                    ChoiceChip(
                      selected: _activeTab == 0,
                      selectedColor: AppColors.verifiedBg,
                      label: Text(
                        i18n.isArabic ? 'سجل الأرباح (${_ledger.length})' : 'Earnings ledger (${_ledger.length})',
                      ),
                      onSelected: (_) => setState(() => _activeTab = 0),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      selected: _activeTab == 1,
                      selectedColor: AppColors.verifiedBg,
                      label: Text(
                        '${i18n.text('payout.history')} (${_history.length})',
                      ),
                      onSelected: (_) => setState(() => _activeTab = 1),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (_activeTab == 0) ...[
                  if (_ledger.isEmpty)
                    EmptyStateView(
                      title: i18n.text('earnings.empty'),
                      icon: AppIconName.trips,
                    )
                  else
                    ..._ledger.map((item) => _buildLedgerCard(item, i18n)),
                ] else ...[
                  if (_history.isEmpty)
                    EmptyStateView(
                      title: i18n.text('earnings.empty'),
                      icon: AppIconName.card,
                    )
                  else
                    ..._history.map((item) => _buildPayoutCard(item, i18n)),
                ],

                if (_offset > 0 ||
                    _history.length == _pageSize ||
                    _ledger.length == _pageSize)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        OutlinedButton(
                          onPressed: !_busy && _offset > 0
                              ? () => _load((_offset - _pageSize).clamp(0, 100000))
                              : null,
                          child: Text(i18n.text('trips.previous')),
                        ),
                        OutlinedButton(
                          onPressed: !_busy &&
                                  (_history.length == _pageSize ||
                                      _ledger.length == _pageSize)
                              ? () => _load(_offset + _pageSize)
                              : null,
                          child: Text(i18n.text('trips.next')),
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

  Widget _buildBalanceCard(HostBalance row, I18nState i18n) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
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
          Text(
            i18n.text(row.simulation ? 'earnings.simulated' : 'earnings.sandbox'),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: i18n.text('earnings.held'),
                  value: CairoTime.formatEgp(row.held, i18n, decimalDigits: 2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                  label: i18n.text('earnings.released'),
                  value: CairoTime.formatEgp(row.released, i18n, decimalDigits: 2),
                  emphasize: true,
                ),
              ),
            ],
          ),
          if (row.pendingPayout > 0) ...[
            const SizedBox(height: 10),
            _MetricTile(
              label: i18n.isArabic ? 'سحب قيد المراجعة' : 'Pending payout',
              value: CairoTime.formatEgp(row.pendingPayout, i18n, decimalDigits: 2),
            ),
          ],
          if (row.released > 0) ...[
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: _busy ? null : () => _openWithdrawModal(row),
              child: Text(i18n.text('payout.request')),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLedgerCard(EarningLedgerItem item, I18nState i18n) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.cardRadius,
        border: Border.all(color: AppColors.lineCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(
                label: item.status,
                tone: StatusBadge.toneForStatus(item.status),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${item.kind == 'Service' ? (i18n.isArabic ? 'خدمة' : 'Service') : (i18n.isArabic ? 'إقامة' : 'Stay')} · ${CairoTime.formatShortDate(item.checkInDate, i18n.language)}',
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
              Text(
                CairoTime.formatEgp(item.amount, i18n, decimalDigits: 2),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPayoutCard(Payout item, I18nState i18n) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.cardRadius,
        border: Border.all(color: AppColors.lineCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.payoutMethod.isNotEmpty
                          ? _methodLabel(item.payoutMethod, i18n)
                          : i18n.text(
                              item.simulation ? 'earnings.simulated' : 'earnings.sandbox',
                            ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      CairoTime.formatEgp(item.amount, i18n, decimalDigits: 2),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
              StatusBadge(
                label: i18n.text('payout.state.${item.state}'),
                tone: StatusBadge.toneForStatus(item.state),
              ),
            ],
          ),
          if (item.payoutDestination.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              item.payoutDestination,
              style: const TextStyle(fontSize: 12.5, color: AppColors.ink),
            ),
          ],
          if (item.adminNote != null && item.adminNote!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              item.adminNote!,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: emphasize ? AppColors.surfaceTint : AppColors.canvas,
        borderRadius: AppRadius.buttonRadius,
        border: Border.all(
          color: emphasize ? AppColors.blue : AppColors.lineLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: emphasize ? AppColors.navy : AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
