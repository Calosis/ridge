package za.ridge

/** The timetable a student is waiting for. Nothing in it is about the student. */
internal data class ExamDuty(
    /** Names one exam season, so that its timetable is announced once. */
    val season: String,
    /** `ExamCycle` in lib/data/exams/exam_release.dart. */
    val cycle: String,
    val year: Int,
    /** Nothing is asked before or after. */
    val from: Long,
    val until: Long,
)

/**
 * Reads UCT's public exam notice while Ridge is closed, without Android, so
 * that it can be tested on its own. It follows parseExamNotice in
 * lib/data/exams/exam_release.dart, and says less when in doubt.
 */
internal object ExamCheck {
    const val URL = "https://examtimetable.uct.ac.za/"
    private const val DAY = 24 * 60 * 60 * 1000L

    /** Once a day at most, whatever came of it. A clock can be set back. */
    fun isDue(duty: ExamDuty?, told: String, asked: Long, now: Long): Boolean =
        duty != null && duty.season != told && now in duty.from until duty.until &&
            (now - asked >= DAY || asked > now)

    /** Whether the page says that the timetable of [duty] is out. */
    fun isOut(page: String, duty: ExamDuty): Boolean {
        val chosen = selects.findAll(page)
            .firstOrNull { it.groupValues[1].endsWith("ddlAcadPeriod") }
            ?.let { select ->
                options.findAll(select.groupValues[2])
                    .firstOrNull { selected.containsMatchIn(it.groupValues[1]) }
            }
            ?.let { plain(it.groupValues[2]).lowercase() } ?: return false
        if (!chosen.startsWith("${duty.year} ") || cycleOf(chosen) != duty.cycle) return false

        val notices = notices(page)
        val named = cyclesNamed(notices.joinToString(" "))
        // A notice can be left over from the exams before.
        if (named.isNotEmpty() && duty.cycle !in named) return false

        return notices.flatMap { it.split(sentenceEnd) }.any { line ->
            isOut.any { words ->
                val match = words.find(line)
                match != null && !later.containsMatchIn(line.substring(0, match.range.first)) &&
                    // With a day behind it, it is about that day.
                    !dated.containsMatchIn(line.substring(match.range.last + 1))
            }
        }
    }

    private fun cycleOf(chosen: String): String? = when {
        "special" in chosen -> null
        "supp" in chosen -> "supplementary"
        "mid-year" in chosen -> "midYear"
        "year-end" in chosen -> "yearEnd"
        else -> null
    }

    private fun cyclesNamed(text: String): Set<String> = buildSet {
        if (Regex("\\bmid-year\\b", ignore).containsMatchIn(text)) add("midYear")
        if (Regex("\\byear-end\\b", ignore).containsMatchIn(text)) add("yearEnd")
        if (Regex("\\bsupplementary\\b", ignore).containsMatchIn(text)) add("supplementary")
    }

    private fun notices(page: String): List<String> = notice.findAll(page).mapNotNull { start ->
        // Up to the end of this element, which can have others inside.
        val from = start.range.last + 1
        var depth = 1
        val end = spans.findAll(page, from).firstOrNull {
            depth += if (it.value.startsWith("</")) -1 else 1
            depth == 0
        } ?: return@mapNotNull null
        plain(page.substring(from, end.range.first)).ifEmpty { null }
    }.toList()

    private fun plain(html: String): String = html
        .replace(tags, " ")
        .replace(Regex("&nbsp;|&#160;|\u00a0"), " ")
        .replace("&amp;", "&")
        .replace(Regex("\\s+"), " ")
        .trim()

    private val ignore = RegexOption.IGNORE_CASE
    private val selects = Regex("<select\\b[^>]*\\bid=\"([^\"]*)\"[^>]*>([\\s\\S]*?)</select>", ignore)
    private val options = Regex("<option\\b([^>]*)>([^<]*)", ignore)
    private val selected = Regex("\\bselected\\b", ignore)
    private val notice = Regex("<span\\b[^>]*\\bid=\"[^\"]*lblNotice\\d\"[^>]*>", ignore)
    private val spans = Regex("</?span\\b[^>]*>", ignore)
    private val tags = Regex("<[^>]*>")
    private val sentenceEnd = Regex("(?<=[.!?])\\s+(?=[A-Z])")
    private val later = Regex("\\b(?:will|until|once|when|after|before|if|not)\\b", ignore)
    private val dated = Regex("^ (?:by|from|on)\\b", ignore)

    private const val OUT = "(?:is now|has now been|has been|is) (?:now )?(?:published|available|released)"
    private val isOut = listOf(
        Regex("(?:final|provisional) timetable\\b(?: for [^.]{1,80}?)? $OUT", ignore),
        Regex("published the final timetable", ignore),
        Regex("^the timetable $OUT", ignore),
    )
}
