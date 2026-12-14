# FlashDrop 1.0.61+61 - integracion de QA del repartidor

Fecha: 2026-12-02 (America/Santiago).
Entrada: entrega-javier-qa-1.0.57.zip de Nicolas, guia DOCX, guia Markdown y patch.
Integrado sobre la version local 1.0.60, no sobre una copia antigua de 1.0.57.
Conserva Cliente 1.0.58, Comercio 1.0.59 e Historial Delivery 1.0.60.

## Cambios incluidos

| Punto | Implementacion |
| --- | --- |
| B1 | Un 401 comprueba/renueva la sesion. El rechazo definitivo limpia tokens y emite un solo evento por sesion. En primer plano vuelve al ingreso con mensaje y limpia el carrito. En segundo plano marca No disponible, muestra un solo aviso y detiene el servicio. |
| B2 | Errores HTTP, datos mal formados y resultados parciales no se convierten en listas vacias ni borran la base de avisos. Una lista vacia valida si actualiza la base. |
| B3 | Tocar un aviso desde Perfil o Historial del delivery vuelve a Pedidos, incluso si esa ruta ya estaba abierta. |
| B4 | Incorpora y carga reglas ProGuard para conservar tipos genericos de Gson y clases de notificaciones en release. |
| B5 | Conserva la solucion de 1.0.60: codigo publico, comercio y total; no inventa $0 ante datos faltantes; identifica sumas parciales y distingue el total de pedidos de las ganancias. |
| B6 | Solo anuncia cancelaciones de rutas previamente asignadas, retiradas o en camino; no de pedidos que el repartidor solo vio disponibles. |
| B7 | Rayo monocromo para avisos y servicio, declarado en Android y protegido frente a la reduccion de recursos. Lo configura al iniciar y al actualizar un servicio existente. |
| B8 | Etiquetas accesibles, seleccion y claves estables para Soltar/Anular, Motivo obligatorio, Disponible y tarjetas de pedidos. |

## Adaptaciones al parche recibido

- No se reemplazo el historial actual por la variante antigua del parche.
  El cero explicitamente informado sigue siendo valido y un dato ausente no.
- Se mantuvieron autoRunOnBoot, autoRunOnMyPackageReplaced y las advertencias
  de permisos/bateria agregadas en 1.0.59.
- Un refresh que falla temporalmente (por ejemplo 503) conserva la sesion y
  disponibilidad. No se reutiliza como si fuera una renovacion exitosa.
- Si el servidor rechaza tambien el token nuevo, se limpia la sesion antes de
  anunciar su vencimiento. El evento no se duplica ante varios 401 simultaneos.
- Una pantalla abierta detecta tambien tokens borrados por otro isolate.
- La navegacion al ingreso sigue funcionando aunque falle la limpieza auxiliar.
- No se reenvian automaticamente operaciones de creacion o pago tras un 401.
  La renovacion en primer plano permite que la siguiente consulta se recupere.
- Se integro codigo y pruebas sin importar el commit ni sus trailers.
  No se ejecutaron git am, cambios de main, pushes o despliegues del instructivo.

## Verificacion automatica

- Suite completa: 283 pruebas aprobadas con USE_DEMO_MODE=false y
  AUTO_APPROVE_TEST_PAYMENTS=true.
- flutter analyze --no-pub: sin incidencias.
- Incluye los tests de Nicolas aplicables y regresiones adicionales de sesion,
  403, renovacion transitoria, respuesta mal formada, resultados parciales,
  navegacion real al ingreso, limpieza de carrito, cambio de pestanas y seleccion
  accesible. Conserva las pruebas de precios, direcciones, pagos y cobertura.
- Referencia de configuracion Android: documentacion del plugin utilizado,
  https://pub.dev/packages/flutter_local_notifications/versions/17.2.4
- APK release compilada: com.javier.flashdrop.floci, version 1.0.61, codigo 61.
  Firma verificada, igual a la version anterior de QA.
- Recurso ic_stat_flashdrop y su metadata verificados dentro de la APK final;
  reglas TypeToken y com.dexterous presentes en la configuracion final de R8.
- APK: C:\Users\javie\Desktop\FlashDrop-PRUEBA-v1.0.61-QA-Repartidor.apk
- SHA256: 9191AF2B6C5C871D6B8478E11210FBC6457CFE6CF8EECC4E30F24ADA16D2B54D

## Pruebas manuales pendientes

1. Instalar sobre la version anterior sin desinstalar; ingresar como delivery.
2. Probar tomar, soltar, retirar, anular y entregar pedidos de prueba.
3. Provocar una sesion revocada con la app abierta: debe ir al ingreso con mensaje.
   Repetir en segundo plano: un aviso, servicio detenido y No disponible.
4. Desconectar Internet temporalmente: no debe cerrar sesion ni borrar avisos.
5. Desde Perfil e Historial, tocar un aviso real: debe abrir Pedidos.
6. Revisar rayo en Android 13/14 y TalkBack en los controles del delivery.
7. En release, crear y cancelar avisos; revisar que no aparezca el error de TypeToken.
8. Repetir el reinicio D-31 en dos marcas: desbloquear sin abrir FlashDrop y crear
   el pedido desde otro telefono. Revisar permisos, bateria y autoinicio del fabricante.

No habia dispositivos ADB conectados. Compilar y pasar tests no acredita las
pruebas reales de Android ni cierra D-31.

## Limites

No modifica backend ni datos reales y no publica cambios en GitHub.
No resuelve los restantes puntos del plan de Comercio de 22 brechas.
Conserva API_BASE_URL=http://76-13-168-23.sslip.io y el pago fake de QA automatico.
La firma es de pruebas, no una configuracion de publicacion en Play Store.
Se guardo una copia completa de fuentes 1.0.60 antes de integrar el ZIP.
