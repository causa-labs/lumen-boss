package com.causalabs.lumenboss

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.ConnectivityManager
import android.os.Build
import org.json.JSONObject
import java.io.File
import java.io.FileInputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

// La app se actualiza sola (patrón de «bodega en la página»). La bodega es la propia página:
// https://lumen-boss.pages.dev/app/android.json dice cuál es el APK más nuevo y su huella SHA-256. Si su número de
// compilación es mayor que el instalado, se baja (solo con Wi-Fi, salvo que se pida otra cosa), se comprueba la
// huella y se le entrega al instalador de Android. Android solo acepta un APK firmado con la misma llave y con
// número mayor; instala encima, así que los ajustes se conservan.
object Actualizador {
    const val BODEGA = "https://lumen-boss.pages.dev/app/"

    /** "", "revisando", "al_dia", "espera_wifi", "bajando", "lista", "instalando", "pide_confirmar", "instalada" o "fallo: <motivo>". */
    @Volatile var estado: String = ""
    @Volatile var codigoNuevo: Long = 0
    @Volatile var nombreNuevo: String = ""
    @Volatile var avance: Int = 0            // por ciento bajado
    @Volatile var frente: Activity? = null
    @Volatile private var pendiente: Intent? = null
    @Volatile private var ocupado = false
    private val renglones = ArrayList<String>()

    fun bitacora(): List<String> = synchronized(renglones) { ArrayList(renglones) }

    private fun anota(texto: String) = synchronized(renglones) {
        renglones.add(java.text.SimpleDateFormat("HH:mm:ss", java.util.Locale.US).format(java.util.Date()) + "  " + texto)
        if (renglones.size > 60) renglones.removeAt(0)
    }

    fun codigoInstalado(ctx: Context): Long {
        val pi = ctx.packageManager.getPackageInfo(ctx.packageName, 0)
        return if (Build.VERSION.SDK_INT >= 28) pi.longVersionCode else @Suppress("DEPRECATION") pi.versionCode.toLong()
    }

    fun conWifi(ctx: Context): Boolean {
        val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        return cm.activeNetwork != null && !cm.isActiveNetworkMetered
    }

    private fun carpeta(ctx: Context) = File(ctx.filesDir, "actualizacion")

    private fun huella(f: File): String {
        val md = MessageDigest.getInstance("SHA-256")
        FileInputStream(f).use { e ->
            val trozo = ByteArray(65536)
            while (true) { val n = e.read(trozo); if (n < 0) break; md.update(trozo, 0, n) }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }

    private fun abrir(direccion: String): HttpURLConnection {
        val c = URL(direccion).openConnection() as HttpURLConnection
        c.connectTimeout = 15000
        c.readTimeout = 30000
        c.instanceFollowRedirects = false   // nada de irse a otro sitio
        c.setRequestProperty("Cache-Control", "no-cache")
        return c
    }

    /** Pregunta a la bodega y, si hay versión nueva, la baja. Llamar desde un hilo que no sea el de la pantalla. */
    fun revisar(ctx: Context, conDatos: Boolean) {
        if (ocupado || estado == "instalando") return
        // La app de pruebas (.dev) no se actualiza desde la página pública.
        if (ctx.packageName.endsWith(".dev")) { anota("Versión de pruebas: no se actualiza sola"); return }
        ocupado = true
        try {
            estado = "revisando"
            val c = abrir(BODEGA + "android.json")
            if (c.responseCode != 200) throw Exception("la bodega respondió ${c.responseCode}")
            val j = JSONObject(c.inputStream.bufferedReader().use { it.readText() })
            val codigo = j.getLong("codigo")
            val archivo = j.getString("apk")
            val sha = j.getString("sha256").lowercase()
            val instalado = codigoInstalado(ctx)
            anota("Bodega: compilación $codigo; instalada: $instalado")
            if (codigo <= instalado) { estado = "al_dia"; return }
            if (!Regex("[A-Za-z0-9._-]+\\.apk").matches(archivo)) throw Exception("nombre de archivo raro en la bodega")
            codigoNuevo = codigo
            nombreNuevo = j.optString("nombre")
            val dir = carpeta(ctx).apply { mkdirs() }
            val destino = File(dir, "lumen-boss-$codigo.apk")
            dir.listFiles()?.forEach { if (it != destino) it.delete() }
            if (destino.isFile && huella(destino) == sha) { estado = "lista"; anota("Ya estaba bajada"); return }
            if (!conDatos && !conWifi(ctx)) { estado = "espera_wifi"; anota("Hay versión nueva; espera Wi-Fi"); return }
            estado = "bajando"
            avance = 0
            val b = abrir(BODEGA + archivo)
            if (b.responseCode != 200) throw Exception("el APK respondió ${b.responseCode}")
            val total = b.contentLengthLong
            val parcial = File(dir, "bajando.tmp")
            b.inputStream.use { e ->
                parcial.outputStream().use { s ->
                    val trozo = ByteArray(65536)
                    var van = 0L
                    while (true) {
                        val n = e.read(trozo); if (n < 0) break
                        s.write(trozo, 0, n); van += n
                        if (van > 80L * 1024 * 1024) throw Exception("el APK pesa demasiado")
                        if (total > 0) avance = (van * 100 / total).toInt()
                    }
                }
            }
            if (huella(parcial) != sha) { parcial.delete(); throw Exception("la huella del APK no coincide") }
            if (!parcial.renameTo(destino)) throw Exception("no se pudo guardar el APK")
            estado = "lista"
            anota("Bajada y comprobada la compilación $codigo")
        } catch (e: Exception) {
            estado = "fallo: " + (e.message ?: e.javaClass.simpleName)
            anota(estado)
        } finally {
            ocupado = false
        }
    }

    /** Entrega el APK ya comprobado al instalador de Android. Llamar desde un hilo que no sea el de la pantalla. */
    fun instalar(ctx: Context): String {
        val f = File(carpeta(ctx), "lumen-boss-$codigoNuevo.apk")
        if (estado != "lista" || !f.isFile) return estado
        return try {
            val pi = ctx.packageManager.packageInstaller
            val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
            params.setAppPackageName(ctx.packageName)
            params.setSize(f.length())
            if (Build.VERSION.SDK_INT >= 31) params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
            val id = pi.createSession(params)
            pi.openSession(id).use { s ->
                s.openWrite("lumen-boss.apk", 0, f.length()).use { salida ->
                    FileInputStream(f).use { it.copyTo(salida, 65536) }
                    s.fsync(salida)
                }
                val aviso = Intent(ctx, ReceptorInstalacion::class.java)
                val banderas = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
                s.commit(PendingIntent.getBroadcast(ctx, id, aviso, banderas).intentSender)
            }
            estado = "instalando"
            anota("Entregada al instalador de Android")
            estado
        } catch (e: Exception) {
            estado = "fallo: " + (e.message ?: e.javaClass.simpleName)
            anota(estado)
            estado
        }
    }

    fun pedir(confirmacion: Intent?) {
        pendiente = confirmacion
        estado = "pide_confirmar"
        anota("Android pide confirmar la instalación")
        confirmar()
    }

    /** Enseña la confirmación de Android si hay una esperando y la app está al frente. */
    fun confirmar() {
        val a = frente ?: return
        val i = pendiente ?: return
        pendiente = null
        try { a.startActivity(i) } catch (e: Exception) { estado = "fallo: " + (e.message ?: "no se pudo abrir la confirmación") }
    }

    fun termino(bien: Boolean, motivo: String?) {
        estado = if (bien) "instalada" else "fallo: " + (motivo ?: "Android no la instaló")
        anota(estado)
    }
}

class ReceptorInstalacion : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                val confirmacion = if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                else @Suppress("DEPRECATION") intent.getParcelableExtra(Intent.EXTRA_INTENT)
                Actualizador.pedir(confirmacion)
            }
            PackageInstaller.STATUS_SUCCESS -> Actualizador.termino(true, null) // casi nunca se ve: Android reinicia la app
            else -> Actualizador.termino(false, intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE))
        }
    }
}
