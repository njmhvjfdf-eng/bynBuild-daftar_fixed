import 'package:intl/intl.dart';
import 'l10n.dart';

class CurrencyDef {
  final String code;
  final String nameAr;
  final String nameEn;
  final String symbol;
  final int decimals;
  const CurrencyDef(this.code, this.nameAr, this.nameEn, this.symbol, this.decimals);

  /// اسم العملة بلغة الواجهة الحالية.
  String get name => L10n.isAr ? nameAr : nameEn;
}

const List<CurrencyDef> kCurrencies = [
  CurrencyDef('SYP', 'الليرة السورية', 'Syrian Pound', 'ل.س', 0),
  CurrencyDef('USD', 'الدولار الأمريكي', 'US Dollar', r'$', 2),
  CurrencyDef('TRY', 'الليرة التركية', 'Turkish Lira', '₺', 2),
];

/// جميع المبالغ تُخزَّن كأعداد صحيحة (المبلغ × 100) لتفادي أخطاء الفاصلة العشرية.
class Fmt {
  static CurrencyDef currency = kCurrencies.first;
  static final NumberFormat _n0 = NumberFormat('#,##0', 'en');
  static final NumberFormat _n2 = NumberFormat('#,##0.00', 'en');

  static String digits(String s) {
    final sb = StringBuffer();
    for (final r in s.runes) {
      if (r >= 0x0660 && r <= 0x0669) {
        sb.writeCharCode(r - 0x0660 + 48);
      } else if (r >= 0x06F0 && r <= 0x06F9) {
        sb.writeCharCode(r - 0x06F0 + 48);
      } else if (r == 0x066B) {
        sb.write('.');
      } else {
        sb.writeCharCode(r);
      }
    }
    return sb.toString();
  }

  static int? parseCents(String input) {
    final s = digits(input.trim()).replaceAll(' ', '').replaceAll(',', '');
    if (s.isEmpty) return null;
    final v = double.tryParse(s);
    if (v == null || v.isNaN || v.isInfinite || v.abs() > 1e12) return null;
    return (v * 100).round();
  }

  static double? parseQty(String input) {
    final s = digits(input.trim()).replaceAll(' ', '').replaceAll(',', '');
    if (s.isEmpty) return null;
    final v = double.tryParse(s);
    if (v == null || v.isNaN || v.isInfinite || v.abs() > 1e9) return null;
    return v;
  }

  static String money(int cents, {bool symbol = true}) {
    final neg = cents < 0;
    final nf = currency.decimals == 0 ? _n0 : _n2;
    final body = nf.format(cents.abs() / 100);
    final sym = symbol ? ' ${currency.symbol}' : '';
    return '${neg ? '\u200E-' : ''}$body$sym';
  }

  /// نص مناسب للتصدير (بدون فواصل آلاف).
  static String plain(int cents) => (cents / 100).toStringAsFixed(currency.decimals == 0 ? 0 : 2);

  /// نص مناسب لحقول الإدخال.
  static String centsText(int c) {
    if (c % 100 == 0) return '${c ~/ 100}';
    var s = (c / 100).toStringAsFixed(2);
    if (s.endsWith('0')) s = s.substring(0, s.length - 1);
    return s;
  }

  static String qty(double q) {
    if (q == q.roundToDouble()) return q.toStringAsFixed(0);
    var s = q.toStringAsFixed(3);
    while (s.endsWith('0')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  static String date(DateTime d) => DateFormat('yyyy-MM-dd', 'en').format(d);

  static String compactCents(double cents) =>
      NumberFormat.compact(locale: 'en').format(cents / 100);
}
