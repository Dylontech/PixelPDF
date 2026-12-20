package com.dylontech.pixelpvr.pixel_pvr

import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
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
                    val bytes = contentResolver.openInputStream(uri)?.use { input ->
                        val output = ByteArrayOutputStream()
                        val buffer = ByteArray(8192)
                        var count = input.read(buffer)
                        while (count != -1) {
                            require(output.size().toLong() + count <= 64L * 1024 * 1024) {
                                "El PDF supera el limite de 64 MB para abrir desde otra app."
                            }
                            output.write(buffer, 0, count)
                            count = input.read(buffer)
                        }
                        output.toByteArray()
                    } ?: error("No se pudo leer el archivo.")
                    runOnUiThread { result.success(mapOf("nombre" to name, "bytes" to bytes)) }
                } catch (e: Exception) {
                    runOnUiThread { result.error("PDF_OPEN", e.message ?: "No se pudo abrir el PDF.", null) }
                }
            }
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
