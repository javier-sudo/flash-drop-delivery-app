import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:proyecto_app_delivery_gessof/src/services/order_watch_service.dart';
import 'helpers/test_app.dart';

void main() {
  setUpAll(initTestStorage);
  test(
    'actualizar servicio existente persiste arranque tras reinicio',
    () async {
      const channel = MethodChannel('flutter_foreground_task/methods');
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'isRunningService') return true;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await GetStorage().write('user', {
        'roles': ['repartidor'],
      });
      addTearDown(() => GetStorage().remove('user'));
      OrderWatchService.init();
      await OrderWatchService.refresh();
      final update = calls.singleWhere(
        (call) => call.method == 'updateService',
      );
      final options = update.arguments as Map;
      expect(options['autoRunOnBoot'], true);
      expect(options['autoRunOnMyPackageReplaced'], true);
      expect(options['stopWithTask'], false);
      expect(
        (options['icon'] as Map)['metaDataName'],
        'com.flashdrop.service.NOTIFICATION_ICON',
      );
      expect(calls.any((call) => call.method == 'startService'), false);
    },
  );
}
