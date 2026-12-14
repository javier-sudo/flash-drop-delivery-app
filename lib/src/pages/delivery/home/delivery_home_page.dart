import 'package:flutter/material.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/account/support_page.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/app_alert.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/account/profile_page.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/account/reviews_page.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/public_order_id.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/account/delete_account_page.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:proyecto_app_delivery_gessof/src/controllers/driver_controller.dart';
import 'package:proyecto_app_delivery_gessof/src/models/user.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/delivery/orders/list/delivery_orders_list_page.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/home/home_controller.dart';
import 'package:proyecto_app_delivery_gessof/src/providers/app_provider.dart';
import 'package:proyecto_app_delivery_gessof/src/services/notifications/tab_requests.dart';
import 'package:proyecto_app_delivery_gessof/src/theme/app_theme.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/format.dart';
import 'package:proyecto_app_delivery_gessof/src/widgets/ui/illustration.dart';

const _kDark = Color(0xFF0D1117);

/// Inicio del repartidor: Pedidos, Historial y Perfil (navegación inferior
/// oscura). Mantiene la ruta /delivery/orders/list.
class DeliveryHomePage extends StatefulWidget {
  const DeliveryHomePage({super.key});

  @override
  State<DeliveryHomePage> createState() => _DeliveryHomePageState();
}

class _DeliveryHomePageState extends State<DeliveryHomePage> {
  int _tab = 0;
  int _historyVersion = 0;

  @override
  void initState() {
    super.initState();
    Get.put(HomeController());
    if (!Get.isRegistered<DriverController>()) Get.put(DriverController());
    TabRequests.delivery.addListener(_onTabRequested);
    _onTabRequested();
  }

  @override
  void dispose() {
    TabRequests.delivery.removeListener(_onTabRequested);
    super.dispose();
  }

  void _onTabRequested() {
    final tab = TabRequests.delivery.value;
    if (tab == null) return;
    TabRequests.delivery.value = null;
    if (mounted && tab != _tab) setState(() => _tab = tab);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          TickerMode(enabled: _tab == 0, child: const DeliveryOrdersListPage()),
          DeliveryHistoryPage(key: ValueKey(_historyVersion)),
          const _ProfileTab(),
        ],
      ),
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => TextStyle(
              fontSize: 12,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w800
                  : FontWeight.w500,
              color: states.contains(WidgetState.selected)
                  ? AppColors.primary
                  : const Color(0xFF8B9AAD),
            ),
          ),
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? _kDark
                  : const Color(0xFF8B9AAD),
            ),
          ),
        ),
        child: NavigationBar(
          backgroundColor: _kDark,
          indicatorColor: AppColors.primary,
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() {
            // El historial se recarga al entrar (puede haber entregas nuevas).
            if (i == 1) _historyVersion++;
            _tab = i;
          }),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.delivery_dining_outlined),
              label: 'Pedidos',
            ),
            NavigationDestination(
              icon: Icon(Icons.history),
              label: 'Historial',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              label: 'Perfil',
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Historial ────────────────────────────────────────────────────────────────

int? _historyTotal(Object? value) {
  final number = value is num ? value : num.tryParse('${value ?? ''}');
  if (number == null ||
      !number.isFinite ||
      number < 0 ||
      number != number.truncateToDouble()) {
    return null;
  }
  final integer = number.toInt();
  return integer.toDouble() == number ? integer : null;
}

String _historyCode(Map<String, dynamic> route) {
  final code = route['code'];
  if (code is String && code.trim().isNotEmpty) return code.trim();
  final id = publicOrderId(route['orderId']);
  return id == null ? 'Pedido sin código' : 'FD-$id';
}

String _historyRestaurant(Map<String, dynamic> route) {
  final name = route['restaurantName'];
  return name is String && name.trim().isNotEmpty
      ? name.trim()
      : 'Comercio no informado';
}

class DeliveryHistoryPage extends StatefulWidget {
  const DeliveryHistoryPage({super.key, this.provider});

  final AppProvider? provider;

  @override
  State<DeliveryHistoryPage> createState() => _DeliveryHistoryPageState();
}

class _DeliveryHistoryPageState extends State<DeliveryHistoryPage> {
  late final _api =
      widget.provider ??
      (Get.isRegistered<AppProvider>()
          ? Get.find<AppProvider>()
          : AppProvider());
  late Future<List<Map<String, dynamic>>> _future = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final routes = await _api.getDeliveryRoutes();
    return routes
        .where((r) => '${r['status']}'.trim().toLowerCase() == 'entregado')
        .toList();
  }

  Future<void> _refresh() async {
    final pending = _load();
    setState(() {
      _future = pending;
    });
    try {
      await pending;
    } catch (_) {
      // FutureBuilder displays the error and offers another retry.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: _kDark,
        foregroundColor: Colors.white,
        title: const Text(
          'Historial',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
        ),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    AppAlert.fromError(snapshot.error!).text,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _refresh,
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            );
          }
          final routes = snapshot.data ?? [];
          final amounts = routes.map((r) => _historyTotal(r['total'])).toList();
          final missingAmounts = amounts.where((value) => value == null).length;
          final total = amounts.whereType<int>().fold<int>(
            0,
            (sum, value) => sum + value,
          );
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    _SummaryTile(
                      label: 'Entregas',
                      value: '${routes.length}',
                      icon: Icons.task_alt,
                    ),
                    const SizedBox(width: 12),
                    _SummaryTile(
                      label: missingAmounts > 0
                          ? 'Total conocido de pedidos'
                          : 'Total de pedidos',
                      value:
                          routes.isNotEmpty && missingAmounts == routes.length
                          ? '—'
                          : clp(total),
                      icon: Icons.payments_outlined,
                    ),
                  ],
                ),
                if (missingAmounts > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      missingAmounts == 1
                          ? '1 entrega sin monto informado'
                          : '$missingAmounts entregas sin monto informado',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ),
                const SizedBox(height: 18),
                if (routes.isEmpty)
                  const IllustratedMessage(
                    illustration: AppIllustration.emptyOrders,
                    title: 'Aún no tienes entregas',
                    message: 'Las rutas que completes aparecerán aquí.',
                    size: 150,
                  )
                else
                  for (final r in routes)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE6F4ED),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.check,
                              color: AppColors.success,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _historyCode(r),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(_historyRestaurant(r)),
                                Text(
                                  '${r['deliveryAddress'] ?? ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    _historyTotal(r['total']) == null
                                        ? 'Monto no informado'
                                        : clp(_historyTotal(r['total'])),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: _historyTotal(r['total']) == null
                                          ? AppColors.muted
                                          : AppColors.ink,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (publicOrderId(r['orderId']) != null)
                            IconButton(
                              tooltip: 'Calificar pedido',
                              onPressed: () => Get.to(
                                () => ReviewsPage(
                                  orderId: publicOrderId(r['orderId']),
                                ),
                              ),
                              icon: const Icon(Icons.star_outline),
                            ),
                        ],
                      ),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  const _SummaryTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _kDark,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppColors.primary),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            Text(
              label,
              style: const TextStyle(color: Color(0xFF8B9AAD), fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Perfil ───────────────────────────────────────────────────────────────────

class _ProfileTab extends StatelessWidget {
  const _ProfileTab();

  @override
  Widget build(BuildContext context) {
    final home = Get.find<HomeController>();
    final driver = Get.find<DriverController>();
    final raw = GetStorage().read('user');
    final user = User.fromJson(
      raw == null ? <String, dynamic>{} : Map<String, dynamic>.from(raw),
    );
    final name = [
      user.name,
      user.lastName,
    ].whereType<String>().where((s) => s.isNotEmpty).join(' ');

    return Scaffold(
      backgroundColor: _kDark,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
          children: [
            Center(
              child: Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: Colors.white24, width: 6),
                ),
                alignment: Alignment.center,
                child: Text(
                  (name.isEmpty ? 'R' : name[0]).toUpperCase(),
                  style: const TextStyle(
                    fontSize: 42,
                    fontWeight: FontWeight.w900,
                    color: _kDark,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: Text(
                name.isEmpty ? 'Repartidor' : name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            if (user.email.isNotEmpty)
              Center(
                child: Text(
                  user.email,
                  style: const TextStyle(color: Color(0xFF8B9AAD)),
                ),
              ),
            const SizedBox(height: 26),
            Container(
              padding: const EdgeInsets.only(left: 16, right: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Obx(
                () => SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Estado',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: Text(
                    driver.available.value
                        ? 'Disponible para recibir pedidos'
                        : 'Desconectado',
                    style: TextStyle(
                      color: driver.available.value
                          ? AppColors.primary
                          : const Color(0xFF8B9AAD),
                    ),
                  ),
                  value: driver.available.value,
                  onChanged: driver.setAvailable,
                  activeColor: _kDark,
                  activeTrackColor: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (user.roles.length > 1)
              _DarkOption(
                icon: Icons.swap_horiz,
                label: 'Cambiar rol',
                onTap: home.changeRole,
              ),
            _DarkOption(
              icon: Icons.manage_accounts_outlined,
              label: 'Editar datos y foto',
              onTap: () => Get.to(() => const AccountProfilePage()),
            ),
            _DarkOption(
              icon: Icons.star_outline,
              label: 'Mis calificaciones',
              onTap: () => Get.to(() => const ReviewsPage()),
            ),
            _DarkOption(
              icon: Icons.support_agent,
              label: 'Ayuda y soporte',
              onTap: () => Get.to(() => const SupportPage(role: 'REPARTIDOR')),
            ),
            _DarkOption(
              icon: Icons.person_remove_outlined,
              label: 'Eliminar mi cuenta',
              onTap: () => Get.to(() => const DeleteAccountPage()),
              danger: true,
            ),
            _DarkOption(
              icon: Icons.logout,
              label: 'Cerrar sesión',
              onTap: home.signOut,
              danger: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _DarkOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  const _DarkOption({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger ? const Color(0xFFFF6B6B) : Colors.white;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(18),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          leading: Icon(icon, color: color),
          title: Text(
            label,
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
          trailing: Icon(
            Icons.chevron_right,
            color: color.withValues(alpha: 0.6),
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}
