import 'package:flutter_test/flutter_test.dart';
import 'package:daftar/core/l10n.dart';

void main() {
  test('tr returns Arabic by default and English in en mode', () {
    L10n.lang = AppLang.ar;
    expect(L10n.tr('nav_home'), 'الرئيسية');
    L10n.lang = AppLang.en;
    expect(L10n.tr('nav_home'), 'Home');
  });

  test('trv translates stored values and passes user names through', () {
    L10n.lang = AppLang.en;
    expect(L10n.trv('نقدي'), 'Cash');
    expect(L10n.trv('فاتورة بيع #12'), 'Sales invoice #12');
    expect(L10n.trv('فاتورة بيع #12 (ملغاة)'), 'Sales invoice #12 (cancelled)');
    expect(L10n.trv('بقالة أحمد'), 'بقالة أحمد');
    L10n.lang = AppLang.ar;
    expect(L10n.trv('نقدي'), 'نقدي');
  });

  test('trError translates exact, prefix and {name} messages', () {
    L10n.lang = AppLang.en;
    expect(L10n.trError('اكتب اسم المنتج'), 'Enter a product name');
    expect(L10n.trError('الكمية المتوفرة من "سمسم" غير كافية'), 'Insufficient quantity of "سمسم" available');
    L10n.lang = AppLang.ar;
    expect(L10n.trError('اكتب اسم المنتج'), 'اكتب اسم المنتج');
  });

  test('invoiceStatusLabel and payStatus bilingual', () {
    L10n.lang = AppLang.ar;
    expect(L10n.invoiceStatusLabel(cancelled: false, payStatus: 'partial'), 'مدفوعة جزئياً');
    L10n.lang = AppLang.en;
    expect(L10n.invoiceStatusLabel(cancelled: false, payStatus: 'partial'), 'Partially paid');
    expect(L10n.invoiceStatusLabel(cancelled: true, payStatus: 'cancelled'), 'Cancelled');
  });
}
