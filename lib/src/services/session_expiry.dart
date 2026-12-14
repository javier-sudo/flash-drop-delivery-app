import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:proyecto_app_delivery_gessof/src/controllers/cart_controller.dart';
import 'package:proyecto_app_delivery_gessof/src/controllers/driver_controller.dart';
import 'package:proyecto_app_delivery_gessof/src/services/local_notifications_service.dart';
import 'package:proyecto_app_delivery_gessof/src/services/order_watch_service.dart';
import 'package:proyecto_app_delivery_gessof/src/services/session_manager.dart';

/// Qué hace la app cuando la sesión vence con la app abierta (B1): detiene el
/// servicio de pedidos, quita los avisos y vuelve al ingreso con un mensaje.
class SessionExpiry {
  SessionExpiry._();

  static const message = 'Tu sesión expiró. Vuelve a iniciar sesión.';

  static StreamSubscription<void>? _subscription;
  static bool _handling = false;

  /// Se llama una vez en `main`, después de restaurar la sesión.
  static void listen({Future<void> Function()? onExpired}) {
    _subscription?.cancel();
    _subscription = SessionManager.instance.onExpired.listen(
      (_) => handle(onExpired: onExpired),
    );
  }

  @visibleForTesting
  static Future<void> stopListening() async {
    await _subscription?.cancel();
    _subscription = null;
  }

  /// [onExpired] reemplaza la navegación en pruebas.
  @visibleForTesting
  static Future<void> handle({Future<void> Function()? onExpired}) async {
    // Varias llamadas pueden recibir 401 a la vez: se navega una sola vez.
    if (_handling) return;
    _handling = true;
    try {
      await OrderWatchService.stop();
      if (Get.isRegistered<DriverController>()) {
        await Get.find<DriverController>().setAvailable(false);
      }
      await LocalNotificationsService.instance.reset();
      if (Get.isRegistered<CartController>()) {
        Get.find<CartController>().clear();
      }
    } catch (e) {
      debugPrint('No se pudo limpiar el estado de la sesión vencida: $e');
    }
    try {
      if (onExpired != null) {
        await onExpired();
      } else if (Get.currentRoute != '/') {
        Get.offAllNamed('/', arguments: {'message': message});
      }
    } catch (e) {
      debugPrint('No se pudo cerrar la sesión vencida: $e');
    } finally {
      _handling = false;
    }
  }
}
