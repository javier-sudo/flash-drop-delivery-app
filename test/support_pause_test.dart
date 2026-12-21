import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:proyecto_app_delivery_gessof/src/models/api_failure.dart';
import 'package:proyecto_app_delivery_gessof/src/pages/restaurant/store_settings_page.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/app_alert.dart';
import 'package:proyecto_app_delivery_gessof/src/utils/store_support_pause.dart';
import 'store_availability_test.dart' show StoreProvider;

class _PausedStore extends StoreProvider {
  String? reason = 'Incidente de operación QA';
  String? until;
  int switches = 0;
  bool readFails = false;
  @override
  Map<String, dynamic> get data => {
    ...super.data,
    'open': reason == null && accepting,
    'pausedUntil': until,
    'pauseReason': reason,
  };
  @override
  Future<Map<String, dynamic>> getMyRestaurant() async {
    if (readFails) throw Exception('red no disponible');
    return data;
  }

  @override
  Future<Map<String, dynamic>> updateMyRestaurantOpen(bool value) async {
    switches++;
    return super.updateMyRestaurantOpen(value);
  }
}

void main() {
  for (final code in ['ACCOUNT_SUSPENDED', 'COURIER_BLOCKED']) {
    test('$code is preserved through the HTTP parser and explained', () {
      final response = apiResponse(
        http.Response(jsonEncode({'code': code}), 403),
      );
      final alert = AppAlert.fromResponse(
        response,
        action: code == 'ACCOUNT_SUSPENDED'
            ? AlertAction.login
            : AlertAction.claim,
      );
      expect(
        alert.message,
        code == 'ACCOUNT_SUSPENDED'
            ? 'Tu cuenta está suspendida, contacta a soporte'
            : 'Contacta a soporte.',
      );
      expect(
        alert.title,
        code == 'ACCOUNT_SUSPENDED'
            ? 'Cuenta suspendida'
            : 'Tu cuenta de repartidor está bloqueada',
      );
      expect(alert.title, isNot('Acción no autorizada'));
    });
  }

  test(
    'generic forbidden is not confused with a suspension or courier block',
    () {
      final response = apiResponse(http.Response('{"error":"FORBIDDEN"}', 403));
      expect(
        AppAlert.fromResponse(response, action: AlertAction.login).title,
        'Acción no autorizada',
      );
      expect(
        AppAlert.fromResponse(response, action: AlertAction.claim).title,
        'Acción no autorizada',
      );
    },
  );

  test(
    'absent fields remain backward compatible and indefinite has no invented expiry',
    () {
      expect(StoreSupportPause.fromStore({'open': false}).active, isFalse);
      expect(StoreSupportPause.fromStore(null).message, isEmpty);
      final pause = StoreSupportPause.fromStore({
        'pauseReason': 'Incidente QA',
      });
      expect(pause.active, isTrue);
      expect(pause.until, isNull);
      expect(pause.message, contains('sin fecha de término'));
      final expired = StoreSupportPause.fromStore({
        'pauseReason': 'Incidente QA',
        'pausedUntil': '2000-01-01T10:00:00',
      });
      expect(
        expired.active,
        isTrue,
        reason: 'Only the server can lift a suspension',
      );
    },
  );

  test('deadline with a time zone is shown as the same instant', () {
    final pause = StoreSupportPause.fromStore({
      'pauseReason': 'Incidente QA',
      'pausedUntil': '2099-12-01T18:35:00-03:00',
    });
    expect(pause.until!.toUtc(), DateTime.utc(2099, 12, 1, 21, 35));
  });

  Future<void> mount(WidgetTester tester, _PausedStore provider) async {
    await tester.pumpWidget(
      MaterialApp(home: StoreSettingsPage(provider: provider)),
    );
    await tester.pumpAndSettle();
    addTearDown(() async => tester.pumpWidget(const SizedBox()));
  }

  testWidgets(
    'indefinite pause disables switch without changing owner preference',
    (tester) async {
      final provider = _PausedStore();
      await mount(tester, provider);
      expect(
        find.textContaining('Pausado por soporte sin fecha de término:'),
        findsOneWidget,
      );
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged,
        isNull,
      );
      await tester.tap(find.byType(SwitchListTile));
      await tester.pump();
      expect(provider.switches, 0);
      expect(provider.accepting, isTrue);
    },
  );

  testWidgets(
    'finite pause shows deadline, reason and fits narrow large-text screen',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final provider = _PausedStore()
        ..until = '2099-12-01T18:35:00'
        ..reason =
            'Incidente de operación QA con una descripción suficientemente larga para varias líneas.';
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: StoreSettingsPage(provider: provider),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('hasta las 18:35'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'periodic refresh observes support resume and preserves unsaved hours',
    (tester) async {
      final provider = _PausedStore()
        ..hours = [
          {'day': 1, 'opensAt': '09:00', 'closesAt': '18:00'},
        ];
      await mount(tester, provider);
      await tester.tap(find.byTooltip('Eliminar horario'));
      await tester.pumpAndSettle();
      provider.reason = null;
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(find.textContaining('Pausado por soporte'), findsNothing);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged,
        isNotNull,
      );
      expect(
        find.text('Lunes'),
        findsNothing,
        reason: 'The refresh must not overwrite hours being edited',
      );
    },
  );

  testWidgets(
    'refresh failure disables stale switch and retry restores current state',
    (tester) async {
      final provider = _PausedStore()..reason = null;
      await mount(tester, provider);
      provider.readFails = true;
      await tester.tap(find.byTooltip('Actualizar disponibilidad'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged,
        isNull,
      );
      provider.readFails = false;
      provider.reason = 'Pausa por revisión de soporte';
      await tester.tap(find.byTooltip('Actualizar disponibilidad'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Pausa por revisión de soporte'),
        findsOneWidget,
      );
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged,
        isNull,
      );
    },
  );

  testWidgets(
    'expiry rechecks server without silently lifting pause on phone clock',
    (tester) async {
      final provider = _PausedStore()
        ..until = DateTime.now()
            .add(const Duration(seconds: 2))
            .toIso8601String();
      await mount(tester, provider);
      provider.reason = null;
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged,
        isNotNull,
      );
    },
  );
}
