import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proyecto_app_delivery_gessof/src/services/notification_health_service.dart';
import 'package:proyecto_app_delivery_gessof/src/widgets/merchant_notification_warning.dart';

class FakeHealthService extends NotificationHealthService {
  NotificationHealth value = const NotificationHealth(
    NotificationAccess.disabled,
  );
  bool? openedChannel;
  @override
  Future<NotificationHealth> check() async => value;
  @override
  Future<void> openNotifications({required bool channel}) async =>
      openedChannel = channel;
}

void main() {
  setUpAll(() async {
    if (const bool.fromEnvironment('CAPTURE_MERCHANT_QA')) {
      await (FontLoader(
        'Archivo',
      )..addFont(rootBundle.load('assets/fonts/Archivo-Regular.ttf'))).load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    }
  });
  test(
    'salud distingue permiso, canal bloqueado, silencio y lectura fallida',
    () {
      const enabled = AndroidNotificationChannel(
        'orders',
        'Pedidos',
        importance: Importance.high,
      );
      expect(
        NotificationHealth.classify(false, enabled),
        NotificationAccess.disabled,
      );
      expect(
        NotificationHealth.classify(null, enabled),
        NotificationAccess.unknown,
      );
      expect(
        NotificationHealth.classify(true, null),
        NotificationAccess.missing,
      );
      expect(
        NotificationHealth.classify(
          true,
          const AndroidNotificationChannel(
            'orders',
            'Pedidos',
            importance: Importance.none,
          ),
        ),
        NotificationAccess.blocked,
      );
      expect(
        NotificationHealth.classify(
          true,
          const AndroidNotificationChannel(
            'orders',
            'Pedidos',
            importance: Importance.low,
          ),
        ),
        NotificationAccess.silent,
      );
      expect(
        NotificationHealth.classify(
          true,
          const AndroidNotificationChannel(
            'orders',
            'Pedidos',
            importance: Importance.high,
            playSound: false,
          ),
        ),
        NotificationAccess.silent,
      );
      expect(
        NotificationHealth.classify(true, enabled),
        NotificationAccess.ready,
      );
    },
  );

  for (final width in [320.0, 430.0]) {
    testWidgets('aviso persistente cabe en $width y actualiza al volver', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = FakeHealthService();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Archivo'),
          home: RepaintBoundary(
            key: const Key('notification-preview'),
            child: Scaffold(
              appBar: AppBar(title: const Text('Pedidos del comercio')),
              body: Column(
                children: [
                  MerchantNotificationWarning(service: service),
                  const Expanded(child: Text('Pedidos')),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Notificaciones desactivadas'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      if (const bool.fromEnvironment('CAPTURE_MERCHANT_QA')) {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const Key('notification-preview')),
        );
        await tester.runAsync(() async {
          final snapshot = await boundary.toImage(pixelRatio: 2);
          try {
            final bytes = await snapshot.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final directory = await Directory(
              'build/qa-merchant',
            ).create(recursive: true);
            await File(
              '${directory.path}/warning-${width.toInt()}.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
          } finally {
            snapshot.dispose();
          }
        });
      }
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      expect(service.openedChannel, false);
      service.value = const NotificationHealth(
        NotificationAccess.ready,
        batteryExempt: true,
        serviceRunning: true,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.textContaining('Notificaciones desactivadas'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }
  testWidgets(
    'canal bloqueado abre ajustes del canal y nunca oculta alerta por cerrar',
    (tester) async {
      final service = FakeHealthService()
        ..value = const NotificationHealth(NotificationAccess.blocked);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MerchantNotificationWarning(service: service)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      expect(service.openedChannel, true);
      expect(find.textContaining('bloqueados'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('bateria restringida muestra guia sin modificar preferencias', (
    tester,
  ) async {
    final service = FakeHealthService()
      ..value = const NotificationHealth(
        NotificationAccess.ready,
        batteryExempt: false,
      );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MerchantNotificationWarning(service: service)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revisar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Inicio automático'), findsOneWidget);
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(service.openedChannel, isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
