import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/delivery/home/delivery_home_page.dart';
import 'package:proyecto_app_delivery_gessof/src/providers/app_provider.dart';
import 'package:proyecto_app_delivery_gessof/src/theme/app_theme.dart';
import 'helpers/test_app.dart';

class HistoryApi extends AppProvider {
  HistoryApi(this.rows);
  List<Map<String, dynamic>> rows;
  int calls = 0;
  bool fail = false;
  @override
  Future<List<Map<String, dynamic>>> getDeliveryRoutes() async {
    calls++;
    if (fail) throw StateError('offline');
    return rows;
  }
}

Map<String, dynamic> route(
  int orderId, {
  String? code,
  String? name,
  Object? total,
  String status = 'Entregado',
}) => {
  'id': orderId + 1000,
  'orderId': orderId,
  'status': status,
  'code': code,
  'restaurantName': name,
  'total': total,
  'deliveryAddress': 'Direccion de prueba',
};

void main() {
  setUpAll(() async {
    await initTestStorage();
    if (const bool.fromEnvironment('CAPTURE_DELIVERY_QA')) {
      final font = FontLoader('Archivo');
      for (final weight in ['Regular', 'Bold', 'Black']) {
        font.addFont(rootBundle.load('assets/fonts/Archivo-$weight.ttf'));
      }
      await font.load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    }
  });

  test(
    'provider conserva campos aditivos PR122 y autentica una sola consulta',
    () async {
      final payload = base64Url.encode(
        utf8.encode(jsonEncode({'exp': 4102444800})),
      );
      FlutterSecureStorage.setMockInitialValues({
        'flashdrop_access_token': 'test.$payload.signature',
      });
      var calls = 0;
      final rows = [
        route(124, code: 'FD-124', name: 'Urban Burger', total: 15990),
      ];
      final client = MockClient((request) async {
        calls++;
        expect(request.url.path, '/api/delivery/routes');
        expect(request.headers['Authorization'], startsWith('Bearer test.'));
        return http.Response(jsonEncode({'data': rows}), 200);
      });
      final result = await http.runWithClient(
        () => AppProvider().getDeliveryRoutes(),
        () => client,
      );
      expect(result, rows);
      expect(calls, 1);
    },
  );

  testWidgets('cero informado es valido y no se confunde con monto ausente', (
    tester,
  ) async {
    final api = HistoryApi([route(1, total: 0)]);
    await tester.pumpWidget(
      MaterialApp(home: DeliveryHistoryPage(provider: api)),
    );
    await tester.pumpAndSettle();
    expect(find.text(r'$0'), findsNWidgets(2));
    expect(find.text('Monto no informado'), findsNothing);
  });

  testWidgets('pedido sin ID no usa ID de ruta y UUID numerico se reconoce', (
    tester,
  ) async {
    final api = HistoryApi([
      {...route(1), 'orderId': null},
      {...route(2), 'orderId': '00000000-0000-0000-0000-00000000007c'},
    ]);
    await tester.pumpWidget(
      MaterialApp(home: DeliveryHistoryPage(provider: api)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pedido sin código'), findsOneWidget);
    expect(find.text('FD-124'), findsOneWidget);
    expect(find.byTooltip('Calificar pedido'), findsOneWidget);
  });

  testWidgets('error permite reintentar y recuperar el historial', (
    tester,
  ) async {
    final api = HistoryApi([route(124, code: 'FD-124')])..fail = true;
    await tester.pumpWidget(
      MaterialApp(home: DeliveryHistoryPage(provider: api)),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No se pudo confirmar la operación'),
      findsOneWidget,
    );
    api.fail = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('FD-124'), findsOneWidget);
    expect(api.calls, 2);
  });

  testWidgets('historial vacio permite actualizar deslizando', (tester) async {
    final api = HistoryApi([]);
    await tester.pumpWidget(
      MaterialApp(home: DeliveryHistoryPage(provider: api)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aún no tienes entregas'), findsOneWidget);
    api.rows = [route(124, code: 'FD-124')];
    await tester.drag(find.byType(ListView), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.text('FD-124'), findsOneWidget);
    expect(api.calls, 2);
  });

  for (final width in [320.0, 430.0]) {
    testWidgets('historial cabe en $width con texto ampliado y montos largos', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = HistoryApi([
        route(
          124,
          code: 'FD-124',
          name: 'Comercio con nombre muy largo para comprobar el ajuste',
          total: 1000000000,
        ),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light().copyWith(
            textTheme: AppTheme.light().textTheme.apply(fontFamily: 'Archivo'),
            appBarTheme: AppTheme.light().appBarTheme.copyWith(
              titleTextStyle: const TextStyle(
                fontFamily: 'Archivo',
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: RepaintBoundary(
            key: const Key('delivery-history-preview'),
            child: DeliveryHistoryPage(provider: api),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('FD-124'), findsOneWidget);
      if (const bool.fromEnvironment('CAPTURE_DELIVERY_QA')) {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const Key('delivery-history-preview')),
        );
        await tester.runAsync(() async {
          final snapshot = await boundary.toImage(pixelRatio: 2);
          try {
            final bytes = await snapshot.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final directory = await Directory(
              'build/qa-delivery',
            ).create(recursive: true);
            await File(
              '${directory.path}/history-${width.toInt()}.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
          } finally {
            snapshot.dispose();
          }
        });
      }
    });
  }

  testWidgets(
    'contrato PR122 muestra codigo local y total sin llamarlos ganancia',
    (tester) async {
      final api = HistoryApi([
        route(124, code: 'FD-124', name: 'Urban Burger', total: 15990),
        route(125, code: 'FD-125', name: 'Pizza Norte', total: '13490.00'),
        route(126, code: 'FD-126', total: 100, status: 'Cancelado'),
      ]);
      await tester.pumpWidget(
        MaterialApp(home: DeliveryHistoryPage(provider: api)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Total de pedidos'), findsOneWidget);
      expect(find.text(r'$29.480'), findsOneWidget);
      expect(find.textContaining('FD-124'), findsOneWidget);
      expect(find.textContaining('Urban Burger'), findsOneWidget);
      expect(find.text(r'$15.990'), findsOneWidget);
      expect(find.textContaining('FD-126'), findsNothing);
      expect(find.textContaining('Ganancias'), findsNothing);
      expect(api.calls, 1);
    },
  );
  testWidgets('campos antiguos o nulos no inventan monto ni usan ID de ruta', (
    tester,
  ) async {
    final api = HistoryApi([route(124, code: '  ', name: '  ')]);
    await tester.pumpWidget(
      MaterialApp(home: DeliveryHistoryPage(provider: api)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('FD-124'), findsOneWidget);
    expect(find.textContaining('FD-1124'), findsNothing);
    expect(find.text('Comercio no informado'), findsOneWidget);
    expect(find.text('Monto no informado'), findsOneWidget);
    expect(find.text(r'$0'), findsNothing);
  });
  testWidgets('suma parcial se identifica y rechaza montos invalidos', (
    tester,
  ) async {
    final api = HistoryApi([
      route(1, total: 13490),
      route(2, total: 'NaN'),
      route(3, total: -10),
      route(4, total: 'Infinity'),
    ]);
    await tester.pumpWidget(
      MaterialApp(home: DeliveryHistoryPage(provider: api)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Total conocido de pedidos'), findsOneWidget);
    expect(find.text('3 entregas sin monto informado'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
