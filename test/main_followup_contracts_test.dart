import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:proyecto_app_delivery_gessof/src/models/api_failure.dart';
import 'package:proyecto_app_delivery_gessof/src/models/support_ticket.dart';
import 'package:proyecto_app_delivery_gessof/src/providers/app_provider.dart';
import 'package:proyecto_app_delivery_gessof/src/services/local_notifications_service.dart';
import 'package:proyecto_app_delivery_gessof/src/services/notifications/notice_store.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/payment_status.dart';
import 'helpers/test_app.dart';

void main() {
  setUpAll(initTestStorage);
  setUp(() async {
    await GetStorage().erase();
    final payload = base64Url.encode(
      utf8.encode(jsonEncode({'exp': 4102444800})),
    );
    FlutterSecureStorage.setMockInitialValues({
      'flashdrop_access_token': 'qa.$payload.signature',
    });
    NoticeStore.instance = MemoryNoticeStore();
  });

  test(
    'filtered order list sends status and explicit zero-based pagination, not user identity',
    () async {
      final client = MockClient((r) async {
        expect(r.headers['authorization'], startsWith('Bearer qa.'));
        expect(r.url.path, '/api/orders');
        expect(r.url.queryParameters, {
          'view': 'restaurant',
          'status': 'Cancelado,Rechazado',
          'page': '1',
          'size': '30',
        });
        return http.Response('{"success":true,"data":[{"id":31}]}', 200);
      });
      await http.runWithClient(() async {
        expect(
          await AppProvider().getOrders(
            view: 'restaurant',
            statuses: ['Cancelado', 'Rechazado'],
            page: 1,
            size: 30,
          ),
          [
            {'id': 31},
          ],
        );
      }, () => client);
    },
  );

  test(
    'unfiltered listing stays compatible and page validation makes no request',
    () async {
      var calls = 0;
      final client = MockClient((r) async {
        calls++;
        expect(r.url.queryParameters, {'view': 'client'});
        return http.Response('[]', 200);
      });
      await http.runWithClient(() async {
        final api = AppProvider();
        await api.getOrders(view: 'client');
        await expectLater(api.getOrders(page: 1), throwsFormatException);
        await expectLater(api.getOrders(size: 101), throwsFormatException);
        await expectLater(
          api.getOrders(size: 30, page: -1),
          throwsFormatException,
        );
        await expectLater(api.getOrders(size: 0), throwsFormatException);
      }, () => client);
      expect(calls, 1);
    },
  );

  test('product images larger than 2 MB fail before network upload', () async {
    var calls = 0;
    await http.runWithClient(
      () async {
        await expectLater(
          AppProvider().uploadMyProductImage(
            XFile.fromData(Uint8List(2 * 1024 * 1024 + 1), name: 'large.jpg'),
          ),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('2 MB'),
            ),
          ),
        );
      },
      () => MockClient((_) async {
        calls++;
        return http.Response('{}', 200);
      }),
    );
    expect(calls, 0);
  });

  test(
    'product image at exactly 2 MB uploads authenticated multipart and preserves object key',
    () async {
      final bytes = Uint8List(2 * 1024 * 1024)..setAll(0, [255, 216, 255]);
      await http.runWithClient(
        () async {
          final key = await AppProvider().uploadMyProductImage(
            XFile.fromData(bytes, name: 'valid.jpg'),
          );
          expect(key, 'products/qa.jpg');
        },
        () => MockClient((r) async {
          expect(r.url.path, '/api/catalog/my/products/image');
          expect(r.headers['authorization'], startsWith('Bearer qa.'));
          expect(r.headers['content-type'], startsWith('multipart/form-data;'));
          return http.Response('{"objectKey":"products/qa.jpg"}', 200);
        }),
      );
    },
  );

  test('rejection sends reasonCode and trimmed optional reasonText', () async {
    await http.runWithClient(
      () async {
        final result = await AppProvider().rejectOrder(
          94,
          reasonCode: 'OTRO',
          reasonText: '  QA motivo  ',
        );
        expect(result.success, isTrue);
      },
      () => MockClient((r) async {
        expect('${r.method} ${r.url.path}', 'PUT /api/orders/94/status');
        expect(jsonDecode(r.body), {
          'status': 'Rechazado',
          'reasonCode': 'OTRO',
          'reasonText': 'QA motivo',
        });
        return http.Response('{"success":true}', 200);
      }),
    );
  });

  test(
    'support uses only public authenticated endpoints and a stable creation key',
    () async {
      final requests = <http.Request>[];
      await http.runWithClient(
        () async {
          final api = AppProvider();
          await api.getSupportTickets(page: 1);
          await api.createSupportTicket(
            role: 'CLIENTE',
            category: 'COBRO',
            description: '  Un cobro de prueba  ',
            orderId: 94,
            idempotencyKey: 'qa-attempt-1',
          );
          await api.getSupportTicket(1);
          await api.replySupportTicket(1, '  Mi respuesta  ');
        },
        () => MockClient((r) async {
          requests.add(r);
          expect(r.headers['authorization'], startsWith('Bearer qa.'));
          expect(r.headers.containsKey('x-internal-api-key'), isFalse);
          return http.Response(
            r.method == 'GET' && r.url.path.endsWith('/tickets')
                ? '{"data":[]}'
                : '{"data":{"id":1}}',
            r.method == 'POST' ? 201 : 200,
          );
        }),
      );
      expect(requests.map((r) => '${r.method} ${r.url.path}'), [
        'GET /api/support/tickets',
        'POST /api/support/tickets',
        'GET /api/support/tickets/1',
        'POST /api/support/tickets/1/messages',
      ]);
      expect(requests[0].url.queryParameters, {'page': '1', 'size': '20'});
      expect(requests[1].headers['idempotency-key'], 'qa-attempt-1');
      expect(jsonDecode(requests[1].body), {
        'as': 'CLIENTE',
        'category': 'COBRO',
        'description': 'Un cobro de prueba',
        'orderId': '94',
      });
      expect(jsonDecode(requests[3].body), {'body': 'Mi respuesta'});
    },
  );

  test(
    '429 from support is preserved and a POST is not automatically repeated',
    () async {
      var count = 0;
      await http.runWithClient(
        () async {
          await expectLater(
            AppProvider().replySupportTicket(1, 'QA respuesta'),
            throwsA(
              isA<ApiFailure>().having(
                (e) => e.response.statusCode,
                'status',
                429,
              ),
            ),
          );
        },
        () => MockClient((_) async {
          count++;
          return http.Response('{"message":"Límite"}', 429);
        }),
      );
      expect(count, 1);
    },
  );

  test('support categories follow the backend role and order requirements', () {
    final client = SupportCategory.forRole('CLIENTE');
    final courier = SupportCategory.forRole('REPARTIDOR');
    final store = SupportCategory.forRole('RESTAURANTE');
    expect(client.any((c) => c.code == 'COBRO'), isTrue);
    expect(courier.any((c) => c.code == 'PIN_NO_FUNCIONA'), isTrue);
    expect(store.any((c) => c.code == 'SIN_REPARTIDOR'), isTrue);
    expect(store.any((c) => c.code == 'COBRO'), isFalse);
    expect(courier.any((c) => c.code == 'DEMORA'), isFalse);
    expect(client.singleWhere((c) => c.code == 'OTRO').requiresOrder, isFalse);
    expect(client.singleWhere((c) => c.code == 'DEMORA').requiresOrder, isTrue);
    expect(SupportCategory.forRole('ADMINISTRADOR'), isEmpty);
  });

  test(
    'support text matches backend boundaries and rejects control characters and HTML',
    () {
      for (final value in [
        '',
        'corto',
        'x' * 1001,
        'texto <script>',
        'texto\u0001invalido',
      ]) {
        expect(validateSupportText(value), isNotNull);
      }
      expect(validateSupportText('x' * 1000), isNull);
      expect(validateSupportText('texto válido\nsegunda línea'), isNull);
      expect(validateSupportText('ok', minimum: 2), isNull);
      expect(validateSupportText('x', minimum: 2), isNotNull);
    },
  );

  test(
    'refund captions distinguish pending, failed and completed without inventing a refund',
    () {
      expect(refundMessage('PENDIENTE'), contains('Todavía no'));
      expect(refundMessage('HECHO'), contains('registrada'));
      expect(refundMessage('FALLIDO'), contains('soporte'));
      expect(refundMessage(null), isNull);
      expect(refundMessage('UNKNOWN'), isNull);
      expect(
        cancellationExplanation('NO_STORE_RESPONSE'),
        contains('no aceptó'),
      );
      expect(cancellationExplanation('PAGO_VENCIDO'), contains('pagar'));
    },
  );

  test(
    'partial store observation preserves other orders for later cancellation alerts',
    () async {
      final notices = LocalNotificationsService.instance;
      await notices.observeStore([
        {'id': 1, 'status': 'Nuevo pedido'},
        {'id': 2, 'status': 'Preparando'},
      ], notify: false);
      await notices.observeStore(
        [
          {'id': 1, 'status': 'Preparando'},
        ],
        notify: false,
        partial: true,
      );
      final state = await NoticeStore.instance.readState('store');
      expect(state?['statuses'], {'1': 'Preparando', '2': 'Preparando'});
      await notices.observeStore([
        {'id': 1, 'status': 'Preparando'},
        {'id': 2, 'status': 'Cancelado'},
      ], notify: false);
      expect(
        (await NoticeStore.instance.readState('store'))?['statuses']['2'],
        'Cancelado',
      );
    },
  );
}
