import 'dart:convert';
import 'package:proyecto_app_delivery_gessof/src/environment/environment.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:proyecto_app_delivery_gessof/src/models/checkout_quote.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/client/orders/payment_page.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:latlong2/latlong.dart';
import 'package:proyecto_app_delivery_gessof/src/controllers/cart_controller.dart';
import 'package:proyecto_app_delivery_gessof/src/controllers/catalog_controller.dart';
import 'package:proyecto_app_delivery_gessof/src/models/response_api.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/app_alert.dart';
import 'package:proyecto_app_delivery_gessof/src/models/delivery_destination.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/client/address/address_selector_page.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/client/home/client_shell_controller.dart';
import 'package:proyecto_app_delivery_gessof/src/providers/app_provider.dart';
import 'package:proyecto_app_delivery_gessof/src/services/order_delivery_code_store.dart';
import 'package:proyecto_app_delivery_gessof/src/services/registered_address_resolver.dart';
import 'package:proyecto_app_delivery_gessof/src/theme/client_theme.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/format.dart';
import 'package:proyecto_app_delivery_gessof/src/widgets/ui/app_image.dart';
import 'package:proyecto_app_delivery_gessof/src/widgets/ui/common.dart';

/// Checkout: productos, dirección, forma de pago y confirmación del pedido.
class CartPage extends StatefulWidget {
  /// true cuando vive como pestaña "Carrito" de la navegación inferior.
  final bool embedded;
  const CartPage({super.key, this.embedded = false});

  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  static const _payments = {'Tarjeta': Icons.credit_card};

  final _cart = Get.find<CartController>();
  final _catalog = Get.find<CatalogController>();
  final _box = GetStorage();
  // Permite inyectar un provider (tests); por defecto usa el real.
  final _api = Get.isRegistered<AppProvider>()
      ? Get.find<AppProvider>()
      : AppProvider();
  late final _addressController = TextEditingController(text: _savedAddress());

  /// Todo pedido nuevo se entrega con PIN: el repartidor lo pide al cliente.
  static const _receptionMode = 'SEGURO';

  String _payment = 'Tarjeta';
  bool _placing = false;
  CheckoutQuote? _quote;
  bool _quoting = false;
  String? _quoteError;
  int _quoteRevision = 0;
  Worker? _cartWorker;
  void Function()? _stopAddressListener;

  String get _signature => jsonEncode({
    'items': _cart.toOrderItems(),
    'destination': _box.read('delivery_address'),
  });

  Future<CheckoutQuote?> _refreshQuote() async {
    final revision = ++_quoteRevision;
    final destination = DeliveryDestination.fromStorage(
      _box.read('delivery_address'),
    );
    if (_cart.lines.isEmpty || destination == null) {
      if (mounted) {
        setState(() {
          _quote = null;
          _quoting = false;
        });
      }
      return null;
    }
    final signature = _signature;
    setState(() {
      _quoting = true;
      _quote = null;
      _quoteError = null;
    });
    try {
      final quote = CheckoutQuote.fromJson(
        await _api.quoteOrder(
          items: _cart.toOrderItems(),
          latitude: destination.latitude,
          longitude: destination.longitude,
        ),
      );
      if (!mounted || revision != _quoteRevision || signature != _signature) {
        return null;
      }
      setState(() => _quote = quote);
      return quote;
    } catch (error) {
      if (mounted && revision == _quoteRevision) {
        setState(
          () => _quoteError = AppAlert.fromError(
            error,
            action: AlertAction.quote,
          ).text,
        );
      }
      return null;
    } finally {
      if (mounted && revision == _quoteRevision) {
        setState(() => _quoting = false);
      }
    }
  }

  /// Si el cliente escribió la dirección a mano no la pisamos al volver.
  bool _addressEdited = false;
  Worker? _tabWorker;

  @override
  void initState() {
    super.initState();
    _cartWorker = ever(_cart.lines, (_) => _refreshQuote());
    _stopAddressListener = _box.listenKey('delivery_address', (_) {
      _addressController.text = _savedAddress();
      _refreshQuote();
    });
    _refreshQuote();
    // Como pestaña, el estado sobrevive: refresca la dirección elegida en
    // Inicio o Perfil cada vez que se vuelve al carrito.
    if (widget.embedded && Get.isRegistered<ClientShellController>()) {
      _tabWorker = ever(Get.find<ClientShellController>().tab, (tab) {
        if (tab == ClientTab.cart && !_addressEdited && mounted) {
          _addressController.text = _savedAddress();
        }
      });
    }
  }

  String _savedAddress() {
    final raw = _box.read('delivery_address');
    if (raw is Map && '${raw['address'] ?? ''}'.isNotEmpty) {
      return '${raw['address']}';
    }
    return _box.read('deliveryAddress')?.toString() ?? '';
  }

  @override
  void dispose() {
    _tabWorker?.dispose();
    _cartWorker?.dispose();
    _stopAddressListener?.call();
    _quoteRevision++;
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _pickAddress() async {
    if (_placing) return;
    await Get.to(() => const AddressSelectorPage());
    if (!mounted) return;
    setState(() {
      _addressEdited = false;
      _addressController.text = _savedAddress();
    });
  }

  Future<void> _placeOrder() async {
    if (_placing || _cart.lines.isEmpty) return;
    final address = _addressController.text.trim();
    final destination = DeliveryDestination.fromStorage(
      _box.read('delivery_address'),
    );
    if (destination == null || destination.address != address) {
      Get.snackbar(
        'Selecciona tu direccion',
        'Confirma el pin y la comuna en el mapa.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    if (address.length < 6) {
      Get.snackbar(
        'Dirección incompleta',
        'Indica calle, número y comuna.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    setState(() => _placing = true);
    await _catalog.load();
    if (!mounted) return;
    final restaurant = _catalog.restaurantById(_cart.restaurantId ?? -1);
    final currentDestination = DeliveryDestination.fromStorage(
      _box.read('delivery_address'),
    );
    if (_catalog.error.value != null ||
        restaurant == null ||
        restaurant.isOpen != true ||
        currentDestination != destination) {
      setState(() => _placing = false);
      Get.snackbar(
        'No se puede confirmar',
        _catalog.error.value ??
            'El comercio no entrega en esta direccion. Cambia la direccion o el comercio.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    final estimate = await _estimateRoute(restaurant.address, address);
    if (!mounted) return;
    if (DeliveryDestination.fromStorage(_box.read('delivery_address')) !=
        destination) {
      setState(() => _placing = false);
      Get.snackbar(
        'La dirección cambió',
        'Revisa la cobertura antes de confirmar nuevamente.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    final ResponseApi response;
    try {
      final shownTotal = _quote?.total;
      final quotedDestination = _signature;
      final quote = await _refreshQuote();
      if (!mounted) return;
      if (quote == null ||
          quotedDestination != _signature ||
          (shownTotal != null && (shownTotal - quote.total).abs() > 0.01)) {
        setState(() => _placing = false);
        Get.snackbar(
          'Revisa el total',
          _quoteError ?? 'La cotización cambió. Confirma el nuevo total.',
        );
        return;
      }
      final signature = _signature;
      final attempt = _box.read('checkout_attempt');
      final key =
          attempt is Map &&
              attempt['signature'] == signature &&
              attempt['key'] is String
          ? attempt['key'] as String
          : const Uuid().v4();
      await _box.write('checkout_attempt', {
        'signature': signature,
        'key': key,
      });
      if (!mounted || signature != _signature) {
        if (mounted) setState(() => _placing = false);
        return;
      }
      response = await _api.createOrder(
        items: _cart.toOrderItems(),
        address: address,
        paymentMethod: _payment,
        receptionMode: _receptionMode,
        distanceKm: estimate.$1,
        estimatedMinutes: estimate.$2,
        latitude: destination.latitude,
        longitude: destination.longitude,
        commune: destination.commune,
        idempotencyKey: key,
      );
    } catch (e) {
      // Timeout o sin red: el carrito se conserva para reintentar.
      if (!mounted) return;
      setState(() => _placing = false);
      final alert = AppAlert.fromError(e, action: AlertAction.createOrder);
      Get.snackbar(
        alert.title,
        alert.message,
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    if (!mounted) return;
    if (response.success == true) {
      await _rememberDeliveryCode(response.data);
      await _box.remove('checkout_attempt');
      _cart.clear();
      if (!mounted) return;
      _addressEdited = false;
      // Vuelve a la pantalla principal del cliente (cierra checkout y menú)
      // y abre "Mis pedidos".
      // Como pestaña el estado sigue vivo: deja el botón listo otra vez.
      setState(() => _placing = false);
      ClientShellController.openTab(ClientTab.orders);
      final data = response.data;
      if (data is Map &&
          '${data['status']}'.toLowerCase().contains('pendiente')) {
        final id = data['id'] ?? data['orderId'];
        if (id != null) {
          Get.to(
            () => OrderPaymentPage(
              orderId: id,
              initialUrl: data['paymentUrl']?.toString(),
              total: num.tryParse('${data['total']}')?.toDouble(),
            ),
          );
        }
      } else {
        Get.snackbar(
          '¡Pedido confirmado!',
          'Puedes seguirlo en Mis pedidos.',
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    } else {
      setState(() => _placing = false);
      final alert = AppAlert.fromResponse(
        response,
        action: AlertAction.createOrder,
      );
      Get.snackbar(
        alert.title,
        alert.message,
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  /// Guarda el PIN en almacenamiento seguro si Orders lo devolvió al crear.
  Future<void> _rememberDeliveryCode(dynamic data) async {
    if (data is! Map) return;
    final id = data['id'] ?? data['orderId'];
    final code = data['deliveryCode'] ?? data['delivery_code'];
    if (id == null || code is! String) return;
    try {
      await OrderDeliveryCodeStore.save(id, code);
    } catch (e) {
      debugPrint('No se pudo guardar el código de entrega: $e');
    }
  }

  /// Distancia y minutos estimados. Si el geocoder no responde, usa valores
  /// por defecto: nunca bloquea el checkout.
  Future<(double, int)> _estimateRoute(String pickup, String delivery) async {
    try {
      final from = await RegisteredAddressResolver.resolve(pickup);
      final to = await RegisteredAddressResolver.resolve(delivery);
      if (from != null && to != null) {
        const calculator = Distance();
        final directKm = calculator.as(LengthUnit.Kilometer, from, to);
        final roadKm = (directKm * 1.25).clamp(0.5, 80.0).toDouble();
        final minutes = ((roadKm / 22) * 60 + 8).round().clamp(10, 180);
        return (double.parse(roadKm.toStringAsFixed(2)), minutes);
      }
    } catch (_) {}
    return (3.2, 20);
  }

  @override
  Widget build(BuildContext context) {
    final body = Obx(() {
      if (_cart.lines.isEmpty) {
        return ListView(
          children: [
            if (widget.embedded) const PageTitle('Tu carrito'),
            const _EmptyCart(),
          ],
        );
      }
      final restaurant = _catalog.restaurantById(_cart.restaurantId ?? -1);
      final subtotal = _cart.subtotal;
      return ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (widget.embedded) const PageTitle('Tu carrito'),
          if (restaurant != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
              child: Text(
                restaurant.name,
                style: FD.text(14, weight: FontWeight.w700, color: FD.blue),
              ),
            ),
          if (restaurant?.isOpen == false)
            ListTile(
              title: const Text('Este local está cerrado.'),
              trailing: TextButton(
                onPressed: _catalog.load,
                child: const Text('Actualizar'),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Column(
              children: [
                for (final line in _cart.lines.values)
                  _CartLineTile(line: line),
              ],
            ),
          ),
          const _Label('Entregar en'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: TextField(
              controller: _addressController,
              readOnly: true,
              onTap: _pickAddress,
              style: FD.text(15),
              decoration: InputDecoration(
                hintText: 'Calle, número y comuna',
                hintStyle: FD.text(15, color: FD.muted),
                prefixIcon: const Icon(
                  Icons.location_on_outlined,
                  color: FD.navy,
                ),
                suffixIcon: IconButton(
                  tooltip: 'Elegir en el mapa',
                  onPressed: _pickAddress,
                  icon: const Icon(Icons.map_outlined, color: FD.blue),
                ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: FD.navy, width: 2),
                ),
              ),
            ),
          ),
          const _Label('Forma de pago'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              children: [
                for (final entry in _payments.entries)
                  _PaymentOption(
                    label: Environment.autoApproveTestPayments
                        ? 'Pago de prueba (automatico)'
                        : 'Tarjeta en linea',
                    icon: entry.value,
                    selected: _payment == entry.key,
                    onTap: () => setState(() => _payment = entry.key),
                  ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 8, 14, 0),
            child: _PinNotice(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: _quote == null
                ? Column(
                    children: [
                      if (_quoting) const LinearProgressIndicator(),
                      Text(_quoteError ?? 'Cotizando envío...'),
                      if (!_quoting)
                        TextButton.icon(
                          onPressed: _refreshQuote,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Reintentar cotización'),
                        ),
                    ],
                  )
                : _Totals(
                    subtotal: _quote!.subtotal,
                    deliveryFee: _quote!.deliveryFee,
                    total: _quote!.total,
                  ),
          ),
          if (Environment.useDemoMode && subtotal >= _flashClubMinimum)
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: _FlashClubNote(),
            ),
        ],
      );
    });

    final orderButton = Obx(() {
      if (_cart.lines.isEmpty) return const SizedBox.shrink();
      final covered =
          !_catalog.loading.value &&
          !_catalog.needsAddress.value &&
          _catalog.error.value == null &&
          _catalog.restaurantById(_cart.restaurantId ?? -1) != null;
      final isClosed =
          _catalog.restaurantById(_cart.restaurantId ?? -1)?.isOpen != true;
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [
                BoxShadow(color: FD.navy, offset: Offset(0, 4)),
              ],
            ),
            child: SizedBox(
              height: 56,
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  disabledBackgroundColor: FD.yellow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  textStyle: FD.display(17),
                ),
                onPressed:
                    _placing ||
                        _quoting ||
                        _quote == null ||
                        !covered ||
                        isClosed
                    ? null
                    : _placeOrder,
                child: _placing
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        !covered
                            ? 'SIN COBERTURA PARA ESTA DIRECCION'
                            : isClosed
                            ? 'LOCAL CERRADO'
                            : 'PEDIR AHORA · ${_quote == null ? "-" : clp(_quote!.total)}',
                        textAlign: TextAlign.center,
                      ),
              ),
            ),
          ),
        ),
      );
    });

    return ClientTheme(
      child: Scaffold(
        backgroundColor: FD.cream,
        appBar: widget.embedded
            ? null
            : AppBar(title: const Text('Tu carrito')),
        body: IgnorePointer(ignoring: _placing, child: body),
        bottomNavigationBar: orderButton,
      ),
    );
  }
}

/// Monto desde el que Flash Club da envío gratis (solo informativo).
const _flashClubMinimum = 9990;

class _CartLineTile extends StatelessWidget {
  final CartLine line;
  const _CartLineTile({required this.line});

  @override
  Widget build(BuildContext context) {
    final cart = Get.find<CartController>();
    return WhiteCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox.square(
              dimension: 62,
              child: AppImage('${line.product['image'] ?? ''}'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${line.product['name']}',
                  style: FD.text(15, weight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  clp(line.total),
                  style: FD.text(14, weight: FontWeight.w800),
                ),
              ],
            ),
          ),
          QtyStepper(
            quantity: line.quantity,
            background: FD.cream,
            onAdd: () => cart.add(line.product),
            onRemove: () => cart.decrement(line.product),
          ),
        ],
      ),
    );
  }
}

class _PinNotice extends StatelessWidget {
  const _PinNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FD.navy,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: FD.yellow,
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(Icons.lock_outline, color: FD.navy, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PIN obligatorio para la entrega',
                  style: FD.text(14, weight: FontWeight.w800, color: FD.yellow),
                ),
                const SizedBox(height: 2),
                Text(
                  'Al recibir el pedido, comparte con el repartidor el código de 6 dígitos que aparecerá en su seguimiento.',
                  style: FD.text(
                    12.5,
                    color: const Color(0xFFDFE3EC),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FlashClubNote extends StatelessWidget {
  const _FlashClubNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: FD.soft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const BoltIcon(size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Con Flash Club este pedido tendría envío gratis.',
              style: FD.text(13, weight: FontWeight.w600, color: FD.brown),
            ),
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
    child: Text(text, style: FD.section(19)),
  );
}

class _PaymentOption extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _PaymentOption({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? FD.navy : Colors.transparent,
                width: 2,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: selected ? FD.yellow : FD.cream,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, color: FD.navy, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: FD.text(15, weight: FontWeight.w700),
                  ),
                ),
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: selected ? FD.navy : FD.subtle,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  final double subtotal;
  final double deliveryFee;
  final double total;
  const _Totals({
    required this.subtotal,
    required this.deliveryFee,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    Widget row(String label, double value, {bool strong = false}) {
      final style = strong
          ? FD.display(19)
          : FD.text(14.5, color: FD.muted, weight: FontWeight.w600);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: style),
            Text(clp(value), style: style),
          ],
        ),
      );
    }

    return WhiteCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          row('Subtotal', subtotal),
          row('Envío', deliveryFee),
          const Divider(height: 18, color: FD.line),
          row('Total', total, strong: true),
        ],
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 64, 32, 24),
      child: Column(
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: FD.yellow,
              borderRadius: BorderRadius.circular(26),
            ),
            alignment: Alignment.center,
            child: const BoltIcon(size: 42, color: FD.navy, outlined: false),
          ),
          const SizedBox(height: 18),
          Text(
            'Aún no agregas nada',
            textAlign: TextAlign.center,
            style: FD.display(22),
          ),
          const SizedBox(height: 6),
          Text(
            'Explora comercios y llena tu carrito.',
            textAlign: TextAlign.center,
            style: FD.text(14, color: FD.muted),
          ),
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: FD.navy,
              foregroundColor: FD.yellow,
              minimumSize: const Size(160, 48),
            ),
            onPressed: () => ClientShellController.openTab(ClientTab.discovery),
            child: const Text('Explorar'),
          ),
        ],
      ),
    );
  }
}
