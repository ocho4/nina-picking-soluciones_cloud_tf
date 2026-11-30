import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/validaciones.dart';
import '../../core/widgets.dart';
import '../../data/repositorios.dart';
import '../../models/modelos.dart';
import '../auth/sesion_controller.dart';

/// Acceso rápido al registro de incidencias desde el picking.
/// (El módulo completo de incidencias —listado y cambio de estado— es del
/// integrante 3; este formulario guarda en la misma colección `incidentes`.)
class RegistrarIncidenciaScreen extends StatefulWidget {
  const RegistrarIncidenciaScreen({super.key, required this.pedido, required this.items, this.itemInicial, this.rechazar = false});

  final Pedido pedido;
  final List<ItemPedido> items;
  final ItemPedido? itemInicial;
  final bool rechazar;

  @override
  State<RegistrarIncidenciaScreen> createState() => _RegistrarIncidenciaScreenState();
}

class _RegistrarIncidenciaScreenState extends State<RegistrarIncidenciaScreen> {
  final _form = GlobalKey<FormState>();
  final _descripcion = TextEditingController();
  TipoIncidencia _tipo = TipoIncidencia.faltante;
  late ItemPedido? _item = widget.itemInicial;
  bool _guardando = false;

  @override
  void dispose() {
    _descripcion.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_guardando || !_form.currentState!.validate()) return;
    setState(() => _guardando = true);
    final u = context.read<SesionController>().usuario!;
    final repo = context.read<NinaRepository>();
    final incidencia = Incidencia(
      id: '',
      pedidoId: widget.pedido.id,
      productoId: _item?.productoId,
      nombreProducto: _item?.nombreProducto,
      tipo: _tipo,
      descripcion: _descripcion.text.trim(),
      reportadoPorId: u.uid,
      reportadoPorNombre: u.nombre,
      fecha: DateTime.now(),
    );
    final ok = await ejecutarConMensajes(
      context,
      () => widget.rechazar ? repo.rechazarPedido(incidencia, u) : repo.registrarIncidencia(incidencia),
      exito: widget.rechazar ? 'Pedido rechazado e incidencia registrada.' : 'Incidencia registrada.',
    );
    if (mounted) setState(() => _guardando = false);
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.rechazar
          ? 'Rechazar ${widget.pedido.codigo}'
          : 'Incidencia · ${widget.pedido.codigo}')),
      body: Form(
        key: _form,
        child: AnchoMaximo(
          ancho: 640,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            if (widget.rechazar) const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Text('El pedido quedará bloqueado para despacho. Los productos ya recolectados conservan su movimiento de stock.'),
            ),
            DropdownButtonFormField<TipoIncidencia>(
              initialValue: _tipo,
              decoration: const InputDecoration(labelText: 'Tipo de incidencia'),
              items: [
                for (final t in TipoIncidencia.values) DropdownMenuItem(value: t, child: Text(t.etiqueta)),
              ],
              onChanged: (v) => setState(() => _tipo = v ?? _tipo),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<ItemPedido?>(
              initialValue: _item,
              decoration: const InputDecoration(labelText: 'Producto (opcional)'),
              items: [
                const DropdownMenuItem<ItemPedido?>(value: null, child: Text('Todo el pedido')),
                for (final i in widget.items)
                  DropdownMenuItem<ItemPedido?>(value: i, child: Text('${i.codigoProducto} · ${i.nombreProducto}')),
              ],
              onChanged: (v) => setState(() => _item = v),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descripcion,
              maxLines: 4,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Descripción *',
                hintText: 'Ej.: Solo había 2 unidades en el estante, faltan 3.',
              ),
              validator: (v) => Validaciones.requerido(v, 'una descripción'),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _guardando ? null : _guardar,
              icon: const Icon(Icons.send),
              label: Text(widget.rechazar ? 'Rechazar y registrar incidencia' : 'Registrar incidencia'),
            ),
          ]),
        ),
      ),
    );
  }
}
