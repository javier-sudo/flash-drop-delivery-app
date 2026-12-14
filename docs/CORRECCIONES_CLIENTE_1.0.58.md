# Correcciones del cliente - 1.0.58

Cambios derivados de la revision QA del 26-11-2026, aplicados el 01-12-2026.

## Alcance

- Selector de perfil: cada tarjeta expone un boton accesible independiente,
  con su nombre de accion y descripcion. El cliente se puede seleccionar por
  nombre sin depender de coordenadas de pantalla.
- Inicio del cliente: direccion, buscador y carrito son acciones accesibles
  independientes; el carrito comunica su cantidad de productos.
- Iconos de cerrar producto, cambiar cantidad, limpiar busqueda y actualizar
  pedido/pago incluyen nombres accesibles ademas de sus tooltips.
- Mis pedidos: los pedidos Pendiente de pago se agrupan en Por pagar y dejan
  de aumentar el contador En curso. Siguen disponibles en Todos y en su filtro
  propio mediante Revisar pago; no se borran ni se cambian sus estados.
- Pantalla de pago: vencimiento en formato dia/mes/ano y hora local, indicacion
  clara del plazo terminado y sin accion de aprobacion de un pago vencido.
- El titulo Pago de prueba/Pedido de prueba requiere una URL simulada valida;
  un flag QA por si solo no etiqueta una URL real como simulada.
- Version: `1.0.58+58`. La aprobacion automatica sigue desactivada por defecto.

## Limites importantes

El listado del backend no incluye vencimiento ni estado de la transaccion.
La app no calcula vencimientos a partir de la antiguedad del pedido, no hace
consultas adicionales por cada tarjeta y no inventa estados Cancelado o
Expirado. El vencimiento se consulta en la pantalla de pago con el contrato
existente. El cierre definitivo de pagos antiguos sigue siendo del backend.

No se modifican el historial del delivery, su validacion del PIN ni la etiqueta
Tarjeta del comercio. Tampoco se alteran microservicios, datos del servidor,
notificaciones o reglas de autorizacion de pedidos.

## Verificacion

- Se reprodujeron con pruebas los fallos del selector accesible, el contador
  de pedidos activos y las etiquetas/fechas de pago antes de corregirlos.
- `flutter analyze --no-pub`: limpio.
- `flutter test --no-pub --reporter expanded`: 207 pruebas aprobadas.
- `flutter test --no-pub --dart-define=AUTO_APPROVE_TEST_PAYMENTS=true
  test/automatic_test_payment_test.dart test/client_qa_fixes_test.dart
  test/brechas_screens_test.dart --reporter expanded`: 25 aprobadas.
- Seis pruebas nuevas cubren filtros sin mutaciones del servidor, navegacion
  por el boton accesible del rol, acciones del inicio, vencimiento, nombre
  accesible de actualizar y ausencia de una etiqueta QA falsa en URLs reales.

No habia un celular conectado al ejecutar esta revision. Estas comprobaciones
no sustituyen probar el APK en el dispositivo ni demuestran soporte completo
del arbol accesible de Flutter release con Mobilewright.

## APK de pruebas

```powershell
flutter build apk --release --no-pub --dart-define=API_BASE_URL=http://76-13-168-23.sslip.io --dart-define=USE_DEMO_MODE=false --dart-define=AUTO_APPROVE_TEST_PAYMENTS=true
```

Instalar como actualizacion de la 1.0.57, sin desinstalar, para conservar datos.
Este APK usa pagos simulados de QA; no publicarlo como una version de cobros
reales. No contiene credenciales de prueba.
