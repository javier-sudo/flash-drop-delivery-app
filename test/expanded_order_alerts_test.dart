import 'package:flutter_test/flutter_test.dart';
import 'package:proyecto_app_delivery_gessof/src/services/notifications/order_notification_rules.dart';

Map<String, dynamic> _order(String status, {Object? courier, int id = 1}) => {
  'id': id,
  'code': 'FD-$id',
  'status': status,
  'deliveryId': courier,
};

void main() {
  test(
    'customer sees assignment without exposing courier personal data or PIN',
    () {
      final ready = _order('Listo para retiro');
      final baseline = OrderNotificationRules.client(null, [ready]).state;
      final assigned = {
        ...ready,
        'deliveryId': 12,
        'deliveryCode': '123456',
        'phone': '555555555',
        'courierName': 'Synthetic courier',
      };
      final batch = OrderNotificationRules.client(baseline, [assigned]);
      expect(batch.show.single.title, 'Tu pedido tiene repartidor');
      expect(batch.show.single.body, isNot(contains('123456')));
      expect(batch.show.single.body, isNot(contains('555555555')));
      expect(
        OrderNotificationRules.client(batch.state, [assigned]).show,
        isEmpty,
      );
    },
  );
  test(
    'upgrade with no assignment baseline does not notify old assignments',
    () {
      final batch = OrderNotificationRules.client(
        {
          'statuses': {'1': 'Listo para retiro'},
        },
        [_order('Listo para retiro', courier: 12)],
      );
      expect(batch.show, isEmpty);
    },
  );
  test('assignment and pickup in one poll produce one customer alert', () {
    final baseline = OrderNotificationRules.client(null, [
      _order('Listo para retiro'),
    ]).state;
    final batch = OrderNotificationRules.client(baseline, [
      _order('Retirado', courier: 12),
    ]);
    expect(batch.show.single.title, 'Tu pedido va en camino');
  });
  test('store sees pickup and delivery once each', () {
    var state = OrderNotificationRules.store(null, [
      _order('Listo para retiro', courier: 12),
    ]).state;
    final pickup = OrderNotificationRules.store(state, [
      _order('Retirado', courier: 12),
    ]);
    expect(pickup.show.single.title, 'Pedido FD-1 retirado');
    state = pickup.state;
    expect(
      OrderNotificationRules.store(state, [
        _order('Retirado', courier: 12),
      ]).show,
      isEmpty,
    );
    final delivered = OrderNotificationRules.store(state, [
      _order('Entregado', courier: 12),
    ]);
    expect(delivered.show.single.title, 'Pedido FD-1 entregado');
    expect(
      OrderNotificationRules.store(delivered.state, [
        _order('Entregado', courier: 12),
      ]).show,
      isEmpty,
    );
  });
  test('store release does not claim reassignment already happened', () {
    final state = OrderNotificationRules.store(null, [
      _order('Listo para retiro', courier: 12),
    ]).state;
    final batch = OrderNotificationRules.store(state, [
      _order('Listo para retiro'),
    ]);
    expect(batch.show.single.title, 'Repartidor liberó FD-1');
    expect(batch.show.single.body, contains('disponible para otro'));
    expect(
      OrderNotificationRules.store(batch.state, [
        _order('Listo para retiro'),
      ]).show,
      isEmpty,
    );
  });
  test('closed order clearing assignment does not produce release alert', () {
    final state = OrderNotificationRules.store(null, [
      _order('Listo para retiro', courier: 12),
    ]).state;
    final batch = OrderNotificationRules.store(state, [_order('Cancelado')]);
    expect(batch.show.single.title, 'Pedido FD-1 cancelado');
  });
  test('initial store snapshot does not replay historical events', () {
    final batch = OrderNotificationRules.store(null, [
      _order('Retirado', courier: 12),
      _order('Entregado', courier: 13, id: 2),
    ]);
    expect(batch.show, isEmpty);
  });
}
