import '../models/modelos.dart';

/// Reglas de negocio que la app verifica ANTES de llamar al backend.
/// El backend vuelve a validarlas (la app nunca es la única barrera).
class Validaciones {
  Validaciones._();

  static final RegExp _correo = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? correo(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return 'Ingresa tu correo.';
    if (!_correo.hasMatch(t)) return 'Correo no válido.';
    return null;
  }

  static String? contrasena(String? v) {
    if ((v ?? '').isEmpty) return 'Ingresa tu contraseña.';
    if (v!.length < 6) return 'Mínimo 6 caracteres.';
    return null;
  }

  static String? requerido(String? v, String campo) =>
      (v?.trim() ?? '').isEmpty ? 'Ingresa $campo.' : null;

  static String? telefono(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null; // opcional
    if (!RegExp(r'^\+?\d{6,15}$').hasMatch(t.replaceAll(' ', ''))) {
      return 'Teléfono no válido.';
    }
    return null;
  }

  /// Cantidad de un producto en un pedido nuevo.
  static String? cantidadPedido(int? cantidad, Producto producto) {
    if (cantidad == null) return 'Cantidad no válida.';
    if (cantidad <= 0) return 'La cantidad debe ser mayor a 0.';
    if (cantidad > producto.disponible) {
      return 'Solo hay ${producto.disponible} ${producto.unidad} disponibles '
          'de ${producto.nombre}.';
    }
    return null;
  }

  /// Valida el pedido completo antes de guardarlo.
  static String? nuevoPedido(NuevoPedido p, {DateTime? ahora}) {
    if (p.cliente.trim().isEmpty) return 'Ingresa el nombre del cliente.';
    if (p.lineas.isEmpty) return 'Agrega al menos un producto.';
    final ids = <String>{};
    for (final l in p.lineas) {
      if (!ids.add(l.producto.id)) {
        return '${l.producto.nombre} está repetido en el pedido.';
      }
      final e = cantidadPedido(l.cantidad, l.producto);
      if (e != null) return e;
    }
    final ref = ahora ?? DateTime.now();
    if (p.horaRecojo.isBefore(ref.subtract(const Duration(minutes: 1)))) {
      return 'La hora de recojo no puede estar en el pasado.';
    }
    return null;
  }

  /// Confirmación de un producto recolectado durante el picking.
  ///
  /// [codigoLeido] es el código escaneado o digitado por el almacenero.
  static String? confirmacionRecoleccion({
    required ItemPedido item,
    required String codigoLeido,
    required int? cantidad,
  }) {
    final codigo = codigoLeido.trim().toUpperCase();
    if (codigo.isEmpty) return 'Escanea o ingresa el código del producto.';
    if (codigo != item.codigoProducto.toUpperCase()) {
      return 'El código $codigo no corresponde a ${item.nombreProducto} '
          '(${item.codigoProducto}).';
    }
    if (item.completo) return 'Este producto ya fue recolectado por completo.';
    if (cantidad == null) return 'Cantidad no válida.';
    if (cantidad <= 0) return 'La cantidad debe ser mayor a 0.';
    if (cantidad > item.cantidadPendiente) {
      return 'Solo faltan ${item.cantidadPendiente}. No puedes recolectar más '
          'de lo solicitado.';
    }
    return null;
  }

  /// Un pedido solo puede finalizarse cuando todos sus productos están completos.
  static String? finalizarPreparacion(List<ItemPedido> items) {
    if (items.isEmpty) return 'El pedido no tiene productos.';
    final faltan = items.where((i) => !i.completo).toList();
    if (faltan.isNotEmpty) {
      return 'Faltan ${faltan.length} producto(s) por recolectar. Si no hay '
          'stock, registra una incidencia.';
    }
    return null;
  }

  /// Valida una reserva: cliente, productos disponibles y adelanto ≥ 20 %.
  static String? nuevaReserva(NuevaReserva r) {
    if (r.cliente.trim().isEmpty) return 'Ingresa el nombre del cliente.';
    if (r.lineas.isEmpty) return 'Agrega al menos un producto.';
    final ids = <String>{};
    for (final l in r.lineas) {
      if (!ids.add(l.producto.id)) {
        return '${l.producto.nombre} está repetido en la reserva.';
      }
      final e = cantidadPedido(l.cantidad, l.producto);
      if (e != null) return e;
    }
    final total = r.total;
    if (total == null || total <= 0) {
      return 'Todos los productos reservados deben tener precio.';
    }
    final minimo = adelantoMinimo(total);
    if (r.adelanto + 0.005 < minimo) {
      return 'El adelanto mínimo es S/ ${minimo.toStringAsFixed(2)} (20 %).';
    }
    if (r.adelanto > total) return 'El adelanto no puede superar el total.';
    return null;
  }

  /// 20 % del total, redondeado a céntimos hacia arriba. Se calcula en
  /// céntimos para evitar errores de coma flotante (14 × 0.2 = 2.8000…03).
  static double adelantoMinimo(double total) {
    final centimos = (total * 100).round();
    // Techo entero de centimos × 20 / 100.
    return ((centimos * 20 + 99) ~/ 100) / 100;
  }
}
