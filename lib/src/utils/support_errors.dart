import 'package:proyecto_app_delivery_gessof/src/models/api_failure.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/app_alert.dart';

enum SupportOperation { read, create, reply }

String supportErrorMessage(
  Object error, {
  SupportOperation operation = SupportOperation.read,
}) {
  if (error is ApiFailure) {
    final response = error.response;
    final message = response.message?.trim();
    if (response.statusCode == 400 && message != null && message.isNotEmpty) {
      return message;
    }
    if (response.statusCode == 404) {
      return 'El reporte o el pedido no existe o no pertenece a tu cuenta.';
    }
    if (response.statusCode == 409) {
      return message?.isNotEmpty == true
          ? message!
          : operation == SupportOperation.create
          ? 'Ya tienes un reporte activo por el mismo motivo y pedido. Revisa Mis reportes.'
          : 'El reporte cambió o ya no admite respuestas. Actualiza para revisar su estado.';
    }
    if (response.statusCode == 429) {
      return switch (operation) {
        SupportOperation.create =>
          'Alcanzaste el límite de 5 reportes por hora. Espera antes de volver a enviar.',
        SupportOperation.reply =>
          'Alcanzaste el límite de 20 mensajes por hora. Espera antes de volver a enviar.',
        SupportOperation.read =>
          'Demasiadas consultas. Espera antes de actualizar nuevamente.',
      };
    }
  }
  return AppAlert.fromError(error).text;
}
