package com.dylontech.pixelpvr.pixel_pvr

import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var pdfChannel: MethodChannel? = null
    private val pending = java.util.ArrayDeque<Uri>()
    private val reader = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        acceptPdf(intent)
        pdfChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pixelpdf/pdf")
        pdfChannel!!.setMethodCallHandler { call, result ->
            if (call.method != "takePendingPdf") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val uri = pending.pollFirst()
            if (uri == null) {
                result.success(null)
                return@setMethodCallHandler
            }
            reader.execute {
                try {
                    var name = "Documento.pdf"
                    if (uri.scheme == "content") {
                        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                            if (it.moveToFirst() && !it.isNull(0)) name = it.getString(0)
                        }
                    } else {
                        name = uri.lastPathSegment ?: name
                    }
                    val path = copyToCache(uri).path
                    runOnUiThread { result.success(mapOf("nombre" to name, "ruta" to path)) }
                } catch (e: Exception) {
                    runOnUiThread { result.error("PDF_OPEN", e.message ?: "No se pudo abrir el PDF.", null) }
                }
            }
        }
    }

    // Se copia a disco y se pasa la ruta: enviar los bytes por el canal los
    // duplicaba varias veces en memoria. Dart borra la copia al cerrar el visor.
    private fun copyToCache(uri: Uri): File {
        val dir = File(cacheDir, "pdf_externos").apply { mkdirs() }
        // Restos de un cierre inesperado. Los recientes pueden estar abiertos.
        val limit = System.currentTimeMillis() - 24L * 60 * 60 * 1000
        dir.listFiles()?.forEach { if (it.lastModified() < limit) it.delete() }
        val copy = File.createTempFile("pdf_", ".pdf", dir)
        try {
            val input = contentResolver.openInputStream(uri) ?: error("No se pudo leer el archivo.")
            input.use { source ->
                copy.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    var total = 0L
                    var count = source.read(buffer)
                    while (count != -1) {
                        total += count
                        require(total <= 64L * 1024 * 1024) {
                            "El PDF supera el limite de 64 MB para abrir desde otra app."
                        }
                        output.write(buffer, 0, count)
                        count = source.read(buffer)
                    }
                }
            }
            return copy
        } catch (e: Exception) {
            copy.delete()
            throw e
        }
    }

    private fun acceptPdf(source: Intent?) {
        if (source?.action != Intent.ACTION_VIEW) return
        val uri = source.data ?: return
        if (uri.scheme != "content" && uri.scheme != "file") return
        val mime = try { source.type ?: contentResolver.getType(uri) } catch (_: Exception) { null }
        if (mime != "application/pdf") return
        pending.addLast(uri)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        acceptPdf(intent)
        pdfChannel?.invokeMethod("pdfAvailable", null)
    }

    override fun onDestroy() {
        pdfChannel?.setMethodCallHandler(null)
        reader.shutdown()
        super.onDestroy()
    }
}
