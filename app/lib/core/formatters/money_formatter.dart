/// Pure integer-pesewa money formatter and parser (no floating-point math).
String formatPesewas(int pesewas, {String currency = 'GHS'}) {
  final isNegative = pesewas < 0;
  final abs = pesewas.abs();
  final whole = abs ~/ 100;
  final fraction = (abs % 100).toString().padLeft(2, '0');
  final wholeFormatted = _addThousandsSeparators(whole.toString());
  final symbol = currency == 'GHS' ? 'GH₵' : currency;
  final sign = isNegative ? '-' : '';
  return '$sign$symbol $wholeFormatted.$fraction';
}

/// Parse a user-entered decimal string (e.g. "125.50") into integer pesewas.
/// Returns null if invalid or non-positive.
int? parseCedisToPesewas(String input) {
  final cleaned = input.trim().replaceAll(',', '').replaceAll(' ', '');
  final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(cleaned);
  if (match == null) return null;
  final whole = int.tryParse(match.group(1)!);
  if (whole == null) return null;
  final fracRaw = match.group(2) ?? '';
  final fracPadded = fracRaw.padRight(2, '0');
  final frac = int.tryParse(fracPadded) ?? 0;
  final total = whole * 100 + frac;
  return total > 0 ? total : null;
}

String _addThousandsSeparators(String digits) {
  final buffer = StringBuffer();
  final len = digits.length;
  for (var i = 0; i < len; i++) {
    if (i > 0 && (len - i) % 3 == 0) {
      buffer.write(',');
    }
    buffer.write(digits[i]);
  }
  return buffer.toString();
}
