# Contrato app ↔ Firestore (Nina Picking)

La entrega usa **Firebase Authentication y Cloud Firestore**. La app lee y escribe mediante el SDK de Firebase. Los permisos se aplican con `firestore.rules` y las operaciones que afectan varios documentos usan transacciones. El APK v5 se compiló con `USAR_FIREBASE=true`.

## Colecciones

| Ruta | Uso |
|---|---|
| `usuarios/{uid}` | Perfil, rol y estado activo de la cuenta autenticada. |
| `productos/{id}` | Código, nombre, categoría, precio, stock, umbral, ubicación y unidad del catálogo. |
| `ubicaciones/{id}` | Puesto, zona, estante y nivel. |
| `pedidos/{id}` | Venta, estado, vendedor (`vendedorUid`), almacenero asignado (`operarioUid`), total y fechas. |
| `pedidos/{id}/items/{itemId}` | Producto, cantidades solicitadas y recolectadas, precio unitario y ubicación registrados en el pedido. |
| `incidentes/{id}` | Motivo, pedido, producto opcional, estado, usuario que reportó y fecha. |
| `metricas/{AAAA-MM-DD}` | Datos diarios de productividad y errores. |

El estado de un pedido sigue la secuencia **Pendiente → En preparación → Armado → Validado → Despachado**. Un pedido **Armado** también puede pasar a **Rechazado**.

## Operaciones

- **Vendedor.** Registra el pedido y sus ítems en una transacción que consulta el precio y stock del catálogo. El registro del pedido conserva el precio del momento.
- **Almacenero.** Toma el pedido, confirma las cantidades y lo marca como armado. La app confirma la recolección y descuenta el stock dentro de la misma transacción.
- **Supervisor.** Valida, despacha o rechaza un pedido armado. El rechazo y su incidencia se guardan juntos. El pedido rechazado queda bloqueado para despacho y conserva el movimiento de stock ya realizado durante la recolección.
- **Gerente.** Gestiona productos y ubicaciones. La edición de la ficha de un producto conserva su stock actual.
- **Panel.** Calcula las ventas del día con los importes registrados. Lee `pedidosArmados`, `horasDespacho` y `pedidosConError` de `metricas` para calcular productividad y tasa de errores. Los documentos diarios aún requieren una fuente de datos. Mientras falten, la app muestra la medición pendiente y su meta.
- **Escáner Android.** Lee el texto de un código de barras o QR y lo compara con el `codigo` del producto registrado en el ítem. El ingreso manual está disponible en la misma pantalla.

## Publicación y verificación

Antes de publicar `firestore.rules` en `grupo2ninaventas`, comparar el archivo con las reglas activas y conservar los cambios que haya hecho el equipo. Con una sesión autorizada de Firebase, ejecutar desde este directorio:

```sh
firebase deploy --only firestore:rules --project grupo2ninaventas
```

Después de publicar, probar el flujo vendedor → almacenero → supervisor en Android y confirmar que el gerente pueda editar catálogo y ubicaciones.
