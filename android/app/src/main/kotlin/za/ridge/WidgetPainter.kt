package za.ridge

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Build
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import android.util.TypedValue
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.round

/**
 * Draws what a launcher cannot: Ridge's serif, the ridge itself, and the sun on
 * its rail. Most pictures are white and take their colour from the theme.
 *
 * Sizes are in dp, text sizes in sp.
 */
internal class WidgetPainter(private val context: Context, private val most: Float = Float.MAX_VALUE) : TextRuler {
    private val metrics = context.resources.displayMetrics

    /** The height of one line of the phone's own sans. */
    override fun line(size: Float) = text(size) * 1.18f

    /** A text size in dp, with the student's own text size applied, up to [most]. */
    fun text(size: Float) =
        min(size * most, TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, size, metrics) / metrics.density)

    /** How much larger than usual the phone sets its text. */
    val zoom = text(14f) / 14f

    private fun px(dp: Float) = dp * metrics.density

    private fun canvas(width: Float, height: Float, draw: Canvas.() -> Unit): Bitmap {
        val bitmap = Bitmap.createBitmap(
            max(1, ceil(px(width)).toInt()),
            max(1, ceil(px(height)).toInt()),
            Bitmap.Config.ARGB_8888,
        )
        bitmap.density = metrics.densityDpi
        Canvas(bitmap).apply { scale(metrics.density, metrics.density) }.draw()
        return bitmap
    }

    private fun serifPaint(size: Float) = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
        color = Color.WHITE
        typeface = serif(context)
        textSize = size
        letterSpacing = -.013f
    }

    /** The height of a title of [lines] lines at [size] sp. */
    override fun titleHeight(size: Float, lines: Int) = text(size) * (ASCENT + DESCENT + (lines - 1) * LEADING)

    private fun layout(text: String, paint: TextPaint, width: Float, lines: Int) = StaticLayout.Builder
        .obtain(text, 0, text.length, paint, max(1, width.toInt()))
        .setAlignment(Layout.Alignment.ALIGN_NORMAL)
        .setIncludePad(false)
        .setLineSpacing(paint.textSize * LEADING, 0f)
        .setBreakStrategy(Layout.BREAK_STRATEGY_BALANCED)
        .setHyphenationFrequency(Layout.HYPHENATION_FREQUENCY_NONE)
        .setEllipsize(TextUtils.TruncateAt.END)
        .setMaxLines(lines)
        .build()

    fun title(text: String, size: Float, width: Float, lines: Int = 1): Bitmap {
        val paint = serifPaint(text(size))
        val layout = layout(text, paint, width, lines)
        val shown = min(lines, layout.lineCount)
        val widest = (0 until shown).maxOf(layout::getLineWidth)
        return canvas(min(width, widest + 1), titleHeight(size, shown)) {
            translate(0f, paint.textSize * ASCENT - layout.getLineBaseline(0))
            layout.draw(this)
        }
    }

    /** How many lines the whole of [text] takes, or null when [most] is too few. */
    override fun titleLines(text: String, size: Float, width: Float, most: Int) =
        lines(text, serifPaint(text(size)), width, most)

    /** The same for text in the phone's own sans. */
    override fun sansLines(text: String, size: Float, width: Float, most: Int, medium: Boolean) =
        lines(text, viewPaint(size, medium), (width - 2) * metrics.density, most)

    private fun lines(text: String, paint: TextPaint, width: Float, most: Int): Int? {
        // A word that is wider than its line would be broken anywhere.
        if (text.split(' ').any { paint.measureText(it) > width - 1 }) return null
        return layout(text, paint, width, 9).lineCount.takeIf { it <= most }
    }

    private fun sansPaint(size: Float, medium: Boolean) = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        typeface = Typeface.create(if (medium) "sans-serif-medium" else "sans-serif", Typeface.NORMAL)
        textSize = text(size)
    }

    override fun sansWidth(text: String, size: Float, medium: Boolean) =
        viewPaint(size, medium).measureText(text) / metrics.density

    /** In pixels. A TextView rounds its letters to them, and sometimes its size. */
    private fun viewPaint(size: Float, medium: Boolean) = sansPaint(size, medium).apply {
        textSize = max(textSize * metrics.density, round(textSize * metrics.density))
    }

    /** The rail when it lies across the card. */
    fun bandHeight(size: Float) = max(figureHeight("0", size), TRACK) + 22

    override fun figureHeight(text: String, size: Float) = text(size) * (CAP + foot(text))

    override fun figureWidth(text: String, size: Float) = serifPaint(text(size)).measureText(text) + 1

    /** Times and counts, cut close to the digits. Shrinks rather than wrap. */
    fun figure(text: String, size: Float, width: Float = Float.MAX_VALUE): Bitmap {
        val wanted = figureWidth(text, size)
        // Shrunk after the student's text size is applied: Android 14 enlarges
        // small text more than large text.
        val paint = serifPaint(text(size) * min(1f, width / wanted))
        val foot = foot(text)
        return canvas(min(width, wanted), paint.textSize * (CAP + foot)) {
            drawText(text, 0f, paint.textSize * CAP, paint)
        }
    }

    /** Only some letters reach below the line, as in "All day". */
    private fun foot(text: String) = if (text.any { it in "gjpqyQ," }) DESCENT else FOOT

    /** What the leaf of a deadline says: "3" over "days", or "17:00" over "today". */
    fun leaf(figure: String, unit: String?): Bitmap {
        val top = serifPaint(text(if (figure.length > 2) 15.5f else 21f))
        val under = sansPaint(10.5f, medium = true)
        val wide = max(top.measureText(figure), if (unit == null) 0f else under.measureText(unit))
        val head = top.textSize * (CAP + foot(figure))
        val tail = if (unit == null) 0f else under.textSize * 1.12f + 1
        return canvas(wide + 2, head + tail) {
            drawText(figure, (wide + 2 - top.measureText(figure)) / 2, top.textSize * CAP, top)
            if (unit != null) {
                drawText(unit, (wide + 2 - under.measureText(unit)) / 2, head + under.textSize * .9f + 1, under)
            }
        }
    }

    /**
     * The line from the start of a class to its end, with the sun on it while
     * the class is on. The same as _RailPainter in ridge_class_card.dart.
     */
    fun track(length: Float, across: Boolean, sun: Int?): Bitmap {
        val long = max(24f, length)
        val ink = context.getColor(R.color.widget_on_paint)
        return canvas(if (across) long else TRACK, if (across) TRACK else long) {
            if (across) {
                translate(0f, TRACK)
                rotate(-90f)
            }
            val x = TRACK / 2
            val line = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                strokeWidth = 2.5f
                strokeCap = Paint.Cap.ROUND
                color = ink
                alpha = 71
            }
            drawLine(x, 2f, x, long - 2, line)
            if (sun != null) {
                val y = (long * sun / 100).coerceIn(11f, long - 11)
                line.alpha = 204
                drawLine(x, 2f, x, y, line)
                val light = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = context.getColor(R.color.widget_sun) }
                light.alpha = 71
                drawCircle(x, y, 11f, light)
                light.alpha = 255
                drawCircle(x, y, 6.5f, light)
            }
        }
    }

    /**
     * The two layers of cut paper on a RidgeCover, as shade over its pigment.
     * [crop] picks the stretch of the mountain, in 96ths.
     */
    fun ridge(width: Float, height: Float, crop: Int, radius: Float): Bitmap = canvas(width, height) {
        val shade = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.BLACK
            xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC)
        }
        fun layer(alpha: Float, span: Float, top: Float, shift: Float) {
            val wide = width * span
            save()
            translate(-(wide - width) * ((crop / 96f + shift) % 1), height * top)
            scale(wide / 400, height * .62f / 100)
            shade.alpha = (alpha * 255).toInt()
            drawPath(mountain(foot = 220f), shade)
            restore()
        }
        layer(.08f, 1.7f, .30f, .37f)
        layer(.17f, 2.1f, .52f, 0f)

        round(RectF(0f, 0f, width, height), radius)
    }

    /** The whole mountain, to stand on the lower edge of an empty widget. */
    fun horizon(width: Float, radius: Float): Bitmap = canvas(width, width * .2f) {
        save()
        scale(width / 400, width / 400)
        translate(0f, -21f)
        drawPath(mountain(foot = 110f), Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE })
        restore()
        // Only the lower corners are those of the card.
        round(RectF(0f, -2 * radius, width, width * .2f), radius)
    }

    /** The launcher rounds the card below a picture, not the picture itself. */
    private fun Canvas.round(card: RectF, radius: Float) {
        val corners = Path().apply {
            addRect(RectF(card.left - 1, card.top - 1, card.right + 1, card.bottom + 1), Path.Direction.CW)
            addRoundRect(card, radius, radius, Path.Direction.CCW)
            fillType = Path.FillType.EVEN_ODD
        }
        drawPath(corners, Paint(Paint.ANTI_ALIAS_FLAG).apply {
            xfermode = PorterDuffXfermode(PorterDuff.Mode.CLEAR)
        })
    }

    private fun mountain(foot: Float) = Path().apply {
        for ((index, point) in context.getString(R.string.widget_ridge).split(' ').withIndex()) {
            val (x, y) = point.split(',').map(String::toFloat)
            if (index == 0) moveTo(x, y) else lineTo(x, y)
        }
        lineTo(410f, foot)
        lineTo(-10f, foot)
        close()
    }

    private companion object {
        // Literata's own proportions, as parts of its size.
        const val ASCENT = .86f
        const val DESCENT = .27f
        const val LEADING = 1.16f
        const val CAP = .74f
        const val FOOT = .05f
        /** Room for the sun and its light. The rail is never lower than this. */
        const val TRACK = 22f

        const val FONT = "flutter_assets/assets/fonts/Literata.ttf"

        @Volatile
        var loaded: Typeface? = null

        /** The font Ridge ships. Loading it takes a moment, so it is kept. */
        fun serif(context: Context): Typeface = loaded ?: load(context).also { loaded = it }

        private fun load(context: Context): Typeface = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Typeface.Builder(context.assets, FONT).setFontVariationSettings("'wght' 600, 'opsz' 40").build()
            } else {
                Typeface.createFromAsset(context.assets, FONT)
            }
        } catch (_: RuntimeException) {
            null
        } ?: Typeface.create(Typeface.SERIF, Typeface.BOLD)
    }
}
