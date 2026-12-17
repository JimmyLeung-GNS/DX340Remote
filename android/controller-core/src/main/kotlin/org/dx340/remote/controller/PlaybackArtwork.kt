package org.dx340.remote.controller

import java.io.DataInputStream
import java.io.File
import java.nio.file.Files
import java.nio.file.LinkOption.NOFOLLOW_LINKS
import java.nio.file.StandardCopyOption.ATOMIC_MOVE
import java.nio.file.StandardCopyOption.REPLACE_EXISTING
import java.security.MessageDigest

/** Public playback metadata only. The optional disk cache never owns the connection. */
internal class PlaybackArtwork(private val directory: File, private val limit: Int = 100) {
    init { require(limit > 0) }
    private val name = Regex("[0-9a-f]{64}")
    private var current: String? = null
    var image: ByteArray? = null
        private set

    fun select(key: String?) {
        if (key == current) return
        current = key?.takeIf(name::matches)
        image = current?.let { read(it) }
    }

    private fun valid(key: String, bytes: ByteArray): Boolean {
        if (bytes.size !in 1..49152) return false
        val digest = MessageDigest.getInstance("SHA-256").digest(bytes)
        return digest.joinToString("") { "%02x".format(it.toInt() and 255) } == key
    }

    private fun read(key: String): ByteArray? = runCatching {
        val path = File(directory, "$key.jpg").toPath()
        if (!Files.isDirectory(directory.toPath(), NOFOLLOW_LINKS) ||
            !Files.isRegularFile(path, NOFOLLOW_LINKS)) return null
        val size = Files.size(path)
        if (size !in 1..49152L) return null
        DataInputStream(Files.newInputStream(path, NOFOLLOW_LINKS)).use { stream ->
            val bytes = ByteArray(size.toInt())
            stream.readFully(bytes)
            bytes.takeIf { stream.read() == -1 && valid(key, it) }
        }
    }.getOrNull()

    // Keep the verified bytes even if the directory was reclaimed, storage
    // is full or the previous file cannot be replaced.
    fun receive(key: String, bytes: ByteArray) {
        if (key != current || !valid(key, bytes)) return
        image = bytes
        runCatching {
            directory.mkdirs()
            val dir = directory.toPath()
            if (!Files.isDirectory(dir, NOFOLLOW_LINKS)) return
            val temp = Files.createTempFile(dir, "art", ".part")
            try {
                Files.write(temp, bytes)
                Files.move(temp, dir.resolve("$key.jpg"), ATOMIC_MOVE, REPLACE_EXISTING)
            } finally {
                Files.deleteIfExists(temp)
            }
            directory.listFiles()?.filter {
                it.name != "$key.jpg" && it.extension == "jpg" && name.matches(it.nameWithoutExtension) &&
                    Files.isRegularFile(it.toPath(), NOFOLLOW_LINKS)
            }?.sortedByDescending { it.lastModified() }?.drop(limit - 1)?.forEach { it.delete() }
        }
    }

    fun needs(key: String): Boolean = key == current && image == null
}
