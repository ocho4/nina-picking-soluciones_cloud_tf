import 'package:intl/intl.dart';

class Formato {
  Formato._();

  // Formato peruano: "S/ 1,234.50" (símbolo adelante, punto decimal).
  static final _soles = NumberFormat.currency(
    locale: 'en_US',
    symbol: 'S/ ',
    decimalDigits: 2,
  );
  static final _hora = DateFormat('HH:mm');
  static final _fechaHora = DateFormat('dd/MM/yyyy HH:mm');

  static String soles(num v) => _soles.format(v);
  static String importe(num? valor) =>
      valor == null ? 'Sin precio' : soles(valor);
  static String hora(DateTime d) => _hora.format(d);
  static String fechaHora(DateTime d) => _fechaHora.format(d);

  /// "Hoy 15:30", "Mañana 09:00" o la fecha completa.
  static String recojo(DateTime d, {DateTime? ahora}) {
    final hoy = ahora ?? DateTime.now();
    final dia = DateTime(d.year, d.month, d.day);
    final base = DateTime(hoy.year, hoy.month, hoy.day);
    final diff = dia.difference(base).inDays;
    if (diff == 0) return 'Hoy ${hora(d)}';
    if (diff == 1) return 'Mañana ${hora(d)}';
    if (diff == -1) return 'Ayer ${hora(d)}';
    return fechaHora(d);
  }
}
