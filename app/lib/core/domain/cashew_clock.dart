/// Fixed business-timezone clock (`Asia/Shanghai`, UTC+8, no DST) per `docs/design.md` §4.2.
abstract final class CashewClock {
  static const Duration _shanghaiOffset = Duration(hours: 8);

  /// Optional test-only clock override so date-sensitive tests are deterministic
  /// regardless of wall-clock date/month rollovers.
  static DateTime Function()? debugNowOverride;

  /// Current wall-clock time in `Asia/Shanghai` (represented as UTC fields for timezone safety).
  static DateTime nowShanghai([DateTime? instant]) {
    return (instant ?? debugNowOverride?.call() ?? DateTime.now())
        .toUtc()
        .add(_shanghaiOffset);
  }

  /// Current business date `YYYY-MM-DD` in `Asia/Shanghai`.
  static String todayBizDate([DateTime? instant]) {
    final dt = nowShanghai(instant);
    return '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  /// Current business minute `HH:mm` in `Asia/Shanghai`.
  static String nowBizTime([DateTime? instant]) {
    final dt = nowShanghai(instant);
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  /// Validates that [isoDate] is a real calendar date in `YYYY-MM-DD` format (rejects e.g. `2026-02-31`).
  static bool isValidRealIsoDate(String isoDate) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(isoDate);
    if (m == null) return false;
    final year = int.parse(m.group(1)!);
    final month = int.parse(m.group(2)!);
    final day = int.parse(m.group(3)!);
    if (month < 1 || month > 12 || day < 1) return false;
    final dt = DateTime.utc(year, month, day);
    return dt.year == year && dt.month == month && dt.day == day;
  }
}
