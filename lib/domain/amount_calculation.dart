import 'receipt.dart';

final amountOperator = RegExp(r'[+−×÷]');

String appendAmountKey(String input, String key, String code) {
  final start = input.lastIndexOf(amountOperator) + 1;
  final operand = input.substring(start);
  if (amountOperator.hasMatch(key)) {
    if (input.isEmpty) return input;
    if (operand.isEmpty) return input.substring(0, start - 1) + key;
    if (parseAmount(operand, code) == null) return input;
    return input + key;
  }
  if (key == '.' && precision(code) == 0) return input;
  final prefix = operand == '0' ? '' : operand;
  final next = prefix.isEmpty && key == '.' ? '0.' : prefix + key;
  if (parseAmount(next, code) == null) return input;
  return input.substring(0, start) + next;
}

// Keep each product/quotient and the running sum as exact fractions. Round
// once, in minor units, after applying multiplication and division first.
int calculateAmount(String expression, String code) {
  final scale = BigInt.from(10).pow(precision(code));
  var sum = BigInt.zero;
  var sumDivisor = BigInt.one;
  var term = BigInt.zero;
  var divisor = BigInt.one;
  var operation = '+';
  var start = 0;
  while (true) {
    final end = expression.indexOf(amountOperator, start);
    final text = expression.substring(start, end == -1 ? null : end);
    final units = parseAmount(text, code);
    if (units == null) throw FormatException('请核对 $code 金额和小数位');
    final value = BigInt.from(units);
    switch (operation) {
      case '+' || '−':
        sum = sum * divisor + term * sumDivisor;
        sumDivisor *= divisor;
        term = operation == '+' ? value : -value;
        divisor = BigInt.one;
      case '×':
        term *= value;
        divisor *= scale;
      case '÷':
        if (value == BigInt.zero) throw const FormatException('除数不能为 0');
        term *= scale;
        divisor *= value;
    }
    if (end == -1) break;
    operation = expression[end];
    start = end + 1;
  }
  final numerator = sum * divisor + term * sumDivisor;
  final denominator = sumDivisor * divisor;
  final rounded = (numerator + denominator ~/ BigInt.two) ~/ denominator;
  if (rounded <= BigInt.zero) throw const FormatException('记账金额需大于 0');
  if (rounded >= BigInt.from(1000000000000) * scale) {
    throw const FormatException('计算结果超过 12 位整数');
  }
  return rounded.toInt();
}
