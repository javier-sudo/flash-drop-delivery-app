const maxProductPriceClp = 10000000;

/// A dot is only a thousands separator, never a decimal separator.
int? parseProductPriceClp(String input) {
  final text = input.trim();
  if (!RegExp(r'^(?:[0-9]+|[1-9][0-9]{0,2}(?:\.[0-9]{3})+)$').hasMatch(text)) {
    return null;
  }
  final value = int.tryParse(text.replaceAll('.', ''));
  return value != null && value > 0 && value <= maxProductPriceClp
      ? value
      : null;
}

String productPriceEditorText(Object? value) {
  if (value == null) return '';
  final number = value is num ? value : num.tryParse(value.toString());
  if (number != null &&
      number.isFinite &&
      number == number.truncateToDouble()) {
    return number.toInt().toString();
  }
  // Preserve invalid legacy fractions so editing cannot silently round a price.
  return value.toString().replaceAll('.', ',');
}
