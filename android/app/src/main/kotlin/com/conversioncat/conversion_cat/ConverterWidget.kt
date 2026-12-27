package com.conversioncat.conversion_cat

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin

/**
 * The home screen widget: a favorite, with keys to type another amount.
 *
 * Android doesn't allow text boxes in widgets, so every key is a button that sends its name
 * here. Answers come from [Card], without starting the app.
 */
class ConverterWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) draw(context, manager, id)
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        draw(context, manager, id)

    override fun onDeleted(context: Context, ids: IntArray) {
        val edit = entries(context).edit()
        for (id in ids) edit.remove("$id")
        edit.apply()
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != PRESS) return super.onReceive(context, intent)
        val (id, key) = intent.data?.pathSegments?.takeIf { it.size == 2 } ?: return
        val deck = deck(context)
        if (deck.isNotEmpty()) {
            val entry = Entry.decode(entries(context).getString(id, null)).press(key, deck)
            entries(context).edit().putString(id, entry.encode()).apply()
        }
        draw(context, AppWidgetManager.getInstance(context), id.toInt())
    }

    private fun deck(context: Context) = readDeck(HomeWidgetPlugin.getData(context).getString("deck", null))

    /** What has been typed into each widget. */
    private fun entries(context: Context) = context.getSharedPreferences("widgets", Context.MODE_PRIVATE)

    private fun draw(context: Context, manager: AppWidgetManager, id: Int) =
        manager.updateAppWidget(id, views(context, manager, id))

    internal fun views(context: Context, manager: AppWidgetManager, id: Int): RemoteViews {
        val deck = deck(context)
        val entry = Entry.decode(entries(context).getString("$id", null))
        fun views(layout: Int) = fill(RemoteViews(context.packageName, layout), context, id, deck, entry)

        if (deck.isEmpty()) {
            return RemoteViews(context.packageName, R.layout.widget_empty).apply {
                setOnClickPendingIntent(android.R.id.background, open(context, null))
            }
        }
        if (Build.VERSION.SDK_INT >= 31) {
            // The phone picks the biggest one that fits.
            return RemoteViews(layouts.associate { (size, layout) -> SizeF(size.first, size.second) to views(layout) })
        }
        val room = manager.getAppWidgetOptions(id)
        fun best(width: String, height: String): RemoteViews {
            val w = room.getInt(width)
            val h = room.getInt(height)
            val fits = layouts.lastOrNull { (size, _) -> size.first <= w && size.second <= h }
            return views((fits ?: layouts.first()).second)
        }
        return RemoteViews(
            best(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT),
            best(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT),
        )
    }

    /** Fills in any of the layouts. Each leaves out the parts it has no room for. */
    private fun fill(v: RemoteViews, context: Context, id: Int, deck: List<Card>, entry: Entry): RemoteViews {
        val at = entry.index(deck)
        val card = deck[at]
        val side = entry.side(card)
        val value = entry.value(card)
        val question = "${entry.shown(card)} ${side.from}"
        val answer = "${side.answer(value)} ${side.to}"
        v.setTextViewText(R.id.title, card.title)
        v.setTextViewText(R.id.question, question)
        v.setTextViewText(R.id.answer, answer)
        v.setContentDescription(R.id.answer, context.getString(R.string.widget_answer, question, answer))
        v.setImageViewResource(R.id.face, faces[card.face] ?: R.drawable.face_currency)
        v.setViewVisibility(R.id.next, if (deck.size > 1) View.VISIBLE else View.INVISIBLE)
        v.setContentDescription(R.id.next, context.getString(R.string.widget_next, at + 1, deck.size))
        for ((view, key) in keys) v.setOnClickPendingIntent(view, press(context, id, key))
        val open = open(context, side.openWith(value))
        for (view in listOf(R.id.face, R.id.question, R.id.answer)) v.setOnClickPendingIntent(view, open)
        return v
    }

    private fun press(context: Context, id: Int, key: String): PendingIntent {
        val intent =
            Intent(context, ConverterWidget::class.java)
                .setAction(PRESS)
                .setData(Uri.Builder().scheme("conversioncat").authority("press").path("$id/$key").build())
                // Without this, keys can lag behind the finger.
                .addFlags(Intent.FLAG_RECEIVER_FOREGROUND)
        return PendingIntent.getBroadcast(
            context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun open(context: Context, conversion: String?): PendingIntent {
        val uri = Uri.Builder().scheme("conversioncat").authority("open")
        if (conversion != null) uri.appendQueryParameter("c", conversion)
        return HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, uri.build())
    }

    private companion object {
        const val PRESS = "com.conversioncat.conversion_cat.PRESS"

        /** The least room each layout needs, in dp, smallest first. */
        val layouts =
            listOf(
                (110f to 40f) to R.layout.widget_small,
                (240f to 150f) to R.layout.widget_wide,
                (200f to 260f) to R.layout.widget_tall,
            )

        val keys =
            mapOf(
                R.id.key_0 to "0", R.id.key_1 to "1", R.id.key_2 to "2", R.id.key_3 to "3", R.id.key_4 to "4",
                R.id.key_5 to "5", R.id.key_6 to "6", R.id.key_7 to "7", R.id.key_8 to "8", R.id.key_9 to "9",
                R.id.key_00 to "00", R.id.key_point to ".", R.id.key_back to "back", R.id.key_clear to "clear",
                R.id.swap to "swap", R.id.next to "next",
            )

        val faces =
            mapOf(
                "currency" to R.drawable.face_currency, "metals" to R.drawable.face_metals,
                "baking" to R.drawable.face_baking, "weight" to R.drawable.face_weight,
                "distance" to R.drawable.face_distance, "volume" to R.drawable.face_baking,
            )
    }
}
