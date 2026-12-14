import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:proyecto_app_delivery_gessof/src/controllers/catalog_controller.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/client/products/list/client_products_list_page.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/client/orders/list/client_orders_list_widget.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/client/orders/payment_page.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/roles/roles_page.dart';
import 'package:proyecto_app_delivery_gessof/src/providers/app_provider.dart';
import 'package:proyecto_app_delivery_gessof/src/theme/client_theme.dart';

import 'helpers/test_app.dart';

Future<void> _captureOrders(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('CAPTURE_CLIENT_QA')) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const Key('orders-preview')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2.75);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final directory = await Directory(
        'build/qa-client',
      ).create(recursive: true);
      await File(
        '${directory.path}/$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

class _ClientQaApi extends AppProvider {
  int resolutions = 0;
  String paymentUrl = 'fake://flashdrop-pay/qa-expired';

  @override
  Future<List<Map<String, dynamic>>> getOrders({
    String? view,
    List<String>? statuses,
    int? page,
    int? size,
  }) async => [
    for (final entry in [
      (1, 'Pendiente de pago'),
      (2, 'Nuevo pedido'),
      (3, 'Entregado'),
      (4, 'Cancelado'),
    ])
      {
        'id': entry.$1,
        'code': 'FD-${entry.$1}',
        'status': entry.$2,
        'restaurantName': 'Comercio QA ${entry.$1}',
        'total': 13490,
        'createdAt': '2026-11-26T15:00:00Z',
      },
  ];

  @override
  Future<Map<String, dynamic>> getPayment(Object orderId) async => {
    'orderStatus': 'Pendiente de pago',
    'paymentStatus': 'PENDIENTE',
    'paymentUrl': paymentUrl,
    'paymentExpiresAt': '2020-01-02T12:30:00Z',
  };

  @override
  Future<Map<String, dynamic>> resolveTestPayment(
    String transactionId,
    bool approved,
  ) async {
    resolutions++;
    return {};
  }
}

void main() {
  setUpAll(() async {
    await initTestStorage();
    if (const bool.fromEnvironment('CAPTURE_CLIENT_QA')) {
      final fonts = FontLoader('Archivo');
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
        fonts.addFont(rootBundle.load('assets/fonts/Archivo-$name.ttf'));
      }
      await fonts.load();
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

  testWidgets(
    'unpaid orders have their own filter and are not counted as in progress',
    (tester) async {
      final api = _ClientQaApi();
      Get.put<AppProvider>(api);
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const RepaintBoundary(
          key: Key('orders-preview'),
          child: GetMaterialApp(
            home: ClientTheme(child: Scaffold(body: ClientOrdersListWidget())),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('En curso · 1'), findsOneWidget);
      expect(find.text('Por pagar · 1'), findsOneWidget);
      await _captureOrders(tester, 'todos');
      await tester.tap(find.text('En curso · 1'));
      await tester.pumpAndSettle();
      expect(find.text('Comercio QA 1'), findsNothing);
      expect(find.text('Comercio QA 2'), findsOneWidget);
      await tester.ensureVisible(find.text('Por pagar · 1'));
      await tester.tap(find.text('Por pagar · 1'));
      await tester.pumpAndSettle();
      expect(find.text('Comercio QA 1'), findsOneWidget);
      expect(find.text('Comercio QA 2'), findsNothing);
      expect(find.text('Revisar pago'), findsOneWidget);
      expect(find.text('Cancelado'), findsNothing);
      expect(api.resolutions, 0);
      await _captureOrders(tester, 'por-pagar');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'each role has a separately named accessible button that navigates',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await GetStorage().write('user', {
          'id': 'qa-user',
          'name': 'Prueba',
          'email': 'qa@example.test',
          'phone': '',
          'roles': [
            {'id': '1', 'name': 'Cliente', 'route': '/qa-client'},
            {'id': '2', 'name': 'Restaurante', 'route': '/qa-store'},
          ],
        });
        await tester.pumpWidget(
          GetMaterialApp(
            home: RolesPage(),
            getPages: [
              GetPage(
                name: '/qa-client',
                page: () => const Scaffold(body: Text('Cliente QA')),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();
        final role = find.bySemanticsLabel('Entrar como Cliente');
        expect(role, findsOneWidget);
        expect(
          tester
              .getSemantics(role)
              .getSemanticsData()
              .hasFlag(SemanticsFlag.isButton),
          isTrue,
        );
        await tester.tap(role);
        await tester.pumpAndSettle();
        expect(find.text('Cliente QA'), findsOneWidget);
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'client header exposes separate address search and cart actions',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await GetStorage().write('delivery_address', {
          'address': 'Direccion QA',
          'lat': -33.45,
          'lng': -70.66,
          'commune': 'Providencia',
        });
        await pumpPage(
          tester,
          Builder(
            builder: (_) {
              if (!Get.isRegistered<CatalogController>()) {
                Get.put(CatalogController(provider: Get.find<AppProvider>()));
              }
              return ClientProductsListPage();
            },
          ),
        );
        for (final label in [
          'Cambiar dirección de entrega',
          'Buscar comercios o productos',
          'Ver carrito',
        ]) {
          final action = find.bySemanticsLabel(label);
          expect(action, findsOneWidget);
          expect(
            tester
                .getSemantics(action)
                .getSemanticsData()
                .hasAction(SemanticsAction.tap),
            isTrue,
          );
        }
        await tester.tap(find.bySemanticsLabel('Ver carrito'));
        await tester.pumpAndSettle();
        expect(find.text('Aún no agregas nada'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'expired simulated payment has a readable deadline and no approval action',
    (tester) async {
      final api = _ClientQaApi();
      await tester.pumpWidget(
        GetMaterialApp(
          home: OrderPaymentPage(
            orderId: 1,
            provider: api,
            autoApproveTestPayment: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pago vencido'), findsOneWidget);
      expect(find.text('Pago de prueba'), findsOneWidget);
      expect(
        find.textContaining(
          RegExp(r'Venci\u00f3: \d{2}/\d{2}/\d{4} \d{2}:\d{2}'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('2020-01-02'), findsNothing);
      expect(find.text('Aprobar pago de prueba'), findsNothing);
      expect(api.resolutions, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('payment refresh has one accessible name', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        GetMaterialApp(
          home: OrderPaymentPage(
            orderId: 1,
            provider: _ClientQaApi(),
            autoApproveTestPayment: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Actualizar pago'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
    'QA configuration never labels a real payment URL as a test payment',
    (tester) async {
      final api = _ClientQaApi()
        ..paymentUrl = 'https://payments.example.test/checkout';
      await tester.pumpWidget(
        GetMaterialApp(
          home: OrderPaymentPage(
            orderId: 1,
            provider: api,
            autoApproveTestPayment: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pago del pedido'), findsOneWidget);
      expect(find.text('Pedido de prueba'), findsNothing);
      expect(api.resolutions, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
