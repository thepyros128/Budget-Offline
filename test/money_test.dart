import 'package:budget_mobile/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('saisies acceptées', () {
    expect(parseAmount(''), isNull);
    expect(parseAmount('   '), isNull);
    expect(parseAmount('12000'), 1200000);
    expect(parseAmount('12 000'), 1200000);
    expect(parseAmount('12 000,50'), 1200050);
    expect(parseAmount('99,90'), 9990);
    expect(parseAmount('99.90'), 9990);
    expect(parseAmount('0,5'), 50);
    expect(parseAmount('12,000.00'), 1200000);
    expect(parseAmount('₪ 1 250'), 125000);
    expect(parseAmount('-300'), -30000);
  });

  test('saisies refusées', () {
    for (final bad in ['abc', '12a', '1.2.3', '1,234,5', '12.345', '--5']) {
      expect(() => parseAmount(bad), throwsA(isA<InvalidAmount>()), reason: bad);
    }
  });

  test('additions dans la case', () {
    expect(parseExpression('1200+350'), 155000);
    expect(parseExpression('1 200 + 350,50 - 20'), 153050);
    expect(parseExpression('1200+'), 120000);
    expect(parseExpression('-50+20'), -3000);
    expect(parseExpression(''), isNull);
    for (final bad in ['1200++5', 'abc+1', '1+a']) {
      expect(() => parseExpression(bad), throwsA(isA<InvalidAmount>()), reason: bad);
    }
  });

  test('pas d\'erreur d\'arrondi', () {
    expect(parseAmount('0.1')! + parseAmount('0.2')!, parseAmount('0.3'));
  });

  test('affichage', () {
    expect(formatAmount(1330000), '13,300.00 ₪');
    expect(formatAmount(-30000), '-300.00 ₪');
    expect(formatAmount(null), '0.00 ₪');
    expect(formatAmount(5, symbol: false), '0.05');
    expect(formatPlain(1200050), '12000.50');
    expect(formatPlain(null), '');
  });
}
