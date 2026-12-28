package za.ridge

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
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
 * Draws what a launcher cannot: Ridge's serif, and the mountain with the sun over
 * it. The letters are white and take their colour from the theme.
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

    /** A title in the serif. [inset] is free above it. */
    fun title(text: String, size: Float, width: Float, lines: Int = 1, inset: Float = 0f): Bitmap {
        val paint = serifPaint(text(size))
        val layout = layout(text, paint, width, lines)
        val shown = min(lines, layout.lineCount)
        val widest = (0 until shown).maxOf(layout::getLineWidth)
        return canvas(min(width, widest + 1), inset + titleHeight(size, shown)) {
            translate(0f, inset + paint.textSize * ASCENT - layout.getLineBaseline(0))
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

    override fun figureHeight(text: String, size: Float) = text(size) * (CAP + foot(text))

    override fun figureWidth(text: String, size: Float) = serifPaint(text(size)).measureText(text) + 1

    /**
     * Times and counts, cut close to the digits. Shrinks rather than wrap. A
     * [column] makes the picture as wide as that, so that what stands beside
     * the times forms one straight line. [inset] is free above it.
     */
    fun figure(
        text: String,
        size: Float,
        width: Float = Float.MAX_VALUE,
        column: Float? = null,
        inset: Float = 0f,
    ): Bitmap {
        val wanted = figureWidth(text, size)
        // Shrunk after the student's text size is applied: Android 14 enlarges
        // small text more than large text.
        val paint = serifPaint(text(size) * min(1f, width / wanted))
        val foot = foot(text)
        return canvas(column ?: min(width, wanted), inset + paint.textSize * (CAP + foot)) {
            drawText(text, 0f, inset + paint.textSize * CAP, paint)
        }
    }

    /** Only some letters reach below the line, as in "All day". */
    private fun foot(text: String) = if (text.any { it in "gjpqyQ," }) DESCENT else FOOT

    /** From the top of a title to the line its letters stand on. */
    fun rise(size: Float) = text(size) * ASCENT

    /** The same for a time. */
    fun figureRise(size: Float) = text(size) * CAP

    /** What a figure has below that line, as the text beside it has its own. */
    fun drop(text: String, size: Float) = text(size) * foot(text)

    private companion object {
        // Literata's own proportions, as parts of its size.
        const val ASCENT = .86f
        const val DESCENT = .27f
        const val LEADING = 1.16f
        const val CAP = .74f
        const val FOOT = .05f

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
