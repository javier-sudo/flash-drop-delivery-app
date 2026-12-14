# FlashDrop 1.0.60+60 - historial de Delivery

Fecha: 2026-12-01. Conserva las correcciones de Cliente 1.0.58 y Comercio 1.0.59.

## PR revisado

Nicolas: https://github.com/GessofDev/Flashdrop/pull/122

PR fusionado en el backend, commit d039e1435de9f5f4028670e03f33ce01ab5b2c99.
Agrega code, restaurantName y total a GET /api/delivery/routes. Los CD de orders
y delivery para ese commit aparecian exitosos al revisar GitHub Actions.
No se realizo una consulta autenticada al servidor ni una prueba en telefono.

No se encontro un PR nuevo de Nicolas en el repositorio movil durante esta
revision. Esta entrega adapta Flutter al contrato del PR #122; no fusiona un
supuesto PR movil ni atribuye al backend cambios exclusivos de Flutter.

## Cambios incluidos

- Historial muestra el codigo, comercio y total de cada pedido entregado.
- Si code falta o esta vacio, usa FD-<orderId publico>; nunca el ID de la ruta.
  Si no hay ID publico valido, muestra Pedido sin codigo.
- Si falta el comercio, muestra Comercio no informado. No intenta deducirlo
  a partir del texto de la direccion.
- Un monto ausente o invalido se identifica como Monto no informado, no como $0.
  El cero informado explicitamente sigue siendo un cero valido.
- La suma se llama Total de pedidos: NO es la ganancia del repartidor.
  Si faltan importes, se identifica como Total conocido de pedidos y se muestra
  cuantas entregas carecen de monto. Si faltan todos, no se inventa una suma.
- Solo suma rutas con estado Entregado. No suma rutas activas o canceladas.
- Corrige el error al reintentar/actualizar que devolvia un Future desde setState.
  El historial vacio permite deslizar para actualizar.
- Ajusta textos y montos para pantallas pequenas y texto ampliado.
- Conserva una sola consulta al endpoint, sin consultas adicionales por pedido.

## Verificacion

- Suite completa: 257 tests aprobados con USE_DEMO_MODE=false y
  AUTO_APPROVE_TEST_PAYMENTS=true. flutter analyze --no-pub sin incidencias.
- 10 pruebas especificas: contrato HTTP autenticado y campos aditivos, datos
  completos, faltantes, vacios, ID publico/UUID numerico, cero, NaN/Infinity,
  negativos, suma parcial, reintento, refresco vacio y anchos 320/430 con texto 1.5x.
- Capturas de widgets disponibles localmente en build/qa-delivery.
- No se crearon pedidos ni se modificaron datos reales para estas pruebas.
- Capturas revisadas visualmente en ambos anchos y con texto ampliado.
- Configuracion de QA conservada: API_BASE_URL=http://76-13-168-23.sslip.io,
  USE_DEMO_MODE=false, AUTO_APPROVE_TEST_PAYMENTS=true. Solo aprueba el pago fake.
- APK release compilada: paquete com.javier.flashdrop.floci, codigo 60,
  version 1.0.60; misma firma de pruebas de 1.0.59.
- Archivo: C:\Users\javie\Desktop\FlashDrop-PRUEBA-v1.0.60-Delivery.apk
- SHA256: 4D06BB40F845FDCB9B2B5B7F805BC6F0C90237C68C3E3E5046252675FB7C02DD

## Para probar en el telefono

1. Instalar 1.0.60 sobre la version anterior, sin desinstalar.
2. Entrar a Delivery y abrir Historial. Verificar FD, comercio y monto de entregas
   anteriores; comprobar la suma de los totales conocidos.
3. Hacer una entrega de prueba completa y volver al historial: debe aparecer.
4. Probar Actualizar deslizando y Reintentar tras una falla de conexion.
5. Comprobar que los filtros de pedidos disponibles y las acciones de Cliente y
   Comercio siguen funcionando como en 1.0.59.

No se cierra aqui el resto del plan de Comercio ni todos los puntos B1-B8 de
Delivery mencionados por Nicolas. La prueba de reinicio D-31 sigue pendiente
en telefonos reales. No se publicaron cambios en GitHub ni se modifico el backend.
