/// Configuración general de Nina Picking.
///
/// Cambia estos valores cuando el backend (Firebase) esté listo.
class AppConfig {
  AppConfig._();

  static const String nombreApp = 'Nina Picking';
  static const String empresa = 'Negocios Nina S.A.C.';

  /// `false` = modo demo: la app funciona con datos en memoria (sin Firebase).
  /// `true`  = usa Firebase. Antes de activarlo ejecuta `flutterfire configure`
  ///           para generar `lib/firebase_options.dart` con el proyecto real.
  ///
  /// También se puede forzar al compilar:
  ///   flutter run -d chrome --dart-define=USAR_FIREBASE=true
  static const bool usarFirebase =
      bool.fromEnvironment('USAR_FIREBASE', defaultValue: false);

  /// La entrega usa el valor por defecto (`false`): las operaciones corren
  /// con transacciones de Firestore y se rigen por `firestore.rules`.
  /// `true` activa la integración experimental con funciones.
  static const bool usarCloudFunctions =
      bool.fromEnvironment('USAR_FUNCIONES', defaultValue: false);

  /// Región donde se desplegaron las Cloud Functions.
  static const String regionFunciones = 'us-central1';

  /// Tiempo máximo de espera para operaciones de red.
  static const Duration tiempoMaximoRed = Duration(seconds: 20);
}

/// Nombres de las colecciones de Cloud Firestore (deben coincidir con el
/// modelo de datos implementado por el backend).
class Colecciones {
  Colecciones._();

  static const String usuarios = 'usuarios';
  static const String productos = 'productos';
  static const String ubicaciones = 'ubicaciones';
  static const String pedidos = 'pedidos';
  /// Subcolección de cada pedido: `pedidos/{id}/items/{itemId}`.
  static const String itemsPedido = 'items';
  static const String reservas = 'reservas';
  static const String incidencias = 'incidentes';
  static const String metricas = 'metricas';
}

/// Nombres de las Cloud Functions (callable) que consume la app.
class Funciones {
  Funciones._();

  static const String registrarPedido = 'registrarPedido';
  static const String tomarPedido = 'tomarPedido';
  static const String confirmarRecoleccion = 'confirmarRecoleccion';
  static const String finalizarPreparacion = 'finalizarPreparacion';
}
