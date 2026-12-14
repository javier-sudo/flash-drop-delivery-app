import 'package:flutter_test/flutter_test.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/product_price.dart';

void main() {
  for (final entry in {
    '6800': 6800,
    '6.800': 6800,
    '10.000.000': 10000000,
    '10000000': 10000000,
    ' 1 ': 1,
  }.entries) {
    test(
      'precio entero ${entry.key}',
      () => expect(parseProductPriceClp(entry.key), entry.value),
    );
  }
  for (final value in [
    '',
    '0',
    '-1',
    '6,800',
    '1500,50',
    '1500.50',
    '6.80',
    '1.0000',
    '1..000',
    '01.000',
    '1e3',
    'NaN',
    'Infinity',
    '10000001',
    '99999999999999999999999999999999999',
  ]) {
    test(
      'precio invalido $value',
      () => expect(parseProductPriceClp(value), isNull),
    );
  }
  test('editar numero JSON integral no agrega decimales', () {
    expect(productPriceEditorText(1500.0), '1500');
    expect(productPriceEditorText('1500.00'), '1500');
    expect(productPriceEditorText(null), '');
  });
  test('fraccion heredada no se convierte en miles ni se redondea', () {
    for (final value in [6.8, 1.234, 1500.5]) {
      expect(parseProductPriceClp(productPriceEditorText(value)), isNull);
    }
  });
}
