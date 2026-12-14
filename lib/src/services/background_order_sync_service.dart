import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:proyecto_app_delivery_gessof/src/environment/environment.dart';
import 'package:proyecto_app_delivery_gessof/src/services/local_notifications_service.dart';
import 'package:proyecto_app_delivery_gessof/src/services/notifications/notice_store.dart';
import 'package:proyecto_app_delivery_gessof/src/services/notifications/order_notification_rules.dart';
import 'package:proyecto_app_delivery_gessof/src/services/session_manager.dart';
import 'package:workmanager/workmanager.dart';

const _periodicTaskName = 'flashdrop.periodic_order_sync';
const _periodicTaskId = 'flashdrop-periodic-order-sync';

@pragma('vm:entry-point')
void backgroundOrderSyncDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    await GetStorage.init();
    await LocalNotificationsService.instance.initialize(
      requestPermission: false,
      handleTaps: false,
    );
    return BackgroundOrderSyncService.sync();
  });
}

/// La API respondió 401 y no se pudo renovar el token (B1).
class SessionExpiredException implements Exception {
  const SessionExpiredException();
  @override
  String toString() => 'SessionExpiredException';
}

/// Cliente HTTP usado por la sincronización; se reemplaza en las pruebas.
typedef SyncHttpGet =
    Future<http.Response> Function(Uri url, {Map<String, String>? headers});

class BackgroundOrderSyncService {
  BackgroundOrderSyncService._();

  @visibleForTesting
  static SyncHttpGet httpGet = http.get;

  /// true si la última consulta de este isolate encontró la sesión vencida.
  /// El servicio en primer plano lo usa para detenerse.
  static bool sessionExpired = false;

  static Future<void> register() {
    return Workmanager().registerPeriodicTask(
      _periodicTaskId,
      _periodicTaskName,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingWorkPolicy.replace,
    );
  }

  static Future<bool> sync() async {
    // El backend demo vive en memoria del proceso de la app: no hay nada que
    // consultar desde segundo plano.
    if (Environment.useDemoMode) return true;
    try {
      final roles = currentRoles();
      if (roles == null) return true;

      final futures = <Future<void>>[
        if (_hasClientRole(roles)) _syncClient(),
        if (hasCommerceRole(roles)) _syncCommerce(),
        if (hasDeliveryRole(roles)) _syncDelivery(),
      ];
      await Future.wait(futures);
      sessionExpired = false;
      return true;
    } on SessionExpiredException {
      await _onSessionExpired();
      // No es un fallo transitorio: reintentar no sirve hasta que la persona
      // vuelva a iniciar sesión.
      return true;
    } catch (_) {
      // A later system-scheduled attempt can recover from transient failures.
      return false;
    }
  }

  /// Sesión vencida en segundo plano: el repartidor queda "No disponible" y
  /// se publica un solo aviso para que abra la app (B1).
  static Future<void> _onSessionExpired() async {
    sessionExpired = true;
    try {
      await NoticeStore.instance.setDriverAvailable(false);
      await GetStorage().write('driver_available', false);
    } catch (e) {
      debugPrint('No se pudo marcar al repartidor como no disponible: $e');
    }
    await LocalNotificationsService.instance.showSessionExpired();
  }

  // Un null de _get es un error de la API: no se toca el estado de los
  // avisos, para no cancelarlos y volver a sonar en la siguiente consulta (B2).
  static Future<void> _syncClient() async {
    final orders = await _get('/api/orders?view=client');
    if (orders == null) return;
    await LocalNotificationsService.instance.observeClient(orders);
  }

  static Future<void> _syncCommerce() async {
    final orders = await _get('/api/orders?view=restaurant');
    if (orders == null) return;
    await LocalNotificationsService.instance.observeStore(orders);
  }

  static Future<void> _syncDelivery() async {
    final routes = await _get('/api/delivery/routes');
    if (routes == null) return;
    // Mismo interruptor "Disponible" que la pantalla (DriverController).
    final isAvailable = await NoticeStore.instance.driverAvailable();
    final available =
        isAvailable && !OrderNotificationRules.hasActiveRoute(routes)
        ? await _availableForDelivery()
        : const <Map<String, dynamic>>[];
    if (available == null) return;
    await LocalNotificationsService.instance.observeCourier(
      routes: routes,
      available: available,
      isAvailable: isAvailable,
    );
  }

  /// Pedidos listos para retirar de todos los locales (como la pantalla).
  /// null si alguna consulta falló: una lista a medias haría desaparecer
  /// avisos de pedidos que siguen disponibles.
  static Future<List<Map<String, dynamic>>?> _availableForDelivery() async {
    final restaurants = await _get('/catalog/restaurants');
    if (restaurants == null) return null;
    final perRestaurant = await Future.wait(
      restaurants.map((restaurant) {
        final id = int.tryParse('${restaurant['id'] ?? ''}');
        if (id == null) {
          return Future.value(const <Map<String, dynamic>>[]);
        }
        return _get(
          '/api/orders/available-for-delivery?restaurant_id=$id&limit=50',
        );
      }),
    );
    if (perRestaurant.any((orders) => orders == null)) return null;
    return perRestaurant.expand((orders) => orders!).toList();
  }

  /// true si el local del usuario tiene activado "Recibiendo pedidos".
  /// Ante un error devuelve null: quien llama decide sin cambiar nada.
  static Future<bool?> storeAcceptingOrders() async {
    try {
      final data = await _getJson('/api/catalog/my/restaurant');
      if (data is! Map) return null;
      final accepting = data['acceptingOrders'];
      return accepting is bool ? accepting : null;
    } on SessionExpiredException {
      await _onSessionExpired();
      return false;
    } catch (_) {
      return null;
    }
  }

  /// Roles del usuario con sesión, o null si no hay sesión.
  static Set<String>? currentRoles() {
    final rawUser = GetStorage().read('user');
    if (rawUser is! Map || rawUser.isEmpty) return null;
    return _roleNames(Map<String, dynamic>.from(rawUser));
  }

  /// Cuerpo de la respuesta, o null ante un error (no 2xx).
  /// Lanza [SessionExpiredException] si hay usuario guardado pero no token, o
  /// si la API responde 401 y el token no se puede renovar.
  static Future<Object?> _getJson(String path) async {
    var headers = await SessionManager.instance.authorizedHeaders();
    if (!headers.containsKey('Authorization')) {
      if (await SessionManager.instance.hasRefreshToken) return null;
      await SessionManager.instance.expireSession();
      throw const SessionExpiredException();
    }

    var response = await _send(path, headers);
    if (response.statusCode == 401) {
      // El token pudo vencer entre consultas: se renueva una vez y se reintenta.
      final renewed = await SessionManager.instance.handleUnauthorized();
      if (!renewed) {
        if (await SessionManager.instance.hasRefreshToken) return null;
        throw const SessionExpiredException();
      }
      headers = await SessionManager.instance.authorizedHeaders();
      response = await _send(path, headers);
      if (response.statusCode == 401) {
        await SessionManager.instance.expireSession();
        throw const SessionExpiredException();
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) return null;

    final decoded = jsonDecode(response.body);
    return decoded is Map<String, dynamic> && decoded.containsKey('data')
        ? decoded['data']
        : decoded;
  }

  static Future<http.Response> _send(String path, Map<String, String> headers) {
    return httpGet(
      Uri.parse('${Environment.apiUrl}$path'),
      headers: headers,
    ).timeout(const Duration(seconds: 12));
  }

  /// Lista de la API; null si la consulta falló (no es lo mismo que vacía).
  static Future<List<Map<String, dynamic>>?> _get(String path) async {
    final data = await _getJson(path);
    if (data == null) return null;
    if (data is! List || data.any((item) => item is! Map)) return null;
    return data
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  static Set<String> _roleNames(Map<String, dynamic> user) {
    final values = <String>{};
    final rawRoles = user['roles'];
    if (rawRoles is List) {
      for (final rawRole in rawRoles) {
        if (rawRole is Map) {
          values.add('${rawRole['name'] ?? ''}'.toLowerCase());
          values.add('${rawRole['route'] ?? ''}'.toLowerCase());
        } else {
          values.add('$rawRole'.toLowerCase());
        }
      }
    }
    return values;
  }

  static bool _hasClientRole(Set<String> roles) {
    return roles.isEmpty || roles.any((role) => role.contains('client'));
  }

  static bool hasCommerceRole(Set<String> roles) {
    return roles.any(
      (role) => role.contains('restaurant') || role.contains('comercio'),
    );
  }

  static bool hasDeliveryRole(Set<String> roles) {
    return roles.any(
      (role) => role.contains('delivery') || role.contains('repartidor'),
    );
  }
}
