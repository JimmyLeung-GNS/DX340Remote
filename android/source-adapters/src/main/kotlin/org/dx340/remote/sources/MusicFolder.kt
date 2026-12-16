package org.dx340.remote.sources

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.CancellationSignal
import android.os.Handler
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import org.json.JSONObject
import java.util.concurrent.Executors

/** Read only the local, explicitly chosen Music tree. Never enumerate other storage. */
class MusicFolder(private val context: Context, private val main: Handler) {
    companion object {
        private const val AUTHORITY = "com.android.externalstorage.documents"
        private const val ROOT_ID = "primary:Music"
        private val tree get() = DocumentsContract.buildTreeDocumentUri(AUTHORITY, ROOT_ID)
        private const val READ = Intent.FLAG_GRANT_READ_URI_PERMISSION
        private const val WRITE = Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        fun picker() = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(READ or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or Intent.FLAG_GRANT_PREFIX_URI_PERMISSION)
            putExtra(DocumentsContract.EXTRA_INITIAL_URI, DocumentsContract.buildDocumentUri(AUTHORITY, ROOT_ID))
        }
        fun shared(context: Context): Boolean = runCatching {
            context.contentResolver.persistedUriPermissions.any { it.uri == tree && it.isReadPermission && !it.isWritePermission }
        }.getOrDefault(false)
        fun connect(context: Context, result: Intent): Boolean {
            if (result.data != tree || result.flags and READ == 0) return false
            return runCatching {
                val resolver = context.contentResolver
                resolver.takePersistableUriPermission(tree, READ)
                if (resolver.persistedUriPermissions.any { it.uri == tree && it.isWritePermission })
                    resolver.releasePersistableUriPermission(tree, WRITE)
                shared(context)
            }.getOrDefault(false)
        }
        fun disconnect(context: Context) {
            runCatching { context.contentResolver.releasePersistableUriPermission(tree, READ) }
        }
    }
    private val catalog = MusicCatalog()
    private val worker = Executors.newSingleThreadExecutor { Thread(it, "MusicDirectory") }
    private val pending = mutableMapOf<CancellationSignal, () -> Unit>()
    var available = shared(context)
        private set

    fun refreshGrant(): Boolean {
        val current = shared(context)
        if (available == current) return false
        available = current
        invalidate()
        return true
    }
    fun invalidate() {
        catalog.clear()
        pending.values.toList().forEach { it() }
    }
    fun close() { invalidate(); worker.shutdownNow() }

    /** Only the platform external-storage provider uses this ID format.
     * Reject a malformed/redirected child rather than opening arbitrary URIs. */
    private fun children(folder: List<String>, exact: String?, signal: CancellationSignal): List<MusicCatalog.Entry> {
        require(folder.size <= MusicCatalog.MAX_DEPTH && folder.all(MusicCatalog::validName)) { "EXPIRED_ITEM" }
        val id = (listOf(ROOT_ID) + folder).joinToString("/")
        val columns = arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_MIME_TYPE,
            Document.COLUMN_SIZE, Document.COLUMN_LAST_MODIFIED)
        val uri = if (exact == null) DocumentsContract.buildChildDocumentsUriUsingTree(tree, id)
            else DocumentsContract.buildDocumentUriUsingTree(tree, "$id/$exact")
        val rows = mutableListOf<MusicCatalog.Entry>()
        context.contentResolver.query(uri, columns, null, null, null, signal)?.use { c ->
            if (c.extras.getBoolean(DocumentsContract.EXTRA_LOADING)) error("SOURCE_NOT_READY")
            while (c.moveToNext()) {
                signal.throwIfCanceled()
                val name = c.getString(1) ?: continue
                val directory = c.getString(2) == Document.MIME_TYPE_DIR
                if (!MusicCatalog.include(name, directory) || c.getString(0) != "$id/$name") continue
                if (exact != null && name != exact) continue
                require(rows.size < MusicCatalog.LIMIT) { "SOURCE_LIBRARY_LIMIT" }
                rows += MusicCatalog.Entry(name, directory, c.getLong(3), c.getLong(4))
            }
        } ?: error("MUSIC_FOLDER_UNAVAILABLE")
        return rows
    }

    private fun <T> read(folder: List<String>, exact: String?, allowed: () -> Boolean,
                         prepare: (List<MusicCatalog.Entry>) -> T, done: (T?, String?) -> Unit) {
        if (!available || worker.isShutdown) return done(null, "MUSIC_FOLDER_UNAVAILABLE")
        if (!allowed()) return done(null, "AUTHORIZATION_DENIED")
        if (pending.size >= 3) return done(null, "SOURCE_BUSY")
        val signal = CancellationSignal()
        lateinit var timeout: Runnable
        fun finish(rows: T?, error: String?) {
            if (pending.remove(signal) == null) return
            main.removeCallbacks(timeout)
            if (error != null) signal.cancel()
            if (!allowed()) done(null, "STALE_LIBRARY") else done(rows, error)
        }
        timeout = Runnable { finish(null, "SOURCE_TIMEOUT") }
        pending[signal] = { finish(null, "STALE_LIBRARY") }
        main.postDelayed(timeout, 4500)
        worker.execute {
            val result = runCatching { prepare(children(folder, exact, signal)) }
            main.post {
                val failure = result.exceptionOrNull()
                if (failure is SecurityException) refreshGrant()
                val error = when {
                    failure == null -> null
                    failure.message == "SOURCE_LIBRARY_LIMIT" -> "SOURCE_LIBRARY_LIMIT"
                    failure.message == "SOURCE_ID_AMBIGUOUS" -> "SOURCE_ID_AMBIGUOUS"
                    exact != null -> "STALE_LIBRARY"
                    else -> "MUSIC_FOLDER_UNAVAILABLE"
                }
                finish(result.getOrNull(), error)
            }
        }
    }

    fun browse(epoch: String, parent: String, page: Int, revision: String?, allowed: () -> Boolean,
               done: (JSONObject?, String?) -> Unit) {
        val folder = catalog.directory(epoch, parent, page, revision)
        read(folder, null, allowed, MusicCatalog::Listing) { rows, error ->
            if (error != null || rows == null) done(null, error)
            else {
                val result = runCatching { catalog.render(epoch, folder, parent, page, rows) }
                done(result.getOrNull(), result.exceptionOrNull()?.message)
            }
        }
    }
    internal fun resolve(epoch: String, id: String, revision: String, allowed: () -> Boolean,
                         done: (MusicCatalog.File?, String?) -> Unit) {
        val file = catalog.file(epoch, id, revision)
        read(file.parent, file.entry.name, allowed, { it }) { rows, error ->
            if (error != null) done(null, error)
            else if (!file.matches(rows?.singleOrNull()) ||
                runCatching { catalog.file(epoch, id, revision) }.getOrNull() != file) done(null, "STALE_LIBRARY")
            else done(file, null)
        }
    }
}
