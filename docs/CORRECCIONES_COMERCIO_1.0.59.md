# FlashDrop 1.0.59+59 - QA Comercio

Fecha: 2026-12-01. Base: main 52a2700 mas las correcciones de cliente 1.0.58.
No incluye cambios de backend ni despliegues. No se ha publicado esta rama.

## Alcance de esta APK

| Punto | Cambio | Verificacion |
| --- | --- | --- |
| D-01 | Precio entero CLP: 6800 y 6.800 guardan 6800. Editar 1500.0 muestra 1500. No se redondean precios heredados fraccionarios. | Parser y formulario con proveedor falso; sin cambios a productos reales. |
| D-22 | Rechaza decimales, cero, negativos, formatos ambiguos y montos sobre 10.000.000. Envia un entero JSON. | Limite exacto, limite + 1 y formatos invalidos. |
| D-30 | Advertencia persistente sobre el listado si el permiso esta apagado o el canal de pedidos esta bloqueado/silenciado. Boton a los ajustes correspondientes. Reconsulta al volver a la app y cada 30 segundos. | Pruebas de canales y widgets; falta repetir en telefono con permisos reales. |
| D-31 | Habilita autoRunOnBoot y autoRunOnMyPackageReplaced, tambien al actualizar un servicio existente. Antes de consultar pedidos tras arrancar, valida sesion, rol y disponibilidad. Advierte sobre bateria restringida y servicio inactivo; ofrece guia para autoinicio. | Configuracion y guardas comprobadas por tests. Cierre pendiente: reinicio real en dos marcas. |

La advertencia no cierra el comercio ni modifica permisos o preferencias del
telefono. El chequeo de sonido se limita al canal; no garantiza volumen audible
ni evita No molestar. Sigue siendo sondeo local cada 30 segundos, no push.

## Pruebas de aceptacion en telefono

1. Instalar sobre la version anterior sin desinstalar, abrir y entrar a Comercio.
2. Editar un producto con 6.800 y comprobar que se guarda y vuelve como $6.800.
3. Probar 1500,50, 1500.50, 0, -1 y 10000001: no deben guardarse. 10000000 si.
4. Apagar notificaciones en Ajustes, volver a Comercio: advertencia visible.
   Abrir Ajustes desde ella, habilitar y volver: se actualiza sin cerrar sesion.
5. Bloquear solo Pedidos nuevos; despues silenciar solo ese canal. Verificar
   advertencia y acceso al canal, sin recrearlo para saltarse decisiones del usuario.
6. Permitir ejecucion sin restricciones de bateria. En Xiaomi/Redmi, revisar
   tambien Inicio automatico en los ajustes propios del fabricante.
7. Dejar la sesion de Comercio activa y recibiendo pedidos; reiniciar, desbloquear
   sin abrir FlashDrop y crear un pedido desde otro dispositivo/cuenta. Registrar
   aviso fijo, aviso del pedido, hora y latencia. Repetir en dos marcas, conectado
   y sin cargador. Un telefono forzado a detener la app no equivale a un reinicio normal.
8. Repetir con sesion cerrada y con comercio sin recibir pedidos: no debe sondear
   como comercio activo. Comprobar que Cliente y Delivery siguen funcionando.

No habia dispositivos ADB conectados al preparar esta entrega. D-31 no puede
considerarse cerrado solo porque compila o pasan los tests.

## Verificacion de la entrega

- 247 tests aprobados con USE_DEMO_MODE=false y AUTO_APPROVE_TEST_PAYMENTS=true.
- flutter analyze --no-pub: sin incidencias.
- Build Android release correcto; version 1.0.59, codigo 59,
  paquete com.javier.flashdrop.floci.
- Manifest final incluye RECEIVE_BOOT_COMPLETED, RebootReceiver,
  BOOT_COMPLETED y MY_PACKAGE_REPLACED. Sin receptor duplicado propio.
- Firma verificada: misma clave de pruebas que las APK 1.0.57 y 1.0.58.
  No es una entrega firmada para Play Store.
- Banner revisado visualmente en capturas de widgets de 320 y 430 px de ancho.
  Estas capturas no sustituyen pruebas de permisos en un dispositivo real.
- API_BASE_URL=http://76-13-168-23.sslip.io. Conserva el pago simulado aprobado
  automaticamente solo para el flujo fake; no modifica pagos reales.
- APK: C:\Users\javie\Desktop\FlashDrop-PRUEBA-v1.0.59-Comercio.apk
- SHA256: 2E87E6350BECEE006AB5B44B5F6E171CC1C383C3804EE8DA1C0BA0B55BDD7EA3

## Resto del plan: pendiente, no incluido

| Etapa | Puntos |
| --- | --- |
| 2 | D-06 geocodificacion/comuna; D-09 sesion; D-10 espacios en clave; D-11 resumen de pedidos antiguos. |
| 3 | D-16 motivo obligatorio; D-14 conflictos 409; D-03 HTTPS coordinado con infraestructura. D-22 si esta incluido arriba. |
| 4 | D-12 banner de conexion; D-13 doble pulsacion; D-15 motivo de cancelacion; D-17 horarios; D-18 localizacion; D-19 calificaciones recibidas; D-20 ventas vacias; D-21 telefono; D-23 cambios sin guardar; D-24 pin lejano; D-25 detalles visuales. |

Tambien quedan para la integracion siguiente refundStatus y NO_STORE_RESPONSE.
No se afirma que esos datos ya aparezcan en esta APK.

## Backend consultado

El PR GessofDev/Flashdrop #121 estaba fusionado en main al revisar el 1 de
diciembre. Esto no acredita su despliegue en el servidor. Los cambios de esta
entrega son locales de Flutter/Android y no necesitan ese despliegue para corregir
precios, comprobar permisos o configurar el arranque del servicio.
