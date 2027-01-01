package com.rodolphocesar.cinetrack

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

class MainActivity : FlutterActivity() {
    private val channelName = "com.rodolphocesar.cinetrack/backup"
    private var pendingPicker: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "pickBackupDocument" -> pickBackupDocument(result)
                "readBackupDocument" -> {
                    val uri = call.argument<String>("uri")
                    if (uri == null) result.error("invalid_uri", "URI do backup ausente.", null)
                    else try {
                        contentResolver.openInputStream(Uri.parse(uri))?.use { input ->
                            result.success(input.bufferedReader(Charsets.UTF_8).readText())
                        } ?: result.error("read_failed", "Não foi possível abrir o backup.", null)
                    } catch (error: Exception) {
                        result.error("read_failed", error.message, null)
                    }
                }
                "writeBackupDocument" -> {
                    val uri = call.argument<String>("uri")
                    val content = call.argument<String>("content")
                    if (uri == null || content == null) {
                        result.error("invalid_arguments", "Documento ou conteúdo ausente.", null)
                    } else try {
                        contentResolver.openOutputStream(Uri.parse(uri), "wt")?.use { output ->
                            output.write(content.toByteArray(Charsets.UTF_8))
                            output.flush()
                        } ?: throw IOException("Não foi possível abrir o documento para escrita.")
                        result.success(true)
                    } catch (error: Exception) {
                        result.error("write_failed", error.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun pickBackupDocument(result: MethodChannel.Result) {
        if (pendingPicker != null) {
            result.error("picker_busy", "Já existe uma seleção de arquivo em andamento.", null)
            return
        }
        pendingPicker = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/json"
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or
                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        }
        try {
            startActivityForResult(intent, REQUEST_BACKUP_DOCUMENT)
        } catch (error: Exception) {
            pendingPicker = null
            result.error("picker_failed", error.message, null)
        }
    }

    @Deprecated("Deprecated by Android, retained for Flutter document picker result")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_BACKUP_DOCUMENT) return
        val result = pendingPicker ?: return
        pendingPicker = null
        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            result.success(null)
            return
        }
        val uri = data.data!!
        val grantFlags = data.flags and (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        try {
            contentResolver.takePersistableUriPermission(uri, grantFlags)
            val content = contentResolver.openInputStream(uri)?.use {
                it.bufferedReader(Charsets.UTF_8).readText()
            } ?: throw IOException("Não foi possível ler o arquivo selecionado.")
            var name = "Backup JSON"
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (index >= 0) name = cursor.getString(index) ?: name
                }
            }
            result.success(mapOf("uri" to uri.toString(), "content" to content, "name" to name))
        } catch (error: Exception) {
            result.error("document_access_failed", error.message, null)
        }
    }

    companion object {
        private const val REQUEST_BACKUP_DOCUMENT = 7314
    }
}
