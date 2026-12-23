package za.ridge

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/**
 * The coming days as Ridge last wrote them, in lib/core/home_widgets.
 *
 * Each part is a list of frames. A frame starts at an absolute time and lasts
 * until the next one. Everything in it is ready to be shown, so the only
 * questions here are which frame is on, and when the next one starts. There is
 * nothing from Android in this file: it is tested on the JVM.
 */
class WidgetSnapshot private constructor(private val json: JSONObject?) {
    enum class Part { DAY, WORK, JAMMIE, SKY }

    /** The part of [part] that does not change with time, such as its events. */
    fun part(part: Part): JSONObject? = json?.optJSONObject(part.name.lowercase())

    /** Null when Ridge has not written anything for this time. */
    fun frame(part: Part, now: Long): JSONObject? {
        val frames = frames(part)
        val first = frames.firstOrNull() ?: return null
        // The clock was set back. A little is a correction, a lot means that
        // "tomorrow" would be wrong.
        if (now < first.optLong("at")) return first.takeIf { it.optLong("at") - now < CORRECTION }
        return frames.last { it.optLong("at") <= now }
    }

    /** When the first of [parts] changes, or null when nothing is left. */
    fun nextChange(parts: Collection<Part>, now: Long): Long? =
        parts.flatMap(::frames).map { it.optLong("at") }.filter { it > now }.minOrNull()

    /** Colours as solid, tone and wash for the day, then for the night. */
    fun paint(index: Int): IntArray? {
        val values = json?.optJSONArray("paints")?.optJSONArray(index) ?: return null
        return IntArray(6) { values.optLong(it).toInt() }
    }

    private fun frames(part: Part): List<JSONObject> = part(part)?.optJSONArray("frames").objects()

    companion object {
        private const val VERSION = 1
        private const val CORRECTION = 5 * 60_000L

        /** Anything unreadable is an empty snapshot, which asks to open Ridge. */
        fun parse(document: String?): WidgetSnapshot {
            val json = try {
                document?.let(::JSONObject)?.takeIf { it.optInt("v") == VERSION }
            } catch (_: JSONException) {
                null
            }
            return WidgetSnapshot(json)
        }
    }
}

internal fun JSONArray?.objects(): List<JSONObject> =
    if (this == null) emptyList() else (0 until length()).mapNotNull(::optJSONObject)

internal fun JSONArray?.ints(): List<Int> =
    if (this == null) emptyList() else (0 until length()).map(::optInt)

/** Null when it is missing or empty. */
internal fun JSONObject.text(key: String): String? = optString(key).ifEmpty { null }

/**
 * "Claremont". Every widget shows it like that, because "To Hiddingh Campus"
 * does not fit everywhere. TalkBack says the whole of it.
 */
internal fun JSONObject.destination(): String = optString("to").removePrefix("To ")

/**
 * When things are at UCT, in minutes from the start of today. It puts rows from
 * different lists in the order of time.
 */
internal object WidgetTimes {
    private const val DAY = 24 * 60
    private val weekdays = listOf("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")

    /** After everything that has a time. */
    const val LAST = Int.MAX_VALUE

    /** "10:45" on the next "Wed", or today when there is no weekday. */
    fun at(time: String, weekday: String?, now: Long): Int = days(weekday, now) * DAY + (minute(time) ?: 0)

    /** "23:59" today, "17:00" on "Thu", "Today", or "2" days: "Thursday, 17:00". */
    fun due(row: JSONObject, now: Long): Int {
        val figure = row.optString("figure")
        if (minute(figure) != null) return at(figure, row.text("day"), now)
        // Without an hour it is due by the end of that day.
        val hour = row.text("when")?.takeLast(5)?.let(::minute) ?: DAY
        return (figure.toIntOrNull() ?: 0) * DAY + hour
    }

    private fun minute(text: String): Int? {
        val parts = text.split(":").map { it.toIntOrNull() ?: return null }
        return if (parts.size == 2) parts[0] * 60 + parts[1] else null
    }

    private fun days(weekday: String?, now: Long): Int {
        val wanted = weekdays.indexOf(weekday)
        if (wanted < 0) return 0
        // South Africa is two hours ahead all year. 1 January 1970 was a Thursday.
        val today = Math.floorMod(Math.floorDiv(now + 2 * 3_600_000L, 86_400_000L) + 3, 7L).toInt()
        return Math.floorMod(wanted - today - 1, 7) + 1
    }
}
