import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Error de negocio con un mensaje listo para mostrar al usuario.
class NinaException implements Exception {
  const NinaException(this.mensaje);

  final String mensaje;

  @override
  String toString() => mensaje;
}

const _sinConexion =
    'No hay conexión con el servidor. Revisa tu internet e inténtalo de nuevo.';

/// Traduce cualquier error (Firebase, red, validación) a un mensaje en español.
String mensajeDeError(Object error) {
  if (error is NinaException) return error.mensaje;
  if (error is TimeoutException) return _sinConexion;

  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'invalid-email':
        return 'El correo no tiene un formato válido.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'INVALID_LOGIN_CREDENTIALS':
        return 'Correo o contraseña incorrectos.';
      case 'user-disabled':
        return 'Este usuario está deshabilitado. Contacta al supervisor.';
      case 'too-many-requests':
        return 'Demasiados intentos. Espera unos minutos e inténtalo de nuevo.';
      case 'network-request-failed':
        return _sinConexion;
      default:
        return 'No se pudo iniciar sesión (${error.code}).';
    }
  }

  if (error is FirebaseFunctionsException) {
    switch (error.code) {
      case 'unavailable':
      case 'deadline-exceeded':
      case 'internal' when (error.message ?? '').toLowerCase().contains('network'):
        return _sinConexion;
      case 'unauthenticated':
        return 'Tu sesión expiró. Vuelve a iniciar sesión.';
      case 'permission-denied':
        return 'No tienes permiso para realizar esta operación.';
      case 'not-found':
        return error.message ?? 'No se encontró el registro solicitado.';
      case 'invalid-argument':
      case 'failed-precondition':
      case 'already-exists':
      case 'aborted':
        // El backend devuelve mensajes de negocio (p. ej. "Stock insuficiente").
        return error.message ?? 'La operación no es válida.';
      default:
        return error.message ?? 'Error del servidor (${error.code}).';
    }
  }

  if (error is FirebaseException) {
    switch (error.code) {
      case 'unavailable':
      case 'deadline-exceeded':
        return _sinConexion;
      case 'permission-denied':
        return 'No tienes permiso para realizar esta operación.';
      case 'not-found':
        return 'No se encontró el registro solicitado.';
      default:
        return error.message ?? 'Error de Firebase (${error.code}).';
    }
  }

  return 'Ocurrió un error inesperado: $error';
}
