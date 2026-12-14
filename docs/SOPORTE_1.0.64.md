# FlashDrop 1.0.64+64 - pantallas de soporte

Fecha: 2026-12-14 (America/Santiago).
Base: app local 1.0.63, sin descartar correcciones de QA anteriores.
Contrato contrastado con el mensaje del equipo y main del backend
`36d461ab3971815570b941ee0a3cac4b55520211` (incluye PR #142).
No modifica backend, despliegues, roles, portal ni datos del servidor.

## Pantallas y acceso

- Perfil del cliente y del repartidor, y menu del comercio: Ayuda y soporte.
- Seguimiento del cliente, detalle del comercio y barra de la ruta del delivery:
  acceso con el pedido asociado cuando se conoce un unico pedido.
- Mis reportes: codigo SOP, categoria, estado, fecha local de creacion y pedido;
  lista de 20 por pagina, Cargar mas y actualizacion manual/deslizando.
- ESPERANDO_USUARIO destaca Tienes una respuesta, tambien en el detalle.
- Nuevo reporte: categorias exactas del perfil; pedido obligatorio u opcional
  segun categoria; descripcion de 10 a 1000 caracteres, sin HTML ni controles.
- Acepta numero, codigo FD o UUID canonico y envia la referencia al backend.
- Detalle: descripcion, conversacion con remitentes Soporte/Tu, fecha de cada
  mensaje, estado y resumen de resolucion. Nunca muestra el agente interno.
- Responder exige de 2 a 1000 caracteres y no reenvia automaticamente mensajes
  cuya confirmacion se perdio. Conserva el texto cuando falla el envio.
- RESUELTO explica la reapertura al responder dentro de 7 dias. La vigencia
  se valida en el servidor; no se deduce una fecha limite desde updatedAt.
- CERRADO es de solo lectura y ofrece crear otro reporte conservando rol y
  pedido. El usuario de la app no cierra tickets ni actua como soporte.

## Contrato HTTP

Usa el JWT habitual y exclusivamente /api/support/tickets y sus subrutas.
No hay claves internas, Firebase, push ni tareas adicionales en segundo plano.
Actualiza al abrir, volver a la app y deslizar; se conserva el boton Actualizar.

La creacion usa Idempotency-Key UUID por intento logico. El mismo formulario
reutiliza la clave al reintentar el mismo contenido y evita un doble envio.
Si cambia el contenido, usa una clave nueva. No persiste texto sensible del
reporte en almacenamiento local para conservar el borrador entre reinicios.

| Respuesta | Comportamiento |
| --- | --- |
| 400 | Muestra message del backend, conserva el formulario o la respuesta. |
| 404 | Explica que el recurso no existe o no pertenece a la cuenta; retira una conversacion previamente cargada. |
| 409 con existingTicketId | Abre ese reporte existente sin crear otro. Se conserva el ID del cuerpo de error, fuera de data. |
| 409 sin ID | Explica el conflicto o plazo vencido y conserva el texto. |
| 429 al crear | Informa el limite de 5 reportes por hora. |
| 429 al responder | Informa el limite de 20 mensajes por hora. |
| Red/timeout/5xx | No muestra detalles internos ni reenvia una escritura automaticamente. |

## Verificacion

```powershell
flutter analyze --no-pub
flutter test --no-pub --dart-define=USE_DEMO_MODE=false --dart-define=AUTO_APPROVE_TEST_PAYMENTS=true
flutter test --no-pub test/main_followup_screens_test.dart --dart-define=CAPTURE_MAIN_FOLLOWUP=true
flutter build apk --release --no-pub --dart-define=USE_DEMO_MODE=false --dart-define=AUTO_APPROVE_TEST_PAYMENTS=true
```

Se agregan 20 regresiones especificas en support_alignment_test.dart: parseo
del conflicto, UUID, roles/categorias, fechas, errores, doble toque, formulario
conservado, reapertura confirmada, cierre y acceso desde delivery.
Las pruebas usan cuentas/datos sinteticos y respuestas controladas, no crean
reportes ni pedidos en el servidor. La prueba humana ida/vuelta con un agente
del portal y un telefono real no se considera aprobada por estas regresiones.

Resultado final: 377 pruebas aprobadas, analisis estatico sin incidencias y
11 pruebas de pantallas repetidas con fuentes reales para inspeccion visual.
APK release compilada, paquete com.javier.flashdrop.floci, versionCode 64;
firma validada y certificado igual al de la version 1.0.63.

APK: C:\Users\javie\Desktop\FlashDrop-PRUEBA-v1.0.64-Soporte.apk
SHA256: C6D442EA9186DEFB63DB6E98E985FBAE1A234B1419A3E08C5F4B74A1E876AC15

La APK conserva la firma de QA y la aprobacion automatica solamente de pagos
FAKE validos de la version anterior. No es una entrega de pagos reales.

## Revalidacion y publicacion

El 14 de diciembre se repitio la suite completa: 377 pruebas aprobadas y
analisis estatico sin incidencias. Ademas, se aprobaron 10 comprobaciones de
soporte contra el servidor: autenticacion obligatoria, listado y paginacion,
consulta del detalle propio, actualizacion y aislamiento entre cuentas.
Se hicieron 13 solicitudes, incluidos 3 inicios de sesion con cuentas QA ya
existentes; no se crearon reportes, mensajes, pedidos ni cuentas.

Estas comprobaciones no sustituyen la prueba real de crear un reporte desde
la APK y recibir/responder a un agente del portal, que sigue pendiente.

La entrega para GitHub incluye la version 1.0.64 y las correcciones locales
acumuladas desde la 1.0.57 (cliente, comercio, repartidor y alertas), junto con
sus pruebas y notas de las versiones 1.0.58 a 1.0.64. No incluye APK, claves,
credenciales QA, resultados privados ni cambios de los microservicios.
Se publica en la rama codex/client-qa-fixes para revision contra main.
