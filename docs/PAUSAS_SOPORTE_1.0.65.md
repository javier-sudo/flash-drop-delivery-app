# Flutter 1.0.65+65: soporte 1.0, plan version 5

Base: main beee137, app 1.0.64. No requiere dependencias nuevas.

- ACCOUNT_SUSPENDED con 403 al ingresar muestra Cuenta suspendida / Tu cuenta
  está suspendida, contacta a soporte. Otros 403 conservan su explicacion; no
  se deduce una suspension a partir de texto libre o un fallo generico.
- COURIER_BLOCKED al tomar pedidos muestra Tu cuenta de repartidor esta
  bloqueada / Contacta a soporte. Queda preparado para el PR de orders.
- Ajustes y cabecera del panel de pedidos del comercio muestran pausa,
  plazo y motivo. Una pausa indefinida se identifica sin inventar una fecha.
- El interruptor conserva el valor del dueno pero queda deshabilitado mientras
  haya una pausa. La app no llama al resume interno ni almacena su clave.
- Ajustes actualiza al volver a la app, manualmente, cada 30 segundos y al
  vencimiento anunciado. No borra los horarios que se estan editando. Si falla
  la consulta, bloquea el interruptor hasta confirmar el estado de nuevo.
- Un reloj de telefono adelantado no habilita por su cuenta un local: consulta
  al backend. Los campos ausentes son compatibles con el backend anterior.
- No cambia la vista del cliente, la renovacion de sesion, pedidos en curso,
  portal ni el flujo de pagos. Se conserva la variante QA con pagos FAKE.

## Verificacion local

386 pruebas Flutter aprobadas (377 existentes + 9 nuevas), flutter analyze
sin incidencias y APK release compilada. Las pruebas nuevas incluyen texto
grande en pantalla de 360 px, bloqueo del interruptor, conservacion del
borrador de horarios, reconsulta al vencer y errores HTTP.

No certifica telefono real ni integracion con la pausa de catalog hasta que
se revise y despliegue la nueva migracion y endpoints del backend. No se
cambiaron configuraciones, roles, pedidos ni datos del servidor.

APK de QA: C:\Users\javie\Desktop\FlashDrop-PRUEBA-v1.0.65-PausasSoporte.apk
Paquete com.javier.flashdrop.floci, versionCode 65. Firma comprobada: conserva
el certificado de QA de la 1.0.64. SHA256 de la APK:
6B938A52AD0734F3B6ACA530D1CC9FF0C09EB0BD203A6D040613259CA81623EF

Los cambios estan locales en codex/support-pauses-mobile. No se hizo commit,
push, merge ni despliegue de esta entrega.
