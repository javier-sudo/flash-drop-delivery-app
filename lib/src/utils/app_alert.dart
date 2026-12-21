import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:proyecto_app_delivery_gessof/src/models/api_failure.dart';
import 'package:proyecto_app_delivery_gessof/src/models/response_api.dart';

enum AlertAction {
  load,
  claim,
  pickup,
  deliver,
  release,
  cancelAfterPickup,
  accept,
  ready,
  reject,
  cancel,
  createOrder,
  quote,
  payment,
  product,
  storeSettings,
  profile,
  photo,
  review,
  deleteAccount,
  login,
  register,
}

/// Shared, testable copy. Unknown backend messages are never shown verbatim.
class AppAlert {
  const AppAlert(this.title, this.message, {this.refresh = false});
  final String title;
  final String message;
  final bool refresh;
  String get text => '$title. $message';

  static AppAlert fromError(
    Object error, {
    AlertAction action = AlertAction.load,
  }) {
    if (error is ApiFailure) {
      return fromResponse(error.response, action: action);
    }
    if (error is TimeoutException) {
      return _unconfirmed('La respuesta tardó demasiado', action);
    }
    if (error is http.ClientException) {
      return _unconfirmed('Sin conexión', action);
    }
    return _unconfirmed('No se pudo confirmar la operación', action);
  }

  static AppAlert _unconfirmed(
    String title,
    AlertAction action,
  ) => AppAlert(title, switch (action) {
    AlertAction.createOrder =>
      'Tu carrito se conserva. Revisa Mis pedidos antes de volver a confirmar.',
    AlertAction.payment =>
      'El pedido se conserva. Actualiza su pago antes de reintentar; no crees otro pedido.',
    AlertAction.claim ||
    AlertAction.pickup ||
    AlertAction.deliver ||
    AlertAction.release ||
    AlertAction.cancelAfterPickup =>
      'Actualiza tu ruta antes de reintentar. La solicitud pudo haberse procesado.',
    AlertAction.accept ||
    AlertAction.ready ||
    AlertAction.reject ||
    AlertAction.cancel =>
      'Actualiza el pedido antes de reintentar. La solicitud pudo haberse procesado.',
    AlertAction.review =>
      'Actualiza antes de reintentar; tu comentario sigue aquí.',
    AlertAction.product =>
      'Tus datos se conservan. Actualiza la lista antes de volver a guardar.',
    AlertAction.deleteAccount =>
      'Antes de reintentar, comprueba si todavía puedes iniciar sesión.',
    AlertAction.load || AlertAction.quote =>
      'Revisa tu conexión y vuelve a actualizar. No se borraron tus datos.',
    _ => 'Revisa tu conexión y comprueba los datos antes de reintentar.',
  }, refresh: true);

  static AppAlert fromResponse(
    ResponseApi response, {
    AlertAction action = AlertAction.load,
  }) {
    final status = response.statusCode;
    final code = (response.error ?? '').toUpperCase();
    final detail = _normalize(
      '${response.error ?? ''} ${response.message ?? ''}',
    );
    if (code == 'TIMEOUT') {
      return _unconfirmed('La respuesta tardó demasiado', action);
    }
    if (code == 'NETWORK') return _unconfirmed('Sin conexión', action);
    if (status == 403 &&
        code == 'ACCOUNT_SUSPENDED' &&
        action == AlertAction.login) {
      return const AppAlert(
        'Cuenta suspendida',
        'Tu cuenta está suspendida, contacta a soporte',
      );
    }
    if (code == 'COURIER_BLOCKED' &&
        status != null &&
        status >= 400 &&
        status < 500 &&
        action == AlertAction.claim) {
      return const AppAlert(
        'Tu cuenta de repartidor está bloqueada',
        'Contacta a soporte.',
      );
    }
    if (status == 401) {
      if (action == AlertAction.login) {
        return const AppAlert(
          'No pudimos ingresar',
          'Revisa tu correo y contraseña.',
        );
      }
      return const AppAlert(
        'Tu sesión necesita verificarse',
        'Vuelve a iniciar sesión si la renovación no se completa. Tus pedidos se conservan.',
      );
    }
    if (status == 403) {
      return AppAlert(
        'Acción no autorizada',
        action == AlertAction.cancelAfterPickup
            ? 'La anulación después del retiro requiere autorización de soporte.'
            : 'Tu cuenta no tiene permiso para esta acción. Actualiza y verifica el perfil activo.',
      );
    }
    if (status == 429) {
      return const AppAlert(
        'Demasiados intentos',
        'Espera unos minutos antes de volver a intentarlo.',
      );
    }
    if (status != null && status >= 500) {
      return _unconfirmed('Servicio temporalmente no disponible', action);
    }
    if (status == 413) {
      return AppAlert(
        'Imagen demasiado grande',
        action == AlertAction.product
            ? 'Elige una imagen de hasta 2 MB.'
            : 'Elige una foto de hasta 2 MB.',
      );
    }
    if (code == 'ACCOUNT_HAS_ACTIVE_PROCESSES') {
      return const AppAlert(
        'Tienes pedidos en curso',
        'Espera a que terminen antes de eliminar tu cuenta.',
      );
    }
    if (code == 'AUTH_INVALID_CREDENTIALS') {
      return const AppAlert(
        'Contraseña incorrecta',
        'Revisa la contraseña e intenta nuevamente.',
      );
    }
    if (status == 404 || status == 410) {
      return AppAlert('Ya no está disponible', switch (action) {
        AlertAction.claim =>
          'Uno de los pedidos ya no está disponible. Actualiza la lista.',
        AlertAction.product =>
          'El producto o su categoría ya no está disponible. Actualiza la lista.',
        AlertAction.storeSettings =>
          'No encontramos un comercio asociado a tu cuenta. Consulta al administrador.',
        AlertAction.payment =>
          'No encontramos un pago vigente. Actualiza el pedido antes de reintentar.',
        _ =>
          'No encontramos el registro solicitado. Actualiza antes de continuar.',
      }, refresh: true);
    }
    if (action == AlertAction.deliver && status == 423) {
      return const AppAlert(
        'Entrega bloqueada',
        'Se alcanzó el límite de intentos. Actualiza la ruta para comprobar el estado del pedido y contacta a soporte.',
        refresh: true,
      );
    }
    if (action == AlertAction.deliver && status == 422) {
      if (response.codeRenewed == true) {
        return const AppAlert(
          'Código renovado',
          'Pide al cliente el nuevo código que aparece en su app.',
        );
      }
      final attempts = response.remainingAttempts;
      return AppAlert(
        'Código incorrecto',
        'Comprueba los seis dígitos con el cliente.${attempts != null ? ' Intentos restantes: $attempts.' : ''}',
      );
    }
    if (status == 409) {
      if (action == AlertAction.claim) {
        if (_contains(detail, ['ya tienes', 'active route', 'ruta activa'])) {
          return const AppAlert(
            'Ya tienes una ruta en curso',
            'Termina o resuelve tus pedidos actuales antes de tomar otros.',
            refresh: true,
          );
        }
        if (_contains(detail, [
          'already assigned',
          'already claimed',
          'otro repartidor',
          'alguien tomo',
          'ya fue tomado',
          'ya fueron tomados',
        ])) {
          return const AppAlert(
            'Pedido ya tomado',
            'Otro repartidor ya tomó uno de estos pedidos. Se actualizará la lista de disponibles.',
            refresh: true,
          );
        }
        if (_contains(detail, [
          'not pre-created',
          'not been pre-created',
          'not precreated',
          'no route',
          'pre-created route',
        ])) {
          return const AppAlert(
            'Ruta aún no habilitada',
            'El pedido todavía no tiene una ruta disponible. Actualiza en unos momentos.',
            refresh: true,
          );
        }
        return const AppAlert(
          'Ruta no disponible',
          'Uno o más pedidos cambiaron o ya no están disponibles. Se actualizará la lista.',
          refresh: true,
        );
      }
      return AppAlert(
        switch (action) {
          AlertAction.deliver => 'Pedido no disponible',
          AlertAction.cancel => 'Ya no se puede cancelar',
          AlertAction.reject => 'Ya no se puede rechazar',
          AlertAction.accept => 'El pedido cambió',
          AlertAction.review => 'La calificación ya fue registrada',
          AlertAction.payment => 'El pago cambió',
          AlertAction.register => 'Datos ya registrados',
          _ => 'La información cambió',
        },
        switch (action) {
          AlertAction.deliver =>
            'El pedido ya fue entregado, cancelado o cambió de estado. Actualiza la ruta.',
          AlertAction.cancel =>
            'El pedido pudo avanzar o tener repartidor asignado. Actualiza para ver su estado.',
          AlertAction.reject || AlertAction.accept || AlertAction.ready =>
            'Otro dispositivo o el servidor actualizó el pedido. Revisa su estado actual.',
          AlertAction.release =>
            'El pedido pudo ser retirado, liberado o cancelado. Actualiza la ruta.',
          AlertAction.cancelAfterPickup =>
            'El pedido cambió. Actualiza la ruta antes de solicitar otra anulación.',
          AlertAction.review =>
            'Actualiza las calificaciones antes de enviar otra vez.',
          AlertAction.payment =>
            'Actualiza el pago. No vuelvas a pagar sin comprobar su estado.',
          AlertAction.register =>
            'El correo o teléfono ya está en uso. Revisa tus datos o recupera tu contraseña.',
          _ => 'Actualiza los datos antes de volver a intentar la acción.',
        },
        refresh: true,
      );
    }
    if (status == 400 || status == 422 || status == null) {
      if (_contains(detail, [
        'local esta cerrado',
        'restaurant is closed',
        'store_closed',
        'local cerrado',
      ])) {
        return const AppAlert(
          'El comercio está cerrado',
          'Elige otro comercio o espera a su próximo horario de atención.',
        );
      }
      if (_contains(detail, [
        'cobertura',
        'coverage',
        'fuera del radio',
        'fuera de rango',
      ])) {
        return const AppAlert(
          'Dirección fuera de cobertura',
          'Cambia la dirección o elige un comercio que entregue en esa zona.',
        );
      }
      if (_contains(detail, [
        'stock',
        'producto no disponible',
        'product is not available',
        'no esta disponible',
      ])) {
        return const AppAlert(
          'Producto no disponible',
          'Actualiza el catálogo y revisa tu carrito antes de confirmar.',
        );
      }
      if (action == AlertAction.claim &&
          _contains(detail, [
            'same restaurant',
            'mismo restaurante',
            'mismo local',
          ])) {
        return const AppAlert(
          'Pedidos de locales diferentes',
          'Selecciona pedidos del mismo punto de retiro.',
        );
      }
      if (action == AlertAction.claim &&
          _contains(detail, ['perfil de repartidor', 'delivery person'])) {
        return const AppAlert(
          'Perfil de repartidor pendiente',
          'Tu cuenta necesita un perfil de repartidor habilitado. Consulta al administrador.',
        );
      }
      if (status == 400 || status == 422) {
        return AppAlert('Revisa los datos', switch (action) {
          AlertAction.photo => 'Selecciona una foto JPEG o PNG de hasta 2 MB.',
          AlertAction.product =>
            'Revisa nombre, precio en pesos enteros, categoría e imagen (máximo 2 MB).',
          AlertAction.storeSettings =>
            'Revisa el horario, la ubicación y el radio de despacho antes de guardar.',
          AlertAction.review =>
            'Selecciona de 1 a 5 estrellas y un comentario de hasta 500 caracteres.',
          AlertAction.release ||
          AlertAction.cancelAfterPickup ||
          AlertAction.reject =>
            'Indica un motivo válido y comprueba el estado del pedido.',
          AlertAction.profile || AlertAction.register =>
            'Revisa los campos obligatorios y el formato del correo y teléfono.',
          _ => 'Comprueba los datos y actualiza antes de volver a intentarlo.',
        });
      }
    }
    return _unconfirmed('No se pudo completar la solicitud', action);
  }
}

String _normalize(String value) {
  const accents = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u'};
  var normalized = value.toLowerCase();
  for (final entry in accents.entries) {
    normalized = normalized.replaceAll(entry.key, entry.value);
  }
  return normalized;
}

bool _contains(String value, List<String> terms) => terms.any(value.contains);
