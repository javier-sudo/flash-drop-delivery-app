import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:proyecto_app_delivery_gessof/src/data/demo_backend.dart';
import 'package:proyecto_app_delivery_gessof/src/models/api_failure.dart';
import 'package:proyecto_app_delivery_gessof/src/models/response_api.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/client/orders/payment_page.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/delivery/orders/list/delivery_orders_list_page.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/restaurant/orders/list/restaurant_orders_list_page.dart';
import 'package:proyecto_app_delivery_gessof/src/providers/app_provider.dart';
import 'package:proyecto_app_delivery_gessof/src/theme/app_theme.dart';

import 'helpers/test_app.dart';

class _ConflictProvider extends FakeProvider {
  int claims = 0;
  int availableLoads = 0;
  int orderLoads = 0;
  bool storeChanged = false;

  @override
  Future<ResponseApi> claimDeliveryOrders({required List<int> orderIds}) async {
    claims++;
    return ResponseApi(
      success: false,
      statusCode: 409,
      message: 'Route already assigned for order ID: ${orderIds.first}',
    );
  }

  @override
  Future<List<Map<String, dynamic>>> getAvailableDeliveryOrders({
    required int restaurantId,
    int limit = 50,
  }) {
    availableLoads++;
    return claims == 0
        ? super.getAvailableDeliveryOrders(
            restaurantId: restaurantId,
            limit: limit,
          )
        : Future.value([]);
  }

  @override
  Future<ResponseApi> updateOrderStatus(
    Object orderId,
    String status, {
    String? deliveryPin,
  }) async {
    storeChanged = true;
    return ResponseApi(
      success: false,
      statusCode: 409,
      message: 'Transition invalid',
    );
  }

  @override
  Future<List<Map<String, dynamic>>> getOrders({
    String? view,
    List<String>? statuses,
    int? page,
    int? size,
  }) async {
    orderLoads++;
    final orders = await super.getOrders(
      view: view,
      statuses: statuses,
      page: page,
      size: size,
    );
    return orders
        .map(
          (order) => {
            ...order,
            if (storeChanged && order['status'] == 'Nuevo pedido')
              'status': 'Cancelado',
          },
        )
        .toList();
  }

  @override
  Future<Map<String, dynamic>> getPayment(Object orderId) async =>
      throw ApiFailure(ResponseApi(success: false, statusCode: 429));
}

Future<void> _pump(
  WidgetTester tester,
  Widget page,
  _ConflictProvider provider, {
  double scale = 1,
}) async {
  Get.put<AppProvider>(provider);
  DemoBackend.instance.reset(seed: true);
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const Key('alert-preview'),
      child: GetMaterialApp(
        debugShowCheckedModeBanner: false,
        theme: const bool.fromEnvironment('CAPTURE_ALERTS')
            ? AppTheme.light().copyWith(
                appBarTheme: AppTheme.light().appBarTheme.copyWith(
                  titleTextStyle: AppTheme.light().appBarTheme.titleTextStyle!
                      .copyWith(fontFamily: 'Roboto'),
                ),
              )
            : AppTheme.light(),
        home: page,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

Future<void> _capture(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('CAPTURE_ALERTS')) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const Key('alert-preview')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final directory = await Directory(
        'build/qa-alerts',
      ).create(recursive: true);
      await File(
        '${directory.path}/$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

void main() {
  setUpAll(() async {
    await initTestStorage();
    if (const bool.fromEnvironment('CAPTURE_ALERTS')) {
      const flutterRoot = String.fromEnvironment('QA_FLUTTER_ROOT');
      final roboto = FontLoader('Roboto');
      for (final name in ['regular', 'medium', 'bold', 'black']) {
        roboto.addFont(
          File(
            '$flutterRoot/bin/cache/artifacts/material_fonts/roboto-$name.ttf',
          ).readAsBytes().then(ByteData.sublistView),
        );
      }
      await roboto.load();
      final font = FontLoader('Archivo');
      for (final name in [
        'Regular',
        'Medium',
        'SemiBold',
        'Bold',
        'ExtraBold',
        'Black',
        'BoldItalic',
        'ExtraBoldItalic',
        'BlackItalic',
      ]) {
        font.addFont(rootBundle.load('assets/fonts/Archivo-$name.ttf'));
      }
      await font.load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    }
  });
  setUp(() async {
    Get.reset();
    Get.testMode = true;
    await GetStorage().erase();
  });
  tearDown(Get.reset);

  testWidgets('courier sees taken-order alert and stale orders disappear', (
    tester,
  ) async {
    final provider = _ConflictProvider();
    await _pump(tester, const DeliveryOrdersListPage(), provider);
    final card = find.byKey(const ValueKey('available-order-0'));
    final list = find
        .descendant(
          of: find.byType(RefreshIndicator),
          matching: find.byType(Scrollable),
        )
        .first;
    final position = tester.state<ScrollableState>(list).position;
    position.jumpTo(position.maxScrollExtent / 2);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.tap(find.textContaining('Iniciar ruta'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Pedido ya tomado'), findsOneWidget);
    expect(find.textContaining('Otro repartidor ya tomó'), findsOneWidget);
    expect(provider.claims, 1);
    expect(provider.availableLoads, greaterThan(1));
    expect(find.byKey(const ValueKey('available-order-0')), findsNothing);
    await _capture(tester, 'delivery-pedido-tomado');
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'store sees concurrent cancellation without claiming acceptance',
    (tester) async {
      final provider = _ConflictProvider();
      await _pump(tester, const RestaurantOrdersListPage(), provider);
      await tester.tap(find.text('Aceptar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('El pedido cambió'), findsOneWidget);
      expect(find.text('Pedido actualizado'), findsNothing);
      expect(provider.orderLoads, greaterThan(1));
      expect(find.text('Nuevos (0)'), findsOneWidget);
      await _capture(tester, 'comercio-pedido-cambio');
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('customer sees payment rate limit instead of paid confirmation', (
    tester,
  ) async {
    await _pump(
      tester,
      const OrderPaymentPage(orderId: 1, autoApproveTestPayment: false),
      _ConflictProvider(),
    );
    await tester.pump();
    expect(find.textContaining('Demasiados intentos'), findsOneWidget);
    expect(find.textContaining('Espera unos minutos'), findsOneWidget);
    await _capture(tester, 'cliente-pago-limite');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
