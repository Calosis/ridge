package za.ridge

import kotlin.math.max
import org.json.JSONObject

/** How much room text takes, in dp. WidgetPainter in Ridge, plain sums in the tests. */
internal interface TextRuler {
    fun line(size: Float): Float
    /** Taller for "Today" than for a time: the y reaches below the line. */
    fun figureHeight(text: String, size: Float): Float
    fun figureWidth(text: String, size: Float): Float
    fun sansWidth(text: String, size: Float, medium: Boolean = false): Float

    /** Null when the whole of [text] does not fit on [most] lines. */
    fun sansLines(text: String, size: Float, width: Float, most: Int, medium: Boolean = false): Int?
    fun titleHeight(size: Float, lines: Int = 1): Float
    fun titleLines(text: String, size: Float, width: Float, most: Int): Int?
}

/** All that a widget says about how good its list is, the longest way first. */
internal fun JSONObject.notes() = listOfNotNull(text("note"), text("brief"), text("least")).distinct()

/** The list is old or incomplete. That is never left out and never cut. */
internal val JSONObject.warns get() = optBoolean("warn")

/**
 * One way to fill a small widget. The [unit] stands beside the figure, or the
 * [first] line says both in letters of one size. [cut] allows the title to end
 * in an ellipsis.
 */
internal data class SmallWords(
    val unit: String?,
    val title: String?,
    val note: String?,
    val cut: Boolean = false,
    val first: String? = null,
)

/**
 * The smallest widgets, one or two cells wide, where large text has room for a
 * few words. They say less rather than cutting words off, and the picture gives
 * way before the words do. There is nothing from Android in this file: it is
 * tested on the JVM.
 */
internal object WidgetSmall {
    /** How far text grows here when it does not fit at the student's own size. */
    const val MOST = 1.3f

    /** From the edge of the paper to the words. */
    const val SIDE = 16f

    /** Between the figure and what it is, and between that and its details. */
    const val GAP = 9f
    const val TIGHT = 8f
    const val NEAR = 4f

    class Card(
        val words: SmallWords,
        val ruler: TextRuler,
        val figure: Float,
        /** The unit has a line of its own below the figure. */
        val below: Boolean,
        val title: Float,
        val titleLines: Int,
        val noteLines: Int,
        /** Above and below the words. */
        val pad: Float,
        /** How high the picture is, or 0 when there is none. */
        val picture: Float,
    )

    class Message(
        val ruler: TextRuler,
        val title: String,
        val size: Float,
        val titleLines: Int,
        val detail: String?,
        val detailLines: Int,
        val picture: Float,
        /** Height that is left over. */
        val spare: Float,
    )

    /** One row of the home screen. */
    fun tight(height: Float) = height < 92

    /** How high a picture may be, the best first. The last one is none. */
    private fun pictures(width: Float, height: Float) = when {
        tight(height) -> listOf(0f)
        width > 230 -> listOf(.32f, .28f, .24f, .2f).map { it * width } + 0f
        else -> listOf(.52f, .46f, .40f, .35f).map { it * width } + 0f
    }

    /**
     * The first of [tiers] with words that fit, at the first of [rulers] where
     * they do. Within a tier smaller text is better than fewer words. [normal]
     * is the ruler without large text.
     */
    fun card(
        tiers: List<List<SmallWords>>,
        figure: String,
        rulers: List<TextRuler>,
        width: Float,
        height: Float,
        normal: TextRuler? = null,
    ): Card {
        val pictures = pictures(width, height)
        fun find(tier: List<SmallWords>, ruler: TextRuler): Card? {
            // One line of details reads better than one and a word.
            for (pictured in listOf(true, false)) for (most in 1..2) for (words in tier) for (picture in pictures) {
                if (picture > 0 != pictured) continue
                fit(words, figure, ruler, width, height, picture, most)?.let { return it }
            }
            return null
        }
        for (tier in tiers.dropLast(1)) for (ruler in rulers) find(tier, ruler)?.let { return it }
        // The last words do not even say what it is, so before those the text may
        // be of the size that it has for everybody else.
        if (normal != null) for (tier in tiers.dropLast(1)) find(tier, normal)?.let { return it }
        for (ruler in rulers) find(tiers.last(), ruler)?.let { return it }
        // Lower than a launcher makes a row. Something has to be cut.
        return Card(tiers.last().last(), rulers.last(), 18f, false, 14f, 1, 1, 4f, 0f)
    }

    private fun fit(
        words: SmallWords,
        time: String,
        ruler: TextRuler,
        width: Float,
        height: Float,
        picture: Float,
        most: Int,
    ): Card? {
        val tight = tight(height)
        if (tight && most > 1) return null
        val pad = if (tight) 8f else 14f
        val inner = width - 2 * SIDE
        val sizes = if (tight) {
            listOf(25f to 16f, 22f to 15.5f, 20f to 15f, 18f to 15f, 17f to 14.5f, 16f to 14f)
        } else {
            listOf(31f to 17f, 28f to 17f, 25f to 16f, 22f to 15f)
        }
        val figure = words.first ?: time
        for ((big, text) in sizes) {
            if (ruler.figureWidth(figure, big) > inner) continue
            val note = words.note?.let { ruler.sansLines(it, 13f, inner, most) ?: continue } ?: 0
            val unit = words.unit?.let { ruler.sansWidth(it, 13f, medium = true) } ?: 0f
            if (unit > inner) continue
            val below = unit > 0 && ruler.figureWidth(figure, big) + 9 + unit > inner

            val lead = max(ruler.figureHeight(figure, big), if (unit > 0 && !below) ruler.line(13f) else 0f)
            var room = height - 2 * pad - picture
            room -= lead
            if (below) room -= ruler.line(13f) + NEAR
            if (note > 0) room -= note * ruler.line(13f) + NEAR
            if (room < 0) continue

            val gap = if (tight) TIGHT else GAP
            val title = if (words.title == null) 0 else {
                val high = (1..3).lastOrNull { ruler.titleHeight(text, it) + gap <= room } ?: continue
                ruler.titleLines(words.title, text, inner, if (tight) 1 else high)
                    // A long name of a real thing may end on its second line.
                    ?: if (words.cut && high >= 2 && ruler.titleLines(words.title, text, inner, 99) != null) 2 else continue
            }
            return Card(words, ruler, big, below, text, title, note, pad, picture)
        }
        return null
    }

    /** What to say when there is nothing to list. The same rules. */
    fun message(
        titles: List<String>,
        details: List<String>,
        least: String?,
        rulers: List<TextRuler>,
        width: Float,
        height: Float,
    ): Message {
        val tight = tight(height)
        val inner = width - 2 * SIDE
        val sizes = if (tight) listOf(17f, 15f) else listOf(20f, 18f, 16f)
        // The age of the list comes before what the list says.
        val tiers = listOf(details, listOfNotNull(least))
        val pictures = pictures(width, height)
        for (tier in tiers) for (ruler in rulers) for (pictured in listOf(true, false)) {
            for (title in titles) for (detail in tier) for (size in sizes) for (picture in pictures) {
                if (picture > 0 != pictured) continue
                val lines = ruler.titleLines(title, size, inner, 2) ?: continue
                val more = ruler.sansLines(detail, 13f, inner, if (tight) 2 else 5) ?: continue
                val spare = height - picture - (if (tight) 14 else 28) - ruler.titleHeight(size, lines) -
                    NEAR - more * ruler.line(13f)
                if (spare >= 0) return Message(ruler, title, size, lines, detail, more, picture, spare)
            }
        }
        // The title alone, whole if that can be. Whatever warns is said first.
        val ruler = rulers.last()
        val title = least ?: titles.firstOrNull { ruler.titleLines(it, 15f, inner, 2) != null } ?: titles.last()
        return Message(ruler, title, 15f, ruler.titleLines(title, 15f, inner, 2) ?: 2, null, 0, 0f, 0f)
    }

    /** In a long row with large text the name stands beside the time instead of below it. */
    private fun beside(units: List<String?>, names: List<String>, notes: List<String?>) = notes.flatMap { note ->
        names.flatMap { name -> units.map { SmallWords(listOfNotNull(it, name).joinToString(" · "), null, note) } }
    }

    /** Titles are real ones, courses are codes. */
    fun work(row: JSONObject, item: JSONObject, frame: JSONObject, tight: Boolean): List<List<SmallWords>> {
        val units = listOfNotNull(row.text("unit"), row.text("day")).ifEmpty { listOf(null) }
        val title = item.optString("title")
        val course = item.text("course")
        val on = row.text("when")
        val late = frame.late()
        val notes = frame.notes()
        fun line(vararg parts: String?) = parts.filterNotNull().joinToString(" · ").ifEmpty { null }
        // The code of the course is short, and it is whole. A task of the
        // student has none.
        val name = course ?: "Task due"
        if (tight) {
            // "23:59 today", and below it what that is.
            val firsts = units.map { listOfNotNull(row.optString("figure"), it).joinToString(" ") }
            fun all(title: String, notes: List<String?>, cut: Boolean = false) =
                notes.flatMap { note -> firsts.map { SmallWords(null, title, note, cut, first = it) } }
            if (!frame.warns) return listOf(all(title, listOf(null)), all(name, listOf(null)), all(name, listOf(null)))
            return listOf(
                all(title, notes) + all(name, notes),
                beside(units, listOf(title, name), notes),
                firsts.map { SmallWords(null, null, notes.last(), first = it) },
            )
        }
        val details = when {
            frame.warns -> notes.map { line(on, it) } + notes
            // What is overdue is not this one, so it comes after it.
            late != null -> listOf(if (on == null) "And $late" else "$on, and $late", on ?: course, null)
            else -> listOf(line(on, course), on ?: course, null)
        }.distinct()
        val whole = details.flatMap { detail -> units.map { SmallWords(it, title, detail) } }
        val code = details.flatMap { detail -> units.map { SmallWords(it, name, detail) } }
        val cut = whole.map { it.copy(cut = true) }
        return listOf(
            whole,
            cut,
            // An old list has no line to spare for the second half of a title.
            if (frame.warns) units.map { SmallWords(it, name, notes.last()) } else code,
            if (frame.warns) units.map { SmallWords(it, null, notes.last()) } else listOf(cut.last()),
        )
    }

    fun bus(trip: JSONObject, frame: JSONObject, tight: Boolean): List<List<SmallWords>> {
        // "Tomorrow" or a weekday. Without it the time would be a wrong one.
        val label = frame.text("label")
        val days = if (label == null) listOf(null) else listOfNotNull(label, frame.text("day"))
        val number = trip.optString("route")
        val route = "Route $number"
        val place = trip.destination()
        val there = trip.optString("to").startsWith("To ")
        val notes = frame.notes()
        if (tight) {
            // "10:20 · 9A", and below it where to. That those are the times of a
            // timetable is said to a screen reader, and on the page behind it.
            val time = trip.optString("at")
            val firsts = when {
                label != null -> days.map { "$time ${it!!.day()}" }
                there -> listOf("$time · $number", time)
                else -> listOf(time)
            }
            fun all(notes: List<String?>) = notes.flatMap { note -> firsts.map { SmallWords(null, place, note, first = it) } }
            if (!frame.warns) return listOf(all(listOf(null)), all(listOf(null)))
            return listOf(
                all(notes),
                beside(days, if (there) listOf("$number to $place", place) else listOf(place), notes),
                firsts.takeLast(1).map { SmallWords(null, null, notes.last(), first = it) },
            )
        }
        val details = if (there) notes.map { "$route · ${it.replace(' ', '\u00A0')}" } + route.takeIf { !frame.warns }.let(::listOfNotNull) else notes
        return listOf(
            details.flatMap { detail -> days.map { SmallWords(it, place, detail) } },
            notes.flatMap { note -> days.map { SmallWords(it, place, note) } },
            days.map { SmallWords(it, null, notes.last()) },
        )
    }

    /** The current or next class. Its [frame] says which of the two it is. */
    fun lesson(event: JSONObject, frame: JSONObject, tight: Boolean): List<List<SmallWords>> {
        val label = frame.optString("label")
        val name = event.optString("title")
        val code = event.text("short") ?: name
        val place = event.text("place") ?: event.text("detail")
        // "Next" goes without saying. "Tomorrow" does not.
        val today = label == "Next" || label == "Now"
        val units = if (label == "Next") listOf(label, null) else listOfNotNull(label, frame.text("day"))
        val notes = if (frame.warns) frame.notes() else listOf(null)
        if (tight) {
            // "10:00 CSC2002S", and below it where. On another day "09:00
            // tomorrow", and below it what.
            val time = event.optString("from")
            val firsts = if (today) listOf("$time\u2002$code") else units.map { "$time ${it!!.day()}" }
            val seconds = if (today) places(place).ifEmpty { listOf(null) } else listOf(code)
            val least = SmallWords(null, if (today) code else null, null, first = if (today) time else firsts.last())
            if (!frame.warns) {
                return listOf(seconds.flatMap { second -> firsts.map { SmallWords(null, second, null, first = it) } }, listOf(least))
            }
            return listOf(
                notes.flatMap { note -> firsts.map { SmallWords(null, code.takeIf { !today }, note, first = it) } },
                beside(units, listOf(code), notes),
                listOf(SmallWords(null, null, notes.last(), first = firsts.last())),
                listOf(SmallWords(null, null, notes.last(), first = least.first)),
            )
        }
        val names = listOf(name, code).distinct()
        fun all(places: List<String?>) = places.flatMap { where ->
            notes.flatMap { note ->
                // "3 days old" is not broken after its first word.
                val line = listOfNotNull(where, note?.replace(' ', '\u00A0')).joinToString(". ").ifEmpty { null }
                names.flatMap { what -> units.map { SmallWords(it, what, line) } }
            }
        }
        val full = all(places(place).ifEmpty { listOf(null) })
        return listOf(
            full,
            full.filter { it.title == name }.map { it.copy(cut = true) },
            all(listOf(null)),
            all(listOf(null)).map { it.copy(cut = true) },
            units.map { SmallWords(it, null, frame.text("least") ?: code) },
        )
    }
}

/** A place, and what is left of it without the floor and then the room. */
internal fun places(place: String?): List<String> {
    val parts = place?.split(", ") ?: return emptyList()
    return parts.indices.map { parts.dropLast(it).joinToString(", ") }
}

/** As it is written after a time: "09:00 tomorrow", "09:00 Wednesday". */
private fun String.day() = if (this == "Tomorrow") "tomorrow" else this

/** "2 overdue", when the list of deadlines says so. */
internal fun JSONObject.late(): String? = text("note")?.substringAfter(", ", "")?.ifEmpty { null }
    ?: text("note")?.takeIf { it.endsWith("overdue") }
