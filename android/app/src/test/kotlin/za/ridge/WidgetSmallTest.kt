package za.ridge

import kotlin.math.ceil
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Letters of one width, a little wider than those of the phone. */
private class Letters(private val zoom: Float) : TextRuler {
    override fun line(size: Float) = size * zoom * 1.18f
    override fun figureHeight(text: String, size: Float) = size * zoom * if ('y' in text) 1.01f else .79f
    override fun figureWidth(text: String, size: Float) = text.length * size * zoom * .5f
    override fun sansWidth(text: String, size: Float, medium: Boolean) = text.length * size * zoom * letter(medium)
    override fun titleHeight(size: Float, lines: Int) = size * zoom * (1.13f + (lines - 1) * 1.16f)
    override fun titleLines(text: String, size: Float, width: Float, most: Int) = lines(text, size * .5f, width, most)
    override fun sansLines(text: String, size: Float, width: Float, most: Int, medium: Boolean) =
        lines(text, size * letter(medium), width, most)

    private fun letter(medium: Boolean) = if (medium) .53f else .46f

    private fun lines(text: String, letter: Float, width: Float, most: Int): Int? {
        val room = (width / (letter * zoom)).toInt()
        var lines = 1
        var used = 0
        for (word in text.split(' ')) {
            if (word.length > room) return null
            if (used > 0 && used + 1 + word.length > room) { lines++; used = 0 }
            used += word.length + if (used > 0) 1 else 0
        }
        return lines.takeIf { it <= most }
    }
}

class WidgetSmallTest {
    private val sizes = listOf(160f to 72f, 170f to 176f, 146f to 84f, 200f to 200f)
    private val zooms = listOf(1f, 1.3f, 1.8f, 2f)

    private fun rulers(zoom: Float) =
        if (zoom > WidgetSmall.MOST) listOf(Letters(zoom), Letters(WidgetSmall.MOST)) else listOf(Letters(zoom))

    private fun each(check: (rulers: List<TextRuler>, width: Float, height: Float) -> Unit) {
        for (zoom in zooms) for ((width, height) in sizes) check(rulers(zoom), width, height)
    }

    private val old = """"note":"Checked 3 days ago, 1 overdue","brief":"Checked 3 days ago","least":"3 days old","warn":true"""
    private val oldTimes =
        """"note":"Timetable times, checked 3 days ago","brief":"Timetable, 3 days old","least":"3 days old","warn":true"""
    private val times = """"note":"Timetable times","least":"Timetable""""

    private fun bus(to: String, notes: String, label: String? = null): (List<TextRuler>, Float, Float) -> WidgetSmall.Card {
        val trips = listOf(JSONObject("""{"at":"10:20","route":"10/17","to":"$to"}"""))
        val frame = JSONObject("{$notes}").put("label", label).put("day", label?.let { "Wed" })
        return { rulers, width, height ->
            val tight = WidgetSmall.tight(height)
            WidgetSmall.card(
                WidgetSmall.bus(trips, frame, "Upper Campus", tight),
                "10:20", if (tight) null else "10/17", rulers, width, height,
            )
        }
    }

    private fun work(
        title: String,
        notes: String,
        course: String? = "CSC2002S",
        figure: String = "23:59",
    ): (List<TextRuler>, Float, Float) -> WidgetSmall.Card {
        val row = JSONObject().put("figure", figure)
        if (':' in figure) row.put("unit", "tomorrow").put("day", "Wed")
        val item = JSONObject().put("title", title).put("course", course)
        return { rulers, width, height ->
            val tiers = WidgetSmall.work(row, item, JSONObject("{$notes}"), WidgetSmall.tight(height))
            WidgetSmall.card(tiers, figure, null, rulers, width, height)
        }
    }

    /** Every line but a title that may be cut is whole, and all of them have room. */
    private fun assertWhole(
        card: WidgetSmall.Card,
        badge: String?,
        width: Float,
        height: Float,
        figure: String = "00:00",
    ) {
        val inner = width - 2 * card.side
        val ruler = card.ruler
        val words = card.words
        val mark = if (badge == null || words.plain) 0f else maxOf(28f, ruler.figureWidth(badge, 14f) + 14) + 9
        words.heading?.let {
            assertEquals(card.headingLines, ruler.sansLines(it, card.text, inner - mark, card.headingLines, true))
        }
        words.note?.let { assertTrue(it, ruler.sansLines(it, 12.5f, inner, card.noteLines) != null) }
        if (!words.cut) words.title?.let { assertTrue(it, ruler.sansLines(it, card.text, inner, card.titleLines, true) != null) }
        if (words.cut) assertTrue(card.titleLines >= 2)
        val beside = if (card.below) 0f else 10 + (words.unit?.let { ruler.sansWidth(it, 13f, true) } ?: -10f)
        assertTrue(ruler.figureWidth(figure, card.figure) + beside <= inner)
        val aside = if (card.below || words.unit == null) 0f else ruler.line(13f)
        val lines = maxOf(ruler.figureHeight(figure, card.figure), aside) + (if (card.below) ruler.line(13f) else 0f) +
            (card.headingLines + card.titleLines) * ruler.line(card.text) + card.noteLines * ruler.line(12.5f)
        assertTrue("$lines in $height", ceil(lines) <= height - 2 * card.pad + 1)
    }

    @Test
    fun anOldTimetableAlwaysSaysSo() = each { rulers, width, height ->
        for (to in listOf("To Claremont", "To Hiddingh Campus")) for (label in listOf(null, "Tomorrow", "Wednesday")) {
            val card = bus(to, oldTimes, label)(rulers, width, height)
            assertTrue(card.words.note, card.words.note!!.contains("3 days"))
            assertFalse(card.words.cut)
            if (label != null) assertTrue(card.words.unit in listOf(label, "Wed"))
            assertTrue("${card.words} $width $height", listOf(card.words.title, card.words.heading).any { it != null })
            assertWhole(card, if (WidgetSmall.tight(height)) null else "10/17", width, height)
        }
    }

    @Test
    fun anOldListOfDeadlinesAlwaysSaysSo() = each { rulers, width, height ->
        for (title in listOf("Quiz 4: threads and locks", "Second essay on how far the constitution changed the everyday")) {
            for (course in listOf("CSC2002S", null)) {
                val card = work(title, old, course)(rulers, width, height)
                assertTrue(card.words.note, card.words.note!!.contains("3 days"))
                assertTrue(card.words.unit in listOf("tomorrow", "Wed"))
                assertTrue(listOf(card.words.title, card.words.heading).any { it != null })
                assertWhole(card, null, width, height)

                val today = work(title, old, course, figure = "Today")(rulers, width, height)
                assertTrue("${today.words}", today.words.note!!.contains("3 days"))
                assertTrue("${today.words}", listOf(today.words.title, today.words.heading).any { it != null })
                assertWhole(today, null, width, height, "Today")
            }
        }
    }

    @Test
    fun aFreshListLeavesOutLinesBeforeItCutsThem() = each { rulers, width, height ->
        val card = work("Quiz 4: threads and locks", """"note":"Checked 08:12","brief":"Checked 08:12"""")(rulers, width, height)
        assertTrue("${card.words} $width $height", card.words.title in listOf("Quiz 4: threads and locks", "CSC2002S"))
        assertWhole(card, null, width, height)

        val ride = bus("To Claremont", times)(rulers, width, height)
        assertTrue("${ride.words} $width $height", ride.words.note!!.contains("Timetable"))
        assertWhole(ride, if (WidgetSmall.tight(height)) null else "10/17", width, height)
    }

    @Test
    fun aClassKeepsItsPlaceAndItsDay() = each { rulers, width, height ->
        val event = JSONObject(
            """{"title":"Parallel and concurrent programming","short":"CSC2002S","place":"Leslie Social 2A","from":"10:00"}""",
        )
        val tight = WidgetSmall.tight(height)
        fun card(frame: String) =
            WidgetSmall.card(WidgetSmall.lesson(event, JSONObject(frame), tight), "10:00", null, rulers, width, height)

        val fresh = card("""{"label":"Tomorrow","day":"Wed"}""")
        assertTrue(fresh.words.unit in listOf("Tomorrow", "Wed"))
        val said = listOf(fresh.words.heading, fresh.words.title, fresh.words.note)
        assertTrue("$said", said.contains("CSC2002S") || said.contains("Parallel and concurrent programming"))
        // On the narrowest phones one row has no line that holds the room.
        if (width >= 160) assertTrue("$said $width $height", said.contains("Leslie Social 2A"))
        assertWhole(fresh, null, width, height)

        val aged = card("""{"label":"Now","note":"Checked 3 days ago","least":"3 days old","warn":true}""")
        assertTrue(aged.words.note!!.contains("3 days"))
        assertWhole(aged, null, width, height)
    }

    @Test
    fun thereIsAWholeSentenceWhenThereAreNoTimes() = each { rulers, width, height ->
        val fit = WidgetSmall.message(
            listOf("No current Jammie times", "Jammie times"),
            listOf("UCT’s times from Upper Campus ended on 20 December. Look in Ridge for newer ones.", "Ended 20 Dec"),
            null, rulers, width, height,
        )
        assertTrue(fit.ruler.titleLines(fit.title, fit.size, width - 30, fit.titleLines) != null)
        assertTrue(fit.detail!!.contains("20 Dec"))
        assertTrue(fit.ruler.sansLines(fit.detail, 12.5f, width - 30, fit.detailLines) != null)
        assertTrue(fit.spare >= 0)

        val empty = WidgetSmall.message(
            listOf("Nothing coming up", "Nothing on"),
            listOf("Your timetable is clear to 1 Nov. Checked 3 days ago.", "Clear to 1 Nov. 3 days old"),
            "3 days old", rulers, width, height,
        )
        assertTrue(listOfNotNull(empty.title, empty.detail).any { it.contains("3 days") })
    }

    @Test
    fun aLongRowKeepsTheNameBesideTheTime() {
        val large = listOf(Letters(1.8f))
        for (course in listOf("CSC2002S", null)) {
            val card = work("Second essay on how far", old, course)(large, 340f, 72f)
            assertEquals(if (course == null) "Wed · Task due" else "Wed · CSC2002S", card.words.unit)
            assertTrue(card.words.note!!.contains("3 days"))
            assertWhole(card, null, 340f, 72f)
        }
        assertEquals("Claremont", bus("To Claremont", oldTimes)(large, 340f, 72f).words.unit)
    }

    @Test
    fun largerTextIsTriedFirst() {
        val rulers = rulers(1.8f)
        val fit = WidgetSmall.message(listOf("Jammie times"), listOf("Ended 20 Dec"), null, rulers, 200f, 200f)
        assertEquals(rulers.first(), fit.ruler)
        assertNull(WidgetSmall.message(listOf("Nothing"), emptyList(), null, rulers, 170f, 176f).detail)
    }
}
