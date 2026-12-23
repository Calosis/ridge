package za.ridge

import android.app.PendingIntent
import android.content.Context
import android.content.res.Configuration
import android.os.Build
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import kotlin.math.max
import kotlin.math.min
import org.json.JSONObject
import za.ridge.WidgetSnapshot.Part

/**
 * Lays out one widget for one size. Sizes are in dp and grow with the text size
 * of the phone, so a line that has no room is left out and never cut in half.
 */
internal class WidgetViews(
    private val context: Context,
    private val snapshot: WidgetSnapshot,
    private val now: Long,
    private val open: (String) -> PendingIntent?,
) {
    private val painter = WidgetPainter(context)
    private val zoom = painter.zoom

    /** The text sizes to try, the student's own first. */
    private var rulers = listOf(painter)
    private val radius = dimen(R.dimen.widget_radius)
    private val innerRadius = dimen(R.dimen.widget_inner_radius)
    private val night = context.resources.configuration.uiMode and
        Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES

    private val events by lazy { snapshot.part(Part.DAY)?.optJSONArray("events").objects() }
    private val items by lazy { snapshot.part(Part.WORK)?.optJSONArray("items").objects() }
    private val trips by lazy { snapshot.part(Part.JAMMIE)?.optJSONArray("trips").objects() }

    private val rowHeight = max(46f, painter.line(15f) + painter.line(12.5f) + 9)
    private val workHeight = max(52f, painter.line(15f) + painter.line(12.5f) + 10)
    private val noteHeight = painter.line(11.5f) + 5
    private val headingHeight = painter.line(13f) + 10

    fun build(kind: HomeWidget, width: Float, height: Float): RemoteViews {
        // One or two cells wide and high: there text stops growing before its
        // words have to be cut. Larger widgets keep the full size.
        small = width < 214 && height < 236
        rulers = if (small && zoom > WidgetSmall.MOST) {
            listOf(painter, WidgetPainter(context, WidgetSmall.MOST))
        } else {
            listOf(painter)
        }
        return draw(kind, width, height)
    }

    private var small = false

    /** One row, or a small widget with large text: words are chosen to fit. */
    private fun spare(width: Float, height: Float) =
        low(height) && width < 214 * zoom || small && zoom > WidgetSmall.MOST

    /** The longest of [texts] that fits on one line, or else the shortest. */
    private fun whole(texts: List<String>, size: Float, width: Float, medium: Boolean = false) =
        texts.firstOrNull { painter.sansWidth(it, size, medium) < width - 2 } ?: texts.lastOrNull()

    private fun draw(kind: HomeWidget, width: Float, height: Float): RemoteViews = when (kind) {
        HomeWidget.TODAY -> today(width, height)
        HomeWidget.UP_NEXT -> upNext(width, height)
        HomeWidget.COURSEWORK -> coursework(width, height)
        HomeWidget.JAMMIE -> jammie(width, height)
    }

    private fun dimen(id: Int) = context.resources.getDimension(id) / context.resources.displayMetrics.density

    /** Too narrow for a card with its rail at the side, as in the app. */
    private fun narrow(width: Float) = width < 268 * zoom

    /** One row of the home screen. */
    private fun low(height: Float) = height < 116 * zoom

    // Up next

    private fun upNext(width: Float, height: Float): RemoteViews {
        val frame = snapshot.frame(Part.DAY, now)
        val head = frame?.let { events.getOrNull(it.optInt("head", -1)) }
            ?: return single(say(frame, "ridge://open/schedule", width, height, radius), LINK_DAY)
        val rest = dayRows(frame, width - 2 * PAGE)
        val done = frame.text("done")
        val notes = if (frame.warns) frame.notes() else emptyList()
        val note = whole(
            listOfNotNull(done?.takeIf { notes.isNotEmpty() }?.let { "$it. ${notes.first()}" }) +
                notes.ifEmpty { listOfNotNull(done) },
            11.5f,
            width - 2 * PAGE - 16,
        ).orEmpty()

        // Side by side on a wide, low widget, such as a phone held sideways.
        if (low(height) && width >= 480 * zoom) {
            val fits = fitting(rest, height - 2 * PAGE)
            if (fits.isNotEmpty()) {
                return split(
                    lead(frame, head, (width - 2 * PAGE) * 10 / 22 - 5, height - 2 * PAGE, innerRadius, alone = true),
                    fits.map { it.view },
                    null,
                    LINK_DAY,
                )
            }
        }

        val least = if (narrow(width - 2 * PAGE)) 124 * zoom else 104 * zoom
        val foot = if (note.isEmpty()) 0f else noteHeight + 2
        val fits = fitting(rest, height - 2 * PAGE - 6 - least - foot)
        if (fits.isEmpty()) {
            val next = frame.optJSONArray("then").ints().firstNotNullOfOrNull(events::getOrNull)
            val then = next?.let { event ->
                listOf(event.optString("title"), event.short()).map { "Then ${event.optString("from")} $it" }
            }
            return single(lead(frame, head, width, height, radius, alone = true, then = then.orEmpty()), LINK_DAY)
        }

        val top = height - 2 * PAGE - 6 - foot - fits.sumOf { it.height.toDouble() }.toFloat()
        return stack(
            lead(frame, head, width - 2 * PAGE, top, innerRadius),
            fits.map { it.view },
            note,
            LINK_DAY,
        )
    }

    private class Row(
        val height: Float,
        val heading: Boolean = false,
        val at: Int = WidgetTimes.LAST,
        build: () -> RemoteViews,
    ) {
        val view by lazy(build)
    }

    /** The first rows that fit. A heading is never the last of them. */
    private fun fitting(rows: List<Row>, room: Float): List<Row> {
        var left = room
        return rows.takeWhile { row -> left -= row.height; left >= 0 }.dropLastWhile { it.heading }
    }

    /** The day and the [rest] in the order of time, then what has a heading. */
    private fun inTime(day: List<Row>, rest: List<Row>): List<Row> {
        val plain = day.takeWhile { !it.heading }
        return (plain + rest).sortedBy { it.at } + day.drop(plain.size)
    }

    /**
     * Later that day, then an exam to prepare for, then the next day. Classes
     * of another day are [named] after it where other things stand between them.
     */
    private fun dayRows(
        frame: JSONObject,
        width: Float,
        more: Boolean = true,
        named: Boolean = false,
    ): List<Row> = buildList {
        val shown = frame.optJSONArray("then").ints().toMutableSet()
        val day = frame.text("day")
        val label = if (named && day != null) frame.text("label") else null
        for (index in shown) events.getOrNull(index)?.let { add(eventRow(it, width, day, label)) }
        if (!more) return@buildList

        frame.optJSONObject("exam")?.let { exam ->
            val index = exam.optInt("event")
            events.getOrNull(index)?.let {
                shown += index
                add(heading(exam.optString("label")))
                add(eventRow(it, width))
            }
        }
        frame.optJSONObject("later")?.let { later ->
            val next = later.optJSONArray("events").ints().filter { it !in shown }.mapNotNull(events::getOrNull)
            if (next.isNotEmpty()) add(heading(later.optString("label")))
            for (event in next) add(eventRow(event, width))
        }
    }

    private fun heading(text: String) = Row(headingHeight, heading = true) {
        views(R.layout.widget_heading).apply { setTextViewText(R.id.widget_item, text) }
    }

    private fun eventRow(event: JSONObject, width: Float, weekday: String? = null, label: String? = null) = Row(
        rowHeight,
        at = WidgetTimes.at(event.optString("from"), weekday, now),
    ) {
        val room = width - 66 - painter.figureWidth(event.optString("from"), 15f)
        val slim = room < 120 * zoom
        val title = if (slim) event.short() else event.optString("title")
        views(R.layout.widget_row).apply {
            words(title, slim, width)
            setImageViewBitmap(R.id.item_time, painter.figure(event.optString("from"), 15f))
            time(R.id.item_time, event)
            val detail = event.text("place") ?: event.text("detail")
            optional(R.id.item_detail, listOfNotNull(label, detail).joinToString(", ").ifEmpty { null })
            tap(event, listOfNotNull(label, event.text("speak") ?: event.optString("title")).joinToString(": "))
        }
    }

    /** A narrow row gives the space around it to its words. */
    private fun RemoteViews.words(title: String, slim: Boolean, width: Float) {
        if (slim) pad(R.id.widget_item, 2f, 0f, 0f, 0f) else pad(R.id.widget_item, 6f, 0f, 4f, 0f)
        val sizes = if (slim) listOf(15f, 14f, 13f, 12f) else listOf(15f)
        val room = width - 16 - max(40f, painter.figureWidth("00:00", 15f)) // fact: only measured, never shown
        val size = sizes.firstOrNull { painter.sansWidth(title, it, medium = true) < room } ?: sizes.first()
        setTextViewTextSize(R.id.item_title, TypedValue.COMPLEX_UNIT_SP, size)
        setTextViewText(R.id.item_title, title)
    }

    private fun JSONObject.short() = text("short") ?: optString("title")

    /** The current or next class. Fills [width] by [height], whatever they are. */
    private fun lead(
        frame: JSONObject,
        event: JSONObject,
        width: Float,
        height: Float,
        corner: Float,
        alone: Boolean = false,
        then: List<String> = emptyList(),
    ): RemoteViews {
        if (alone && spare(width, height)) {
            val tight = WidgetSmall.tight(height)
            val tiers = WidgetSmall.lesson(event, frame, tight)
            return card(tiers, event, event.optString("from"), null, width, height).apply { tap(event) }
        }
        val notes = if (alone && frame.warns) frame.notes() else emptyList()
        val label = frame.optString("label")
        val sun = if (frame.has("sun")) frame.optInt("sun") else null
        val from = event.optString("from")
        val strip = low(height)
        val across = !strip && narrow(width)
        // In a narrow widget with large text there may be no room for the end.
        val to = event.text("to")?.takeIf {
            !across || painter.figureWidth(from, 20f) + painter.figureWidth(it, 14.5f) < width - 44
        }
        val railTop = painter.bandHeight(20f)
        if (strip && width < 214 * zoom || across && height - railTop < 70 * zoom) {
            return cover(
                paint = event,
                width = width,
                height = height,
                corner = corner,
                figure = from,
                aside = label,
                title = event.short(),
                detail = notes.firstOrNull() ?: event.text("place") ?: event.text("detail"),
                least = notes.lastOrNull() ?: event.text("place") ?: event.text("detail"),
            ).apply { tap(event) }
        }

        val layout = when {
            strip -> R.layout.widget_class_strip
            across -> R.layout.widget_class_top
            else -> R.layout.widget_class
        }
        val size = if (strip) 17f else 20f
        val small = if (strip) 13f else 14.5f
        val times = max(painter.figureWidth(from, size), to?.let { painter.figureWidth(it, small) } ?: 0f)
        val rail = if (strip) max(66f, times + 23) else max(76f, times + 26)
        return views(layout).apply {
            setImageViewResource(
                R.id.rail_paint,
                when {
                    across && corner == radius -> R.drawable.widget_band
                    across -> R.drawable.widget_band_inner
                    corner == radius -> R.drawable.widget_rail
                    else -> R.drawable.widget_rail_inner
                },
            )
            paint(R.id.rail_paint, event, SOLID)
            sheet(corner)
            setImageViewBitmap(R.id.rail_from, painter.figure(from, size))
            show(R.id.rail_to, to != null)
            if (to != null) setImageViewBitmap(R.id.rail_to, painter.figure(to, small))
            if (!strip) {
                val end = if (to == null) 0f else if (across) painter.figureWidth(to, small) else painter.figureHeight(to, small)
                val length = if (across) {
                    width - 28 - painter.figureWidth(from, size) - end - 16
                } else {
                    height - 26 - painter.figureHeight(from, size) - end - 12
                }
                setImageViewBitmap(R.id.rail_track, painter.track(length, across, sun))
            }
            words(
                event = event,
                label = label,
                sun = sun != null && strip,
                notes = notes,
                then = then,
                width = if (across) width - 26 else width - rail - 26,
                height = when {
                    strip -> height - 8
                    across -> height - railTop - 16
                    else -> height - 24
                },
                strip = strip,
            )
            tap(event)
        }
    }

    /** What and where. The lines that matter least give way first. */
    private fun RemoteViews.words(
        event: JSONObject,
        label: String,
        sun: Boolean,
        notes: List<String>,
        then: List<String>,
        width: Float,
        height: Float,
        strip: Boolean,
    ) {
        var room = height
        fun claim(needed: Float) = (room >= needed).also { if (it) room -= needed }

        val place = event.text("place")
        val placeLines = if (place == null || strip) 1 else painter.sansLines(place, 13f, width, 2, medium = true) ?: 2
        val placeHeight = if (strip) painter.line(12.5f) + 1 else painter.line(13f) * placeLines + 6
        val labelHeight = painter.line(13f) + 2
        // An old timetable says so before anything else is said about the class.
        val note = if (strip) null else whole(notes, 12.5f, width)
        val noteHeight = if (note == null) 0f else painter.line(12.5f) + 1
        val rest = height - labelHeight - noteHeight - (if (place == null) 0f else placeHeight)
        val title = title(event, width, rest, strip)
        claim(painter.titleHeight(title.size, title.lines))
        if (note != null) claim(noteHeight)
        // "Next" goes without saying. "Tomorrow" does not.
        val urgent = (label != "Next" || strip && notes.isNotEmpty()) && claim(labelHeight)
        val showPlace = place != null && claim(placeHeight)
        val showLabel = urgent || claim(labelHeight)
        // The code is said once: in the title, or beside the kind of class.
        val kind = event.text("detail")?.removePrefix("${title.text} · ")?.takeIf { it != title.text }
        val detail = note ?: kind
        val showDetail = note != null || kind != null && claim(painter.line(12.5f) + 1)
        val after = then.firstOrNull { painter.sansWidth(it, 12.5f) < width - 2 }
        val showThen = after != null && claim(painter.line(12.5f) + 7)

        show(R.id.item_sun, sun && showLabel)
        // One row has no line to spare for the age of what it shows.
        val said = if (strip && notes.isNotEmpty()) {
            val short = notes.takeIf { label == "Next" }.orEmpty()
            whole(notes.map { "$label · $it" } + short, 13f, if (sun) width - 14 else width, medium = true)
        } else {
            label
        }
        optional(R.id.item_label, said.takeIf { showLabel })
        ink(R.id.item_label, event)
        setImageViewBitmap(R.id.item_title, painter.title(title.text, title.size, width, title.lines))
        optional(R.id.item_detail, detail.takeIf { showDetail })
        optional(R.id.item_place, place.takeIf { showPlace })
        optional(R.id.item_then, after.takeIf { showThen })
    }

    private class Title(val text: String, val size: Float, val lines: Int)

    /** The whole name if any size allows it, or else the course code. */
    private fun title(event: JSONObject, width: Float, height: Float, strip: Boolean): Title {
        val name = event.optString("title")
        val tall = height > 150 * zoom
        val sizes = if (strip) listOf(18f, 16f) else if (tall) listOf(30f, 24f, 21f, 18f) else listOf(24f, 21f, 18f)
        for (size in sizes) {
            val lines = painter.titleLines(name, size, width, if (strip) 2 else if (tall) 5 else 3) ?: continue
            if (painter.titleHeight(size, lines) <= height) return Title(name, size, lines)
        }
        val size = if (strip) 18f else 21f
        val code = event.text("short")
        // Most of a name says more than a code does.
        val lines = if (!strip && painter.titleHeight(size, 2) <= height) 2 else 1
        val enough = painter.figureWidth(name, size) < width * lines * 1.5f
        return if (code == null || enough) Title(name, size, lines) else Title(code, size, 1)
    }

    // Coursework

    private fun coursework(width: Float, height: Float): RemoteViews {
        val frame = snapshot.frame(Part.WORK, now)
        val rows = frame?.optJSONArray("rows").objects().filter { items.getOrNull(it.optInt("item")) != null }
        if (frame == null || rows.isEmpty()) {
            return single(say(frame, LINK_WORK, width, height, radius), LINK_WORK)
        }
        val first = rows.first()
        val item = items[first.optInt("item")]
        val notes = frame.notes()
        val old = if (frame.warns) notes else emptyList()
        val beside = !low(height) && !narrow(width) && height < 236 * zoom
        val note = whole(notes, 11.5f, if (beside) (width - 2 * PAGE) * 12 / 22 - 20 else width - 2 * PAGE - 16)
        fun full(): RemoteViews {
            if (!spare(width, height)) return single(workCover(first, item, width, height, radius, notes), LINK_WORK)
            val tiers = WidgetSmall.work(first, item, frame, WidgetSmall.tight(height))
            val card = card(tiers, item, first.optString("figure"), null, width, height)
            return single(card.apply { tap(item, first.text("speak")) }, LINK_WORK)
        }

        if (low(height)) {
            if (width < 214 * zoom) return full()
            // The leaf says it better than a cover this low could.
            val columns = if (width >= 480 * zoom) 2 else 1
            val fits = fitting(rows.map { workRow(it, width, old) }, (height - 12) * columns)
            if (columns == 2 && fits.size > 1 && fits.size * workHeight > height - 12) {
                return split(
                    workCover(first, item, (width - 2 * PAGE) * 10 / 22 - 5, height - 2 * PAGE, innerRadius, aged = old.lastOrNull()),
                    fitting(rows.drop(1).map { workRow(it, width / 2) }, height - 2 * PAGE).map { it.view },
                    null,
                    LINK_WORK,
                )
            }
            return rowsOnly(fits.take(((height - 12) / workHeight).toInt().coerceAtLeast(1)).map { it.view }, LINK_WORK)
        }

        val inner = height - 2 * PAGE
        val foot = if (note == null) 0f else noteHeight
        val rest = rows.drop(1).map { workRow(it, if (beside) width / 2 else width - 2 * PAGE) }
        val fits = fitting(rest, if (beside) inner - foot else inner - 6 - foot - 124 * zoom)
        return when {
            fits.isEmpty() -> full()
            beside -> split(
                workCover(first, item, (width - 2 * PAGE) * 10 / 22 - 5, inner, innerRadius),
                fits.map { it.view },
                note,
                LINK_WORK,
            )
            else -> stack(
                workCover(
                    first,
                    item,
                    width - 2 * PAGE,
                    inner - 6 - foot - fits.sumOf { it.height.toDouble() }.toFloat(),
                    innerRadius,
                ),
                fits.map { it.view },
                note,
                LINK_WORK,
            )
        }
    }

    private fun workCover(
        row: JSONObject,
        item: JSONObject,
        width: Float,
        height: Float,
        corner: Float,
        notes: List<String> = emptyList(),
        aged: String? = null,
    ) = cover(
        paint = item,
        width = width,
        height = height,
        corner = corner,
        // One row has no line to spare for the age of the list.
        heading = listOfNotNull(item.text("course"), aged).joinToString(" · ").ifEmpty { null },
        figure = row.optString("figure"),
        aside = row.text("unit"),
        title = item.optString("title"),
        detail = listOfNotNull(row.text("when"), notes.firstOrNull()).joinToString(". ").ifEmpty { null },
        least = notes.lastOrNull(),
    ).apply { tap(item, row.text("speak")) }

    private fun workRow(row: JSONObject, width: Float, old: List<String> = emptyList()) = Row(workHeight, at = WidgetTimes.due(row, now)) {
        val item = items[row.optInt("item")]
        // With so little room the whole title matters more than its course.
        val tight = width < 200 * zoom
        views(R.layout.widget_work).apply {
            val leaf = painter.leaf(row.optString("figure"), row.text("unit"))
            setImageViewBitmap(R.id.leaf_figure, leaf)
            // Due within a day: full pigment. Before Android 12 a widget cannot
            // carry a wash for each theme, so every leaf is painted.
            if (row.optBoolean("soon") || Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
                paint(R.id.leaf_paint, item, SOLID)
                setInt(R.id.leaf_figure, "setColorFilter", context.getColor(R.color.widget_on_paint))
            } else {
                paint(R.id.leaf_paint, item, WASH)
                paint(R.id.leaf_figure, item, TONE)
            }
            val title = item.optString("title")
            setTextViewText(R.id.item_title, title)
            setInt(R.id.item_title, "setMaxLines", if (tight) 2 else 1)
            // With large text the longest word may need smaller letters, so
            // that it is not broken in two. Never smaller than without it.
            val word = title.split(' ').maxOf { painter.sansWidth(it, 15f, medium = true) }
            val room = width - 24 - max(46f, leaf.width / context.resources.displayMetrics.density + 8)
            val size = painter.text(15f) * min(1f, room / max(1f, word))
            setTextViewTextSize(R.id.item_title, TypedValue.COMPLEX_UNIT_DIP, max(min(15f, painter.text(15f)), size))
            val course = item.text("course")
            val detail = if (old.isEmpty()) {
                listOfNotNull(course, row.text("when")).joinToString(" · ")
            } else {
                val room = width - 60 - painter.sansWidth("00:00 00", 12.5f) // fact: only measured, never shown
                whole(old.map { listOfNotNull(course, it).joinToString(" · ") } + old, 12.5f, room).orEmpty()
            }
            optional(R.id.item_detail, detail.takeIf { it.isNotEmpty() && !tight })
            tap(item, row.text("speak"))
        }
    }

    // Jammie

    private fun jammie(width: Float, height: Float): RemoteViews {
        val frame = snapshot.frame(Part.JAMMIE, now)
        val part = snapshot.part(Part.JAMMIE)
        val link = part?.text("link") ?: LINK_JAMMIE
        val next = departures(frame)
        if (frame == null || next.isEmpty()) return single(say(frame, link, width, height, radius), link)

        val stop = part?.text("stop")
        val label = frame.text("label")
        val notes = frame.notes()
        fun full(): RemoteViews {
            val large = !spare(width, height) && !small
            if (large) return single(busCover(next, label, stop, notes, width, height, radius, alone = true), link)
            val tight = WidgetSmall.tight(height)
            val badge = if (tight) null else next.first()
            val tiers = WidgetSmall.bus(next, frame, stop, tight)
            val card = card(tiers, next.first(), next.first().optString("at"), badge, width, height)
            return single(card.apply { tap(next.first(), speak(next.first(), label, stop, notes.first())) }, link)
        }

        if (low(height)) {
            if (width < 480 * zoom) return full()
            val fits = fitting(next.drop(1).map { busRow(it, width / 2) }, height - 2 * PAGE)
            if (fits.isEmpty()) return full()
            return split(
                busCover(next, label, stop, notes, (width - 2 * PAGE) * 10 / 22 - 5, height - 2 * PAGE, innerRadius),
                fits.map { it.view },
                null,
                link,
            )
        }
        val inner = height - 2 * PAGE
        val beside = !narrow(width) && height < 236 * zoom
        val rest = next.drop(1).map { busRow(it, if (beside) width / 2 else width - 2 * PAGE) }
        val fits = fitting(rest, if (beside) inner - noteHeight else inner - 6 - noteHeight - 124 * zoom)
        return when {
            fits.isEmpty() -> full()
            beside -> split(
                busCover(next, label, stop, emptyList(), (width - 2 * PAGE) * 10 / 22 - 5, inner, innerRadius),
                fits.map { it.view },
                whole(notes, 11.5f, (width - 2 * PAGE) * 12 / 22 - 20),
                link,
            )
            else -> {
                val top = inner - 6 - noteHeight - fits.sumOf { it.height.toDouble() }.toFloat()
                stack(
                    busCover(next, label, stop, emptyList(), width - 2 * PAGE, top, innerRadius),
                    fits.map { it.view },
                    whole(notes, 11.5f, width - 2 * PAGE - 16),
                    link,
                )
            }
        }
    }

    private fun departures(frame: JSONObject?): List<JSONObject> {
        val first = frame?.optInt("trip", -1) ?: -1
        return if (first < 0) emptyList() else trips.drop(first).take(frame!!.optInt("count", 1))
    }

    private fun busCover(
        next: List<JSONObject>,
        label: String?,
        stop: String?,
        notes: List<String>,
        width: Float,
        height: Float,
        corner: Float,
        alone: Boolean = false,
    ): RemoteViews {
        val trip = next.first()
        val after = next.drop(1).take(2).joinToString(" and ") { it.optString("at") }
        return if (low(height) && width >= 214 * zoom) {
            views(R.layout.widget_cover_strip).apply {
                paper(trip, width, height, corner)
                setImageViewBitmap(R.id.cover_figure, painter.figure(trip.optString("at"), 30f, width * .4f))
                setTextViewText(R.id.item_title, trip.destination())
                val room = width - 40 - painter.figureWidth(trip.optString("at"), 30f)
                val lines = notes.map { listOfNotNull(label, "Route ${trip.optString("route")}", it).joinToString(" · ") } +
                    notes.map { listOfNotNull(label, it).joinToString(" · ") }
                setTextViewText(R.id.item_detail, whole(lines, 12.5f, room))
            }
        } else {
            cover(
                paint = trip,
                width = width,
                height = height,
                corner = corner,
                badge = trip.optString("route"),
                heading = trip.destination(),
                figure = trip.optString("at"),
                aside = label,
                title = stop?.let { "From $it" } ?: trip.destination(),
                small = trip.destination(),
                detail = listOfNotNull(after.takeIf { alone && it.isNotEmpty() }?.let { "Then $it" }, notes.firstOrNull())
                    .joinToString(". ").ifEmpty { null },
                least = notes.lastOrNull(),
            )
        }.apply { tap(trip, speak(trip, label, stop, notes.firstOrNull())) }
    }

    private fun speak(trip: JSONObject, label: String?, stop: String?, note: String? = null) = listOfNotNull(
        "Jammie route ${trip.optString("route")}",
        trip.optString("to"),
        "listed for ${trip.optString("at")}",
        label,
        stop?.let { "from $it" },
        note,
    ).joinToString(", ")

    /** With a [label], such as "Tomorrow", where nothing else says the day. */
    private fun busRow(trip: JSONObject, width: Float, weekday: String? = null, label: String? = null) = Row(
        rowHeight,
        at = WidgetTimes.at(trip.optString("at"), weekday, now),
    ) {
        if (width < 200 * zoom) busLine(trip, width, label) else busBadge(trip, label)
    }

    private fun busBadge(trip: JSONObject, label: String?) =
        views(R.layout.widget_bus).apply {
            setImageViewBitmap(R.id.item_time, painter.figure(trip.optString("at"), 15f))
            badge(trip, onPaint = false)
            setTextViewText(R.id.item_title, trip.destination())
            optional(R.id.item_detail, listOfNotNull(label, trip.text("via")).joinToString(", ").ifEmpty { null })
            tap(trip, speak(trip, label, null))
        }

    /** Without a badge, for a narrow widget: the time carries the colour. */
    private fun busLine(trip: JSONObject, width: Float, label: String?) = views(R.layout.widget_row).apply {
        words(trip.destination(), true, width)
        setImageViewBitmap(R.id.item_time, painter.figure(trip.optString("at"), 15f))
        time(R.id.item_time, trip)
        optional(R.id.item_detail, listOfNotNull(label, "Route ${trip.optString("route")}").joinToString(", "))
        tap(trip, speak(trip, label, null))
    }

    private fun RemoteViews.badge(trip: JSONObject, onPaint: Boolean, brush: WidgetPainter = painter) {
        setImageViewBitmap(R.id.badge_number, brush.figure(trip.optString("route"), 14f, 34f))
        val cream = context.getColor(R.color.widget_on_paint)
        if (onPaint) {
            setInt(R.id.badge_paint, "setColorFilter", cream)
            paint(R.id.badge_number, trip, SOLID)
        } else {
            paint(R.id.badge_paint, trip, SOLID)
            setInt(R.id.badge_number, "setColorFilter", cream)
        }
    }

    // Today

    private fun today(width: Float, height: Float): RemoteViews {
        val day = snapshot.frame(Part.DAY, now)
        val work = snapshot.frame(Part.WORK, now)
        val bus = snapshot.frame(Part.JAMMIE, now)
        val head = day?.let { events.getOrNull(it.optInt("head", -1)) }
        val due = work?.optJSONArray("rows").objects().filter { items.getOrNull(it.optInt("item")) != null }
        val buses = departures(bus)
        val wide = width >= 560 * zoom
        val inner = if (wide) (width - 24 - 16) / 2 else width - 24

        val aged = day?.text("note")
        val old = work?.text("old")
        val said = todayNote(day, old, bus.takeIf { buses.isNotEmpty() }, width - 38)
        val foot = if (said == null) 10f else said.second * painter.line(11.5f) + 14
        val roomy = height >= 300 * zoom
        val sky = painter.titleHeight(if (roomy) 27f else 22f) + painter.line(12.5f) + if (roomy) 50 else 26
        val room = height - sky - foot - 10

        val dueRows = due.map { workRow(it, inner) }
        val busRows = buses.map { busRow(it, inner, bus?.text("day"), bus?.text("label")) }
        val later = if (day == null) emptyList() else dayRows(day, inner, more = height > 420 * zoom || wide, named = !wide)
        val least = 64 * zoom

        // The next class first, then one thing of each kind, then more of the day.
        val main: List<Row>
        val side: List<Row>
        if (wide) {
            main = fitting(later, room - least)
            val half = fitting(dueRows, if (busRows.isEmpty()) room else room - rowHeight)
            side = inTime(emptyList(), half + fitting(busRows, room - half.sumOf { it.height.toDouble() }.toFloat()))
        } else {
            val one = fitting(listOfNotNull(dueRows.firstOrNull(), busRows.firstOrNull()), room - least)
            val left = room - least - one.sumOf { it.height.toDouble() }.toFloat()
            val more = fitting(later, left)
            val spare = left - more.sumOf { it.height.toDouble() }.toFloat()
            val second = if (more.size == later.size) fitting(dueRows.drop(1), spare) else emptyList()
            main = inTime(more, one + second)
            side = emptyList()
        }

        val note = todayNote(day, old, bus.takeIf { busRows.any { it in main || it in side } }, width - 38)

        val leadHeight = room - main.sumOf { it.height.toDouble() }.toFloat()
        return views(R.layout.widget_today).apply {
            sky(roomy, width, sky)
            removeAllViews(R.id.widget_lead)
            addView(
                R.id.widget_lead,
                if (day != null && head != null) {
                    lead(day, head, inner, leadHeight, innerRadius)
                } else {
                    say(day, LINK_DAY, inner, leadHeight, innerRadius, noted = true)
                },
            )
            rows(R.id.widget_rest, main)
            show(R.id.widget_side, wide)
            rows(R.id.widget_side, side)
            optional(R.id.widget_note, note?.first)
            setInt(R.id.widget_note, "setMaxLines", note?.second ?: 1)
            pad(R.id.widget_columns, 0f, 0f, 0f, if (note == null) 12f else 0f)
            setOnClickPendingIntent(android.R.id.background, open(LINK_TODAY))
        }
    }

    /** What the foot of Today says, in whole words, and on how many lines. */
    private fun todayNote(day: JSONObject?, old: String?, bus: JSONObject?, width: Float): Pair<String, Int>? {
        val aged = day?.text("note")
        // Said once when everything was checked at the same time.
        val work = old?.takeIf { aged == null || !it.endsWith(aged, ignoreCase = true) }
        val times = bus?.text("note")?.lowercase()?.removeSuffix(", ${aged.orEmpty().lowercase()}")
        val listed = bus?.let { if (it.warns && times == "timetable times") "timetable" else it.text("least") }
        fun say(vararg parts: String?) = parts.filterNotNull().joinToString(". ").ifEmpty { null }
        val texts = listOfNotNull(
            say(aged, work, times?.let { "Jammie: $it" }),
            say(aged, work, listed?.let { "Jammie: ${it.lowercase()}" }),
            say(day?.text("least"), work, listed?.let { "Jammie: ${it.lowercase()}" }),
        )
        texts.firstOrNull { painter.sansWidth(it, 11.5f) < width }?.let { return it to 1 }
        return texts.lastOrNull()?.let { it to 2 }
    }

    private fun RemoteViews.rows(id: Int, rows: List<Row>) {
        removeAllViews(id)
        for (row in rows) addView(id, row.view)
    }

    private fun RemoteViews.sky(roomy: Boolean, width: Float, skyHeight: Float) {
        val frame = snapshot.frame(Part.SKY, now)
        val scene = frame?.optString("scene")
        // Wider than the header, so that only the sides of a picture are cut off.
        val long = width > skyHeight * 3.5f
        setImageViewResource(
            R.id.sky_picture,
            when (scene) {
                "night" -> if (long) R.drawable.widget_sky_night_wide else R.drawable.widget_sky_night
                "dawn" -> if (long) R.drawable.widget_sky_dawn_wide else R.drawable.widget_sky_dawn
                "golden" -> if (long) R.drawable.widget_sky_golden_wide else R.drawable.widget_sky_golden
                "day" -> if (long) R.drawable.widget_sky_day_wide else R.drawable.widget_sky_day
                else -> if (long) R.drawable.widget_sky_navy_wide else R.drawable.widget_sky_navy
            },
        )
        // Dark ink on the bright skies. By night those are dark as well.
        val bright = scene == "day" || scene == "golden" || scene == "dawn"
        val title = frame?.text("weekday") ?: "Ridge"
        val date = frame?.text("date")
        val picture = painter.title(title, if (roomy) 27f else 22f, width - 40)
        for ((view, on) in listOf(R.id.sky_day_bright to bright, R.id.sky_day_dark to !bright)) {
            show(view, on)
            setImageViewBitmap(view, picture)
        }
        optional(R.id.sky_date_bright, date.takeIf { bright })
        optional(R.id.sky_date_dark, date.takeIf { !bright })
        setContentDescription(R.id.sky_text, title)
        pad(R.id.sky_text, 20f, if (roomy) 18f else 14f, 20f, if (roomy) 32f else 12f)
    }

    // Shared

    /**
     * RidgeCover for one thing: a big figure on the pigment of its course or
     * route, and what it stands for at the foot.
     */
    private fun cover(
        paint: JSONObject,
        width: Float,
        height: Float,
        corner: Float,
        figure: String,
        aside: String?,
        title: String,
        detail: String?,
        heading: String? = null,
        badge: String? = null,
        small: String = title,
        least: String? = detail,
    ): RemoteViews {
        val tight = height < 92 * zoom
        val pad = if (tight) 8f else 14f
        val side = if (tight) 16f else 14f
        val inner = width - 2 * side
        var room = height - 2 * pad
        fun claim(needed: Float) = (room >= needed).also { if (it) room -= needed }

        val lead = painter.line(15f)
        val size = when {
            room < 84 * zoom -> 21f
            room < 130 * zoom || inner < 150 * zoom -> 33f
            else -> 44f
        }
        val unit = aside?.let { painter.sansWidth(it, 13f, medium = true) + 12 } ?: 0f
        val number = painter.figure(figure, size, max(inner * .44f, inner - unit))
        claim(painter.figureHeight(figure, size))
        claim(lead)

        // The heading may take two lines, such as "Hiddingh Campus".
        val mark = if (badge == null) 0f else 28f
        val beside = if (badge == null) 0f else 9 + max(mark, painter.figureWidth(badge, 14f) + 14)
        val headed = heading != null && claim(max(mark, lead) + 8)
        // At the smallest size the heading takes the place of the title.
        val foot = if (headed) title else small
        val one = painter.line(12.5f) + 2
        val wanted = if (detail == null) 0 else painter.sansLines(detail, 12.5f, inner, 2) ?: 2
        val detailLines = when {
            wanted == 2 && claim(one * 2) -> 2
            wanted > 0 && claim(one) -> 1
            else -> 0
        }
        val whole = detail != null && painter.sansLines(detail, 12.5f, inner, detailLines) != null
        val long = headed && painter.sansWidth(heading.orEmpty(), 15f, medium = true) > inner - beside
        val headingLines = if (long && claim(max(0f, 2 * lead - max(mark, lead)))) 2 else 1
        val titleLines = 1 + (0 until 2).count { claim(lead) }

        return views(R.layout.widget_cover).apply {
            paper(paint, width, height, corner)
            pad(R.id.cover_body, side, pad, side, pad - 1)
            show(R.id.cover_top, headed)
            show(R.id.cover_unit, false)
            show(R.id.item_badge, badge != null)
            if (badge != null) badge(paint, onPaint = true)
            setTextViewText(R.id.cover_heading, heading.orEmpty())
            setInt(R.id.cover_heading, "setMaxLines", headingLines)
            setImageViewBitmap(R.id.cover_figure, number)
            optional(R.id.cover_aside, aside)
            setTextViewText(R.id.item_title, foot)
            setInt(R.id.item_title, "setMaxLines", titleLines)
            optional(R.id.item_detail, (if (whole) detail else least ?: detail).takeIf { detailLines > 0 })
            setInt(R.id.item_detail, "setMaxLines", max(1, detailLines))
        }
    }

    /** A small widget on the pigment of its course or route, in whole words. */
    private fun card(
        tiers: List<List<SmallWords>>,
        paint: JSONObject,
        figure: String,
        trip: JSONObject?,
        width: Float,
        height: Float,
    ): RemoteViews {
        val card = WidgetSmall.card(tiers, figure, trip?.optString("route"), rulers, width, height)
        val brush = card.ruler as WidgetPainter
        val words = card.words
        fun RemoteViews.say(id: Int, text: String?, size: Float, lines: Int) {
            optional(id, text)
            setInt(id, "setMaxLines", max(1, lines))
            setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_DIP, brush.text(size))
        }
        return views(R.layout.widget_cover).apply {
            paper(paint, width, height, radius)
            pad(R.id.cover_body, card.side, card.pad, card.side, card.pad)
            val badge = trip.takeIf { !words.plain }
            show(R.id.cover_top, words.heading != null || badge != null)
            pad(R.id.cover_top, 0f, 0f, 0f, 6f)
            show(R.id.item_badge, badge != null)
            if (badge != null) badge(badge, onPaint = true, brush = brush)
            say(R.id.cover_heading, words.heading, card.text, card.headingLines)
            setImageViewBitmap(R.id.cover_figure, brush.figure(figure, card.figure, width - 2 * card.side))
            say(R.id.cover_aside, words.unit.takeIf { !card.below }, 13f, 1)
            say(R.id.cover_unit, words.unit.takeIf { card.below }, 13f, 1)
            say(R.id.item_title, words.title, card.text, card.titleLines)
            say(R.id.item_detail, words.note, 12.5f, card.noteLines)
        }
    }

    private fun RemoteViews.paper(item: JSONObject, width: Float, height: Float, corner: Float) {
        setImageViewResource(
            R.id.cover_paint,
            if (corner == radius) R.drawable.widget_fill else R.drawable.widget_fill_inner,
        )
        paint(R.id.cover_paint, item, SOLID)
        setImageViewBitmap(R.id.cover_ridge, painter.ridge(width, height, item.optInt("crop"), corner))
    }

    /** There is nothing to list. Says why, and what to do about it. */
    private fun say(
        frame: JSONObject?,
        link: String,
        width: Float,
        height: Float,
        corner: Float,
        /** The widget says elsewhere that the list is old. */
        noted: Boolean = false,
    ): RemoteViews {
        val message = frame?.optJSONObject("say")
        val title = message?.optString("title") ?: context.getString(R.string.widget_empty)
        val about = message?.optString("detail") ?: context.getString(R.string.widget_empty_about)
        val notes = if (frame != null && frame.warns && !noted) frame.notes() else emptyList()
        val detail = if (notes.isEmpty()) about else "$about ${notes.first()}."
        if (!noted && (low(height) || small)) {
            val brief = message?.text("brief")?.let { listOfNotNull(it, notes.lastOrNull()).joinToString(". ") }
            val fit = WidgetSmall.message(
                listOfNotNull(title, message?.text("short")),
                listOfNotNull(detail, brief),
                notes.lastOrNull(),
                rulers,
                width,
                height,
            )
            return message(fit, "$title. $detail", message?.text("link") ?: link, width, height, corner)
        }

        val inner = width - 30
        val sizes = if (inner < 150 * zoom) listOf(17f, 15f, 13.5f) else listOf(21f, 17f)
        val size = sizes.firstOrNull { painter.titleLines(title, it, inner, 2) != null } ?: sizes.last()
        val lines = painter.titleLines(title, size, inner, 2) ?: 2
        val room = height - 30 - painter.titleHeight(size, lines) - 4
        val more = (room / painter.line(12.5f)).toInt().coerceIn(0, 4)
        val spare = room - more * painter.line(12.5f)
        val fit = WidgetSmall.Message(painter, title, size, lines, detail.takeIf { more > 0 }, more, spare)
        return message(fit, "$title. $detail", message?.text("link") ?: link, width, height, corner)
    }

    private fun message(
        fit: WidgetSmall.Message,
        spoken: String,
        link: String,
        width: Float,
        height: Float,
        corner: Float,
    ): RemoteViews {
        val brush = fit.ruler as WidgetPainter
        val row = low(height)
        val mountain = !row && if (small) fit.spare > width * .2f else height > 150 * zoom
        return views(R.layout.widget_say).apply {
            sheet(corner)
            show(R.id.say_mountain, mountain)
            if (mountain) setImageViewBitmap(R.id.say_mountain, painter.horizon(width, corner))
            // In one row it stands in the middle, otherwise it starts at the top.
            setInt(R.id.say_text, "setGravity", if (row) CENTRE else TOP)
            pad(R.id.say_text, 16f, if (row) 6f else 14f, 14f, if (row) 6f else 14f)
            setImageViewBitmap(R.id.item_title, brush.title(fit.title, fit.size, width - 30, fit.titleLines))
            optional(R.id.item_detail, fit.detail)
            setInt(R.id.item_detail, "setMaxLines", max(1, fit.detailLines))
            setTextViewTextSize(R.id.item_detail, TypedValue.COMPLEX_UNIT_DIP, brush.text(12.5f))
            setContentDescription(R.id.widget_item, spoken)
            setOnClickPendingIntent(R.id.widget_item, open(link))
        }
    }

    private fun views(layout: Int) = RemoteViews(context.packageName, layout)

    /** One object that is the whole widget. */
    private fun single(lead: RemoteViews, link: String) = frame(R.layout.widget_stack, lead, emptyList(), null, link, 0f)
        .apply { setInt(android.R.id.background, "setBackgroundResource", 0) }

    private fun stack(lead: RemoteViews, rows: List<RemoteViews>, note: String?, link: String) =
        frame(R.layout.widget_stack, lead, rows, note, link, PAGE)

    private fun split(lead: RemoteViews, rows: List<RemoteViews>, note: String?, link: String) =
        frame(R.layout.widget_split, lead, rows, note, link, PAGE)

    private fun rowsOnly(rows: List<RemoteViews>, link: String) =
        frame(R.layout.widget_stack, null, rows, null, link, 6f).apply {
            setInt(android.R.id.background, "setBackgroundResource", R.drawable.widget_sheet)
            pad(android.R.id.background, 12f, 0f, 10f, 0f)
            pad(R.id.widget_rest, 0f, 0f, 0f, 0f)
        }

    private fun frame(
        layout: Int,
        lead: RemoteViews?,
        rows: List<RemoteViews>,
        note: String?,
        link: String,
        page: Float,
    ) = views(layout).apply {
        // A launcher may put this on top of what it already shows, so nothing
        // may be left as it was.
        setInt(android.R.id.background, "setBackgroundResource", R.drawable.widget_page)
        setInt(android.R.id.background, "setGravity", CENTRE)
        pad(android.R.id.background, page, page, page, page)
        show(R.id.widget_lead, lead != null)
        removeAllViews(R.id.widget_lead)
        if (lead != null) addView(R.id.widget_lead, lead)
        show(R.id.widget_rest, rows.isNotEmpty())
        removeAllViews(R.id.widget_rest)
        for (row in rows) addView(R.id.widget_rest, row)
        if (layout == R.layout.widget_stack) pad(R.id.widget_rest, 0f, 6f, 0f, 0f)
        optional(R.id.widget_note, note?.ifEmpty { null })
        setOnClickPendingIntent(android.R.id.background, open(link))
    }

    private fun RemoteViews.sheet(corner: Float) = setInt(
        R.id.widget_item,
        "setBackgroundResource",
        if (corner == radius) R.drawable.widget_sheet else R.drawable.widget_card,
    )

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

    private fun RemoteViews.tap(item: JSONObject, speak: String? = item.text("speak")) {
        setContentDescription(R.id.widget_item, speak ?: item.optString("title"))
        val link = item.text("link") ?: snapshot.part(Part.JAMMIE)?.text("link") ?: LINK_TODAY
        setOnClickPendingIntent(R.id.widget_item, open(link))
    }

    /** Colours a picture for the day and the night at once, from Android 12. */
    private fun RemoteViews.paint(id: Int, item: JSONObject, shade: Int) {
        val paint = snapshot.paint(item.optInt("paint")) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            setColorInt(id, "setColorFilter", paint[shade], paint[shade + NIGHT])
        } else {
            setInt(id, "setColorFilter", paint[if (night) shade + NIGHT else shade])
        }
    }

    /** Text in the pigment of [item]. Older phones keep the ink of the theme. */
    private fun RemoteViews.ink(id: Int, item: JSONObject) {
        val paint = snapshot.paint(item.optInt("paint")) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            setColorInt(id, "setTextColor", paint[TONE], paint[TONE + NIGHT])
        }
    }

    /** A time in the pigment of [item]. Older phones keep the ink of the theme. */
    private fun RemoteViews.time(id: Int, item: JSONObject) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) paint(id, item, TONE)
    }

    private companion object {
        /** The paper around a card, as in the app. */
        const val PAGE = 8f

        const val SOLID = 0
        const val TONE = 1
        const val WASH = 2
        const val NIGHT = 3

        const val CENTRE = android.view.Gravity.CENTER_VERTICAL or android.view.Gravity.START
        const val TOP = android.view.Gravity.TOP or android.view.Gravity.START

        const val LINK_TODAY = "ridge://open/today"
        const val LINK_DAY = "ridge://open/schedule"
        const val LINK_WORK = "ridge://open/amathuba"
        const val LINK_JAMMIE = "ridge://open/jammie"
    }
}
