import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/i18n/i18n_service.dart';
import '../../core/icons/app_icons.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/cairo_time.dart';

/// Custom Gregorian modal date picker anchored to `Africa/Cairo` timezone.
/// Mirrors `src/app/core/date-picker/date-picker.ts`:
/// - Week starts on Saturday (`ar`) or Monday (`en`)
/// - Clamps selectable dates cleanly between `minIso` and `maxIso`
/// - Supports clear button when not required
class CairoDatePickerField extends ConsumerWidget {
  const CairoDatePickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.minIso,
    this.maxIso,
    this.required = false,
    this.enabled = true,
    this.placeholder,
    this.disabledDates = const {},
  });

  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String? minIso;
  final String? maxIso;
  final bool required;
  final bool enabled;
  final String? placeholder;
  final Set<String> disabledDates;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final hasValue = value != null && value!.isNotEmpty;
    final displayText = hasValue
        ? CairoTime.formatShortDate(value, i18n.language)
        : (placeholder ?? i18n.text('date.choose'));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label.isNotEmpty) ...[
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 6),
        ],
        InkWell(
          onTap: enabled
              ? () async {
                  final picked = await showCairoDatePickerModal(
                    context: context,
                    i18n: i18n,
                    initialIso: value,
                    minIso: minIso,
                    maxIso: maxIso,
                    allowClear: !required,
                    disabledDates: disabledDates,
                  );
                  if (picked != null) {
                    onChanged(picked.isEmpty ? null : picked);
                  }
                }
              : null,
          borderRadius: AppRadius.buttonRadius,
          child: Container(
            constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: enabled ? AppColors.surface : AppColors.canvas,
              borderRadius: AppRadius.buttonRadius,
              border: Border.all(color: AppColors.line),
            ),
            child: Row(
              children: [
                AppIcon(
                  AppIconName.calendar,
                  size: 18,
                  color: enabled ? AppColors.blue : AppColors.muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    displayText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: hasValue ? FontWeight.w600 : FontWeight.w400,
                      color: hasValue ? AppColors.ink : AppColors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Opens the Gregorian Cairo calendar modal.
/// Returns:
/// - `null` if dismissed without choosing
/// - `''` (empty string) if user tapped Clear
/// - `'YYYY-MM-DD'` when a date is chosen
Future<String?> showCairoDatePickerModal({
  required BuildContext context,
  required I18nState i18n,
  String? initialIso,
  String? minIso,
  String? maxIso,
  bool allowClear = true,
  Set<String> disabledDates = const {},
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTopRadius),
    builder: (ctx) => _CairoCalendarSheet(
      i18n: i18n,
      initialIso: initialIso,
      minIso: minIso,
      maxIso: maxIso,
      allowClear: allowClear,
      disabledDates: disabledDates,
    ),
  );
}

class _CairoCalendarSheet extends StatefulWidget {
  const _CairoCalendarSheet({
    required this.i18n,
    this.initialIso,
    this.minIso,
    this.maxIso,
    required this.allowClear,
    this.disabledDates = const {},
  });

  final I18nState i18n;
  final String? initialIso;
  final String? minIso;
  final String? maxIso;
  final bool allowClear;
  final Set<String> disabledDates;

  @override
  State<_CairoCalendarSheet> createState() => _CairoCalendarSheetState();
}

class _CairoCalendarSheetState extends State<_CairoCalendarSheet> {
  late final String _todayIso;
  late DateTime _visibleMonth; // First day of month in UTC

  @override
  void initState() {
    super.initState();
    _todayIso = CairoTime.todayIso();
    final seedIso = _clamp(
      (widget.initialIso != null && widget.initialIso!.isNotEmpty)
          ? widget.initialIso!
          : _todayIso,
    );
    final seed = CairoTime.parseIsoDate(seedIso) ?? DateTime.now().toUtc();
    _visibleMonth = DateTime.utc(seed.year, seed.month, 1);
  }

  /// Dart `DateTime.weekday`: Mon=1 .. Sat=6, Sun=7.
  /// Matches Angular: Arabic starts Saturday (6), English starts Monday (1).
  int get _weekStartWeekday => widget.i18n.isArabic ? DateTime.saturday : DateTime.monday;

  String _clamp(String iso) {
    var result = iso;
    if (widget.minIso != null && widget.minIso!.isNotEmpty && result.compareTo(widget.minIso!) < 0) {
      result = widget.minIso!;
    }
    if (widget.maxIso != null && widget.maxIso!.isNotEmpty && result.compareTo(widget.maxIso!) > 0) {
      result = widget.maxIso!;
    }
    return result;
  }

  bool _isAllowed(String iso) {
    if (widget.disabledDates.contains(iso)) {
      return false;
    }
    if (widget.minIso != null && widget.minIso!.isNotEmpty && iso.compareTo(widget.minIso!) < 0) {
      return false;
    }
    if (widget.maxIso != null && widget.maxIso!.isNotEmpty && iso.compareTo(widget.maxIso!) > 0) {
      return false;
    }
    return true;
  }

  bool _canShiftMonth(int delta) {
    final target = DateTime.utc(_visibleMonth.year, _visibleMonth.month + delta, 1);
    final targetMonthIso = CairoTime.formatIsoDate(target).substring(0, 7);
    if (widget.minIso != null && widget.minIso!.length >= 7) {
      if (targetMonthIso.compareTo(widget.minIso!.substring(0, 7)) < 0) return false;
    }
    if (widget.maxIso != null && widget.maxIso!.length >= 7) {
      if (targetMonthIso.compareTo(widget.maxIso!.substring(0, 7)) > 0) return false;
    }
    return true;
  }

  void _shiftMonth(int delta) {
    if (!_canShiftMonth(delta)) return;
    setState(() {
      _visibleMonth = DateTime.utc(_visibleMonth.year, _visibleMonth.month + delta, 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.i18n.language.intlLocale;
    final monthTitle = DateFormat('MMMM y', locale).format(_visibleMonth);

    // Reference Monday: 2024-01-01 is Monday (weekday == 1).
    final baseMonday = DateTime.utc(2024, 1, 1);
    final weekdayHeaders = List.generate(7, (index) {
      final offset = (_weekStartWeekday - 1 + index) % 7;
      final day = baseMonday.add(Duration(days: offset));
      return DateFormat('E', locale).format(day);
    });

    final blanks = (_visibleMonth.weekday - _weekStartWeekday + 7) % 7;
    final firstCell = _visibleMonth.subtract(Duration(days: blanks));
    final cells = List.generate(42, (index) => firstCell.add(Duration(days: index)));
    final numberFmt = NumberFormat('#', locale);

    return Directionality(
      textDirection: widget.i18n.direction,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: AppColors.line,
                  borderRadius: AppRadius.pillRadius,
                ),
              ),
              // Month Header
              Row(
                children: [
                  IconButton(
                    tooltip: widget.i18n.text('date.previous'),
                    onPressed: _canShiftMonth(-1) ? () => _shiftMonth(-1) : null,
                    icon: const AppIcon(AppIconName.back, size: 20, matchTextDirection: true),
                  ),
                  Expanded(
                    child: Text(
                      monthTitle,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: widget.i18n.text('date.next'),
                    onPressed: _canShiftMonth(1) ? () => _shiftMonth(1) : null,
                    icon: const AppIcon(AppIconName.forward, size: 20, matchTextDirection: true),
                  ),
                  IconButton(
                    tooltip: widget.i18n.text('date.close'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const AppIcon(AppIconName.close, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Weekday Row
              Row(
                children: weekdayHeaders
                    .map(
                      (label) => Expanded(
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 8),
              // 6x7 Calendar Grid
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: cells.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  childAspectRatio: 1.05,
                ),
                itemBuilder: (_, index) {
                  final date = cells[index];
                  final iso = CairoTime.formatIsoDate(date);
                  final inMonth = date.month == _visibleMonth.month && date.year == _visibleMonth.year;
                  final allowed = _isAllowed(iso);
                  final isSelected = widget.initialIso == iso;
                  final isToday = iso == _todayIso;

                  return InkWell(
                    onTap: allowed ? () => Navigator.of(context).pop(iso) : null,
                    borderRadius: BorderRadius.circular(10),
                    child: AnimatedContainer(
                      duration: AppMotion.fast,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.blue
                            : (isToday ? AppColors.surfaceSubtle : Colors.transparent),
                        borderRadius: BorderRadius.circular(10),
                        border: isToday && !isSelected
                            ? Border.all(color: AppColors.blue.withValues(alpha: 0.45))
                            : null,
                      ),
                      child: Text(
                        numberFmt.format(date.day),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: isSelected || isToday ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected
                              ? AppColors.surface
                              : (!allowed
                                  ? AppColors.line
                                  : (inMonth ? AppColors.ink : AppColors.muted.withValues(alpha: 0.55))),
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (widget.allowClear && widget.initialIso != null && widget.initialIso!.isNotEmpty)
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(''),
                      child: Text(widget.i18n.text('date.clear')),
                    )
                  else
                    const SizedBox.shrink(),
                  if (_isAllowed(_todayIso))
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(_todayIso),
                      child: Text(widget.i18n.isArabic ? 'اليوم' : 'Today'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
