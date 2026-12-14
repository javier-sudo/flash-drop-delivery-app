import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:proyecto_app_delivery_gessof/src/services/local_notifications_service.dart';

enum NotificationAccess {
  unsupported,
  unknown,
  disabled,
  missing,
  blocked,
  silent,
  ready,
}

class NotificationHealth {
  const NotificationHealth(
    this.access, {
    this.batteryExempt,
    this.serviceRunning,
  });

  final NotificationAccess access;
  final bool? batteryExempt;
  final bool? serviceRunning;

  static NotificationAccess classify(
    bool? enabled,
    AndroidNotificationChannel? channel,
  ) {
    if (enabled == false) return NotificationAccess.disabled;
    if (enabled == null) return NotificationAccess.unknown;
    if (channel == null) return NotificationAccess.missing;
    if (channel.importance == Importance.none) {
      return NotificationAccess.blocked;
    }
    if (!channel.playSound ||
        channel.importance.value < Importance.defaultImportance.value) {
      return NotificationAccess.silent;
    }
    return NotificationAccess.ready;
  }
}

class NotificationHealthService {
  const NotificationHealthService();
  static const _settings = MethodChannel('flashdrop/notification_settings');

  Future<NotificationHealth> check() async {
    if (!LocalNotificationsService.isSupported) {
      return const NotificationHealth(NotificationAccess.unsupported);
    }
    NotificationAccess access;
    try {
      await LocalNotificationsService.instance.initialize(
        requestPermission: false,
      );
      final android = FlutterLocalNotificationsPlugin()
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final enabled = await android?.areNotificationsEnabled();
      final channels = enabled == true
          ? await android?.getNotificationChannels()
          : null;
      AndroidNotificationChannel? orders;
      for (final channel in channels ?? <AndroidNotificationChannel>[]) {
        if (channel.id == LocalNotificationsService.newOrdersChannelId) {
          orders = channel;
        }
      }
      access = NotificationHealth.classify(enabled, orders);
    } catch (_) {
      access = NotificationAccess.unknown;
    }
    bool? batteryExempt;
    bool? serviceRunning;
    try {
      batteryExempt =
          await FlutterForegroundTask.isIgnoringBatteryOptimizations;
      serviceRunning = await FlutterForegroundTask.isRunningService;
    } catch (_) {
      // Unknown must not be displayed as a successful check.
    }
    return NotificationHealth(
      access,
      batteryExempt: batteryExempt,
      serviceRunning: serviceRunning,
    );
  }

  Future<void> openNotifications({required bool channel}) async {
    await _settings.invokeMethod<void>('openNotifications', {
      if (channel) 'channelId': LocalNotificationsService.newOrdersChannelId,
    });
  }

  Future<void> openBatterySettings() async {
    if (!await FlutterForegroundTask.openIgnoreBatteryOptimizationSettings()) {
      throw StateError('Battery settings unavailable');
    }
  }
}
