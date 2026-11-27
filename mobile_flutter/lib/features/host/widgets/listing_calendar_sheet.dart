import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/listing_models.dart';
import '../../../data/services/host_service.dart';
import '../../../shared/widgets/cairo_date_picker.dart';

/// Matches `src/app/listings/listing-calendar/listing-calendar.ts` & `.html`:
/// - Read availability (`GET /host/listings/:id/calendar?from=&to=`)
/// - Block / Unblock dates (`PUT/DELETE /calendar/blocks`)
/// - Add / Remove custom nightly rates (`PUT/DELETE /calendar/rates`)
Future<void> showListingCalendarSheet(
  BuildContext context, {
  required String listingId,
  required String listingName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTopRadius),
    builder: (_) => _ListingCalendarSheet(
      listingId: listingId,
      listingName: listingName,
    ),
  );
}

class _ListingCalendarSheet extends ConsumerStatefulWidget {
  const _ListingCalendarSheet({
    required this.listingId,
    required this.listingName,
  });

  final String listingId;
  final String listingName;

  @override
  ConsumerState<_ListingCalendarSheet> createState() =>
      _ListingCalendarSheetState();
}

class _ListingCalendarSheetState extends ConsumerState<_ListingCalendarSheet> {
  final _rateCtrl = TextEditingController();

  String _start = CairoTime.todayIso();
  String _end = CairoTime.addDaysIso(CairoTime.todayIso(), 7);
  ListingCalendarData? _calendar;
  bool _busy = false;
  String _errorKey = '';

  @override
  void dispose() {
    _rateCtrl.dispose();
    super.dispose();
  }

  Future<void> _runAction(String action) async {
    if (_busy) return;
    if (_start.isEmpty || _end.isEmpty || _end.compareTo(_start) < 0) {
      setState(() => _errorKey = 'calendar.error');
      return;
    }

    double? rate;
    if (action == 'rate') {
      rate = double.tryParse(_rateCtrl.text.trim());
      if (rate == null || rate < 1 || rate > 1000000) {
        setState(() => _errorKey = 'calendar.error');
        return;
      }
    }

    setState(() {
      _busy = true;
      _errorKey = '';
    });

    try {
      final host = ref.read(hostServiceProvider);
      final ListingCalendarData data;
      switch (action) {
        case 'block':
          data = await host.blockDates(
            listingId: widget.listingId,
            from: _start,
            to: _end,
          );
        case 'unblock':
          data = await host.unblockDates(
            listingId: widget.listingId,
            from: _start,
            to: _end,
          );
        case 'rate':
          data = await host.setCustomRate(
            listingId: widget.listingId,
            from: _start,
            to: _end,
            rate: rate!,
          );
        case 'removeRate':
          data = await host.removeCustomRate(
            listingId: widget.listingId,
            from: _start,
            to: _end,
          );
        default:
          data = await host.getCalendar(
            listingId: widget.listingId,
            from: _start,
            to: _end,
          );
      }
      if (!mounted) return;
      setState(() {
        _calendar = data;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorKey = 'calendar.error';
        _busy = false;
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
          padding: EdgeInsets.fromLTRB(
            18,
            12,
            18,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: AppColors.line,
                      borderRadius: AppRadius.pillRadius,
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            i18n.text('calendar.title'),
                            style: const TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          Text(
                            widget.listingName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const AppIcon(AppIconName.close, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: CairoDatePickerField(
                        label: i18n.text('calendar.start'),
                        value: _start,
                        required: true,
                        enabled: !_busy,
                        onChanged: (val) {
                          if (val == null) return;
                          setState(() {
                            _start = val;
                            if (_end.compareTo(_start) < 0) _end = _start;
                            _calendar = null;
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: CairoDatePickerField(
                        label: i18n.text('calendar.end'),
                        value: _end,
                        minIso: _start,
                        required: true,
                        enabled: !_busy,
                        onChanged: (val) {
                          if (val == null) return;
                          setState(() {
                            _end = val;
                            _calendar = null;
                          });
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                TextField(
                  controller: _rateCtrl,
                  enabled: !_busy,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: i18n.text('calendar.rate'),
                    suffixText: 'EGP',
                  ),
                ),
                const SizedBox(height: 14),

                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton(
                      onPressed: _busy ? null : () => _runAction('read'),
                      child: Text(i18n.text('calendar.read')),
                    ),
                    OutlinedButton(
                      onPressed: _busy ? null : () => _runAction('block'),
                      child: Text(i18n.text('calendar.block')),
                    ),
                    OutlinedButton(
                      onPressed: _busy ? null : () => _runAction('unblock'),
                      child: Text(i18n.text('calendar.unblock')),
                    ),
                    OutlinedButton(
                      onPressed: _busy ? null : () => _runAction('rate'),
                      child: Text(i18n.text('calendar.addRate')),
                    ),
                    OutlinedButton(
                      onPressed: _busy ? null : () => _runAction('removeRate'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.errorText,
                        side: const BorderSide(color: AppColors.errorBorder),
                      ),
                      child: Text(i18n.text('calendar.removeRate')),
                    ),
                  ],
                ),

                if (_errorKey.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    i18n.text(_errorKey),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.errorText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],

                if (_calendar != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.canvas,
                      borderRadius: AppRadius.buttonRadius,
                      border: Border.all(color: AppColors.lineCard),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${i18n.text('calendar.unavailable')}: ${_calendar!.unavailable.length}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        if (_calendar!.unavailable.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            _calendar!.unavailable.join(', '),
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                        const Divider(height: 18),
                        Text(
                          '${i18n.text('calendar.overrides')}: ${_calendar!.rates.length}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ..._calendar!.rates.map(
                          (r) => Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              '${r.date} · ${CairoTime.formatEgp(r.rate, i18n, decimalDigits: 2)}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.navy,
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
    );
  }
}
