import 'package:intl/intl.dart';

String two(int n) => n.toString().padLeft(2, '0');
String hhmm(int minutes) => '${two(minutes ~/ 60)}:${two(minutes % 60)}';
String dateKey(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
DateTime parseKey(String k) {
  final p = k.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

String _loc(String lang) =>
    lang == 'fr' ? 'fr' : Intl.verifiedLocale('ar_DZ', DateFormat.localeExists, onFailure: (_) => 'ar')!;

String fmtDate(DateTime d, String lang, [String pattern = 'EEE d MMM']) => DateFormat(pattern, _loc(lang)).format(d);

String dzd(num v, String lang) =>
    '${NumberFormat.decimalPattern('en').format(v)} ${lang == 'fr' ? 'DA' : 'د.ج'}';

/// Accepts 05/06/07 XX XX XX XX, +213 5.., 00213 5.., Arabic-Indic digits. Returns +213XXXXXXXXX or null.
String? toE164(String input) {
  const ar = '٠١٢٣٤٥٦٧٨٩';
  var s = input.split('').map((c) => ar.contains(c) ? '${ar.indexOf(c)}' : c).join();
  s = s.replaceAll(RegExp(r'[\s\-\.\(\)]'), '');
  if (s.startsWith('+213')) {
    s = s.substring(4);
  } else if (s.startsWith('00213')) {
    s = s.substring(5);
  } else if (s.startsWith('0')) {
    s = s.substring(1);
  }
  return RegExp(r'^[567]\d{8}$').hasMatch(s) ? '+213$s' : null;
}
