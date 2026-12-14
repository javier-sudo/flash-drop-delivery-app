import 'dart:async';
import 'package:proyecto_app_delivery_gessof/src/utils/payment_status.dart';
import 'package:flutter/material.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/app_alert.dart';
import 'package:proyecto_app_delivery_gessof/src/environment/environment.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/client/home/client_shell_controller.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/test_payment.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/format.dart';
import 'package:get/get.dart';
import 'package:proyecto_app_delivery_gessof/src/providers/app_provider.dart';
import 'package:url_launcher/url_launcher.dart';

class OrderPaymentPage extends StatefulWidget {
  const OrderPaymentPage({
    super.key,
    required this.orderId,
    this.initialUrl,
    this.total,
    this.provider,
    this.autoApproveTestPayment = Environment.autoApproveTestPayments,
  });
  final Object orderId;
  final String? initialUrl;
  final double? total;
  final AppProvider? provider;
  final bool autoApproveTestPayment;
  @override
  State<OrderPaymentPage> createState() => _OrderPaymentPageState();
}

class _OrderPaymentPageState extends State<OrderPaymentPage>
    with WidgetsBindingObserver {
  late final _api =
      widget.provider ??
      (Get.isRegistered<AppProvider>()
          ? Get.find<AppProvider>()
          : AppProvider());
  Map<String, dynamic> _payment = {};
  bool _loading = true;
  bool _busy = false;
  bool _refreshing = false;
  String? _error;
  Timer? _timer;
  final _autoAttempts = <String>{};
  bool _redirected = false;
  String get _status => '${_payment['paymentStatus'] ?? ''}'.toUpperCase();
  String get _orderStatus => '${_payment['orderStatus'] ?? ''}'.toLowerCase();
  bool get _deadlineExpired {
    final expires = DateTime.tryParse('${_payment['paymentExpiresAt'] ?? ''}');
    return _status != 'APROBADO' &&
        expires != null &&
        !DateTime.now().isBefore(expires);
  }

  bool get _orderClosed =>
      _orderStatus == 'cancelado' || _orderStatus == 'rechazado';
  bool get _needsPolling =>
      !_closed ||
      (_deadlineExpired && _status != 'EXPIRADO' && !_orderClosed) ||
      (_status == 'APROBADO' &&
          _orderClosed &&
          (_payment['refundStatus'] == null ||
              _payment['refundStatus'] == 'PENDIENTE'));
  bool get _closed =>
      _deadlineExpired ||
      _status == 'APROBADO' ||
      _status == 'EXPIRADO' ||
      _orderStatus.contains('cancelado') ||
      _orderStatus.contains('rechazado');
  Uri? get _url => Uri.tryParse(
    '${_payment['paymentUrl'] ?? (_payment.isEmpty ? widget.initialUrl : '') ?? ''}',
  );
  bool get _testGateway => simulatedPaymentTransaction(_url) != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _startPolling();
  }

  void _startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
      if (_needsPolling && !_busy) _load();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load();
      _startPolling();
    } else {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      var data = await _api.getPayment(widget.orderId);
      if (!mounted) return;
      final transaction = pendingSimulatedPayment(data);
      if (widget.autoApproveTestPayment &&
          transaction != null &&
          _autoAttempts.add(transaction)) {
        setState(() {
          _payment = data;
          _busy = true;
        });
        await _api.resolveTestPayment(transaction, true);
        if (!mounted) return;
        data = await _api.getPayment(widget.orderId);
      }
      if (!mounted) return;
      setState(() {
        _payment = data;
        _loading = false;
        _error = null;
        if (widget.autoApproveTestPayment &&
            _orderStatus == 'pendiente de pago' &&
            _status == 'PENDIENTE') {
          _error = transaction == null
              ? 'No se pudo validar un pago simulado vigente. Este APK no aprueba cobros reales.'
              : 'El pedido aun no esta confirmado. Puedes reintentar sin crear otro pedido.';
        }
      });
      if (!_needsPolling) {
        _timer?.cancel();
      } else if (_timer?.isActive != true) {
        _startPolling();
      }
      if (widget.autoApproveTestPayment && testOrderIsConfirmed(data)) {
        _showConfirmedOrder();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = AppAlert.fromError(error, action: AlertAction.payment).text;
        });
      }
    } finally {
      _refreshing = false;
      if (mounted && widget.autoApproveTestPayment) {
        setState(() => _busy = false);
      }
    }
  }

  void _showConfirmedOrder() {
    if (_redirected) return;
    _redirected = true;
    _timer?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (Get.isRegistered<ClientShellController>()) {
        Get.find<ClientShellController>().goTo(ClientTab.orders);
      }
      Get.offNamed('/client/orders/tracking', arguments: widget.orderId);
    });
  }

  Future<void> _retryAutomaticConfirmation() async {
    if (_busy || _refreshing) return;
    // Re-read server state before retrying a request whose response may be lost.
    _autoAttempts.clear();
    await _load();
  }

  Future<void> _action(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      await _load();
    } catch (error) {
      await _load();
      if (mounted) {
        setState(
          () => _error = AppAlert.fromError(
            error,
            action: AlertAction.payment,
          ).text,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rejected = _status == 'RECHAZADO';
    final approved = _status == 'APROBADO';
    final expires = DateTime.tryParse('${_payment['paymentExpiresAt'] ?? ''}');
    final expired =
        _status == 'EXPIRADO' ||
        (expires != null && !DateTime.now().isBefore(expires) && !approved);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _testGateway
              ? widget.autoApproveTestPayment
                    ? 'Pedido de prueba'
                    : 'Pago de prueba'
              : 'Pago del pedido',
        ),
        actions: [
          IconButton(
            tooltip: 'Actualizar pago',
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh, semanticLabel: 'Actualizar pago'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Icon(
                  approved ? Icons.check_circle_outline : Icons.credit_card,
                  size: 48,
                  color: approved ? Colors.green.shade700 : null,
                ),
                const SizedBox(height: 16),
                if (widget.total != null)
                  Text(
                    clp(widget.total),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                Text(
                  approved
                      ? 'Pago aprobado'
                      : expired
                      ? 'Pago vencido'
                      : rejected
                      ? 'Pago rechazado'
                      : 'Pendiente de pago',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                if (_orderStatus.contains('cancelado') ||
                    _orderStatus.contains('rechazado'))
                  Text('Pedido: ${_payment['orderStatus']}'),
                if (cancellationExplanation(_payment['cancelReason'])
                    case final String message)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(message),
                  ),
                if (refundMessage(_payment['refundStatus'])
                    case final String message)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(message),
                  ),
                if (approved &&
                    _orderClosed &&
                    _payment['refundStatus'] == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'El estado de devolución todavía no está informado. Actualiza para consultarlo.',
                    ),
                  ),
                if (approved && _orderClosed && _testGateway)
                  const Text(
                    'Pago y devolución de prueba: no representan movimientos bancarios reales.',
                  ),
                if (expires != null && !approved)
                  Text(
                    '${expired ? 'Venció' : 'Vence'}: ${_paymentDeadline(expires)}',
                  ),
                if (expired && !approved)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'El plazo de este pago terminó. Revisa el estado del pedido antes de volver a comprar.',
                    ),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                if (!_closed && !expired && !rejected && _testGateway) ...[
                  const Text('Pasarela simulada: no se cobra dinero real.'),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed:
                        _busy ||
                            (!widget.autoApproveTestPayment && _error != null)
                        ? null
                        : widget.autoApproveTestPayment
                        ? _retryAutomaticConfirmation
                        : () => _action(() async {
                            await _api.resolveTestPayment(
                              _url!.pathSegments.last,
                              true,
                            );
                          }),
                    child: Text(
                      widget.autoApproveTestPayment
                          ? 'Reintentar confirmacion'
                          : 'Aprobar pago de prueba',
                    ),
                  ),
                  if (!widget.autoApproveTestPayment)
                    OutlinedButton(
                      onPressed: _busy || _error != null
                          ? null
                          : () => _action(() async {
                              await _api.resolveTestPayment(
                                _url!.pathSegments.last,
                                false,
                              );
                            }),
                      child: const Text('Rechazar pago de prueba'),
                    ),
                ] else if (!_closed &&
                    !expired &&
                    !rejected &&
                    !widget.autoApproveTestPayment &&
                    _url?.scheme == 'https')
                  FilledButton.icon(
                    onPressed: _busy || _error != null
                        ? null
                        : () => _action(() async {
                            if (!await launchUrl(
                              _url!,
                              mode: LaunchMode.externalApplication,
                            )) {
                              throw StateError('No se pudo abrir la pasarela');
                            }
                          }),
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Ir a pagar'),
                  ),
                if (rejected && !expired && !_closed)
                  FilledButton.icon(
                    onPressed: _busy || _error != null
                        ? null
                        : () => _action(() async {
                            final retry = await _api.retryPayment(
                              widget.orderId,
                            );
                            if (mounted) {
                              setState(
                                () => _payment = {
                                  ...retry,
                                  'paymentStatus': 'PENDIENTE',
                                },
                              );
                            }
                            _startPolling();
                          }),
                    icon: const Icon(Icons.replay),
                    label: const Text('Reintentar pago'),
                  ),
                if (_busy) const LinearProgressIndicator(),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => Get.offNamed(
                    '/client/orders/tracking',
                    arguments: widget.orderId,
                  ),
                  child: const Text('Ver pedido'),
                ),
              ],
            ),
    );
  }
}

String _paymentDeadline(DateTime value) {
  final date = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(date.day)}/${two(date.month)}/${date.year} ${two(date.hour)}:${two(date.minute)}';
}
