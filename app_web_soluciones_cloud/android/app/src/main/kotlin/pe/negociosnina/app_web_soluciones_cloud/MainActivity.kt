package pe.negociosnina.app_web_soluciones_cloud

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nina_picking/escaner")
            .setMethodCallHandler { call, result ->
                if (call.method != "escanear") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                GmsBarcodeScanning.getClient(this).startScan()
                    .addOnSuccessListener { result.success(it.rawValue) }
                    .addOnCanceledListener { result.success(null) }
                    .addOnFailureListener { result.error("scanner_unavailable", null, null) }
            }
    }
}
