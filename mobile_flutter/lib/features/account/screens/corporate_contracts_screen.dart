import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/account_models.dart';
import '../../../data/services/account_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';

/// Matches user view of `src/app/account/corporate.ts` & `.html` (`/corporate/contracts`):
/// - Lists user corporate contracts (`GET /corporate/contracts?offset=`) with pagination
/// - Displays selected contract details and expandable monthly invoices (`GET /corporate/contracts/:id`)
class CorporateContractsScreen extends ConsumerStatefulWidget {
  const CorporateContractsScreen({super.key});

  @override
  ConsumerState<CorporateContractsScreen> createState() =>
      _CorporateContractsScreenState();
}

class _CorporateContractsScreenState
    extends ConsumerState<CorporateContractsScreen> {
  static const int _pageSize = 20;

  List<CorporateContract> _rows = const [];
  CorporateContract? _current;
  int _offset = 0;
  bool _more = false;
  bool _loading = true;
  bool _error = false;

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
          .read(accountServiceProvider)
          .listCorporateContracts(offset: offset);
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

  Future<void> _loadDetails(String id) async {
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final contract =
          await ref.read(accountServiceProvider).getCorporateContract(id);
      if (!mounted) return;
      setState(() {
        _current = contract;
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
              if (_current != null) {
                setState(() => _current = null);
                return;
              }
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/account/verification');
              }
            },
            icon: const AppIcon(AppIconName.back, size: 22, matchTextDirection: true),
          ),
          title: Text(i18n.text('corporate.title')),
        ),
        body: RefreshIndicator(
          color: AppColors.blue,
          onRefresh: () => _current != null
              ? _loadDetails(_current!.id)
              : _load(_offset),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
            children: [
              if (_loading)
                const SkeletonLoader(variant: SkeletonVariant.rows, count: 4)
              else if (_error)
                ErrorStateView(
                  message: i18n.text('operations.failed'),
                  onRetry: () => _load(_offset),
                )
              else if (_current != null)
                _buildContractDetail(_current!, i18n)
              else
                _buildContractList(i18n),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContractList(I18nState i18n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          i18n.text('corporate.agreements'),
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 12),
        if (_rows.isEmpty)
          EmptyStateView(
            title: i18n.text('corporate.empty'),
            icon: AppIconName.ticket,
          )
        else ...[
          ..._rows.map(
            (row) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadius.cardRadius,
                border: Border.all(color: AppColors.lineCard),
                boxShadow: AppShadows.card,
              ),
              child: ListTile(
                onTap: () => _loadDetails(row.id),
                title: Text(
                  row.companyName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                subtitle: Text(
                  '${row.start} – ${row.end}',
                  textDirection: TextDirection.ltr,
                ),
                trailing: const AppIcon(
                  AppIconName.forward,
                  size: 18,
                  color: AppColors.muted,
                  matchTextDirection: true,
                ),
              ),
            ),
          ),
          if (_offset > 0 || _more)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                OutlinedButton(
                  onPressed: _offset > 0
                      ? () => _load((_offset - _pageSize).clamp(0, 100000))
                      : null,
                  child: Text(i18n.text('trips.previous')),
                ),
                OutlinedButton(
                  onPressed: _more ? () => _load(_offset + _pageSize) : null,
                  child: Text(i18n.text('trips.next')),
                ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _buildContractDetail(CorporateContract contract, I18nState i18n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.cardRadius,
            border: Border.all(color: AppColors.lineCard),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                contract.companyName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${contract.start} – ${contract.end} · ${contract.listingId}',
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          i18n.text('corporate.invoices'),
          style: const TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 10),
        ...contract.invoices.map((invoice) {
          final monthLabel = invoice.billingMonth.length >= 7
              ? invoice.billingMonth.substring(0, 7)
              : invoice.billingMonth;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.cardRadius,
              border: Border.all(color: AppColors.lineCard),
            ),
            child: ExpansionTile(
              shape: const Border(),
              title: Text(
                '$monthLabel · ${CairoTime.formatEgp(invoice.total, i18n, decimalDigits: 2)}',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              trailing: StatusBadge(
                label: i18n.text(
                  invoice.isPaid ? 'corporate.paid' : 'corporate.unpaid',
                ),
                tone: invoice.isPaid ? StatusTone.confirmed : StatusTone.pending,
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'RP-CI-${invoice.id}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${invoice.from} – ${invoice.throughExclusive}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${i18n.text('corporate.net')}: ${CairoTime.formatEgp(invoice.net, i18n, decimalDigits: 2)}',
                      ),
                      Text(
                        '${i18n.text('corporate.taxAmount')}: ${CairoTime.formatEgp(invoice.tax, i18n, decimalDigits: 2)}',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}
