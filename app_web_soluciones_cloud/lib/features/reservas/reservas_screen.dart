import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errores.dart';
import '../../core/formato.dart';
import '../../core/permisos.dart';
import '../../core/tema.dart';
import '../../core/validaciones.dart';
import '../../core/widgets.dart';
import '../../data/repositorios.dart';
import '../../models/modelos.dart';
import '../auth/sesion_controller.dart';
import '../ventas/nuevo_pedido_screen.dart';
import '../ventas/pedido_detalle_screen.dart';

/// Reservas y stock comprometido: apartados de 48 horas con adelanto del
/// 20 %. El stock apartado no se puede vender hasta que la reserva se
/// convierta en pedido o se libere.
class ReservasScreen extends StatefulWidget {
  const ReservasScreen({super.key});

  @override
  State<ReservasScreen> createState() => _ReservasScreenState();
}

class _ReservasScreenState extends State<ReservasScreen> {
  late final _repo = context.read<NinaRepository>();
  late final _reservas = _repo.reservas();
  late final _productos = _repo.observarProductos();
  EstadoReserva? _filtro = EstadoReserva.activa;

  Future<void> _nueva() async {
    final id = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const NuevaReservaScreen()),
    );
    if (id != null && mounted) {
      mostrarMensaje(context, 'Reserva registrada. Stock apartado por 48 h.');
    }
  }

  Future<void> _convertir(Reserva r, Usuario u) async {
    if (!await confirmar(
          context,
          titulo: 'Convertir ${r.codigo}',
          mensaje:
              'Se creará un pedido para ${r.cliente} con los productos '
              'apartados y pasará a la cola de picking.',
          aceptar: 'Crear pedido',
        ) ||
        !mounted) {
      return;
    }
    String? pedidoId;
    final ok = await ejecutarConMensajes(
      context,
      () async {
        pedidoId = await _repo.convertirReserva(r, u);
      },
      exito: 'Pedido creado desde la reserva.',
    );
    if (ok && mounted && pedidoId != null) {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => PedidoDetalleScreen(pedidoId: pedidoId!),
        ),
      );
    }
  }

  Future<void> _liberar(Reserva r, Usuario u) async {
    if (!await confirmar(
          context,
          titulo: 'Liberar ${r.codigo}',
          mensaje:
              'El stock apartado vuelve a estar disponible para la venta. '
              'Coordina la devolución del adelanto '
              '(${Formato.soles(r.adelanto)}) según la política de la tienda.',
          aceptar: 'Liberar stock',
        ) ||
        !mounted) {
      return;
    }
    await ejecutarConMensajes(
      context,
      () => _repo.liberarReserva(r, u),
      exito: 'Stock liberado.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final usuario = context.watch<SesionController>().usuario!;
    final puedeCrear = Permisos.registrarReserva(usuario.rol);
    return Scaffold(
      floatingActionButton: puedeCrear
          ? FloatingActionButton.extended(
              key: const Key('boton_nueva_reserva'),
              onPressed: _nueva,
              icon: const Icon(Icons.bookmark_add_outlined),
              label: const Text('Nueva reserva'),
            )
          : null,
      body: StreamBuilder<List<Reserva>>(
        stream: _reservas,
        builder: (context, snap) {
          if (snap.hasError) return VistaMensaje.error(snap.error!);
          if (!snap.hasData) return const Cargando();
          return StreamBuilder<List<Producto>>(
            stream: _productos,
            builder: (context, prod) {
              final productos = {
                for (final p in prod.data ?? const <Producto>[]) p.id: p,
              };
              final ahora = DateTime.now();
              final lista = snap.requireData
                  .where((r) => _filtro == null || r.estadoEn(ahora) == _filtro)
                  .toList();
              final vencidas = snap.requireData
                  .where((r) => r.estadoEn(ahora) == EstadoReserva.vencida)
                  .length;
              return AnchoMaximo(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        ChoiceChip(
                          label: const Text('Todas'),
                          selected: _filtro == null,
                          onSelected: (_) => setState(() => _filtro = null),
                        ),
                        for (final e in EstadoReserva.values)
                          ChoiceChip(
                            label: Text(
                              e == EstadoReserva.vencida && vencidas > 0
                                  ? '${e.etiqueta} ($vencidas)'
                                  : e.etiqueta,
                            ),
                            selected: _filtro == e,
                            onSelected: (_) => setState(() => _filtro = e),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (lista.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 40),
                        child: VistaMensaje(
                          icono: Icons.bookmark_border,
                          titulo: 'No hay reservas en este estado',
                        ),
                      ),
                    for (final r in lista) ...[
                      _TarjetaReserva(
                        reserva: r,
                        estado: r.estadoEn(ahora),
                        productos: productos,
                        onConvertir:
                            Permisos.registrarReserva(usuario.rol) &&
                                r.estadoEn(ahora) == EstadoReserva.activa
                            ? () => _convertir(r, usuario)
                            : null,
                        onLiberar:
                            Permisos.liberarReserva(usuario.rol) && r.abierta
                            ? () => _liberar(r, usuario)
                            : null,
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _TarjetaReserva extends StatelessWidget {
  const _TarjetaReserva({
    required this.reserva,
    required this.estado,
    required this.productos,
    this.onConvertir,
    this.onLiberar,
  });

  final Reserva reserva;
  final EstadoReserva estado;
  final Map<String, Producto> productos;
  final VoidCallback? onConvertir;
  final VoidCallback? onLiberar;

  @override
  Widget build(BuildContext context) {
    final r = reserva;
    final gris = TextStyle(color: Colors.grey.shade700);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    r.codigo,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Etiqueta(texto: estado.etiqueta, color: NinaColores.reserva(estado)),
              ],
            ),
            const SizedBox(height: 6),
            Text(r.cliente, style: Theme.of(context).textTheme.titleMedium),
            Text(
              [
                r.canal.etiqueta,
                if ((r.telefonoCliente ?? '').isNotEmpty) r.telefonoCliente!,
                if (r.vendedorNombre.isNotEmpty) r.vendedorNombre,
              ].join(' · '),
              style: gris,
            ),
            const SizedBox(height: 8),
            for (final e in r.lineas.entries)
              Text('• ${productos[e.key]?.nombre ?? e.key} x${e.value}'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                Text('Total: ${Formato.soles(r.total)}'),
                Text('Adelanto: ${Formato.soles(r.adelanto)}'),
                Text(
                  'Saldo: ${Formato.soles(r.saldo)}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              estado == EstadoReserva.activa || estado == EstadoReserva.vencida
                  ? 'Vence: ${Formato.recojo(r.venceEn)}'
                  : 'Registrada: ${Formato.fechaHora(r.fechaCreacion)}',
              style: TextStyle(
                color: estado == EstadoReserva.vencida
                    ? NinaColores.error
                    : Colors.grey.shade700,
                fontWeight: estado == EstadoReserva.vencida
                    ? FontWeight.bold
                    : FontWeight.normal,
              ),
            ),
            if (onConvertir != null || onLiberar != null)
              OverflowBar(
                alignment: MainAxisAlignment.end,
                children: [
                  if (onLiberar != null)
                    TextButton(
                      onPressed: onLiberar,
                      child: const Text('Liberar stock'),
                    ),
                  if (onConvertir != null)
                    FilledButton.tonal(
                      onPressed: onConvertir,
                      child: const Text('Convertir en pedido'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Registro de una reserva por el vendedor. Devuelve el id creado.
class NuevaReservaScreen extends StatefulWidget {
  const NuevaReservaScreen({super.key});

  @override
  State<NuevaReservaScreen> createState() => _NuevaReservaScreenState();
}

class _NuevaReservaScreenState extends State<NuevaReservaScreen> {
  final _form = GlobalKey<FormState>();
  final _cliente = TextEditingController();
  final _telefono = TextEditingController();
  final _adelanto = TextEditingController();
  CanalVenta _canal = CanalVenta.presencial;
  final List<LineaPedido> _lineas = [];
  late Future<List<Producto>> _productos;
  bool _guardando = false;
  bool _adelantoEditado = false;

  @override
  void initState() {
    super.initState();
    _productos = context.read<NinaRepository>().productos();
  }

  @override
  void dispose() {
    _cliente.dispose();
    _telefono.dispose();
    _adelanto.dispose();
    super.dispose();
  }

  double? get _total => NuevoPedido.calcularTotal(_lineas);

  double get _adelantoIngresado =>
      double.tryParse(_adelanto.text.replaceAll(',', '.')) ?? 0;

  /// Mientras el vendedor no escriba un monto, sugiere el 20 %.
  void _actualizar() {
    final total = _total;
    if (!_adelantoEditado && total != null) {
      _adelanto.text = Validaciones.adelantoMinimo(total).toStringAsFixed(2);
    }
    setState(() {});
  }

  Future<void> _agregarProducto(List<Producto> productos) async {
    final elegido = await showModalBottomSheet<Producto>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SelectorProducto(
        productos: productos,
        yaAgregados: _lineas.map((l) => l.producto.id).toSet(),
      ),
    );
    if (elegido == null || !mounted) return;
    if (elegido.disponible <= 0) {
      mostrarMensaje(context, '${elegido.nombre} no tiene stock.', error: true);
      return;
    }
    _lineas.add(LineaPedido(producto: elegido, cantidad: 1));
    _actualizar();
  }

  Future<void> _guardar() async {
    if (_guardando || !_form.currentState!.validate()) return;
    final reserva = NuevaReserva(
      cliente: _cliente.text.trim(),
      telefonoCliente: _telefono.text.trim().isEmpty
          ? null
          : _telefono.text.trim(),
      canal: _canal,
      lineas: List.of(_lineas),
      adelanto: _adelantoIngresado,
    );
    final error = Validaciones.nuevaReserva(reserva);
    if (error != null) {
      mostrarMensaje(context, error, error: true);
      return;
    }
    setState(() => _guardando = true);
    try {
      final usuario = context.read<SesionController>().usuario!;
      final id = await context.read<NinaRepository>().registrarReserva(
        reserva,
        usuario,
      );
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) mostrarMensaje(context, mensajeDeError(e), error: true);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _total;
    final minimo = total == null ? null : Validaciones.adelantoMinimo(total);
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva reserva')),
      body: FutureBuilder<List<Producto>>(
        future: _productos,
        builder: (context, snap) {
          if (snap.hasError) return VistaMensaje.error(snap.error!);
          if (!snap.hasData) return const Cargando();
          return Form(
            key: _form,
            child: AnchoMaximo(
              ancho: 760,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
                children: [
                  const Text(
                    'El stock queda apartado por 48 horas con un adelanto '
                    'mínimo del 20 %. Luego se convierte en pedido o se libera.',
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const Key('reserva_cliente'),
                    controller: _cliente,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Cliente *',
                      prefixIcon: Icon(Icons.person),
                    ),
                    validator: (v) =>
                        Validaciones.requerido(v, 'el nombre del cliente'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _telefono,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Teléfono (opcional)',
                      prefixIcon: Icon(Icons.phone),
                    ),
                    validator: Validaciones.telefono,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<CanalVenta>(
                    initialValue: _canal,
                    decoration: const InputDecoration(
                      labelText: 'Canal',
                      prefixIcon: Icon(Icons.storefront),
                    ),
                    items: [
                      for (final c in CanalVenta.values)
                        DropdownMenuItem(value: c, child: Text(c.etiqueta)),
                    ],
                    onChanged: (v) => setState(() => _canal = v ?? _canal),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Productos (${_lineas.length})',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _agregarProducto(snap.requireData),
                        icon: const Icon(Icons.add_shopping_cart),
                        label: const Text('Agregar'),
                      ),
                    ],
                  ),
                  for (final l in _lineas) ...[
                    LineaProducto(
                      key: ValueKey(l.producto.id),
                      linea: l,
                      onCambio: _actualizar,
                      onQuitar: () {
                        _lineas.remove(l);
                        _actualizar();
                      },
                    ),
                    const SizedBox(height: 8),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('reserva_adelanto'),
                    controller: _adelanto,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Adelanto (S/) *',
                      prefixIcon: const Icon(Icons.payments_outlined),
                      helperText: minimo == null
                          ? 'Mínimo 20 % del total'
                          : 'Mínimo ${Formato.soles(minimo)} (20 %)',
                    ),
                    onChanged: (_) {
                      _adelantoEditado = true;
                      setState(() {});
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total: ${Formato.importe(total)}'),
                    Text(
                      total == null
                          ? 'Saldo: —'
                          : 'Saldo: ${Formato.soles((total - _adelantoIngresado).clamp(0, total))}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: NinaColores.primario,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                key: const Key('boton_guardar_reserva'),
                onPressed: _guardando ? null : _guardar,
                icon: const Icon(Icons.bookmark_added_outlined),
                label: const Text('Reservar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
