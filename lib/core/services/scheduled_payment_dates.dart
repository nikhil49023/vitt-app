/// Calendar rules for date-only payment schedules.
class ScheduledPaymentDates {
  static DateTime? parse(String value) {
    final parsed = DateTime.tryParse(value);
    if (parsed == null || value.length < 10) return null;
    final date = DateTime(parsed.year, parsed.month, parsed.day);
    if (date.toIso8601String().substring(0, 10) != value.substring(0, 10)) {
      return null;
    }
    return date;
  }

  static bool isOverdue(String dueDate, DateTime now) {
    final due = parse(dueDate);
    return due != null && due.isBefore(DateTime(now.year, now.month, now.day));
  }

  static bool isUpcoming(String dueDate, DateTime now) {
    final due = parse(dueDate);
    return due != null && !due.isBefore(DateTime(now.year, now.month, now.day));
  }

  static int? daysUntil(String dueDate, DateTime now) {
    final due = parse(dueDate);
    if (due == null) return null;
    // UTC calendar midnights avoid a daylight-saving day having 23/25 hours.
    return DateTime.utc(
      due.year,
      due.month,
      due.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  }

  /// The anchor remains unchanged when a short month clamps the due day.
  /// A one-off payment has no next due date.
  static DateTime? next(DateTime current, String frequency, DateTime anchor) {
    switch (frequency.toLowerCase()) {
      case 'once':
        return null;
      case 'daily':
        return DateTime(current.year, current.month, current.day + 1);
      case 'weekly':
        return DateTime(current.year, current.month, current.day + 7);
      case 'biweekly':
        return DateTime(current.year, current.month, current.day + 14);
      case 'monthly':
        return _clamp(current.year, current.month + 1, anchor.day);
      case 'quarterly':
        return _clamp(current.year, current.month + 3, anchor.day);
      case 'yearly':
        return _clamp(current.year + 1, anchor.month, anchor.day);
      default:
        throw ArgumentError('Unsupported payment frequency.');
    }
  }

  static DateTime _clamp(int year, int month, int day) {
    final first = DateTime(year, month);
    final lastDay = DateTime(first.year, first.month + 1, 0).day;
    return DateTime(first.year, first.month, day > lastDay ? lastDay : day);
  }
}
