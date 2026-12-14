import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:proyecto_app_delivery_gessof/src/models/api_failure.dart';
import 'package:proyecto_app_delivery_gessof/src/models/response_api.dart';
import 'package:proyecto_app_delivery_gessof/src/models/support_ticket.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/account/support_page.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/client/orders/payment_page.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/restaurant/orders/list/restaurant_orders_list_page.dart';
import 'package:proyecto_app_delivery_gessof/src/providers/app_provider.dart';
import 'package:proyecto_app_delivery_gessof/src/theme/app_theme.dart';
import 'package:proyecto_app_delivery_gessof/src/widgets/order_rejection_dialog.dart';
import 'helpers/test_app.dart';

class SupportFake extends AppProvider {
  final keys = <String>[];
  final pages = <int>[];
  bool failCreation = false;
  bool failReply = false;
  bool many = false;
  int replies = 0;
  String status = 'ESPERANDO_USUARIO';
  Map<String, dynamic> ticket() => {
    'id': 7,
    'code': 'SOP-7',
    'orderCode': 'FD-94',
    'status': status,
    'category': 'DEMORA',
    'createdAt': '2026-12-14T14:35:00Z',
    'orderId': 94,
    'description': 'Consulta de prueba sobre el pedido.',
    'messages': [
      {
        'id': 1,
        'fromSupport': true,
        'body': 'Estamos revisando tu consulta.',
        'createdAt': '2026-12-14T14:40:00Z',
      },
      if (replies > 0 && !failReply)
        {'id': 2, 'fromSupport': false, 'body': 'Muchas gracias.'},
    ],
  };
  @override
  Future<List<Map<String, dynamic>>> getSupportTickets({
    int page = 0,
    int size = 20,
  }) async {
    pages.add(page);
    if (!many) return [ticket()];
    return [
      for (var i = page * 20; i < (page == 0 ? 20 : 21); i++)
        {...ticket(), 'id': i + 1, 'code': 'SOP-${i + 1}'},
    ];
  }

  @override
  Future<Map<String, dynamic>> getSupportTicket(int id) async => ticket();
  @override
  Future<Map<String, dynamic>> createSupportTicket({
    required String role,
    required String category,
    required String description,
    required String idempotencyKey,
    Object? orderId,
  }) async {
    keys.add(idempotencyKey);
    if (failCreation) {
      failCreation = false;
      throw TimeoutException('QA');
    }
    return ticket();
  }

  @override
  Future<Map<String, dynamic>> replySupportTicket(
    int id,
    String message,
  ) async {
    replies++;
    if (failReply) throw TimeoutException('QA');
    return ticket();
  }
}

class PaymentFake extends AppProvider {
  bool expired = false;
  bool refund = false;
  int loads = 0;
  @override
  Future<Map<String, dynamic>> getPayment(Object orderId) async {
    loads++;
    return {
      'paymentStatus': refund ? 'APROBADO' : 'PENDIENTE',
      'orderStatus': refund
          ? 'Cancelado'
          : expired
          ? 'Cancelado'
          : 'Pendiente de pago',
      'paymentUrl': 'fake://flashdrop-pay/qa-test',
      'paymentExpiresAt': DateTime.now()
          .add(Duration(minutes: expired ? -1 : 10))
          .toIso8601String(),
      if (refund) 'refundStatus': loads == 1 ? 'PENDIENTE' : 'HECHO',
    };
  }

  @override
  Future<Map<String, dynamic>> resolveTestPayment(
    String transactionId,
    bool approved,
  ) async {
    expired = true;
    throw ApiFailure(ResponseApi(success: false, statusCode: 400));
  }
}

class HistoryFake extends FakeProvider {
  final historyPages = <int>[];
  List<String>? activeFilter;
  bool failNextPage = true;
  @override
  Future<List<Map<String, dynamic>>> getOrders({
    String? view,
    List<String>? statuses,
    int? page,
    int? size,
  }) async {
    if (size == null) {
      activeFilter = statuses;
      return [];
    }
    historyPages.add(page!);
    if (page == 1 && failNextPage) {
      failNextPage = false;
      throw ApiFailure(ResponseApi(success: false, statusCode: 503));
    }
    return [
      for (var i = page * size; i < (page == 0 ? 30 : 31); i++)
        {
          'id': 100 + i,
          'code': 'FD-${100 + i}',
          'status': 'Entregado',
          'clientName': 'Cliente QA',
          'total': 1000,
          'restaurantName': 'Comercio QA',
        },
    ];
  }

  @override
  Future<Map<String, dynamic>> getMyRestaurant() async => {
    'id': 2,
    'name': 'Comercio QA',
    'open': true,
  };
}

Future<void> mount(WidgetTester tester, Widget page, {double scale = 1}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  var theme = AppTheme.light();
  if (const bool.fromEnvironment('CAPTURE_MAIN_FOLLOWUP')) {
    final buttonStyle = theme.filledButtonTheme.style!;
    theme = theme.copyWith(
      appBarTheme: theme.appBarTheme.copyWith(
        titleTextStyle: theme.appBarTheme.titleTextStyle!.copyWith(
          fontFamily: 'Roboto',
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: buttonStyle.copyWith(
          textStyle: WidgetStatePropertyAll(
            buttonStyle.textStyle!.resolve({})!.copyWith(fontFamily: 'Roboto'),
          ),
        ),
      ),
    );
  }
  await tester.pumpWidget(
    GetMaterialApp(
      theme: theme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: RepaintBoundary(
          key: const Key('main-followup-preview'),
          child: child!,
        ),
      ),
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> capture(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('CAPTURE_MAIN_FOLLOWUP')) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const Key('main-followup-preview')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final directory = await Directory(
      'build/qa-main-1.0.63',
    ).create(recursive: true);
    await File(
      '${directory.path}/$name.png',
    ).writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUpAll(() async {
    await initTestStorage();
    if (const bool.fromEnvironment('CAPTURE_MAIN_FOLLOWUP')) {
      final directory = File(Platform.resolvedExecutable).parent.parent.parent;
      for (final family in ['Roboto']) {
        final fonts = FontLoader(family);
        for (final weight in ['regular', 'medium', 'bold']) {
          fonts.addFont(
            File(
              '${directory.path}/material_fonts/roboto-$weight.ttf',
            ).readAsBytes().then(ByteData.sublistView),
          );
        }
        await fonts.load();
      }
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    }
  });
  setUp(() {
    Get.reset();
    Get.testMode = true;
  });
  tearDown(Get.reset);

  testWidgets(
    'support lists reports and shows the support conversation at large text',
    (tester) async {
      final api = SupportFake();
      await mount(
        tester,
        SupportPage(role: 'CLIENTE', provider: api),
        scale: 1.6,
      );
      expect(find.text('SOP-7'), findsOneWidget);
      await capture(tester, 'soporte-listado-v164');
      await tester.tap(find.text('SOP-7'));
      await tester.pumpAndSettle();
      expect(find.text('Esperando tu respuesta'), findsOneWidget);
      expect(find.text('Estamos revisando tu consulta.'), findsOneWidget);
      await capture(tester, 'soporte-conversacion');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'report retry after lost response reuses the key and preserves the form',
    (tester) async {
      final api = SupportFake()..failCreation = true;
      await mount(
        tester,
        SupportPage(role: 'CLIENTE', provider: api, orderId: 94),
      );
      await tester.tap(find.text('Nuevo reporte'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byType(DropdownButtonFormField<SupportCategory>).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Demora del pedido').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).last,
        'Una consulta de prueba completa.',
      );
      await tester.ensureVisible(find.text('Enviar reporte'));
      await tester.tap(find.text('Enviar reporte'));
      await tester.pumpAndSettle();
      expect(api.keys, hasLength(1));
      expect(find.text('Una consulta de prueba completa.'), findsOneWidget);
      await tester.ensureVisible(find.text('Enviar reporte'));
      await tester.tap(find.text('Enviar reporte'));
      await tester.pumpAndSettle();
      expect(api.keys, hasLength(2));
      expect(api.keys[0], api.keys[1]);
      expect(find.text('Estamos revisando tu consulta.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a missing order is validated before report submission', (
    tester,
  ) async {
    final api = SupportFake();
    await mount(tester, SupportPage(role: 'CLIENTE', provider: api));
    await tester.tap(find.text('Nuevo reporte'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byType(DropdownButtonFormField<SupportCategory>).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Demora del pedido').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).last,
      'Una consulta de prueba completa.',
    );
    await tester.tap(find.text('Enviar reporte'));
    await tester.pumpAndSettle();
    expect(find.text('Ingresa el número del pedido.'), findsOneWidget);
    expect(api.keys, isEmpty);
  });

  testWidgets('closed reports are read-only', (tester) async {
    final api = SupportFake()..status = 'CERRADO';
    await mount(tester, SupportTicketPage(id: 7, provider: api));
    expect(find.text('Cerrado'), findsOneWidget);
    expect(find.text('Enviar respuesta'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'support loads the next page without dropping the existing reports',
    (tester) async {
      final api = SupportFake()..many = true;
      await mount(tester, SupportPage(role: 'CLIENTE', provider: api));
      final scroll = find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Cargar más'),
        400,
        scrollable: scroll,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cargar más'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('SOP-21'),
        200,
        scrollable: scroll,
      );
      expect(api.pages, [0, 1]);
      expect(find.text('SOP-21'), findsOneWidget);
      expect(find.text('Cargar más'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('SOP-1'),
        -600,
        scrollable: scroll,
      );
      expect(find.text('SOP-1'), findsOneWidget);
    },
  );

  testWidgets(
    'support accepts a reply and displays the confirmed conversation',
    (tester) async {
      final api = SupportFake()..status = 'RESUELTO';
      await mount(tester, SupportTicketPage(id: 7, provider: api));
      await tester.enterText(find.byType(TextField), 'Muchas gracias.');
      await tester.ensureVisible(find.text('Enviar respuesta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar respuesta'));
      await tester.pumpAndSettle();
      expect(api.replies, 1);
      expect(find.text('Muchas gracias.'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('lost reply response does not silently resend on the next tap', (
    tester,
  ) async {
    final api = SupportFake()..failReply = true;
    await mount(tester, SupportTicketPage(id: 7, provider: api));
    await tester.enterText(find.byType(TextField), 'Muchas gracias.');
    await tester.ensureVisible(find.text('Enviar respuesta'));
    await tester.tap(find.text('Enviar respuesta'));
    await tester.pumpAndSettle();
    expect(api.replies, 1);
    await tester.scrollUntilVisible(
      find.text('Enviar respuesta'),
      300,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first,
    );
    final button = tester.widget<FilledButton>(
      find
          .ancestor(
            of: find.text('Enviar respuesta'),
            matching: find.byWidgetPredicate((w) => w is FilledButton),
          )
          .first,
    );
    expect(button.onPressed, isNull);
    expect(find.text('Muchas gracias.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'payment 400 re-reads server state and removes stale payment actions',
    (tester) async {
      final api = PaymentFake();
      await mount(
        tester,
        OrderPaymentPage(
          orderId: 94,
          provider: api,
          autoApproveTestPayment: false,
        ),
      );
      await tester.tap(find.text('Aprobar pago de prueba'));
      await tester.pumpAndSettle();
      expect(api.loads, 2);
      expect(find.text('Pago vencido'), findsOneWidget);
      expect(find.text('Aprobar pago de prueba'), findsNothing);
      expect(find.text('Reintentar pago'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('refund keeps polling until HECHO and labels simulated money', (
    tester,
  ) async {
    final api = PaymentFake()..refund = true;
    await mount(
      tester,
      OrderPaymentPage(
        orderId: 94,
        provider: api,
        autoApproveTestPayment: false,
      ),
      scale: 1.6,
    );
    expect(find.textContaining('Devolución pendiente'), findsOneWidget);
    await capture(tester, 'devolucion-pendiente');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.textContaining('Devolución registrada'), findsOneWidget);
    expect(
      find.textContaining('no representan movimientos bancarios reales'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('rejection requires a reason and OTRO requires an explanation', (
    tester,
  ) async {
    await mount(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showDialog<OrderRejection>(
            context: context,
            builder: (_) => const OrderRejectionDialog(),
          ),
          child: const Text('Abrir rechazo'),
        ),
      ),
      scale: 1.6,
    );
    await tester.tap(find.text('Abrir rechazo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rechazar'));
    await tester.pumpAndSettle();
    expect(find.text('Selecciona un motivo.'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Otro motivo').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rechazar'));
    await tester.pumpAndSettle();
    expect(find.text('Describe el motivo del rechazo.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'store loads only active orders and paginates history, preserving rows after failure',
    (tester) async {
      final api = HistoryFake();
      Get.put<AppProvider>(api);
      await mount(tester, const RestaurantOrdersListPage());
      expect(api.activeFilter, [
        'Nuevo pedido',
        'Preparando',
        'Listo para retiro',
        'Retirado',
      ]);
      await tester.ensureVisible(find.text('Entregados'));
      await tester.tap(find.text('Entregados'));
      await tester.pumpAndSettle();
      expect(api.historyPages, [0]);
      final scroll = find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Cargar más'),
        600,
        scrollable: scroll,
      );
      await tester.tap(find.text('Cargar más'));
      await tester.pumpAndSettle();
      expect(api.historyPages, [0, 1]);
      expect(find.text('Reintentar'), findsOneWidget);
      await tester.ensureVisible(find.text('Reintentar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(api.historyPages, [0, 1, 1]);
      await tester.scrollUntilVisible(
        find.text('Pedido FD-130'),
        300,
        scrollable: scroll,
      );
      expect(find.text('Cargar más'), findsNothing);
      expect(find.text('Pedido FD-130'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
