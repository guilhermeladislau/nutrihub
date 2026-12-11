/// Formata inteiros com separador de milhar brasileiro (`2150` -> `2.150`).
String formatThousandsPtBr(int value) {
  final negative = value < 0;
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final remaining = digits.length - i;
    buffer.write(digits[i]);
    if (remaining > 1 && remaining % 3 == 1) {
      buffer.write('.');
    }
  }
  return negative ? '-$buffer' : buffer.toString();
}

/// Formata decimais com virgula brasileira (`1.6` -> `1,6`).
String formatDecimalPtBr(double value, {int fractionDigits = 1}) {
  return value.toStringAsFixed(fractionDigits).replaceAll('.', ',');
}

/// Converte texto digitado em pt-BR (`72,5` ou `72.5`) para `double`.
double? parseDecimalPtBr(String raw) {
  final cleaned = raw.trim().replaceAll(' ', '').replaceAll(',', '.');
  if (cleaned.isEmpty) {
    return null;
  }
  return double.tryParse(cleaned);
}

/// Decimal compacto pt-BR sem zeros a direita (`1.550` -> `1,55`; `1.2` -> `1,2`).
String formatCompactDecimalPtBr(double value, {int maxFractionDigits = 3}) {
  final fixed = value
      .toStringAsFixed(maxFractionDigits)
      .replaceFirst(RegExp(r'\.?0+$'), '');
  return fixed.replaceAll('.', ',');
}
