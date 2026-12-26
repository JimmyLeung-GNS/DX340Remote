package org.dx340.remote.sources

import android.content.Context
import android.content.Intent
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.CancellationSignal
import android.os.Handler
import android.os.SystemClock
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import org.json.JSONObject
import java.util.concurrent.Executors

/** Read only the local, explicitly chosen Music tree. Never enumerate other storage. */
class MusicFolder(private val context: Context, private val main: Handler) {
    companion object {
        // The picker can visit 32 album/disc folders. Leave time to finish
        // the last query and send the choices within the 30 s BLE budget.
        private const val VERSION_SCAN_MS = 8_000L
        private const val VERSION_TIMEOUT_MS = 11_000L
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
    private fun children(folder: List<String>, exact: String?, signal: CancellationSignal,
                         sidecars: MutableSet<String>? = null): List<MusicCatalog.Entry> {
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
                if (c.getString(0) != "$id/$name") continue
                // Directory metadata only. Never read any lyrics during browsing.
                if (sidecars != null && sidecars.size < MusicCatalog.LIMIT && !directory &&
                    name.endsWith(".lrc") && MusicCatalog.validName(name) &&
                    c.getLong(3) in 1..MusicLyrics.MAX_BYTES.toLong()) sidecars += name
                if (!MusicCatalog.include(name, directory)) continue
                if (exact != null && name != exact) continue
                require(rows.size < MusicCatalog.LIMIT) { "SOURCE_LIBRARY_LIMIT" }
                rows += MusicCatalog.Entry(name, directory, c.getLong(3), c.getLong(4))
            }
        } ?: error("MUSIC_FOLDER_UNAVAILABLE")
        return rows
    }

    private fun listing(folder: List<String>, signal: CancellationSignal): MusicCatalog.Listing {
        signal.throwIfCanceled()
        val sidecars = mutableSetOf<String>()
        return MusicCatalog.Listing(children(folder, null, signal, sidecars), sidecars)
    }

    internal fun versions(song: MusicLyrics.Song, mango: Boolean, allowed: () -> Boolean,
                          done: (MusicLyricVersions.Matches?, String?) -> Unit) {
        val deadline = SystemClock.elapsedRealtime() + VERSION_SCAN_MS
        task(null, allowed, { signal ->
            require(shared(context))
            MusicLyricVersions.find(song, { SystemClock.elapsedRealtime() >= deadline }, mango) { listing(it, signal) }
        }, timeoutMs = VERSION_TIMEOUT_MS) { matches, issue ->
            if (!shared(context)) done(null, "EXPIRED_ITEM") else done(matches, issue)
        }
    }

    /** Read tags from a provider-listed local recording on the directory worker.
     * Never accept a path from the remote or open an Apple Music download. */
    private fun recordingTags(file: MusicCatalog.File, signal: CancellationSignal): MangoLyricMatch.Tags? {
        signal.throwIfCanceled()
        val entry = file.entry
        if (!file.matchesForMetadata(children(file.parent, entry.name, signal).singleOrNull())) error("STALE_LIBRARY")
        val id = (listOf(ROOT_ID) + file.path).joinToString("/")
        val uri = DocumentsContract.buildDocumentUriUsingTree(tree, id)
        val descriptor = context.contentResolver.openFileDescriptor(uri, "r", signal) ?: return null
        return descriptor.use { fd ->
            if (fd.statSize != entry.bytes) error("STALE_LIBRARY")
            MediaMetadataRetriever().use { reader ->
                try {
                    reader.setDataSource(fd.fileDescriptor)
                } catch (_: IllegalArgumentException) {
                    return null // No reliable duration. Keep the result ambiguous.
                }
                signal.throwIfCanceled()
                val duration = reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
                if (!entry.playable) return MangoLyricMatch.Tags(null, null, null, duration)
                MangoLyricMatch.Tags(
                    reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_TITLE),
                    reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST),
                    reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUM),
                    duration
                )
            }
        }
    }

    internal fun lyrics(binding: MusicLyrics.Binding, allowed: () -> Boolean, explicitChoice: Boolean, allowStandalone: Boolean,
                        done: (String?, String?) -> Unit): (() -> Unit)? {
        val unboundMango = !allowStandalone && binding.file == null && binding.albumAnchor == null
        val deadline = SystemClock.elapsedRealtime() + VERSION_SCAN_MS
        return task(null, allowed, { signal ->
            require(shared(context))
            val list = { path: List<String> -> listing(path, signal) }
            val direct = MusicLyrics.document(binding, allowStandalone, list)
            if (!allowStandalone && direct?.recording != null &&
                (!explicitChoice || !MusicLyrics.matchesTitle(direct.recording.entry.name, binding.song.title))) {
                val tags = recordingTags(direct.recording, signal)
                if (tags == null || !MangoLyricMatch.acceptsRecording(binding.song, direct.recording.entry.name,
                        tags, explicitChoice)) error("LYRICS_UNAVAILABLE")
            }
            val document = direct ?: if (unboundMango) MangoLyricMatch.find(binding,
                    { signal.isCanceled || SystemClock.elapsedRealtime() >= deadline }, list
                ) { recordingTags(it, signal) } else null
            if (document == null) {
                if (unboundMango && SystemClock.elapsedRealtime() >= deadline) error("SOURCE_TIMEOUT")
                error("LYRICS_UNAVAILABLE")
            }
            val name = document.name
            document.recheck(binding.song, listing(document.parent, signal))
            val id = (listOf(ROOT_ID) + document.parent + name).joinToString("/")
            val uri = DocumentsContract.buildDocumentUriUsingTree(tree, id)
            val resolver = context.contentResolver
            val columns = arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME,
                Document.COLUMN_MIME_TYPE, Document.COLUMN_SIZE)
            val size = resolver.query(uri, columns, null, null, null, signal)?.use { cursor ->
                require(cursor.count == 1 && cursor.moveToFirst() && cursor.getString(0) == id &&
                    cursor.getString(1) == name && cursor.getString(2) != Document.MIME_TYPE_DIR)
                cursor.getLong(3)
            } ?: error("STALE_LIBRARY")
            require(size in 1..MusicLyrics.MAX_BYTES.toLong()) { "LYRICS_UNAVAILABLE" }
            signal.throwIfCanceled()
            val descriptor = resolver.openFileDescriptor(uri, "r", signal) ?: error("STALE_LIBRARY")
            android.os.ParcelFileDescriptor.AutoCloseInputStream(descriptor).use { input ->
                val text = try { MusicLyrics.decode(input, size) } catch (_: java.nio.charset.CharacterCodingException) {
                    null
                } ?: error("LYRICS_UNAVAILABLE")
                if (!explicitChoice && !MangoLyricMatch.consistentHeaders(binding.song, text))
                    error("LYRICS_UNAVAILABLE")
                text
            }
        }, timeoutMs = if (unboundMango) VERSION_TIMEOUT_MS else 4_500L) { text, issue ->
            when {
                !shared(context) -> done(null, "EXPIRED_ITEM")
                issue == null && text != null -> done(text, null)
                issue in setOf("SOURCE_TIMEOUT", "STALE_LIBRARY", "AUTHORIZATION_DENIED", "SOURCE_BUSY") -> done(null, issue)
                issue == "LYRICS_UNAVAILABLE" -> done(null, issue)
                else -> done(null, "MUSIC_FOLDER_UNAVAILABLE")
            }
        }
    }

    private fun <T> task(exact: String?, allowed: () -> Boolean, work: (CancellationSignal) -> T,
                         timeoutMs: Long = 4_500L, done: (T?, String?) -> Unit): (() -> Unit)? {
        val issue = when {
            !available || worker.isShutdown -> "MUSIC_FOLDER_UNAVAILABLE"
            !allowed() -> "AUTHORIZATION_DENIED"
            pending.size >= 3 -> "SOURCE_BUSY"
            else -> null
        }
        if (issue != null) {
            done(null, issue)
            return null
        }
        val signal = CancellationSignal()
        lateinit var timeout: Runnable
        fun finish(rows: T?, error: String?) {
            if (pending.remove(signal) == null) return
            main.removeCallbacks(timeout)
            if (error != null) signal.cancel()
            if (!allowed()) done(null, "STALE_LIBRARY") else done(rows, error)
        }
        timeout = Runnable { finish(null, "SOURCE_TIMEOUT") }
        val cancel = { finish(null, "STALE_LIBRARY") }
        pending[signal] = cancel
        main.postDelayed(timeout, timeoutMs)
        worker.execute {
            val result = runCatching { signal.throwIfCanceled(); work(signal) }
            main.post {
                val failure = result.exceptionOrNull()
                if (failure is SecurityException) refreshGrant()
                val error = when {
                    failure == null -> null
                    failure.message == "SOURCE_TIMEOUT" -> "SOURCE_TIMEOUT"
                    failure.message == "LYRICS_UNAVAILABLE" -> "LYRICS_UNAVAILABLE"
                    failure.message == "STALE_LIBRARY" -> "STALE_LIBRARY"
                    failure.message == "SOURCE_LIBRARY_LIMIT" -> "SOURCE_LIBRARY_LIMIT"
                    failure.message == "SOURCE_ID_AMBIGUOUS" -> "SOURCE_ID_AMBIGUOUS"
                    exact != null -> "STALE_LIBRARY"
                    else -> "MUSIC_FOLDER_UNAVAILABLE"
                }
                finish(result.getOrNull(), error)
            }
        }
        return cancel
    }

    fun browse(epoch: String, parent: String, page: Int, revision: String?, allowed: () -> Boolean,
               done: (JSONObject?, String?) -> Unit) {
        val folder = catalog.directory(epoch, parent, page, revision)
        task(null, allowed, { signal ->
            listing(folder, signal)
        }) { rows, error ->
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
        task(file.entry.name, allowed, { children(file.parent, file.entry.name, it) }) { rows, error ->
            if (error != null) done(null, error)
            else if (!file.matches(rows?.singleOrNull()) ||
                runCatching { catalog.file(epoch, id, revision) }.getOrNull() != file) done(null, "STALE_LIBRARY")
            else done(file, null)
        }
    }
}
