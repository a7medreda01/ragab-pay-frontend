import 'package:intl/intl.dart';
import '../i18n/i18n_service.dart';

/// Date/Time & Currency helpers anchored to `Africa/Cairo` (UTC+2, with Egyptian DST
/// approximation handled cleanly for calendar date selection and display).
class CairoTime {
  CairoTime._();

  /// Returns current Cairo calendar date in `YYYY-MM-DD` format (matches `cairoToday()`).
  static String todayIso() {
    final nowUtc = DateTime.now().toUtc();
    final offsetHours = _isEgyptDst(nowUtc) ? 3 : 2;
    final cairo = nowUtc.add(Duration(hours: offsetHours));
    return formatIsoDate(cairo);
  }

  /// Next calendar day in `YYYY-MM-DD` format (matches `nextCalendarDay()`).
  static String nextDayIso(String isoDate) {
    final parsed = parseIsoDate(isoDate);
    if (parsed == null) return todayIso();
    return formatIsoDate(parsed.add(const Duration(days: 1)));
  }

  static String formatIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? parseIsoDate(String? value) {
    if (value == null || value.isEmpty) return null;
    final parts = value.split('-');
    if (parts.length != 3) return DateTime.tryParse(value);
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime.utc(y, m, d);
  }

  static String formatShortDate(String? isoDate, AppLanguage language) {
    final parsed = parseIsoDate(isoDate);
    if (parsed == null) return isoDate ?? '';
    return DateFormat('d MMM y', language.intlLocale).format(parsed);
  }

  static String formatDateTime(String? isoTimestamp, AppLanguage language) {
    if (isoTimestamp == null || isoTimestamp.isEmpty) return '';
    final parsed = DateTime.tryParse(isoTimestamp)?.toUtc();
    if (parsed == null) return isoTimestamp;
    final offsetHours = _isEgyptDst(parsed) ? 3 : 2;
    final cairo = parsed.add(Duration(hours: offsetHours));
    return DateFormat('d MMM y, HH:mm', language.intlLocale).format(cairo);
  }

  static String formatEgp(num amount, I18nState i18n, {int decimalDigits = 0}) {
    final formatter = NumberFormat.decimalPatternDigits(
      locale: i18n.language.intlLocale,
      decimalDigits: decimalDigits,
    );
    final formatted = formatter.format(amount);
    final symbol = i18n.text('currency.symbol');
    return i18n.isArabic ? '$formatted $symbol' : '$symbol $formatted';
  }

  /// Egypt DST rule (last Friday of April to last Thursday of October).
  static bool _isEgyptDst(DateTime utc) {
    final year = utc.year;
    final aprilEnd = DateTime.utc(year, 4, 30);
    final lastFridayApril = aprilEnd.subtract(
      Duration(days: (aprilEnd.weekday - DateTime.friday + 7) % 7),
    );
    final octEnd = DateTime.utc(year, 10, 31);
    final lastThursdayOct = octEnd.subtract(
      Duration(days: (octEnd.weekday - DateTime.thursday + 7) % 7),
    );
    return !utc.isBefore(lastFridayApril) && utc.isBefore(lastThursdayOct);
  }
}
