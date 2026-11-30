import 'package:intl/intl.dart';

final _money = NumberFormat('#,##0.##', 'en');
String money(num v) => _money.format(v);

double numOf(Object? v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  if (v is String) return parseNum(v) ?? 0;
  return 0;
}

int intOf(Object? v) {
  if (v == null) return 0;
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim()) ?? (parseNum(v)?.toInt() ?? 0);
  return 0;
}

DateTime? dateOf(Object? v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is String && v.trim().isNotEmpty) {
    return DateTime.tryParse(v.trim());
  }
  return null;
}

String dateStr(Object? v) {
  final d = dateOf(v);
  if (d != null) return DateFormat('yyyy/MM/dd', 'en').format(d);
  if (v is String && v.trim().isNotEmpty) return v.trim().split('T').first.replaceAll('-', '/');
  return '';
}

String dayKey(DateTime d) => DateFormat('yyyy-MM-dd', 'en').format(d);
String monthKey(DateTime d) => DateFormat('yyyy-MM', 'en').format(d);

String timeStr(Object? v) {
  if (v is String && v.trim().isNotEmpty && v.contains(':') && !v.contains('T')) {
    final parts = v.trim().split(':');
    if (parts.length >= 2) return '${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}';
  }
  final d = dateOf(v);
  return d == null ? '--:--' : DateFormat('HH:mm', 'en').format(d);
}

bool sameMonth(DateTime? d, DateTime m) => d != null && d.year == m.year && d.month == m.month;

/// Accepts Arabic-Indic digits and Arabic decimal separators.
double? parseNum(String s) {
  const ar = '٠١٢٣٤٥٦٧٨٩';
  var t = s.trim();
  if (t.isEmpty) return null;
  for (var i = 0; i < 10; i++) {
    t = t.replaceAll(ar[i], '$i');
  }
  // Remove thousand commas only when there is also a dot or multiple digits, otherwise treat single comma as decimal if needed
  t = t.replaceAll('٫', '.').replaceAll(',', '');
  return double.tryParse(t);
}

String arabicDate(DateTime d) {
  const days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
  const months = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];
  return '${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]} ${d.year}';
}
