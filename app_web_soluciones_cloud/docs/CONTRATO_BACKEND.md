# Contrato app ↔ Firestore (Nina Picking)

La entrega usa **Firebase Authentication y Cloud Firestore**. La app lee y escribe mediante el SDK de Firebase. Los permisos se aplican con `firestore.rules` y las operaciones que afectan varios documentos usan transacciones. El APK v5 se compiló con `USAR_FIREBASE=true`.

## Colecciones

| Ruta | Uso |
|---|---|
| `usuarios/{uid}` | Perfil, rol y estado activo de la cuenta autenticada. |
| `productos/{id}` | Código, nombre, categoría, precio, stock, `stockReservado`, umbral, ubicación y unidad del catálogo. Disponible = stock − stockReservado. |
| `ubicaciones/{id}` | Puesto, zona, estante y nivel. |
| `pedidos/{id}` | Venta, estado, vendedor (`vendedorUid`), almacenero asignado (`operarioUid`), total, fechas, `resumenItems` (productoId → cantidad, para priorizar por stock), `contingencia` y `reservaId` opcional. |
| `pedidos/{id}/items/{itemId}` | Producto, cantidades solicitadas y recolectadas, precio unitario y ubicación registrados en el pedido. |
| `incidentes/{id}` | Motivo, pedido, producto opcional, estado, usuario que reportó y fecha. |
| `metricas/{AAAA-MM-DD}` | Opcional: datos diarios cargados a mano. Si existen, reemplazan el cálculo automático de ese día. |
| `reservas/{id}` | Cliente, canal, `lineas` (productoId → cantidad), total, adelanto (≥ 20 %), estado (`activa`, `convertida`, `liberada`), `venceEn` (48 h) y `pedidoId` al convertirse. |

El estado de un pedido sigue la secuencia **Pendiente → En preparación → Armado → Validado → Embalado → Despachado**. Un pedido **Armado** también puede pasar a **Rechazado**.

## Operaciones

- **Vendedor.** Registra el pedido y sus ítems en una transacción que consulta el precio y stock del catálogo. El registro del pedido conserva el precio del momento.
- **Vendedor (reservas).** Aparta productos por 48 horas con un adelanto mínimo del 20 %. La transacción aumenta `stockReservado`; al convertir la reserva en pedido o liberarla, lo devuelve.
- **Almacenero.** Toma el pedido (indicando si atiende en contingencia), confirma las cantidades y lo marca como armado. La app confirma la recolección y descuenta el stock dentro de la misma transacción.
- **Supervisor.** Valida, registra el embalaje, despacha o rechaza un pedido armado. El rechazo y su incidencia se guardan juntos. El pedido rechazado queda bloqueado para despacho y conserva el movimiento de stock ya realizado durante la recolección.
- **Gerente.** Gestiona productos y ubicaciones. La edición de la ficha de un producto conserva su stock actual.
- **Panel.** Calcula las ventas del día y los indicadores del informe con los datos de la app:
  - IND-01 inducción: semanas desde el primer picking de cada almacenero hasta completar 10 pedidos seguidos sin error.
  - IND-02 productividad: pedidos armados / horas de despacho (del primer inicio al último fin de picking de cada almacenero por día).
  - IND-03 tasa de errores: pedidos rechazados o con incidencia de producto incorrecto / pedidos armados × 100.
  - IND-04 ausentismo: minutos promedio de picking en contingencia − minutos promedio del turno habitual.
  - IND-05 adopción: almaceneros activos con picking registrado en el período / almaceneros activos × 100.
- **Escáner Android.** Lee el texto de un código de barras o QR y lo compara con el `codigo` del producto registrado en el ítem. El ingreso manual está disponible en la misma pantalla.

## Publicación y verificación

Antes de publicar `firestore.rules` en `grupo2ninaventas`, comparar el archivo con las reglas activas y conservar los cambios que haya hecho el equipo. Con una sesión autorizada de Firebase, ejecutar desde este directorio:

```sh
firebase deploy --only firestore:rules --project grupo2ninaventas
```

Después de publicar, probar el flujo vendedor → almacenero → supervisor en Android y confirmar que el gerente pueda editar catálogo y ubicaciones.
