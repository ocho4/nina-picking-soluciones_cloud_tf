import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../data/repositorios.dart';
import '../../models/modelos.dart';
import '../auth/sesion_controller.dart';

class EdicionInventario extends StatefulWidget {
  const EdicionInventario({
    super.key,
    this.producto,
    this.ubicacion,
    required this.ubicaciones,
    required this.editarUbicacion,
  });

  final Producto? producto;
  final Ubicacion? ubicacion;
  final Map<String, Ubicacion> ubicaciones;
  final bool editarUbicacion;

  @override
  State<EdicionInventario> createState() => _EdicionInventarioState();
}

class _EdicionInventarioState extends State<EdicionInventario> {
  final _form = GlobalKey<FormState>();
  final _valores = <String, String>{};
  late String _ubicacionId = widget.producto?.ubicacionId ?? '';
  bool _guardando = false;

  Widget _campo(
    String etiqueta,
    String? valor, {
    bool fijo = false,
    bool obligatorio = true,
    bool entero = false,
    bool decimal = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      initialValue: valor,
      readOnly: fijo,
      decoration: InputDecoration(labelText: etiqueta),
      keyboardType: entero || decimal
          ? TextInputType.numberWithOptions(decimal: decimal)
          : TextInputType.text,
      validator: (v) {
        final texto = v?.trim() ?? '';
        if (texto.isEmpty) return obligatorio ? 'Completa este campo.' : null;
        final numero = entero
            ? int.tryParse(texto)
            : double.tryParse(texto.replaceAll(',', '.'));
        if ((entero || decimal) &&
            (numero == null || !numero.isFinite || numero < 0)) {
          return 'Ingresa un número válido mayor o igual a cero.';
        }
        if (etiqueta == 'Código de ubicación' &&
            !RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(texto)) {
          return 'Usa letras, números, guiones o guiones bajos.';
        }
        return null;
      },
      onSaved: (v) => _valores[etiqueta] = v?.trim() ?? '',
    ),
  );

  Future<void> _guardar() async {
    final form = _form.currentState!;
    if (_guardando || !form.validate()) return;
    form.save();
    setState(() => _guardando = true);
    final repo = context.read<NinaRepository>();
    final u = context.read<SesionController>().usuario!;
    final ok = await ejecutarConMensajes(context, () async {
      if (widget.editarUbicacion) {
        await repo.guardarUbicacion(
          Ubicacion(
            id: _valores['Código de ubicación']!,
            puesto: _valores['Puesto']!,
            zona: _valores['Zona']!,
            estante: _valores['Estante']!,
            nivel: _valores['Nivel']!,
          ),
          u,
          nueva: widget.ubicacion == null,
        );
      } else {
        await repo.guardarProducto(
          Producto(
            id: widget.producto?.id ?? '',
            codigo: _valores['Código']!,
            nombre: _valores['Nombre']!,
            categoria: _valores['Categoría']!,
            precio: double.tryParse(
              _valores['Precio (S/)']!.replaceAll(',', '.'),
            ),
            stock:
                widget.producto?.stock ?? int.parse(_valores['Stock inicial']!),
            stockMinimo: int.parse(_valores['Stock mínimo']!),
            ubicacionId: _ubicacionId,
            unidad: _valores['Unidad']!,
          ),
          u,
        );
      }
    }, exito: 'Cambios guardados.');
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.producto;
    final u = widget.ubicacion;
    final ids = {
      ...widget.ubicaciones.keys,
      if (_ubicacionId.isNotEmpty) _ubicacionId,
    }.toList()..sort();
    final titulo = widget.editarUbicacion
        ? (u == null ? 'Nueva ubicación' : 'Editar ubicación')
        : (p == null ? 'Nuevo producto' : 'Editar producto');
    return Scaffold(
      appBar: AppBar(title: Text(titulo)),
      body: AnchoMaximo(
        ancho: 640,
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.editarUbicacion) ...[
                _campo('Código de ubicación', u?.id, fijo: u != null),
                _campo('Puesto', u?.puesto),
                _campo('Zona', u?.nombreZona),
                _campo('Estante', u?.estante),
                _campo('Nivel', u?.nivel),
              ] else ...[
                _campo(
                  'Código',
                  p?.codigo,
                  fijo: p != null && p.codigo.isNotEmpty,
                ),
                _campo('Nombre', p?.nombre),
                _campo('Categoría', p?.categoria, obligatorio: false),
                _campo(
                  'Precio (S/)',
                  p?.precio?.toStringAsFixed(2),
                  obligatorio: false,
                  decimal: true,
                ),
                _campo('Unidad', p?.unidad ?? 'und'),
                if (p == null) _campo('Stock inicial', '0', entero: true),
                _campo(
                  'Stock mínimo',
                  p?.stockMinimo.toString() ?? '0',
                  entero: true,
                ),
                DropdownButtonFormField<String>(
                  initialValue: _ubicacionId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Ubicación'),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Sin ubicación'),
                    ),
                    for (final id in ids)
                      DropdownMenuItem(value: id, child: Text(id)),
                  ],
                  onChanged: (id) => _ubicacionId = id ?? '',
                ),
                const SizedBox(height: 16),
              ],
              FilledButton(
                onPressed: _guardando ? null : _guardar,
                child: Text(_guardando ? 'Guardando…' : 'Guardar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
