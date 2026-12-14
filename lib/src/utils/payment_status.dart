String? refundMessage(Object? status) => switch (status) {
  'PENDIENTE' =>
    'Devolución pendiente. Todavía no se ha confirmado su realización.',
  'HECHO' => 'Devolución registrada como realizada por el servidor.',
  'FALLIDO' =>
    'No se pudo completar la devolución. Contacta a soporte con el número de pedido.',
  _ => null,
};

String? cancellationExplanation(Object? reason) => switch (reason) {
  'NO_STORE_RESPONSE' => 'El comercio no aceptó el pedido dentro del plazo.',
  'PAGO_VENCIDO' => 'El plazo para pagar este pedido terminó.',
  'SIN_STOCK' => 'El comercio no tiene stock disponible.',
  'LOCAL_CERRADO' => 'El comercio está cerrado.',
  'ALTA_DEMANDA' => 'El comercio no pudo atender por alta demanda.',
  'FUERA_COBERTURA' => 'La dirección está fuera de la cobertura del comercio.',
  'ANULADO_TRAS_RETIRO' => 'El pedido fue anulado después del retiro.',
  _ => null,
};
