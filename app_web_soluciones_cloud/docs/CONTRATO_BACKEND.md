# Contrato app ↔ backend (Nina Picking)

Documento para Favio (backend). Resume **qué datos lee la app** y **qué Cloud Functions llama**.
Los nombres están centralizados en `lib/config/app_config.dart` (`Colecciones` y `Funciones`):
si el backend usa otros nombres, se cambian solo ahí.

## 1. Colecciones de Firestore

| Colección | Campos que usa la app |
|---|---|
| `usuarios/{uid}` (uid = UID de Firebase Auth) | `nombre`, `correo`, `rol` (`vendedor` \| `almacenero` \| `supervisor` \| `gerente`), `activo` (bool) |
| `ubicaciones/{id}` | `puesto` ("254", "260", "261"), `zona`, `estante`, `nivel` |
| `productos/{id}` | `codigo` (p. ej. `NIN-001`), `nombre`, `categoria`, `precio`, `stock`, `stockMinimo`, `ubicacionId`, `unidad` |
| `pedidos/{id}` | `codigo`, `cliente`, `telefonoCliente`, `canal`, `prioridad`, `horaRecojo` (Timestamp), `estado`, `vendedorId`, `vendedorNombre`, `almaceneroId`, `almaceneroNombre`, `total`, `cantidadItems`, `observaciones`, `fechaCreacion`, `fechaInicioPicking`, `fechaFinPicking` |
| `items_pedido/{id}` | `pedidoId`, `productoId`, `codigoProducto`, `nombreProducto`, `cantidadSolicitada`, `cantidadRecolectada`, `precioUnitario`, `ubicacionId` |
| `incidencias/{id}` | `pedidoId`, `productoId`, `nombreProducto`, `tipo`, `descripcion`, `estado` (`abierta`), `reportadoPorId`, `reportadoPorNombre`, `fecha` |

Valores de enumeraciones:

- `estado`: `pendiente` → `en_preparacion` → `preparado` → `validado` / `rechazado` → `despachado`
- `prioridad`: `alta`, `media`, `baja`
- `canal`: `presencial`, `whatsapp`, `telefono`, `redes_sociales`
- `tipo` (incidencia): `faltante`, `danado`, `incorrecto`, `diferencia_stock`

Consultas que hace la app (no requieren índices compuestos):

- `pedidos` ordenado por `fechaCreacion` desc (límite 300)
- `pedidos` where `estado` in [...]
- `items_pedido` where `pedidoId` == X

## 2. Cloud Functions (callable, región `us-central1`)

Todas requieren usuario autenticado. Los errores de negocio deben lanzarse con
`HttpsError('failed-precondition' | 'invalid-argument' | 'permission-denied' | 'not-found', 'mensaje en español')`:
la app muestra el mensaje tal cual al usuario.

| Función | Rol permitido | Entrada (`data`) | Respuesta | Debe validar / hacer |
|---|---|---|---|---|
| `registrarPedido` | vendedor, supervisor | `cliente`, `telefonoCliente?`, `canal`, `prioridad`, `horaRecojo` (ISO 8601 UTC), `observaciones?`, `items: [{productoId, cantidad}]`, `operacionId` | `{ pedidoId }` | Cantidades > 0 y ≤ stock; genera `codigo`; calcula `total` con el precio del servidor; crea pedido (`pendiente`) + `items_pedido` en una transacción |
| `tomarPedido` | almacenero | `pedidoId` | `{}` | Solo si `estado == pendiente` (transacción, evita que dos almaceneros lo tomen); pone `en_preparacion`, `almaceneroId/Nombre`, `fechaInicioPicking` |
| `confirmarRecoleccion` | almacenero asignado | `pedidoId`, `itemId`, `codigoProducto`, `cantidad`, `operacionId` | `{}` | Pedido `en_preparacion` y del almacenero; el código coincide; `cantidad` > 0 y ≤ pendiente; stock suficiente; **en una transacción** suma `cantidadRecolectada` y descuenta `stock`. Si `operacionId` ya se procesó, no hacer nada (evita descuentos duplicados) |
| `finalizarPreparacion` | almacenero asignado | `pedidoId` | `{}` | Todos los ítems completos; pone `preparado` y `fechaFinPicking` |

`operacionId` es un id único que genera la app por cada operación; sirve para que el backend
ignore reintentos (por ejemplo, guardarlo en una colección `operaciones`).

## 3. Lo que la app escribe directo en Firestore

Solo `incidencias` (crear). Todo lo demás pasa por las funciones, así las Security Rules pueden
**prohibir que la app modifique `stock`, `estado` o `items_pedido`**.

## 4. Modo sin funciones (solo desarrollo)

Si las funciones todavía no están desplegadas, se puede ejecutar:

```
flutter run -d chrome --dart-define=USAR_FIREBASE=true --dart-define=USAR_FUNCIONES=false
```

En ese modo la app hace las mismas operaciones con transacciones de Firestore desde el cliente
(`lib/data/firebase_repositorios.dart`). Requiere reglas temporales que permitan esas escrituras;
**no usar en la entrega final**.
