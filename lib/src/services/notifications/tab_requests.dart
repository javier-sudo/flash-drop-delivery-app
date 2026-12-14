import 'package:flutter/foundation.dart';

/// Pedidos de cambio de pestaña que llegan desde fuera de la pantalla, por
/// ejemplo al tocar un aviso con la app ya abierta en esa ruta (B3).
class TabRequests {
  TabRequests._();

  /// Pestaña pedida para el inicio del repartidor (0 = Pedidos).
  static final delivery = ValueNotifier<int?>(null);

  /// Rutas cuyo inicio tiene pestañas y a qué pestaña lleva un aviso.
  static const _tabForRoute = {'/delivery/orders/list': 0};

  /// Si [route] ya es la ruta abierta, pide su pestaña de pedidos y devuelve
  /// true: navegar de nuevo no haría nada porque GetX ignora la ruta repetida.
  static bool focusIfCurrent(String route, String currentRoute) {
    if (route != currentRoute) return false;
    final tab = _tabForRoute[route];
    if (tab == null) return false;
    delivery.value = tab;
    return true;
  }
}
