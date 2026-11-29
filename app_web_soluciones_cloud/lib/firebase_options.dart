import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    if (defaultTargetPlatform == TargetPlatform.android) return android;
    throw UnsupportedError('Plataforma sin configuración Firebase.');
  }

  static const android = FirebaseOptions(
    appId: '1:942170539404:android:aedf17a3e8eb7c018ec2a9',
    apiKey: 'AIzaSyCu0QP8GGc5we7WHYtFCoaxNHsUCtzl2_A',
    projectId: 'grupo2ninaventas',
    storageBucket: 'grupo2ninaventas.firebasestorage.app',
    messagingSenderId: '942170539404',
  );
  static const web = FirebaseOptions(
    appId: '1:942170539404:web:b26a0a770edd89f68ec2a9',
    apiKey: 'AIzaSyCi4vDQFJ1fhsH_PeU6JnMePotSktEcGLI',
    projectId: 'grupo2ninaventas',
    storageBucket: 'grupo2ninaventas.firebasestorage.app',
    messagingSenderId: '942170539404',
    authDomain: 'grupo2ninaventas.firebaseapp.com',
    measurementId: 'G-K1YM0YWEDK',
  );
}
