package za.ridge

import org.json.JSONObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import za.ridge.WidgetSnapshot.Part

class WidgetSnapshotTest {
    private val minute = 60_000L

    private fun frames(vararg at: Long) =
        at.joinToString(",", """{"frames":[""", "]}") { """{"at":$it,"label":"$it"}""" }

    private val snapshot = WidgetSnapshot.parse(
        """{"v":1,"paints":[[4281030032,1,2,3,4,5]],
            "day":${frames(100 * minute, 200 * minute, 300 * minute)},
            "sky":${frames(100 * minute, 250 * minute)}}""",
    )

    private fun on(at: Long, part: Part = Part.DAY) = snapshot.frame(part, at)?.optLong("label")

    @Test
    fun aFrameLastsUntilTheNextOneStarts() {
        assertEquals(100 * minute, on(100 * minute))
        assertEquals(100 * minute, on(200 * minute - 1))
        assertEquals(200 * minute, on(200 * minute))
        assertEquals(300 * minute, on(9_000 * minute))
        assertNull(on(200 * minute, Part.WORK))
    }

    @Test
    fun aClockThatWasSetBackShowsNoWrongDay() {
        assertEquals(100 * minute, on(97 * minute))
        assertNull(on(40 * minute))
        // It comes right again by itself.
        assertEquals(100 * minute, snapshot.nextChange(listOf(Part.DAY), 40 * minute))
    }

    @Test
    fun wakesForTheFirstChangeOfTheWidgetsThatArePlaced() {
        assertEquals(200 * minute, snapshot.nextChange(listOf(Part.DAY, Part.SKY), 150 * minute))
        assertEquals(250 * minute, snapshot.nextChange(listOf(Part.DAY, Part.SKY), 200 * minute))
        assertEquals(300 * minute, snapshot.nextChange(listOf(Part.DAY, Part.SKY), 250 * minute))
        assertNull(snapshot.nextChange(listOf(Part.DAY, Part.SKY), 300 * minute))
        assertNull(snapshot.nextChange(emptyList(), 0))
    }

    @Test
    fun anUnreadableFileIsAnEmptySnapshot() {
        val whole = """{"v":1,"day":${frames(0)}}"""
        for (document in listOf(null, "", "{", "[]", whole.dropLast(3), whole.replace("\"v\":1", "\"v\":2"))) {
            val empty = WidgetSnapshot.parse(document)
            for (part in Part.entries) assertNull(empty.frame(part, minute))
            assertNull(empty.nextChange(Part.entries, 0))
            assertNull(empty.paint(0))
        }
    }

    @Test
    fun coloursKeepTheirSign() {
        // Dart counts colours without a sign, Android with one.
        assertArrayEquals(intArrayOf(0xFF2B5590.toInt(), 1, 2, 3, 4, 5), snapshot.paint(0))
        assertNull(snapshot.paint(1))
    }

    @Test
    fun rowsOfEveryKindKnowWhenTheyAre() {
        val day = 24 * 60
        // Tuesday 20 October 2026, 23:30 on campus.
        val late = java.time.Instant.parse("2026-10-20T21:30:00Z").toEpochMilli()
        assertEquals(10 * 60 + 20, WidgetTimes.at("10:20", null, late))
        assertEquals(day + 9 * 60, WidgetTimes.at("09:00", "Wed", late))
        assertEquals(6 * day, WidgetTimes.at("All day", "Mon", late))
        // Today has no weekday, so the same one is a week away.
        assertEquals(7 * day, WidgetTimes.at("00:00", "Tue", late))

        fun due(row: String) = WidgetTimes.due(JSONObject(row), late)
        assertEquals(day - 1, due("""{"figure":"23:59","unit":"today"}"""))
        assertEquals(2 * day + 12, due("""{"figure":"00:12","unit":"Thursday","day":"Thu"}"""))
        assertEquals(2 * day + 17 * 60, due("""{"figure":"2","unit":"days","when":"Thursday, 17:00"}"""))
        assertEquals(4 * day, due("""{"figure":"3","unit":"days","when":"Friday"}"""))
        assertEquals(day, due("""{"figure":"Today"}"""))
    }
}
