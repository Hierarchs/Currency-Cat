import 'dart:math';

import 'package:conversion_cat/logic/calculator.dart';
import 'package:conversion_cat/logic/numbers.dart';
import 'package:flutter_test/flutter_test.dart';

/// Presses keys one by one. `b` is the bracket key, `<` is delete.
String press(String keys) => keys
    .split('')
    .map(
      (k) => const {'b': '( )', '<': '⌫', '-': '−', '*': '×', '/': '÷'}[k] ?? k,
    )
    .fold('', pressKey);

String? answer(String keys) {
  final v = calculate(press(keys));
  return v == null ? null : calcText(v);
}

void main() {
  test('works things out in the right order', () {
    expect(answer('2+3*4'), '14');
    expect(answer('b2+3b*4'), '20');
    expect(answer('20-5-5'), '10');
    expect(answer('100/4/5'), '5');
    expect(answer('5*-3'), '−15');
    expect(answer('-5+2'), '−3');
    expect(answer('2b3+4b'), '14'); // 2(3+4)
  });

  test('percent works like a phone calculator', () {
    expect(answer('200+10%'), '220');
    expect(answer('80-25%'), '60');
    expect(answer('200*10%'), '20');
    expect(answer('50%'), '0.5');
    expect(answer('200+10%*5'), '200.5');
  });

  test('shows tidy decimals', () {
    expect(answer('.1+.2'), '0.3');
    expect(answer('1.1*3'), '3.3');
    expect(answer('10/3'), '3.3333333333');
    expect(answer('1234567.1+0'), '1234567.1');
    expect(answer('99999999.99+.01'), '100000000');
    expect(answer('5-5'), '0');
    expect(answer('100'), '100');
    expect(answer('5.'), '5');
  });

  test('gives a live answer for unfinished sums', () {
    expect(answer('5+'), '5');
    expect(answer('b2*3'), '6');
    expect(answer('5*b'), '5');
    expect(answer('5*-'), '5');
    expect(answer(''), null);
    expect(answer('-'), null);
    expect(answer('5/0'), null);
    expect(answer('9999999999*9999999999'), null);
  });

  test('keys that make no sense are ignored or fix the last one', () {
    expect(press('+5'), '5');
    expect(press('5+*3'), '5×3');
    expect(press('5*-+3'), '5×−3');
    expect(press('1.2.3'), '1.23');
    expect(press('007'), '7');
    expect(press('bb5bb'), '((5))');
    expect(press('12<<'), '');
    expect(press('12C'), '');
    expect(press('5%2'), '5%×2');
  });

  test('any run of keys can be shown without crashing', () {
    const keys = [
      '0', '1', '5', '9', '.', '+', '−', '×', '÷', '%', '( )', '⌫', //
    ];
    final random = Random(1);
    for (var run = 0; run < 20000; run++) {
      var e = '';
      for (var i = random.nextInt(25); i >= 0; i--) {
        e = pressKey(e, keys[random.nextInt(keys.length)]);
      }
      prettyExpression(e);
      final v = calculate(e);
      if (v == null || v < 0) continue;
      // What the calculator shows, a converter reads back the same.
      expect(
        parseAmount(calcText(v)),
        closeTo(v, max(1e-9, v * 1e-13)),
        reason: e,
      );
    }
  });

  test('adds thousands separators for display', () {
    expect(prettyExpression('1234567.8901+−5'), '1,234,567.8901 + −5');
    expect(prettyExpression('(1000×2)'), '(1,000 × 2)');
  });
}
