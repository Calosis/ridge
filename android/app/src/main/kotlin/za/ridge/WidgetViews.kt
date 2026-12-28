package za.ridge

import android.app.PendingIntent
import android.content.Context
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import kotlin.math.max
import kotlin.math.min
import org.json.JSONObject
import za.ridge.WidgetSnapshot.Part

/**
 * Lays out one widget for one size. Every widget is one sheet of paper: a
 * picture from edge to edge, one thing that leads, and as much of the rest as
 * has room to breathe.
 *
 * Sizes are in dp and grow with the text size of the phone, so a line that has
 * no room is left out and never cut in half.
 */
internal class WidgetViews(
    private val context: Context,
    private val snapshot: WidgetSnapshot,
    private val now: Long,
    private val open: (String) -> PendingIntent?,
) {
    private val painter = WidgetPainter(context)
    private val zoom = painter.zoom

    private val events by lazy { snapshot.part(Part.DAY)?.optJSONArray("events").objects() }
    private val items by lazy { snapshot.part(Part.WORK)?.optJSONArray("items").objects() }
    private val trips by lazy { snapshot.part(Part.JAMMIE)?.optJSONArray("trips").objects() }

    /** "day" or "night": what it looks like outside, whatever the theme is. */
    private val light by lazy { snapshot.frame(Part.SKY, now)?.let { it.text("light") ?: it.text("scene") } }

    /** The text sizes for a small widget, the student's own first. */
    private val rulers =
        if (zoom > WidgetSmall.MOST) listOf(painter, WidgetPainter(context, WidgetSmall.MOST)) else listOf(painter)

    private val meta = painter.line(META)
    private val rowHeight = painter.line(ROW) + LINE + meta + 2 * AROUND
    private val headingHeight = meta + 10

    fun build(kind: HomeWidget, width: Float, height: Float): RemoteViews = when (kind) {
        HomeWidget.TODAY -> today(width, height)
        HomeWidget.UP_NEXT -> upNext(width, height)
        HomeWidget.COURSEWORK -> coursework(width, height)
        HomeWidget.JAMMIE -> jammie(width, height)
    }

    /** One or two cells wide: there everything stands below each other. */
    private fun narrow(width: Float) = width < 214

    /** There the list stands beside the thing that leads. */
    private fun wide(width: Float) = width >= WIDE * zoom

    /** The room for words, which is half as much in a wide widget. */
    private fun inner(width: Float) = if (wide(width)) (width - 2 * EDGE - 28) / 2 else width - 2 * EDGE

    /** One row of the home screen. */
    private fun low(height: Float) = height < 116

    // Up next

    private fun upNext(width: Float, height: Float): RemoteViews {
        val frame = snapshot.frame(Part.DAY, now)
        val head = frame?.let { events.getOrNull(it.optInt("head", -1)) }
            ?: return say(frame, LINK_DAY, width, height, sky(words = false))
        val from = listOf(head.optString("from"))
        val label = frame.optString("label")
        val on = label == NOW
        val picture = hall(people = on)
        val tap: RemoteViews.() -> Unit = { tap(head) }
        val small = { tight: Boolean ->
            small(
                WidgetSmall.lesson(head, frame, tight), from.first(), picture, width, height,
                rows = if (tight) emptyList() else dayRows(frame, more = false), link = LINK_DAY, act = tap,
            )
        }
        if (narrow(width)) return small(WidgetSmall.tight(height))

        val place = head.text("place") ?: head.text("detail")
        val notes = if (frame.warns) frame.notes() else emptyList()
        val labels = listOfNotNull(label, frame.text("day"))
        val next = frame.optJSONArray("then").ints().firstNotNullOfOrNull(events::getOrNull)
        if (low(height)) {
            val lead = { room: Float ->
                leads(
                    from, if (frame.warns && label == "Next") listOf(null) else labels, titles(head),
                    notes.ifEmpty { places(place) + null }, room, big = 26f, sizes = listOf(18f, 16f), lines = 1,
                )
            }
            return strip(lead, next?.let { eventRow(it, label = "Then") }, picture, width, height, LINK_DAY, tap) ?: small(true)
        }

        val inner = inner(width)
        val rows = dayRows(frame, more = true)
        val until = head.text("to")?.let { "until $it" }
        val then = listOfNotNull(next?.let { "Then ${it.optString("from")}, ${it.short()}" })
            .ifEmpty { listOfNotNull("Nothing more today".takeIf { frame.text("calm") != null }) } + null
        val leads = titles(head).asSequence().flatMap { title ->
            // The code is said once: in the title, or beside the kind of class.
            val kind = head.text("detail")?.removePrefix("$title · ")?.takeIf { it != title && it != place }
            val details = places(place).flatMap { listOf(joined(it, kind), it) }.ifEmpty { listOf(kind) }
            then.asSequence().flatMap { after ->
                fun with(units: List<String?>, top: String?) = leads(
                    from, units, listOf(title), details, inner, big = 31f, sizes = listOf(20f, 18f, 16f), lines = 3,
                    tops = listOf(top), afters = listOf(after), sun = on && top == label, act = tap,
                )
                // An old timetable says so before anything about the class.
                if (notes.isEmpty()) with(listOf(until), label) + with(labels, null) else {
                    notes.asSequence().flatMap { with(labels, it) }
                }
            }
        } + leads(from, labels, titles(head), notes.takeLast(1), inner, big = 31f, sizes = listOf(18f, 16f), lines = 2, act = tap)
        return page(
            picture, leads, rows, width, height, LINK_DAY,
            note = frame.text("done")?.takeIf { height >= 300 && rows.any { row -> !row.heading } },
        ) ?: small(false)
    }

    /** The whole name, or else the code of the course. */
    private fun titles(event: JSONObject) = listOf(event.optString("title"), event.short()).distinct()

    private fun JSONObject.short() = text("short") ?: optString("title")

    // Coursework

    private fun coursework(width: Float, height: Float): RemoteViews {
        val frame = snapshot.frame(Part.WORK, now)
        val rows = frame?.optJSONArray("rows").objects().filter { items.getOrNull(it.optInt("item")) != null }
        if (frame == null || rows.isEmpty()) {
            return say(frame, LINK_WORK, width, height, desk(work = false))
        }
        val first = rows.first()
        val item = items[first.optInt("item")]
        val figure = first.optString("figure")
        val picture = desk(work = true)
        val spoken = first.text("speak")
        val tap: RemoteViews.() -> Unit = { tap(item, spoken) }
        val small = { tight: Boolean ->
            small(
                WidgetSmall.work(first, item, frame, tight), figure, picture, width, height,
                rows = if (tight) emptyList() else rows.drop(1).map { workRow(it) }, link = LINK_WORK, act = tap,
            )
        }
        if (narrow(width)) return small(WidgetSmall.tight(height))

        // What is overdue is something else than what is next, so it comes last.
        val late = frame.late()?.let { "And $it" }
        val notes = frame.notes().filter { frame.late()?.let(it::contains) != true }
        val units = listOfNotNull(first.text("unit"), first.text("day")).ifEmpty { listOf(null) }
        val course = item.text("course")
        val on = first.text("when")
        val details = listOfNotNull(joined(on, course), on, course).distinct()
        val title = listOf(item.optString("title"))
        if (low(height)) {
            val lead = { room: Float ->
                leads(
                    listOf(figure), units, title, if (frame.warns) notes.map { joined(course, it)!! } + notes else details + null,
                    room, big = 26f, sizes = listOf(17f, 15.5f), lines = 2,
                )
            }
            val after = rows.getOrNull(1)?.let { workRow(it) }
            return strip(lead, after, picture, width, height, LINK_WORK, tap) ?: small(true)
        }

        val inner = inner(width)
        // A list that is old says so above the rest. Otherwise that can wait.
        val top = if (frame.warns) notes else emptyList()
        val tall = height >= 236
        val leads = leads(
            listOf(figure), units, title, details, inner, big = 31f, sizes = listOf(20f, 18f, 16f), lines = 3,
            tops = top.ifEmpty { listOf(null) }, afters = if (tall) listOf(null) else listOf(late, null).distinct(), act = tap,
        ) + if (top.isEmpty()) emptySequence() else leads(
            // Beside the course where a line of its own has no room.
            listOf(figure), units, title, top.map { joined(course, it) } + top, inner,
            big = 31f, sizes = listOf(20f, 18f, 16f), lines = 3, act = tap,
        )
        return page(
            picture, leads, rows.drop(1).map { workRow(it) }, width, height, LINK_WORK,
            note = if (tall) late ?: notes.firstOrNull()?.takeIf { top.isEmpty() && height >= 300 } else null,
        ) ?: small(false)
    }

    private fun joined(vararg parts: String?) = parts.filterNotNull().joinToString(" · ").ifEmpty { null }

    /**
     * A later deadline. In Today, where other things stand between them, it is
     * [due] and not only on a day.
     */
    private fun workRow(row: JSONObject, due: Boolean = false): Row {
        val item = items[row.optInt("item")]
        val course = item.text("course")
        val on = row.text("when") ?: row.text("unit")?.takeIf { ':' in row.optString("figure") }
        val day = if (due) {
            // "Due Thursday, 17:00", "Due tomorrow".
            "Due " + (on ?: "today").replace("Today", "today").replace("Tomorrow", "tomorrow")
        } else {
            on?.replaceFirstChar(Char::uppercase)
        }
        return Row(
            count(row), listOf(item.optString("title")), listOfNotNull(joined(day, course), day, course.takeIf { !due }),
            WidgetTimes.due(row, now),
        ) { tap(item, row.text("speak")) }
    }

    /** "2 days" in one piece, for a column of times. */
    private fun count(row: JSONObject): String {
        val figure = row.optString("figure")
        return if (figure.toIntOrNull() == null) figure else listOfNotNull(figure, row.text("unit")).joinToString(" ")
    }

    // Jammie

    private fun jammie(width: Float, height: Float): RemoteViews {
        val frame = snapshot.frame(Part.JAMMIE, now)
        val part = snapshot.part(Part.JAMMIE)
        val link = part?.text("link") ?: LINK_JAMMIE
        val next = departures(frame)
        if (frame == null || next.isEmpty()) return say(frame, link, width, height, road(bus = false))

        val trip = next.first()
        val stop = part?.text("stop")
        val label = frame.text("label")
        val notes = frame.notes()
        // The road is empty once the last one of the day has gone.
        val picture = road(bus = label == null)
        val tap: RemoteViews.() -> Unit = { tap(trip, speak(trip, label, stop, notes.firstOrNull())) }
        val small = { tight: Boolean ->
            small(
                WidgetSmall.bus(trip, frame, tight), trip.optString("at"), picture, width, height,
                rows = if (tight) emptyList() else next.drop(1).map { busRow(it) }, link = link, act = tap,
            )
        }
        if (narrow(width)) return small(WidgetSmall.tight(height))

        val units = if (label == null) listOf(null) else listOfNotNull(label, frame.text("day"))
        val route = "Route ${trip.optString("route")}"
        val place = trip.destination()
        val details = if (place.startsWith("Route")) notes else notes.map { "$route · $it" } + notes
        if (low(height)) {
            val lead = { room: Float ->
                leads(
                    listOf(trip.optString("at")), units, listOf(place), details, room,
                    big = 26f, sizes = listOf(18f, 16f), lines = 1,
                )
            }
            val after = next.getOrNull(1)?.let { busRow(it) }
            return strip(lead, after, picture, width, height, link, tap) ?: small(true)
        }

        val inner = inner(width)
        val after = next.drop(1).take(2).joinToString(" and ") { it.optString("at") }
        val leads = leads(
            listOf(trip.optString("at")), units, listOf(place), details, inner,
            big = 31f, sizes = listOf(21f, 18f), lines = 1,
            tops = listOfNotNull(frame.text("why"), stop?.let { "From $it" }).take(1).ifEmpty { listOf(null) } + null,
            afters = listOf("Then $after".takeIf { after.isNotEmpty() }, null).distinct(),
            act = tap,
        )
        return page(
            picture, leads, next.drop(1).map { busRow(it) }, width, height, link,
        ) ?: small(false)
    }

    private fun departures(frame: JSONObject?): List<JSONObject> {
        val first = frame?.optInt("trip", -1) ?: -1
        return if (first < 0) emptyList() else trips.drop(first).take(frame!!.optInt("count", 1))
    }

    private fun speak(trip: JSONObject, label: String?, stop: String?, note: String? = null) = listOfNotNull(
        "Jammie route ${trip.optString("route")}",
        trip.optString("to"),
        "listed for ${trip.optString("at")}",
        label,
        stop?.let { "from $it" },
        note,
    ).joinToString(", ")

    private fun busRow(trip: JSONObject): Row {
        val route = "Route ${trip.optString("route")}"
        return Row(
            trip.optString("at"), listOf(trip.destination()),
            listOfNotNull(trip.text("via")?.let { "$route, $it" }, route).filter { it != trip.destination() },
        ) { tap(trip, speak(trip, null, null)) }
    }

    /** Among classes and deadlines the row says itself that it is a bus. */
    private fun jammieRow(trip: JSONObject, frame: JSONObject): Row {
        val label = frame.text("label")
        val route = "Route ${trip.optString("route")}"
        val notes = frame.notes()
        return Row(
            trip.optString("at"),
            listOf(if (trip.optString("to").startsWith("To ")) "Jammie to ${trip.destination()}" else "Jammie"),
            notes.map { joined(label, route, it)!! } + notes.map { joined(label, it)!! },
            WidgetTimes.at(trip.optString("at"), frame.text("day"), now),
        ) { tap(trip, speak(trip, label, null)) }
    }

    // Today

    private fun today(width: Float, height: Float): RemoteViews {
        val day = snapshot.frame(Part.DAY, now)
        val work = snapshot.frame(Part.WORK, now)
        val bus = snapshot.frame(Part.JAMMIE, now)
        val head = day?.let { events.getOrNull(it.optInt("head", -1)) }
        val due = work?.optJSONArray("rows").objects()
            .filter { items.getOrNull(it.optInt("item")) != null }
            .map { workRow(it, due = true) }
        val buses = departures(bus).map { jammieRow(it, bus!!) }
        val wide = wide(width)
        val inner = inner(width)

        val calm = day?.text("calm")
        val leads: Sequence<Block>
        val classes: List<Row>
        when {
            head == null -> {
                leads = message(day, LINK_DAY, inner, noted = true)
                classes = emptyList()
            }
            // Nothing more is on today, so what comes next is one of the rows.
            calm != null -> {
                leads = sequenceOf(headline(calm, 21f, 1, inner, emptyList(), null) { link(calm, LINK_DAY) })
                val label = day.optString("label")
                classes = listOf(eventRow(head, day.text("day"), label)) +
                    dayRows(day, more = false, label = label)
            }
            else -> {
                val label = day.optString("label")
                val place = head.text("place") ?: head.text("detail")
                leads = leads(
                    listOf(head.optString("from")), listOf(null), titles(head), listOfNotNull(place).ifEmpty { listOf(null) },
                    inner, big = 22f, sizes = listOf(20f, 18f, 16f), lines = 2,
                    tops = listOf(joined(label, head.text("to")?.let { "until $it" })!!.replace(" · ", ", "), label, null), sun = label == NOW,
                ) { tap(head) }
                classes = dayRows(day, more = height > 440 * zoom || wide, label = label.takeIf { day.has("day") && !wide })
            }
        }

        // One thing of each kind first, then more of the day.
        val told = day.age(work)
        val note = told.firstOrNull { painter.sansWidth(it, NOTE) < width - 2 * EDGE - 2 } ?: told.lastOrNull()
        return page(
            sky(words = true), leads, classes, width, height, LINK_TODAY,
            note = note, beside = listOf(due, buses), least = if (height < 236) .20f else .25f,
        ) ?: page(
            null, leads, classes, width, height, LINK_TODAY, note = note, beside = listOf(due, buses),
        ) ?: if (head == null) say(day, LINK_TODAY, width, height, sky(words = false)) else small(
            WidgetSmall.lesson(head, day, WidgetSmall.tight(height)), head.optString("from"), sky(words = false), width, height,
            link = LINK_TODAY,
        ) { tap(head) }
    }

    /** What the foot of Today says about the age of its lists, the longest way first. */
    private fun JSONObject?.age(work: JSONObject?): List<String> {
        val aged = this?.text("note")
        // Said once when everything was checked at the same time.
        val old = work?.text("old")?.takeIf { aged == null || !it.endsWith(aged, ignoreCase = true) }
        fun say(vararg parts: String?) = parts.filterNotNull().joinToString(". ").ifEmpty { null }
        return listOfNotNull(say(aged, old), say(this?.text("least"), old)).distinct()
    }

    // Rows

    /**
     * One line of the list. The first of [titles] and of [details] that has room
     * is shown. Its [figure] is its time or its count, and says how wide the
     * column of them has to be.
     */
    private class Row(
        val figure: String,
        val titles: List<String>,
        val details: List<String>,
        val at: Int = WidgetTimes.LAST,
        val heading: Boolean = false,
        val act: RemoteViews.() -> Unit = {},
    ) {
        /** With the space around it. [measure] says how much that is. */
        var height = 0f
    }

    private fun List<Row>.measure(room: Float, slim: Boolean) = forEach {
        it.height = if (it.heading) headingHeight else if (slim) lines(it, room, true).height() else rowHeight
    }

    private fun List<Row>.height() = sumOf { it.height.toDouble() }.toFloat()

    /** How the words of a row break in the room that they have. */
    private class Lines(val title: String, val size: Float, val titles: Int, val detail: String?, val details: Int)

    /** One line each. A [slim] widget has too little room for that. */
    private fun lines(row: Row, room: Float, slim: Boolean): Lines {
        val detail = row.details.firstOrNull { painter.sansWidth(it, META) < room - 2 }
        for (most in if (slim) 1..3 else 1..1) for (title in row.titles) for (size in listOf(ROW, 14f, 13f)) {
            if (most == 3 && size > 13f) continue
            val lines = painter.sansLines(title, size, room - 2, most, medium = true) ?: continue
            if (lines > 1 || !slim || detail != null) return Lines(title, size, lines, (detail ?: row.details.lastOrNull()).takeIf { lines == 1 }, 1)
            val broken = row.details.firstOrNull { painter.sansLines(it, META, room - 2, 2) != null }
            return Lines(title, size, 1, broken, 2)
        }
        val title = row.titles.last()
        return if (slim) Lines(title, 13f, 2, null, 0) else Lines(title, 14f, 1, detail ?: row.details.lastOrNull(), 1)
    }

    private fun Lines.height() = 2 * AROUND + titles * painter.line(size) + if (detail == null) 0f else LINE + details * meta

    /**
     * Later that day, then an exam to prepare for, then the next day. Classes of
     * another day have its [label] where other things stand between them.
     */
    private fun dayRows(frame: JSONObject, more: Boolean, label: String? = null): List<Row> = buildList {
        val shown = frame.optJSONArray("then").ints().toMutableSet()
        for (index in shown) events.getOrNull(index)?.let { add(eventRow(it, frame.text("day"), label)) }
        if (!more) return@buildList

        frame.optJSONObject("exam")?.let { exam ->
            val index = exam.optInt("event")
            events.getOrNull(index)?.let {
                shown += index
                add(heading(exam.optString("label")))
                add(eventRow(it))
            }
        }
        frame.optJSONObject("later")?.let { later ->
            val next = later.optJSONArray("events").ints().filter { it !in shown }.mapNotNull(events::getOrNull)
            if (next.isNotEmpty()) add(heading(later.optString("label")))
            for (event in next) add(eventRow(event))
        }
    }

    private fun heading(text: String) = Row("", listOf(text), emptyList(), heading = true)

    private fun eventRow(event: JSONObject, weekday: String? = null, label: String? = null): Row {
        val place = event.text("place") ?: event.text("detail")
        return Row(
            event.optString("from"),
            // The whole name if it has room, or else the code of the course.
            titles(event),
            (listOf(joined(label, place)) + places(place).flatMap { listOf(joined(label, it), it) } + label).filterNotNull().distinct(),
            WidgetTimes.at(event.optString("from"), weekday, now),
        ) { tap(event, listOfNotNull(label, event.text("speak") ?: event.optString("title")).joinToString(": ")) }
    }

    private fun build(row: Row, column: Float, width: Float, slim: Boolean): RemoteViews {
        if (row.heading) {
            return views(R.layout.widget_heading).apply {
                setTextViewText(R.id.widget_item, row.titles.first())
                pad(R.id.widget_item, 0f, 9f, 0f, 1f)
            }
        }
        val lines = lines(row, width - column, slim)
        return views(R.layout.widget_row).apply {
            val inset = painter.text(lines.size) * SANS_RISE - painter.figureRise(TIME)
            setImageViewBitmap(R.id.item_time, painter.figure(row.figure, TIME, column - 6, column, max(0f, inset)))
            pad(R.id.widget_item, 0f, AROUND, 0f, AROUND)
            setTextViewTextSize(R.id.item_title, TypedValue.COMPLEX_UNIT_SP, lines.size)
            setTextViewText(R.id.item_title, lines.title)
            setInt(R.id.item_title, "setMaxLines", lines.titles)
            optional(R.id.item_detail, lines.detail)
            setInt(R.id.item_detail, "setMaxLines", max(1, lines.details))
            row.act(this)
        }
    }

    // The thing that leads

    private class Block(
        val height: Float,
        val column: Float? = null,
        /** It says what comes after it, so no list may stand below. */
        val alone: Boolean = false,
        val view: () -> RemoteViews,
    )

    /**
     * Every way to say one thing, the best first: a figure in a column of its
     * own, and beside it what that is.
     */
    private fun leads(
        figures: List<String>,
        units: List<String?>,
        titles: List<String>,
        details: List<String?>,
        width: Float,
        big: Float,
        sizes: List<Float>,
        lines: Int,
        tops: List<String?> = listOf(null),
        afters: List<String?> = listOf(null),
        sun: Boolean = false,
        act: RemoteViews.() -> Unit = {},
    ): Sequence<Block> = sequence {
        // One line, a little smaller, is calmer than two.
        val shapes = sizes.take(if (lines > 1) 2 else 3).map { it to 1 } + (2..lines).flatMap { most -> sizes.map { it to most } }
        for (figure in figures) for (after in afters) for (top in tops) {
            for (title in titles) for ((size, most) in shapes) for (broken in 1..2) for (unit in units) {
                for (detail in details.ifEmpty { listOf(null) }) {
                    lead(figure, unit, title, detail, broken, width, big, size, most, top, after, sun, act)?.let { yield(it) }
                }
            }
        }
    }

    private fun lead(
        figure: String,
        unit: String?,
        title: String,
        detail: String?,
        /** In how many lines the [detail] has to be. */
        broken: Int,
        width: Float,
        big: Float,
        size: Float,
        lines: Int,
        top: String?,
        after: String?,
        sun: Boolean,
        act: RemoteViews.() -> Unit,
    ): Block? {
        val aside = unit?.let { painter.sansWidth(it, META) + 1 } ?: 0f
        val column = max(painter.figureWidth(figure, big), aside) + 16
        val room = width - column
        val long = painter.titleLines(title, size, room, lines) ?: return null
        val more = detail?.let { painter.sansLines(it, META, room - 1, 2) ?: return null } ?: 0
        if (max(1, more) != broken || after != null && painter.sansWidth(after, META) > room - 3) return null
        if (top != null && painter.sansWidth(top, META, medium = true) > width - 18) return null

        val rise = painter.rise(size) - painter.figureRise(big)
        val first = max(0f, rise) + painter.figureHeight(figure, big) + if (unit == null) 0f else meta + NEAR
        val second = max(0f, -rise) + painter.titleHeight(size, long) +
            (if (detail == null) 0f else more * meta + NEAR) + if (after == null) 0f else meta + NEAR
        val above = if (top == null) 0f else meta + 10
        return Block(above + max(first, second), column, alone = after != null) {
            views(R.layout.widget_lead).apply {
                show(R.id.item_top, top != null)
                show(R.id.item_sun, sun)
                setTextViewText(R.id.item_label, top.orEmpty())
                setImageViewBitmap(R.id.item_time, painter.figure(figure, big, column = column, inset = max(0f, rise)))
                optional(R.id.item_unit, unit)
                setImageViewBitmap(R.id.item_title, painter.title(title, size, room, long, max(0f, -rise)))
                optional(R.id.item_detail, detail)
                setInt(R.id.item_detail, "setMaxLines", max(1, more))
                optional(R.id.item_after, after)
                act()
            }
        }
    }

    /** The same without a figure: a title over the whole width. */
    private fun headline(
        title: String,
        size: Float,
        lines: Int,
        width: Float,
        details: List<String>,
        after: String?,
        act: RemoteViews.() -> Unit,
    ): Block {
        val lined = (details + listOfNotNull(after)).take(2)
        return Block(painter.titleHeight(size, lines) + lined.size * (meta + NEAR), alone = after != null) {
            views(R.layout.widget_lead).apply {
                show(R.id.item_top, false)
                show(R.id.item_column, false)
                setImageViewBitmap(R.id.item_title, painter.title(title, size, width, lines))
                optional(R.id.item_detail, lined.firstOrNull())
                optional(R.id.item_after, lined.getOrNull(1))
                act()
            }
        }
    }

    // Pages

    /**
     * A widget of two rows and more. The picture gets [least] of the width at
     * least, and what the words leave. Null when not even the shortest of
     * [leads] fits.
     */
    private fun page(
        picture: ((Float, Float) -> RemoteViews)?,
        leads: Sequence<Block>,
        rows: List<Row>,
        width: Float,
        height: Float,
        link: String,
        note: String? = null,
        /** One of each of these comes before a second one of [rows]. */
        beside: List<List<Row>> = emptyList(),
        least: Float = .24f,
    ): RemoteViews? {
        val wide = wide(width)
        val inner = inner(width)
        val lined = note?.let { painter.sansLines(it, NOTE, width - 2 * EDGE, 2) ?: 2 } ?: 0
        val foot = if (note == null) 0f else lined * painter.line(NOTE) + 2
        val low = if (picture == null) 0f else min(width * least, height * .34f)
        val slim = !wide && width < 250 * zoom
        for (list in beside + listOf(rows)) list.measure(inner * .6f, slim)
        val free = height - low - TOP - BOTTOM - foot

        val alone = leads.firstOrNull { it.height <= free } ?: return null
        // The first row is worth a shorter title, and a little of the picture.
        val first = (beside + listOf(rows)).firstNotNullOfOrNull { it.firstOrNull() }?.height ?: 0f
        val given = if (picture == null) 0f else width * .035f
        val led = leads.firstOrNull { !it.alone && it.height + RULED + first <= free + if (wide) 0f else given }
            ?: leads.firstOrNull { !it.alone && it.height <= free } ?: alone

        val main: List<Row>
        val side: List<Row>
        if (wide) {
            val others = beside.filter { it.isNotEmpty() }
            // One list stands beside the lead, two of them share the page.
            main = if (others.isEmpty()) emptyList() else fitting(rows, free - led.height - RULED)
            side = if (others.isEmpty()) fitting(rows, free) else {
                val each = fitting(others.map { it.first() }, free)
                (each + fitting(others.flatMap { it.drop(1) }.sortedBy { it.at }, free - each.height())).sortedBy { it.at }
            }
        } else {
            val room = (free - led.height - RULED).let { if (it < first && it + given >= first) first else it }
            val one = fitting(beside.mapNotNull { it.firstOrNull() }, room)
            val more = fitting(rows, room - one.height())
            val left = room - (one + more).height()
            val second = if (more.size == rows.size) fitting(beside.flatMap { it.drop(1) }.sortedBy { it.at }, left) else emptyList()
            main = inTime(more, one + second)
            side = emptyList()
        }

        val lead = if (main.isEmpty() && side.isEmpty()) alone else led
        val columns = (main + side).filter { !it.heading }.map { painter.figureWidth(it.figure, TIME) + 14 }
        val column = max(lead.column ?: 0f, columns.maxOrNull() ?: 0f).coerceAtMost(inner * .42f)
        val body = lead.height + if (main.isEmpty()) 0f else RULED + main.height()
        val tall = max(body, side.height())
        val rest = height - TOP - BOTTOM - foot - tall
        // First some air for the words, then the picture has what is left of it.
        val most = if (main.isEmpty() && !wide) 1.75f else 2.1f
        val high = if (picture == null) 0f else min(max(min(rest, width / 2.75f), rest - 24), width / most)
        val air = max(0f, rest - high)
        val open = main.isNotEmpty()

        return views(R.layout.widget_page).apply {
            sheet(picture != null)
            picture(picture, width, high)
            removeAllViews(R.id.widget_lead)
            addView(R.id.widget_lead, lead.view())
            show(R.id.widget_rule, open)
            pad(R.id.widget_rule, 0f, 13 + air * .2f, 0f, 5 + air * .15f)
            rows(R.id.widget_rest, main, column, inner, slim)
            show(R.id.widget_side, side.isNotEmpty())
            rows(R.id.widget_side, side, columns.maxOrNull() ?: 0f, inner)
            // The space around the last row is a part of the edge.
            val last = if (open || side.isNotEmpty()) BOTTOM - AROUND else BOTTOM
            val top = TOP + air * if (open) .25f else .5f
            pad(R.id.widget_columns, EDGE, top, EDGE, if (note == null) last + air * if (open) .4f else .5f else last - 4)
            optional(R.id.widget_note, note)
            pad(R.id.widget_note, EDGE, 2f, EDGE, 14 + air * .4f)
            setOnClickPendingIntent(android.R.id.background, open(link))
        }
    }

    /** The first rows that fit. A heading is never the last of them. */
    private fun fitting(rows: List<Row>, room: Float): List<Row> {
        var left = room
        return rows.takeWhile { row -> left -= row.height; left >= 0 }.dropLastWhile { it.heading }
    }

    /** The day and the [rest] in the order of time, then what has a heading. */
    private fun inTime(day: List<Row>, rest: List<Row>): List<Row> {
        if (rest.isEmpty()) return day
        val plain = day.takeWhile { !it.heading }
        return (plain + rest).sortedBy { it.at } + day.drop(plain.size)
    }

    private fun RemoteViews.rows(id: Int, rows: List<Row>, column: Float, width: Float, slim: Boolean = false) {
        show(id, rows.isNotEmpty())
        removeAllViews(id)
        for (row in rows) addView(id, build(row, column, width, slim))
    }

    /** One row of the home screen. Null when large text leaves no room for it. */
    private fun strip(
        lead: (Float) -> Sequence<Block>,
        after: Row?,
        picture: (Float, Float) -> RemoteViews,
        width: Float,
        height: Float,
        link: String,
        act: RemoteViews.() -> Unit,
    ): RemoteViews? {
        val two = width >= 480 * zoom && after != null
        // The picture goes first when the words need its place.
        for (part in if (width >= 300) listOf(1.5f, 1.1f, 0f) else listOf(0f)) {
            val wide = if (two && part > 0) height * 1.7f else height * part
            val room = width - EDGE - if (part > 0) wide + 14 else EDGE
            val inner = if (two) (room - 28) / 2 else room
            val block = lead(inner).firstOrNull { it.height <= height - 20 } ?: continue
            return views(R.layout.widget_strip).apply {
                sheet(part > 0)
                removeAllViews(R.id.widget_lead)
                addView(R.id.widget_lead, block.view().apply(act))
                pad(R.id.widget_columns, EDGE, 0f, if (part > 0) 14f else EDGE, 0f)
                show(R.id.widget_side, two)
                removeAllViews(R.id.widget_side)
                if (two) addView(R.id.widget_side, build(after, painter.figureWidth(after.figure, TIME) + 14, inner, slim = false))
                pad(R.id.picture_width, wide, 0f, 0f, 0f)
                picture(picture.takeIf { part > 0 }, wide, height)
                setOnClickPendingIntent(android.R.id.background, open(link))
            }
        }
        return null
    }

    /** One or two cells wide, or any size in which larger text needs it all. */
    private fun small(
        tiers: List<List<SmallWords>>,
        figure: String,
        picture: (Float, Float) -> RemoteViews,
        width: Float,
        height: Float,
        rows: List<Row> = emptyList(),
        link: String,
        act: RemoteViews.() -> Unit,
    ): RemoteViews {
        // The rows after it need a height that a second cell does not have.
        val inner = width - 2 * WidgetSmall.SIDE
        val slim = narrow(width)
        val plain = rows.takeWhile { !it.heading }.take(3)
        val column = min(inner * .46f, plain.maxOfOrNull { painter.figureWidth(it.figure, TIME) + 10 } ?: 0f)
        plain.measure(inner - column, slim)
        var left = height - 190 * zoom - RULED
        val lined = plain.takeWhile { left -= it.height; left >= 0 }.ifEmpty {
            // Without its details one of them has room earlier.
            val bare = plain.take(1).map { Row(it.figure, it.titles, emptyList(), act = it.act) }
            bare.measure(inner - column, slim)
            bare.filter { it.height <= height - 190 * zoom - RULED }
        }
        val listed = if (lined.isEmpty()) 0f else RULED + lined.height()
        val card = WidgetSmall.card(tiers, figure, rulers, width, height - listed, WidgetPainter(context, 1f))
        val brush = card.ruler as WidgetPainter
        val words = card.words
        val pictured = card.picture > 0
        val first = words.first ?: figure
        val gap = if (WidgetSmall.tight(height)) WidgetSmall.TIGHT else WidgetSmall.GAP
        fun RemoteViews.say(id: Int, text: String?, size: Float, lines: Int) {
            optional(id, text)
            setInt(id, "setMaxLines", max(1, lines))
            setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_DIP, brush.text(size))
        }
        val body = views(R.layout.widget_small).apply {
            show(R.id.item_line, true)
            setImageViewBitmap(R.id.item_time, brush.figure(first, card.figure, inner))
            // The unit stands on the same line as the digits.
            val drop = if (words.unit == null || card.below) 0f else brush.text(13f) * SANS_DROP - brush.drop(first, card.figure)
            pad(R.id.item_time, 0f, 0f, 0f, max(0f, drop))
            say(R.id.item_unit, words.unit.takeIf { !card.below }, 13f, 1)
            say(R.id.item_label, words.unit.takeIf { card.below }, 13f, 1)
            show(R.id.item_title, words.title != null)
            if (words.title != null) {
                setImageViewBitmap(R.id.item_title, brush.title(words.title, card.title, inner, card.titleLines, gap))
            }
            say(R.id.item_detail, words.note, 13f, card.noteLines)
            act()
        }
        val used = card.pad * 2 + listed + listOfNotNull(
            brush.figureHeight(first, card.figure),
            if (card.below) brush.line(13f) + WidgetSmall.NEAR else null,
            words.title?.let { brush.titleHeight(card.title, card.titleLines) + gap },
            words.note?.let { card.noteLines * brush.line(13f) + WidgetSmall.NEAR },
        ).sum()
        val high = if (pictured) min(height - used, width * if (slim) .66f else .45f) else 0f
        val air = max(0f, height - used - high)
        return views(R.layout.widget_page).apply {
            sheet(pictured)
            picture(picture.takeIf { pictured }, width, high)
            setInt(android.R.id.background, "setGravity", CENTRE)
            removeAllViews(R.id.widget_lead)
            addView(R.id.widget_lead, body)
            show(R.id.widget_rule, lined.isNotEmpty())
            pad(R.id.widget_rule, 0f, 13f, 0f, 5f)
            rows(R.id.widget_rest, lined, column, inner, slim)
            show(R.id.widget_side, false)
            val side = WidgetSmall.SIDE
            val spread = if (pictured) air / 2 else 0f
            pad(R.id.widget_columns, side, card.pad + spread, side, card.pad + spread - if (lined.isEmpty()) 0f else AROUND)
            optional(R.id.widget_note, null)
            setOnClickPendingIntent(android.R.id.background, open(link))
        }
    }

    // Nothing to list

    /** Why there is nothing, and what to do about it. */
    private fun say(
        frame: JSONObject?,
        link: String,
        width: Float,
        height: Float,
        picture: (Float, Float) -> RemoteViews,
    ): RemoteViews {
        if (!narrow(width) && !low(height)) {
            page(picture, message(frame, link, width - 2 * EDGE), emptyList(), width, height, link)?.let { return it }
        }
        val said = Said(frame)
        // Beside the picture where one row is long enough for both.
        val beside = low(height) && width >= 300 * zoom
        val wide = if (beside) height * 1.45f else 0f
        val fit = WidgetSmall.message(
            said.titles, said.details + listOfNotNull(said.brief), said.notes.lastOrNull(), rulers, width - wide, height,
        )
        val brush = fit.ruler as WidgetPainter
        val inner = width - wide - 2 * WidgetSmall.SIDE
        val body = views(R.layout.widget_small).apply {
            show(R.id.item_line, false)
            show(R.id.item_label, false)
            setImageViewBitmap(R.id.item_title, brush.title(fit.title, fit.size, inner, fit.titleLines))
            optional(R.id.item_detail, fit.detail)
            setInt(R.id.item_detail, "setMaxLines", max(1, fit.detailLines))
            setTextViewTextSize(R.id.item_detail, TypedValue.COMPLEX_UNIT_DIP, brush.text(13f))
            link(said.spoken, said.link ?: link)
        }
        if (beside) {
            return views(R.layout.widget_strip).apply {
                sheet(true)
                removeAllViews(R.id.widget_lead)
                addView(R.id.widget_lead, body)
                pad(R.id.widget_columns, WidgetSmall.SIDE, 0f, WidgetSmall.SIDE, 0f)
                show(R.id.widget_side, false)
                pad(R.id.picture_width, wide, 0f, 0f, 0f)
                picture(picture, wide, height)
                setOnClickPendingIntent(android.R.id.background, open(link))
            }
        }
        val pictured = fit.picture > 0
        val high = if (pictured) min(fit.picture + fit.spare, width * .66f) else 0f
        val air = if (pictured) max(0f, fit.picture + fit.spare - high) / 2 else 0f
        return views(R.layout.widget_page).apply {
            sheet(pictured)
            picture(picture.takeIf { pictured }, width, high)
            setInt(android.R.id.background, "setGravity", CENTRE)
            removeAllViews(R.id.widget_lead)
            addView(R.id.widget_lead, body)
            for (id in listOf(R.id.widget_rule, R.id.widget_rest, R.id.widget_side, R.id.widget_note)) show(id, false)
            val pad = if (WidgetSmall.tight(height)) 6f else 14f
            pad(R.id.widget_columns, WidgetSmall.SIDE, pad + air, WidgetSmall.SIDE, pad + air)
            setOnClickPendingIntent(android.R.id.background, open(link))
        }
    }

    /** What Ridge says when a list is empty. */
    private inner class Said(frame: JSONObject?, noted: Boolean = false) {
        private val message = frame?.optJSONObject("say")
        private val title = message?.optString("title") ?: context.getString(R.string.widget_empty)
        private val about = message?.optString("detail") ?: context.getString(R.string.widget_empty_about)
        val notes = if (frame != null && frame.warns && !noted) frame.notes() else emptyList()
        val titles = listOfNotNull(title, message?.text("short"))
        val details = listOf(if (notes.isEmpty()) about else "$about ${notes.first()}.")
        val brief = message?.text("brief")?.let { listOfNotNull(it, notes.lastOrNull()).joinToString(". ") }
        val link = message?.text("link")
        val spoken = "$title. ${details.first()}"
    }

    private fun message(frame: JSONObject?, link: String, width: Float, noted: Boolean = false): Sequence<Block> = sequence {
        val said = Said(frame, noted)
        val act: RemoteViews.() -> Unit = { link(said.spoken, said.link ?: link) }
        for (detail in said.details + listOfNotNull(said.brief)) for (title in said.titles) for (size in listOf(21f, 18f, 16f)) {
            val lines = painter.titleLines(title, size, width, 2) ?: continue
            val more = painter.sansLines(detail, META, width, 4) ?: continue
            yield(
                Block(painter.titleHeight(size, lines) + NEAR + more * meta) {
                    views(R.layout.widget_lead).apply {
                        show(R.id.item_top, false)
                        show(R.id.item_column, false)
                        setImageViewBitmap(R.id.item_title, painter.title(title, size, width, lines))
                        optional(R.id.item_detail, detail)
                        setInt(R.id.item_detail, "setMaxLines", more)
                        optional(R.id.item_after, null)
                        act()
                    }
                },
            )
        }
    }

    // Pictures

    private fun RemoteViews.picture(picture: ((Float, Float) -> RemoteViews)?, width: Float, height: Float) {
        val shown = picture != null && height > 0
        show(R.id.widget_picture, shown)
        removeAllViews(R.id.widget_picture)
        if (shown) addView(R.id.widget_picture, picture(width, height))
    }

    private fun road(bus: Boolean) = { width: Float, height: Float ->
        scene(
            WidgetScenes.road(light, width, height), WidgetScenes.bus(light).takeIf { bus },
            WidgetScenes.over(width, height, bus = true),
        )
    }

    private fun desk(work: Boolean) = { width: Float, height: Float ->
        scene(
            WidgetScenes.desk(light, width, height), WidgetScenes.work(light).takeIf { work },
            WidgetScenes.over(width, height, bus = false),
        )
    }

    private fun hall(people: Boolean) = { width: Float, height: Float ->
        scene(
            WidgetScenes.hall(light, width, height), WidgetScenes.people(light).takeIf { people },
            WidgetScenes.over(width, height, bus = false),
        )
    }

    private fun scene(picture: Int, over: Int?, sides: WidgetScenes.Sides) = views(R.layout.widget_scene).apply {
        setImageViewResource(R.id.scene_picture, picture)
        show(R.id.scene_over, over != null)
        if (over != null) setImageViewResource(R.id.scene_over, over)
        // Space on one side moves the middle of the picture to the other one.
        pad(R.id.scene_picture, 0f, 0f, sides.moved, 0f)
        pad(R.id.scene_over, sides.start, 0f, sides.end, 0f)
    }

    private fun sky(words: Boolean) = { width: Float, height: Float ->
        val frame = snapshot.frame(Part.SKY, now)
        val scene = frame?.optString("scene")
        views(R.layout.widget_sky).apply {
            setImageViewResource(R.id.sky_picture, WidgetScenes.sky(scene, width / height))
            // Dark ink on the bright skies. By night those are dark as well.
            val bright = scene == "day" || scene == "golden" || scene == "dawn"
            val title = frame?.text("weekday") ?: "Ridge"
            val size = listOf(28f, 25f, 22f, 19f).firstOrNull {
                painter.titleHeight(it, 1) + meta < height * .56f
            } ?: 17f
            // It must not come down to the mountain.
            val top = if (height > 100) 16f else 12f
            val date = frame?.text("date")?.takeIf { top + painter.titleHeight(size, 1) + rulers.last().line(META) < height * .74f }
            show(R.id.sky_text, words)
            if (words) {
                val picture = painter.title(title, size, width - 2 * EDGE)
                for ((view, on) in listOf(R.id.sky_day_bright to bright, R.id.sky_day_dark to !bright)) {
                    show(view, on)
                    setImageViewBitmap(view, picture)
                }
                optional(R.id.sky_date_bright, date.takeIf { bright })
                optional(R.id.sky_date_dark, date.takeIf { !bright })
                for (view in listOf(R.id.sky_date_bright, R.id.sky_date_dark)) {
                    setTextViewTextSize(view, TypedValue.COMPLEX_UNIT_DIP, rulers.last().text(13f))
                }
                setContentDescription(R.id.sky_text, listOfNotNull(title, frame?.text("date")).joinToString(", "))
                pad(R.id.sky_text, EDGE, top, EDGE, 0f)
            }
        }
    }

    // Shared

    private fun views(layout: Int) = RemoteViews(context.packageName, layout)

    private fun RemoteViews.sheet(pictured: Boolean) {
        // A launcher may put this on top of what it already shows, so nothing
        // may be left as it was.
        setInt(
            android.R.id.background,
            "setBackgroundResource",
            if (pictured) R.drawable.widget_sheet_picture else R.drawable.widget_sheet,
        )
        setInt(android.R.id.background, "setGravity", CENTRE)
    }

    private fun RemoteViews.show(id: Int, on: Boolean) = setViewVisibility(id, if (on) View.VISIBLE else View.GONE)

    private fun RemoteViews.optional(id: Int, text: String?) {
        show(id, text != null)
        setTextViewText(id, text.orEmpty())
    }

    private fun RemoteViews.pad(id: Int, start: Float, top: Float, end: Float, bottom: Float) {
        val density = context.resources.displayMetrics.density
        fun px(dp: Float) = (dp * density).toInt()
        setViewPadding(id, px(start), px(top), px(end), px(bottom))
    }

    private fun RemoteViews.tap(item: JSONObject, speak: String? = item.text("speak")) =
        link(speak ?: item.optString("title"), item.text("link") ?: snapshot.part(Part.JAMMIE)?.text("link") ?: LINK_TODAY)

    private fun RemoteViews.link(spoken: String, link: String) {
        setContentDescription(R.id.widget_item, spoken)
        setOnClickPendingIntent(R.id.widget_item, open(link))
    }

    private companion object {
        /** From the edge of the paper to the words, at the sides, above and below. */
        const val EDGE = 20f
        const val TOP = 15f
        const val BOTTOM = 17f

        /** Around every row, and from the line above them to the first. */
        const val AROUND = 7f
        const val RULED = 19f

        /** Between two lines that belong together. */
        const val LINE = 3f
        const val NEAR = 4f

        /** Two columns from here on. */
        const val WIDE = 560

        // Text sizes: a title and a time in a row, details, and the small print.
        const val ROW = 15f
        const val TIME = 15.5f
        const val META = 13f
        const val NOTE = 12f

        /** Where the phone's own letters stand in their line. */
        const val SANS_RISE = .927f
        const val SANS_DROP = .244f

        /** What the file calls a class that is on. */
        const val NOW = "Now"

        const val CENTRE = android.view.Gravity.CENTER_VERTICAL or android.view.Gravity.START

        const val LINK_TODAY = "ridge://open/today"
        const val LINK_DAY = "ridge://open/schedule"
        const val LINK_WORK = "ridge://open/amathuba"
        const val LINK_JAMMIE = "ridge://open/jammie"
    }
}
