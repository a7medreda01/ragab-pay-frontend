import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:signalr_netcore/signalr_client.dart';
import '../../../core/config/api_config.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/negotiation_models.dart';
import '../../../data/services/negotiation_service.dart';
import '../../../data/services/signalr_helper.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';
import '../../payments/widgets/checkout_actions_widget.dart';

/// Matches `src/app/negotiations/offers.ts` & `.html`:
/// - Lists all price negotiation threads (`GET /negotiations?offset=`)
/// - Opens offer detail with chat messages, older message pagination, accept / reject / counter
///   (passing optimistic `version`), and inline [CheckoutActionsWidget] when `PaymentLocked`
/// - Connects to ASP.NET SignalR `/api/v1/negotiations/live` (`HttpTransportType.LongPolling` only)
///   listening to `OfferChanged`, with automatic 15-second fallback polling timer
class OffersScreen extends ConsumerStatefulWidget {
  const OffersScreen({
    super.key,
    this.initialOfferId,
    this.scrollController,
  });

  final String? initialOfferId;
  final ScrollController? scrollController;

  @override
  ConsumerState<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends ConsumerState<OffersScreen> {
  final _messageCtrl = TextEditingController();
  final _counterCtrl = TextEditingController();

  List<Offer> _offers = const [];
  Offer? _selectedOffer;
  List<OfferMessage> _messages = const [];
  bool _hasOlderMessages = false;

  bool _loadingList = true;
  bool _loadingDetail = false;
  bool _busy = false;
  Object? _error;

  HubConnection? _hub;
  Timer? _fallbackTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadList();
      if (widget.initialOfferId != null && widget.initialOfferId!.isNotEmpty) {
        _openOffer(widget.initialOfferId!);
      }
      _startLiveUpdates();
    });
  }

  @override
  void didUpdateWidget(covariant OffersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialOfferId != widget.initialOfferId) {
      if (widget.initialOfferId != null && widget.initialOfferId!.isNotEmpty) {
        _openOffer(widget.initialOfferId!);
      } else {
        setState(() => _selectedOffer = null);
      }
    }
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _hub?.stop();
    _messageCtrl.dispose();
    _counterCtrl.dispose();
    super.dispose();
  }

  Future<void> _startLiveUpdates() async {
    _fallbackTimer = Timer.periodic(ApiConfig.liveFallbackInterval, (_) {
      if (!mounted) return;
      if (_hub?.state != HubConnectionState.Connected) {
        _refreshSilently();
      }
    });

    try {
      final hub = ref
          .read(signalRFactoryProvider)
          .buildLongPollingHub(ApiConfig.negotiationsHubUrl);
      hub.on('OfferChanged', (_) {
        if (mounted) _refreshSilently();
      });
      _hub = hub;
      await hub.start();
    } catch (_) {
      // Fallback 15s polling handles updates cleanly if SignalR fails.
    }
  }

  Future<void> _refreshSilently() async {
    try {
      final service = ref.read(negotiationServiceProvider);
      final list = await service.list(offset: 0);
      if (!mounted) return;
      setState(() => _offers = list);
      if (_selectedOffer != null) {
        final updated = await service.getById(_selectedOffer!.id);
        final msgs = await service.messages(_selectedOffer!.id);
        if (!mounted) return;
        setState(() {
          _selectedOffer = updated;
          _messages = msgs;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadList() async {
    setState(() {
      _loadingList = true;
      _error = null;
    });
    try {
      final rows = await ref.read(negotiationServiceProvider).list(offset: 0);
      if (!mounted) return;
      setState(() {
        _offers = rows;
        _loadingList = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loadingList = false;
      });
    }
  }

  Future<void> _openOffer(String offerId) async {
    setState(() {
      _loadingDetail = true;
      _error = null;
    });
    try {
      final service = ref.read(negotiationServiceProvider);
      final results = await Future.wait([
        service.getById(offerId),
        service.messages(offerId),
      ]);
      if (!mounted) return;
      final offer = results[0] as Offer;
      final msgs = results[1] as List<OfferMessage>;
      setState(() {
        _selectedOffer = offer;
        _messages = msgs;
        _hasOlderMessages = msgs.length >= 25;
        _loadingDetail = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loadingDetail = false;
      });
    }
  }

  Future<void> _loadOlderMessages() async {
    if (_selectedOffer == null || _messages.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final oldestId = _messages.first.id;
      final older = await ref
          .read(negotiationServiceProvider)
          .messages(_selectedOffer!.id, before: oldestId);
      if (!mounted) return;
      setState(() {
        _messages = [...older, ..._messages];
        _hasOlderMessages = older.length >= 25;
        _busy = false;
      });
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageCtrl.text.trim();
    if (_selectedOffer == null || text.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final sent = await ref
          .read(negotiationServiceProvider)
          .sendMessage(_selectedOffer!.id, text);
      if (!mounted) return;
      _messageCtrl.clear();
      setState(() {
        _messages = [..._messages, sent];
        _busy = false;
      });
    } catch (_) {
      if (mounted) {
        final i18n = ref.read(i18nProvider);
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(i18n.text('offers.actionError'))),
        );
      }
    }
  }

  Future<void> _respond(String action, {double? subtotal}) async {
    if (_selectedOffer == null || _busy) return;
    setState(() => _busy = true);
    try {
      final updated = await ref.read(negotiationServiceProvider).respond(
            offer: _selectedOffer!,
            action: action,
            subtotal: subtotal,
          );
      if (!mounted) return;
      _counterCtrl.clear();
      setState(() {
        _selectedOffer = updated;
        _busy = false;
      });
      await _loadList();
    } catch (_) {
      if (mounted) {
        final i18n = ref.read(i18nProvider);
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(i18n.text('offers.actionError'))),
        );
      }
    }
  }

  Future<void> _proceedToPayment() async {
    if (_selectedOffer == null || _busy) return;
    setState(() => _busy = true);
    try {
      final updated = await ref
          .read(negotiationServiceProvider)
          .proceedToPayment(_selectedOffer!.id);
      if (!mounted) return;
      setState(() {
        _selectedOffer = updated;
        _busy = false;
      });
      await _loadList();
    } catch (_) {
      if (mounted) {
        final i18n = ref.read(i18nProvider);
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(i18n.text('offers.actionError'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    if (_selectedOffer != null || _loadingDetail) {
      return _buildOfferDetail(i18n);
    }
    return _buildOfferList(i18n);
  }

  Widget _buildOfferList(I18nState i18n) {
    return RefreshIndicator(
      color: AppColors.blue,
      onRefresh: _loadList,
      child: ListView(
        controller: widget.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
        children: [
          Text(
            i18n.text('offers.title'),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 14),
          if (_loadingList)
            const SkeletonLoader(variant: SkeletonVariant.rows, count: 4)
          else if (_error != null)
            ErrorStateView(
              message: i18n.text('offers.loadError'),
              error: _error,
              onRetry: _loadList,
            )
          else if (_offers.isEmpty)
            EmptyStateView(
              title: i18n.text('offers.empty'),
              icon: AppIconName.messages,
              actionLabel: i18n.text('nav.discover'),
              onAction: () => context.go('/'),
            )
          else
            ..._offers.map(
              (offer) => InkWell(
                onTap: () => _openOffer(offer.id),
                borderRadius: AppRadius.cardRadius,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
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
                              '${CairoTime.formatShortDate(offer.checkIn, i18n.language)} → ${CairoTime.formatShortDate(offer.checkOut, i18n.language)}',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          StatusBadge(
                            label: i18n.text('offers.state.${offer.state}'),
                            tone: StatusBadge.toneForStatus(offer.state),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${offer.isHost ? i18n.text('offers.host') : i18n.text('offers.guest')} · ${i18n.text('discover.guests', {'count': offer.guests})}',
                            style: const TextStyle(fontSize: 13, color: AppColors.muted),
                          ),
                          Text(
                            CairoTime.formatEgp(offer.subtotal, i18n),
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navy,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOfferDetail(I18nState i18n) {
    if (_loadingDetail) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: SkeletonLoader(variant: SkeletonVariant.rows, count: 4),
      );
    }
    final offer = _selectedOffer;
    if (offer == null) return _buildOfferList(i18n);

    final canRespond = offer.state == 'Pending' || offer.state == 'Countered';
    final canProceedToPayment = offer.state == 'Accepted' && !offer.isHost;
    final canPay = offer.state == 'PaymentLocked' &&
        !offer.isHost &&
        offer.bookingId != null &&
        offer.bookingId!.isNotEmpty;

    return Column(
      children: [
        // Top Offer Bar
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 10),
          child: Row(
            children: [
              IconButton(
                onPressed: () {
                  setState(() => _selectedOffer = null);
                  if (widget.initialOfferId != null) {
                    context.go('/offers');
                  }
                },
                icon: const AppIcon(AppIconName.back, size: 20, matchTextDirection: true),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${CairoTime.formatShortDate(offer.checkIn, i18n.language)} → ${CairoTime.formatShortDate(offer.checkOut, i18n.language)}',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    Text(
                      CairoTime.formatEgp(offer.subtotal, i18n),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
              StatusBadge(
                label: i18n.text('offers.state.${offer.state}'),
                tone: StatusBadge.toneForStatus(offer.state),
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Offer Actions & Messages Body
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              if (canProceedToPayment) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadius.cardRadius,
                    border: Border.all(color: AppColors.blue.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        i18n.isArabic
                            ? 'تم قبول العرض! انتقل للدفع لتأكيد الحجز.'
                            : 'Offer accepted! Proceed to payment to lock your stay.',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _busy ? null : _proceedToPayment,
                          icon: const AppIcon(
                            AppIconName.card,
                            size: 16,
                            color: AppColors.surface,
                          ),
                          label: Text(
                            i18n.isArabic ? 'المتابعة للدفع' : 'Proceed to payment',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (canPay) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadius.cardRadius,
                    border: Border.all(color: AppColors.lineCard),
                  ),
                  child: CheckoutActionsWidget(
                    bookingId: offer.bookingId!,
                    amount: offer.heldTotal ?? offer.subtotal,
                    onConfirmed: () => _openOffer(offer.id),
                  ),
                ),
              ],
              if (canRespond) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  margin: const EdgeInsets.only(bottom: 14),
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
                            child: ElevatedButton(
                              onPressed: _busy ? null : () => _respond('Accept'),
                              child: Text(i18n.text('offers.accept')),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: _busy ? null : () => _respond('Reject'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.errorText,
                              side: const BorderSide(color: AppColors.errorBorder),
                            ),
                            child: Text(i18n.text('offers.reject')),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _counterCtrl,
                              enabled: !_busy,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              textDirection: TextDirection.ltr,
                              decoration: InputDecoration(
                                labelText: i18n.text('offers.amount'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () {
                                    final amount = double.tryParse(_counterCtrl.text.trim());
                                    if (amount != null && amount >= 1) {
                                      _respond('Counter', subtotal: amount);
                                    }
                                  },
                            child: Text(i18n.text('offers.counter')),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],

              Text(
                i18n.text('offers.chat'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 8),
              if (_hasOlderMessages)
                Center(
                  child: TextButton(
                    onPressed: _busy ? null : _loadOlderMessages,
                    child: Text(i18n.text('offers.older')),
                  ),
                ),
              ..._messages.map((msg) {
                final align = msg.mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart;
                return Align(
                  alignment: align,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 300),
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                    decoration: BoxDecoration(
                      color: msg.mine ? AppColors.blue : AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: msg.mine ? null : Border.all(color: AppColors.lineCard),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          msg.text,
                          style: TextStyle(
                            fontSize: 14,
                            color: msg.mine ? AppColors.surface : AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${msg.mine ? i18n.text('offers.you') : (offer.isHost ? i18n.text('offers.guest') : i18n.text('offers.host'))} · ${CairoTime.formatDateTime(msg.sentAt, i18n.language)}',
                          style: TextStyle(
                            fontSize: 11,
                            color: msg.mine
                                ? AppColors.surface.withValues(alpha: 0.78)
                                : AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),

        // Message Composer
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.lineLight)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _messageCtrl,
                    enabled: !_busy,
                    decoration: InputDecoration(
                      hintText: i18n.text('offers.message'),
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _busy ? null : _sendMessage,
                  child: Text(i18n.text('offers.send')),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
