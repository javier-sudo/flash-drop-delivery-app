import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:proyecto_app_delivery_gessof/src/models/api_failure.dart';
import 'package:proyecto_app_delivery_gessof/src/models/response_api.dart';
import 'package:proyecto_app_delivery_gessof/src/models/support_ticket.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/account/support_page.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/delivery/orders/list/delivery_orders_list_page.dart';
import 'package:proyecto_app_delivery_gessof/src/data/demo_backend.dart';
import 'package:proyecto_app_delivery_gessof/src/providers/app_provider.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/support_errors.dart';
import 'helpers/test_app.dart';
import 'main_followup_screens_test.dart' as screens;

class _SupportApi extends screens.SupportFake {
  Object? createError;
  Object? detailError;
  Object? replyError;
  Object? submittedOrder;
  int reads = 0;
  Completer<Map<String, dynamic>>? creation;
  @override
  Future<Map<String, dynamic>> createSupportTicket({
    required String role,
    required String category,
    required String description,
    required String idempotencyKey,
    Object? orderId,
  }) async {
    keys.add(idempotencyKey);
    submittedOrder = orderId;
    if (createError != null) throw createError!;
    return creation == null ? ticket() : await creation!.future;
  }

  @override
  Future<Map<String, dynamic>> getSupportTicket(int id) async {
    reads++;
    if (detailError != null) throw detailError!;
    return ticket();
  }

  @override
  Future<Map<String, dynamic>> replySupportTicket(
    int id,
    String message,
  ) async {
    replies++;
    if (replyError != null) throw replyError!;
    if (status == 'RESUELTO') status = 'EN_ATENCION';
    return ticket();
  }
}

class _CourierSupportApi extends FakeProvider {
  @override
  Future<List<Map<String, dynamic>>> getSupportTickets({
    int page = 0,
    int size = 20,
  }) async => [];
}

ApiFailure failure(int status, {String? message, int? existing}) => ApiFailure(
  ResponseApi(
    success: false,
    statusCode: status,
    message: message,
    existingTicketId: existing,
  ),
);

Future<void> _openForm(
  WidgetTester tester,
  _SupportApi api, {
  Object? orderId = 94,
}) async {
  await screens.mount(
    tester,
    SupportPage(role: 'CLIENTE', provider: api, orderId: orderId),
  );
  await tester.tap(find.text('Nuevo reporte'));
  await tester.pumpAndSettle();
  await tester.tap(find.byType(DropdownButtonFormField<SupportCategory>));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Demora del pedido').last);
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byType(TextFormField).last,
    'Descripción de prueba válida.',
  );
  await tester.ensureVisible(find.text('Enviar reporte'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(initTestStorage);
  setUp(() async {
    Get.reset();
    Get.testMode = true;
    await GetStorage().erase();
    final payload = base64Url.encode(
      utf8.encode(jsonEncode({'exp': 4102444800})),
    );
    FlutterSecureStorage.setMockInitialValues({
      'flashdrop_access_token': 'qa.$payload.signature',
    });
  });
  tearDown(Get.reset);

  test(
    '409 parser retains root existingTicketId and does not confuse it with the order ID',
    () {
      final response = apiResponse(
        http.Response(
          jsonEncode({
            'status': 409,
            'message': 'Ya tienes un reporte activo.',
            'existingTicketId': 12,
          }),
          409,
        ),
      );
      expect(response.existingTicketId, 12);
      expect(response.statusCode, 409);
      expect(response.success, isFalse);
      expect(ResponseApi.fromJson(response.toJson()).existingTicketId, 12);
      expect(
        apiResponse(
          http.Response('{"existingTicketId":"invalid"}', 409),
        ).existingTicketId,
        isNull,
      );
    },
  );

  test(
    'support accepts a canonical order UUID without converting or losing it',
    () async {
      const uuid = '550e8400-e29b-41d4-a716-446655440000';
      await http.runWithClient(
        () async {
          await AppProvider().createSupportTicket(
            role: 'CLIENTE',
            category: 'DEMORA',
            description: 'Una descripción de prueba.',
            orderId: uuid,
            idempotencyKey: 'qa-stable-attempt',
          );
        },
        () => MockClient((r) async {
          expect(jsonDecode(r.body)['orderId'], uuid);
          expect(r.headers['idempotency-key'], 'qa-stable-attempt');
          expect(r.headers['authorization'], startsWith('Bearer qa.'));
          return http.Response('{"success":true,"data":{"id":12}}', 201);
        }),
      );
    },
  );

  test(
    'support reference validates public numbers and UUIDs without accepting arbitrary identifiers',
    () {
      expect(supportOrderReference(' FD-94 '), '94');
      expect(supportOrderReference(94), '94');
      expect(
        supportOrderReference('550E8400-E29B-41D4-A716-446655440000'),
        '550e8400-e29b-41d4-a716-446655440000',
      );
      for (final value in [
        null,
        '',
        -1,
        0,
        '0xFF',
        'abc',
        'FD-',
        '1.5',
        '+3',
      ]) {
        expect(supportOrderReference(value), isNull, reason: '$value');
      }
    },
  );

  test('category sets exactly match the backend for all three roles', () {
    final common = {'ACCESO_CUENTA', 'SEGURIDAD', 'OTRO'};
    expect(SupportCategory.forRole('CLIENTE').map((c) => c.code).toSet(), {
      ...common,
      'DEMORA',
      'PEDIDO_NO_LLEGA',
      'PEDIDO_INCORRECTO',
      'COBRO',
    });
    expect(SupportCategory.forRole('REPARTIDOR').map((c) => c.code).toSet(), {
      ...common,
      'PIN_NO_FUNCIONA',
      'CLIENTE_AUSENTE',
      'LOCAL_NO_ENTREGA',
    });
    expect(SupportCategory.forRole('RESTAURANTE').map((c) => c.code).toSet(), {
      ...common,
      'DEMORA',
      'SIN_REPARTIDOR',
    });
    expect(SupportCategory.labelFor('COBRO'), 'Problema con un cobro');
  });

  test('support dates use local time and do not invent missing dates', () {
    const raw = '2026-12-14T14:35:00Z';
    final date = DateTime.parse(raw).toLocal();
    final hour = date.hour.toString().padLeft(2, '0');
    expect(supportDateLabel(raw), contains('$hour:35'));
    expect(supportDateLabel(null), 'Fecha no disponible');
    expect(supportDateLabel('invalid'), 'Fecha no disponible');
  });

  test(
    '400 shows the server validation message while other failures remain safe',
    () {
      expect(
        supportErrorMessage(
          failure(400, message: 'La descripción debe tener 10 caracteres.'),
        ),
        'La descripción debe tener 10 caracteres.',
      );
      expect(
        supportErrorMessage(failure(404)),
        contains('no pertenece a tu cuenta'),
      );
      expect(
        supportErrorMessage(failure(429), operation: SupportOperation.create),
        contains('5 reportes'),
      );
      expect(
        supportErrorMessage(failure(429), operation: SupportOperation.reply),
        contains('20 mensajes'),
      );
      expect(
        supportErrorMessage(failure(500, message: 'SQL password=secret')),
        isNot(contains('secret')),
      );
    },
  );

  testWidgets(
    'list displays category, date and a response badge without exposing an agent',
    (tester) async {
      final api = _SupportApi();
      await screens.mount(
        tester,
        SupportPage(role: 'CLIENTE', provider: api),
        scale: 1.6,
      );
      expect(find.text('Mis reportes'), findsOneWidget);
      expect(find.text('Demora del pedido'), findsOneWidget);
      expect(
        find.text('Creado: ${supportDateLabel('2026-12-14T14:35:00Z')}'),
        findsOneWidget,
      );
      expect(find.text('Tienes una respuesta'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'courier can open support from the route toolbar without confirming pickup',
    (tester) async {
      DemoBackend.instance.reset(seed: true);
      Get.put<AppProvider>(_CourierSupportApi());
      await screens.mount(tester, const DeliveryOrdersListPage());
      expect(find.byTooltip('Ayuda y soporte'), findsOneWidget);
      await tester.tap(find.byTooltip('Ayuda y soporte'));
      await tester.pumpAndSettle();
      expect(find.text('Mis reportes'), findsOneWidget);
      expect(find.text('Confirmar retiro'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('409 opens the existing report instead of creating a duplicate', (
    tester,
  ) async {
    final api = _SupportApi()..createError = failure(409, existing: 7);
    await _openForm(tester, api);
    await tester.tap(find.text('Enviar reporte'));
    await tester.pumpAndSettle();
    expect(api.keys, hasLength(1));
    expect(api.reads, 1);
    expect(find.text('Estamos revisando tu consulta.'), findsOneWidget);
    expect(find.text('Enviar reporte'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a report opened from a UUID order keeps the association', (
    tester,
  ) async {
    const uuid = '550e8400-e29b-41d4-a716-446655440000';
    final api = _SupportApi();
    await _openForm(tester, api, orderId: uuid);
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller!
          .text,
      uuid,
    );
    await tester.tap(find.text('Enviar reporte'));
    await tester.pumpAndSettle();
    expect(api.submittedOrder, uuid);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    '400 creation preserves description and displays the backend message',
    (tester) async {
      final api = _SupportApi()
        ..createError = failure(
          400,
          message: 'El pedido no corresponde al rol seleccionado.',
        );
      await _openForm(tester, api);
      await tester.tap(find.text('Enviar reporte'));
      await tester.pumpAndSettle();
      expect(
        find.text('El pedido no corresponde al rol seleccionado.'),
        findsOneWidget,
      );
      expect(find.text('Descripción de prueba válida.'), findsOneWidget);
      expect(api.keys, hasLength(1));
      expect(api.reads, 0);
    },
  );

  testWidgets(
    '409 without an existing ID preserves the form and explains the conflict',
    (tester) async {
      final api = _SupportApi()
        ..createError = failure(409, message: 'Ya existe un reporte activo.');
      await _openForm(tester, api);
      await tester.tap(find.text('Enviar reporte'));
      await tester.pumpAndSettle();
      expect(find.text('Ya existe un reporte activo.'), findsOneWidget);
      expect(find.text('Descripción de prueba válida.'), findsOneWidget);
      expect(api.reads, 0);
    },
  );

  testWidgets('a double tap while creation is pending sends exactly one POST', (
    tester,
  ) async {
    final api = _SupportApi()..creation = Completer<Map<String, dynamic>>();
    await _openForm(tester, api);
    await tester.tap(find.text('Enviar reporte'));
    await tester.tap(find.text('Enviar reporte'));
    await tester.pump();
    expect(api.keys, hasLength(1));
    api.creation!.complete(api.ticket());
    await tester.pumpAndSettle();
    expect(api.reads, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('detail supports pull-to-refresh and labels message dates', (
    tester,
  ) async {
    final api = _SupportApi();
    await screens.mount(tester, SupportTicketPage(id: 7, provider: api));
    expect(find.text(supportDateLabel('2026-12-14T14:40:00Z')), findsOneWidget);
    final refresh = tester.state<RefreshIndicatorState>(
      find.byType(RefreshIndicator),
    );
    final future = refresh.show();
    await tester.pumpAndSettle();
    await future;
    expect(api.reads, 2);
    expect(find.text('Tienes una respuesta'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    '404 after refresh removes stale conversation and reply controls',
    (tester) async {
      final api = _SupportApi();
      await screens.mount(tester, SupportTicketPage(id: 7, provider: api));
      api.detailError = failure(404);
      await tester.tap(find.byTooltip('Actualizar conversación'));
      await tester.pumpAndSettle();
      expect(find.textContaining('no pertenece a tu cuenta'), findsOneWidget);
      expect(find.text('Estamos revisando tu consulta.'), findsNothing);
      expect(find.text('Enviar respuesta'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final code in [400, 409, 429]) {
    testWidgets('reply error $code remains visible after state reconciliation', (
      tester,
    ) async {
      final message = code == 429
          ? 'Alcanzaste el límite de 20 mensajes por hora. Espera antes de volver a enviar.'
          : code == 409
          ? 'El plazo de 7 días para responder venció.'
          : 'El mensaje no contiene texto válido.';
      final api = _SupportApi()..replyError = failure(code, message: message);
      await screens.mount(tester, SupportTicketPage(id: 7, provider: api));
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'Respuesta de prueba.');
      await tester.ensureVisible(find.text('Enviar respuesta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar respuesta'));
      await tester.pumpAndSettle();
      expect(api.reads, 2);
      expect(api.replies, 1);
      expect(find.text(message), findsOneWidget);
      expect(find.text('Respuesta de prueba.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    'replying to a resolved report reflects the reopened state returned by the server',
    (tester) async {
      final api = _SupportApi()..status = 'RESUELTO';
      await screens.mount(tester, SupportTicketPage(id: 7, provider: api));
      expect(find.textContaining('7 días'), findsOneWidget);
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'Reabro mi consulta.');
      await tester.ensureVisible(find.text('Enviar respuesta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar respuesta'));
      await tester.pumpAndSettle();
      expect(find.text('En atención'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'closed report offers a new report with the same role and order',
    (tester) async {
      final api = _SupportApi()..status = 'CERRADO';
      await screens.mount(
        tester,
        SupportTicketPage(id: 7, provider: api, role: 'RESTAURANTE'),
      );
      expect(find.text('Enviar respuesta'), findsNothing);
      await tester.ensureVisible(find.text('Crear otro reporte'));
      await tester.tap(find.text('Crear otro reporte'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        '94',
      );
      await tester.tap(find.byType(DropdownButtonFormField<SupportCategory>));
      await tester.pumpAndSettle();
      expect(find.text('Pedido sin repartidor'), findsOneWidget);
      expect(find.text('Problema con un cobro'), findsNothing);
    },
  );
}
