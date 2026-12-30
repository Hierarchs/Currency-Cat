package com.conversioncat.conversion_cat

import android.app.Application
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.view.View.MeasureSpec
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.RemoteViews
import android.widget.TextView
import es.antonborri.home_widget.HomeWidgetPlugin
import java.io.File
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Draws the real layouts and taps them. Set WIDGET_SHOTS to a folder to keep the pictures. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w411dp-h914dp-420dpi")
class ConverterWidgetTest {
    private val asked = mutableListOf<Unit>()

    /** Noon on 27 December 2026, the day of the rates. */
    private var now = 1798372800000L

    init {
        ConverterWidget.fetchRates = { asked += Unit }
        ConverterWidget.clock = { now }
    }

    private val app: Application = RuntimeEnvironment.getApplication()
    private val manager = AppWidgetManager.getInstance(app)
    private val widget = ConverterWidget()
    private val id = shadowOf(manager).createWidget(ConverterWidget::class.java, R.layout.widget_empty)

    private val tall = SizeF(276f, 338f)
    private val wide = SizeF(276f, 220f)
    private val small = SizeF(276f, 86f)

    @Before
    fun startOver() {
        asked.clear()
        reset()
    }

    private fun save(deck: Int = 0) {
        val cases = JSONObject(javaClass.getResource("/widget_cases.json")!!.readText()).getJSONArray("decks")
        HomeWidgetPlugin.getData(app).edit()
            .putString("deck", cases.getJSONObject(deck).getString("deck")).commit()
    }

    /** The widget as a phone would show it at this size. */
    private fun show(size: SizeF, shot: String? = null): View {
        val views = widget.views(app, manager, id)
        val parent = FrameLayout(app)
        val view = RemoteViews::class.java.methods
            .first { m ->
                m.name == "apply" && m.parameterTypes.size == 4 && m.parameterTypes[3] == SizeF::class.java
            }
            .invoke(views, app, parent, null, size) as View
        parent.addView(view)
        val d = app.resources.displayMetrics.density
        fun exactly(dp: Float) = MeasureSpec.makeMeasureSpec((dp * d).toInt(), MeasureSpec.EXACTLY)
        parent.measure(exactly(size.width), exactly(size.height))
        parent.layout(0, 0, parent.measuredWidth, parent.measuredHeight)
        val folder = System.getenv("WIDGET_SHOTS")
        if (shot != null && folder != null) {
            val picture = Bitmap.createBitmap(parent.width, parent.height, Bitmap.Config.ARGB_8888)
            parent.draw(Canvas(picture))
            File(folder, "$shot.png").outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }
        }
        return view
    }

    private fun View.text(id: Int) = findViewById<TextView>(id).text.toString()

    /** Taps a key, then delivers what it sends. */
    private fun tap(view: View, key: Int) = tap(view.findViewById(key))

    private fun tap(button: View) {
        val before = shadowOf(app).broadcastIntents.size
        assertTrue(button.performClick())
        val sent = shadowOf(app).broadcastIntents.drop(before).single()
        assertEquals(ComponentName(app, ConverterWidget::class.java), sent.component)
        widget.onReceive(app, sent)
    }

    /** Taps something in the open list. */
    private fun pick(size: SizeF, label: String) = tap(cell(show(size), label))

    private fun cell(view: View, label: String): View =
        cells(view).first { it.findViewById<TextView>(R.id.label).text.toString().replace('\n', ' ') == label }

    private fun cells(view: View): List<View> {
        val rows = view.findViewById<ViewGroup>(R.id.rows)
        return (0 until rows.childCount).flatMap { r ->
            val row = rows.getChildAt(r) as ViewGroup
            (0 until row.childCount).map { row.getChildAt(it) }
        }.filter { it.findViewById<View>(R.id.label) != null }
    }

    private fun reset() = app.getSharedPreferences("widgets", 0).edit().clear().commit()

    @Test
    fun typesAndConverts() {
        save()
        for ((name, size) in mapOf("tall" to tall, "wide" to wide)) {
            reset()
            val view = show(size, name)
            assertEquals("★ Currency ▾", view.text(R.id.title))
            assertEquals("1 USD = 161.92 JPY", view.text(R.id.each))
            assertEquals("27 Dec rates", view.text(R.id.date))
            assertEquals("100", view.text(R.id.amount))
            assertEquals("USD ▾", view.text(R.id.from))
            assertEquals("16,192 JPY", view.text(R.id.answer))
            for (key in listOf(R.id.key_2, R.id.key_5, R.id.key_point, R.id.key_5)) tap(view, key)
            show(size, "$name-typed").let {
                assertEquals("25.5", it.text(R.id.amount))
                assertEquals("4,129 JPY", it.text(R.id.answer))
            }
            tap(view, R.id.swap)
            show(size).let {
                assertEquals("25.5", it.text(R.id.amount))
                assertEquals("JPY ▾", it.text(R.id.from))
                assertEquals("0.1575 USD", it.text(R.id.answer))
            }
            tap(view, R.id.key_back)
            assertEquals("25.", show(size).text(R.id.amount))
            tap(view, R.id.key_clear)
            assertEquals("0", show(size).text(R.id.amount))
            tap(view, R.id.next)
            assertEquals("2,400", show(size).text(R.id.amount))
        }
    }

    @Test
    fun changesWhatItDoes() {
        save()
        for ((name, size) in mapOf("tall" to tall, "wide" to wide)) {
            reset()
            tap(show(size), R.id.job)
            assertEquals("Convert what? ▴", show(size, "$name-jobs").text(R.id.title))
            pick(size, "Weight")
            show(size, "$name-weight").let {
                assertEquals("Weight ▾", it.text(R.id.title))
                assertEquals("1 kg = 2.2046 lb", it.text(R.id.each))
                assertEquals("2.20462 lb", it.text(R.id.answer))
                // No old rates to warn about.
                assertEquals("", it.text(R.id.date))
                tap(it, R.id.to)
            }
            show(size, "$name-units")
            pick(size, "Stone")
            assertEquals("0.157473 st", show(size).text(R.id.answer))
            // The whole card opens the list, not only the unit.
            tap(show(size), R.id.from_row)
            pick(size, "Pounds")
            tap(show(size), R.id.key_9)
            assertEquals("0.642857 st", show(size).text(R.id.answer))

            tap(show(size), R.id.job)
            pick(size, "Ingredients")
            tap(show(size, "$name-flour"), R.id.thing)
            show(size, "$name-things")
            pick(size, "More")
            pick(size, "Honey")
            assertEquals("Honey ▾", show(size, "$name-honey").text(R.id.thing))
            assertEquals("336 g", show(size).text(R.id.answer))

            tap(show(size), R.id.job)
            pick(size, "Currency")
            tap(show(size), R.id.from)
            show(size, "$name-money")
            pick(size, "Back")
            assertEquals("100", show(size).text(R.id.amount))
            // And back to the favorites.
            tap(show(size), R.id.next)
            assertEquals("16,192 JPY", show(size).text(R.id.answer))
        }
    }

    @Test
    fun listsAreBigEnoughToHitAndLeaveNothingBehind() {
        save()
        val d = app.resources.displayMetrics.density
        for (size in listOf(tall, wide)) {
            // Converters, currencies, ingredients, and units with long names.
            for (keys in listOf(
                listOf("jobs"), listOf("from"), listOf("jobs", "=baking-us", "thing"),
                listOf("jobs", "=baking-us", "thing", "more"), listOf("jobs", "=baking-us", "to"),
                listOf("jobs", "=volume-us", "to"), listOf("jobs", "=weight", "to"),
            )) {
                reset()
                for (key in keys) {
                    val press = Uri.Builder().scheme("conversioncat").authority("press").appendPath("$id").appendPath(key)
                    widget.onReceive(app, Intent(ConverterWidget.PRESS, press.build()))
                }
                val cells = cells(show(size))
                assertTrue("${cells.size}", cells.size in 7..12)
                for (c in cells) {
                    val label = c.findViewById<TextView>(R.id.label)
                    assertTrue("${label.text}: ${c.width / d} x ${c.height / d}", c.width / d >= 36 && c.height / d >= 36)
                    // Every word is whole, and big enough to read.
                    val words = label.text.split('\n').size
                    assertEquals("${label.text}", words, label.layout.lineCount)
                    assertEquals("${label.text}", 0, label.layout.getEllipsisCount(words - 1))
                    assertTrue("${label.text}: ${label.textSize / d}", label.textSize / d >= 9)
                }
            }
            // Drawing over the last picture, as phones do, doesn't add a second list.
            val list = RemoteViews(app.packageName, R.layout.widget_list).apply(app, FrameLayout(app))
            val views = widget.list(app, id, readDeck(HomeWidgetPlugin.getData(app).getString("deck", null))!!, Entry(menu = JOBS), 3)
            repeat(2) { views.reapply(app, list) }
            assertEquals(10, cells(list).size)
        }
    }

    @Test
    fun settingsButtonOpensTheApp() {
        save()
        fun opened() = shadowOf(app).nextStartedActivity.data!!.host
        for (size in listOf(tall, wide)) {
            assertTrue(show(size).findViewById<View>(R.id.settings).performClick())
            assertEquals("settings", opened())
            tap(show(size), R.id.job)
            assertTrue(cell(show(size), "Settings").performClick())
            assertEquals("settings", opened())
            tap(show(size), R.id.job)
        }
    }

    @Test
    fun asksForDataItCanRead() {
        // What version 1.13 saved, right after an update.
        HomeWidgetPlugin.getData(app).edit().putString("deck", "[{\"id\":\"x\"}]").commit()
        repeat(2) { widget.onUpdate(app, manager, intArrayOf(id)) }
        assertEquals(1, asked.size)
        assertTrue(show(tall).findViewById<View>(android.R.id.background).hasOnClickListeners())
    }

    @Test
    fun asksForNewRatesByItself() {
        save()
        val hour = 60 * 60 * 1000L
        tap(show(tall), R.id.key_1)
        assertEquals(0, asked.size)
        now += 24 * hour
        tap(show(tall), R.id.key_1)
        assertEquals(1, asked.size)
        // Not with every key, but again an hour later if there still aren't any.
        repeat(5) { tap(show(tall), R.id.key_1) }
        assertEquals(1, asked.size)
        now += hour
        widget.onUpdate(app, manager, intArrayOf(id))
        assertEquals(2, asked.size)
    }

    @Test
    fun everyKeyIsWiredAndBigEnoughToHit() {
        save()
        val d = app.resources.displayMetrics.density
        val digits = listOf(
            R.id.key_0, R.id.key_1, R.id.key_2, R.id.key_3, R.id.key_4, R.id.key_5, R.id.key_6, R.id.key_7,
            R.id.key_8, R.id.key_9, R.id.key_point, R.id.key_back, R.id.key_clear, R.id.swap, R.id.next, R.id.job,
            R.id.settings,
        )
        for (size in listOf(tall, wide)) {
            val view = show(size)
            for (key in digits) {
                val v = view.findViewById<View>(key)
                val name = "${app.resources.getResourceEntryName(key)} at $size: ${v.width / d} x ${v.height / d}"
                assertTrue(name, v.hasOnClickListeners())
                assertTrue(name, v.width / d >= 36 && v.height / d >= 36)
            }
        }
    }

    @Test
    fun opensTheAppWithTheTypedAmount() {
        save()
        val view = show(tall)
        tap(view, R.id.key_9)
        assertTrue(show(tall).findViewById<View>(R.id.answer).performClick())
        val open = shadowOf(app).nextStartedActivity
        assertEquals(ComponentName(app, MainActivity::class.java), open.component)
        assertEquals("open", open.data!!.host)
        val c = JSONObject(open.data!!.getQueryParameter("c")!!)
        assertEquals(9.0, c.getDouble("amount"), 0.0)
        assertEquals("USD", c.getString("from"))
    }

    @Test
    fun smallWidgetHasNoKeys() {
        save()
        val view = show(small, "small")
        assertNull(view.findViewById(R.id.key_1))
        assertEquals("16,192 JPY", view.text(R.id.answer))
        tap(view, R.id.next)
        assertEquals("14.82 USD", show(small).text(R.id.answer))
        assertNotNull(show(SizeF(180f, 50f), "tiny"))
    }

    @Test
    fun everyKindOfFavorite() {
        for (deck in 0..1) {
            save(deck)
            reset()
            for (i in readDeck(HomeWidgetPlugin.getData(app).getString("deck", null))!!.favorites.indices) {
                val view = show(if (i % 2 == 0) tall else wide, "deck$deck-$i")
                assertFalse(view.text(R.id.title).isEmpty())
                tap(view, R.id.next)
            }
        }
    }

    @Test
    fun longNumbers() {
        save()
        var view = show(tall)
        repeat(10) { tap(view, R.id.key_9) }
        view = show(tall, "long")
        assertEquals("9,999,999,999", view.text(R.id.amount))
        assertEquals(1, view.findViewById<TextView>(R.id.amount).lineCount)
        assertEquals(1, view.findViewById<TextView>(R.id.answer).lineCount)
        val narrow = show(wide, "long-wide").findViewById<TextView>(R.id.answer)
        assertEquals(1, narrow.lineCount)
        assertEquals("1,619,199,999,838 JPY", narrow.text.toString())
    }

    @Test
    fun beforeTheAppHasBeenOpened() {
        val view = show(tall, "empty")
        assertTrue(view.performClick())
        assertEquals("open", shadowOf(app).nextStartedActivity.data!!.host)
        // Keys from an old picture of the widget must not crash it.
        widget.onReceive(app, Intent("com.conversioncat.conversion_cat.PRESS"))
    }

    @Test
    @Config(qualifiers = "+night")
    fun dark() {
        save()
        show(tall, "tall-dark")
        show(wide, "wide-dark")
        show(small, "small-dark")
        tap(show(tall), R.id.job)
        show(tall, "tall-jobs-dark")
        show(wide, "wide-jobs-dark")
    }

    /** Older phones get one layout each for upright and sideways. */
    @Test
    @Config(sdk = [28])
    fun olderPhones() {
        save()
        shadowOf(manager).createWidget(ConverterWidget::class.java, R.layout.widget_empty).let { old ->
            manager.updateAppWidgetOptions(
                old,
                Bundle().apply {
                    putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 276)
                    putInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 338)
                    putInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, 552)
                    putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 183)
                },
            )
            val view = widget.views(app, manager, old).apply(app, FrameLayout(app))
            assertEquals("100", view.text(R.id.amount))
            assertNotNull(view.findViewById<View>(R.id.key_00))
            // The lists work the same way there.
            val open = Intent(ConverterWidget.PRESS, Uri.parse("conversioncat://press/$old/jobs"))
            widget.onReceive(app, open)
            assertEquals(10, cells(widget.views(app, manager, old).apply(app, FrameLayout(app))).size)
        }
    }
}
