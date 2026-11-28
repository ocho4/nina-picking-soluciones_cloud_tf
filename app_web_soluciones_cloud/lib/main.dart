import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'config/app_config.dart';
import 'data/demo_repositorios.dart';
import 'data/firebase_repositorios.dart';
import 'data/repositorios.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es_PE');

  final AuthRepository auth;
  final NinaRepository repo;

  if (AppConfig.usarFirebase) {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    // Caché local: la app sigue mostrando datos si se pierde la conexión.
    FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true);
    auth = FirebaseAuthRepository();
    repo = FirebaseNinaRepository();
  } else {
    auth = DemoAuthRepository();
    repo = DemoNinaRepository();
  }

  runApp(NinaApp(auth: auth, repo: repo));
}
