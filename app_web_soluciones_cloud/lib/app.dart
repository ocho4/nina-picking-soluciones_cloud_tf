import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'config/app_config.dart';
import 'core/tema.dart';
import 'core/widgets.dart';
import 'data/repositorios.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/sesion_controller.dart';
import 'features/home/home_shell.dart';

class NinaApp extends StatelessWidget {
  const NinaApp({super.key, required this.auth, required this.repo});

  final AuthRepository auth;
  final NinaRepository repo;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<NinaRepository>.value(value: repo),
        ChangeNotifierProvider(create: (_) => SesionController(auth)),
      ],
      child: MaterialApp(
        title: AppConfig.nombreApp,
        debugShowCheckedModeBanner: false,
        theme: NinaTema.claro,
        locale: const Locale('es', 'PE'),
        supportedLocales: const [Locale('es', 'PE'), Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const _Raiz(),
      ),
    );
  }
}

/// Decide entre login y pantalla principal según la sesión.
class _Raiz extends StatelessWidget {
  const _Raiz();

  @override
  Widget build(BuildContext context) {
    final sesion = context.watch<SesionController>();
    if (sesion.iniciando) return const Scaffold(body: Cargando());
    return sesion.usuario == null ? const LoginScreen() : const HomeShell();
  }
}
