package za.ridge

import android.app.Activity
import android.app.Service
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.LoadParams
import android.graphics.pdf.PdfRenderer
import android.os.Binder
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Parcel
import android.os.ParcelFileDescriptor
import android.os.Process
import android.os.RemoteException
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.CompletableFuture
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/** What is asked of [PaperService], and what it answers first. */
private object Ask {
    const val OPEN = IBinder.FIRST_CALL_TRANSACTION
    const val SIZES = OPEN + 1
    const val DRAW = OPEN + 2
    const val WORDS = OPEN + 3
    const val CLOSE = OPEN + 4
    const val STOP = OPEN + 5
}

/** Shared with PaperReader in lib/core/paper_reader.dart by [code]. */
private enum class Answer(val code: String) {
    OK(""),
    BROKEN("broken"),
    LOCKED("locked"),
    PASSWORD("password"),
    SEALED("sealed"),
    GONE("gone"),
}

private class Refusal(val answer: Answer) : Exception()

/**
 * Draws PDFs with Android's own reader, in a process that can reach nothing: no
 * network, no files, no permissions, nothing of Ridge. A PDF can come from
 * anybody, and Android asks apps to open those in such a place.
 *
 * It only ever gets an open file and gives back pixels and text.
 */
class PaperService : Service() {
    private val papers = HashMap<Int, PdfRenderer>()

    private val door = object : Binder() {
        override fun onTransact(code: Int, data: Parcel, reply: Parcel?, flags: Int): Boolean {
            if (code == Ask.STOP) {
                // From another thread than the one that is stuck.
                Process.killProcess(Process.myPid())
                return true
            }
            if (code !in Ask.OPEN..Ask.CLOSE || reply == null) {
                return super.onTransact(code, data, reply, flags)
            }
            val start = reply.dataPosition()
            val answer = try {
                reply.writeInt(Answer.OK.ordinal)
                synchronized(papers) { answer(code, data, reply) }
                Answer.OK
            } catch (refusal: Refusal) {
                refusal.answer
            } catch (_: Throwable) {
                // Whatever it was, this file caused it.
                Answer.BROKEN
            }
            if (answer != Answer.OK) {
                reply.setDataPosition(start)
                reply.setDataSize(start)
                reply.writeInt(answer.ordinal)
            }
            return true
        }
    }

    override fun onBind(intent: Intent?): IBinder = door

    override fun onDestroy() {
        synchronized(papers) {
            papers.values.forEach { it.close() }
            papers.clear()
        }
        super.onDestroy()
    }

    private fun answer(code: Int, data: Parcel, reply: Parcel) {
        val id = data.readInt()
        if (code == Ask.OPEN) {
            val file = data.readFileDescriptor() ?: throw Refusal(Answer.BROKEN)
            val paper = open(file, data.readString())
            papers[id] = paper
            reply.writeInt(paper.pageCount)
            reply.writeDoubleArray(sizes(paper, 0))
            return
        }
        if (code == Ask.CLOSE) {
            papers.remove(id)?.close()
            return
        }
        val paper = papers[id] ?: throw Refusal(Answer.GONE)
        when (code) {
            Ask.SIZES -> reply.writeDoubleArray(sizes(paper, data.readInt()))
            Ask.DRAW -> {
                val page = data.readInt()
                val scale = data.readFloat()
                val left = data.readFloat()
                val top = data.readFloat()
                val bitmap = Bitmap.createBitmap(data.readInt(), data.readInt(), Bitmap.Config.ARGB_8888)
                bitmap.eraseColor(Color.WHITE)
                val place = Matrix().apply {
                    setScale(scale, scale)
                    postTranslate(-left, -top)
                }
                paper.openPage(page).use {
                    it.render(bitmap, null, place, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                }
                bitmap.writeToParcel(reply, 0)
                bitmap.recycle()
            }
            Ask.WORDS -> reply.writeString(words(paper, data.readInt()))
        }
    }

    /** Takes [file] over, also when it does not open. */
    private fun open(file: ParcelFileDescriptor, password: String?): PdfRenderer = try {
        if (password != null && Build.VERSION.SDK_INT >= 35) {
            PdfRenderer(file, LoadParams.Builder().setPassword(password).build())
        } else {
            PdfRenderer(file)
        }
    } catch (error: Throwable) {
        runCatching { file.close() }
        if (error !is SecurityException) throw error
        throw Refusal(
            when {
                Build.VERSION.SDK_INT < 35 -> Answer.SEALED
                password == null -> Answer.LOCKED
                else -> Answer.PASSWORD
            },
        )
    }

    private fun sizes(paper: PdfRenderer, from: Int): DoubleArray {
        val until = minOf(from + SIZES_AT_ONCE, paper.pageCount)
        return (from until until).flatMap { page ->
            paper.openPage(page).use { listOf(it.width.toDouble(), it.height.toDouble()) }
        }.toDoubleArray()
    }

    private fun words(paper: PdfRenderer, page: Int): String? {
        if (Build.VERSION.SDK_INT < 35) return null
        return paper.openPage(page).use { sheet ->
            sheet.textContents.joinToString(" ") { it.text }.take(LONGEST_TEXT)
        }
    }

    private companion object {
        const val SIZES_AT_ONCE = 24
        const val LONGEST_TEXT = 8000
    }
}

/** Ridge's side of [PaperService], for lib/core/paper_reader.dart. */
class PaperReader private constructor(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "ridge/paper")
    private val main = Handler(Looper.getMainLooper())

    // One question at a time. Everything below is only touched from here.
    private val worker = Executors.newSingleThreadExecutor()
    private val watch = Executors.newSingleThreadScheduledExecutor()
    private var link: Link? = null
    private val open = HashSet<Int>()

    init {
        channel.setMethodCallHandler { call, result ->
            worker.execute {
                val answer = runCatching { answer(call) }
                main.post {
                    answer.fold(result::success) { error ->
                        val refusal = (error as? Refusal)?.answer ?: Answer.BROKEN
                        result.error(refusal.code, null, null)
                    }
                }
            }
        }
    }

    private fun answer(call: MethodCall): Any? {
        val id = call.argument<Int>("id") ?: 0
        return when (call.method) {
            "open" -> {
                val bytes = call.argument<ByteArray>("bytes")
                if (bytes == null || bytes.size > MOST_BYTES) throw Refusal(Answer.BROKEN)
                open(bytes, call.argument("password"))
            }
            "sizes" -> ask(Ask.SIZES, id, { writeInt(call.argument<Int>("from") ?: 0) }) { createDoubleArray() }
            "draw" -> draw(call, id)
            "words" -> ask(Ask.WORDS, id, { writeInt(call.argument<Int>("page") ?: 0) }) { readString() }
            "close" -> {
                if (open.remove(id) && link != null) ask(Ask.CLOSE, id, {}) {}
                if (open.isEmpty()) letGo()
                null
            }
            else -> throw Refusal(Answer.BROKEN)
        }
    }

    private fun open(bytes: ByteArray, password: String?): Map<String, Any?> {
        // Android reads PDFs from a file. This one has no name any more as soon
        // as it is open, so it is gone when the document closes.
        val file = File.createTempFile("paper", null, context.cacheDir)
        val paper = try {
            file.writeBytes(bytes)
            ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
        } finally {
            file.delete()
        }
        val id = ++last
        return paper.use {
            ask(
                Ask.OPEN,
                id,
                {
                    writeFileDescriptor(it.fileDescriptor)
                    writeString(password)
                },
            ) {
                open += id
                mapOf("id" to id, "count" to readInt(), "sizes" to createDoubleArray())
            }
        }
    }

    private fun draw(call: MethodCall, id: Int): ByteArray {
        val width = call.argument<Int>("width") ?: 0
        val height = call.argument<Int>("height") ?: 0
        if (width < 1 || height < 1 || width.toLong() * height > MOST_PIXELS) throw Refusal(Answer.BROKEN)

        fun number(name: String) = (call.argument<Double>(name) ?: 0.0).toFloat()
        val bitmap = ask(
            Ask.DRAW,
            id,
            {
                writeInt(call.argument<Int>("page") ?: 0)
                writeFloat(number("scale"))
                writeFloat(number("left"))
                writeFloat(number("top"))
                writeInt(width)
                writeInt(height)
            },
        ) { Bitmap.CREATOR.createFromParcel(this) }
        val pixels = ByteBuffer.allocate(bitmap.byteCount)
        bitmap.copyPixelsToBuffer(pixels)
        bitmap.recycle()
        return pixels.array()
    }

    private fun <T> ask(code: Int, id: Int, fill: Parcel.() -> Unit, read: Parcel.() -> T): T {
        val link = link ?: connect()
        val data = Parcel.obtain()
        val reply = Parcel.obtain()
        // A file can be made so that drawing it never ends.
        val alarm = watch.schedule(link::stop, PATIENCE, TimeUnit.SECONDS)
        try {
            data.writeInt(id)
            data.fill()
            if (!link.door().transact(code, data, reply, 0)) throw Refusal(Answer.BROKEN)
            val answer = Answer.entries.getOrElse(reply.readInt()) { Answer.BROKEN }
            if (answer != Answer.OK) throw Refusal(answer)
            return reply.read()
        } catch (_: RemoteException) {
            letGo()
            throw Refusal(Answer.GONE)
        } finally {
            alarm.cancel(false)
            data.recycle()
            reply.recycle()
        }
    }

    private fun connect(): Link {
        val link = Link()
        if (!context.bindService(Intent(context, PaperService::class.java), link, Context.BIND_AUTO_CREATE)) {
            runCatching { context.unbindService(link) }
            throw Refusal(Answer.BROKEN)
        }
        this.link = link
        return link
    }

    private fun letGo() {
        link?.let { runCatching { context.unbindService(it) } }
        link = null
        open.clear()
    }

    private fun close() {
        channel.setMethodCallHandler(null)
        worker.execute(::letGo)
        worker.shutdown()
        watch.shutdown()
    }

    private class Link : ServiceConnection {
        private val arrived = CompletableFuture<IBinder>()

        override fun onServiceConnected(name: ComponentName?, service: IBinder) {
            arrived.complete(service)
        }

        // Whoever asks next hears it from the binder itself.
        override fun onServiceDisconnected(name: ComponentName?) = Unit

        fun door(): IBinder = try {
            arrived.get(PATIENCE, TimeUnit.SECONDS)
        } catch (_: Exception) {
            throw RemoteException("The reader did not start")
        }

        fun stop() {
            val door = arrived.getNow(null) ?: return
            val data = Parcel.obtain()
            try {
                door.transact(Ask.STOP, data, null, IBinder.FLAG_ONEWAY)
            } catch (_: RemoteException) {
                // Already gone.
            } finally {
                data.recycle()
            }
        }
    }

    companion object {
        private const val PATIENCE = 20L
        private const val MOST_BYTES = 50 * 1024 * 1024
        private const val MOST_PIXELS = 16_000_000L

        private var last = 0
        private var current: PaperReader? = null

        fun attach(activity: Activity, messenger: BinaryMessenger) {
            // Documents of a Ridge that was started again belong to nobody.
            current?.close()
            current = PaperReader(activity.applicationContext, messenger)
        }
    }
}
