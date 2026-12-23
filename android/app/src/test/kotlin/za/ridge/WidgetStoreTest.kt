package za.ridge

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class WidgetStoreTest {
    @get:Rule
    val folder = TemporaryFolder()

    private lateinit var store: WidgetStore

    @Before
    fun open() {
        store = WidgetStore(folder.root)
    }

    private fun written() = folder.root.listFiles().orEmpty().joinToString("") { it.readText() }

    @Test
    fun keepsTheLastDocument() {
        assertEquals(WidgetStore.Saved(0, null), store.read())
        assertTrue(store.publish(0, "{\n\"title\":\"Fünf\"}"))
        assertTrue(store.publish(0, "{\"title\":\"Sechs\"}"))
        assertEquals("{\"title\":\"Sechs\"}", WidgetStore(folder.root).read().document)
        assertFalse(written().contains("Fünf"))
    }

    @Test
    fun aSignOutLeavesNothingAndRefusesLateWrites() {
        store.publish(0, "lecture")
        assertEquals(1, store.clear())
        assertEquals(WidgetStore.Saved(1, null), store.read())
        assertFalse(written().contains("lecture"))

        assertFalse(store.publish(0, "lecture"))
        assertFalse(written().contains("lecture"))
        assertTrue(store.publish(1, "another"))
        assertEquals(2, store.clear())
    }

    @Test
    fun aSignOutNeverFails() {
        store.publish(0, "lecture")
        // A folder in the way is as bad as a full phone.
        File(folder.root, "home_widgets.new/full").mkdirs()
        assertEquals(1, store.clear())
        assertNull(store.read().document)
        assertFalse(File(folder.root, "home_widgets").exists())
    }

    @Test
    fun aDamagedFileIsAnEmptyOne() {
        File(folder.root, "home_widgets").writeText("lecture")
        assertEquals(WidgetStore.Saved(0, null), store.read())
        assertTrue(store.publish(0, "again"))
    }
}
