package za.ridge

import kotlin.math.max
import kotlin.math.min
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
 * One way to fill a small card. [cut] allows the title to end in an ellipsis.
 * [plain] leaves the badge out, because the words name the route.
 */
internal data class SmallWords(
    val unit: String?,
    val heading: String?,
    val title: String?,
    val note: String?,
    val cut: Boolean = false,
    val plain: Boolean = false,
)

/**
 * The smallest widgets, one or two cells wide, where large text has room for a
 * few words. They say less rather than cutting words off. There is nothing from
 * Android in this file: it is tested on the JVM.
 */
internal object WidgetSmall {
    /** How far text grows here when it does not fit at the student's own size. */
    const val MOST = 1.3f

    class Card(
        val words: SmallWords,
        val ruler: TextRuler,
        val figure: Float,
        /** The unit has a line of its own below the figure. */
        val below: Boolean,
        val text: Float,
        val headingLines: Int,
        val titleLines: Int,
        val noteLines: Int,
        val side: Float,
        val pad: Float,
    )

    class Message(
        val ruler: TextRuler,
        val title: String,
        val size: Float,
        val titleLines: Int,
        val detail: String?,
        val detailLines: Int,
        /** Height that is left over. */
        val spare: Float,
    )

    /** One row of the home screen. */
    fun tight(height: Float) = height < 92

    /**
     * The first of [tiers] with words that fit, at the first of [rulers] where
     * they do. Within a tier smaller text is better than fewer words.
     */
    fun card(
        tiers: List<List<SmallWords>>,
        figure: String,
        badge: String?,
        rulers: List<TextRuler>,
        width: Float,
        height: Float,
    ): Card {
        for (tier in tiers) for (ruler in rulers) for (words in tier) {
            fit(words, figure, badge, ruler, width, height)?.let { return it }
        }
        // Lower than a launcher makes a row. Something has to be cut.
        val words = tiers.last().last()
        val side = if (tight(height)) 16f else 14f
        return Card(words, rulers.last(), 18f, false, 14f, 1, 1, 1, side, 4f)
    }

    private fun fit(
        words: SmallWords,
        figure: String,
        badge: String?,
        ruler: TextRuler,
        width: Float,
        height: Float,
    ): Card? {
        val tight = tight(height)
        val side = if (tight) 16f else 14f
        val pad = if (tight) 4f else 13f
        val inner = width - 2 * side
        val marked = badge != null && !words.plain
        val mark = if (marked) max(28f, ruler.figureWidth(badge.orEmpty(), 14f) + 14) + 9 else 0f
        val sizes = if (tight) {
            // "Today" needs room for its y, so it may be smaller than a time.
            listOfNotNull(21f to 15f, 18f to 14f, (16f to 14f).takeIf { ':' !in figure })
        } else {
            listOf(33f to 15f, 28f to 15f, 23f to 14f)
        }
        for ((big, text) in sizes) {
            if (ruler.figureWidth(figure, big) > inner) continue
            val heading = words.heading?.let { ruler.sansLines(it, text, inner - mark, 2, medium = true) ?: continue } ?: 0
            val note = words.note?.let { ruler.sansLines(it, 12.5f, inner, if (tight) 1 else 2) ?: continue } ?: 0
            val unit = words.unit?.let { ruler.sansWidth(it, 13f, medium = true) } ?: 0f
            if (unit > inner) continue
            val below = unit > 0 && ruler.figureWidth(figure, big) + 10 + unit > inner

            val beside = if (unit > 0 && !below) ruler.line(13f) else 0f
            var room = height - 2 * pad - max(ruler.figureHeight(figure, big), beside)
            if (below) room -= ruler.line(13f) + 2
            if (heading > 0 || marked) room -= max(if (marked) 28f else 0f, heading * ruler.line(text)) + 6
            if (note > 0) room -= note * ruler.line(12.5f) + 2
            if (!tight) room -= 4
            if (room < 0) continue

            val most = (room / ruler.line(text)).toInt().coerceAtMost(3)
            val title = when {
                words.title == null -> 0
                else -> ruler.sansLines(words.title, text, inner, most, medium = true)
                    // A long name of a real thing may end on its second line.
                    ?: if (words.cut && most >= 2) most else continue
            }
            // What is left in one row goes to the edges and the gap in between.
            val left = room - title * ruler.line(text)
            val edge = if (tight) pad + min(4f, left / 3) else pad
            return Card(words, ruler, big, below, text, heading, title, note, side, edge)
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
        val inner = width - 30
        val sizes = if (tight) listOf(17f, 15f) else listOf(21f, 18f, 15f)
        // The age of the list comes before what the list says.
        val tiers = listOf(details, listOfNotNull(least))
        for (tier in tiers) for (ruler in rulers) for (title in titles) for (detail in tier) for (size in sizes) {
            val lines = ruler.titleLines(title, size, inner, 2) ?: continue
            val more = ruler.sansLines(detail, 12.5f, inner, if (tight) 2 else 5) ?: continue
            val spare = height - (if (tight) 12 else 28) - ruler.titleHeight(size, lines) - 4 - more * ruler.line(12.5f)
            if (spare >= 0) return Message(ruler, title, size, lines, detail, more, spare)
        }
        // The title alone, whole if that can be. Whatever warns is said first.
        val ruler = rulers.last()
        val title = least ?: titles.firstOrNull { ruler.titleLines(it, 15f, inner, 2) != null } ?: titles.last()
        return Message(ruler, title, 15f, ruler.titleLines(title, 15f, inner, 2) ?: 2, null, 0, 0f)
    }

    /** In a long row with large text the name stands beside the time instead of below it. */
    private fun beside(units: List<String?>, names: List<String>, notes: List<String?>) = notes.flatMap { note ->
        names.flatMap { name -> units.map { SmallWords(listOfNotNull(it, name).joinToString(" · "), null, null, note) } }
    }

    /** Titles are real ones, courses are codes. */
    fun work(row: JSONObject, item: JSONObject, frame: JSONObject, tight: Boolean): List<List<SmallWords>> {
        val units = listOfNotNull(row.text("unit"), row.text("day")).ifEmpty { listOf(null) }
        val title = item.optString("title")
        val course = item.text("course")
        val on = row.text("when")
        val notes = frame.notes()
        val details = buildList {
            if (on != null) {
                for (note in notes) add("$on. $note")
                if (!frame.warns) add(on)
            }
            addAll(notes)
            if (!frame.warns) add(null)
        }
        val headings = if (tight) listOf(null) else listOf(course, null).distinct()
        val whole = headings.flatMap { heading ->
            details.flatMap { detail -> units.map { SmallWords(it, heading, title, detail) } }
        }
        val cut = whole.map { it.copy(cut = true) }
        // The code of the course is short, and it is whole. A task of the
        // student has none.
        val name = course ?: "Task due"
        val code = details.flatMap { detail -> units.map { SmallWords(it, null, name, detail) } }
            .takeIf { tight }.orEmpty()
        val aside = if (tight) beside(units, listOf(title, name), details) else emptyList()
        return listOf(
            whole,
            // An old list has no line to spare for the second half of a title.
            if (frame.warns) code + aside + cut else cut,
            code + aside,
            if (frame.warns) units.map { SmallWords(it, null, null, notes.last()) } else listOf(cut.last()),
        )
    }

    fun bus(next: List<JSONObject>, frame: JSONObject, stop: String?, tight: Boolean): List<List<SmallWords>> {
        val trip = next.first()
        // "Tomorrow" or a weekday. Without it the time would be a wrong one.
        val label = frame.text("label")
        val days = if (label == null) listOf(null) else listOfNotNull(label, frame.text("day"))
        val route = "Route ${trip.optString("route")}"
        val place = trip.destination()
        val notes = frame.notes()
        if (tight) {
            val units = if (label == null) listOf(route, null) else days
            return listOf(
                notes.flatMap { note -> units.map { SmallWords(it, null, place, note) } } +
                    notes.flatMap { note -> days.map { SmallWords(it, null, route, note) } },
                beside(days, listOf(place, route), notes),
                days.map { SmallWords(it, null, null, notes.last()) },
            )
        }
        val after = next.drop(1).take(2).joinToString(" and ") { it.optString("at") }
        val details = notes.takeIf { after.isNotEmpty() }.orEmpty().map { "Then $after. $it" } + notes
        val from = stop?.let { "From $it" }
        return listOf(
            listOf(from, null).distinct().flatMap { foot ->
                details.flatMap { detail -> days.map { SmallWords(it, place, foot, detail) } }
            },
            // A wide badge, such as 10/17, leaves the destination too little.
            details.flatMap { detail -> days.map { SmallWords(it, route, place, detail, plain = true) } },
            days.map { SmallWords(it, null, null, notes.last()) },
        )
    }

    /** The current or next class, where its card with the rail does not fit. */
    fun lesson(event: JSONObject, frame: JSONObject, tight: Boolean): List<List<SmallWords>> {
        val label = frame.optString("label")
        val name = event.optString("title")
        val code = event.text("short") ?: name
        val place = event.text("place") ?: event.text("detail")
        // "Next" goes without saying. "Tomorrow" does not.
        val units = if (label == "Next") listOf(label, null) else listOfNotNull(label, frame.text("day"))
        val notes = if (frame.warns) frame.notes() else listOf(null)
        val names = if (tight) listOf(code) else listOf(name, code).distinct()
        fun all(places: List<String?>) = places.flatMap { where ->
            names.flatMap { what ->
                notes.flatMap { note ->
                    units.map { unit ->
                        when {
                            !tight -> SmallWords(unit, what, where, note)
                            else -> SmallWords(unit, null, what, note ?: where)
                        }
                    }
                }
            }
        }
        val beside = if (tight && !frame.warns && label == "Next" && place != null) {
            listOf(SmallWords(code, null, place, null), SmallWords(code, null, place, null, cut = true))
        } else {
            emptyList()
        }
        val full = all(listOf(place))
        // The student's own entries have no code to fall back on.
        val own = if (!tight && code == name) {
            notes.flatMap { note -> units.map { SmallWords(it, null, name, note ?: place, cut = true) } }
        } else {
            emptyList()
        }
        return listOf(
            full + beside,
            if (tight) beside(units.map { it.takeIf { label != "Next" } }.distinct(), names, notes.map { it ?: place }) else emptyList(),
            full.map { it.copy(cut = true) } + own,
            all(listOf(null)),
            all(listOf(null)).map { it.copy(cut = true) },
            units.map { SmallWords(it, null, null, frame.text("least") ?: code) },
        )
    }
}
