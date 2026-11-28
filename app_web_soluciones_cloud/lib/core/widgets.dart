import 'package:material_ui/material_ui.dart';

import '../models/modelos.dart';
import 'errores.dart';
import 'tema.dart';

/// Etiqueta de color reutilizable (estado, prioridad, etc.).
class Etiqueta extends StatelessWidget {
  const Etiqueta({super.key, required this.texto, required this.color, this.icono});

  final String texto;
  final Color color;
  final IconData? icono;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icono != null) ...[Icon(icono, size: 14, color: color), const SizedBox(width: 4)],
        Text(texto,
            style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
      ]),
    );
  }
}

class EtiquetaEstado extends StatelessWidget {
  const EtiquetaEstado(this.estado, {super.key});
  final EstadoPedido estado;

  @override
  Widget build(BuildContext context) =>
      Etiqueta(texto: estado.etiqueta, color: NinaColores.estado(estado));
}

class EtiquetaPrioridad extends StatelessWidget {
  const EtiquetaPrioridad(this.prioridad, {super.key});
  final Prioridad prioridad;

  @override
  Widget build(BuildContext context) => Etiqueta(
        texto: 'Prioridad ${prioridad.etiqueta.toLowerCase()}',
        color: NinaColores.prioridad(prioridad),
        icono: prioridad == Prioridad.alta ? Icons.priority_high : Icons.flag_outlined,
      );
}

/// Vista para estados vacíos o de error, con botón opcional de reintento.
class VistaMensaje extends StatelessWidget {
  const VistaMensaje({
    super.key,
    required this.icono,
    required this.titulo,
    this.detalle,
    this.onReintentar,
  });

  factory VistaMensaje.error(Object error, {VoidCallback? onReintentar}) => VistaMensaje(
        icono: Icons.cloud_off,
        titulo: 'No se pudieron cargar los datos',
        detalle: mensajeDeError(error),
        onReintentar: onReintentar,
      );

  final IconData icono;
  final String titulo;
  final String? detalle;
  final VoidCallback? onReintentar;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icono, size: 56, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(titulo,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium),
          if (detalle != null) ...[
            const SizedBox(height: 6),
            Text(detalle!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade700)),
          ],
          if (onReintentar != null) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onReintentar,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ]),
      ),
    );
  }
}

class Cargando extends StatelessWidget {
  const Cargando({super.key});

  @override
  Widget build(BuildContext context) => const Center(child: CircularProgressIndicator());
}

/// Muestra un mensaje breve abajo de la pantalla.
void mostrarMensaje(BuildContext context, String texto, {bool error = false}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(texto),
    backgroundColor: error ? NinaColores.error : NinaColores.exito,
  ));
}

/// Ejecuta [accion] mostrando el error traducido si falla.
/// Devuelve true si terminó bien.
Future<bool> ejecutarConMensajes(
  BuildContext context,
  Future<void> Function() accion, {
  String? exito,
}) async {
  try {
    await accion();
    if (exito != null && context.mounted) mostrarMensaje(context, exito);
    return true;
  } catch (e) {
    if (context.mounted) mostrarMensaje(context, mensajeDeError(e), error: true);
    return false;
  }
}

Future<bool> confirmar(
  BuildContext context, {
  required String titulo,
  required String mensaje,
  String aceptar = 'Aceptar',
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(titulo),
      content: Text(mensaje),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(aceptar)),
      ],
    ),
  );
  return r ?? false;
}

/// Limita el ancho del contenido en pantallas grandes (web/tablet).
class AnchoMaximo extends StatelessWidget {
  const AnchoMaximo({super.key, required this.child, this.ancho = 900});

  final Widget child;
  final double ancho;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: ancho), child: child),
      );
}
