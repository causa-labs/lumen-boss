package com.causalabs.lumenboss

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CaptureRequest
import android.hardware.camera2.CaptureResult
import android.hardware.camera2.TotalCaptureResult
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.provider.MediaStore
import android.provider.Settings
import android.util.Size
import android.provider.OpenableColumns
import android.view.View
import androidx.annotation.OptIn
import androidx.camera.camera2.interop.Camera2CameraInfo
import androidx.camera.camera2.interop.Camera2Interop
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread

// Puente con Android: la cámara (CameraX) entrega, por cada cuadro, el obturador, el ISO y la apertura
// que el teléfono usó en automático. Con eso la parte de Flutter sabe cuánta luz hay.
class MainActivity : FlutterActivity() {
    private var eventos: EventChannel.EventSink? = null
    private var vista: PreviewView? = null
    private var proveedor: ProcessCameraProvider? = null
    private var camara: Camera? = null
    private var esperaPermiso: MethodChannel.Result? = null
    private var esperaArchivo: MethodChannel.Result? = null
    private var ultimoEnvio = 0L
    private var zonaPropia: Pair<Double, Double>? = null   // parte tocada, si la cámara no sabe medir por zonas
    @Volatile private var pasosZona = 0.0
    private var ultimaZona = 0L
    private var aperturaFija: Double? = null   // por si el cuadro no trae la apertura
    private var pasoCompensacion = 0.0

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val mensajero = flutterEngine.dartExecutor.binaryMessenger

        flutterEngine.platformViewsController.registry.registerViewFactory(
            "lumenboss/vista",
            object : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
                override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
                    val v = PreviewView(context).apply {
                        implementationMode = PreviewView.ImplementationMode.COMPATIBLE
                        scaleType = PreviewView.ScaleType.FILL_CENTER
                    }
                    vista = v
                    return object : PlatformView {
                        override fun getView(): View = v
                        override fun dispose() { if (vista === v) vista = null }
                    }
                }
            })

        EventChannel(mensajero, "lumenboss/luz").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { eventos = events }
            override fun onCancel(arguments: Any?) { eventos = null }
        })

        MethodChannel(mensajero, "lumenboss/canal").setMethodCallHandler { llamada, resultado ->
            when (llamada.method) {
                "permiso" -> pedirPermiso(resultado)
                "abrir" -> abrirCamara(resultado)
                "cerrar" -> { proveedor?.unbindAll(); resultado.success(true) }
                "medir" -> resultado.success(medirEn(llamada.argument<Double>("x") ?: 0.5, llamada.argument<Double>("y") ?: 0.5))
                "medirTodo" -> { zonaPropia = null; pasosZona = 0.0; camara?.cameraControl?.cancelFocusAndMetering(); resultado.success(true) }
                "elegir" -> elegirArchivo(resultado, false)
                "galeria" -> elegirArchivo(resultado, true)
                "compartir" -> {
                    val envio = Intent(Intent.ACTION_SEND).setType("text/plain")
                        .putExtra(Intent.EXTRA_TEXT, llamada.argument<String>("texto"))
                    startActivity(Intent.createChooser(envio, llamada.argument<String>("titulo")))
                    resultado.success(null)
                }
                "pagina" -> {
                    try { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(llamada.argument<String>("url")))) } catch (e: Exception) { /* sin navegador */ }
                    resultado.success(null)
                }
                "carpeta" -> resultado.success(filesDir.absolutePath)
                // La app se actualiza sola (Actualizador.kt). Nada de esto corre en el hilo de la pantalla.
                "actualizacion" -> resultado.success(actualizacion())
                "revisar" -> {
                    val conDatos = llamada.argument<Boolean>("conDatos") ?: false
                    thread {
                        Actualizador.revisar(applicationContext, conDatos)
                        runOnUiThread { resultado.success(actualizacion()) }
                    }
                }
                "instalar" -> thread {
                    Actualizador.instalar(applicationContext)
                    runOnUiThread { resultado.success(actualizacion()) }
                }
                // Android pide una vez prender «instalar apps desconocidas» para que una app instale, aunque sea a sí misma.
                "pedirPermisoInstalar" -> {
                    if (Build.VERSION.SDK_INT >= 26) {
                        startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                    }
                    resultado.success(null)
                }
                else -> resultado.notImplemented()
            }
        }
    }

    private fun actualizacion(): Map<String, Any?> {
        val pi = packageManager.getPackageInfo(packageName, 0)
        return mapOf(
            "estado" to Actualizador.estado,
            "codigo" to Actualizador.codigoInstalado(this),
            "nombre" to (pi.versionName ?: ""),
            "codigoNuevo" to Actualizador.codigoNuevo,
            "nombreNuevo" to Actualizador.nombreNuevo,
            "avance" to Actualizador.avance,
            "wifi" to Actualizador.conWifi(this),
            "puedeInstalar" to (Build.VERSION.SDK_INT < 26 || packageManager.canRequestPackageInstalls()),
            "sdk" to Build.VERSION.SDK_INT,
            "telefono" to (Build.MANUFACTURER + " " + Build.MODEL),
            "bodega" to Actualizador.BODEGA,
            "bitacora" to Actualizador.bitacora(),
        )
    }

    // Si Android pidió confirmar mientras la app no estaba al frente, se enseña al volver.
    override fun onResume() {
        super.onResume()
        Actualizador.frente = this
        Actualizador.confirmar()
    }

    override fun onPause() {
        Actualizador.frente = null
        super.onPause()
    }

    // (No si solo se abrió el selector de archivos: instalar cerraría la app a medio escoger.)
    // Al salir de la app, si ya hay una versión bajada y comprobada, Android la instala encima.
    override fun onStop() {
        super.onStop()
        if (Actualizador.estado == "lista" && esperaArchivo == null && (Build.VERSION.SDK_INT < 26 || packageManager.canRequestPackageInstalls())) {
            thread { Actualizador.instalar(applicationContext) }
        }
    }

    private fun tienePermiso() =
        ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    private fun pedirPermiso(resultado: MethodChannel.Result) {
        if (tienePermiso()) { resultado.success(true); return }
        esperaPermiso?.success(false)
        esperaPermiso = resultado
        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.CAMERA), PEDIDO_PERMISO)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != PEDIDO_PERMISO) return
        esperaPermiso?.success(grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED)
        esperaPermiso = null
    }

    @OptIn(ExperimentalCamera2Interop::class)
    private fun abrirCamara(resultado: MethodChannel.Result) {
        val v = vista
        if (!tienePermiso() || v == null) { resultado.success(false); return }
        val futuro = ProcessCameraProvider.getInstance(this)
        futuro.addListener({
            try {
                val p = futuro.get()
                proveedor = p
                val constructor = Preview.Builder()
                Camera2Interop.Extender(constructor).setSessionCaptureCallback(object : CameraCaptureSession.CaptureCallback() {
                    override fun onCaptureCompleted(session: CameraCaptureSession, request: CaptureRequest, r: TotalCaptureResult) {
                        val ahora = SystemClock.elapsedRealtime()
                        if (ahora - ultimoEnvio < 150) return      // unas seis lecturas por segundo bastan
                        ultimoEnvio = ahora
                        val nanos = r.get(CaptureResult.SENSOR_EXPOSURE_TIME)
                        val iso = r.get(CaptureResult.SENSOR_SENSITIVITY)
                        val refuerzo = r.get(CaptureResult.CONTROL_POST_RAW_SENSITIVITY_BOOST) ?: 100
                        val apertura = r.get(CaptureResult.LENS_APERTURE)?.toDouble() ?: aperturaFija
                        val comp = (r.get(CaptureResult.CONTROL_AE_EXPOSURE_COMPENSATION) ?: 0) * pasoCompensacion
                        val dato = hashMapOf<String, Any?>(
                            "t" to nanos?.let { it / 1e9 },
                            "iso" to iso?.let { it * refuerzo / 100.0 },
                            "n" to apertura,
                            "comp" to comp,
                            "zona" to pasosZona,
                        )
                        runOnUiThread { leerZona(); eventos?.success(dato) }
                    }
                })
                val previa = constructor.build()
                previa.setSurfaceProvider(v.surfaceProvider)
                p.unbindAll()
                val abierta = p.bindToLifecycle(this, CameraSelector.DEFAULT_BACK_CAMERA, previa)
                camara = abierta
                val info = Camera2CameraInfo.from(abierta.cameraInfo)
                aperturaFija = info.getCameraCharacteristic(CameraCharacteristics.LENS_INFO_AVAILABLE_APERTURES)
                    ?.firstOrNull()?.toDouble()
                pasoCompensacion = info.getCameraCharacteristic(CameraCharacteristics.CONTROL_AE_COMPENSATION_STEP)
                    ?.toDouble() ?: 0.0
                resultado.success(true)
            } catch (e: Exception) {
                resultado.error("camara", e.message, null)
            }
        }, ContextCompat.getMainExecutor(this))
    }

    // La exposición automática se ajusta a lo que se tocó y ahí se queda. x, y: de 0 a 1 dentro de la vista.
    // Si la cámara no sabe medir por zonas, se lee qué tan clara sale esa parte en la imagen (leerZona).
    private fun medirEn(x: Double, y: Double): Boolean {
        val v = vista ?: return false
        val c = camara ?: return false
        zonaPropia = null
        pasosZona = 0.0
        val punto = v.meteringPointFactory.createPoint((x * v.width).toFloat(), (y * v.height).toFloat())
        val accion = FocusMeteringAction.Builder(punto, FocusMeteringAction.FLAG_AE).disableAutoCancel().build()
        if (!c.cameraInfo.isFocusMeteringSupported(accion)) {
            zonaPropia = Pair(x, y)
            ultimaZona = 0L
            leerZona()
            return true
        }
        c.cameraControl.startFocusAndMetering(accion)
        return true
    }

    // Cuántos pasos más clara (+) u oscura (−) sale la parte tocada que el gris medio al que expone la cámara.
    // Lo que sale totalmente blanco o negro no da para más: ahí el número se queda corto.
    private fun leerZona() {
        val (x, y) = zonaPropia ?: return
        val ahora = SystemClock.elapsedRealtime()
        if (ahora - ultimaZona < 300) return
        ultimaZona = ahora
        val b = vista?.bitmap ?: return
        val r = b.width / 14
        val cx = (x * b.width).toInt(); val cy = (y * b.height).toInt()
        var suma = 0.0; var n = 0
        for (py in maxOf(0, cy - r) until minOf(b.height, cy + r) step 4) for (px in maxOf(0, cx - r) until minOf(b.width, cx + r) step 4) {
            val p = b.getPixel(px, py)
            suma += 0.2126 * lineal(p shr 16 and 255) + 0.7152 * lineal(p shr 8 and 255) + 0.0722 * lineal(p and 255)
            n++
        }
        b.recycle()
        if (n > 0) pasosZona = (Math.log(maxOf(suma / n, 0.002) / 0.18) / Math.log(2.0)).coerceIn(-5.0, 2.5)
    }

    private fun lineal(c: Int): Double { val s = c / 255.0; return if (s <= 0.04045) s / 12.92 else Math.pow((s + 0.055) / 1.055, 2.4) }

    // Una copia chica de la foto, para enseñarla en el cuadro. null si no se puede (un .SRT, por ejemplo).
    private fun miniatura(uri: Uri): ByteArray? = try {
        val b: Bitmap? = if (Build.VERSION.SDK_INT >= 29) contentResolver.loadThumbnail(uri, Size(1080, 1080), null)
        else contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = 4 }) }
        b?.let { ByteArrayOutputStream().also { s -> it.compress(Bitmap.CompressFormat.JPEG, 82, s) }.toByteArray() }
    } catch (e: Exception) { null }

    private fun elegirArchivo(resultado: MethodChannel.Result, galeria: Boolean) {
        esperaArchivo?.success(null)
        esperaArchivo = resultado
        val intento = when {
            !galeria -> Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
            Build.VERSION.SDK_INT >= 33 -> Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*")
            else -> Intent(Intent.ACTION_GET_CONTENT).addCategory(Intent.CATEGORY_OPENABLE).setType("image/*")
        }
        try { startActivityForResult(intento, PEDIDO_ARCHIVO) } catch (e: Exception) {
            esperaArchivo = null
            resultado.error("archivo", e.message, null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PEDIDO_ARCHIVO) return
        val resultado = esperaArchivo ?: return
        esperaArchivo = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) { resultado.success(null); return }
        thread {
            try {
                var nombre = ""
                contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                    if (c.moveToFirst()) nombre = c.getString(0) ?: ""
                }
                // de una foto basta el principio (ahí están sus datos); un .SRT se lee entero
                val tope = if (nombre.lowercase().endsWith(".srt")) 40 * 1024 * 1024 else 8 * 1024 * 1024
                val salida = ByteArrayOutputStream()
                contentResolver.openInputStream(uri)?.use { entrada ->
                    val trozo = ByteArray(64 * 1024)
                    while (salida.size() < tope) {
                        val n = entrada.read(trozo)
                        if (n < 0) break
                        salida.write(trozo, 0, n)
                    }
                }
                val datos = hashMapOf<String, Any?>("nombre" to nombre, "bytes" to salida.toByteArray(),
                    "mini" to if (nombre.lowercase().endsWith(".srt")) null else miniatura(uri))
                runOnUiThread { resultado.success(datos) }
            } catch (e: Exception) {
                runOnUiThread { resultado.error("archivo", e.message, null) }
            }
        }
    }

    companion object {
        private const val PEDIDO_PERMISO = 71
        private const val PEDIDO_ARCHIVO = 72
    }
}
