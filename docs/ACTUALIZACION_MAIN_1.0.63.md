# FlashDrop 1.0.63+63 - actualizacion de contratos de main

Fecha: 2026-12-14 (America/Santiago).
Backend revisado: GessofDev/Flashdrop, main `08f24b6cc6e7fed744aa9c10b58624e6052831e3`.
Incluye el seguimiento movil de los PR #139, #140 y #141 y contratos disponibles
desde #138. Conserva las correcciones locales de QA de 1.0.58 a 1.0.62.

## Cambios para el telefono

- Ayuda y soporte en los tres perfiles y acceso desde el pedido o la ruta.
  Listado paginado, formulario con motivos segun el rol, numero de pedido,
  descripcion validada, conversacion, estado y resolucion del reporte.
- La creacion conserva la clave de idempotencia al reintentar una respuesta
  perdida. Un mensaje sin confirmacion no se reenvia automaticamente.
  No muestra agentes internos ni usa claves internas desde el telefono.
- El detalle consulta respuestas cada 30 segundos mientras la app esta activa;
  se detiene al pasar a segundo plano y actualiza al volver. No es push remoto.
- El comercio carga solo pedidos activos para trabajar. Sin pagar, entregados
  y cancelados/rechazados se consultan por separado en paginas de 30, con
  Cargar mas y reintento sin borrar lo ya cargado. La lista respeta el orden
  del servidor y no inventa totales del historial.
- Las observaciones parciales conservan el estado de avisos. Si un pedido sale
  de activos, se consulta su detalle para observar cancelacion o entrega.
- Rechazar exige elegir SIN_STOCK, LOCAL_CERRADO, ALTA_DEMANDA,
  FUERA_COBERTURA u OTRO; OTRO requiere detalle. Envia reasonCode y reasonText.
- Una respuesta 400 al confirmar el pago provoca una nueva consulta del mismo
  pedido. Un pago vencido no conserva botones de aprobacion o reintento.
- La pantalla de pago muestra refundStatus PENDIENTE, HECHO o FALLIDO y sigue
  consultando una devolucion pendiente. No convierte null en dinero devuelto.
  Una devolucion FAKE esta identificada como simulada, no bancaria.
- Muestra NO_STORE_RESPONSE y PAGO_VENCIDO en el seguimiento. Los avisos de
  cancelacion distinguen esos motivos sin exponer el PIN ni datos personales.
- Fotos de producto: limite de 2 MB antes de subir, consistente con catalog.

## Lo que sigue fuera del APK

- F6 y panel administrativo: tarifas, politicas, alta de repartidores y
  asignacion de duenos se mantienen en la web. No se agregan permisos nuevos.
- Instalar esta APK no despliega ni configura el portal de soporte. El equipo
  debe habilitar el conector en su servidor y operar el cierre de tickets alli.
- El riesgo transaccional del webhook de pagos reales no se corrige en Flutter.
  Se conserva la aprobacion automatica solo para URLs FAKE validas y vigentes
  en la compilacion de QA. Nunca marca pagado solo en el telefono.
- No se ejecutan escrituras ni pruebas de carga contra el servidor en esta tarea.

## Verificacion reproducible

```powershell
flutter analyze --no-pub
flutter test --no-pub --dart-define=USE_DEMO_MODE=false --dart-define=AUTO_APPROVE_TEST_PAYMENTS=true
flutter test --no-pub test/main_followup_screens_test.dart --dart-define=CAPTURE_MAIN_FOLLOWUP=true
flutter build apk --release --no-pub --dart-define=USE_DEMO_MODE=false --dart-define=AUTO_APPROVE_TEST_PAYMENTS=true
```

Regresion de partida: 335 pruebas aprobadas antes de los cambios.
Se agregan 22 pruebas de contratos y pantallas, sin usar el servidor real:
filtros/paginacion, imagen de 2 MB y exceso, rechazo con motivo, soporte
autenticado, limites de texto y categorias, 429, perdida de respuesta,
devoluciones, pago vencido, historial y preservacion del estado de avisos.

Resultado: 357 pruebas aprobadas en la suite completa; analisis estatico sin
incidencias. APK release compilada con USE_DEMO_MODE=false y aprobacion
automatica FAKE de QA, paquete com.javier.flashdrop.floci, versionCode 63.
Firma v1/v2 verificada, mismo certificado que la APK 1.0.62 de QA.

APK: C:\Users\javie\Desktop\FlashDrop-PRUEBA-v1.0.63-Actualizada.apk
SHA256: 754EF265A83F8A7072F4CC2DCE023069A33BE8395C487606A300F81F3CBEBB8A
No se publica ni se fusiona nada en GitHub como parte de esta tarea.

Pendiente manual: validar notificaciones/sonido, reinicio y segundo plano en
telefono real, y el circuito de soporte contra el portal desplegado. El ticket
QA #1 no se cierra ni se modifica como parte de esta actualizacion.
