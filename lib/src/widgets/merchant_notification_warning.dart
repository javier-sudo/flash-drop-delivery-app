import 'dart:async';
import 'package:flutter/material.dart';
import 'package:proyecto_app_delivery_gessof/src/services/notification_health_service.dart';
import 'package:proyecto_app_delivery_gessof/src/services/order_watch_service.dart';

class MerchantNotificationWarning extends StatefulWidget {
  const MerchantNotificationWarning({
    super.key,
    this.service = const NotificationHealthService(),
    this.expectService = false,
  });

  final NotificationHealthService service;
  final bool expectService;

  @override
  State<MerchantNotificationWarning> createState() =>
      _MerchantNotificationWarningState();
}

class _MerchantNotificationWarningState
    extends State<MerchantNotificationWarning>
    with WidgetsBindingObserver {
  NotificationHealth? health;
  Timer? timer;
  bool checking = false;
  bool opening = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    check();
    timer = Timer.periodic(const Duration(seconds: 30), (_) => check());
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }

  Future<void> check() async {
    if (checking) return;
    checking = true;
    try {
      final value = await widget.service.check();
      if (mounted) setState(() => health = value);
    } catch (_) {
      if (mounted) {
        setState(
          () => health = const NotificationHealth(NotificationAccess.unknown),
        );
      }
    } finally {
      checking = false;
    }
  }

  Future<void> act(Future<void> Function() action) async {
    if (opening) return;
    setState(() => opening = true);
    try {
      await action();
      await check();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudieron abrir los ajustes. Revisa los permisos de FlashDrop en Ajustes.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  Future<void> batteryHelp() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Avisos con la app cerrada'),
        content: const Text(
          'Permite que FlashDrop funcione sin restricciones de batería. '
          'Si tu teléfono tiene Inicio automático (por ejemplo, Xiaomi o Redmi), '
          'actívalo también en los ajustes de la aplicación. '
          'Forzar la detención puede impedir los avisos hasta volver a abrirla.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Volver'),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () {
              Navigator.pop(context);
              act(widget.service.openBatterySettings);
            },
            label: const Text('Ajustes de batería'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final value = health;
    if (value == null || value.access == NotificationAccess.unsupported) {
      return const SizedBox.shrink();
    }
    String message;
    String label = 'Ajustes';
    IconData icon = Icons.notifications_off_outlined;
    Future<void> Function() action;
    switch (value.access) {
      case NotificationAccess.disabled:
        message =
            'Notificaciones desactivadas. No recibirás avisos de pedidos.';
        action = () =>
            act(() => widget.service.openNotifications(channel: false));
      case NotificationAccess.blocked:
      case NotificationAccess.silent:
        message = value.access == NotificationAccess.blocked
            ? 'Avisos de pedidos bloqueados en este teléfono.'
            : 'Avisos de pedidos sin sonido. Podrías no escucharlos.';
        action = () =>
            act(() => widget.service.openNotifications(channel: true));
      case NotificationAccess.missing:
      case NotificationAccess.unknown:
        message = 'No pudimos comprobar los avisos de pedidos.';
        label = 'Reintentar';
        action = check;
      case NotificationAccess.ready:
        if (widget.expectService && value.serviceRunning == false) {
          message = 'El servicio de avisos no está activo.';
          label = 'Reintentar';
          action = () => act(OrderWatchService.refresh);
        } else if (value.batteryExempt == false) {
          message =
              'La restricción de batería puede retrasar avisos con la app cerrada.';
          icon = Icons.battery_alert_outlined;
          label = 'Revisar';
          action = batteryHelp;
        } else {
          return const SizedBox.shrink();
        }
      case NotificationAccess.unsupported:
        return const SizedBox.shrink();
    }
    return Material(
      color: const Color(0xFFFFF1D6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Icon(icon, color: const Color(0xFF704800)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: Color(0xFF503400)),
              ),
            ),
            const SizedBox(width: 4),
            TextButton(onPressed: opening ? null : action, child: Text(label)),
          ],
        ),
      ),
    );
  }
}
