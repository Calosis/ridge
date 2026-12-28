package za.ridge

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

    private fun card(tiers: List<List<SmallWords>>, figure: String, rulers: List<TextRuler>, width: Float, height: Float) =
        WidgetSmall.card(tiers, figure, rulers, width, height, Letters(1f))

    private fun bus(to: String, notes: String, label: String? = null): (List<TextRuler>, Float, Float) -> WidgetSmall.Card {
        val trip = JSONObject("""{"at":"10:20","route":"10/17","to":"$to"}""")
        val frame = JSONObject("{$notes}").put("label", label).put("day", label?.let { "Wed" })
        return { rulers, width, height ->
            card(WidgetSmall.bus(trip, frame, WidgetSmall.tight(height)), "10:20", rulers, width, height)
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
            card(WidgetSmall.work(row, item, JSONObject("{$notes}"), WidgetSmall.tight(height)), figure, rulers, width, height)
        }
    }

    private fun lesson(frame: String, place: String = "Leslie Social 2A"): (List<TextRuler>, Float, Float) -> WidgetSmall.Card {
        val event = JSONObject().put("title", "Parallel and concurrent programming").put("short", "CSC2002S")
            .put("place", place).put("from", "10:00")
        return { rulers, width, height ->
            card(WidgetSmall.lesson(event, JSONObject(frame), WidgetSmall.tight(height)), "10:00", rulers, width, height)
        }
    }

    /** All that a card says, from top to bottom. */
    private val WidgetSmall.Card.said get() = listOfNotNull(words.first, words.unit, words.title, words.note).joinToString(" | ").replace('\u00A0', ' ')

    /** Every line but a title that may be cut is whole, and all of them have room. */
    private fun assertWhole(card: WidgetSmall.Card, width: Float, height: Float, time: String = "00:00") {
        val inner = width - 2 * WidgetSmall.SIDE
        val ruler = card.ruler
        val words = card.words
        val figure = words.first ?: time
        val said = "${card.said} in $width $height"
        words.note?.let { assertTrue(said, ruler.sansLines(it, 13f, inner, card.noteLines) != null) }
        words.title?.let {
            if (words.cut) assertTrue(said, card.titleLines >= 2)
            else assertTrue(said, ruler.titleLines(it, card.title, inner, card.titleLines) != null)
        }
        val unit = words.unit?.let { ruler.sansWidth(it, 13f, true) } ?: 0f
        val beside = if (card.below || unit == 0f) 0f else 9 + unit
        assertTrue(said, maxOf(ruler.figureWidth(figure, card.figure) + beside, unit) <= inner)
        val lines = listOfNotNull(
            ruler.figureHeight(figure, card.figure),
            if (card.below) ruler.line(13f) else null,
            words.title?.let { ruler.titleHeight(card.title, card.titleLines) },
            words.note?.let { card.noteLines * ruler.line(13f) },
        ).sum()
        assertTrue("$said: $lines", lines + card.picture + 2 * card.pad <= height)
    }

    @Test
    fun anOldTimetableAlwaysSaysSo() = each { rulers, width, height ->
        for (to in listOf("To Claremont", "To Hiddingh Campus")) for (label in listOf(null, "Tomorrow", "Wednesday")) {
            val card = bus(to, oldTimes, label)(rulers, width, height)
            assertTrue(card.said, "3 days" in card.said)
            assertFalse(card.words.cut)
            if (label != null) assertTrue(card.said, listOf(label, label.lowercase(), "Wed").any { it in card.said })
            assertTrue("${card.said} in $width $height", to.removePrefix("To ") in card.said || "Route 10/17" in card.said)
            assertWhole(card, width, height)
        }
    }

    @Test
    fun anOldListOfDeadlinesAlwaysSaysSo() = each { rulers, width, height ->
        for (title in listOf("Quiz 4: threads and locks", "Second essay on how far the constitution changed the everyday")) {
            for (course in listOf("CSC2002S", null)) {
                val names = listOf(title, course ?: "Task due")
                val card = work(title, old, course)(rulers, width, height)
                assertTrue(card.said, "3 days" in card.said)
                assertTrue(card.said, listOf("tomorrow", "Wed").any { it in card.said })
                assertTrue("${card.said} in $width $height", names.any { it in card.said })
                assertWhole(card, width, height)

                val today = work(title, old, course, figure = "Today")(rulers, width, height)
                assertTrue(today.said, "3 days" in today.said)
                assertTrue("${today.said} in $width $height", names.any { it in today.said })
                assertWhole(today, width, height, "Today")
            }
        }
    }

    @Test
    fun aFreshListLeavesOutLinesBeforeItCutsThem() = each { rulers, width, height ->
        val card = work("Quiz 4: threads and locks", """"note":"Checked 08:12","brief":"Checked 08:12"""")(rulers, width, height)
        assertTrue("${card.said} in $width $height", card.words.title in listOf("Quiz 4: threads and locks", "CSC2002S"))
        assertWhole(card, width, height)

        val ride = bus("To Claremont", times)(rulers, width, height)
        assertEquals("Claremont", ride.words.title)
        assertWhole(ride, width, height)
    }

    @Test
    fun oneRowSaysTheTimeAndWhatItIsForInOneSize() {
        fun row(card: (List<TextRuler>, Float, Float) -> WidgetSmall.Card) = card(rulers(1f), 160f, 72f).words.run {
            assertNull(unit)
            assertNull(note)
            first to title
        }
        val fresh = """"note":"Checked 08:12, 1 overdue""""
        assertEquals("23:59 tomorrow" to "CSC2002S", row(work("Quiz 4: threads and locks", fresh)))
        assertEquals("10:20 · 10/17" to "Claremont", row(bus("To Claremont", times)))
        assertEquals("10:20 tomorrow" to "Claremont", row(bus("To Claremont", times, "Tomorrow")))
        assertEquals("10:00\u2002CSC2002S" to "Leslie Social 2A", row(lesson("""{"label":"Now"}""")))
        assertEquals("10:00 tomorrow" to "CSC2002S", row(lesson("""{"label":"Tomorrow","day":"Wed"}""")))
    }

    @Test
    fun whatIsOverdueIsNotMistakenForWhatIsNext() {
        val card = work("Quiz 4", """"note":"Checked 08:12, 1 overdue","brief":"Checked 08:12"""")(rulers(1f), 170f, 176f)
        assertEquals("And 1 overdue", card.words.note)
    }

    @Test
    fun aClassKeepsItsPlaceAndItsDay() = each { rulers, width, height ->
        val tight = WidgetSmall.tight(height)
        val fresh = lesson("""{"label":"Tomorrow","day":"Wed"}""")(rulers, width, height)
        assertTrue(fresh.said, listOf("Tomorrow", "tomorrow", "Wed").any { it in fresh.said })
        assertTrue(fresh.said, "CSC2002S" in fresh.said || "Parallel" in fresh.said)
        if (!tight) assertEquals("Leslie Social 2A", fresh.words.note)
        assertWhole(fresh, width, height)

        val now = lesson("""{"label":"Now"}""")(rulers, width, height)
        // On the narrowest phones one row has no line that holds the room.
        if (width >= 160) assertTrue("${now.said} in $width $height", "Leslie Social 2A" in now.said)
        assertWhole(now, width, height)

        val aged = lesson("""{"label":"Now","note":"Checked 3 days ago","least":"3 days old","warn":true}""")(rulers, width, height)
        assertTrue(aged.said, "3 days" in aged.said)
        assertWhole(aged, width, height)
    }

    @Test
    fun aLongPlaceLosesItsFloorBeforeItsName() {
        assertEquals(listOf("Leslie Social, Room 4B, second floor", "Leslie Social, Room 4B", "Leslie Social"), places("Leslie Social, Room 4B, second floor"))
        assertEquals(emptyList<String>(), places(null))
        val card = lesson("""{"label":"Next"}""", "Leslie Social, Seminar Room 4B, on the second floor")(rulers(1f), 170f, 176f)
        assertTrue(card.said, "Leslie Social" in card.said)
        assertWhole(card, 170f, 176f)
    }

    @Test
    fun thePictureGivesWayToTheWords() {
        fun picture(zoom: Float) = work("Quiz 4: threads and locks", """"note":"Checked 08:12"""")(rulers(zoom), 170f, 176f).picture
        assertTrue(picture(1f) > 0)
        assertEquals(0f, picture(1.8f))
        assertEquals(0f, bus("To Claremont", times)(rulers(1f), 160f, 72f).picture)
    }

    @Test
    fun thereIsAWholeSentenceWhenThereAreNoTimes() = each { rulers, width, height ->
        val inner = width - 2 * WidgetSmall.SIDE
        val fit = WidgetSmall.message(
            listOf("No current Jammie times", "Jammie times"),
            listOf("UCT’s times from Upper Campus ended on 20 December. Look in Ridge for newer ones.", "Ended 20 Dec"),
            null, rulers, width, height,
        )
        assertTrue(fit.ruler.titleLines(fit.title, fit.size, inner, fit.titleLines) != null)
        assertTrue(fit.detail!!.contains("20 Dec"))
        assertTrue(fit.ruler.sansLines(fit.detail, 13f, inner, fit.detailLines) != null)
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
            assertTrue(card.said, "Second essay" in card.said && listOf("tomorrow", "Wed").any { it in card.said })
            assertTrue(card.words.note!!.contains("3 days"))
            assertWhole(card, 340f, 72f)
        }
        val ride = bus("To Claremont", oldTimes)(large, 340f, 72f)
        assertTrue(ride.said, "Claremont" in ride.said && "3 days" in ride.said)
    }

    @Test
    fun largerTextIsTriedFirst() {
        val rulers = rulers(1.8f)
        val fit = WidgetSmall.message(listOf("Jammie times"), listOf("Ended 20 Dec"), null, rulers, 200f, 200f)
        assertEquals(rulers.first(), fit.ruler)
        assertNull(WidgetSmall.message(listOf("Nothing"), emptyList(), null, rulers, 170f, 176f).detail)
    }
}
