import 'package:material_ui/material_ui.dart';

import '../models/modelos.dart';

/// Paleta de colores de Nina Picking (usar SIEMPRE estos colores para que
/// todos los módulos mantengan un diseño uniforme).
class NinaColores {
  NinaColores._();

  static const Color primario = Color(0xFF0F4C81); // azul Nina
  static const Color secundario = Color(0xFFF28C28); // naranja acento
  static const Color fondo = Color(0xFFF4F6FA);
  static const Color exito = Color(0xFF2E7D32);
  static const Color alerta = Color(0xFFF9A825);
  static const Color error = Color(0xFFC62828);
  static const Color info = Color(0xFF1565C0);
  static const Color neutro = Color(0xFF607D8B);

  static Color estado(EstadoPedido e) => switch (e) {
        EstadoPedido.pendiente => alerta,
        EstadoPedido.enPreparacion => info,
        EstadoPedido.preparado => const Color(0xFF6A1B9A),
        EstadoPedido.validado => const Color(0xFF00838F),
        EstadoPedido.embalado => const Color(0xFF5D4037),
        EstadoPedido.rechazado => error,
        EstadoPedido.despachado => exito,
      };

  static Color reserva(EstadoReserva e) => switch (e) {
        EstadoReserva.activa => info,
        EstadoReserva.vencida => error,
        EstadoReserva.convertida => exito,
        EstadoReserva.liberada => neutro,
      };

  static Color prioridad(Prioridad p) => switch (p) {
        Prioridad.alta => error,
        Prioridad.media => alerta,
        Prioridad.baja => neutro,
      };
}

class NinaTema {
  NinaTema._();

  static ThemeData get claro {
    final esquema = ColorScheme.fromSeed(
      seedColor: NinaColores.primario,
      primary: NinaColores.primario,
      secondary: NinaColores.secundario,
      error: NinaColores.error,
      surface: Colors.white,
    );
    final redondeado = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    return ThemeData(
      colorScheme: esquema,
      scaffoldBackgroundColor: NinaColores.fondo,
      appBarTheme: const AppBarTheme(
        backgroundColor: NinaColores.primario,
        foregroundColor: Colors.white,
        centerTitle: false,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Colors.grey.shade200),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: redondeado,
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), shape: redondeado),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: NinaColores.secundario,
        foregroundColor: Colors.white,
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }
}
