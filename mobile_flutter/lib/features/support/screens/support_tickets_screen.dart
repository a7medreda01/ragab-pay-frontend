import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:signalr_netcore/signalr_client.dart';
import '../../../core/config/api_config.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/support_models.dart';
import '../../../data/services/signalr_helper.dart';
import '../../../data/services/support_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';

/// Matches user support ticket flows from `src/app/support/tickets.ts`:
/// - Lists user's tickets (`GET /support/tickets`), filter by Open/Resolved
/// - Create new ticket (optionally prefilled with `?booking=`)
/// - Ticket detail chat + SignalR LongPolling `/api/v1/support/live` (`TicketsChanged`) + 15s fallback
/// - File compensation dispute on booking-linked ticket (`POST /support/tickets/:id/dispute`)
/// - Upload (max 5 MB image/PDF) & download ticket evidence attachments
class SupportTicketsScreen extends ConsumerStatefulWidget {
  const SupportTicketsScreen({
    super.key,
    this.initialTicketId,
    this.prefillBookingId,
  });

  final String? initialTicketId;
  final String? prefillBookingId;

  @override
  ConsumerState<SupportTicketsScreen> createState() =>
      _SupportTicketsScreenState();
}

class _SupportTicketsScreenState extends ConsumerState<SupportTicketsScreen> {
  final _replyCtrl = TextEditingController();

  List<SupportTicket> _tickets = const [];
  String _statusFilter = '';
  SupportTicket? _selectedTicket;
  List<TicketMessage> _messages = const [];
  List<TicketEvidence> _attachments = const [];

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
      if (widget.initialTicketId != null && widget.initialTicketId!.isNotEmpty) {
        _openTicket(widget.initialTicketId!);
      } else if (widget.prefillBookingId != null &&
          widget.prefillBookingId!.isNotEmpty) {
        _showCreateTicketModal(prefillBookingId: widget.prefillBookingId);
      }
      _startLiveUpdates();
    });
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _hub?.stop();
    _replyCtrl.dispose();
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
          .buildLongPollingHub(ApiConfig.supportHubUrl);
      hub.on('TicketsChanged', (_) {
        if (mounted) _refreshSilently();
      });
      _hub = hub;
      await hub.start();
    } catch (_) {}
  }

  Future<void> _refreshSilently() async {
    try {
      final service = ref.read(supportServiceProvider);
      final list = await service.listTickets(status: _statusFilter);
      if (!mounted) return;
      setState(() => _tickets = list);
      if (_selectedTicket != null) {
        final results = await Future.wait([
          service.getTicket(_selectedTicket!.id),
          service.getMessages(_selectedTicket!.id),
          service.listAttachments(_selectedTicket!.id),
        ]);
        if (!mounted) return;
        setState(() {
          _selectedTicket = results[0] as SupportTicket;
          _messages = results[1] as List<TicketMessage>;
          _attachments = results[2] as List<TicketEvidence>;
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
      final list = await ref
          .read(supportServiceProvider)
          .listTickets(status: _statusFilter);
      if (!mounted) return;
      setState(() {
        _tickets = list;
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

  Future<void> _openTicket(String ticketId) async {
    setState(() {
      _loadingDetail = true;
      _error = null;
    });
    try {
      final service = ref.read(supportServiceProvider);
      final results = await Future.wait([
        service.getTicket(ticketId),
        service.getMessages(ticketId),
        service.listAttachments(ticketId),
      ]);
      if (!mounted) return;
      setState(() {
        _selectedTicket = results[0] as SupportTicket;
        _messages = results[1] as List<TicketMessage>;
        _attachments = results[2] as List<TicketEvidence>;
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

  Future<void> _sendReply() async {
    final text = _replyCtrl.text.trim();
    if (_selectedTicket == null || text.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(supportServiceProvider).reply(_selectedTicket!.id, text);
      if (!mounted) return;
      _replyCtrl.clear();
      await _openTicket(_selectedTicket!.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ref.read(i18nProvider).text('support.actionError'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uploadAttachment() async {
    if (_selectedTicket == null || _busy) return;
    final i18n = ref.read(i18nProvider);
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
    );
    final path = picked?.files.single.path;
    if (path == null) return;
    final file = File(path);
    final length = await file.length();
    if (length > ApiConfig.maxAttachmentBytes) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(i18n.text('support.chooseFile'))),
      );
      return;
    }

    setState(() => _busy = true);
    try {
      await ref
          .read(supportServiceProvider)
          .uploadAttachment(_selectedTicket!.id, file);
      if (!mounted) return;
      await _openTicket(_selectedTicket!.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(i18n.text('support.actionError'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _downloadAttachment(TicketEvidence item) async {
    if (_selectedTicket == null || _busy) return;
    final i18n = ref.read(i18nProvider);
    setState(() => _busy = true);
    try {
      final bytes = await ref
          .read(supportServiceProvider)
          .downloadAttachment(_selectedTicket!.id, item.id);
      final dir = await getApplicationDocumentsDirectory();
      final outFile = File('${dir.path}/${item.fileName}');
      await outFile.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            i18n.isArabic
                ? 'تم حفظ الملف: ${item.fileName}'
                : 'Saved file: ${item.fileName}',
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(i18n.text('support.actionError'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showCreateTicketModal({String? prefillBookingId}) async {
    final i18n = ref.read(i18nProvider);
    final subjectCtrl = TextEditingController();
    final bookingCtrl = TextEditingController(text: prefillBookingId ?? '');
    final messageCtrl = TextEditingController();
    var category = prefillBookingId != null && prefillBookingId.isNotEmpty
        ? 'Booking'
        : 'General';
    var submitting = false;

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
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      i18n.text('support.open'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: subjectCtrl,
                      decoration: InputDecoration(labelText: i18n.text('support.subject')),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: category,
                      decoration: InputDecoration(labelText: i18n.text('support.category')),
                      items: ['General', 'Booking', 'Dispute', 'Payment']
                          .map(
                            (c) => DropdownMenuItem(
                              value: c,
                              child: Text(i18n.text('support.category.$c')),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setModalState(() => category = val);
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: bookingCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: '${i18n.text('booking.reference')} (${i18n.isArabic ? 'اختياري' : 'optional'})',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: messageCtrl,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: i18n.text('offers.message'),
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: submitting
                            ? null
                            : () async {
                                if (subjectCtrl.text.trim().isEmpty ||
                                    messageCtrl.text.trim().isEmpty) {
                                  return;
                                }
                                setModalState(() => submitting = true);
                                try {
                                  final created = await ref
                                      .read(supportServiceProvider)
                                      .createTicket(
                                        subject: subjectCtrl.text,
                                        category: category,
                                        bookingId: bookingCtrl.text,
                                        message: messageCtrl.text,
                                      );
                                  if (!ctx.mounted) return;
                                  Navigator.of(ctx).pop();
                                  await _loadList();
                                  await _openTicket(created.id);
                                } catch (_) {
                                  setModalState(() => submitting = false);
                                }
                              },
                        child: Text(i18n.text('support.create')),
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

    subjectCtrl.dispose();
    bookingCtrl.dispose();
    messageCtrl.dispose();
  }

  Future<void> _showFileDisputeModal(SupportTicket ticket) async {
    final i18n = ref.read(i18nProvider);
    final amountCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    var submitting = false;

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
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    i18n.text('dispute.file'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    i18n.text('dispute.shareHelp'),
                    style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(labelText: i18n.text('dispute.claimAmount')),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reasonCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(labelText: i18n.text('dispute.reason')),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: submitting
                          ? null
                          : () async {
                              final amount = double.tryParse(amountCtrl.text.trim());
                              if (amount == null ||
                                  amount <= 0 ||
                                  reasonCtrl.text.trim().isEmpty) {
                                return;
                              }
                              setModalState(() => submitting = true);
                              try {
                                await ref.read(supportServiceProvider).fileDispute(
                                      ticketId: ticket.id,
                                      amount: amount,
                                      reason: reasonCtrl.text,
                                    );
                                if (!ctx.mounted) return;
                                Navigator.of(ctx).pop();
                                await _openTicket(ticket.id);
                              } catch (_) {
                                setModalState(() => submitting = false);
                              }
                            },
                      child: Text(i18n.text('dispute.file')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    amountCtrl.dispose();
    reasonCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final inDetail = _selectedTicket != null || _loadingDetail;

    return Directionality(
      textDirection: i18n.direction,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: AppBar(
          leading: IconButton(
            onPressed: () {
              if (inDetail) {
                setState(() => _selectedTicket = null);
                return;
              }
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/account');
              }
            },
            icon: const AppIcon(AppIconName.back, size: 22, matchTextDirection: true),
          ),
          title: Text(
            inDetail
                ? (_selectedTicket?.subject ?? i18n.text('support.title'))
                : i18n.text('support.title'),
          ),
          actions: [
            if (!inDetail)
              TextButton(
                onPressed: () => context.push('/support/disputes'),
                child: Text(i18n.text('dispute.incoming')),
              ),
          ],
        ),
        floatingActionButton: inDetail
            ? null
            : FloatingActionButton.extended(
                backgroundColor: AppColors.blue,
                foregroundColor: AppColors.surface,
                onPressed: () => _showCreateTicketModal(),
                icon: const Icon(Icons.add_rounded),
                label: Text(i18n.text('support.open')),
              ),
        body: inDetail ? _buildDetail(i18n) : _buildList(i18n),
      ),
    );
  }

  Widget _buildList(I18nState i18n) {
    return RefreshIndicator(
      color: AppColors.blue,
      onRefresh: _loadList,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
        children: [
          Wrap(
            spacing: 8,
            children: [
              ('', i18n.text('support.all')),
              ('Open', i18n.text('support.status.Open')),
              ('Resolved', i18n.text('support.status.Resolved')),
            ].map((entry) {
              return ChoiceChip(
                selected: _statusFilter == entry.$1,
                label: Text(entry.$2),
                selectedColor: AppColors.verifiedBg,
                onSelected: (_) {
                  if (_statusFilter != entry.$1) {
                    setState(() => _statusFilter = entry.$1);
                    _loadList();
                  }
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          if (_loadingList)
            const SkeletonLoader(variant: SkeletonVariant.rows, count: 4)
          else if (_error != null)
            ErrorStateView(
              message: i18n.text('support.loadError'),
              error: _error,
              onRetry: _loadList,
            )
          else if (_tickets.isEmpty)
            EmptyStateView(
              title: i18n.text('support.empty'),
              icon: AppIconName.messages,
            )
          else
            ..._tickets.map(
              (t) => InkWell(
                onTap: () => _openTicket(t.id),
                borderRadius: AppRadius.cardRadius,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(14),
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
                              t.subject,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          StatusBadge(
                            label: i18n.text('support.status.${t.status}'),
                            tone: StatusBadge.toneForStatus(t.status),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        i18n.text('support.category.${t.category}'),
                        style: const TextStyle(fontSize: 13, color: AppColors.muted),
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

  Widget _buildDetail(I18nState i18n) {
    if (_loadingDetail || _selectedTicket == null) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: SkeletonLoader(variant: SkeletonVariant.rows, count: 4),
      );
    }
    final ticket = _selectedTicket!;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              // Ticket Metadata & Dispute Summary
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: AppRadius.cardRadius,
                  border: Border.all(color: AppColors.lineCard),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        StatusBadge(
                          label: i18n.text('support.status.${ticket.status}'),
                          tone: StatusBadge.toneForStatus(ticket.status),
                        ),
                        StatusBadge(
                          label: i18n.text('support.category.${ticket.category}'),
                          tone: StatusTone.neutral,
                        ),
                      ],
                    ),
                    if (ticket.dispute != null) ...[
                      const Divider(height: 18),
                      Text(
                        '${i18n.text('dispute.title')}: ${CairoTime.formatEgp(ticket.dispute!.claimedAmount, i18n)}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        ticket.dispute!.reason,
                        style: const TextStyle(fontSize: 13.5, color: AppColors.ink),
                      ),
                      if (ticket.dispute!.awardedAmount != null) ...[
                        const SizedBox(height: 6),
                        StatusBadge(
                          label:
                              '${i18n.text('dispute.result')}: ${CairoTime.formatEgp(ticket.dispute!.awardedAmount!, i18n)}',
                          tone: StatusTone.confirmed,
                        ),
                      ] else ...[
                        const SizedBox(height: 6),
                        StatusBadge(
                          label: i18n.text('dispute.pending'),
                          tone: StatusTone.pending,
                        ),
                      ],
                    ] else if (ticket.bookingId != null &&
                        ticket.bookingId!.isNotEmpty &&
                        ticket.status == 'Open') ...[
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => _showFileDisputeModal(ticket),
                        child: Text(i18n.text('dispute.file')),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Attachments Section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    i18n.text('support.attachments'),
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  if (ticket.status == 'Open')
                    TextButton.icon(
                      onPressed: _busy ? null : _uploadAttachment,
                      icon: const Icon(Icons.attach_file_rounded, size: 17),
                      label: Text(i18n.text('support.upload')),
                    ),
                ],
              ),
              if (_attachments.isNotEmpty)
                ..._attachments.map(
                  (att) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.insert_drive_file_outlined, color: AppColors.blue),
                      title: Text(att.fileName, overflow: TextOverflow.ellipsis),
                      trailing: TextButton(
                        onPressed: _busy ? null : () => _downloadAttachment(att),
                        child: Text(i18n.text('support.download')),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 12),

              Text(
                i18n.text('support.conversation'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 8),
              ..._messages.map((msg) {
                final isEvent = msg.kind.isNotEmpty && msg.kind != 'Message';
                if (isEvent) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Center(
                      child: StatusBadge(
                        label: i18n.text('support.event.${msg.kind}'),
                        tone: StatusTone.neutral,
                      ),
                    ),
                  );
                }
                return Align(
                  alignment: msg.mine
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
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
                          '${msg.staff ? i18n.text('support.team') : i18n.text('support.requester')} · ${CairoTime.formatDateTime(msg.sentAt, i18n.language)}',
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
        if (ticket.status == 'Open')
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
                      controller: _replyCtrl,
                      enabled: !_busy,
                      decoration: InputDecoration(
                        hintText: i18n.text('offers.message'),
                      ),
                      onSubmitted: (_) => _sendReply(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: _busy ? null : _sendReply,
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
