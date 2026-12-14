import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:proyecto_app_delivery_gessof/src/controllers/cart_controller.dart';
import 'package:proyecto_app_delivery_gessof/src/controllers/driver_controller.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/delivery/home/delivery_home_page.dart';
import 'package:proyecto_app_delivery_gessof/src/services/notifications/tab_requests.dart';
import 'package:proyecto_app_delivery_gessof/src/services/session_expiry.dart';
import 'package:proyecto_app_delivery_gessof/src/services/session_manager.dart';
import 'helpers/test_app.dart';

class _BrokenDriverCleanup extends DriverController {
  @override
  Future<void> setAvailable(bool value) async =>
      throw StateError('storage unavailable');
}

void main() {
  setUpAll(initTestStorage);
  setUp(() async {
    Get.reset();
    Get.testMode = true;
    await GetStorage().erase();
    TabRequests.delivery.value = null;
  });
  tearDown(() async {
    await SessionExpiry.stopListening();
    Get.reset();
  });

  testWidgets(
    'sesion vencida vuelve al ingreso con mensaje y vacia el carrito',
    (tester) async {
      final cart = Get.put(CartController());
      cart.add({'id': 1, 'restaurantId': 1, 'price': 1000});
      await GetStorage().write('user', {
        'id': 7,
        'roles': ['Delivery'],
      });
      await tester.pumpWidget(
        GetMaterialApp(
          initialRoute: '/protected',
          getPages: [
            GetPage(
              name: '/',
              page: () => Scaffold(
                body: Text('${Get.arguments?['message'] ?? 'Ingreso'}'),
              ),
            ),
            GetPage(
              name: '/protected',
              page: () => const Scaffold(body: Text('Turno activo')),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      SessionExpiry.listen();
      await SessionManager.instance.expireSession();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/');
      expect(find.text(SessionExpiry.message), findsOneWidget);
      expect(cart.count, 0);
      expect(GetStorage().read('user'), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'fallo al limpiar disponibilidad no impide salir de la sesion',
    () async {
      Get.put<DriverController>(_BrokenDriverCleanup());
      var exits = 0;
      await SessionExpiry.handle(
        onExpired: () async {
          exits++;
        },
      );
      expect(exits, 1);
    },
  );

  testWidgets(
    'aviso estando en Perfil o Historial selecciona Pedidos repetidamente',
    (tester) async {
      await pumpPage(tester, const DeliveryHomePage(), seed: true);
      for (final label in ['Perfil', 'Historial', 'Perfil']) {
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          isNot(0),
        );
        expect(
          TabRequests.focusIfCurrent(
            '/delivery/orders/list',
            '/delivery/orders/list',
          ),
          isTrue,
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          0,
        );
        expect(TabRequests.delivery.value, isNull);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('disponibilidad y seleccion tienen semantica y claves estables', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester, const DeliveryHomePage(), seed: true);
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byKey(const Key('delivery_available_switch')), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Disponible para pedidos')),
      findsWidgets,
    );
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Pedido ')), findsWidgets);
    final card = find
        .byWidgetPredicate(
          (w) =>
              w is Semantics &&
              (w.properties.label?.startsWith('Pedido ') ?? false),
        )
        .hitTestable()
        .first;
    expect(tester.widget<Semantics>(card).properties.selected, isFalse);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(tester.widget<Semantics>(card).properties.selected, isTrue);
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });
}
