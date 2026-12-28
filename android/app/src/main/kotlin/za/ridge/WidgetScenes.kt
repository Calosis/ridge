package za.ridge

import kotlin.math.max
import kotlin.math.min

/**
 * The pictures on the widgets, drawn by Ridge's own painters. See
 * test/gallery/home_widget_scenes_test.dart. Each comes in some shapes, from
 * the narrowest to the widest: a widget cuts off the sides and never the foot.
 */
internal object WidgetScenes {
    /** How wide a picture is for its height, in the order of the lists below. */
    private val skies = listOf(2.5f, 3.6f, 5.93f)
    private val scenes = listOf(2f, 3f, 4.196f)

    private val sky = mapOf(
        "dawn" to listOf(R.drawable.widget_sky_dawn_tall, R.drawable.widget_sky_dawn, R.drawable.widget_sky_dawn_wide),
        "day" to listOf(R.drawable.widget_sky_day_tall, R.drawable.widget_sky_day, R.drawable.widget_sky_day_wide),
        "golden" to listOf(R.drawable.widget_sky_golden_tall, R.drawable.widget_sky_golden, R.drawable.widget_sky_golden_wide),
        "night" to listOf(R.drawable.widget_sky_night_tall, R.drawable.widget_sky_night, R.drawable.widget_sky_night_wide),
        "navy" to listOf(R.drawable.widget_sky_navy_tall, R.drawable.widget_sky_navy, R.drawable.widget_sky_navy_wide),
    )
    private val road = mapOf(
        "dawn" to listOf(R.drawable.widget_road_dawn_small, R.drawable.widget_road_dawn, R.drawable.widget_road_dawn_wide),
        "day" to listOf(R.drawable.widget_road_day_small, R.drawable.widget_road_day, R.drawable.widget_road_day_wide),
        "golden" to listOf(R.drawable.widget_road_golden_small, R.drawable.widget_road_golden, R.drawable.widget_road_golden_wide),
        "night" to listOf(R.drawable.widget_road_night_small, R.drawable.widget_road_night, R.drawable.widget_road_night_wide),
    )
    private val desk = mapOf(
        "dawn" to listOf(R.drawable.widget_desk_dawn_small, R.drawable.widget_desk_dawn, R.drawable.widget_desk_dawn_wide),
        "day" to listOf(R.drawable.widget_desk_day_small, R.drawable.widget_desk_day, R.drawable.widget_desk_day_wide),
        "golden" to listOf(R.drawable.widget_desk_golden_small, R.drawable.widget_desk_golden, R.drawable.widget_desk_golden_wide),
        "night" to listOf(R.drawable.widget_desk_night_small, R.drawable.widget_desk_night, R.drawable.widget_desk_night_wide),
    )
    private val hall = mapOf(
        "dawn" to listOf(R.drawable.widget_hall_dawn_small, R.drawable.widget_hall_dawn, R.drawable.widget_hall_dawn_wide),
        "day" to listOf(R.drawable.widget_hall_day_small, R.drawable.widget_hall_day, R.drawable.widget_hall_day_wide),
        "golden" to listOf(R.drawable.widget_hall_golden_small, R.drawable.widget_hall_golden, R.drawable.widget_hall_golden_wide),
        "night" to listOf(R.drawable.widget_hall_night_small, R.drawable.widget_hall_night, R.drawable.widget_hall_night_wide),
    )
    private val bus = mapOf(
        "dawn" to R.drawable.widget_bus_dawn,
        "day" to R.drawable.widget_bus_day,
        "golden" to R.drawable.widget_bus_golden,
        "night" to R.drawable.widget_bus_night,
    )
    private val work = mapOf(
        "dawn" to R.drawable.widget_work_dawn,
        "day" to R.drawable.widget_work_day,
        "golden" to R.drawable.widget_work_golden,
        "night" to R.drawable.widget_work_night,
    )

    private val people = mapOf(
        "dawn" to R.drawable.widget_class_dawn,
        "day" to R.drawable.widget_class_day,
        "golden" to R.drawable.widget_class_golden,
        "night" to R.drawable.widget_class_night,
    )

    /**
     * The first shape that is wide enough. The mountain has to stand on the
     * paper, so a sky is never cut at its foot. The road and the desk look
     * better with a little less of their height than without their sides. The
     * smallest ones have too few pixels for a place that is [broad].
     */
    private fun shape(shapes: List<Float>, ratio: Float, spare: Float, broad: Boolean = false) =
        shapes.indexOfFirst { it >= ratio * spare }.let { if (it < 0) shapes.lastIndex else it }.coerceAtLeast(if (broad) 1 else 0)

    /** Which road or room is behind a place of this size. */
    private fun room(width: Float, height: Float) = shape(scenes, width / height, SPARE, broad = width > 240)

    fun sky(scene: String?, ratio: Float) = (sky[scene] ?: sky.getValue("navy"))[shape(skies, ratio, .97f)]

    fun road(light: String?, width: Float, height: Float) = (road[light] ?: road.getValue("day"))[room(width, height)]

    fun desk(light: String?, width: Float, height: Float) = (desk[light] ?: desk.getValue("day"))[room(width, height)]

    fun hall(light: String?, width: Float, height: Float) = (hall[light] ?: hall.getValue("day"))[room(width, height)]

    fun bus(light: String?) = bus[light] ?: bus.getValue("day")

    fun work(light: String?) = work[light] ?: work.getValue("day")

    fun people(light: String?) = people[light] ?: people.getValue("day")

    private const val SPARE = .77f
    private const val HIGH = 92f

    /** The width of the bus, the work and the people, in units of the pictures. */
    private const val OVER = 120f

    /**
     * Free space at the sides of what lies over a picture, and at the end of the
     * picture itself when it is [moved].
     */
    class Sides(val start: Float, val end: Float, val moved: Float)

    /**
     * Where the bus, the work or the people go in a place of [width] by [height], so that
     * they are as large as the scene behind it. A bus stands a little before the
     * middle, or the stop would not be seen. Where there is room for a part of
     * the room only, that is the side of the lamp or of the lecturer.
     */
    fun over(width: Float, height: Float, bus: Boolean): Sides {
        val shape = scenes[room(width, height)]
        val scale = max(height / HIGH, width / (shape * HIGH))
        val moved = if (bus || width / height > 1.9f) 0f else min(32 * scale, shape * HIGH * scale - width)
        val free = (width - OVER * scale) / 2
        val back = if (bus) min(max(0f, free), scale * if (shape > 4) 0f else if (shape > 2.5f) 12f else 31f) else moved / 2
        return Sides(free - back, free + back, moved)
    }
}
