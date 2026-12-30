package com.conversioncat.conversion_cat

import java.math.BigDecimal
import java.util.Locale
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.pow
import kotlin.math.roundToLong
import kotlin.math.sign
import org.json.JSONArray
import org.json.JSONObject

/** A unit or a currency. See `widget_deck.dart`, which writes all of this, for what the parts mean. */
class Measure(json: JSONObject) {
    val id: String = json.getString("id")
    val symbol: String = json.getString("symbol")
    val name: String = json.getString("name")
    val size = json.getDouble("size")
    val per = json.optBoolean("per")
    val of = json.optBoolean("of")
    val start = json.optDouble("start", 0.0)
    val spoon = json.optBoolean("spoon")
    val answer: String = json.getString("answer")
}

/** An ingredient or a metal. */
class Thing(json: JSONObject) {
    val id: String = json.getString("id")
    val name: String = json.getString("name")

    /** Without the other name some have, such as "(cornflour)". */
    val shortName = name.replace(Regex(" \\(.*?\\)"), "")
    val code: String = json.getString("code")
    val karat = json.optInt("karat", 24)
    val size = json.getDouble("size")
    val per = json.optDouble("per", 1.0)
}

/** A converter, with what it starts with. */
class Job(json: JSONObject, money: List<Measure>) {
    val id: String = json.getString("id")
    val kind: String = json.getString("kind")
    val system: String = json.getString("system")
    val title: String = json.getString("title")
    val listed = json.getBoolean("listed")

    /** Depends on the day's rates. */
    val dated = json.optBoolean("dated")
    val units = json.list("units", ::Measure) + if (json.optBoolean("money")) money else emptyList()
    val things = json.list("things", ::Thing)
    val from: String = json.getString("from")
    val to: String = json.getString("to")
    val thing: String = json.getString("thing")
    val amount = json.getDouble("amount")
}

/** One of the jobs, filled in. */
class Favorite(json: JSONObject) {
    val job: String = json.getString("job")
    val from: String = json.getString("from")
    val to: String = json.getString("to")
    val thing: String = json.getString("thing")
    val amount = json.getDouble("amount")
    val plain: String = json.getString("plain")

    /** Tells this favorite apart from the others, even when their order changes. */
    val id = "$job|$from|$to|$thing|$plain"
}

class Deck(json: JSONObject) {
    /** The day of the rates, for comparing and for showing. */
    val date: String = json.getString("date")
    val day: String = json.getString("day")

    /** How many currencies to offer. */
    val offered = json.getInt("offered")
    val jobs = json.list("money", ::Measure).let { money -> json.list("jobs") { Job(it, money) } }
    val favorites = json.list("favorites", ::Favorite)

    init {
        require(jobs.isNotEmpty() && favorites.isNotEmpty())
    }

    /** If its cups or gallons are gone, the same job with other ones. */
    fun job(id: String): Job =
        jobs.firstOrNull { it.id == id } ?: jobs.firstOrNull { it.kind == id.substringBefore('-') } ?: jobs.first()
}

/** Null when the app hasn't saved anything the widget can read. */
fun readDeck(json: String?): Deck? =
    try {
        Deck(JSONObject(json ?: ""))
    } catch (_: Exception) {
        null
    }

private fun <T> JSONObject.list(name: String, read: (JSONObject) -> T): List<T> {
    val list = optJSONArray(name) ?: JSONArray()
    return List(list.length()) { read(list.getJSONObject(it)) }
}

/** What's on the widget. [text] is null until something has been typed, and then [start] doesn't matter. */
class Shown(
    val job: Job,
    val from: Measure,
    val to: Measure,
    val thing: Thing?,
    private val start: Double,
    private val text: String?,
) {
    val amount: Double = if (text == null) start else text.toDoubleOrNull() ?: 0.0

    /** The amount as typed, with commas. */
    val amountText: String
        get() {
            if (text == null) return if (from.spoon) kitchen(start) else number(start, 10)
            val whole = text.substringBefore('.')
            return grouped(whole.ifEmpty { "0" }) + text.drop(whole.length)
        }

    val answer: String
        get() = format(convert(amount), to.answer)

    /** What one is worth, like Conversion.each in the app. */
    val each: String?
        get() {
            if (job.kind == "oven") return null
            val style = if (to.spoon) "kitchen" else if (to.per && !from.per) to.answer else "n5"
            return "1 ${from.symbol} = ${format(convert(1.0), style)} ${to.symbol}"
        }

    /** What the app needs to open this. */
    fun encode(): String =
        JSONObject()
            .put("kind", job.kind).put("amount", amount).put("from", from.id).put("to", to.id)
            .put("of", thing?.code ?: "").put("karat", thing?.karat ?: 24).put("system", job.system)
            .toString()

    /** How much one is, and what to divide that by. */
    private fun size(m: Measure): Pair<Double, Double> =
        when {
            m.per -> 1.0 to m.size
            m.of && thing != null -> m.size * thing.size to thing.per
            else -> m.size to 1.0
        }

    private fun convert(v: Double): Double {
        val (up, down) = size(from)
        val (toUp, toDown) = size(to)
        return (v - from.start) * (up * toDown) / (down * toUp) + to.start
    }
}

/** A button in one of the widget's lists. Pressing it sends [key]. */
data class Choice(val key: String, val label: String, val job: String? = null, val chosen: Boolean = false)

/** The lists that can be open on a widget. */
const val JOBS = "jobs"
const val FROM = "from"
const val TO = "to"
const val THING = "thing"
const val FAVORITES = "favorites"

/**
 * What one widget has been set to.
 *
 * It shows a [favorite] until a converter or a unit is picked. Then [favorite] is null, and [job] and the rest
 * say what it does, starting with the amount in [kept] if there was one. [menu] is the list that's open, if any.
 */
data class Entry(
    val favorite: String? = "",
    val swapped: Boolean = false,
    val job: String = "",
    val from: String = "",
    val to: String = "",
    val thing: String = "",
    val kept: String? = null,
    val text: String? = null,
    val menu: String = "",
    val page: Int = 0,
) {
    /** Which favorite, counted from 0, or null when it isn't showing one. */
    fun at(deck: Deck): Int? = favorite?.let { id -> deck.favorites.indexOfFirst { it.id == id }.coerceAtLeast(0) }

    fun shown(deck: Deck): Shown {
        val f = at(deck)?.let { deck.favorites[it] }
        val j = deck.job(f?.job ?: job)
        fun unit(id: String?) = j.units.firstOrNull { it.id == id }
        var a = unit(f?.from ?: from)
        var b = unit(f?.to ?: to)
        // For example a currency that has no rate anymore.
        if (a == null || b == null || a == b) {
            a = unit(j.from) ?: j.units[0]
            b = unit(j.to) ?: j.units[1]
        }
        val t = f?.thing ?: thing
        return Shown(
            j,
            if (swapped) b else a,
            if (swapped) a else b,
            j.things.firstOrNull { it.id == t } ?: j.things.firstOrNull(),
            f?.amount ?: kept?.toDoubleOrNull() ?: j.amount,
            text,
        )
    }

    fun press(key: String, deck: Deck): Entry {
        val now = copy(menu = "", page = 0)
        val typed = text ?: ""
        return when (key) {
            "next" -> Entry(deck.favorites[((at(deck) ?: -1) + 1) % deck.favorites.size].id)
            "swap" -> now.copy(swapped = !swapped)
            "clear" -> now.copy(text = "")
            "back" -> now.copy(text = (text ?: plain(deck)).dropLast(1))
            "." -> if ('.' in typed) now else now.copy(text = typed.ifEmpty { "0" } + ".")
            JOBS, FROM, TO, THING -> if (menu == key) now else copy(menu = key, page = 0)
            "more" -> copy(page = page + 1)
            "close" -> now
            else ->
                if (key.startsWith('=')) {
                    pick(key.drop(1), deck)
                } else if (key.all(Char::isDigit)) {
                    val longer = (typed + key).trimStart('0').let { if (it.startsWith('.')) "0$it" else it }
                    // Typing starts over from the amount that was there, like a calculator.
                    if (longer.count(Char::isDigit) > MAX_DIGITS) now else now.copy(text = longer.ifEmpty { "0" })
                } else {
                    now
                }
        }
    }

    private fun pick(id: String, deck: Deck): Entry {
        if (menu == JOBS) {
            if (id == FAVORITES) return Entry()
            val j = deck.job(id)
            return Entry(null, false, j.id, j.from, j.to, j.thing)
        }
        // It's no longer the favorite, but keeps everything else about it. Typing starts over.
        val s = shown(deck)
        val amount = text?.ifEmpty { "0" } ?: plain(deck)
        val own = Entry(null, false, s.job.id, s.from.id, s.to.id, s.thing?.id ?: "", amount)
        return when (menu) {
            // Picking what's on the other side swaps them, like in the app.
            FROM -> own.copy(from = id, to = if (id == own.to) own.from else own.to)
            TO -> own.copy(to = id, from = if (id == own.from) own.to else own.from)
            THING -> own.copy(thing = id)
            else -> copy(menu = "", page = 0)
        }
    }

    /** The amount it started with, as someone would type it. */
    private fun plain(deck: Deck): String =
        at(deck)?.let { deck.favorites[it].plain } ?: kept ?: BigDecimal(deck.job(job).amount).toPlainString()

    /** The buttons of the open list, at most [PER_PAGE] at a time. */
    fun choices(deck: Deck): List<Choice> {
        val s = shown(deck)
        // Metals have money on one side and weight on the other.
        fun units(now: Measure): List<Choice> {
            val fit = s.job.units.filter { it.per == now.per }
            val shown = if (now.per) (fit.take(deck.offered) + now).distinct() else fit
            return shown.map { Choice("=${it.id}", it.name, chosen = it == now) }
        }
        val all =
            when (menu) {
                JOBS ->
                    listOf(Choice("=$FAVORITES", "Favorites", FAVORITES, favorite != null)) +
                        deck.jobs.filter { it.listed }.map {
                            Choice("=${it.id}", it.title, it.kind, favorite == null && it == s.job)
                        } + Choice(SETTINGS, "Settings", SETTINGS)
                FROM -> units(s.from)
                TO -> units(s.to)
                THING -> s.job.things.map { Choice("=${it.id}", it.name, chosen = it == s.thing) }
                else -> return emptyList()
            }
        val close = Choice("close", "Back")
        if (all.size < PER_PAGE) return all + close
        val pages = all.chunked(PER_PAGE - 2)
        return pages[page % pages.size] + Choice("more", "More") + close
    }

    fun encode(): String =
        JSONObject()
            .put("favorite", favorite ?: JSONObject.NULL).put("swapped", swapped).put("job", job).put("from", from)
            .put("to", to).put("thing", thing).put("kept", kept ?: JSONObject.NULL)
            .put("text", text ?: JSONObject.NULL).put("menu", menu).put("page", page)
            .toString()

    companion object {
        private const val MAX_DIGITS = 10
        const val PER_PAGE = 12

        /** Opens the app's settings instead of coming back here. */
        const val SETTINGS = "settings"

        fun decode(json: String?): Entry =
            try {
                val m = JSONObject(json ?: "{}")
                fun text(name: String) = if (m.isNull(name)) null else m.getString(name)
                Entry(
                    if (m.has("favorite")) text("favorite") else "",
                    m.optBoolean("swapped"),
                    m.optString("job"), m.optString("from"), m.optString("to"), m.optString("thing"),
                    text("kept"), text("text"),
                    m.optString("menu"), m.optInt("page"),
                )
            } catch (_: Exception) {
                Entry()
            }
    }
}

// The rest must give the same text as numbers.dart. Tests compare the two.

private fun format(v: Double, style: String): String =
    when (style) {
        "money" -> money(v, false)
        "money0" -> money(v, true)
        "kitchen" -> kitchen(v)
        "round" -> "${(sign(v) * abs(v).roundToLong()).toLong()}"
        else -> number(v, style.drop(1).toInt())
    }

private fun money(v: Double, noCents: Boolean): String =
    when {
        v != 0.0 && v < 1 -> number(v, 4)
        noCents && v >= 100 -> fixed(v, 0, 0)
        else -> fixed(v, 2, 2)
    }

private fun number(v: Double, digits: Int): String {
    if (v == 0.0) return "0"
    if (v >= 1e15 || v < 1e-9) return String.format(Locale.US, "%.3e", v)
    var decimals = 0
    var x = v
    while (x < 10.0.pow(digits - 1) && decimals < 14) {
        x *= 10
        decimals++
    }
    return fixed(v, 0, decimals)
}

private val fractions =
    listOf(
        0.0 to "", 1 / 8.0 to "⅛", 1 / 4.0 to "¼", 1 / 3.0 to "⅓", 3 / 8.0 to "⅜", 1 / 2.0 to "½",
        5 / 8.0 to "⅝", 2 / 3.0 to "⅔", 3 / 4.0 to "¾", 7 / 8.0 to "⅞", 1.0 to "",
    )

private fun kitchen(v: Double): String {
    for ((part, sign) in fractions) {
        if (abs(v - floor(v) - part) < 0.005) {
            val whole = floor(v) + if (part == 1.0) 1 else 0
            if (whole == 0.0 && sign.isEmpty()) break
            return listOf(if (whole > 0) number(whole, 6) else "", sign).filter { it.isNotEmpty() }.joinToString(" ")
        }
    }
    return number(v, if (v < 10) 3 else 4)
}

/** Rounds the way Dart's NumberFormat does: only the part after the point. */
private fun fixed(v: Double, least: Int, most: Int): String {
    var whole = floor(v)
    val scale = 10.0.pow(most)
    var part = ((v - whole) * scale).roundToLong()
    if (part >= scale) {
        whole++
        part -= scale.toLong()
    }
    var decimals = if (most == 0) "" else "$part".padStart(most, '0')
    while (decimals.length > least && decimals.endsWith('0')) decimals = decimals.dropLast(1)
    val text = grouped(BigDecimal(whole).toPlainString())
    return if (decimals.isEmpty()) text else "$text.$decimals"
}

private fun grouped(whole: String) = whole.reversed().chunked(3).joinToString(",").reversed()
