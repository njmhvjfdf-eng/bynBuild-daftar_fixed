import 'package:flutter_test/flutter_test.dart';
import 'package:daftar/core/format.dart';

void main() {
  test('parseCents handles latin and arabic digits', () {
    expect(Fmt.parseCents('12.5'), 1250);
    expect(Fmt.parseCents('١٢٣'), 12300);
    expect(Fmt.parseCents('abc'), isNull);
    expect(Fmt.parseCents(''), isNull);
  });

  test('qty formatting', () {
    expect(Fmt.qty(3), '3');
    expect(Fmt.qty(2.5), '2.5');
    expect(Fmt.parseQty('1.25'), 1.25);
  });

  test('centsText round trip', () {
    expect(Fmt.centsText(1250), '12.5');
    expect(Fmt.centsText(1200), '12');
    expect(Fmt.centsText(1205), '12.05');
  });
}
