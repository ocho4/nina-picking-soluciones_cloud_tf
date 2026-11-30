import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/formato.dart';
import '../../core/tema.dart';
import '../../core/widgets.dart';
import '../../data/repositorios.dart';
import '../../models/modelos.dart';

/// Detalle de un pedido (vista de consulta para ventas). Se actualiza en
/// tiempo real cuando el almacenero avanza la preparación.
class PedidoDetalleScreen extends StatelessWidget {
  const PedidoDetalleScreen({super.key, required this.pedidoId});

  final String pedidoId;

  @override
  Widget build(BuildContext context) {
    final repo = context.read<NinaRepository>();
    return Scaffold(
      appBar: AppBar(title: const Text('Detalle del pedido')),
      body: StreamBuilder<Pedido?>(
        stream: repo.pedido(pedidoId),
        builder: (context, snap) {
          if (snap.hasError) return VistaMensaje.error(snap.error!);
          if (snap.connectionState == ConnectionState.waiting) return const Cargando();
          final p = snap.data;
          if (p == null) {
            return const VistaMensaje(icono: Icons.search_off, titulo: 'El pedido no existe');
          }
          final vendedor = p.vendedorNombre.trim();
          return AnchoMaximo(
            ancho: 760,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text(p.codigo, style: Theme.of(context).textTheme.titleLarge),
                      const Spacer(),
                      EtiquetaEstado(p.estado),
                    ]),
                    const SizedBox(height: 10),
                    _Linea('Cliente', p.cliente),
                    if ((p.telefonoCliente ?? '').isNotEmpty) _Linea('Teléfono', p.telefonoCliente!),
                    _Linea('Canal', p.canal.etiqueta),
                    _Linea('Prioridad', p.prioridad.etiqueta),
                    _Linea('Hora de recojo', Formato.recojo(p.horaRecojo)),
                    _Linea('Registrado', Formato.fechaHora(p.fechaCreacion)),
                    _Linea('Vendedor', vendedor.isEmpty ? 'No registrado' : vendedor),
                    if (p.almaceneroNombre != null) _Linea('Almacenero', p.almaceneroNombre!),
                    if ((p.observaciones ?? '').isNotEmpty) _Linea('Observaciones', p.observaciones!),
                    if (p.contingencia) const _Linea('Atención', 'En contingencia (personal de reemplazo)'),
                    const Divider(height: 24),
                    _LineaEstados(actual: p.estado),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
              Text('Productos', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              StreamBuilder<List<ItemPedido>>(
                stream: repo.itemsDePedido(pedidoId),
                builder: (context, s) {
                  if (s.hasError) return VistaMensaje.error(s.error!);
                  if (!s.hasData) return const Cargando();
                  final items = s.requireData;
                  // Builds anteriores grababan cero aun sin precios unitarios.
                  final total =
                      p.total == 0 &&
                          (items.isEmpty ||
                              items.any((i) => i.precioUnitario == null))
                      ? null
                      : p.total;
                  return Column(
                    children: [
                      Card(
                        child: Column(
                          children: [
                            if (items.isEmpty)
                              const ListTile(
                                leading: Icon(Icons.shopping_cart_outlined),
                                title: Text(
                                  'Este pedido no tiene productos registrados',
                                ),
                              ),
                            for (final i in items)
                              ListTile(
                                title: Text(i.nombreProducto),
                                subtitle: Text(
                                  [
                                    if (i.codigoProducto.isNotEmpty)
                                      i.codigoProducto,
                                    if (i.precioUnitario != null)
                                      '${Formato.soles(i.precioUnitario!)} c/u',
                                    'Recolectado: ${i.cantidadRecolectada}/${i.cantidadSolicitada}',
                                  ].join('\n'),
                                ),
                                isThreeLine: true,
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      'x${i.cantidadSolicitada}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    if (i.subtotal != null)
                                      Text(Formato.soles(i.subtotal!)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Card(
                        child: ListTile(
                          title: const Text(
                            'Total',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: total == null
                              ? const Text('Importe no registrado')
                              : null,
                          trailing: total == null
                              ? null
                              : Text(
                                  Formato.soles(total),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ]),
          );
        },
      ),
    );
  }
}

class _Linea extends StatelessWidget {
  const _Linea(this.titulo, this.valor);
  final String titulo;
  final String valor;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 130, child: Text(titulo, style: TextStyle(color: Colors.grey.shade600))),
          Expanded(child: Text(valor, style: const TextStyle(fontWeight: FontWeight.w500))),
        ]),
      );
}

/// Seguimiento visual del estado:
/// Pendiente → En preparación → Armado → Validado → Embalado → Despachado.
class _LineaEstados extends StatelessWidget {
  const _LineaEstados({required this.actual});
  final EstadoPedido actual;

  static const _flujo = [
    EstadoPedido.pendiente,
    EstadoPedido.enPreparacion,
    EstadoPedido.preparado,
    EstadoPedido.validado,
    EstadoPedido.embalado,
    EstadoPedido.despachado,
  ];

  @override
  Widget build(BuildContext context) {
    if (actual == EstadoPedido.rechazado) {
      return const Etiqueta(
          texto: 'Pedido rechazado en validación', color: NinaColores.error, icono: Icons.cancel);
    }
    final idx = _flujo.indexOf(actual);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < _flujo.length; i++) ...[
        Expanded(
          child: Column(children: [
            CircleAvatar(
              radius: 12,
              backgroundColor: i <= idx ? NinaColores.estado(_flujo[i]) : Colors.grey.shade300,
              child: Icon(i <= idx ? Icons.check : Icons.circle, size: 14, color: Colors.white),
            ),
            const SizedBox(height: 4),
            Text(_flujo[i].etiqueta,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: i <= idx ? Colors.black87 : Colors.grey)),
          ]),
        ),
      ],
    ]);
  }
}
