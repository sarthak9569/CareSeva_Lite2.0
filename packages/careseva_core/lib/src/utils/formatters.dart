import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class CareSevaFormatters {
  const CareSevaFormatters._();

  static String tokenNumber(int number) {
    if (number <= 0) return '—';
    return '#${number.toString().padLeft(2, '0')}';
  }

  static String estimatedWait(int minutes) {
    if (minutes <= 0) return 'Up next';
    if (minutes < 60) return '~$minutes min';
    final hours = minutes ~/ 60;
    final mins = minutes % 60;
    if (mins == 0) return '~${hours}h';
    return '~${hours}h ${mins}m';
  }

  /// Formats PostgreSQL `HH:mm:ss` time string into readable 12-hour format.
  static String sqlTimeToReadable(String sqlTime) {
    final parts = sqlTime.split(':');
    if (parts.length < 2) return sqlTime;
    final hour = int.tryParse(parts[0]) ?? 9;
    final minute = int.tryParse(parts[1]) ?? 0;
    final dt = DateTime(2026, 1, 1, hour, minute);
    return DateFormat('hh:mm a').format(dt);
  }

  static String timeOfDayToSql(TimeOfDay tod) {
    final h = tod.hour.toString().padLeft(2, '0');
    final m = tod.minute.toString().padLeft(2, '0');
    return '$h:$m:00';
  }

  static TimeOfDay sqlToTimeOfDay(String sqlTime) {
    final parts = sqlTime.split(':');
    final hour = int.tryParse(parts.isNotEmpty ? parts[0] : '9') ?? 9;
    final minute = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
    return TimeOfDay(hour: hour, minute: minute);
  }

  static String workingDaysSummary(List<String> days) {
    const order = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
    const labels = {
      'mon': 'Mon',
      'tue': 'Tue',
      'wed': 'Wed',
      'thu': 'Thu',
      'fri': 'Fri',
      'sat': 'Sat',
      'sun': 'Sun',
    };
    final sorted = days.map((e) => e.toLowerCase()).toSet().toList()
      ..sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
    if (sorted.length == 7) return 'All days';
    if (sorted.length == 6 && !sorted.contains('sun')) return 'Mon – Sat';
    if (sorted.length == 5 &&
        !sorted.contains('sat') &&
        !sorted.contains('sun')) {
      return 'Mon – Fri';
    }
    return sorted.map((d) => labels[d] ?? d).join(', ');
  }

  static String timeOnly(DateTime? dt) {
    if (dt == null) return '—';
    return DateFormat('hh:mm a').format(dt.toLocal());
  }

  static String dateReadable(String isoDate) {
    final dt = DateTime.tryParse(isoDate);
    if (dt == null) return isoDate;
    return DateFormat('dd MMM yyyy').format(dt);
  }

  static String dateShort(DateTime dt) =>
      DateFormat('dd MMM').format(dt.toLocal());

  /// Normalizes Indian mobile input to E.164 format (`+91XXXXXXXXXX`).
  static String normalizeIndianMobile(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10) return '+91$digits';
    if (digits.length == 12 && digits.startsWith('91')) return '+$digits';
    if (raw.trim().startsWith('+') && digits.length >= 10) return '+$digits';
    return raw.trim();
  }

  static String maskMobile(String mobile) {
    final digits = mobile.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 4) return mobile;
    final tail = digits.substring(digits.length - 4);
    return '+91 ••••••$tail';
  }
}
