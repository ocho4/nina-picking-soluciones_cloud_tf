import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errores.dart';
import '../../core/formato.dart';
import '../../core/tema.dart';
import '../../core/validaciones.dart';
import '../../core/widgets.dart';
import '../../data/repositorios.dart';
import '../../models/modelos.dart';
import '../auth/sesion_controller.dart';

/// Registro de un nuevo pedido por el vendedor.
/// Al guardar, devuelve (Navigator.pop) el id del pedido creado.
class NuevoPedidoScreen extends StatefulWidget {
  const NuevoPedidoScreen({super.key});

  @override
  State<NuevoPedidoScreen> createState() => _NuevoPedidoScreenState();
}

class _NuevoPedidoScreenState extends State<NuevoPedidoScreen> {
  final _form = GlobalKey<FormState>();
  final _cliente = TextEditingController();
  final _telefono = TextEditingController();
  final _observaciones = TextEditingController();
  CanalVenta _canal = CanalVenta.presencial;
  Prioridad _prioridad = Prioridad.media;
  late DateTime _horaRecojo;
  final List<LineaPedido> _lineas = [];
  late Future<List<Producto>> _productos;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final en1h = DateTime.now().add(const Duration(hours: 1));
    _horaRecojo = DateTime(en1h.year, en1h.month, en1h.day, en1h.hour, (en1h.minute ~/ 15) * 15);
    _productos = context.read<NinaRepository>().productos();
  }

  @override
  void dispose() {
    _cliente.dispose();
    _telefono.dispose();
    _observaciones.dispose();
    super.dispose();
  }

  double? get _total => NuevoPedido.calcularTotal(_lineas);

  Future<void> _elegirHora() async {
    final fecha = await showDatePicker(
      context: context,
      initialDate: _horaRecojo,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (fecha == null || !mounted) return;
    final hora = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_horaRecojo));
    if (hora == null) return;
    setState(() => _horaRecojo = DateTime(fecha.year, fecha.month, fecha.day, hora.hour, hora.minute));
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
    if (elegido == null) return;
    if (elegido.disponible <= 0) {
      if (mounted) mostrarMensaje(context, '${elegido.nombre} no tiene stock.', error: true);
      return;
    }
    setState(() => _lineas.add(LineaPedido(producto: elegido, cantidad: 1)));
  }

  Future<void> _guardar() async {
    if (_guardando || !_form.currentState!.validate()) return;
    final pedido = NuevoPedido(
      cliente: _cliente.text.trim(),
      telefonoCliente: _telefono.text.trim().isEmpty ? null : _telefono.text.trim(),
      canal: _canal,
      prioridad: _prioridad,
      horaRecojo: _horaRecojo,
      lineas: List.of(_lineas),
      observaciones: _observaciones.text.trim().isEmpty ? null : _observaciones.text.trim(),
    );
    final error = Validaciones.nuevoPedido(pedido);
    if (error != null) {
      mostrarMensaje(context, error, error: true);
      return;
    }
    setState(() => _guardando = true);
    try {
      final usuario = context.read<SesionController>().usuario!;
      final id = await context.read<NinaRepository>().registrarPedido(pedido, usuario);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) mostrarMensaje(context, mensajeDeError(e), error: true);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo pedido')),
      body: FutureBuilder<List<Producto>>(
        future: _productos,
        builder: (context, snap) {
          if (snap.hasError) {
            return VistaMensaje.error(snap.error!, onReintentar: () {
              setState(() => _productos = context.read<NinaRepository>().productos());
            });
          }
          if (!snap.hasData) return const Cargando();
          return Form(
            key: _form,
            child: AnchoMaximo(
              ancho: 760,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 120), children: [
                _seccion('Datos del cliente'),
                TextFormField(
                  key: const Key('campo_cliente'),
                  controller: _cliente,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Cliente *', prefixIcon: Icon(Icons.person)),
                  validator: (v) => Validaciones.requerido(v, 'el nombre del cliente'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _telefono,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Teléfono (opcional)', prefixIcon: Icon(Icons.phone)),
                  validator: Validaciones.telefono,
                ),
                const SizedBox(height: 20),
                _seccion('Datos de la venta'),
                DropdownButtonFormField<CanalVenta>(
                  initialValue: _canal,
                  decoration: const InputDecoration(labelText: 'Canal de venta', prefixIcon: Icon(Icons.storefront)),
                  items: [
                    for (final c in CanalVenta.values) DropdownMenuItem(value: c, child: Text(c.etiqueta)),
                  ],
                  onChanged: (v) => setState(() => _canal = v ?? _canal),
                ),
                const SizedBox(height: 12),
                const Text('Prioridad'),
                const SizedBox(height: 6),
                SegmentedButton<Prioridad>(
                  segments: [
                    for (final p in Prioridad.values)
                      ButtonSegment(value: p, label: Text(p.etiqueta)),
                  ],
                  selected: {_prioridad},
                  onSelectionChanged: (s) => setState(() => _prioridad = s.first),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: Colors.grey.shade300)),
                  tileColor: Colors.white,
                  leading: const Icon(Icons.schedule),
                  title: const Text('Hora de recojo'),
                  subtitle: Text(Formato.recojo(_horaRecojo)),
                  trailing: const Icon(Icons.edit_calendar),
                  onTap: _elegirHora,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _observaciones,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Observaciones (opcional)'),
                ),
                const SizedBox(height: 20),
                Row(children: [
                  Expanded(child: _seccion('Productos (${_lineas.length})')),
                  TextButton.icon(
                    key: const Key('boton_agregar_producto'),
                    onPressed: () => _agregarProducto(snap.data!),
                    icon: const Icon(Icons.add_shopping_cart),
                    label: const Text('Agregar'),
                  ),
                ]),
                if (_lineas.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text('Aún no agregaste productos.'),
                  ),
                for (final l in _lineas) ...[
                  LineaProducto(
                    key: ValueKey(l.producto.id),
                    linea: l,
                    onCambio: () => setState(() {}),
                    onQuitar: () => setState(() => _lineas.remove(l)),
                  ),
                  const SizedBox(height: 8),
                ],
              ]),
            ),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: BoxDecoration(color: Colors.white, boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 8, offset: const Offset(0, -2)),
          ]),
          child: Row(children: [
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Total'),
                Text(Formato.importe(_total),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: NinaColores.primario)),
              ]),
            ),
            FilledButton.icon(
              key: const Key('boton_guardar_pedido'),
              onPressed: _guardando ? null : _guardar,
              icon: _guardando
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.save),
              label: const Text('Registrar pedido'),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _seccion(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(t, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
      );
}

/// Fila de un producto en el pedido con control de cantidad validado contra el stock.
class LineaProducto extends StatefulWidget {
  const LineaProducto({super.key, required this.linea, required this.onCambio, required this.onQuitar});

  final LineaPedido linea;
  final VoidCallback onCambio;
  final VoidCallback onQuitar;

  @override
  State<LineaProducto> createState() => LineaProductoState();
}

class LineaProductoState extends State<LineaProducto> {
  late final TextEditingController _cant = TextEditingController(text: '${widget.linea.cantidad}');

  @override
  void dispose() {
    _cant.dispose();
    super.dispose();
  }

  void _fijar(int v) {
    widget.linea.cantidad = v;
    _cant.text = '$v';
    widget.onCambio();
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.linea;
    final p = l.producto;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.nombre, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('${p.codigo} · ${Formato.importe(p.precio)} · Disponible: ${p.disponible}',
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
              Text('Subtotal: ${Formato.importe(l.subtotal)}', style: const TextStyle(fontSize: 13)),
            ]),
          ),
          IconButton(
            onPressed: l.cantidad > 1 ? () => _fijar(l.cantidad - 1) : null,
            icon: const Icon(Icons.remove_circle_outline),
          ),
          SizedBox(
            width: 64,
            child: TextFormField(
              controller: _cant,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.all(8)),
              autovalidateMode: AutovalidateMode.onUserInteraction,
              validator: (v) {
                final n = int.tryParse(v ?? '');
                if (n == null || n <= 0) return 'Mín. 1';
                if (n > p.disponible) return 'Máx. ${p.disponible}';
                return null;
              },
              onChanged: (v) {
                l.cantidad = int.tryParse(v) ?? 0;
                widget.onCambio();
              },
            ),
          ),
          IconButton(
            onPressed: l.cantidad < p.disponible ? () => _fijar(l.cantidad + 1) : null,
            icon: const Icon(Icons.add_circle_outline),
          ),
          IconButton(
            tooltip: 'Quitar',
            onPressed: widget.onQuitar,
            icon: const Icon(Icons.delete_outline, color: NinaColores.error),
          ),
        ]),
      ),
    );
  }
}

/// Hoja inferior para buscar y elegir un producto del catálogo.
class SelectorProducto extends StatefulWidget {
  const SelectorProducto({super.key, required this.productos, required this.yaAgregados});

  final List<Producto> productos;
  final Set<String> yaAgregados;

  @override
  State<SelectorProducto> createState() => SelectorProductoState();
}

class SelectorProductoState extends State<SelectorProducto> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final lista = widget.productos
        .where((p) => !widget.yaAgregados.contains(p.id))
        .where((p) =>
            q.isEmpty ||
            p.nombre.toLowerCase().contains(q) ||
            p.codigo.toLowerCase().contains(q) ||
            p.categoria.toLowerCase().contains(q))
        .toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Buscar producto por nombre, código o categoría',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        Expanded(
          child: lista.isEmpty
              ? const VistaMensaje(icono: Icons.search_off, titulo: 'Sin resultados')
              : ListView.builder(
                  itemCount: lista.length,
                  itemBuilder: (_, i) {
                    final p = lista[i];
                    final sinStock = p.disponible <= 0;
                    return ListTile(
                      enabled: !sinStock,
                      title: Text(p.nombre),
                      subtitle: Text(p.categoria.trim().isEmpty
                          ? p.codigo
                          : '${p.codigo} · ${p.categoria.trim()}'),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(Formato.importe(p.precio), style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text(sinStock ? 'Sin stock' : 'Disponible: ${p.disponible}',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: p.stockBajo ? NinaColores.error : Colors.grey.shade600)),
                        ],
                      ),
                      onTap: () => Navigator.pop(context, p),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
