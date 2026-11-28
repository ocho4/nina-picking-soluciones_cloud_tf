// ARCHIVO TEMPORAL.
//
// Este archivo será reemplazado automáticamente al ejecutar:
//   dart pub global activate flutterfire_cli
//   flutterfire configure --project=<id-del-proyecto-nina-picking>
//
// Mientras tanto la app funciona en modo demo (AppConfig.usarFirebase = false).
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    throw UnsupportedError(
      'Firebase aún no está configurado. Ejecuta "flutterfire configure" '
      'con el proyecto de Firebase de Nina Picking.',
    );
  }
}
