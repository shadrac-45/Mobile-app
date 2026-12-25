import 'package:flutter_test/flutter_test.dart';
import 'package:ember_bank/core/formatters/money_formatter.dart';

void main() {
  test('formatPesewas formats GHS integer minor units without floats', () {
    expect(formatPesewas(0), 'GH₵ 0.00');
    expect(formatPesewas(100), 'GH₵ 1.00');
    expect(formatPesewas(482750), 'GH₵ 4,827.50');
    expect(formatPesewas(-15200), '-GH₵ 152.00');
  });

  test('parseCedisToPesewas parses exact integer pesewas', () {
    expect(parseCedisToPesewas('50'), 5000);
    expect(parseCedisToPesewas('125.5'), 12550);
    expect(parseCedisToPesewas('1,200.75'), 120075);
    expect(parseCedisToPesewas('0'), isNull);
    expect(parseCedisToPesewas('abc'), isNull);
    expect(parseCedisToPesewas('12.345'), isNull);
  });
}
