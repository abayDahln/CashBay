package com.example.cashbay

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingPick: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cashbay/backup")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickDirectory" -> pickDirectory(result)
                    "writeBackup" -> writeBackup(call, result)
                    else -> result.notImplemented()
                }
            }
    }

    /// Asks the user for a backup folder and keeps the write grant for later
    /// runs, so daily backups need no further interaction.
    private fun pickDirectory(result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.error("busy", "A folder picker is already open", null)
            return
        }
        pendingPick = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
            )
        }
        startActivityForResult(intent, REQUEST_PICK_DIR)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_PICK_DIR) return
        val result = pendingPick ?: return
        pendingPick = null
        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null) {
            result.success(null)
            return
        }
        try {
            contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            )
        } catch (_: SecurityException) {
            // Some providers offer no persistable grant; the pick still works
            // for this session.
        }
        result.success(
            mapOf("uri" to uri.toString(), "name" to displayName(uri))
        )
    }

    private fun displayName(uri: Uri): String {
        val docUri = DocumentsContract.buildDocumentUriUsingTree(
            uri,
            DocumentsContract.getTreeDocumentId(uri)
        )
        contentResolver.query(
            docUri,
            arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME),
            null,
            null,
            null
        )?.use { cursor ->
            if (cursor.moveToFirst()) return cursor.getString(0) ?: "backup"
        }
        return uri.lastPathSegment ?: "backup"
    }

    private fun writeBackup(call: MethodCall, result: MethodChannel.Result) {
        val treeUri = call.argument<String>("treeUri")
        val name = call.argument<String>("name")
        val content = call.argument<String>("content")
        if (treeUri == null || name == null || content == null) {
            result.error("bad_args", "Missing treeUri, name or content", null)
            return
        }
        try {
            val tree = Uri.parse(treeUri)
            val root = DocumentsContract.buildDocumentUriUsingTree(
                tree,
                DocumentsContract.getTreeDocumentId(tree)
            )
            val fileUri = DocumentsContract.createDocument(
                contentResolver,
                root,
                "application/json",
                name
            ) ?: throw IllegalStateException("Could not create $name")
            contentResolver.openOutputStream(fileUri)?.use {
                it.write(content.toByteArray(Charsets.UTF_8))
            } ?: throw IllegalStateException("Could not open $name")
            result.success(name)
        } catch (e: Exception) {
            result.error("write_failed", e.message, null)
        }
    }

    companion object {
        private const val REQUEST_PICK_DIR = 5001
    }
}
