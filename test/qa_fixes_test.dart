// Pruebas de los arreglos del informe QA del repartidor (B1, B2, B3).
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:proyecto_app_delivery_gessof/src/providers/users_provider.dart';
import 'package:proyecto_app_delivery_gessof/src/services/background_order_sync_service.dart';
import 'package:proyecto_app_delivery_gessof/src/services/local_notifications_service.dart';
import 'package:proyecto_app_delivery_gessof/src/services/notifications/notice_store.dart';
import 'package:proyecto_app_delivery_gessof/src/services/notifications/tab_requests.dart';
import 'package:proyecto_app_delivery_gessof/src/services/order_watch_service.dart';
import 'package:proyecto_app_delivery_gessof/src/services/session_expiry.dart';
import 'package:proyecto_app_delivery_gessof/src/services/session_manager.dart';

import 'helpers/test_app.dart';

/// JWT de prueba que vence en una hora (no se firma: la app no lo valida).
String _jwt() {
  String part(Map<String, dynamic> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(hours: 1));
  return '${part({'alg': 'none'})}.'
      '${part({'exp': exp.millisecondsSinceEpoch ~/ 1000})}.firma';
}

class _Refresh extends UsersProvider {
  _Refresh({required this.accepted});
  final bool accepted;
  int calls = 0;
  @override
  Future<SessionRefreshResult> refreshSession(String refreshToken) async {
    calls++;
    return accepted
        ? SessionRefreshResult.success(
            accessToken: _jwt(),
            refreshToken: 'refresh-renovado',
          )
        : const SessionRefreshResult.failure(401);
  }
}

class _TemporaryRefreshFailure extends UsersProvider {
  int calls = 0;
  @override
  Future<SessionRefreshResult> refreshSession(String refreshToken) async {
    calls++;
    return const SessionRefreshResult.failure(503);
  }
}

/// API falsa: responde con la lista de códigos en orden.
SyncHttpGet _api(List<int> codes, {Object body = const []}) {
  var i = 0;
  return (Uri url, {Map<String, String>? headers}) async {
    final code = codes[i < codes.length ? i++ : codes.length - 1];
    return http.Response(
      code == 200 ? jsonEncode({'data': body}) : '{"error":"x"}',
      code,
    );
  };
}

Future<void> _login() async {
  await SessionManager.instance.saveAuthenticatedSession({
    'id': 7,
    'name': 'Repartidor QA',
    'email': 'qa7@example.test',
    'accessToken': _jwt(),
    'refreshToken': 'refresh-qa',
  });
}

void main() {
  late MemoryNoticeStore store;

  setUpAll(initTestStorage);
  setUp(() async {
    Get.reset();
    Get.testMode = true;
    await GetStorage().erase();
    FlutterSecureStorage.setMockInitialValues({});
    store = MemoryNoticeStore();
    NoticeStore.instance = store;
    BackgroundOrderSyncService.sessionExpired = false;
    SessionManager.instance.usersProvider = null;
  });
  tearDown(() {
    BackgroundOrderSyncService.httpGet = http.get;
    SessionManager.instance.usersProvider = null;
  });

  group('B1: sesión vencida', () {
    test(
      'sesion de comercio vencida al revisar disponibilidad detiene el modo',
      () async {
        await _login();
        final user = Map<String, dynamic>.from(GetStorage().read('user'));
        await GetStorage().write('user', {
          ...user,
          'roles': ['Comercio'],
        });
        SessionManager.instance.usersProvider = _Refresh(accepted: false);
        BackgroundOrderSyncService.httpGet = _api([401]);
        expect(await OrderWatchService.currentMode(), WatchMode.none);
        expect(BackgroundOrderSyncService.sessionExpired, isTrue);
        expect(
          await store.readState(SessionManager.sessionExpiredNoticeKey),
          isNotNull,
        );
        expect(GetStorage().read('user'), isNull);
      },
    );

    test('403 no vence la sesion ni intenta renovar', () async {
      await _login();
      final refresh = _Refresh(accepted: false);
      SessionManager.instance.usersProvider = refresh;
      BackgroundOrderSyncService.httpGet = _api([403]);
      await BackgroundOrderSyncService.sync();
      expect(BackgroundOrderSyncService.sessionExpired, isFalse);
      expect(GetStorage().read('user'), isNotNull);
      expect(refresh.calls, 0);
    });

    test(
      'el aviso de sesion se serializa tambien con consultas simultaneas',
      () async {
        await Future.wait([
          LocalNotificationsService.instance.showSessionExpired(),
          LocalNotificationsService.instance.showSessionExpired(),
        ]);
        expect(
          await store.readState(SessionManager.sessionExpiredNoticeKey),
          isNotNull,
        );
      },
    );

    test(
      '401 y refresh transitorio conservan sesion, avisos y disponibilidad',
      () async {
        await _login();
        final refresh = _TemporaryRefreshFailure();
        SessionManager.instance.usersProvider = refresh;
        BackgroundOrderSyncService.httpGet = _api([401]);
        await store.writeState('client', {
          'statuses': {'1': 'En camino'},
        });
        await BackgroundOrderSyncService.sync();
        expect(BackgroundOrderSyncService.sessionExpired, isFalse);
        expect(await store.driverAvailable(), isTrue);
        expect(
          await store.readState(SessionManager.sessionExpiredNoticeKey),
          isNull,
        );
        expect(await store.readState('client'), {
          'statuses': {'1': 'En camino'},
        });
        expect(GetStorage().read('user'), isNotNull);
        expect(refresh.calls, 1);
      },
    );

    test(
      'token recien renovado rechazado cierra sesion y emite una vez',
      () async {
        await _login();
        SessionManager.instance.usersProvider = _Refresh(accepted: true);
        BackgroundOrderSyncService.httpGet = _api([401, 401]);
        var events = 0;
        final sub = SessionManager.instance.onExpired.listen((_) => events++);
        addTearDown(sub.cancel);
        await BackgroundOrderSyncService.sync();
        await pumpEventQueue();
        expect(GetStorage().read('user'), isNull);
        expect(events, 1);
        expect(BackgroundOrderSyncService.sessionExpired, isTrue);
      },
    );

    test('varios 401 emiten una sola expiracion por sesion', () async {
      await _login();
      SessionManager.instance.usersProvider = _Refresh(accepted: false);
      var events = 0;
      final sub = SessionManager.instance.onExpired.listen((_) => events++);
      addTearDown(sub.cancel);
      await Future.wait([
        SessionManager.instance.handleUnauthorized(),
        SessionManager.instance.handleUnauthorized(),
      ]);
      await pumpEventQueue();
      expect(events, 1);
    });

    test(
      'sesion borrada por otro isolate tambien abandona la pantalla abierta',
      () async {
        await _login();
        FlutterSecureStorage.setMockInitialValues({});
        var events = 0;
        final sub = SessionManager.instance.onExpired.listen((_) => events++);
        addTearDown(sub.cancel);
        await SessionManager.instance.handleUnauthorized();
        await pumpEventQueue();
        expect(events, 1);
        expect(GetStorage().read('user'), isNull);
      },
    );

    test('en segundo plano: 401 sin renovación deja un solo aviso, '
        '"No disponible" y la sesión cerrada', () async {
      await _login();
      final refresh = _Refresh(accepted: false);
      SessionManager.instance.usersProvider = refresh;
      BackgroundOrderSyncService.httpGet = _api([401]);
      var expired = 0;
      final sub = SessionManager.instance.onExpired.listen((_) => expired++);
      addTearDown(sub.cancel);

      expect(await BackgroundOrderSyncService.sync(), isTrue);
      await pumpEventQueue();

      expect(BackgroundOrderSyncService.sessionExpired, isTrue);
      expect(refresh.calls, 1);
      expect(await store.driverAvailable(), isFalse);
      expect(
        await store.readState(SessionManager.sessionExpiredNoticeKey),
        isNotNull,
      );
      expect(GetStorage().read('user'), isNull);
      expect(expired, 1);
    });

    test(
      'en segundo plano: 401 con renovación exitosa reintenta y sigue',
      () async {
        await _login();
        SessionManager.instance.usersProvider = _Refresh(accepted: true);
        BackgroundOrderSyncService.httpGet = _api([401, 200]);

        expect(await BackgroundOrderSyncService.sync(), isTrue);

        expect(BackgroundOrderSyncService.sessionExpired, isFalse);
        expect(await store.readState('client'), isNotNull);
        expect(GetStorage().read('user'), isNotNull);
      },
    );

    test('el aviso de sesión vencida sale una sola vez', () async {
      final service = LocalNotificationsService.instance;
      await service.showSessionExpired();
      final first = await store.readState(
        SessionManager.sessionExpiredNoticeKey,
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await service.showSessionExpired();
      expect(
        await store.readState(SessionManager.sessionExpiredNoticeKey),
        first,
      );
    });

    test('al volver a iniciar sesión se borra la marca del aviso', () async {
      await LocalNotificationsService.instance.showSessionExpired();
      await _login();
      expect(
        await store.readState(SessionManager.sessionExpiredNoticeKey),
        isNull,
      );
    });

    test(
      'un 401 sin sesión (p. ej. clave incorrecta) no cierra nada',
      () async {
        var expired = 0;
        final sub = SessionManager.instance.onExpired.listen((_) => expired++);
        addTearDown(sub.cancel);
        expect(await SessionManager.instance.handleUnauthorized(), isFalse);
        await pumpEventQueue();
        expect(expired, 0);
      },
    );

    test('en la app: varios 401 a la vez navegan una sola vez', () async {
      var navigations = 0;
      Future<void> onExpired() async {
        navigations++;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      await Future.wait([
        SessionExpiry.handle(onExpired: onExpired),
        SessionExpiry.handle(onExpired: onExpired),
      ]);
      expect(navigations, 1);
    });
  });

  group('B2: un error no es una lista vacía', () {
    test(
      'fallo parcial de disponibles no borra avisos de otros locales',
      () async {
        await _login();
        final user = Map<String, dynamic>.from(GetStorage().read('user'));
        await GetStorage().write('user', {
          ...user,
          'roles': ['Delivery'],
        });
        const previous = {
          'ids': [10, 11],
          'seeded': true,
        };
        await store.writeState('courier_available', previous);
        BackgroundOrderSyncService.httpGet = (url, {headers}) async {
          if (url.path == '/api/delivery/routes') {
            return http.Response('{"data":[]}', 200);
          }
          if (url.path == '/catalog/restaurants') {
            return http.Response('{"data":[{"id":1},{"id":2}]}', 200);
          }
          if (url.queryParameters['restaurant_id'] == '1') {
            return http.Response('{"data":[]}', 200);
          }
          return http.Response('error', 500);
        };
        await BackgroundOrderSyncService.sync();
        expect(await store.readState('courier_available'), previous);
        expect(BackgroundOrderSyncService.sessionExpired, isFalse);
      },
    );

    test('lista vacia valida si actualiza la base de avisos', () async {
      await _login();
      await store.writeState('client', {
        'statuses': {'1': 'En camino'},
      });
      BackgroundOrderSyncService.httpGet = _api([200]);
      await BackgroundOrderSyncService.sync();
      expect((await store.readState('client'))?['statuses'], isEmpty);
    });
    test('respuesta 200 mal formada tampoco elimina avisos', () async {
      await _login();
      await store.writeState('client', {
        'statuses': {'1': 'En camino'},
      });
      BackgroundOrderSyncService.httpGet = _api(
        [200],
        body: {'unexpected': true},
      );
      await BackgroundOrderSyncService.sync();
      expect(await store.readState('client'), {
        'statuses': {'1': 'En camino'},
      });
    });
    test('un 500 no cambia el estado de los avisos', () async {
      await _login();
      await store.writeState('client', {
        'statuses': {'1': 'EN_CAMINO'},
      });
      BackgroundOrderSyncService.httpGet = _api([500]);

      expect(await BackgroundOrderSyncService.sync(), isTrue);

      expect(await store.readState('client'), {
        'statuses': {'1': 'EN_CAMINO'},
      });
      expect(BackgroundOrderSyncService.sessionExpired, isFalse);
    });
  });

  group('B3: aviso tocado con la app abierta', () {
    test('en la misma ruta pide la pestaña Pedidos en vez de navegar', () {
      TabRequests.delivery.value = null;
      expect(
        TabRequests.focusIfCurrent(
          '/delivery/orders/list',
          '/delivery/orders/list',
        ),
        isTrue,
      );
      expect(TabRequests.delivery.value, 0);
    });

    test('en otra ruta deja que GetX navegue', () {
      TabRequests.delivery.value = null;
      expect(
        TabRequests.focusIfCurrent('/delivery/orders/list', '/roles'),
        isFalse,
      );
      expect(TabRequests.delivery.value, isNull);
    });
  });
}
