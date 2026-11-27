import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/support_models.dart';
import '../../../data/services/support_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';

/// Matches `src/app/support/respondent-cases.ts` (`/support/disputes`):
/// - Lists incoming booking disputes filed against the user (`GET /support/disputes`)
/// - Allows submitting a one-time formal response before staff decision (`POST /support/disputes/:id/reply`)
class RespondentDisputesScreen extends ConsumerStatefulWidget {
  const RespondentDisputesScreen({super.key});

  @override
  ConsumerState<RespondentDisputesScreen> createState() =>
      _RespondentDisputesScreenState();
}

class _RespondentDisputesScreenState
    extends ConsumerState<RespondentDisputesScreen> {
  List<RespondentCase> _cases = const [];
  bool _loading = true;
  Object? _error;
  final Map<String, TextEditingController> _controllers = {};
  final Set<String> _submittingIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final ctrl in _controllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await ref.read(supportServiceProvider).listRespondentDisputes();
      if (!mounted) return;
      setState(() {
        _cases = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _submitResponse(RespondentCase item) async {
    final text = _controllers[item.id]?.text.trim() ?? '';
    if (text.isEmpty || _submittingIds.contains(item.id)) return;
    setState(() => _submittingIds.add(item.id));
    try {
      final updated = await ref
          .read(supportServiceProvider)
          .replyToRespondentDispute(item.id, text);
      if (!mounted) return;
      setState(() {
        _cases = _cases.map((c) => c.id == item.id ? updated : c).toList();
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ref.read(i18nProvider).text('support.actionError'))),
        );
      }
    } finally {
      if (mounted) setState(() => _submittingIds.remove(item.id));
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
                context.go('/support');
              }
            },
            icon: const AppIcon(AppIconName.back, size: 22, matchTextDirection: true),
          ),
          title: Text(i18n.text('dispute.incoming')),
        ),
        body: RefreshIndicator(
          color: AppColors.blue,
          onRefresh: _load,
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: SkeletonLoader(variant: SkeletonVariant.rows, count: 3),
                )
              : _error != null
                  ? ErrorStateView(
                      message: i18n.text('support.loadError'),
                      error: _error,
                      onRetry: _load,
                    )
                  : _cases.isEmpty
                      ? EmptyStateView(
                          title: i18n.text('dispute.incomingEmpty'),
                          icon: AppIconName.messages,
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                          itemCount: _cases.length,
                          itemBuilder: (_, idx) {
                            final item = _cases[idx];
                            final dispute = item.dispute;
                            final ctrl = _controllers.putIfAbsent(
                              item.id,
                              TextEditingController.new,
                            );
                            final canRespond = (dispute.response == null ||
                                    dispute.response!.isEmpty) &&
                                dispute.awardedAmount == null;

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
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${i18n.text('booking.reference')}: ${item.bookingId}',
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.navy,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${i18n.text('dispute.claimAmount')}: ${CairoTime.formatEgp(dispute.claimedAmount, i18n)}',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    dispute.reason,
                                    style: const TextStyle(fontSize: 14, color: AppColors.ink),
                                  ),
                                  const SizedBox(height: 10),
                                  if (dispute.awardedAmount != null) ...[
                                    StatusBadge(
                                      label:
                                          '${i18n.text('dispute.result')}: ${CairoTime.formatEgp(dispute.awardedAmount!, i18n)}',
                                      tone: StatusTone.confirmed,
                                    ),
                                    if (dispute.decisionNote != null &&
                                        dispute.decisionNote!.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        dispute.decisionNote!,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ],
                                  ],
                                  if (dispute.response != null &&
                                      dispute.response!.isNotEmpty) ...[
                                    const Divider(height: 20),
                                    Text(
                                      i18n.text('dispute.response'),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.navy,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(dispute.response!),
                                  ] else if (canRespond) ...[
                                    const Divider(height: 20),
                                    Text(
                                      i18n.text('dispute.responseHelp'),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    TextField(
                                      controller: ctrl,
                                      maxLines: 3,
                                      decoration: InputDecoration(
                                        labelText: i18n.text('dispute.response'),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    SizedBox(
                                      width: double.infinity,
                                      child: ElevatedButton(
                                        onPressed: _submittingIds.contains(item.id)
                                            ? null
                                            : () => _submitResponse(item),
                                        child: Text(i18n.text('dispute.sendResponse')),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
        ),
      ),
    );
  }
}
