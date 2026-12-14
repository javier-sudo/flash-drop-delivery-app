# FlashDrop 1.0.62+62 - avisos para los tres perfiles

Fecha: 2026-12-09 (America/Santiago).
Base: version local 1.0.61, conservando los cambios de QA anteriores.
Alcance: Flutter y APK de QA. No modifica backend, permisos ni base de datos.

## Avisos de acciones

| Perfil | Situacion detectada | Aviso / comportamiento |
| --- | --- | --- |
| Delivery | Otro repartidor tomo un pedido (409 con causa reconocida) | Pedido ya tomado; explica que otro repartidor lo tomo y recarga los disponibles. |
| Delivery | Ya tiene pedidos en ruta | Ya tienes una ruta en curso; actualiza sin decir que otro repartidor gano. |
| Delivery | Ruta todavia no creada | Ruta aun no habilitada; no inventa que fue tomada. |
| Delivery | Conflicto sin causa especifica | Ruta no disponible; actualiza sin adivinar el motivo. |
| Delivery | Seleccion de locales distintos | Pedidos de locales diferentes; mantiene la seleccion para corregirla. |
| Delivery | Toma correcta | Ruta asignada; indica que debe confirmar el retiro en el comercio. |
| Delivery | Retiro, entrega, liberacion o anulacion en conflicto | Explica que cambio el pedido y reconcilia la ruta. |
| Delivery | PIN incorrecto | Codigo incorrecto y numero de intentos restantes si lo informa el servidor. |
| Delivery | PIN renovado | Pide al cliente el codigo nuevo; nunca muestra el PIN en la alerta. |
| Delivery | Entrega bloqueada (423) | Pide actualizar y contactar soporte; no afirma que fue cancelada sin confirmacion. |
| Delivery | Anulacion sin permiso (403) | Explica que requiere autorizacion de soporte. |
| Comercio | Aceptar, dejar listo o rechazar cuando el pedido cambio | Explica el conflicto y recarga; no muestra una confirmacion falsa. |
| Comercio | Producto guardado o desactivado | Confirmacion despues de respuesta satisfactoria. |
| Comercio | Error de producto, categoria, imagen o precio | Mantiene el formulario y explica la validacion / limite de imagen de 5 MB. |
| Comercio | Guardar horario o disponibilidad | Confirmacion al guardar; ante error mantiene el estado anterior. |
| Comercio | Guardado parcial de zona | Distingue ubicacion guardada de radio sin confirmar. |
| Cliente | Comercio cerrado, falta de producto o fuera de cobertura | Mensaje especifico segun causa reconocida; conserva el carrito. |
| Cliente | Crear pedido sin respuesta cierta | Pide revisar Mis pedidos antes de volver a confirmar; conserva la clave de idempotencia. |
| Cliente | Cancelacion demasiado tarde | Explica que el pedido avanzo o tiene repartidor; vuelve a consultar. |
| Cliente | Cancelacion confirmada | Confirma cancelacion; no promete una devolucion ya realizada. |
| Cliente | Pago en conflicto o sin respuesta | Pide consultar el mismo pedido y no crear otro ni pagar de nuevo a ciegas. |
| Todos | 401 | Distingue credenciales de ingreso de sesion que debe verificarse; conserva la renovacion de 1.0.61. |
| Todos | 403, 404/410, 413, 429 | Permiso, registro no disponible, imagen grande o espera por exceso de intentos. |
| Todos | Timeout, red, 5xx, respuesta HTML o mal formada | Mensaje legible sin stack, URL privada, token ni detalle SQL. Conserva el codigo HTTP para clasificarlo. |
| Todos | Perfil, foto, calificaciones, eliminacion, registro, historial y ventas | Usa mensajes comunes cuando faltaba una explicacion; conserva validaciones y confirmaciones existentes. |

Un 409 no significa siempre que otro repartidor tomo el pedido. La app comprueba
la causa disponible; si el backend no permite distinguirla, usa el aviso neutral.
No convierte un conflicto en exito ni reenvia automaticamente una escritura.

## Notificaciones de cambios observados

- Cliente: conserva recibido, preparando, en camino, entregado, rechazo,
  cancelacion y renovacion del PIN. Agrega pedido listo y repartidor asignado.
- Comercio: conserva pedido nuevo, cancelacion y repartidor asignado. Agrega
  repartidor que libera el pedido, retiro registrado y entrega confirmada.
- Delivery: conserva disponibles agrupados y cancelaciones de su propia ruta.
- Primera consulta / actualizacion de esquema: no reproduce avisos historicos.
- Cada cambio se avisa una vez; una consulta igual no repite el aviso.
- Los avisos no incluyen PIN, correo, telefono ni nombres de terceros.
- Se mantiene la consulta periodica y el servicio existentes. Esto no incorpora
  Firebase ni convierte el sondeo en push remoto.

## Verificacion reproducible

```powershell
flutter analyze --no-pub
flutter test --no-pub --dart-define=USE_DEMO_MODE=false --dart-define=AUTO_APPROVE_TEST_PAYMENTS=true
flutter build apk --release --no-pub --dart-define=USE_DEMO_MODE=false --dart-define=AUTO_APPROVE_TEST_PAYMENTS=true
```

Pruebas nuevas: catalogo de alertas y parseo HTTP, reglas de notificacion y tres
pantallas reales con respuestas falsas controladas (delivery 409, comercio 409 y
cliente 429). Se mantienen las regresiones previas de los flujos y la sesion.
Las pruebas automaticas no crean pedidos en el servidor.

Resultado del 9 de diciembre:

- 335 pruebas aprobadas en la suite completa (52 pruebas nuevas).
- Analisis estatico sin incidencias.
- Tres pruebas de pantalla adicionales ejecutadas con captura y fuentes reales;
  los avisos y sus textos quedaron visibles sin errores de layout.
- APK release compilada; paquete com.javier.flashdrop.floci, version 1.0.62,
  versionCode 62. Firma v1/v2 verificada, igual a la APK 1.0.61 de QA.
- APK: C:\Users\javie\Desktop\FlashDrop-PRUEBA-v1.0.62-Alertas.apk
- SHA256: 8A8F0B145631DD8CDD408E22B4765FEE7AC96D9B9B24FAF18EE6984503D12EA5

## Prueba manual de la APK

1. Instalar sobre la APK anterior de QA sin desinstalar.
2. Dos repartidores seleccionan el mismo pedido listo y confirman la toma:
   uno gana; el otro ve el aviso y la lista actualizada.
3. Aceptar/cancelar desde dispositivos distintos y comprobar que la pantalla
   perdedora explica el cambio sin mostrar una confirmacion falsa.
4. Probar codigo errado, renovado, bloqueo y permiso de anulacion.
5. Probar sin conexion durante creacion/pago/entrega: consultar el estado antes
   de reintentar. No debe vaciar el carrito ni dar por pagado un pedido.
6. Observar las notificaciones nuevas con permisos habilitados; confirmar que
   no se repiten ni muestran PIN en la pantalla bloqueada.

Pendiente: verificacion en telefono real de sonido, bateria, reinicio y segundo
plano. La firma y el pago automatico FAKE siguen siendo de QA, no de produccion.
No se publican cambios en GitHub como parte de esta tarea.
