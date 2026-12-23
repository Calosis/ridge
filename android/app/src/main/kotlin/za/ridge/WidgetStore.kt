package za.ridge

import java.io.File
import java.io.FileOutputStream
import java.io.IOException

/**
 * The one file the widgets are drawn from. It stays on this phone: the folder
 * is private to Ridge and is left out of backups.
 *
 * The first line counts sign-outs. A snapshot that was started before the last
 * one is refused, so a late write cannot bring back somebody's timetable.
 */
internal class WidgetStore(folder: File) {
    data class Saved(val epoch: Int, val document: String?)

    private val file = File(folder, "home_widgets")
    private val next = File(folder, "home_widgets.new")

    @Synchronized
    fun read(): Saved {
        val text = try {
            file.readText()
        } catch (_: IOException) {
            return Saved(0, null)
        }
        val epoch = text.substringBefore('\n').toIntOrNull() ?: return Saved(0, null)
        return Saved(epoch, text.substringAfter('\n', "").ifEmpty { null })
    }

    /** False when somebody has signed out since [epoch]. */
    @Synchronized
    fun publish(epoch: Int, document: String): Boolean {
        if (epoch != read().epoch) return false
        write(epoch, document)
        return true
    }

    @Synchronized
    fun clear(): Int {
        val epoch = read().epoch + 1
        try {
            write(epoch, "")
        } catch (_: IOException) {
            // Out of space, perhaps. It must be gone all the same.
            next.delete()
            file.delete()
        }
        return epoch
    }

    /** Whole or not at all: a phone can switch off at any moment. */
    private fun write(epoch: Int, document: String) {
        FileOutputStream(next).use {
            it.write("$epoch\n$document".encodeToByteArray())
            it.fd.sync()
        }
        if (!next.renameTo(file)) throw IOException("The widget file could not be replaced")
    }
}
