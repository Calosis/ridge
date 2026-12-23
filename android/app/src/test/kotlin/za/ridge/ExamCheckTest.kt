package za.ridge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ExamCheckTest {
    private val day = 24 * 60 * 60 * 1000L
    private val duty = ExamDuty("midYear-2027", "midYear", 2027, from = 100 * day, until = 130 * day)

    private fun page(notice: String, chosen: String = "2027 Mid-year exams") =
        """<html><form><select name="p" id="ctl00_ddlAcadPeriod" disabled="disabled">
            <option value="a">2026 Year-end exams</option>
            <option selected="selected" value="b">$chosen</option></select>
            <span id="ctl00_lblNotice1" class="n">$notice</span>
            <span id="ctl00_lblNotice2"></span></form></html>"""

    @Test
    fun itAsksOnceADayAndOnlyWhileATimetableIsExpected() {
        fun due(now: Long, asked: Long = 0, told: String = "") =
            ExamCheck.isDue(duty, told, asked, now)

        assertFalse(ExamCheck.isDue(null, "", 0, 110 * day))
        assertFalse(due(100 * day - 1))
        assertTrue(due(100 * day))
        assertFalse(due(130 * day))
        assertFalse(due(110 * day, asked = 109 * day + 1))
        assertTrue(due(110 * day, asked = 109 * day))
        // The clock was wrong when it last asked.
        assertTrue(due(110 * day, asked = 300 * day))
        assertFalse(due(110 * day, told = "midYear-2027"))
        assertTrue(due(110 * day, told = "yearEnd-2026"))
    }

    @Test
    fun itKnowsWhenATimetableIsOut() {
        for ((notice, out) in listOf(
            "The timetable has been published." to true,
            "The final timetable has now been published." to true,
            "The first provisional timetable has now been published." to true,
            "The <b>final</b> timetable for <span>June 2027</span> is now&nbsp;available." to true,
            "The Examinations Office has published the final timetable." to true,
            "The final timetable will be published by 25 April 2027." to false,
            "Do not travel until the final timetable has been released on 30 April 2027." to false,
            "Once the final timetable has been published, nothing changes." to false,
            "The provisional timetable has not been published." to false,
            "" to false,
        )) {
            assertEquals(notice, out, ExamCheck.isOut(page(notice), duty))
        }
    }

    @Test
    fun anotherSeasonOrAnotherPageIsNoNews() {
        val out = "The final timetable has now been published."
        assertFalse(ExamCheck.isOut(page(out, "2026 Mid-year exams"), duty))
        assertFalse(ExamCheck.isOut(page(out, "2027 Year-end exams"), duty))
        assertFalse(ExamCheck.isOut(page("The final year-end timetable has been published. $out"), duty))
        assertFalse(ExamCheck.isOut("<html>Sign in</html>", duty))
        assertFalse(ExamCheck.isOut("", duty))
    }
}
