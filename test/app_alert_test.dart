import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:proyecto_app_delivery_gessof/src/models/api_failure.dart';
import 'package:proyecto_app_delivery_gessof/src/models/response_api.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/app_alert.dart';

AppAlert failure(
  int status,
  AlertAction action, {
  String? message,
  String? code,
}) => AppAlert.fromResponse(
  ResponseApi(
    success: false,
    statusCode: status,
    message: message,
    error: code,
  ),
  action: action,
);

void main() {
  group('Delivery conflicts', () {
    for (final message in [
      'Route already assigned for order ID: 123',
      'Uno o mas pedidos ya fueron tomados por otro repartidor',
      'Alguien tomo uno de estos pedidos antes que tu. Actualiza la lista',
    ]) {
      test('another courier is explained: $message', () {
        final alert = failure(409, AlertAction.claim, message: message);
        expect(alert.title, 'Pedido ya tomado');
        expect(alert.message, contains('Otro repartidor'));
        expect(alert.refresh, isTrue);
      });
    }
    test('an active route is not reported as another courier', () {
      final alert = failure(
        409,
        AlertAction.claim,
        message:
            'Ya tienes pedidos en ruta. Termina tu ruta antes de tomar mas pedidos',
      );
      expect(alert.title, 'Ya tienes una ruta en curso');
      expect(alert.message, isNot(contains('Otro repartidor')));
    });
    test('a route not yet created is not reported as stolen', () {
      expect(
        failure(
          409,
          AlertAction.claim,
          message: 'Route has not been pre-created for order ID: 123',
        ).title,
        'Ruta aún no habilitada',
      );
    });
    test('unknown 409 does not invent a cause', () {
      expect(failure(409, AlertAction.claim).title, 'Ruta no disponible');
    });
    test('mixed restaurants have their own explanation', () {
      expect(
        failure(
          400,
          AlertAction.claim,
          message: 'All orders must be from the same restaurant',
        ).title,
        'Pedidos de locales diferentes',
      );
    });
    test('support authorization is distinguished from a conflict', () {
      expect(
        failure(403, AlertAction.cancelAfterPickup).message,
        contains('soporte'),
      );
    });
    test('code attempts remain visible', () {
      final alert = AppAlert.fromResponse(
        ResponseApi(statusCode: 422, remainingAttempts: 2),
        action: AlertAction.deliver,
      );
      expect(alert.title, 'Código incorrecto');
      expect(alert.message, contains('Intentos restantes: 2'));
    });
    test('renewed code does not disclose the PIN', () {
      final alert = AppAlert.fromResponse(
        ResponseApi(
          statusCode: 422,
          codeRenewed: true,
          message: 'new code 123456',
        ),
        action: AlertAction.deliver,
      );
      expect(alert.title, 'Código renovado');
      expect(alert.text, isNot(contains('123456')));
    });
    test('blocked delivery does not pretend cancellation succeeded', () {
      final alert = failure(423, AlertAction.deliver);
      expect(alert.title, 'Entrega bloqueada');
      expect(alert.refresh, isTrue);
      expect(alert.message, isNot(contains('quedó cancelado')));
    });
  });
  group('Customer and store', () {
    for (final entry in [
      (AlertAction.cancel, 'Ya no se puede cancelar'),
      (AlertAction.reject, 'Ya no se puede rechazar'),
      (AlertAction.accept, 'El pedido cambió'),
      (AlertAction.payment, 'El pago cambió'),
      (AlertAction.review, 'La calificación ya fue registrada'),
    ]) {
      test('${entry.$1} distinguishes concurrent changes', () {
        expect(failure(409, entry.$1).title, entry.$2);
        expect(failure(409, entry.$1).refresh, isTrue);
      });
    }
    for (final status in [400, 422]) {
      test('closed restaurant is explained for $status', () {
        expect(
          failure(
            status,
            AlertAction.createOrder,
            message: 'El local está cerrado en este momento',
          ).title,
          'El comercio está cerrado',
        );
      });
      test('coverage is explained for $status', () {
        expect(
          failure(
            status,
            AlertAction.quote,
            message: 'Dirección fuera de cobertura',
          ).title,
          'Dirección fuera de cobertura',
        );
      });
      test('stock is explained for $status', () {
        expect(
          failure(status, AlertAction.createOrder, code: 'SIN_STOCK').title,
          'Producto no disponible',
        );
      });
    }
    test('profile and product images have different limits', () {
      expect(failure(413, AlertAction.photo).message, contains('2 MB'));
      expect(failure(413, AlertAction.product).message, contains('2 MB'));
    });
    test('404 store settings identifies missing ownership', () {
      expect(
        failure(404, AlertAction.storeSettings).message,
        contains('asociado'),
      );
    });
    test('registration duplicates do not echo private fields', () {
      final alert = failure(
        409,
        AlertAction.register,
        message: 'duplicate test@example.invalid',
      );
      expect(alert.title, 'Datos ya registrados');
      expect(alert.text, isNot(contains('test@example.invalid')));
    });
  });
  group('Shared failures', () {
    test('login 401 differs from session renewal', () {
      expect(failure(401, AlertAction.login).message, contains('contraseña'));
      expect(
        failure(401, AlertAction.load).title,
        'Tu sesión necesita verificarse',
      );
    });
    test('rate limit instructs waiting', () {
      expect(failure(429, AlertAction.photo).message, contains('Espera'));
    });
    for (final status in [500, 502, 503, 504]) {
      test('$status does not expose a server stack', () {
        final alert = failure(
          status,
          AlertAction.payment,
          message: '<html>SQL password=secret</html>',
        );
        expect(alert.title, 'Servicio temporalmente no disponible');
        expect(alert.message, contains('no crees otro pedido'));
        expect(alert.text, isNot(contains('secret')));
      });
    }
    test('timeout preserves cart and avoids a blind duplicate', () {
      final alert = AppAlert.fromError(
        TimeoutException('url/secret'),
        action: AlertAction.createOrder,
      );
      expect(alert.title, 'La respuesta tardó demasiado');
      expect(alert.message, contains('Mis pedidos'));
      expect(alert.text, isNot(contains('secret')));
    });
    test('offline delivery requests reconciliation, not blind retry', () {
      final alert = AppAlert.fromError(
        http.ClientException('private URL'),
        action: AlertAction.claim,
      );
      expect(alert.title, 'Sin conexión');
      expect(alert.message, contains('pudo haberse procesado'));
    });
    test('typed failure preserves status and action', () {
      final alert = AppAlert.fromError(
        ApiFailure(ResponseApi(statusCode: 403)),
        action: AlertAction.cancelAfterPickup,
      );
      expect(alert.message, contains('soporte'));
    });
  });
  group('HTTP envelope', () {
    for (final status in [401, 403, 409, 429, 503]) {
      test('non JSON retains HTTP $status', () {
        final response = apiResponse(
          http.Response('<html>proxy failure</html>', status),
        );
        expect(response.success, isFalse);
        expect(response.statusCode, status);
        expect(response.message, isNull);
      });
    }
    test('empty 204 succeeds', () {
      expect(apiResponse(http.Response('', 204)).success, isTrue);
    });
    test('malformed 200 fails safely', () {
      expect(apiResponse(http.Response('<html/>', 200)).success, isFalse);
    });
    test('structured attempt metadata survives decoding', () {
      final response = apiResponse(
        http.Response(
          jsonEncode({
            'error': 'INVALID_CODE',
            'remainingAttempts': 2,
            'codeRenewed': false,
          }),
          422,
        ),
      );
      expect(response.remainingAttempts, 2);
      expect(response.error, 'INVALID_CODE');
      expect(response.codeRenewed, isFalse);
    });
  });
}
