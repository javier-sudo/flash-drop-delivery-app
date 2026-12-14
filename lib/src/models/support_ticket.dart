class SupportCategory {
  const SupportCategory(
    this.code,
    this.label,
    this.roles, {
    this.requiresOrder = true,
  });
  final String code;
  final String label;
  final Set<String> roles;
  final bool requiresOrder;

  static const all = [
    SupportCategory('DEMORA', 'Demora del pedido', {'CLIENTE', 'RESTAURANTE'}),
    SupportCategory('PEDIDO_NO_LLEGA', 'Mi pedido no llega', {'CLIENTE'}),
    SupportCategory('PEDIDO_INCORRECTO', 'Pedido incorrecto', {'CLIENTE'}),
    SupportCategory('COBRO', 'Problema con un cobro', {'CLIENTE'}),
    SupportCategory('PIN_NO_FUNCIONA', 'El código no funciona', {'REPARTIDOR'}),
    SupportCategory('CLIENTE_AUSENTE', 'Cliente ausente', {'REPARTIDOR'}),
    SupportCategory('LOCAL_NO_ENTREGA', 'El local no entrega el pedido', {
      'REPARTIDOR',
    }),
    SupportCategory('SIN_REPARTIDOR', 'Pedido sin repartidor', {'RESTAURANTE'}),
    SupportCategory('ACCESO_CUENTA', 'Acceso a mi cuenta', {
      'CLIENTE',
      'REPARTIDOR',
      'RESTAURANTE',
    }, requiresOrder: false),
    SupportCategory('SEGURIDAD', 'Seguridad', {
      'CLIENTE',
      'REPARTIDOR',
      'RESTAURANTE',
    }, requiresOrder: false),
    SupportCategory('OTRO', 'Otro motivo', {
      'CLIENTE',
      'REPARTIDOR',
      'RESTAURANTE',
    }, requiresOrder: false),
  ];

  static List<SupportCategory> forRole(String role) =>
      all.where((category) => category.roles.contains(role)).toList();

  static String labelFor(Object? code) {
    for (final category in all) {
      if (category.code == code) return category.label;
    }
    return 'Consulta de soporte';
  }
}

String supportDateLabel(Object? value) {
  final date = DateTime.tryParse('${value ?? ''}')?.toLocal();
  if (date == null) return 'Fecha no disponible';
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(date.day)}/${two(date.month)}/${date.year} ${two(date.hour)}:${two(date.minute)}';
}

/// The API accepts both public order numbers and canonical UUIDs.
String? supportOrderReference(Object? value) {
  final raw = '${value ?? ''}'.trim();
  final digits = raw.replaceFirst(RegExp(r'^FD-', caseSensitive: false), '');
  final number = RegExp(r'^[0-9]+$').hasMatch(digits)
      ? int.tryParse(digits)
      : null;
  if (number != null && number > 0) return '$number';
  if (RegExp(
    r'^[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$',
  ).hasMatch(raw)) {
    return raw.toLowerCase();
  }
  return null;
}

String supportStatusLabel(Object? status) => switch (status) {
  'ABIERTO' => 'Abierto',
  'EN_ATENCION' => 'En atención',
  'ESPERANDO_USUARIO' => 'Esperando tu respuesta',
  'RESUELTO' => 'Resuelto',
  'CERRADO' => 'Cerrado',
  _ => 'Estado no disponible',
};

String? validateSupportText(String? value, {int minimum = 10}) {
  final text = (value ?? '').trim();
  if (text.length < minimum || text.length > 1000) {
    return 'Escribe entre $minimum y 1000 caracteres.';
  }
  if (RegExp(r'[<>\x00-\x08\x0B-\x1F\x7F-\x9F]').hasMatch(text)) {
    return 'El texto contiene caracteres no permitidos.';
  }
  return null;
}
