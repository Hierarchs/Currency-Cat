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
import androidx.work.Constraints
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequest
import androidx.work.WorkManager
import androidx.work.workDataOf
import dev.fluttercommunity.workmanager.BackgroundWorker
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * The home screen widget: any of the converters, with keys to type an amount.
 *
 * Android doesn't allow text boxes or menus in widgets, so everything is a button that sends its name here, and
 * lists take the place of the keys. Answers come from [Shown], without starting the app.
 */
class ConverterWidget : AppWidgetProvider() {
    /** Android asks for this every few hours, and after the phone starts. */
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) draw(context, manager, id)
        keepFresh(context)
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
        if (deck != null) {
            val entry = Entry.decode(entries(context).getString(id, null)).press(key, deck)
            entries(context).edit().putString(id, entry.encode()).apply()
        }
        draw(context, AppWidgetManager.getInstance(context), id.toInt())
        keepFresh(context)
    }

    /**
     * Gets new rates when these are from another day. The app then draws the widget again. That also
     * helps right after an update, when what the last version saved can't be read.
     */
    private fun keepFresh(context: Context) {
        val date = deck(context)?.date ?: ""
        val now = clock()
        val day = SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }
        if (date >= day.format(Date(now))) return
        val entries = entries(context)
        // The day's rates may not be out yet, so don't ask with every key.
        if (now - entries.getLong(ASKED, 0) in 0 until HOUR) return
        entries.edit().putLong(ASKED, now).apply()
        fetchRates(context)
    }

    private fun deck(context: Context) = readDeck(HomeWidgetPlugin.getData(context).getString("deck", null))

    /** What each widget has been set to. */
    private fun entries(context: Context) = context.getSharedPreferences("widgets", Context.MODE_PRIVATE)

    private fun draw(context: Context, manager: AppWidgetManager, id: Int) =
        manager.updateAppWidget(id, views(context, manager, id))

    internal fun views(context: Context, manager: AppWidgetManager, id: Int): RemoteViews {
        val deck =
            deck(context)
                ?: return RemoteViews(context.packageName, R.layout.widget_empty).apply {
                    setOnClickPendingIntent(android.R.id.background, open(context, null))
                }
        val entry = Entry.decode(entries(context).getString("$id", null))
        fun views(layout: Int) =
            if (entry.menu.isEmpty() || layout == R.layout.widget_small) {
                converter(RemoteViews(context.packageName, layout), context, id, deck, entry)
            } else {
                list(context, id, deck, entry, if (layout == R.layout.widget_wide) 4 else 3)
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

    /** The line along the top: what this does, what one is worth, and settings. */
    private fun header(v: RemoteViews, context: Context, id: Int, deck: Deck, entry: Entry, title: String) {
        val shown = entry.shown(deck)
        v.setTextViewText(R.id.title, title)
        v.setTextViewText(R.id.each, shown.each ?: "")
        v.setViewVisibility(R.id.each, if (shown.each == null) View.GONE else View.VISIBLE)
        v.setContentDescription(R.id.job, context.getString(R.string.widget_job, shown.job.title, shown.each ?: ""))
        v.setOnClickPendingIntent(R.id.job, press(context, id, if (entry.menu.isEmpty()) JOBS else "close"))
        v.setOnClickPendingIntent(R.id.settings, settings(context))
    }

    /** Fills in any of the layouts. Each leaves out the parts it has no room for. */
    private fun converter(v: RemoteViews, context: Context, id: Int, deck: Deck, entry: Entry): RemoteViews {
        val shown = entry.shown(deck)
        val at = entry.at(deck)
        val question = "${shown.amountText} ${shown.from.symbol}"
        val answer = "${shown.answer} ${shown.to.symbol}"
        header(v, context, id, deck, entry, (if (at == null) "" else "★ ") + shown.job.title + OPENS)
        v.setTextViewText(R.id.amount, shown.amountText)
        v.setTextViewText(R.id.question, question)
        v.setTextViewText(R.id.from, shown.from.symbol + OPENS)
        v.setTextViewText(R.id.to, shown.to.symbol + OPENS)
        v.setTextViewText(R.id.thing, (shown.thing?.shortName ?: "") + OPENS)
        v.setViewVisibility(R.id.thing, if (shown.thing == null) View.GONE else View.VISIBLE)
        v.setTextViewText(R.id.date, if (shown.job.dated) context.getString(R.string.widget_date, deck.day) else "")
        v.setTextViewText(R.id.answer, answer)
        v.setContentDescription(R.id.answer, context.getString(R.string.widget_answer, question, answer))
        v.setContentDescription(R.id.from, context.getString(R.string.widget_from, shown.from.name))
        v.setContentDescription(R.id.to, context.getString(R.string.widget_to, shown.to.name))
        for (face in listOf(R.id.face, R.id.small_face)) {
            v.setImageViewResource(face, faces[shown.job.kind] ?: R.drawable.face_currency)
        }
        // From a converter, this goes back to the favorites.
        v.setViewVisibility(R.id.next, if (deck.favorites.size > 1 || at == null) View.VISIBLE else View.GONE)
        v.setContentDescription(
            R.id.next,
            if (at == null) context.getString(R.string.widget_favorites)
            else context.getString(R.string.widget_next, at + 1, deck.favorites.size),
        )
        for ((view, key) in keys) v.setOnClickPendingIntent(view, press(context, id, key))
        val open = open(context, shown.encode())
        for (view in listOf(R.id.answer, R.id.question, R.id.small_face)) v.setOnClickPendingIntent(view, open)
        return v
    }

    /** The open list, as rows of buttons where the numbers and keys were. */
    internal fun list(context: Context, id: Int, deck: Deck, entry: Entry, across: Int): RemoteViews {
        val v = RemoteViews(context.packageName, R.layout.widget_list)
        val shown = entry.shown(deck)
        val title =
            when (entry.menu) {
                JOBS -> R.string.widget_pick_job
                FROM -> R.string.widget_pick_from
                TO -> R.string.widget_pick_to
                else -> if (shown.job.kind == "metals") R.string.widget_pick_metal else R.string.widget_pick_ingredient
            }
        header(v, context, id, deck, entry, context.getString(title) + CLOSES)
        v.setImageViewResource(R.id.face, faces[shown.job.kind] ?: R.drawable.face_currency)
        v.setViewVisibility(R.id.next, View.GONE)
        // The phone may be reusing the last picture.
        v.removeAllViews(R.id.rows)
        val rows = entry.choices(deck).chunked(across)
        for (i in 0 until maxOf(rows.size, Entry.PER_PAGE / across - 1)) {
            val row = RemoteViews(context.packageName, R.layout.widget_row)
            for (j in 0 until across) row.addView(R.id.row, cell(context, id, rows.getOrNull(i)?.getOrNull(j)))
            v.addView(R.id.rows, row)
        }
        return v
    }

    private fun cell(context: Context, id: Int, choice: Choice?): RemoteViews {
        if (choice == null) return RemoteViews(context.packageName, R.layout.widget_cell_blank)
        val layout = if (choice.job == null) R.layout.widget_cell else R.layout.widget_cell_job
        return RemoteViews(context.packageName, layout).apply {
            if (choice.job == null) {
                // One word to a line. Left alone, Android would rather break a word than shrink it.
                val words = choice.label.split(' ')
                setTextViewText(R.id.label, words.joinToString("\n"))
                setInt(R.id.label, "setMaxLines", words.size)
            } else {
                setTextViewText(R.id.label, choice.label)
            }
            if (!choice.key.startsWith('=')) setInt(R.id.cell, "setBackgroundResource", R.drawable.widget_key_soft)
            faces[choice.job]?.let { setImageViewResource(R.id.icon, it) }
            if (choice.chosen) setInt(R.id.cell, "setBackgroundResource", R.drawable.widget_key_chosen)
            setOnClickPendingIntent(
                R.id.cell,
                if (choice.key == Entry.SETTINGS) settings(context) else press(context, id, choice.key),
            )
        }
    }

    private fun press(context: Context, id: Int, key: String): PendingIntent {
        val intent =
            Intent(context, ConverterWidget::class.java)
                .setAction(PRESS)
                .setData(
                    Uri.Builder().scheme("conversioncat").authority("press").appendPath("$id").appendPath(key).build(),
                )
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

    private fun settings(context: Context) =
        HomeWidgetLaunchIntent.getActivity(
            context, MainActivity::class.java, Uri.parse("conversioncat://settings"),
        )

    internal companion object {
        const val PRESS = "com.conversioncat.conversion_cat.PRESS"
        private const val ASKED = "asked"
        private const val HOUR = 60 * 60 * 1000L
        private const val OPENS = " ▾"
        private const val CLOSES = " ▴"

        /** Tests replace this. */
        var clock: () -> Long = System::currentTimeMillis

        /** Runs the app's own daily job now, or once there's internet. Tests replace it. */
        var fetchRates: (Context) -> Unit = { context ->
            WorkManager.getInstance(context).enqueueUniqueWork(
                "widget-rates",
                ExistingWorkPolicy.KEEP,
                OneTimeWorkRequest.Builder(BackgroundWorker::class.java)
                    .setInputData(workDataOf(BackgroundWorker.DART_TASK_KEY to "daily-rates"))
                    .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                    .build(),
            )
        }

        /** The least room each layout needs, in dp, smallest first. */
        val layouts =
            listOf(
                (110f to 40f) to R.layout.widget_small,
                (240f to 160f) to R.layout.widget_wide,
                (200f to 280f) to R.layout.widget_tall,
            )

        private val keys =
            mapOf(
                R.id.key_0 to "0", R.id.key_1 to "1", R.id.key_2 to "2", R.id.key_3 to "3", R.id.key_4 to "4",
                R.id.key_5 to "5", R.id.key_6 to "6", R.id.key_7 to "7", R.id.key_8 to "8", R.id.key_9 to "9",
                R.id.key_00 to "00", R.id.key_point to ".", R.id.key_back to "back", R.id.key_clear to "clear",
                R.id.swap to "swap", R.id.next to "next",
                R.id.from_row to FROM, R.id.from to FROM, R.id.to to TO, R.id.thing to THING,
            )

        private val faces =
            mapOf(
                "currency" to R.drawable.face_currency, "metals" to R.drawable.face_metals,
                "baking" to R.drawable.face_baking, "volume" to R.drawable.ic_widget_volume,
                "oven" to R.drawable.ic_widget_oven, "weight" to R.drawable.face_weight,
                "distance" to R.drawable.face_distance, FAVORITES to R.drawable.ic_widget_star,
                Entry.SETTINGS to R.drawable.ic_widget_settings,
            )
    }
}
