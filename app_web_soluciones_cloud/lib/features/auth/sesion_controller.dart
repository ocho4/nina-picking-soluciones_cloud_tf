import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/repositorios.dart';
import '../../models/modelos.dart';

/// Estado de la sesión: escucha a [AuthRepository] y expone el usuario y su rol.
class SesionController extends ChangeNotifier {
  SesionController(this._auth) {
    _sub = _auth.sesion().listen((u) {
      usuario = u;
      iniciando = false;
      notifyListeners();
    }, onError: (Object _) {
      usuario = null;
      iniciando = false;
      notifyListeners();
    });
  }

  final AuthRepository _auth;
  late final StreamSubscription<Usuario?> _sub;

  /// true mientras se comprueba si había una sesión guardada.
  bool iniciando = true;
  Usuario? usuario;

  Rol? get rol => usuario?.rol;

  Future<void> iniciarSesion(String correo, String contrasena) async {
    usuario = await _auth.iniciarSesion(correo, contrasena);
    notifyListeners();
  }

  Future<void> cerrarSesion() async {
    await _auth.cerrarSesion();
    usuario = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
