import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../core/errores.dart';
import '../../core/tema.dart';
import '../../core/validaciones.dart';
import '../../data/demo_repositorios.dart';
import 'sesion_controller.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _correo = TextEditingController();
  final _clave = TextEditingController();
  bool _ocultar = true;
  bool _cargando = false;
  String? _error;

  @override
  void dispose() {
    _correo.dispose();
    _clave.dispose();
    super.dispose();
  }

  Future<void> _ingresar() async {
    if (_cargando || !_form.currentState!.validate()) return;
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      await context.read<SesionController>().iniciarSesion(_correo.text, _clave.text);
      // El widget raíz cambia a la pantalla principal automáticamente.
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [NinaColores.primario, Color(0xFF1B6FB5)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(children: [
                  // Portada: logo de la UPC y logo de la app, lado a lado.
                  const Row(
                    key: Key('logo_portada'),
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _LogoCircular(ruta: 'assets/images/logo_upc.png', etiqueta: 'Logo UPC'),
                      SizedBox(width: 20),
                      _LogoCircular(ruta: 'assets/images/logo_app.png', etiqueta: 'Logo Nina Picking'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(AppConfig.nombreApp,
                      style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.bold)),
                  const Text(AppConfig.empresa, style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 28),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Form(
                        key: _form,
                        child: AutofillGroup(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Text('Iniciar sesión',
                                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 20),
                            TextFormField(
                              key: const Key('login_correo'),
                              controller: _correo,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.email],
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Correo electrónico',
                                prefixIcon: Icon(Icons.email_outlined),
                              ),
                              validator: Validaciones.correo,
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              key: const Key('login_clave'),
                              controller: _clave,
                              obscureText: _ocultar,
                              autofillHints: const [AutofillHints.password],
                              onFieldSubmitted: (_) => _ingresar(),
                              decoration: InputDecoration(
                                labelText: 'Contraseña',
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  tooltip: _ocultar ? 'Mostrar' : 'Ocultar',
                                  icon: Icon(_ocultar ? Icons.visibility : Icons.visibility_off),
                                  onPressed: () => setState(() => _ocultar = !_ocultar),
                                ),
                              ),
                              validator: Validaciones.contrasena,
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: NinaColores.error.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(children: [
                                  const Icon(Icons.error_outline, color: NinaColores.error),
                                  const SizedBox(width: 8),
                                  Expanded(
                                      child: Text(_error!, style: const TextStyle(color: NinaColores.error))),
                                ]),
                              ),
                            ],
                            const SizedBox(height: 20),
                            FilledButton(
                              key: const Key('login_boton'),
                              onPressed: _cargando ? null : _ingresar,
                              child: _cargando
                                  ? const SizedBox(
                                      height: 22, width: 22,
                                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                                  : const Text('Ingresar'),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                  if (!AppConfig.usarFirebase) ...[
                    const SizedBox(height: 16),
                    _AyudaDemo(onElegir: (correo) {
                      _correo.text = correo;
                      _clave.text = contrasenaDemo;
                    }),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Solo en modo demo: accesos rápidos para probar cada rol.
class _AyudaDemo extends StatelessWidget {
  const _AyudaDemo({required this.onElegir});

  final ValueChanged<String> onElegir;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(children: [
        const Text('Modo demo (sin Firebase) – usuarios de prueba:',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
          for (final u in usuariosDemo)
            ActionChip(
              label: Text(u.rol.etiqueta),
              onPressed: () => onElegir(u.correo),
            ),
        ]),
      ]),
    );
  }
}

/// Logo dentro de un círculo blanco para la portada.
class _LogoCircular extends StatelessWidget {
  const _LogoCircular({required this.ruta, required this.etiqueta});

  final String ruta;
  final String etiqueta;

  @override
  Widget build(BuildContext context) => Container(
    width: 96,
    height: 96,
    padding: const EdgeInsets.all(14),
    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
    child: Image.asset(ruta, fit: BoxFit.contain, semanticLabel: etiqueta),
  );
}
