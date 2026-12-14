import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proyecto_app_delivery_gessof/src/services/notification_health_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const notifications = MethodChannel(
    'dexterous.com/flutter/local_notifications',
  );
  const settings = MethodChannel('flashdrop/notification_settings');
  const foreground = MethodChannel('flutter_foreground_task/methods');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  var enabled = true;
  var sound = true;
  var importance = 4;
  var failChannels = false;
  final calls = <MethodCall>[];

  setUp(() {
    enabled = true;
    sound = true;
    importance = 4;
    failChannels = false;
    calls.clear();
    messenger.setMockMethodCallHandler(notifications, (call) async {
      calls.add(call);
      if (call.method == 'initialize') return true;
      if (call.method == 'areNotificationsEnabled') return enabled;
      if (call.method == 'getNotificationChannels') {
        if (failChannels) throw PlatformException(code: 'unavailable');
        return [
          {
            'id': 'flashdrop_new_orders',
            'name': 'Pedidos nuevos',
            'showBadge': true,
            'importance': importance,
            'playSound': sound,
            'enableLights': false,
            'enableVibration': true,
            'ledColor': 0,
            'audioAttributesUsage': 5,
          },
        ];
      }
      return null;
    });
    messenger.setMockMethodCallHandler(foreground, (call) async => true);
    messenger.setMockMethodCallHandler(settings, (call) async {
      calls.add(call);
      return null;
    });
  });
  tearDown(() {
    for (final channel in [notifications, settings, foreground]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
  });

  test(
    'consulta permiso y configuracion real sin solicitar permisos',
    () async {
      final result = await const NotificationHealthService().check();
      expect(result.access, NotificationAccess.ready);
      expect(
        calls.any((call) => call.method == 'requestNotificationsPermission'),
        isFalse,
      );
      expect(
        calls.any((call) => call.method == 'areNotificationsEnabled'),
        isTrue,
      );
    },
  );
  test('permiso apagado prevalece aunque no se puedan leer canales', () async {
    enabled = false;
    failChannels = true;
    expect(
      (await const NotificationHealthService().check()).access,
      NotificationAccess.disabled,
    );
  });
  test('lectura fallida no se muestra como avisos habilitados', () async {
    failChannels = true;
    expect(
      (await const NotificationHealthService().check()).access,
      NotificationAccess.unknown,
    );
  });
  test('detecta canal bloqueado y silenciado por el usuario', () async {
    importance = 0;
    expect(
      (await const NotificationHealthService().check()).access,
      NotificationAccess.blocked,
    );
    importance = 4;
    sound = false;
    expect(
      (await const NotificationHealthService().check()).access,
      NotificationAccess.silent,
    );
  });
  test('abre ajustes generales o del canal sin modificar permisos', () async {
    const service = NotificationHealthService();
    await service.openNotifications(channel: false);
    expect(calls.last.arguments, isEmpty);
    await service.openNotifications(channel: true);
    expect(calls.last.arguments, {'channelId': 'flashdrop_new_orders'});
  });
}
