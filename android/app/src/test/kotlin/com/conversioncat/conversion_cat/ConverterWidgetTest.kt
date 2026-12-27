package com.conversioncat.conversion_cat

import android.app.Application
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.view.View.MeasureSpec
import android.widget.FrameLayout
import android.widget.RemoteViews
import android.widget.TextView
import es.antonborri.home_widget.HomeWidgetPlugin
import java.io.File
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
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
    private val app: Application = RuntimeEnvironment.getApplication()
    private val manager = AppWidgetManager.getInstance(app)
    private val widget = ConverterWidget()
    private val id = shadowOf(manager).createWidget(ConverterWidget::class.java, R.layout.widget_empty)

    private val tall = SizeF(276f, 338f)
    private val wide = SizeF(276f, 220f)
    private val small = SizeF(276f, 86f)

    private fun save(deck: Int = 0) {
        val cases = JSONArray(javaClass.getResource("/widget_cases.json")!!.readText())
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
    private fun tap(view: View, key: Int) {
        val before = shadowOf(app).broadcastIntents.size
        assertTrue(view.findViewById<View>(key).performClick())
        val sent = shadowOf(app).broadcastIntents.drop(before).single()
        assertEquals(ComponentName(app, ConverterWidget::class.java), sent.component)
        widget.onReceive(app, sent)
    }

    @Test
    fun typesAndConverts() {
        save()
        for ((name, size) in mapOf("tall" to tall, "wide" to wide)) {
            app.getSharedPreferences("widgets", 0).edit().clear().commit()
            val view = show(size, name)
            assertEquals("100 USD", view.text(R.id.question))
            assertEquals("16,192 JPY", view.text(R.id.answer))
            for (key in listOf(R.id.key_2, R.id.key_5, R.id.key_point, R.id.key_5)) tap(view, key)
            show(size, "$name-typed").let {
                assertEquals("25.5 USD", it.text(R.id.question))
                assertEquals("4,129 JPY", it.text(R.id.answer))
            }
            tap(view, R.id.swap)
            show(size).let {
                assertEquals("25.5 JPY", it.text(R.id.question))
                assertEquals("0.1575 USD", it.text(R.id.answer))
            }
            tap(view, R.id.key_back)
            assertEquals("25. JPY", show(size).text(R.id.question))
            tap(view, R.id.key_clear)
            assertEquals("0 JPY", show(size).text(R.id.question))
            tap(view, R.id.next)
            assertEquals("2,400 JPY", show(size).text(R.id.question))
        }
    }

    @Test
    fun everyKeyIsWiredAndBigEnoughToHit() {
        save()
        val d = app.resources.displayMetrics.density
        val digits = listOf(
            R.id.key_0, R.id.key_1, R.id.key_2, R.id.key_3, R.id.key_4, R.id.key_5, R.id.key_6, R.id.key_7,
            R.id.key_8, R.id.key_9, R.id.key_point, R.id.key_back, R.id.key_clear, R.id.swap, R.id.next,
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
            for (i in 0 until readDeck(HomeWidgetPlugin.getData(app).getString("deck", null)).size) {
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
        assertEquals("9,999,999,999 USD", view.text(R.id.question))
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
            assertEquals("100 USD", view.text(R.id.question))
            assertNotNull(view.findViewById<View>(R.id.key_00))
        }
    }
}
